# Writes the generated blocks of design/backend-comparison.md from committed
# files: the evidence inventory, the union replay's results, the vendored
# manifests and impact.tsv beside this file. Base R only; no network, no
# sibling checkout, no package build.
#
#   Rscript dev/backend-comparison/build.R           # rewrite the blocks
#   Rscript dev/backend-comparison/build.R --check   # exit 1 when one is stale
#
# --root=DIR reads and writes another tree (the tests use it). A block is the
# text between `<!-- generated: NAME -->` and `<!-- end: NAME -->`; everything
# outside the markers is written by hand.

BC_PAGE <- "design/backend-comparison.md"
BC_LEDGER <- "design/backend-evidence-inventory.tsv"
BC_IMPACT <- "dev/backend-comparison/impact.tsv"
BC_REPLAY <- "dev/union-replay/results-ee55c1f"
BC_VENDOR <- "inst/vendor"

BC_SCHEMA <- "backend-evidence-inventory/1"
BC_LEDGER_COLUMNS <- c(
  "schema", "row_id", "row_kind", "mechanism", "engine", "case_ids",
  "body_target", "token", "evidence_kind", "evidence_label", "lifecycle",
  "disposition", "provenance", "evidence_date", "owning_issue", "next_action"
)
BC_IMPACT_COLUMNS <- c(
  "surface", "old_identity", "new_identity", "what_changed", "evidence",
  "effect_on_study_files", "not_covered"
)
# The six evidence kinds, their label and their column heading.
BC_KINDS <- data.frame(
  kind = c("source-prediction", "upstream-executed", "local-library",
           "tester-submitted", "tester-served", "crawler-verified"),
  label = c("INFERRED", "TESTED", "TESTED", "OBSERVED", "OBSERVED",
            "OBSERVED"),
  heading = c("Source read", "Upstream run", "Local library",
              "Tester, pasted body", "Tester, served file", "Crawler"),
  stringsAsFactors = FALSE
)
BC_DISPOSITIONS <- c(
  "faithful-difference", "local-fidelity-gap", "contradicted-claim",
  "unresolved-case", "refuted-candidate", "out-of-contract"
)
BC_ROW_KINDS <- c("mismatch-class", "audit-family", "finding", "nonclaim",
                  "exclusion", "untested")
BC_ENGINES <- c("google", "bing", "yandex", "all")
BC_EFFECTS <- c("measured in the study project (NEWS-ghmvpjnl)",
                "not measured")

# One row per cause in changes.tsv, in the order of the page. A cause that is
# not here stops the build: the page would not explain it.
BC_CAUSES <- c(
  "yandex-stack-end" = paste(
    "Any other line with a colon, a blank line or a comment ends a run of",
    "User-agent lines"
  ),
  "yandex-escape" =
    "Escapes in the target are normalized, escapes in the rule are not",
  "yandex-non-ascii" = paste(
    "Raw non-ASCII bytes in the target are escaped, so a raw rule matches",
    "nothing"
  ),
  "yandex-precolon-space" = "A space or tab before the colon is ignored",
  "bing-inert-non-ascii" =
    "A rule with a character of the measured inert set is ignored",
  "bing-misspelled-field" = paste(
    "A field name misspelled in one of eleven exact ways, such as Disalow, is",
    "obeyed (the names read since 0.3.0)"
  ),
  "bing-no-colon-rule" = paste(
    "A rule without a colon, such as Disallow /x, is obeyed in a few exact",
    "forms"
  ),
  "bing-index-allow" =
    "An Allow of an index page, such as /index.html, opens its folder too",
  "google-body-limit" =
    "Only the first 512,000 bytes are read, not 524,288",
  "url-normalization-rfc3986" =
    "robotstxtr removes literal dot segments from the URL before matching",
  "foreign-token-decided" = paste(
    "The Bing and Yandex backends decide any RFC 9309 identifier token, such",
    "as Claude-User, not only their own"
  )
)

bc_stop <- function(...) stop(..., call. = FALSE)

bc_lines <- function(path) {
  if (!file.exists(path)) bc_stop("missing file: ", path)
  readLines(path, encoding = "UTF-8", warn = FALSE)
}

