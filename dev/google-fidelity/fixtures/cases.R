# Synthesized fixtures for the Google fidelity audit (ROBO-deehqhlc).
#
# Sourced by tests/testthat/test-google-fidelity-deehqhlc.R and by the dev-only
# differential, dev/google-fidelity/differential.R. Every body, token and URL
# here is synthesized; hosts are example.com.
#
# Each case carries the answer of the pristine upstream google/robotstxt engine
# at 22b355ff855419e6a3ff8ff09c0ad7fdb17116f9
# (`RobotsMatcher::OneAgentAllowedByRobots()` on the raw body bytes, then
# `matching_line()`): `ref_allowed` and `ref_line`, 0 when no rule matched.
# The differential re-derives both from the reference binary and fails on any
# drift, so the recorded answers stay the reference's, not robotstxtr's. It
# also fails where gf_check_rows() below finds a row that differs outside the
# gf_expected table, differs from the answer the table lists, or agrees with
# the reference where the table lists a difference.
#
# `paths` names the robotstxtr entry points a case can reach: a body with a
# NUL byte cannot be an R string, so it reaches only the fetched paths.
#
# Source this file into an environment that can see the package namespace and
# tests/testthat/helper-fake-ssrfr.R (the test file's own environment, or the
# differential's), never into globalenv.

gf_text_paths <- c("v1_text", "text")
gf_url_paths <- c("url", "v1_url")
gf_all_paths <- c(gf_text_paths, gf_url_paths)
# The legacy paths, which match the URL as given. The v1 paths preprocess it
# first (url_normalization = "rfc3986" by default, design/adr/0002), which
# drops userinfo: the `userinfo` cases reach these two only (ROBO-vxmeoqcr).
gf_given_url_paths <- c("text", "url")

gf_b <- function(...) charToRaw(paste0(...))

# "User-agent: *\n" and one comment line, sized so that `tail` starts at byte
# `at + 1`; then `tail`, then, when `size` is given, a run of "#" with no line
# break up to `size` bytes.
gf_edge_body <- function(tail, at, size = NULL) {
  agent <- charToRaw("User-agent: *\n")
  head <- c(agent, rep(charToRaw("#"), at - length(agent) - 1L), gf_b("\n"))
  body <- c(head, charToRaw(tail))
  if (!is.null(size)) {
    body <- c(body, rep(charToRaw("#"), size - length(body)))
  }
  body
}

gf_case <- function(id, family, body, token, url, ref_allowed, ref_line,
                    paths = gf_all_paths) {
  list(
    id = id, family = family, body = body, token = token, url = url,
    ref_allowed = as.logical(ref_allowed), ref_line = as.integer(ref_line),
    paths = paths
  )
}

gf_target_body <- c(
  gf_b("User-agent: *\n"),
  gf_b("Disallow: /search?q=\n"),
  gf_b("Disallow: /frag\n"),
  gf_b("Disallow: /a%2Fb\n"),
  gf_b("Disallow: /a%2fc\n"),
  gf_b("Disallow: /caf"), as.raw(c(0xc3, 0xa9)), gf_b("\n"),
  gf_b("Disallow: /na%C3%AFve\n"),
  gf_b("Disallow: /p;jsessionid\n"),
  gf_b("Disallow: /x%3Ay\n"),
  gf_b("Disallow: /$\n")
)

gf_pattern_body <- gf_b(
  "User-agent: *\n",
  "Disallow: /*.pdf$\n",
  "Disallow: /tmp*/cache\n",
  "Allow: /tmp/public*\n",
  "Disallow: /end$\n",
  "Disallow: /a*b*c\n",
  "Allow: /**/ok$\n",
  "Disallow: /page\n",
  "Allow: /page\n",
  "Disallow: /lit$x\n"
)

gf_agent_body <- gf_b(
  "User-agent: Googlebot\n",
  "Disallow: /g\n",
  "\n",
  "User-agent: *\n",
  "Disallow: /star\n",
  "\n",
  "User-agent: googlebot-news\n",
  "Disallow: /news\n"
)

gf_split_body <- gf_b(
  "User-agent: FooBot\n",
  "Sitemap: https://example.com/sitemap.xml\n",
  "Disallow: /a\n",
  "# a comment between rules\n",
  "Crawl-delay: 5\n",
  "\n",
  "Disallow: /b\n",
  "User-agent: BarBot\n",
  "Disallow: /c\n",
  "User-agent: FooBot\n",
  "Disallow: /d\n"
)

# "Disallow: /" and one Allow, on lines 2 and 3: the body of most `index`
# cases (ROBO-yuqtnqbj).
gf_index_body <- function(allow) {
  gf_b("User-agent: *\nDisallow: /\nAllow: ", allow, "\n")
}

gf_long_rule <- strrep("a", 20000L)
gf_long_body <- gf_b(
  "User-agent: *\nDisallow: /", gf_long_rule, "\nDisallow: /b\n"
)

# One rule line, "Disallow /x", `n` spaces, then ": /y" (ROBO-vxmeoqcr). The
# reference keeps the first 16,663 bytes of a line (kMaxLineLen - 1), and
# "Disallow /x" is 11 bytes, so `n` decides how much of ": /y" survives.
gf_truncation_body <- function(n) {
  gf_b("User-agent: *\nDisallow /x", strrep(" ", n), ": /y\n")
}

