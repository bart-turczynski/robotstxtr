#!/usr/bin/env Rscript
# check-policy-anchors v3
#
# Every `design/engine-profiles.md#x`, `design/rfc9309-matcher.md#x` and
# `design/sitemap-url-crawler-readings.md#x` string in R/*.R must name an
# anchor that its document defines as `<a id="x"></a>`.
# The v1 engine returns these strings as `policy_source` and
# `group_selection_source`, which callers keep, so a renamed heading or a
# dropped anchor would leave each result that names it pointing at nothing
# (ROBO-njliiuhz; the rfc9309 matcher's selection source, ROBO-tcgppljp;
# observed live-probe sources, ROBO-jcerqtoq). The
# headings slug to other names, so the anchors are explicit in the documents.
#
#   Rscript scripts/check-policy-anchors.R [root]   # root defaults to "."
#
# A cheap gate of the fleet-ci local gate (.fleet-ci.yml). Base R only. Exit 1
# on any dangling reference, naming it by file and line, on a checked document
# that is missing, and on finding no reference to a checked document at all,
# which would let the check pass vacuously. The optional root points the check
# at a copy of the tree, for the red cases.

doc_rels <- file.path(
  "design",
  c(
    "engine-profiles.md",
    "rfc9309-matcher.md",
    "sitemap-url-crawler-readings.md"
  )
)
tag_pattern <- "<a[[:space:]]+id=\"[^\"]+\""

args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args)) args[[1L]] else "."
r_dir <- file.path(root, "R")
r_files <- sort(list.files(r_dir, pattern = "[.]R$", full.names = TRUE))

if (!length(r_files)) {
  cat("check-policy-anchors: no R/*.R files under ", r_dir, "\n", sep = "")
  quit(status = 1L)
}
r_lines <- lapply(r_files, readLines, warn = FALSE)

failed <- FALSE
counts <- integer()
for (doc_rel in doc_rels) {
  doc <- file.path(root, doc_rel)
  if (!file.exists(doc)) {
    cat("check-policy-anchors: ", doc, " is missing\n", sep = "")
    quit(status = 1L)
  }
  ref_pattern <- paste0(gsub(".", "[.]", doc_rel, fixed = TRUE),
                        "#[A-Za-z0-9_-]+")

  # The anchor ids the document defines.
  doc_text <- paste(readLines(doc, warn = FALSE), collapse = "\n")
  tags <- regmatches(
    doc_text, gregexpr(tag_pattern, doc_text, useBytes = TRUE)
  )[[1L]]
  defined <- sub("\"$", "", sub("^<a[[:space:]]+id=\"", "", tags))

  # Every reference in R/*.R, with its file and line.
  refs <- do.call(rbind, lapply(seq_along(r_files), function(k) {
    lines <- r_lines[[k]]
    hits <- regmatches(lines, gregexpr(ref_pattern, lines, useBytes = TRUE))
    data.frame(
      where = sprintf(
        "%s:%d", file.path("R", basename(r_files[[k]])),
        rep(seq_along(lines), lengths(hits))
      ),
      anchor = sub("^.*#", "", unlist(hits)),
      stringsAsFactors = FALSE
    )
  }))

  if (!nrow(refs)) {
    cat(sprintf(paste0(
      "check-policy-anchors: no %s#x reference in R/*.R; ",
      "the check would pass vacuously\n"
    ), doc_rel))
    quit(status = 1L)
  }

  dangling <- !refs$anchor %in% defined
  if (any(dangling)) {
    cat(sprintf(
      paste0(
        "check-policy-anchors: %s names %s#%s, ",
        "which %s does not define as <a id=\"%s\"></a>\n"
      ),
      refs$where[dangling], doc_rel, refs$anchor[dangling], doc_rel,
      refs$anchor[dangling]
    ), sep = "")
    failed <- TRUE
  }
  counts[[doc_rel]] <- nrow(refs)
}

if (failed) {
  cat("Add the anchor to its heading or bullet, or fix the reference.\n")
  quit(status = 1L)
}
cat(sprintf(
  "check-policy-anchors: %d references in R/ resolve to anchors in %s\n",
  counts, names(counts)
), sep = "")
