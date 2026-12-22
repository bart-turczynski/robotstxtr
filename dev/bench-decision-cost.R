#!/usr/bin/env Rscript
# Run from the checkout root. See bench-decision-cost.md for the protocol.
args <- commandArgs(trailingOnly = TRUE)
primary <- length(args) == 3L && args[3L] == "primary"
if (!(length(args) == 2L || primary) ||
    !args[1L] %in% c("smoke", "full", "mismatch") ||
    (primary && args[1L] == "mismatch")) {
  stop("Usage: bench-decision-cost.R smoke|full|mismatch library [primary]")
}
mode <- args[1L]
lib <- normalizePath(args[2L], mustWork = TRUE)
ns <- loadNamespace("robotstxtr", lib.loc = lib)
installed <- normalizePath(getNamespaceInfo(ns, "path"))
stopifnot(identical(installed, file.path(lib, "robotstxtr")))
full <- mode == "full"
samples <- if (full) 5L else 2L
profiles <- if (full) 3L else 1L
sizes <- if (full) c(1L, 1000L, 10000L) else c(1L, 32L)
threshold <- 16384L

id <- "stacked-agents-crawl-delay-bingbot"
lines <- readLines("tests/spec/compliance.jsonl", encoding = "UTF-8")
record <- grep(paste0('"', id, '"'), lines, fixed = TRUE, value = TRUE)
stopifnot(length(record) == 1L)
fixture <- jsonlite::fromJSON(record)
body <- charToRaw(paste0(
  "User-agent: bingbot\nCrawl-delay: 10\n",
  "User-agent: *\nDisallow: /private\n"
))
stopifnot(
  identical(fixture$id, id),
  identical(fixture$body_hex, paste(as.character(body), collapse = "")),
  identical(fixture$user_agent, "bingbot"),
  identical(fixture$target, "https://example.com/private")
)
token <- fixture$user_agent
target <- fixture$target
readers <- c("bing", "google")

# The fixture's only rule is a prefix on line 4. Numeric suffixes preserve
# that match, /public has no rule and trailing comments change no decisions.
targets <- function(n) {
  paste0("https://example.com/", rep_len(c("private", "public"), n), seq_len(n))
}

check_stack <- function(x, urls, reader) {
  engines <- if (reader == "mixed") {
    rep_len(readers, length(urls))
  } else {
    rep(reader, length(urls))
  }
  for (engine in unique(engines)) {
    at <- which(engines == engine)
    expected <- fixture$expect[[engine]]
    private <- startsWith(urls[at], target)
    decision <- ifelse(private, expected$decision, "allow")
    basis <- ifelse(private, expected$basis, "default_allow")
    line <- ifelse(decision == "disallow", 4L, NA_integer_)
    if (!identical(x$url_decision[at], decision) ||
        !identical(x$reason[at], basis) ||
        !identical(x$matched_line[at], line)) {
      stop("Decision mismatch for ", engine, " on ", length(urls), " rows")
    }
  }
}

# Inclusive Rprof stacks. Attribute a second dispatch to the alternate
# comparison. Show its nested work separately, never add it to the total.
classify <- function(stacks) {
  has <- function(name) grepl(paste0('"', name, '"'), stacks, fixed = TRUE)
  alt <- has("url_disagreement_v1")
  primary <- has("preprocess_matcher_url_v1") & !alt
  dispatch <- has("dispatch_matcher_v1")
  matcher <- dispatch & !alt & !primary
  serialize <- has("rurl::serialize_url") | has("serialize_url")
  c(
    ticks = length(stacks), primary_url = sum(primary), matcher = sum(matcher),
    alternate = sum(alt), other = sum(!(primary | matcher | alt)),
    within_alt_serialize = sum(alt & serialize),
    within_alt_matcher = sum(alt & dispatch)
  )
}

profile_text <- function(run) {
  missing <- classify(character())
  missing[] <- NA_integer_
  if (!isTRUE(capabilities("Rprof"))) return(missing)
  path <- tempfile()
  on.exit(unlink(path))
  utils::Rprof(path, interval = 0.002)
  tryCatch(for (i in seq_len(profiles)) run(), finally = utils::Rprof(NULL))
  stacks <- readLines(path)
  classify(stacks[startsWith(stacks, '"')])
}

