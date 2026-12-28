# Evidence: Yandex Webmaster's robots.txt analyzer, submitted bodies, crawler
# label Yandex, Disallow rules only. The accepted cases and their observation
# IDs are in inst/yandex-corpus/cases.json:
# - ydx-y4-raw-non-ascii-rules and ydx-y4-escaped-rule-control, observed
#   2026-11-24 and 2026-11-30;
# - ydx-20-literal-unicode-rules and ydx-21-escaped-unicode-rules, observed
#   2026-07-17 and 2026-11-24.
# Expected lines are written by hand from those bodies. Allow, wildcards and
# any other character are inferred from the package's Yandex backend.

skip_on_cran()

yandex_unicode_body <- function(id) {
  path <- file.path(yandex_corpus_dir(), "bodies", paste0(id, ".txt"))
  readBin(path, "raw", file.size(path))
}

yandex_unicode_decisions <- function(rule, paths, token = "Yandex",
                                     reader = "yandex") {
  body <- paste0("User-agent: ", token, "\nDisallow: ", rule, "\n")
  robots_evaluate_text_v1(
    body, paste0("https://example.com", paths), token, reader, reader
  )$results$url_decision
}

test_that("the backend matches escaped rules only, whatever the target", {
  # Raw, upper-case and lower-case spellings of one target; the first three
  # characters are measured, U+4E00 is not.
  spellings <- list(
    c("/x/п", "/x/%D0%BF", "/x/%d0%bf"),
    c("/x/é", "/x/%C3%A9", "/x/%c3%a9"),
    c("/x/\U0001F600", "/x/%F0%9F%98%80", "/x/%f0%9f%98%80"),
    c("/x/一", "/x/%E4%B8%80", "/x/%e4%b8%80")
  )
  for (s in spellings) {
    expect_identical(yandex_unicode_decisions(s[[1L]], s), rep("allow", 3L),
                     info = s[[2L]])
    expect_identical(yandex_unicode_decisions(s[[2L]], s),
                     rep("disallow", 3L), info = s[[2L]])
    expect_identical(yandex_unicode_decisions(s[[3L]], s), rep("allow", 3L),
                     info = s[[2L]])
  }
})

test_that("Google matches a raw rule against the escaped URL", {
  # Google, "How Google interprets the robots.txt specification": UTF-8 rule
  # values are compared in percent-encoded form.
  expect_identical(
    yandex_unicode_decisions("/café", "/caf%C3%A9", "Googlebot",
                             "google"),
    "disallow"
  )
})

yandex_unicode_rows <- function(body) {
  d <- robots_validate_text(body)$diagnostics
  d[d$code == "yandex_rule_inert_unicode", , drop = FALSE]
}

# The rows for one rule line after a `User-agent: Yandex` line.
yandex_unicode_line <- function(...) {
  yandex_unicode_rows(paste0("User-agent: Yandex\n", ..., "\n"))
}

test_that("canonical message: yandex_rule_inert_unicode", {
  rows <- yandex_unicode_line("Disallow: /a\u00e9b")
  expect_identical(rows$line, 2L)
  expect_identical(rows$severity, "warning")
  expect_identical(rows$directive, "disallow")
  expect_snapshot(rows$message)
})

test_that("measured raw rules warn, their controls and repairs do not", {
  y4 <- yandex_unicode_body("ydx-y4-raw-non-ascii-rules")
  p20 <- yandex_unicode_body("ydx-20-literal-unicode-rules")
  expect_identical(yandex_unicode_rows(y4)$line, c(3L, 5L))
  expect_identical(yandex_unicode_rows(p20)$line, 3:6)
  expect_identical(
    robots_validate_text(y4)$documents$encoding, "utf-8"
  )
  # Character input gives the same rows as raw input.
  text <- rawToChar(p20)
  Encoding(text) <- "UTF-8"
  expect_identical(yandex_unicode_rows(text), yandex_unicode_rows(p20))

  for (id in c("ydx-y4-escaped-rule-control",
               "ydx-21-escaped-unicode-rules")) {
    expect_identical(nrow(yandex_unicode_rows(yandex_unicode_body(id))), 0L,
                     info = id)
  }
})

