# Two results of robotstxtr 0.3.1, stored for the test of #146 in
# tests/testthat/test-engine-contract.R: one of robots_evaluate_text_v1() and
# one of robots_evaluate_url_v1().
#
# Run with robotstxtr 0.3.1 installed and python3 on the path, from the
# package's root:
#   Rscript data-raw/engine-results-0.3.1.R \
#     tests/testthat/fixtures/engine-results-0.3.1.rds
# The URLs are of two servers on 127.0.0.1: one has a robots.txt, one has none.

stopifnot(utils::packageVersion("robotstxtr") == "0.3.1")
out <- commandArgs(TRUE)[[1L]]

body <- "User-agent: *\nDisallow: /private\n"
site <- tempfile("site")
empty <- tempfile("empty")
dir.create(site)
dir.create(empty)
writeBin(charToRaw(body), file.path(site, "robots.txt"))
# Starts a server in the background and returns its process ID.
serve <- function(port, folder) {
  as.integer(system(sprintf(
    paste("python3 -m http.server %d --bind 127.0.0.1 --directory %s",
          ">/dev/null 2>&1 & echo $!"), port, shQuote(folder)
  ), intern = TRUE))
}
servers <- c(serve(8765L, site), serve(8766L, empty))
Sys.sleep(3)

evaluate <- list(
  text = robotstxtr::robots_evaluate_text_v1(
    body, c("https://a.test/", "https://a.test/private", ""), "ExampleBot",
    "google", "google"
  ),
  url = robotstxtr::robots_evaluate_url_v1(
    c("http://127.0.0.1:8765/private", "http://127.0.0.1:8765/",
      "http://127.0.0.1:8766/private", "not a URL"),
    "ExampleBot", "google", "google", ssrf_guard = FALSE
  )
)
tools::pskill(servers)
print(evaluate$url$results[c("url_decision", "reason")])
saveRDS(evaluate, out, version = 2)
