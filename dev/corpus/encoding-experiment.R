# Encoding-variant experiment contract (ROBO-ybiyyffa). Usage:
# dev/corpus/README.md, "Encoding-variant experiment contract".
#
# Evaluates the candidate variants encoding-inventory.R finds in one body, on
# synthetic bodies: every witness target under every URL preprocessing mode
# (rfc3986, whatwg, none) and every backend (google, bing, yandex), with the
# matched rule's provenance. It reports rule-spelling, evaluated-target and
# decision changes as separate columns and keeps equal-decision rows. Each
# candidate rule's isolated contribution comes from a neutral mask, shown
# neutral per backend or marked unsupported; literal deletion is a separate,
# labeled modified-body experiment. A cell that cannot be evaluated is a
# failure row with its reason, never dropped.
#
# Source it after harness.R and encoding-inventory.R, each in an environment
# whose parent holds the one before (the test's ex_load()): it calls
# evaluated_text() and rule_values() from the harness, and ei_parse(),
# ei_scan_body(), ei_occ_state(), ei_state() and ei_rds_flag() from the
# inventory. It reimplements none of them. No corpus is read and nothing is
# written: the functions return data frames.
#
# NUL path (a): the body evaluated is the body with every NUL removed, as the
# harness evaluates it (evaluated_text()), and every span, mask and window
# offset counts those bytes. Google's matcher would end a line at its first
# NUL in the raw bytes (R/body-decode.R); this contract does not evaluate raw
# bytes, and its run metadata says so.

EX_MODES <- c("rfc3986", "whatwg", "none")
EX_BACKENDS <- c("google", "bing", "yandex")
EX_NUL_PATH <- "evaluated_text"
EX_ORIGIN <- "https://example.com"

# The product token each backend is asked about: one its matcher accepts
# (bing and yandex take only their published profiles). A backend without
# one gets NA, which the evaluator refuses: a failure row.
EX_TOKENS <- c(google = "Googlebot", bing = "bingbot", yandex = "Yandex")

# ASCII letters a neutral mask may be made of, in order of preference.
EX_FILLERS <- c("Z", "Q", "X", "J", "K", "V", "W", "Y")

# ---------------------------------------------------------------------------
# Bodies and witnesses

# The bytes the contract evaluates: the body with every NUL removed.
ex_evaluated <- function(body) {
  body[body != as.raw(0L)]
}

# The bytes a value names as a target: `*` dropped, a final `$` dropped and a
# leading `/` ensured, as the harness's rule_paths() does, but not escaped:
# the target keeps the rule's own spelling.
ex_witness_bytes <- function(value) {
  value <- value[value != as.raw(0x2aL)]
  n <- length(value)
  if (n && value[[n]] == as.raw(0x24L)) {
    value <- value[-n]
  }
  if (!length(value) || value[[1L]] != as.raw(0x2fL)) {
    value <- c(as.raw(0x2fL), value)
  }
  value
}

# A target's bytes as the URL string handed to the evaluator: marked UTF-8
# when they are valid UTF-8, else marked "bytes" (the evaluator may refuse
# it, which is a failure row).
ex_url <- function(bytes) {
  path <- rawToChar(bytes)
  Encoding(path) <- if (validUTF8(path)) "UTF-8" else "bytes"
  paste0(EX_ORIGIN, path)
}

# The witnesses of a body: one per candidate rule, named by its own value,
# then the caller's controls (paths of no candidate rule). A target named
# twice is kept once, by its first source.
ex_witnesses <- function(rules, controls) {
  cand <- rules[rules$candidate, , drop = FALSE]
  bytes <- c(lapply(cand$value, ex_witness_bytes),
             lapply(controls, charToRaw))
  role <- c(rep("rule", nrow(cand)), rep("control", length(controls)))
  rule <- c(cand$rule, rep(NA_integer_, length(controls)))
  hex <- vapply(bytes, ei_hex, character(1))
  keep <- !duplicated(hex)
  data.frame(
    witness = seq_len(sum(keep)),
    target = vapply(bytes[keep], ex_url, character(1)),
    target_hex = hex[keep],
    role = role[keep],
    witness_rule = rule[keep],
    stringsAsFactors = FALSE
  )
}

# ---------------------------------------------------------------------------
# Evaluation

ex_failure_rows <- function(witnesses, mode, backends, reason) {
  n <- nrow(witnesses)
  data.frame(
    witness = rep(witnesses$witness, times = length(backends)),
    mode = mode,
    backend = rep(backends, each = n),
    status = "failed",
    failure_reason = reason,
    decision = NA_character_,
    reason = NA_character_,
    matched_line = NA_integer_,
    matched_rule_value = NA_character_,
    matched_rule_value_raw = I(rep(list(raw()), n * length(backends))),
    matcher_url = NA_character_,
    matcher_input_bytes = NA_integer_,
    matcher_body_truncated = NA,
    stringsAsFactors = FALSE
  )
}

