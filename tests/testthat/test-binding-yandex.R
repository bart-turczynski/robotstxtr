# Yandex C++ binding seam: parse-once batching, every DecisionSource including
# effective_empty_disallow (raw(0) vs NULL), checked non-evaluated statuses and
# precedence, YandexBot prefix selection, byte preservation, and the
# request-target extractor.

by_eval_one <- function(body, crawler, target) {
  body_raw <- if (is.raw(body)) body else charToRaw(body)
  target_raw <- if (is.raw(target)) target else charToRaw(target)
  res <- yandex_evaluate_checked_batch(
    bodies = list(body_raw),
    body_index = 1L,
    product_tokens = crawler,
    targets = list(target_raw)
  )
  lapply(res, function(col) col[[1L]])
}

# --- Parse-once batching ----------------------------------------------------

test_that("a shared body parses once and distinct bodies each parse once", {
  b1 <- charToRaw("User-agent: Yandex\nDisallow: /a\n")
  b2 <- charToRaw("User-agent: Yandex\nDisallow: /b\n")

  shared <- yandex_evaluate_checked_batch(
    bodies = list(b1),
    body_index = c(1L, 1L, 1L),
    product_tokens = rep("Yandex", 3L),
    targets = list(charToRaw("/a"), charToRaw("/b"), charToRaw("/a/x"))
  )
  expect_identical(shared$n_parse_calls, 1L)
  expect_identical(shared$url_decision, c(FALSE, TRUE, FALSE))

  mixed <- yandex_evaluate_checked_batch(
    bodies = list(b1, b2),
    body_index = c(1L, 2L, 1L),
    product_tokens = rep("Yandex", 3L),
    targets = list(charToRaw("/a"), charToRaw("/b"), charToRaw("/b"))
  )
  expect_identical(mixed$n_parse_calls, 2L)
  expect_identical(mixed$url_decision, c(FALSE, FALSE, TRUE))
  expect_identical(mixed$matcher_input_bytes[c(1L, 3L)], rep(length(b1), 2L))
})

test_that("rows of two crawlers and bodies in any order keep their answers", {
  bodies <- lapply(c(
    "User-agent: Foo\nDisallow: /a\n\nUser-agent: *\nAllow: /\n",
    "User-agent: *\nDisallow: /a\nAllow: /a/b\n"
  ), charToRaw)
  rows <- expand.grid(target = c("/a", "/a/b", "no-slash", "/c"),
                      token = c("Foo", "YandexBot", "Foo/2", "foo"),
                      body = 1:2, stringsAsFactors = FALSE)
  batch <- function(at) {
    out <- yandex_evaluate_checked_batch(
      bodies, rows$body[at], rows$token[at], lapply(rows$target[at], charToRaw)
    )
    out[names(out) != "n_parse_calls"]
  }
  whole <- batch(seq_len(nrow(rows)))
  # Every row asked alone, and every order of them, gives the same.
  alone <- lapply(seq_len(nrow(rows)), batch)
  for (column in names(whole)) {
    expect_identical(whole[[column]],
                     do.call(c, lapply(alone, `[[`, column)), info = column)
  }
  turned <- order(rows$target, rows$body)
  expect_identical(batch(turned), lapply(whole, `[`, turned))
  # A selection only on an evaluated row, as the groups are picked before the
  # target is looked at.
  read <- whole$native_evaluation_status == "evaluated"
  expect_identical(!is.na(whole$selection_tier), read)
  expect_identical(!is.na(whole$selection_profile), read)
  expect_true(any(!read & rows$token == "Foo"))
  expect_error(
    yandex_evaluate_checked_batch(bodies, 3L, "Foo", list(charToRaw("/a"))),
    "body index out of range", fixed = TRUE
  )
})

# --- Every evaluated DecisionSource & raw(0) vs NULL ------------------------

