# canonical message: search_crawlers_blocked

    Code
      bc_rows("User-agent: *", "Disallow: /")$message
    Output
      [1] "Googlebot, Bingbot and YandexBot cannot crawl any page on this site. `Disallow: /` on line 2 blocks every page for them. This can make sense for a test site, but it can cost you visitors from Google, Bing or Yandex. Google and Yandex can still list a blocked URL in search results, Google without a description."

# canonical message: ai_answers_blocked_training_open

    Code
      ac_rows(ac_openai, "User-agent: GPTBot", "Allow: /")$message
    Output
      [1] "ChatGPT cannot open pages on this site to answer questions, but OpenAI can still collect them to train its models. `Disallow: /` on line 3 blocks ChatGPT-User. In tests, ChatGPT-User followed only the rules for `OAI-SearchBot`. OpenAI says the site can still appear as a link in ChatGPT search, but not as a source for answers. GPTBot, which collects pages for training, has its own group (line 5). If you want it this way, nothing needs to change. For the reverse, `GPTBot` would have its own group with `Disallow: /` as the only rule, and `OAI-SearchBot` one that allows the pages you want it to open."
    Code
      ac_rows("User-agent: *", "Disallow: /", "", "User-agent: ClaudeBot", "Allow: /")$
        message
    Output
      [1] "Claude cannot open pages on this site to answer questions, but Anthropic can still collect them to train its models. `Disallow: /` on line 2 blocks Claude-User. ClaudeBot, which collects pages for training, has its own group (line 4). If you want it this way, nothing needs to change. For the reverse, `ClaudeBot` would have its own group with `Disallow: /` as the only rule, and `Claude-User` one that allows the pages you want it to open."

