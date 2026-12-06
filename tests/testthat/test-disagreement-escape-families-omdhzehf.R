# Escape families in `disagreement_clients` (ROBO-omdhzehf; ADR 0002 section
# 7, ADR 0003 section 9; design/target-encoding-matrix.md, client survey).
# When raw bytes at or above 0x80, escaped upper case, alone separate the
# rfc3986 and whatwg forms, the text names the surveyed clients on each
# side, per component (path or query). A mixed difference, or input with a
# combining mark (Java writes NFC), keeps the neutral text.

ef_eval <- function(url, body, mode = "rfc3986", backend = "google",
                    token = "Googlebot", ...) {
  robots_evaluate_text_v1(
    body, url, token, backend, backend, url_normalization = mode, ...
  )$results
}

ef_neutral <- function(rfc3986, whatwg) {
  sprintf(
    paste0(
      "rfc3986 %s; whatwg %s: the forms differ in more than dot segments; ",
      "no client survey covers this"
    ),
    rfc3986, whatwg
  )
}

# The family strings, written out: a change to them is a change to the
# survey's reading and must move this pin.
ef_path <- c(
  rfc3986 = paste0(
    "raw bytes in the path, as no surveyed client sends them; ",
    "curl/libcurl escape them lower case"
  ),
  whatwg = paste0(
    "raw bytes in the path escaped upper case as in: wget 1.25, Go 1.27, ",
    "Java 21, Node 26 fetch, Chrome 157"
  )
)
ef_query <- c(
  rfc3986 = "raw bytes in the query as in: curl/libcurl, Go 1.27",
  whatwg = paste0(
    "raw bytes in the query escaped upper case as in: wget 1.25, Java 21, ",
    "Node 26 fetch, Chrome 157"
  )
)

ef_named <- function(rfc3986, whatwg, families) {
  sprintf(
    "rfc3986 %s (%s); whatwg %s (%s)",
    rfc3986, families[["rfc3986"]], whatwg, families[["whatwg"]]
  )
}

ef_both <- c(
  rfc3986 = paste(ef_path[["rfc3986"]], ef_query[["rfc3986"]], sep = "; "),
  whatwg = paste(ef_path[["whatwg"]], ef_query[["whatwg"]], sep = "; ")
)

ef_rule <- function(path) paste0("User-agent: *\nDisallow: ", path, "\n")

ef_latin <- "https://example.com/caf\xe9"
Encoding(ef_latin) <- "latin1"

ef_named_rows <- list(
  path = list(
    "https://example.com/café", ef_rule("/caf%C3%A9"), ef_path
  ),
  query = list(
    "https://example.com/p?q=café", ef_rule("/p?q=caf%C3%A9"), ef_query
  ),
  both = list(
    "https://example.com/café?q=é", ef_rule("/caf%C3%A9?q=%C3%A9"),
    ef_both
  ),
  latin1 = list(ef_latin, ef_rule("/caf%C3%A9"), ef_path)
)

test_that("the escape families are written as the survey reads", {
  expect_identical(
    url_escape_families_v1(), list(path = ef_path, query = ef_query)
  )
})

test_that("raw bytes alone name the families, per component, in both modes", {
  for (name in names(ef_named_rows)) {
    row <- ef_named_rows[[name]]
    for (mode in c("rfc3986", "whatwg")) {
      r <- ef_eval(row[[1]], row[[2]], mode)
      expect_true(r$preprocessing_disagreement, label = name)
      expect_identical(
        r$disagreement_clients, ef_named("allow", "disallow", row[[3]]),
        label = paste(name, mode)
      )
    }
  }
})

test_that("literal dots removed on both sides keep the neutral text", {
  # Python, Go and Java send literal dot segments unchanged (ADR 0002,
  # survey table), so they send neither form: raw-byte escaping does not
  # fully explain the difference. The first row is the one
  # test-url-preprocessing-bnvdmdjr.R pinned neutral before.
  # The third element names the backends on which both forms now agree, so
  # there is nothing to explain: Yandex writes the target's raw bytes as
  # %HH before matching, and Bing and Yandex never match the raw /café/b
  # rule (ROBO-spssfbdo).
  rows <- list(
    list("https://example.com/café/a/../b", ef_rule("/café/b"),
         c("bing", "yandex")),
    list("https://example.com/a/../p?q=café", ef_rule("/p?q=caf%C3%A9"),
         "yandex"),
    list("https://example.com/./café", ef_rule("/caf%C3%A9"), "yandex")
  )
  token <- c(google = "Googlebot", bing = "bingbot", yandex = "Yandex")
  for (row in rows) {
    for (backend in names(token)) {
      for (mode in c("rfc3986", "whatwg")) {
        r <- ef_eval(row[[1]], row[[2]], mode, backend, token[[backend]])
        label <- paste(row[[1]], backend, mode)
        if (backend %in% row[[3]]) {
          expect_false(r$preprocessing_disagreement, label = label)
          expect_identical(r$disagreement_clients, NA_character_,
                           label = label)
          next
        }
        expect_true(r$preprocessing_disagreement, label = label)
        sides <- c(r$url_decision,
                   setdiff(c("allow", "disallow"), r$url_decision))
        if (mode == "whatwg") sides <- rev(sides)
        expect_identical(
          r$disagreement_clients, ef_neutral(sides[[1]], sides[[2]]),
          label = label
        )
      }
    }
  }
})

