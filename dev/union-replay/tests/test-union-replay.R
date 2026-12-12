# The versioned union replay: the committed tables against the frozen records
# they were made from and recomputed from them, the classifier on synthetic
# rows, and the encoding table against the package in this tree. Run by run.R.

u_here <- normalizePath(testthat::test_path(".."))
u <- new.env(parent = globalenv())
sys.source(file.path(u_here, "replay.R"), envir = u)
e <- new.env(parent = globalenv())
sys.source(file.path(u_here, "encoding.R"), envir = e)

u_result <- function(name) file.path(u_here, "results", name)
u_manifest <- read.dcf(u_result("manifest.dcf"))[1L, ]
u_blobs <- lapply(u$UR_RECORDS, function(p) {
  u$ur_git_blob(Sys.getenv("UNION_REPLAY_BING"), u$UR_BING_RECORDS, p)
})
u_old <- u$ur_run(u$ur_records(u_blobs$old_corpus)$rows,
                  u$ur_records(u_blobs$old_results)$rows)
u_corpus <- u$ur_records(u_blobs$new_corpus)$rows
u_new_b <- u$ur_run(u_corpus[u_corpus$tier == "B", ],
                    u$ur_records(u_blobs$new_tier_b)$rows)
u_old_b <- u_old[u_old$tier == "B", ]
u_tier_a <- u$ur_read(u_result("tier-a.tsv"))
u_changes <- u$ur_read(u_result("changes.tsv"))
u_exclusions <- u$ur_read(u_result("exclusions.tsv"))
u_coverage <- u$ur_read(u_result("coverage.tsv"))
u_encoding <- u$ur_read(u_result("encoding.tsv"))

# The bytes of every body, without a rebuilt corpus: a Tier A body is a blob
# of a sibling commit, and a Tier B body is a Tier A one with its engine names
# replaced by `*`, as the builder's neutralise_body() does. Each is found by
# the digest the corpus records, so a wrong rewrite finds nothing.
u_neutral <- function(body) {
  text <- rawToChar(body)
  ends <- gregexpr("\r\n|\r|\n", text, useBytes = TRUE)
  line <- regmatches(text, ends, invert = TRUE)[[1L]]
  line <- sub(
    paste0("^([ \t]*", u$ur_any_case("user-agent"), "[ \t]*:[ \t]*)",
           u$ur_any_case(c("bingbot", "adidxbot", "yandex", "yandexbot",
                           "yandexadditionalbot", "googlebot")),
           "[ \t\v\f]*$"),
    "\\1*", line, useBytes = TRUE
  )
  charToRaw(paste0(line, c(regmatches(text, ends)[[1L]], ""),
                   collapse = ""))
}
u_head <- u$ur_records(u_blobs$new_corpus)$header
u_bodies <- u$ur_bodies(
  u_corpus[u_corpus$tier == "A", ], "none",
  list(bing_repo = Sys.getenv("UNION_REPLAY_BING"),
       yandex_corpus = Sys.getenv("UNION_REPLAY_YANDEX")),
  list(bing_repo = u_head[["bing_corpus_commit"]],
       yandex_corpus = u_head[["yandex_corpus_commit"]])
)
u_derived <- lapply(u_bodies, u_neutral)
names(u_derived) <- vapply(u_derived, u$ur_sha, character(1L))
u_bodies <- c(u_bodies, u_derived)
u_bodies <- u_bodies[!duplicated(names(u_bodies))]
u_bodies <- u_bodies[names(u_bodies) %in% u_corpus$body_sha256]
u_targets <- u$ur_targets(u_corpus)

