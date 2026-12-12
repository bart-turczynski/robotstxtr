# Body sniffing contracts: compressed bodies (gzip/zlib/zstd), UTF-16/UTF-32
# BOM and heuristic identification, and HTML/XML/JSON body kinds.
# Canonical diagnostic message snapshots for compressed_body, html_body,
# xml_body, json_body and utf16_or_utf32_encoding are owned by
# test-validator-lexical-rules.R; this file asserts detection rules, windows,
# precedence and fetch integration without duplicating snapshots.

bs_utf16le <- function(text) {
  bytes <- charToRaw(text)
  as.raw(as.vector(rbind(bytes, rep(as.raw(0x00), length(bytes)))))
}

bs_utf16be <- function(text) {
  bytes <- charToRaw(text)
  as.raw(as.vector(rbind(rep(as.raw(0x00), length(bytes)), bytes)))
}

bs_utf32le <- function(text) {
  bytes <- charToRaw(text)
  z <- rep(as.raw(0x00), length(bytes))
  as.raw(as.vector(rbind(bytes, z, z, z)))
}

bs_gzip_body <- function() {
  # Write a genuine RFC 1952 gzip stream (memCompress("gzip") writes zlib).
  tf <- tempfile(fileext = ".gz")
  on.exit(unlink(tf), add = TRUE)
  con <- gzfile(tf, open = "wb")
  writeBin(charToRaw("User-agent: *\nDisallow: /private\n"), con)
  close(con)
  readBin(tf, "raw", file.info(tf)$size)
}

bs_zstd_body <- function() {
  c(edge_hex_bytes("28 b5 2f fd"), as.raw(rep(0x00, 16L)))
}

# --- Compressed bodies (gzip / zlib / zstd) ---------------------------------

test_that("gzip, zlib and zstd signatures each emit only compressed_body", {
  gz <- bs_gzip_body()
  # memCompress(type = "gzip") produces an RFC 1950 zlib stream (78 9c).
  zl <- memCompress(
    charToRaw("User-agent: *\nDisallow: /private\n"), type = "gzip"
  )
  zs <- bs_zstd_body()

  for (item in list(
    list(bytes = gz, label = "gzip"),
    list(bytes = zl, label = "zlib"),
    list(bytes = zs, label = "Zstandard")
  )) {
    v <- robots_validate_text(item$bytes)
    expect_identical(v$diagnostics$code, "compressed_body", info = item$label)
    expect_identical(v$diagnostics$severity, "error", info = item$label)
    expect_match(
      v$diagnostics$message, item$label, fixed = TRUE, info = item$label
    )
    expect_identical(
      v$documents$byte_size, length(item$bytes), info = item$label
    )
    expect_identical(v$documents$recognized_directives, 0L, info = item$label)
  }
})

test_that("text like zlib, short signatures and split UTF-8 stay text", {
  for (b in list(
    as.raw(0x1f), edge_hex_bytes("28 b5 2f"), charToRaw("x: 1\n")
  )) {
    v <- robots_validate_text(b)
    expect_false("compressed_body" %in% v$diagnostics$code)
  }

  # A valid UTF-8 character split at the end of a cut body is still text.
  split_utf8 <- c(charToRaw("User-agent: *\nDisallow: /caf"), as.raw(0xc3))
  v_split <- robots_validate_text(split_utf8)
  expect_false("compressed_body" %in% v_split$diagnostics$code)
})

test_that("Content-Encoding is recorded on fetches and NA when absent", {
  local_fake_ssrfr(function(req) {
    fake_response(
      200L, url = req$url,
      headers = list("Content-Encoding" = "gzip"),
      body = charToRaw("User-agent: *\nDisallow: /\n")
    )
  })
  f <- robots_fetch("http://example.test/x")
  expect_identical(f$robots$content_encoding, "gzip")

  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = charToRaw("User-agent: *\n"))
  })
  expect_identical(
    robots_fetch("http://example.test/x")$robots$content_encoding, NA_character_
  )
})

test_that("loopback gzip with header is decoded; raw gzip bytes are flagged", {
  gz_bytes <- bs_gzip_body()
  srv_dec <- local_wire_server(list(
    "/robots.txt" = list(
      status = 200L,
      headers = list(
        "Content-Type" = "text/plain", "Content-Encoding" = "gzip"
      ),
      body = gz_bytes
    )
  ))
  srv_raw <- local_wire_server(list(
    "/robots.txt" = list(
      status = 200L,
      headers = list("Content-Type" = "text/plain"),
      body = gz_bytes
    )
  ))

  v_dec <- robots_validate_url(
    srv_dec$url("/x"), fetch_allow_ranges = wire_ranges
  )
  expect_false("compressed_body" %in% v_dec$diagnostics$code)
  expect_identical(v_dec$documents$disallow_directives, 1L)
  v_raw <- robots_validate_url(
    srv_raw$url("/x"), fetch_allow_ranges = wire_ranges
  )
  expect_identical(v_raw$diagnostics$code, "compressed_body")
})

