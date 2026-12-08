# The RFC 9309 matcher and its decision basis (ROBO-tcgppljp,
# design/rfc9309-matcher.md). Section numbers are the spec's.

# --- The wiring (spec section 9) -------------------------------------------
# Until ROBO-tcgppljp these rows were capability_unavailable, with reason
# matcher_capability_unavailable, no decision, revision
# capability-unavailable-v1 and no group selection.

test_that("every rfc9309 row that reaches matching is evaluated", {
  body <- "User-agent: *\nDisallow: /a\n"
  out <- robots_evaluate_text_v1(
    body, c("https://example.com/a", "https://example.com/b"),
    "FooBot", reader = "rfc9309"
  )$results
  expect_identical(out$matcher_status, rep("evaluated", 2L))
  expect_identical(out$reason, c("rule_disallow", "default_allow"))
  expect_identical(out$url_decision, c("disallow", "allow"))
  expect_identical(out$matcher_availability, rep("available", 2L))
  expect_identical(out$matcher_backend_revision,
                   rep(rfc9309_matcher_revision_v1(), 2L))
  expect_identical(out$group_selection, rep("exact_else_wildcard", 2L))
  expect_identical(out$group_selection_provenance,
                   rep("application_choice", 2L))
  expect_identical(out$group_selection_source,
                   rep("design/rfc9309-matcher.md#group-selection", 2L))
  expect_identical(out$group_token, rep("*", 2L))
  expect_identical(out$rfc9309_basis, rep("required", 2L))
  expect_identical(out$rfc9309_basis_points, rep(NA_character_, 2L))
  # The columns sit after group_note, before matcher_url.
  at <- match(c("group_note", "rfc9309_basis", "rfc9309_basis_points",
                "matcher_url"), names(out))
  expect_identical(diff(at), c(1L, 1L, 1L))
  # The register is published, and only for rfc9309.
  cap <- robots_engine_contract_v1()$matcher_capability
  expect_identical(cap$rfc9309$variant_points,
                   rfc9309_variant_points_table_v1())
  expect_null(cap$google$variant_points)
})

test_that("other backends carry no basis", {
  out <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /a\n", "https://example.com/a", "Googlebot",
    reader = "google"
  )$results
  expect_identical(out$rfc9309_basis, NA_character_)
  expect_identical(out$rfc9309_basis_points, NA_character_)
})

test_that("a cut fetched body is choice on parse_limit, whatever it holds", {
  # 4.3: the adapter sees only the readable prefix, shorter than the limit,
  # so the evaluator forces the basis on a row whose body was cut.
  body <- paste0("User-agent: *\nDisallow: /a\n",
                 strrep("# padding line\n", 40000L))
  local_fake_ssrfr(function(req) fake_response(200L, body = body))
  out <- robots_evaluate_url_v1(
    c("http://example.test/a", "http://example.test/b"), "FooBot",
    reader = "rfc9309", fetch_user_agent = "rfc9309-test/1.0"
  )$results
  expect_identical(out$matcher_status, rep("evaluated", 2L))
  expect_identical(out$url_decision, c("disallow", "allow"))
  expect_identical(out$rfc9309_basis, rep("choice", 2L))
  expect_identical(out$rfc9309_basis_points, rep("parse_limit", 2L))
})

test_that("a cut whose readable prefix fits the window is still choice", {
  # The cut leaves exactly 512,000 readable bytes, so the adapter sees no
  # body past its limit and computes `required`; only the evaluator's cut
  # forcing makes it `choice` on parse_limit (4.3).
  head <- "User-agent: *\nDisallow: /a\n"
  filler <- paste0(strrep("#", 512000L - nchar(head) - 1L), "\n")
  body <- paste0(head, filler, "Disallow: /b\n")
  local_fake_ssrfr(function(req) fake_response(200L, body = body))
  out <- robots_evaluate_url_v1(
    c("http://example.test/a", "http://example.test/b"), "FooBot",
    reader = "rfc9309", fetch_user_agent = "rfc9309-test/1.0",
    max_bytes = 512005L
  )$results
  expect_identical(out$matcher_input_bytes, rep(512000L, 2L))
  expect_identical(out$url_decision, c("disallow", "allow"))
  expect_identical(out$rfc9309_basis, rep("choice", 2L))
  expect_identical(out$rfc9309_basis_points, rep("parse_limit", 2L))
})

# --- Helpers -----------------------------------------------------------------

rfc_bytes <- function(...) {
  parts <- list(...)
  unlist(lapply(parts, function(p) if (is.raw(p)) p else charToRaw(p)),
         use.names = FALSE)
}

rfc_url <- function(path) {
  url <- paste0("https://example.com", path)
  Encoding(url) <- "UTF-8"
  url
}

# The answer under `p` with the given points changed, as one full
# evaluation.
rfc_answer <- function(body, path, ..., token = "FooBot") {
  x <- rfc9309_reading_p_v1()
  over <- c(...)
  x[names(over)] <- over
  ctx <- rfc9309_context_v1(body, rfc_url(path), token)
  rfc9309_evaluate_v1(ctx, x)$decision
}

rfc_row <- function(body, path, token = "FooBot") {
  rfc9309_row_v1(body, rfc_url(path), token)
}

rfc_points <- function(row) {
  if (is.na(row$basis_points)) character() else
    strsplit(row$basis_points, "; ", fixed = TRUE)[[1L]]
}

# --- The register (section 4) ------------------------------------------------

test_that("the register lists the 23 points in order, p in R in C", {
  points <- rfc9309_variant_points_v1()
  expect_named(points, c(
    "encoding", "bom", "nul", "final_line", "pattern_ws", "del_octet",
    "misspelling", "ua_value", "pre_group_rule", "wildcard_groups",
    "parse_limit", "slashless_star", "slashless_other", "inner_dollar",
    "empty_pattern", "rule_decoding", "reserved_class", "other_ascii",
    "star_unit", "path_case", "specificity", "tie", "robots_txt_query"
  ))
  for (pt in points) {
    expect_true(pt$p %in% pt$in_r, label = pt$id)
    expect_true(all(pt$in_r %in% pt$readings), label = pt$id)
  }
  # The R sets the SHOULDs cut (section 4.1's summary).
  expect_identical(points$pre_group_rule$in_r, "ignore")
  expect_identical(points$path_case$in_r, "sensitive")
  expect_identical(points$tie$in_r,
                   c("allow_all", "allow_identical", "allow_same_set"))
  expect_identical(lengths(lapply(points, `[[`, "readings"))[
    c("encoding", "nul", "pattern_ws", "ua_value", "wildcard_groups",
      "inner_dollar", "reserved_class", "specificity", "tie")
  ], c(encoding = 4L, nul = 3L, pattern_ws = 3L, ua_value = 3L,
       wildcard_groups = 3L, inner_dollar = 3L, reserved_class = 3L,
       specificity = 5L, tie = 4L))
})

# --- One test per variant point (8.1) ----------------------------------------