# One call per mode: every witness against every backend, each backend under
# its own ruleset, url_steps left NULL. A call that stops is retried one
# witness at a time, so one refused target fails only its own cells.
ex_evaluate_mode <- function(evaluate, bytes, witnesses, mode, backends,
                             token) {
  n <- nrow(witnesses)
  if (!n) {
    return(ex_failure_rows(witnesses, mode, backends, character()))
  }
  call <- function(w) {
    per_row <- rep(backends, each = nrow(w))
    evaluate(
      bytes, rep(w$target, times = length(backends)),
      unname(token[per_row]), per_row, per_row,
      url_normalization = mode
    )$results
  }
  res <- tryCatch(call(witnesses), error = function(e) e)
  if (inherits(res, "error") && n == 1L) {
    reason <- paste0("refused: ", class(res)[[1L]], ": ",
                     conditionMessage(res))
    return(ex_failure_rows(witnesses, mode, backends, reason))
  }
  if (inherits(res, "error")) {
    parts <- lapply(seq_len(n), function(i) {
      ex_evaluate_mode(evaluate, bytes, witnesses[i, , drop = FALSE], mode,
                       backends, token)
    })
    out <- do.call(rbind, parts)
    out <- out[order(match(out$backend, backends), out$witness), ,
               drop = FALSE]
    rownames(out) <- NULL
    return(out)
  }
  ex_result_rows(res, witnesses, mode, backends)
}

# The cells of one evaluated call. A row the evaluator did not decide (an
# invalid token or URL, a matcher error) is a failure row with the
# evaluator's own reason.
ex_result_rows <- function(res, witnesses, mode, backends) {
  n <- nrow(witnesses)
  decided <- !is.na(res$url_decision)
  reason <- ifelse(
    decided, NA_character_,
    paste0(
      "not decided: ",
      ifelse(is.na(res$reason), "no reason", res$reason),
      ifelse(is.na(res$error_class), "", paste0(" (", res$error_class, ")"))
    )
  )
  data.frame(
    witness = rep(witnesses$witness, times = length(backends)),
    mode = mode,
    backend = rep(backends, each = n),
    status = ifelse(decided, "ok", "failed"),
    failure_reason = reason,
    decision = res$url_decision,
    reason = res$reason,
    matched_line = as.integer(res$matched_line),
    matched_rule_value = res$matched_rule_value,
    matched_rule_value_raw = I(res$matched_rule_value_raw),
    matcher_url = res$matcher_url,
    matcher_input_bytes = as.integer(res$matcher_input_bytes),
    matcher_body_truncated = as.logical(res$matcher_body_truncated),
    stringsAsFactors = FALSE
  )
}

# Every witness of a body under every mode and backend.
ex_cells <- function(evaluate, bytes, witnesses, modes, backends, token,
                     experiment, variant = NA_integer_) {
  cells <- do.call(rbind, lapply(modes, function(m) {
    ex_evaluate_mode(evaluate, bytes, witnesses, m, backends, token)
  }))
  if (is.null(cells) || !nrow(cells)) {
    return(NULL)
  }
  cbind(data.frame(experiment = experiment, variant = variant,
                   stringsAsFactors = FALSE), cells)
}

# ---------------------------------------------------------------------------
# Changes: spelling, target, decision

# One row per candidate pair, mode and backend, on the original body:
# `relation` and `kinds` (the spelling change, from the inventory), then
# each side's target as the matcher read it and its decision. The three
# change columns stay separate, and a pair whose decisions are equal is kept.
ex_changes <- function(pairs, witnesses, cells) {
  if (!nrow(pairs) || is.null(cells)) {
    return(NULL)
  }
  orig <- cells[cells$experiment == "original", , drop = FALSE]
  side <- function(rule) {
    witnesses$witness[match(rule, witnesses$witness_rule)]
  }
  rows <- list()
  for (p in seq_len(nrow(pairs))) {
    wa <- side(pairs$rule_a[[p]])
    wb <- side(pairs$rule_b[[p]])
    for (m in unique(orig$mode)) {
      for (b in unique(orig$backend)) {
        at <- orig$mode == m & orig$backend == b
        ca <- orig[at & orig$witness %in% wa, , drop = FALSE]
        cb <- orig[at & orig$witness %in% wb, , drop = FALSE]
        rows[[length(rows) + 1L]] <- ex_change_row(pairs[p, ], ca, cb, m, b)
      }
    }
  }
  out <- do.call(rbind, rows)
  rownames(out) <- NULL
  out
}

