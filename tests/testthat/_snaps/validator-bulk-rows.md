# per-line rows of each shape

    Code
      show_rows(name, d)
    Output
      html
      supplied | NA | 2 | error | malformed_line | NA | <html>
      supplied | NA | 3 | error | malformed_line | NA | <p>paragraph</p>1
      supplied | NA | 4 | error | malformed_line | NA | <p>paragraph</p>2
      supplied | NA | 5 | error | malformed_line | NA | <p>paragraph</p>3
      supplied | NA | 6 | error | malformed_line | NA | <p>paragraph</p>4
      supplied | NA | 7 | error | malformed_line | NA | <p>paragraph</p>5
      supplied | NA | 8 | error | malformed_line | NA | <p>paragraph</p>6
      supplied | NA | 9 | error | malformed_line | NA | <p>paragraph</p>7
      supplied | NA | 10 | error | malformed_line | NA | <p>paragraph</p>8
      supplied | NA | 11 | error | malformed_line | NA | <p>paragraph</p>9
      supplied | NA | 12 | error | malformed_line | NA | <p>paragraph</p>10
      supplied | NA | 13 | error | malformed_line | NA | <p>paragraph</p>11
      supplied | NA | 14 | error | malformed_line | NA | <p>paragraph</p>12
      supplied | NA | 39 | error | malformed_line | NA | </html>
      supplied | NA | 1 | warning | accepted_missing_colon | <!doctype | <!DOCTYPE html>
      supplied | NA | 1 | warning | unknown_directive | <!doctype | <!DOCTYPE html>
      supplied | NA | 15 | warning | unknown_directive | <span style="color | <span style="color: c1">
      supplied | NA | 16 | warning | unknown_directive | <span style="color | <span style="color: c2">
      supplied | NA | 17 | warning | unknown_directive | <span style="color | <span style="color: c3">
      supplied | NA | 18 | warning | unknown_directive | <span style="color | <span style="color: c4">
      supplied | NA | 19 | warning | unknown_directive | <span style="color | <span style="color: c5">
      supplied | NA | 20 | warning | unknown_directive | <span style="color | <span style="color: c6">
      supplied | NA | 21 | warning | unknown_directive | <span style="color | <span style="color: c7">
      supplied | NA | 22 | warning | unknown_directive | <span style="color | <span style="color: c8">
      supplied | NA | 23 | warning | unknown_directive | <span style="color | <span style="color: c9">
      supplied | NA | 24 | warning | unknown_directive | <span style="color | <span style="color: c10">
      supplied | NA | 25 | warning | unknown_directive | <span style="color | <span style="color: c11">
      supplied | NA | 26 | warning | unknown_directive | <span style="color | <span style="color: c12">
      supplied | NA | 27 | warning | accepted_missing_colon | <div | <div id1>
      supplied | NA | 27 | warning | unknown_directive | <div | <div id1>
      supplied | NA | 28 | warning | accepted_missing_colon | <div | <div id2>
      supplied | NA | 28 | warning | unknown_directive | <div | <div id2>
      supplied | NA | 29 | warning | accepted_missing_colon | <div | <div id3>
      supplied | NA | 29 | warning | unknown_directive | <div | <div id3>
      supplied | NA | 30 | warning | accepted_missing_colon | <div | <div id4>
      supplied | NA | 30 | warning | unknown_directive | <div | <div id4>
      supplied | NA | 31 | warning | accepted_missing_colon | <div | <div id5>
      supplied | NA | 31 | warning | unknown_directive | <div | <div id5>
      supplied | NA | 32 | warning | accepted_missing_colon | <div | <div id6>
      supplied | NA | 32 | warning | unknown_directive | <div | <div id6>
      supplied | NA | 33 | warning | accepted_missing_colon | <div | <div id7>
      supplied | NA | 33 | warning | unknown_directive | <div | <div id7>
      supplied | NA | 34 | warning | accepted_missing_colon | <div | <div id8>
      supplied | NA | 34 | warning | unknown_directive | <div | <div id8>
      supplied | NA | 35 | warning | accepted_missing_colon | <div | <div id9>
      supplied | NA | 35 | warning | unknown_directive | <div | <div id9>
      supplied | NA | 36 | warning | accepted_missing_colon | <div | <div id10>
      supplied | NA | 36 | warning | unknown_directive | <div | <div id10>
      supplied | NA | 37 | warning | accepted_missing_colon | <div | <div id11>
      supplied | NA | 37 | warning | unknown_directive | <div | <div id11>
      supplied | NA | 38 | warning | accepted_missing_colon | <div | <div id12>
      supplied | NA | 38 | warning | unknown_directive | <div | <div id12>
      supplied | NA | NA | warning | html_body | NA | NA
      supplied | NA | NA | info | no_rules | NA | NA