# Each isolating body of section 4: the answer under `p`, under the named
# other reading, and the basis the closure computes.
rfc_point_cases <- list(
  list(id = "encoding",
       body = rfc_bytes("User-agent: *\nDisallow: /caf", as.raw(0xE9), "\n"),
       path = "/caf%C3%A9", other = c(encoding = "transcode"),
       p = "allow", alt = "disallow", basis = "choice"),
  list(id = "bom",
       body = rfc_bytes(as.raw(c(0xEF, 0xBB, 0xBF)),
                        "User-agent: *\nDisallow: /a\n"),
       path = "/a", other = c(bom = "keep"),
       p = "disallow", alt = "allow", basis = "choice"),
  list(id = "nul",
       body = rfc_bytes("User-agent: *\nDisallow: /a", as.raw(0), "b\n"),
       path = "/a", other = c(nul = "truncate"),
       p = "allow", alt = "disallow", basis = "choice"),
  list(id = "final_line", body = rfc_bytes("User-agent: *\nDisallow: /a"),
       path = "/a", other = c(final_line = "drop"),
       p = "disallow", alt = "allow", basis = "choice"),
  list(id = "pattern_ws", body = rfc_bytes("User-agent: *\nDisallow: /a b\n"),
       path = "/a", other = c(pattern_ws = "cut"),
       p = "allow", alt = "disallow", basis = "choice"),
  list(id = "del_octet",
       body = rfc_bytes("User-agent: *\nDisallow: /a", as.raw(0x7F), "b\n"),
       path = "/a%7Fb", other = c(del_octet = "control"),
       p = "disallow", alt = "allow", basis = "choice"),
  list(id = "misspelling",
       body = rfc_bytes("User-agent: *\nDissallow: /a\n"),
       path = "/a", other = c(misspelling = "one_edit"),
       p = "allow", alt = "disallow", basis = "choice"),
  list(id = "ua_value",
       body = rfc_bytes("User-agent: *\nDisallow: /b\nUser-agent: FooBot/1.0",
                        "\nDisallow: /a\n"),
       path = "/a", other = c(ua_value = "opaque"),
       p = "disallow", alt = "allow", basis = "choice"),
  list(id = "pre_group_rule", body = rfc_bytes("Disallow: /a\nUser-agent: *\n"),
       path = "/a", other = c(pre_group_rule = "global"),
       p = "allow", alt = "disallow", basis = "recommended"),
  list(id = "wildcard_groups",
       body = rfc_bytes("User-agent: *\nDisallow: /a\n\nUser-agent: *\n",
                        "Disallow: /b\n"),
       path = "/b", other = c(wildcard_groups = "first"),
       p = "disallow", alt = "allow", basis = "choice"),
  list(id = "slashless_star",
       body = rfc_bytes("User-agent: *\nDisallow: *.gif\n"),
       path = "/x.gif", other = c(slashless_star = "grammar"),
       p = "disallow", alt = "allow", basis = "choice"),
  list(id = "slashless_other", body = rfc_bytes("User-agent: *\nDisallow: a\n"),
       path = "/a", other = c(slashless_other = "prefix_slash"),
       p = "allow", alt = "disallow", basis = "choice"),
  list(id = "inner_dollar", body = rfc_bytes("User-agent: *\nDisallow: /a$b\n"),
       path = "/a$b", other = c(inner_dollar = "literal"),
       p = "allow", alt = "disallow", basis = "choice"),
  list(id = "empty_pattern", body = rfc_bytes("User-agent: *\nDisallow:\n"),
       path = "/a", other = c(empty_pattern = "all"),
       p = "allow", alt = "disallow", basis = "choice"),
  list(id = "rule_decoding",
       body = rfc_bytes("User-agent: *\nDisallow: /%7Ea\n"),
       path = "/~a", other = c(rule_decoding = "as_written"),
       p = "disallow", alt = "allow", basis = "choice"),
  list(id = "reserved_class",
       body = rfc_bytes("User-agent: *\nDisallow: /a;b\n"),
       path = "/a%3Bb", other = c(reserved_class = "figure4_data"),
       p = "allow", alt = "disallow", basis = "choice"),
  list(id = "other_ascii",
       body = rfc_bytes("User-agent: *\nDisallow: /a%5Cb\n"),
       path = "/a\\b", other = c(other_ascii = "distinct"),
       p = "disallow", alt = "allow", basis = "choice"),
  list(id = "star_unit", body = rfc_bytes("User-agent: *\nDisallow: /a*3Cb\n"),
       path = "/a%3Cb", other = c(star_unit = "unit"),
       p = "disallow", alt = "allow", basis = "choice"),
  list(id = "path_case", body = rfc_bytes("User-agent: *\nDisallow: /A\n"),
       path = "/a", other = c(path_case = "insensitive"),
       p = "allow", alt = "disallow", basis = "recommended"),
  list(id = "specificity",
       body = rfc_bytes("User-agent: *\nAllow: /a*z\nDisallow: /abc\n"),
       path = "/abcz", other = c(specificity = "matched"),
       p = "disallow", alt = "allow", basis = "choice"),
  list(id = "tie",
       body = rfc_bytes("User-agent: *\nDisallow: /a*\nAllow: /a$\n"),
       path = "/a", other = c(tie = "allow_identical"),
       p = "allow", alt = "disallow", basis = "choice"),
  list(id = "robots_txt_query",
       body = rfc_bytes("User-agent: *\nDisallow: /\n"),
       path = "/robots.txt?x=1", other = c(robots_txt_query = "any_query"),
       p = "disallow", alt = "allow", basis = "choice")
)

for (case in rfc_point_cases) {
  test_that(sprintf("variant point %s moves its isolating body", case$id), {
    expect_identical(rfc_answer(case$body, case$path), case$p)
    expect_identical(rfc_answer(case$body, case$path, case$other), case$alt)
    row <- rfc_row(case$body, case$path)
    expect_identical(row$p$decision, case$p)
    expect_identical(row$basis, case$basis)
    expect_true(case$id %in% rfc_points(row))
  })
}

test_that("parse_limit: p reads 512,000 bytes, a larger limit reads more", {
  # 512,000 bytes of comment lines, then the group (4.3).
  filler <- rep(charToRaw("#\n"), 256000L)
  body <- rfc_bytes(filler, "User-agent: *\nDisallow: /a\n")
  row <- rfc_row(body, "/a")
  expect_identical(row$p$decision, "allow")
  expect_identical(row$basis, "choice")
  expect_identical(row$basis_points, "parse_limit")
  expect_true(row$truncated)
  expect_identical(row$input_bytes, 512000L)
  # No limit (a larger one) reads the group.
  ctx <- rfc9309_context_v1(body, rfc_url("/a"), "FooBot")
  ctx$body <- body
  expect_identical(
    rfc9309_evaluate_v1(ctx, rfc9309_reading_p_v1())$decision, "disallow"
  )
})

test_that("parse_limit: a cut inside a rule is counted, conservatively", {
  # The cut kept inside `Disallow: /abcdef` would read `Disallow: /a`, which
  # blocks /a where every line-end cutoff allows it (4.3).
  filler <- rep(charToRaw("#\n"), 256000L)
  body <- rfc_bytes(filler, "User-agent: *\nDisallow: /abcdef\n")
  row <- rfc_row(body, "/a")
  expect_identical(row$p$decision, "allow")
  expect_identical(row$basis, "choice")
  expect_true("parse_limit" %in% rfc_points(row))
})

test_that("a second reading of a point moves its body too", {
  # reserved_class: the query case, under both figure4 readings.
  body <- rfc_bytes("User-agent: *\nDisallow: /a?x=%2Fb\n")
  expect_identical(rfc_answer(body, "/a?x=/b"), "allow")
  expect_identical(
    rfc_answer(body, "/a?x=/b", c(reserved_class = "figure4_data")),
    "disallow"
  )
  expect_identical(
    rfc_answer(body, "/a?x=/b", c(reserved_class = "figure4_delimiter")),
    "disallow"
  )
  body <- rfc_bytes("User-agent: *\nDisallow: /a;b\n")
  expect_identical(
    rfc_answer(body, "/a%3Bb", c(reserved_class = "figure4_delimiter")),
    "allow"
  )
  # A raw reserved octet in the target alone fires the trigger (4.5).
  row <- rfc_row(rfc_bytes("User-agent: *\nDisallow: /a*3Ab\n"), "/a:b")
  expect_identical(row$p$decision, "allow")
  expect_identical(row$basis, "choice")
  # tie: identical rules are `recommended`, only disallow_all moves them.
  row <- rfc_row(rfc_bytes("User-agent: *\nAllow: /a\nDisallow: /a\n"), "/a")
  expect_identical(row$p$decision, "allow")
  expect_identical(row$basis, "recommended")
  # nul: strip joins the octets the file kept apart.
  body <- rfc_bytes("User-agent: *\nDisallow: /a", as.raw(0), "b\n")
  expect_identical(rfc_answer(body, "/ab", c(nul = "strip")), "disallow")
  # encoding: keep compares the invalid octet as %E9.
  body <- rfc_bytes("User-agent: *\nDisallow: /caf", as.raw(0xE9), "\n")
  expect_identical(rfc_answer(body, "/caf%E9", c(encoding = "keep")),
                   "disallow")
  # ua_value: prefix reads FooBot/1.0 as FooBot.
  body <- rfc_bytes("User-agent: FooBot/1.0\nDisallow: /a\n")
  expect_identical(rfc_answer(body, "/a", c(ua_value = "prefix")), "disallow")
  expect_identical(rfc_answer(body, "/a"), "allow")
})

# --- The interactions of 2.4 and section 4 -----------------------------------

