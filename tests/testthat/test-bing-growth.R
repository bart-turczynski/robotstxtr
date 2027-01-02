# The memory a call needs stays small, whatever lines the file holds (#129).

skip_on_cran()

# One of the process's memory figures, in MB (proc(5)).
status_mb <- function(key) {
  line <- grep(paste0("^", key, ":"), readLines("/proc/self/status"),
               value = TRUE)
  as.numeric(gsub("[^0-9]", "", line)) / 1024
}

# Whether AddressSanitizer runs. It reserves terabytes of addresses at the
# start, and holds freed memory back, which counts as memory held (#161).
sanitized <- function() status_mb("VmSize") > 1024^2

# The most memory, in MB, that `f()` held above what was held before it.
peak_mb <- function(f) {
  gc()
  # Resets the peak to what is held now (proc(5)).
  cat("5\n", file = "/proc/self/clear_refs")
  before <- status_mb("VmRSS")
  f()
  status_mb("VmHWM") - before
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
  bodies$blank <- strrep("\n", 65536L)
  # Loads what a first call loads.
  evaluate("User-agent: x\n")
  robots_validate_text("User-agent: x\n")
  robots_inspect_user_agents("User-agent: x\n", "bing")
  # The sanitizer still sees each call, but says nothing about its memory.
  most <- if (sanitized()) Inf else 100
  for (lines in names(bodies)) {
    expect_lt(peak_mb(function() evaluate(bodies[[lines]])), most)
  }
  expect_lt(peak_mb(function() robots_validate_text(bodies$fields)), most)
  expect_lt(peak_mb(function() {
    robots_inspect_user_agents(bodies$fields, "bing")
  }), most)
})

test_that("inspecting crawler names needs memory in step with the file", {
  skip_if_not(file.access("/proc/self/clear_refs", 2L) == 0L,
              "Linux's /proc is not there")
  names <- paste0("bot", chartr("0123456789", "abcdefghij", seq_len(3000L)))
  many <- paste0(paste0("User-agent: ", names, "\n", collapse = ""),
                 "Crawl-delay: 1\n")
  long <- paste0("User-agent: ", strrep("a", 131072L), "\nDisallow: /\n")
  robots_inspect_user_agents("User-agent: x\n")
  # With memory that grows with the square, each of them needs over 230 MB.
  most <- if (sanitized()) Inf else 150
  expect_lt(peak_mb(function() robots_inspect_user_agents(many)), most)
  expect_lt(peak_mb(function() robots_inspect_user_agents(long)), most)
})
