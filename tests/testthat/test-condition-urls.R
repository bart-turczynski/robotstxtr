# No warning, error or display repeats a whole URL (#83, #140). R or a library
# may have something to say about each URL below.

skip_on_cran()

remarked_urls <- function() {
  latin <- "http://user:s3cret@a.test/caf\xe9?token=t0k"
  c(
    # Bytes that are no UTF-8, with and without a mark.
    unmarked = latin,
    marked_utf8 = `Encoding<-`(latin, "UTF-8"),
    marked_latin1 = `Encoding<-`(latin, "latin1"),
    in_host = "http://user:s3cret@caf\xe9.test/?token=t0k",
    in_scheme = "ht\xe9tp://user:s3cret@a.test/?token=t0k",
    in_password = "http://user:s3cret\xe9@a.test/?token=t0k",
    cut_utf8 = "http://user:s3cret@a.test/\xe2\x82?token=t0k",
    # Hosts, ports and schemes that a parser refuses.
    idn = "http://user:s3cret@xn--\u00e9.test/?token=t0k",
    bad_punycode = "http://user:s3cret@xn--a.test/?token=t0k",
    bad_port = "http://user:s3cret@a.test:99999/?token=t0k",
    word_port = "http://user:s3cret@a.test:port/?token=t0k",
    ipv6 = "http://user:s3cret@[::1/?token=t0k",
    no_host = "http://user:s3cret@/?token=t0k",
    ftp = "ftp://user:s3cret@a.test/?token=t0k",
    no_scheme = "user:s3cret@a.test/?token=t0k",
    # Escapes, controls and separators.
    percent = "http://user:s3cret@a.test/%zz%?token=t0k",
    percent_host = "http://user:s3cret@%ff.test/?token=t0k",
    line_break = "http://user:s3cret@a.test/\n?token=t0k",
    backslash = "http://user:s3cret@a.test\\b/?token=t0k",
    format = "http://user:s3cret@a.test/%s%d?token=t0k",
    long = paste0("http://user:s3cret@a.test/", strrep("a/../", 3000L),
                  "?token=t0k"),
    plain = "https://user:s3cret@a.test/x?token=t0k"
  )
}

# Every condition `code` raises, as R would print it (its call included), and
# what its value prints, formats and shows in str(). A condition of a call the
# test itself wrote names a variable, not a URL.
said_by <- function(code) {
  said <- character()
  hear <- function(cnd) {
    heard <- c(conditionMessage(cnd), deparse(conditionCall(cnd)))
    said <<- c(said, heard) # nolint
  }
  value <- tryCatch(
    withCallingHandlers(
      code,
      warning = function(w) {
        hear(w)
        invokeRestart("muffleWarning")
      },
      message = function(m) {
        hear(m)
        invokeRestart("muffleMessage")
      }
    ),
    error = function(e) {
      hear(e)
      NULL
    }
  )
  shown <- if (!is.null(value) && is.list(value)) {
    utils::capture.output({
      print(value)
      cat(format(value))
      utils::str(value)
    })
  }
  list(said = said, shown = shown, value = value)
}

