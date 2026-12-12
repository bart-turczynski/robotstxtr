# The versioned union replay: the committed tables against the frozen records
# they were made from, the classifier on synthetic rows, and the encoding
# table against the package in this tree. Run by run.R.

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
u_encoding <- u$ur_read(u_result("encoding.tsv"))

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

test_that("the change table holds every changed Tier B leg", {
  at <- u$ur_join(u_old_b, u_new_b)
  live <- u$ur_changes(u_old_b, u_new_b, at)
  live$row <- NULL
  live[] <- lapply(live, as.character)
  kept <- u_changes[u_changes$tier == "B", names(live)]
  rownames(kept) <- NULL
  expect_identical(kept, live)
})

test_that("the change table holds every changed Tier A leg", {
  a <- u_old[u_old$tier == "A", ]
  hit <- match(
    paste(a$body_sha256, a$path_query_sha256, a$native_token),
    paste(u_tier_a$body_sha256, u_tier_a$path_query_sha256,
          u_tier_a$native_token)
  )
  for (l in u$UR_LEGS) {
    moved <- a[[paste0(l, "_decision")]] != u_tier_a[[l]][hit] |
      a[[paste0(l, "_matched_line")]] != u_tier_a[[paste0(l, "_line")]][hit]
    listed <- u_changes$old_id[u_changes$tier == "A" & u_changes$leg == l]
    expect_setequal(listed, a$id[moved])
  }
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
