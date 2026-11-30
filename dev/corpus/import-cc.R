#!/usr/bin/env Rscript
#
# Imports Common Crawl robots.txt captures into a private corpus snapshot
# (ROBO-jcyhdqbw). Usage: dev/corpus/README.md, "Importing Common Crawl
# captures".
#
#   Rscript dev/corpus/import-cc.R <captures dir>... --out <dir>
#     [--out-truncated <dir>]
#
# Writes <out>/<sha256>/robots.rds in the layout the harness reads
# (harness.R, read_corpus_record()): one directory per distinct body, holding
# its raw bytes. Beside those directories, in <out>, two private manifests:
# occurrences.csv (one row per observed capture, in chronological order within
# each scope) and bodies.csv (one row per distinct body). A body with a
# truncated capture goes to --out-truncated when that is given, and to --out
# only when an untruncated capture has the same bytes.
#
# Nothing is written when a refusal applies (exit 2). Bytes are read and hashed
# as they are: no decoding, trimming, BOM or line-ending handling, no
# normalization. Bodies are deduplicated by SHA-256 and by nothing else.
#
# Input layout, per captures directory (the pull's history/captures/):
# - captures.csv, one row per fetched record, with the columns of
#   CC_CAPTURE_COLUMNS and an optional content_type column;
# - reused.csv, captures whose bytes are stored elsewhere, with the columns of
#   CC_REUSED_COLUMNS (its digest names the stored body);
# - the body files that body_file names, relative to the directory, under
#   robots/, robots-extra/ (a second body in the same second) or
#   robots-truncated/.
# A row with no body file, a non-2xx status or a missing file stays in
# occurrences.csv, marked unavailable with its reason.

CC_CAPTURE_COLUMNS <- c("url", "crawl", "capture_time", "http_status",
                        "body_sha256", "body_file")
CC_REUSED_COLUMNS <- c("url", "crawl", "capture_time", "http_status",
                       "body_sha256")
CC_BODY_DIRS <- c("robots", "robots-extra", "robots-truncated")

# Lower-case hex digests. tolower() follows the locale, so map A-F by hand.
cc_lower <- function(x) {
  chartr("ABCDEF", "abcdef", x)
}

