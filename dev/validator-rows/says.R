# says.R: what each row of the validator says, as statements put to robots_evaluate_text_v1(), for rows.R and one.R.
#
# read_file(lines): a file with its groups as Google's matcher reads them. statements(file, code, line, message): a list
# of list(what, ok, who, message, more, code), one for each statement and crawler. missing_rows(file, rows): the same for
# rules that a row should name. settle(f): the value of f() once every question it asks has its answer: ask() gives an
# open question NA and notes it, and settle() puts the open ones together, as one call for each file and matcher.
key_of <- function(name) tolower(sub("[^A-Za-z_-].*$", "", name))
found <- function(message, pattern) {
  hit <- regmatches(message, gregexpr(pattern, message, perl = TRUE))[[1]]
  lapply(hit, function(one) regmatches(one, regexec(pattern, one, perl = TRUE))[[1]][-1])
}
numbers <- function(x) as.integer(regmatches(x, gregexpr("[0-9]+", x))[[1]])

# --- Questions ---------------------------------------------------------------
# The AI fetchers with a reader of their own in the package, by the name a group gives them.
ai_readers <- c("chatgpt-user" = "chatgpt", "claude-user" = "claude", "googleagent-urlcontext" = "gemini")
answers <- new.env(); open <- new.env()
ask <- function(lines, path, who) {
  body <- paste(lines, collapse = "\n"); key <- paste(who$reader, who$token, path, body, sep = "\n")
  id <- digest::digest(key)
  if (is.null(answers[[id]])) {
    open[[id]] <- list(body = body, lines = lines, path = path, token = who$token, reader = who$reader)
    return(list(d = NA_character_, l = NA_integer_, type = NA_character_, unread = TRUE))
  }
  answers[[id]]
}
settle <- function(f) {
  repeat {
    out <- f(); keys <- ls(open)
    if (!length(keys)) { rm(list = ls(answers), envir = answers); return(out) }
    q <- mget(keys, envir = open); rm(list = keys, envir = open)
    by <- vapply(q, function(z) paste(z$reader, z$body, sep = "\n"), "")
    for (at in split(seq_along(q), by)) {
      one <- q[[at[1]]]
      url <- paste0("https://example.com", vapply(q[at], `[[`, "", "path"))
      r <- if (one$reader %in% ai_readers) robots_evaluate_text_v1(bytes_of(one$lines), url, reader = one$reader)$results else
        robots_evaluate_text_v1(bytes_of(one$lines), url, vapply(q[at], `[[`, "", "token"), one$reader, one$reader, url_normalization = "none")$results
      for (k in seq_along(at)) answers[[keys[at[k]]]] <- list(d = r$url_decision[k], l = r$matched_line[k], type = r$matched_rule_type[k])
    }
  }
}

# --- The file ----------------------------------------------------------------
read_file <- function(x) {
  # Google's parser accepts a missing colon only between exactly two words
  # (src/robots.cc). "User-agent bingbot spider" names no crawler here.
  ua <- grepl("^User[- ]?agents?:|^User-?agents?[ \t]+[^ \t:#]+[ \t]*$", sub("#.*", "", x), ignore.case = TRUE)
  is_rule <- grepl("^(Allow(AITraining)?|Disall?ow(ed)?)( |:)", x, ignore.case = TRUE)
  group <- integer(length(x)); g <- 0L; after <- TRUE
  for (k in seq_along(x)) { if (ua[k] && after) { g <- g + 1L; after <- FALSE }; if (is_rule[k]) after <- TRUE; group[k] <- g }
  list(x = x, ua = ua, is_rule = is_rule, group = group, name = ifelse(ua, sub("^User[- ]?agents?:?[ \t]*", "", x, ignore.case = TRUE), ""),
       nul = grepl("^[^#]*\001", x))
}
# `Disallow /a:/b` is `Disallow: /b` to Google, Bingbot and AdIdxBot.
late_colon <- function(x) sub("^(Allow|Dis[a-z]*) [^:#]*:", "\\1:", x)
names_at <- function(file, line) unique(file$name[file$ua & file$group == file$group[line]])
# The crawlers a statement about each of `names` is about, with the matcher that speaks for each and how a row that leaves
# one out calls it. `covered`: a `*` stands for Yandex's and Bing's crawlers that no group names too.
crawlers <- function(file, names, covered = TRUE) {
  out <- list(); add <- function(label, token, reader) out[[length(out) + 1L]] <<- list(label = label, token = token, reader = reader, name = name)
  every <- tolower(file$name[file$ua])
  for (name in names[!duplicated(tolower(names))]) { key <- key_of(name); shown <- paste0("'", name, "'")
    if (name == "*") { add(shown, "nobodysbot", "google")
      if (covered) { add("Yandex's crawlers", "nobodysbot", "yandex")
        if (!any(startsWith(every, "yandex"))) add("Yandex's crawlers", "YandexBot", "yandex")
        if (!any(startsWith(every, "bingbot"))) add("Bingbot", "bingbot", "bing") }
    } else if (key %in% c("yandex", "yandexb", "yandexbo", "yandexbot")) add(shown, "YandexBot", "yandex")
    else if (startsWith(key, "yandexadditional")) add(shown, "YandexAdditionalBot", "yandex")
    else if (startsWith(key, "yandex")) add(shown, key, "yandex")
    else if (key %in% c("bingbot", "adidxbot")) add(shown, key, "bing")
    else if (key %in% names(ai_readers)) add(shown, key, ai_readers[[key]])
    else if (nzchar(key)) add(shown, key, "google") }
  out
}
as_google <- "This is Google's reading"
unmatched <- function(line) sub("^([A-Za-z]+:?).*$", "\\1 /zzz", line)
# The file with the rules `among` out, but for `keep`; and with a line put in after `line`.
only_rules <- function(file, keep, among = which(file$is_rule)) { y <- file$x; off <- setdiff(among, keep); y[off] <- unmatched(y[off]); y }
with_line <- function(file, line, rule) append(file$x, rule, line)

