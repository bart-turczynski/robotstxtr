# What the Google and RFC 9309 matchers decide on odd robots.txt bodies
# (design/edge-case-catalog.md). Each row is one URL path (and product token,
# FooBot unless given) with the two decisions: "allow" or "disallow". The
# expected values are the catalog's, written by hand and never read from a
# run; a comment names the clause or the parser behavior behind a case. Most
# cases held elsewhere for both matchers are left out; a few that
# tests/spec/compliance.jsonl also holds stay, to keep a body's rows together.
# The validator's side is in test-validator-advisories.R.

skip_on_cran()

dec_bytes <- function(...) {
  parts <- lapply(list(...), function(p) if (is.raw(p)) p else charToRaw(p))
  unlist(parts, use.names = FALSE)
}

dec_bom <- as.raw(c(0xef, 0xbb, 0xbf))

# `text` as UTF-16, its NUL before ("be") or after ("le") each ASCII byte.
dec_utf16 <- function(text, order) {
  bytes <- charToRaw(text)
  nul <- raw(length(bytes))
  as.vector(if (order == "le") rbind(bytes, nul) else rbind(nul, bytes))
}

dec_row <- function(path, google, rfc9309, token = "FooBot") {
  data.frame(path = path, token = token, google = google, rfc9309 = rfc9309,
             stringsAsFactors = FALSE)
}

# A `User-agent: *` group holding `rules`.
dec_star <- function(...) paste0("User-agent: *\n", paste0(c(...), "\n",
                                                           collapse = ""))

# `cases` is a named list of list(body, row, row, ...).
dec_check <- function(cases) {
  for (name in names(cases)) {
    case <- cases[[name]]
    rows <- do.call(rbind, case[-1L])
    for (reader in c("google", "rfc9309")) {
      got <- robots_evaluate_text_v1(
        case[[1L]], paste0("https://example.com", rows$path), rows$token,
        reader = reader
      )$results
      expect_identical(got$url_decision, rows[[reader]],
                       label = paste(name, reader))
    }
  }
}

test_that("a byte-order mark is skipped once, at the start of the file", {
  # RFC 3629 section 6: a U+FEFF after byte 0 is text, so it hides the key.
  dec_check(list(
    start = list(
      dec_bytes(dec_bom, dec_star("Disallow: /a")),
      dec_row("/a", "disallow", "disallow"), dec_row("/b", "allow", "allow")
    ),
    before_rule = list(
      dec_bytes("User-agent: *\n", dec_bom, "Disallow: /a\n"),
      dec_row("/a", "allow", "allow")
    ),
    # The FooBot line is not read, so its rule joins the `*` group.
    before_user_agent = list(
      dec_bytes(dec_star("Disallow: /a"), "\n", dec_bom,
                "User-agent: FooBot\nDisallow: /b\n"),
      dec_row("/a", "disallow", "disallow"),
      dec_row("/b", "disallow", "disallow")
    ),
    doubled = list(
      dec_bytes(dec_bom, dec_bom, dec_star("Disallow: /a")),
      dec_row("/a", "allow", "allow")
    )
  ))
})

test_that("UTF-16 and invalid UTF-8 bodies decide by their bytes", {
  text <- dec_star("Disallow: /a")
  blocked <- dec_row("/a", "allow", "allow")
  dec_check(list(
    # Each line ends at its first NUL, so no line holds a directive.
    utf16le_bom = list(
      dec_bytes(as.raw(c(0xff, 0xfe)), dec_utf16(text, "le")), blocked
    ),
    utf16le = list(dec_utf16(text, "le"), blocked),
    utf16be_bom = list(
      dec_bytes(as.raw(c(0xfe, 0xff)), dec_utf16(text, "be")), blocked
    ),
    # Google escapes the Latin-1 byte to %E9; RFC 9309 wants UTF-8.
    latin1_rule = list(
      dec_bytes("User-agent: *\nDisallow: /caf", as.raw(0xe9), "\n"),
      dec_row("/caf%E9", "disallow", "allow"),
      dec_row("/caf%C3%A9", "allow", "allow")
    ),
    latin1_comment = list(
      dec_bytes("# caf", as.raw(0xe9), "\n", text),
      dec_row("/a", "disallow", "disallow")
    ),
    invalid_key = list(
      dec_bytes("User-agent: *\nDis", as.raw(0xff), "allow: /a\n"), blocked
    )
  ))
})