test_that("a mixed difference or a combining mark stays neutral", {
  rows <- list(
    # Combining mark (matrix row c1): Java writes NFC, so the bytes do not
    # say what Java sends.
    list("https://example.com/c/café", ef_rule("/c/cafe%CC%81")),
    list("https://example.com/p?q=café", ef_rule("/p?q=cafe%CC%81")),
    # A raw byte that survives next to an encoded dot segment.
    list("https://example.com/café/a/%2e%2e/x", ef_rule("/caf%C3%A9/x")),
    # A raw space, a quote in the query, a backslash.
    list("https://example.com/café x", ef_rule("/caf%C3%A9%20x")),
    list("https://example.com/p?q=café'", ef_rule("/p?q=caf%C3%A9%27")),
    list("https://example.com/café\\x", ef_rule("/caf%C3%A9/x")),
    # An IDN host: whatwg punycodes it, so the leads differ.
    list("http://bücher.de/café", ef_rule("/caf%C3%A9"))
  )
  for (row in rows) {
    for (mode in c("rfc3986", "whatwg")) {
      r <- ef_eval(row[[1]], row[[2]], mode)
      expect_true(r$preprocessing_disagreement, label = row[[1]])
      expect_identical(
        r$disagreement_clients, ef_neutral("allow", "disallow"),
        label = paste(row[[1]], mode)
      )
    }
  }
})

test_that("encoded dots that remove the raw byte keep the dot families", {
  r <- ef_eval("https://example.com/café/%2e%2e/x", ef_rule("/x"))
  expect_identical(
    r$disagreement_clients,
    sprintf(
      paste0(
        "rfc3986 allow (dot segments as in: %s); ",
        "whatwg disallow (dot segments as in: %s)"
      ),
      url_client_families_v1()[["rfc3986"]],
      url_client_families_v1()[["whatwg"]]
    )
  )
})

test_that("edge inputs are never named", {
  # Invalid UTF-8, unmarked: rurl cannot parse it.
  r <- ef_eval("https://example.com/caf\xe9", ef_rule("/caf%E9"))
  expect_identical(
    r$disagreement_clients,
    "rfc3986 allow; whatwg cannot parse the URL; no client survey covers this"
  )
  # The predicate itself refuses invalid UTF-8 and a lone combining mark.
  expect_identical(
    url_high_bytes_only_v1("https://example.com/caf\xe9",
                           "https://example.com/caf%E9"),
    NA_character_
  )
  expect_identical(
    url_high_bytes_only_v1("https://example.com/́",
                           "https://example.com/%CC%81"),
    NA_character_
  )
  expect_identical(
    url_high_bytes_only_v1("https://example.com/café",
                           "https://example.com/caf%C3%A9"),
    "path"
  )
  r <- ef_eval(c(NA_character_, ""), ef_rule("/"))
  expect_identical(r$preprocessing_disagreement, c(FALSE, FALSE))
  expect_identical(r$disagreement_clients, rep(NA_character_, 2L))
  # Over the cap under rfc3986: not compared, as before.
  long <- paste0("https://example.com/café?q=", strrep("a", 2048L))
  r <- ef_eval(long, ef_rule("/caf%C3%A9"))
  expect_identical(r$preprocessing_disagreement, NA)
  expect_identical(
    r$disagreement_clients, "not compared: URL longer than 2048 bytes"
  )
})

test_that("none and a custom recipe with escape_high_bytes stay NA", {
  url <- "https://example.com/café"
  body <- ef_rule("/caf%C3%A9")
  r <- ef_eval(url, body, "none")
  expect_identical(r$preprocessing_disagreement, NA)
  expect_identical(
    r$disagreement_clients, "not compared under url_normalization = \"none\""
  )
  r <- robots_evaluate_text_v1(
    body, url, "Googlebot", "google", "google",
    url_steps = "escape_high_bytes"
  )$results
  expect_identical(r$preprocessing_disagreement, NA)
  expect_identical(
    r$disagreement_clients, url_disagreement_not_available_custom_v1()
  )
})
