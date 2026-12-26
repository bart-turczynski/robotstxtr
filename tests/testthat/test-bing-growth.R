# The memory a call needs stays small, whatever lines the file holds (#129).

# The most memory, in MB, that `f()` held above what was held before it.
peak_mb <- function(f) {
  status <- function(key) {
    line <- grep(paste0("^", key, ":"), readLines("/proc/self/status"),
                 value = TRUE)
    as.numeric(gsub("[^0-9]", "", line)) / 1024
  }
  gc()
  # Resets the peak to what is held now (proc(5)).
  cat("5\n", file = "/proc/self/clear_refs")
  before <- status("VmRSS")
  f()
  status("VmHWM") - before
}

test_that("a file of 64 KB needs little memory on Bing", {
  skip_if_not(file.access("/proc/self/clear_refs", 2L) == 0L,
              "Linux's /proc is not there")
  half <- function(unit) strrep(unit, 32768L %/% nchar(unit))
  bodies <- lapply(c(fields = "Crawl-delay:1\n", sitemaps = "Sitemap:/a\n",
                     rules = "Disallow:/a\n"), function(unit) {
    paste0(half("User-agent:x\n"), half(unit))
  })
  evaluate <- function(body) {
    robots_evaluate_text_v1(body, "https://example.com/a", "bingbot",
                            reader = "bing")
  }
  # Loads what a first call loads.
  evaluate("User-agent: x\n")
  robots_validate_text("User-agent: x\n")
  robots_inspect_user_agents("User-agent: x\n", "bing")
  for (lines in names(bodies)) {
    expect_lt(peak_mb(function() evaluate(bodies[[lines]])), 100)
  }
  expect_lt(peak_mb(function() robots_validate_text(bodies$fields)), 100)
  expect_lt(peak_mb(function() {
    robots_inspect_user_agents(bodies$fields, "bing")
  }), 100)
})
