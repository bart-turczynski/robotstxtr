# spelling.R LIBRARY N [LIST]. Check the complete warning against the parses
# of the original bytes. A deciding rule alone cannot tell us whether the
# reader saw an empty line, an orphan rule or a rule that lost a tie.
args <- commandArgs(TRUE)
here <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1]))
source(file.path(here, "files.R"))
if (args[1] == ".") pkgload::load_all(compile = FALSE) else
  suppressMessages(library(robotstxtr, lib.loc = args[1]))
ns <- asNamespace("robotstxtr")
old <- Sys.getenv("LEGACY") == "1"
codes <- c(accepted_missing_colon = "Missing colon was accepted by the Google-compatible parser.",
           accepted_directive_typo = "Directive spelling is an accepted Google-parser typo variant.")
kinds <- c("a Disallow rule" = "disallow", "an Allow rule" = "allow", "a User-agent line" = "user-agent")

# Ask the native parsers directly and RFC 9309's line and group stages,
# independently of the validator's views. NA means the parse was refused.
readings <- function(body, line, google) {
  native <- function(p) {
    if (is.null(p$groups)) return(rep(NA_character_, length(line)))
    ua <- c(unlist(p$groups$agent_lines), with(p$diagnostics, line[code == "empty_user_agent"]),
            with(p$other_lines, line[type == "user_agent"]))
    ifelse(line %in% ua, "user-agent", c("", p$rules$type)[1L + match(line, p$rules$line, 0L)])
  }
  p <- ns$rfc9309_reading_p_v1()
  x <- ns$rfc9309_stage_lines_v1(ns$rfc9309_window_v1(body), p)
  r <- ns$rfc9309_group_lines_v1(ns$rfc9309_preparse_v1(x), x$malformed, p)
  rfc <- ifelse(line %in% r$agent_line, "user-agent",
                c("", ifelse(r$allow, "allow", "disallow"))[1L + match(line, r$line, 0L)])
  cbind(Google = google, Bingbot = native(ns$bing_parse_inventory(list(body), "bingbot")[[1]]),
        AdIdxBot = native(ns$bing_parse_inventory(list(body), "adidxbot")[[1]]),
        Yandex = native(ns$yandex_parse_inventory(list(body))[[1]]),
        "the package's RFC 9309 matcher" = rfc)
}

# Read back both lists. An omitted or extra reader, a wrong kind, a wrong
# line, or any extra sentence fails the check.
true <- function(message, line, fact) {
  pattern <- "^(.+?) reads? line ([0-9]+) as ([^.]+)\\.(?: (.+?) do(?:es)? not\\.)?$"
  parts <- regmatches(message, regexec(pattern, message, perl = TRUE))[[1]]
  if (!length(parts) || as.integer(parts[3]) != line || !parts[4] %in% names(kinds)) return(FALSE)
  who <- function(s) strsplit(sub("^The ", "the ", s), ", | and ")[[1]]
  said <- c(who(parts[2]), who(parts[5]))
  fact <- fact[!is.na(fact)]
  identical(sort(said), sort(names(fact))) &&
    all(fact[who(parts[2])] == kinds[parts[4]]) && all(fact[who(parts[5])] != kinds[parts[4]])
}

check <- function(body) {
  google <- ns$robotstxtr_validation_parse_(body)
  flags <- cbind(google$missing_colon, google$is_typo) & google$has_directive
  none <- c(files = 1L, warned = 0L, rows = 0L, compared = 0L, false = 0L)
  if (!any(flags)) return(none)
  d <- robots_validate_text(body, per_line = TRUE)$diagnostics
  d <- d[d$code %in% names(codes), ]
  pos <- match(d$line, google$line)
  eligible <- google$type[pos] %in% kinds & length(body) <= ns$google_body_limit()
  compare <- eligible & !(d$code == "accepted_directive_typo" & google$missing_colon[pos])
  if (!old && any(compare)) facts <- readings(body, d$line, google$type[pos])
  ok <- vapply(seq_len(nrow(d)), function(i) {
    code <- d$code[i]
    if (!isTRUE(flags[pos[i], match(code, names(codes))]) || d$severity[i] != "warning") return(FALSE)
    if (old || !eligible[i]) return(d$message[i] == codes[[code]])
    if (!compare[i]) return(d$message[i] == "Google's parser also accepts this spelling.")
    true(d$message[i], d$line[i], facts[i, ])
  }, NA)
  stopifnot(nrow(d) == sum(flags), !anyDuplicated(d[c("line", "code")]))
  c(files = 1L, warned = as.integer(any(eligible)), rows = nrow(d),
    compared = sum(compare), false = sum(!ok))
}

hand <- list(c("User-agent: *", "DisalowAITraining /"), c("User-agent: *", "DissallowImages: /"),
             c("User-agent: YandexBot", "Disallow /a", "User-agent: b", "", "User-agent: c", "Disallow: /other"),
             c("User-agent: *", "Disallow: /tmp", "Useragent: BadBot", "Disallow: /"),
             c("Disalow /a", "Useragent:", "User-agent *", "Allow /b", "Disalow:"),
             c("User agent: b", "Disallow  /", "Site-map: https://example.test/"),
             c("User-agent: YandexBot", "Disalow: /a", "User-agent: b", "Disallow: /x"),
             c("User-agent: YandexBot", "Useragent: a", "User-agent: b", "Disallow: /x"),
             c("User-agent: YandexBot", "DissallowImages: /", "User-agent: b", "Disallow: /x"),
             c("User-agent: bingbot", "DissallowImages: /", "", "User-agent: b", "Disallow: /x"),
             c("User-agent: bingbot", "Dissalow /", "", "User-agent: b", "Disallow: /x"))
if (!old) {
  b <- bytes_of(hand[[3]])
  msg <- robots_validate_text(b)$diagnostics
  msg <- msg$message[msg$code == "accepted_missing_colon"]
  fact <- readings(b, 2L, "disallow")[1, ]
  stopifnot(length(msg) == 1L, true(msg, 2L, fact),
            !true(sub("a Disallow", "an Allow", msg), 2L, fact),
            !true(sub("TEMP", "Bingbot", sub("Bingbot", "Yandex", sub("Yandex", "TEMP", msg))), 2L, fact))
  cat("CAUGHT wrong rule and wrong readers\n")
}
run <- function(label, n, get_body) {
  if (!n) return(invisible())
  result <- rowSums(vapply(seq_len(n), function(i) check(get_body(i)), numeric(5)))
  cat(label, paste(names(result), result, collapse = ", "), "\n")
  stopifnot(result["false"] == 0L)
}
run("hand", length(hand), function(i) bytes_of(hand[[i]]))
set.seed(235)
run("random", as.integer(args[2]), function(i) bytes_of(write_file()))
if (length(args) > 2L) {
  files <- readLines(args[3])
  run("saved", length(files), function(i) {
    f <- files[i]
    if (endsWith(f, ".rds")) readRDS(f)$body else readBin(f, "raw", file.size(f))
  })
}
