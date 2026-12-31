# agent_matcher_urls_v1() reads one URL of each shape (agent_url_shapes_v1())
# and gives the others the same note. agent_matcher_url_v1(), one URL at a time,
# says what is right.

skip_on_cran()

each_alone <- function(url, reader) {
  steps <- agent_preset_url_steps_v1(reader)
  lapply(url, agent_matcher_url_v1, reader, steps)
}

expect_as_alone <- function(url, reader) {
  together <- agent_matcher_urls_v1(url, reader)
  alone <- each_alone(url, reader)
  for (part in names(alone[[1L]])) {
    got <- together[[part]]
    want <- vapply(alone, function(row) {
      if (is.null(row[[part]])) NA_character_ else row[[part]]
    }, "")
    expect_identical(got, want, info = paste(reader, part))
    expect_identical(Encoding(got), Encoding(want), info = reader)
  }
}

test_that("an AI reader reads URLs together as it reads each alone (#202)", {
  set.seed(202)
  piece <- c(
    "a", "b7", "Z", "f", "e", "/", "/", "/", "/", ".", "..", "-", "_", "~", "%",
    "%4", "%c3", "%C3", "%41", "%2e", "%2E", "%2F", "%2f", "%24", "%3B", "%2B",
    "%%33", "+", ";", "?", "#", "=", "&", "@", ":", " ", "\"", "|", "[", "]",
    "\\", "\t", "\n", "\u00e9", "\u6771", "\u0301", "\177", "'", "$", "*"
  )
  lead <- c("https://a.test/", "https://a.test", "HTTP://u@h.c:81/", "http://",
            "//", "/", "", "a:", "x/", "https://[::1]/")
  tail <- vapply(sample(0:9, 5000L, TRUE), function(k) {
    paste(sample(piece, k, TRUE), collapse = "")
  }, "")
  urls <- paste0(sample(lead, 5000L, TRUE), tail)
  latin <- iconv("https://a.test/caf\u00e9/", "UTF-8", "latin1")
  urls <- unique(c(urls[nzchar(urls)], "https://a.test/\xff/", latin,
                   "https://a.test/caf\u00e9/"))
  for (reader in agent_preset_ids_v1()) {
    expect_as_alone(urls, reader)
  }
  # A latin1 character and the same one in UTF-8 have a note each.
  expect_as_alone(c(latin, "https://a.test/caf\u00e9/"), "claude")
})

test_that("a shape keeps what the steps and the notes look at (#202)", {
  shapes <- c(
    "https://Www.a-b.test/a/b.c/d-e_f" = "a://a/a",
    "https://a.test" = "a://a",
    "https://a.test/" = "a://a/",
    "https://a.test/a/b/" = "a://a/a/",
    "https://a.test/a/../b//c/." = "a://a/a/../a//a/.",
    "https://a.test/%c3%A9b%4z%" = "a://a/%c3%A9a%a%",
    "https://a.test/a?b=1.5&c=/d/e#f/g" = "a://a/a?a=a.a&a=/a/a#a/a",
    "/a/b" = "/a",
    "https://u@a.test:81/a" = "a://a@a:a/a"
  )
  expect_identical(agent_url_shapes_v1(names(shapes)), unname(shapes))
})

test_that("an AI reader looks once at URLs of one shape (#202)", {
  calls <- new.env()
  calls$urls <- 0L
  read <- agent_matcher_url_v1
  local_mocked_bindings(agent_matcher_url_v1 = function(...) {
    calls$urls <- calls$urls + 1L
    read(...)
  })
  urls <- c(sprintf("https://a%d.test/b/c-%d.html", 1:50, 1:50),
            sprintf("https://a.test/%d/", 1:50), NA, "")
  got <- agent_matcher_urls_v1(urls, "claude")
  expect_identical(calls$urls, 2L)
  expect_identical(got$url, sub("/$", "", urls))
  expect_identical(
    got$note, c(rep(c(NA, "trailing / removed"), each = 50L), NA, NA)
  )
  none <- agent_matcher_urls_v1(c(NA, ""), "claude")
  expect_identical(none$url, c(NA, ""))
  expect_identical(agent_matcher_urls_v1(character(), "claude")$url,
                   character())
})
