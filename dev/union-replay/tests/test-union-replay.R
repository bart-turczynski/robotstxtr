# The versioned union replay: the committed tables against the frozen records
# they were made from and recomputed from them, the classifier on synthetic
# rows, and the encoding table against the package in this tree. Run by run.R.

u_here <- normalizePath(testthat::test_path(".."))
u <- new.env(parent = globalenv())
sys.source(file.path(u_here, "replay.R"), envir = u)
e <- new.env(parent = globalenv())
sys.source(file.path(u_here, "encoding.R"), envir = e)
rn <- new.env(parent = globalenv())
sys.source(file.path(u_here, "runner.R"), envir = rn)

u_result <- function(name) file.path(u_here, "results-ee55c1f", name)
u_file_sha <- function(path) {
  u$ur_sha(readBin(path, "raw", n = file.size(path)))
}
u_manifest <- read.dcf(u_result("manifest.dcf"))[1L, ]
u_blobs <- lapply(u$UR_RECORDS, function(p) {
  u$ur_git_blob(Sys.getenv("UNION_REPLAY_BING"), u$UR_BING_RECORDS, p)
})
u_old <- u$ur_run(u$ur_records(u_blobs$old_corpus)$rows,
                  u$ur_records(u_blobs$old_results)$rows)
u_corpus <- u$ur_records(u_blobs$corpus)$rows
u_old_b <- u_old[u_old$tier == "B", ]
u_tier_a <- u$ur_read(u_result("tier-a.tsv"))
u_tier_b <- u$ur_read(u_result("tier-b.tsv"))
u_changes <- u$ur_read(u_result("changes.tsv"))
u_recent <- u$ur_read(u_result("changes-since-8d9dcce.tsv"))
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
u_head <- u$ur_records(u_blobs$corpus)$header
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

# The new run, from the two committed tables. Where the same line of the same
# body decided in the 674471d run, its digest is the one that run recorded:
# Google reports some rules rewritten, so the body alone does not give it.
u_now <- u$ur_from_tables(u_tier_a, u_tier_b, u_corpus, u_bodies)
u_new <- u_now
u_at <- u$ur_join(u_old, u_new)
for (l in u$UR_LEGS) {
  f <- paste(l, c("matched_line", "matched_rule_type",
                  "matched_rule_value_sha256"), sep = "_")
  same <- u_old[[f[[1L]]]] == u_new[[f[[1L]]]][u_at] &
    u_old[[f[[2L]]]] == u_new[[f[[2L]]]][u_at]
  u_new[[f[[3L]]]][u_at[same]] <- u_old[[f[[3L]]]][same]
}
u_new_b <- u_new[u_new$tier == "B", ]
u_live <- u$ur_changes(u_old, u_new, u_at)

# The run at 8d9dcce, from its two committed tables.
u_since <- u$ur_from_tables(
  u$ur_read(file.path(u_here, u$UR_SINCE, "tier-a.tsv")),
  u$ur_read(file.path(u_here, u$UR_SINCE, "tier-b.tsv")), u_corpus, u_bodies
)
u_recent_live <- u$ur_changes(u_since, u_now, u$ur_join(u_since, u_now))

# Both change tables with the causes each one is offered, and the causes this
# tree's package shows when one change at a time is masked.
u_tables <- lapply(list(
  list(live = u_live, table = u_changes, causes = u$UR_CAUSES),
  list(live = u_recent_live, table = u_recent, causes = u$UR_CAUSES[0L, ])
), function(x) {
  c(x, list(masked = u$ur_masked(x$live, u_bodies, u_targets,
                                 robotstxtr::robots_evaluate_text_v1)))
})

test_that("the manifest names the inputs and the outputs by digest", {
  for (name in names(u_blobs)) {
    want <- paste(u$UR_RECORDS[[name]], u$ur_sha(u_blobs[[name]]))
    expect_identical(u_manifest[[paste0("input_", name)]], want)
  }
  outputs <- setdiff(list.files(u_result(".")), "manifest.dcf")
  expect_length(outputs, 7L)
  for (name in outputs) {
    expect_identical(u_manifest[[paste0("output_", name)]],
                     u_file_sha(u_result(name)))
  }
  expect_identical(u_manifest[["new_unified_pin_commit"]], u$UR_PIN)
  expect_identical(u_manifest[["since_unified_pin_commit"]], u$UR_PIN_SINCE)
  expect_identical(u_manifest[["old_unified_pin_commit"]], u$UR_PIN_OLD)
})

