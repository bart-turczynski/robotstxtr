# Older R has no tools::sha256sum(), so there the MD5 alone shows fixture drift.
# Newer R checks both, so an MD5 left out of date fails there too.
reader_pin <- function(path, sha, key) {
  checksums <- c("lab-cases.jsonl" = "3198d6c4f927e62262c30852a7ec022a",
                 "bindings.tsv" = "5b6a2bf6fb66e8f69facc28c59606c1c",
                 bing = "d14cc4ede6924625fddfe4c3f4994c86",
                 yandex = "c87227a448e83db19a9be624ddc0ff77")
  identical(unname(tools::md5sum(path)), checksums[[key]]) &&
    (getRversion() < "4.5.0" || identical(spec_sha256_file(path), sha))
}

# Index the existing scorers. Counts describe assertions, never test results.
reader_map <- function(dir, readers) {
  meta <- readers$readers
  pilot <- spec_read_json(file.path(dir, "families", "group-boundaries.json"))
  profiles <- pilot$profiles
  profiles$yandex <- list(version = "1", target = "Yandex Webmaster tester")
  ai <- ai_family(file.path(dir, "ai-readers"), readers)
  profiles <- c(profiles, ai$profiles)
  if (anyDuplicated(meta$reader) ||
      !setequal(meta$reader, names(profiles))) {
    stop("Incomplete reader coverage")
  }

  schema <- spec_read_json(file.path(dir, "schema.json"))
  engines <- names(schema$properties$expect$properties)
  if (!setequal(engines, spec_engines()) ||
      !setequal(engines, setdiff(meta$reader, "gemini"))) {
    stop("Compliance schema and reader coverage disagree")
  }
  cases <- spec_read_cases(file.path(dir, "compliance.jsonl"))
  input <- Filter(function(x) x$id == pilot$input, cases)
  stopifnot(length(input) == 1L)
  compliance <- lapply(engines, function(id) {
    wants <- lapply(cases, function(x) x$expect[[id]])
    single <- vapply(wants, function(x) is.list(x) && !is.null(x$decision),
                     logical(1L))
    multiple <- vapply(wants, function(x) is.list(x) && length(x$allowed) > 1L,
                       logical(1L))
    unknown <- vapply(wants, identical, logical(1L), "unverified")
    absent <- vapply(wants, is.null, logical(1L))
    scored <- single | multiple
    if (!any(scored) || !all(scored | unknown | absent)) {
      stop("Empty or invalid compliance scope for ", id)
    }
    tokens <- if (id %in% names(ai$profiles)) {
      meta$measured_token[meta$reader == id]
    } else {
      unique(vapply(cases[scored], `[[`, "", "user_agent"))
    }
    list(single = sum(single), multiple = sum(multiple), unknown = sum(unknown),
         absent = sum(absent), tokens = tokens)
  })
  names(compliance) <- engines

  index <- spec_read_json(file.path(dir, "corpus-index.json"))
  corpora <- index$corpora
  names(corpora) <- vapply(corpora, `[[`, "", "engine")
  stopifnot(length(corpora) == 2L,
            setequal(names(corpora), c("bing", "yandex")))
  for (id in names(corpora)) {
    entry <- corpora[[id]]
    path <- system.file(sub("^inst/", "", entry$path), package = "robotstxtr",
                        mustWork = TRUE)
    stopifnot(reader_pin(path, entry$sha256, id))
    rows <- spec_read_json(path)
    stopifnot(length(rows) > 0L, length(rows) == entry$case_count)
    key <- if (id == "bing") "profile" else "crawler"
    corpora[[id]]$tokens <- unique(vapply(rows, `[[`, "", key))
    if (id == "bing") {
      ids <- vapply(rows, `[[`, "", "case_id")
      case <- "obs-ea-bingbot-empty-allow-before-disallow-negative"
      example <- rows[[match(case, ids)]]
    }
  }
  list(profiles = profiles[meta$reader], compliance = compliance,
       corpora = corpora, pilot = pilot, token = input[[1L]]$user_agent,
       ai = ai, example = example,
       behaviors = readers$behaviors)
}

# Compare a single pinned tester request against the same production request.
# No live observations ship here. A controlled repeat must name its source.
crawler_comparison <- function(record, live = NULL) {
  tester <- record$tester_observed$decision
  production <- "gap"
  if (NROW(live) > 0L) {
    required <- c("case_id", "token", "surface", "decision", "source",
                  "controlled", "repeated")
    stopifnot(is.data.frame(live), all(required %in% names(live)),
              is.logical(live$controlled), is.logical(live$repeated),
              !anyNA(live[required]),
              all(live$case_id == record$case_id),
              all(live$token == record$profile),
              all(live$surface == "Bingbot"), record$profile == "bingbot",
              all(live$decision %in% c("allow", "disallow")),
              all(nzchar(live$source, keepNA = FALSE)))
    measured <- unique(live$decision[live$controlled & live$repeated])
    if (length(measured) == 1L) production <- measured
  }
  c(sprintf("Bing Webmaster tester **%s**. Live Bingbot **%s**.",
            tester, production),
    if (production == "gap") {
      "No settled controlled live result. The tester supports inference only."
    } else if (production != tester) {
      "Conflict. Only the controlled live result scores for production."
    },
    if (NROW(live) > 0L) {
      sprintf("* %s %s (controlled=%s, repeated=%s) from %s",
              live$surface, live$decision, live$controlled, live$repeated,
              live$source)
    })
}

