# Reserved octets, escaped or plain, on the google, bing and yandex backends
# (ROBO-nchzlupa). Pins the code-layer cells of design/reserved-escapes.md:
# each cell there names the test_that block below that holds it. A cell is
# a decision on a one-rule body, `User-agent: *` LF `Disallow: <rule>` LF,
# with the target passed through `url_normalization = "none"` unless the
# block says otherwise, so the matcher reads the target as given.
#
# A decision string holds one letter per backend, in the order google, bing,
# yandex: `D` disallowed, `A` allowed.

re_tokens <- c(google = "Googlebot", bing = "bingbot", yandex = "Yandex")

re_skip_if_no_native_engines <- function() {
  bing <- tryCatch(robotstxtr_bing_eval_batch_, error = function(e) NULL)
  yandex <- tryCatch(robotstxtr_checked_batch_, error = function(e) NULL)
  skip_if_not(
    is.function(bing) && is.function(yandex),
    "native binding not built (pure-R install)"
  )
}

# One decision letter per target, for one backend and one rule.
re_decide <- function(rule, targets, backend, mode = "none") {
  body <- paste0("User-agent: *\nDisallow: ", rule, "\n")
  res <- robots_evaluate_text_v1(
    body, paste0("https://example.com", targets),
    robots_product_token = re_tokens[[backend]],
    robots_policy_ruleset = backend,
    matcher_backend = backend,
    source_id = "reserved-escapes-nchzlupa",
    url_normalization = mode
  )$results
  out <- c(disallow = "D", allow = "A")[res$url_decision]
  out[is.na(out)] <- res$url_decision[is.na(out)]
  unname(out)
}

# The google, bing, yandex string for one rule and one target.
re_cell <- function(rule, target, mode = "none") {
  paste(
    vapply(names(re_tokens), function(b) re_decide(rule, target, b, mode), ""),
    collapse = ""
  )
}

re_upper <- function(ch) sprintf("%%%02X", as.integer(charToRaw(ch)))
re_lower <- function(ch) ascii_lower(re_upper(ch))
re_form <- function(ch, form) {
  switch(form, raw = ch, upper = re_upper(ch), lower = re_lower(ch))
}

# The reserved set of RFC 3986 section 2.2, then `%`. Columns: the rule's
# form, then the target's (r raw, e upper-case escape). `pos` places the
# octet in the path (`/r/x<c>y`) or in a query value (`/q?k=x<c>y`).
re_grid <- utils::read.table(
  text = "
pos   ch rr  re  er  ee
path  /  DDD AAA AAA DDD
path  ?  DDD AAA AAA DDD
path  =  DDD AAA AAA DDD
path  &  DDD AAA AAA DDD
path  :  DDD AAA AAA DDD
path  ;  DDD AAA AAA DDD
path  ,  DDD AAA AAA DDD
path  +  DDD AAA AAA DDD
path  $  DDD AAA AAA DDD
path  !  DDD AAA AAA DDD
path  *  DDD DDD AAA DDD
path  '  DDD AAA AAA DDD
path  (  DDD AAA AAA DDD
path  )  DDD AAA AAA DDD
path  @  DDD AAA AAA DDD
path  #  DDD DDD AAA DDD
path  [  DDD AAA AAA DDD
path  ]  DDD AAA AAA DDD
path  %  DDD AAA AAA DDD
query /  DDD AAA AAA DDD
query ?  DDD AAA AAA DDD
query =  DDD AAA AAA DDD
query &  DDD AAA AAA DDD
query :  DDD AAA AAA DDD
query ;  DDD AAA AAA DDD
query ,  DDD AAA AAA DDD
query +  DDD AAA AAA DDD
query $  DDD AAA AAA DDD
query !  DDD AAA AAA DDD
query *  DDD DDD AAA DDD
query '  DDD AAA AAA DDD
query (  DDD AAA AAA DDD
query )  DDD AAA AAA DDD
query @  DDD AAA AAA DDD
query #  DDD DDD AAA DDD
query [  DDD AAA AAA DDD
query ]  DDD AAA AAA DDD
query %  DDD AAA AAA DDD
",
  header = TRUE, quote = "", comment.char = "", colClasses = "character"
)

re_prefix <- function(pos) if (pos == "path") "/r/x" else "/q?k=x"

test_that("raw and escaped reserved octets never meet, in path or query", {
  re_skip_if_no_native_engines()
  forms <- c(r = "raw", e = "upper")
  for (i in seq_len(nrow(re_grid))) {
    row <- re_grid[i, ]
    pre <- re_prefix(row$pos)
    for (combo in c("rr", "re", "er", "ee")) {
      sides <- forms[strsplit(combo, "", fixed = TRUE)[[1L]]]
      rule <- paste0(pre, re_form(row$ch, sides[[1L]]), "y")
      target <- paste0(pre, re_form(row$ch, sides[[2L]]), "y")
      expect_identical(
        re_cell(rule, target), row[[combo]],
        info = paste(row$pos, row$ch, combo, rule, target)
      )
    }
  }
})

