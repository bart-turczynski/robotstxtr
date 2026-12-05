# The before/after pin of the matcher seam refactor (ROBO-bukqpjli).
#
# The refactor moves every matcher backend behind one batch interface and
# must change no v1 result. These helpers evaluate the synthesized fixtures
# under fixtures/edge-cases/ (and a few synthesized fetch cases: a body cut
# at max_bytes, a body over Google's 512,000-byte window, non-2xx statuses)
# through robots_evaluate_text_v1() and robots_evaluate_url_v1(), every row
# crossed with every ruleset and every matcher backend in ONE call, so rows
# of several backends share a call and must scatter back to their own place.
# Each call's `results` frame is reduced to an MD5 of a canonical text form;
# fixtures/matcher-seam-pin-bukqpjli.csv holds the digests computed on main
# before the refactor.
#
# A change that is MEANT to change v1 results re-pins with
# seam_pin_write(), run from tests/testthat after pkgload::load_all().

seam_pin_file <- function() {
  test_path("fixtures", "matcher-seam-pin-bukqpjli.csv")
}

seam_rulesets <- c("google", "yandex", "rfc9309", "bing", "assumed_rfc9309")
seam_backends <- c("google", "yandex", "rfc9309", "bing")
# Besides each check's own token: the accepted Yandex and Bing selectors, so
# those backends evaluate rather than refuse the profile.
seam_extra_tokens <- c("Yandex", "bingbot", "adidxbot")

seam_hex_bytes <- function(path) {
  hex <- gsub("[[:space:]]", "", paste(readLines(path), collapse = ""))
  starts <- seq(1L, nchar(hex), by = 2L)
  as.raw(strtoi(substring(hex, starts, starts + 1L), 16L))
}

seam_body <- function(dir, file) {
  path <- file.path(dir, file)
  if (endsWith(file, ".hex")) {
    return(seam_hex_bytes(path))
  }
  readBin(path, "raw", file.size(path))
}

# Every (path, token) check crossed with every ruleset and backend, plus two
# input-invalid rows (no URL; an empty token).
seam_rows <- function(paths, tokens) {
  checks <- unique(rbind(
    data.frame(
      path = paths, token = rep_len(tokens, length(paths)),
      stringsAsFactors = FALSE
    ),
    expand.grid(
      path = unique(paths), token = seam_extra_tokens,
      stringsAsFactors = FALSE
    )
  ))
  grid <- expand.grid(
    check = seq_len(nrow(checks)), ruleset = seam_rulesets,
    backend = seam_backends, stringsAsFactors = FALSE
  )
  list(
    path = c(checks$path[grid$check], "/x", "/x"),
    token = c(checks$token[grid$check], "FooBot", ""),
    ruleset = c(grid$ruleset, "google", "yandex"),
    backend = c(grid$backend, "google", "bing"),
    url_ok = c(rep(TRUE, nrow(grid)), FALSE, TRUE)
  )
}

seam_url <- function(origin, rows) {
  url <- paste0(origin, rows$path)
  url[!rows$url_ok] <- NA_character_
  Encoding(url) <- "UTF-8"
  url
}

# One line per column header and per value: the type, the class, the
# encoding mark and the value, NULL and NA spelled out, raw as hex.
seam_canonical <- function(frame) {
  out <- c(sprintf("nrow %d", nrow(frame)))
  for (col in names(frame)) {
    x <- frame[[col]]
    vals <- if (is.list(x)) {
      vapply(x, function(v) {
        if (is.null(v)) {
          "<NULL>"
        } else {
          paste0(typeof(v), ":", paste(as.character(v), collapse = ","))
        }
      }, character(1L))
    } else if (is.character(x)) {
      ifelse(is.na(x), "<NA>", paste0(Encoding(x), "|", x))
    } else {
      ifelse(is.na(x), "<NA>", as.character(x))
    }
    out <- c(
      out,
      sprintf("#%s %s %s", col, typeof(x), paste(class(x), collapse = "/")),
      vals
    )
  }
  out
}

# `extra`: lines written after the canonical form (the batch-module pin adds
# the frame's attributes, test-batch-module-iwmtdutk.R).
seam_digest <- function(frame, extra = character()) {
  file <- tempfile(fileext = ".txt")
  on.exit(unlink(file))
  con <- file(file, open = "wb")
  writeLines(c(seam_canonical(frame), extra), con, useBytes = TRUE)
  close(con)
  unname(tools::md5sum(file))
}

seam_text_case <- function(bytes, paths, tokens) {
  rows <- seam_rows(paths, tokens)
  txt <- rawToChar(bytes)
  Encoding(txt) <- "bytes"
  robots_evaluate_text_v1(
    txt, seam_url("https://example.com", rows), rows$token, rows$ruleset,
    rows$backend, url_normalization = "none"
  )$results
}

seam_url_case <- function(bytes, paths, tokens, status = 200L,
                          max_bytes = 524288L) {
  rows <- seam_rows(paths, tokens)
  local_fake_ssrfr(function(req) fake_response(status, body = bytes))
  robots_evaluate_url_v1(
    seam_url("http://example.test", rows), rows$token, rows$ruleset,
    rows$backend, max_bytes = max_bytes, fetch_user_agent = "seam-pin/1.0",
    url_normalization = "none"
  )$results
}

# A synthesized body of `size` bytes: rules, then `#` padding with no line
# break, then (when it fits) a late rule that only an unwindowed read sees.
seam_big_body <- function(size, late = "Allow: /private\n") {
  head <- charToRaw("User-agent: *\nDisallow: /private\n#")
  tail <- charToRaw(paste0("\n", late))
  c(head, rep(charToRaw("#"), size - length(head) - length(tail)), tail)
}

