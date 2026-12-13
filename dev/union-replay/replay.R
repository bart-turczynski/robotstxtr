# Versioned union replay (ROBO-tnbhhzvk, ROBO-tteivedo). Usage:
# dev/union-replay/README.md.
#
#   Rscript dev/union-replay/replay.R --bing <repo> --yandex <repo> \
#     --work <dir> --out <dir>
#
# Joins the frozen three-way run at robotstxtr 674471d, and the one at 77483be,
# with the run at 8d9dcce, gives every changed cell a cause or the word
# "unresolved", and writes the tables under results-8d9dcce/. It builds no
# corpus and evaluates no tier itself: robotstxt-cpp-bing owns the builder and
# the runner, runner.R sets their pin, and <work> holds what they wrote (README,
# "Reproduce"). The only evaluation here is the re-reading of the changed cells
# with and without URL preprocessing, on the package the runner installed from
# the pin.
#
# Every row is a statement about three pinned libraries, never about a
# crawler or a webmaster tester.

UR_LEGS <- c("google", "bing", "yandex")
UR_ORIGIN <- "https://comparison.invalid"
UR_NEUTRAL_SITE <- "https://example.com"

# The commits this replay is pinned to. The frozen record files are read out of
# UR_BING_RECORDS, never from a working tree. "since" is the replay before this
# one: the same cells, whose Tier A is the table in results/.
UR_BING_RECORDS <- "fcd321d50b7537fbe6110cd32d26b1328763e061"
UR_PIN <- "8d9dcce1ec44229ff834ffef7d0ec9fc44798d05"
UR_PIN_SINCE <- "77483be0f3ad7f8006046e9287d4973210e3e2b9"
UR_PIN_OLD <- "674471dbe9545567bef74dd88dab3dc9bc9d8f24"
UR_RECORDS <- c(
  old_corpus = "comparisons/three-way/corpus/corpus.records",
  old_results = "comparisons/three-way/results/union-three-way.records",
  since_corpus = "comparisons/three-way/corpus-77483be/corpus.records",
  since_tier_b =
    "comparisons/three-way/results/union-three-way-77483be.records"
)
UR_SINCE_TIER_A <- "results/tier-a.tsv"

# ---------------------------------------------------------------------------
# Reading

ur_sha <- function(bytes) {
  unname(tools::sha256sum(bytes = bytes))
}

ur_hex_raw <- function(hex) {
  if (!nzchar(hex)) {
    return(raw())
  }
  at <- seq(1L, nchar(hex), 2L)
  as.raw(strtoi(substring(hex, at, at + 1L), 16L))
}

ur_git <- function(repo, args) {
  out <- tempfile()
  on.exit(unlink(out))
  status <- system2("git", c("-C", shQuote(repo), args), stdout = out)
  if (!identical(status, 0L)) {
    stop("git ", paste(args, collapse = " "), " failed in ", repo,
         call. = FALSE)
  }
  readBin(out, "raw", n = file.size(out))
}

ur_git_blob <- function(repo, commit, path) {
  ur_git(repo, c("show", shQuote(paste0(commit, ":", path))))
}

ur_text <- function(bytes) {
  strsplit(rawToChar(bytes), "\n", fixed = TRUE)[[1L]]
}

# A `.records` file as a list of `header` (a named vector) and `rows` (a data
# frame). Blocks are separated by an empty line; every block after the first
# holds the same fields in the same order.
ur_records <- function(bytes) {
  lines <- ur_text(bytes)
  block <- cumsum(!nzchar(lines)) + 1L
  keep <- nzchar(lines)
  lines <- lines[keep]
  block <- block[keep]
  at <- regexpr("=", lines, fixed = TRUE)
  key <- substr(lines, 1L, at - 1L)
  value <- substring(lines, at + 1L)
  head <- block == block[[1L]]
  header <- stats::setNames(value[head], key[head])
  key <- key[!head]
  fields <- unique(key)
  n <- length(unique(block[!head]))
  if (!identical(key, rep(fields, n))) {
    stop("records with unequal fields", call. = FALSE)
  }
  rows <- as.data.frame(matrix(value[!head], nrow = n, byrow = TRUE,
                               dimnames = list(NULL, fields)))
  list(header = header, rows = rows)
}

# One row per cell: the corpus columns and, per leg, what the run recorded.
# A cell without one of its legs stops.
ur_run <- function(corpus, results) {
  cell <- sub("-(google|bing_library|yandex_library)$", "", results$id)
  leg <- sub("_library$", "", results$leg)
  take <- c("decision", "reason", "matcher_status", "matched_rule_type",
            "matched_rule_value_sha256", "matched_line")
  for (l in UR_LEGS) {
    at <- match(paste(corpus$id, l), paste(cell, leg))
    if (anyNA(at)) {
      stop("a cell has no ", l, " result", call. = FALSE)
    }
    for (f in take) {
      corpus[[paste(l, f, sep = "_")]] <- results[[f]][at]
    }
  }
  corpus$fragment <- ur_fragment(corpus$path_query_hex)
  corpus
}

# An unencoded `#` in the target: the URL step drops it, so no library sees
# it (robotstxt-cpp-bing, out_of_contract_target()). Bytes, never a search in
# the hex text, where "23" can straddle two bytes.
ur_fragment <- function(path_query_hex) {
  vapply(path_query_hex, function(h) {
    any(ur_hex_raw(h) == as.raw(0x23L))
  }, logical(1L), USE.NAMES = FALSE)
}

# ---------------------------------------------------------------------------
# Join