# Tier A of the new run in the shape of ur_run(). tier-a.tsv leaves out two
# columns: the reason, "decided" for an evaluated cell, and the rule's digest.
# The digest is the old run's where the same line of the same body decided
# then, and else that of the value at the reported line. (Google reports some
# rules rewritten, such as a raw non-ASCII one, so the body alone is not enough
# for the first kind.)
u_new_a <- local({
  out <- u_corpus[u_corpus$tier == "A", ]
  stopifnot(identical(out$id, u_tier_a$id))
  for (l in u$UR_LEGS) {
    at <- function(f) paste(l, f, sep = "_")
    line <- u_tier_a[[paste0(l, "_line")]]
    out[[at("decision")]] <- u_tier_a[[l]]
    status <- u_tier_a[[paste0(l, "_status")]]
    out[[at("reason")]] <- ifelse(status == "evaluated", "decided", "unknown")
    out[[at("matcher_status")]] <- status
    out[[at("matched_rule_type")]] <- u_tier_a[[paste0(l, "_rule")]]
    rule <- vapply(seq_along(line), function(i) {
      if (line[[i]] == "none") {
        return("none")
      }
      text <- u$ur_lines(u_bodies[[out$body_sha256[[i]]]])
      u$ur_sha(charToRaw(u$ur_value(text[[as.integer(line[[i]])]])))
    }, character(1L))
    out[[at("matched_rule_value_sha256")]] <- rule
    out[[at("matched_line")]] <- line
  }
  out$fragment <- u$ur_fragment(out$path_query_hex)
  out
})
u_new <- rbind(u_new_a[names(u_new_b)], u_new_b)
u_at <- u$ur_join(u_old, u_new)
for (l in u$UR_LEGS) {
  f <- paste(l, c("matched_line", "matched_rule_type",
                  "matched_rule_value_sha256"), sep = "_")
  same <- u_old$tier == "A" & u_old[[f[[1L]]]] == u_new[[f[[1L]]]][u_at] &
    u_old[[f[[2L]]]] == u_new[[f[[2L]]]][u_at]
  u_new[[f[[3L]]]][u_at[same]] <- u_old[[f[[3L]]]][same]
}
u_live <- u$ur_changes(u_old, u_new, u_at)

# A table as ur_write() and ur_read() would return it.
u_as_read <- function(x) {
  x[] <- lapply(x, as.character)
  rownames(x) <- NULL
  x
}

test_that("the manifest names the inputs and the outputs by digest", {
  for (name in names(u_blobs)) {
    want <- paste(u$UR_RECORDS[[name]], u$ur_sha(u_blobs[[name]]))
    expect_identical(u_manifest[[paste0("input_", name)]], want)
  }
  for (name in c("tier-a.tsv", "changes.tsv", "exclusions.tsv",
                 "coverage.tsv", "encoding.tsv")) {
    path <- u_result(name)
    expect_identical(
      u_manifest[[paste0("output_", name)]],
      u$ur_sha(readBin(path, "raw", n = file.size(path)))
    )
  }
  expect_identical(u_manifest[["new_unified_pin_commit"]], u$UR_PIN)
  expect_identical(u_manifest[["old_unified_pin_commit"]], u$UR_PIN_OLD)
})

test_that("the pin's three backends are the ones this tree vendors", {
  id <- robotstxtr::robots_engine_contract_v2()
  expect_identical(u_manifest[["new_matcher_revision_google"]],
                   unname(id$matcher_revisions[["google"]]))
  for (b in c("bing", "yandex")) {
    for (f in c("library_version", "payload_commit")) {
      expect_identical(u_manifest[[paste("new", b, f, sep = "_")]],
                       id$matcher_identity[[b]][[f]])
    }
  }
})

test_that("the historical and the new Tier B totals are the published ones", {
  expect_identical(
    u$ur_rates(u_old_b),
    c(cells = 648L, unanimous = 589L, split = 59L, in_contract = 643L,
      in_contract_unanimous = 584L, in_contract_split = 59L)
  )
  expect_identical(
    u$ur_rates(u_new_b),
    c(cells = 1268L, unanimous = 948L, split = 320L, in_contract = 1263L,
      in_contract_unanimous = 943L, in_contract_split = 320L)
  )
})

test_that("Tier A has no rate", {
  expect_error(u$ur_rates(u_old), "Tier B only")
  expect_match(u_manifest[["tier_a_rate"]], "^none: ")
  expect_identical(nrow(u_tier_a), 2301L)
})