test_that("each distinct character is named once, at its first byte", {
  rows <- yandex_unicode_line("Disallow: /\u043f\u00e9\u043fe\u0301\U0001F600")
  expect_match(
    rows$message,
    paste0("raw U+043F (UTF-8 D0 BF, line byte 12), ",
           "U+00E9 (UTF-8 C3 A9, line byte 14), ",
           "U+0301 (UTF-8 CC 81, line byte 19), ",
           "U+1F600 (UTF-8 F0 9F 98 80, line byte 21). "),
    fixed = TRUE
  )
  expect_match(rows$message, "(%D0%BF for U+043F)", fixed = TRUE)

  three <- yandex_unicode_line("Disallow: /\u4e00")
  expect_match(three$message, "raw U+4E00 (UTF-8 E4 B8 80, line byte 12).",
               fixed = TRUE)

  many <- intToUtf8(0x430:0x43B)
  rows <- yandex_unicode_line("Disallow: /", many)
  expect_match(rows$message, "line byte 30), and 2 more distinct characters.",
               fixed = TRUE)
  expect_no_match(rows$message, "U+043A", fixed = TRUE)
})

test_that("Allow and wildcard rules warn as inferred", {
  rows <- yandex_unicode_rows(paste0(
    "User-agent: Yandex\nAllow: /\u043f\nDisallow: *\u043f\n",
    "Disallow: /*\u043f$\n"
  ))
  expect_identical(rows$line, 2:4)
  expect_identical(rows$directive, c("allow", "disallow", "disallow"))
  expect_true(all(grepl("other characters, Allow rules and wildcards are",
                        rows$message, fixed = TRUE)))
})

test_that("the line is read with Yandex's field names and comments", {
  silent <- c(
    "Disallow: /ok # \u00e9", "# Disallow: /\u00e9", "Disalow: /\u00e9",
    "DisallowAITraining: /\u00e9", "Disallow /\u00e9",
    "Sitemap: https://example.com/\u00e9", "User-agent: \u00e9",
    "Crawl-delay: \u00e9", ": /\u00e9", "\u00e9", "\u00e9Disallow: /a",
    "Disallow:", "Disallow: # \u00e9",
    # ASCII characters the analyzer flags as suspect in rules that match.
    "Disallow: /a<b", "Disallow: /a$b",
    # The backend drops a value led by neither `/` nor `*`.
    "Disallow: caf\u00e9", "Disallow: \u00e9/"
  )
  for (line in silent) {
    expect_identical(nrow(yandex_unicode_line(line)), 0L, info = line)
  }
  for (line in c("Disallow : /\u00e9", " \tDiSaLlOw\t:\t /\u00e9 \t#x")) {
    expect_identical(yandex_unicode_line(line)$directive, "disallow",
                     info = line)
  }
  # A rule before any User-agent line, and CR line ends.
  expect_identical(
    yandex_unicode_rows("Disallow: /\u00e9\rAllow: /\r\rAllow: /\u00e9")$line,
    c(1L, 4L)
  )
})

test_that("a byte-order mark is skipped at the start of line 1 only", {
  rows <- yandex_unicode_rows(
    "\ufeffDisallow: /\u00e9\n\ufeffDisallow: /\u00e9\n"
  )
  expect_identical(rows$line, 1L)
  # The column counts the mark's three bytes.
  expect_match(rows$message, "line byte 15)", fixed = TRUE)
})

test_that("malformed values keep their encoding diagnostics only", {
  body <- c(charToRaw("User-agent: Yandex\nDisallow: /caf"), as.raw(0xe9),
            charToRaw("\nDisallow: /\u00e9"), as.raw(c(0xc3, 0x28)),
            charToRaw("\nDisallow: /\u00e9 # "), as.raw(0xff),
            charToRaw("\n"))
  report <- robots_validate_text(body)
  d <- report$diagnostics
  expect_identical(d$line[d$code == "invalid_utf8"], 2:3)
  expect_identical(d$line[d$code == "invalid_utf8_comment"], 4L)
  expect_identical(d$line[d$code == "yandex_rule_inert_unicode"], 4L)
  expect_identical(report$documents$encoding, "invalid-utf-8")
})

