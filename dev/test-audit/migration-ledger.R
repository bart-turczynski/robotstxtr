# The test-migration ledger (ROBO-ackuvkaa): one row per test_that() call in
# the legacy suite (tests/testthat/), seeded with its fate under the test
# refactor spec (_scratch/test-refactor-spec.md rev 2, section 5), plus the
# per-file dispositions and the export ownership table (section 4).
#
#   Rscript dev/test-audit/migration-ledger.R <output directory>
#
# writes migration-ledger.csv, migration-files.csv and export-ownership.csv.
# Rows come from getParseData(), so titles built by paste0() or sprintf()
# in a loop get one row each, holding the title expression as written.
# "Initialized" means every row exists, not every row decided: v2_owner is
# `unreviewed` wherever section 5 gives no file-level mapping, and
# v2_case_id and retirement_reason are filled in by hand as Phase 2 and 3
# port each test. If the output directory already holds inventory.json or
# structural-inventory.csv from the audit, the per-file test counts are
# cross-checked against them and every difference is printed.
#
# Fast (parsing only). Rerun at the same commit: byte-identical output.

local({
  file_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
  here <- dirname(sub("^--file=", "", file_arg[[1L]]))
  sys.source(file.path(here, "audit-common.R"), envir = globalenv())
})

# --- spec section 5, file-level dispositions --------------------------------

retire <- c(
  "test-rewrite-oracle-ndiuemji.R", "test-rewrite-oracle-dkkbwzur.R",
  "helper-rewrite-oracle.R", "test-matcher-seam-pin-bukqpjli.R",
  "helper-matcher-seam-pin-bukqpjli.R", "helper-matcher-registry-bukqpjli.R",
  "test-engine-status-set-v2-zcgprxtq.R",
  "test-native-build-wiring-mzwcditw.R",
  "test-bing-nonregression-onwulhga.R",
  "test-yandex-identity-fidelity-huhaxrtp.R", "helper-corpus-tamper.R",
  "test-timing-tier-akiaxfqp.R", "helper-timing-guard.R",
  "helper-slow-tier.R", "test-user-agent-cut-sweep-jsecjjyo.R"
)

relocate <- c(
  "test-corpus-harness-qbxsydcf.R" = "dev/corpus/tests/",
  "test-corpus-import-jcyhdqbw.R" = "dev/corpus/tests/",
  "test-encoding-inventory-orajbfhj.R" = "dev/corpus/tests/",
  "test-encoding-experiment-ybiyyffa.R" = "dev/corpus/tests/",
  "test-security.R" = "tools/ci/security-audit/",
  "test-guide.R" = "tools/ci/security-audit/",
  "test-osv.R" = "tools/ci/security-audit/",
  "helper-security.R" = "tools/ci/security-audit/",
  "helper-guide.R" = "tools/ci/security-audit/",
  "test-package-legal-audit-svbsdjns.R" = "tools/ci/vendor-and-legal/",
  "test-bing-vendor-manifest-lpedsigv.R" = "tools/ci/vendor-and-legal/",
  "test-vendor-manifest-verify-zfhakxcn.R" = "tools/ci/vendor-and-legal/"
)

layer1 <- c(
  "test-rfc9309-matcher-tcgppljp.R", "test-engine-disagreements-glssaxva.R",
  "test-precedence-ties-kbrzbccu.R", "test-edge-cases-mxermwed.R",
  "test-google-fidelity-deehqhlc.R",
  "fixtures/google-fidelity-deehqhlc/cases.R",
  "test-library-comparison-dqqkvwts.R", "test-google-nul-line-end-pvqrfvol.R",
  "test-google-index-fallback-yuqtnqbj.R",
  "test-google-target-escape-kcyfplaz.R",
  "test-google-source-audit-zjkemhjf.R", "test-upstream-matcher-cases-r9.R",
  "test-empty-path-directives-r9.R", "test-typo-forms-cebntmjs.R",
  "test-reserved-escapes-nchzlupa.R", "test-url-preprocessing-bnvdmdjr.R",
  "test-fragment-convergence-irdjzbay.R", "test-origin-case-fold-lpsmbnmp.R",
  "test-origin-empty-authority-ujuviczh.R", "test-robots_origin-r5.R",
  "test-size-status-etlkvljs.R", "test-claude-size-refusal-osdvlmma.R",
  "test-truncated-robots-ldpahknv.R", "test-cut-skips-mgwiemtw.R",
  "test-google-cut-prefix-ptibdnvy.R", "test-google-url-window-uwveumyp.R",
  "test-yandex-edge-matrices-qfytjxev.R", "test-yandex-cut-file-arrtietl.R",
  "test-yandex-size-line-wjgpdpcv.R", "test-bing-corpus-onwulhga.R",
  "test-yandex-corpus-novczgii.R"
)