# Cell ids are numbered afresh for each corpus, so the key is the body, the
# target, the tier and the token asked about.
ur_key <- function(cells) {
  paste(cells$body_sha256, cells$path_query_sha256, cells$tier,
        ifelse(cells$tier == "B", "*", cells$native_token))
}

# The row of `new` for each row of `old`; stops unless each old cell has
# exactly one.
ur_join <- function(old, new, key = ur_key) {
  k_old <- key(old)
  k_new <- key(new)
  if (anyDuplicated(k_old) || anyDuplicated(k_new)) {
    stop("the join key repeats", call. = FALSE)
  }
  at <- match(k_old, k_new)
  if (anyNA(at)) {
    stop(sum(is.na(at)), " old cells have no new cell", call. = FALSE)
  }
  same <- old$body_sha256 == new$body_sha256[at] &
    old$path_query_sha256 == new$path_query_sha256[at]
  if (!all(same)) {
    stop(sum(!same), " old cells joined to another body or target",
         call. = FALSE)
  }
  at
}

# ---------------------------------------------------------------------------
# Changes

# One row per old cell and leg whose answer changed: the decision, the
# reason, or, under one decision, the rule or its line.
ur_changes <- function(old, new, at) {
  parts <- lapply(UR_LEGS, function(l) {
    o <- function(f) old[[paste(l, f, sep = "_")]]
    n <- function(f) new[[paste(l, f, sep = "_")]][at]
    changed <- o("decision") != n("decision") | o("reason") != n("reason") |
      o("matched_rule_type") != n("matched_rule_type") |
      o("matched_rule_value_sha256") != n("matched_rule_value_sha256") |
      o("matched_line") != n("matched_line")
    data.frame(
      tier = old$tier, old_id = old$id, new_id = new$id[at], leg = l,
      token = ur_leg_token(new$legs[at], l),
      dimension = new$dimension[at], fragment = old$fragment,
      body_sha256 = old$body_sha256,
      path_query_sha256 = old$path_query_sha256,
      old_decision = o("decision"), new_decision = n("decision"),
      old_reason = o("reason"), new_reason = n("reason"),
      old_line = o("matched_line"), new_line = n("matched_line"),
      old_rule_sha256 = o("matched_rule_value_sha256"),
      new_rule_sha256 = n("matched_rule_value_sha256"),
      row = at
    )[changed, , drop = FALSE]
  })
  out <- do.call(rbind, parts)
  out <- out[order(out$old_id, match(out$leg, UR_LEGS)), , drop = FALSE]
  rownames(out) <- NULL
  out
}

ur_leg_token <- function(legs, leg) {
  sub(paste0("^(?:.*;)?", leg, ":([^;]*).*$"), "\\1", legs, perl = TRUE)
}

# ---------------------------------------------------------------------------
# Causes
#
# Attribution, not evaluation: each cause is an adopted change with a source,
# and a test that the deciding rule or the target has the property that the
# change is about. The deciding rule is the old one when a disallow went away
# and the new one when a disallow appeared, read from the body at the line the
# library reported and checked against the rule hash it reported.

UR_CAUSES <- data.frame(
  cause = c("google-body-limit", "bing-inert-non-ascii",
            "bing-misspelled-field", "yandex-stack-end",
            "yandex-precolon-space", "yandex-non-ascii", "yandex-escape"),
  leg = c("google", "bing", "bing", "yandex", "yandex", "yandex", "yandex"),
  source = c(
    "ROBO-phfbpfiy (NEWS: 512,000 bytes, not 524,288)",
    "ROBO-spssfbdo; robotstxtbing 0.2.0 spec 10 (2026-12-03)",
    "ROBO-tteivedo; robotstxtbing 0.3.0 spec 9.2.4 (2026-12-13)",
    "ROBO-akmpmvht; robotstxtyandex 0.3.0 item 6 (Y5)",
    "ROBO-ofsrftdt; robotstxtyandex 0.3.0 item 3 (Y3)",
    "ROBO-spssfbdo; robotstxtyandex 0.3.0 item 4 (Y4)",
    "ROBO-polznjqh; robotstxtyandex 0.3.0 item 4 (Y7)"
  )
)
UR_CONTRACT_SOURCE <- "ROBO-bqfdoimn"
UR_PREPROCESSING_SOURCE <- "ROBO-bnvdmdjr; ADR 0002"

# The misspelled field names robotstxtbing 0.3.0 reads, byte for byte. Bingbot
# reads all of them, AdIdxBot the marked ones, every other token none.
UR_BING_NAMES <- data.frame(
  name = c("Disalow", "Disallow-extra", "Dissallow", "Dissalow", "Diasllow",
           "Disallaw", "Disallowed", "Disalowed", "Disallawx", "User agent",
           "Useragent"),
  agent = rep(c(FALSE, TRUE), c(9L, 2L)),
  adidxbot = c(TRUE, TRUE, rep(FALSE, 7L), TRUE, FALSE)
)

# A NUL cannot be in an R string: it is read as byte 0x01 here. No body of the
# two corpora holds one; a Yandex fixture outside them does.
ur_lines <- function(body) {
  body[body == as.raw(0L)] <- as.raw(1L)
  strsplit(rawToChar(body), "\r\n|\r|\n", useBytes = TRUE)[[1L]]
}

ur_is_agent <- function(lines) {
  grepl("^[ \t]*[Uu][Ss][Ee][Rr]-[Aa][Gg][Ee][Nn][Tt][ \t]*:", lines,
        useBytes = TRUE)
}

