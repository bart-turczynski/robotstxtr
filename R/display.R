# Default displays of the result objects (#25). A display holds counts, row
# numbers the package generates and codes from the package's own fixed
# vocabularies. It never holds a URL or part of one, a label, document ID or
# user agent the caller gave, robots.txt text, or an error message. A column
# goes into a preview only when every value it can take meets that rule.

#' What the result objects show when displayed
#'
#' Printing, formatting or `str()` of a result object shows counts, row
#' numbers and fixed status codes only. URLs, hosts, redirect targets, user
#' agents, labels, document and source IDs you supply, robots.txt text and
#' error messages are left out, because a console or CI log can keep them and
#' a URL can hold credentials. This also holds for an object inside a plain
#' list that is printed or passed to `str()`. `summary()` gives the names and
#' sizes of the object's tables.
#'
#' The object itself is unchanged and still holds everything. Read a table to
#' see the values, such as `x$map`, `x$robots`, `x$results`, `x$evidence`,
#' `x$observations` or `x$documents`. The row numbers in a display
#' (`input_id`, `observation_id`, `variant_id`, `document`) point to the rows
#' of those tables.
#'
#' @section What still shows the data:
#' These read the object's contents, so keep their output out of shared logs:
#'
#' * a table or column taken from the object, and any subset of the object,
#'   such as `head(x)` or `x[1]`, which is a plain list. A table with a `body`
#'   column prints every stored file whole, byte by byte as hex numbers: leave
#'   the column out, as in `x$robots[names(x$robots) != "body"]`;
#' * `format()` of a plain list that holds the object, and `format()` or
#'   `print()` of a data frame that holds it in a list column;
#' * `unclass()`, `print.default()`, `as.character()`, `toString()`, `dput()`
#'   and object viewers;
#' * `saveRDS()`, `serialize()` and any other export: treat the files as
#'   private;
#' * [robots_body()], which shows the start of the stored file;
#' * [robots_inspect_user_agents()], which returns a plain list holding the
#'   file's user agents and bytes, and [robots_origin_key()], which returns
#'   URLs;
#' * errors about an argument you typed, which repeat the value so you can
#'   find it: an unknown `source_id`, column name or matcher backend, a
#'   crawler name in `extra_crawlers`, the valid part of a product token, or
#'   a range in `fetch_allow_ranges`;
#' * the `detail` field of a `robotstxtr_acquisition_error` condition.
#'
#' Other warnings and errors about one file or document give its row number.
#'
#' @param x,object A result object: `robots_fetches`, `robots_decisions`,
#'   `robots_engine_decisions_v1`, `robots_fetch_comparison`,
#'   `robots_validations` or `robotstxtr_document_comparison`.
#' @param ... Ignored; present for S3 compatibility.
#'
#' @return `format()` returns one string, the header line. `print()` returns
#'   `x`, invisibly. `str()` returns `NULL`, invisibly.
#' @examples
#' decisions <- allowed_by_robots_text(
#'   "user-agent: *\nDisallow: /private\n",
#'   "https://user:secret@example.com/private?token=1",
#'   "my-bot"
#' )
#' decisions
#' format(decisions)
#' str(list(decisions))
#'
#' # The values are still there.
#' decisions$results$url
#' @name robots_display
NULL

display_destination_tables <- c(
  "destinations", "destination_documents", "destination_diagnostics",
  "destination_map"
)

# The tables the `decisions` and `rules` levels add, in the order returned.
# Named here, so an element a caller added is never read or shown.
display_comparison_tables <- c(
  "pair_readers", "cells", "document_cells", "decision_changes", "probes",
  "rules", "group_changes", "rule_changes", "other_lines",
  "other_line_changes"
)

# "1 input", "2 inputs".
display_count <- function(n, noun) {
  sprintf("%d %s%s", n, noun, if (n == 1L) "" else "s")
}

# The rows of `x`'s table `table`, counted, or that the caller took the table
# out (`x$robots <- NULL`, to save a result without its bodies).
display_rows <- function(x, table, noun) {
  n <- nrow(x[[table]])
  if (is.null(n)) {
    return(sprintf("no $%s table", table))
  }
  display_count(n, noun)
}

# Is `frame` a table, with rows?
display_has_rows <- function(frame) isTRUE(nrow(frame) > 0L)

# "ok 3, timeout 1", in order of first occurrence.
display_tally <- function(codes) {
  counts <- table(factor(codes, levels = unique(codes), exclude = NULL),
                  useNA = "ifany")
  paste(names(counts), counts, collapse = ", ")
}

# Up to ten rows of a frame whose columns are all safe to show.
display_preview <- function(frame) {
  n <- nrow(frame)
  show_n <- min(n, 10L)
  print(frame[seq_len(show_n), , drop = FALSE], row.names = FALSE)
  if (n > show_n) {
    cat(sprintf("  ... and %s\n", display_count(n - show_n, "more row")))
  }
}

