# Escape families in `disagreement_clients` (ADR 0002 section 7, ADR 0003
# section 9; design/target-encoding-matrix.md, client survey of
# 2026-11-23). When raw bytes at or above 0x80, escaped upper case, alone
# separate the rfc3986 and whatwg forms, the text names the surveyed
# clients on each side, per component (path or query). A mixed difference,
# or input with a combining mark (Java writes NFC), keeps the neutral text.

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

# The family strings, written out from the survey: a change to them is a
# change to the survey's reading and must move this pin.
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
# The dot-segment families of the same survey.
ef_dots <- c(
  rfc3986 = "wget 1.25, curl/libcurl < 8.13.0",
  whatwg = "Chrome 157, Node 26 fetch, curl/libcurl >= 8.13.0"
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
  # fully explain the difference. The third element names the backends on
  # which both forms agree, so there is nothing to explain: Yandex writes
  # the target's raw bytes as %HH before matching, and Bing and Yandex never
  # match the raw /café/b rule.
  #
  # Each row writes out, per backend, the decision under each mode: the
  # rfc3986 form misses the rule and the whatwg form matches it wherever the
  # forms disagree. These decisions are a characterization (read from the
  # code, which agrees with the escape families above); a backend whose two
  # decisions agree has no disagreement text.
  split <- c(rfc3986 = "allow", whatwg = "disallow")
  rows <- list(
    list(
      url = "https://example.com/café/a/../b", body = ef_rule("/café/b"),
      decisions = list(
        google = split,
        bing = c(rfc3986 = "allow", whatwg = "allow"),
        yandex = c(rfc3986 = "allow", whatwg = "allow")
      )
    ),
    list(
      url = "https://example.com/a/../p?q=café",
      body = ef_rule("/p?q=caf%C3%A9"),
      decisions = list(
        google = split, bing = split,
        yandex = c(rfc3986 = "disallow", whatwg = "disallow")
      )
    ),
    list(
      url = "https://example.com/./café", body = ef_rule("/caf%C3%A9"),
      decisions = list(
        google = split, bing = split,
        yandex = c(rfc3986 = "disallow", whatwg = "disallow")
      )
    )
  )
  token <- c(google = "Googlebot", bing = "bingbot", yandex = "Yandex")
  for (row in rows) {
    for (backend in names(token)) {
      decided <- row$decisions[[backend]]
      for (mode in c("rfc3986", "whatwg")) {
        r <- ef_eval(row$url, row$body, mode, backend, token[[backend]])
        label <- paste(row$url, backend, mode)
        expect_identical(r$url_decision, decided[[mode]], label = label)
        if (identical(decided[["rfc3986"]], decided[["whatwg"]])) {
          expect_false(r$preprocessing_disagreement, label = label)
          expect_identical(r$disagreement_clients, NA_character_,
                           label = label)
          next
        }
        expect_true(r$preprocessing_disagreement, label = label)
        expect_identical(
          r$disagreement_clients,
          ef_neutral(decided[["rfc3986"]], decided[["whatwg"]]),
          label = label
        )
      }
    }
  }
})

test_that("a mixed difference or a combining mark stays neutral", {
  rows <- list(
    # A combining mark: Java writes NFC, so the bytes do not say what Java
    # sends.
    list("https://example.com/c/café", ef_rule("/c/cafe%CC%81")),
    list("https://example.com/p?q=café", ef_rule("/p?q=cafe%CC%81")),
    # A raw byte that survives next to an encoded dot segment.
    list("https://example.com/café/a/%2e%2e/x",
         ef_rule("/caf%C3%A9/x")),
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
      ef_dots[["rfc3986"]], ef_dots[["whatwg"]]
    )
  )
})

test_that("edge inputs are never named", {
  # Invalid UTF-8, unmarked: whatwg cannot parse it.
  r <- ef_eval("https://example.com/caf\xe9", ef_rule("/caf%E9"))
  expect_identical(
    r$disagreement_clients,
    "rfc3986 allow; whatwg cannot parse the URL; no client survey covers this"
  )
  # A lone combining mark is never named either: it keeps the neutral text.
  # The disagreement and its decisions are a characterization (read from
  # the code); the survey only says a combining mark is never named.
  r <- ef_eval("https://example.com/́", ef_rule("/%CC%81"))
  expect_true(r$preprocessing_disagreement)
  expect_identical(r$disagreement_clients, ef_neutral("allow", "disallow"))
  r <- ef_eval(c(NA_character_, ""), ef_rule("/"))
  expect_identical(r$preprocessing_disagreement, c(FALSE, FALSE))
  expect_identical(r$disagreement_clients, rep(NA_character_, 2L))
  # Over the 2048-byte cap under rfc3986: not compared.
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
    r$disagreement_clients,
    paste0(
      "not available: the url_steps recipe is neither the rfc3986 nor the ",
      "whatwg reading"
    )
  )
})