test_that("the earlier results are still the ones their manifests name", {
  earlier <- list(
    c("results", "77483be0f3ad7f8006046e9287d4973210e3e2b9", 5L),
    c(u$UR_SINCE, u$UR_PIN_SINCE, 7L)
  )
  for (x in earlier) {
    before <- read.dcf(file.path(u_here, x[[1L]], "manifest.dcf"))[1L, ]
    expect_identical(before[["new_unified_pin_commit"]], x[[2L]])
    outputs <- grep("^output_", names(before), value = TRUE)
    expect_length(outputs, as.integer(x[[3L]]))
    for (name in outputs) {
      path <- file.path(u_here, x[[1L]], sub("^output_", "", name))
      expect_identical(before[[name]], u_file_sha(path))
    }
  }
  # The side compared with is that result's, libraries and digests.
  since <- read.dcf(file.path(u_here, u$UR_SINCE, "manifest.dcf"))[1L, ]
  for (f in c("bing_library_version", "yandex_library_version",
              "corpus_cells_sha256")) {
    expect_identical(u_manifest[[paste0("since_", f)]],
                     since[[paste0("new_", f)]])
  }
  for (t in c("a", "b")) {
    path <- file.path(u$UR_SINCE, paste0("tier-", t, ".tsv"))
    expect_identical(
      u_manifest[[paste0("input_since_tier_", t)]],
      paste0("dev/union-replay/", path, " ", u_file_sha(file.path(u_here,
                                                                  path)))
    )
  }
})