# Large R allocations only. A complete allocation trace at 10k rows is
# prohibitively large. Measure in a separate call from elapsed and profiling.
memory <- function(run) {
  trace <- isTRUE(capabilities("profmem"))
  if (trace) {
    path <- tempfile()
    on.exit(unlink(path))
  }
  gc(reset = TRUE)
  if (trace) utils::Rprofmem(path, threshold = threshold)
  tryCatch(run(), finally = if (trace) utils::Rprofmem(NULL))
  peak <- gc()[, "max used"]
  sizes <- if (trace) {
    records <- readLines(path)
    as.numeric(sub(":.*", "", grep("^[0-9]+", records, value = TRUE)))
  }
  c(
    large_allocs = if (trace) length(sizes) else NA,
    large_bytes = if (trace) sum(sizes) else NA,
    peak_ncells = peak[["Ncells"]], peak_vcells = peak[["Vcells"]]
  )
}

measure <- function(case, reader, path, urls, bodies, run, check,
                    reference = NULL) {
  warmup <- function() {
    result <- run()
    check(result)
    if (!is.null(reference)) {
      control <- reference()
      omit <- c("preprocessing_disagreement", "disagreement_clients")
      stopifnot(all(omit %in% names(control)),
                identical(result, control[setdiff(names(control), omit)]))
    }
    attr(result, "n_parse_calls", exact = TRUE)
  }
  parses <- warmup()
  # Amortize the elapsed clock's millisecond resolution for tiny calls.
  calls <- if (path == "adapter" && length(urls) <= 32L) 20L else 1L
  elapsed <- vapply(seq_len(samples), function(i) {
    start <- proc.time()[["elapsed"]]
    for (j in seq_len(calls)) result <- run()
    duration <- proc.time()[["elapsed"]] - start
    check(result)
    duration / calls
  }, numeric(1L))
  mem <- memory(run)
  cpu <- if (path %in% c("text", "primary")) {
    profile_text(run)
  } else {
    classify(character()) * NA
  }
  n <- if (path == "validation") length(bodies) else length(urls)
  middle <- stats::median(elapsed)
  row <- data.frame(
    case, reader, path, rows = n, targets = length(unique(urls)),
    bodies = length(bodies), body_bytes = sum(lengths(bodies)),
    parses = if (is.null(parses)) NA else parses, calls,
    min_s = min(elapsed), median_s = middle, max_s = max(elapsed),
    rows_s = if (middle > 0) n / middle else NA_real_,
    t(mem), t(cpu)
  )
  utils::write.table(row, sep = "\t", quote = FALSE, row.names = FALSE,
                     col.names = FALSE)
}

# Use the same arguments and checks in both runs. The full reference
# leaves scope after warmup, before measuring the primary heap peak.
measure_text <- function(case, engine, urls, bytes, check, ...) {
  text <- function() ns$robots_evaluate_text_v1(bytes, urls, token, ...)$results
  if (primary) {
    project <- function() {
      ns$evaluate_supplied_v1(bytes, urls, token, ..., decision_only = TRUE)
    }
    measure(case, engine, "primary", urls, list(bytes), project, check, text)
  } else {
    measure(case, engine, "text", urls, list(bytes), text, check)
  }
}

