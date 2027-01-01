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
  for (part in names(together)) {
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
  # URLs of one shape whose queries fare differently (#251).
  part <- c("a", "b", "B", "b1", "x=1", "x=2", "a=", "b=:", "b=%3a", "b=_",
            "x=/", "a=c;d", "x=%c3%a9")
  urls <- c(urls, unique(paste0(
    sample(c("https://a.test/a%24/?", "/b/c?", "/b?", "https://a.test?", "q?"),
           3000L, TRUE),
    vapply(sample(1:3, 3000L, TRUE), function(k) {
      paste(sample(part, k, TRUE), collapse = "&")
    }, ""),
    sample(c("", "#", "#?b&a"), 3000L, TRUE)
  )))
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

test_that("an AI reader reads a long URL alone (#202)", {
  limit <- url_disagreement_max_bytes_v1()
  long <- function(bytes, lead = "https://a.test/", unit = "a.") {
    left <- bytes - nchar(lead, "bytes")
    paste0(lead, strrep(unit, left %/% nchar(unit, "bytes")),
           strrep("a", left %% nchar(unit, "bytes")))
  }
  # The limit counts bytes: a URL of accents has fewer characters than that.
  accents <- "\u00e9"
  at <- c(long(limit), long(limit, unit = accents))
  over <- c(long(limit + 1), long(limit + 1, unit = accents),
            iconv(long(3 * limit, unit = accents), "UTF-8", "latin1"))
  expect_identical(nchar(at, "bytes"), rep(limit, 2L))
  expect_identical(nchar(over[1:2], "bytes"), rep(limit + 1L, 2L))
  expect_lt(nchar(over[[2L]]), limit)

  read <- agent_matcher_url_v1
  seen <- new.env()
  local_mocked_bindings(agent_matcher_url_v1 = function(url, ...) {
    seen$url <- c(seen$url, url)
    read(url, ...)
  })
  agent_matcher_urls_v1(c(at, over[1:2]), "claude")
  # The long ones as they are, and the shapes of the others.
  want <- c(over[1:2], agent_url_shapes_v1(at))
  expect_setequal(seen$url, want)
  expect_length(seen$url, 4L)
  expect_identical(Encoding(seen$url[match(want, seen$url)]), Encoding(want))

  # Long and short ones in one call, each at its own place.
  slash <- paste0(c(at, over), "/")
  parent_path <- "/../%c3"
  urls <- c(over, "https://a.test/b/", NA, slash, "", at, "/a/../b",
            paste0(over, parent_path), "https://a.test/c/")
  set.seed(202)
  for (reader in agent_preset_ids_v1()) {
    for (order in list(seq_along(urls), sample(length(urls)))) {
      row <- urls[order]
      row <- row[!is.na(row) & nzchar(row)]
      expect_as_alone(row, reader)
      expect_as_alone(row[nchar(row, "bytes") > limit], reader)
    }
    mixed <- agent_matcher_urls_v1(urls, reader)
    given <- which(!is.na(urls) & nzchar(urls))
    apart <- agent_matcher_urls_v1(urls[given], reader)
    expect_identical(mixed$url[given], apart$url)
    expect_identical(mixed$note[given], apart$note)
    expect_identical(mixed$url[-given], urls[-given])
    expect_identical(mixed$note[-given], c(NA_character_, NA_character_))
  }
})

test_that("a URL of 20 MB gives an AI reader no warning (#202)", {
  # PCRE counts its steps and gives up at ten million of them. Reading 20 MB
  # takes half a minute, so a stand-in does it: only the work around it counts.
  local_mocked_bindings(agent_matcher_url_v1 = function(url, ...) {
    list(url = url, note = NA_character_)
  })
  url <- paste0("https://a.test/", strrep("a.", 10000100L), "a")
  before <- options(warn = 2)
  on.exit(options(before), add = TRUE)
  got <- agent_matcher_urls_v1(url, "gemini")
  expect_true(identical(got$url, url))
  expect_identical(got$note, NA_character_)
})