test_that("the line is read past a NUL and past Google's line buffer", {
  body <- c(charToRaw("User-agent: Yandex\nDisallow: /a"), as.raw(0),
            charToRaw(paste0("\u00e9\nDisallow: /", strrep("a", 16663L),
                             "\u00e9\n")))
  rows <- yandex_unicode_rows(body)
  expect_identical(rows$line, 2:3)
  nul <- grepl("NUL handling here is package behavior", rows$message,
               fixed = TRUE)
  expect_identical(nul, c(TRUE, FALSE))
  expect_identical(grepl("To match URLs", rows$message, fixed = TRUE), !nul)
})

test_that("the repair is not promised when another escape is dead", {
  dead <- c("/\u00e9%c3", "/\u00e9%3c", "/%7E\u00e9", "/%41\u00e9")
  live <- c("/\u00e9%C3", "/\u00e9%3C", "/%zz\u00e9", "/\u00e9%2")
  for (rule in dead) {
    message <- yandex_unicode_line("Disallow: ", rule)$message
    expect_match(message, "is not enough here", fixed = TRUE, info = rule)
    expect_no_match(message, "To match URLs", fixed = TRUE, info = rule)
  }
  for (rule in live) {
    expect_match(yandex_unicode_line("Disallow: ", rule)$message,
                 "To match URLs", fixed = TRUE, info = rule)
  }
  # The backend agrees: encoding the raw bytes alone revives only `live`.
  for (rule in c(dead, live)) {
    fixed <- gsub("\u00e9", "%C3%A9", rule, fixed = TRUE)
    expect_identical(
      yandex_unicode_decisions(fixed, fixed),
      if (rule %in% live) "disallow" else "allow", info = rule
    )
  }
})

test_that("the repair covers other characters URLs carry escaped", {
  expect_match(
    yandex_unicode_line("Disallow: /\u00e9 b")$message,
    "and any other character URLs carry escaped, such as a space, the same",
    fixed = TRUE
  )
  # The backend needs both: escaping the raw character alone is not enough.
  target <- "/%C3%A9%20b"
  expect_identical(yandex_unicode_decisions("/%C3%A9 b", target), "allow")
  expect_identical(yandex_unicode_decisions(target, target), "disallow")
})

test_that("the check agrees with the backend's own diagnostic", {
  lines <- c("Disallow: /\u043f", "Allow: /*\u4e00$", "Disallow : /\u00e9",
             "Disallow: caf\u00e9", "Disallow: /a # \u00e9",
             "Disallow: /%C3%A9", "Disalow: /\u00e9")
  body <- paste(c("User-agent: Yandex", lines, ""), collapse = "\n")
  found <- parse_inventory_v1(charToRaw(body), "yandex")$diagnostics
  expect_identical(found$line[found$code == "unmatchable_rule"], 2:4)
  expect_identical(yandex_unicode_rows(body)$line, 2:4)
})

# The duplicate and tie rows of rule lines after `User-agent: *`, so the first
# rule is on line 2. `r` and `e` are one rule to Google, written raw and
# escaped; the package's Yandex backend matches only `e`.
yandex_unicode_repeats <- function(...) {
  d <- robots_validate_text(
    paste0(paste(c("User-agent: *", ...), collapse = "\n"), "\n")
  )$diagnostics
  d[d$code %in% c("duplicate_rule", "disallow_tied_by_allow"), ,
    drop = FALSE]
}

test_that("a raw rule is not the earlier rule of its escaped repair", {
  r <- "Disallow: /café"
  e <- "Disallow: /caf%C3%A9"
  expect_identical(nrow(yandex_unicode_repeats(r, e)), 0L)
  # Deleting the escaped line would change the backend's decision.
  decide <- function(...) {
    robots_evaluate_text_v1(
      paste0(paste(c("User-agent: *", ...), collapse = "\n"), "\n"),
      "https://example.com/caf%C3%A9", "Yandex", "yandex", "yandex"
    )$results$url_decision
  }
  expect_identical(c(decide(r, e), decide(r)), c("disallow", "allow"))

  # Raw after raw and raw after escaped add nothing on any backend.
  for (lines in list(c(r, r), c(e, r))) {
    rows <- yandex_unicode_repeats(lines)
    expect_identical(rows$line, 3L)
    expect_match(rows$message, "line 2 already has the same Disallow",
                 fixed = TRUE)
  }
  # The second escaped line repeats the first escaped one, not the raw one.
  rows <- yandex_unicode_repeats(r, e, e)
  expect_identical(rows$line, 4L)
  expect_match(rows$message, "line 3 already has", fixed = TRUE)
})

