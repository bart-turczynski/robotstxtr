# Escape families in `disagreement_clients` (ROBO-omdhzehf; ADR 0002 section
# 7, ADR 0003 section 9; design/target-encoding-matrix.md, client survey).
# These pins describe the text before the escape families: every row whose
# two forms differ through raw bytes is neutral.

ef_eval <- function(url, body, mode = "rfc3986", backend = "google",
                    token = "Googlebot") {
  robots_evaluate_text_v1(
    body, url, token, backend, backend, url_normalization = mode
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

ef_rule <- function(path) paste0("User-agent: *\nDisallow: ", path, "\n")

# Rows the escape families will name: a raw byte in the path, in the query,
# in both, and a latin1 twin of the path row.
ef_latin <- "https://example.com/caf\xe9"
Encoding(ef_latin) <- "latin1"
ef_named_rows <- list(
  path = list("https://example.com/café", ef_rule("/caf%C3%A9")),
  query = list("https://example.com/p?q=café", ef_rule("/p?q=caf%C3%A9")),
  both = list(
    "https://example.com/café?q=é", ef_rule("/caf%C3%A9?q=%C3%A9")
  ),
  latin1 = list(ef_latin, ef_rule("/caf%C3%A9"))
)

test_that("raw-byte rows are neutral today, under rfc3986 and whatwg", {
  for (name in names(ef_named_rows)) {
    row <- ef_named_rows[[name]]
    for (mode in c("rfc3986", "whatwg")) {
      r <- ef_eval(row[[1]], row[[2]], mode)
      expect_true(r$preprocessing_disagreement, label = name)
      expect_identical(
        r$disagreement_clients, ef_neutral("allow", "disallow"), label = name
      )
    }
  }
})
