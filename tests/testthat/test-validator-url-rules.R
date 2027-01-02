# Validator URL-pattern, encoding, and rule-interaction contracts.
# Structured (code, line) triggers and message property checks across all
# rule-level diagnostics without copy-pasted prose builders.

vu_check <- function(body, code, line = NULL) {
  d <- robots_validate_text(body)$diagnostics
  rows <- d[d$code == code, , drop = FALSE]
  expect_gt(nrow(rows), 0L, label = code)
  expect_true(all(nzchar(rows$message, keepNA = TRUE)), label = code)
  expect_true(all(validUTF8(rows$message)), label = code)
  expect_false(anyNA(rows$severity), label = code)
  if (!is.null(line)) {
    expect_true(all(line %in% rows$line), label = code)
  }
  rows
}

test_that("path syntax, dot-segment, escape and character diagnostics fire", {
  cases <- list(
    list(b = "User-agent: *\nDisallow: no-slash\n",
         code = "rule_missing_leading_slash", line = 2L),
    list(b = "User-agent: *\nDisallow: /a/../b\n",
         code = "rule_dot_segment", line = 2L),
    list(b = "User-agent: *\nDisallow: /%7Euser\n",
         code = "rule_escaped_unreserved", line = 2L),
    list(b = "User-agent: *\nDisallow: /a%2G\n",
         code = "rule_invalid_percent_escape", line = 2L),
    list(b = "User-agent: *\nDisallow: /a%2fb\n",
         code = "rule_lowercase_escape", line = 2L),
    list(b = "User-agent: *\nDisallow: /a%2fb\nDisallow: /a%2Fb\n",
         code = "rule_lowercase_escape_twin"),
    list(b = "User-agent: *\nDisallow: /a{b\n",
         code = "rule_unencoded_character", line = 2L),
    list(b = "User-agent: *\nDisallow: /a$b\n",
         code = "rule_inner_dollar", line = 2L),
    list(b = "User-agent: *\nDisallow: /a b\n",
         code = "rule_inner_whitespace", line = 2L),
    list(b = "User-agent: *\nDisallow: /a\x07b\n",
         code = "rule_control_character", line = 2L),
    list(b = "User-agent: *\nDisallow: /a\u200bb\n",
         code = "rule_invisible_character", line = 2L),
    list(b = "User-agent: *\nDisallow: /a\u200b\n",
         code = "rule_trailing_invisible_character", line = 2L),
    list(b = "User-agent: *\nDisallow: /a\ufffdb\n",
         code = "rule_replacement_character", line = 2L),
    list(b = "User-agent: *\nDisallow: /a#b\n",
         code = "rule_cut_by_comment", line = 2L),
    list(b = c(charToRaw("User-agent: *\nDisallow: /a"),
               as.raw(0x00), charToRaw("b\n")),
         code = "rule_cut_by_nul", line = 2L),
    list(b = "User-agent: *\nDisallow: *foo\n",
         code = "rule_star_led_pattern", line = 2L)
  )
  for (cs in cases) {
    vu_check(cs$b, cs$code, cs$line)
  }
})

test_that("query, slash, prefix-sibling and render-resource diagnostics fire", {
  cases <- list(
    list(b = "User-agent: *\nDisallow: /page$\n",
         code = "rule_end_anchor_query"),
    list(b = "User-agent: *\nDisallow: /*?sort=\n",
         code = "rule_query_crawl_not_index", line = 2L),
    list(b = "User-agent: *\nDisallow: /search?a=1\n",
         code = "rule_query_parameter_position", line = 2L),
    list(b = "User-agent: *\nDisallow: /x?s=\n",
         code = "rule_query_parameter_valueless"),
    list(b = "User-agent: *\nDisallow: /assets/*.css\n",
         code = "rule_render_resource_blocked"),
    list(b = "User-agent: *\nDisallow: /search?path=/x\n",
         code = "query_slash_encoded", line = 2L),
    list(b = "User-agent: *\nDisallow: /dir\nDisallow: /dir/\n",
         code = "rule_slash_pair"),
    list(b = "User-agent: *\nDisallow: /dir/\n",
         code = "rule_slash_split"),
    list(b = "User-agent: *\nDisallow: /feed\nDisallow: /feeds\n",
         code = "rule_prefix_sibling")
  )
  for (cs in cases) {
    vu_check(cs$b, cs$code, cs$line)
  }
})