# --- UTF-16 and UTF-32 identification ---------------------------------------

test_that("UTF-16/UTF-32 BOMs name encoding; UTF-32LE beats UTF-16LE", {
  cases <- list(
    list(
      b = c(edge_hex_bytes("ff fe"), bs_utf16le("User-agent: *\n")),
      enc = "utf-16le"
    ),
    list(
      b = c(edge_hex_bytes("fe ff"), bs_utf16be("User-agent: *\n")),
      enc = "utf-16be"
    ),
    list(
      b = c(edge_hex_bytes("ff fe 00 00"), bs_utf32le("User-agent: *\n")),
      enc = "utf-32le"
    ),
    list(
      b = c(edge_hex_bytes("00 00 fe ff"), rep(as.raw(0x00), 12L)),
      enc = "utf-32be"
    )
  )
  for (cs in cases) {
    v <- robots_validate_text(cs$b)
    expect_true(
      "utf16_or_utf32_encoding" %in% v$diagnostics$code, info = cs$enc
    )
    expect_identical(v$documents$encoding_signature, cs$enc, info = cs$enc)
    expect_identical(v$documents$encoding_signature_basis, "bom", info = cs$enc)
  }

  # UTF-8 BOM emits byte_order_mark only, never utf16_or_utf32_encoding.
  u8 <- c(
    edge_hex_bytes("ef bb bf"), charToRaw("User-agent: *\nDisallow: /x\n")
  )
  v8 <- robots_validate_text(u8)
  expect_true("byte_order_mark" %in% v8$diagnostics$code)
  expect_false("utf16_or_utf32_encoding" %in% v8$diagnostics$code)
  expect_identical(v8$documents$encoding_signature, "utf-8-bom")
})

test_that("BOM-less UTF-16/UTF-32 heuristic enforces length and exclusions", {
  # >= 8 ASCII code units in UTF-16LE, UTF-16BE, UTF-32LE are named.
  for (cs in list(
    list(b = bs_utf16le("User-agent: *\n"), enc = "utf-16le"),
    list(b = bs_utf16be("User-agent: *\n"), enc = "utf-16be"),
    list(b = bs_utf32le("User-agent: *\n"), enc = "utf-32le")
  )) {
    v <- robots_validate_text(cs$b)
    expect_identical(v$documents$encoding_signature, cs$enc, info = cs$enc)
    expect_identical(
      v$documents$encoding_signature_basis, "byte_pattern", info = cs$enc
    )
  }

  # Short (< 8 units), odd-length, NUL-cut rules, and plain UTF-8 are not named.
  short_u16 <- bs_utf16le("User")
  odd_u16 <- c(bs_utf16le("User-agent: *"), as.raw(0x0a))
  nul_rule <- c(
    charToRaw("User-agent: *\nDisallow: /a"), as.raw(0x00), charToRaw("b\n")
  )
  for (b in list(
    short_u16, odd_u16, nul_rule, charToRaw("User-agent: *\nDisallow: /x\n")
  )) {
    expect_identical(
      robots_validate_text(b)$documents$encoding_signature, NA_character_
    )
  }

  # Character input cannot contain NULs and names no wide encoding.
  expect_identical(
    robots_validate_text("User-agent: *\nDisallow: /x\n")$
      documents$encoding_signature,
    NA_character_
  )
})

# --- HTML, XML and JSON body kinds ------------------------------------------

test_that("HTML, XML and JSON bodies emit one kind in html > xml > json", {
  html_doc <- "<!DOCTYPE html>\n<html><body>404 Not Found</body></html>\n"
  xml_doc <- "<?xml version=\"1.0\"?>\n<Error><Code>Denied</Code></Error>\n"
  json_doc <- "{\"error\": \"not found\", \"status\": 404}\n"
  json_arr <- "[{\"user_agent\": \"*\"}]\n"

  expect_true("html_body" %in% robots_validate_text(html_doc)$diagnostics$code)
  expect_true("xml_body" %in% robots_validate_text(xml_doc)$diagnostics$code)
  expect_true("json_body" %in% robots_validate_text(json_doc)$diagnostics$code)
  expect_true("json_body" %in% robots_validate_text(json_arr)$diagnostics$code)

  # Precedence: HTML before XML/JSON; at most one kind per document.
  mixed <- "<!DOCTYPE html>\n<html><script>{\"a\":1}</script></html>\n"
  d_mixed <- robots_validate_text(mixed)$diagnostics$code
  expect_identical(
    intersect(d_mixed, c("html_body", "xml_body", "json_body")), "html_body"
  )
})