ex_change_row <- function(pair, ca, cb, mode, backend) {
  pick <- function(cell, name, na) {
    if (nrow(cell)) cell[[name]][[1L]] else na
  }
  ok <- nrow(ca) && nrow(cb) && ca$status == "ok" && cb$status == "ok"
  ta <- pick(ca, "matcher_url", NA_character_)
  tb <- pick(cb, "matcher_url", NA_character_)
  da <- pick(ca, "decision", NA_character_)
  db <- pick(cb, "decision", NA_character_)
  data.frame(
    rule_a = pair$rule_a, rule_b = pair$rule_b, group = pair$group,
    mode = mode, backend = backend,
    relation = pair$relation, kinds = pair$kinds,
    uncertain = pair$uncertain,
    spelling_change = TRUE,
    target_a = ta, target_b = tb,
    target_change = if (ok) !identical(ta, tb) else NA,
    decision_a = da, decision_b = db,
    decision_change = if (ok) !identical(da, db) else NA,
    status = if (ok) "ok" else "failed",
    stringsAsFactors = FALSE
  )
}

# ---------------------------------------------------------------------------
# Counterfactuals

# The rules a masked rule belongs with: itself and every rule it pairs with.
ex_family <- function(pairs, rule) {
  hit <- pairs$rule_a == rule | pairs$rule_b == rule
  unique(c(rule, pairs$rule_a[hit], pairs$rule_b[hit]))
}

# The neutral mask of one rule: its value bytes replaced, in the evaluated
# body, by as many ASCII bytes, a `/` and then a letter no witness holds in
# either case. The directive, the line break and the line count stay. NULL
# with a reason when the value is too short (a lone byte) or every filler
# letter occurs in some witness.
ex_mask <- function(bytes, rule, witnesses) {
  n <- rule$value_end - rule$value_start + 1L
  if (is.na(n) || n < 2L) {
    return(list(body = NULL, mask = raw(),
                reason = "value too short to mask"))
  }
  held <- unlist(lapply(witnesses$target_hex, function(h) {
    strtoi(substring(h, seq(1L, nchar(h), 2L), seq(2L, nchar(h), 2L)), 16L)
  }))
  filler <- NA_integer_
  for (f in EX_FILLERS) {
    up <- utf8ToInt(f)
    if (!any(held %in% c(up, up + 0x20L))) {
      filler <- up
      break
    }
  }
  if (is.na(filler)) {
    return(list(body = NULL, mask = raw(),
                reason = "no filler letter is free of every witness"))
  }
  mask <- as.raw(c(0x2fL, rep(filler, n - 1L)))
  out <- bytes
  out[rule$value_start:rule$value_end] <- mask
  list(body = out, mask = mask, reason = NA_character_)
}

# The literal deletion of one rule: its line and the terminator after it
# removed. A modified body, never a neutral counterfactual.
ex_delete <- function(bytes, rule) {
  n <- length(bytes)
  end <- rule$line_end
  if (end < n && bytes[[end + 1L]] == as.raw(0x0dL)) {
    end <- end + 1L
  }
  if (end < n && bytes[[end + 1L]] == as.raw(0x0aL)) {
    end <- end + 1L
  }
  bytes[-(rule$line_start:end)]
}

# Whether two cell sets of one mode and backend match witness by witness on
# `cols` (decision, matched line or window columns).
ex_same <- function(a, b, cols) {
  a <- a[order(a$witness), , drop = FALSE]
  b <- b[order(b$witness), , drop = FALSE]
  identical(a$witness, b$witness) &&
    all(vapply(cols, function(k) identical(a[[k]], b[[k]]), logical(1)))
}

# The window column of one mode and backend's cells (matcher_input_bytes or
# matcher_body_truncated), NA when the cells disagree or none was evaluated.
ex_window <- function(cells, col) {
  v <- unique(cells[[col]][cells$status == "ok"])
  if (length(v) == 1L) v else v[NA_integer_][1L]
}