test_that("the closure catches path_case with specificity and tie (2.4)", {
  body <- rfc_bytes("User-agent: *\nAllow: /a\nDisallow: /A\n")
  row <- rfc_row(body, "/a")
  expect_identical(row$p$decision, "allow")
  expect_identical(row$basis, "recommended")
  expect_true(all(c("path_case", "specificity", "tie") %in% row$closed))
  expect_identical(
    rfc_answer(body, "/a", c(path_case = "insensitive", tie = "disallow_all")),
    "disallow"
  )
})

test_that("the evaluation ceiling stops the closure: choice, closure_limit", {
  # 2.4's amendment: under p only path_case fires (2 evaluations); its
  # round adds specificity and tie, 2 x 5 x 4 = 40 combinations, past a
  # ceiling of 8, so the closure stops before evaluating them.
  body <- rfc_bytes("User-agent: *\nAllow: /a\nDisallow: /A\n")
  row <- rfc9309_row_v1(body, rfc_url("/a"), "FooBot", ceiling = 8)
  expect_identical(row$p$decision, "allow")
  expect_identical(row$basis, "choice")
  expect_identical(row$basis_points,
                   "path_case; specificity; tie; closure_limit")
  # At the default ceiling the same row finishes: recommended.
  expect_identical(rfc_row(body, "/a")$basis, "recommended")
  # Past the ceiling from p's own triggers: nothing beyond p is evaluated.
  row <- rfc9309_row_v1(body, rfc_url("/a"), "FooBot", ceiling = 1)
  expect_identical(row$basis_points, "path_case; closure_limit")
  # The marker stays last when a body past the limit adds parse_limit.
  expect_identical(
    rfc9309_with_parse_limit_v1("path_case; closure_limit"),
    "parse_limit; path_case; closure_limit"
  )
})

test_that("the ceiling: exactly C evaluations finish, C - 1 stop; C is 512", {
  # The same row's closure is path_case x specificity x tie = 40
  # combinations: a ceiling of 40 lets it finish, 39 does not.
  body <- rfc_bytes("User-agent: *\nAllow: /a\nDisallow: /A\n")
  row <- rfc9309_row_v1(body, rfc_url("/a"), "FooBot", ceiling = 40)
  expect_identical(row$basis, "recommended")
  expect_identical(row$basis_points, "path_case; tie")
  row <- rfc9309_row_v1(body, rfc_url("/a"), "FooBot", ceiling = 39)
  expect_identical(row$basis_points,
                   "path_case; specificity; tie; closure_limit")
  expect_identical(rfc9309_closure_ceiling_v1(), 512L)
})

test_that("a stopped row lists its points in register order", {
  # Under p misspelling, specificity and tie fire; the first round's
  # `one_edit` reads `User-agnet` as a second `*` group, so it discovers
  # wildcard_groups, which the register lists before specificity. The next
  # round (2 x 3 x 5 x 4 = 120) is past a ceiling of 40.
  body <- rfc_bytes("User-agent: *\nDisallow: /a\nUser-agnet: *\nAllow: /a\n")
  row <- rfc9309_row_v1(body, rfc_url("/a"), "FooBot", ceiling = 40)
  expect_identical(
    row$basis_points,
    "misspelling; wildcard_groups; specificity; tie; closure_limit"
  )
})

test_that("the WordPress default robots.txt evaluates in well under a second", {
  # The review measured 1.5 to 4.5 s a URL before the ceiling and the
  # shared caches; it now takes about 0.05 s through the facade.
  body <- paste0("User-agent: *\nDisallow: /wp-admin/\n",
                 "Allow: /wp-admin/admin-ajax.php\n\n",
                 "Sitemap: https://example.com/wp-sitemap.xml\n")
  urls <- c("https://example.com/wp-admin/admin-ajax.php",
            "https://example.com/wp-admin/x?a=1")
  results <- robots_evaluate_text_v1(body, urls, "FooBot",
                                     reader = "rfc9309")$results
  expect_identical(nrow(results), length(urls))
  skip_timing_tier()
  times <- timing_best(eval = function() {
    robots_evaluate_text_v1(body, urls, "FooBot", reader = "rfc9309")
  }, runs = 3L)
  expect_lt(times[["eval"]] / length(urls), 0.5)
})

test_that("path_case and tie together disallow what neither does alone", {
  body <- rfc_bytes("User-agent: *\nDisallow: /A*\nAllow: /a$\n")
  expect_identical(rfc_answer(body, "/a", c(path_case = "insensitive")),
                   "allow")
  expect_identical(rfc_answer(body, "/a", c(tie = "allow_identical")),
                   "allow")
  expect_identical(
    rfc_answer(body, "/a",
               c(path_case = "insensitive", tie = "allow_identical")),
    "disallow"
  )
  row <- rfc_row(body, "/a")
  expect_identical(row$basis, "recommended")
  expect_true(all(c("path_case", "tie") %in% rfc_points(row)))
})

test_that("path_case fires when folding changes the tie keys (2.4)", {
  # Both rules match /xX with the same counts under either case; folding
  # makes their spellings identical, which allow_identical reads.
  body <- rfc_bytes("User-agent: *\nAllow: /*x*\nDisallow: /*X*\n")
  expect_identical(rfc_answer(body, "/xX", c(tie = "allow_identical")),
                   "disallow")
  expect_identical(
    rfc_answer(body, "/xX",
               c(tie = "allow_identical", path_case = "insensitive")),
    "allow"
  )
  row <- rfc_row(body, "/xX")
  expect_true("path_case" %in% row$closed)
  expect_true("path_case" %in% rfc_points(row))
})

test_that("path_case fires when folding changes only the same-set keys", {
  # `/*x*` and `/*X` count the same under either case and their spellings
  # differ under both; only their same-set forms (`/*x`, `/*X`) fold equal.
  body <- rfc_bytes("User-agent: *\nAllow: /*x*\nDisallow: /*X\n")
  ctx <- rfc9309_context_v1(body, rfc_url("/xX"), "FooBot")
  expect_true(
    rfc9309_evaluate_v1(ctx, rfc9309_reading_p_v1())$triggers[["path_case"]]
  )
  expect_identical(rfc_answer(body, "/xX", c(tie = "allow_same_set")),
                   "disallow")
  expect_identical(
    rfc_answer(body, "/xX",
               c(tie = "allow_same_set", path_case = "insensitive")),
    "allow"
  )
  expect_true("path_case" %in% rfc_points(rfc_row(body, "/xX")))
})

test_that("path_case fires when folding changes only the identical keys", {
  # No real pair of rules does this: keys that fold equal give same-set
  # forms that fold equal, so the same-set forms must already be equal,
  # which only a cut after an inner `$` does, and such a rule never matches.
  # The loop is pinned on matches built by hand.
  counts <- c(canonical_literal = 1)
  match <- function(type, sensitive) {
    list(type = type, sensitive = counts, insensitive = counts,
         keys_sensitive = list(identical = sensitive, same_set = "s"),
         keys_insensitive = list(identical = "a", same_set = "s"))
  }
  expect_true(rfc9309_fold_moves_ties_v1(
    list(match("allow", "A"), match("disallow", "a"))
  ))
  expect_false(rfc9309_fold_moves_ties_v1(
    list(match("allow", "a"), match("disallow", "a"))
  ))
})

test_that("other_ascii moves specificity: `/<**` against `/*a`", {
  body <- rfc_bytes("User-agent: *\nAllow: /<**\nDisallow: /*a\n")
  expect_identical(rfc_answer(body, "/<ab"), "allow")
  expect_identical(
    rfc_answer(body, "/<ab",
               c(other_ascii = "distinct", tie = "allow_identical")),
    "disallow"
  )
  row <- rfc_row(body, "/<ab")
  expect_identical(row$basis, "choice")
  expect_true("other_ascii" %in% rfc_points(row))
})

# --- Fixed points (4.7): one reading, so they do not move --------------------