test_that("every old cell joins to one new cell, by content and not by id", {
  at <- u$ur_join(u_old_b, u_new_b)
  expect_length(at, 648L)
  expect_identical(anyDuplicated(at), 0L)
  expect_error(u$ur_join(u_old_b, u_new_b, key = function(x) x$id),
               "old cells")
  # A key that finds a cell with another body or another target stops.
  one <- u_new_b[1L, ]
  by_id <- function(x) x$id
  expect_identical(u$ur_join(one, one, key = by_id), 1L)
  for (f in c("body_sha256", "path_query_sha256")) {
    other <- one
    other[[f]] <- "other"
    expect_error(u$ur_join(one, other, key = by_id), "another body or target")
  }
  a <- u_old[u_old$tier == "A", ]
  key <- paste(u_tier_a$body_sha256, u_tier_a$path_query_sha256,
               u_tier_a$native_token)
  hit <- match(paste(a$body_sha256, a$path_query_sha256, a$native_token), key)
  expect_false(anyNA(hit))
})

test_that("the 13 fragment cells are listed and never rated", {
  old_id <- u_old$id[u_old$fragment]
  expect_length(old_id, 13L)
  listed <- u_exclusions[u_exclusions$kind == "fragment", ]
  expect_setequal(listed$old_id, old_id)
  expect_identical(as.vector(table(listed$tier)), c(8L, 5L))
  # "23" across two bytes is no fragment.
  expect_identical(u$ur_fragment(c("2f6123", "2f1230", "2f")),
                   c(TRUE, FALSE, FALSE))
  # A cell moves out of contract, and out of the in-contract figures, by the
  # predicate alone.
  one <- u_new_b[!u_new_b$fragment, ][1:3, ]
  one$fragment[[1L]] <- TRUE
  expect_identical(u$ur_rates(one)[["in_contract"]], 2L)
})

test_that("the host exclusions are explicit", {
  n <- tapply(as.integer(u_exclusions$cells), u_exclusions$kind, sum)
  expect_identical(n[["host-directive"]], 2L)
  expect_identical(n[["idna-host"]], 32L)
  expect_identical(n[["served-host"]], 36L)
})

test_that("the Tier A table is the corpus's, with its fragment cells", {
  take <- c("id", "origin", "dimension", "native_token", "fragment",
            "body_sha256", "path_query_sha256")
  expect_identical(u_tier_a[take], u_as_read(u_new_a[take]))
})

test_that("the change table is recomputed, with class, cause and source", {
  expect_setequal(names(u_bodies), u_corpus$body_sha256)
  none <- data.frame(decision = u_changes$none_decision,
                     line = u_changes$none_line)
  expect_identical(nrow(u_live), nrow(u_changes))
  live <- u$ur_classify(u_live, none, u_bodies, u_targets)
  live$row <- NULL
  expect_identical(u_as_read(live), u_changes)
})

test_that("this tree's package repeats the changed legs in both URL modes", {
  for (mode in c("rfc3986", "none")) {
    live <- u$ur_evaluate(u_live, u_bodies, u_targets, mode,
                          robotstxtr::robots_evaluate_text_v1)
    pre <- if (mode == "none") "none" else "new"
    expect_identical(live$decision, u_changes[[paste0(pre, "_decision")]])
    expect_identical(live$line, u_changes[[paste0(pre, "_line")]])
  }
})

test_that("the coverage table is recomputed", {
  live <- u$ur_coverage(u_new, u_bodies, u_targets)
  expect_identical(u_as_read(live), u_coverage)
})

test_that("the exclusion table is recomputed", {
  commit <- u_head[["yandex_corpus_commit"]]
  yandex <- u$ur_yandex_exclusions(Sys.getenv("UNION_REPLAY_YANDEX"), commit)
  live <- u$ur_exclusion_table(u_old, u_new, u_at, yandex)
  expect_identical(u_as_read(live), u_exclusions)
})