gf_cases <- function() {
  private <- gf_b("User-agent: *\nDisallow: /private\n")
  list(
    # --- Class 1: an Allow/Disallow with an empty value -------------------
    gf_case("ev-disallow", "empty_value",
            gf_b("User-agent: FooBot\nDisallow:\n"),
            "FooBot", "https://example.com/x", 1, 2),
    gf_case("ev-allow", "empty_value",
            gf_b("User-agent: FooBot\nAllow:\n"),
            "FooBot", "https://example.com/x", 1, 2),
    gf_case("ev-both", "empty_value",
            gf_b("User-agent: FooBot\nDisallow:\nAllow:\n"),
            "FooBot", "https://example.com/x", 1, 3),
    gf_case("ev-comment", "empty_value",
            gf_b("User-agent: *\nDisallow: # nothing after the colon\n"),
            "FooBot", "https://example.com/x", 1, 2),
    gf_case("ev-beside-rule-miss", "empty_value",
            gf_b("User-agent: FooBot\nDisallow:\nDisallow: /private\n"),
            "FooBot", "https://example.com/public", 1, 2),
    gf_case("ev-beside-rule-hit", "empty_value",
            gf_b("User-agent: FooBot\nDisallow:\nDisallow: /private\n"),
            "FooBot", "https://example.com/private", 0, 3),

    # --- The 512,000-byte window and the complete-line cut ----------------
    # A rule wholly after the window, before byte 524,288: past the URL
    # path's default 512,000 cut, inside an explicit 524,288 one.
    gf_case("win-after", "window",
            gf_edge_body("Disallow: /after\n", 520000L),
            "FooBot", "https://example.com/after", 0, 3),
    # A rule after byte 524,288: past an explicit 524,288-byte cut too.
    gf_case("win-after-ceiling", "window",
            gf_edge_body("Disallow: /after\n", 530000L),
            "FooBot", "https://example.com/after", 0, 3),
    # A rule line straddling byte 512,000.
    gf_case("win-straddle", "window",
            gf_edge_body("Disallow: /private-drafts/\n", 512000L - 11L),
            "FooBot", "https://example.com/private-drafts/x", 0, 3),
    # Its first 11 bytes, "Disallow: /", are not a rule of their own.
    gf_case("win-straddle-prefix", "window",
            gf_edge_body("Disallow: /private-drafts/\n", 512000L - 11L),
            "FooBot", "https://example.com/public", 1, 0),
    # The rule ends at byte 512,000; its LF is byte 512,001.
    gf_case("win-edge-lf-outside", "window",
            gf_edge_body("Disallow: /private\n", 512000L - 18L, 600000L),
            "FooBot", "https://example.com/private", 0, 3),
    # The rule's LF is byte 512,000.
    gf_case("win-edge-lf-inside", "window",
            gf_edge_body("Disallow: /private\n", 512000L - 19L, 600000L),
            "FooBot", "https://example.com/private", 0, 3),

    # --- URL target extraction --------------------------------------------
    gf_case("url-query", "target", gf_target_body,
            "FooBot", "https://example.com/search?q=robots", 0, 2),
    gf_case("url-query-absent", "target", gf_target_body,
            "FooBot", "https://example.com/search", 1, 0),
    gf_case("url-fragment", "target", gf_target_body,
            "FooBot", "https://example.com/frag#section", 0, 3),
    gf_case("url-fragment-before-path", "target", gf_target_body,
            "FooBot", "https://example.com#/frag", 0, 10),
    gf_case("url-empty-path-query", "target", gf_target_body,
            "FooBot", "https://example.com?x=1", 1, 0),
    gf_case("url-bare-origin", "target", gf_target_body,
            "FooBot", "https://example.com", 0, 10),
    gf_case("url-root", "target", gf_target_body,
            "FooBot", "https://example.com/", 0, 10),
    gf_case("url-port-origin", "target", gf_target_body,
            "FooBot", "https://example.com:8443", 0, 10),
    gf_case("url-pct2f-upper", "target", gf_target_body,
            "FooBot", "https://example.com/a%2Fb", 0, 4),
    gf_case("url-pct2f-lower", "target", gf_target_body,
            "FooBot", "https://example.com/a%2fb", 1, 0),
    gf_case("url-pct2f-slash", "target", gf_target_body,
            "FooBot", "https://example.com/a/b", 1, 0),
    gf_case("url-lower-rule-upper-url", "target", gf_target_body,
            "FooBot", "https://example.com/a%2Fc", 0, 5),
    gf_case("url-lower-rule-lower-url", "target", gf_target_body,
            "FooBot", "https://example.com/a%2fc", 1, 0),
    gf_case("url-nonascii-raw", "target", gf_target_body,
            "FooBot", "https://example.com/caf\u00e9", 1, 0),
    gf_case("url-nonascii-escaped-upper", "target", gf_target_body,
            "FooBot", "https://example.com/caf%C3%A9", 0, 6),
    gf_case("url-nonascii-escaped-lower", "target", gf_target_body,
            "FooBot", "https://example.com/caf%c3%a9", 1, 0),
    gf_case("url-escaped-rule-raw-url", "target", gf_target_body,
            "FooBot", "https://example.com/na\u00efve", 1, 0),
    gf_case("url-escaped-rule-escaped-url", "target", gf_target_body,
            "FooBot", "https://example.com/na%C3%AFve", 0, 7),
    gf_case("url-params", "target", gf_target_body,
            "FooBot", "https://example.com/p;jsessionid=1", 0, 8),
    gf_case("url-params-absent", "target", gf_target_body,
            "FooBot", "https://example.com/p", 1, 0),
    gf_case("url-escaped-colon-raw-url", "target", gf_target_body,
            "FooBot", "https://example.com/x:y", 1, 0),

    # --- `$` and `*` --------------------------------------------------------
    gf_case("pat-star-dollar", "pattern", gf_pattern_body,
            "FooBot", "https://example.com/doc.pdf", 0, 2),
    gf_case("pat-star-dollar-query", "pattern", gf_pattern_body,
            "FooBot", "https://example.com/doc.pdf?v=2", 1, 0),
    gf_case("pat-mid-star", "pattern", gf_pattern_body,
            "FooBot", "https://example.com/tmp1/cache", 0, 3),
    gf_case("pat-allow-star", "pattern", gf_pattern_body,
            "FooBot", "https://example.com/tmp/public/cache", 1, 4),
    gf_case("pat-dollar", "pattern", gf_pattern_body,
            "FooBot", "https://example.com/end", 0, 5),
    gf_case("pat-dollar-longer", "pattern", gf_pattern_body,
            "FooBot", "https://example.com/endx", 1, 0),
    gf_case("pat-two-stars", "pattern", gf_pattern_body,
            "FooBot", "https://example.com/a1b2c3", 0, 6),
    gf_case("pat-double-star-dollar", "pattern", gf_pattern_body,
            "FooBot", "https://example.com/x/ok", 1, 7),
    gf_case("pat-tie-allow-wins", "pattern", gf_pattern_body,
            "FooBot", "https://example.com/page", 1, 9),
    gf_case("pat-inner-dollar-literal", "pattern", gf_pattern_body,
            "FooBot", "https://example.com/lit$x", 0, 10),

    # --- The index.htm Allow fallback (ROBO-yuqtnqbj) ---------------------
    # RobotsMatcher::HandleAllow(): an Allow that does not match is retried
    # as `<value up to its last "/">$` when the value from that last "/"
    # starts with "/index.htm" (case-sensitive, any suffix). The last "/" is
    # searched over the whole value, query included. HandleDisallow() has no
    # such branch. Each case's trailing comment is its id in the source-audit
    # scratch run (ROBO-rwxhhkrv), for ROBO-lohuovpm and ROBO-tnbhhzvk, or
    # `added here` for a case recorded later from the same reference.
    # Qualifying suffixes: the directory is allowed, on the Allow's line.
    gf_case("idx-htm", "index", gf_index_body("/d/index.htm"),
            "FooBot", "https://example.com/d/", 1, 3),            # index-0
    gf_case("idx-html", "index", gf_index_body("/d/index.html"),
            "FooBot", "https://example.com/d/", 1, 3),            # index-3
    gf_case("idx-htm-suffix", "index", gf_index_body("/d/index.htmXYZ"),
            "FooBot", "https://example.com/d/", 1, 3),            # index-6
    gf_case("idx-html-bak", "index", gf_index_body("/d/index.html.bak"),
            "FooBot", "https://example.com/d/", 1, 3),            # index-9
    gf_case("idx-htm-query", "index", gf_index_body("/d/index.htm?x=1"),
            "FooBot", "https://example.com/d/", 1, 3),            # index-12
    gf_case("idx-htm-dollar", "index", gf_index_body("/d/index.htm$"),
            "FooBot", "https://example.com/d/", 1, 3),            # index-15
    gf_case("idx-htm-pct2f", "index", gf_index_body("/d/index.htm%2Fchild"),
            "FooBot", "https://example.com/d/", 1, 3),            # index-27
    # Non-qualifying: a capital I, a short suffix, a "/" after index.htm.
    gf_case("idx-upper", "index", gf_index_body("/d/Index.html"),
            "FooBot", "https://example.com/d/", 0, 2),            # index-18
    gf_case("idx-short", "index", gf_index_body("/d/index.ht"),
            "FooBot", "https://example.com/d/", 0, 2),            # index-21
    gf_case("idx-htm-child", "index", gf_index_body("/d/index.htm/child"),
            "FooBot", "https://example.com/d/", 0, 2),            # index-24
    # The retried pattern ends in `$`: the directory with a query, and the
    # rest of the directory, stay disallowed.
    gf_case("idx-html-dir-query", "index", gf_index_body("/d/index.html"),
            "FooBot", "https://example.com/d/?q=1", 0, 2),        # index-4
    gf_case("idx-html-neighbor", "index", gf_index_body("/d/index.html"),
            "FooBot", "https://example.com/d/x", 0, 2),           # index-5
    gf_case("idx-htm-suffix-dir-query", "index",
            gf_index_body("/d/index.htmXYZ"),
            "FooBot", "https://example.com/d/?q=1", 0, 2),        # index-7
    gf_case("idx-htm-suffix-neighbor", "index",
            gf_index_body("/d/index.htmXYZ"),
            "FooBot", "https://example.com/d/x", 0, 2),           # index-8
    # The retried `/d/$` has the priority of its own length, 4: it beats
    # `Disallow: /d/` (3) and loses to `Disallow: /d/*$` (5). The scratch run
    # named the first `index-priority-tie`, though it is no tie.
    gf_case("idx-priority-beats", "index",
            gf_b("User-agent: *\nDisallow: /d/\nAllow: /d/index.htmXYZ\n"),
            "FooBot", "https://example.com/d/", 1, 3),  # index-priority-tie
    gf_case("idx-priority-loses", "index",
            gf_b("User-agent: *\nDisallow: /d/*$\nAllow: /d/index.htmXYZ\n"),
            "FooBot", "https://example.com/d/", 0, 2),  # index-priority-loses
    # A Disallow of index.html does not close its directory.
    gf_case("idx-disallow-asymmetry", "index",
            gf_b("User-agent: *\nDisallow: /d/index.html\n"),
            "FooBot", "https://example.com/d/", 1, 0),  # index-asymmetry
    # A "/" in the query is the last "/": the fallback reads from it.
    gf_case("idx-query-slash-target", "index",
            gf_index_body("/a?q=/index.html"),
            "FooBot", "https://example.com/a?q=/", 1, 3),  # review-index-95
    gf_case("idx-query-slash-not-dir", "index",
            gf_index_body("/a?q=/index.html"),
            "FooBot", "https://example.com/a/", 0, 2),     # review-index-96
    gf_case("idx-query-slash-blocks", "index",
            gf_index_body("/d/index.html?q=/x"),
            "FooBot", "https://example.com/d/", 0, 2),     # review-index-97
    gf_case("idx-query-no-slash", "index",
            gf_index_body("/d/index.html?q=x"),
            "FooBot", "https://example.com/d/", 1, 3),     # review-index-98
    gf_case("idx-query-index-twice", "index",
            gf_index_body("/d/index.htm?x=/index.html"), "FooBot",
            "https://example.com/d/index.htm?x=/", 1, 3),  # review-index-99
    # The named file itself: a direct match, no fallback.
    gf_case("idx-direct", "index", gf_index_body("/d/index.html"), "FooBot",
            "https://example.com/d/index.html", 1, 3),     # review-index-100
    # The site root, a nested directory and its parent, a trailing "/" after
    # index.html, and the directory with an empty query.
    gf_case("idx-root", "index", gf_index_body("/index.html"),
            "FooBot", "https://example.com/", 1, 3),       # added here
    gf_case("idx-nested", "index", gf_index_body("/a/b/index.html"),
            "FooBot", "https://example.com/a/b/", 1, 3),   # added here
    gf_case("idx-nested-parent", "index", gf_index_body("/a/b/index.html"),
            "FooBot", "https://example.com/a/", 0, 2),     # added here
    gf_case("idx-trailing-slash", "index", gf_index_body("/d/index.html/"),
            "FooBot", "https://example.com/d/", 0, 2),     # added here
    gf_case("idx-html-dir-empty-query", "index", gf_index_body("/d/index.html"),
            "FooBot", "https://example.com/d/?", 0, 2),    # added here

    # --- User-agent edge cases --------------------------------------------
    gf_case("ua-exact", "agent", gf_agent_body,
            "Googlebot", "https://example.com/g", 0, 2),
    gf_case("ua-lower", "agent", gf_agent_body,
            "googlebot", "https://example.com/g", 0, 2),
    gf_case("ua-upper", "agent", gf_agent_body,
            "GOOGLEBOT", "https://example.com/g", 0, 2),
    gf_case("ua-image-not-parent", "agent", gf_agent_body,
            "Googlebot-Image", "https://example.com/g", 1, 0),
    gf_case("ua-image-star", "agent", gf_agent_body,
            "Googlebot-Image", "https://example.com/star", 0, 5),
    gf_case("ua-news-own", "agent", gf_agent_body,
            "Googlebot-News", "https://example.com/news", 0, 8),
    gf_case("ua-news-not-parent", "agent", gf_agent_body,
            "Googlebot-News", "https://example.com/g", 1, 0),
    gf_case("ua-caller-version", "agent", gf_agent_body,
            "Googlebot/2.1", "https://example.com/star", 0, 5),
    gf_case("ua-caller-version-own", "agent", gf_agent_body,
            "Googlebot/2.1", "https://example.com/g", 1, 0),
    gf_case("ua-unknown", "agent", gf_agent_body,
            "ExampleBot", "https://example.com/star", 0, 5),
    gf_case("ua-caller-space", "agent", gf_agent_body,
            "Googlebot Image", "https://example.com/star", 0, 5),
    gf_case("ua-file-version", "agent",
            gf_b("User-agent: Googlebot/2.1\nDisallow: /v\n"),
            "Googlebot", "https://example.com/v", 0, 2),
    gf_case("ua-split-sitemap", "agent", gf_split_body,
            "FooBot", "https://example.com/a", 0, 3),
    gf_case("ua-split-blank", "agent", gf_split_body,
            "FooBot", "https://example.com/b", 0, 7),
    gf_case("ua-repeat-merged", "agent", gf_split_body,
            "FooBot", "https://example.com/d", 0, 11),
    gf_case("ua-other-group", "agent", gf_split_body,
            "FooBot", "https://example.com/c", 1, 0),
    gf_case("ua-shared-group", "agent",
            gf_b("User-agent: FooBot\nUser-agent: BarBot\nDisallow: /s\n"),
            "BarBot", "https://example.com/s", 0, 3),
    gf_case("ua-rule-before-agent", "agent",
            gf_b("Disallow: /early\nUser-agent: *\nDisallow: /late\n"),
            "FooBot", "https://example.com/early", 1, 0),

    # --- Line endings and the BOM -----------------------------------------
    gf_case("eol-crlf", "eol",
            gf_b("User-agent: *\r\nDisallow: /a\r\nAllow: /a/b\r\n"),
            "FooBot", "https://example.com/a/b", 1, 3),
    gf_case("eol-cr", "eol",
            gf_b("User-agent: *\rDisallow: /a\rAllow: /a/b\r"),
            "FooBot", "https://example.com/a/b", 1, 3),
    gf_case("eol-cr-disallow", "eol",
            gf_b("User-agent: *\rDisallow: /a\rAllow: /a/b\r"),
            "FooBot", "https://example.com/a/c", 0, 2),
    gf_case("eol-mixed", "eol",
            gf_b("User-agent: *\r\n\rDisallow: /a\n\r\nDisallow: /b"),
            "FooBot", "https://example.com/b", 0, 5),
    gf_case("eol-bom", "eol",
            c(as.raw(c(0xef, 0xbb, 0xbf)),
              gf_b("User-agent: *\nDisallow: /a\n")),
            "FooBot", "https://example.com/a", 0, 2),
    gf_case("eol-bom-crlf", "eol",
            c(as.raw(c(0xef, 0xbb, 0xbf)),
              gf_b("User-agent: *\r\nDisallow: /a\r\n")),
            "FooBot", "https://example.com/a", 0, 2),

    # --- Invalid UTF-8 in a rule ------------------------------------------
    gf_case("utf8-latin1-rule", "utf8",
            c(gf_b("User-agent: *\nDisallow: /caf"), as.raw(0xe9),
              gf_b("\nDisallow: /b"), as.raw(c(0xff, 0xfe)), gf_b("\n")),
            "FooBot", "https://example.com/caf%E9", 0, 2),
    gf_case("utf8-bad-bytes-rule", "utf8",
            c(gf_b("User-agent: *\nDisallow: /caf"), as.raw(0xe9),
              gf_b("\nDisallow: /b"), as.raw(c(0xff, 0xfe)), gf_b("\n")),
            "FooBot", "https://example.com/b%FF%FE", 0, 3),
    gf_case("utf8-bad-byte-agent", "utf8",
            c(gf_b("User-agent: Foo"), as.raw(0xff),
              gf_b("Bot\nDisallow: /x\n")),
            "Foo", "https://example.com/x", 0, 2),

    # --- Long lines (upstream keeps 16,663 bytes of a line) ---------------
    gf_case("long-rule-prefix", "long", gf_long_body,
            "FooBot", paste0("https://example.com/", gf_long_rule), 0, 2),
    # Shorter than the rule, longer than the part upstream keeps.
    gf_case("long-rule-cut-url", "long", gf_long_body,
            "FooBot", paste0("https://example.com/", strrep("a", 17000L)),
            0, 2),
    gf_case("long-rule-short-url", "long", gf_long_body,
            "FooBot", "https://example.com/aa", 1, 0),
    gf_case("long-rule-next-line", "long", gf_long_body,
            "FooBot", "https://example.com/b", 0, 3),
    gf_case("long-comment-then-rule", "long",
            gf_b("User-agent: *\n#", strrep("c", 40000L), "\nDisallow: /b\n"),
            "FooBot", "https://example.com/b", 0, 3),

    # --- Directive typos Google accepts -----------------------------------
    gf_case("typo-dissallow", "typo",
            gf_b("useragent: FooBot\nDissallow: /t1\nDisalow: /t2\n",
                 "Disallaw: /t3\nDiasllow: /t4\nDissalow: /t5\n",
                 "Allowance: /t1/ok\n"),
            "FooBot", "https://example.com/t1", 0, 2),
    gf_case("typo-allow-prefix", "typo",
            gf_b("useragent: FooBot\nDissallow: /t1\nDisalow: /t2\n",
                 "Disallaw: /t3\nDiasllow: /t4\nDissalow: /t5\n",
                 "Allowance: /t1/ok\n"),
            "FooBot", "https://example.com/t1/ok", 1, 7),
    gf_case("typo-diasllow", "typo",
            gf_b("useragent: FooBot\nDissallow: /t1\nDisalow: /t2\n",
                 "Disallaw: /t3\nDiasllow: /t4\nDissalow: /t5\n",
                 "Allowance: /t1/ok\n"),
            "FooBot", "https://example.com/t4", 0, 5),
    gf_case("typo-user-agent-space", "typo",
            gf_b("user agent: FooBot\nDisallow: /x\n"),
            "FooBot", "https://example.com/x", 0, 2),
    gf_case("typo-no-colon", "typo",
            gf_b("User-agent FooBot\nDisallow /x\n"),
            "FooBot", "https://example.com/x", 0, 2),
    gf_case("typo-spacing", "typo",
            gf_b("  User-Agent :  FooBot  \n\tdisallow\t:\t/x  \n"),
            "FooBot", "https://example.com/x", 0, 2),

    # --- The colon, and the missing-colon recovery (ROBO-vxmeoqcr) --------
    # RobotsTxtParser::GetKeyAndValueFrom() strips the comment, then splits
    # at the first ":". Only a line with no colon falls back to the first
    # space or tab, and then refuses a value with a second space- or
    # tab-separated token. The key is a Disallow when it starts with one, so
    # "Disallow /ignored" is a Disallow key and "/target" its value. Each
    # trailing comment is the case's id in the source-audit scratch run, as
    # in the index family; `typo-no-colon` above is scratch colon-48.
    gf_case("colon-redirect-target", "colon",
            gf_b("User-agent: *\nDisallow /ignored:/target\n"),
            "FooBot", "https://example.com/target", 0, 2),  # review-colon-101
    gf_case("colon-redirect-source", "colon",
            gf_b("User-agent: *\nDisallow /ignored:/target\n"),
            "FooBot", "https://example.com/ignored", 1, 0), # review-colon-102
    gf_case("colon-in-value-prefix", "colon",
            gf_b("User-agent: *\nDisallow /x:y\n"),
            "FooBot", "https://example.com/x", 1, 0),       # colon-51
    gf_case("colon-in-value-whole", "colon",
            gf_b("User-agent: *\nDisallow /x:y\n"),
            "FooBot", "https://example.com/x:y", 1, 0),     # review-colon-103
    # The control: with its own colon, "/x:y" is the value.
    gf_case("colon-proper-control", "colon",
            gf_b("User-agent: *\nDisallow: /x:y\n"),
            "FooBot", "https://example.com/x:y", 0, 2),     # review-colon-104
    gf_case("colon-missing-two-tokens", "colon",
            gf_b("User-agent: *\nDisallow /x extra\n"),
            "FooBot", "https://example.com/x",
            1, 0),                             # colon-49, review-colon-105
    gf_case("colon-missing-comment", "colon",
            gf_b("User-agent: *\nDisallow /x # ignored\n"),
            "FooBot", "https://example.com/x",
            0, 2),                             # colon-52, review-colon-106

    # --- Whitespace in the recovery: VT and tab (ROBO-vxmeoqcr) -----------
    # The fallback separators are space and tab (kWhite); a vertical tab is
    # not one, though the key is trimmed with AsciiIsSpace(), which strips it.
    gf_case("ws-vt-separator", "whitespace",
            gf_b("User-agent: *\nDisallow\v/x\n"),
            "FooBot", "https://example.com/x", 1, 0),  # review-whitespace-114
    gf_case("ws-vt-before-colon", "whitespace",
            gf_b("User-agent: *\nDisallow\v:/x\n"),
            "FooBot", "https://example.com/x", 0, 2),  # review-whitespace-115
    gf_case("ws-vt-in-value", "whitespace",
            gf_b("User-agent: *\nDisallow /x\vextra\n"),
            "FooBot", "https://example.com/x", 1, 0),  # colon-53
    gf_case("ws-tab-second-token", "whitespace",
            gf_b("User-agent: *\nDisallow /x\textra\n"),
            "FooBot", "https://example.com/x", 1, 0),  # colon-50

    # --- One line cut at 16,663 bytes (ROBO-vxmeoqcr) ---------------------
    # gf_truncation_body(n): the colon is byte 11 + n + 1 of the line. N=1 is
    # the short control; 16,648 keeps ": /y" whole (the line is exactly
    # 16,663 bytes); 16,649 keeps ": /"; 16,650 keeps ": "; 16,651 keeps ":"
    # (an empty value, class 1); 16,652 keeps no colon, so the recovery reads
    # "Disallow /x".
    gf_case("trunc-short-x", "truncation", gf_truncation_body(1L),
            "FooBot", "https://example.com/x", 1, 0),  # added here
    gf_case("trunc-short-y", "truncation", gf_truncation_body(1L),
            "FooBot", "https://example.com/y", 0, 2),  # added here
    gf_case("trunc-whole-x", "truncation", gf_truncation_body(16648L),
            "FooBot", "https://example.com/x",
            1, 0),                             # review-truncation-fullvalue-120
    gf_case("trunc-whole-y", "truncation", gf_truncation_body(16648L),
            "FooBot", "https://example.com/y",
            0, 2),                             # review-truncation-fullvalue-121
    gf_case("trunc-slash-x", "truncation", gf_truncation_body(16649L),
            "FooBot", "https://example.com/x",
            0, 2),                             # review-truncation-control-118
    gf_case("trunc-slash-y", "truncation", gf_truncation_body(16649L),
            "FooBot", "https://example.com/y",
            0, 2),                             # review-truncation-control-119
    gf_case("trunc-colon-space-x", "truncation", gf_truncation_body(16650L),
            "FooBot", "https://example.com/x", 1, 2),  # added here
    gf_case("trunc-colon-space-y", "truncation", gf_truncation_body(16650L),
            "FooBot", "https://example.com/y", 1, 2),  # added here
    gf_case("trunc-colon-x", "truncation", gf_truncation_body(16651L),
            "FooBot", "https://example.com/x", 1, 2),  # review-truncation-112
    gf_case("trunc-colon-y", "truncation", gf_truncation_body(16651L),
            "FooBot", "https://example.com/y", 1, 2),  # review-truncation-113
    gf_case("trunc-no-colon-x", "truncation", gf_truncation_body(16652L),
            "FooBot", "https://example.com/x", 0, 2),  # review-truncation-110
    gf_case("trunc-no-colon-y", "truncation", gf_truncation_body(16652L),
            "FooBot", "https://example.com/y", 1, 0),  # review-truncation-111

    # --- Userinfo in the URL (ROBO-vxmeoqcr) ------------------------------
    # GetPathParamsQuery() looks for the first "/", "?" or ";" after the
    # scheme, with no authority parse: the ";" in "u;v@" starts the target,
    # "/;v@example.com/x", which "/x" does not match. "%3B" is no delimiter.
    # The legacy paths match the URL as given (gf_given_url_paths); the v1
    # paths drop userinfo first (ADR 0002), pinned in
    # tests/testthat/test-matcher-rules.R.
    gf_case("userinfo-semicolon", "userinfo",
            gf_b("User-agent: *\nDisallow: /x\n"),
            "FooBot", "https://u;v@example.com/x", 1, 0,
            gf_given_url_paths),                       # review-userinfo-116
    gf_case("userinfo-escaped-semicolon", "userinfo",
            gf_b("User-agent: *\nDisallow: /x\n"),
            "FooBot", "https://u%3Bv@example.com/x", 0, 2,
            gf_given_url_paths),                       # review-userinfo-117

    # --- Priority: trailing and redundant `*` (ROBO-vxmeoqcr) -------------
    # A pattern's priority is its length as written, stars included, and an
    # Allow wins a tie. "/p*" matches what "/p" matches, but is longer.
    gf_case("prio-trailing-star-control", "priority",
            gf_b("User-agent: *\nDisallow: /p\nAllow: /p\n"),
            "FooBot", "https://example.com/p", 1, 3),  # review-star-107
    gf_case("prio-trailing-star", "priority",
            gf_b("User-agent: *\nDisallow: /p*\nAllow: /p\n"),
            "FooBot", "https://example.com/p", 0, 2),  # review-star-108
    gf_case("prio-trailing-stars", "priority",
            gf_b("User-agent: *\nDisallow: /p**\nAllow: /p\n"),
            "FooBot", "https://example.com/p", 0, 2),  # review-star-109
    # "/a**" and "/abc" are both 4 bytes: a tie, which the Allow wins.
    gf_case("prio-stars-tie", "priority",
            gf_b("User-agent: *\nAllow: /abc\nDisallow: /a**\n"),
            "FooBot", "https://example.com/abc", 1, 2),  # wildcard-83
    gf_case("prio-stars-longer", "priority",
            gf_b("User-agent: *\nAllow: /abc\nDisallow: /a***\n"),
            "FooBot", "https://example.com/abc", 0, 3),  # wildcard-84

    # --- Input shapes the entry points screen -----------------------------
    gf_case("in-empty-url", "input", private, "FooBot", "", 1, 0),
    gf_case("in-empty-token", "input", private,
            "", "https://example.com/private", 0, 2),
    gf_case("in-schemeless-url", "input", private,
            "FooBot", "example.com/private", 0, 2),
    gf_case("in-ftp-url", "input", private,
            "FooBot", "ftp://example.com/private", 0, 2),

    # --- A NUL byte (only a fetched body can carry one) -------------------
    # The reference reads each line as a NUL-terminated C string, so the
    # rule is "/a", which disallows /a, /ab and /ac on line 2; robotstxtr's
    # Google paths cut each line at its first NUL too (ROBO-pvqrfvol).
    gf_case("nul-in-rule", "nul",
            c(gf_b("User-agent: *\nDisallow: /a"), as.raw(0), gf_b("b\n")),
            "FooBot", "https://example.com/ab", 0, 2, gf_url_paths),
    gf_case("nul-in-rule-prefix", "nul",
            c(gf_b("User-agent: *\nDisallow: /a"), as.raw(0), gf_b("b\n")),
            "FooBot", "https://example.com/a", 0, 2, gf_url_paths),
    gf_case("nul-in-rule-other", "nul",
            c(gf_b("User-agent: *\nDisallow: /a"), as.raw(0), gf_b("b\n")),
            "FooBot", "https://example.com/ac", 0, 2, gf_url_paths),
    # The same C string is empty: the reference reads an empty line.
    gf_case("nul-before-key", "nul",
            c(gf_b("User-agent: *\n"), as.raw(0), gf_b("Disallow: /x\n")),
            "FooBot", "https://example.com/x", 1, 0, gf_url_paths)
  )
}