ur_is_access <- function(lines) {
  grepl(paste0("^[ \t]*([Dd][Ii][Ss])?[Aa][Ll][Ll][Oo][Ww][ \t]*:"), lines,
        useBytes = TRUE)
}

ur_precolon <- function(line) {
  grepl("^[^:#]*[ \t]:", line, useBytes = TRUE)
}

ur_value <- function(line) {
  value <- sub("^[^:]*:", "", line, useBytes = TRUE)
  value <- sub("#.*$", "", value, useBytes = TRUE)
  gsub("^[ \t]+|[ \t]+$", "", value, useBytes = TRUE)
}

ur_has_high <- function(text) {
  any(charToRaw(text) >= as.raw(0x80L))
}

# A percent escape that the Yandex target normalization rewrites: one with a
# lower-case digit, or one of an RFC 3986 unreserved character.
ur_has_moved_escape <- function(text) {
  esc <- regmatches(text, gregexpr("%[0-9A-Fa-f]{2}", text,
                                   useBytes = TRUE))[[1L]]
  if (!length(esc)) {
    return(FALSE)
  }
  byte <- strtoi(substring(esc, 2L), 16L)
  plain <- c(0x30:0x39, 0x41:0x5a, 0x61:0x7a, 0x2d, 0x2e, 0x5f, 0x7e)
  any(grepl("[a-f]", esc) | byte %in% plain)
}

# A byte pair of the inert set, robotstxtbing 0.2.0 spec section 10.
ur_has_inert <- function(text) {
  grepl(paste0("\\xC2[\\x81\\x8D\\x8F\\x90\\x9D\\xA0-\\xBF]|",
               "\\xC3[\\x80-\\xBF]|",
               "\\xCC[\\x81\\x84\\x85\\x88\\x8A]|\\xCC\\xA7"),
        text, perl = TRUE, useBytes = TRUE)
}

# Whether the `User-agent` run above line `at` holds a line that is neither
# a `User-agent` nor an access line between two `User-agent` lines.
ur_stack_gap <- function(lines, at) {
  above <- rev(lines[seq_len(at - 1L)])
  agent <- ur_is_agent(above)
  first <- match(TRUE, agent)
  if (is.na(first)) {
    return(FALSE)
  }
  stop_at <- match(TRUE, ur_is_access(above) & seq_along(above) > first,
                   nomatch = length(above) + 1L)
  run <- which(agent & seq_along(above) < stop_at)
  any(diff(run) > 1L)
}

# Which lines have a misspelled field name that robotstxtbing reads for
# `token`: a `User-agent` one, or a `Disallow` one.
ur_misspelled <- function(lines, token, agent) {
  take <- UR_BING_NAMES$agent == agent &
    (token == "bingbot" | token == "adidxbot" & UR_BING_NAMES$adidxbot)
  key <- gsub("^[ \t]+|[ \t]+$", "", sub(":.*$", "", lines, useBytes = TRUE),
              useBytes = TRUE)
  grepl(":", lines, fixed = TRUE, useBytes = TRUE) &
    key %in% UR_BING_NAMES$name[take]
}

# The `User-agent` lines, misspelled ones included, of the group that holds
# line `at` for `token`: the nearest one above and those joined to it.
ur_group_lines <- function(lines, at, token) {
  agent <- ur_is_agent(lines) | ur_misspelled(lines, token, TRUE)
  above <- rev(which(agent[seq_len(at)]))
  if (!length(above)) {
    return(integer())
  }
  from <- above[[1L]]
  skipped <- grepl("^[ \t]*(#.*)?$", lines, useBytes = TRUE)
  run <- from
  while (from > 1L && (agent[[from - 1L]] || skipped[[from - 1L]])) {
    from <- from - 1L
    if (agent[[from]]) {
      run <- c(from, run)
    }
  }
  run
}

# Whether a misspelled field name that Bing reads for `token` has a part in
# the answer before or after the change. `at` is the line of the old deciding
# rule and that of the new one, NA for none. One of three:
# - a deciding line is itself a misspelled `Disallow`;
# - a deciding line is in a group with a misspelled `User-agent` line, which
#   gives the rule to the token or takes it away from the group above;
# - only a misspelled `User-agent` line names the token, so its group replaces
#   the `*` group that decided before.
ur_by_misspelled <- function(lines, at, token) {
  at <- at[!is.na(at)]
  agent <- ur_misspelled(lines, token, TRUE)
  in_group <- vapply(at, function(i) {
    any(agent[ur_group_lines(lines, i, token)])
  }, logical(1L))
  named <- grepl(paste0("^", ur_any_case(token), "([ /*].*)?$"),
                 ur_value(lines), useBytes = TRUE)
  any(ur_misspelled(lines, token, FALSE)[at]) || any(in_group) ||
    (any(named & agent) && !any(named & ur_is_agent(lines)))
}