test_that("a field name is known in any case and after a byte-order mark", {
  has <- function(text, bom = FALSE) {
    mark <- if (bom) as.raw(c(0xef, 0xbb, 0xbf))
    f <- u$ur_body_features(c(mark, charToRaw(text)))
    unname(f[c("field name outside the known set",
               "directive without a colon")])
  }
  rest <- "DISALLOW: /\nSITEMAP: x\nCrawl-Delay: 1\nhOST: y\n: z\n"
  expect_identical(has(paste0("USER-AGENT: *\n", rest)), c(FALSE, FALSE))
  expect_identical(has("User-agent: *\n", bom = TRUE), c(FALSE, FALSE))
  expect_identical(has("Disalow: /\n"), c(TRUE, FALSE))
  expect_identical(has("Disalow: /\n", bom = TRUE), c(TRUE, FALSE))
  for (line in c("DISALLOW /x\n", "aLLOW /x\n", "USER-AGENT b\n")) {
    expect_identical(has(line), c(FALSE, TRUE), label = line)
    expect_identical(has(line, bom = TRUE), c(FALSE, TRUE), label = line)
  }
  marked <- u$ur_body_features(as.raw(c(0xef, 0xbb, 0xbf, 0x41)))
  expect_true(marked[["byte-order mark"]])
  expect_false(marked[["partial byte-order mark"]])
})

test_that("every changed leg has a class, a cause and a source", {
  expect_true(all(u_changes$class %in% c(
    "contract change", "preprocessing", "matcher correction", "unresolved"
  )))
  expect_true(all(nzchar(u_changes$cause)))
  open <- u_changes$class == "unresolved"
  expect_identical(sum(open), as.integer(u_manifest[["unresolved"]]))
  expect_true(all(u_changes$source[!open] != "none"))
  expect_identical(
    c(table(u_changes$class)),
    c("contract change" = 1074L, "matcher correction" = 100L,
      "preprocessing" = 10L)
  )
})

test_that("a preprocessing change returns to the old answer without it", {
  pre <- u_changes[u_changes$class == "preprocessing", ]
  expect_identical(pre$none_decision, pre$old_decision)
  fix <- u_changes[u_changes$class == "matcher correction", ]
  expect_identical(fix$none_decision, fix$new_decision)
})

test_that("the known Yandex changes are the ones recorded", {
  at <- u$ur_join(u_old_b, u_new_b)
  cause <- function(x) {
    u_changes$old_id[u_changes$tier == "B" & u_changes$cause == x]
  }
  vec <- function(id) {
    i <- match(id, u_old_b$id)
    paste(u$ur_vector(u_old_b[i, ]), u$ur_vector(u_new_b[at[i], ]))
  }
  # Y3: the five cells with a space or tab before a colon become unanimous.
  y3 <- cause("yandex-precolon-space")
  expect_setequal(y3, c("tw-b-01179", "tw-b-01658", "tw-b-01663",
                        "tw-b-01678", "tw-b-01683"))
  expect_identical(c(table(vec(y3))),
                   c("AAD AAA" = 2L, "DDA DDD" = 3L))
  # Y5: 23 cells with a non-rule line between two User-agent lines, where
  # Bing alone allowed, and 8 with a blank or comment line, then unanimous.
  expect_identical(c(table(vec(cause("yandex-stack-end")))),
                   c("DAD DAA" = 23L, "DDD DDA" = 8L))
})

