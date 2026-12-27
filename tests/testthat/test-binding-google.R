# Google C++ binding seam: parse-once batching, adapter parity with the row
# matcher on valid inputs, error contracts on invalid inputs, and Google's
# parse inventory (raw bytes alongside canonical values, 512,000-byte window,
# line ranges and bytewise group keys).

bg_bytes <- function(...) {
  parts <- list(...)
  unlist(lapply(parts, function(p) {
    if (is.character(p)) charToRaw(p) else as.raw(p)
  }))
}

bg_window <- 512000L

bg_filled <- function(head, at, edge) {
  head <- charToRaw(head)
  filler <- rep(charToRaw("#"), at - length(head) - 1L)
  c(head, filler, charToRaw("\n"), charToRaw(edge))
}

bg_strip <- function(frame) {
  attr(frame, "n_parse_calls") <- NULL
  frame
}

# --- Parse-once batching & adapter parity -----------------------------------

test_that("shared and duplicate-byte bodies each parse once in batch", {
  b1 <- bg_bytes("User-agent: *\nDisallow: /private\nAllow: /private/ok\n")
  b1_copy <- bg_bytes("User-agent: *\nDisallow: /private\nAllow: /private/ok\n")
  b2 <- bg_bytes("User-agent: *\nDisallow: /other\n")

  out <- match_google_batch_v1(
    list(b1, b1, b1_copy, b2),
    c("https://example.com/private", "https://example.com/private/ok",
      "https://example.com/private", "https://example.com/other"),
    rep("FooBot", 4L)
  )
  expect_identical(attr(out, "n_parse_calls"), 2L)
  expect_identical(
    out$url_decision, c("disallow", "allow", "disallow", "disallow")
  )
  expect_identical(
    out$matched_rule_value, c("/private", "/private/ok", "/private", "/other")
  )
})

test_that("batch adapter matches row matcher on valid grid inputs", {
  # Adapter parity check on valid inputs (empty values, index.htm, 512 KiB
  # window edges, NUL line end, invalid UTF-8, latin1, multi-agent, empty).
  bodies <- list(
    groups = bg_bytes(
      "User-agent: *\nDisallow: /private\nAllow: /private/ok\n",
      "User-agent: FooBot\nDisallow: /dir/\nAllow: /dir/index.htm\n"
    ),
    empty_allow = bg_bytes("User-agent: *\nAllow:\n"),
    over_window = bg_filled(
      "User-agent: *\nDisallow: /private\n", bg_window - 10L,
      "Allow: /private/cut\nDisallow: /tail\n"
    ),
    at_window = bg_filled(
      "User-agent: *\nDisallow: /edge\n",
      bg_window - nchar("Allow: /edge"), "Allow: /edge"
    ),
    empty = raw(0),
    nul_value = bg_bytes("User-agent: *\nDisallow: /n", 0L, "ul\n"),
    bad_utf8 = bg_bytes("User-agent: *\nDisallow: /a", 0xffL, "\n"),
    latin1 = bg_bytes("User-agent: *\nDisallow: /caf", 0xe9L, "\nAllow: /\n")
  )
  urls <- c(
    "https://example.com/private", "https://example.com/private/ok",
    "https://example.com/private/cut", "https://example.com/dir/",
    "https://example.com/edge", "https://example.com/n%00ul",
    "https://example.com/a%FF", "https://example.com/caf%E9"
  )
  tokens <- c("FooBot", "BarBot")
  grid <- expand.grid(
    b = seq_along(bodies), u = seq_along(urls), t = seq_along(tokens)
  )
  b_in <- unname(bodies[grid$b])
  u_in <- urls[grid$u]
  t_in <- tokens[grid$t]

  batch <- match_google_batch_v1(b_in, u_in, t_in)
  oracle <- row_matcher_frame_v1(
    match_google_v1, b_in, u_in, t_in,
    google_no_crawler_profiles_v1(length(b_in))
  )
  expect_identical(bg_strip(batch), oracle)
  expect_identical(attr(batch, "n_parse_calls"), length(bodies))
  expect_true(any(batch$matcher_body_truncated))
  expect_true(any(
    !batch$matcher_body_truncated & batch$matcher_input_bytes == bg_window
  ))
})

test_that("rows that share a body's lines answer as a read of their own", {
  # Random files whose groups name, repeat, nest and interrupt one another: a
  # crawler reads only the lines picked for its name (#149).
  set.seed(149)
  lines <- c(
    paste("User-agent:", c("foo", "FOO/2.1", "bar", "foobar", "*", "* x", "*x",
                           "", "!", "foo bar", "1foo")),
    "Disallow: /", "Disallow: /a", "Disallow:", "Allow: /a/b", "Allow: /a",
    "Allow: /a/index.html", "Disallow: /*b$", "Allow: /*", "Allow:",
    "Disallow: *a", "Crawl-delay: 1", "Sitemap: https://example.com/a", "", "#"
  )
  urls <- paste0("https://example.com", c("/", "/a", "/a/", "/a/b", "/c?a=b"))
  rows <- expand.grid(url = urls, agent = c("foo", "bar", "baz", "FOO"),
                      parent = c("", "bar"), ignore = c(FALSE, TRUE),
                      stringsAsFactors = FALSE)
  for (i in seq_len(150L)) {
    body <- paste(sample(lines, sample(12L, 1L), replace = TRUE),
                  collapse = "\n")
    out <- robotstxtr_google_eval_batch_(body, list(
      ids = rep(1L, nrow(rows)), agents = rows$agent,
      urls = lapply(rows$url, charToRaw), parents = rows$parent,
      ignore_global = rows$ignore
    ))
    own <- Map(function(url, agent, parent, ignore) {
      robotstxtr_crawler_row_(body, url, agent, parent, ignore)
    }, rows$url, rows$agent, rows$parent, rows$ignore)
    for (field in c("allowed", "matching_line", "group")) {
      expect_identical(out[[field]],
                       unlist(lapply(own, `[[`, field), use.names = FALSE),
                       label = body)
    }
  }
})

