# ROBO-bejtpxhh: no source says how Bing or Yandex read a NUL
# (design/robotstxtbing-v2-spec.md section 9.1 calls the Bing backend's
# NUL-as-payload project behavior; inst/yandex-corpus has no NUL case), so
# every message and help entry that says what happens past a NUL names the
# package's Bing and Yandex matchers, not the engines (ROBO-xvbrlqln).
# Only bytes can carry a NUL (an R string cannot), so each body is raw.

nc_bytes <- function(...) {
  unlist(lapply(list(...), function(part) {
    if (is.character(part)) charToRaw(part) else as.raw(part)
  }), use.names = FALSE)
}

nc_rows <- function(bytes) robots_validate_text(bytes)$diagnostics

# Bodies that reach every message making a claim past a NUL, and the edges
# that make none. Each carries the rows it gives, as code:severity.
nc_cases <- list(
  cut = list(
    nc_bytes("User-agent: *\nDisallow: /private", 0, "-drafts/\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning")
  ),
  utf8_past_nul = list(
    nc_bytes("User-agent: *\nDisallow: /x", 0, 0xff, "\n"),
    c("nul_byte:error", "invalid_utf8:error", "rule_cut_by_nul:warning")
  ),
  utf8_comment_past_nul = list(
    nc_bytes("User-agent: *\nDisallow: /a", 0, "# ", 0xff, "\n"),
    c("nul_byte:error", "invalid_utf8_comment:warning",
      "rule_cut_by_nul:warning")
  ),
  percent_cut = list(
    nc_bytes("User-agent: *\nDisallow: /a%zz", 0, "b\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning",
      "rule_invalid_percent_escape:warning")
  ),
  percent_open_cut = list(
    nc_bytes("User-agent: *\nDisallow: /a%", 0, "b\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning",
      "rule_invalid_percent_escape:warning")
  ),
  nul_at_value_end = list(
    nc_bytes("User-agent: *\nDisallow: /a", 0, "\n"),
    c("nul_byte:error", "rule_cut_by_nul:warning")
  ),
  nul_in_comment = list(
    nc_bytes("User-agent: *\nDisallow: /a #x", 0, "y\n"),
    "nul_byte:error"
  ),
  nul_after_colon = list(
    nc_bytes("User-agent: *\nDisallow:", 0, "/a\n"),
    c("nul_byte:error", "empty_rule_value:warning")
  ),
  nul_splits_sequence = list(
    nc_bytes("User-agent: *\nDisallow: /", 0xc3, 0, 0xa9, "\n"),
    c("nul_byte:error", "invalid_utf8:error", "rule_cut_by_nul:warning")
  ),
  nul_past_buffer = list(
    nc_bytes("User-agent: *\nDisallow: /", strrep("a", 17000L), 0, "zz\n"),
    c("nul_byte:error", "line_too_long:error")
  )
)

test_that("each NUL body gives the same codes and severities", {
  for (name in names(nc_cases)) {
    d <- nc_rows(nc_cases[[name]][[1L]])
    expect_identical(paste0(d$code, ":", d$severity), nc_cases[[name]][[2L]],
                     label = name)
    expect_true(all(d$line == 2L), label = name)
  }
})