test_that("escapes compare encoded for Google, decoded where RFC 9309 says", {
  # RFC 9309 section 2.2.2: reserved characters stay encoded, unreserved
  # ones are decoded. Google upper-cases the rule's escapes and leaves the
  # URL's alone.
  dec_check(list(
    escaped_rule_raw_url = list(
      dec_star("Disallow: /caf%C3%A9"),
      dec_row("/café", "allow", "disallow")
    ),
    escaped_slash_rule = list(
      dec_star("Disallow: /a%2Fb"), dec_row("/a%2Fb", "disallow", "disallow")
    ),
    raw_slash_rule = list(
      dec_star("Disallow: /a/b"), dec_row("/a%2Fb", "allow", "allow")
    ),
    escaped_tilde_rule = list(
      dec_star("Disallow: /%7Ejoe"),
      dec_row("/~joe", "allow", "disallow"),
      dec_row("/%7Ejoe", "disallow", "disallow")
    ),
    raw_tilde_rule = list(
      dec_star("Disallow: /~joe"), dec_row("/%7ejoe", "allow", "disallow")
    ),
    lower_hex_rule = list(
      dec_star("Disallow: /a%3cb"), dec_row("/a%3cb", "allow", "disallow")
    ),
    letter_case = list(
      dec_star("Disallow: /Private"),
      dec_row("/Private", "disallow", "disallow"),
      dec_row("/private", "allow", "allow")
    ),
    inner_space = list(
      dec_star("Disallow: /a b"),
      dec_row("/a%20b", "allow", "allow"), dec_row("/a", "allow", "allow")
    )
  ))
})

test_that("`*` matches any run of characters, none included", {
  # RFC 9309 section 2.2.3.
  dec_check(list(
    leading_star = list(
      dec_star("Disallow: *.pdf"),
      dec_row("/x.pdf", "disallow", "disallow"),
      dec_row("/x.html", "allow", "allow")
    ),
    double_star = list(
      dec_star("Disallow: /a**b"),
      dec_row("/axxb", "disallow", "disallow"), dec_row("/a", "allow", "allow")
    ),
    query = list(
      dec_star("Disallow: /*?"),
      dec_row("/p?x=1", "disallow", "disallow"), dec_row("/p", "allow", "allow")
    ),
    longer_star_wins = list(
      dec_star("Disallow: /p", "Allow: /p*"),
      dec_row("/p", "allow", "allow"), dec_row("/px", "allow", "allow")
    )
  ))
})

test_that("`$` ends a pattern only as its last character", {
  # RFC 9309 section 2.2.3. Elsewhere Google reads it as a literal byte.
  dec_check(list(
    star_dollar = list(
      dec_star("Disallow: /*$"),
      dec_row("/", "disallow", "disallow"),
      dec_row("/anything", "disallow", "disallow")
    ),
    dollar_then_star = list(
      dec_star("Disallow: /a$*"),
      dec_row("/a", "allow", "disallow"),
      dec_row("/a$", "disallow", "allow"),
      dec_row("/a$b", "disallow", "allow")
    ),
    lone_dollar = list(
      dec_star("Disallow: $"),
      dec_row("/", "allow", "allow"), dec_row("/a", "allow", "allow")
    )
  ))
})