test_that("a raw Allow does not tie an escaped Disallow", {
  raw <- "/café"
  esc <- "/caf%C3%A9"
  tie <- function(allow, disallow) {
    yandex_unicode_repeats(paste("Allow:", allow),
                           paste("Disallow:", disallow))
  }
  expect_identical(nrow(tie(raw, esc)), 0L)
  decide <- function(allow) {
    robots_evaluate_text_v1(
      paste0("User-agent: *\nAllow: ", allow, "\nDisallow: ", esc, "\n"),
      "https://example.com/caf%C3%A9", "Yandex", "yandex", "yandex"
    )$results$url_decision
  }
  expect_identical(c(decide(raw), decide(esc)), c("disallow", "allow"))

  for (pair in list(c(raw, raw), c(esc, raw), c(esc, esc))) {
    rows <- tie(pair[[1L]], pair[[2L]])
    expect_identical(rows$code, "disallow_tied_by_allow")
    expect_match(rows$message, "the Allow on line 2", fixed = TRUE)
  }
  # With both Allows, the escaped one ties the escaped Disallow.
  rows <- yandex_unicode_repeats(paste("Allow:", c(raw, esc)),
                                 paste("Disallow:", esc))
  expect_identical(rows$line, 4L)
  expect_match(rows$message, "the Allow on line 3", fixed = TRUE)
})

test_that("a raw rule does not hide that a repeat is Google's only", {
  # Google reads `Foo web` as `Foo`. The last rule repeats the escaped one
  # only through that cut; the raw one shares its whole User-agent value.
  rows <- yandex_unicode_repeats(
    "Disallow: /a", "User-agent: Foo", "Disallow: /café",
    "User-agent: Foo web", "Disallow: /caf%C3%A9",
    "User-agent: Foo", "Disallow: /caf%C3%A9"
  )
  expect_identical(rows$line, 8L)
  expect_match(rows$message, "repeats line 6 only for Google's matcher",
               fixed = TRUE)
})

# A body of `lines`, each text or raw bytes.
yandex_repeat_body <- function(lines) {
  unlist(lapply(lines, function(line) {
    c(if (is.raw(line)) line else charToRaw(line), as.raw(0x0a))
  }))
}

# The lines of its duplicate and tie rows.
yandex_repeat_lines <- function(lines) {
  d <- robots_validate_text(yandex_repeat_body(lines))$diagnostics
  d$line[d$code %in% c("duplicate_rule", "disallow_tied_by_allow")]
}

yandex_repeat_decision <- function(lines, path) {
  robots_evaluate_text_v1(
    yandex_repeat_body(lines), paste0("https://example.com", path),
    "Yandex", "yandex", "yandex"
  )$results$url_decision
}

# Pairs of rules Google reads as one, of which the package's Yandex backend
# applies only the second: list(path, first, second).
yandex_dead_first <- list(
  lower_escape = list("/%C3%A9", "Disallow: /%c3%a9", "Disallow: /%C3%A9"),
  not_utf8 = list("/caf%E9", c(charToRaw("Disallow: /caf"), as.raw(0xe9)),
                  "Disallow: /caf%E9"),
  typo = list("/x", "Disalow: /x", "Disallow: /x"),
  no_colon = list("/x", "Disallow /x", "Disallow: /x"),
  allow_no_colon = list("/x", "Allow /x", "Disallow: /x")
)

