skip_if_not_installed("jsonlite")
source(file.path(spec_dir(), "ai-readers", "family.R"), local = TRUE)
source(file.path(spec_dir(), "reader-map.R"), local = TRUE)
readers <- robots_engine_contract_v1()$readers
reference <- reader_map(spec_dir(), readers)
ai <- reference$ai

test_that("each public reader has a target and a nonempty decision scope", {
  ids <- engine_readers_ids_v1()
  expect_named(reference$profiles, ids)
  expect_setequal(names(reference$compliance), setdiff(ids, "gemini"))
  for (profile in reference$profiles) {
    expect_identical(profile$version, "1")
    expect_true(nzchar(profile$target))
  }
  expect_equal(reference$compliance$rfc9309$multiple, 11)
  expect_equal(reference$compliance$bing$absent, 47)
  expect_identical(reference$compliance$chatgpt$tokens, "ChatGPT-User")
  expect_equal(reference$corpora$bing$case_count, 243)
  expect_equal(reference$corpora$yandex$case_count, 564)
  missing <- readers
  missing$readers <- readers$readers[readers$readers$reader != "bing", ]
  expect_error(reader_map(spec_dir(), missing), "Incomplete reader coverage")
  extra <- readers
  extra$readers$reader[1L] <- "unmapped"
  expect_error(reader_map(spec_dir(), extra), "Incomplete reader coverage")
  swapped <- readers
  pair <- match(c("claude", "chatgpt"), readers$readers$reader)
  swapped$readers$surface[pair] <- rev(readers$readers$surface[pair])
  expect_error(reader_map(spec_dir(), swapped), "API target mismatch")
})

test_that("every decisive ask keeps its identity and original surface", {
  asks <- ai$asks
  expect_equal(nrow(asks), 204)
  expect_equal(sum(asks$verdict == "refused_unconfirmed"), 17)
  expect_equal(sum(asks$verdict == "inconclusive"), 1)
  expect_equal(nrow(ai$decisions), 186)
  for (v in c("allow", "disallow")) {
    verdict <- if (v == "allow") "read" else "refused"
    expect_identical(ai$decisions$id[ai$decisions$decision == v],
                     asks$id[asks$verdict == verdict])
  }
  for (kind in c("refused_unconfirmed", "inconclusive")) {
    unknown <- asks[asks$verdict == kind, ]
    expect_error(ai_decisions(unknown), "Empty AI decision scope")
    bad <- reference
    claim <- ai$decisions[1L, ]
    claim$id <- unknown$id[1L]
    bad$ai$decisions <- rbind(ai$decisions, claim)
    expect_error(render_reader_map(bad), "confirmed asks")
  }
  bad <- reference
  bad$ai$decisions$surface[ai$decisions$surface == "chatgpt-chat"] <-
    "openai-api"
  expect_error(render_reader_map(bad), "mismatch in surface")
  bad <- reference
  bad$ai$decisions$decision[1L] <- "allow"
  expect_error(render_reader_map(bad), "mismatch in decision")
})

test_that("a binding inference cannot overwrite an API observation", {
  before <- render_reader_map(reference)
  expect_identical(before, render_reader_map(reference))
  expect_true(any(grepl("raw_space, unmeasured", before, fixed = TRUE)))
  changed <- reference
  changed$ai$rules$value[ai$rules$agent == "gemini"] <- "another hypothesis"
  after <- render_reader_map(changed)
  expect_match(after[before != after], "another hypothesis")
  expect_identical(sum(before != after), 1L)
  measured <- grep("Measured outcome", after, value = TRUE, fixed = TRUE)
  expect_match(measured, "refused.*disallow")
})

test_that("a tester conflict remains visible beside the production verdict", {
  live <- data.frame(case_id = reference$example$case_id, token = "bingbot",
                     surface = "Bingbot", decision = "disallow",
                     source = "synthetic repeat", controlled = TRUE,
                     repeated = TRUE)
  compare <- function(x) {
    grep("Live Bingbot", render_reader_map(reference, x), value = TRUE,
         fixed = TRUE)
  }
  expect_match(compare(NULL), "tester .*allow.*Bingbot .*gap")
  expect_match(compare(live), "tester .*allow.*Bingbot .*disallow")
  expect_match(compare(transform(live, controlled = FALSE)), "gap")
  expect_match(compare(transform(live, repeated = FALSE)), "gap")
  expect_match(compare(rbind(live, transform(live, decision = "allow"))), "gap")
  mixed <- rbind(live, transform(live, decision = "allow", repeated = FALSE,
                                 source = "one ask"))
  expect_match(compare(mixed), "Bingbot .*disallow")
  lines <- render_reader_map(reference, mixed)
  expect_match(grep("synthetic repeat", lines, value = TRUE, fixed = TRUE),
               "controlled=TRUE, repeated=TRUE")
  expect_match(grep("one ask", lines, value = TRUE, fixed = TRUE),
               "controlled=TRUE, repeated=FALSE")
  expect_error(compare(transform(live, surface = "tester")))
  expect_error(compare(transform(live, token = "adidxbot")))
})