port <- c(
  "test-bounded-profile-conformance-gcnlckao.R" =
    "test-bounded-profile-conformance.R",
  "test-resolve-matcher-profile-nvuwpktu.R" = "test-resolve-matcher-profile.R",
  "test-product-token-grammar-mtmkpwuf.R" = "test-product-token-grammar.R",
  "test-url-steps-override-kcyfplaz.R" = "test-url-preprocessing-api.R",
  "test-disagreement-escape-families-omdhzehf.R" = "test-escape-families.R",
  "test-crawler-downgrade-lwdxzdhw.R" = "test-crawler-downgrade.R",
  "test-long-key-cache-bdtxmqct.R" = "test-long-key-cache.R",
  "helper-fake-ssrfr.R" = "helper-fake-ssrfr.R",
  "helper-edge-hex.R" = "helper-edge-hex.R"
)

# --- spec section 4, export and print-method ownership ----------------------

ownership <- list(
  allowed_by_robots_text = "test-allowed_by_robots_text.R",
  allowed_by_robots_url = c("test-allowed_by_robots_url.R",
                            "test-fetch-destination-robots.R"),
  as_legacy_robots_decisions_v1 = "test-engine-contract.R",
  robots_body = "test-robots_body.R",
  robots_compare_documents = "test-robots_compare_documents.R",
  robots_compare_fetches = "test-robots_compare_fetches.R",
  robots_engine_contract_v1 = c("test-engine-contract.R",
                                "test-bounded-profile-conformance.R"),
  robots_engine_contract_v2 = "test-engine-contract.R",
  robots_evaluate_text_v1 = c("test-spec-compliance.R",
                              "test-engine-dispatch.R",
                              "test-reader-token-model.R",
                              "test-crawler-tokens.R"),
  robots_evaluate_url_v1 = c("test-fetch-http-contract.R",
                             "test-safety-policy.R",
                             "test-fetch-destination-robots.R"),
  robots_fetch = c("test-fetch-http-contract.R", "test-fetch-wire.R",
                   "test-ssrf-guard.R", "test-redirect-policy.R",
                   "test-content-type.R", "test-http-cache-retry.R"),
  robots_resolve_matcher_profile_v1 = "test-resolve-matcher-profile.R",
  robots_validate_full = "test-robots_validate.R",
  robots_validate_text = c("test-robots_validate.R",
                           "test-validator-url-rules.R",
                           "test-validator-lexical-rules.R",
                           "test-validator-group-rules.R",
                           "test-ai-and-license-signals.R",
                           "test-sitemap-host.R", "test-long-key-cache.R"),
  robots_validate_url = c("test-robots_validate_url.R",
                          "test-safety-policy.R"),
  print.robots_decisions = "test-print-methods.R",
  print.robots_engine_decisions_v1 = "test-print-methods.R",
  print.robots_fetch_comparison = "test-print-methods.R",
  print.robots_fetches = "test-print-methods.R",
  print.robots_validations = "test-print-methods.R"
)

# --- helpers -----------------------------------------------------------------

file_disposition <- function(rel) {
  base <- basename(rel)
  key <- if (rel %in% layer1) rel else base
  if (base %in% retire) {
    owner <- if (identical(base, "test-user-agent-cut-sweep-jsecjjyo.R")) {
      "tests/spec/compliance.jsonl (ua_lookalike)"
    } else {
      ""
    }
    reason <- if (nzchar(owner)) {
      "spec section 5: replaced by the Layer 1 ua_lookalike table"
    } else {
      "spec section 5: retired outright, no unique behavioral invariant"
    }
    return(c("retire", owner, reason))
  }
  if (base %in% names(relocate)) {
    return(c("relocate", relocate[[base]], ""))
  }
  if (key %in% layer1) {
    owner <- if (grepl("^test-(bing|yandex)-corpus-", base)) {
      "test-spec-vendor-corpora.R"
    } else {
      "tests/spec/compliance.jsonl"
    }
    return(c("layer1", owner, ""))
  }
  if (base %in% names(port)) {
    return(c("port", port[[base]], ""))
  }
  c("layer2", "unreviewed", "")
}

one_line <- function(text) {
  gsub("[[:space:]]+", " ", trimws(paste(text, collapse = " ")))
}

test_that_rows <- function(path, rel) {
  exprs <- parse(path, keep.source = TRUE, encoding = "UTF-8")
  pd <- utils::getParseData(exprs)
  if (is.null(pd)) {
    return(NULL)
  }
  calls <- pd[pd$token == "SYMBOL_FUNCTION_CALL" & pd$text == "test_that", ]
  if (!nrow(calls)) {
    return(NULL)
  }
  call_ids <- pd$parent[match(calls$parent, pd$id)]
  rows <- lapply(seq_along(call_ids), function(i) {
    id <- call_ids[[i]]
    node <- pd[pd$id == id, ]
    call <- str2lang(utils::getParseText(pd, id))
    matched <- match.call(testthat::test_that, call)
    desc <- matched$desc
    literal <- is.character(desc) && length(desc) == 1L
    title <- if (literal) desc else one_line(deparse(desc, width.cutoff = 500L))
    data.frame(
      file = rel,
      line = node$line1,
      col = node$col1,
      title_kind = if (literal) "literal" else "computed",
      title = one_line(title),
      stringsAsFactors = FALSE
    )
  })
  do.call(rbind, rows)
}

