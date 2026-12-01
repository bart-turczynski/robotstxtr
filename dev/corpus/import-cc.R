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
# Input layout, per captures directory (the pull's history/captures/ or
# captures/):
# - captures.csv, one row per fetched record, with the columns of
#   CC_CAPTURE_COLUMNS. captured_at is the capture time. A body is truncated
#   when content_truncated is non-empty, or when its body file is under
#   robots-truncated/ (counted in the run message when content_truncated is
#   empty). A non-empty error marks the row unavailable.
# - reused.csv, captures whose bytes are stored elsewhere, with the columns of
#   CC_REUSED_COLUMNS. body_path names the capture that holds the bytes, by
#   the captures directory it lies in and its body_file there.
# - the body files that body_file names, relative to the directory, under
#   robots/ (the body), robots-extra/ (a second body in the same second) or
#   robots-truncated/ (a truncated body).
# A row with no body file, a non-2xx status or a missing file stays in
# occurrences.csv, marked unavailable with its reason.

CC_CAPTURE_COLUMNS <- c("host", "url", "crawl", "captured_at", "captured",
                        "http_status", "warc_filename", "warc_record_offset",
                        "warc_record_length", "warc_record_id",
                        "warc_payload_digest", "content_truncated",
                        "body_bytes", "body_sha256", "body_file",
                        "source_class", "retrieved_at", "error")
CC_REUSED_COLUMNS <- c("host", "url", "crawl", "fetch_time", "fetch_status",
                       "content_digest", "warc_filename", "warc_record_offset",
                       "body_path", "body_crawl")
CC_BODY_DIRS <- c("robots", "robots-extra", "robots-truncated")
CC_TRUNC_DIR <- "robots-truncated"
CC_NOT_AMONG <- "reused body not among the named captures"
CC_TRUNC_HELD <- "truncated, not stored (no --out-truncated)"
CC_URL_INVALID <- "url is not valid UTF-8"

# Lower-case hex digests. tolower() follows the locale, so map A-F by hand.
cc_lower <- function(x) {
  chartr("ABCDEF", "abcdef", x)
}