test_that("a rule Yandex ignores is not the earlier rule of one it applies", {
  ua <- "User-agent: *"
  for (name in names(yandex_dead_first)) {
    case <- yandex_dead_first[[name]]
    path <- case[[1L]]
    dead <- case[[2L]]
    live <- case[[3L]]
    # In two groups of one crawler: in one group, a lower-case escape is
    # reported by rule_lowercase_escape_twin instead.
    expect_identical(yandex_repeat_lines(list(ua, dead, ua, live)),
                     integer(), info = name)
    # Deleting the second rule would change the backend's decision.
    expect_identical(
      c(yandex_repeat_decision(list(ua, dead, ua, live), path),
        yandex_repeat_decision(list(ua, dead), path)),
      c("disallow", "allow"), info = name
    )
    if (name == "allow_no_colon") {
      # The tie stays when the backend ignores the Disallow too.
      expect_identical(yandex_repeat_lines(list(ua, dead, "Disallow /x")), 3L)
      next
    }
    # The other order, and one ignored rule after another, change nothing,
    # but Bing matches the byte that is not UTF-8 as written.
    pairs <- list(list(dead, dead), if (name != "not_utf8") list(live, dead))
    for (pair in pairs[lengths(pairs) > 0L]) {
      expect_identical(
        yandex_repeat_lines(list(ua, pair[[1L]], ua, pair[[2L]])), 4L,
        info = name
      )
      expect_identical(
        yandex_repeat_decision(list(ua, pair[[1L]], ua, pair[[2L]]), path),
        yandex_repeat_decision(list(ua, pair[[1L]]), path), info = name
      )
    }
  }
})

# The readers of any crawler whose decision for `path` deleting the last of
# `lines` changes. A `token` of NULL asks Bing as its two crawlers too, which
# obey misspelled field names no other token does.
repeat_readers <- function(lines, path, token = "examplebot") {
  decide <- function(lines) {
    vapply(c("google", "bing", "yandex", "rfc9309"), function(reader) {
      if (is.null(token)) {
        token <- c("examplebot", if (reader == "bing") {
          c("bingbot", "adidxbot")
        })
      }
      url <- rep(paste0("https://example.com", path), length(token))
      paste(robots_evaluate_text_v1(
        yandex_repeat_body(lines), url, token, reader, reader
      )$results$url_decision, collapse = " ")
    }, "")
  }
  with <- decide(lines)
  # A reader that refuses the file decides nothing ("NA") either way.
  names(with)[which(with != decide(lines[-length(lines)]))]
}

# Pairs of values Google reads as one rule: list(path, first line's key and
# separator, first value, second value, the readers that need the second).
repeat_reader_pairs <- list(
  yandex = list("/%C3%A9", ": ", "/%c3%a9", "/%C3%A9", "yandex"),
  bing = list("/%C3%A9", ": ", "/\u00e9", "/%c3%a9", "bing"),
  # Bing matches this raw character, but only as written.
  bing_as_written = list("/\u4e2d", ": ", "/%E4%B8%AD", "/\u4e2d", "bing"),
  rfc9309 = list("/%C3%A9", " ", "/\u00e9", "/\u00e9", "rfc9309"),
  bing_rfc9309 = list("/%C3%A9", " ", "/%c3%a9", "/%c3%a9",
                      c("bing", "rfc9309")),
  bing_rfc9309_unreserved = list("/%7Ebob", " ", "/%7Ebob", "/%7Ebob",
                                 c("bing", "rfc9309")),
  bing_yandex = list("/%C3%A9", ": ", "/\u00e9", "/%C3%A9",
                     c("bing", "yandex")),
  not_utf8 = list("/%E9", ": ", as.raw(c(0x2f, 0xe9)), "/%e9",
                  c("bing", "rfc9309")),
  # The byte E9 starts U+9000 (E9 80 80).
  not_utf8_as_written = list("/\u9000", ": ", "/%E9", as.raw(c(0x2f, 0xe9)),
                             "bing"),
  # Google ends the value at the NUL; Bing and Yandex read on, and no URL
  # holds a NUL.
  nul = list("/x", ": ", as.raw(c(0x2f, 0x78, 0x00, 0x79)), "/x",
             c("bing", "yandex", "rfc9309")),
  all_but_google = list("/x", " ", "/x", "/x", c("bing", "yandex", "rfc9309"))
)