# The causes whose property one changed row has. `row` is one row of
# ur_changes(), `body` and `target` are raw.
ur_cause <- function(row, body, target, causes = UR_CAUSES) {
  gone <- row$old_decision == "disallow" && row$new_decision == "allow"
  came <- row$old_decision == "allow" && row$new_decision == "disallow"
  if (!gone && !came) {
    return(character())
  }
  at <- suppressWarnings(as.integer(if (gone) row$old_line else row$new_line))
  sha <- if (gone) row$old_rule_sha256 else row$new_rule_sha256
  lines <- ur_lines(body)
  if (is.na(at) || at > length(lines)) {
    return(character())
  }
  rule <- ur_value(lines[[at]])
  if (ur_sha(charToRaw(rule)) != sha) {
    return(character())
  }
  text <- rawToChar(target)
  agent <- match(TRUE, ur_is_agent(rev(lines[seq_len(at)])))
  agent <- if (is.na(agent)) "" else lines[[at - agent + 1L]]
  before <- sum(nchar(lines[seq_len(at)], type = "bytes") + 1L)
  both <- suppressWarnings(as.integer(c(row$old_line, row$new_line)))
  has <- c(
    "google-body-limit" = gone && length(body) > 512000L && before > 512000L,
    "bing-inert-non-ascii" = gone && ur_has_inert(rule),
    "bing-misspelled-field" = ur_by_misspelled(lines, both, row$token),
    "yandex-stack-end" = gone && ur_stack_gap(lines, at),
    "yandex-precolon-space" =
      ur_precolon(lines[[at]]) || (gone && ur_precolon(agent)),
    "yandex-non-ascii" = ur_has_high(if (gone) rule else text),
    "yandex-escape" = ur_has_moved_escape(if (gone) rule else text)
  )
  causes$cause[causes$leg == row$leg & has[causes$cause]]
}

# The class, cause and source of every changed row, in this order:
# - "contract change": a strict backend that answered nothing for a foreign
#   token at the old pin and decides it now. Never a matcher correction.
# - "preprocessing": the answer returns to the old one without the URL step.
# - "matcher correction": one or more adopted causes fit.
# - "unresolved": none does, or the new run decides nothing.
# Adds `none_decision` and `none_line` from `none`, the same rows read with
# url_normalization = "none".
ur_classify <- function(changes, none, bodies, targets, causes = UR_CAUSES) {
  n <- nrow(changes)
  out <- data.frame(class = rep("unresolved", n), cause = "unresolved",
                    source = "none")
  foreign <- c("unsupported_profile", "unsupported_product_token")
  for (i in seq_len(n)) {
    row <- changes[i, ]
    if (row$old_decision == "absent") {
      if (row$old_reason %in% foreign && row$leg != "google" &&
            row$new_decision %in% c("allow", "disallow")) {
        out[i, ] <- list("contract change", "foreign-token-decided",
                         UR_CONTRACT_SOURCE)
      }
      next
    }
    if (none$decision[[i]] == row$old_decision &&
          none$line[[i]] == row$old_line &&
          none$decision[[i]] != row$new_decision) {
      out[i, ] <- list("preprocessing", "url-normalization-rfc3986",
                       UR_PREPROCESSING_SOURCE)
      next
    }
    hit <- ur_cause(row, bodies[[row$body_sha256]],
                    targets[[row$path_query_sha256]], causes)
    if (length(hit)) {
      src <- causes$source[match(hit, causes$cause)]
      out[i, ] <- list("matcher correction", paste(hit, collapse = "+"),
                       paste(src, collapse = " + "))
    }
  }
  cbind(changes, none_decision = none$decision, none_line = none$line, out)
}

# ---------------------------------------------------------------------------
# Evaluation of the changed rows

# Each row's answer under one URL mode, "absent" when there is none.
ur_evaluate <- function(changes, bodies, targets, mode, evaluate) {
  decision <- line <- rep(NA_character_, nrow(changes))
  for (b in unique(changes$body_sha256)) {
    at <- which(changes$body_sha256 == b)
    urls <- vapply(changes$path_query_sha256[at], function(t) {
      path <- rawToChar(targets[[t]])
      Encoding(path) <- "UTF-8"
      paste0(UR_ORIGIN, path)
    }, character(1L), USE.NAMES = FALSE)
    res <- evaluate(bodies[[b]], urls, changes$token[at], changes$leg[at],
                    changes$leg[at], url_normalization = mode)$results
    decision[at] <- ifelse(is.na(res$url_decision), "absent",
                           res$url_decision)
    line[at] <- ifelse(is.na(res$matched_line), "none",
                       as.character(res$matched_line))
  }
  data.frame(decision = decision, line = line)
}

# ---------------------------------------------------------------------------
# Summaries

# The three decisions of each cell, as one letter each: google, bing, yandex.
ur_vector <- function(cells) {
  letter <- c(allow = "A", disallow = "D", absent = "-")
  parts <- lapply(UR_LEGS, function(l) {
    unname(letter[cells[[paste0(l, "_decision")]]])
  })
  do.call(paste0, parts)
}

# Cells, cells in contract, and of those the unanimous and the split ones.
# Tier B only: Tier A mixes group selection with matching and has no rate.
ur_rates <- function(cells) {
  if (any(cells$tier != "B")) {
    stop("rates are for Tier B only", call. = FALSE)
  }
  v <- ur_vector(cells)
  one <- v %in% c("AAA", "DDD", "---")
  in_contract <- !cells$fragment
  c(cells = nrow(cells), unanimous = sum(one), split = sum(!one),
    in_contract = sum(in_contract),
    in_contract_unanimous = sum(one & in_contract),
    in_contract_split = sum(!one & in_contract))
}

# ---------------------------------------------------------------------------
# Coverage of the ticket's list

# A pattern for any of `names` in any letter case. Spelled out, because the
# regex engine's own case folding follows the locale.
ur_any_case <- function(names) {
  one <- vapply(strsplit(names, "", fixed = TRUE), function(x) {
    at <- match(x, letters)
    paste(ifelse(is.na(at), x, paste0("[", LETTERS[at], x, "]")),
          collapse = "")
  }, character(1L))
  paste0("(", paste(one, collapse = "|"), ")")
}