test_that("empty, duplicate, tie, and reopen rule interactions fire cleanly", {
  cases <- list(
    list(b = "User-agent: *\nAllow:\n", code = "empty_rule_value", line = 2L),
    list(b = "User-agent: *\nDisallow: /a\nDisallow: /a\n",
         code = "duplicate_rule", line = 3L),
    list(b = "User-agent: *\nDisallow: /a\nAllow: /a\n",
         code = "disallow_tied_by_allow"),
    list(b = "User-agent: *\nDisallow:\n",
         code = "allow_all_disallow", line = 2L),
    list(b = "User-agent: *\nDisallow: /c\nAllow: /*/x/\n",
         code = "allow_reopens_through_query"),
    list(b = paste0(
      "User-agent: *\nDisallow: /company/search/\n\n",
      "User-agent: FooBot\nDisallow: /\nAllow: /company\n"
    ), code = "allow_reopens_wildcard_disallow"),
    list(b = "User-agent: *\nDisallow:\nDisallow: /\n",
         code = "empty_disallow_with_full_block")
  )
  for (cs in cases) {
    vu_check(cs$b, cs$code, cs$line)
  }
})

# The rule_end_anchor_query message for one group of Disallows.
vu_end_anchor <- function(...) {
  d <- robots_validate_text(paste0(
    paste(c("User-agent: *", sprintf("Disallow: %s", c(...))),
          collapse = "\n"), "\n"
  ))$diagnostics
  d$message[d$code == "rule_end_anchor_query"]
}

test_that("an end anchor after a query parameter's value gets no row", {
  # The `*` covers the `?` of the URL the rule is for.
  txt <- "User-agent: *\nDisallow: /*wordfence_logHuman=1$\n"
  found <- robots_evaluate_text_v1(
    txt, "https://example.com/page?wordfence_logHuman=1", "examplebot",
    "google", "google"
  )$results
  expect_identical(found$url_decision, "disallow")
  for (value in c("/*wordfence_logHuman=1$", "*print=true$", "/shop/*sort=$",
                  "/*/p*a=1$")) {
    expect_length(vu_end_anchor(value), 0L)
  }
  # Beside another end anchor, only that one is reported.
  message <- vu_end_anchor("/*wordfence_logHuman=1$", "/*.pdf$")
  expect_match(message, "The Disallow on line 3 blocks", fixed = TRUE)
  expect_no_match(message, "wordfence|line 2")
})

test_that("no row says to block more of a file pages load (#267)", {
  for (rule in c("/*.js$", "/*.css$", "/assets/*.json$")) {
    d <- robots_validate_text(
      paste0("User-agent: *\nDisallow: ", rule, "\nDisallow: /*.pdf$\n")
    )$diagnostics
    expect_identical(sum(d$code == "rule_render_resource_blocked"), 1L,
                     info = rule)
    anchor <- d$message[d$code == "rule_end_anchor_query"]
    expect_match(anchor, "'Disallow: /*.pdf?'", fixed = TRUE, info = rule)
    expect_no_match(anchor, sub("[$]$", "", rule), fixed = TRUE,
                    info = rule)
  }
})