# --- Statements --------------------------------------------------------------
# A row is a set of findings; each finding is a rule line and what is said of it for each crawler of its group, a list of
# named logicals. `left`: what the row says it does not hold for.
left_out <- function(m) { h <- found(m, "(?:but not for|does not hold for) (.*?): the package's matchers? for (?:it|them) gives? another result")
  # rule_slash_split has a sentence of its own for Claude-User.
  paste(c(vapply(h, `[[`, "", 1L), if (grepl("Claude-User, Anthropic's fetcher|except Claude-User", m)) "'claude-user'"), collapse = " ") }
is_left <- function(who, left) if (who$reader == "claude") grepl("'claude-user", left, ignore.case = TRUE) else grepl(who$label, left, fixed = TRUE)
# The rows whose crawlers are compared by finding(), and what each finding says: a function of the crawler.
finding <- function(file, code, m, names, claims, more = "") {
  left <- left_out(m); out <- list(); all_left <- length(names) > 0
  for (who in crawlers(file, names, covered = !grepl(as_google, m, fixed = TRUE))) {
    said <- claims(who); said <- said[!vapply(said, is.null, NA)]; if (!length(said)) next
    # One that the row leaves out may stand behind "and 2 more", but not one that follows `*`.
    if (grepl(" and [0-9]+ more$", left) && startsWith(who$label, "'") && !is_left(who, left)) { all_left <- FALSE; next }
    all_left <- all_left && is_left(who, left)
    ok <- vapply(said, isTRUE, NA)
    one <- function(what, ok) list(what = paste(code, who$reader, if (who$label == "Bingbot" || who$token == "nobodysbot") "*", what), ok = ok, who = paste(who$label, who$token), message = m, more = paste(more, paste(names(said)[!vapply(said, isTRUE, NA)], collapse = ", ")), code = code)
    out <- c(out, if (is_left(who, left)) list(one("left out rightly", !all(ok))) else Map(one, names(said), ok, USE.NAMES = FALSE))
  }
  # A row that leaves out every crawler of its group says nothing of anybody, but for what Claude-User does with a `/x/`.
  if (length(out) && all_left && !grepl("so Claude-User may fetch", m, fixed = TRUE)) out <- c(out, list(list(what = paste(code, "speaks for somebody"), ok = FALSE, who = "", message = m, more = more, code = code)))
  out
}
blocks <- function(r, line = NULL) r$d %in% "disallow" && (is.null(line) || r$l %in% line)
allows <- function(r, line = NULL) r$d %in% "allow" && (is.null(line) || r$l %in% line)
# "Line L blocks (allows) the path": the crawler gets that result, and by L once the other rules of its type are out. Two
# matchers can name different lines as the one that decides (#120). An empty Disallow can count as an Allow.
is_allow <- function(x) grepl("^Allow", x <- late_colon(x)) | grepl("^Dis[a-z]*:? *([#\001].*)?$", x)
by_line <- function(file, path, who, L, extra = NULL) {
  x <- if (is.null(extra)) file$x else with_line(file, extra[[1]], extra[[2]]); at <- if (!is.null(extra) && L > extra[[1]]) L + 1L else L
  same <- grepl("^(Allow|Dis)", x) & is_allow(x) == is_allow(x[at]); same[at] <- FALSE; y <- x; y[same] <- unmatched(y[same])
  a <- ask(x, path, who); b <- ask(y, path, who); good <- if (is_allow(x[at])) allows else blocks
  good(a) && good(b, at)
}

