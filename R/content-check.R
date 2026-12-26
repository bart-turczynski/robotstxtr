# A quick look at a fetched robots.txt body: does it look like something other
# than a robots.txt (ROBO-nhuirvrd)? Servers answer /robots.txt with an HTML
# error or login page, an XML or JSON API error, or a binary file, often with
# a 200. The check is a heuristic and only FLAGS: the body is matched exactly
# as before, and no allow or disallow decision depends on the flag.
#
# The flag comes from the body alone. The response's Content-Type is reported
# beside it, unread here, so a caller can compare the two. The flag is read on
# fetch rows and by the validator, whose `html_body` warning is its "html"
# answer (ROBO-ccfsanhq).
#
# The closed vocabulary, first match wins:
#
# - "binary": the window holds a NUL byte, or at least
#   `content_min_invalid_bytes` of its bytes, and more than
#   `content_invalid_utf8_share` of them, are not part of valid UTF-8, so a
#   short Latin-1 robots.txt is not binary. The Google matcher still ends
#   each line at its first NUL (R/body-decode.R) and the package's Bing and
#   Yandex matchers read a NUL as a byte; the flag only makes them visible
#   on the fetch row.
# - "html": a line in the window starts, after optional whitespace (and a
#   UTF-8 BOM), with `<!doctype html`, `<html`, `<head` or `<body`, in any
#   letter case, possibly after XML declarations or processing instructions
#   (`<?...?>`) and markup comments (`<!--...-->`) that each close on their
#   own line. A `<` inside a robots.txt comment line never starts a line.
#   Or the first non-whitespace byte is `<`, the root is HTML (ROBO-isbpzgqn:
#   after leading `<?...?>` declarations, comments, markup declarations and end
#   tags, an html doctype or a start tag named as an HTML element or a custom
#   element;
#   see `content_html_root_pattern`), and `<!doctype html`, `<html`, `<head`,
#   `<body`, `<script` or `<style` appears anywhere in the window, as a
#   minified page puts them mid-line (ROBO-qquftxcx). `<title`, `<link` and
#   `<meta` are left out: RSS and Atom feeds use them.
# - "xml": the first non-whitespace byte is `<` (an XML declaration, an
#   element such as an S3 `<Error>`, a root that is not HTML such as an SVG
#   or a feed, a markup comment, or HTML tag soup with none of the six markers
#   above). No robots.txt line starts with `<`.
# - "json": the first non-whitespace byte opens a JSON object (`{` then `"`
#   or `}`) or array (`[` then a JSON value or `]`).
# - NA: none of these, an empty body, or no body.
#
# Only the first `content_check_bytes` bytes are read, so the cost is bounded
# whatever the body size. A multibyte character cut at the window's end counts
# as at most three invalid bytes, which the share threshold absorbs.

content_check_bytes <- 4096L
content_invalid_utf8_share <- 0.1
content_min_invalid_bytes <- 8L

content_flag_values <- c("binary", "html", "xml", "json")

robots_content_flag <- function(body) {
  if (is.null(body) || length(body) == 0L) {
    return(NA_character_)
  }
  window <- body[seq_len(min(length(body), content_check_bytes))]
  if (any(window == as.raw(0L)) || content_mostly_invalid(window)) {
    return("binary")
  }
  if (length(window) >= 3L &&
        identical(window[1:3], as.raw(c(0xef, 0xbb, 0xbf)))) {
    window <- window[-(1:3)]
  }
  text <- rawToChar(window)
  if (grepl(content_html_pattern, text, perl = TRUE, useBytes = TRUE)) {
    "html"
  } else if (grepl("^\\s*<", text, perl = TRUE, useBytes = TRUE)) {
    content_markup_flag(text)
  } else if (grepl(content_json_pattern, text, perl = TRUE, useBytes = TRUE)) {
    "json"
  } else {
    NA_character_
  }
}

# The flag of a text that opens with a tag: "html" or "xml". The anywhere
# markers count only under an HTML root (ROBO-isbpzgqn). The cheap marker
# test goes first; the root test confirms it.
content_markup_flag <- function(text) {
  marker <- grepl(content_html_tag_pattern, text, perl = TRUE,
                  useBytes = TRUE)
  if (marker && grepl(content_html_root_pattern, text, perl = TRUE,
                      useBytes = TRUE)) {
    return("html")
  }
  "xml"
}

# Any line (CR, LF or CRLF ended) opening, after whitespace and any
# same-line `<?...?>` or `<!--...-->`, with an HTML doctype or one of the
# three document tags, followed by whitespace, `>`, `/` or the line's end.
# Whitespace is `\s`, as in the "xml" test. Each declaration or comment is
# taken atomically, up to its first closer: tried every way, twenty comments on
# one line reach the PCRE match limit (#147).
content_html_pattern <- paste0(
  "(*ANYCRLF)(?im)^\\s*",
  "(?>(?:<\\?[^\\r\\n]*?\\?>|<!--[^\\r\\n]*?-->)\\s*)*",
  "<(!doctype\\s+html|html|head|body)(?=[\\s>/]|$)"
)