test_that("the other shapes of an end anchor each get a row", {
  shapes <- c(
    # A file type, a landing page, a feed, a print view, a login page.
    "/*.pdf$", "/*.php$", "/lp/offer$", "/*/feed$", "/*/feed/$", "/*/print$",
    "/login$", "/*/login.html$",
    # An empty query, and a `=` that no `*` puts in a query.
    "/x?$", "/*a=1?$", "/page=2$", "/*/page=2$", "/a=1/*/print$"
  )
  for (value in shapes) {
    message <- vu_end_anchor(value)
    expect_length(message, 1L)
    fix <- sub("[?]?[$]$", "?", value)
    expect_match(message, sprintf("add 'Disallow: %s'", fix), fixed = TRUE)
  }
})

test_that("a list with `?$` rules and others opens with a true sentence", {
  # Line 3 blocks only `/b?`: not the path `/b`, nor any query with a value.
  found <- robots_evaluate_text_v1(
    "User-agent: *\nDisallow: /a$\nDisallow: /b?$\n",
    paste0("https://example.com", c("/a", "/a?x=1", "/b", "/b?", "/b?x=1")),
    "examplebot", "google", "google"
  )$results
  expect_identical(found$url_decision,
                   c("disallow", "allow", "allow", "disallow", "allow"))
  expect_match(vu_end_anchor("/a$", "/b?$"), fixed = TRUE, paste(
    "Each of these Disallows blocks a URL but not the same path with a query",
    "that has a value: line 2 blocks '/a' but not '/a?x=1' and line 3 blocks",
    "'/b?' but not '/b?x=1'."
  ))
  # A list of one kind keeps its own sentence.
  expect_match(vu_end_anchor("/a$", "/b$"),
               "^These Disallows block a path but not the same path")
  expect_match(vu_end_anchor("/a?$", "/b?$"),
               "^These Disallows block only the URL with an empty query")
})

test_that("the line to add is not promised for a query an Allow opens", {
  # The query URLs the message's line leaves open once it is in the file, each
  # with the kind of rule that decides it.
  still_open <- function(txt, added, queries) {
    found <- robots_evaluate_text_v1(
      sub("$\n", paste0("$\n", added, "\n"), txt, fixed = TRUE),
      paste0("https://example.com/x?", queries), "Googlebot", "google", "google"
    )$results
    found$matched_rule_type[found$url_decision == "allow"]
  }
  queries <- c("x=1", "special", "special=2", "q")
  # Allows that open one query, tie with the added line, or lose to it.
  allows <- list("/x?special", c("/x?special", "/*q"), "/*special", "/", "/x")
  for (allow in allows) {
    txt <- paste0("User-agent: Googlebot\nDisallow: /x$\n",
                  paste0("Allow: ", allow, "\n", collapse = ""))
    d <- robots_validate_text(txt)$diagnostics
    message <- d$message[d$code == "rule_end_anchor_query"]
    expect_match(message, fixed = TRUE, label = txt, paste(
      "To block the path with every query except those an Allow still opens,",
      "add 'Disallow: /x?' to the group."
    ))
    expect_in(still_open(txt, "Disallow: /x?", queries), "allow")
  }
  # The ticket's file: one Allow keeps its query open.
  txt <- "User-agent: Googlebot\nDisallow: /x$\nAllow: /x?special\n"
  expect_identical(still_open(txt, "Disallow: /x?", queries),
                   c("allow", "allow"))
})

test_that("several rules' lines are not promised for one either", {
  message <- vu_end_anchor("/a$", "/b$")
  expect_match(message, fixed = TRUE, paste(
    "To block each path with every query except those an Allow still opens,",
    "add 'Disallow: /a?' for line 2 and 'Disallow: /b?' for line 3 to the",
    "group."
  ))
  message <- vu_end_anchor(paste0("/p", 1:6, "$"))
  expect_match(message, fixed = TRUE, paste(
    "To block each path with every query except those an Allow still opens,",
    "add the same pattern with '?' in place of the final '$' to the group."
  ))
  # A rule that gets no line is left out of the promise.
  txt <- paste0("User-agent: Googlebot\nDisallow: /en$\nDisallow: /login$\n",
                "Allow: /*?*=\n")
  d <- robots_validate_text(txt)$diagnostics
  expect_match(
    d$message[d$code == "rule_end_anchor_query"], fixed = TRUE, paste(
      "add 'Disallow: /login?' for line 3 to the group, except for line 2,",
      "where an Allow keeps the query open."
    )
  )
})

