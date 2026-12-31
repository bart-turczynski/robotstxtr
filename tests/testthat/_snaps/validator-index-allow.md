# canonical message: allow_index_opens_folder

    Code
      rows$message
    Output
      [1] "For Google's matcher, this Allow also opens its folder '/d/'. Claude-User and the package's Yandex and RFC 9309 matchers keep it blocked by the Disallow on line 2. To open it for all of them, add `Allow: /d/$` and `Allow: /d$` to this group (Claude-User asks for '/d/' without its last '/'); to keep it closed, add `Disallow: /d/*$` to this group. Google's matcher does this whatever follows 'index.htm', here with the pattern '/d/index.html.bak', which is not the index page alone."