# The canonical UTC form of each capture time, "YYYY-MM-DDTHH:MM:SSZ", which
# sorts in time order as a plain string. Accepts ISO 8601 with a T or a space
# and an optional Z (captured_at, fetch_time), and YYYYMMDDhhmmss (captured).
# NA for anything else, and for an impossible date.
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
#
# A URL that is not valid UTF-8 has no scope: its row is unavailable, and its
# key for the duplicate check is its bytes, so no invalid string is written or
# matched. Validity is checked before any pattern is applied to a string.
cc_url_scope <- function(url, where) {
  valid <- validUTF8(url)
  safe <- url
  safe[!valid] <- ""
  ok <- valid & grepl("^[A-Za-z][A-Za-z0-9+.-]*://[^/?#]+", safe)
  bad <- valid & !ok
  if (any(bad)) {
    harness_refuse(paste0(
      where, ": url is not an absolute URL at row ", which(bad)[[1L]]
    ))
  }
  n <- length(url)
  scheme <- rep(NA_character_, n)
  host <- rep(NA_character_, n)
  port <- rep(NA_character_, n)
  scope <- rep(NA_character_, n)
  u <- safe[ok]
  s <- sub("^([A-Za-z][A-Za-z0-9+.-]*)://.*$", "\\1", u)
  authority <- sub("^[A-Za-z][A-Za-z0-9+.-]*://([^/?#]*).*$", "\\1", u)
  has_port <- grepl(":[0-9]+$", authority)
  p <- rep(NA_character_, length(u))
  p[has_port] <- sub("^.*:([0-9]+)$", "\\1", authority[has_port])
  h <- authority
  h[has_port] <- sub(":[0-9]+$", "", authority[has_port])
  scheme[ok] <- s
  host[ok] <- h
  port[ok] <- p
  scope[ok] <- paste0(s, "://", authority)
  key <- url
  key[!valid] <- vapply(url[!valid], function(x) {
    paste(as.integer(charToRaw(x)), collapse = " ")
  }, character(1), USE.NAMES = FALSE)
  list(scheme = scheme, host = host, port = port, scope = scope,
       url_key = key, valid = valid)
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
      where, ": body_file is outside ",
      paste0(CC_BODY_DIRS, "/", collapse = ", "), " at row ",
      which(unknown)[[1L]]
    ))
  }
  top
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
# captures directory the file belongs to (absolute, normalized); `dir_no` its
# place on the command line (a last tie-break only).
cc_frame <- function(tbl, source, dir, dir_no, where) {
  n <- nrow(tbl)
  reused <- source == "reused"
  scope <- cc_url_scope(tbl[["url"]], where)
  time_col <- if (reused) "fetch_time" else "captured_at"
  time <- cc_capture_time(tbl[[time_col]])
  if (anyNA(time)) {
    harness_refuse(paste0(
      where, ": ", time_col, " is not a timestamp at row ",
      which(is.na(time))[[1L]]
    ))
  }
  if (!reused) {
    captured <- tbl[["captured"]]
    compact <- cc_capture_time(captured)
    bad <- !is.na(captured) & is.na(compact)
    if (any(bad)) {
      harness_refuse(paste0(
        where, ": captured is not a timestamp at row ", which(bad)[[1L]]
      ))
    }
    clash <- !is.na(compact) & compact != time
    if (any(clash)) {
      harness_refuse(paste0(
        where, ": captured and captured_at disagree at row ",
        which(clash)[[1L]]
      ))
    }
  }
  if (anyNA(tbl[["crawl"]])) {
    harness_refuse(paste0(where, ": crawl is empty at some row"))
  }
  digest <- if (reused) {
    rep(NA_character_, n)
  } else {
    cc_lower(tbl[["body_sha256"]])
  }
  bad_digest <- !is.na(digest) & !grepl("^[0-9a-f]{64}$", digest)
  if (any(bad_digest)) {
    harness_refuse(paste0(
      where, ": body_sha256 is not a SHA-256 digest at row ",
      which(bad_digest)[[1L]]
    ))
  }
  if (reused) {
    body_file <- rep(NA_character_, n)
    kind <- rep("reused", n)
    truncated <- rep(FALSE, n)
    trunc_dir_only <- rep(FALSE, n)
    error <- rep(NA_character_, n)
  } else {
    body_file <- tbl[["body_file"]]
    kind <- cc_body_top(body_file, where)
    kind[is.na(kind)] <- "none"
    # A body under robots-truncated/ is truncated even when content_truncated
    # is empty; those rows are counted in the run message.
    listed <- !is.na(tbl[["content_truncated"]])
    by_dir <- kind == CC_TRUNC_DIR
    truncated <- listed | by_dir
    trunc_dir_only <- by_dir & !listed
    error <- tbl[["error"]]
  }
  path <- rep(NA_character_, n)
  has_file <- !is.na(body_file)
  path[has_file] <- file.path(dir, body_file[has_file])
  status_col <- if (reused) "fetch_status" else "http_status"
  data.frame(
    url_key = scope$url_key,
    url_valid = scope$valid,
    crawl = tbl[["crawl"]],
    capture_time = time,
    scope = scope$scope,
    scheme = scope$scheme,
    host = scope$host,
    port = scope$port,
    http_status = suppressWarnings(as.integer(tbl[[status_col]])),
    error = error,
    truncated = truncated,
    trunc_dir_only = trunc_dir_only,
    kind = kind,
    body_file = body_file,
    path = path,
    dir = rep(dir, n),
    csv_sha = digest,
    content_digest = if (reused) {
      tbl[["content_digest"]]
    } else {
      rep(NA_character_, n)
    },
    body_crawl = if (reused) tbl[["body_crawl"]] else rep(NA_character_, n),
    body_path = if (reused) tbl[["body_path"]] else rep(NA_character_, n),
    source = rep(source, n),
    dir_no = rep(dir_no, n),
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
# go by crawl, then body file (an empty one sorts first: a reused row, or a row
# with no body file, comes before any capture with a body file at the same
# time and crawl), then source (captures before reused), then directory and
# row. Radix ordering is locale-independent.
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

# Why a row's HTTP status makes its body unusable, or NA when it is 2xx. The
# same rule for a capture and for a reused row.
cc_status_problem <- function(status) {
  if (is.na(status)) {
    return("no http status")
  }
  if (status < 200L || status > 299L) {
    return(paste("non-2xx status", status))
  }
  NA_character_
}

# Why a capture's body file cannot be stored, or NA when it can. The path is
# resolved through any symlink, and must still lie under its captures directory
# `dir` (absolute and normalized).
cc_file_problem <- function(status, path, dir) {
  problem <- cc_status_problem(status)
  if (!is.na(problem)) {
    return(problem)
  }
  if (!file.exists(path) || dir.exists(path)) {
    return("body file missing")
  }
  real <- normalizePath(path, winslash = "/", mustWork = FALSE)
  if (!startsWith(real, paste0(dir, "/"))) {
    return("body file outside its captures directory")
  }
  NA_character_
}

# The directory parts of a reused row's body_path, split at its last
# "/captures/" component: `prefix` is the part before it plus "/captures" (the
# captures directory the bytes sit in, as a path suffix), `file` the body file
# inside that directory. Both NA when the path has no such component.
cc_body_path_parts <- function(body_path) {
  none <- list(prefix = NA_character_, file = NA_character_)
  if (is.na(body_path)) {
    return(none)
  }
  m <- regmatches(body_path,
                  regexec("^(.*)/captures/(.+)$", body_path))[[1L]]
  if (length(m) == 0L) {
    return(none)
  }
  list(prefix = file.path(m[[2L]], "captures"), file = m[[3L]])
}

# The input directories a prefix names: those whose absolute path is the prefix
# or ends with "/" and the prefix.
cc_named <- function(dirs, prefix) {
  if (is.na(prefix)) {
    return(character())
  }
  dirs[dirs == prefix | endsWith(dirs, paste0("/", prefix))]
}

# Read and hash each capture's body file once, and store it. Then each reused
# row resolves to the capture row, in a named captures directory, whose
# body_file is the file part of its body_path: its digest, and its truncation,
# are that capture's. A reused row whose body is named but not among the
# captures is unavailable. Returns the frame with sha256, unavailable and the
# reasons added.
cc_store <- function(occ, st, dirs) {
  n <- nrow(occ)
  sha <- rep(NA_character_, n)
  reason <- rep(NA_character_, n)
  digest_match <- rep(NA, n)
  truncated <- occ$truncated
  reason[!occ$url_valid] <- CC_URL_INVALID
  for (i in which(occ$source == "captures")) {
    if (!is.na(reason[[i]])) {
      next
    }
    if (!is.na(occ$error[[i]])) {
      reason[[i]] <- "capture error"
      next
    }
    if (occ$kind[[i]] == "none") {
      # No body file: a non-2xx status is the reason, else the row lacks one.
      status <- occ$http_status[[i]]
      problem <- if (is.na(status)) {
        NA_character_
      } else {
        cc_status_problem(status)
      }
      reason[[i]] <- if (is.na(problem)) "no body file" else problem
      next
    }
    problem <- cc_file_problem(occ$http_status[[i]], occ$path[[i]],
                               occ$dir[[i]])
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
    cc_put(st, digest, bytes, occ$http_status[[i]], NA_character_,
           truncated[[i]])
  }
  for (i in which(occ$source == "reused")) {
    if (!is.na(reason[[i]])) {
      next
    }
    problem <- cc_status_problem(occ$http_status[[i]])
    if (!is.na(problem)) {
      reason[[i]] <- problem
      next
    }
    ref <- cc_body_path_parts(occ$body_path[[i]])
    if (is.na(ref$file)) {
      reason[[i]] <- CC_NOT_AMONG
      next
    }
    hits <- which(occ$source == "captures" &
                    occ$dir %in% cc_named(dirs, ref$prefix) &
                    !is.na(occ$body_file) & occ$body_file == ref$file)
    if (!length(hits)) {
      reason[[i]] <- CC_NOT_AMONG
      next
    }
    j <- hits[[1L]]
    if (is.na(sha[[j]])) {
      reason[[i]] <- paste0("reused body unavailable: ", reason[[j]])
      next
    }
    sha[[i]] <- sha[[j]]
    truncated[[i]] <- truncated[[j]]
  }
  # A truncated body is stored only in the truncated snapshot, or in the
  # default one when an untruncated capture has the same bytes. Without
  # --out-truncated, a truncated body that is not in the default snapshot is
  # not stored: its rows are unavailable, though their digest is kept.
  if (is.na(st$out_trunc)) {
    stored <- vapply(sha, function(s) {
      !is.na(s) && cc_has(st$written$default, s)
    }, logical(1))
    reason[which(truncated & !is.na(sha) & !stored)] <- CC_TRUNC_HELD
  }
  occ$sha256 <- sha
  occ$unavailable <- !is.na(reason)
  occ$unavailable_reason <- reason
  occ$truncated <- truncated
  occ$digest_match <- digest_match
  occ
}

# Overlapping pulls hold the same capture in two directories. One occurrence is
# kept per (url, crawl, capture time, body), the first in chronological order;
# an unavailable row keys on its reason. Returns the kept rows and the count of
# the duplicates dropped.
cc_dedupe <- function(occ) {
  body <- ifelse(is.na(occ$sha256),
                 paste("unavailable", occ$unavailable_reason), occ$sha256)
  dup <- duplicated(paste(occ$url_key, occ$crawl, occ$capture_time, body,
                          sep = "\t"))
  list(occ = occ[!dup, , drop = FALSE], dropped = sum(dup))
}

# For each occurrence, the digests of the other occurrences of the same scope
# captured in the same second (a robots-extra body's primary, and the reverse),
# joined by ";", or NA.
cc_same_second <- function(occ) {
  out <- rep(NA_character_, nrow(occ))
  key <- paste(occ$scope, occ$capture_time, sep = "\t")
  key[is.na(occ$scope)] <- NA_character_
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
    body_path = occ$body_path,
    sha256 = occ$sha256,
    unavailable = occ$unavailable,
    unavailable_reason = occ$unavailable_reason,
    truncated = occ$truncated,
    digest_match = occ$digest_match,
    content_digest = occ$content_digest,
    body_crawl = occ$body_crawl,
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

cc_report <- function(occ, bodies, dropped) {
  message(sprintf(
    paste0("%d occurrences; %d distinct bodies (%d in the default snapshot, ",
           "%d in the truncated one)"),
    nrow(occ), nrow(bodies), sum(bodies$in_default), sum(bodies$in_truncated)
  ))
  if (dropped > 0L) {
    message(sprintf(
      paste0("%d duplicate occurrences dropped (the same url, crawl, capture ",
             "time and body: overlapping captures directories)"),
      dropped
    ))
  }
  mismatched <- sum(!occ$digest_match, na.rm = TRUE)
  if (mismatched > 0L) {
    message(sprintf(
      paste0("%d body_sha256 values differ from their body file: the ",
             "computed digest is used"),
      mismatched
    ))
  }
  under_dir <- sum(occ$trunc_dir_only)
  if (under_dir > 0L) {
    message(sprintf(
      paste0("%d occurrences under robots-truncated/ have an empty ",
             "content_truncated: counted as truncated"),
      under_dir
    ))
  }
  gone <- occ$unavailable_reason[occ$unavailable]
  if (length(gone)) {
    tab <- table(gone)
    message("unavailable occurrences: ",
            paste(paste0(names(tab), " ", as.integer(tab)), collapse = "; "))
  }
  held <- which(occ$unavailable_reason == CC_TRUNC_HELD)
  if (length(held)) {
    message(sprintf(
      paste0("truncated bodies not stored (no --out-truncated): %d ",
             "occurrences, %d distinct bodies"),
      length(held), length(unique(occ$sha256[held]))
    ))
  }
}

# Create the outputs owner-only (0700), as harness.R's create_run_dir() does,
# and repeat the git work tree refusal on what was created: a `.git` that
# appeared since cc_check_outputs(), or one reached through a symlink created
# since, would otherwise take the snapshot into git. On a refusal both
# outputs are removed; missing parents created on the way stay, empty, as
# create_run_dir() leaves its own.
cc_create_outputs <- function(out, out_trunc) {
  targets <- c(out, out_trunc[!is.na(out_trunc)])
  made <- character()
  for (path in targets) {
    if (!dir.create(path, recursive = TRUE, mode = "0700")) {
      unlink(made, recursive = TRUE)
      stop("cannot create ", path)
    }
    made <- c(made, path)
  }
  for (path in targets) {
    root <- git_work_tree_root(path)
    if (!is.null(root)) {
      unlink(made, recursive = TRUE)
      harness_refuse(paste0(
        "output directory resolved into the git work tree ", root
      ))
    }
  }
  invisible(targets)
}

cc_main <- function(args) {
  opts <- cc_parse_args(args)
  dirs <- cc_check_inputs(opts$dirs)
  cc_check_outputs(opts$out, opts$out_trunc, dirs)
  occ <- cc_sort(cc_index(dirs))
  # A header-only reused.csv is fine; captures with no rows at all are not.
  if (!any(occ$source == "captures")) {
    harness_refuse("the captures hold no rows")
  }
  st <- cc_state(opts$out, opts$out_trunc)
  cc_create_outputs(opts$out, opts$out_trunc)
  occ <- cc_store(occ, st, dirs)
  dedup <- cc_dedupe(occ)
  occ <- dedup$occ
  occ$same_second <- cc_same_second(occ)
  bodies <- cc_bodies(occ, st)
  utils::write.csv(cc_occurrence_table(occ),
                   file.path(opts$out, "occurrences.csv"), row.names = FALSE)
  utils::write.csv(bodies, file.path(opts$out, "bodies.csv"),
                   row.names = FALSE)
  cc_report(occ, bodies, dedup$dropped)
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