anchor <- function(file, m, code) {
  out <- list()
  for (h in found(m, "line (\\d+) blocks (?:only the URL with an empty query, )?'([^']*)',? but not '([^']*)'")) {
    L <- as.integer(h[1]); if (grepl("...", h[2], fixed = TRUE)) next # a long path, shown cut
    fixes <- Filter(function(z) z[2] == "" || L %in% numbers(z[2]), found(m, "'Disallow: ([^']*)'(?: for lines? ([0-9, and]+))?(?: to the group|,| and)"))
    held <- Filter(function(z) z[3] == "" || as.integer(z[3]) == L, found(m, "'Allow: ([^']*)' on line (\\d+) keeps the query open(?: for line (\\d+))?, so a 'Disallow: ([^']*)' would not block it(?: for ((?:'[^']*'|, | and |and )+))?"))
    out <- c(out, finding(file, code, m, names_at(file, L), function(who) {
      said <- list("blocks the path" = by_line(file, h[2], who, L), "not the other" = allows(ask(file$x, h[3], who)))
      mine <- Filter(function(z) z[5] == "" || grepl(if (startsWith(who$label, "'")) who$label else "'*'", z[5], fixed = TRUE), held)
      if (length(mine)) for (z in mine) { N <- as.integer(z[2])
        said[["held open by its Allow"]] <- !isFALSE(said[["held open by its Allow"]]) && by_line(file, h[3], who, N, list(L, paste("Disallow:", z[4]))) }
      else if (length(fixes)) said[["added line closes"]] <- blocks(ask(with_line(file, L, paste("Disallow:", fixes[[1]][1])), h[3], who))
      # #108: with the line in, a query is open only by an Allow.
      if (code == "rule_end_anchor_query" && length(fixes)) { y <- with_line(file, L, paste("Disallow:", fixes[[1]][1])); base <- sub("[?].*$", "", h[2])
        said[["added line, other queries"]] <- all(vapply(c("?x=1", "?special", "?x", "?q", "?y=2"), function(q) { r <- ask(y, paste0(base, q), who); blocks(r) || (r$type %in% "allow" && grepl("except those an Allow still opens", m, fixed = TRUE)) }, NA)) }
      said
    }))
  }
  out
}
# allow_end_anchor_query (#41): the Allow opens the path, and the Disallow for the whole site blocks it with the query.
# Each path starts with `/`, so `*/*` matches them all too, as whole_site_value() says (#283).
whole_site <- function(x) { x <- late_colon(x); v <- sub(" *#.*$", "", sub("\001.*$", "", sub("^Dis[a-z]*:? *", "", x))); grepl("^Dis", x) & grepl("^([*]*/|[*]*/?[*]+[$]?)$", v) }
shut_out <- function(file, m, code) unlist(lapply(found(m, "line (\\d+) opens '([^']*)' but not '([^']*)'"), function(h) {
  L <- as.integer(h[1])
  finding(file, code, m, names_at(file, L), function(who) list("opens the path" = by_line(file, h[2], who, L), "not with the query" = blocks(ask(file$x, h[3], who)),
    "by the whole site's Disallow" = blocks(ask(only_rules(file, which(whole_site(file$x)), which(grepl("^Dis", file$x) & !is_allow(file$x))), h[3], who))))
}), recursive = FALSE)
is_type <- function(file) which(grepl("^Disall?ow(ed)?:? .*[.](css|js)", file$x))
# The findings `parts` of a row that names more than one rule in a finding: a crawler it leaves out must contradict one of
# them, so its statements count as one.
one_finding <- function(parts) {
  parts <- unlist(parts, recursive = FALSE); out <- vapply(parts, function(s) endsWith(s$what, "left out rightly"), NA); left <- parts[out]
  by <- split(seq_along(left), vapply(left, `[[`, "", "who"))
  c(parts[!out], unname(lapply(by, function(k) { one <- left[[k[1]]]; one$ok <- any(vapply(left[k], `[[`, NA, "ok")); one })))
}
render <- function(file, m, code) {
  h <- found(m, "Disallow on line (\\d+) \\('[^']*'\\) blocks '([^']*)'")[[1]]; L <- as.integer(h[1])
  # "The Disallow on line 8 does the same for 'a' and 'b'": without names, for all of the row's crawlers.
  others <- found(m, "Disallows? on lines? ([0-9, and]+?) (?:does|do) the same(?: for ((?:'[^']*'|, | and |and )+))?")
  one_finding(c(list(finding(file, code, m, names_at(file, L), function(who) list(
      "blocks the file" = blocks(ask(file$x, h[2], who)), "blocks it alone" = blocks(ask(only_rules(file, L, is_type(file)), h[2], who), L)))),
    unlist(lapply(others, function(z) lapply(numbers(z[1]), function(o) { names <- names_at(file, L); if (nzchar(z[2])) names <- names[vapply(names, function(n) grepl(paste0("'", n, "'"), z[2], fixed = TRUE), NA)]
      finding(file, code, m, names, function(who) {
      own <- vapply(c("x", "y", "z", "zq7"), function(z) utils::URLencode(gsub("[*]+", z, sub("[*]*[$]?$", "", sub("\001.*$", "", sub("^Disal+ow(ed)?:? *", "", late_colon(file$x[o])))))), "")
      list("render: other line" = any(vapply(c(h[2], own), function(p) blocks(ask(only_rules(file, o, is_type(file)), p, who), o), NA)))
    }) })), recursive = FALSE)))
}
reopen <- function(file, m, code) {
  h <- found(m, "Allow on line (\\d+) \\('[^']*'\\) allows '([^']*)'. The Disallow on line (\\d+) blocks '([^']*)'")[[1]]
  L <- as.integer(h[1])
  finding(file, code, m, names_at(file, L), function(who) {
    holds <- by_line(file, h[2], who, L) && by_line(file, h[4], who, as.integer(h[3]))
    # Bing's matcher cuts a name for Bingbot alone.
    list("opens the query" = holds, "who cuts a name" = if (grepl("Google and Bing cut", m, fixed = TRUE)) FALSE)
  })
}
split_rows <- function(file, m, code, at) {
  if (grepl("opens the URL", m, fixed = TRUE)) {
    h <- found(m, "opens the URL '([^']*)', but '([^']*)' stays disallowed by line (\\d+)")[[1]]
    return(finding(file, code, m, names_at(file, at), function(who) list("opens" = by_line(file, h[1], who, at), "stays" = by_line(file, h[2], who, as.integer(h[3])))))
  }
  unlist(lapply(c(found(m, "line (\\d+) blocks the URL '([^']*)', but"), lapply(found(m, "'([^']*)' \\(line (\\d+)\\)"), rev)), function(h)
    finding(file, code, m, names_at(file, as.integer(h[1])), function(who) list("blocks" = by_line(file, h[2], who, as.integer(h[1])), "leaves" = allows(ask(file$x, sub("/$", "", h[2]), who))))), recursive = FALSE)
}
# A rule cut by a NUL, or that ends in a byte only some matchers trim, is another rule to them, which other rows say.
odd_rule <- function(file, L) grepl("[\v\f]$|^[^#]*\001", file$x[L])
# A rule that ends in `/` as a path below it: Claude-User asks for `/x` where the URL is `/x/`.
below <- function(p) paste0(p, if (endsWith(p, "/")) "x")
prefix <- function(file, m, code) {
  own <- lapply(found(m, "'([^']*)' \\(line (\\d+)"), function(h) finding(file, code, m, names_at(file, as.integer(h[2])), function(who) list("sibling is a rule" = ask(only_rules(file, as.integer(h[2])), below(h[1]), who)$l %in% as.integer(h[2]))))
  pair <- lapply(found(m, "line (\\d+) \\('[^']*'\\) (?:also )?matches ((?:'[^']*' \\(line \\d+[^)]*\\)(?:, and |, | and )?(?!line))+)"), function(q) lapply(found(q[2], "'([^']*)' \\(line (\\d+)"), function(s) { L <- as.integer(q[1])
    both <- names_at(file, L); both <- both[tolower(both) %in% tolower(names_at(file, as.integer(s[2])))]
    finding(file, code, m, both, function(who) list("the pair" = ask(only_rules(file, L), below(s[1]), who)$l %in% L)) }))
  one_finding(c(own, unlist(pair, recursive = FALSE)))
}
slash_pair <- function(file, m, code, at) {
  # Lines 2 and 5 name one each for some of the crawlers.
  h <- unlist(lapply(found(m, "The (?:Allow|Disallow)s? on lines? ([0-9, and]+) ha(?:s|ve) '([^']*)' and this one '([^']*)'"), function(h) lapply(numbers(h[1]), function(L) c(L, h[2:3]))), recursive = FALSE)
  unlist(lapply(h, function(h) { long <- below(if (endsWith(h[2], "/")) h[2] else h[3]); both <- names_at(file, at); L <- as.integer(h[1])
    both <- both[tolower(both) %in% tolower(names_at(file, L))]
    finding(file, code, m, if (!odd_rule(file, L) && !odd_rule(file, at)) both, function(who) list("both are rules" = ask(only_rules(file, L), long, who)$l %in% L && ask(only_rules(file, at), long, who)$l %in% at)) }), recursive = FALSE)
}
position <- function(file, m, code, at) unlist(lapply(found(m, "such as ([^ ]*)[.](?: |$)"), function(h)
  finding(file, code, m, names_at(file, at), function(who) list("misses the later parameter" = !ask(file$x, h[1], who)$l %in% at))), recursive = FALSE)