render_reader_map <- function(map, live = NULL) {
  ai <- map$ai
  check_ai_decisions(ai$asks, ai$decisions)
  out <- c("# Reader coverage", "",
           "Offline assertions and exclusions. Counts are not pass rates.",
           "Compliance counts use compliance.jsonl and test-spec-compliance.R.",
           "Single outcomes include explicit non-decisions with a basis.",
           "Sets allow alternatives. Missing and unverified rows do not score.",
           "Targets identify the question. Each case cites its own provenance.",
           "",
           paste("| Reader | Target | Compliance tokens | Single | Set |",
                 "Missing | Unverified |"),
           "|---|---|---|---:|---:|---:|---:|")
  for (id in names(map$profiles)) {
    p <- map$profiles[[id]]
    x <- map$compliance[[id]]
    scope <- if (is.null(x)) {
      "outside schema, see API evidence | - | - | - | -"
    } else {
      paste(toString(x$tokens), x$single, x$multiple, x$absent, x$unknown,
            sep = " | ")
    }
    out <- c(out, sprintf("| %s v%s | %s | %s |", id, p$version, p$target,
                          scope))
  }

  pilot <- map$pilot
  out <- c(out, "", "## Group boundaries", "",
           sprintf("Input %s with token %s.", pilot$input, map$token),
           "test-spec-replay.R checks decisions and explanations separately.",
           pilot$scope, "")
  for (id in names(pilot$profiles)) {
    rows <- Filter(function(x) x$reader == id, pilot$cases)
    sources <- vapply(rows, `[[`, "", "source")
    stopifnot(length(rows) > 0L, all(sources %in% names(pilot$evidence)))
    variants <- vapply(rows, `[[`, "", "variant")
    out <- c(out, sprintf("* %s (%s)", id,
                          toString(paste(variants, sources, sep = " = "))))
  }
  out <- c(out, "", paste("Explanation source", pilot$explanation_source),
           "", paste0("* ", names(pilot$evidence), " - ",
                      unlist(pilot$evidence, use.names = FALSE)),
           "", "## Vendor corpora", "",
           "test-spec-vendor-corpora.R checks outcomes and matching rules.",
           "corpus-index.json pins tester and package fixtures.",
           "A tester record alone leaves production coverage unresolved.", "")
  for (entry in map$corpora) {
    out <- c(out, sprintf("* %s (%s), %d records in %s, SHA-256 %s",
                          entry$engine, toString(entry$tokens),
                          entry$case_count, entry$path, entry$sha256))
  }
  out <- c(out, "", paste("Example", map$example$case_id),
           crawler_comparison(map$example, live), "",
           "## AI observations", "",
           paste("agent-view-research revision", ai$revision),
           "test-ai-reader-evidence.R scores confirmed group decisions.",
           "Each ask counts once. App observations stay separate from APIs.",
           "Other binding surfaces, timing and transport do not score here.",
           sprintf("%d asks in lab-cases.jsonl, %d decision assertions.",
                   nrow(ai$asks), nrow(ai$decisions)), "",
           paste("| Reader | Surface | Token | read | refused |",
                 "refused_unconfirmed | inconclusive |"),
           "|---|---|---|---:|---:|---:|---:|")
  for (surface in unique(ai$asks$surface)) {
    rows <- ai$asks[ai$asks$surface == surface, ]
    counts <- table(factor(rows$verdict, levels = c(
      "read", "refused", "refused_unconfirmed", "inconclusive"
    )))
    out <- c(out, sprintf("| %s | %s | %s | %s |", rows$agent[1L], surface,
                          rows$user_agent[1L], paste(counts, collapse = " | ")))
  }
  excluded <- setdiff(unique(ai$cells$surface), unique(ai$asks$surface))
  c(out, "", "Only read and confirmed refused map to allow and disallow.",
    "Unconfirmed and inconclusive asks have no verdict.", "",
    sprintf("Of %d binding cells, %d are unmeasured and %d inferred.",
            nrow(ai$cells), sum(ai$cells$tier == "U"),
            sum(ai$cells$tier == "I")),
    paste("Surfaces without lab asks include", toString(excluded)), "",
    ai_example(ai, map$behaviors))
}
