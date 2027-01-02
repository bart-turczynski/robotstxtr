# yfiles.R: write_file() gives the lines of a random robots.txt file that names Yandex's and Bing's crawlers, `*` and others, for rows.R
pick <- function(x, ...) x[sample.int(length(x), ...)]
names_pool <- c("YandexBot", "Yandex", "YandexB", "YandexBot/3.0", "YandexBot/4.0", "yandexbot",
  "YandexAdditionalBot", "YandexAdditional", "YandexAdditionalBot/1.0", "YandexAdditional/1.0",
  "YandexImages", "YandexImages/3.0", "YandexMedia", "yandeximages",
  "examplebot", "bingbot", "adidxbot", "bingbot/2.0", "Googlebot", "adidxbot/2.0", "BingBot", "bingbot spider", "otherbot", "*",
  "ChatGPT-User", "Claude-User", "GoogleAgent-URLContext", "OAI-SearchBot", "Google-Extended", "GPTBot", "ClaudeBot")
weight <- c(rep(2, 14), 4, rep(3, 4), 2, 1, 1, 3, 3, .6, 2, .5, 2, .3, 2, 2)
paths <- list(c("/", "/*", "/*$", "/robots.txt", "/robots.txt$", "/admin", "/$"),
  c("/x$","/x","/x?","/*x$","/x?*","/x*$","/x?x","/x?special","/*q","/*x?$","/x?$","/*?*=*","/*?*","/xab$","/xab","/*?*=","/\u00e9$","/%C3%A9$"),
  c("/x?s=","/x","/*?s=","/x?s","/*&s=","/x?*","/\u00e9?s=","/%c3%a9?s="),
  c("/a/*.css","/*.css","/a/*.css$","/a","/a/","/a*s","/*.js","/a/x.css","/%C3%A9/*.css","/\u00e9/*.css","/***.css"),
  c("/feed","/feeds","/feed/x","/feedsx","/f*s","/fe","/feed\v","/feed\f","/***d","/feedy","/\u00e9","/\u00e9s","/%C3%A9s"),
  c("/c","/*/x/","/c?q=","/c*","/*/x/$","/","/c$","*/y/","/c/d","/\u00e9"),
  c("/x/","/x","/y/","/y","/","/x/$","/x/*","/*/x/","/y/*$","/\u00e9/","/\u00e9","/%c3%a9/"),
  c("/ab","/ab/c","/a*","/a*$","/*b","/ab/*","/abcd","/a**","/ab$","/*c","/","/caf\u00e9","/a%3cb","/a<b","/a*****","/ab/open/","/ab/c$"),
  c("/","/$","/x","/x$","/?","/?*","/?utm=","/*","/x?","/a/b$","/index.html","/a/index.htm","/a/$","/index.html"),
  c("/a/index.html","/a/index.html","/a/index.htm","/a/index.html$","/a/index.html?x=1","/a/index.htmx","/*/index.html","/a*/index.htm","/a/b/index.html","/index.html","*/index.html",
    "/a/","/a","/a/$","/a/*","/a/b/","/a/b","/","/*","/$","/a/*.css","/a/x?s=","/a/*$","/x:y"))
write_file <- function() {
  pool <- pick(paths, 1)[[1]]; if (runif(1) < .2) pool <- unlist(paths)
  gap <- function(p) if (runif(1) < p) pick(c("", "", "# c", "Sitemap: https://example.com/s"), 1, prob = c(4, 4, 2, .7))
  bad <- runif(1) < .04
  # \001 stands for a NUL (bytes_of()): in one file of twelve, some rules or comments hold one.
  nul <- runif(1) < .08
  odd <- runif(1) < .3
  rule <- function() paste0(pick(c("Disallow: ", "Allow: ", "Disalow: ", "Disallowed: ", "Allow ", "Disallow ",
      "AllowAITraining: ", "Disallow /a:", "Allow /a: ", "Disalow /a:"), 1, prob = c(3, 1.6, if (odd) c(.3, .2, .1, .1, .3, .2, .15, .05) else c(.02, rep(0, 7)))),
    if (runif(1) < .04) "" else pick(pool, 1), if (nul && runif(1) < .2) pick(c("\001", "\001x", " # \001"), 1))
  group <- function(name) {
    out <- c(paste(if (runif(1) < .06) pick(c("UserAgent:", "User-agent", "User agent:", "User-agents:"), 1) else "User-agent:", name))
    while (runif(1) < .4) out <- c(out, gap(.3), paste("User-agent:", pick(names_pool, 1, prob = weight)))
    out <- c(out, gap(.08))
    for (k in seq_len(pick(1:4, 1))) out <- c(out, rule(), bare(), gap(.07))
    c(out, if (runif(1) < .8) "")
  }
  # A User-agent line that names nobody, below a rule. A comment or a space after its colon is another line to Bingbot.
  bare <- function() if (odd && runif(1) < .12) c(gap(.2), paste0(if (runif(1) < .2) "UserAgent:" else "User-agent:", pick(c("", "", "", " ", " # c"), 1)), rule())
  star <- if (runif(1) < .15) "UserAgent: *" else "User-agent: *"
  out <- unlist(lapply(pick(names_pool, pick(1:3, 1, prob = c(3, 4, 2)), prob = weight), group))
  if (runif(1) < .6) {
    s <- c(star, gap(.05), vapply(seq_len(pick(1:3, 1)), function(k) rule(), ""), bare(), "")
    out <- if (runif(1) < .7) c(s, out) else c(out, s)
    if (runif(1) < .15) out <- c(out, "", "User-agent: *", gap(.2), if (runif(1) < .3) "User-agent: other", rule(), rule())
  }
  # \002 stands for a byte that is no UTF-8 (bytes_of()): in a comment it changes no rule.
  if (bad) c("# \002", out) else out
}
# The file of `lines` as bytes, in which \001 stands for a NUL and \002 for \xff.
bytes_of <- function(lines) {
  out <- charToRaw(enc2utf8(paste0(paste(lines, collapse = "\n"), "\n")))
  out[out == as.raw(1)] <- as.raw(0); out[out == as.raw(2)] <- as.raw(255)
  out
}