# --- Batch error & shape contracts (literal expectations, no same-path) -----

test_that("empty batch returns the exact zero-row frame prototype", {
  empty <- match_google_batch_v1(list(), character(), character())
  non_empty <- match_google_batch_v1(
    list(bg_bytes("User-agent: *\nDisallow: /x\n")),
    "https://example.com/x", "FooBot"
  )
  expect_identical(nrow(empty), 0L)
  expect_named(empty, names(non_empty))
  expect_identical(
    vapply(empty, typeof, character(1L)),
    vapply(non_empty, typeof, character(1L))
  )
})

test_that("length-1 URL and token recycle across bodies; bad inputs refuse", {
  out <- match_google_batch_v1(
    list(bg_bytes("User-agent: *\nDisallow: /a\n"),
         bg_bytes("User-agent: *\nAllow: /a\n")),
    "https://example.com/a", "FooBot"
  )
  expect_identical(out$url_decision, c("disallow", "allow"))

  expect_error(
    match_google_batch_v1("User-agent: *\n", "https://example.com/", "FooBot"),
    class = "robotstxtr_invalid_google_bodies"
  )
  expect_error(
    google_evaluate_batch_v1(
      list("not raw"), 1L, "FooBot", list(charToRaw("/"))
    ),
    "raw"
  )
})

test_that("invalid UTF-8 matched rule values are percent-escaped by Google", {
  body <- bg_bytes("User-agent: *\nDisallow: /a", 0xffL, "\n")
  out <- match_google_batch_v1(
    list(body), "https://example.com/a%FF", "FooBot"
  )
  expect_identical(out$url_decision, "disallow")
  expect_identical(out$matched_rule_value, "/a%FF")
  expect_identical(Encoding(out$matched_rule_value), "unknown")
})

# --- Google parse inventory -------------------------------------------------

test_that("Google parse inventory keeps raw value bytes beside canonical", {
  body <- bg_bytes(
    "User-agent: *\n",
    "Disallow: /a%2fb$\n",
    "Disallow: /caf", 0xc3L, 0xa9L, "\n",
    "Disallow: /bad", 0xffL, "\n",
    "Disallow: /n", 0x00L, "ul\n",
    "Sitemap: https://example.com/sitemap.xml\n"
  )
  inv <- parse_inventory_v1(body, readers = c("google", "yandex", "rfc9309"))
  expect_identical(
    inv$readers$view_status,
    c("complete", "complete", "not_available")
  )

  rules <- inv$rules[inv$rules$reader_view == "google", ]
  expect_identical(nrow(rules), 4L)
  expect_identical(rules$line, 2:5)
  # Raw value preserves original bytes (lowercase %2f, UTF-8, 0xff, NUL cut).
  expect_identical(rules$value_raw[[1L]], charToRaw("/a%2fb$"))
  expect_identical(rules$value_matched[[1L]], "/a%2Fb$")
  expect_identical(
    rules$value_raw[[2L]], c(charToRaw("/caf"), as.raw(c(0xc3, 0xa9)))
  )
  expect_identical(rules$value_matched[[2L]], "/caf%C3%A9")
  expect_identical(rules$value_raw[[3L]], c(charToRaw("/bad"), as.raw(0xff)))
  expect_identical(rules$value_matched[[3L]], "/bad%FF")
  expect_identical(rules$value_raw[[4L]], charToRaw("/n"))
  expect_identical(rules$value_matched[[4L]], "/n")

  other <- inv$other_lines[inv$other_lines$reader_view == "google", ]
  expect_identical(nrow(other), 1L)
  expect_identical(other$line, 6L)
  expect_identical(rawToChar(other$name_raw[[1L]]), "Sitemap")
})

test_that("Google and Claude parse inventories enforce their byte ceilings", {
  over_claude <- bg_filled(
    "User-agent: *\nDisallow: /a\n",
    500001L - nchar("Disallow: /b\n"),
    "Disallow: /b\n"
  )
  expect_length(over_claude, 500001L)
  inv <- parse_inventory_v1(over_claude, readers = c("google", "claude"))
  expect_identical(
    inv$readers$view_status[inv$readers$reader == "google"], "complete"
  )
  expect_identical(
    inv$readers$view_status[inv$readers$reader == "claude"], "refused"
  )

  over_google <- bg_filled(
    "User-agent: *\nDisallow: /a\n", bg_window - 5L, "Disallow: /cut\n"
  )
  inv_g <- parse_inventory_v1(over_google, readers = "google")
  expect_identical(inv_g$readers$view_status, "window_cut")
  expect_identical(inv_g$rules$value_matched, "/a")
})

test_that("parse inventory splits CR/LF/CRLF and sorts group keys bytewise", {
  body <- bg_bytes(
    "User-agent: zBot\rUser-agent: aBot\r\nDisallow: /x\n",
    "User-agent: _bot\nDisallow: /y\n"
  )
  inv <- parse_inventory_v1(body, readers = "google")
  expect_identical(nrow(inv$lines), 5L)
  expect_identical(inv$lines$line, 1:5)
  groups <- inv$groups[inv$groups$reader_view == "google", ]
  expect_identical(nrow(groups), 2L)
  expect_identical(groups$group_key[[1L]], "abot,zbot")
})