test_that("evaluated DecisionSources including effective_empty_disallow map", {
  dis <- by_eval_one("User-agent: Yandex\nDisallow: /priv", "Yandex", "/priv/x")
  expect_identical(dis$native_evaluation_status, "evaluated")
  expect_false(dis$url_decision)
  expect_identical(dis$decision_source, "rule_disallow")
  expect_identical(dis$matched_line, 2L)
  expect_identical(dis$matched_rule_type, "disallow")
  expect_identical(dis$matched_rule_value, "/priv")
  expect_identical(dis$matched_rule_value_raw, charToRaw("/priv"))

  alw <- by_eval_one(
    "User-agent: Yandex\nAllow: /pub\nDisallow: /", "Yandex", "/pub"
  )
  expect_true(alw$url_decision)
  expect_identical(alw$decision_source, "rule_allow")

  def <- by_eval_one("User-agent: Yandex\nDisallow: /priv", "Yandex", "/pub")
  expect_true(def$url_decision)
  expect_identical(def$decision_source, "default_allow")
  expect_identical(def$matched_line, NA_integer_)
  expect_identical(def$matched_rule_type, "none")
  expect_identical(def$matched_rule_value, NA_character_)
  expect_null(def$matched_rule_value_raw)

  # Empty Disallow keeps its disallow type and raw(0) (distinct from NULL).
  emp <- by_eval_one(
    "User-agent: Yandex\nDisallow:\nDisallow: /", "Yandex", "/any"
  )
  expect_true(emp$url_decision)
  expect_identical(emp$decision_source, "effective_empty_disallow")
  expect_identical(emp$matched_rule_type, "disallow")
  expect_identical(emp$matched_line, 2L)
  expect_identical(emp$matched_rule_value, "")
  expect_identical(emp$matched_rule_value_raw, raw(0))
})

# --- Non-evaluated statuses & precedence ------------------------------------

test_that("checked non-evaluated statuses emit no decision and obey order", {
  bad_target <- by_eval_one(
    "User-agent: Yandex\nDisallow: /", "Yandex", "no-slash"
  )
  expect_identical(
    bad_target$native_evaluation_status, "invalid_request_target"
  )
  expect_identical(bad_target$url_decision, NA)
  expect_null(bad_target$matched_rule_value_raw)

  bad_token <- by_eval_one(
    "User-agent: Yandex\nDisallow: /", "Googlebot/2.1", "/x"
  )
  expect_identical(bad_token$native_evaluation_status, "unsupported_crawler")
  expect_identical(bad_token$url_decision, NA)

  # unsupported_crawler precedes invalid_request_target.
  both <- by_eval_one(
    "User-agent: Yandex\nDisallow: /", "Googlebot/2.1", "no-slash"
  )
  expect_identical(both$native_evaluation_status, "unsupported_crawler")

  # Unrecorded in-grammar token uses generic_token mode.
  body <- "User-agent: Googlebot\nDisallow: /g\n\nUser-agent: *\nDisallow: /s\n"
  named <- by_eval_one(body, "Googlebot", "/g")
  expect_identical(named$selection_profile, "generic_token")
  expect_identical(named$selection_tier, "named")
  expect_false(named$url_decision)
  wc <- by_eval_one(body, "RandomBot", "/s")
  expect_identical(wc$selection_tier, "wildcard")
  expect_false(wc$url_decision)
})

# --- YandexBot prefix selection & YandexAdditionalBot -----------------------

test_that("YandexBot selects the longest prefix of its full name", {
  body <- paste0(
    "User-agent: Yandex\nDisallow: /y\n\n",
    "User-agent: YandexBot\nDisallow: /yb\n\n",
    "User-agent: YandexBot/3\nDisallow: /yb3\n\n",
    "User-agent: Yandex/1.0\nDisallow: /bad\n\n",
    "User-agent: *\nDisallow: /star\n"
  )
  # Longest prefix of YandexBot/3.0 is YandexBot/3, beating YandexBot & Yandex.
  urls <- c(
    "https://example.com/yb3",
    "https://example.com/y",
    "https://example.com/bad"
  )
  for (tok in c("Yandex", "YandexBot")) {
    r <- robots_evaluate_text_v1(body, urls, tok, "yandex", "yandex")$results
    expect_identical(
      r$url_decision, c("disallow", "allow", "allow"), info = tok
    )
  }
})