# A rule said to have no effect decides no path, with or without the rest of the file as it is.
probes <- function(line) { v <- sub("^[A-Za-z]+:? *", "", late_colon(line)); v <- gsub("\001.*$", "", v); p <- gsub("[*]+", "x", sub("[$]$", "", v)); p <- if (startsWith(p, "/")) p else paste0("/", p); p <- utils::URLencode(p); unique(c(p, paste0(p, "z"), paste0(p, "?x=1"))) }
inert <- function(file, m, code, at) {
  if (grepl("Google|Bing|Yandex", sub(as_google, "", m, fixed = TRUE))) return(list())
  y <- file$x; y[at] <- unmatched(y[at])
  finding(file, code, m, names_at(file, at), function(who) list("no effect" = all(vapply(probes(file$x[at]), function(p) identical(ask(file$x, p, who)$d, ask(y, p, who)$d), NA))))
}

# --- What a crawler obeys ----------------------------------------------------
# Every rule line is given a path of its own, so that each decides one: what a rule says does not change whose it is.
gets <- function(file, who) {
  L <- which(grepl("^(Allow(AITraining)?|Disall?ow(ed)?)( |:)", file$x)); y <- file$x; y[L] <- sprintf("%s %s/line%d/", sub("^([A-Za-z]+:?).*$", "\\1", y[L]), ifelse(grepl("^[A-Za-z]+ +[*][^:]*$", y[L]), "*", ""), L)
  # `DisallowAITraining` has other readers than `AllowAITraining`, which stays.
  y[L] <- sub("^Allow(?!AI)", "Disallow", y[L], perl = TRUE)
  # An empty rule stays one but while it is asked about: a bare `User-agent:` ends a group only below a rule with a value.
  E <- L[grepl("^[A-Za-z]+:?[ \t]*(#.*)?$", late_colon(file$x[L]))]; full <- y; y[E] <- file$x[E]
  L[vapply(L, function(k) { one <- y; one[k] <- full[k]; ask(one, sprintf("/line%d/x", k), who)$l %in% k }, NA)]
}
standard <- function(file) which(grepl("^(Allow|Disallow):( |$)", file$x) & !file$nul)
obeys_only <- function(file, name, who, S = standard(file)) { own <- unique(file$group[file$ua & key_of(file$name) == key_of(name)])
  identical(intersect(gets(file, who), S), S[file$group[S] %in% own]) }