# A tab-separated file whose header must be `columns` (or anything, for NULL).
bc_tsv <- function(path, columns = NULL) {
  lines <- bc_lines(path)
  # The sentinel keeps an empty last field, which strsplit() would drop.
  fields <- strsplit(paste0(lines, "\tEND"), "\t", fixed = TRUE)
  fields <- lapply(fields, function(f) f[-length(f)])
  head <- fields[[1L]]
  if (!is.null(columns) && !identical(head, columns)) {
    bc_stop(basename(path), ": the header is not the expected columns")
  }
  bad <- which(lengths(fields) != length(head))
  if (length(bad) > 0L) {
    bc_stop(basename(path), " line ", bad[[1L]], ": ",
            length(fields[[bad[[1L]]]]), " fields, not ", length(head))
  }
  out <- lapply(seq_along(head), function(i) {
    vapply(fields[-1L], `[[`, character(1L), i)
  })
  names(out) <- head
  as.data.frame(out, stringsAsFactors = FALSE)
}

bc_dcf <- function(path) {
  if (!file.exists(path)) bc_stop("missing file: ", path)
  read.dcf(path)[1L, ]
}

bc_split <- function(x, by) strsplit(x, by, fixed = TRUE)[[1L]]

# --- Checks -----------------------------------------------------------------

bc_check_row <- function(row) {
  at <- function(...) bc_stop("inventory row ", row$row_id, ": ", ...)
  if (row$schema != BC_SCHEMA) at("schema ", row$schema)
  if (!row$row_kind %in% BC_ROW_KINDS) at("unknown row_kind ", row$row_kind)
  if (!row$disposition %in% BC_DISPOSITIONS) {
    at("unknown disposition ", row$disposition)
  }
  if (!all(trimws(bc_split(row$engine, ";")) %in% BC_ENGINES)) {
    at("unknown engine ", row$engine)
  }
  if (!grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", row$evidence_date)) {
    at("evidence_date ", row$evidence_date)
  }
  kinds <- bc_split(row$evidence_kind, "+")
  if (identical(kinds, "none")) kinds <- character()
  unknown <- setdiff(kinds, BC_KINDS$kind)
  if (length(unknown) > 0L) at("unknown evidence_kind ", unknown[[1L]])
  engine_kinds <- c("tester-submitted", "tester-served", "crawler-verified")
  if (grepl("substituted", row$token, fixed = TRUE) &&
        any(kinds %in% engine_kinds)) {
    at("a substituted token is a library statement and cannot have a tester",
       " or crawler kind")
  }
  labels <- setdiff(bc_split(row$evidence_label, "+"),
                    c("not-tested", "not-testable"))
  wanted <- unique(BC_KINDS$label[BC_KINDS$kind %in% kinds])
  if (!setequal(labels, wanted)) {
    at("evidence_label ", row$evidence_label, " does not fit evidence_kind ",
       row$evidence_kind)
  }
}

bc_check_ledger <- function(ledger) {
  twice <- ledger$row_id[duplicated(ledger$row_id)]
  if (length(twice) > 0L) bc_stop("inventory row ", twice[[1L]], " is twice")
  for (i in seq_len(nrow(ledger))) bc_check_row(as.list(ledger[i, ]))
}

# The counts of a manifest field such as "tier A=41; tier B=61".
bc_figures <- function(value) {
  parts <- strsplit(bc_split(value, "; "), "=", fixed = TRUE)
  out <- vapply(parts, function(p) as.integer(p[[2L]]), integer(1L))
  names(out) <- vapply(parts, `[[`, character(1L), 1L)
  out[order(names(out), method = "radix")]
}

bc_tally <- function(x) {
  keys <- sort(unique(x), method = "radix")
  out <- vapply(keys, function(k) sum(x == k), integer(1L))
  names(out) <- keys
  out
}