test_that("ordinary files, comments, empty and past-window markup draw none", {
  past_window <- paste0(
    "# ", strrep("a", 4200L), "\n<!DOCTYPE html><html></html>\n"
  )
  for (b in list(
    "User-agent: *\nDisallow: /private\n",
    "# <!DOCTYPE html>\nUser-agent: *\nDisallow: /\n",
    "# <?xml version=\"1.0\"?>\nUser-agent: *\nDisallow: /\n",
    "User-agent: *\nDisallow: /<html>\n",
    "",
    past_window
  )) {
    codes <- robots_validate_text(b)$diagnostics$code
    expect_identical(
      intersect(codes, c("html_body", "xml_body", "json_body")), character()
    )
  }
})

test_that("fetched 200 HTML/JSON draws kind; errors and cut HTML behave well", {
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = "<html><body>oops</body></html>")
  })
  v200 <- robots_validate_url("http://example.test/x")
  expect_true("html_body" %in% v200$diagnostics$code)

  local_fake_ssrfr(function(req) {
    fake_response(404L, url = req$url, body = "{\"error\": 404}")
  })
  v404 <- robots_validate_url("http://example.test/x")
  expect_false("json_body" %in% v404$diagnostics$code)

  # Minified one-line HTML cut at max_bytes draws html_body, not no_rules.
  long_html <- paste0(
    "<!DOCTYPE html><html><body>", strrep("x", 2000L), "</body></html>"
  )
  local_fake_ssrfr(function(req) {
    fake_response(200L, url = req$url, body = long_html)
  })
  v_cut <- robots_validate_url("http://example.test/x", max_bytes = 500L)
  expect_true("html_body" %in% v_cut$diagnostics$code)
  expect_false("no_rules" %in% v_cut$diagnostics$code)
})

# --- The rows of an HTML body -----------------------------------------------

# A page of markup and prose with `inside` from line 6 on. Google's parser
# reads a colon, or two words with none, as a key and a value (robots.cc
# GetKeyAndValueFrom), so line 3 is an unknown key with a colon and line 4
# one without; the other lines hold neither.
bs_page <- function(inside = character()) {
  paste(c("<!DOCTYPE html>", "<html>", "<p>Read this: now</p>", "two words",
          "some plain prose here", inside, "</html>", ""), collapse = "\n")
}

bs_rows <- function(d) paste(d$line, d$severity, d$code)

test_that("`per_line = TRUE` keeps every row of an HTML body", {
  x <- robots_validate_text(
    bs_page(c("User-agent: *", "Disallow: /", "Disalow: /x", "Disallow /y")),
    per_line = TRUE
  )
  rows <- bs_rows(x$diagnostics)
  expect_identical(rows[!grepl("html_body_active_line", rows, fixed = TRUE)], c(
    "2 error malformed_line", "5 error malformed_line",
    "10 error malformed_line", "1 warning accepted_missing_colon",
    "1 warning unknown_directive", "3 warning unknown_directive",
    "4 warning accepted_missing_colon", "4 warning unknown_directive",
    "8 warning accepted_directive_typo", "9 warning accepted_missing_colon",
    "6 warning wildcard_group_not_obeyed", "NA warning html_body"
  ))
  expect_identical(x$documents$validation_status, "error")
})

test_that("the same lines in a plain robots.txt keep their rows", {
  body <- paste(c("User-agent: *", "Disallow: /", "Disalow: /x",
                  "Disallow /y", "two words", "some plain prose here", ""),
                collapse = "\n")
  for (per_line in c(FALSE, TRUE)) {
    x <- robots_validate_text(body, per_line = per_line)
    expect_identical(bs_rows(x$diagnostics), c(
      "6 error malformed_line", "3 warning accepted_directive_typo",
      "4 warning accepted_missing_colon", "5 warning accepted_missing_colon",
      "5 warning unknown_directive", "1 warning wildcard_group_not_obeyed"
    ))
    expect_identical(x$documents$validation_status, "error")
  }
})

test_that("an HTML body gives a row for each line with a finding", {
  x <- robots_validate_text(bs_page())
  expect_identical(bs_rows(x$diagnostics), c(
    "2 error malformed_line", "5 error malformed_line",
    "6 error malformed_line", "1 warning accepted_missing_colon",
    "1 warning unknown_directive", "3 warning unknown_directive",
    "4 warning accepted_missing_colon", "4 warning unknown_directive",
    "NA warning html_body", "NA info no_rules"
  ))
  expect_identical(x$documents$validation_status, "error")
})