# --- The expected differences -------------------------------------------------

gf_v1_path <- function(path) startsWith(path, "v1_")

# The entry point of a row's path: "v1_text:bing" -> "v1_text".
gf_entry_point <- function(path) sub(":.*$", "", path)

gf_expect <- function(class, ids, paths, allowed, line, reason,
                      v1_reason = reason) {
  list(
    class = class, ids = ids, paths = paths, allowed = allowed,
    line = as.integer(line), reason = reason, v1_reason = v1_reason
  )
}

# What robotstxtr returns where it differs from the reference: one entry per
# set of cases, with the entry points (`paths`) where they differ and the
# answer there. A path is an entry point ("v1_text", matching every ruleset's
# row) or a ruleset-qualified v1 row ("v1_text:google", that row only).
# `reason` is the legacy paths' `decision_source`, `v1_reason` the v1 paths'
# `reason`. The classes are design/engine-profiles.md §5b's; class 5 is
# resolved and lists nothing. The pinned test, gf_check_rows() and the
# differential all read this table; it is the only list of the differing
# case ids.
gf_expected <- list(
  # The truncation cases whose line keeps a colon but no value (ROBO-vxmeoqcr)
  # are class 1 too: the cut leaves an empty Disallow.
  gf_expect(1L, c("ev-disallow", "ev-allow", "ev-both", "ev-comment",
                  "ev-beside-rule-miss", "trunc-colon-space-x",
                  "trunc-colon-space-y", "trunc-colon-x", "trunc-colon-y"),
            gf_all_paths, TRUE, NA, "default_allow"),
  gf_expect(2L, c("win-after", "win-after-ceiling", "win-straddle"),
            c("v1_text", "v1_url"), TRUE, NA, "default_allow"),
  gf_expect(3L, c("win-after", "win-after-ceiling", "win-straddle",
                  "win-edge-lf-outside"),
            "url", TRUE, NA, "default_allow"),
  gf_expect(4L, c("in-empty-url", "in-empty-token"), gf_all_paths,
            NA, NA, "input_unknown", "input_invalid"),
  gf_expect(4L, c("in-schemeless-url", "in-ftp-url"), gf_url_paths,
            NA, NA, "input_unknown", "input_invalid"),
  # A raw ";" in the authority: the reference starts the target there, the
  # host after "@" names another; the URL path refuses it (ROBO-bbnrfsky).
  gf_expect(4L, "userinfo-semicolon", "url",
            NA, NA, "input_unknown", "input_invalid"),
  # A caller token that is not an RFC 9309 identifier (a version, a space): the
  # v1 paths refuse it as input on the google backend under every ruleset
  # (ROBO-mtmkpwuf); the legacy paths read it as given and agree.
  gf_expect(4L, c("ua-caller-version", "ua-caller-version-own",
                  "ua-caller-space"), c("v1_text", "v1_url"),
            NA, NA, "input_unknown", "input_invalid"),
  # The crawler-token layer of the v1 google ruleset (ROBO-fbbmvbob):
  # Googlebot-Image with no group of its own takes the Googlebot group,
  # where the reference's one token falls through to `*`.
  gf_expect(6L, "ua-image-not-parent", c("v1_text:google", "v1_url:google"),
            FALSE, 2L, "rule_disallow"),
  gf_expect(6L, "ua-image-star", c("v1_text:google", "v1_url:google"),
            TRUE, NA, "default_allow")
)

