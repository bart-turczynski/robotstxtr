# print.robots_validations shows the documents

    Code
      out <- print(x)
    Output
      <robots_validations>: 1 document, 0 diagnostics
       document validation_status byte_size line_count recognized_directives
              1             valid        42          2                     2
       warning_count error_count
                   0           0
      URLs and other input text are not shown; see $documents, $diagnostics, $map

---

    Code
      print(robots_validate_url("http://169.254.169.254/latest"))
    Output
      <robots_validations>: 1 document, 1 diagnostic
       document validation_status byte_size line_count recognized_directives
              1     not_validated        NA         NA                    NA
       warning_count error_count
                   0           1
      URLs and other input text are not shown; see $documents, $diagnostics, $map

# print.robots_decisions shows counts and a preview

    Code
      out <- print(x)
    Output
      <robots_decisions>: 11 results, 1 source
        allowed: 10  disallowed: 1  unknown: 0
       input_id allowed decision_source
              1   FALSE   rule_disallow
              2    TRUE   default_allow
              3    TRUE   default_allow
              4    TRUE   default_allow
              5    TRUE   default_allow
              6    TRUE   default_allow
              7    TRUE   default_allow
              8    TRUE   default_allow
              9    TRUE   default_allow
             10    TRUE   default_allow
        ... and 1 more row
      URLs and other input text are not shown; see $results, $robots
      To print $robots without the files: x$robots[names(x$robots) != "body"]

# print.robots_engine_decisions_v1 shows the decisions

    Code
      out <- print(x)
    Output
      <robots_engine_decisions_v1 [2027-01-01.3]>: 1 result, 1 evidence source
        decisions: disallow 1
       input_id robots_policy_ruleset matcher_backend policy_status matcher_status
              1                google          google     evaluated      evaluated
       url_decision        reason
           disallow rule_disallow
      URLs and other input text are not shown; see $results, $evidence
      To print $evidence without the files: x$evidence[names(x$evidence) != "body"]

# print.robots_fetches shows the map

    Code
      out <- print(x)
    Output
      <robots_fetches>: 11 inputs, 1 source
        outcomes: ssrf_blocked 11
       input_id source_id http_status fetch_outcome
              1  robots_1          NA  ssrf_blocked
              2  robots_1          NA  ssrf_blocked
              3  robots_1          NA  ssrf_blocked
              4  robots_1          NA  ssrf_blocked
              5  robots_1          NA  ssrf_blocked
              6  robots_1          NA  ssrf_blocked
              7  robots_1          NA  ssrf_blocked
              8  robots_1          NA  ssrf_blocked
              9  robots_1          NA  ssrf_blocked
             10  robots_1          NA  ssrf_blocked
        ... and 1 more row
      URLs and other input text are not shown; see $map, $robots

# print.robots_fetch_comparison shows observations

    Code
      out <- print(x)
    Output
      <robots_fetch_comparison>: 1 observation of 1 variant, 0 of 1 requests
      Status: refused 1
      Differs: none of the compared fields
       observation_id variant_id repeat_index observation_status http_status
                    1          1            1            refused          NA
       body_label
             <NA>
      URLs and other input text are not shown; see $observations, $comparison

---

    Code
      print(x)
    Output
      <robots_fetch_comparison>: 1 observation of 1 variant, 1 of 2 requests
      Status: response 1
      Differs: none of the compared fields
       observation_id variant_id repeat_index observation_status http_status
                    1          1            1           response         200
       body_label
           body_1
      URLs and other input text are not shown; see $observations, $comparison
      To print $observations without the files: x$observations[names(x$observations) != "body"]

# print.robotstxtr_document_comparison shows counts

    Code
      out <- print(x)
    Output
      <robotstxtr_document_comparison>: 2 documents, 1 pair, 2 readers, 0 of 0 requests
      Document status: ok 2
      Pairs by bytes: 0 identical, 1 different, 0 not compared
       table              rows
       pair_readers        2  
       cells              48  
       document_cells     24  
       decision_changes   24  
       probes             12  
       rules               4  
       group_changes       0  
       rule_changes        4  
       other_lines         0  
       other_line_changes  0  
      URLs and other input text are not shown; see $documents, $pairs
      To print $documents without the files: x$documents[names(x$documents) != "body"]

---

    Code
      print(robots_compare_documents(data.frame(document_id = "only", text = "User-agent: *\n"),
      tokens = "examplebot", readers = "google", levels = "bytes", derive_probes = FALSE))
    Output
      <robotstxtr_document_comparison>: 1 document, 0 pairs, 1 reader, 0 of 0 requests
      Document status: ok 1
      URLs and other input text are not shown; see $documents, $pairs
      To print $documents without the files: x$documents[names(x$documents) != "body"]

