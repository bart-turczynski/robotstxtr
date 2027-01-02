# robots_parse_text(): what one robots.txt says, as tables, for one reader
# (#204). Every row comes from the parse inventory (parse_inventory_v1()).
# This file parses no line itself: it picks columns, writes bytes as text and
# reads a Crawl-delay value as a number.

#' List what a robots.txt says
#'
#' Reads one robots.txt you hold and returns its groups, rules, Sitemap lines
#' and `Crawl-delay` values as tables, as one search engine's parser reads
#' them. It makes no network request, and it decides nothing about a URL: for
#' that, use [allowed_by_robots_text()] or [robots_evaluate_text_v1()].
#'
#' The readers group and read a file differently. A `Crawl-delay` line between
#' two `User-agent` lines leaves them in one group for Google, and in two for
#' Bing and Yandex. Google and Bingbot obey some misspelled names, such as
#' `Disalow`, and Yandex obeys none. So the tables hold for the `reader` you
#' name, and the same file can give other rows for another one.
#'
#' @param robots_txt The contents of the robots.txt file, not its path or URL:
#'   one string, or a raw vector of its bytes. To read a file:
#'   `readBin(file, "raw", file.size(file))`. For a fetched file, use
#'   `robots$body[[1]]` of a [robots_fetch()] result. Where its
#'   `robots$body_truncated` is `TRUE`, the body was cut at `max_bytes`, and its
#'   last line can be part of a line; it is listed as if it were whole.
#' @param reader Whose reading to show: `"google"` (the default), `"bing"`
#'   (as Bingbot reads the file) or `"yandex"`. The other readers of
#'   [robots_evaluate_text_v1()] are an error of class
#'   `robotstxtr_invalid_reader`: the `rfc9309` matcher does not list the
#'   lines it reads, and `chatgpt`, `claude` and `gemini` use Google's parser.
#'
#' @return A list of data frames. `groups` has one row for each group,
#'   `readers` one row in all, and each other table one row for each line it
#'   lists, in file order. `line` is the line's number, from 1.
#'   * `groups`: `group_id`, from 1; `group_agents`, a list column with the
#'     values of the group's `User-agent` lines as written; and `line`, its
#'     first `User-agent` line. A crawler can have several groups.
#'   * `rules`: the `Allow` and `Disallow` lines the reader keeps. `group_id`;
#'     `type`, `"allow"` or `"disallow"`; `value`, the path as written;
#'     `value_matched`, the value the reader compares with a URL; and `line`.
#'     Google, for example, compares letters outside ASCII as escapes.
#'     `value_matched` is `NA` for a rule that Bing never tries, such as an
#'     empty one, and for a value that is not UTF-8 or holds a NUL byte under
#'     `"bing"` and `"yandex"`. A rule before the first group is listed only
#'     under `"bing"`, with `group_id` `NA`; it applies to no crawler.
#'   * `sitemaps`: `value` and `line`. The values are as written, not
#'     checked. They belong to the file, not to a group.
#'   * `crawl_delays`: `group_id`, the group that is open at the line, `NA` when
#'     none is; `value`, as written; `seconds`, the value as a number, `NA` when
#'     it isn't one or is too large for R; `used_by_reader`; and `line`. The
#'     parsers of Google and Yandex ignore `Crawl-delay`, so under both
#'     `used_by_reader` is always `FALSE`. Under `"bing"` it is `TRUE` for a
#'     line in a group whose value this package's Bing parser takes: digits
#'     only, so not `5.0`, and at most 4294967295. When a group has several
#'     values, all are listed.
#'   * `other_lines`: `name`, `value` and `line` of the other lines the
#'     reader reports. `"google"` and `"bing"` report any line that is not a
#'     rule, a group's `User-agent` line, blank or a comment. But `"google"`
#'     leaves out a line in which it finds no name and value, such as a single
#'     word, and `"bing"` includes a `User-agent` line without a value.
#'     `"yandex"` reports only `Host` and `Clean-param`.
#'   * `readers`: how the file was read: `reader`; `view_status`;
#'     `input_bytes`, the bytes read; and `note`, which explains a
#'     `view_status` other than `"complete"`. With `"window_cut"` the file is
#'     over the 512,000 bytes read as Google or as Bing, and only the complete
#'     lines inside them are listed. (Bing documents no limit; Bingbot was
#'     observed to stop somewhere from 500,100 to 512,000 bytes.) With
#'     `"not_parsed"` Bing's parser refused the file, as it does with a very
#'     long line, and all other tables are empty.
#'     Yandex ignores a fetched file over 512,000 bytes. Text you hold is
#'     listed in full.
#'
#' @section Bytes that are not text:
#' Values are UTF-8 text. A byte that is not part of valid UTF-8 is written as a
#' backslash, `x` and two hexadecimal digits, such as `\xE9`, and so is a NUL
#' byte, which R text cannot hold. A file can also hold those four characters
#' themselves; `line` then leads you to the line in the file. Google's parser
#' ends a line at a NUL byte and after 16,663 bytes, so under `"google"` a value
#' stops there.
#'
#' @seealso [robots_validate_text()] for a file's mistakes,
#'   [robots_inspect_user_agents()] for the crawlers it names, and
#'   [robots_compare_documents()] for what changed between two files.
#' @examples
#' text <- paste(
#'   "User-agent: FooBot",
#'   "User-agent: BarBot",
#'   "Crawl-delay: 5",
#'   "Disallow: /private/",
#'   "Allow: /private/open.html",
#'   "",
#'   "User-agent: *",
#'   "Disallow:",
#'   "",
#'   "Sitemap: https://example.com/sitemap.xml",
#'   sep = "\n"
#' )
#' said <- robots_parse_text(text)
#' said
#'
#' # The rules of each group, with its User-agent names. A rule in no group
#' # and a group with no rules are left out.
#' merge(said$groups[c("group_id", "group_agents")], said$rules)
#'
#' # Bing uses the Crawl-delay line; Google ignores it.
#' robots_parse_text(text, reader = "bing")$crawl_delays
#' @export
robots_parse_text <- function(robots_txt, reader = "google") {
  reader <- parse_text_reader(reader)
  body <- text_body_bytes_v1(validate_robots_txt(robots_txt))
  inventory <- parse_inventory_v1(body, reader)
  groups <- inventory$groups
  rules <- inventory$rules
  other <- inventory$other_lines
  other$name <- parse_text_shown(other$name_raw)
  other$value <- parse_text_shown(other$value_raw)
  sitemap <- other$type == "sitemap"
  # Google's parser knows no Crawl-delay, so there its name says what it is.
  delay <- other$type == "crawl_delay" |
    (other$type == "unknown" & reader == "google" &
       ascii_lower(other$name) == "crawl-delay")

  group_rows <- data.frame(group_id = groups$group_id)
  group_rows$group_agents <- lapply(groups$group_agents, parse_text_shown)
  group_rows$line <- groups$line
  list(
    groups = group_rows,
    rules = data.frame(
      group_id = rules$group_id,
      type = rules$type,
      value = parse_text_shown(rules$value_raw),
      value_matched = rules$value_matched,
      line = rules$line,
      stringsAsFactors = FALSE
    ),
    sitemaps = parse_text_rows(other, sitemap, c("value", "line")),
    crawl_delays = parse_text_delays(other[delay, , drop = FALSE], inventory,
                                     reader, body),
    other_lines = parse_text_rows(other, !sitemap & !delay,
                                  c("name", "value", "line")),
    readers = inventory$readers[c("reader", "view_status", "input_bytes",
                                  "note")]
  )
}