bc_check_replay <- function(changes, manifest) {
  same <- function(name, got) {
    want <- bc_figures(manifest[[name]])
    if (!identical(got, want)) {
      bc_stop("changes.tsv does not add up to the replay manifest's ", name,
              ": ", paste0(names(got), "=", got, collapse = "; "))
    }
  }
  same("changed_legs", bc_tally(paste(changes$class, "tier", changes$tier)))
  decided <- changes[changes$class != "contract change", ]
  cells <- decided[!duplicated(decided$old_id), ]
  same("changed_cells", bc_tally(paste("tier", cells$tier)))
  if (length(unique(decided$cause)) != as.integer(manifest[["mechanisms"]])) {
    bc_stop("changes.tsv does not add up to the replay manifest's mechanisms")
  }
  unknown <- setdiff(changes$cause, names(BC_CAUSES))
  if (length(unknown) > 0L) {
    bc_stop("changes.tsv has a cause the page does not explain: ",
            unknown[[1L]])
  }
}

# The replay describes the vendored backends only while their identities are
# the manifest's. This fails after the next re-vendor, by design: a new replay
# or a new statement is due then.
bc_check_identities <- function(manifest, bing, yandex, google) {
  m <- function(name) manifest[[paste0("new_", name)]]
  want <- c(
    bing = paste0(
      "robotstxtbing/", m("bing_library_version"),
      "+payload.", m("bing_payload_commit"),
      ";contract=", bing[["SiblingContractId"]],
      ";contract-rev=", m("bing_contract_revision"),
      ";parser=", bing[["SiblingParserRevision"]],
      ";bingbot=", m("bing_bingbot_profile_revision"),
      ";adidxbot=", m("bing_adidxbot_profile_revision"),
      ";manifest=", m("bing_release_manifest_sha256")
    ),
    yandex = paste0(
      "robotstxtyandex/", m("yandex_library_version"),
      "+payload.", m("yandex_payload_commit"),
      ";profile=", m("yandex_profile_id"),
      ";corpus=", m("yandex_accepted_corpus_revision"),
      ";evidence=", m("yandex_evidence_snapshot"),
      ";profile-source=", yandex[["ProfileSourceRevision"]]
    ),
    google = m("matcher_revision_google")
  )
  have <- c(bing = bing[["MatcherRevision"]],
            yandex = yandex[["MatcherRevision"]],
            google = paste0("google-robotstxt-", google))
  for (engine in names(want)) {
    if (want[[engine]] != have[[engine]]) {
      bc_stop("the vendored ", engine, " backend is not the one the replay ",
              "ran: ", have[[engine]])
    }
  }
}

bc_check_impact <- function(impact, bing, yandex) {
  if (anyDuplicated(impact$surface) > 0L) bc_stop("impact.tsv: surface twice")
  if (!all(nzchar(unlist(impact)))) bc_stop("impact.tsv: an empty field")
  bad <- setdiff(impact$effect_on_study_files, BC_EFFECTS)
  if (length(bad) > 0L) bc_stop("impact.tsv: unknown effect: ", bad[[1L]])
  now <- c(
    "Bing backend" = sprintf(
      "robotstxtbing %s (tag object %s, commit %s)", bing[["LibraryVersion"]],
      substr(bing[["PayloadTagObject"]], 1L, 7L), bing[["PayloadCommitShort"]]
    ),
    "Yandex backend" = sprintf(
      "robotstxtyandex %s (commit %s), profile %s",
      yandex[["LibraryVersion"]], yandex[["PayloadCommitShort"]],
      yandex[["ProfileId"]]
    )
  )
  for (surface in names(now)) {
    if (!identical(impact$new_identity[impact$surface == surface],
                   now[[surface]])) {
      bc_stop("impact.tsv: the new ", surface, " is not the vendored one, ",
              now[[surface]])
    }
  }
}

# --- Blocks -----------------------------------------------------------------

bc_cell <- function(x) {
  for (ch in c("\\", "|", "*", "<", "`")) {
    x <- gsub(ch, paste0("\\", ch), x, fixed = TRUE)
  }
  x
}

bc_table <- function(heads, columns, align = NULL) {
  rule <- rep("---", length(heads))
  rule[align] <- "---:"
  c(paste0("| ", paste(heads, collapse = " | "), " |"),
    paste0("| ", paste(rule, collapse = " | "), " |"),
    paste0("| ", do.call(paste, c(unname(columns), sep = " | ")), " |"))
}