# Every case id gf_expected lists.
gf_expected_ids <- function() {
  unique(unlist(lapply(gf_expected, `[[`, "ids")))
}

# robotstxtr's answer where it differs from the reference, by case and path:
# list(class, allowed, line, reason), or NULL where it must agree.
gf_expected_difference <- function(id, path) {
  for (e in gf_expected) {
    if (id %in% e$ids &&
          (path %in% e$paths || gf_entry_point(path) %in% e$paths)) {
      reason <- if (gf_v1_path(path)) e$v1_reason else e$reason
      return(list(class = e$class, allowed = e$allowed, line = e$line,
                  reason = reason))
    }
  }
  NULL
}

# Checks robotstxtr's rows (gf_run_case()) against the reference's answers,
# `ref_allowed` (logical) and `ref_line` (integer, 0 for no line), one of each
# per row. A row differs from the reference when its decision does, or its
# line does (NA counts as 0). Returns `rows`, every row with the columns
# `decision_differs`, `line_differs` (the decision agrees, the line does not)
# and `class` (NA where gf_expected lists nothing), and three subsets of it:
# - `unexpected`: differs, and gf_expected lists nothing for it;
# - `mismatched`: differs, is listed, but its allowed, line or reason is not
#   the listed one;
# - `stale`: is listed, but agrees with the reference.
# All three are empty when robotstxtr matches the reference and the table.
gf_check_rows <- function(rows, ref_allowed, ref_line) {
  n <- nrow(rows)
  stopifnot(length(ref_allowed) == n, length(ref_line) == n)
  our_line <- ifelse(is.na(rows$line), 0L, rows$line)
  rows$decision_differs <- is.na(rows$allowed) | rows$allowed != ref_allowed
  rows$line_differs <- !rows$decision_differs & our_line != ref_line
  differs <- rows$decision_differs | rows$line_differs
  wants <- lapply(seq_len(n), function(k) {
    gf_expected_difference(rows$id[[k]], rows$path[[k]])
  })
  listed <- !vapply(wants, is.null, logical(1L))
  matches_want <- vapply(seq_len(n), function(k) {
    want <- wants[[k]]
    !is.null(want) &&
      identical(rows$allowed[[k]], want$allowed) &&
      identical(rows$line[[k]], want$line) &&
      identical(rows$reason[[k]], want$reason)
  }, logical(1L))
  rows$class <- vapply(wants, function(want) {
    if (is.null(want)) NA_integer_ else want$class
  }, integer(1L))
  list(
    rows = rows,
    unexpected = rows[differs & !listed, , drop = FALSE],
    mismatched = rows[differs & listed & !matches_want, , drop = FALSE],
    stale = rows[!differs & listed, , drop = FALSE]
  )
}

