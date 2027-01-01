# canonical message: rule_regular_expression

    Code
      rows$message
    Output
      [1] "'/.*\\.pdf$' reads like a regular expression. In robots.txt only '*' and a final '$' are special. Readers take '\\.' literally. This Disallow blocks practically nothing. It misses '/x.pdf'. The plain form is 'Disallow: /*.pdf$'. Use it only if you mean to block URLs such as '/x.pdf'."
      [2] "'/[0-9]+/' reads like a regular expression. In robots.txt only '*' and a final '$' are special. Readers take '[0-9]' literally. This Disallow blocks practically nothing. It misses '/1/'."                                                                                                  
      [3] "'/a/.*' reads like a regular expression. In robots.txt only '*' and a final '$' are special. Readers take '/a/.' literally. This Allow opens practically nothing. It misses '/a/x'. Line 4 already has the plain form, 'Allow: /a/'."                                                        

