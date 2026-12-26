# The caller's time limit (setTimeLimit(), R.utils::withTimeout()) is about the
# call and not about what one step of it read, so no handler may take it for a
# URL that cannot be parsed or a file that cannot be opened (#122).

# Whether `cnd` is R's own error for a time limit that ran out. R gives it no
# class, and R.utils::withTimeout() knows it by its text, so the text has to
# stay.
is_time_limit <- function(cnd) {
  if (!identical(class(cnd), c("simpleError", "error", "condition"))) {
    return(FALSE)
  }
  limits <- c(
    "reached elapsed time limit",
    "reached session elapsed time limit",
    "reached CPU time limit",
    "reached session CPU time limit"
  )
  conditionMessage(cnd) %in% gettext(limits, domain = "R")
}

# The value of `expr`, or what `handle` makes of the error that ended it. The
# one way here to catch every error: a time limit goes on as R gave it. A test
# (test-time-limits.R) finds a handler that catches every error without this.
catch_error <- function(expr, handle) {
  tryCatch(expr, error = function(cnd) {
    if (is_time_limit(cnd)) {
      stop(cnd)
    }
    handle(cnd)
  })
}
