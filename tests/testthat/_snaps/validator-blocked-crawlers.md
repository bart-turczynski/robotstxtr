# canonical message: search_crawlers_blocked

    Code
      bc_rows("User-agent: *", "Disallow: /")$message
    Output
      [1] "Googlebot, Bingbot and YandexBot cannot crawl any page on this site. `Disallow: /` on line 2 blocks every page for them. This can make sense for a test site, but it can cost you visitors from Google, Bing or Yandex. Google and Yandex can still list a blocked URL in search results, Google without a description."