test_that("line ends, blanks, case and comments leave the rules as written", {
  # RFC 9309 section 2.2: NL is CR, LF or CRLF; WS surrounds keys and values.
  hit <- function(...) dec_row(c(...), "disallow", "disallow")
  miss <- function(path) dec_row(path, "allow", "allow")
  dec_check(list(
    crlf = list("User-agent: *\r\nDisallow: /a\r\n", hit("/a"), miss("/b")),
    cr = list("User-agent: *\rDisallow: /a\rDisallow: /b\r",
              hit("/a", "/b"), miss("/c")),
    mixed = list("User-agent: *\r\nDisallow: /a\rDisallow: /b\nDisallow: /c",
                 hit("/a", "/b", "/c"), miss("/d")),
    no_final_newline = list("User-agent: *\nDisallow: /a", hit("/a")),
    trailing_blanks = list("User-agent: * \nDisallow: /a \t\n",
                           hit("/a", "/a%20")),
    indented = list("  User-agent: *\n\tDisallow: /a\n", hit("/a")),
    upper_case_keys = list("USER-AGENT: *\nDISALLOW: /a\n", hit("/a")),
    inline_comment = list("User-agent: * # everyone\nDisallow: /a # private\n",
                          hit("/a", "/a%20")),
    # `#` starts a comment wherever it stands, so the rule is `/a`.
    hash_in_rule = list(dec_star("Disallow: /a#b"), hit("/a", "/abc"))
  ))
})

test_that("a body without a rule allows every URL", {
  # RFC 9309 sections 2.2.1 and 2.2.4: no group, so no rules apply.
  sitemap <- "Sitemap: https://example.com/sitemap.xml\n"
  open <- dec_row(c("/", "/a"), "allow", "allow")
  dec_check(list(
    blank = list("  \n\t\n \r\n", open),
    comments = list("# nothing to see\n# still nothing\n", open),
    sitemap = list(sitemap, open),
    comments_and_sitemap = list(
      paste0("# site map below\n", sitemap, "# end\n"), open
    ),
    user_agent_only = list("User-agent: *\n", open),
    html = list(paste0(
      "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n",
      "<script src=\"https://ads.example.net/popunder.js\"></script>\n",
      "</head>\n<body>\n<a href=\"https://example.com/\">x</a>\n",
      "</body>\n</html>\n"
    ), open),
    html_script_first = list(paste0(
      "<script>var a={b:1};</script><style>p{color:red}</style>",
      "<!DOCTYPE html><html><body>x</body></html>\n"
    ), open)
  ))
})

test_that("groups bind the crawlers their User-agent lines name", {
  # RFC 9309 sections 2.1, 2.2 and 2.2.1.
  dec_check(list(
    shared = list(
      "User-agent: FooBot\nUser-agent: BarBot\nDisallow: /x\n",
      dec_row("/x", "disallow", "disallow", c("FooBot", "BarBot")),
      dec_row("/x", "allow", "allow", "BazBot")
    ),
    user_agent_after_rule = list(
      "User-agent: FooBot\nDisallow: /x\nUser-agent: BarBot\nDisallow: /y\n",
      dec_row("/x", "disallow", "disallow"), dec_row("/y", "allow", "allow"),
      dec_row("/x", "allow", "allow", "BarBot"),
      dec_row("/y", "disallow", "disallow", "BarBot")
    ),
    blank_in_group = list(
      "User-agent: FooBot\n\nDisallow: /x\n",
      dec_row("/x", "disallow", "disallow")
    ),
    blank_between_agents = list(
      "User-agent: FooBot\n\nUser-agent: BarBot\nDisallow: /x\n",
      dec_row("/x", "disallow", "disallow", c("FooBot", "BarBot"))
    ),
    same_agent_twice = list(
      paste0("User-agent: FooBot\nDisallow: /x\n\n",
             "User-agent: BarBot\nDisallow: /z\n\n",
             "User-agent: foobot\nDisallow: /y\n"),
      dec_row(c("/x", "/y"), "disallow", "disallow"),
      dec_row("/z", "allow", "allow")
    ),
    rule_before_user_agent = list(
      "Disallow: /x\nUser-agent: *\nDisallow: /y\n",
      dec_row("/x", "allow", "allow"), dec_row("/y", "disallow", "disallow")
    ),
    # Section 2.2.4: other records end no group.
    sitemap_in_group = list(
      paste0("User-agent: FooBot\nDisallow: /x\n",
             "Sitemap: https://example.com/sitemap.xml\nDisallow: /y\n"),
      dec_row(c("/x", "/y"), "disallow", "disallow")
    ),
    crawl_delay_between_agents = list(
      "User-agent: FooBot\nCrawl-delay: 5\nUser-agent: BarBot\nDisallow: /x\n",
      dec_row("/x", "disallow", "disallow", c("FooBot", "BarBot"))
    ),
    # Sections 2.2.1 and 2.2.2: the `*` group is for crawlers no group names,
    # and a group without rules allows every URL.
    own_group_beside_star = list(
      "User-agent: *\nDisallow: /x\n\nUser-agent: FooBot\nDisallow: /y\n",
      dec_row("/x", "allow", "allow"), dec_row("/y", "disallow", "disallow"),
      dec_row("/x", "disallow", "disallow", "BarBot")
    ),
    empty_own_group_beside_star = list(
      "User-agent: *\nDisallow: /x\n\nUser-agent: FooBot\n",
      dec_row("/x", "allow", "allow"),
      dec_row("/x", "disallow", "disallow", "BarBot")
    )
  ))
})

