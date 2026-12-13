# The copy of robotstxt-cpp-bing's corpus builder and runner that this replay
# ran (ROBO-tteivedo). Both tools hold the robotstxtr commit they run as a
# constant, and at tag 0.3.0 that constant still names 77483be. This script
# writes the four files of the tag to a directory, with the five lines that
# name the commit changed and nothing else:
#
#   Rscript dev/union-replay/runner.R --bing <repo> --out <dir>
#
# It reads git objects only, so the checkout of <repo> does not matter. It
# stops when a line is not the one recorded here.

RN_TAG <- "9d871d90345cabcb42077736c528e076b53b6ea1"
RN_COMMIT <- "7b9e4796e949946917a42270483234bc7c7ef743"
RN_FILES <- c(
  "comparisons/three-way/build_union_corpus.py",
  "comparisons/three-way/run_three_way.py",
  "comparisons/three-way/engine_eval_v2.R",
  "tools/records_format.py"
)
# The changed text, by file and line. The rest of each line stays.
RN_LINES <- data.frame(
  file = RN_FILES[c(1L, 1L, 1L, 2L, 2L)],
  line = c(53L, 54L, 474L, 32L, 251L),
  from = c(
    "77483be0f3ad7f8006046e9287d4973210e3e2b9", "robotstxtr-77483be",
    "union-three-way-corpus-77483be",
    "af264d636ab531dbc1831e5f2f6c52051b52d453", "union-three-way-77483be-tier"
  ),
  to = c(
    "8d9dcce1ec44229ff834ffef7d0ec9fc44798d05", "robotstxtr-8d9dcce",
    "union-three-way-corpus-8d9dcce",
    "7feea3b9254f7684358a7487ef3f56289f185b8c", "union-three-way-8d9dcce-tier"
  )
)

rn_blob <- function(repo, path) {
  out <- tempfile()
  on.exit(unlink(out))
  status <- system2("git", c("-C", shQuote(repo), "show",
                             paste0(RN_COMMIT, ":", path)), stdout = out)
  if (!identical(status, 0L)) {
    stop("no ", path, " at ", RN_COMMIT, " in ", repo, call. = FALSE)
  }
  readBin(out, "raw", n = file.size(out))
}

# `bytes` with the lines of `changes` changed. Each `from` must be on its line
# once.
rn_change <- function(bytes, changes) {
  text <- strsplit(rawToChar(bytes), "\n", fixed = TRUE, useBytes = TRUE)[[1L]]
  for (i in seq_len(nrow(changes))) {
    at <- changes$line[[i]]
    hit <- gregexpr(changes$from[[i]], text[at], fixed = TRUE,
                    useBytes = TRUE)[[1L]]
    if (at > length(text) || length(hit) != 1L || hit[[1L]] < 1L) {
      stop("line ", at, " does not hold ", changes$from[[i]], " once",
           call. = FALSE)
    }
    text[[at]] <- sub(changes$from[[i]], changes$to[[i]], text[[at]],
                      fixed = TRUE, useBytes = TRUE)
  }
  charToRaw(paste0(text, "\n", collapse = ""))
}

# The bytes of each file, as tagged and as run.
rn_files <- function(repo) {
  lapply(stats::setNames(nm = RN_FILES), function(path) {
    tagged <- rn_blob(repo, path)
    changes <- RN_LINES[RN_LINES$file == path, ]
    list(tagged = tagged,
         run = if (nrow(changes)) rn_change(tagged, changes) else tagged)
  })
}

# What the manifest says about the runner: the tag, both digests of each file
# and the changed lines.
rn_fields <- function(repo) {
  sha <- function(x) unname(tools::sha256sum(bytes = x))
  files <- rn_files(repo)
  digests <- vapply(files, function(f) {
    if (identical(f$tagged, f$run)) {
      paste(sha(f$tagged), "unchanged")
    } else {
      paste(sha(f$tagged), "run as", sha(f$run))
    }
  }, character(1L))
  lines <- sprintf("%s -> %s", RN_LINES$from, RN_LINES$to)
  c(
    runner_tag = paste("robotstxt-cpp-bing 0.3.0, tag object", RN_TAG),
    runner_commit = RN_COMMIT,
    stats::setNames(digests, paste0("runner_", basename(RN_FILES))),
    stats::setNames(lines, sprintf("runner_change_%s_%d",
                                   basename(RN_LINES$file), RN_LINES$line))
  )
}

rn_main <- function(args) {
  at <- match(c("--bing", "--out"), args)
  if (length(args) != 4L || anyNA(at)) {
    stop("expected: --bing <repo> --out <dir>", call. = FALSE)
  }
  files <- rn_files(args[[at[[1L]] + 1L]])
  for (path in names(files)) {
    to <- file.path(args[[at[[2L]] + 1L]], path)
    dir.create(dirname(to), recursive = TRUE, showWarnings = FALSE)
    writeBin(files[[path]]$run, to)
  }
}

if (sys.nframe() == 0L) {
  rn_main(commandArgs(TRUE))
}