bc_short <- function(x) substr(x, 1L, 7L)

bc_block_identities <- function(data) {
  m <- data$manifest
  bing <- function(side) {
    sprintf("%s (tag object %s)", m[[paste0(side, "_bing_library_version")]],
            bc_short(m[[paste0(side, "_bing_payload_commit")]]))
  }
  yandex <- function(side) {
    sprintf("%s (%s), profile %s",
            m[[paste0(side, "_yandex_library_version")]],
            bc_short(m[[paste0(side, "_yandex_payload_commit")]]),
            m[[paste0(side, "_yandex_profile_id")]])
  }
  google <- function(side) {
    bc_short(sub("google-robotstxt-", "",
                 m[[paste0(side, "_matcher_revision_google")]], fixed = TRUE))
  }
  side <- function(s) {
    c(bc_short(m[[paste0(s, "_unified_pin_commit")]]), google(s), bing(s),
      yandex(s))
  }
  bc_table(
    c("Part", "Replay, old side", "Replay, new side (today's libraries)"),
    list(c("robotstxtr", "google/robotstxt", "robotstxtbing",
           "robotstxtyandex"),
         side("old"),
         paste0(side("new"),
                c("", "", sprintf("; the tag names commit %s",
                                  data$bing[["PayloadCommitShort"]]), "")))
  )
}

bc_block_impact <- function(data) {
  x <- lapply(data$impact, bc_cell)
  bc_table(
    c("Surface", "Old", "New", "What changed", "Evidence",
      "Effect on the study's files", "Not covered"),
    x[BC_IMPACT_COLUMNS]
  )
}

bc_block_changes <- function(data) {
  ch <- data$changes
  causes <- names(BC_CAUSES)[names(BC_CAUSES) %in% ch$cause]
  one <- function(cause, field) {
    x <- unique(ch[[field]][ch$cause == cause])
    toString(sort(x, method = "radix"))
  }
  count <- function(cause, tier) sum(ch$cause == cause & ch$tier == tier)
  per <- function(f, ...) vapply(causes, f, ..., USE.NAMES = FALSE)
  tier_a <- per(count, integer(1L), "A")
  tier_b <- per(count, integer(1L), "B")
  bc_table(
    c("What changed", "Kind", "Backends", "As written", "Names rewritten",
      "Cause in changes.tsv"),
    list(c(bc_cell(unname(BC_CAUSES[causes])), "All"),
         c(per(one, character(1L), "class"), ""),
         c(per(one, character(1L), "leg"), ""),
         c(tier_a, sum(tier_a)), c(tier_b, sum(tier_b)),
         c(paste0("`", causes, "`"), "")),
    align = 4:5
  )
}

bc_block_dispositions <- function(data) {
  n <- vapply(BC_DISPOSITIONS, function(d) sum(data$ledger$disposition == d),
              integer(1L), USE.NAMES = FALSE)
  bc_table(c("Disposition", "Rows"),
           list(c(paste0("`", BC_DISPOSITIONS, "`"), "All"), c(n, sum(n))),
           align = 2L)
}

bc_block_matrix <- function(data) {
  l <- data$ledger
  kinds <- strsplit(l$evidence_kind, "+", fixed = TRUE)
  has <- lapply(BC_KINDS$kind, function(k) {
    found <- vapply(kinds, function(x) any(x == k), logical(1L))
    c("absent", "yes")[found + 1L]
  })
  token <- ifelse(grepl("substituted", l$token, fixed = TRUE),
                  " (names rewritten)", "")
  bc_table(
    c("Row", "Mechanism", "Engine", BC_KINDS$heading, "Disposition", "Owner",
      "Date"),
    c(list(paste0("`", l$row_id, "`"), paste0(bc_cell(l$mechanism), token),
           l$engine),
      has, list(l$disposition, l$owning_issue, l$evidence_date))
  )
}