test_that("several `*` groups count as one, which RFC 9309 leaves open", {
  # Section 2.2.1 combines the groups that match the token and says nothing
  # of several `*` groups (design/rfc9309-matcher.md, `wildcard_groups`).
  body <- "User-agent: *\nDisallow: /a\n\nUser-agent: *\nDisallow: /b\n"
  dec_check(list(two_stars = list(
    body, dec_row(c("/a", "/b"), "disallow", "disallow")
  )))
  got <- robots_evaluate_text_v1(
    body, "https://example.com/b", "FooBot", reader = "rfc9309"
  )$results
  expect_identical(got$matched_line, 5L)
  expect_identical(got$rfc9309_basis, "choice")
  expect_identical(got$rfc9309_basis_points, "wildcard_groups")
})

test_that("RFC 9309 always allows /robots.txt itself, Google does not", {
  # Section 2.2.2: "The /robots.txt URI is implicitly allowed." A query names
  # another resource (design/rfc9309-matcher.md, `robots_txt_query`).
  body <- dec_star("Disallow: /")
  dec_check(list(robots_txt = list(
    body,
    dec_row("/robots.txt", "disallow", "allow"),
    dec_row(c("/robots.txt?x=1", "/robots.txt.bak"), "disallow", "disallow")
  )))
  got <- robots_evaluate_text_v1(
    body, paste0("https://example.com/robots.txt", c("", "?x=1")), "FooBot",
    reader = "rfc9309"
  )$results
  expect_identical(got$reason, c("robots_txt_implicit_allow", "rule_disallow"))
  expect_identical(got$matched_line, c(NA, 2L))
  expect_identical(got$rfc9309_basis, c("required", "choice"))
  expect_identical(got$rfc9309_basis_points, c(NA, "robots_txt_query"))
})