# One changed row per cause: the leg, the direction, the body, the line of
# the deciding rule, its value and the target.
u_fixture <- function(leg, gone, body, line, rule, target) {
  d <- if (gone) c("disallow", "allow") else c("allow", "disallow")
  at <- if (gone) c(line, "none") else c("none", line)
  sha <- u$ur_sha(charToRaw(rule))
  rule <- if (gone) c(sha, "none") else c("none", sha)
  list(
    row = data.frame(
      leg = leg, old_decision = d[[1L]], new_decision = d[[2L]],
      old_reason = "decided", new_reason = "decided",
      old_line = at[[1L]], new_line = at[[2L]],
      old_rule_sha256 = rule[[1L]], new_rule_sha256 = rule[[2L]],
      body_sha256 = u$ur_sha(charToRaw(body)),
      path_query_sha256 = u$ur_sha(charToRaw(target))
    ),
    body = charToRaw(body), target = charToRaw(target)
  )
}
u_acute <- rawToChar(as.raw(c(0xc3, 0xa9)))
u_fixtures <- list(
  "google-body-limit" = u_fixture(
    "google", TRUE, paste0("User-agent: *\n#", strrep("p", 512000L),
                           "\nDisallow: /x\n"), "3", "/x", "/x"
  ),
  "bing-inert-non-ascii" = u_fixture(
    "bing", TRUE, paste0("User-agent: *\nDisallow: /", u_acute, "\n"), "2",
    paste0("/", u_acute), paste0("/", u_acute)
  ),
  "yandex-stack-end" = u_fixture(
    "yandex", TRUE,
    "User-agent: *\nCrawl-delay: 5\nUser-agent: b\nDisallow: /x\n", "4",
    "/x", "/x"
  ),
  "yandex-precolon-space" = u_fixture(
    "yandex", FALSE, "User-agent: *\nDisallow : /x\n", "2", "/x", "/x"
  ),
  "yandex-non-ascii" = u_fixture(
    "yandex", FALSE, "User-agent: *\nDisallow: /%C3%A9\n", "2", "/%C3%A9",
    paste0("/", u_acute)
  ),
  "yandex-escape" = u_fixture(
    "yandex", TRUE, "User-agent: *\nDisallow: /%7Ea\n", "2", "/%7Ea", "/%7Ea"
  )
)
u_class <- function(f, causes = u$UR_CAUSES, none = NULL) {
  if (is.null(none)) {
    none <- data.frame(decision = f$row$new_decision, line = f$row$new_line)
  }
  u$ur_classify(f$row, none,
                stats::setNames(list(f$body), f$row$body_sha256),
                stats::setNames(list(f$target), f$row$path_query_sha256),
                causes)
}

test_that("each cause explains its own fixture and nothing else does", {
  expect_setequal(names(u_fixtures), u$UR_CAUSES$cause)
  for (name in names(u_fixtures)) {
    got <- u_class(u_fixtures[[name]])
    expect_identical(got$class, "matcher correction", label = name)
    expect_identical(got$cause, name)
    # Without the cause the row stays, as unresolved.
    rest <- u$UR_CAUSES[u$UR_CAUSES$cause != name, ]
    got <- u_class(u_fixtures[[name]], rest)
    expect_identical(nrow(got), 1L)
    expect_identical(got$class, "unresolved", label = name)
    expect_identical(got$source, "none")
  }
})

test_that("preprocessing needs the old decision and line, and a new decision", {
  f <- u_fixtures[["yandex-escape"]]
  none <- data.frame(decision = "disallow", line = "2")
  expect_identical(u_class(f, none = none)$class, "preprocessing")
  # The old decision from another line is not the old answer.
  none$line <- "3"
  expect_identical(u_class(f, none = none)$class, "matcher correction")
  # Under one decision the URL step is not shown to have changed the answer.
  none$line <- "2"
  f$row$new_decision <- "disallow"
  f$row$new_line <- "3"
  expect_identical(u_class(f, none = none)$class, "unresolved")
})

test_that("a rule that is not the one reported explains nothing", {
  f <- u_fixtures[["yandex-escape"]]
  f$row$old_rule_sha256 <- u$ur_sha(charToRaw("/other"))
  expect_identical(u_class(f)$class, "unresolved")
})

test_that("the stack test needs a line inside one User-agent run", {
  gap <- function(...) u$ur_stack_gap(c(...), length(c(...)))
  expect_true(gap("User-agent: a", "", "User-agent: b", "Disallow: /"))
  expect_true(gap("User-agent: a", "# n", "User-agent: b", "Allow: /",
                  "Disallow: /"))
  expect_false(gap("User-agent: a", "User-agent: b", "Disallow: /"))
  expect_false(gap("User-agent: a", "User-agent: b", "", "Disallow: /"))
  expect_false(gap("User-agent: a", "Disallow: /", "", "User-agent: b",
                   "Disallow: /"))
})