test_that("YandexAdditionalBot selects groups by the names it lists", {
  # robotstxtyandex 0.5.0, SPEC.md section 8.
  decide <- function(body, url = "/x", token = "YandexAdditionalBot") {
    robots_evaluate_text_v1(body, paste0("https://example.com", url), token,
                            "yandex", "yandex")$results$url_decision
  }
  alone <- function(name) {
    paste0("User-agent: *\nAllow: /\n\nUser-agent: ", name,
           "\nDisallow: /\n")
  }
  listed <- c("YandexAdditionalBot/1.0", "YandexAdditional",
              "YandexAdditionalBot", "YandexAdditional/",
              "YandexAdditional/1.0", "YandexAdditionalBot/",
              "YandexAdditionalBot/1", "YandexAdditionalBot/1.")
  for (name in c(listed, ascii_lower(listed))) {
    expect_identical(decide(alone(name)), "disallow", info = name)
  }
  other <- c("YandexAdditionalBot/1.1", "YandexAdditionalBot/2.0",
             "YandexAdditional/3.0", "YandexAdditionalBot 1.0",
             "YandexAdditionalB", "Yandex", "YandexBot")
  for (name in other) {
    expect_identical(decide(alone(name)), "allow", info = name)
  }

  # The version comes ahead of the bare name, whichever is written first.
  groups <- c("User-agent: YandexAdditionalBot/1.0\nDisallow: /v\n",
              "User-agent: YandexAdditionalBot\nDisallow: /b\n")
  for (body in c(paste(groups, collapse = "\n"),
                 paste(rev(groups), collapse = "\n"))) {
    expect_identical(decide(body, c("/v", "/b")), c("disallow", "allow"))
  }
  # Names of one rank are read together.
  merged <- paste0("User-agent: YandexAdditional\nDisallow: /a\n\n",
                   "User-agent: YandexAdditionalBot/1\nDisallow: /b\n")
  expect_identical(decide(merged, c("/a", "/b")), c("disallow", "disallow"))

  # YandexBot takes none of these names, and falls back to `*`.
  for (name in listed) {
    expect_identical(decide(alone(name), token = "YandexBot"), "allow",
                     info = name)
  }

  # YandexAdditionalBot ignores *.
  star_only <- "User-agent: *\nDisallow: /\n"
  add <- robots_evaluate_text_v1(
    star_only, "https://example.com/x", "YandexAdditionalBot",
    "yandex", "yandex"
  )$results
  expect_identical(add$url_decision, "allow")
})

# --- Byte preservation ------------------------------------------------------

test_that("Yandex keeps NUL/invalid-UTF-8 intact and raw non-ASCII inert", {
  body <- c(charToRaw("# c"), as.raw(c(0x00, 0xfe)),
            charToRaw("\nUser-agent: Yandex\nDisallow: /priv\n"))
  r <- by_eval_one(body, "Yandex", "/priv/x")
  expect_false(r$url_decision)
  expect_identical(r$matcher_input_bytes, length(body))
  expect_false(r$matcher_body_truncated)

  # Raw non-UTF-8 or raw UTF-8 rule never matches (Y4).
  bad_rule <- c(charToRaw("User-agent: Yandex\nDisallow: /"), as.raw(0xff))
  r_bad <- by_eval_one(bad_rule, "Yandex", c(charToRaw("/"), as.raw(0xff)))
  expect_true(r_bad$url_decision)
  expect_identical(r_bad$decision_source, "default_allow")

  # matcher_request_target_raw carries exact bytes including NUL.
  target <- c(charToRaw("/a"), as.raw(0x00), charToRaw("b"))
  r_t <- by_eval_one("User-agent: Yandex\nDisallow: /z", "Yandex", target)
  expect_identical(r_t$matcher_request_target_raw, target)
})

# --- Request-target extractor -----------------------------------------------

test_that("Yandex extractor preserves path/query and strips fragment", {
  cases <- c(
    "https://example.com" = "/",
    "https://example.com/a/b?k=2&a=1#frag" = "/a/b?k=2&a=1",
    "https://example.com/a//b/../c;p=1?x=%2f#h" = "/a//b/../c;p=1?x=%2f",
    "http://example.com:8080/p?q=" = "/p?q=",
    "ftp://example.com/file" = "/file"
  )
  for (i in seq_along(cases)) {
    got <- yandex_extract_request_target(names(cases)[[i]])
    expect_identical(got, unname(cases[[i]]), info = names(cases)[[i]])
  }

  # Malformed or empty inputs (no "://" boundary) signal NA.
  for (bad in c("", "no-scheme/path", "/relative/only")) {
    expect_identical(
      yandex_extract_request_target(bad), NA_character_, info = bad
    )
  }
})