# Adapter inputs are prepared outside timing. Only plain ASCII, unchanged
# matcher URLs and the unrestricted bingbot token enter this comparison.
stack <- function(case, urls, reader, multi = FALSE) {
  bodies <- if (multi) {
    lapply(seq_along(urls), function(i) c(body, charToRaw(paste0("# ", i))))
  } else {
    list(body)
  }
  check <- function(x) {
    stopifnot(nrow(x) == length(urls))
    check_stack(x, urls, reader)
  }
  if (!multi) {
    check_text <- function(x) {
      stopifnot(identical(x$matcher_url, urls))
      check(x)
    }
    if (reader == "mixed") {
      engines <- rep_len(readers, length(urls))
      measure_text(case, reader, urls, body, check_text, engines, engines)
    } else {
      measure_text(case, reader, urls, body, check_text, reader = reader)
    }
    if (primary || reader == "mixed") return(invisible(NULL))
  }
  adapter <- switch(reader, bing = ns$match_bing_v1,
                    google = ns$match_google_batch_v1)
  inputs <- rep_len(bodies, length(urls))
  tokens <- rep(token, length(urls))
  measure(case, reader, "adapter", urls, bodies, function() {
    x <- adapter(inputs, urls, tokens)
    if (mode == "mismatch") {
      x$url_decision[1L] <- if (x$url_decision[1L] == "allow") {
        "disallow"
      } else {
        "allow"
      }
    }
    x
  }, check)
}

cat("#", R.version.string, R.version$platform, "\n")
build <- utils::packageDescription("robotstxtr", lib.loc = lib)$Built
cat("#", installed, build, "\n")
for (pkg in c("robotstxtr", "rurl", "jsonlite")) {
  cat("#", pkg, as.character(getNamespaceVersion(loadNamespace(pkg))), "\n")
}
cat("#", id, token, target, "rfc3986", mode, "warmup 1 samples", samples,
    "memory 1 threshold", threshold, "text profiles", profiles, "at 2 ms\n")
cat(paste(c(
  "case", "reader", "path", "rows", "targets", "bodies", "body_bytes",
  "parses", "calls", "min_s", "median_s", "max_s", "rows_s", "large_allocs",
  "large_bytes", "peak_ncells", "peak_vcells", names(classify(character()))
), collapse = "\t"), "\n", sep = "")

for (reader in readers) {
  stack("fixture", target, reader)
  for (n in sizes) stack("distinct", targets(n), reader)
  stack("repeated", rep_len(targets(2L), max(sizes)), reader)
  if (!primary) {
    stack("one-per-body", targets(if (full) 1000L else 8L), reader, TRUE)
  }
}
# Cross both paths with both readers.
stack("mixed", rep(targets(max(sizes) %/% 2L), each = 2L), "mixed")

# Require complete vectors. A comparison with a missing column can otherwise
# yield logical(0), which passes stopifnot().
check_fields <- function(frame, ...) {
  expected <- list(...)
  stopifnot(is.data.frame(frame), nrow(frame) == length(expected[[1L]]))
  for (field in names(expected)) {
    stopifnot(identical(frame[[field]], expected[[field]]))
  }
}

# These paths don't have an equivalent standalone adapter workload.
special <- function(case, bytes, urls, check) {
  measure_text(case, "google", urls, bytes, check, reader = "google")
}
special("invalid", body, c("", NA_character_), function(x) {
  check_fields(x, url_decision = rep(NA_character_, 2L),
               reason = rep("input_invalid", 2L))
})
broken <- charToRaw("User-agent: *\ngarbage\nDisallow: /private\n")
special("malformed", broken, target, function(x) {
  check_fields(x, url_decision = "disallow", matched_line = 3L)
})
# The only rule starts beyond Google's 512,000-byte window.
limit <- charToRaw(paste0("User-agent: *\n#", strrep("x", 512000L),
                          "\nDisallow: /private\n"))
special("limit", limit, target, function(x) {
  check_fields(x, url_decision = "allow", matcher_body_truncated = TRUE)
})
rules <- paste0("Disallow: /private*", strrep("x", 256L), seq_len(100L),
                "$\n", collapse = "")
wild <- charToRaw(paste0("User-agent: *\n", rules))
special("wildcards", wild, paste0(target, "1", strrep("x", 256L), "100"),
        function(x) check_fields(x, url_decision = "disallow"))
if (!primary) {
  measure("full", "all", "validation", character(), list(body),
          function() ns$robots_validate_full(body),
          function(x) {
            stopifnot(inherits(x, "robots_validations"))
            check_fields(x[["documents"]], byte_size = length(body),
                         line_count = 4L)
          })
}
cat("# complete\n")