rfc_fixed_cases <- list(
  list("CR alone ends a line", "User-agent: *\rDisallow: /a\r", "/a",
       "disallow"),
  list("CRLF ends a line", "User-agent: *\r\nDisallow: /a\r\n", "/a",
       "disallow"),
  list("white space around the colon", "  User-agent :  *\n Disallow : /a  \n",
       "/a", "disallow"),
  list("`#` ends the pattern", "User-agent: *\nDisallow: /a#b\n", "/ab",
       "disallow"),
  list("blank lines in a group", "User-agent: FooBot\n\nDisallow: /a\n", "/a",
       "disallow"),
  list("User-agent after a rule starts a group",
       "User-agent: FooBot\nDisallow: /a\nUser-agent: BarBot\nDisallow: /b\n",
       "/b", "allow"),
  list("an unknown record keeps the state",
       "User-agent: FooBot\nCrawl-delay: 5\nUser-agent: BarBot\nDisallow: /x\n",
       "/x", "disallow"),
  list("Sitemap does not end a group",
       "User-agent: FooBot\nSitemap: https://example.com/s.xml\nDisallow: /x\n",
       "/x", "disallow"),
  list("other malformed lines are skipped",
       "User-agent: *\nthis is no record\nDisallow: /a\n", "/a", "disallow"),
  list("token case", "User-agent: foobot\nDisallow: /a\n", "/a", "disallow"),
  list("whole-token equality", "User-agent: FooBotX\nDisallow: /a\n", "/a",
       "allow"),
  list("the token's groups merge",
       "User-agent: FooBot\nDisallow: /a\n\nUser-agent: FooBot\nDisallow: /b\n",
       "/b", "disallow"),
  list("`*` is not added to the token's groups",
       "User-agent: *\nDisallow: /a\nUser-agent: FooBot\nDisallow: /b\n", "/a",
       "allow"),
  list("no group", "", "/a", "allow"),
  list("a comment-only body", "# nothing\n", "/a", "allow"),
  list("an empty group", "User-agent: FooBot\n", "/a", "allow"),
  list("no match", "User-agent: *\nDisallow: /b\n", "/a", "allow"),
  list("`**` is `*`", "User-agent: *\nDisallow: /a**b\n", "/axxb", "disallow"),
  list("a final `$`", "User-agent: *\nDisallow: /*.gif$\n", "/x.gif?y",
       "allow"),
  list("the query takes part", "User-agent: *\nDisallow: /p?x\n", "/p?x=1",
       "disallow"),
  list("non-ASCII octets are encoded", "User-agent: *\nDisallow: /café\n",
       "/caf%C3%A9", "disallow"),
  list("`%2F` is not `/` in the path", "User-agent: *\nDisallow: /a%2Fb\n",
       "/a/b", "allow"),
  list("hex case", "User-agent: *\nDisallow: /a%3cb\n", "/a%3Cb", "disallow"),
  list("keyword case", "USER-AGENT: *\nDISALLOW: /a\n", "/a", "disallow"),
  list("duplicate rules", "User-agent: *\nDisallow: /a\nDisallow: /a\n", "/a",
       "disallow"),
  list("the /robots.txt URI is allowed", "User-agent: *\nDisallow: /\n",
       "/robots.txt", "allow")
)

for (case in rfc_fixed_cases) {
  test_that(sprintf("fixed point: %s", case[[1L]]), {
    row <- rfc_row(rfc_bytes(case[[2L]]), case[[3L]])
    expect_identical(row$p$decision, case[[4L]])
    expect_identical(row$basis, "required")
    expect_true(is.na(row$basis_points))
  })
}

test_that("a U+FEFF after byte 0 is text under every reading (4.7)", {
  body <- rfc_bytes("User-agent: *\n", as.raw(c(0xEF, 0xBB, 0xBF)),
                    "Disallow: /a\n")
  row <- rfc_row(body, "/a")
  expect_identical(row$p$decision, "allow")
  expect_identical(row$basis, "required")
})

test_that("`%2A` and `%24` in a rule are literals, never operators", {
  body <- rfc_bytes("User-agent: *\nDisallow: /a%2A\n")
  expect_identical(rfc_answer(body, "/axyz"), "allow")
  expect_identical(rfc_answer(body, "/a%2A"), "disallow")
})

test_that("the three examples of 3.2 mean what they say, required", {
  cases <- list(
    c("Disallow: /*&sort=", "/shop?a=1&sort=price"),
    c("Disallow: /*/private", "/s?next=/private"),
    c("Disallow: /*?c", "/a?b?c")
  )
  for (case in cases) {
    row <- rfc_row(rfc_bytes("User-agent: *\n", case[[1L]], "\n"), case[[2L]])
    expect_identical(row$p$decision, "disallow", label = case[[1L]])
    expect_identical(row$basis, "required", label = case[[1L]])
  }
})

test_that("RFC 9309 section 5.2's example, with its URI corrected", {
  # Section 1: the example's URI is misspelled; this pins it corrected to
  # /example/page/disallowed.gif.
  body <- rfc_bytes(
    "User-agent: *\nAllow: /example/page/\n",
    "Disallow: /example/page/disallowed.gif\n"
  )
  expect_identical(rfc_answer(body, "/example/page/disallowed.gif"),
                   "disallow")
  expect_identical(rfc_answer(body, "/example/page/allowed.gif"), "allow")
})

# --- Pending ROBO-yzkpvkfg (live probes): Figure 6 and the lone `%` --------

test_that("pending ROBO-yzkpvkfg: Figure 6, a raw `*` or `$` as %2A or %24", {
  # Figure 6 (3.2): no vendored backend follows it; rfc9309_figure6_form_v1()
  # is the only place this lives.
  body <- rfc_bytes("User-agent: *\nDisallow: /path/file-with-a-%2A.html\n")
  expect_identical(rfc_answer(body, "/path/file-with-a-*.html"), "disallow")
  body <- rfc_bytes("User-agent: *\nDisallow: /path/foo-%24\n")
  expect_identical(rfc_answer(body, "/path/foo-$"), "disallow")
})

test_that("pending ROBO-yzkpvkfg: a lone `%` is `%25` under other_ascii p", {
  # The lone `%` (4.5): every vendored backend keeps it literal;
  # rfc9309_lone_percent_form_v1() is the only place this lives.
  body <- rfc_bytes("User-agent: *\nDisallow: /e/%$\n")
  expect_identical(rfc_answer(body, "/e/%25"), "disallow")
  expect_identical(rfc_answer(body, "/e/%"), "disallow")
  expect_identical(rfc_answer(body, "/e/%25", c(other_ascii = "distinct")),
                   "allow")
})

# --- Edge inputs (the proof plan's fifth point) ------------------------------

test_that("edge inputs: empty, comment-only, oversized, `%G1`", {
  for (body in list(raw(0), rfc_bytes("# a\n# b\n"), rfc_bytes("\n\n"))) {
    row <- rfc_row(body, "/a")
    expect_identical(row$p$decision, "allow")
    expect_identical(row$basis, "required")
  }
  # Oversized: the rule inside the window still decides, as `choice`.
  big <- rfc_bytes("User-agent: *\nDisallow: /a\n",
                   rep(charToRaw("#\n"), 260000L))
  row <- rfc_row(big, "/a")
  expect_identical(row$p$decision, "disallow")
  expect_identical(row$basis, "choice")
  expect_true(row$truncated)
  expect_lte(row$input_bytes, 512000L)
  # A `%` with no two hex digits is an other-ASCII octet.
  body <- rfc_bytes("User-agent: *\nDisallow: /a%G1\n")
  expect_identical(rfc_answer(body, "/a%25G1"), "disallow")
  expect_identical(rfc_answer(body, "/a%G1"), "disallow")
  row <- rfc_row(body, "/a%25G1")
  expect_identical(row$basis, "choice")
  expect_true("other_ascii" %in% rfc_points(row))
})

test_that("the adapter reports the deciding rule, as written", {
  body <- rfc_bytes("User-agent: *\nAllow: /a/b  # c\nDisallow: /a\n")
  out <- match_rfc9309_v1(list(body, body, body),
                          rfc_url(c("/a/b", "/a/c", "/robots.txt")), "FooBot")
  expect_identical(out$url_decision, c("allow", "disallow", "allow"))
  expect_identical(
    out$reason, c("rule_allow", "rule_disallow", "robots_txt_implicit_allow")
  )
  expect_identical(out$matched_line, c(2L, 3L, NA))
  expect_identical(out$matched_rule_type, c("allow", "disallow", "none"))
  expect_identical(out$matched_rule_value, c("/a/b", "/a", NA))
  expect_identical(out$matched_rule_value_raw,
                   list(charToRaw("/a/b"), charToRaw("/a"), NULL))
  expect_identical(out$group_token, rep("*", 3L))
  expect_identical(out$rfc9309_basis, rep("required", 3L))
  expect_identical(out$matcher_input_bytes, rep(length(body), 3L))
  expect_identical(out$matcher_body_truncated, rep(FALSE, 3L))
  # No group applies: group_token NA; the token's own group: the token.
  out <- match_rfc9309_v1(
    list(rfc_bytes("User-agent: BarBot\nDisallow: /\n"),
         rfc_bytes("User-agent: foobot\nDisallow: /\n")),
    rfc_url("/a"), "FooBot"
  )
  expect_identical(out$group_token, c(NA, "FooBot"))
  expect_identical(out$reason, c("default_allow", "rule_disallow"))
})

