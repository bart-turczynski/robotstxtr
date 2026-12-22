# Project the public export onto decision assertions, retaining every ask.
# The binding rules explain a prediction. They never supply its verdict.
ai_decisions <- function(asks) {
  key <- c(read = "allow", refused = "disallow",
           refused_unconfirmed = NA_character_, inconclusive = NA_character_)
  if (!all(asks$verdict %in% names(key)) || anyDuplicated(asks$id)) {
    stop("Unknown AI verdict or duplicate ask")
  }
  keep <- !is.na(key[asks$verdict])
  if (!any(keep)) stop("Empty AI decision scope")
  out <- asks[keep, c("id", "agent", "surface", "user_agent")]
  out$decision <- unname(key[asks$verdict[keep]])
  out
}

check_ai_decisions <- function(asks, claims) {
  expected <- ai_decisions(asks)
  if (anyDuplicated(claims$id) || !setequal(expected$id, claims$id)) {
    stop("Decision IDs differ from confirmed asks")
  }
  claims <- claims[match(expected$id, claims$id), ]
  for (field in names(expected)) {
    if (!identical(expected[[field]], claims[[field]])) {
      stop("AI decision mismatch in ", field)
    }
  }
}

ai_family <- function(dir, readers) {
  pin <- spec_read_json(file.path(dir, "provenance.json"))
  for (name in c("lab-cases.jsonl", "bindings.tsv")) {
    path <- file.path(dir, name)
    if (!reader_pin(path, pin$exports[[name]]$import_sha256, name)) {
      stop("AI export checksum mismatch for ", name)
    }
  }
  fields <- c("id", "agent", "surface", "user_agent", "asked", "tier",
              "verdict")
  asks <- jsonlite::stream_in(file(file.path(dir, "lab-cases.jsonl")),
                              verbose = FALSE)[fields]
  cells <- utils::read.delim(file.path(dir, "bindings.tsv"), quote = "",
                             stringsAsFactors = FALSE, fileEncoding = "UTF-8")
  stopifnot(nrow(asks) == pin$exports[["lab-cases.jsonl"]]$rows,
            nrow(cells) == pin$exports[["bindings.tsv"]]$rows)

  # An app using the same product token is still a separate surface.
  profiles <- list(
    chatgpt = list(version = "1", surface = "openai-api",
                   target = "OpenAI Responses API web_search tool"),
    claude = list(version = "1", surface = "claude-api",
                  target = "Claude API web_fetch tool (web_fetch_20260309)"),
    gemini = list(version = "1", surface = "gemini-api",
                  target = "Gemini API url_context tool")
  )
  primary <- vapply(profiles, `[[`, "", "surface")
  surfaces <- c(primary, chatgpt = "chatgpt-chat", claude = "claude-ai")
  owners <- names(surfaces)[match(asks$surface, surfaces)]
  meta <- readers$readers
  ids <- meta$reader[!is.na(meta$surface)]
  targets <- meta$surface[match(names(profiles), meta$reader)]
  if (!identical(targets, vapply(profiles, `[[`, "", "target",
                                  USE.NAMES = FALSE))) {
    stop("API target mismatch for pinned profile version")
  }
  tokens <- meta$measured_token[match(asks$agent, meta$reader)]
  if (!setequal(ids, names(primary)) || anyNA(owners) ||
      !all(asks$agent == owners) ||
      !all(asks$user_agent == tokens) || !all(asks$tier == "O")) {
    stop("AI reader, surface, token or evidence tier mismatch")
  }
  decisions <- ai_decisions(asks)
  if (!all(primary %in% decisions$surface)) stop("Empty primary API scope")
  rules <- cells[cells$behavior == "group_binding" & cells$case == "rule" &
                   cells$surface %in% primary, ]
  if (nrow(rules) != length(primary) ||
      !setequal(rules$agent, names(primary)) ||
      !all(rules$surface == primary[rules$agent])) {
    stop("Missing or misattributed primary API rule")
  }
  list(revision = pin$commit, asks = asks, decisions = decisions, rules = rules,
       cells = cells, profiles = profiles)
}

ai_example <- function(ai, behaviors) {
  cells <- ai$cells
  binding <- cells[cells$surface == "gemini-api" &
                     cells$behavior == "group_binding" &
                     cells$case == "`Google-Extended` group", ]
  rule <- ai$rules[ai$rules$agent == "gemini", ]
  transform <- behaviors[behaviors$reader == "gemini" &
                           behaviors$behavior == "raw_space", ]
  ask <- ai$asks[ai$asks$id == "hbazqviz-api-gext-1", ]
  stopifnot(nrow(ask) == 1L, ask$surface == "gemini-api",
            nrow(binding) == 1L, binding$tier == "O", binding$value == "binds",
            rule$tier == "I", nrow(transform) == 1L, !transform$modeled,
            transform$evidence_tier == "unmeasured")
  decision <- ai$decisions$decision[ai$decisions$id == ask$id]
  stopifnot(length(decision) == 1L)
  c("## Gemini API group binding", "",
    sprintf("* Observed on %s with %s (%s). The %s %s.",
            ask$asked, ask$user_agent, ask$id, binding$case, binding$value),
    sprintf("* Measured outcome **%s**. Decision assertion **%s**.",
            ask$verdict, decision),
    sprintf("* Inferred selection rule from bindings.tsv. Use %s.", rule$value),
    sprintf("* URL transform gap (%s, %s). In v1, %s.",
            transform$behavior, transform$evidence_tier, transform$note))
}
