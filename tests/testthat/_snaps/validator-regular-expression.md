# canonical message: rule_regular_expression

    Code
      rows$message
    Output
      [1] "'/.*\\.pdf$' reads like a regular expression. In robots.txt only '*' and a final '$' are special, so crawlers take '\\.' literally, and this Disallow blocks practically nothing. It misses '/x.pdf', for example. The plain form is 'Disallow: /*.pdf$'. On its own, that line blocks URLs such as '/x.pdf', so use it only if you mean that."
      [2] "'/[0-9]+/' reads like a regular expression. In robots.txt only '*' and a final '$' are special, so crawlers take '[0-9]' literally, and this Disallow blocks practically nothing. It misses '/1/', for example."                                                                                                                               
      [3] "'/a/.*' reads like a regular expression. In robots.txt only '*' and a final '$' are special, so crawlers take '/a/.' literally, and this Allow opens practically nothing. It misses '/a/x', for example. The plain form is 'Allow: /a/'. On its own, that line opens URLs such as '/a/x', so use it only if you mean that."                    