test_that("an empty rule never decides under p", {
  out <- match_rfc9309_v1(list(rfc_bytes("User-agent: *\nDisallow:\n")),
                          rfc_url("/a"), "FooBot")
  expect_identical(out$reason, "default_allow")
  expect_identical(out$matched_rule_type, "none")
})

test_that("the matcher reads bytes the same in a C locale", {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  body <- rfc_bytes("User-agent: *\nDisallow: /café\n")
  want <- rfc_row(body, "/caf%C3%A9")
  Sys.setlocale("LC_CTYPE", "C")
  got <- rfc_row(body, "/caf%C3%A9")
  expect_identical(got$p$decision, want$p$decision)
  expect_identical(got$basis, want$basis)
})

# --- Targeted pins of the helpers --------------------------------------------
# One assertion per helper branch that the tests above leave uncaught. Where
# a branch gives the same answer on every real input (the uniqueness rule for
# `near`, Figure 6 for a rule's data `$`, the wide byte-order marks, which are
# invalid UTF-8 anyway), a mock pins the routing that an amendment relies on.

test_that("misspelling: an adjacent swap of letters is one edit", {
  body <- rfc_bytes("User-agent: *\nDsiallow: /a\n")
  expect_identical(rfc_answer(body, "/a", c(misspelling = "one_edit")),
                   "disallow")
})

test_that("misspelling: a swap that moves the hyphen is no edit (4.2)", {
  # `Usera-gent` swaps `a` and `-`: not two letters, so FooBot gets no
  # group and the `*` group disallows.
  body <- rfc_bytes("User-agent: *\nDisallow: /x\nUsera-gent: FooBot\n",
                    "Allow: /\n")
  expect_identical(rfc_answer(body, "/x", c(misspelling = "one_edit")),
                   "disallow")
})

test_that("the select stage is cached per token", {
  # One batch, one body context, two tokens: each gets its own group.
  body <- rfc_bytes("User-agent: FooBot\nDisallow: /\n\n",
                    "User-agent: *\nAllow: /\n")
  out <- match_rfc9309_v1(list(body, body), rfc_url("/a"),
                          c("FooBot", "BarBot"))
  expect_identical(out$url_decision, c("disallow", "allow"))
})

test_that("the rule match cache keys the length as written", {
  # `ab` under prefix_slash is the pattern `/ab`, as `Allow: /ab` is; as
  # written it is 2 octets to the allow's 3, so the allow is longer and
  # wins even under disallow_all.
  body <- rfc_bytes("User-agent: *\nDisallow: ab\nAllow: /ab\n")
  expect_identical(
    rfc_answer(body, "/ab", c(slashless_other = "prefix_slash",
                              specificity = "as_written",
                              tie = "disallow_all")),
    "allow"
  )
})

test_that("a body's shared cache holds its body stages only", {
  # The line, group and select stages are the body's; every stage that
  # reads the target lives in the row's cache, dropped with the row. So the
  # shared cache stops growing after the first row of a token.
  body <- rfc_bytes(
    "User-agent: *\nDisallow: /cart\nDisallow: /checkout\n",
    "Disallow: /*?sort=\nAllow: /*?page=\nDisallow: /search\n",
    "Disallow: /Account\nAllow: /account/login\n\n",
    "User-agent: Googlebot\nDisallow: /tmp\n\n",
    "User-agent: *\nDisallow: /private\n"
  )
  shared <- rfc9309_body_context_v1(body)
  paths <- sprintf(c("/Search/%d", "/cart/%d?sort=a", "/p/%d?page=2",
                     "/account/login%d", "/x%d"), rep(1:40, each = 5L))
  first <- rfc9309_row_v1(body, rfc_url(paths[[1L]]), "FooBot", shared)
  entries <- ls(shared$cache, all.names = TRUE)
  rows <- lapply(paths[-1L], function(p) {
    rfc9309_row_v1(body, rfc_url(p), "FooBot", shared)
  })
  expect_identical(ls(shared$cache, all.names = TRUE), entries)
  expect_true(all(grepl("^(lines|pre|groups|select):", entries)))
  # Rows sharing the cache decide as rows on their own.
  alone <- rfc9309_row_v1(body, rfc_url(paths[[2L]]), "FooBot")
  expect_identical(rows[[1L]]$p$decision, alone$p$decision)
  expect_identical(rows[[1L]]$basis_points, alone$basis_points)
  expect_identical(first$p$decision, "allow")
  expect_identical(rows[[1L]]$p$decision, "disallow")
  # The row's own keys name neither its token nor its target: an
  # environment's names are symbols, which R never frees.
  ctx <- rfc9309_context_v1(body, rfc_url("/cart/123?sort=a"), "FooBot")
  invisible(rfc9309_evaluate_v1(ctx, rfc9309_reading_p_v1()))
  own <- ls(ctx$row_cache, all.names = TRUE)
  expect_gt(length(own), 0L)
  expect_false(any(grepl("FooBot", own, fixed = TRUE)))
  target <- paste(as.integer(charToRaw("/cart/123?sort=a")), collapse = " ")
  expect_false(any(grepl(target, own, fixed = TRUE)))
})

test_that("misspelling: only an edit of ASCII letters counts (4.2)", {
  expect_false(rfc9309_one_edit_v1("useragent", "user-agent"))
  expect_false(rfc9309_one_edit_v1("allow-", "allow"))
  expect_false(rfc9309_one_edit_v1("user-agentx", "user-agent-"))
  expect_true(rfc9309_one_edit_v1("user-agnet", "user-agent"))
  # The hyphen stays put: `Useragent` names no key, so FooBot gets no group
  # of its own and the `*` group's longer rule disallows.
  body <- rfc_bytes("User-agent: *\nDisallow: /x\nUseragent: FooBot\n",
                    "Allow: /\n")
  expect_identical(rfc_answer(body, "/x", c(misspelling = "one_edit")),
                   "disallow")
  row <- rfc_row(body, "/x")
  expect_identical(row$p$decision, "disallow")
  expect_false("misspelling" %in% row$closed)
  # `Allow-` is not `Allow`, and `User agent` is no key at all.
  body <- rfc_bytes("User-agent: *\nAllow-: /x\nDisallow: /x\n")
  expect_identical(rfc_answer(body, "/x", c(misspelling = "one_edit")),
                   "disallow")
  body <- rfc_bytes("User-agent: *\nDisallow: /x\nUser agent: FooBot\n",
                    "Allow: /\n")
  expect_identical(rfc_answer(body, "/x", c(misspelling = "one_edit")),
                   "disallow")
})

test_that("misspelling: a key one edit from two defined keys names neither", {
  local_mocked_bindings(rfc9309_defined_keys_v1 = function() {
    c("allow", "alloy")
  })
  kind <- rfc9309_key_kind_v1("allox")
  expect_identical(kind$near, NA_character_)
  expect_true(kind$any_near)
})

test_that("the request target drops the fragment", {
  body <- rfc_bytes("User-agent: *\nDisallow: /a$\n")
  expect_identical(rfc_answer(body, "/a#frag"), "disallow")
})

test_that("reserved_class: the target's first raw `?` stays a delimiter", {
  # Under figure4_data an escaped `?` in a rule is data, `%3F`, while the
  # target's raw `?` separates path and query and stays `?`.
  body <- rfc_bytes("User-agent: *\nDisallow: /a%3Fx\n")
  expect_identical(
    rfc_answer(body, "/a?x", c(reserved_class = "figure4_data")), "allow"
  )
})

test_that("tie: allow_same_set compares the same-set normal form", {
  # `/a*` and `/a` match the same targets; their spellings differ.
  body <- rfc_bytes("User-agent: *\nDisallow: /a*\nAllow: /a\n")
  expect_identical(rfc_answer(body, "/ab", c(tie = "allow_same_set")),
                   "allow")
  expect_identical(rfc_answer(body, "/ab", c(tie = "allow_identical")),
                   "disallow")
})

test_that("tie: `X*$` is the same set as `X`", {
  body <- rfc_bytes("User-agent: *\nAllow: /a*$\nDisallow: /a\n")
  expect_identical(rfc_answer(body, "/ab", c(tie = "allow_same_set")),
                   "allow")
})