parse_text_reader <- function(reader) {
  known <- c("google", "bing", "yandex")
  if (is_one_string(reader) && reader %in% known) {
    return(unname(reader))
  }
  robots_abort(
    paste0(
      "`reader` must be \"google\", \"bing\" or \"yandex\".",
      if (identical(unname(reader), "rfc9309")) {
        " The rfc9309 matcher does not list the lines it reads."
      }
    ),
    "robotstxtr_invalid_reader"
  )
}

parse_text_rows <- function(rows, keep, columns) {
  out <- rows[keep, columns, drop = FALSE]
  rownames(out) <- NULL
  out
}

# The Crawl-delay rows. A line belongs to the group open at it, as a rule
# does: the last one that starts before it. To Yandex, an empty User-agent
# line that joins no group closes the open one, and to Bingbot one that
# bing_bare_ends() finds in `body`.
parse_text_delays <- function(rows, inventory, reader, body) {
  groups <- inventory$groups
  found <- inventory$diagnostics
  closes <- if (reader == "yandex") {
    setdiff(found$line[found$code == "empty_user_agent"],
            unlist(groups$lines))
  } else if (reader == "bing" && nrow(rows) > 0L) {
    bing_bare_ends(bing_bare_lines(
      bing_parse_inventory(list(body), "bingbot")[[1L]],
      google_body_split(body), all = TRUE
    ))
  }
  at <- c(groups$line, closes)
  id <- c(groups$group_id, rep(NA_integer_, length(closes)))[order(at)]
  group_id <- c(NA_integer_, id)[findInterval(rows$line, sort(at)) + 1L]
  number <- grepl("^([0-9]+([.][0-9]*)?|[.][0-9]+)$", rows$value,
                  useBytes = TRUE)
  seconds <- rep(NA_real_, nrow(rows))
  # R reads a number with hundreds of decimals as Inf or NaN, so they are cut.
  seconds[number] <- as.numeric(sub("([.][0-9]{20})[0-9]+$", "\\1",
                                    rows$value[number], useBytes = TRUE))
  seconds[!is.finite(seconds)] <- NA_real_
  # Google and Yandex ignore the line; Bing's parser names each value it
  # can't read.
  refused <- found$line[found$code %in% c(
    "empty_crawl_delay", "invalid_crawl_delay", "crawl_delay_overflow"
  )]
  data.frame(
    group_id = group_id,
    value = rows$value,
    seconds = seconds,
    used_by_reader = reader == "bing" & !is.na(group_id) &
      !rows$line %in% refused,
    line = rows$line,
    stringsAsFactors = FALSE
  )
}

# Raw values as UTF-8 text. A byte that is not part of valid UTF-8, and a NUL,
# which no R string can hold, is written as `\xE9`.
parse_text_shown <- function(values) {
  vapply(values, function(bytes) {
    codes <- as.integer(bytes)
    # Most values are ASCII.
    if (all(codes > 0L & codes < 0x80L)) {
      return(rawToChar(bytes))
    }
    runs <- utf8_invalid_runs_v1(codes)
    odd <- codes == 0L
    odd[sequence(runs$ends - runs$starts + 1L, from = runs$starts)] <- TRUE
    parts <- as.list(bytes)
    parts[odd] <- lapply(sprintf("\\x%02X", codes[odd]), charToRaw)
    text <- rawToChar(as.raw(unlist(parts)))
    Encoding(text) <- "UTF-8"
    text
  }, "", USE.NAMES = FALSE)
}