test_that("no nondecision becomes an answer or a matcher correction", {
  none <- data.frame(decision = "allow", line = "none")
  f <- u_fixtures[["yandex-escape"]]
  f$row$old_decision <- "absent"
  f$row$old_reason <- "unsupported_product_token"
  got <- u_class(f, none = none)
  expect_identical(got$class, "contract change")
  expect_identical(got$source, "ROBO-bqfdoimn")
  # An absence for any other reason, on Google, or still there, is open.
  other <- f
  other$row$old_reason <- "evaluate_error"
  expect_identical(u_class(other, none = none)$class, "unresolved")
  google <- f
  google$row$leg <- "google"
  expect_identical(u_class(google, none = none)$class, "unresolved")
  still <- f
  still$row$new_decision <- "absent"
  expect_identical(u_class(still, none = none)$class, "unresolved")
  lost <- u_fixtures[["yandex-escape"]]
  lost$row$new_decision <- "absent"
  expect_identical(
    u_class(lost, none = data.frame(decision = "absent", line = "none"))$class,
    "unresolved"
  )
  cell <- data.frame(google_decision = "allow", bing_decision = "absent",
                     yandex_decision = "allow")
  expect_identical(u$ur_vector(cell), "A-A")
  # In the table, an old absence is a contract change and the reverse.
  expect_identical(u_changes$old_decision == "absent",
                   u_changes$class == "contract change")
  expect_identical(
    sum(u_changes$old_decision == "absent"),
    sum(u_old$bing_decision == "absent", u_old$yandex_decision == "absent")
  )
})

test_that("the encoding table is what this tree's package answers", {
  live <- e$ue_table(u_here, robotstxtr::robots_evaluate_text_v1)
  expect_identical(u_encoding, live)
})

# Every target has nine rows, one per mode and backend, evaluated or failed.
u_nine <- function(cells) {
  key <- paste(cells$family, cells$witness)
  grid <- paste(cells$mode, cells$backend)
  all(table(key) == 9L) && all(tapply(grid, key, anyDuplicated) == 0L) &&
    length(unique(grid)) == 9L
}

test_that("every input spelling has its nine cells", {
  cells <- u_encoding[u_encoding$record == "cell", ]
  expect_true(u_nine(cells))
  expect_false(u_nine(cells[cells$mode != "whatwg", ]))
  expect_setequal(cells$family, e$ue_read(u_here, "encoding.tsv")$family)
  expect_true(all(cells$backend_target == "not exposed"))
})

test_that("the encoding controls cover each kind of outcome", {
  cells <- u_encoding[u_encoding$record == "cell", ]
  for (effect in c("target unchanged", "target changed, decision equal",
                   "target changed, allow to disallow",
                   "target changed, disallow to allow")) {
    expect_setequal(cells$backend[cells$effect == effect], e$UE_LEGS)
  }
  bad <- cells[cells$family == "invalid-utf8-target" & cells$witness == "1", ]
  expect_identical(nrow(bad), 9L)
  expect_true(all(bad$status == "failed" & bad$decision == "none"))
  expect_true(all(startsWith(bad$reason, "refused: ")))
  # The same bytes unmarked are evaluated: the refusal is the runner's.
  un <- cells[cells$family == "invalid-utf8-unmarked" & cells$witness == "1", ]
  expect_true(all(un$status == "ok"))
})

test_that("the two NUL readings are labeled and differ", {
  cells <- u_encoding[u_encoding$record == "cell", ]
  at <- function(f) {
    x <- cells[cells$family == f & cells$mode == "none", ]
    x[order(x$backend, x$witness), ]
  }
  expect_identical(unique(at("nul-removed")$reader), "ex_run")
  expect_identical(unique(at("nul-raw")$reader), "raw")
  expect_false(identical(at("nul-removed")$decision, at("nul-raw")$decision))
})

test_that("Google's index cases keep the reference's answers", {
  rows <- u_encoding[u_encoding$record == "google_index", ]
  cases <- e$ue_read(u_here, "google-index.tsv")
  expect_identical(nrow(cases), 28L)
  google <- rows[rows$backend == "google", ]
  expect_identical(google$family, cases$id)
  expect_identical(google$decision, cases$ref_decision)
  expect_true(all(google$effect == "as the Google reference"))
})

test_that("the case-file escapes decode to their bytes", {
  expect_identical(e$ue_bytes("a\\n\\x00\\\\b"),
                   as.raw(c(0x61, 0x0a, 0x00, 0x5c, 0x62)))
  expect_identical(e$ue_bytes("\\{61*3}/"), charToRaw("aaa/"))
  expect_identical(e$ue_bytes("/plain"), charToRaw("/plain"))
})