# It obeys no other group, and one of its own where they have rules.
obeys_no_other <- function(file, name, who, S = standard(file)) { own <- unique(file$group[file$ua & key_of(file$name) == key_of(name)])
  mine <- S[file$group[S] %in% own]; has <- intersect(gets(file, who), S); all(has %in% mine) && (length(has) > 0 || !length(mine)) }
row_names <- function(m) {
  who <- sub("^(On Google(?: and Yandex)?, )?(.*?) (?:obeys?|ignores?|is|are|does|do) .*$", "\\2", m, perl = TRUE)
  sub(" each$", "", gsub(" \\(lines? [^)]*\\)", "", strsplit(who, "[;,] and |[;,] | and ")[[1]]))
}
wildcard <- function(file, m, code, at) {
  lead <- if (startsWith(m, "On Google and Yandex, ")) c("google", "yandex") else if (startsWith(m, "On Google, ")) "google"
  names <- row_names(m); out <- list()
  on <- function(name) { own <- crawlers(file, name, covered = FALSE); if (is.null(lead)) return(own)
    lapply(lead, function(r) list(label = name, token = if (r == own[[1]]$reader) own[[1]]$token else key_of(name), reader = r)) }
  one <- function(what, ok, who, more = "") out[[length(out) + 1L]] <<- list(what = paste(code, who$reader, if (!is.null(lead)) "led", what), ok = isTRUE(ok), who = paste(who$label, who$token), message = m, more = more, code = code)
  short <- sub(" On Bing, .*$", "", sub(" Google's matcher reads only a product token.*$", "", m))
  for (name in names) for (who in on(name)) {
    if (!grepl(as_google, m, fixed = TRUE)) one("obeys only its groups", obeys_no_other(file, name, who), who)
    if (code != "allow_reopens_wildcard_disallow") for (h in found(short, "(?:Allow|Disallow): \\S+ \\(line (\\d+)\\)")) { L <- as.integer(h[1])
      if (!file$nul[L]) one("not its own", !L %in% gets(file, who), who, h[1]) }
    else for (h in found(short, "(\\S+) \\(allowed by Allow: (.*?) on line (\\d+); disallowed for `\\*` by Disallow: (.*?) on line (\\d+)\\)")) {
      one("allowed by its Allow", allows(ask(file$x, h[1], who), as.integer(h[3])), who, h[1])
      # The `*` side: a crawler no group names. Bing's matcher knows two crawlers, so it reads a file that names neither.
      star <- list(token = if (who$reader == "bing") "bingbot" else "nobodysbot", reader = if (who$reader %in% ai_readers) "google" else who$reader)
      plain <- function(y) if (who$reader == "bing") ifelse(file$ua & file$name != "*", "User-agent: x", y) else y
      one("disallowed for `*`", blocks(ask(plain(file$x), h[1], star)), who, h[1])
      one("by that `*` line", blocks(ask(plain(only_rules(file, as.integer(h[5]), which(startsWith(file$x, "Disal")))), h[1], star), as.integer(h[5])), who, h[1])
    }
  }
  # A group said to block everything, or nothing.
  if (!grepl(as_google, m, fixed = TRUE)) for (name in names) for (who in on(name)) {
    if (grepl("which disallows? `/`", short)) one("its group blocks the site", blocks(ask(file$x, "/zq9w", who)), who)
    if (grepl("holds? no Disallow", short)) one("its group blocks nothing", !any(grepl("^Dis", file$x[gets(file, who)]) & !is_allow(file$x[gets(file, who)])), who)
  }
  # Bing's crawlers, where the row says what they obey there.
  for (h in found(m, "On Bing, (Bingbot|AdIdxBot) does obey lines? ([0-9, and-]+)")) { who <- list(label = h[1], token = tolower(h[1]), reader = "bing"); L <- unlist(lapply(strsplit(gsub("and", ",", h[2]), "[, ]+")[[1]], function(z) { e <- numbers(gsub("-", " ", z)); if (length(e) == 2) e[1]:e[2] else e }))
    for (k in L) one("Bing: does obey", k %in% gets(file, who), who, k) }
  out
}
repeated <- function(file, m, code, at) {
  if (!grepl("Google, Bing and Yandex merge", m, fixed = TRUE)) return(list())
  # Two texts: "as line 3 in an earlier group", and for Cloudflare's text "as does line 3, which is in".
  before <- numbers(found(m, " as (?:does |do )?lines? ([0-9]+(?:(?:, | and )[0-9]+(?![0-9]| more))*)")[[1]])
  finding(file, code, m, file$name[at], function(who) { S <- standard(file); S <- S[file$group[S] %in% file$group[c(at, before)]]; list("both groups' rules" = all(S %in% gets(file, who))) })
}
# The crawlers of a group with an empty Disallow obey the groups that name them, and no other.
follow_it <- function(file, m, code, at) if (!grepl("The crawlers this group names follow it", m, fixed = TRUE)) list() else
  finding(file, code, m, setdiff(names_at(file, at), "*"), function(who) list("obeys only its groups" = obeys_only(file, who$name, who),
    # Said only where the crawler is left out: a misspelled rule of the groups that it does not get is a reason too.
    "and their misspelled rules" = if (is_left(who, left_out(m))) obeys_only(file, who$name, who, which(file$is_rule & !file$nul))))