test_that("hex case: google and bing upper-case the rule, yandex the target", {
  re_skip_if_no_native_engines()
  # Only the octets whose escape holds a hex letter: /?=:;,+*[]
  letters_hex <- c("/", "?", "=", ":", ";", ",", "+", "*", "[", "]")
  for (pos in c("path", "query")) {
    pre <- re_prefix(pos)
    for (ch in letters_hex) {
      info <- paste(pos, ch)
      # Rule upper, target lower: yandex upper-cases the target's escape
      # (ROBO-polznjqh).
      expect_identical(
        re_cell(paste0(pre, re_upper(ch), "y"), paste0(pre, re_lower(ch), "y")),
        "AAD", info = paste(info, "upper rule, lower target")
      )
      # Rule lower, target upper: google and bing upper-case the rule.
      expect_identical(
        re_cell(paste0(pre, re_lower(ch), "y"), paste0(pre, re_upper(ch), "y")),
        "DDA", info = paste(info, "lower rule, upper target")
      )
      # Rule lower, target lower: google and bing upper-case the rule and
      # yandex the target, so none matches (ROBO-polznjqh).
      expect_identical(
        re_cell(paste0(pre, re_lower(ch), "y"), paste0(pre, re_lower(ch), "y")),
        "AAA", info = paste(info, "lower rule, lower target")
      )
    }
  }
})

test_that("rule metacharacters and the fragment: `*`, `$`, `#`", {
  re_skip_if_no_native_engines()
  # RFC 9309 Figure 6's two rows: no backend reads %2A or %24 as the raw octet.
  expect_identical(
    re_cell("/path/file-with-a-%2A.html", "/path/file-with-a-*.html"), "AAA"
  )
  expect_identical(re_cell("/path/foo-%24", "/path/foo-$"), "AAA")
  # A raw `*` is a wildcard, so it also covers the escape.
  expect_identical(re_cell("/e/x*y", "/e/x%2Ay"), "DDD")
  # A final `$` anchors; an inner `$` is a literal.
  expect_identical(re_cell("/e/x$", "/e/x%24"), "AAA")
  expect_identical(re_cell("/e/x$y", "/e/x$y"), "DDD")
  expect_identical(re_cell("/e/x$y", "/e/x%24y"), "AAA")
  # `#` in a rule starts a comment: `/e/x#y` is the rule `/e/x`.
  expect_identical(re_cell("/e/x#y", "/e/xz"), "DDD")
  # `#` in the target starts the fragment, which no matcher reads.
  expect_identical(re_cell("/e/x$", "/e/x#y"), "DDD")
  expect_identical(re_cell("/e/x%23y", "/e/x#y"), "AAA")
  expect_identical(re_cell("/e/x%23y", "/e/x%23y"), "DDD")
})

test_that("`%` alone, malformed escapes and %00", {
  re_skip_if_no_native_engines()
  expect_identical(re_cell("/e/%$", "/e/%"), "DDD")
  expect_identical(re_cell("/e/%$", "/e/%25"), "AAA")
  expect_identical(re_cell("/e/%25$", "/e/%"), "AAA")
  expect_identical(re_cell("/e/%G1", "/e/%G1"), "DDD")
  expect_identical(re_cell("/e/%G1", "/e/%25G1"), "AAA")
  expect_identical(re_cell("/e/%25G1", "/e/%G1"), "AAA")
  expect_identical(re_cell("/e/%00", "/e/%00"), "DDD")
})

test_that("controls: %2f against %2F, %41 against A, non-ASCII by an escape", {
  re_skip_if_no_native_engines()
  expect_identical(re_cell("/e/%2f", "/e/%2F"), "DDA")
  # Yandex upper-cases the target's escape (ROBO-polznjqh).
  expect_identical(re_cell("/e/%2F", "/e/%2f"), "AAD")
  # Google and bing decode an escaped unreserved octet on neither side;
  # yandex decodes the target's and compares the rule as written (Yandex Y4,
  # ROBO-oxllshcb).
  expect_identical(re_cell("/e/%41", "/e/A"), "AAA")
  expect_identical(re_cell("/e/A", "/e/%41"), "AAD")
  expect_identical(re_cell("/e/%41", "/e/%41"), "DDA")
  # Google escapes the rule's raw non-ASCII and upper-cases its %2f; bing
  # holds a rule with U+00E9 inert, and yandex never matches a raw
  # non-ASCII rule (ROBO-spssfbdo).
  rule <- "/e/é%2f"
  expect_identical(re_cell(rule, "/e/%C3%A9%2F"), "DAA")
  expect_identical(re_cell(rule, "/e/é%2F"), "AAA")
  expect_identical(re_cell(rule, "/e/é%2f"), "AAA")
})

test_that("preprocessing: rfc3986 changes no reserved octet; whatwg one", {
  re_skip_if_no_native_engines()
  # rfc3986 (the default) leaves every reserved octet and escape as given.
  expect_identical(re_cell("/r/x;y", "/r/x%3By", "rfc3986"), "AAA")
  expect_identical(re_cell("/q?k=x%2Fy", "/q?k=x/y", "rfc3986"), "AAA")
  # whatwg escapes a raw `'` in the query (special-scheme query set), so the
  # raw target meets the escaped rule and misses the raw one.
  expect_identical(re_cell("/q?k=x%27y", "/q?k=x'y", "whatwg"), "DDD")
  expect_identical(re_cell("/q?k=x'y", "/q?k=x'y", "whatwg"), "AAA")
  # The same octet in the path is left raw.
  expect_identical(re_cell("/r/x'y", "/r/x'y", "whatwg"), "DDD")
})
