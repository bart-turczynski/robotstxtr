# print.robots_validations shows the documents

    Code
      out <- print(x)
    Output
      <robots_validations>: 1 document, 0 diagnostics
       source_id validation_status byte_size line_count recognized_directives
        supplied             valid        42          2                     2
       warning_count error_count
                   0           0

---

    Code
      print(robots_validate_url("http://169.254.169.254/latest"))
    Output
      <robots_validations>: 1 document, 1 diagnostic
       source_id validation_status byte_size line_count recognized_directives
        robots_1     not_validated        NA         NA                    NA
       warning_count error_count
                   0           1

# print.robots_decisions shows counts and a preview

    Code
      out <- print(x)
    Output
      <robots_decisions>: 11 results, 1 source
        allowed: 10  disallowed: 1  unknown: 0
       input_id                         url user_agent allowed decision_source
              1 https://example.com/private     my-bot   FALSE   rule_disallow
              2   https://example.com/page1     my-bot    TRUE   default_allow
              3   https://example.com/page2     my-bot    TRUE   default_allow
              4   https://example.com/page3     my-bot    TRUE   default_allow
              5   https://example.com/page4     my-bot    TRUE   default_allow
              6   https://example.com/page5     my-bot    TRUE   default_allow
              7   https://example.com/page6     my-bot    TRUE   default_allow
              8   https://example.com/page7     my-bot    TRUE   default_allow
              9   https://example.com/page8     my-bot    TRUE   default_allow
             10   https://example.com/page9     my-bot    TRUE   default_allow
        ... and 1 more row

# print.robots_engine_decisions_v1 shows the decisions

    Code
      out <- print(x)
    Output
      <robots_engine_decisions_v1 [2026-12-07.1]>: 1 result, 1 evidence source
       input_id                         url robots_policy_ruleset matcher_backend
              1 https://example.com/private                google          google
       policy_status matcher_status url_decision        reason
           evaluated      evaluated     disallow rule_disallow

# print.robots_fetches shows the map

    Code
      out <- print(x)
    Output
      <robots_fetches>: 11 inputs, 1 source
       input_id                        url source_id http_status fetch_outcome
              1  http://169.254.169.254/p1  robots_1          NA  ssrf_blocked
              2  http://169.254.169.254/p2  robots_1          NA  ssrf_blocked
              3  http://169.254.169.254/p3  robots_1          NA  ssrf_blocked
              4  http://169.254.169.254/p4  robots_1          NA  ssrf_blocked
              5  http://169.254.169.254/p5  robots_1          NA  ssrf_blocked
              6  http://169.254.169.254/p6  robots_1          NA  ssrf_blocked
              7  http://169.254.169.254/p7  robots_1          NA  ssrf_blocked
              8  http://169.254.169.254/p8  robots_1          NA  ssrf_blocked
              9  http://169.254.169.254/p9  robots_1          NA  ssrf_blocked
             10 http://169.254.169.254/p10  robots_1          NA  ssrf_blocked
        ... and 1 more row

# print.robots_fetch_comparison shows observations

    Code
      out <- print(x)
    Output
      <robots_fetch_comparison>: 1 observation of 1 variant, 0 of 1 requests
      Status: refused 1
      Differs: nothing among the completed observations
       observation_id     label repeat_index observation_status http_status
                    1 variant_1            1            refused          NA
       body_label
             <NA>

---

    Code
      print(x)
    Output
      <robots_fetch_comparison>: 1 observation of 1 variant, 1 of 2 requests
      Status: response 1
      Differs: nothing among the completed observations
       observation_id     label repeat_index observation_status http_status
                    1 variant_1            1           response         200
       body_label
           body_1