# The isolated contribution of one masked rule under one mode and backend.
# The mask is neutral there only when every cell was evaluated on both
# bodies, the window columns (`matcher_input_bytes`,
# `matcher_body_truncated`) are unchanged for every witness, no witness is
# matched by the mask itself, and every witness outside the rule's family
# keeps its decision and matched line. Otherwise the cell is "unsupported",
# with the first check that failed; it is never read as a contribution.
ex_contribution <- function(orig, masked, mask, family, witnesses, line) {
  verdict <- function(value, reason = NA_character_) {
    list(isolated_contribution = value, unsupported_reason = reason)
  }
  if (is.null(masked)) {
    return(verdict("unsupported", mask$reason))
  }
  if (any(orig$status != "ok") || any(masked$status != "ok")) {
    return(verdict("unsupported", "a cell failed to evaluate"))
  }
  if (!ex_same(orig, masked,
               c("matcher_input_bytes", "matcher_body_truncated"))) {
    return(verdict("unsupported", "the mask changed the window"))
  }
  # The google matcher reports no raw rule value, so the masked line counts
  # too; reading a line number as the mask is the cautious direction.
  hit <- vapply(masked$matched_rule_value_raw, identical, logical(1),
                mask$mask)
  if (any(hit) || any(masked$matched_line %in% line)) {
    return(verdict("unsupported", "the mask matched a witness"))
  }
  outside <- witnesses$witness[
    is.na(witnesses$witness_rule) | !witnesses$witness_rule %in% family
  ]
  keep <- function(cells) cells[cells$witness %in% outside, , drop = FALSE]
  if (!ex_same(keep(orig), keep(masked), c("decision", "matched_line"))) {
    return(verdict("unsupported", "the mask changed an unrelated witness"))
  }
  verdict(ex_effect(orig, masked, "matched_line"))
}

# What changed between two cell sets: "none", "match_change" (the decisions
# agree, the `match_col` of some witness does not) or "decision_change".
ex_effect <- function(a, b, match_col) {
  if (ex_same(a, b, c("decision", match_col))) {
    "none"
  } else if (ex_same(a, b, "decision")) {
    "match_change"
  } else {
    "decision_change"
  }
}

# The effect of deleting one rule's line under one mode and backend, labeled
# as a modified-body experiment: decisions and matched rule values compared
# (line numbers shift), and whether the window columns moved.
ex_deletion_effect <- function(orig, deleted) {
  if (any(orig$status != "ok") || any(deleted$status != "ok")) {
    return(list(deletion_effect = "failed", window_changed = NA))
  }
  same_window <- ex_same(orig, deleted,
                         c("matcher_input_bytes", "matcher_body_truncated"))
  list(deletion_effect = ex_effect(orig, deleted, "matched_rule_value"),
       window_changed = !same_window)
}

# ---------------------------------------------------------------------------
# Capture metadata

# The capture state of a body from its metadata, through the inventory's
# tri-state: `capture` is NULL (no metadata) or a list of `truncated`, the
# occurrence flags (NA allowed), and `records`, robots.rds-like lists read
# with ei_rds_flag(). FALSE is complete only when some record confirms it;
# NA is never read as FALSE.
ex_capture_state <- function(capture) {
  if (is.null(capture)) {
    return(ei_state(character()))
  }
  flags <- capture$truncated
  confirmed <- any(vapply(capture$records, function(r) {
    isFALSE(ei_rds_flag(r))
  }, logical(1)))
  ei_state(vapply(as.list(flags), ei_occ_state, character(1),
                  confirmed = confirmed))
}

# ---------------------------------------------------------------------------
# One body