# An Allow of an index page: whom it lets into the folder, by that line, and whom the row says is kept out. A row names a
# matcher for all of the group's crawlers it speaks for.
opens_folder <- function(file, m, code, at) {
  reader <- c("Google's matcher" = "google", "Bing matcher" = "bing", "Claude-User" = "claude", "ChatGPT-User" = "chatgpt", "RFC 9309" = "rfc9309", Yandex = "yandex")
  of <- function(text) unname(reader[vapply(names(reader), grepl, NA, text, fixed = TRUE)])
  h <- found(m, "^For (.*?), (?:this|these) Allows? also opens? .*?[.] (.*?) keeps? (?:it|them|such a folder) blocked")[[1]]
  each <- found(m, "line (\\d+) opens '([^']*)'"); if (!length(each)) each <- lapply(found(m, "also opens (?:its folder|folders such as) '([^']*)'"), function(z) c(at, z))
  own <- list(claude = "claude-user", chatgpt = "chatgpt-user", yandex = "YandexBot")
  unlist(lapply(each, function(z) { L <- as.integer(z[1]); names <- names_at(file, L); out <- list()
    one <- function(what, ok, who) out[[length(out) + 1L]] <<- list(what = paste(code, who$reader, what), ok = isTRUE(ok), who = paste(who$label, who$token), message = m, more = z[2], code = code)
    # A crawler counts where its own matcher gives it a rule of the group.
    asked <- Filter(function(who) who$reader %in% c("google", "bing", "yandex") && any(file$group[gets(file, who)] %in% file$group[L]), crawlers(file, names))
    for (r in of(h[1])) for (who in if (r %in% c("claude", "chatgpt")) list(list(label = r, token = own[[r]], reader = r)) else Filter(function(who) who$reader == r, asked)) {
      by <- ask(file$x, z[2], who); one("opens the folder", allows(by), who)
      if (r == "bing") one("by that line", by$l %in% L, who) }
    for (r in setdiff(of(h[2]), "rfc9309")) for (who in if (r == "claude") list(list(label = r, token = own[[r]], reader = r)) else Filter(function(who) who$reader == r && who$token != "nobodysbot", asked)) one("keeps it blocked", blocks(ask(file$x, z[2], who)), who)
    out }), recursive = FALSE)
}
# --- Single crawlers ----------------------------------------------------------
# What a row says of Claude-User and a URL that ends in `/`.
claude_slash <- function(file, m, code) {
  who <- list(token = "claude-user", reader = "claude"); shown <- function(p) Filter(function(h) !grepl("...", h, fixed = TRUE), found(m, p))
  one <- function(what, ok, p) list(what = paste(code, "claude", what), ok = isTRUE(ok), who = "Claude-User", message = m, more = p, code = code)
  c(lapply(shown("so Claude-User may fetch '([^']*)'"), function(p) one("may fetch it", allows(ask(file$x, p, who)), p)),
    lapply(shown("this Allow does not open '([^']*)' for it"), function(p) one("is not let in", blocks(ask(file$x, p, who)), p)))
}
# The crawlers a full block under `*` is said not to hold for.
not_held <- function(file, m, code) {
  reader <- c("AdsBot-Google" = "google", "AdsBot-Google-Mobile" = "google", "Mediapartners-Google" = "google", AdIdxBot = "bing", YandexAdditionalBot = "yandex")
  unlist(lapply(found(m, "does not hold for (.*?): (?:that|each)"), function(h) { said <- strsplit(h, ", | and ")[[1]]
    lapply(said, function(z) list(what = paste(code, "names a crawler that fetches"), ok = allows(ask(file$x, "/zq9w", list(token = z, reader = if (z %in% names(reader)) reader[[z]] else "google"))), who = z, message = m, more = "", code = code)) }), recursive = FALSE)
}
# The crawlers said to be kept out of every page.
shut_out_all <- function(file, m, code) {
  reader <- c(Googlebot = "google", Bingbot = "bing", YandexBot = "yandex"); said <- strsplit(sub(" cannot crawl any page.*$", "", m), ", | and ")[[1]]
  lapply(said, function(z) list(what = paste(code, reader[[z]], "crawls no page"), ok = all(vapply(c("/", "/zq9w", "/a/b.html", "/x?y=1", "/robots.txt-guide"), function(p) blocks(ask(file$x, p, list(token = z, reader = reader[[z]]))), NA)), who = z, message = m, more = "", code = code))
}
# The AI app said to open no page, and the training crawler said to fetch some.
answers_shut <- function(file, m, code) {
  apps <- found(m, "(ChatGPT|Claude) cannot open")
  stopifnot(length(apps) > 0L)
  unlist(lapply(apps, function(app) {
    openai <- app == "ChatGPT"
    paths <- c("/", "/zq9w", "/a/b.html", "/robots.txt-guide")
    one <- function(what, ok, who) list(what = paste(code, who, what), ok = ok, who = who, message = m, more = "", code = code)
    out <- if (openai) list(token = "chatgpt-user", reader = "chatgpt") else list(token = "claude-user", reader = "claude")
    training <- list(token = if (openai) "GPTBot" else "ClaudeBot", reader = "google")
    list(one("opens no page", all(vapply(paths, function(p) blocks(ask(file$x, p, out)), NA)), out$token),
         one("fetches", all(vapply(c("/", "/zqx", "/zqx/zqx"), function(p) allows(ask(file$x, p, training)), NA)), training$token))
  }), recursive = FALSE)
}
statements <- function(file, code, at, m) switch(code,
  ai_answers_blocked_training_open = answers_shut(file, m, code),
  search_crawlers_blocked = shut_out_all(file, m, code),
  wildcard_group_not_obeyed = not_held(file, m, code),
  rule_end_anchor_query = , rule_query_parameter_valueless = anchor(file, m, code), rule_render_resource_blocked = render(file, m, code),
  allow_end_anchor_query = shut_out(file, m, code), allow_reopens_through_query = reopen(file, m, code), rule_slash_split = c(split_rows(file, m, code, at), claude_slash(file, m, code)), rule_prefix_sibling = prefix(file, m, code),
  rule_slash_pair = slash_pair(file, m, code, at), rule_query_parameter_position = position(file, m, code, at),
  duplicate_rule = , disallow_tied_by_allow = inert(file, m, code, at), user_agent_repeated_group = repeated(file, m, code, at),
  allow_all_disallow = follow_it(file, m, code, at), allow_index_opens_folder = opens_folder(file, m, code, at),
  allow_reopens_wildcard_disallow = , wildcard_rules_not_inherited = , wildcard_disallows_not_inherited = wildcard(file, m, code, at), list())