# --- robotstxtr's side --------------------------------------------------------

# The v1 rulesets, each with the google backend. Every ruleset reads a
# supplied body as `use_rules` (`supplied_body_use_rules`), at any size:
# resolve_policy_v1() (R/engine-contract-v1.R) returns for a supplied source
# before its yandex branch, which resolves a fetched 2xx over 512,000 bytes
# `allow_all` (design/engine-profiles.md §7). So every row reaches the
# matcher, the over-limit yandex rows included. With the google backend each
# ruleset's row equals the google row, save the crawler-token layer, which
# applies under the google ruleset only (ROBO-fbbmvbob, class 6): a crawler
# token with a parent token or one that ignores `*` can split the google row
# from the others. The `window` family's 0.5 to 0.6 MB bodies are read with
# a plain token, so every ruleset's row would equal the google row, and they
# run under `google` only (ROBO-oxjmtaon). That a supplied body over 512,000
# bytes keeps use_rules
# under yandex is pinned in test-size-status-etlkvljs.R and
# test-yandex-edge-matrices-qfytjxev.R.
gf_v1_rulesets <- c("google", "rfc9309", "assumed_rfc9309", "bing", "yandex")

gf_case_rulesets <- function(case) {
  if (identical(case$family, "window")) "google" else gf_v1_rulesets
}