# A byte-order mark is a property of its own, so the fields of the first line
# are read without it.
ur_body_features <- function(body) {
  bom <- as.raw(c(0xefL, 0xbbL, 0xbfL))
  marked <- length(body) >= 3L && identical(body[1:3], bom)
  lines <- ur_lines(if (marked) body[-(1:3)] else body)
  agent <- ur_value(lines[ur_is_agent(lines)])
  access <- lines[ur_is_access(lines)]
  value <- ur_value(access)
  allow <- grepl("^[ \t]*[Aa]", access, useBytes = TRUE)
  key <- gsub("^[ \t]+|[ \t]+$", "", sub(":.*$", "", lines, useBytes = TRUE),
              useBytes = TRUE)
  known <- paste0("^", ur_any_case(c(
    "user-agent", "allow", "disallow", "sitemap", "crawl-delay",
    "clean-param", "host"
  )), "?$")
  record <- grepl(":", lines, fixed = TRUE, useBytes = TRUE) &
    !grepl("^[ \t]*#", lines, useBytes = TRUE)
  n <- length(body)
  cr <- which(body == as.raw(0x0dL))
  lf_after <- body[pmin(cr + 1L, n)] == as.raw(0x0aL)
  run <- which(ur_is_agent(lines) | ur_is_access(lines))
  kind <- ur_is_agent(lines)[run]
  c(
    "bare CR" = !all(lf_after),
    "CR LF" = any(lf_after),
    "byte-order mark" = marked,
    "partial byte-order mark" =
      n >= 3L && body[[1L]] == bom[[1L]] && !marked,
    "directive without a colon" = any(grepl(
      paste0("^[ \t]*", ur_any_case(c("disallow", "allow", "user-agent")),
             "[ \t]+[^:]*$"),
      lines, useBytes = TRUE
    )),
    "space or tab before the colon" =
      any(record & ur_precolon(lines)),
    "body over 512,000 bytes" = n > 512000L,
    "line over 16,663 bytes" = any(nchar(lines, type = "bytes") > 16663L),
    "Allow of an index.htm path" =
      any(grepl("/index.htm", value[allow], fixed = TRUE, useBytes = TRUE)),
    "slash in a rule's query" =
      any(grepl("^[^?]*\\?.*/", value, useBytes = TRUE)),
    "trailing star" = any(grepl("\\*$", value, useBytes = TRUE)),
    "field name outside the known set" =
      any(record & !grepl(known, key, useBytes = TRUE)),
    "agent named in two lines" = anyDuplicated(agent) > 0L,
    "last group without a rule" = length(kind) > 0L && kind[[length(kind)]],
    "empty User-agent" = !all(nzchar(agent)),
    "empty Allow or Disallow" = !all(nzchar(value)),
    "raw non-ASCII rule" =
      any(vapply(value, ur_has_high, logical(1L))),
    "percent escape in a rule" =
      any(grepl("%", value, fixed = TRUE, useBytes = TRUE)),
    "NUL byte" = any(body == as.raw(0L)),
    "invalid UTF-8 body" = !validUTF8(rawToChar(body))
  )
}

ur_target_features <- function(target) {
  text <- rawToChar(target)
  c(
    "slash in the target's query" = grepl("^[^?]*\\?.*/", text,
                                          useBytes = TRUE),
    "raw non-ASCII target" = ur_has_high(text),
    "percent escape in the target" = grepl("%", text, fixed = TRUE,
                                           useBytes = TRUE),
    "malformed escape in the target" =
      grepl("%(?![0-9A-Fa-f]{2})", text, perl = TRUE, useBytes = TRUE),
    "dot segment in the target" =
      grepl("/\\.\\.?(/|$)", text, useBytes = TRUE),
    "invalid UTF-8 target" = !validUTF8(text)
  )
}

# Cells per property and tier, and the Tier B splits among them in contract.
ur_coverage <- function(cells, bodies, targets) {
  b <- vapply(bodies, ur_body_features, logical(20L))
  t <- vapply(targets, ur_target_features, logical(6L))
  has <- rbind(b[, cells$body_sha256, drop = FALSE],
               t[, cells$path_query_sha256, drop = FALSE])
  split <- cells$tier == "B" & !cells$fragment &
    !ur_vector(cells) %in% c("AAA", "DDD")
  data.frame(
    property = rownames(has),
    tier_a_cells = unname(rowSums(has[, cells$tier == "A", drop = FALSE])),
    tier_b_cells = unname(rowSums(has[, cells$tier == "B", drop = FALSE])),
    tier_b_splits = unname(rowSums(has[, split, drop = FALSE]))
  )
}

# ---------------------------------------------------------------------------
# Inputs outside the records

# The bytes of every body of `cells`, by hash, each checked against it. Tier
# B bodies come from <work>/corpus, the others from the sibling commit the
# corpus names.
ur_bodies <- function(cells, corpus_dir, repos, commits) {
  one <- cells[!duplicated(cells$body_sha256), , drop = FALSE]
  out <- lapply(seq_len(nrow(one)), function(i) {
    root <- one$body_root[[i]]
    bytes <- if (root == "derived") {
      path <- file.path(corpus_dir, one$body_ref[[i]])
      readBin(path, "raw", n = file.size(path))
    } else {
      ur_git_blob(repos[[root]], commits[[root]], one$body_ref[[i]])
    }
    if (ur_sha(bytes) != one$body_sha256[[i]]) {
      stop("body hash mismatch: ", one$body_ref[[i]], call. = FALSE)
    }
    bytes
  })
  stats::setNames(out, one$body_sha256)
}

ur_targets <- function(cells) {
  one <- cells[!duplicated(cells$path_query_sha256), , drop = FALSE]
  stats::setNames(lapply(one$path_query_hex, ur_hex_raw),
                  one$path_query_sha256)
}