# The experiment on one body. `controls` are extra witness paths (ASCII
# strings) outside every candidate. `evaluate` is robots_evaluate_text_v1()
# (the package's export by default). `variants` limits the masked and
# deleted rules (rule indexes; default every candidate). `mask` builds the
# neutral mask (ex_mask()). Returns:
# - meta: the run's settings, the NUL path, the body's capture state, its
#   BOM and its evaluated and removed byte counts.
# - rules: every rule with the inventory's columns, spans in evaluated bytes.
# - pairs: the inventory's candidate pairs.
# - witnesses: one row per target.
# - cells: one row per experiment, variant, witness, mode and backend.
# - changes: ex_changes().
# - contributions: one row per masked rule, mode and backend.
# - deletions: one row per deleted rule, mode and backend.
# - masks: one list per masked rule (ex_variant()).
# Every row carries the body's capture state.
ex_run <- function(body, controls = character(), evaluate = NULL,
                   modes = EX_MODES, backends = EX_BACKENDS,
                   token = EX_TOKENS,
                   capture = NULL, variants = NULL, deletion = TRUE,
                   mask = ex_mask) {
  if (is.null(evaluate)) {
    evaluate <- getExportedValue("robotstxtr", "robots_evaluate_text_v1")
  }
  bytes <- ex_evaluated(body)
  scan <- ei_scan_body(bytes)
  rules <- scan$rules
  witnesses <- ex_witnesses(rules, controls)
  state <- ex_capture_state(capture)
  meta <- list(
    nul_path = EX_NUL_PATH, url_steps = NULL, modes = modes,
    backends = backends, token = token, origin = EX_ORIGIN,
    capture_state = state, bom = scan$bom,
    body_bytes = length(body), evaluated_bytes = length(bytes),
    nul_removed = length(body) - length(bytes)
  )
  out <- list(meta = meta, rules = rules, pairs = scan$pairs,
              witnesses = witnesses, cells = NULL, changes = NULL,
              contributions = NULL, deletions = NULL, masks = list())
  if (!nrow(witnesses)) {
    return(out)
  }
  orig <- ex_cells(evaluate, bytes, witnesses, modes, backends, token,
                   "original")
  if (is.null(variants)) {
    variants <- rules$rule[rules$candidate]
  }
  ctx <- list(evaluate = evaluate, bytes = bytes, witnesses = witnesses,
              modes = modes, backends = backends, token = token,
              pairs = scan$pairs, orig = orig, deletion = deletion,
              mask = mask)
  runs <- lapply(variants, function(v) {
    ex_variant(ctx, rules[rules$rule == v, , drop = FALSE])
  })
  bind <- function(name) {
    parts <- lapply(runs, `[[`, name)
    if (!length(parts) || all(vapply(parts, is.null, logical(1)))) {
      return(NULL)
    }
    x <- do.call(rbind, parts)
    x$capture_state <- rep(state, nrow(x))
    rownames(x) <- NULL
    x
  }
  out$cells <- do.call(rbind, c(list(orig), lapply(runs, `[[`, "cells")))
  out$cells$capture_state <- state
  rownames(out$cells) <- NULL
  out$changes <- ex_changes(scan$pairs, witnesses, out$cells)
  out$contributions <- bind("contributions")
  out$deletions <- bind("deletions")
  out$masks <- lapply(runs, `[[`, "mask")
  out
}

# One masked (and, with `ctx$deletion`, deleted) rule: its cells, its
# contribution per mode and backend, its deletion effect, and its mask
# (the variant, the mask bytes and the masked body, or the reason none was
# built).
ex_variant <- function(ctx, rule) {
  v <- rule$rule
  family <- ex_family(ctx$pairs, v)
  m <- ctx$mask(ctx$bytes, rule, ctx$witnesses)
  masked <- if (!is.null(m$body)) {
    ex_cells(ctx$evaluate, m$body, ctx$witnesses, ctx$modes, ctx$backends,
             ctx$token, "neutral_mask", v)
  }
  deleted <- if (ctx$deletion) {
    ex_cells(ctx$evaluate, ex_delete(ctx$bytes, rule), ctx$witnesses,
             ctx$modes, ctx$backends, ctx$token, "literal_deletion", v)
  }
  grid <- expand.grid(backend = ctx$backends, mode = ctx$modes,
                      stringsAsFactors = FALSE)
  pick <- function(x, k) {
    if (is.null(x)) {
      return(NULL)
    }
    x[x$mode == grid$mode[[k]] & x$backend == grid$backend[[k]], ,
      drop = FALSE]
  }
  contributions <- lapply(seq_len(nrow(grid)), function(k) {
    o <- pick(ctx$orig, k)
    verdict <- ex_contribution(o, pick(masked, k), m, family, ctx$witnesses,
                               rule$line)
    window <- ex_window(o, "matcher_input_bytes")
    data.frame(
      variant = v, mode = grid$mode[[k]], backend = grid$backend[[k]],
      experiment = "neutral_mask", mask_bytes = length(m$mask),
      value_bytes = rule$value_end - rule$value_start + 1L,
      line_end = rule$line_end, window_bytes = window,
      window_truncated = ex_window(o, "matcher_body_truncated"),
      variant_in_window = rule$line_end <= window,
      isolated_contribution = verdict$isolated_contribution,
      unsupported_reason = verdict$unsupported_reason,
      stringsAsFactors = FALSE
    )
  })
  deletions <- if (ctx$deletion) {
    lapply(seq_len(nrow(grid)), function(k) {
      eff <- ex_deletion_effect(pick(ctx$orig, k), pick(deleted, k))
      data.frame(
        variant = v, mode = grid$mode[[k]], backend = grid$backend[[k]],
        experiment = "literal_deletion", modified_body = TRUE,
        deletion_effect = eff$deletion_effect,
        window_changed = eff$window_changed, stringsAsFactors = FALSE
      )
    })
  }
  list(
    cells = rbind(masked, deleted),
    contributions = do.call(rbind, contributions),
    deletions = if (length(deletions)) do.call(rbind, deletions),
    mask = list(variant = v, mask = m$mask, body = m$body, reason = m$reason)
  )
}