---

    Code
      show_rows(name, d)
    Output
      query
      supplied | NA | 1 | info | wildcard_group_not_obeyed | user-agent | User-agent: *
      supplied | NA | 26 | info | duplicate_rule | disallow | Disallow: /dup1
      supplied | NA | 27 | info | duplicate_rule | disallow | Disallow: /dup2
      supplied | NA | 28 | info | duplicate_rule | disallow | Disallow: /dup3
      supplied | NA | 29 | info | duplicate_rule | disallow | Disallow: /dup4
      supplied | NA | 30 | info | duplicate_rule | disallow | Disallow: /dup5
      supplied | NA | 31 | info | duplicate_rule | disallow | Disallow: /dup6
      supplied | NA | 32 | info | duplicate_rule | disallow | Disallow: /dup7
      supplied | NA | 33 | info | duplicate_rule | disallow | Disallow: /dup8
      supplied | NA | 34 | info | duplicate_rule | disallow | Disallow: /dup9
      supplied | NA | 35 | info | duplicate_rule | disallow | Disallow: /dup10
      supplied | NA | 36 | info | duplicate_rule | disallow | Disallow: /dup11
      supplied | NA | 37 | info | duplicate_rule | disallow | Disallow: /dup12
      supplied | NA | 2 | info | rule_query_parameter_position | disallow | Disallow: /list1/*?sort=
      supplied | NA | 3 | info | rule_query_parameter_position | disallow | Disallow: /list2/*?sort=
      supplied | NA | 4 | info | rule_query_parameter_position | disallow | Disallow: /list3/*?sort=
      supplied | NA | 5 | info | rule_query_parameter_position | disallow | Disallow: /list4/*?sort=
      supplied | NA | 6 | info | rule_query_parameter_position | disallow | Disallow: /list5/*?sort=
      supplied | NA | 7 | info | rule_query_parameter_position | disallow | Disallow: /list6/*?sort=
      supplied | NA | 8 | info | rule_query_parameter_position | disallow | Disallow: /list7/*?sort=
      supplied | NA | 9 | info | rule_query_parameter_position | disallow | Disallow: /list8/*?sort=
      supplied | NA | 10 | info | rule_query_parameter_position | disallow | Disallow: /list9/*?sort=
      supplied | NA | 11 | info | rule_query_parameter_position | disallow | Disallow: /list10/*?sort=
      supplied | NA | 12 | info | rule_query_parameter_position | disallow | Disallow: /list11/*?sort=
      supplied | NA | 13 | info | rule_query_parameter_position | disallow | Disallow: /list12/*?sort=
      supplied | NA | 2 | info | rule_query_crawl_not_index | disallow | Disallow: /list1/*?sort=
      supplied | NA | 1 | info | rule_query_parameter_valueless | user-agent | User-agent: *
      supplied | NA | 14 | info | rule_prefix_sibling | disallow | Disallow: /dup1

---

    Code
      show_rows(name, d)
    Output
      prose
      supplied | NA | 1 | error | malformed_line | NA | word1
      supplied | NA | 2 | error | malformed_line | NA | word2
      supplied | NA | 3 | error | malformed_line | NA | word3
      supplied | NA | 4 | error | malformed_line | NA | word4
      supplied | NA | 5 | error | malformed_line | NA | word5
      supplied | NA | 6 | error | malformed_line | NA | word6
      supplied | NA | 7 | error | malformed_line | NA | word7
      supplied | NA | 8 | error | malformed_line | NA | word8
      supplied | NA | 9 | error | malformed_line | NA | word9
      supplied | NA | 10 | error | malformed_line | NA | word10
      supplied | NA | 11 | error | malformed_line | NA | word11
      supplied | NA | 12 | error | malformed_line | NA | word12
      supplied | NA | 13 | warning | unknown_directive | note 1 | Note 1: some words
      supplied | NA | 14 | warning | unknown_directive | note 2 | Note 2: some words
      supplied | NA | 15 | warning | unknown_directive | note 3 | Note 3: some words
      supplied | NA | 16 | warning | unknown_directive | note 4 | Note 4: some words
      supplied | NA | 17 | warning | unknown_directive | note 5 | Note 5: some words
      supplied | NA | 18 | warning | unknown_directive | note 6 | Note 6: some words
      supplied | NA | 19 | warning | unknown_directive | note 7 | Note 7: some words
      supplied | NA | 20 | warning | unknown_directive | note 8 | Note 8: some words
      supplied | NA | 21 | warning | unknown_directive | note 9 | Note 9: some words
      supplied | NA | 22 | warning | unknown_directive | note 10 | Note 10: some words
      supplied | NA | 23 | warning | unknown_directive | note 11 | Note 11: some words
      supplied | NA | 24 | warning | unknown_directive | note 12 | Note 12: some words
      supplied | NA | NA | info | no_rules | NA | NA

---

    Code
      show_rows(name, d)
    Output
      agents
      supplied | NA | 1 | info | user_agent_cut | user-agent | User-agent: Readera/1.1
      supplied | NA | 2 | info | user_agent_cut | user-agent | User-agent: Readerb/1.2
      supplied | NA | 3 | info | user_agent_cut | user-agent | User-agent: Readerc/1.3
      supplied | NA | 4 | info | user_agent_cut | user-agent | User-agent: Readerd/1.4
      supplied | NA | 5 | info | user_agent_cut | user-agent | User-agent: Readere/1.5
      supplied | NA | 6 | info | user_agent_cut | user-agent | User-agent: Readerf/1.6
      supplied | NA | 7 | info | user_agent_cut | user-agent | User-agent: Readerg/1.7
      supplied | NA | 8 | info | user_agent_cut | user-agent | User-agent: Readerh/1.8
      supplied | NA | 9 | info | user_agent_cut | user-agent | User-agent: Readeri/1.9
      supplied | NA | 10 | info | user_agent_cut | user-agent | User-agent: Readerj/1.10
      supplied | NA | 11 | info | user_agent_cut | user-agent | User-agent: Readerk/1.11
      supplied | NA | 12 | info | user_agent_cut | user-agent | User-agent: Readerl/1.12

---

    Code
      show_rows(name, d)
    Output
      groups
      supplied | NA | 4 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readera
      supplied | NA | 9 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readerb
      supplied | NA | 14 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readerc
      supplied | NA | 19 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readerd
      supplied | NA | 24 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readere
      supplied | NA | 29 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readerf
      supplied | NA | 34 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readerg
      supplied | NA | 39 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readerh
      supplied | NA | 44 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readeri
      supplied | NA | 49 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readerj
      supplied | NA | 54 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readerk
      supplied | NA | 59 | warning | wildcard_disallows_not_inherited | user-agent | User-agent: Readerl
      supplied | NA | 1 | info | wildcard_group_not_obeyed | user-agent | User-agent: *
      supplied | NA | 6 | info | duplicate_rule | disallow | Disallow: /own1/
      supplied | NA | 11 | info | duplicate_rule | disallow | Disallow: /own2/
      supplied | NA | 16 | info | duplicate_rule | disallow | Disallow: /own3/
      supplied | NA | 21 | info | duplicate_rule | disallow | Disallow: /own4/
      supplied | NA | 26 | info | duplicate_rule | disallow | Disallow: /own5/
      supplied | NA | 31 | info | duplicate_rule | disallow | Disallow: /own6/
      supplied | NA | 36 | info | duplicate_rule | disallow | Disallow: /own7/
      supplied | NA | 41 | info | duplicate_rule | disallow | Disallow: /own8/
      supplied | NA | 46 | info | duplicate_rule | disallow | Disallow: /own9/
      supplied | NA | 51 | info | duplicate_rule | disallow | Disallow: /own10/
      supplied | NA | 56 | info | duplicate_rule | disallow | Disallow: /own11/
      supplied | NA | 61 | info | duplicate_rule | disallow | Disallow: /own12/
      supplied | NA | 7 | info | rule_query_crawl_not_index | disallow | Disallow: /*?page1
      supplied | NA | 4 | info | rule_slash_split | user-agent | User-agent: Readera
      supplied | NA | 9 | info | rule_slash_split | user-agent | User-agent: Readerb
      supplied | NA | 14 | info | rule_slash_split | user-agent | User-agent: Readerc
      supplied | NA | 19 | info | rule_slash_split | user-agent | User-agent: Readerd
      supplied | NA | 24 | info | rule_slash_split | user-agent | User-agent: Readere
      supplied | NA | 29 | info | rule_slash_split | user-agent | User-agent: Readerf
      supplied | NA | 34 | info | rule_slash_split | user-agent | User-agent: Readerg
      supplied | NA | 39 | info | rule_slash_split | user-agent | User-agent: Readerh
      supplied | NA | 44 | info | rule_slash_split | user-agent | User-agent: Readeri
      supplied | NA | 49 | info | rule_slash_split | user-agent | User-agent: Readerj
      supplied | NA | 54 | info | rule_slash_split | user-agent | User-agent: Readerk
      supplied | NA | 59 | info | rule_slash_split | user-agent | User-agent: Readerl

