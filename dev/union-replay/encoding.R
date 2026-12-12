# The URL encoding x preprocessing x backend part of the union replay
# (ROBO-tnbhhzvk). Usage: dev/union-replay/README.md, "Encoding replay".
#
# A caller of dev/corpus/encoding-experiment.R: it reads the synthetic bodies
# under cases/, hands each to ex_run() (or, for a body whose raw bytes are the
# question, to ex_cells()), and flattens the answers into one table. It adds
# no matching, parsing or preprocessing of its own. Synthetic bodies only.

UE_MODES <- c("none", "rfc3986", "whatwg")
UE_LEGS <- c("google", "bing", "yandex")

# Loads the harness, the inventory and the experiment, each in a child of the
# one before, and returns the last.
ue_load <- function(here) {
  env <- globalenv()
  for (f in c("harness.R", "encoding-inventory.R", "encoding-experiment.R")) {
    env <- new.env(parent = env)
    sys.source(file.path(here, "..", "corpus", f), envir = env)
  }
  env
}

# The bytes of one field of a case file: `\n`, `\\`, `\xHH`, and `\{HH*N}`
# for a byte repeated N times. Everything else is itself.
ue_bytes <- function(text) {
  pattern <- "\\\\(n|\\\\|x[0-9A-F]{2}|\\{[0-9A-F]{2}\\*[0-9]+\\})"
  at <- gregexpr(pattern, text)[[1L]]
  if (at[[1L]] < 0L) {
    return(charToRaw(text))
  }
  esc <- regmatches(text, list(at))[[1L]]
  lit <- regmatches(text, list(at), invert = TRUE)[[1L]]
  one <- function(e) {
    switch(substr(e, 2L, 2L),
      n = as.raw(0x0aL),
      x = as.raw(strtoi(substring(e, 3L), 16L)),
      "{" = rep(as.raw(strtoi(substr(e, 3L, 4L), 16L)),
                as.integer(gsub("^.*\\*|\\}$", "", e))),
      as.raw(0x5cL)
    )
  }
  parts <- lapply(lit, charToRaw)
  for (i in seq_along(esc)) {
    parts[[i]] <- c(parts[[i]], one(esc[[i]]))
  }
  unlist(parts)
}

ue_read <- function(here, name) {
  utils::read.delim(file.path(here, "cases", name), colClasses = "character",
                    quote = "", comment.char = "")
}

# The target strings of a case, one per space-separated field.
ue_targets <- function(field) {
  vapply(strsplit(field, " ", fixed = TRUE)[[1L]], function(t) {
    rawToChar(ue_bytes(t))
  }, character(1L), USE.NAMES = FALSE)
}

# Bytes as hex; a long value as its length and digest, to keep the table
# small.
ue_hex <- function(bytes) {
  if (length(bytes) > 200L) {
    return(paste0("bytes:", length(bytes), ";sha256:",
                  unname(tools::sha256sum(bytes = bytes))))
  }
  if (length(bytes)) paste(as.character(bytes), collapse = "") else "none"
}

# A URL's bytes after the origin.
ue_path_hex <- function(url, origin) {
  vapply(url, function(u) {
    if (is.na(u)) {
      return("none")
    }
    b <- charToRaw(u)
    ue_hex(b[-seq_len(min(length(b), nchar(origin)))])
  }, character(1L), USE.NAMES = FALSE)
}

# What a cell's mode did, against the same witness and backend under "none":
# the step that moved it, never a merged verdict.
ue_effect <- function(cells) {
  key <- paste(cells$witness, cells$backend)
  base <- cells[cells$mode == "none", ]
  b <- match(key, paste(base$witness, base$backend))
  out <- ifelse(cells$decision == base$decision[b],
                "target changed, decision equal",
                paste("target changed,", base$decision[b], "to",
                      cells$decision))
  out[cells$matcher_url == base$matcher_url[b]] <- "target unchanged"
  out[base$status[b] != "ok"] <- "no baseline"
  out[cells$mode == "none"] <- "baseline"
  out[cells$status != "ok"] <- "not evaluated"
  out
}

UE_COLUMNS <- c(
  "record", "family", "reader", "body_sha256", "witness", "role",
  "target_hex", "variant", "mode", "backend", "token", "status", "decision",
  "line", "rule_hex", "matcher_target_hex", "backend_target", "effect",
  "reason"
)

ue_frame <- function(...) {
  x <- data.frame(...)
  for (col in setdiff(UE_COLUMNS, names(x))) {
    x[[col]] <- "none"
  }
  x[] <- lapply(x, function(v) {
    v <- as.character(v)
    v[is.na(v)] <- "none"
    v
  })
  x[UE_COLUMNS]
}

