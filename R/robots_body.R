#' Preview or extract a stored robots.txt body
#'
#' Returns the robots.txt body stored in a `robots_decisions` object. Each
#' source body is stored once as a raw vector in the object's `robots` table;
#' this helper selects one source and either renders a character preview
#' (`raw = FALSE`, the default) or returns the stored raw vector byte-for-byte
#' unchanged (`raw = TRUE`).
#'
#' Selection follows the `robots$source_id` column. If `source_id` is `NULL`
#' (the default) and the object holds exactly one source, that source is used.
#' If `source_id` is `NULL` and the object holds more than one source, the call
#' is
#' ambiguous and raises a package error rather than choosing silently. An
#' unknown `source_id` is also a package error, and so is a result without any
#' source, such as one whose URLs were all invalid. A result of
#' [allowed_by_robots_url()] called with `destination_robots = TRUE` also
#' holds destination rows: name one by its `source_id` (`destination_1` and
#' so on, as `results$destination_source_id` gives it) to read its body.
#' They are never chosen when `source_id` is `NULL`.
#'
#' When `raw = FALSE`, the selected body's bytes are rendered to a character
#' string. Robots.txt bodies may be arbitrary bytes (for example non-UTF-8 or a
#' value carrying `Encoding = "bytes"`); rendering never errors on invalid
#' encoding. When the bytes shown form valid UTF-8, the result is a UTF-8
#' string; otherwise it carries `Encoding = "bytes"` so R does not attempt to
#' reinterpret it. `n` limits the preview to the first `n` bytes of the body,
#' and a cut inside a character gives a `"bytes"` string too.
#' `n = Inf` returns the full body. With `raw = TRUE`, `n` changes nothing: that
#' always returns the complete stored raw vector unchanged.
#'
#' An R string cannot hold a NUL byte, so a string leaves out every NUL of the
#' body without a warning. Google's matcher ends a line at its first NUL, so
#' the string can show a rule that the matcher never read. Use `raw = TRUE`
#' for the bytes as they are.
#'
#' @param x A `robots_decisions` object.
#' @param source_id A single non-empty character string naming the source to
#'   read from `x$robots$source_id` or `x$destinations$source_id`, or `NULL`
#'   (the default) to select the only `robots` source when the object holds
#'   exactly one.
#' @param n A single positive number giving the maximum number of body bytes to
#'   include in the preview. Defaults to `20`. Use `n = Inf` for the full body.
#'   It changes nothing when `raw = TRUE`, but must still be a positive number.
#' @param raw A single logical. When `TRUE`, return the stored raw vector
#'   unchanged (byte-for-byte identical to `x$robots$body[[i]]`) instead of a
#'   rendered preview. Defaults to `FALSE`.
#'
#' @return When `raw = FALSE`, a length-one character string (a preview, or the
#'   full body when `n = Inf`), marked `Encoding = "UTF-8"` or `Encoding =
#'   "bytes"` unless it is plain ASCII. When `raw = TRUE`, the stored raw vector unchanged (or `NULL`
#'   when the selected source stored no body).
#'
#' @examples
#' x <- allowed_by_robots_text("user-agent: *\ndisallow: /x", "http://x/x", "b")
#' robots_body(x)
#' robots_body(x, n = Inf)
#' robots_body(x, raw = TRUE)
#'
#' @export
robots_body <- function(x, source_id = NULL, n = 20, raw = FALSE) {
  robots_body_check(x, n, raw)
  body <- if (is.null(source_id)) {
    robots_body_only_source(x)
  } else {
    robots_body_named_source(x, source_id)
  }

  # --- raw = TRUE: return the stored raw vector unchanged, byte-for-byte. ----
  if (raw) {
    return(body)
  }

  # --- raw = FALSE: safe character preview of the first `n` bytes (or all when
  # `n = Inf`). A source that stored no body renders as an empty string. -------
  if (is.null(body)) {
    return(NA_character_)
  }
  if (is.finite(n) && n < length(body)) {
    body <- body[seq_len(n)]
  }
  render_body_bytes(body)
}

robots_body_check <- function(x, n, raw) {
  if (!inherits(x, "robots_decisions") || !is.data.frame(x$robots) ||
        is.null(x$robots$source_id) || is.null(x$robots$body)) {
    robots_abort(
      "`x` must be a `robots_decisions` object with a `robots` source table.",
      "robotstxtr_invalid_object"
    )
  }
  if (!is_one_flag(raw)) {
    robots_abort(
      "`raw` must be a single, non-missing logical value.",
      "robotstxtr_invalid_raw"
    )
  }
  if (!is_one_number(n) || n <= 0) {
    robots_abort(
      "`n` must be a single positive number (`Inf` for the full body).",
      "robotstxtr_invalid_n"
    )
  }
}

# The stored body with `source_id` omitted: unambiguous only when the object
# has one source (PRD 6.6).
robots_body_only_source <- function(x) {
  robots_body_need_source(x)
  if (nrow(x$robots) != 1L) {
    robots_abort(
      sprintf(
        paste0(
          "`x` has %d sources; `source_id` must be supplied to choose one ",
          "(one of: %s)."
        ),
        nrow(x$robots),
        paste0("\"", x$robots$source_id, "\"", collapse = ", ")
      ),
      "robotstxtr_ambiguous_source"
    )
  }
  x$robots$body[[1L]]
}

# A result can hold no source: every URL was invalid, or there was none.
robots_body_need_source <- function(x) {
  if (nrow(x$robots) == 0L) {
    robots_abort(
      "`x` holds no robots.txt file: none was fetched or supplied.",
      "robotstxtr_no_source"
    )
  }
}

robots_body_named_source <- function(x, source_id) {
  if (!is_nonempty_string(source_id)) {
    robots_abort(
      "`source_id` must be `NULL` or a single, non-empty character string.",
      "robotstxtr_invalid_source_id"
    )
  }
  robots_body_need_source(x)
  # A destination row (ROBO-ybhwztid) is found by its own source_id.
  row_of <- function(robots) {
    match(text_as_utf8_v1(source_id), text_as_utf8_v1(robots$source_id))
  }
  robots <- x$robots
  if (is.data.frame(x$destinations) && !is.na(row_of(x$destinations))) {
    robots <- x$destinations
  }
  i <- row_of(robots)
  if (is.na(i)) {
    ids <- c(x$robots$source_id, x$destinations$source_id)
    robots_abort(
      sprintf(
        "unknown `source_id` \"%s\"; available: %s.",
        source_id, paste0("\"", ids, "\"", collapse = ", ")
      ),
      "robotstxtr_unknown_source"
    )
  }
  robots$body[[i]]
}

# Render raw bytes to a length-one character string without erroring on invalid
# encoding OR on an embedded NUL (PRD 6.6 body handling). NUL bytes are dropped
# first, the preview's rule documented in R/body-decode.R (the Google matcher
# instead ends each line at its first NUL); a bare
# `rawToChar()` here would raise on a NUL-bearing fetched body and break the
# no-error guarantee this preview is built on. Bytes that then form valid UTF-8
# are marked UTF-8 for readable output; otherwise the result is marked
# `Encoding = "bytes"` so R does not try to reinterpret arbitrary bytes as text.
render_body_bytes <- function(bytes) {
  out <- rawToChar(nul_free_bytes(bytes))
  if (validUTF8(out)) {
    Encoding(out) <- "UTF-8"
  } else {
    Encoding(out) <- "bytes"
  }
  out
}