test_that("specificity: as_written counts the octets the file holds", {
  # `ab` is two octets as written; prefix_slash's `/` is not among them,
  # so it ties with `/a` and the tie allows (4.6).
  body <- rfc_bytes("User-agent: *\nDisallow: ab\nAllow: /a\n")
  expect_identical(
    rfc_answer(body, "/ab", c(slashless_other = "prefix_slash",
                              specificity = "as_written")),
    "allow"
  )
})

test_that("pending ROBO-yzkpvkfg: a rule's data `$` goes through Figure 6", {
  local_mocked_bindings(rfc9309_figure6_form_v1 = function(v) "<fig6>")
  expect_identical(
    rfc9309_unit_form_v1(4L, 0x24L, "rule", "path", rfc9309_reading_p_v1()),
    "<fig6>"
  )
})

test_that("inner_dollar: several `$`, the last one final, fire the trigger", {
  body <- rfc_bytes("User-agent: *\nDisallow: /a$b$\n")
  row <- rfc_row(body, "/a$b")
  expect_identical(row$p$decision, "allow")
  expect_identical(row$basis, "choice")
  expect_true("inner_dollar" %in% rfc_points(row))
})

test_that("other_ascii: an other-ASCII octet in the target alone fires", {
  ctx <- rfc9309_context_v1(rfc_bytes("User-agent: *\nDisallow: /a\n"),
                            rfc_url("/a\\b"), "FooBot")
  at_p <- rfc9309_evaluate_v1(ctx, rfc9309_reading_p_v1())
  expect_true(at_p$triggers[["other_ascii"]])
})

test_that("encoding: a UTF-16 byte-order mark fires the trigger itself", {
  local_mocked_bindings(rfc9309_utf8_invalid_v1 = function(b) {
    logical(length(b))
  })
  body <- rfc_bytes(as.raw(c(0xFF, 0xFE)), "User-agent: *\n")
  trig <- rfc9309_stage_lines_v1(body, rfc9309_reading_p_v1())$triggers
  expect_true(trig[["encoding"]])
})

test_that("a `%` without two hex digits is a unit of its own kind", {
  expect_identical(rfc9309_units_v1(charToRaw("/a%G1%41"))$kind,
                   c(1L, 1L, 3L, 1L, 1L, 2L))
})

test_that("UTF-8 validity: surrogates and overlong E0 forms are invalid", {
  expect_true(rfc9309_utf8_invalid_v1(as.raw(c(0xED, 0xA0, 0x80)))[[1L]])
  expect_false(any(rfc9309_utf8_invalid_v1(as.raw(c(0xED, 0x9F, 0xBF)))))
  expect_true(rfc9309_utf8_invalid_v1(as.raw(c(0xE0, 0x80, 0x80)))[[1L]])
  expect_false(any(rfc9309_utf8_invalid_v1(as.raw(c(0xE0, 0xA0, 0x80)))))
})

test_that("the deciding rule's value is marked UTF-8", {
  out <- match_rfc9309_v1(list(rfc_bytes("User-agent: *\nDisallow: /café\n")),
                          rfc_url("/caf%C3%A9"), "FooBot")
  expect_identical(Encoding(out$matched_rule_value), "UTF-8")
})

test_that("the published register is validated", {
  entry <- robots_engine_contract_v1()$matcher_capability$rfc9309
  entry$variant_points$p[entry$variant_points$id == "path_case"] <-
    "insensitive"
  expect_error(validate_variant_points_v1(entry, "rfc9309"),
               class = "robotstxtr_matcher_capability_invariant")
})

# --- The invariance self-tests (8.2) ----------------------------------------

# The applicability predicate per point: a byte-level test that a point's
# readings are all the same function on this input, because what they act
# on is absent. It reads the bytes, never the matcher's triggers, over the
# union of the bodies every byte-changing line reading (`encoding`, `bom`,
# `nul`) gives.
rfc_selftest_bodies <- function(body) {
  bad <- rfc9309_utf8_invalid_v1(body)
  decoded <- list(body, body[!bad], rfc9309_transcode_v1(body))
  out <- list()
  for (b in decoded) {
    sig <- length(b) >= 3L &&
      identical(as.integer(b[1:3]), c(239L, 187L, 191L))
    variants <- list(b)
    if (sig) variants <- c(variants, list(b[-(1:3)]))
    for (v in variants) {
      out <- c(out, list(v), list(v[v != as.raw(0)]))
    }
  }
  unique(out)
}

rfc_selftest_lines <- function(bodies) {
  lines <- list()
  for (b in bodies) {
    v <- as.integer(b)
    ends <- which(v == 10L | v == 13L)
    starts <- c(1L, ends + 1L)
    stops <- c(ends - 1L, length(v))
    for (k in seq_along(starts)) {
      line <- if (stops[[k]] >= starts[[k]]) b[starts[[k]]:stops[[k]]] else
        raw(0)
      nul <- which(line == as.raw(0))
      lines <- c(lines, list(line))
      if (length(nul) > 0L) {
        lines <- c(lines, list(line[seq_len(nul[[1L]] - 1L)]))
      }
    }
  }
  lines
}

# Key and value of a line, read loosely: the key lowercased, the value's
# bytes with white space trimmed, after the comment is cut.
rfc_selftest_record <- function(line) {
  hash <- which(line == as.raw(0x23))
  if (length(hash) > 0L) line <- line[seq_len(hash[[1L]] - 1L)]
  colon <- which(line == as.raw(0x3A))
  if (length(colon) == 0L) {
    return(NULL)
  }
  trim <- function(x) {
    keep <- which(!(x %in% as.raw(c(0x20, 0x09))))
    if (length(keep) == 0L) raw(0) else x[keep[[1L]]:keep[[length(keep)]]]
  }
  key <- trim(line[seq_len(colon[[1L]] - 1L)])
  key <- if (any(as.integer(key) >= 128L | key == as.raw(0))) "" else
    ascii_lower(rawToChar(key))
  value <- if (colon[[1L]] < length(line)) {
    trim(line[(colon[[1L]] + 1L):length(line)])
  } else {
    raw(0)
  }
  list(key = key, value = value)
}

rfc_selftest_near <- function(key, target) {
  nzchar(key) && utils::adist(key, target) <= 2L
}

rfc_selftest_clean_agent <- function(value) {
  !any(as.integer(value) >= 128L | value == as.raw(0)) &&
    grepl("^([A-Za-z_-]+|\\*)$", rawToChar(value))
}