test_that("rules written as full URLs have each site parsed once (#295)", {
  # One site under another spelling, other sites, no site at all, and long ones.
  sites <- c(
    "https://e.test", "HTTPS://e.test", "https://E.test", "https://e.test.",
    "https://e.test:443", "https://e.test:8443", "http://e.test",
    "https://u:p@e.test", "https://\u00fc.test", "https://\u00dc.test",
    "https://xn--tda.test", "https://a b.test", "https://", "https://e.test:x",
    "https://[::1", paste0("https://", strrep("u", 600L), "@", c("e", "f"),
                           ".test")
  )
  rows <- function(values, robots_url) {
    body <- charToRaw(enc2utf8(paste0(
      "User-agent: *\n", paste0("Disallow: ", values, "\n", collapse = "")
    )))
    d <- validate_document_bytes(body, "a", "supplied", robots_url = robots_url,
                                 per_line = TRUE)$diagnostics
    d[d$code == "rule_missing_leading_slash", c("line", "message")]
  }
  served <- "https://e.test/robots.txt"
  values <- paste0(rep(sites, 3L), "/p", rep(1:3, each = length(sites)))
  alone <- lapply(values, rows, robots_url = served)
  supplied <- lapply(values, rows, robots_url = NA_character_)

  seen <- new.env()
  seen$read <- character()
  parse <- destination_origin
  local_mocked_bindings(destination_origin = function(url) {
    seen$read <- c(seen$read, url)
    parse(url)
  })
  all <- rows(values, served)
  for (i in seq_along(values)) {
    expect_identical(all$message[all$line == i + 1L], alone[[i]]$message,
                     info = values[[i]])
  }
  # Each site once, then the address of the robots.txt.
  expect_identical(anyDuplicated(seen$read), 0L)
  expect_true(all(
    c(served, "https://e.test/", "HTTPS://e.test/") %in% seen$read
  ))
  expect_lte(length(seen$read), length(sites) + 1L)

  # The next file starts afresh: here the robots.txt has no address.
  again <- rows(values, NA_character_)
  for (i in seq_along(values)) {
    expect_identical(again$message[again$line == i + 1L],
                     supplied[[i]]$message, info = values[[i]])
  }
  again_read <- seen$read[!is.na(seen$read)]
  expect_identical(sum(again_read == "https://e.test/"), 2L)
})

test_that("a path written without its first slash is suggested as a guess", {
  said <- function(value, type = "Disallow") {
    vu_check(sprintf("User-agent: *\n%s: %s\n", type, value),
             "rule_missing_leading_slash", 2L)$message
  }
  paths <- c("private/", "review/*", "wp-login.php", "a/b?c=d",
             "index.php?id=", "old/page.html$", "queens.example.html",
             "_index.php", "index.php/news", "2026/12", "docs/1.2/intro.html",
             "api/2.0/users", "docs/1.2.html", "bottles/2")
  for (type in c("Allow", "Disallow")) {
    for (value in paths) {
      expect_match(said(value, type), sprintf(
        "never matches. If you meant the path '/%s', write that;", value
      ), fixed = TRUE)
    }
  }
  expect_match(said("d/index.html"), "write that", fixed = TRUE)
  expect_no_match(said("d/index.html", "Allow"), "write that", fixed = TRUE)
  # With the slash the rule applies, for every reader.
  for (value in c("private/", "d/index.html", "wp-login.php")) {
    for (reader in c("google", "bing", "yandex", "rfc9309")) {
      decide <- function(value) {
        robots_evaluate_text_v1(
          sprintf("User-agent: Foo\nDisallow: %s\n", value),
          paste0("https://example.com/", sub("^/", "", value)), "Foo",
          reader = reader
        )$results$url_decision
      }
      expect_identical(decide(value), "allow")
      expect_identical(decide(paste0("/", value)), "disallow")
    }
  }
})

