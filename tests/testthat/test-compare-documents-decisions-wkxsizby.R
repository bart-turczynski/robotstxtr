# ROBO-wkxsizby: robots_compare_documents(), delivery unit 3 of
# design/document-comparison.md (decisions across readers): `cells`,
# `document_cells`, `pair_readers`, `decision_changes` and caller probes.
# Offline: every document is a `body` or `text` row.

# --- Pin: evaluate_rows_v1() reads each row's own evidence row ----------------

# Three evidence rows, listed in an order unlike the rows' source order, so a
# row that read the evidence by its own position would read another body.
test_that("evaluate_rows_v1() matches each row to its own source's body", {
  bodies <- list(
    s3 = "User-agent: *\nAllow: /\nDisallow: /c\n",
    s1 = "User-agent: *\nDisallow: /a\n",
    s2 = "User-agent: *\nDisallow: /b\n"
  )
  evidence <- do.call(rbind, lapply(names(bodies), function(id) {
    supplied_evidence_v1(charToRaw(bodies[[id]]), id)
  }))
  source_id <- c("s2", "s1", "s3", "s1", NA, "s2", "s3")
  url <- paste0("https://x.test/", c("b", "a", "c", "b", "a", "a", "b"))
  url_valid <- !is.na(source_id)
  n <- length(url)
  res <- evaluate_rows_v1(
    url, rep("ExampleBot", n), rep("google", n), rep("google", n), source_id,
    evidence, url_valid, rep(TRUE, n), NA_character_, NA_real_, NA_integer_,
    NA, NA_character_, url_normalization = "rfc3986"
  )
  expect_identical(res$source_id, source_id)
  expect_identical(
    res$url_decision,
    c("disallow", "disallow", "disallow", "allow", NA, "allow", "allow")
  )
  expect_identical(
    res$matched_line, c(2L, 2L, 3L, NA, NA, NA, 2L)
  )
  expect_identical(
    res$matched_rule_type,
    c("disallow", "disallow", "disallow", "none", "unknown", "none", "allow")
  )
})