# --- Rows that should be there -----------------------------------------------
# A finding that Google's matcher makes of every name of a group (the validator looks for findings on its reading) and that
# holds for at least one of the group's crawlers on the matcher that speaks for it must have a row that names its line.
# Only in a file of plain names and standard lines: the others have rules of their own.
plain_file <- function(file) !any(file$nul) && all(grepl("^(User-agent: ([A-Za-z_-]+|[*])|(Allow|Disallow): [^\v\f]*|# c|)$", file$x))
lines_named <- function(d, code) unique(unlist(lapply(d$message[d$code == code], function(m) numbers(gsub("[0-9]+(\\.[0-9.]+)", "", gsub("'[^']*'|RFC 9309 section [0-9.]*|observed [0-9-]*", "", m))))))
rule_value <- function(file, L) sub("^[A-Za-z]+: ", "", file$x[L])
encoded <- function(v) vapply(v, function(z) if (nzchar(z)) utils::URLencode(z) else z, "", USE.NAMES = FALSE)
path_as <- function(v, f) { p <- gsub("*", f, sub("[$]$", "", v), fixed = TRUE); encoded(if (startsWith(p, "/")) p else paste0("/", p)) }
missing_one <- function(file, code, L, tries, d, also = NULL) {
  if (L %in% lines_named(d, code)) return(list())
  names <- names_at(file, L); reads <- lapply(names, function(z) list(label = z, token = if (z == "*") "nobodysbot" else key_of(z), reader = "google"))
  # The validator shows the first path that holds on Google's reading, and asks the crawlers' own readers about that one.
  for (try in tries) if (all(vapply(reads, function(who) isTRUE(try(who)), NA))) {
    own <- vapply(crawlers(file, names), function(who) isTRUE(try(who)), NA); if (!any(own)) break
    who <- crawlers(file, names)[own][[1]]
    # The row of another line that blocks the same path for it says as much.
    if (code == "rule_render_resource_blocked" && any(vapply(lines_named(d, code), function(o) isTRUE(also(who, o)), NA))) break
    return(list(list(what = paste("missing", code), ok = FALSE, who = paste(who$label, who$token), message = "(no row)", more = paste("line", L), code = code)))
  }
  list(list(what = paste("missing", code), ok = TRUE, who = "", message = "(no row)", more = "", code = code))
}
# A crawler named in two groups with rules, of which its own reader gives it only some, needs a row that says so.
missing_repeat <- function(file, d) {
  if (any(file$nul) || !all(grepl("^(User(-a|A)gent: ([A-Za-z_-]+|[*])|(Allow|Disallow): [^\v\f]*|# c|)$", file$x))) return(list())
  S <- which(file$is_rule); at <- which(file$ua & file$name != "*" & file$group %in% file$group[S]); out <- list()
  at <- at[!duplicated(paste(key_of(file$name[at]), file$group[at])) & !key_of(file$name[at]) %in% c(names(ai_readers), "oai-searchbot", "google-extended")]
  for (L in at[duplicated(key_of(file$name[at]))]) { who <- crawlers(file, file$name[L])[[1]]; held <- file$group[at][key_of(file$name[at]) == key_of(file$name[L])]
    if (all(S[file$group[S] %in% held] %in% gets(file, who))) next
    out <- c(out, list(list(what = "missing user_agent_repeated_group", ok = any(d$line == L & startsWith(d$code, "user_agent_")), who = paste(who$label, who$token), message = "(no row)", more = paste("line", L), code = "user_agent_repeated_group"))) }
  out
}
missing_rows <- function(file, d) c(missing_repeat(file, d), missing_paths(file, d))
missing_paths <- function(file, d) {
  if (!plain_file(file)) return(list())
  v <- rule_value(file, seq_along(file$x)); dis <- startsWith(file$x, "Disallow: /"); fill <- c("x", "y", "z"); out <- list()
  first <- !duplicated(paste(file$group, file$x))
  # A rule for a file type pages load has the row that says so instead (#267).
  for (L in which(dis & first & grepl("^/[^?$]*[$]$", v) & !endsWith(v, "*$") & !grepl("[*][^/]*=|[*][.](css|m?js|json)[$]$", v)))
    out <- c(out, missing_one(file, "rule_end_anchor_query", L, lapply(1:3, function(k) function(who) { p <- path_as(v[L], fill[k])
      blocks(ask(file$x, p, who), L) && allows(ask(file$x, paste0(p, c("?x=1", "?y=2", "?z=3")[k]), who)) }), d))
  for (L in which(dis & first & grepl("[?&][a-z]+=$", v) & !grepl("&", v)))
    out <- c(out, missing_one(file, "rule_query_parameter_valueless", L, lapply(1:2, function(k) function(who) { p <- paste0(path_as(v[L], fill[k]), k)
      blocks(ask(file$x, p, who), L) && allows(ask(file$x, sub("=[0-9]$", "", p), who)) }), d))
  # What decides the URL with the query is a Disallow for the whole site, on Google and for the crawler.
  for (L in which(file$is_rule & grepl("^Allow", file$x) & !duplicated(paste(file$group, file$x)) & grepl("^/[^*?$]*[$]$", v)))
    out <- c(out, missing_one(file, "allow_end_anchor_query", L, lapply(c("?x=1", "?y=2", "?z=3"), function(q) function(who) { p <- path_as(v[L], "x"); r <- ask(file$x, paste0(p, q), who); by <- ask(file$x, p, who)
      # Google and Bing's own crawlers read the Allow of an index page as one for its folder, which can come first.
      allows(by) && (by$l %in% L || (endsWith(v[L], "/$") && startsWith(v[by$l], paste0(sub("[$]$", "", v[L]), "index.htm")))) && blocks(r) && whole_site(file$x[r$l]) }), d))
  type <- is_type(file)
  # Google's reading looks for the line that decides a rule's own file, and for the others that block that file too.
  shown <- function(who, L, p) { by <- ask(file$x, p, who)$l; if (is.na(by)) return(FALSE); if (who$reader != "google" || by %in% L) return(TRUE)
    any(vapply(fill, function(f) { q <- path_as(gsub("[*]+", "*", v[by]), f); ask(file$x, q, who)$l %in% by && blocks(ask(only_rules(file, L, type), q, who), L) }, NA)) }
  for (L in which(dis & first & grepl("^/(.*/)?[*]+[.](css|js)[$]?$", v)))
    out <- c(out, missing_one(file, "rule_render_resource_blocked", L, lapply(1:3, function(k) function(who) { p <- path_as(gsub("[*]+", "*", v[L]), fill[k])
      blocks(ask(file$x, p, who)) && shown(who, L, p) && blocks(ask(only_rules(file, L, type), p, who), L) && allows(ask(only_rules(file, integer(), type), p, who)) }), d,
      also = function(who, o) any(vapply(fill, function(f) { p <- path_as(gsub("[*]+", "*", v[L]), f); blocks(ask(file$x, p, who)) && blocks(ask(only_rules(file, o, type), p, who), o) }, NA))))
  for (L in which(dis & first & grepl("^/[!-~]+/$", v) & !grepl("[*$?%]", v)))
    out <- c(out, missing_one(file, "rule_slash_split", L, list(function(who) { p <- encoded(v[L]); blocks(ask(file$x, p, who), L) && allows(ask(file$x, sub("/$", "", p), who)) }), d))
  out
}