gf_body_string <- function(body) {
  out <- rawToChar(body)
  Encoding(out) <- "bytes"
  out
}

# `matcher_body_truncated` and `matcher_input_bytes` are the v1 rows' (NA on
# the legacy paths), `body_truncated` the legacy paths' `robots` field (NA on
# the v1 paths).
gf_row <- function(path, allowed, line, reason,
                   matcher_body_truncated = NA, matcher_input_bytes = NA,
                   body_truncated = NA) {
  data.frame(
    path = path, allowed = as.logical(allowed), line = as.integer(line),
    reason = as.character(reason),
    matcher_body_truncated = as.logical(matcher_body_truncated),
    matcher_input_bytes = as.integer(matcher_input_bytes),
    body_truncated = as.logical(body_truncated), stringsAsFactors = FALSE
  )
}

gf_from_v1 <- function(path, r) {
  allowed <- c(allow = TRUE, disallow = FALSE)[r$url_decision]
  gf_row(
    path, unname(allowed), r$matched_line, r$reason,
    matcher_body_truncated = r$matcher_body_truncated,
    matcher_input_bytes = r$matcher_input_bytes
  )
}

gf_from_legacy <- function(path, x) {
  r <- x$results
  # A URL refused before any fetch has no `robots` row.
  truncated <- x$robots$body_truncated
  if (length(truncated) != 1L) truncated <- NA
  gf_row(
    path, r$allowed, r$matched_line, r$decision_source,
    body_truncated = truncated
  )
}