test_that("a line is no repeat where another reader applies it alone", {
  ua <- "User-agent: *"
  line <- function(key, value) {
    c(charToRaw(key), if (is.raw(value)) value else charToRaw(value))
  }
  for (name in names(repeat_reader_pairs)) {
    case <- repeat_reader_pairs[[name]]
    second <- line("Disallow: ", case[[4L]])
    for (key in c("Disallow", "Allow")) {
      first <- line(paste0(key, case[[2L]]), case[[3L]])
      info <- paste(name, key)
      # In two groups of one crawler, so that no row is a twin's.
      lines <- list(ua, first, ua, second)
      expect_identical(yandex_repeat_lines(lines), integer(), info = info)
      # With an Allow first, deleting the Disallow frees the path.
      expect_identical(repeat_readers(lines, case[[1L]]), case[[5L]],
                       info = info)
    }
    # The same line again is a repeat for every reader.
    lines <- list(ua, first, ua, second, ua, second)
    expect_identical(yandex_repeat_lines(lines), 6L, info = name)
    expect_identical(repeat_readers(lines, case[[1L]]), character(),
                     info = name)
  }
})

test_that("a repeat through Google's cut keeps its Google-only row", {
  # The RFC 9309 matcher skips both `Foo` lines, so it reads line 6 in the
  # `*` group and line 2 in none. Only Google reads the typo as a rule.
  for (first in c("Disallow: /x", "Disalow: /x")) {
    d <- robots_validate_text(yandex_repeat_body(list(
      "User-agent: Foo/1.0", first, "User-agent: *", "Disallow: /y",
      "User-agent: Foo/2.0", "Disallow: /x", "Allow: /z"
    )))$diagnostics
    d <- d[d$code == "duplicate_rule", ]
    expect_identical(d$line, 6L, info = first)
    expect_match(d$message, "repeats line 2 only for Google's matcher",
                 fixed = TRUE, info = first)
  }
})

test_that("a Google-only row needs a cut value, and comes once a line", {
  # Line 5 is in no cut group, and only Google applies the typo above it.
  lines <- list("User-agent: Foo/1.0", "Disallow: /q", "User-agent: *",
                "Disalow: /x", "Disallow: /x")
  expect_identical(yandex_repeat_lines(lines), integer())
  expect_identical(repeat_readers(lines, "/x"), c("bing", "yandex", "rfc9309"))
  # Only Google applies line 4, so it has a row before the cut is looked at.
  lines <- list("User-agent: Foo/1.0", "Disalow: /x", "User-agent: Foo/2.0",
                "Disalow: /x", "Disallow: /z")
  expect_identical(yandex_repeat_lines(lines), 4L)
})

test_that("rules that differ only past Google's line cut are no repeat", {
  # Google cuts a line at 16,663 bytes; the other readers do not.
  long <- paste0("/", strrep("a", 16700L))
  others <- c("bing", "yandex", "rfc9309")
  for (key in c("Disallow: ", "Allow:    ")) {
    lines <- list("User-agent: *", paste0(key, long, "1"),
                  paste0("Disallow: ", long, "2"))
    d <- robots_validate_text(yandex_repeat_body(lines))$diagnostics
    expect_identical(d$line[d$code == "line_too_long"], 2:3, info = key)
    expect_identical(yandex_repeat_lines(lines), integer(), info = key)
    expect_identical(repeat_readers(lines, paste0(long, "2")), others,
                     info = key)
    # The same long value again repeats, or is tied by, the first.
    lines[[3L]] <- paste0("Disallow: ", long, "1")
    expect_identical(yandex_repeat_lines(lines), 3L, info = key)
    expect_identical(repeat_readers(lines, paste0(long, "1")), character(),
                     info = key)
  }
})

test_that("each reader alone keeps apart what Google's line cut joins", {
  long <- strrep("a", 16700L)
  tab <- "\v"
  # list(start of both values, the two ends, the one reader that needs the
  # second). The RFC 9309 matcher skips a value with a vertical tab, Yandex
  # and Bing ignore a raw U+00E9, Yandex any raw character, and Bing refuses
  # a file with a line over 65,536 bytes.
  cases <- list(
    list("/\u4e2d", paste0(c("b", "B"), tab), "bing", "# short"),
    list("/", paste0(c("1", "2"), tab), "yandex",
         paste0("#", strrep("x", 65536L))),
    list("/\u00e9", c("1", "2"), "rfc9309", "# short")
  )
  for (case in cases) {
    paths <- paste0(case[[1L]], long, case[[2L]])
    lines <- c(list(case[[4L]], "User-agent: *"), paste("Disallow:", paths))
    expect_identical(yandex_repeat_lines(lines), integer(), info = case[[3L]])
    expect_identical(repeat_readers(lines, paths[[2L]]), case[[3L]],
                     info = case[[3L]])
  }
})

