#' Construct a `robots_decisions` object
#'
#' Internal low-level constructor. Assembles the two primary components into the
#' `robots_decisions` S3 object and stamps the package version as an attribute.
#' No validation of column shape is performed here; callers build conforming
#' `results` and `robots` frames.
#'
#' @param results A data frame with one row per input URL, in input order.
#' @param robots A data frame with one row per supplied or fetched source body.
#'
#' @return An S3 object of class `robots_decisions`.
#' @keywords internal
#' @noRd
new_robots_decisions <- function(results, robots) {
  structure(
    list(results = results, robots = robots),
    class = "robots_decisions",
    package_version = as.character(getNamespaceVersion("robotstxtr"))
  )
}

#' Print a `robots_decisions` object
#'
#' Prints a compact one-line header (result and source counts), an
#' allow/disallow/unknown tally, and a preview of up to ten result rows: row
#' number, answer and decision source. URLs, user agents and body values are
#' never shown. Returns the object invisibly.
#'
#' @inheritParams robots_body
#' @param ... Ignored; present for S3 compatibility.
#'
#' @return `x`, invisibly.
#' @examples
#' # allowed_by_robots_text() matches a supplied body with no network access.
#' decisions <- allowed_by_robots_text(
#'   "user-agent: *\nDisallow: /private\n",
#'   c("https://example.com/page", "https://example.com/private"),
#'   "my-bot"
#' )
#' print(decisions)
#' # The URLs are in the results table.
#' decisions$results[c("url", "allowed")]
#' @seealso [robots_display] for what a display leaves out and how to see it.
#' @export
print.robots_decisions <- function(x, ...) {
  results <- x$results
  display_header(x)
  if (display_has_rows(results)) {
    cat(sprintf(
      "  allowed: %d  disallowed: %d  unknown: %d\n",
      sum(results$allowed, na.rm = TRUE), sum(!results$allowed, na.rm = TRUE),
      sum(is.na(results$allowed))
    ))
    display_preview(results[c("input_id", "allowed", "decision_source")])
    display_hint(x, "results", "robots")
  }
  invisible(x)
}