# The HTML element names a root may have (ROBO-isbpzgqn): the WHATWG living
# standard's elements, its obsolete ones, and the HTML parser's alias `image`
# (read as `img`), matched case-insensitively. `svg` and `math` are foreign to
# HTML, so an SVG or MathML root never counts.
content_html_element_names <- c(
  "a", "abbr", "acronym", "address", "applet", "area", "article", "aside",
  "audio", "b", "base", "basefont", "bdi", "bdo", "bgsound", "big", "blink",
  "blockquote", "body", "br", "button", "canvas", "caption", "center", "cite",
  "code", "col", "colgroup", "data", "datalist", "dd", "del", "details",
  "dfn", "dialog", "dir", "div", "dl", "dt", "em", "embed", "fieldset",
  "figcaption", "figure", "font", "footer", "form", "frame", "frameset", "h1",
  "h2", "h3", "h4", "h5", "h6", "head", "header", "hgroup", "hr", "html", "i",
  "iframe", "image", "img", "input", "ins", "isindex", "kbd", "keygen",
  "label", "legend", "li", "link", "listing", "main", "map", "mark",
  "marquee", "menu", "menuitem", "meta", "meter", "multicol", "nav",
  "nextid", "nobr", "noembed", "noframes", "noscript", "object", "ol",
  "optgroup", "option", "output", "p", "param", "picture", "plaintext",
  "pre", "progress", "q", "rb", "rp", "rt", "rtc", "ruby", "s", "samp",
  "script", "search", "section", "select", "selectedcontent", "slot",
  "small", "source", "spacer", "span", "strike", "strong", "style", "sub",
  "summary", "sup", "table", "tbody", "td", "template", "textarea", "tfoot",
  "th", "thead", "time", "title", "tr", "track", "tt", "u", "ul", "var",
  "video", "wbr", "xmp"
)

# The root of a body that opens with markup (ROBO-isbpzgqn). Before it, any
# number of leading items are skipped, each one atomically so that a long run
# cannot backtrack into the PCRE match limit: `<?...?>` declarations; comments,
# including the abrupt `<!-->` and `<!--->` and the `--!>` closer; markup
# declarations `<!...>`, which take a doctype of any kind, an internal subset
# in `[...]`, and the `<![if ...]>`, `<![endif]>` and `<![CDATA[...]]>`
# sections; and end tags. The root is then an html doctype, or a start tag
# whose local name is an HTML element name (after an optional namespace prefix,
# in any letter case), or a custom element name with no prefix: a letter, then
# a hyphen, and not a reserved SVG or MathML name. svg and math are not HTML,
# so their roots never count. A name must end in whitespace, `/` or `>`, so a
# root cut right after its name at the window's end reads "xml". Each item
# ends at its own closing marker. Known limits, which hide the root because no
# item skips them: an unclosed `<?php ...`, and a server template such as
# `<%@ page %>`.
content_html_root_pattern <- paste0(
  "(?i)^\\s*(?:(?>",
  "<\\?(?:(?!\\?>)[\\s\\S])*\\?>",
  "|<!--(?:-?>|(?:(?!--!?>)[\\s\\S])*--!?>)",
  "|<!(?!--)(?:\\[(?:(?!\\])[\\s\\S])*\\]|[^\\[>])*>",
  "|</(?:(?!>)[\\s\\S])*>",
  ")\\s*+)*",
  "(?:<!doctype\\s+html(?=[\\s>/])",
  "|<(?:[a-z_][\\w.-]*:)?(?:",
  paste(content_html_element_names, collapse = "|"),
  ")(?=[\\s/>])",
  "|<(?!(?:",
  "annotation-xml|color-profile|font-face(?:-src|-uri|-format|-name)?",
  "|missing-glyph)(?=[\\s/>]))",
  "[a-z][\\w.]*-[\\w.-]*(?=[\\s/>])",
  ")"
)

# Anywhere in a window whose root is HTML: an HTML doctype or one of the
# document, script or style tags, followed by whitespace, `>`, `/` or the
# window's end, so `<header>` or `<scripts>` does not count.
content_html_tag_pattern <-
  "(?i)<(!doctype\\s+html|html|head|body|script|style)(?=[\\s>/]|\\z)"

content_json_pattern <-
  "^\\s*(\\{\\s*[\"}]|\\[\\s*([\\[{\"\\]0-9-]|true|false|null))"

# TRUE when at least `content_min_invalid_bytes` of `bytes` (NUL-free), and
# more than `content_invalid_utf8_share` of them, are not part of a valid
# UTF-8 sequence. iconv() writes each such byte as the four bytes "<xx>", so
# the count is the length gained, divided by three.
content_mostly_invalid <- function(bytes) {
  text <- rawToChar(bytes)
  marked <- iconv(text, "UTF-8", "UTF-8", sub = "byte")
  invalid <- (nchar(marked, type = "bytes") - length(bytes)) / 3
  invalid >= content_min_invalid_bytes &&
    invalid > content_invalid_utf8_share * length(bytes)
}