# The fixtures the builder leaves out, named from the Yandex commit: cases on
# a host other than the neutral one (the hostname-IDNA transport set, and the
# files served from a test origin), and cases whose body has a `Host:` line.
ur_yandex_exclusions <- function(repo, commit) {
  files <- ur_text(ur_git(repo, c("ls-tree", "-r", "--name-only", commit,
                                  "corpus/observations",
                                  "corpus/expectations")))
  files <- files[grepl("^corpus/(observations|expectations)/[^/]+[.]json$",
                       files)]
  json <- function(path) {
    jsonlite::fromJSON(rawToChar(ur_git_blob(repo, commit, path)),
                       simplifyVector = FALSE)
  }
  index <- json("corpus/bodies/index.json")$bodies
  path <- vapply(index, `[[`, character(1L), "path")
  id <- vapply(index, `[[`, character(1L), "body_id")
  host <- vapply(path, function(p) {
    any(grepl("^[ \t]*[Hh][Oo][Ss][Tt][ \t]*:",
              ur_lines(ur_git_blob(repo, commit, p)), useBytes = TRUE))
  }, logical(1L))
  host <- id[host]
  rows <- lapply(files, function(f) {
    x <- json(f)
    name <- sub("[.]json$", "", basename(f))
    observed <- startsWith(f, "corpus/observations/")
    n <- if (observed) length(x$cases) else 1L
    if (observed && !identical(x$site, UR_NEUTRAL_SITE)) {
      idna <- grepl("hostname-idna-transport", name, fixed = TRUE)
      data.frame(kind = if (idna) "idna-host" else "served-host",
                 ref = name, cells = n)
    } else if (isTRUE(x$body_id %in% host)) {
      data.frame(kind = "host-directive", ref = name, cells = n)
    }
  })
  do.call(rbind, rows)
}

# ---------------------------------------------------------------------------
# Output

ur_write <- function(x, path) {
  if (any(grepl("[\t\n]", as.matrix(x)))) {
    stop("a tab or line break in ", path, call. = FALSE)
  }
  con <- file(path, "wb")
  on.exit(close(con))
  utils::write.table(x, con, sep = "\t", quote = FALSE, row.names = FALSE,
                     na = "NA", eol = "\n")
}

ur_read <- function(path) {
  utils::read.delim(path, colClasses = "character", quote = "",
                    comment.char = "", na.strings = "NA")
}

# A table as ur_write() and ur_read() would return it.
ur_as_read <- function(x) {
  x[] <- lapply(x, as.character)
  rownames(x) <- NULL
  x
}

# One tier of a run as it is committed, one row per cell.
ur_tier_table <- function(cells) {
  out <- cells[, c("id", "origin", "dimension", "native_token", "fragment",
                   "body_sha256", "path_query_sha256")]
  for (l in UR_LEGS) {
    out[[paste0(l, "_status")]] <- cells[[paste0(l, "_matcher_status")]]
    out[[l]] <- cells[[paste0(l, "_decision")]]
    out[[paste0(l, "_rule")]] <- cells[[paste0(l, "_matched_rule_type")]]
    out[[paste0(l, "_line")]] <- cells[[paste0(l, "_matched_line")]]
  }
  out
}

# A run in the shape of ur_run(), from its two committed tier tables. They
# leave out two columns: the reason, "decided" for an evaluated cell, and the
# rule's digest, taken here from the value at the reported line. Google reports
# some rules rewritten, such as a raw non-ASCII one, so two runs are compared by
# that digest only when both come from here.
ur_from_tables <- function(tier_a, tier_b, corpus, bodies) {
  table <- rbind(tier_a, tier_b)
  out <- corpus
  if (!identical(out$id, table$id)) {
    stop("the tables' cells are not the corpus's", call. = FALSE)
  }
  text <- lapply(bodies, ur_lines)
  for (l in UR_LEGS) {
    at <- function(f) paste(l, f, sep = "_")
    line <- table[[at("line")]]
    status <- table[[at("status")]]
    out[[at("decision")]] <- table[[l]]
    out[[at("reason")]] <- ifelse(status == "evaluated", "decided", "unknown")
    out[[at("matcher_status")]] <- status
    out[[at("matched_rule_type")]] <- table[[at("rule")]]
    out[[at("matched_rule_value_sha256")]] <- vapply(
      seq_along(line), function(i) {
        if (line[[i]] == "none") {
          return("none")
        }
        rule <- text[[out$body_sha256[[i]]]][[as.integer(line[[i]])]]
        ur_sha(charToRaw(ur_value(rule)))
      }, character(1L)
    )
    out[[at("matched_line")]] <- line
  }
  out$fragment <- ur_fragment(out$path_query_hex)
  out
}

ur_exclusion_table <- function(old, new, at, yandex) {
  old_id <- rep("none", nrow(new))
  old_id[at] <- old$id
  f <- new$fragment
  rbind(
    data.frame(
      kind = "fragment", tier = new$tier[f], old_id = old_id[f],
      new_id = new$id[f], ref = new$origin_ref[f], cells = 1L,
      reason = "an unencoded # is cut before any library reads the target"
    ),
    data.frame(
      kind = yandex$kind, tier = "none", old_id = "none", new_id = "none",
      ref = yandex$ref, cells = yandex$cells,
      reason = unname(c(
        "idna-host" = "the host is the variable under test",
        "served-host" = "read from a test origin, not the neutral site",
        "host-directive" = "a Host: line; left out by the frozen protocol"
      )[yandex$kind])
    )
  )
}