# --- main --------------------------------------------------------------------

main <- function(args) {
  script_dir <- audit_script_dir()
  root <- audit_root(script_dir)
  outdir <- audit_outdir(args)
  test_dir <- file.path(root, "tests", "testthat")

  paths <- list.files(test_dir, pattern = "[.][Rr]$", recursive = TRUE)
  paths <- sort(paths[!startsWith(paths, "_snaps/")], method = "radix")

  files <- data.frame(file = paths, stringsAsFactors = FALSE)
  disp <- t(vapply(paths, file_disposition, character(3L)))
  files$disposition <- disp[, 1L]
  files$v2_owner <- disp[, 2L]
  files$retirement_reason <- disp[, 3L]

  ledger <- do.call(rbind, lapply(paths, function(p) {
    test_that_rows(file.path(test_dir, p), p)
  }))
  ledger <- ledger[order(ledger$file, ledger$line, ledger$col,
                         method = "radix"), ]
  files$test_that_calls <- as.integer(table(factor(ledger$file,
                                                   levels = paths)))
  seeded <- files[match(ledger$file, files$file), ]
  ledger <- data.frame(
    id = paste0(ledger$file, ":", ledger$line, ":", ledger$col),
    ledger,
    disposition = seeded$disposition,
    v2_owner = seeded$v2_owner,
    v2_case_id = "",
    retirement_reason = seeded$retirement_reason,
    stringsAsFactors = FALSE
  )
  rownames(ledger) <- NULL

  named <- c(retire, names(relocate), layer1, names(port))
  missing <- setdiff(named, c(paths, basename(paths)))
  if (length(missing)) {
    message("spec section 5 names files absent from tests/testthat/: ",
            toString(missing))
  }

  ns <- parseNamespaceFile(basename(root), dirname(root))
  surface <- c(ns$exports,
               paste(ns$S3methods[, 1L], ns$S3methods[, 2L], sep = "."))
  if (!setequal(surface, names(ownership))) {
    stop("NAMESPACE and the ownership table differ: ",
         toString(c(setdiff(surface, names(ownership)),
                    setdiff(names(ownership), surface))),
         call. = FALSE)
  }
  own <- data.frame(
    symbol = names(ownership),
    kind = ifelse(startsWith(names(ownership), "print."),
                  "s3method", "export"),
    v2_owners = vapply(ownership, paste, character(1L), collapse = "; "),
    stringsAsFactors = FALSE
  )
  own <- own[order(own$kind, own$symbol, method = "radix"), ]

  extra <- c(
    paste0("source: tests/testthat/ (", length(paths), " R files, ",
           nrow(ledger), " test_that calls)"),
    "seed: _scratch/test-refactor-spec.md rev 2, sections 4 and 5"
  )
  write_audit_csv(ledger, file.path(outdir, "migration-ledger.csv"),
                  audit_header(root, "migration-ledger.csv", extra = extra))
  write_audit_csv(files, file.path(outdir, "migration-files.csv"),
                  audit_header(root, "migration-files.csv", extra = extra))
  write_audit_csv(own, file.path(outdir, "export-ownership.csv"),
                  audit_header(root, "export-ownership.csv", extra = extra))

  cross_check(files, outdir)
  print(table(files$disposition))
  invisible(NULL)
}

cross_check <- function(files, outdir) {
  ours <- stats::setNames(files$test_that_calls,
                          file.path("tests/testthat", files$file))
  report <- function(source, theirs) {
    keys <- sort(union(names(ours), names(theirs)), method = "radix")
    a <- unname(ours[keys])
    b <- unname(theirs[keys])
    diff <- which(is.na(a) | is.na(b) | a != b)
    message(source, ": ", length(diff), " file(s) differ from the ledger")
    for (i in diff) {
      message("  ", keys[[i]], ": ledger ", a[[i]], ", ", source, " ", b[[i]])
    }
  }
  inv <- file.path(outdir, "inventory.json")
  if (file.exists(inv) && requireNamespace("jsonlite", quietly = TRUE)) {
    rec <- jsonlite::fromJSON(inv)$records
    report("inventory.json", stats::setNames(rec$n_tests, rec$file))
  }
  csv <- file.path(outdir, "structural-inventory.csv")
  if (file.exists(csv)) {
    si <- utils::read.csv(csv, stringsAsFactors = FALSE)
    report("structural-inventory.csv",
           stats::setNames(si$test_blocks, si$file))
  }
}

main(commandArgs(trailingOnly = TRUE))