# The canonical UTC form of each capture time, "YYYY-MM-DDTHH:MM:SSZ", which
# sorts in time order as a plain string. Accepts YYYYMMDDhhmmss (the body file
# names) and ISO 8601 with a T or a space. NA for anything else, and for an
# impossible date.
cc_capture_time <- function(x) {
  compact <- grepl("^[0-9]{14}$", x)
  iso <- grepl(
    "^[0-9]{4}-[0-9]{2}-[0-9]{2}[T ][0-9]{2}:[0-9]{2}:[0-9]{2}Z?$", x
  )
  canon <- rep(NA_character_, length(x))
  canon[compact] <- sub(
    "^([0-9]{4})([0-9]{2})([0-9]{2})([0-9]{2})([0-9]{2})([0-9]{2})$",
    "\\1-\\2-\\3T\\4:\\5:\\6Z", x[compact]
  )
  canon[iso] <- paste0(sub("Z$", "", sub("[T ]", "T", x[iso])), "Z")
  valid <- !is.na(canon)
  valid[valid] <- !is.na(
    strptime(canon[valid], "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  )
  canon[!valid] <- NA_character_
  canon
}

# The scope of each capture URL, as written: scheme and authority, with the
# explicit port (if any) split out. Nothing is case-folded and no default port
# is dropped, so http, https and port-qualified hosts never merge.
cc_url_scope <- function(url, where) {
  ok <- grepl("^[A-Za-z][A-Za-z0-9+.-]*://[^/?#]+", url)
  if (!all(ok)) {
    harness_refuse(paste0(
      where, ": url is not an absolute URL at row ", which(!ok)[[1L]]
    ))
  }
  scheme <- sub("^([A-Za-z][A-Za-z0-9+.-]*)://.*$", "\\1", url)
  authority <- sub("^[A-Za-z][A-Za-z0-9+.-]*://([^/?#]*).*$", "\\1", url)
  has_port <- grepl(":[0-9]+$", authority)
  port <- rep(NA_character_, length(url))
  port[has_port] <- sub("^.*:([0-9]+)$", "\\1", authority[has_port])
  host <- authority
  host[has_port] <- sub(":[0-9]+$", "", authority[has_port])
  list(scheme = scheme, host = host, port = port,
       scope = paste0(scheme, "://", authority))
}

# The top directory of each body file. Refuses a path that is absolute, has an
# empty segment or a backslash, has a ".." segment, or lies outside the body
# directories. NA (no body file) stays NA.
cc_body_top <- function(body_file, where) {
  has <- !is.na(body_file)
  escapes <- has &
    grepl("^/|\\\\|//|/$|(^|/)[.][.](/|$)", body_file)
  if (any(escapes)) {
    harness_refuse(paste0(
      where, ": body_file escapes its directory at row ", which(escapes)[[1L]]
    ))
  }
  top <- sub("/.*$", "", body_file)
  unknown <- has & (!(top %in% CC_BODY_DIRS) |
                      !grepl("/", body_file, fixed = TRUE))
  if (any(unknown)) {
    harness_refuse(paste0(
      where, ": body_file is outside robots/, robots-extra/ and ",
      "robots-truncated/ at row ", which(unknown)[[1L]]
    ))
  }
  ifelse(has, top, NA_character_)
}

cc_read_csv <- function(path, required) {
  if (file.size(path) == 0) {
    harness_refuse(paste0(path, " is empty"))
  }
  tbl <- utils::read.csv(path, colClasses = "character", na.strings = "",
                         stringsAsFactors = FALSE, check.names = FALSE)
  missing <- setdiff(required, names(tbl))
  if (length(missing)) {
    harness_refuse(paste0(path, " has no column ", toString(missing)))
  }
  tbl
}

# One source file's rows as occurrences, before any body is read. `dir` is the
# captures directory the file belongs to; `dir_no` its place on the command
# line (a last tie-break only).
cc_frame <- function(tbl, source, dir, dir_no, where) {
  n <- nrow(tbl)
  scope <- cc_url_scope(tbl[["url"]], where)
  time <- cc_capture_time(tbl[["capture_time"]])
  if (anyNA(time)) {
    harness_refuse(paste0(
      where, ": capture_time is not a timestamp at row ",
      which(is.na(time))[[1L]]
    ))
  }
  if (anyNA(tbl[["crawl"]])) {
    harness_refuse(paste0(where, ": crawl is empty at some row"))
  }
  digest <- cc_lower(tbl[["body_sha256"]])
  bad_digest <- !is.na(digest) & !grepl("^[0-9a-f]{64}$", digest)
  if (any(bad_digest)) {
    harness_refuse(paste0(
      where, ": body_sha256 is not a SHA-256 digest at row ",
      which(bad_digest)[[1L]]
    ))
  }
  if (source == "reused") {
    body_file <- rep(NA_character_, n)
    kind <- rep("reused", n)
  } else {
    body_file <- tbl[["body_file"]]
    top <- cc_body_top(body_file, where)
    kind <- ifelse(is.na(top), "none", top)
  }
  content_type <- if ("content_type" %in% names(tbl)) {
    tbl[["content_type"]]
  } else {
    rep(NA_character_, n)
  }
  data.frame(
    crawl = tbl[["crawl"]],
    capture_time = time,
    scope = scope$scope,
    scheme = scope$scheme,
    host = scope$host,
    port = scope$port,
    http_status = suppressWarnings(as.integer(tbl[["http_status"]])),
    kind = kind,
    body_file = body_file,
    path = ifelse(is.na(body_file), NA_character_, file.path(dir, body_file)),
    csv_sha = digest,
    content_type = content_type,
    source = source,
    dir_no = dir_no,
    src_row = seq_len(n),
    stringsAsFactors = FALSE
  )
}

# Every captures directory's rows, the reused rows included, as one frame.
cc_index <- function(dirs) {
  frames <- list()
  for (dir_no in seq_along(dirs)) {
    dir <- dirs[[dir_no]]
    captures <- file.path(dir, "captures.csv")
    frames[[length(frames) + 1L]] <- cc_frame(
      cc_read_csv(captures, CC_CAPTURE_COLUMNS), "captures", dir, dir_no,
      captures
    )
    reused <- file.path(dir, "reused.csv")
    if (file.exists(reused)) {
      frames[[length(frames) + 1L]] <- cc_frame(
        cc_read_csv(reused, CC_REUSED_COLUMNS), "reused", dir, dir_no, reused
      )
    }
  }
  do.call(rbind, frames)
}

# Chronology: each scope's timeline is contiguous, in capture-time order. Ties
# go by crawl, then body file, then source (captures before reused), then
# directory and row. Radix ordering is locale-independent.
cc_sort <- function(occ) {
  body_key <- ifelse(is.na(occ$body_file), "", occ$body_file)
  ord <- order(occ$scope, occ$capture_time, occ$crawl, body_key,
               occ$source, occ$dir_no, occ$src_row, method = "radix")
  occ[ord, , drop = FALSE]
}

cc_has <- function(env, key) {
  exists(key, envir = env, inherits = FALSE)
}

# The state of one import: the two snapshot directories (out_trunc is NA when
# not given), the classes each digest has been seen in, the classes it has been
# written to, and its byte count.
cc_state <- function(out, out_trunc) {
  new_env <- function() new.env(hash = TRUE, parent = emptyenv())
  list(
    out = out,
    out_trunc = out_trunc,
    seen = list(default = new_env(), truncated = new_env()),
    written = list(default = new_env(), truncated = new_env()),
    bytes = new_env()
  )
}

# Store one body in its class's snapshot, once. A body seen first as truncated
# goes to the truncated snapshot; the same bytes later seen untruncated also go
# to the default one.
cc_put <- function(st, sha, bytes, status, content_type, truncated) {
  cls <- if (truncated) "truncated" else "default"
  if (!cc_has(st$bytes, sha)) {
    assign(sha, length(bytes), envir = st$bytes)
  }
  if (cc_has(st$seen[[cls]], sha)) {
    return(invisible(FALSE))
  }
  assign(sha, TRUE, envir = st$seen[[cls]])
  target <- if (truncated) st$out_trunc else st$out
  if (is.na(target)) {
    return(invisible(FALSE))
  }
  dir_path <- file.path(target, sha)
  if (!dir.create(dir_path)) {
    stop("cannot create ", dir_path)
  }
  saveRDS(
    list(
      fetch_outcome = "ok",
      http_status = as.integer(status),
      content_type = content_type,
      content_flag = NA_character_,
      body_truncated = truncated,
      body = bytes
    ),
    file.path(dir_path, "robots.rds")
  )
  assign(sha, TRUE, envir = st$written[[cls]])
  invisible(TRUE)
}

# Why a capture's body file cannot be stored, or NA when it can.
cc_file_problem <- function(status, path) {
  if (is.na(status)) {
    return("no http status")
  }
  if (status < 200L || status > 299L) {
    return("non-2xx status")
  }
  if (!file.exists(path) || dir.exists(path)) {
    return("body file missing")
  }
  NA_character_
}

# Read and hash each body file once, in chronological order, and store it. A
# reused row then resolves to a digest already seen; one whose digest was never
# seen is unavailable. Returns the frame with sha256, unavailable and the
# reasons added.
cc_store <- function(occ, st) {
  n <- nrow(occ)
  sha <- rep(NA_character_, n)
  reason <- rep(NA_character_, n)
  digest_match <- rep(NA, n)
  truncated <- occ$kind == "robots-truncated"
  reason[occ$kind == "none"] <- "no body file"
  for (i in which(occ$kind %in% CC_BODY_DIRS)) {
    problem <- cc_file_problem(occ$http_status[[i]], occ$path[[i]])
    if (!is.na(problem)) {
      reason[[i]] <- problem
      next
    }
    bytes <- tryCatch(
      readBin(occ$path[[i]], "raw", n = file.size(occ$path[[i]])),
      error = function(e) NULL
    )
    if (is.null(bytes)) {
      reason[[i]] <- "body file unreadable"
      next
    }
    digest <- tools::sha256sum(bytes = bytes)
    sha[[i]] <- digest
    if (!is.na(occ$csv_sha[[i]])) {
      digest_match[[i]] <- identical(occ$csv_sha[[i]], digest)
    }
    cc_put(st, digest, bytes, occ$http_status[[i]], occ$content_type[[i]],
           truncated[[i]])
  }
  for (i in which(occ$kind == "reused")) {
    digest <- occ$csv_sha[[i]]
    if (is.na(digest)) {
      reason[[i]] <- "no body digest"
    } else if (cc_has(st$seen$default, digest) ||
                 cc_has(st$seen$truncated, digest)) {
      sha[[i]] <- digest
      truncated[[i]] <- !cc_has(st$seen$default, digest)
    } else {
      reason[[i]] <- "reused digest not stored"
    }
  }
  occ$sha256 <- sha
  occ$unavailable <- is.na(sha)
  occ$unavailable_reason <- reason
  occ$truncated <- truncated
  occ$digest_match <- digest_match
  occ
}

# For each occurrence, the digests of the other occurrences of the same scope
# captured in the same second (a robots-extra body's primary, and the reverse),
# joined by ";", or NA.
cc_same_second <- function(occ) {
  out <- rep(NA_character_, nrow(occ))
  key <- paste(occ$scope, occ$capture_time, sep = "\t")
  for (idx in split(seq_len(nrow(occ)), key)) {
    if (length(idx) < 2L) {
      next
    }
    for (i in idx) {
      others <- occ$sha256[setdiff(idx, i)]
      others <- others[!is.na(others)]
      if (length(others)) {
        out[[i]] <- paste(others, collapse = ";")
      }
    }
  }
  out
}

# One row per distinct body: its size, how often and in which crawls and
# scopes it was seen, whether any sighting was truncated, and which snapshot
# directories it was written to.
cc_bodies <- function(occ, st) {
  have <- which(!is.na(occ$sha256))
  groups <- split(have, occ$sha256[have])
  digests <- names(groups)
  bodies <- data.frame(
    sha256 = digests,
    bytes = vapply(digests, function(s) {
      as.integer(get(s, envir = st$bytes, inherits = FALSE))
    }, integer(1)),
    times_seen = vapply(groups, length, integer(1)),
    crawls = vapply(groups, function(g) {
      paste(sort(unique(occ$crawl[g]), method = "radix"), collapse = ";")
    }, character(1)),
    scopes_seen = vapply(groups, function(g) {
      length(unique(occ$scope[g]))
    }, integer(1)),
    truncated = vapply(groups, function(g) any(occ$truncated[g]), logical(1)),
    in_default = vapply(digests, function(s) {
      cc_has(st$written$default, s)
    }, logical(1)),
    in_truncated = vapply(digests, function(s) {
      cc_has(st$written$truncated, s)
    }, logical(1)),
    stringsAsFactors = FALSE
  )
  bodies[order(bodies$sha256, method = "radix"), , drop = FALSE]
}

cc_occurrence_table <- function(occ) {
  data.frame(
    seq = seq_len(nrow(occ)),
    scope = occ$scope,
    scheme = occ$scheme,
    host = occ$host,
    port = occ$port,
    capture_time = occ$capture_time,
    crawl = occ$crawl,
    http_status = occ$http_status,
    kind = occ$kind,
    body_file = occ$body_file,
    sha256 = occ$sha256,
    unavailable = occ$unavailable,
    unavailable_reason = occ$unavailable_reason,
    truncated = occ$truncated,
    digest_match = occ$digest_match,
    content_type = occ$content_type,
    same_second_sha256 = occ$same_second,
    stringsAsFactors = FALSE
  )
}

cc_parse_args <- function(args) {
  dirs <- character()
  out <- NA_character_
  out_trunc <- NA_character_
  i <- 1L
  while (i <= length(args)) {
    arg <- args[[i]]
    if (arg %in% c("--out", "--out-truncated")) {
      if (i == length(args)) {
        harness_refuse(paste(arg, "needs a value"))
      }
      value <- path.expand(args[[i + 1L]])
      if (!nzchar(value)) {
        harness_refuse(paste(arg, "needs a non-empty value"))
      }
      if (arg == "--out") {
        out <- value
      } else {
        out_trunc <- value
      }
      i <- i + 2L
    } else if (startsWith(arg, "--")) {
      harness_refuse(paste0("unknown argument ", arg))
    } else {
      dirs <- c(dirs, path.expand(arg))
      i <- i + 1L
    }
  }
  if (is.na(out)) {
    harness_refuse("--out is required: name the snapshot directory")
  }
  if (!length(dirs)) {
    harness_refuse("name at least one captures directory")
  }
  list(dirs = dirs, out = out, out_trunc = out_trunc)
}

# Refusals on the inputs, before anything is read or written.
cc_check_inputs <- function(dirs) {
  for (d in dirs) {
    if (!dir.exists(d)) {
      harness_refuse(paste0("captures directory does not exist: ", d))
    }
    if (!file.exists(file.path(d, "captures.csv"))) {
      harness_refuse(paste0(d, " has no captures.csv"))
    }
  }
  full <- normalizePath(dirs, winslash = "/", mustWork = TRUE)
  if (anyDuplicated(full) > 0L) {
    harness_refuse("a captures directory is named twice")
  }
  full
}

# A path made absolute with its existing part resolved and its missing tail
# kept as written. path_is_within() cannot compare two paths that do not exist
# yet: both resolve to the same existing parent.
cc_resolved <- function(path) {
  p <- normalizePath(path, winslash = "/", mustWork = FALSE)
  tail <- character()
  while (!file.exists(p) && !identical(dirname(p), p)) {
    tail <- c(basename(p), tail)
    p <- dirname(p)
  }
  sub("^//", "/", paste(c(existing_ancestor(p), tail), collapse = "/"))
}

# Whether `path` is `root` or lies under it, judged on cc_resolved() paths.
cc_inside <- function(path, root) {
  a <- cc_resolved(path)
  b <- cc_resolved(root)
  identical(a, b) || startsWith(a, paste0(sub("/$", "", b), "/"))
}

# Refusals on the outputs: never inside a git work tree, never inside an input,
# never over an existing directory, and the two snapshots never nested.
cc_check_outputs <- function(out, out_trunc, dirs) {
  targets <- c(out, out_trunc[!is.na(out_trunc)])
  for (path in targets) {
    root <- git_work_tree_root(path)
    if (!is.null(root)) {
      harness_refuse(paste0(
        "output directory lies inside the git work tree ", root
      ))
    }
    if (file.exists(path)) {
      harness_refuse(paste0("output directory already exists: ", path))
    }
    for (d in dirs) {
      if (cc_inside(path, d)) {
        harness_refuse(paste0(
          "output directory lies inside a captures directory: ", d
        ))
      }
    }
  }
  if (!is.na(out_trunc) &&
        (cc_inside(out_trunc, out) || cc_inside(out, out_trunc))) {
    harness_refuse("--out and --out-truncated must not nest")
  }
}

cc_report <- function(occ, bodies) {
  message(sprintf(
    paste0("%d occurrences; %d distinct bodies (%d in the default snapshot, ",
           "%d in the truncated one)"),
    nrow(occ), nrow(bodies), sum(bodies$in_default), sum(bodies$in_truncated)
  ))
  gone <- occ$unavailable_reason[occ$unavailable]
  if (length(gone)) {
    tab <- table(gone)
    message("unavailable occurrences: ",
            paste(paste0(names(tab), " ", as.integer(tab)), collapse = "; "))
  }
}

cc_main <- function(args) {
  opts <- cc_parse_args(args)
  dirs <- cc_check_inputs(opts$dirs)
  cc_check_outputs(opts$out, opts$out_trunc, dirs)
  occ <- cc_sort(cc_index(dirs))
  if (nrow(occ) == 0L) {
    harness_refuse("the captures hold no rows")
  }
  st <- cc_state(opts$out, opts$out_trunc)
  if (!dir.create(opts$out, recursive = TRUE)) {
    stop("cannot create ", opts$out)
  }
  if (!is.na(opts$out_trunc) &&
        !dir.create(opts$out_trunc, recursive = TRUE)) {
    stop("cannot create ", opts$out_trunc)
  }
  occ <- cc_store(occ, st)
  occ$same_second <- cc_same_second(occ)
  bodies <- cc_bodies(occ, st)
  utils::write.csv(cc_occurrence_table(occ),
                   file.path(opts$out, "occurrences.csv"), row.names = FALSE)
  utils::write.csv(bodies, file.path(opts$out, "bodies.csv"),
                   row.names = FALSE)
  cc_report(occ, bodies)
  invisible(list(occurrences = nrow(occ), bodies = nrow(bodies)))
}

if (sys.nframe() == 0L) {
  script_dir <- local({
    file_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
    if (!length(file_arg)) {
      stop("Run this script with Rscript.")
    }
    dirname(normalizePath(sub("^--file=", "", file_arg[[1L]])))
  })
  source(file.path(script_dir, "harness.R"))
  status <- tryCatch({
    cc_main(commandArgs(TRUE))
    0L
  }, corpus_harness_refusal = function(e) {
    message("refused: ", conditionMessage(e))
    2L
  })
  quit(status = status)
}
