#' Raise a classed package error
#'
#' Internal helper that stops with a condition carrying a stable, package-
#' specific subclass so callers can branch on `class`, plus the base
#' `robotstxtr_error` marker.
#'
#' @param message Diagnostic message.
#' @param class A single stable subclass string, e.g.
#'   `"robotstxtr_length_mismatch"`.
#' @param detail Text that may quote an input, kept in the condition's
#'   `detail` field and out of `message`. `NULL` adds no field.
#'
#' @return Never returns; always signals an error.
#' @keywords internal
#' @noRd
robots_abort <- function(message, class, detail = NULL) {
  stop(structure(
    class = c(class, "robotstxtr_error", "error", "condition"),
    c(list(message = message, call = NULL),
      if (!is.null(detail)) list(detail = detail))
  ))
}

# --- What the argument checks ask of one value -------------------------------

is_one_string <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x)
}

is_nonempty_string <- function(x) {
  is_one_string(x) && nzchar(x)
}

is_one_flag <- function(x) {
  is.logical(x) && length(x) == 1L && !is.na(x)
}

is_one_number <- function(x) {
  is.numeric(x) && length(x) == 1L && !is.na(x)
}

# One finite number above zero, such as a time limit.
is_positive_number <- function(x) {
  is_one_number(x) && is.finite(x) && x > 0
}

# One whole number from `from` to `.Machine$integer.max`, stored as an
# integer or a double: a count or a size. Infinity is over the top.
is_whole_number <- function(x, from) {
  is_one_number(x) && x >= from && x == trunc(x) &&
    x <= .Machine$integer.max
}

# --- Call-level validators (whole call aborts on violation) -----------------

# `robots_txt` must be one non-missing character scalar or a raw vector (the
# body's bytes, NULs included; ROBO-fgapczut). An empty body is valid.
validate_robots_txt <- function(robots_txt) {
  if (is.raw(robots_txt)) {
    return(invisible(robots_txt))
  }
  if (!is_one_string(robots_txt)) {
    robots_abort(
      paste(
        "`robots_txt` must be a single, non-missing character string",
        "or a raw vector."
      ),
      "robotstxtr_invalid_robots_txt"
    )
  }
  invisible(robots_txt)
}

# `source_id` must be one non-empty, non-missing character scalar. Returns the
# string alone (bare_strings()).
validate_source_id <- function(source_id) {
  if (!is_nonempty_string(source_id)) {
    robots_abort(
      "`source_id` must be a single, non-empty character string.",
      "robotstxtr_invalid_source_id"
    )
  }
  invisible(bare_strings(source_id))
}

# The strings of an argument with one value per row, without names, dimensions
# or a class: data.frame() would take row names from them, and stops at a
# missing one (#143).
bare_strings <- function(x) {
  attributes(x) <- NULL
  x
}

# `url` must be a character vector; length zero is allowed. Wrong type is a
# call-level error (no silent coercion). Returns the strings alone
# (bare_strings()).
validate_url_type <- function(url) {
  if (!is.character(url)) {
    robots_abort(
      "`url` must be a character vector.",
      "robotstxtr_invalid_url_type"
    )
  }
  invisible(bare_strings(url))
}

# `user_agent` must be a character vector of length one or `length(url)`. A
# scalar user agent expands across URLs; no other R recycling is allowed. Wrong
# type or a length mismatch is a call-level error. Returns the expanded vector.
expand_user_agent <- function(user_agent, n_url) {
  if (!is.character(user_agent)) {
    robots_abort(
      "`user_agent` must be a character vector.",
      "robotstxtr_invalid_user_agent_type"
    )
  }
  user_agent <- bytes_as_utf8_v1(bare_strings(user_agent))
  len <- length(user_agent)
  if (len == 1L) {
    return(rep(user_agent, length.out = n_url))
  }
  if (len == n_url) {
    return(user_agent)
  }
  robots_abort(
    sprintf(
      paste0(
        "`user_agent` must be length 1 or length(url) (%d); ",
        "got length %d. No other recycling is allowed."
      ),
      n_url, len
    ),
    "robotstxtr_length_mismatch"
  )
}