# --- Adapter empty batch & parse inventory ----------------------------------

test_that("Yandex empty batch matches prototype and parse inventory is live", {
  empty <- match_yandex_v1(list(), character(), character())
  non_empty <- match_yandex_v1(
    list(charToRaw("User-agent: Yandex\nDisallow: /x\n")),
    "https://example.com/x", "Yandex"
  )
  expect_identical(nrow(empty), 0L)
  expect_named(empty, names(non_empty))

  inv <- parse_inventory_v1(
    charToRaw("User-agent: Yandex\nDisallow: /x\n"), readers = "yandex"
  )
  expect_identical(inv$readers$view_status, "complete")
  expect_identical(inv$readers$groups, "available")
  expect_identical(inv$readers$rules, "available")
  expect_identical(inv$readers$other_lines, "available")
  expect_identical(inv$readers$diagnostics, "available")
  expect_identical(nrow(inv$rules), 1L)
  expect_identical(inv$rules$type, "disallow")
  expect_identical(inv$rules$value_raw[[1L]], charToRaw("/x"))
  expect_identical(inv$rules$value_matched, "/x")
  expect_identical(inv$rules$line, 2L)
})

test_that("Yandex parse inventory covers stack breaks, BOM, CR, non-ASCII", {
  # Blank line breaks a Yandex User-agent stack (BotA gets no rules; BotB /p).
  split_body <- charToRaw(paste0(
    "User-agent: BotA\n\nUser-agent: BotB\nDisallow: /p\n"
  ))
  inv_split <- parse_inventory_v1(split_body, readers = c("google", "yandex"))
  y_groups <- inv_split$groups[inv_split$groups$reader_view == "yandex", ]
  g_groups <- inv_split$groups[inv_split$groups$reader_view == "google", ]
  expect_identical(nrow(g_groups), 1L)
  expect_identical(nrow(y_groups), 2L)
  expect_identical(y_groups$group_key, c("bota", "botb"))
  expect_identical(y_groups$line, c(1L, 3L))

  # BOM skipped without shifting line 1; bare CR and CR CR LF line numbering;
  # empty User-agent inside stack; non-ASCII raw bytes; all 4 non-access types.
  bom <- as.raw(c(0xef, 0xbb, 0xbf))
  cafe <- c(charToRaw("/caf"), as.raw(c(0xc3, 0xa9)))
  body <- c(
    bom,
    charToRaw("User-agent: Yandex\r"),
    charToRaw("User-agent:\r\r\n"),
    charToRaw("Disallow: "), cafe, charToRaw("\n"),
    charToRaw("Sitemap: https://example.com/s.xml\n"),
    charToRaw("Clean-param: ref /articles/\n"),
    charToRaw("Host: example.com\n"),
    charToRaw("Crawl-delay: 2\n"),
    charToRaw("User-agent: Yandex\nAllow: /ok\n")
  )
  inv <- parse_inventory_v1(body, readers = "yandex")
  expect_identical(inv$groups$line, c(1L, 9L))
  expect_identical(inv$rules$line, c(4L, 10L))
  expect_identical(inv$rules$value_raw[[1L]], cafe)
  expect_identical(inv$rules$value_matched[[1L]], "/caf\u00e9")
  expect_identical(
    inv$other_lines$type,
    c("sitemap", "clean_param", "host", "crawl_delay")
  )
  expect_identical(inv$other_lines$line, c(5L, 6L, 7L, 8L))
  expect_true("empty_user_agent" %in% inv$diagnostics$code)
  expect_true("unsupported_directive" %in% inv$diagnostics$code)

  # Matched rule from evaluator belongs to the selected group in the inventory.
  eval_res <- robots_evaluate_text_v1(
    body, "https://example.com/ok", "Yandex", reader = "yandex"
  )$results
  expect_identical(eval_res$url_decision, "allow")
  expect_identical(eval_res$matched_line, 10L)
  expect_true(eval_res$matched_line %in% inv$rules$line)
})
