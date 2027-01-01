# Rscript check-bing.R LIBRARY, beside one.R. Check the checker itself.
suppressMessages(library(robotstxtr, lib.loc = commandArgs(TRUE)[1]))
source("files.R")
source("says.R")
file <- read_file(c("User-agent: *", "Disallow: /a", "Allow:\t",
                    "User-agent:", "Disallow: /b"))
bing <- list(token = "bingbot", reader = "bing")
lines <- settle(function() gets(file, bing))
file <- read_file(c("User-agent: adidxbot", "Allow: /index.html",
                    "User-agent: adidxbot", "User-agent: Yandex",
                    "Disallow: /", "Allow: /index.html"))
message <- paste("For the package's Bing matcher, this Allow also opens",
                 "its folder '/'. The package's Yandex matcher keeps it blocked.")
said <- settle(function() opens_folder(file, message, "allow_index_opens_folder", 6L))
by_line <- Filter(function(s) endsWith(s$what, "bing by that line"), said)
cat("Lines:", lines, " Later line credited:", vapply(by_line, `[[`, NA, "ok"), "\n")
stopifnot(identical(lines, c(2L, 3L, 5L)), length(by_line) == 1L, !by_line[[1]]$ok)
