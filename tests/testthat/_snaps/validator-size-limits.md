# canonical message: file_over_size_limit

    Code
      sl_limit(sl_rows(body))$message
    Output
      [1] "The file is 520,000 bytes long. Google reads the first 512,000 bytes only, up to line 2. The package's Bing matcher stops there too: Bing documents no limit, but Bingbot was observed to stop somewhere from 500,100 to 512,000 bytes. The rows about groups and rules speak of the lines up to there, for every crawler; a row on a later line says how that line is written, or what a matcher that reads it does, not what Google or Bing does with it. Yandex documents that it takes a file over 500 KB as one that allows everything. Claude-User, Anthropic's fetcher, was observed to fetch no page of a site whose file is over 500,000 bytes, whatever its rules say, so no row speaks for it."