# Every case as a named list of thunks, each returning a results frame.
seam_cases <- function() {
  dir <- test_path("fixtures", "edge-cases")
  m <- utils::read.csv(
    file.path(dir, "manifest.csv"),
    colClasses = "character", na.strings = character(),
    encoding = "UTF-8", check.names = FALSE
  )
  fixture_cases <- function(file) {
    checks <- m[m$body_file == file, , drop = FALSE]
    b <- seam_body(dir, file)
    p <- checks$path
    t <- checks$token
    out <- list()
    # An R string cannot hold a NUL: such a body goes through the fetch only.
    if (!any(b == as.raw(0))) {
      out[[paste0("text:", file)]] <- function() seam_text_case(b, p, t)
    }
    out[[paste0("url:", file)]] <- function() seam_url_case(b, p, t)
    out
  }
  cases <- unlist(
    lapply(unique(m$body_file), fixture_cases),
    recursive = FALSE
  )
  paths <- c("/private", "/public")
  tokens <- "FooBot"
  small <- charToRaw("User-agent: *\nDisallow: /private\n")
  synthesized <- list(
    "url:cut-at-default-max-bytes" = function() {
      seam_url_case(seam_big_body(600000L), paths, tokens)
    },
    "url:cut-at-512000" = function() {
      seam_url_case(seam_big_body(600000L), paths, tokens,
                    max_bytes = 512000L)
    },
    "url:cut-below-window" = function() {
      seam_url_case(seam_big_body(300000L), paths, tokens,
                    max_bytes = 200000L)
    },
    "url:over-google-window-uncut" = function() {
      seam_url_case(seam_big_body(520000L), paths, tokens,
                    max_bytes = 1000000L)
    },
    "url:status-206" = function() {
      seam_url_case(small, paths, tokens, status = 206L)
    },
    "url:status-404" = function() {
      seam_url_case(small, paths, tokens, status = 404L)
    },
    "url:status-503" = function() {
      seam_url_case(small, paths, tokens, status = 503L)
    },
    "text:several-tokens" = function() {
      seam_text_case(
        small, c(paths, "/private/x"), c("FooBot", "Googlebot", "FooBot")
      )
    }
  )
  c(cases, synthesized)
}

# The results columns schemas 2026-11-21.1 and 2026-11-21.2 added
# (ROBO-bnvdmdjr), `policy_note`, which 2026-11-28.2 added
# (ROBO-osdvlmma; NA on every row without a preset), and the reader and
# group selection columns, which 2026-11-28.3 added (ROBO-bqfdoimn). The
# pinned digests predate them, so the digest leaves them out. The cases
# above pass `url_normalization = "none"`, so the matcher reads each URL as
# given, as it did when the digests were taken, and every other column and
# row must still match them byte for byte. The results frame carries no
# schema revision, so there is none to hold. ROBO-bqfdoimn re-pinned the
# two cases whose bing and yandex rows read the out-of-grammar token `Bot2`
# (grp-digit-in-token.txt, text and url): those rows are refused as input
# since the RFC 9309 screen runs on every backend. The basis columns
# 2026-12-04.1 added (ROBO-tcgppljp) are left out too. The digests predate
# the rfc9309 matcher, so the pin tests compute them as it was absent
# (local_pre_rfc9309_matcher()) and read each frame through
# seam_pre_matcher_view().
seam_new_columns <- c(
  "matcher_url", "url_preprocessing_note", "preprocessing_disagreement",
  "disagreement_clients", "policy_note", "reader", "group_selection",
  "group_selection_provenance", "group_selection_source", "group_note",
  "rfc9309_basis", "rfc9309_basis_points"
)

# The package as it was before ROBO-tcgppljp, until `env` exits: the
# rfc9309 matcher unavailable, and a ceiling cut not read by the rfc9309
# ruleset with the rfc9309 backend (rfc9309-matcher.md 4.3 made it
# readable at 512,000 stored bytes).
local_pre_rfc9309_matcher <- function(env = parent.frame()) {
  local_matcher_registry(unavailable_matcher_registry("rfc9309"), env = env)
  real <- ceiling_cut_readable_v1
  testthat::local_mocked_bindings(
    ceiling_cut_readable_v1 = function(evidence, ruleset,
                                       matcher_backend = NA_character_) {
      if (identical(ruleset, "rfc9309") &&
            identical(matcher_backend, "rfc9309")) {
        return(FALSE)
      }
      real(evidence, ruleset, matcher_backend)
    },
    .package = "robotstxtr", .env = env
  )
}

# A frame as it read before ROBO-tcgppljp, for what no binding restores:
# the rfc9309 ruleset's `policy_body_limit_bytes` became 512,000
# (rfc9309-matcher.md D27), and was NA.
seam_pre_matcher_view <- function(frame) {
  rfc <- !is.na(frame$robots_policy_ruleset) &
    frame$robots_policy_ruleset == "rfc9309"
  frame$policy_body_limit_bytes[rfc] <- NA
  frame
}

seam_pin_compute <- function() {
  cases <- seam_cases()
  digest_case <- function(f) {
    frame <- seam_pre_matcher_view(f())
    seam_digest(frame[setdiff(names(frame), seam_new_columns)])
  }
  data.frame(
    case = names(cases),
    md5 = vapply(cases, digest_case, character(1L)),
    stringsAsFactors = FALSE,
    row.names = NULL
  )
}

seam_pin_write <- function() {
  utils::write.csv(seam_pin_compute(), seam_pin_file(), row.names = FALSE)
}

seam_pin_read <- function() {
  utils::read.csv(
    seam_pin_file(), colClasses = "character", check.names = FALSE
  )
}
