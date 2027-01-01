# The query that Claude-User and ChatGPT-User write anew from a URL's parameters
# (#251, design/reserved-escapes.md): what each reader compares with a rule,
# against what the two agents did on two test hosts on 31 December 2026 and
# 1 January 2027, the same on both dates.

skip_on_cran()

query_ask <- function(rules, paths, reader, ...) {
  body <- paste0("User-agent: OAI-SearchBot\nUser-agent: Claude-User\n",
                 paste0(rules, "\n", collapse = ""))
  robots_evaluate_text_v1(body, paste0("https://example.com", paths),
                          reader = reader, ...)$results
}

query_path <- function(results) {
  sub("https://example.com", "", results$matcher_url, fixed = TRUE)
}

query_approximate <- "(the answer is approximate)"

# The first host: what each agent asked for.
query_seen <- utils::read.table(text = "
  given                    claude                    chatgpt
  ?x=                      -                         ?x=
  ?flag                    -                         ?flag=
  ?b=2&a=1&b=1             ?a=1&b=2                  ?a=1&b=1&b=2
  ?x=a&flag&y=1            ?x=a&y=1                  ?flag=&x=a&y=1
  ?x=a%20b                 ?x=a+b                    ?x=a+b
  ?x=a/b                   ?x=a%2Fb                  ?x=a/b
  ?x=%7E%41                ?x=~A                     ?x=~A
  ?x=%C3%A9                ?x=%C3%A9                 ?x=%C3%A9
  ?a;b=1                   ?b=1                      ?a%3Bb=1
  ?x=%24-%2A-%3A-%2C-%3B   ?x=%24-%2A-%3A-%2C-%3B    ?x=$-*-:-,-%3B
  ?x=a+b                   ?x=a+b                    ?x=a+b
  ?x=a%2Bb                 ?x=a%2Bb                  ?x=a%2Bb
  ?x=a;b                   ?x=a                      ?x=a%3Bb
  ?x=a:b                   ?x=a%3Ab                  ?x=a:b
  ?x=a,b                   ?x=a%2Cb                  ?x=a,b
  ?x=a$b                   ?x=a%24b                  ?x=a$b
  ?x=a*b                   ?x=a%2Ab                  ?x=a*b
  ?a&x=1                   ?x=1                      ?a=&x=1
", header = TRUE, comment.char = "", stringsAsFactors = FALSE)

test_that("each reader writes a query as its agent asked for it", {
  for (reader in c("claude", "chatgpt")) {
    found <- query_ask("Allow: /", paste0("/g", query_seen$given), reader)
    want <- sub("-$", "", paste0("/g", query_seen[[reader]]))
    expect_identical(query_path(found), want, info = reader)
    expect_no_match(found$url_preprocessing_note, query_approximate,
                    fixed = TRUE)
  }
  # No answer of the log for ChatGPT-User on these.
  expect_identical(
    query_path(query_ask("Allow: /", "/g?x=!()~", "claude")), "/g?x=%21%28%29~"
  )
  # Gemini's fetcher has no step.
  expect_identical(
    query_path(query_ask("Allow: /", "/g?b=2&a=1&x=%3A", "gemini")),
    "/g?b=2&a=1&x=%3A"
  )
})

# The same host on 1 January 2027 alone; NA where the log has no answer.
query_seen_once <- utils::read.table(text = "
  given                     claude                     chatgpt
  ?f[c]=1&g%5Bd%5D=2        ?f%5Bc%5D=1&g%5Bd%5D=2     NA
  ?u=a%2Fb&v=a%2fb&w=%c3%a9 ?u=a%2Fb&v=a%2Fb&w=%C3%A9  ?u=a/b&v=a/b&w=%C3%A9
  ?u=a%26b&v=a%3Db&w=a%3Fb  ?u=a%26b&v=a%3Db&w=a%3Fb   ?u=a%26b&v=a%3Db&w=a?b
  ?x=a%40b&y=a%23b&z=a%25b  ?x=a%40b&y=a%23b&z=a%25b   ?x=a@b&y=a%23b&z=a%25b
  ?u=a=b&v=a?b&w=a@b        ?u=a%3Db&v=a%3Fb&w=a%40b   ?u=a%3Db&v=a?b&w=a@b
  ?x=a.b_c-d&y=a%2Eb%5Fc%2D ?x=a.b_c-d&y=a.b_c-        ?x=a.b_c-d&y=a.b_c-
  ?b=1&a-b=1&B=1&a=1&a1=1   ?B=1&a=1&a-b=1&a1=1&b=1    ?B=1&a=1&a-b=1&a1=1&b=1
  ?a_c=1&a.d=1&a1=1&a-b=1   ?a-b=1&a.d=1&a1=1&a_c=1    ?a-b=1&a.d=1&a1=1&a_c=1
  ?x=10&x=9                 ?x=10                      ?x=10&x=9
  ?a=!&b=(&c=)              ?a=%21&b=%28&c=%29         NA
  ?d=%21&e=%28&f=%29        ?d=%21&e=%28&f=%29         NA
  ?%78=1                    ?x=1                       ?x=1
  ?x=50%&y=%zz&z=1          ?x=50%25&y=%25zz&z=1       ?x=50%25&y=%25zz&z=1
  ?%62=1&a%20c=2            ?a+c=2&b=1                 ?a+c=2&b=1
  ?a%2Fd=3&a%3Ae=4&a%20c=2  ?a+c=2&a%2Fd=3&a%3Ae=4     ?a+c=2&a/d=3&a:e=4
  ?x=&x=2&y=3&y=&&=4        ?x=2&y=3                   ?=4&x=&x=2&y=&y=3
  ?x=%5E%60%7B%7C%7D%5C     ?x=%5E%60%7B%7C%7D%5C      ?x=%5E%60%7B%7C%7D%5C
", header = TRUE, comment.char = "", stringsAsFactors = FALSE)

test_that("each reader writes what was seen on the second date alone", {
  for (reader in c("claude", "chatgpt")) {
    found <- query_ask("Allow: /", paste0("/g", query_seen_once$given), reader)
    want <- query_seen_once[[reader]]
    left <- is.na(want)
    expect_identical(query_path(found)[!left], paste0("/g", want[!left]),
                     info = reader)
    expect_identical(
      grepl(query_approximate, found$url_preprocessing_note, fixed = TRUE),
      left, info = reader
    )
    # What the reader rewrote is not in the list of what it left.
    expect_no_match(found$url_preprocessing_note[!left], "left as given")
  }
  # A name that is written as an escape is the same name in the check.
  for (reader in c("claude", "chatgpt")) {
    found <- query_ask("Disallow: /p/q?x=1", "/p/q?%78=1", reader)
    expect_identical(found$url_decision, "disallow", info = reader)
  }
  # A path keeps its own note where the query is rebuilt.
  both <- query_ask("Allow: /", c("/g%?x=%", "/g[?x=1"), "claude")
  expect_identical(query_path(both), c("/g%?x=%25", "/g[?x=1"))
  expect_match(both$url_preprocessing_note, "left as given, unmeasured")
})

test_that("parameters sort by what they stand for, where that is known", {
  # A space, `#`, `/`, a digit, `^`, `{` and a letter outside ASCII, in order.
  name <- c("a%20", "a%23", "a%2F", "a1", "a%5E", "a%7B", "a%C3%A9",
            "a%E6%9D%B1", "a%F0%9F%8D%8E")
  want <- sub("%20", "+", name, fixed = TRUE)
  url <- paste0("/g?", paste0(rev(name), "=1", collapse = "&"))
  found <- query_ask("Allow: /", url, "claude")
  expect_identical(query_path(found),
                   paste0("/g?", paste0(want, "=1", collapse = "&")))
  # `%2541` stands for the text `%41`, not for `A`.
  expect_identical(
    query_path(query_ask("Allow: /", "/g?B=1&%2541=1", "claude")),
    "/g?%2541=1&B=1"
  )
  # ChatGPT-User may sort by what it writes: left where that makes a difference.
  found <- query_ask("Allow: /", c("/g?a1=1&a%23=1", "/g?a/=1&a%23=1",
                                   "/g?a1=1&a/=1", "/g?a0=1&a%5E=1"),
                     "chatgpt")
  expect_identical(query_path(found), c("/g?a%23=1&a1=1", "/g?a%23=1&a/=1",
                                        "/g?a/=1&a1=1", "/g?a0=1&a%5E=1"))
  expect_identical(
    grepl(query_approximate, found$url_preprocessing_note, fixed = TRUE),
    c(FALSE, FALSE, FALSE, TRUE)
  )
})

# The second host: its rules, and whether each agent opened the page.
query_rules <- paste("Disallow:", c(
  "/a/semi?x=a;b", "/a/colon?x=a:b", "/a/comma?x=a,b", "/a/dollar?x=a$b",
  "/a/plus?x=a+b", "/b/semi?x=a%3Bb", "/b/colon?x=a%3Ab", "/b/comma?x=a%2Cb",
  "/b/dollar?x=a%24b", "/b/plus?x=a%2Bb", "/b/star?x=a%2Ab", "/p/q?x=1",
  "/p/page.html"
))
query_pages <- utils::read.table(text = "
  page               claude  chatgpt
  /ok/page.html      TRUE    TRUE
  /p/page.html       FALSE   FALSE
  /p/q?x=1           FALSE   FALSE
  /p/q?x=2           TRUE    TRUE
  /a/semi?x=a;b      TRUE    TRUE
  /a/semi?x=a%3Bb    TRUE    TRUE
  /a/colon?x=a:b     TRUE    FALSE
  /a/colon?x=a%3Ab   TRUE    FALSE
  /a/comma?x=a,b     TRUE    FALSE
  /a/comma?x=a%2Cb   TRUE    FALSE
  /a/dollar?x=a$b    TRUE    FALSE
  /a/dollar?x=a%24b  TRUE    FALSE
  /a/plus?x=a+b      FALSE   FALSE
  /a/plus?x=a%2Bb    TRUE    TRUE
  /b/semi?x=a;b      TRUE    FALSE
  /b/semi?x=a%3Bb    FALSE   FALSE
  /b/colon?x=a:b     FALSE   TRUE
  /b/colon?x=a%3Ab   FALSE   TRUE
  /b/comma?x=a,b     FALSE   TRUE
  /b/comma?x=a%2Cb   FALSE   TRUE
  /b/dollar?x=a$b    FALSE   TRUE
  /b/dollar?x=a%24b  FALSE   TRUE
  /b/plus?x=a+b      TRUE    TRUE
  /b/plus?x=a%2Bb    FALSE   FALSE
  /b/star?x=a*b      FALSE   TRUE
  /b/star?x=a%2Ab    FALSE   TRUE
  /p/q?x=1&a=1       TRUE    TRUE
  /p/q?a&x=1         FALSE   TRUE
  /p/q?x=%31         FALSE   FALSE
  /p/q?x=2&x=1       TRUE    FALSE
  /p/q?x=1&x=2       FALSE   FALSE
", header = TRUE, comment.char = "", stringsAsFactors = FALSE)

test_that("both readers answer as the agents did under rules on a query", {
  for (reader in c("claude", "chatgpt")) {
    found <- query_ask(query_rules, query_pages$page, reader)
    expect_identical(found$url_decision == "allow", query_pages[[reader]],
                     info = reader)
  }
})

# Every rule and URL that the help names, so that it can't drift from the code:
# ?robots_validation_codes on a rule with a query (#254),
# ?robots_evaluation_details and the introduction (#251).
test_that("both readers answer as the help says", {
  stops <- function(rules, paths, reader) {
    query_ask(rules, paths, reader)$url_decision == "disallow"
  }
  colon <- c("x=a:b", "x=a%3Ab")
  for (path in c("/page", "/q")) {
    for (reader in c("claude", "chatgpt")) {
      url <- paste0(path, "?x=1&a=1")
      expect_false(stops(paste0("Disallow: ", path, "?x=1"), url, reader))
      star <- paste0("Disallow: ", path, "?*x=1")
      expect_identical(
        stops(star, c(url, paste0(path, "?max=1")), reader), c(TRUE, TRUE)
      )
      both <- paste0("Disallow: ", path, "?", colon)
      urls <- paste0(path, "?", colon)
      own <- if (reader == "claude") c(FALSE, TRUE) else c(TRUE, FALSE)
      for (k in 1:2) {
        expect_identical(stops(both[[k]], urls, reader), rep(own[[k]], 2L))
      }
      expect_identical(stops(both, urls, reader), c(TRUE, TRUE))
      expect_true(stops(paste0("Disallow: ", path, "?a=1"),
                        paste0(path, "?b=2&a=1"), reader))
    }
  }
  # The tables of ?robots_evaluation_details.
  shown <- utils::read.table(text = "
    given        claude        chatgpt
    ?b=2&a=1     ?a=1&b=2      ?a=1&b=2
    ?x=2&x=1     ?x=2          ?x=1&x=2
    ?x=          -             ?x=
    ?flag        -             ?flag=
    ?x=a:b       ?x=a%3Ab      ?x=a:b
    ?x=a%3Ab     ?x=a%3Ab      ?x=a:b
    ?x=a/b       ?x=a%2Fb      ?x=a/b
    ?x=a;b       ?x=a          ?x=a%3Bb
    ?x=a%20b     ?x=a+b        ?x=a+b
    ?b_c=1&B=1&b=1  ?B=1&b=1&b_c=1  ?B=1&b=1&b_c=1
    ?f[c]=1      ?f%5Bc%5D=1   ?f[c]=1
    ?%62=1       ?b=1          ?b=1
    ?u=a%2Fb%3Fc ?u=a%2Fb%3Fc  ?u=a/b?c
    ?u=a=b       ?u=a%3Db      ?u=a%3Db
    ?x=50%       ?x=50%25      ?x=50%25
    ?x=&x=2&&=4  ?x=2          ?=4&x=&x=2
  ", header = TRUE, comment.char = "", stringsAsFactors = FALSE)
  for (reader in c("claude", "chatgpt")) {
    expect_identical(
      query_path(query_ask("Allow: /", paste0("/q", shown$given), reader)),
      sub("-$", "", paste0("/q", shown[[reader]])), info = reader
    )
  }
  # The row that does speak of a rule of this kind.
  found <- robots_validate_text(paste0(
    "User-agent: Claude-User\nUser-agent: OAI-SearchBot\n",
    "Disallow: /page?x=1\n"
  ))$diagnostics
  expect_true("rule_query_parameter_position" %in% found$code)
})

test_that("a query with a part that was not asked stays, with a note", {
  both <- c("?", "?&", "?&&", "?x='", "?x=%27", "?x=%22", "?x=%3C", "?x=%3E",
            "?x=\"", "?x=^", "?x={", "?x=\\", "?x=%00", "?x=%0A", "?x=%7F",
            "?x=%FF", "?x=%C3", "?x=%E0%80%80", "?x=%ED%A0%80", "?x=a b",
            "?b=2&a=%27", "?%27=2&a=1", paste0("?b=2&a=", strrep("a", 1024L)))
  own <- list(claude = c("?;", "?&;"),
              chatgpt = c("?x=!", "?x=(", "?x=)", "?x=%21", "?x=%28", "?x=%29",
                          "?f[c]=1", "?x=[1]", "?b=2&a=%5B", "?b%5D=2&a=1",
                          "?x=a%2Bb&x=a*b",
                          # Before `a` as written, after it as a character.
                          "?x=a&x=%C3%A9"))
  for (reader in names(own)) {
    left <- paste0("/g", c(both, own[[reader]]))
    found <- query_ask("Allow: /", left, reader)
    expect_identical(query_path(found), left, info = reader)
    expect_match(
      found$url_preprocessing_note,
      paste0("left as given, unmeasured for ", reader, ": .*",
             "query with a part that was not measured or is not modeled ",
             "[(]the answer is approximate[)]"),
      info = reader
    )
  }
  # Claude-User's own step for a `/` still runs on such a query.
  slash <- query_ask("Disallow: /g?x='a%2Fb", "/g?x='a/b", "claude")
  expect_identical(query_path(slash), "/g?x='a%2Fb")
  expect_identical(slash$url_decision, "disallow")
  expect_match(slash$url_preprocessing_note, query_approximate, fixed = TRUE)
  # At the limit a query is still rebuilt.
  long <- paste0("/g?b=2&a=", strrep("a", 1018L))
  expect_identical(nchar(sub(".*[?]", "", long)), 1024L)
  expect_identical(query_path(query_ask("Allow: /", long, "claude")),
                   paste0("/g?a=", strrep("a", 1018L), "&b=2"))
})

test_that("a query counts as equally long in every form and with a fragment", {
  # 346 bytes as given and 1,026 with each `/` as `%2F`, then one `/` less. The
  # long fragment makes a URL one that is read alone.
  for (n in c(340L, 339L)) {
    url <- paste0("/q?b=1&a=", strrep("/", n))
    found <- query_ask("Disallow: /q?a=",
                       c(url, paste0(url, "#", strrep("x", 1800L))), "claude")
    open <- n == 340L
    expect_identical(found$url_decision,
                     rep(if (open) "allow" else "disallow", 2L))
    expect_identical(grepl(query_approximate, found$url_preprocessing_note,
                           fixed = TRUE), c(open, open))
    expect_identical(sub("#.*", "", query_path(found)[[2L]]),
                     query_path(found)[[1L]])
  }
  # Far past the limit a query is left without a warning from PCRE.
  for (reader in c("claude", "chatgpt")) {
    expect_no_warning(
      found <- agent_matcher_urls_v1(paste0("/q?x=", strrep("%7E", 150000L)),
                                     reader)
    )
    expect_match(found$note, query_approximate, fixed = TRUE)
  }
})

test_that("only the query is rebuilt, and the note says so", {
  urls <- c("/a?b=%24&a=c%2c#b?d&c", "/a#?b&a", "/a", "/a?x=1", "/a/?flag",
            "/a%3Fb&a")
  label <- "query rebuilt from its parameters as %s does"
  claude <- query_ask("Allow: /", urls, "claude")
  expect_identical(
    query_path(claude),
    c("/a?a=c%2C&b=%24#b?d&c", "/a#?b&a", "/a", "/a?x=1", "/a/", "/a%3Fb&a")
  )
  expect_identical(
    grepl(sprintf(label, "Claude-User"), claude$url_preprocessing_note),
    c(TRUE, FALSE, FALSE, FALSE, TRUE, FALSE)
  )
  chatgpt <- query_ask("Allow: /", urls, "chatgpt")
  expect_identical(
    query_path(chatgpt),
    c("/a?a=c,&b=$#b?d&c", "/a#?b&a", "/a", "/a?x=1", "/a/?flag=", "/a%3Fb&a")
  )
  expect_identical(
    grepl(sprintf(label, "ChatGPT-User"), chatgpt$url_preprocessing_note),
    c(TRUE, FALSE, FALSE, FALSE, TRUE, FALSE)
  )
  # Without a "/" before the "?" there is no path, and nothing is rebuilt.
  bare <- robots_evaluate_text_v1("", "example.com?b=1&a=1",
                                  reader = "claude")$results
  expect_identical(bare$matcher_url, "example.com?b=1&a=1")
})

test_that("Claude-User's second form of a path has the rebuilt query too", {
  found <- query_ask("Disallow: /c%24d?a=1&b=2",
                     c("/c%24d?b=2&a=1", "/c$d?b=2&a=1"), "claude")
  expect_identical(found$url_decision, c("disallow", "allow"))
  expect_identical(query_path(found), c("/c%24d?a=1&b=2", "/c$d?a=1&b=2"))
})

test_that("a rebuilt query comes out of a second pass unchanged", {
  set.seed(251)
  piece <- c("a", "b", "x", "1", "9", "-", "~", "+", ":", ",", "$", "*", "/",
             ";", ".", "_", "?", "@", "%", "%3D", "%3f", "%40", "%26", "%23",
             "%25", "%5c", "%7B", "%2E", "%20",
             "%2B", "%3b", "%3B", "%3A", "%2c", "%24", "%2A",
             "%2f", "%7E", "%41", "%7a", "%C3%A9", "%e6%9d%b1")
  one <- function(k) paste(sample(piece, k, TRUE), collapse = "")
  query <- vapply(sample(1:4, 4000L, TRUE), function(n) {
    paste0(sample(c("a", "b", "x", "xy", "", "A", "a_", "%61", "a%23", "%25b",
                    "%C3%A9"), n, TRUE),
           vapply(seq_len(n), function(i) {
             if (stats::runif(1) < 0.2) "" else paste0("=", one(sample(0:4, 1)))
           }, ""), collapse = "&")
  }, "")
  for (reader in c("claude", "chatgpt")) {
    once <- agent_rebuilt_queries_v1(query, reader)
    expect_gt(sum(!is.na(once)), 1000L)
    some <- once[!is.na(once) & nzchar(once)]
    expect_identical(agent_rebuilt_queries_v1(substring(some, 2L), reader),
                     some)
    # Alone as together.
    at <- sample(length(query), 200L)
    expect_identical(
      vapply(query[at], agent_rebuilt_queries_v1, "", reader,
             USE.NAMES = FALSE),
      once[at]
    )
  }
})

test_that("the two steps run in the catalog's order, under any reader", {
  url <- "/q?b=2&b=1&a=c:d&flag"
  ask <- function(steps, reader = "claude", path = url) {
    query_ask("Allow: /", path, reader, url_steps = steps)
  }
  claude <- "/q?a=c%3Ad&b=2"
  chatgpt <- "/q?a=c:d&b=1&b=2&flag="
  # Claude-User's first, whoever's reader it is and however they are given: the
  # repeat and the flag are gone before ChatGPT-User's rules see them.
  both <- c("rebuild_query_claude", "rebuild_query_chatgpt")
  for (reader in c("claude", "chatgpt", "gemini")) {
    for (steps in list(both, rev(both))) {
      found <- ask(steps, reader)
      expect_identical(query_path(found), "/q?a=c:d&b=2", info = reader)
      expect_identical(found$url_preprocessing_note, paste0(
        "query rebuilt from its parameters as Claude-User does; ",
        "query rebuilt from its parameters as ChatGPT-User does; ",
        "custom url_steps recipe, not a measured reader surface: ",
        "rebuild_query_claude, rebuild_query_chatgpt"
      ))
    }
    # One of them in any reader does what it does in its own.
    expect_identical(query_path(ask(both[[1L]], reader)), claude)
    expect_identical(query_path(ask(both[[2L]], reader)), chatgpt)
  }
  # Alone, each does what the reader's earlier steps would have done.
  expect_identical(query_path(ask(both[[1L]], path = "/q?x=a/b")),
                   "/q?x=a%2Fb")
  expect_identical(query_path(ask(both[[2L]], path = "/q?x=%2b")),
                   "/q?x=%2B")
  # After `encode_query_slash`, and after the WHATWG reading.
  expect_identical(
    query_path(ask(c("rebuild_query_chatgpt", "encode_query_slash"),
                   path = "/q?b=1&a=c:")),
    "/q?a=c:&b=1"
  )
  expect_identical(
    query_path(ask(c("rebuild_query_claude", "whatwg_serialize"),
                   path = "/p/../q?b='&a=1")),
    "/q?b=%27&a=1"
  )
  engine <- robots_evaluate_text_v1(
    "User-agent: *\n", "https://example.com/q?b=1&a=:", "Googlebot",
    reader = "google", url_steps = both[[1L]]
  )$results
  expect_identical(engine$matcher_url, "https://example.com/q?a=%3A&b=1")
  # A query that is left is marked here as well, once for each step.
  left <- ask(both, "gemini", "/q?b=1&a='")
  expect_identical(query_path(left), "/q?b=1&a='")
  expect_identical(left$url_preprocessing_note, paste0(
    "left as given, unmeasured for claude: query with a part that was not ",
    "measured or is not modeled (the answer is approximate); ",
    "left as given, unmeasured for chatgpt: query with a part that was not ",
    "measured or is not modeled (the answer is approximate); ",
    "custom url_steps recipe, not a measured reader surface: ",
    "rebuild_query_claude, rebuild_query_chatgpt"
  ))
})

test_that("a row on a rule for a query says what Claude-User makes of a flag", {
  note <- "no rule tells the two apart for it[.]$"
  row <- function(agents, ..., code) {
    found <- robots_validate_text(paste0(
      c(paste("User-agent:", agents), ...), "\n", collapse = ""
    ))$diagnostics
    found$message[found$code == code]
  }
  end <- "rule_end_anchor_query"
  open <- "allow_end_anchor_query"
  # The line that the row names leaves `/q?flag` open to Claude-User.
  expect_match(row("Claude-User", "Disallow: /q?$", code = end), note)
  expect_match(row(c("a", "Claude-User"), "Disallow: /q?$", code = end), note)
  found <- query_ask(c("Disallow: /q?$", "Disallow: /q?"),
                     c("/q?flag", "/q?x=", "/q?x=1"), "claude")
  expect_identical(found$url_decision, c("allow", "allow", "disallow"))
  # With `/q$` the rule itself blocks that one.
  expect_no_match(row("Claude-User", "Disallow: /q$", code = end), note)
  found <- query_ask(c("Disallow: /q$", "Disallow: /q?"),
                     c("/q?flag", "/q?x=", "/q?x=1"), "claude")
  expect_identical(found$url_decision, rep("disallow", 3L))
  # An Allow for the URL without a query opens it.
  rules <- c("Disallow: /", "Allow: /q$")
  expect_match(row("Claude-User", rules, code = open), note)
  expect_identical(
    query_ask(rules, c("/q?flag", "/q?x=", "/q?x=1"), "claude")$url_decision,
    c("allow", "allow", "disallow")
  )
  # Not on a folder: Claude-User checks `/x/` as `/x`, and `/x/?flag` is open.
  rules <- c("Disallow: /x/?$", "Disallow: /x$")
  expect_no_match(row("Claude-User", rules, code = end), note)
  expect_identical(
    query_ask(rules, c("/x/", "/x/?flag"), "claude")$url_decision,
    c("disallow", "allow")
  )
  expect_no_match(row("Claude-User", "Disallow: /", "Allow: /x/$", code = open),
                  note)
  expect_match(row("Claude-User", "Disallow: /", "Allow: /$", code = open),
               note)
  # Not where the group doesn't name it, and not for ChatGPT-User.
  expect_no_match(row("a", "Disallow: /q?$", code = end), note)
  expect_no_match(row("OAI-SearchBot", rules, code = open), note)
})