test_that("a vertical tab or form feed Google trims keeps two rules apart", {
  for (byte in as.raw(c(0x0b, 0x0c))) {
    spaced <- c(charToRaw("Disallow: /x"), byte)
    # The NUL is in a comment, so every reader but the RFC 9309 matcher, which
    # skips the line, applies the last rule.
    nul <- c(charToRaw("Disallow: /x #"), as.raw(0x00))
    cases <- list(
      list("bingbot/2.0", "Disallow: /x", "bingbot", "bing"),
      list("YandexBot/3.0", "Disallow: /x", "YandexBot", "yandex"),
      list("*", nul, "examplebot", c("bing", "yandex"))
    )
    for (case in cases) {
      info <- paste(case[[1L]], byte)
      agent <- paste("User-agent:", case[[1L]])
      lines <- list(agent, spaced, case[[2L]])
      expect_identical(yandex_repeat_lines(lines), integer(), info = info)
      expect_identical(repeat_readers(lines, "/x", case[[3L]]), case[[4L]],
                       info = info)
      lines <- list(agent, spaced, spaced)
      expect_identical(yandex_repeat_lines(lines), 3L, info = info)
    }
  }
})

test_that("two spellings a reader treats as one are still a repeat", {
  # Bing upper-cases an escape, so both values are one rule there; Yandex
  # ignores both. The RFC 9309 matcher also reads a raw character as its
  # escapes, and Bing and Yandex ignore a raw U+00E9.
  for (case in list(c("/\u4e2d%aa", "/\u4e2d%AA", "/%E4%B8%AD%AA"),
                    c("/\u4e2d%aa", "/\u4e2d%AA", "/\u4e2d%AA"),
                    c("/%C3%A9", "/\u00e9", "/%C3%A9"))) {
    ua <- "User-agent: *"
    lines <- list(ua, paste("Disallow:", case[[1L]]), ua,
                  paste("Disallow:", case[[2L]]))
    expect_identical(yandex_repeat_lines(lines), 4L, info = case[[1L]])
    expect_identical(repeat_readers(lines, case[[3L]]), character(),
                     info = case[[1L]])
  }
})

test_that("a line only Google applies still repeats or is tied by another", {
  for (first in c("disalow: /x", "Disallow: /x", "Allow /x", "Allow: /x")) {
    lines <- list("User-agent: *", first, "disalow: /x")
    expect_identical(yandex_repeat_lines(lines), 3L, info = first)
    expect_identical(repeat_readers(lines, "/x", NULL), character(),
                     info = first)
  }
})

test_that("a misspelled rule is a repeat only where its Bing crawlers agree", {
  # robotstxtbing 0.4.0: Bingbot and AdIdxBot obey `Disalow` and `Allow /x`,
  # and not `allow /x`. list(agent, first, second, whether there is a row).
  for (case in list(
    list("*", "allow /x", "Disalow: /x", FALSE),
    list("*", "disallow /x", "Dissallow: /x", FALSE),
    list("*", "Allow /x", "Disalow: /x", TRUE),
    list("*", "Allow: /x", "Disalow: /x", TRUE),
    list("*", "Disalow: /x", "Dissallow: /x", TRUE),
    list("bingbot", "dIsalow: /x", "Disalow: /x", FALSE),
    list("bingbot", "disalow: /x", "Disalow: /x", TRUE),
    list("adidxbot", "allow /x", "Disalow: /x", FALSE),
    list("adidxbot", "Allow /x", "Dissallow: /x", TRUE),
    list("adidxbot", "Dissallow: /x", "Disalow: /x", TRUE),
    list("Foo", "Allow /x", "Disalow: /x", TRUE),
    list("Foo", "Disallow /x", "Dissallow: /x", TRUE)
  )) {
    info <- paste(unlist(case[1:3]), collapse = " | ")
    lines <- list(paste("User-agent:", case[[1L]]), case[[2L]], case[[3L]])
    expect_identical(yandex_repeat_lines(lines), if (case[[4L]]) 3L else
      integer(), info = info)
    # A line with a row changes no reader's decision, and one without does.
    expect_identical(length(repeat_readers(lines, "/x", NULL)) == 0L,
                     case[[4L]], info = info)
  }
})