test_that("Google cuts a User-agent value to its token, RFC 9309 drops it", {
  rule <- "\nDisallow: /x\n"
  dec_check(list(
    version = list(paste0("User-agent: Googlebot/2.1", rule),
                   dec_row("/x", "disallow", "allow", "Googlebot")),
    space = list(paste0("User-agent: Foo Bot", rule),
                 dec_row("/x", "disallow", "allow", "Foo"),
                 dec_row("/x", "allow", "allow")),
    browser = list(
      paste0("User-agent: Mozilla/5.0 (compatible; Googlebot/2.1; ",
             "+http://www.google.com/bot.html)", rule),
      dec_row("/x", "disallow", "allow", "Mozilla"),
      dec_row("/x", "allow", "allow", "Googlebot")
    ),
    digit = list(paste0("User-agent: Bot2", rule),
                 dec_row("/x", "disallow", "allow", "Bot")),
    star_prefix = list(paste0("User-agent: *bot", rule),
                       dec_row("/x", "allow", "allow", c("FooBot", "bot"))),
    # Section 2.2.1: the token itself is compared case-insensitively.
    letter_case = list(paste0("User-agent: GOOGLEBOT", rule),
                       dec_row("/x", "disallow", "disallow", "googlebot")),
    # Google's crawler documentation gives Googlebot-Image a second token,
    # Googlebot; RFC 9309 compares the whole token and falls back to `*`.
    googlebot_image = list(
      paste0("User-agent: Googlebot", rule, "\nUser-agent: *\nDisallow: /y\n"),
      dec_row("/x", "disallow", "allow", "Googlebot-Image"),
      dec_row("/y", "allow", "disallow", "Googlebot-Image")
    ),
    # The fallback has one direction: Googlebot never reads a child's group.
    googlebot_beside_child = list(
      paste0("User-agent: Googlebot-Image", rule,
             "\nUser-agent: *\nDisallow: /y\n"),
      dec_row("/x", "allow", "allow", "Googlebot"),
      dec_row("/y", "disallow", "disallow", "Googlebot")
    ),
    only_child = list(
      paste0("User-agent: Googlebot-Image", rule),
      dec_row("/x", "allow", "allow", "Googlebot"),
      dec_row("/x", "disallow", "disallow", "Googlebot-Image")
    )
  ))
})

test_that("Google cuts a long line, and the shorter rule matches more", {
  # robots.cc keeps 16,663 bytes of a line; RFC 9309 section 2.5 sets no
  # line limit below 500 KiB, so the whole rule must match.
  long <- strrep("a", 16700L)
  dec_check(list(long_line = list(
    dec_star(sprintf("Disallow: /%s/secret", long)),
    dec_row(sprintf("/%s/public", long), "disallow", "allow"),
    dec_row("/a", "allow", "allow")
  )))
})

test_that("the last of a thousand groups decides for its own crawler", {
  # Letters only: a digit would cut every name to one token.
  grid <- expand.grid(letters, letters, letters, stringsAsFactors = FALSE)
  names <- paste0("bot", grid[[3L]], grid[[2L]], grid[[1L]])[1:1000]
  body <- paste0("User-agent: ", names, "\nDisallow: /p", 1:1000, "/\n",
                 collapse = "\n")
  dec_check(list(many_groups = list(
    body,
    dec_row("/p1000/", "disallow", "disallow", names[[1000L]]),
    dec_row("/p999/", "allow", "allow", names[[1000L]]),
    dec_row("/p1000/", "allow", "allow", names[[1L]])
  )))
})

test_that("a redirect to another host's HTML page allows every URL", {
  # RFC 9309 section 2.3.1.2: the landing page's rules, here none, apply to
  # the first authority.
  router <- fake_router(list(
    "http://a.example/robots.txt" = fake_moved("https://b.example/landing"),
    "https://b.example/landing" = fake_page(
      "<!DOCTYPE html>\n<html>\n<body>This page has moved.</body>\n</html>\n",
      headers = list("Content-Type" = "text/html")
    )
  ))
  local_fake_ssrfr(router$handler)
  for (reader in c("google", "rfc9309")) {
    x <- robots_evaluate_url_v1("http://a.example/page", "FooBot",
                                reader = reader)
    expect_identical(x$evidence$effective_url, "https://b.example/landing")
    expect_identical(x$evidence$evidence_status, "usable_body")
    expect_identical(x$results$policy_action, "use_rules", label = reader)
    expect_identical(x$results$reason, "default_allow", label = reader)
    expect_identical(x$results$url_decision, "allow", label = reader)
  }
})