test_that("the runner is the tagged one with five pin lines changed", {
  fields <- rn$rn_fields(Sys.getenv("UNION_REPLAY_BING"))
  expect_identical(unname(u_manifest[names(fields)]), unname(fields))
  expect_identical(nrow(rn$RN_LINES), 5L)
  for (f in rn$rn_files(Sys.getenv("UNION_REPLAY_BING"))) {
    was <- u$ur_text(f$tagged)
    is <- u$ur_text(f$run)
    expect_length(is, length(was))
    expect_true(all(grepl("77483be|^UNIFIED_PIN_TREE", was[was != is])))
  }
  expect_true(u$UR_PIN %in% rn$RN_LINES$to)
  wrong <- data.frame(line = 1L, from = "b", to = "c")
  expect_error(rn$rn_change(charToRaw("a\n"), wrong), "line 1 does not hold")
  expect_error(rn$rn_change(charToRaw("bb\n"), wrong), "line 1 does not hold")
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
    c(cells = 1268L, unanimous = 951L, split = 317L, in_contract = 1263L,
      in_contract_unanimous = 946L, in_contract_split = 317L)
  )
  expect_identical(
    u$ur_rates(u_since[u_since$tier == "B", ])[["in_contract_split"]], 320L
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

test_that("the tier tables are the corpus's, with its fragment cells", {
  take <- c("id", "origin", "dimension", "native_token", "fragment",
            "body_sha256", "path_query_sha256")
  expect_identical(rbind(u_tier_a, u_tier_b)[take],
                   u$ur_as_read(u_new[take]))
  expect_error(u$ur_from_tables(u_tier_b, u_tier_a, u_corpus, u_bodies),
               "not the corpus's")
})

test_that("both change tables are recomputed, with class, cause and source", {
  expect_setequal(names(u_bodies), u_corpus$body_sha256)
  for (x in u_tables) {
    none <- data.frame(decision = x$table$none_decision,
                       line = x$table$none_line)
    expect_identical(nrow(x$live), nrow(x$table))
    live <- u$ur_classify(x$live, none, u_bodies, u_targets, x$masked,
                          x$causes)
    live$row <- NULL
    expect_identical(u$ur_as_read(live), x$table)
  }
})

test_that("this tree's package repeats the changed legs in both URL modes", {
  for (x in u_tables) {
    for (mode in c("rfc3986", "none")) {
      live <- u$ur_evaluate(x$live, u_bodies, u_targets, mode,
                            robotstxtr::robots_evaluate_text_v1)
      pre <- if (mode == "none") "none" else "new"
      expect_identical(live$decision, x$table[[paste0(pre, "_decision")]])
      expect_identical(live$line, x$table[[paste0(pre, "_line")]])
    }
  }
})

test_that("the full Tier B records are compared, not only the tables", {
  b <- u_corpus$tier == "B"
  start <- u$ur_run(u_corpus[b, ], u$ur_records(u_blobs$tier_b_77483be)$rows)
  step <- u$ur_read(file.path(u_here, u$UR_SINCE,
                              "changes-since-77483be.tsv"))
  table <- u$ur_read(file.path(u_here, u$UR_SINCE, "tier-b.tsv"))
  before <- u$ur_since_records(start, step, table)
  # One change left out, or one that starts from another rule, stops it.
  one <- which(step$tier == "B")[[1L]]
  expect_error(u$ur_since_records(start, step[-one, ], table),
               "not the committed table")
  other <- step
  other$old_rule_sha256[[one]] <- "other"
  expect_error(u$ur_since_records(start, other, table),
               "does not start from the record")
  # The new side with each change of the table, and nothing else.
  now <- before
  recent <- u_recent[u_recent$tier == "B", ]
  new <- c(decision = "new_decision", reason = "new_reason",
           matched_line = "new_line",
           matched_rule_value_sha256 = "new_rule_sha256")
  for (f in names(new)) {
    for (l in c("bing", "yandex")) {
      rows <- recent[recent$leg == l, ]
      at <- match(rows$new_id, now$id)
      now[[paste(l, f, sep = "_")]][at] <- rows[[new[[f]]]]
    }
  }
  expect_no_error(u$ur_same_legs(before, now, u_recent))
  # A digest or a reason that alone changed is not in the tables and stops it.
  quiet <- match(FALSE, now$id %in% recent$new_id)
  for (f in c("bing_matched_rule_value_sha256", "yandex_reason")) {
    moved <- now
    moved[[f]][[quiet]] <- "other"
    expect_error(u$ur_same_legs(before, moved, u_recent), "on other legs")
  }
  # The same for the rule of a leg that is listed.
  listed <- match(recent$new_id[recent$leg == "bing"][[1L]], now$id)
  moved <- now
  moved$bing_matched_rule_value_sha256[[listed]] <- "other"
  expect_error(u$ur_same_legs(before, moved, u_recent), "on other legs")
})

test_that("the mask for an inert letter needs the URL changed with the rule", {
  rows <- u_recent_live[u_recent$cause == "bing-inert-added", ]
  expect_identical(nrow(rows), 9L)
  evaluate <- robotstxtr::robots_evaluate_text_v1
  paired <- lapply(u_targets, function(t) {
    charToRaw(u$ur_mask_inert(rawToChar(t)))
  })
  for (i in seq_len(nrow(rows))) {
    row <- rows[i, ]
    body <- stats::setNames(
      list(u$ur_mask_body("bing-inert-added", u_bodies[[row$body_sha256]],
                          row$token)), row$body_sha256
    )
    alone <- u$ur_evaluate(row, body, u_targets, "rfc3986", evaluate)
    both <- u$ur_evaluate(row, body, paired, "rfc3986", evaluate)
    expect_identical(c(alone$decision, alone$line), c("allow", "none"))
    expect_identical(c(both$decision, both$line),
                     c(row$old_decision, row$old_line))
  }
})

test_that("since 8d9dcce 188 legs changed, each through one shown cause", {
  expect_identical(
    c(table(paste(u_recent$leg, u_recent$tier, u_recent$cause))),
    c("bing A bing-added-field-name" = 78L, "bing A bing-body-limit" = 1L,
      "bing A bing-crawl-delay-line" = 2L, "bing A bing-inert-added" = 6L,
      "bing A bing-name-suffix" = 6L, "bing A bing-no-colon-rule" = 18L,
      "bing A bing-single-word-line" = 2L,
      "bing B bing-added-field-name" = 41L,
      "bing B bing-crawl-delay-line" = 1L, "bing B bing-index-allow" = 1L,
      "bing B bing-inert-added" = 3L, "bing B bing-no-colon-rule" = 11L,
      "bing B bing-single-word-line" = 1L,
      "yandex A yandex-additional-name" = 2L,
      "yandex A yandex-no-colon-line" = 10L,
      "yandex B yandex-no-colon-line" = 5L)
  )
  expect_identical(u_tables[[2L]]$masked, u_recent$cause)
  # Without the masks every row stays in the table, unresolved.
  none <- data.frame(decision = u_recent$none_decision,
                     line = u_recent$none_line)
  got <- u$ur_classify(u_recent_live, none, u_bodies, u_targets,
                       rep("none", 188L), u$UR_CAUSES[0L, ])
  expect_identical(got$class, rep("unresolved", 188L))
  # The first table has both kinds of cause.
  shown <- u_changes$cause %in% u$UR_MASKS$cause
  expect_identical(sort(unique(u_changes$cause[shown])),
                   c("bing-index-allow", "bing-no-colon-rule"))
})

test_that("the coverage table is recomputed", {
  live <- u$ur_coverage(u_new, u_bodies, u_targets)
  expect_identical(u$ur_as_read(live), u_coverage)
})

test_that("the exclusion table is recomputed", {
  commit <- u_head[["yandex_corpus_commit"]]
  yandex <- u$ur_yandex_exclusions(Sys.getenv("UNION_REPLAY_YANDEX"), commit)
  live <- u$ur_exclusion_table(u_old, u_new, u_at, yandex)
  expect_identical(u$ur_as_read(live), u_exclusions)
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
    c("contract change" = 1074L, "matcher correction" = 111L,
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
u_fixture <- function(leg, gone, body, line, rule, target,
                      token = "bingbot") {
  d <- if (gone) c("disallow", "allow") else c("allow", "disallow")
  at <- if (gone) c(line, "none") else c("none", line)
  sha <- u$ur_sha(charToRaw(rule))
  rule <- if (gone) c(sha, "none") else c("none", sha)
  list(
    row = data.frame(
      leg = leg, token = token, old_decision = d[[1L]],
      new_decision = d[[2L]],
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
  "bing-misspelled-field" = u_fixture(
    "bing", FALSE, "User-agent: *\nDisalow: /x\n", "2", "/x", "/x"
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
u_class <- function(f, causes = u$UR_CAUSES, none = NULL, masked = "none") {
  if (is.null(none)) {
    none <- data.frame(decision = f$row$new_decision, line = f$row$new_line)
  }
  u$ur_classify(f$row, none,
                stats::setNames(list(f$body), f$row$body_sha256),
                stats::setNames(list(f$target), f$row$path_query_sha256),
                masked, causes)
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

# A small file per mask: the crawler, the body, the target, the answer of the
# library before the change, with its line, and the answer now.
u_euro <- rawToChar(as.raw(c(0xe2, 0x82, 0xac)))
u_shown <- list(
  "bing-added-field-name" = c(
    "bingbot", "User-agent: *\nDISALOW: /x\n", "/x", "allow none",
    "disallow 2"
  ),
  "bing-no-colon-rule" = c(
    "bingbot", "User-agent: *\nDisallow /x\n", "/x", "allow none",
    "disallow 2"
  ),
  "bing-single-word-line" = c(
    "bingbot", "User-agent: bingbot\nFoobar\nUser-agent: b\nDisallow: /x\n",
    "/x", "allow none", "disallow 4"
  ),
  "bing-crawl-delay-line" = c(
    "bingbot",
    "User-agent: bingbot\nCrawl-delay 5\nUser-agent: b\nDisallow: /x\n",
    "/x", "disallow 4", "allow none"
  ),
  "bing-name-suffix" = c(
    "bingbot", "User-agent: bingbot2\nDisallow: /x\n", "/x", "allow none",
    "disallow 2"
  ),
  "bing-inert-added" = c(
    "bingbot", paste0("User-agent: *\nDisallow: /", u_euro, "\n"),
    paste0("/", u_euro), "disallow 2", "allow none"
  ),
  "bing-body-limit" = c(
    "bingbot", paste0("User-agent: *\n#", strrep("p", 512000L),
                      "\nDisallow: /x\n"), "/x", "disallow 3", "allow none"
  ),
  "bing-index-allow" = c(
    "bingbot", "User-agent: *\nDisallow: /\nAllow: /index.html\n", "/",
    "disallow 2", "allow 3"
  ),
  "yandex-no-colon-line" = c(
    "Yandex", "User-agent: Yandex\nFoobar\nUser-agent: b\nDisallow: /x\n",
    "/x", "allow none", "disallow 4"
  ),
  "yandex-additional-name" = c(
    "YandexAdditionalBot", "User-agent: YandexAdditional\nDisallow: /x\n",
    "/x", "allow none", "disallow 2"
  )
)

test_that("each mask shows its own change on a small file, and only that", {
  expect_setequal(names(u_shown), u$UR_MASKS$cause)
  evaluate <- robotstxtr::robots_evaluate_text_v1
  for (name in names(u_shown)) {
    x <- u_shown[[name]]
    old <- strsplit(x[[4L]], " ", fixed = TRUE)[[1L]]
    body <- charToRaw(x[[2L]])
    target <- charToRaw(x[[3L]])
    row <- data.frame(
      leg = u$UR_MASKS$leg[u$UR_MASKS$cause == name], token = x[[1L]],
      old_decision = old[[1L]], old_line = old[[2L]],
      body_sha256 = u$ur_sha(body), path_query_sha256 = u$ur_sha(target)
    )
    bodies <- stats::setNames(list(body), row$body_sha256)
    targets <- stats::setNames(list(target), row$path_query_sha256)
    now <- u$ur_evaluate(row, bodies, targets, "rfc3986", evaluate)
    expect_identical(paste(now$decision, now$line), x[[5L]], label = name)
    expect_identical(u$ur_masked(row, bodies, targets, evaluate), name)
    rest <- u$UR_MASKS[u$UR_MASKS$cause != name, ]
    expect_identical(u$ur_masked(row, bodies, targets, evaluate, rest), "none",
                     label = name)
    # An old answer that was another one is not explained.
    row$old_line <- "9"
    expect_identical(u$ur_masked(row, bodies, targets, evaluate), "none")
  }
})

test_that("a mask leaves the other lines and every line end alone", {
  body <- charToRaw("User-agent: a\r\nFoobar\rUser-agent: b\n\nAllow: /")
  expect_identical(
    rawToChar(u$ur_mask_body("yandex-no-colon-line", body, "Yandex")),
    "User-agent: a\r\nX: x\rUser-agent: b\n\nAllow: /"
  )
  for (cause in setdiff(u$UR_MASKS$cause, c("yandex-no-colon-line",
                                            "bing-single-word-line"))) {
    expect_identical(u$ur_mask_body(cause, body, "bingbot"), body)
  }
  expect_error(u$ur_mask_body("other", body, "bingbot"), "no mask for other")
})

test_that("a run made on another corpus stops the replay", {
  corpus <- list(header = list(cells_sha256 = "a"))
  run <- function(sha) list(header = list(corpus_cells_sha256 = sha))
  expect_no_error(u$ur_same_cells(corpus, list(run("a"), run("a"))))
  expect_error(u$ur_same_cells(corpus, list(run("a"), run("b"))),
               "another corpus")
})

test_that("the misspelled-field cause covers each way an answer changes", {
  hit <- function(body, old, new, token = "bingbot") {
    u$ur_by_misspelled(u$ur_lines(charToRaw(body)), c(old, new), token)
  }
  # A misspelled rule decides.
  expect_true(hit("User-agent: *\nDisalow: /x\n", NA, 2L))
  # A misspelled agent line opens the group of the deciding rule, alone or
  # joined to a `User-agent` line.
  expect_true(hit("Useragent: bingbot\nDisallow: /x\n", NA, 2L))
  expect_true(hit("User agent: bingbot\n\nUser-agent: b\nDisallow: /x\n", NA,
                  4L))
  # The same where the line that names the token is spelled right.
  expect_true(hit("User agent: b\nUser-agent: bingbot\nDisallow: /x\n", NA,
                  3L))
  # It takes the rules below it away from the group above: a Disallow, or an
  # Allow that won before.
  taken <- "User-agent: bingbot\nDisallow: /a\nUser agent: b\n%s: /a/b\n"
  expect_true(hit(sprintf(taken, "Disallow"), 4L, NA))
  expect_true(hit(sprintf(taken, "Allow"), 4L, 2L))
  # Its group replaces the `*` group.
  star <- "User-agent: *\nDisallow: /\n%s: BingBot/2.0\nDisallow: /x\n"
  expect_true(hit(sprintf(star, "Useragent"), 2L, NA))
  expect_false(hit(sprintf(star, "Useragents"), 2L, NA))
  expect_false(hit(paste0(sprintf(star, "Useragent"),
                          "User-agent: bingbot\nAllow: /y\n"), 2L, NA))
  # A name that only a later version reads is another cause.
  expect_false(hit("User-agent: *\nDISALOW: /x\n", NA, 2L))
  # A misspelled line that has no part in the answer explains nothing.
  expect_false(hit("User-agent: *\nDisalow: /y\nDisallow: /x\n", NA, 3L))
  expect_false(hit(paste0("Useragent: b\nDisallow: /y\n",
                          "User-agent: *\nDisallow: /x\n"), NA, 4L))
})

test_that("the misspelled names are the ones this tree's package reads", {
  other <- c("DisaLow", "Alow", "disallowaitraining", "ALLOWAITRAINING",
             "Useragents", "user-agents")
  names <- c(u$UR_BING_NAMES$name, other)
  Encoding(names) <- "unknown"
  agent <- c(u$UR_BING_NAMES$agent, grepl("^[Uu]", other))
  allow <- grepl("^allow|^alow", names, ignore.case = TRUE, useBytes = TRUE)
  since <- c("0.3.0", "0.4.0", "0.6.0")
  for (token in c("bingbot", "adidxbot", "OtherBot")) {
    live <- vapply(seq_along(names), function(i) {
      body <- if (agent[[i]]) {
        paste0("User-agent: ", token, "\nDisallow: /y\n", names[[i]],
               ": other\nDisallow: /x\n")
      } else {
        paste0("User-agent: ", token, "\n", if (allow[[i]]) "Disallow: /\n",
               names[[i]], ": /x\n")
      }
      robotstxtr::robots_evaluate_text_v1(
        body, "https://example.com/x", token, "bing", "bing"
      )$results$url_decision
    }, character(1L))
    # A name that is read adds the rule, or takes it to the other group.
    read <- live == ifelse(agent | allow, "allow", "disallow")
    listed <- u$ur_misspelled(paste0(names, ": x"), token, TRUE, since) |
      u$ur_misspelled(paste0(names, ": x"), token, FALSE, since)
    expect_identical(read, listed, label = token)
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

test_that("the value of a rule is read with and without a colon", {
  expect_identical(u$ur_rule("Disallow: /x # n"), "/x")
  expect_identical(u$ur_rule("Disallow   /x # a: b"), "/x")
  expect_identical(u$ur_rule("Disallow /a:/b"), "/b")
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
  # A line with text and no colon is skipped; a comment hides a colon.
  expect_false(gap("User-agent: a", "Foobar", "User-agent: b", "Disallow: /"))
  expect_false(gap("User-agent: a", "Foo # a: b", "User-agent: b",
                   "Disallow: /"))
  expect_true(gap("User-agent: a", ": x", "User-agent: b", "Disallow: /"))
  expect_true(gap("User-agent: a", "Foobar", "", "User-agent: b",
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
  # A target that is not UTF-8 is evaluated, and alike whether its string is
  # marked as bytes or not (#143). Until then the marked one was refused.
  expect_true(all(cells$status == "ok"))
  one <- function(family) {
    x <- cells[cells$family == family, ]
    x <- x[order(x$witness, x$mode, x$backend), ]
    rownames(x) <- NULL
    x[c("target_hex", "mode", "backend", "decision", "line")]
  }
  expect_identical(one("invalid-utf8-target"), one("invalid-utf8-unmarked"))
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
  # Bing opens the folder of an index page too since 0.6.0 (#81); Yandex gives
  # another answer in the 13 cases that need it.
  other <- table(rows$backend, rows$effect)[, "not as the Google reference"]
  expect_identical(c(other), c(bing = 0L, google = 0L, yandex = 13L))
})

test_that("the case-file escapes decode to their bytes", {
  expect_identical(e$ue_bytes("a\\n\\x00\\\\b"),
                   as.raw(c(0x61, 0x0a, 0x00, 0x5c, 0x62)))
  expect_identical(e$ue_bytes("\\{61*3}/"), charToRaw("aaa/"))
  expect_identical(e$ue_bytes("/plain"), charToRaw("/plain"))
})