ue_cell_rows <- function(case, body, cells, witnesses, ex) {
  w <- match(cells$witness, witnesses$witness)
  rule <- vapply(cells$matched_rule_value_raw, function(v) {
    if (is.null(v)) "none" else ue_hex(v)
  }, character(1L))
  # Google reports its rule as text only.
  text <- !is.na(cells$matched_rule_value) & rule == "none"
  rule[text] <- vapply(cells$matched_rule_value[text], function(v) {
    ue_hex(charToRaw(v))
  }, character(1L))
  ue_frame(
    record = "cell", family = case$family, reader = case$reader,
    body_sha256 = unname(tools::sha256sum(bytes = body)),
    witness = cells$witness, role = witnesses$role[w],
    target_hex = ue_path_hex(witnesses$target[w], ex$EX_ORIGIN),
    mode = cells$mode, backend = cells$backend,
    token = unname(ex$EX_TOKENS[cells$backend]), status = cells$status,
    decision = cells$decision, line = cells$matched_line, rule_hex = rule,
    matcher_target_hex = ue_path_hex(cells$matcher_url, ex$EX_ORIGIN),
    backend_target = "not exposed", effect = ue_effect(cells),
    # The condition's class only: its message follows the session language.
    reason = ifelse(cells$status == "ok", cells$reason,
                    sub("^(refused: [^:]*):.*$", "\\1",
                        cells$failure_reason))
  )
}

# What removing one variant rule shows, in the ticket's words.
ue_finding <- function(effect) {
  unname(c(
    decision_change = "adds coverage",
    match_change = "no finding: the same decisions by another rule",
    none = "no finding",
    unsupported = "insufficient evidence",
    failed = "insufficient evidence"
  )[effect])
}

ue_variant_rows <- function(case, body, run) {
  one <- function(x, record, effect, reason) {
    if (is.null(x)) {
      return(NULL)
    }
    ue_frame(
      record = record, family = case$family, reader = case$reader,
      body_sha256 = unname(tools::sha256sum(bytes = body)),
      variant = x$variant, mode = x$mode, backend = x$backend,
      status = effect, effect = ue_finding(effect), reason = reason
    )
  }
  con <- run$contributions
  del <- run$deletions
  rbind(
    one(con, "neutral_mask", con$isolated_contribution,
        con$unsupported_reason),
    one(del, "literal_deletion", del$deletion_effect,
        if (!is.null(del)) "a modified body")
  )
}

ue_case <- function(case, ex, evaluate, modes = UE_MODES) {
  body <- ue_bytes(case$body)
  targets <- ue_targets(case$targets)
  if (case$reader == "ex_run") {
    run <- ex$ex_run(body, controls = targets, evaluate = evaluate,
                     modes = modes)
    cells <- run$cells[run$cells$experiment == "original", , drop = FALSE]
    return(rbind(ue_cell_rows(case, body, cells, run$witnesses, ex),
                 ue_variant_rows(case, body, run)))
  }
  # The raw bytes: no NUL removed, so no inventory and no counterfactual.
  # "raw" marks a target as ex_run() does; "unmarked" leaves it as
  # data-raw/target-encoding-matrix.R leaves its row i1.
  as_url <- if (case$reader == "unmarked") {
    function(t) paste0(ex$EX_ORIGIN, t)
  } else {
    function(t) ex$ex_url(charToRaw(t))
  }
  witnesses <- data.frame(
    witness = seq_along(targets),
    target = vapply(targets, as_url, character(1L), USE.NAMES = FALSE),
    role = rep("control", length(targets))
  )
  cells <- ex$ex_cells(evaluate, body, witnesses, modes, UE_LEGS,
                       ex$EX_TOKENS, "original")
  ue_cell_rows(case, body, cells, witnesses, ex)
}

# Google's index.htm cases on the three backends, beside the answer of the
# pristine reference, which only the google rows are held to.
ue_index_rows <- function(here, evaluate) {
  cases <- ue_read(here, "google-index.tsv")
  rows <- lapply(seq_len(nrow(cases)), function(i) {
    case <- cases[i, ]
    body <- ue_bytes(case$body)
    res <- evaluate(body, rep(case$url, 3L),
                    c(case$token, "bingbot", "Yandex"), UE_LEGS, UE_LEGS,
                    url_normalization = "rfc3986")$results
    line <- ifelse(is.na(res$matched_line), 0L, res$matched_line)
    agrees <- res$url_decision == case$ref_decision &
      line == as.integer(case$ref_line)
    ue_frame(
      record = "google_index", family = case$id, reader = "raw",
      body_sha256 = unname(tools::sha256sum(bytes = body)),
      witness = 1L, role = "control",
      target_hex = ue_path_hex(case$url, "https://example.com"),
      mode = "rfc3986", backend = UE_LEGS,
      token = c(case$token, "bingbot", "Yandex"),
      status = ifelse(is.na(res$url_decision), "failed", "ok"),
      decision = res$url_decision, line = res$matched_line,
      rule_hex = vapply(res$matched_rule_value, function(v) {
        if (is.na(v)) "none" else ue_hex(charToRaw(v))
      }, character(1L)),
      matcher_target_hex = ue_path_hex(res$matcher_url,
                                       "https://example.com"),
      backend_target = "not exposed",
      effect = ifelse(agrees, "as the Google reference",
                      "not as the Google reference"),
      reason = res$reason
    )
  })
  do.call(rbind, rows)
}

ue_table <- function(here, evaluate, modes = UE_MODES) {
  ex <- ue_load(here)
  cases <- ue_read(here, "encoding.tsv")
  rows <- lapply(seq_len(nrow(cases)), function(i) {
    ue_case(cases[i, ], ex, evaluate, modes)
  })
  out <- rbind(do.call(rbind, rows), ue_index_rows(here, evaluate))
  rownames(out) <- NULL
  out
}