rfc_selftest_applicable <- function(body, path) {
  points <- rfc9309_enumerated_points_v1()
  app <- stats::setNames(rep(FALSE, length(points)), points)
  v <- as.integer(body)
  bodies <- rfc_selftest_bodies(body)
  app[["encoding"]] <- any(rfc9309_utf8_invalid_v1(body)) || any(v == 0L) ||
    (length(v) >= 2L && v[[1L]] %in% c(0xFEL, 0xFFL))
  app[["bom"]] <- any(vapply(bodies, function(b) {
    length(b) >= 3L && identical(as.integer(b[1:3]), c(239L, 187L, 191L))
  }, logical(1L)))
  app[["nul"]] <- any(vapply(bodies, function(b) any(b == as.raw(0)),
                             logical(1L)))
  app[["final_line"]] <- any(vapply(bodies, function(b) {
    length(b) > 0L && !(as.integer(b[[length(b)]]) %in% c(10L, 13L))
  }, logical(1L)))
  records <- Filter(Negate(is.null),
                    lapply(rfc_selftest_lines(bodies), rfc_selftest_record))
  keys <- vapply(records, `[[`, character(1L), "key")
  is_ua <- vapply(keys, rfc_selftest_near, logical(1L), "user-agent")
  is_allow <- vapply(keys, rfc_selftest_near, logical(1L), "allow")
  is_disallow <- vapply(keys, rfc_selftest_near, logical(1L), "disallow")
  is_rule <- is_allow | is_disallow
  defined <- c("user-agent", "allow", "disallow")
  app[["misspelling"]] <- any((is_ua | is_rule) & !keys %in% defined)
  values <- lapply(records, `[[`, "value")
  token_ok <- vapply(values, rfc_selftest_clean_agent, logical(1L))
  app[["ua_value"]] <- any(is_ua & !token_ok)
  # A rule before the first clean User-agent line of some body.
  app[["pre_group_rule"]] <- any(vapply(bodies, function(b) {
    recs <- lapply(rfc_selftest_lines(list(b)), rfc_selftest_record)
    for (r in recs) {
      if (is.null(r)) next
      if (identical(r$key, "user-agent") && rfc_selftest_clean_agent(r$value)) {
        return(FALSE)
      }
      if (rfc_selftest_near(r$key, "allow") ||
            rfc_selftest_near(r$key, "disallow")) {
        return(TRUE)
      }
    }
    FALSE
  }, logical(1L)))
  stars <- sum(is_ua & vapply(values, function(x) {
    length(x) > 0L && x[[1L]] == as.raw(0x2A)
  }, logical(1L)))
  app[["wildcard_groups"]] <- stars >= 2L ||
    (stars >= 1L && app[["pre_group_rule"]])
  rule_bytes <- lapply(values[is_rule], as.integer)
  any_rule <- function(f) any(vapply(rule_bytes, f, logical(1L)))
  ws <- function(x) (x >= 1L & x <= 31L & x != 10L & x != 13L) | x == 32L
  # A DEL is a control under `del_octet = control`, which `pattern_ws` reads.
  app[["pattern_ws"]] <- any_rule(function(x) any(ws(x)) || any(x == 127L))
  app[["del_octet"]] <- any_rule(function(x) any(x == 127L))
  app[["slashless_star"]] <- any_rule(function(x) {
    length(x) > 0L && x[[1L]] == 42L
  })
  app[["slashless_other"]] <- any_rule(function(x) {
    length(x) > 0L && !x[[1L]] %in% c(42L, 47L)
  })
  app[["inner_dollar"]] <- any_rule(function(x) {
    sum(x == 36L) > 1L || (any(x == 36L) && x[[length(x)]] != 36L)
  })
  app[["empty_pattern"]] <- any_rule(function(x) {
    length(x) == 0L || ws(x[[1L]])
  })
  target <- as.integer(rfc9309_request_target_v1(rfc_url(path)))
  escapes <- function(x) {
    at <- which(x == 37L)
    at <- at[at + 2L <= length(x)]
    at <- at[rfc9309_is_hex_v1(x[at + 1L]) & rfc9309_is_hex_v1(x[at + 2L])]
    16L * rfc9309_hex_value_v1(x[at + 1L]) + rfc9309_hex_value_v1(x[at + 2L])
  }
  unreserved <- rfc9309_unreserved_v1()
  reserved <- rfc9309_reserved_v1()
  other <- function(x) x < 128L & !x %in% c(unreserved, reserved)
  app[["rule_decoding"]] <- any_rule(function(x) {
    any(escapes(x) %in% unreserved)
  })
  holds_reserved <- function(x) {
    any(escapes(x) %in% reserved) ||
      any(x %in% setdiff(reserved, utf8ToInt("/*$")))
  }
  app[["reserved_class"]] <- any(target == 63L) || holds_reserved(target) ||
    any_rule(holds_reserved)
  holds_other <- function(x) any(other(x)) || any(other(escapes(x)))
  app[["other_ascii"]] <- holds_other(target) || any_rule(holds_other)
  target_encodes <- any(target == 37L) || any(target >= 128L) ||
    any(other(target)) || any(target %in% setdiff(reserved, 47L))
  app[["star_unit"]] <- target_encodes && any_rule(function(x) any(x == 42L))
  lettered <- function(x) {
    any(rfc9309_ascii_letter_v1(x)) || any(x == 37L) || any(x >= 128L) ||
      any(other(x))
  }
  app[["path_case"]] <- lettered(target) && any_rule(lettered)
  app[["specificity"]] <- any(is_allow) && any(is_disallow)
  app[["tie"]] <- app[["specificity"]]
  # The target with its unreserved escapes decoded.
  plain <- target
  for (e in which(target == 37L)) {
    if (e + 2L <= length(target) && rfc9309_is_hex_v1(target[[e + 1L]]) &&
          rfc9309_is_hex_v1(target[[e + 2L]])) {
      code <- 16L * rfc9309_hex_value_v1(target[[e + 1L]]) +
        rfc9309_hex_value_v1(target[[e + 2L]])
      if (code %in% unreserved) plain[e:(e + 2L)] <- c(code, -1L, -1L)
    }
  }
  plain <- plain[plain >= 0L & plain < 128L]
  app[["robots_txt_query"]] <- startsWith(intToUtf8(plain), "/robots.txt?")
  app
}

rfc_selftest_size <- function(app) {
  register <- rfc9309_variant_points_v1()
  prod(lengths(lapply(register[names(app)[app]], `[[`, "readings")))
}

# The basis by 2.1 from every combination of the applicable points, each a
# full evaluation.
rfc_selftest_basis <- function(ctx, app) {
  register <- rfc9309_variant_points_v1()
  points <- names(app)[app]
  combos <- rfc9309_combinations_v1(points)
  answers <- vapply(combos, function(x) {
    rfc9309_evaluate_v1(ctx, x)$decision
  }, character(1L))
  d <- rfc9309_evaluate_v1(ctx, rfc9309_reading_p_v1())$decision
  in_r <- vapply(combos, function(x) {
    all(vapply(points, function(pt) x[[pt]] %in% register[[pt]]$in_r,
               logical(1L)))
  }, logical(1L))
  basis <- if (all(answers == d)) {
    "required"
  } else if (all(answers[in_r] == d)) {
    "recommended"
  } else {
    "choice"
  }
  list(basis = basis, combos = combos)
}

# B, the trigger contract (2.4) over `combos`: a point whose trigger is
# false under a combination gives the same answer under each of its other
# readings and leaves every other trigger unchanged. Returns the first
# breach as text, or NA.
rfc_selftest_contract <- function(ctx, combos) {
  register <- rfc9309_variant_points_v1()
  for (x in combos) {
    base <- rfc9309_evaluate_v1(ctx, x)
    quiet <- names(base$triggers)[!base$triggers]
    for (pt in quiet) {
      for (reading in setdiff(register[[pt]]$readings, x[[pt]])) {
        y <- x
        y[[pt]] <- reading
        moved <- rfc9309_evaluate_v1(ctx, y)
        keep <- names(base$triggers) != pt
        if (!identical(moved$decision, base$decision) ||
              !identical(moved$triggers[keep], base$triggers[keep])) {
          return(sprintf("%s = %s", pt, reading))
        }
      }
    }
  }
  NA_character_
}

rfc_edge_dir <- test_path("fixtures", "edge-cases")

rfc_manifest <- function() {
  utils::read.csv(
    file.path(rfc_edge_dir, "manifest.csv"), colClasses = "character",
    na.strings = character(), encoding = "UTF-8", check.names = FALSE
  )
}

rfc_manifest_body <- function(file) {
  path <- file.path(rfc_edge_dir, file)
  if (endsWith(file, ".hex")) {
    return(edge_hex_bytes(readLines(path), file))
  }
  readBin(path, "raw", file.size(path))
}

# One body through A (exhaustive within the 4,096 bound) and B (the
# contract over A's combinations, or over the closure's past the bound;
# `b_sample` of them at most, `p` first, or every one when it is Inf). A row
# the evaluation ceiling stopped (2.4's amendment) must be `choice` with
# `closure_limit` last; its basis is not compared with A's.
rfc_selftest_one <- function(body, path, token, label, b_sample) {
  ctx <- rfc9309_context_v1(body, rfc_url(path), token)
  app <- rfc_selftest_applicable(body, path)
  row <- rfc9309_row_v1(body, rfc_url(path), token)
  expect_true(all(row$closed %in% names(app)[app]), label = label)
  limited <- !is.na(row$basis_points) &&
    endsWith(row$basis_points, "closure_limit")
  if (limited) expect_identical(row$basis, "choice", label = label)
  within <- rfc_selftest_size(app) <= 4096
  # A stopped closure's grid can be far past the bound: B then starts from
  # `p` alone.
  combos <- if (limited) {
    list(rfc9309_reading_p_v1())
  } else {
    rfc9309_combinations_v1(row$closed)
  }
  if (within) {
    a <- rfc_selftest_basis(ctx, app)
    if (!limited) expect_identical(row$basis, a$basis, label = label)
    combos <- a$combos
  }
  if (length(combos) > b_sample) {
    combos <- c(combos[1L], sample(combos[-1L], b_sample - 1L))
  }
  expect_identical(rfc_selftest_contract(ctx, combos), NA_character_,
                   label = label)
  within
}