# The last lines of every display: where the omitted values are. The tables a
# `destination_robots = TRUE` call adds are named when `x` has them. A table
# with stored bodies would print each of them whole, so a second line says how
# to print one without.
display_hint <- function(x, ...) {
  tables <- intersect(c(..., display_destination_tables), names(x))
  if (length(tables) == 0L) {
    return(invisible(NULL))
  }
  cat("URLs and other input text are not shown; see ",
      paste0("$", tables, collapse = ", "), "\n", sep = "")
  bodies <- tables[vapply(x[tables], function(table) {
    sum(lengths(table[["body"]])) > 0L
  }, NA)]
  if (length(bodies) > 0L) {
    cat("To print ", paste0("$", bodies, collapse = " or "),
        " without the files: ",
        sprintf("x$%1$s[names(x$%1$s) != \"body\"]\n", bodies[[1L]]), sep = "")
  }
}

display_header <- function(x) {
  cat(format(x), "\n", sep = "")
}

# str() shows the header line alone, indented as str() indents a value.
display_str <- function(object) {
  cat(" ", format(object), "\n", sep = "")
}

#' @rdname robots_display
#' @export
format.robots_fetches <- function(x, ...) {
  sprintf("<robots_fetches>: %s, %s",
          display_rows(x, "map", "input"),
          display_rows(x, "robots", "source"))
}

#' @rdname robots_display
#' @export
format.robots_decisions <- function(x, ...) {
  sprintf("<robots_decisions>: %s, %s",
          display_rows(x, "results", "result"),
          display_rows(x, "robots", "source"))
}

#' @rdname robots_display
#' @export
format.robots_engine_decisions_v1 <- function(x, ...) {
  sprintf("<robots_engine_decisions_v1 [%s]>: %s, %s",
          attr(x, "schema_revision"),
          display_rows(x, "results", "result"),
          display_rows(x, "evidence", "evidence source"))
}

#' @rdname robots_display
#' @export
format.robots_fetch_comparison <- function(x, ...) {
  sprintf("<robots_fetch_comparison>: %s of %s, %d of %d requests",
          display_rows(x, "observations", "observation"),
          display_count(length(unique(x$observations$variant_id)), "variant"),
          attr(x, "requests_made"), attr(x, "max_requests"))
}

#' @rdname robots_display
#' @export
format.robots_validations <- function(x, ...) {
  sprintf("<robots_validations>: %s, %s",
          display_rows(x, "documents", "document"),
          display_rows(x, "diagnostics", "diagnostic"))
}

#' @rdname robots_display
#' @export
format.robotstxtr_document_comparison <- function(x, ...) {
  sprintf(
    "<robotstxtr_document_comparison>: %s, %s, %s, %d of %d requests",
    display_rows(x, "documents", "document"),
    display_rows(x, "pairs", "pair"),
    display_rows(x, "readers", "reader"),
    attr(x, "requests_made"), attr(x, "max_requests")
  )
}

#' @rdname robots_display
#' @exportS3Method utils::str
str.robots_fetches <- function(object, ...) display_str(object)

#' @rdname robots_display
#' @exportS3Method utils::str
str.robots_decisions <- function(object, ...) display_str(object)

#' @rdname robots_display
#' @exportS3Method utils::str
str.robots_engine_decisions_v1 <- function(object, ...) display_str(object)

#' @rdname robots_display
#' @exportS3Method utils::str
str.robots_fetch_comparison <- function(object, ...) display_str(object)

#' @rdname robots_display
#' @exportS3Method utils::str
str.robots_validations <- function(object, ...) display_str(object)

#' @rdname robots_display
#' @exportS3Method utils::str
str.robotstxtr_document_comparison <- function(object, ...) {
  display_str(object)
}

#' @rdname robots_display
#' @export
print.robotstxtr_document_comparison <- function(x, ...) {
  display_header(x)
  if (!display_has_rows(x$documents)) {
    return(invisible(x))
  }
  cat("Document status: ", display_tally(x$documents$document_status), "\n",
      sep = "")
  if (display_has_rows(x$pairs)) {
    equal <- x$pairs$bytes_equal
    # Files' bytes are not compared; their decisions are in the tables (#135).
    cat(sprintf("Pairs by bytes: %d identical, %d different, %d not compared\n",
                sum(equal, na.rm = TRUE), sum(!equal, na.rm = TRUE),
                sum(is.na(equal))))
  }
  tables <- intersect(display_comparison_tables, names(x))
  if (length(tables) > 0L) {
    print(
      data.frame(table = tables, rows = vapply(x[tables], nrow, integer(1L))),
      row.names = FALSE, right = FALSE
    )
  }
  display_hint(x, "documents", "pairs")
  invisible(x)
}
