# canonical message: allow_end_anchor_query

    Code
      rows$message
    Output
      [1] "The Allow on line 3 opens '/' but not '/?x=1'. This end-anchored Allow may exclude URLs with query strings: a final '$' ends the match at the end of the path and query together, and the Disallow for the whole site blocks the rest. Links that people share often carry a query, such as a tracking parameter. If only the URL without a query is meant to be open, no change is needed."