url_calls <- function() {
  body <- "User-agent: *\nDisallow: /x\n"
  list(
    robots_origin_key = function(url) robots_origin_key(url),
    robots_fetch = function(url) robots_fetch(url),
    robots_fetch_destination = function(url) {
      robots_fetch(url, safety_level = "crawler", destination_robots = TRUE)
    },
    allowed_by_robots_url = function(url) allowed_by_robots_url(url, "bot"),
    allowed_by_robots_text = function(url) {
      allowed_by_robots_text(body, url, "bot")
    },
    robots_validate_url = function(url) robots_validate_url(url),
    robots_evaluate_url_v1 = function(url) {
      robots_evaluate_url_v1(url, "bot", "google", "google")
    },
    evaluate_google = function(url) {
      robots_evaluate_text_v1(body, url, "bot", "google", "google",
                              url_normalization = "whatwg")
    },
    evaluate_none = function(url) {
      robots_evaluate_text_v1(body, url, "bot", "google", "google",
                              url_normalization = "none")
    },
    evaluate_yandex = function(url) {
      robots_evaluate_text_v1(body, url, "bot", "yandex", "yandex")
    },
    evaluate_bing = function(url) {
      robots_evaluate_text_v1(body, url, "bot", "bing", "bing")
    },
    evaluate_rfc9309 = function(url) {
      robots_evaluate_text_v1(body, url, "bot", "rfc9309", "rfc9309")
    },
    evaluate_chatgpt = function(url) {
      robots_evaluate_text_v1(body, url, "ChatGPT-User", reader = "chatgpt")
    },
    evaluate_claude = function(url) {
      robots_evaluate_text_v1(body, url, "Claude-User", reader = "claude")
    },
    robots_compare_documents = function(url) {
      robots_compare_documents(
        data.frame(document_id = c("a", "b"), text = c(body, ""), order = 1:2),
        "bot", readers = "google", urls = url
      )
    },
    compare_document_url = function(url) {
      robots_compare_documents(
        data.frame(document_id = c("a", "b"), url = url, order = 1:2), "bot",
        readers = "google", max_requests = 4
      )
    },
    robots_compare_fetches = function(url) {
      robots_compare_fetches(
        data.frame(url = url, label = c("a", "b"),
                   fetch_user_agent = c("a", "b")),
        max_requests = 40
      )
    }
  )
}

test_that("no warning, error or display repeats a URL", {
  outcomes <- list(
    function(req) fake_page("User-agent: *\nDisallow: /x\n")(req),
    function(req) fake_failure("timeout")
  )
  urls <- remarked_urls()
  calls <- url_calls()
  repeated <- character()
  for (k in seq_along(outcomes)) {
    local({
      local_fake_ssrfr(outcomes[[k]])
      for (name in names(calls)) {
        for (kind in names(urls)) {
          heard <- said_by(calls[[name]](urls[[kind]]))
          text <- c(heard$said, heard$shown)
          if (any(grepl("s3cret|t0k", text, useBytes = TRUE))) {
            at <- paste(name, kind)
            repeated <<- c(repeated, at) # nolint: undesirable_operator_linter.
          }
        }
      }
    })
  }
  expect_identical(unique(repeated), character())
})

test_that("a URL that is not valid text gives its row and no warning", {
  url <- "http://user:s3cret@a.test/caf\xe9?token=t0k"
  local_no_fetch()
  for (name in c("robots_fetch", "allowed_by_robots_url",
                 "robots_validate_url", "robots_evaluate_url_v1",
                 "robots_origin_key")) {
    heard <- said_by(url_calls()[[name]](url))
    expect_identical(heard$said, character(), label = name)
    value <- heard$value
    if (name == "robots_origin_key") {
      expect_identical(value, NA_character_)
      next
    }
    row <- if (name == "robots_fetch" || is.null(value$results)) value$map else
      value$results
    expect_identical(nrow(row), 1L, label = name)
    outcome <- c(row$fetch_outcome, row$reason, row$decision_source,
                 row$diagnosis)
    expect_true(any(grepl("input", outcome, fixed = TRUE)), label = name)
  }
})

test_that("a URL that is not valid UTF-8 names no site in any locale", {
  # Two readings of the first two name two sites, and each is refused without
  # its last byte too.
  urls <- c("https://evil.test\\@good.test/\xff",
            "https://user;@good.test/private\xff",
            "https://a.test/caf\xe9", "https://caf\xe9.test/")
  refuse_all <- function(info) {
    for (url in urls) {
      expect_warning(key <- robots_origin_key(url), NA)
      expect_identical(key, NA_character_, info = info)
    }
    expect_identical(robots_origin_key(c(
      "https://evil.test\\@good.test/", "https://user;@good.test/private",
      "https://a.test/caf\u00e9"
    )), c(NA, NA, "https://a.test/robots.txt"), info = info)
  }
  refuse_all("session")
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  Sys.setlocale("LC_CTYPE", "C")
  refuse_all("C")
})