# Serve `body` at the ssrfr boundary for the duration of `code`.
gf_with_body <- function(body, code) {
  local_fake_ssrfr(function(req) fake_response(200L, body = body))
  force(code)
}

# One row per robotstxtr path the case reaches: `allowed` (NA when no
# decision), `line` (NA when no rule is reported), the reason, and the
# truncation facts gf_row() names.
gf_run_case <- function(case) {
  rows <- list()
  body <- case$body
  if ("v1_text" %in% case$paths) {
    rulesets <- gf_case_rulesets(case)
    x <- robots_evaluate_text_v1(
      gf_body_string(body), rep(case$url, length(rulesets)), case$token,
      rulesets, "google"
    )
    for (k in seq_along(rulesets)) {
      rows[[length(rows) + 1L]] <- gf_from_v1(
        paste0("v1_text:", rulesets[[k]]), x$results[k, , drop = FALSE]
      )
    }
  }
  if ("text" %in% case$paths) {
    x <- allowed_by_robots_text(gf_body_string(body), case$url, case$token)
    rows[[length(rows) + 1L]] <- gf_from_legacy("text", x)
  }
  if ("url" %in% case$paths) {
    x <- gf_with_body(body, allowed_by_robots_url(case$url, case$token))
    rows[[length(rows) + 1L]] <- gf_from_legacy("url", x)
  }
  if ("v1_url" %in% case$paths) {
    x <- gf_with_body(
      body, robots_evaluate_url_v1(case$url, case$token, "google", "google")
    )
    rows[[length(rows) + 1L]] <- gf_from_v1("v1_url:google", x$results)
  }
  out <- do.call(rbind, rows)
  out$id <- case$id
  out
}