# The libraries of one run, from its header.
ur_identity <- function(header, prefix) {
  take <- c("unified_pin_commit", "package_version", "engine_contract_id",
            "engine_schema_revision", "matcher_revision_google",
            "bing_library_version", "bing_payload_commit",
            "bing_contract_revision", "bing_bingbot_profile_revision",
            "bing_adidxbot_profile_revision",
            "bing_release_manifest_sha256", "yandex_library_version",
            "yandex_payload_commit", "yandex_profile_id",
            "yandex_accepted_corpus_revision", "yandex_evidence_snapshot",
            "corpus_cells_sha256", "r_version", "r_platform")
  stats::setNames(header[take], paste(prefix, take, sep = "_"))
}

ur_write_dcf <- function(fields, path) {
  con <- file(path, "wb")
  on.exit(close(con))
  writeLines(paste0(names(fields), ": ", fields), con, sep = "\n")
}

# ---------------------------------------------------------------------------
# Main

ur_args <- function(args) {
  want <- c("--bing", "--yandex", "--work", "--out")
  at <- match(want, args)
  if (length(args) != 8L || anyNA(at)) {
    stop("expected: ", paste(want, "<path>", collapse = " "), call. = FALSE)
  }
  stats::setNames(as.list(args[at + 1L]), sub("^--", "", want))
}

ur_count <- function(x) {
  t <- table(x)
  paste(names(t), t, sep = "=", collapse = "; ")
}

# Stops unless every run was made on the cells of `corpus`.
ur_same_cells <- function(corpus, runs) {
  ran <- vapply(runs, function(x) {
    x$header[["corpus_cells_sha256"]]
  }, character(1L))
  if (any(ran != corpus$header[["cells_sha256"]])) {
    stop("a run was made on another corpus", call. = FALSE)
  }
}