# The slow tier (ROBOTSTXTR_SLOW_TESTS unset or anything but "false") runs
# spec 8.2 in full: B over every combination A evaluates, C over 500
# bodies. The fast tier samples: B over 24 combinations a manifest row and
# 4 a generated body, C over the first 100 bodies (the same seed, so the
# same first bodies).
rfc_selftest_full <- function() {
  !identical(Sys.getenv("ROBOTSTXTR_SLOW_TESTS"), "false")
}

test_that("self-tests A and B on every manifest row", {
  m <- rfc_manifest()
  past <- character()
  b_sample <- if (rfc_selftest_full()) Inf else 24L
  set.seed(9309L)
  for (i in seq_len(nrow(m))) {
    if (!product_token_in_grammar_v1(m$token[[i]])) next
    label <- paste(m$id[[i]], substr(m$path[[i]], 1L, 30L), m$token[[i]])
    within <- rfc_selftest_one(rfc_manifest_body(m$body_file[[i]]),
                               m$path[[i]], m$token[[i]], label, b_sample)
    if (!within) past <- c(past, label)
  }
  # The rows past the bound, named: they get B (above) and C (below).
  expect_identical(past, character())
})

rfc_selftest_c_count <- function() {
  if (rfc_selftest_full()) 500L else 100L
}

test_that("self-test C: generated bodies through A and B", {
  b_sample <- if (rfc_selftest_full()) Inf else 4L
  pieces <- c(
    lapply(rfc_point_cases, function(case) list(case$body, case$path)),
    list(
      list(rfc_bytes("User-agent: *\nAllow: /a\nDisallow: /A\n"), "/a"),
      list(rfc_bytes("User-agent: *\nDisallow: /A*\nAllow: /a$\n"), "/a"),
      list(rfc_bytes("User-agent: *\nAllow: /<**\nDisallow: /*a\n"), "/<ab")
    )
  )
  # The bodies are drawn first, so B's sampling leaves them unchanged and
  # the fast tier's 100 are the full tier's first 100.
  set.seed(9309L)
  bodies <- lapply(seq_len(rfc_selftest_c_count()), function(k) {
    pick <- pieces[sample(length(pieces), sample(2:3, 1L))]
    list(body = unlist(lapply(pick, `[[`, 1L), use.names = FALSE),
         path = pick[[sample(length(pick), 1L)]][[2L]])
  })
  for (k in seq_along(bodies)) {
    rfc_selftest_one(bodies[[k]]$body, bodies[[k]]$path, "FooBot",
                     sprintf("generated body %d", k), b_sample)
  }
})

# --- The real rfc9309 seam output --------------------------------------------

# The ROBO-bukqpjli seam pin runs with the rfc9309 matcher mocked away
# (local_pre_rfc9309_matcher()), so it leaves the matcher's own rows
# unpinned. This pins them: every column of the rfc9309-backend rows of the
# 127 seam cases, one digest a case, then one over the cases. A change
# meant to move them re-pins the value here. Slow tier: about a minute.
test_that("the rfc9309 rows of the seam cases are pinned", {
  skip_slow_tier()
  skip_if_not(
    is.function(tryCatch(robotstxtr_checked_batch_, error = function(e) NULL)),
    "native binding not built (pure-R install)"
  )
  cases <- seam_cases()
  digests <- vapply(cases, function(f) {
    frame <- f()
    rfc <- !is.na(frame$matcher_backend) & frame$matcher_backend == "rfc9309"
    seam_digest(frame[rfc, , drop = FALSE])
  }, character(1L))
  expect_length(digests, 127L)
  expect_identical(
    seam_digest(data.frame(case = names(cases), md5 = unname(digests))),
    "ac40251ba8e9d39356b27fa8a231e60c"
  )
})

# --- The re-derived manifest (8.3, 8.4) --------------------------------------

# Each manifest row through the public facade under the rfc9309 reader: the
# decision, the basis, and for a row that is not `required` its points, as
# fixtures/edge-cases/manifest.csv records them. `esc-dollar-then-star` is
# `choice` on `inner_dollar` as 8.4 predicts; whether its `$` reads as
# Figure 6's `%24` is pending ROBO-yzkpvkfg, and this pin moves with it.
test_that("every manifest row decides as the manifest records", {
  m <- rfc_manifest()
  for (i in seq_len(nrow(m))) {
    label <- paste(m$id[[i]], m$path[[i]], m$token[[i]])
    r <- robots_evaluate_text_v1(
      rfc_manifest_body(m$body_file[[i]]), rfc_url(m$path[[i]]),
      m$token[[i]], reader = "rfc9309"
    )$results
    if (!nzchar(m$rfc9309_decision[[i]])) {
      expect_identical(r$reason, "input_invalid", label = label)
      expect_identical(r$rfc9309_basis, NA_character_, label = label)
      next
    }
    expect_identical(r$url_decision, m$rfc9309_decision[[i]], label = label)
    expect_identical(r$rfc9309_basis, m$rfc9309_basis[[i]], label = label)
    if (m$rfc9309_basis[[i]] == "required") {
      expect_identical(r$rfc9309_basis_points, NA_character_, label = label)
    } else {
      expect_identical(r$rfc9309_basis_points, m$rfc9309_clause[[i]],
                       label = label)
    }
  }
  # 8.4 and its 2026-12-04 amendment: 77 required, 6 recommended, 25
  # choice, 1 refused.
  expect_identical(
    as.vector(table(factor(m$rfc9309_basis,
                           c("required", "recommended", "choice", "")))),
    c(77L, 6L, 25L, 1L)
  )
})

# D33: the matcher against the google, bing and yandex backends over the
# manifest, reported per backend, not required to agree. A row a backend
# cannot take is reported unsupported, never dropped. Since ROBO-bqfdoimn's
# generic token mode bing and yandex decide every in-grammar token, so none
# of their rows is unsupported any more; every one of them moved from
# unsupported to agree or disagree, and the rfc9309 and google rows did not
# move. The disagreements are pinned by row so that a change in any matcher
# shows here by name.
test_that("D33: the differential against the other backends", {
  m <- rfc_manifest()
  status <- list()
  for (i in seq_len(nrow(m))) {
    body <- rfc_manifest_body(m$body_file[[i]])
    url <- rfc_url(m$path[[i]])
    decide <- function(backend) {
      robots_evaluate_text_v1(body, url, m$token[[i]],
                              reader = backend)$results$url_decision
    }
    rfc <- m$rfc9309_decision[[i]]
    for (backend in c("google", "bing", "yandex")) {
      other <- decide(backend)
      status[[backend]][[i]] <- if (!nzchar(rfc)) {
        "refused"
      } else if (is.na(other)) {
        "unsupported"
      } else if (identical(other, rfc)) {
        "agree"
      } else {
        "disagree"
      }
    }
  }
  counts <- lapply(status, function(s) {
    table(factor(s, c("agree", "disagree", "unsupported", "refused")))
  })
  expect_identical(as.vector(counts$google), c(91L, 17L, 0L, 1L))
  expect_identical(as.vector(counts$bing), c(96L, 12L, 0L, 1L))
  expect_identical(as.vector(counts$yandex), c(97L, 11L, 0L, 1L))
  expect_identical(
    unique(m$id[status$bing == "disagree"]),
    c("enc-bom-start", "enc-nonascii-rule-raw-url",
      "enc-escaped-rule-raw-url", "esc-pct7e-rule-tilde-url",
      "esc-tilde-rule-pct7e-url", "esc-lower-hex-rule",
      "esc-dollar-then-star", "grp-unknown-between-agents")
  )
  expect_identical(
    unique(m$id[status$yandex == "disagree"]),
    c("enc-nonascii-rule-raw-url", "esc-pct7e-rule-tilde-url",
      "esc-lower-hex-rule", "esc-dollar-then-star",
      "grp-blank-line-between-agents", "grp-unknown-between-agents")
  )
  differ <- status$google == "disagree"
  expect_identical(
    unique(m$id[differ]),
    c("enc-latin1-rule", "enc-nonascii-rule-raw-url",
      "enc-escaped-rule-raw-url", "esc-pct7e-rule-tilde-url",
      "esc-tilde-rule-pct7e-url", "esc-lower-hex-rule",
      "esc-dollar-then-star", "grp-token-version-in-file",
      "grp-googlebot-image-fallback", "grp-user-agent-with-space",
      "grp-browser-user-agent", "grp-digit-in-token", "size-long-line")
  )
})