bc_block_open <- function(data) {
  l <- data$ledger
  l <- l[l$disposition %in% c("unresolved-case", "local-fidelity-gap") |
           grepl("not-tested", l$evidence_label, fixed = TRUE), ]
  bc_table(
    c("Row", "Open point", "Engine", "What would settle it", "Owner", "Date"),
    list(paste0("`", l$row_id, "`"), bc_cell(l$mechanism), l$engine,
         bc_cell(l$next_action), l$owning_issue, l$evidence_date)
  )
}

BC_BLOCKS <- list(
  identities = bc_block_identities,
  impact = bc_block_impact,
  changes = bc_block_changes,
  open = bc_block_open,
  dispositions = bc_block_dispositions,
  matrix = bc_block_matrix
)

# --- The page ---------------------------------------------------------------

bc_read <- function(root) {
  at <- function(...) file.path(root, ...)
  notice <- bc_lines(at("inst", "NOTICE"))
  pin <- grep("^ *Pinned commit: +[0-9a-f]{40}$", notice)
  google <- grep("https://github.com/google/robotstxt", notice, fixed = TRUE)
  pin <- notice[pin[pin > max(google, -Inf)]]
  if (length(google) != 1L || length(pin) != 1L) {
    bc_stop("inst/NOTICE: no single pinned commit of google/robotstxt")
  }
  data <- list(
    ledger = bc_tsv(at(BC_LEDGER), BC_LEDGER_COLUMNS),
    impact = bc_tsv(at(BC_IMPACT), BC_IMPACT_COLUMNS),
    changes = bc_tsv(at(BC_REPLAY, "changes.tsv")),
    manifest = bc_dcf(at(BC_REPLAY, "manifest.dcf")),
    bing = bc_dcf(at(BC_VENDOR, "robotstxtbing", "MANIFEST.dcf")),
    yandex = bc_dcf(at(BC_VENDOR, "robotstxtyandex", "MANIFEST.dcf"))
  )
  bc_check_ledger(data$ledger)
  bc_check_replay(data$changes, data$manifest)
  bc_check_identities(data$manifest, data$bing, data$yandex,
                      sub("^.* ", "", pin))
  bc_check_impact(data$impact, data$bing, data$yandex)
  data
}

# The page's lines with the body of block `name` replaced by `body`.
bc_fill <- function(page, name, body) {
  from <- which(page == sprintf("<!-- generated: %s -->", name))
  to <- which(page == sprintf("<!-- end: %s -->", name))
  if (length(from) != 1L || length(to) != 1L || to < from) {
    bc_stop(BC_PAGE, ": block ", name, " needs one start and one end marker")
  }
  c(page[seq_len(from)], "", body, "", page[seq(to, length(page))])
}

bc_main <- function(args, root) {
  given <- grep("^--root=", args, value = TRUE)
  if (length(given) > 0L) root <- sub("^--root=", "", given[[1L]])
  unknown <- setdiff(args, c("--check", given))
  if (length(unknown) > 0L) bc_stop("unknown argument: ", unknown[[1L]])
  data <- bc_read(root)
  path <- file.path(root, BC_PAGE)
  page <- bc_lines(path)
  stale <- character()
  for (name in names(BC_BLOCKS)) {
    new <- bc_fill(page, name, enc2utf8(BC_BLOCKS[[name]](data)))
    if (!identical(new, page)) stale <- c(stale, name)
    page <- new
  }
  if (!"--check" %in% args) {
    con <- file(path, open = "wb")
    on.exit(close(con))
    writeLines(page, con, useBytes = TRUE)
    cat("blocks rewritten:", if (length(stale) > 0L) stale else "none", "\n")
    return(0L)
  }
  if (length(stale) > 0L) {
    cat("stale block:", stale, "\nrun Rscript dev/backend-comparison/build.R",
        "and read the difference\n")
    return(1L)
  }
  cat("the generated blocks are current\n")
  0L
}

if (sys.nframe() == 0L) {
  bc_file <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE),
                                      value = TRUE))
  bc_root <- dirname(dirname(dirname(normalizePath(bc_file))))
  quit(status = bc_main(commandArgs(TRUE), bc_root))
}