test_that("a rule cut by a NUL still repeats the same rule without one", {
  nul <- c(charToRaw("Disallow: /x"), as.raw(c(0x00, 0x79)))
  lines <- list("User-agent: *", "Disallow: /x", nul)
  expect_identical(yandex_repeat_lines(lines), 3L)
  expect_identical(repeat_readers(lines, "/x"), character())
})

test_that("an Allow past Google's window ties no Disallow inside it", {
  pad <- paste0("#", strrep("x", 512000L))
  lines <- list("User-agent: *", "Allow: /x", "Disallow: /x")
  expect_identical(yandex_repeat_lines(c(lines, pad)), 3L)
  # Google alone reads the second pair as rules.
  for (pair in list(c("Disallow: /x", "Allow: /x"),
                    c("Disalow: /x", "Allow /x"))) {
    lines <- list("User-agent: *", pair[[1L]], pad, pair[[2L]])
    expect_identical(yandex_repeat_lines(lines), integer(), info = pair[[1L]])
    expect_identical(
      robots_evaluate_text_v1(
        yandex_repeat_body(lines), "https://example.com/x", "examplebot",
        "google", "google"
      )$results$url_decision, "disallow"
    )
  }
})

test_that("a file Yandex reads no group in keeps its repeat rows", {
  lines <- list("Useragent: *", "Disallow: /x", "Disallow: /x")
  expect_identical(yandex_repeat_lines(lines), 3L)
  expect_identical(yandex_repeat_decision(lines, "/x"), "allow")
})

test_that("line 1's byte-order mark and CR line ends keep the line numbers", {
  body <- c(as.raw(c(0xef, 0xbb, 0xbf)), charToRaw(paste(
    "User-agent: *", "Disalow: /x", "Disallow: /x", "Disallow: /x", "",
    sep = "\r"
  )))
  d <- robots_validate_text(body)$diagnostics
  d <- d[d$code == "duplicate_rule", ]
  expect_identical(d$line, 4L)
  expect_match(d$message, "line 3 already has", fixed = TRUE)
})

test_that("statements about one other engine still count the raw rule", {
  # The prefix-key sentence says what the line does on Google.
  states <- c(Allow = "accepted_directive_prefix_canceled",
              Disallow = "accepted_directive_prefix_redundant")
  for (key in names(states)) {
    d <- robots_validate_text(paste0(
      "User-agent: *\n", key, ": /café\nDisallowFoo: /caf%C3%A9\n"
    ))$diagnostics
    expect_identical(
      grep("^accepted_directive_prefix", d$code, value = TRUE),
      states[[key]], info = key
    )
  }
  # query_slash_encoded is about Claude-User, where the raw Allow still ties.
  slash <- function(allow) {
    d <- robots_validate_text(paste0(
      "User-agent: *\n", allow, "Disallow: /caf%C3%A9?next=/a\n"
    ))$diagnostics
    sum(d$code == "query_slash_encoded")
  }
  expect_identical(slash(""), 1L)
  expect_identical(slash("Allow: /café?next=/a\n"), 0L)
})

test_that("the Yandex and Bing checks are independent, and Google has none", {
  inert <- function(rule) {
    d <- robots_validate_text(
      paste0("User-agent: *\nDisallow: ", rule, "\n")
    )$diagnostics
    d <- d[endsWith(d$code, "_inert_unicode"), , drop = FALSE]
    expect_no_match(d$message, "Google", fixed = TRUE)
    d$code
  }
  expect_identical(inert("/\u043f"), "yandex_rule_inert_unicode")
  expect_setequal(inert("/\u00e9"), c("bing_rule_inert_unicode",
                                      "yandex_rule_inert_unicode"))
})

test_that("URL validation preserves the fetched bytes and warning", {
  bytes <- yandex_unicode_body("ydx-y4-raw-non-ascii-rules")
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = bytes)
  })
  from_url <- robots_validate_url("https://example.com/page")
  d <- from_url$diagnostics
  rows <- d[d$code == "yandex_rule_inert_unicode", , drop = FALSE]
  expect_identical(rows$line, c(3L, 5L))
  expect_identical(rows$message, yandex_unicode_rows(bytes)$message)
  expect_identical(from_url$documents$encoding, "utf-8")
})
