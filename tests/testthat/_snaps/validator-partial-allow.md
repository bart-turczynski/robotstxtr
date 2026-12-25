# canonical message: disallow_tied_for_some

    Code
      rows$message[[1L]]
    Output
      [1] "Readers disagree on the path '/': to some, the Allow on line 2 has the pattern of this Disallow, and Allow wins ties (RFC 9309 section 2.2.2). Google's matcher and the package's Bing matcher (for Bingbot) allow the path by that Allow; the package's Yandex and RFC 9309 matchers do not apply that Allow to it and block it by this Disallow. To open it for all of them, write line 2 as `Allow: /`; if not, delete line 2."