test_that("a value that may be no path gets no path to write", {
  for (value in c(
    # A host, an address, a crawler, a number, a time or one bare word.
    "example.com/private/", "example.com", "192.0.2.1", "192.0.2.1/a",
    "http//example.com/a", "ExampleBot/1.1", "ExampleBot", "3600",
    "02am - 6am", "private",
    # Another field's text, a query, an ending, a dot, a non-ASCII byte.
    "Disallow: /a", ": /images", "example.com:8080/a", "?comments=*", ".css",
    "../a/", ",", "\u00e2/a", "private/\u00e9",
    # A crawler with a short version, and a path that crawlers resolve.
    "Googlebot/2", "ExampleBot/1.1-beta", "Googlebot-Image/1",
    "AdsBot-Google/2", "private/../", "private/./",
    paste0(strrep("a", 200L), "/"),
    # A `#` cut what the author wrote.
    "private/a#b"
  )) {
    row <- vu_check(sprintf("User-agent: *\nDisallow: %s\n", value),
                    "rule_missing_leading_slash", 2L)
    expect_no_match(row$message, "If you meant", fixed = TRUE, info = value)
  }
})

test_that("a rule that lists paths says to write one line for each (#267)", {
  code <- "rule_inner_whitespace"
  said <- function(rule) {
    vu_check(paste0("User-agent: *\n", rule, "\n"), code, 2L)$message
  }
  for (by in c(", ", " ", "\t", "; ", " , ")) {
    rule <- sprintf("Disallow: /cgi-bin/%s/images/", by)
    expect_identical(said(rule), paste(
      "One rule holds one path. This one lists several, apart by white",
      "space, so it matches no URL that crawlers send. Write one line for each",
      "path in its place: `Disallow: /cgi-bin/` and `Disallow: /images/`."
    ), info = rule)
    adv_none(c("User-agent: *", rule, "Disallow: /tmp/"), code)
  }
  expect_match(said("Allow: /a/, /b.html, /*.pdf$"),
               "`Allow: /a/`, `Allow: /b.html` and `Allow: /*.pdf$`.",
               fixed = TRUE)
  adv_none(c("User-agent: *", "Disallow: /", "Allow: /a/ /b/"), code)

  # No line that closes the site, nor one that never matches, nor a guess at a
  # comma that may be part of a path.
  for (rule in c("Disallow: / /tmp/", "Disallow: /tmp/ *",
                 "Disallow: /a|b /c", "Disallow: /a/, /b/,/c/",
                 "Allow: /compare?items=/a,/private /public",
                 "Allow: /compare?items=a, /public")) {
    expect_match(said(rule), "Write one line for each path you mean.",
                 fixed = TRUE, info = rule)
  }
  # A space in a name is no list.
  for (rule in c("Disallow: /my folder/", "Disallow: /my folder/ /b/",
                 "Disallow: /a /a")) {
    expect_match(said(rule), "a space is %20", fixed = TRUE, info = rule)
  }
})

test_that("lines for listed paths are written only where they fit (#267)", {
  file <- "User-agent: *\nDisallow: /x *.js$\n"
  said <- function(size) {
    body <- paste0(file, "#", strrep("x", size - nchar(file) - 1L))
    vu_check(body, "rule_inner_whitespace", 2L)$message
  }
  expect_match(said(499000L), "`Disallow: /x` and `Disallow: *.js$`.",
               fixed = TRUE)
  # No room for a line more, so none is asked for (#285).
  full <- said(499995L)
  expect_match(full, "This one lists several", fixed = TRUE)
  expect_no_match(full, "Write one line", fixed = TRUE)
})