ur_main <- function(args, here) {
  opt <- ur_args(args)
  work <- function(...) file.path(opt$work, ...)
  blobs <- lapply(UR_RECORDS, function(p) {
    ur_git_blob(opt$bing, UR_BING_RECORDS, p)
  })
  # The corpus was built again, under the new pin's name: the cells are the
  # committed ones, byte for byte, and only the header may differ.
  corpus_bytes <- readBin(work("corpus", "corpus.records"), "raw",
                          n = file.size(work("corpus", "corpus.records")))
  corpus <- ur_records(corpus_bytes)
  since_corpus <- ur_records(blobs$since_corpus)
  if (!identical(corpus$rows, since_corpus$rows) ||
        corpus$header[["cells_sha256"]] !=
          since_corpus$header[["cells_sha256"]]) {
    stop("the corpus differs from the committed one", call. = FALSE)
  }
  tier_bytes <- lapply(c(a = "tier-a.records", b = "tier-b.records"),
                       function(f) readBin(work(f), "raw",
                                           n = file.size(work(f))))
  tier_a <- ur_records(tier_bytes$a)
  tier_b <- ur_records(tier_bytes$b)
  since_b <- ur_records(blobs$since_tier_b)
  old_corpus <- ur_records(blobs$old_corpus)
  old_results <- ur_records(blobs$old_results)
  pins <- vapply(list(tier_a, tier_b, since_b, old_results), function(x) {
    x$header[["unified_pin_commit"]]
  }, character(1L))
  if (!identical(pins, c(UR_PIN, UR_PIN, UR_PIN_SINCE, UR_PIN_OLD))) {
    stop("a run names another pin", call. = FALSE)
  }
  ur_same_cells(corpus, list(tier_a, tier_b))
  new <- ur_run(corpus$rows, rbind(tier_a$rows, tier_b$rows))
  old <- ur_run(old_corpus$rows, old_results$rows)
  at <- ur_join(old, new)

  repos <- list(bing_repo = opt$bing, yandex_corpus = opt$yandex)
  commits <- list(bing_repo = corpus$header[["bing_corpus_commit"]],
                  yandex_corpus = corpus$header[["yandex_corpus_commit"]])
  bodies <- ur_bodies(new, work("corpus"), repos, commits)
  targets <- ur_targets(new)

  # The package the runner installed, and no other.
  marker <- readLines(work("work", "installed-pin.txt"))
  if (!identical(marker, UR_PIN)) {
    stop("<work> holds another pin", call. = FALSE)
  }
  lib <- normalizePath(work("work", "library"), mustWork = TRUE)
  .libPaths(c(lib, .libPaths()))
  loadNamespace("robotstxtr", lib.loc = lib)
  evaluate <- getExportedValue("robotstxtr", "robots_evaluate_text_v1")

  explain <- function(changes) {
    again <- ur_evaluate(changes, bodies, targets, "rfc3986", evaluate)
    if (!identical(again$decision, changes$new_decision) ||
          !identical(again$line, changes$new_line)) {
      stop("the default mode does not repeat the run", call. = FALSE)
    }
    none <- ur_evaluate(changes, bodies, targets, "none", evaluate)
    out <- ur_classify(changes, none, bodies, targets)
    out$row <- NULL
    out
  }
  changes <- explain(ur_changes(old, new, at))

  # The run before this one, on the same cells: both sides in the shape of the
  # committed tables, and Tier B a second time from the full records.
  since_manifest <- read.dcf(file.path(here, "results", "manifest.dcf"))[1L, ]
  since_a_path <- file.path(here, UR_SINCE_TIER_A)
  since_a_sha <- ur_sha(readBin(since_a_path, "raw",
                                n = file.size(since_a_path)))
  if (since_manifest[["new_unified_pin_commit"]] != UR_PIN_SINCE ||
        since_manifest[["output_tier-a.tsv"]] != since_a_sha) {
    stop(UR_SINCE_TIER_A, " is not its manifest's", call. = FALSE)
  }
  cells_b <- corpus$rows[corpus$rows$tier == "B", ]
  since_run_b <- ur_run(cells_b, since_b$rows)
  since <- ur_from_tables(ur_read(since_a_path),
                          ur_as_read(ur_tier_table(since_run_b)),
                          corpus$rows, bodies)
  now <- ur_from_tables(ur_as_read(ur_tier_table(new[new$tier == "A", ])),
                        ur_as_read(ur_tier_table(new[new$tier == "B", ])),
                        corpus$rows, bodies)
  recent <- explain(ur_changes(since, now, ur_join(since, now)))
  full <- ur_changes(since_run_b, new[new$tier == "B", ],
                     seq_len(nrow(cells_b)))
  if (!identical(paste(full$new_id, full$leg),
                 paste(recent$new_id, recent$leg)[recent$tier == "B"])) {
    stop("the records of Tier B differ on other legs", call. = FALSE)
  }

  runner <- new.env(parent = globalenv())
  sys.source(file.path(here, "runner.R"), envir = runner)
  enc <- new.env(parent = globalenv())
  sys.source(file.path(here, "encoding.R"), envir = enc)
  encoding <- enc$ue_table(here, evaluate)

  yandex <- ur_yandex_exclusions(opt$yandex, commits$yandex_corpus)
  if (sum(yandex$cells[yandex$kind == "host-directive"]) !=
        as.integer(corpus$header[["excluded_host_scoped"]])) {
    stop("the Host: exclusions are not the builder's", call. = FALSE)
  }
  tables <- list(
    "tier-a.tsv" = ur_tier_table(new[new$tier == "A", ]),
    "tier-b.tsv" = ur_tier_table(new[new$tier == "B", ]),
    "changes.tsv" = changes,
    "changes-since-77483be.tsv" = recent,
    "exclusions.tsv" = ur_exclusion_table(old, new, at, yandex),
    "coverage.tsv" = ur_coverage(new, bodies, targets),
    "encoding.tsv" = encoding
  )
  dir.create(opt$out, showWarnings = FALSE, recursive = TRUE)
  for (name in names(tables)) {
    ur_write(tables[[name]], file.path(opt$out, name))
  }

  decided <- changes[changes$class != "contract change", ]
  figures <- c(
    old_tier_b = ur_rates(old[old$tier == "B", ]),
    since_tier_b = ur_rates(since_run_b),
    new_tier_b = ur_rates(new[new$tier == "B", ])
  )
  names(figures) <- sub(".", "_", names(figures), fixed = TRUE)
  file_sha <- vapply(names(tables), function(name) {
    ur_sha(readBin(file.path(opt$out, name), "raw",
                   n = file.size(file.path(opt$out, name))))
  }, character(1L))
  ur_write_dcf(c(
    schema = "robotstxtr.union_replay/v1",
    issue = "ROBO-tteivedo; the method is ROBO-tnbhhzvk's",
    claim = "three pinned libraries; no crawler or tester claim",
    ur_identity(tier_b$header, "new"),
    new_rurl_version = as.character(utils::packageVersion("rurl")),
    new_url_normalization = "rfc3986 (the default); changed cells also none",
    ur_identity(since_b$header, "since"),
    ur_identity(old_results$header, "old"),
    runner$rn_fields(opt$bing),
    bing_records_commit = UR_BING_RECORDS,
    bing_fixtures_commit = commits$bing_repo,
    yandex_fixtures_commit = commits$yandex_corpus,
    stats::setNames(
      paste(UR_RECORDS, vapply(blobs, ur_sha, character(1L))),
      paste0("input_", names(UR_RECORDS))
    ),
    input_since_tier_a = paste0("dev/union-replay/", UR_SINCE_TIER_A, " ",
                                since_a_sha),
    corpus_file_sha256 = ur_sha(corpus_bytes),
    tier_a_results_sha256 = tier_a$header[["results_sha256"]],
    tier_a_file_sha256 = ur_sha(tier_bytes$a),
    tier_b_results_sha256 = tier_b$header[["results_sha256"]],
    tier_b_file_sha256 = ur_sha(tier_bytes$b),
    figures,
    tier_a_cells = sum(new$tier == "A"),
    tier_a_rate = "none: Tier A mixes group selection with matching",
    joined_cells = length(at),
    changed_legs = ur_count(paste(changes$class, "tier", changes$tier)),
    changed_cells = ur_count(paste(
      "tier", decided$tier[!duplicated(decided$old_id)]
    )),
    mechanisms = length(unique(decided$cause)),
    unresolved = sum(changes$class == "unresolved"),
    since_changed_legs = ur_count(paste(recent$leg, "tier", recent$tier)),
    since_directions = ur_count(paste(
      "tier", recent$tier, recent$token, recent$old_decision, "to",
      recent$new_decision
    )),
    since_unresolved = sum(recent$class == "unresolved"),
    publisher_files = "not measured",
    backend_target_bytes = "not exposed",
    private_variant_families = "not available to this run",
    stats::setNames(file_sha, paste0("output_", names(file_sha)))
  ), file.path(opt$out, "manifest.dcf"))
  cat(readLines(file.path(opt$out, "manifest.dcf")), sep = "\n")
}

if (sys.nframe() == 0L) {
  ur_file <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE),
                                      value = TRUE))
  ur_main(commandArgs(TRUE), dirname(normalizePath(ur_file)))
}
