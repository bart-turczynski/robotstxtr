# Versioned, engine-aware robots policy and matcher facade (ROBO-unowhvjx).
#
# The v1 facade deliberately keeps four concepts separate: neutral acquisition
# evidence, an engine status-policy ruleset, a matcher backend, and the robots
# product token used for group selection. The legacy public functions remain
# unchanged; as_legacy_robots_decisions_v1() is the explicit bridge back to
# their Google-oriented result schema.

engine_contract_id_v1 <- function() {
  "robotstxtr.engine-aware/v1"
}

# 2027-01-01.3: the `gemini` reader writes an escaped letter, digit, `-`, `.`,
# `_` or `~` in a URL as the plain character and the hex digits of every other
# escape in upper case before it compares, as Gemini was seen to (#273,
# design/reserved-escapes.md), so decisions move on a URL with such an escape.
# Two names are new in `url_steps`, `decode_path_dot` and
# `decode_query_unreserved`, which no other reader has. `readers$behaviors`
# gains their rows and `decode_path_unreserved` for `gemini`, whose
# `uppercase_escapes` is modeled now. No column is new and no other reader
# changed.
# And robotstxtbing 0.6.0 (profiles bingbot-2027-01-01.1 and
# adidxbot-2027-01-01.1, #203): the bing matcher and profile revisions moved, no
# policy revision did. Both facades publish the steps and the profile revision,
# so both moved.
#
# 2027-01-01.2: the `chatgpt` and `claude` readers change a URL as their agents
# were seen to (#246, #251, design/reserved-escapes.md), so decisions move on a
# path that holds an escape such as `%24`, and on a URL with a query. Six names
# are new in `url_steps`. In the path: `decode_path_escapes` and
# `decode_path_unreserved` in both, `decode_path_semicolon` and
# `encode_path_plus` in `chatgpt`. In the query, rebuilt from its parameters:
# `rebuild_query_chatgpt` and `rebuild_query_claude`. `claude` also checks the
# URL with the path's escapes as written, and disallows it if either form is
# blocked; `matcher_url` is the form that decided. `readers$behaviors` gains a
# row for each step, for `claude`'s second check, and for what was not asked:
# a query with such a part stays as it was, and the note says that the answer is
# approximate. No column is new, no other reader changed and no policy or
# matcher revision moved. Both facades publish the steps, so both moved.
#
# 2027-01-01.1: texts that the contract and the results publish no longer name
# tickets, test hosts or internal documents (#268): the reader notes and their
# sources, the preset behaviors, the capability notes and a claude tier's
# evidence; and a generic mode is no longer "the core's". And no column that
# repeats an input carries its names (#265). No decision, column, type or order
# changed; no policy or matcher revision moved. Both facades publish the texts,
# so both moved.
#
# 2026-12-31.3: the rfc9309 register (`variant_points`) gains two readings
# (#245): `ends_pattern` of `inner_dollar`, a `$` that ends its pattern where it
# stands, and `control_c1` of `del_octet`, U+0080 to U+009F as control
# characters. And where three rules or more tie, `allow_identical` and
# `allow_same_set` of `tie` allow only if each disallow has an equivalent allow.
# So `rfc9309_basis` is weaker on some rows; no decision moved. The rfc9309
# matcher revision moved, no policy revision did. Both facades publish the
# register, so both moved.
#
# 2026-12-31.2: the bing matcher reads the complete lines of a file's first
# 512,000 bytes (#238, bing_body_window()), so decisions move on a longer file,
# and a fetched file cut after at least that many has the bing ruleset's own
# cell, the documentation gap of its uncut form, where it was
# `incomplete_evidence`: no answer, as before. The limit is observed on one
# host, within a range of 500,100 to 512,000 bytes, and Bing documents none.
# The bing row of `readers$readers` publishes `body_limit_bytes` 512000 from
# "bing", both NA before, and bing rows have it as `policy_body_limit_bytes`.
# The bing policy revision moved; the matcher revision did not, as the vendored
# core is the same. Both facades publish the reader table, so both moved.
#
# 2026-12-31.1: robotstxtyandex 0.6.0 (profile yandex-0.4.0, #203): between two
# `User-agent` lines the yandex matcher skips a line without a colon, as
# Yandex's tester does, so both lines name one group. The yandex matcher and
# profile revisions moved, no policy revision did. Both facades publish the
# profile revision, so both moved.
#
# 2026-12-29.1: the evidence `safety_block_reason` set gains "redirect-body",
# a reason code of a coming ssrfr (design/engine-profiles.md section 2). No
# request robotstxtr makes can get it. Both facades share the evidence schema,
# so both revisions moved.
#
# 2026-12-26.3: robotstxtbing 0.5.0 (#127, #76): `adidxbot` also selects a
# group whose value is its name followed by a dot or a digit, so its mode is
# `exact_or_suffix_only`, a new `group_selection` value, in place of
# `exact_only`; `bingbot`'s `exact_or_suffix_else_wildcard` takes the same two;
# and three more characters make a rule inert. The bing matcher revision moved,
# no policy revision did. Both facades publish the selection modes, so both
# moved.
#
# 2026-12-26.2: Google's robots.txt page changed on 2 December 2026 (#139).
# The google ruleset reads a 429 as it reads a 5xx (`context_required`,
# `documented`, where it was a `documentation_gap`). The policy table gains
# two rows per ruleset, `tls_failure` and `client_limit`, for failures that
# were read from `transport`: under google a TLS failure is `inferred`, and a
# limit or check of our own `application_choice` (also under rfc9309); no
# decision moves, every one is `context_required` or a gap as before.
# `error_class` gains `robots_client_limit`, which tells those failures apart
# from a `network_error`. And APIs-Google leaves `crawler_tokens` (#144):
# Google says it ignores robots.txt, so its rows are the plain matcher's
# reading, `*` included, `application_choice` with a note. So are the rows of
# every other crawler whose operator says it ignores robots.txt or follows
# another crawler's group, and a few more gain a note
# (crawler_token_statements()).
# The google policy revision moved with it; evidence and results that were
# saved keep the revision, and the reading, they were made with. Both facades
# share the results schema, so both moved.
#
# 2026-12-26.1: the policy table gains a `redirect_past_engine_limit` row per
# ruleset, which a chain longer than the ruleset's engine follows now reads in
# place of `redirect_over_budget` (#125). Under bing it is `allow_all` with
# provenance `observed` and the new reason `redirect_past_limit_allow_all`:
# past its ten redirects Bingbot crawled the host as if it had no robots.txt
# (design/crawler-fetch-probes.md). `redirect_over_budget` stays a gap there,
# because it also covers a fetch that stopped where Bingbot would go on. Every
# other ruleset's new cell equals its old one. The bing policy revision moved
# with that answer. Both facades share the table, so both moved.
#
# 2026-12-25.2: `catch_all = TRUE` asks what a crawler that no group names may
# do (#50). Its rows have an NA `robots_product_token` and the new
# `group_selection` value `wildcard_only`, and the published reader table gains
# `catch_all`, whether a reader takes it. No decision, policy or matcher
# revision moved. Both facades publish the reader table, so both moved.
#
# 2026-12-25.1: robotstxtyandex 0.5.0 (profile yandex-0.3.0, #93):
# `YandexAdditionalBot` selects by ranked names (`ranked_names_only`, a new
# `group_selection` value, in place of `exact_only`), so its decisions move,
# both ways, on a body naming such a group; and robotstxtbing 0.4.0 (#86), whose
# Bing crawlers obey more field names and some lines with no colon. Both
# matcher revisions moved, no policy revision did. Both facades publish the
# selection modes, so both moved.
#
# The same unreleased revision also gives the rfc9309 register
# (`variant_points`) the point `lone_percent` (#126): a `%` without two hex
# digits after it compares as written, where it was `%25`, so decisions move
# on a row whose rule or URL holds one. The rfc9309 matcher revision moved.
#
# So does the point `refused_rule` (#136): an Allow or Disallow line that the
# rfc9309 matcher can't read ends the list of User-agent lines, where the next
# User-agent line joined it, so decisions move on such a body.
#
# 2026-12-24.1: evidence and results lose `ssrf_guard`, with the argument it
# recorded (ADR 0001 section 6, #58). `fetch_allow_ranges` records every range
# a caller reopened. No other column, value or policy revision moved. Both
# facades share the evidence schema, so both moved.
#
# 2026-12-23.1: `redirect_limit` reports the caller's limit instead of a
# fixed five, and evidence and results gain
# `acquisition_connect_timeout_seconds`. The contract publishes
# `redirect_limits`, how many redirects each ruleset's engine follows: a chain
# past it is read by the ruleset's `redirect_over_budget` cell whatever the
# fetch reached, and one a limit under five cut short is `not_evaluated` with
# the new policy reason `redirect_limit_below_five`. Evidence fetched at the
# default limit reads as before, so no policy revision moved. Both facades
# share the evidence schema, so both moved.
#
# 2026-12-16.1: `terminal_redirect_reason` gains `empty_authority`, a 3xx
# whose Location has an empty authority followed by a path
# (`https:///host/x`, `///host/x`), which the fetch no longer follows; its
# `evidence_status` is `http_protocol_error`. The
# policy table gains a `redirect_empty_authority` row per ruleset, which
# resolve_policy_v1() selects by that terminal reason: google `allow_all`
# with provenance `observed` (Googlebot did not follow such a redirect and
# crawled the host, 2026-12-11), every other ruleset `documentation_gap`
# (ROBO-mqsxyqkl, design/sitemap-url-crawler-readings.md). The readings of
# existing evidence are unchanged, so no policy revision moved. Both facades
# share the evidence schema, so both moved.
#
# 2026-12-07.1: the bing and yandex adapters bind the cores' generic token
# mode (`Policy::EvaluateToken`, robotstxtbing 0.2.0 and robotstxtyandex
# 0.3.0; ROBO-bqfdoimn, design/reader-token-model.md section 8, U4). A token
# in RFC 9309's identifier grammar that neither core records (RandomBot,
# msnbot, YandexImages, Googlebot) is `evaluated` with `exact_else_wildcard`
# / `project_behavior`, where it was the core's refusal
# (`unsupported_profile`, or yandex `not_evaluated` /
# `unsupported_product_token`); note N6, which said so, is dropped, and its
# rows carry N3 or N4 alone. `group_token` is filled on every evaluated bing
# and yandex row: the caller's token where groups naming it decided, `*`
# where the `*` groups did, NA where none applied. The bing and yandex
# `matcher_capability` entries and the resolver's `token_policy` read
# `recorded_profiles` in place of `bounded_profiles`, and the resolver
# returns a row for every in-grammar token on those backends, with two new
# columns, `group_selection_provenance` and `note`. No policy or matcher
# revision moved, and no recorded token's decision. Both facades share the
# results schema, so both moved.
#
# The same unreleased revision also narrows `inferred` on the `claude`
# reader (ROBO-gcurzngy, the 2026-12-07 probes AGEN-olwbyctv and
# AGEN-hpjulvuu): a Claude-User row its own group decided is `observed`
# beside a `*` group too, and so is a row `*` decided in a file with no `*`
# group whose other groups name only Claude-SearchBot, ClaudeBot,
# anthropic-ai, claude-web, Claude, Anthropic, Claude- or OAI-SearchBot.
# N7 is reworded to match. On the `chatgpt` reader (ROBO-ljqhrlgx,
# AGEN-ypakknxh and AGEN-hpjulvuu, 2026-12-07) a ChatGPT-User row an
# OAI-SearchBot group decided is `observed` beside a separate group naming
# ChatGPT-User too, and so is a row with no group in a file whose other
# groups name only ChatGPT-User, GPTBot, ChatGPT, OpenAI or OAI; N8 is
# reworded to match. No decision moved, and no new revision id.
#
# The same unreleased revision also adds the `gemini` reader (ROBO-vawdllds;
# agent-view AGEN-hbazqviz and AGEN-aukjnski, 2026-12-08 and 2026-12-09,
# and news-ai-access's own-site test of 2026-11-20): Gemini's user fetcher,
# GoogleAgent-URLContext, on the google ruleset and backend, with no URL
# steps and Google's 512,000-byte window. Its recorded token selects with
# the `Google-Extended` group, else `*` (`exact_else_wildcard`, `observed`,
# source S14); a row its deciding case no probe covered is `inferred`, with
# the new note N9, and N5 is not raised under it. `engine_readers_ids_v1()`,
# `readers$readers`, `readers$group_selection` (a recorded and an
# unrecorded row) and `readers$behaviors` gain it. No decision of another
# reader moved, no policy or matcher revision moved, and no new revision id.
#
# The same unreleased revision also gives the `claude` reader replacement
# decoding (ROBO-gjhhpmaf, AGEN-jigjrqep, 2026-12-07 and 2026-12-08): each
# invalid UTF-8 sequence in the body reads as U+FFFD before parsing and
# matching (reader_body_v1()), and `readers$behaviors` gains
# `replacement_decoding`. Decisions, `matched_rule_value` and
# `matcher_input_bytes` move on a `claude` row whose body is not valid
# UTF-8, and only there; the size refusal still counts the served bytes.
# No policy or matcher revision moved, and no new revision id.
#
# 2026-12-06.1: the bounded backends' `group_selection` set gains
# `exact_or_suffix_else_wildcard` (bingbot: Bing's B2 boundary,
# robotstxtbing 0.2.0, ROBO-mtjcdmjm) and `prefix_else_wildcard`
# (YandexBot: the longest prefix of `YandexBot/3.0`, robotstxtyandex 0.3.0,
# ROBO-hegmdbon). The yandex `supported_profiles` gain `YandexBot`, the
# canonical name, with `Yandex` its alias on the same profile;
# `YandexAdditionalBot` stays `exact_only`. The yandex and bing matcher
# revisions moved with the re-vendor (ROBO-jtsmzesl); no policy revision
# moved. Both facades share the results schema, so both moved.
#
# 2026-12-04.1: the `rfc9309` backend has a matcher (ROBO-tcgppljp,
# design/rfc9309-matcher.md): every row on it that reaches matching is
# `evaluated`, `allow` or `disallow`, where it was
# `capability_unavailable`. `results` gains `rfc9309_basis` (`required`,
# `recommended` or `choice`: how firmly RFC 9309 settles the answer) and
# `rfc9309_basis_points` (the variant points that moved it), after
# `group_note`, NA on every row the rfc9309 matcher did not decide. A new
# reason, `robots_txt_implicit_allow`, marks the target `/robots.txt`. The
# rfc9309-backend rows select `exact_else_wildcard` /
# `application_choice` / `design/rfc9309-matcher.md#group-selection`; the
# rfc9309 reader's size cell and `policy_body_limit_bytes` are 512,000; a
# cut of at least 512,000 bytes under the rfc9309 ruleset and backend is
# read, with basis `choice`. `matcher_capability$rfc9309` publishes the
# register (`variant_points`). The matcher revision moved; no policy
# revision moved. Both facades share the results schema, so both moved.
#
# 2026-12-03.1: both facades take `url_steps`, experimental (NULL, the
# default, changes nothing): a list of names from one step catalog, run in
# the catalog's order, that replaces the reader's URL steps, and is refused
# beside `url_normalization` (`robotstxtr_reader_conflict`). The catalog
# adds `escape_high_bytes`, the opt-in Google target escape. The contract
# publishes the catalog (`url_steps`), and `disagreement_clients` gains the
# custom-recipe text (ADR 0003 section 5, ROBO-kcyfplaz). No policy or
# matcher revision moved, and no decision without `url_steps`. Both facades
# share the results schema, so both moved.
#
# 2026-11-29.1: `group_selection_provenance` gains `inferred`, appended to
# the published set. Under `chatgpt` and `claude` a measured token's row
# the matcher decided carries the tier of the case that decided it: a
# Claude-User row whose own group allows beside a `*` group, or whose `*`
# decides beside a group naming another token, a ChatGPT-User row with no
# OAI-SearchBot group beside a group naming a token other than ChatGPT-User
# or GPTBot, and a ChatGPT-User row an OAI-SearchBot group decides beside a
# group naming ChatGPT-User and no OAI-SearchBot (ROBO-aqtwemee), are
# `inferred`, Google's rule, with the new notes N7 and N8; such rows were
# `observed` before. Every other row keeps its pair's tier, and
# `readers$group_selection` is unchanged
# (ROBO-wnctbqcu, design/reader-token-model.md section 4.1). No policy or
# matcher revision moved, and no decision. Both facades share the results
# schema, so both moved.
#
# 2026-11-28.3: both facades take `reader` ("google", "bing", "yandex",
# "rfc9309", "chatgpt" or "claude"; NULL, the default, infers none), which
# replaces the unreleased `preset`: "chatgpt_user" and "claude_user" are now
# "chatgpt" and "claude", and those two readers take any token. `results`
# gains five columns after `group_token`: `reader`, `group_selection`,
# `group_selection_provenance`, `group_selection_source` and `group_note`,
# the mode the (reader or backend, token) pair is assigned, its evidence
# tier and source, and the notes that apply. The contract publishes
# `readers` in place of `agent_presets`. The RFC 9309 identifier screen runs
# on every backend: a bing or yandex token outside it is refused as input
# before any fetch, and every `matcher_capability` entry publishes
# `product_token_grammar` (ROBO-bqfdoimn, design/reader-token-model.md). No
# policy or matcher revision moved. Both facades share the results schema,
# so both moved.
#
# 2026-11-28.2: `policy_action` gains `disallow_all`, and `results` gains
# `policy_note`, after `policy_source`. Under `preset = "claude_user"` a body
# that is supplied, or fetched as a 2xx other than 206, cut or not, and
# stored more than 500,000 bytes (or 500,000 when cut at the ceiling) is
# `disallow_all` with policy reason `claude_file_over_500000_bytes` and row
# reason `policy_disallow_all`: the Claude API refuses the whole host
# (observed for 500,001 to 600,051 bytes, inferred beyond, AGEN-yrhoneml);
# `evidence_status` is unchanged, `incomplete` for a cut. `policy_note`
# says so in plain words, NA on every other row, and the call raises one
# `robotstxtr_claude_host_refused` warning. The claude_user preset row
# publishes `body_limit_bytes` 500000 from "claude", and its rows'
# `policy_body_limit_bytes` is 500000 (ROBO-osdvlmma). No policy revision
# moved: the google ruleset's own cells are unchanged. Both facades share
# the results schema, so both moved.
#
# 2026-11-28.1: both facades take `preset` ("chatgpt_user" or
# "claude_user"; NULL, the default, changes nothing), and the contract
# publishes `agent_presets`: the preset table, each preset behavior with
# its evidence tier and source, and the tier set (ROBO-uyfryhlz). A preset
# row reads its URL through the preset's steps, notes the unmeasured
# inputs in `url_preprocessing_note`, is not compared for disagreement and
# reads only the google 2xx status cells. No policy revision moved: the
# google ruleset's own cells are unchanged. Both facades share the results
# schema, so both moved.
#
# 2026-11-22.1: on the google and rfc9309 backends a `robots_product_token`
# outside the RFC 9309 identifier rule (section 2.2.1: ASCII letters,
# `_` and `-`) is refused as input, `not_evaluated` / `input_invalid` with
# `robots_invalid_product_token`, before any fetch; those two backends'
# `matcher_capability` entries publish `product_token_grammar`
# (ROBO-mtmkpwuf). No policy revision moved. Both facades share the results
# schema, so both moved.
#
# 2026-11-21.2: `url_normalization` gains "whatwg" (the WHATWG URL
# serialization through rurl), the contract publishes the value set
# (`url_normalizations`), and `results` gains `preprocessing_disagreement`,
# whether the rfc3986 and whatwg targets decide differently or whatwg cannot
# parse the URL, and `disagreement_clients`, the client families on each
# side (ADR 0002, ROBO-bnvdmdjr). No policy revision moved. Both facades
# share the results schema, so both moved.
#
# 2026-11-21.1: both facades take `url_normalization` ("rfc3986", the
# default, or "none"), and `results` gains `matcher_url`, the URL the
# matcher read, and `url_preprocessing_note`, the rule that changed it or
# why the input is not a valid RFC 3986 URI (ADR 0002, ROBO-bnvdmdjr). No
# policy revision moved. Both facades share the results schema, so both
# moved.
#
# 2026-11-12.1: `results` gains `group_token`, whose group decided a Google
# row, and the google `matcher_capability` publishes `crawler_tokens`, the
# crawler tokens the google ruleset follows with the google backend (a
# parent token's group before `*`, or `*` ignored; ROBO-fbbmvbob). The
# google policy revision moved with it. Both facades share the results
# schema, so both moved.
#
# 2026-11-11.1: `evidence_status` gains `unreachable_local`, an address-class
# refusal under `safety_level = "crawler"`, and the policy table an
# `unreachable_local` row per ruleset with the transport cells (ADR 0001
# section 3, ROBO-jqwukcog). The readings of existing evidence are unchanged,
# so no policy revision moved. Both facades share the evidence schema, so both
# moved.
#
# 2026-11-08.1: every fetching entry point takes `safety_level`; the contract
# publishes its value set (`safety_levels`) and the evidence gains
# `safety_level` and `fetch_allow_ranges` (ADR 0001 sections 1 and 8,
# ROBO-pezlychx). Both facades share the evidence schema, so both moved.
#
# 2026-11-05.1: the evidence `safety_block_reason` set gains "userinfo",
# "port", "parse", "multicast" and "reserved", the refusals ssrfr adds
# (ROBO-jbralthm; design/engine-profiles.md section 2). Both facades share the
# evidence schema, so both revisions moved.
engine_schema_revision_v1 <- function() {
  "2027-01-01.3"
}

# The engine-aware/v2 facade identity (BI-V2-SCHEMA, spec SS15). Introduced by
# the atomic Bing activation, it supersedes the v1 facade for Bing while leaving
# the v1 accessor's contract_id and schema_revision byte-unchanged at the time
# (spec SS16.5 preserved the Yandex schema-2026-07-18.2 guarantees across that
# activation; the freeze was scoped to it, not permanent). The v2 surface is
# published through robots_engine_contract_v2(); the shared registry and status
# vocabulary are the same objects both accessors read.
engine_contract_id_v2 <- function() {
  "robotstxtr.engine-aware/v2"
}

engine_schema_revision_v2 <- function() {
  "2027-01-01.3"
}

engine_rulesets_v1 <- function() {
  c("google", "yandex", "rfc9309", "bing", "assumed_rfc9309")
}

engine_matchers_v1 <- function() {
  c("google", "yandex", "rfc9309", "bing")
}

# The `safety_level` value set (ADR 0001 section 1). It decides what the fetch
# may do, never what an outcome means, and is independent of the ruleset.
# "strict", the default, is today's acquisition. "crawler" follows an https to
# http redirect as an ordinary hop (ROBO-lwdxzdhw); acquire_policy() turns it
# into ssrfr's `allow_downgrade`.
engine_safety_levels_v1 <- function() {
  c("strict", "crawler")
}

# Authoritative enumeration of the robotstxtr.engine-aware/v2 matcher-status set
# (spec design/robotstxtbing-integration-v2-spec.md decision BI-V2-SCHEMA, SS10,
# SS15). The v2 schema extends v1's four-value vocabulary with the four Bing
# outcomes v1 cannot losslessly carry: `invalid_request_target`,
# `unsupported_profile`, `matcher_input_limit_exceeded` (the four parse limits
# plus request-target-limit fold in here, distinguished by `reason`), and
# `matcher_work_limit_exceeded`. Ordering is fixed and MUST NOT change: the four
# v1 statuses first, then the four v2 additions. This is the single source of
# truth for the status vocabulary; the live guard below enforces it, and the
# atomic v2 activation (slice BI5) publishes it. No non-evaluated status may
# ever be represented as an allow/disallow decision.
engine_matcher_status_set_v2 <- function() {
  c(
    "evaluated", "not_needed", "not_evaluated", "capability_unavailable",
    "invalid_request_target", "unsupported_profile",
    "matcher_input_limit_exceeded", "matcher_work_limit_exceeded"
  )
}

# Fail-closed guard: every emitted matcher_status MUST be a v2-set member.
# evaluate_rows_v1() runs this over the fully assembled status vector before it
# reaches any result row, so no backend can surface a status outside the
# published vocabulary. Returns the input unchanged on success.
validate_matcher_status_v2 <- function(matcher_status) {
  allowed <- engine_matcher_status_set_v2()
  invalid <- is.na(matcher_status) | !matcher_status %in% allowed
  if (any(invalid)) {
    robots_abort(
      sprintf(
        "Matcher status outside the engine-aware/v2 set: %s.",
        toString(unique(matcher_status[invalid]))
      ),
      "robotstxtr_matcher_status_invariant"
    )
  }
  matcher_status
}

engine_policy_revisions_v1 <- function() {
  c(
    google = "google-robots-policy-2026-12-26",
    yandex = "yandex-robots-policy-2026-11-28",
    rfc9309 = "rfc9309-policy-2022",
    bing = "bing-robots-policy-2026-12-31",
    assumed_rfc9309 = "assumed-rfc9309-policy-2026-07-17"
  )
}

# The recorded matcher-profile selectors for one `recorded_profiles` backend.
#
# A `recorded_profiles` backend publishes a closed, tiny set of recorded
# tokens, whose group selection the vendor was observed to use; every other
# in-grammar token gets the core's generic mode, `exact_else_wildcard`, as
# project behavior (ROBO-bqfdoimn). Publishing only the membership of that
# set would be misleading, because the recorded tokens within one backend do
# NOT behave alike: each row's `group_selection` says whether the profile
# falls back to a wildcard group when no group names it.
#
#   exact_else_wildcard  Merge every group naming this token exactly; only if
#                        no such group exists, merge the `User-agent: *`
#                        groups. (No bounded profile since robotstxtbing 0.2.0
#                        and robotstxtyandex 0.3.0; kept for every other row.)
#   exact_only           Merge every group naming this token exactly, and never
#                        fall back to a wildcard group. A robots.txt with only
#                        `User-agent: *` therefore constrains this profile not
#                        at all. (No bounded profile since robotstxtbing 0.5.0
#                        and robotstxtyandex 0.5.0; kept for the readers.)
#   ranked_names_only    Merge the groups whose value, whole and in any ASCII
#                        case, is one of a closed list of names, at the highest
#                        rank present: `YandexAdditionalBot/1.0` first, then
#                        `YandexAdditional`, `YandexAdditionalBot` and five
#                        more spellings alike. Never a wildcard group.
#                        (robotstxtyandex 0.5.0, SPEC.md section 8.)
#                        (`YandexAdditionalBot`)
#   exact_or_suffix_else_wildcard
#                        As `exact_else_wildcard`, but a group also names the
#                        profile when its value is the token followed by `/`,
#                        a space or `*` (Bing's B2 boundary, robotstxtbing
#                        0.2.0), or by a dot or a digit (0.5.0), and anything
#                        after it: `bingbot/2.0`, `bingbot 2.0`, `bingbot*`,
#                        `bingbot2`. (`bingbot`)
#   exact_or_suffix_only As `exact_only`, but a group also names the profile
#                        when its value is the token followed by a dot or a
#                        digit and anything after it (`adidxbot2`,
#                        `adidxbot.x`; robotstxtbing 0.5.0), not by `/`, a
#                        space or `*`. (`adidxbot`)
#   prefix_else_wildcard Merge the groups whose value is the longest ASCII
#                        case-insensitive prefix of the robot's identity
#                        (`YandexBot/3.0`), at least `Yandex` long; only if
#                        none exists, merge the `User-agent: *` groups
#                        (robotstxtyandex 0.3.0, YDX-uawkbqtk). (`YandexBot`
#                        and its alias `Yandex`)
#
# Ignoring `*` is vendor-neutral rather than a Yandex quirk: the Yandex
# "Additional" family and Bing's AdIdxBot both do, in the vendored cores
# (robotstxtyandex crawler_selector.cc, robotstxtbing selection.h) as in
# vendor documentation. The `YandexBot` prefix rule does not select
# `YandexAdditionalBot`'s groups, nor its names `YandexBot`'s.
#
# `accepted_token` is a spelling the backend accepts. The caller's token is
# compared with it ASCII case-insensitively and whole -- no trimming, prefix
# or suffix matching -- as published by `product_token_comparison`; the
# prefix and suffix rules above apply to the robots.txt `User-agent` values,
# not to the caller's token. `profile_id` names the profile a token selects,
# so an alias (`Yandex`) shares its canonical token's (`YandexBot`).
supported_profiles_row_v1 <- function(profile_id, accepted_token,
                                      group_selection, profile_revision) {
  data.frame(
    profile_id = profile_id,
    accepted_token = accepted_token,
    group_label = accepted_token,
    group_selection = group_selection,
    profile_revision = profile_revision,
    stringsAsFactors = FALSE
  )
}

# The published selection modes. Any row outside this set is a build error.
supported_profile_selection_modes_v1 <- function() {
  c(
    "exact_else_wildcard", "exact_only", "exact_or_suffix_else_wildcard",
    "exact_or_suffix_only", "prefix_else_wildcard", "ranked_names_only"
  )
}

# The modes, of any backend, that never fall back to the `*` groups.
star_ignoring_selection_modes_v1 <- function() {
  c("exact_only", "exact_or_suffix_only", "ranked_names_only")
}

# Yandex accepts its main indexing robot, `YandexBot` (the canonical name and
# the first row, the default a consumer should pass), with the
# group label `Yandex` as its alias, and the Additional crawler (robotstxtyandex
# 0.3.0 crawler_selector.cc ParseCrawlerProfile; ROBO-hegmdbon). All rows come
# from the single vendored profile library, so they carry that library's
# profile id as their revision -- read from the frozen identity, never restated
# as a literal here.
yandex_supported_profiles_v1 <- function() {
  revision <- yandex_matcher_identity_v1()$profile_id
  supported_profiles_row_v1(
    profile_id = c("yandex", "yandex", "yandex_additional_bot"),
    accepted_token = c("YandexBot", "Yandex", "YandexAdditionalBot"),
    group_selection = c(
      "prefix_else_wildcard", "prefix_else_wildcard", "ranked_names_only"
    ),
    profile_revision = c(revision, revision, revision)
  )
}

# Bing accepts exactly `bingbot` and `adidxbot` (robotstxtbing policy.cpp
# is_supported_profile_token). Each has its own frozen profile revision.
bing_supported_profiles_v1 <- function() {
  id <- bing_matcher_identity_v1()
  supported_profiles_row_v1(
    profile_id = c("bingbot", "adidxbot"),
    accepted_token = c("bingbot", "adidxbot"),
    group_selection = c("exact_or_suffix_else_wildcard",
                        "exact_or_suffix_only"),
    profile_revision = c(
      id$bingbot_profile_revision, id$adidxbot_profile_revision
    )
  )
}

# The group-selection modes of Google's crawler tokens (ROBO-fbbmvbob). Kept
# apart from supported_profile_selection_modes_v1(), so a bounded backend can
# never publish the parent mode.
#
#   exact_else_parent_else_wildcard  The groups naming this token. Only if no
#                                    group names it, the groups naming
#                                    `parent_token`. Only if none names that
#                                    either, the `User-agent: *` groups. The
#                                    groups of the two tokens are never
#                                    merged.
#   exact_only                       The groups naming this token, never the
#                                    `User-agent: *` groups: Google says
#                                    these crawlers ignore `*`.
google_crawler_selection_modes_v1 <- function() {
  c("exact_else_parent_else_wildcard", "exact_only")
}

# Google's crawler tokens whose group selection differs from the plain
# matcher's (own group, else `*`), as data (ROBO-fbbmvbob). The rows are the
# "User-agent token in robots.txt" cells of Google's common-crawlers page (a
# crawler listing two tokens "need[s] to match only one") and the
# special-case crawlers that ignore `*`, both under
# https://developers.google.com/crawling/docs/crawlers-fetchers/ and read
# 2026-11-09 (design/engine-profiles.md sections 5a and 10); `source` names
# each page. The retired Google Favicon and AdsBot-Google-Mobile-Apps rows
# are left out, and so is APIs-Google, which ignores robots.txt altogether
# (crawler_token_statements(), #144).
# `token_comparison`: the caller's token is compared with `crawler_token`
# whole and ASCII case-insensitively, with no trimming, prefix or suffix
# matching (`Googlebot-Image/1.0` is not `Googlebot-Image`). A token not
# listed selects as the plain matcher does.
google_crawler_tokens_v1 <- function() {
  parent <- c(
    `Googlebot-Image` = "Googlebot",
    `Googlebot-Video` = "Googlebot",
    `Googlebot-News` = "Googlebot",
    `Google-InspectionTool` = "Googlebot",
    `Google-CloudVertexBot` = "Googlebot",
    `GoogleOther-Image` = "GoogleOther",
    `GoogleOther-Video` = "GoogleOther"
  )
  ignore_star <- c(
    "AdsBot-Google", "AdsBot-Google-Mobile", "Mediapartners-Google"
  )
  page <- "https://developers.google.com/crawling/docs/crawlers-fetchers/"
  data.frame(
    crawler_token = c(names(parent), ignore_star),
    parent_token = c(unname(parent), rep(NA_character_, length(ignore_star))),
    group_selection = c(
      rep("exact_else_parent_else_wildcard", length(parent)),
      rep("exact_only", length(ignore_star))
    ),
    token_comparison = "ascii_case_insensitive_exact",
    source = c(
      rep(paste0(page, "google-common-crawlers"), length(parent)),
      rep(paste0(page, "google-special-case-crawlers"), length(ignore_star))
    ),
    stringsAsFactors = FALSE
  )
}

# The rows the crawler-token layer applies to (ROBO-fbbmvbob): the google
# ruleset with the google backend, as for ceiling_cut_readable_v1(). Other
# rulesets read a Google match as the plain matcher's, and the legacy
# functions never reach here.
google_crawler_layered_v1 <- function(ruleset, matcher_backend) {
  ruleset == "google" & matcher_backend == "google"
}

# The per-row crawler profile the Google adapter applies (ROBO-fbbmvbob):
# `parent_token` (NA for none) and `ignore_global`, from
# google_crawler_tokens_v1() for the rows where `layered` is TRUE (the v1
# google ruleset with the google backend) and none elsewhere. A token with a
# byte outside ASCII matches no row, so it is never lowered.
google_crawler_profiles_v1 <- function(product_tokens, layered) {
  n <- length(product_tokens)
  out <- data.frame(
    parent_token = rep(NA_character_, n),
    ignore_global = rep(FALSE, n),
    stringsAsFactors = FALSE
  )
  candidate <- layered & !is.na(product_tokens) &
    !grepl("[^\\x01-\\x7F]", product_tokens, perl = TRUE, useBytes = TRUE)
  if (!any(candidate)) {
    return(out)
  }
  table <- google_crawler_tokens_v1()
  hit <- rep(NA_integer_, n)
  hit[candidate] <- match(
    ascii_lower(product_tokens[candidate]), ascii_lower(table$crawler_token)
  )
  found <- !is.na(hit)
  out$parent_token[found] <- table$parent_token[hit[found]]
  out$ignore_global[found] <-
    table$group_selection[hit[found]] == "exact_only"
  out
}

# ---- Readers (ROBO-bqfdoimn) and agent presets (ROBO-uyfryhlz) ------------
#
# A reader names a parser together with its policy cells: the status cells,
# the size cell and the URL steps (design/reader-token-model.md section 1).
# Four are the engines, each its own ruleset and backend, reading
# `url_normalization` as given. Two are today's agent presets renamed
# (ROBO-uyfryhlz): `chatgpt` and `claude` each name one measured AI user
# agent on one measured surface and fix the google ruleset and backend, the
# URL steps and the status and size cells. Their evidence is agent-view's
# live probes, recorded in agent-view-research (converters/openai.md,
# access-and-blocklists/claude-blocklist.md and
# access-and-blocklists/robots-parser-ports.md); every count there is for
# the API surfaces named in `surface`, and for the measured token only, not
# ChatGPT Chat or claude.ai. The third, `gemini` (ROBO-vawdllds), is
# Gemini's user fetcher, GoogleAgent-URLContext, whose group binding was
# measured (rendering/google.md), and its reading of a URL's escapes (#273);
# it reads Google's window, its own being unmeasured. Any token passing the
# RFC 9309 identifier screen may be read under any reader;
# reader_group_selection_v1() gives the group each (reader, token) pair
# selects, with its tier and source. The agents are not added to
# google_crawler_tokens_v1(): that table is read from Google's documentation,
# and ChatGPT-User's own group never binds it, which no parent fallback
# expresses. Claude-User is the Claude API's user-initiated fetcher, not the
# ClaudeBot crawler.

# The readers, in the order of design/reader-token-model.md section 1.
engine_readers_ids_v1 <- function() {
  c("google", "bing", "yandex", "rfc9309", "chatgpt", "claude", "gemini")
}

# The agent readers, which fix the URL steps and the status cells.
agent_preset_ids_v1 <- function() {
  c("chatgpt", "claude", "gemini")
}

# The token each agent reader was measured on, and its default token.
agent_preset_measured_token_v1 <- function(reader) {
  c(
    chatgpt = "ChatGPT-User", claude = "Claude-User",
    gemini = "GoogleAgent-URLContext"
  )[[reader]]
}

# One row per reader, as the contract publishes it (`readers$readers`).
# `url_steps` lists agent_preset_url_steps_v1() in the order they run, NA
# where `url_normalization` applies. `body_limit_bytes` is the size cell:
# Google's and Yandex's 512,000 bytes; Bing's, observed and not documented
# (bing_body_limit_v1()); ChatGPT's and Gemini's own caps are
# unmeasured, so they read Google's window, labeled as Google's; Claude's is
# a refusal
# limit, not a window: over it the whole host is refused
# (claude_size_refused_v1()). `surface` is the API surface the complete
# probe matrix ran on; each behavior's own dates are in
# agent_preset_behaviors_v1()'s `measured`.
engine_reader_table_v1 <- function() {
  constant_once("engine_reader_table_v1", engine_reader_table_build_v1)
}

engine_reader_table_build_v1 <- function() {
  ids <- engine_readers_ids_v1()
  agent <- ids %in% agent_preset_ids_v1()
  steps <- rep(NA_character_, length(ids))
  steps[agent] <- vapply(
    ids[agent], function(id) toString(agent_preset_url_steps_v1(id)),
    character(1L), USE.NAMES = FALSE
  )
  measured <- rep(NA_character_, length(ids))
  measured[agent] <- vapply(
    ids[agent], agent_preset_measured_token_v1, character(1L),
    USE.NAMES = FALSE
  )
  data.frame(
    reader = ids,
    robots_policy_ruleset = c(
      "google", "bing", "yandex", "rfc9309", "google", "google", "google"
    ),
    matcher_backend = c(
      "google", "bing", "yandex", "rfc9309", "google", "google", "google"
    ),
    default_product_token = measured,
    measured_token = measured,
    url_steps = steps,
    body_limit_bytes = c(
      512000L, bing_body_limit_v1(), 512000L, rfc9309_parse_limit_v1(), 512000L,
      claude_refusal_limit_v1(), 512000L
    ),
    body_limit_source = c(
      "google", "bing", "yandex", "rfc9309", "google", "claude",
      "google"
    ),
    surface = c(
      rep(NA_character_, 4L),
      "OpenAI Responses API web_search tool",
      "Claude API web_fetch tool (web_fetch_20260309)",
      "Gemini API url_context tool"
    ),
    catch_all = reader_has_catch_all_v1(ids),
    stringsAsFactors = FALSE
  )
}

# The URL steps each agent reader applies, in the order
# agent_matcher_url_v1() runs them (R/url-preprocessing-v1.R).
agent_preset_url_steps_v1 <- function(preset) {
  switch(
    preset,
    chatgpt = c(
      "uppercase_escapes",
      "decode_path_escapes",
      "decode_path_semicolon",
      "decode_path_unreserved",
      "encode_path_plus",
      "rebuild_query_chatgpt"
    ),
    claude = c(
      "uppercase_escapes",
      "decode_path_escapes",
      "decode_path_unreserved",
      "strip_trailing_slash",
      "encode_query_slash",
      "rebuild_query_claude"
    ),
    gemini = c(
      "uppercase_escapes",
      "decode_path_dot",
      "decode_path_unreserved",
      "decode_query_unreserved"
    )
  )
}

# The published value set of `group_selection_provenance`, separate from
# the behaviors' evidence tiers (which cannot express `assumed`) and from
# `policy_provenance` (design/reader-token-model.md section 6).
#
#   documented          a vendor's documentation says so (Google's
#                       crawler pages and robots.txt spec).
#   tester_observed     a vendor's own tester showed it (Bing, Yandex).
#   observed            agent-view's live probes saw it.
#   assumed             carried over from a measured token to one that was
#                       not measured (ClaudeBot under `claude`).
#   application_choice  robotstxtr's reading where no record binds the
#                       token on that surface.
#   project_behavior    a sibling core's generic mode, owned and tested by
#                       the sibling as project behavior, not vendor
#                       behavior.
#   inferred            a measured token's row whose deciding case no probe
#                       covered, read by Google's rule (ROBO-wnctbqcu,
#                       reader_deciding_case_v1()). Appended last, so the
#                       published order of the others does not move. It
#                       shares its word, not its meaning, with the
#                       behaviors' `inferred` evidence tier: there a
#                       behavior deduced from verdicts, here one results
#                       row whose deciding case no probe covered.
engine_group_selection_provenances_v1 <- function() {
  c(
    "documented", "tester_observed", "observed", "assumed",
    "application_choice", "project_behavior", "inferred"
  )
}

# Fail-closed guard, as validate_matcher_status_v2(): every non-NA
# `group_selection_provenance` MUST be a member of the published set.
# evaluate_rows_v1() runs it over the assembled vector on every call.
validate_group_selection_provenance_v1 <- function(provenance) {
  invalid <- !is.na(provenance) &
    !provenance %in% engine_group_selection_provenances_v1()
  if (any(invalid)) {
    robots_abort(
      sprintf(
        "Group selection provenance outside the published set: %s.",
        toString(unique(provenance[invalid]))
      ),
      "robotstxtr_group_selection_provenance_invariant"
    )
  }
  provenance
}

# The `group_selection_source` strings (design/reader-token-model.md
# section 4.2) other than the google crawler table's own `source` URLs (S1,
# S2), which the rows carry from google_crawler_tokens_v1().
reader_selection_sources_v1 <- function() {
  c(
    S3 = "design/engine-profiles.md#group-selection",
    S4 = "design/engine-profiles.md#group-selection-bing",
    S5 = "design/engine-profiles.md#group-selection-yandex",
    S7 = "agent-view-research:converters/openai.md",
    S8 = "agent-view-research:access-and-blocklists/claude-blocklist.md",
    S9 = "agent-view-research:access-and-blocklists/claude-blocklist.md",
    S10 = agent_preset_policy_source_v1(),
    S11 = "design/engine-profiles.md#group-selection-bing",
    S12 = "design/engine-profiles.md#group-selection-yandex",
    S13 = "design/rfc9309-matcher.md#group-selection",
    S14 = "agent-view-research:rendering/google.md"
  )
}

# The group notes (design/reader-token-model.md section 4.3), each a fixed
# string with no final period and no `;`, joined by "; " in the order of
# their ids. Only N5 and N10 to N12 take a value. N7, N8 and N9 are set after
# the match, on the measured token's `inferred` rows
# (reader_deciding_case_v1()). N10 to N12
# are for a crawler whose operator says it does not follow robots.txt as its
# row reads (crawler_token_statements(), #144), and take that statement: N10
# where it ignores robots.txt, always or generally, N11 where it may, N12
# where it follows another crawler's group. N3 or N13 is for a Yandex robot
# without a profile (yandex_starless_tokens_v1()). N6, the
# refusal note for an unrecorded bing or yandex token, was retired when the
# adapters bound the cores' generic token mode (ROBO-bqfdoimn, U4); its id
# is not reused.
reader_group_note_v1 <- function(id, value = NULL) {
  switch(
    id,
    N1 = paste(
      "ChatGPT-User obeys the OAI-SearchBot group, never its own or `*`",
      "(observed,",
      "2026-11-13 to 16 and 2026-12-02)"
    ),
    N2 = paste(
      "ClaudeBot's own crawl left Google's parser on three recorded classes:",
      "a `Crawl-delay` line ending stacked `User-agent` lines, a group",
      "named `ClaudeBot/1.0` and `DisallowAITraining` not read as",
      "`Disallow` (observed 2026-11-22), and this",
      "reader applies Claude-User's parser to it (assumed)"
    ),
    N3 = paste(
      "Yandex documents a `Yandex` group between a Yandex robot's own group",
      "and `*`, which this mode does not model"
    ),
    N4 = paste(
      "msnbot is not a recorded Bing token: the 2012 tier in which bingbot",
      "falls back to a `msnbot` group is contradicted, so this row reads",
      "msnbot as any other token"
    ),
    N5 = sprintf(
      paste(
        "The %s reader's URL steps and status and size cells were measured",
        "on %s and are assumed for this token"
      ),
      value, agent_preset_measured_token_v1(value)
    ),
    N7 = paste(
      "Claude-User was observed obeying its own group, also over a `*`",
      "group (2026-10-31, 2026-11-08, 2026-12-02 and 2026-12-07), and `*`",
      "in a file naming no other crawler (2026-11-16), and not obeying a",
      "group naming only Claude-SearchBot, ClaudeBot, anthropic-ai,",
      "claude-web, Claude, Anthropic, Claude- or OAI-SearchBot in a file with",
      "no `*` group (2026-12-02 and 2026-12-07), and was not observed with a",
      "group naming another crawler, nor with one of those beside a `*`",
      "group: that such a group does not bind it is Google's rule, inferred"
    ),
    N8 = paste(
      "ChatGPT-User was observed with groups naming OAI-SearchBot,",
      "ChatGPT-User, GPTBot and `*` (2026-11-13 to 16, and",
      "2026-12-07) and ChatGPT, OpenAI and OAI",
      "(2026-12-07, counting API refusals of unconfirmed wording, without",
      "which one chat ask about 80 min after the read supports it), not with",
      "a group naming another crawler: that such a group does not bind it is",
      "inferred"
    ),
    N9 = paste(
      "GoogleAgent-URLContext was observed obeying a `Google-Extended` group",
      "(in any case, and beside a group naming itself) and `*` in a file",
      "naming no other crawler, and not obeying a group naming only",
      "OAI-SearchBot and Claude-User, or a lone GoogleAgent-URLContext,",
      "Google-Agent or Google group (the Gemini API only), in a file with no",
      "`*` group (2026-11-20 and 2026-12-08 to 2026-12-10), and was not",
      "observed with a group naming another crawler, nor with one of those or",
      "a `Google-Extended` group beside a `*` group: that such a group does",
      "not bind it, and that a `Google-Extended` group binds it over a `*`",
      "group, are inferred"
    ),
    N10 = paste0(
      value, ": this row is how Google's matcher reads the file for the ",
      "token, not what the crawler does"
    ),
    N11 = value,
    N12 = value,
    N13 = paste(
      "Yandex lists this robot as one that does not take the `User-agent: *`",
      "rules into account, which this mode does not model"
    )
  )
}

# Yandex's robots, in lower case, that its list says "No" to under "Takes into
# account the General rules specified in robots.txt": "they may ignore the
# file's restrictive directives [...] designed for arbitrary robots
# (User-agent: *)". Read 2026-12-26 at
# yandex.com/support/webmaster/en/robot-workings/check-yandex-robots.html
# Left out: YandexMarket, whose two versions differ, and YandexAdditionalBot,
# which has a profile.
yandex_starless_tokens_v1 <- function() {
  paste0("yandex", c(
    "accessibilitybot", "additional", "calendar", "checkbot", "combot",
    "direct", "directdyn", "favicons", "feed", "metrika", "mobilebot",
    "mobilescreenshotbot", "ontodbapi", "partner", "rca",
    "renderresourcesbot", "screenshotbot", "searchshop", "tracker",
    "userproxy", "videoparser"
  ))
}

# The recorded tokens of each reader and the row for its unrecorded
# tokens, in the order of design/reader-token-model.md section 7 (the
# recorded rows, then one unrecorded row per reader), as the contract
# publishes them (`readers$group_selection`). `matcher_token` is the token
# whose group is used: OAI-SearchBot for ChatGPT-User, Google-Extended for
# GoogleAgent-URLContext, the recorded token itself on every other recorded
# row, and NA on an unrecorded row, where it
# is the caller's token. `measured` is the date of the record behind the
# row, in agent_preset_behaviors_v1()$measured's form.
engine_reader_group_selection_v1 <- function() {
  constant_once("engine_reader_group_selection_v1",
                engine_reader_group_selection_build_v1)
}

engine_reader_group_selection_build_v1 <- function() {
  src <- reader_selection_sources_v1()
  row <- function(reader, token_class, token, matcher, parent, mode, tier,
                  source, measured) {
    data.frame(
      reader = reader, token_class = token_class,
      robots_product_token = token, matcher_token = matcher,
      parent_token = parent, group_selection = mode,
      group_selection_provenance = tier, group_selection_source = source,
      measured = measured, stringsAsFactors = FALSE
    )
  }
  google <- google_crawler_tokens_v1()
  bing <- bing_supported_profiles_v1()
  yandex <- yandex_supported_profiles_v1()
  na <- NA_character_
  out <- rbind(
    row("google", "recorded", google$crawler_token, google$crawler_token,
        google$parent_token, google$group_selection, "documented",
        google$source, "2026-11-09"),
    # The suffix spellings of Bing's two (robotstxtbing 0.2.0 and 0.5.0) and
    # YandexBot's prefix rule (robotstxtyandex 0.3.0) carry their later
    # observations.
    row("bing", "recorded", bing$accepted_token, bing$accepted_token, na,
        bing$group_selection, "tester_observed", src[["S4"]],
        c(paste("2026-07-23, 2026-11-16 to 2026-11-26, 2026-12-12 and",
                "2026-12-16"),
          "2026-07-23, 2026-12-12 and 2026-12-16")),
    row("yandex", "recorded", yandex$accepted_token, yandex$accepted_token,
        na, yandex$group_selection, "tester_observed", src[["S5"]],
        c("2026-11-30 and 2026-12-04", "2026-11-30 and 2026-12-04",
          "2026-12-14 and 2026-12-17")),
    row("chatgpt", "recorded", "ChatGPT-User", "OAI-SearchBot", na,
        "exact_only", "observed", src[["S7"]],
        "2026-11-13 to 2026-11-16, 2026-12-02 and 2026-12-07"),
    row("claude", "recorded", c("Claude-User", "ClaudeBot"),
        c("Claude-User", "ClaudeBot"), na, "exact_else_wildcard",
        c("observed", "assumed"), src[c("S8", "S9")],
        c("2026-11-12 to 2026-11-13, 2026-12-02 and 2026-12-07",
          "2026-11-22")),
    # The tier is the measured cases', as Claude-User's is; the rule itself
    # ("a `Google-Extended` group, else `*`") is inferred, and
    # reader_deciding_case_v1() lowers each row no probe covered.
    row("gemini", "recorded", "GoogleAgent-URLContext", "Google-Extended",
        na, "exact_else_wildcard", "observed", src[["S14"]],
        "2026-11-20 and 2026-12-08 to 2026-12-10"),
    row(c("google", "bing", "yandex", "chatgpt", "claude", "rfc9309",
          "gemini"),
        "unrecorded", na, na, na, rep("exact_else_wildcard", 7L),
        c("documented", "project_behavior", "project_behavior",
          "application_choice", "application_choice", "application_choice",
          "application_choice"),
        unname(src[c("S3", "S11", "S12", "S10", "S10", "S13", "S10")]), na)
  )
  # rbind() keeps the row names of each piece; the published table counts
  # its rows 1 to n.
  rownames(out) <- NULL
  out
}

# The group each row selects (design/reader-token-model.md sections 2.2 to
# 2.4): `group_selection`, `group_selection_provenance`,
# `group_selection_source` and `group_note` per row, and, under `chatgpt`,
# `claude` or `gemini`, the token the matcher selects with and its crawler
# profile
# (`matcher_token`, `profiles`; NULL under any other reader or none, where
# the matcher reads the caller's token and the google crawler layer).
#
# `valid` marks the rows a matcher could read (a valid URL and a token
# passing the screen); every other row has NA selection columns. A valid
# rfc9309-backend row selects as RFC 9309 section 2.2.1 says
# (design/rfc9309-matcher.md section 5), under any ruleset, with or without
# a reader. Without a reader the columns follow the backend's
# matcher mode on the row's (ruleset, backend) pair, so a reader-less row
# on a pair a reader matches equals that reader's. Tokens are compared
# whole and ASCII case-insensitively; a token with a byte outside ASCII
# passes no screen, so it never reaches the comparison.
reader_group_selection_v1 <- function(reader, tokens, ruleset, backend,
                                      valid) {
  n <- length(tokens)
  mode <- rep(NA_character_, n)
  tier <- rep(NA_character_, n)
  source <- rep(NA_character_, n)
  # Which notes apply to each row, one column per id in their join order.
  ids <- sprintf("N%d", c(1:5, 10:13))
  flag <- matrix(FALSE, n, length(ids), dimnames = list(NULL, ids))
  src <- reader_selection_sources_v1()
  lower <- rep(NA_character_, n)
  lower[valid] <- ascii_lower(tokens[valid])
  is_token <- function(x) !is.na(lower) & lower == x
  says <- rep(NA_character_, n)
  matcher_token <- NULL
  profiles <- NULL

  if (isTRUE(reader %in% agent_preset_ids_v1())) {
    table <- engine_reader_group_selection_v1()
    recorded <- table[table$reader == reader &
                        table$token_class == "recorded", , drop = FALSE]
    hit <- match(lower, ascii_lower(recorded$robots_product_token))
    found <- valid & !is.na(hit)
    other <- valid & is.na(hit)
    mode[found] <- recorded$group_selection[hit[found]]
    tier[found] <- recorded$group_selection_provenance[hit[found]]
    source[found] <- recorded$group_selection_source[hit[found]]
    mode[other] <- "exact_else_wildcard"
    tier[other] <- "application_choice"
    source[other] <- src[["S10"]]
    flag[, "N1"] <- identical(reader, "chatgpt") & is_token("chatgpt-user")
    flag[, "N2"] <- identical(reader, "claude") & is_token("claudebot")
    # N5 says the URL steps and status and size cells were measured on the
    # reader's token. Under gemini no status or size cell was, so it would
    # be false there (design/reader-token-model.md section 4.3).
    flag[, "N5"] <- valid & !identical(reader, "gemini") &
      !is_token(ascii_lower(agent_preset_measured_token_v1(reader)))
    # A recorded token matches with the row's `matcher_token`, as the
    # contract spells it (OAI-SearchBot for ChatGPT-User); any other token
    # with its own. Neither reader sets a parent; only `exact_only` ignores
    # `*`.
    matcher_token <- tokens
    matcher_token[found] <- recorded$matcher_token[hit[found]]
    profiles <- data.frame(
      parent_token = rep(NA_character_, n),
      ignore_global = found & recorded$group_selection[hit] == "exact_only",
      stringsAsFactors = FALSE
    )
  } else {
    google <- valid & backend == "google"
    crawler <- google_crawler_tokens_v1()
    hit <- match(lower, ascii_lower(crawler$crawler_token))
    listed <- google & google_crawler_layered_v1(ruleset, backend) &
      !is.na(hit)
    plain <- google & !listed
    mode[plain] <- "exact_else_wildcard"
    tier[plain] <- "documented"
    source[plain] <- src[["S3"]]
    mode[listed] <- crawler$group_selection[hit[listed]]
    tier[listed] <- "documented"
    source[listed] <- crawler$source[hit[listed]]
    # An operator says no group binds the first of these, and another group
    # than this mode's binds the last, so the row's reading is our choice.
    said <- crawler_token_statements()
    hit <- match(lower, ascii_lower(said$token))
    stated <- google & !is.na(hit)
    says[stated] <- said$says[hit[stated]]
    ignores <- said$ignores[hit]
    flag[, "N10"] <- stated & ignores %in% c("always", "generally")
    flag[, "N11"] <- stated & !is.na(ignores) & ignores == "may"
    flag[, "N12"] <- stated & is.na(ignores)
    tier[flag[, "N10"] | flag[, "N12"]] <- "application_choice"
    bounded <- list(
      bing = list(profiles = bing_supported_profiles_v1(), source = "S4",
                  generic = "S11"),
      yandex = list(profiles = yandex_supported_profiles_v1(),
                    source = "S5", generic = "S12")
    )
    for (b in names(bounded)) {
      rows <- valid & backend == b
      entry <- bounded[[b]]
      hit <- match(lower, ascii_lower(entry$profiles$accepted_token))
      recorded <- rows & !is.na(hit)
      generic <- rows & is.na(hit)
      mode[recorded] <- entry$profiles$group_selection[hit[recorded]]
      tier[recorded] <- "tester_observed"
      source[recorded] <- src[[entry$source]]
      mode[generic] <- "exact_else_wildcard"
      tier[generic] <- "project_behavior"
      source[generic] <- src[[entry$generic]]
      family <- generic & !is.na(lower) & startsWith(lower, "yandex")
      if (identical(b, "yandex")) {
        starless <- family & lower %in% yandex_starless_tokens_v1()
        flag[, "N3"] <- family & !starless
        flag[, "N13"] <- starless
      }
      flag[, "N4"] <- flag[, "N4"] |
        (identical(b, "bing") & generic & is_token("msnbot"))
    }
    rfc <- valid & backend == "rfc9309"
    mode[rfc] <- "exact_else_wildcard"
    tier[rfc] <- "application_choice"
    source[rfc] <- src[["S13"]]
  }

  note <- rep(NA_character_, n)
  for (id in ids) {
    rows <- flag[, id]
    if (!any(rows)) next
    text <- if (id == "N5") {
      reader_group_note_v1(id, reader)
    } else {
      reader_group_note_v1(id, says[rows])
    }
    note[rows] <- ifelse(
      is.na(note[rows]), text, paste(note[rows], text, sep = "; ")
    )
  }
  list(
    group_selection = unname(mode), group_selection_provenance = unname(tier),
    group_selection_source = unname(source), group_note = note,
    matcher_token = matcher_token, profiles = profiles
  )
}

# The tokens whose group, alone in a file with no `*` group, was measured
# not to bind Claude-User, as google_body_agents_v1() reads them (the
# leading run, lower-cased): the four Anthropic siblings (AGEN-olwbyctv,
# 2026-12-07), `Claude`, `Anthropic` and `Claude-` (AGEN-hpjulvuu,
# 2026-12-07) and OAI-SearchBot (ROBO-kmhnnvuf K4, 2026-12-02).
claude_unbinding_tokens_v1 <- function() {
  c("claude-searchbot", "claudebot", "anthropic-ai", "claude-web",
    "claude", "anthropic", "claude-", "oai-searchbot")
}

# The tokens whose group was measured not to bind ChatGPT-User, read the
# same way: its own and GPTBot (AGEN-anxylhbt, 2026-11-13 to 16), and
# `ChatGPT`, `OpenAI` and `OAI` (AGEN-hpjulvuu, 2026-12-07, on its counted
# reading: with the API refusals of unconfirmed wording left out, that run
# is inconclusive, and one chat ask about 80 min after the read supports
# it).
chatgpt_unbinding_tokens_v1 <- function() {
  c("chatgpt-user", "gptbot", "chatgpt", "openai", "oai")
}

# The tokens whose group, in a file with no `*` group, was measured not to
# bind GoogleAgent-URLContext, read the same way (agent-view-research
# rendering/google.md and robots-bindings/bindings.tsv): a lone
# `GoogleAgent-URLContext`, `Google-Agent` or `Google` group (rl279 to
# rl281, the Gemini API only, two rounds, 2026-12-09, AGEN-aukjnski; rl279
# and rl281 again on 2026-12-10), and a group naming only OAI-SearchBot and
# Claude-User (rl96, the app, the web and the API, from 2026-12-08, the web
# last on 2026-12-10, AGEN-hbazqviz).
gemini_unbinding_tokens_v1 <- function() {
  c("googleagent-urlcontext", "google-agent", "google", "oai-searchbot",
    "claude-user")
}

# The deciding case's tier on the measured token's rows (ROBO-wnctbqcu,
# design/reader-token-model.md section 4.1): under an agent reader, a
# row of the reader's measured token that the matcher decided is `observed`
# only when a probe covered the case that decided it, and `inferred` (with
# N7, N8 or N9) when Google's rule decided it unmeasured. Every other row keeps
# its pair's tier. `rows` are the matcher rows, `bodies` and `body_ids` the
# body each read and its evidence index, so each body is parsed once.
#
#   claude, Claude-User: its own group, also over a `*` group (not merged
#   with it), and `*` in a file naming no other token are observed
#   (2026-10-31, 2026-11-08, 2026-11-16, ROBO-kmhnnvuf K5 on 2026-12-02,
#   2026-12-07). In a file with no `*` group, no group applying beside
#   groups naming only the tokens of claude_unbinding_tokens_v1() is
#   observed too (AGEN-olwbyctv, AGEN-hpjulvuu, ROBO-kmhnnvuf K4); `group_token`
#   is `*` there. `*` deciding beside a group naming a token outside that
#   set is inferred, as no probe named one, and so is a real `*` group
#   deciding beside a group naming any other token, that set's included,
#   as no file paired a `*` group with one of them.
#
#   chatgpt, ChatGPT-User: an OAI-SearchBot group is observed, also beside
#   a separate group naming ChatGPT-User (AGEN-anxylhbt; AGEN-ypakknxh,
#   2026-12-07, ROBO-ljqhrlgx: only the OAI-SearchBot group's rules apply,
#   whichever shape the separate group's rules take; C4 and C7 were not
#   served, and the tier is the deciding case's, not the file shape's). No
#   such group in a file naming only the tokens of
#   chatgpt_unbinding_tokens_v1() or `*` is observed; beside a group naming
#   any other token it is inferred.
#
#   gemini, GoogleAgent-URLContext: a `Google-Extended` group, in any case,
#   in a file with no `*` group is observed, also beside a group naming
#   GoogleAgent-URLContext (rendering/google.md: rl266 on the app, the web
#   and the API, rl282, and news-ai-access's own-site file of 2026-11-20),
#   and so is `*` in a file naming no other token (rl124). In a file with
#   no `*` group, no group applying beside groups naming only the tokens of
#   gemini_unbinding_tokens_v1() is observed too (rl96, rl279 to rl281);
#   `group_token` is `*` there. A `Google-Extended` group deciding beside a
#   `*` group (no probe paired them), `*` deciding beside a group naming
#   any token, and no group applying beside one naming a token outside that
#   set, are inferred.
reader_deciding_case_v1 <- function(selection, reader, tokens, rows,
                                    url_decision, group_token, bodies,
                                    body_ids) {
  if (!isTRUE(reader %in% agent_preset_ids_v1())) {
    return(selection)
  }
  measured <- ascii_lower(agent_preset_measured_token_v1(reader))
  decided <- ascii_lower(tokens[rows]) %in% measured
  rows <- rows[decided]
  if (length(rows) == 0L) {
    return(selection)
  }
  # The token whose group stacks a `*` line into its own: the measured
  # token, or under gemini the token it selects with.
  own <- if (identical(reader, "gemini")) "google-extended" else measured
  body_ids <- body_ids[decided]
  bodies <- bodies[decided]
  facts <- list()
  for (k in seq_along(rows)) {
    id <- as.character(body_ids[[k]])
    if (is.null(facts[[id]])) {
      facts[[id]] <- google_body_agents_v1(bodies[[k]], own)
    }
  }
  fact <- facts[as.character(body_ids)]
  has_star <- vapply(fact, `[[`, logical(1L), "global")
  others <- lapply(fact, `[[`, "tokens")
  names_other <- function(allowed) {
    vapply(others, function(x) !all(x %in% allowed), logical(1L))
  }
  group <- ascii_lower(group_token[rows])
  inferred <- if (identical(reader, "claude")) {
    # Under a real `*` group only a file naming no other token was measured;
    # with none, groups naming only claude_unbinding_tokens_v1() were.
    star <- !is.na(group) & group == "*"
    star & ifelse(has_star, names_other(measured),
                  names_other(c(measured, claude_unbinding_tokens_v1())))
  } else if (identical(reader, "chatgpt")) {
    # A chatgpt row's group is the OAI-SearchBot group the matcher reports,
    # or NA; only the NA rows can name an unmeasured token.
    is.na(group) & names_other(chatgpt_unbinding_tokens_v1())
  } else {
    # gemini: a Google-Extended group was measured only in files with no
    # `*` group (rl266, rl282). Under a real `*` group only a file naming
    # no token was measured; with none, groups naming only
    # gemini_unbinding_tokens_v1() were.
    star <- !is.na(group) & group == "*"
    extended <- !is.na(group) & group == "google-extended"
    (extended & has_star) |
      (star & ifelse(has_star, names_other(character()),
                     names_other(gemini_unbinding_tokens_v1())))
  }
  rows <- rows[inferred]
  if (length(rows) == 0L) {
    return(selection)
  }
  note <- reader_group_note_v1(
    switch(reader, claude = "N7", chatgpt = "N8", gemini = "N9")
  )
  selection$group_selection_provenance[rows] <- "inferred"
  old <- selection$group_note[rows]
  selection$group_note[rows] <- ifelse(
    is.na(old), note, paste(old, note, sep = "; ")
  )
  selection
}

# The evidence tiers of agent_preset_behaviors_v1() (the owner's rule on
# ROBO-kgqlcpjn: each behavior is labeled with the evidence it rests on).
#
#   observed    measured directly: the request bytes in edge logs, or the
#               agent's own allow or refuse answer across a probe matrix.
#   inferred    deduced from verdicts, not seen directly.
#   unmeasured  no probe has settled it; the preset does not guess it.
agent_preset_evidence_tiers_v1 <- function() {
  c("observed", "inferred", "unmeasured")
}

# One row per preset behavior: whether the preset models it (`modeled`),
# the evidence tier, the record it rests on and when that record was
# measured. `source` is a path in the agent-view-research repository or, for
# escapes in a path, in this one, an agent-view probe id for a behavior a
# planned probe has not settled yet, or "none" where no record measures the
# behavior at all.
# `measured` is the date or date range the cited record gives for live
# observations of the row's own behavior. Every observed or inferred row
# has one, and so does ChatGPT's unmeasured `trailing_slash`, seen only
# against an index.html Allow. It is NA where the record dates none: a
# source of "none", a probe that has not run, Claude's trailing `/` before
# a query or fragment, which the record does not show, and the other access
# paths, whose earlier observations the record does not date. Each byte class
# agent_unmeasured_v1() names in a note has an unmeasured row here.
agent_preset_behaviors_v1 <- function() {
  constant_once("agent_preset_behaviors_v1", agent_preset_behaviors_build_v1)
}

agent_preset_behaviors_build_v1 <- function() {
  openai <- "agent-view-research:converters/openai.md"
  claude <- "agent-view-research:access-and-blocklists/claude-blocklist.md"
  ports <- "agent-view-research:access-and-blocklists/robots-parser-ports.md"
  google <- "agent-view-research:rendering/google.md"
  escapes <- "design/reserved-escapes.md#what-claude-user-and-chatgpt-user-do"
  both_dates <- "2026-12-31 and 2027-01-01"
  gemini_url <- "design/reserved-escapes.md#what-gemini-does"
  gemini_dates <- "2027-01-01 and 2027-01-02"
  encoding <- ports
  dots <- ports
  row <- function(preset, behavior, modeled, tier, source, measured, note) {
    data.frame(
      reader = preset, behavior = behavior, modeled = modeled,
      evidence_tier = tier, source = source, measured = measured,
      note = note, stringsAsFactors = FALSE
    )
  }
  unmeasured <- function(preset, behavior, source, note,
                         measured = NA_character_) {
    row(preset, behavior, FALSE, "unmeasured", source, measured, note)
  }
  as_given <- function(what) paste(what, "is left as given")
  rebuilt <- function(preset) {
    claude <- identical(preset, "claude")
    row(preset, paste0("rebuild_query_", preset), TRUE, "observed", escapes,
        both_dates, paste(
          "the agent writes a query anew from its parameters, and its",
          "robots.txt check compares only that query (two hosts):",
          if (claude) {
            paste(
              "it splits at `&` and `;`, drops a parameter without a value,",
              "keeps the first of a repeated name, sorts by name, and writes",
              "`: , $ * / ! ( )` as an escape and a space as `+`. Of these",
              "the check was asked for `: , $ * ;`, the order and the repeats;",
              "the others are inferred from the request"
            )
          } else {
            paste(
              "it splits at `&`, sorts by name and value, gives a bare name a",
              "`=`, and writes `: , $ *` as the plain character, `;` as `%3B`",
              "and a space as `+`. The check was asked for all of these but",
              "the space, which is inferred from the request. For a `*` it",
              "was seen only that it doesn't compare `%2A`: a `*` in a rule is",
              "a wildcard, so no rule can show more"
            )
          },
          "A `+`, a `%2B` and `%C3%A9` were kept; that the escapes of every",
          "other character outside ASCII are, is inferred.",
          "Seen on 2027-01-01 alone, in the request: a name is written and",
          "sorted as what it stands for (`%62` as `b`; `%78=1` was also",
          "refused by a rule for `x=1`), capitals before small letters and `a`",
          "before `a-b`, `a.b`, `a1` and `a_b`; `. _ -` are plain, a `=` in a",
          "value is `%3D`, a `%` without two hex digits is `%25`, and",
          "`%23 %25 %26 %5C %5E %60 %7B %7C %7D` stay;",
          if (claude) {
            paste(
              "`? @ [ ]` are escaped; and a parameter without a name or a",
              "value goes before the first of a repeated name is picked"
            )
          } else {
            paste(
              "`/ ? @` are plain, also where they came as an escape; and a",
              "parameter without a name stays"
            )
          },
          "That a character fares alike in a name and in a value is inferred",
          "where it was seen in one of them"
        ))
  }
  unreserved <- function(preset) {
    row(preset, "decode_path_unreserved", TRUE, "observed", escapes,
        both_dates, paste(
          "`%7E %41 %7A %31 %2D %5F` in a path were requested as",
          "`~ A z 1 - _`. The robots.txt check reads the plain form: observed",
          "for `%61`, `%6F` and `%2D` (refused by a rule with the plain",
          "character); for a digit, `_` and `~`, and for a rule that holds the",
          "escape, inferred"
        ))
  }
  common <- function(preset) {
    rbind(
      if (identical(preset, "gemini")) {
        unmeasured(preset, "raw_non_ascii", "none",
                   as_given("a raw byte outside ASCII in the URL"))
      } else {
        row(preset, "raw_non_ascii", FALSE, "observed", encoding,
            "2026-11-29", paste(
              "raw \u00e9, NBSP and U+0301 targets meet their escaped rules,",
              "without NFC (API only);",
              "other Unicode characters and URL components unmeasured;",
              "not modeled: the reader leaves raw bytes as given"
            ))
      },
      if (identical(preset, "gemini")) {
        unmeasured(preset, "raw_space", "none",
                   as_given("a raw space in the URL"))
      } else {
        row(preset, "raw_space", FALSE, "observed", encoding,
            "2026-11-29", paste(
              "a raw target space meets a %20 rule, but a raw rule space",
              "does not (2 of 2 each, API",
              "only); not modeled: the reader leaves the space as given"
            ))
      },
      unmeasured(preset, "control_bytes", "none",
                 as_given("a tab or another control byte in the URL")),
      unmeasured(preset, "backslash", "none",
                 as_given("a backslash in the URL")),
      unmeasured(preset, "rfc3986_excluded", "none",
                 as_given("a character RFC 3986 excludes (\"<>^`{|})")),
      unmeasured(preset, "brackets_outside_host", "none",
                 as_given(switch(preset,
                   claude = paste("a `[` or `]` in the path or the fragment,",
                                  "or in a query that is not rebuilt,"),
                   "a `[` or `]` in the path, query or fragment"
                 ))),
      unmeasured(preset, "second_hash", "none",
                 as_given("a second `#` (one inside the fragment)")),
      unmeasured(preset, "stray_percent", "none",
                 as_given(paste0(
                   "a `%` without two hex digits after it",
                   if (!identical(preset, "gemini")) {
                     ", but for one in a query that is rebuilt,"
                   }
                 ))),
      unmeasured(
        preset, "encoded_slash_in_path",
        if (identical(preset, "gemini")) gemini_url else escapes,
        paste(
          "an encoded `/` in the path (`%2f`, also in `%2e%2e%2f` and",
          "`..%2f`) is not decoded; only its hex digits are uppercased. A",
          "`%2F` was requested as written; the robots.txt check and the dot",
          "forms were not asked"
        ),
        if (identical(preset, "gemini")) gemini_dates else "2026-12-31"
      ),
      if (identical(preset, "gemini")) {
        unmeasured(preset, "dot_segments", "none",
                   "`.` and `..` segments are left as given")
      } else {
        row(preset, "dot_segments", FALSE, "inferred", dots,
            "2026-11-29", paste(
              "target .. segments resolve, rule segments do not",
              "(20 of 20 per API);",
              "not modeled: dot segments are left as given"
            ))
      },
      if (identical(preset, "gemini")) {
        unmeasured(preset, "encoded_dot_segments", "none",
                   "percent-encoded dot segments are left as given")
      } else {
        row(preset, "encoded_dot_segments", FALSE, "inferred", dots,
            "2026-11-29", paste(
              "target %2E%2E segments resolve, rule segments do not",
              "(API only); other encoded",
              "dot shapes unmeasured; not modeled: left as given"
            ))
      },
      unmeasured(preset, "empty_path_segments", "none",
                 as_given("a `//` run in the path")),
      if (!identical(preset, "gemini")) {
        rbind(
          rebuilt(preset),
          unmeasured(preset, "query_parts_not_asked", "none", paste(
            "a query is left as given, and the note says so, where it holds",
            if (identical(preset, "claude")) {
              "a `'`, plain or escaped (the log writes both alike);"
            } else {
              paste(
                "`! ' ( ) [ ]`, plain or escaped (no answer came back), or",
                "parameters whose order depends on whether an escape sorts as",
                "written or as what it stands for;"
              )
            },
            "a raw space, a raw byte outside ASCII, an escape that is not",
            "UTF-8, `%22`, `%3C` or `%3E`, or another character that the row",
            "of the step doesn't name; nothing but `&`; or more than 1,024",
            if (identical(preset, "claude")) {
              "bytes with each `/` as `%2F` (the package's own limit)."
            } else {
              "bytes (the package's own limit)."
            },
            "Measured on 2027-01-01 but not modeled:",
            if (identical(preset, "claude")) {
              "`%FF` was requested as it is, and a raw `\u00e9` as `%C3%A9`"
            } else {
              "`%FF` was requested as `%EF%BF%BD`"
            }
          ))
        )
      },
      # Gemini's has `decode_path_dot` instead.
      if (!identical(preset, "gemini")) {
        unmeasured(
          preset, "dot_escapes", "none",
          "a `%2E` that makes no dot segment (`/a%2Ehtml`) is not decoded"
        )
      },
      unmeasured(preset, "userinfo", "none", as_given("userinfo in the URL")),
      if (identical(preset, "gemini")) {
        unmeasured(preset, "status_policy", "none", paste(
          "only a 200 or another 2xx other than 206 is read (use_rules);",
          "every other status, redirect and transport cell is",
          "documentation_gap: no Gemini failure probe"
        ))
      } else {
        row(preset, "status_policy", TRUE, "observed",
            if (identical(preset, "claude")) {
              "agent-view-research:converters/claude-server.md"
            } else openai, "2026-12-07", paste(
              "401, 403, 404, 410 allow all; 429, 500, 503",
              if (identical(preset, "claude")) "refuse all" else "allow all",
              "(new hosts, one day, one host per variant;",
              "ChatGPT chat n=1 per path carries the strict reading,",
              "API control inconclusive; good file later failing untested).",
              "Other 4xx/5xx, 206 and transport stay documentation_gap:",
              "only a 300 s hang and a cut 200 were measured, not DNS,",
              "TLS or refused connections. The cut is transport evidence,",
              "not HTTP 206; a ceiling cut is not that failure and stays",
              "incomplete below the reader window. Five and six redirects",
              "were followed; acquisition has a five-hop budget by default,",
              "over-budget stays a gap because the vendor limit is unknown"
            ))
      }
    )
  }
  rbind(
    row(
      "chatgpt", "group_binding", TRUE, "observed", openai,
      "2026-11-13 to 2026-11-16, 2026-12-02 and 2026-12-07",
      paste(
        "an OAI-SearchBot group binds (43/43), also one naming both; a",
        "ChatGPT-User group (26/26), `*` (49/49) and a GPTBot group (5/5)",
        "never do, nor does a separate",
        "ChatGPT-User group or `*` beside an OAI-SearchBot group",
        "(on the strict reading, which drops the API refusals",
        "of unconfirmed wording, each refused cell rests on one chat ask,",
        "which supports but does not decide it), nor a `ChatGPT`, `OpenAI`",
        "or `OAI` group",
        "(counting API refusals of unconfirmed wording);",
        "asked in Chat mode on chatgpt.com and through the Responses API"
      )
    ),
    row(
      "chatgpt", "matcher", TRUE, "observed", ports, "2026-11-26",
      paste(
        "Google's robots.cc fingerprints and index.htm shortcut match, 68/68",
        "on the normalized URL, 67/68 raw:",
        "Google-compatible lineage, not proof of the",
        "implementation"
      )
    ),
    row(
      "chatgpt", "uppercase_escapes", TRUE, "inferred", openai,
      "2026-11-26 and 2026-12-07",
      paste(
        "uppercase in the request observed 2026-12-07 (one",
        "host); before matching, inferred from one verdict",
        "(the one raw miss of 37/38)"
      )
    ),
    row(
      "chatgpt", "decode_path_escapes", TRUE, "observed", escapes,
      both_dates,
      paste(
        "`%21 %24 %26 %27 %28 %29 %2A %2C %3A %3D %40` in a path were",
        "requested as the plain character (two hosts). The robots.txt check",
        "reads that form alone: observed for `%24`, `%2C` and `%3A` (refused",
        "by a rule with the plain character, fetched past one with the escape)",
        "and `%2A` (fetched past a rule with `%2A`); for the others inferred",
        "from the request"
      )
    ),
    unreserved("chatgpt"),
    row(
      "chatgpt", "decode_path_semicolon", TRUE, "observed", escapes,
      both_dates,
      paste(
        "`%3B` in a path was requested as `;` (two hosts), refused by a rule",
        "with `;` and fetched past one with `%3B`"
      )
    ),
    row(
      "chatgpt", "encode_path_plus", TRUE, "observed", escapes,
      paste0("2026-12-08, ", both_dates),
      paste(
        "a `+` in a path was requested as `%2B` (three hosts), fetched past a",
        "rule with `+` and refused by one with `%2B`, one ask on each of the",
        "last two dates"
      )
    ),
    row(
      "chatgpt", "query_slash", TRUE, "observed", openai, "2026-11-26",
      paste(
        "a `/` in the query is kept: `/c13?q=/` was sent raw on the wire",
        "and allowed under `Allow: /c13?q=/index.html` (one",
        "case)"
      )
    ),
    row(
      "chatgpt", "body_limit", FALSE, "inferred", ports, "2026-11-29",
      paste(
        "rules at bytes 516,000 and 1,040,000 apply, at 1,060,000 do not;",
        "cut after 1,040,013 and at or",
        "before 1,060,000, near 1 MiB. Intentional divergence: Google's",
        "512,000-byte window applies, labeled as Google's. The 2026-12-07",
        "gzip/redirect and 2026-12-08 boundary probes",
        "are inconclusive on the strict reading; no exact",
        "ChatGPT cut or crossing-line policy is claimed by this reader"
      )
    ),
    row(
      "chatgpt", "stored_copy", FALSE, "observed", openai,
      "2026-11-15 to 2026-11-16",
      paste(
        "the verdict follows OAI-SearchBot's stored copy and nothing is",
        "checked before its first read: not modeled, the reader reads the",
        "body it is given"
      )
    ),
    # converters/openai.md, "Index gate" (agent-view-research 61b3d9f).
    row(
      "chatgpt", "html_body", TRUE, "observed", openai, "2026-11-29",
      paste(
        "a robots.txt served as `text/html` (PHP warnings above a block in",
        "`<p>`) whose OAI-SearchBot record starts its own lines binds it:",
        "`/d/` refused 2 of 2, `/ok/` fetched 2 of 2",
        "(one Responses API session, not a probe matrix; not run on",
        "chatgpt.com, where the test host no longer resolved): modeled, its",
        "rule lines are read as Google's parser reads them and the `html`",
        "content flag changes no decision"
      )
    ),
    row(
      "chatgpt", "cross_host_redirect", TRUE, "observed", openai,
      "2026-11-29 and 2026-12-06",
      paste(
        "a same-site cross-host robots.txt 301 is followed and the rules",
        "come from the body it lands on: a 301 to a rule-free homepage left",
        "`/p/` fetched, one to a robots.txt denying OAI-SearchBot `/p/` had",
        "it refused (Responses API, 2 of 2 per cell;",
        "chatgpt.com the same, n=1 per cell); OAI-SearchBot",
        "made the hops and ChatGPT-User requested no robots.txt; a",
        "cross-site redirect is untested: modeled, followed within the",
        "5-hop budget"
      )
    ),
    row(
      "chatgpt", "refusal_onset", FALSE, "observed", openai,
      "2026-12-07 to 2026-12-10",
      paste(
        "after OAI-SearchBot's first read of a new host the refusal starts",
        "some time later, at a delay that differs by host",
        "(six API hosts, still fetched 5 to 240 s after the read, one never",
        "refused; inconclusive on the strict reading, which drops the API",
        "refusals of unconfirmed wording; Chat mode on one host); on a known",
        "host a newly allowed path fetched 15 to 128 s after the next",
        "read, while an old copy still allowed a newly blocked path up to",
        "6 h, gone by 8 h",
        "(API only; copy coexistence inferred): not modeled, the reader",
        "reads the body it is given"
      )
    ),
    unmeasured(
      "chatgpt", "trailing_slash", openai,
      paste(
        "a trailing `/` is kept; measured only against an index.html",
        "Allow, where `/dir/` is allowed"
      ),
      measured = "2026-11-26"
    ),
    # The matrix gap is ports.md's "Surface and acquisition gaps"; the
    # uncovered modes are converters/openai.md's "Not covered" list
    # (origin/main 63ea6b2, lines 1915-1917).
    unmeasured(
      "chatgpt", "other_access_paths", ports,
      paste(
        "ChatGPT Chat has earlier group-binding and nonstandard-field",
        "observations but no complete probe matrix; Work mode, agent mode",
        "and Codex are not covered"
      )
    ),
    common("chatgpt"),
    # The cases measured are converters/claude-server.md's robots.txt
    # sections (2026-10-31, 2026-11-08, 2026-11-16, and AGEN-olwbyctv and
    # AGEN-hpjulvuu on 2026-12-07), the S8 probes (2026-11-12 to 13) and
    # ROBO-kmhnnvuf's K4 and K5 (2026-12-02); the rest is Google's rule
    # (ROBO-wnctbqcu, ROBO-gcurzngy).
    row(
      "claude", "group_selection", TRUE, "observed", claude,
      "2026-11-12 to 2026-11-13, 2026-12-02 and 2026-12-07",
      paste(
        "its own group, else `*`: its own group binding, also over `*`, `*`",
        "binding in a file naming no other crawler, and a group naming only",
        "a measured sibling token or OAI-SearchBot not binding it in a file",
        "with no `*` group are observed,",
        "any other group or such a group beside `*` not",
        "binding it is inferred, and each row's `group_selection_provenance`",
        "says which"
      )
    ),
    row(
      "claude", "matcher", TRUE, "observed", ports, "2026-11-26",
      paste(
        "Google's robots.cc fingerprints and index.htm shortcut match, 74/74",
        "on the normalized URL, 64/74 raw: Google-compatible lineage, not",
        "proof of the implementation; on invalid UTF-8 it matches the",
        "replacement-decoded body (`replacement_decoding`), not the bytes"
      )
    ),
    row(
      "claude", "replacement_decoding", TRUE, "observed", ports,
      "2026-12-07 and 2026-12-08",
      paste(
        "each invalid UTF-8 sequence in robots.txt acts as U+FFFD before",
        "matching: a partial byte-order mark cost line 1, and a rule ending",
        "in a raw `\\xFF` or `\\xC3` refused the `%EF%BF%BD` page and let",
        "the byte's own escape through (4 of 4 files, both",
        "days; Claude API web_fetch_20250910, not the web_fetch_20260309 of",
        "the other rows; crawlers and other surfaces not tested; no claim",
        "about the parser's language); only `EF`, `EF BB`, `FF` and a",
        "truncated `C3` were measured, all served as `charset=utf-8`.",
        "Unmeasured, this package's choices: one U+FFFD per maximal subpart",
        "(WHATWG TextDecoder) for a multi-byte invalid run, decoding as",
        "UTF-8 under a declared non-UTF-8 charset, and Google's",
        "512,000-byte window over the decoded bytes"
      )
    ),
    row(
      "claude", "uppercase_escapes", TRUE, "observed", claude,
      "2026-11-26", "edge logs: `%3cb` arrives as `%3Cb`"
    ),
    row(
      "claude", "decode_path_escapes", TRUE, "observed", escapes,
      both_dates,
      paste(
        "`%21 %24 %26 %27 %28 %29 %2A %2C %3A %3D %40` in a path were",
        "requested as the plain character, `%2B` and `%3B` as written (two",
        "hosts). The robots.txt check reads the plain form: observed for",
        "`%24`, `%2C` and `%3A` (refused by a rule with the plain character);",
        "for the others inferred from the request"
      )
    ),
    unreserved("claude"),
    row(
      "claude", "escapes_as_written", TRUE, "observed", escapes,
      both_dates,
      paste(
        "the robots.txt check also reads the path with these escapes as",
        "written, and refuses if either form is blocked: observed for `%24`,",
        "`%2A`, `%2C` and `%3A` (each refused by a rule with the escape, while",
        "the plain character was fetched); for the others inferred. That",
        "each form gets a whole answer, a longer Allow included, is inferred"
      )
    ),
    row(
      "claude", "strip_trailing_slash", TRUE, "observed", claude,
      "2026-11-26", "edge logs: `/ok/claudeok/` arrives as `GET /ok/claudeok`"
    ),
    row(
      "claude", "encode_query_slash", TRUE, "observed", claude,
      "2026-11-26", "edge logs: `?q=/` arrives as `?q=%2F`"
    ),
    row(
      "claude", "body_limit", TRUE, "observed", claude,
      "2026-11-12 and 2026-12-07",
      paste(
        "a robots.txt over 500,000 bytes refuses the whole host, an",
        "allow-all one too: 500,000 bytes fetched, 500,001 refused;",
        "observed for 500,001 to 600,051 bytes of plain text,",
        "and at 1,048,576 and 5,242,880 bytes;",
        "other larger sizes inferred, including sizes",
        "between those points and inferred beyond. At 500,001 decoded",
        "bytes gzip, HTML and a same-site cross-host redirect also refused",
        "(API 2 asks and claude.ai 1 per host, 2026-12-07); counting decoded",
        "bytes is inferred from the gzip twins. A cross-site redirect is",
        "untested. Modeled as disallow_all on a supplied body or a fetched",
        "2xx other than 206 storing more than 500,000 bytes, or 500,000",
        "when cut at the ceiling; size counts after content decoding and",
        "before replacement_decoding. A 400,000-byte decoded gzip sent as",
        "602,369 bytes was refused on the API only: encoded length or a",
        "decoder failure is inferred, and not modeled"
      )
    ),
    row(
      "claude", "stored_copy", FALSE, "observed", claude, "2026-11-12",
      paste(
        "the API reused one robots.txt read for the next few minutes, and a",
        "refused host got no request for at least 8 minutes and was read",
        "again by 65: not modeled, the reader reads the body it is given"
      )
    ),
    row(
      "claude", "shared_copy", FALSE, "inferred", claude,
      "2026-11-12 to 2026-11-13",
      paste(
        "the API and claude.ai seem to share a cached refusal both ways, and",
        "claude.ai's parser cells reused the API's reads: not modeled"
      )
    ),
    unmeasured(
      "claude", "trailing_slash_before_query", claude,
      "a trailing `/` before a query or fragment is kept"
    ),
    # The matrix gap is ports.md's "Surface and acquisition gaps"; the
    # claude.ai observations are access-and-blocklists/claude-blocklist.md's
    # (origin/main 63ea6b2: the refusal at lines 109-117, the reused reads
    # at 142-144).
    unmeasured(
      "claude", "other_access_paths", ports,
      paste(
        "claude.ai has earlier observations (the 500,000-byte refusal,",
        "parser cells that reused the API's reads) but no complete probe",
        "matrix"
      )
    ),
    common("claude"),
    # rendering/google.md, "Which robots.txt group binds Gemini's fetcher"
    # (agent-view-research, merge 5792270, and a649b10 for the repeat of
    # 2026-12-10); robots-bindings/bindings.tsv holds the same cells by
    # surface, with the first and last date of each. The URL steps are of
    # 2027-01-01 and 2027-01-02 (#273).
    row(
      "gemini", "group_binding", TRUE, "inferred", google,
      "2026-11-20 and 2026-12-08 to 2026-12-10",
      paste(
        "a `Google-Extended` group, else `*`, a rule inferred from its",
        "cases, and each row's `group_selection_provenance` says whether its",
        "own case was observed: a `Google-Extended` group and a",
        "`*`-only file bind it on the Gemini app, gemini.google.com",
        "and the Gemini API (from 2026-12-08, the `Google-Extended` group on",
        "the web from 2026-12-09 and again on 2026-12-10),",
        "and groups naming only OAI-SearchBot and Claude-User do not,",
        "on all three; on the API only, a lone `GoogleAgent-URLContext`,",
        "`Google-Agent` or `Google` group does not bind it and a lower-case",
        "`google-extended` group does (two rounds,",
        "2026-12-09; two allowed `/ok/` pages came back",
        "blocked at the hosts' first contact in round 1 and were read in",
        "round 2; two of the four cells held again on 2026-12-10), and a",
        "`GoogleAgent-URLContext` group beside a",
        "`Google-Extended` group does not (2026-11-20)"
      )
    ),
    unmeasured(
      "gemini", "matcher", "none",
      paste(
        "Google's matcher is assumed. It gives the 60 answers of 2027-01-01,",
        "and the same ones of 2027-01-02,",
        "after this reader's URL steps, but those rules were plain prefixes:",
        "no `*`, no `$` at the end, no Allow"
      )
    ),
    row(
      "gemini", "fetch_before_refusal", FALSE, "observed", google,
      "2026-11-20 and 2026-12-08 to 2026-12-10",
      paste(
        "every refused page was requested and served 200 before the refusal",
        "(the API on 2026-11-20; the app, the web and the API",
        "on 2026-12-08 and 2026-12-09, and the web again on 2026-12-10), so a",
        "disallow here still lets the page request reach the site: not",
        "modeled"
      )
    ),
    row(
      "gemini", "stored_copy", FALSE, "inferred", google, "2026-12-09",
      paste(
        "no robots.txt read came near the API and web asks on two",
        "test hosts, so the verdict comes from a stored copy or a later",
        "check;",
        "Googlebot did read robots.txt about 1 s after a page request in the",
        "app and at the API's first contact with two other hosts:",
        "not modeled, the reader reads the body it is given"
      )
    ),
    row(
      "gemini", "refusal_onset", FALSE, "observed", google, "2026-11-20",
      paste(
        "a new `Google-Extended` Disallow took effect between about 2 minutes",
        "and 41 hours after the change, on the Gemini API, one change on one",
        "site; the app and the web are",
        "unmeasured: not modeled, the reader reads the body it is given"
      )
    ),
    unmeasured(
      "gemini", "body_limit", "none",
      "Gemini's own cap is unmeasured; Google's 512,000-byte window applies"
    ),
    row(
      "gemini", "uppercase_escapes", TRUE, "observed", gemini_url,
      gemini_dates,
      paste(
        "`%2c` was compared as `%2C`, in a path and in a query (refused by a",
        "rule with `%2C`), and requested so. Every other escape that is not",
        "decoded, `%c3%a9` included: inferred"
      )
    ),
    row(
      "gemini", "decode_path_dot", TRUE, "observed", gemini_url,
      "2027-01-02", paste(
        "`/p/page%2ehtml` was requested as `/p/page.html` and refused by a",
        "rule with the plain dot (asked twice), and `/ok/page%2ehtml`, which",
        "no rule stops, was opened. For `%2E` inferred. A dot segment",
        "(`/a/%2e%2e/b`) was not asked and keeps its escapes"
      )
    ),
    row(
      "gemini", "decode_path_unreserved", TRUE, "observed", gemini_url,
      gemini_dates,
      paste(
        "`%7E %41 %7A %31 %2D %5F` in a path were requested as `~ A z 1 - _`.",
        "The robots.txt check reads the plain form: observed for `%61`, `%6F`,",
        "`%71` and `%2D` (refused by a rule with the plain character); for a",
        "digit, `_` and `~` inferred. A rule that holds such an escape was not",
        "asked: it is not changed, so it does not match that escape in a path",
        "or a query"
      )
    ),
    row(
      "gemini", "decode_query_unreserved", TRUE, "observed", gemini_url,
      gemini_dates,
      paste(
        "`?x=%31` was refused by a rule with `?x=1` (asked twice), and",
        "`?x=%32` was not, though both were requested as given. For a letter,",
        "`-`, `.`, `_` and `~` inferred"
      )
    ),
    unmeasured(
      "gemini", "trailing_slash", "none",
      as_given("a trailing `/` on a non-root path")
    ),
    unmeasured(
      "gemini", "query_slash", "none", as_given("a `/` in the query")
    ),
    # rendering/google.md, "Gemini's user fetcher and robots.txt
    # (2026-11-16)" and its "Changed by 2026-12-08" paragraph, and
    # converters/landscape.md.
    unmeasured(
      "gemini", "other_access_paths", google,
      paste(
        "the Gemini app and gemini.google.com agree with the API on the",
        "`Google-Extended`, `*` and other-vendor cells but have no complete",
        "probe matrix: the lone-group and lower-case cells and the change",
        "delay were not asked there; the mobile app is unmeasured, since on",
        "2026-12-10 it fetched none of the disallowed pages it was asked for;",
        "on 2026-11-16 the app fetched as `Google` and",
        "neither a `Google-Extended` nor a `*` Disallow stopped it, which had",
        "changed by 2026-12-08, at a date unknown"
      )
    ),
    common("gemini")
  )
}

# The contract publication of the readers (design/reader-token-model.md
# section 6): the reader table, the group selection of each reader's
# recorded and unrecorded tokens, the agent readers' behavior table (tiers
# of the measured token), the behaviors' evidence tiers and the
# `group_selection_provenance` value set. Both accessors publish this one
# object.
engine_readers_v1 <- function() {
  list(
    readers = engine_reader_table_v1(),
    group_selection = engine_reader_group_selection_v1(),
    behaviors = agent_preset_behaviors_v1(),
    evidence_tiers = agent_preset_evidence_tiers_v1(),
    group_selection_provenances = engine_group_selection_provenances_v1()
  )
}

# `reader` is one value per call: NULL, or one of engine_readers_ids_v1(),
# compared exactly.
validate_reader_v1 <- function(reader) {
  if (is.null(reader)) {
    return(NULL)
  }
  ids <- engine_readers_ids_v1()
  if (!is_one_string(reader) || !reader %in% ids) {
    robots_abort(
      sprintf(
        "`reader` must be NULL or one of %s.",
        paste0("\"", ids, "\"", collapse = ", ")
      ),
      "robotstxtr_invalid_reader"
    )
  }
  # Names dropped: agent_unmeasured_v1() and others compare with identical().
  unname(reader)
}

reader_conflict_v1 <- function(reader, detail) {
  robots_abort(
    sprintf("`reader = \"%s\"` %s", reader, detail),
    "robotstxtr_reader_conflict"
  )
}

# The facade arguments a reader fills (design/reader-token-model.md section
# 3.1). An argument the caller left out (NULL here) takes the reader's
# value: the ruleset and backend of the reader table, and under `chatgpt`,
# `claude` and `gemini` the measured token. One the caller gave must agree
# with it: the ruleset and backend, each of length one or `n`, every element
# compared ASCII case-insensitively. Under `chatgpt`, `claude` and `gemini`
# `url_normalization` must be left out, since their fixed URL steps replace it.
# Anything else aborts, so a reader is never silently combined with a
# reading it does not model. The token is free: any token is read, and
# under `google`, `bing`, `yandex` and `rfc9309` a missing one stays
# missing, for R to report.
reader_arguments_v1 <- function(reader, n, token, ruleset, backend,
                                normalization_given) {
  table <- engine_reader_table_v1()
  row <- table[table$reader == reader, , drop = FALSE]
  agent <- reader %in% agent_preset_ids_v1()
  if (agent && normalization_given) {
    reader_conflict_v1(
      reader, "fixes the URL steps; leave `url_normalization` out."
    )
  }
  if (!is.null(ruleset) &&
        !names_reader_value_v1(ruleset, row$robots_policy_ruleset, n)) {
    reader_conflict_v1(
      reader, sprintf(
        "reads the \"%s\" robots_policy_ruleset only.",
        row$robots_policy_ruleset
      )
    )
  }
  if (!is.null(backend) &&
        !names_reader_value_v1(backend, row$matcher_backend, n)) {
    reader_conflict_v1(
      reader, sprintf(
        "reads the \"%s\" matcher_backend only.", row$matcher_backend
      )
    )
  }
  if (is.null(token) && agent) {
    token <- row$default_product_token
  }
  list(
    token = token, ruleset = row$robots_policy_ruleset,
    backend = row$matcher_backend
  )
}

# Whether an argument, of length one or `n`, names a reader's own `value` in
# every element, ASCII case-insensitively.
names_reader_value_v1 <- function(x, value, n) {
  is.character(x) && length(x) %in% c(1L, n) && !anyNA(x) &&
    !any(grepl("[^\\x01-\\x7F]", x, perl = TRUE, useBytes = TRUE)) &&
    all(ascii_lower(x) == ascii_lower(value))
}

# The `policy_source` of a status cell a preset leaves unmeasured: the
# presets' section of design/engine-profiles.md (section 5i), whose anchor
# scripts/check-policy-anchors.R verifies.
agent_preset_policy_source_v1 <- function() {
  "design/engine-profiles.md#agent-presets"
}

# The status policy under a preset: Google's 200 and other 2xx cells
# (use_rules), and documentation_gap for every other google cell, 206
# included. Exact observed HTTP codes are overlaid by
# agent_observed_status_policy_v1(); broad untested categories stay gaps. A
# supplied
# body is not read from this table.
agent_preset_policy_table_v1 <- function(policy_table) {
  gap <- policy_table$ruleset == "google" &
    !policy_table$category %in% c("status_200", "status_other_2xx")
  policy_table$policy_status[gap] <- "documentation_gap"
  policy_table$policy_action[gap] <- NA_character_
  policy_table$policy_reason[gap] <- "policy_documentation_gap"
  policy_table$policy_provenance[gap] <- "documentation_gap"
  policy_table$policy_source[gap] <- agent_preset_policy_source_v1()
  policy_table
}

# Only these HTTP codes were measured. The category table stays a gap for
# other members of 4xx/5xx and for transport causes not separated by it.
# Provenance is application_choice: the dated observation and its limits
# are in readers$behaviors, not a vendor promise about all future hosts.
agent_observed_status_policy_v1 <- function(evidence, reader) {
  if (!isTRUE(reader %in% c("claude", "chatgpt")) ||
        !identical(evidence$source_kind, "fetched") ||
        !isTRUE(evidence$evidence_status %in%
                  c("http_status", "usable_body"))) {
    return(NULL)
  }
  status <- evidence$final_http_status
  if (!isTRUE(status %in% c(401L, 403L, 404L, 410L, 429L, 500L, 503L))) {
    return(NULL)
  }
  refuse <- identical(reader, "claude") && status %in% c(429L, 500L, 503L)
  policy_result_v1(
    "evaluated", if (refuse) "disallow_all" else "allow_all",
    if (refuse) "observed_http_refuse_all" else "observed_http_allow_all",
    "application_choice", agent_preset_policy_source_v1()
  )
}

# The Claude API's refusal limit (ROBO-osdvlmma): a robots.txt over 500,000
# bytes refuses the whole host, an allow-all one too; 500,000 bytes were
# fetched and 500,001 refused (agent-view-research
# access-and-blocklists/claude-blocklist.md, AGEN-yrhoneml, observed
# 2026-11-12).
claude_refusal_limit_v1 <- function() {
  500000L
}

# The largest file agent-view's probes saw refused (plain text,
# claude-blocklist.md): the refusal is observed from 500,001 to this many
# bytes and inferred beyond except the separately observed 1 and 5 MiB
# points (2026-12-07). This is the end of the contiguous measured range.
claude_refusal_observed_max_v1 <- function() {
  600051L
}

# A body cut at the `max_bytes` ceiling: the file is longer than what was
# stored (acquire_final_result(): ssrfr cuts a 2xx body over `max_bytes`).
# A deadline cut says nothing of the file's length.
claude_ceiling_cut_v1 <- function(evidence) {
  isTRUE(evidence$body_truncated) &&
    identical(evidence$termination_reason, "ceiling")
}

# Whether the file is provably over the refusal limit: it stored more than
# 500,000 bytes, or a ceiling cut stored 500,000 or more, so the file has
# at least one byte more.
claude_over_limit_v1 <- function(evidence) {
  stored <- evidence$stored_bytes
  limit <- claude_refusal_limit_v1()
  isTRUE(stored > limit) ||
    (claude_ceiling_cut_v1(evidence) && isTRUE(stored >= limit))
}

# Whether `reader` refuses the whole host for this evidence row: under
# `claude` only, a body provably over the refusal limit
# (claude_over_limit_v1()) that is supplied, or fetched as a 2xx other than
# 206, cut at `max_bytes` or not. A cut proves the file is over the limit
# when it stored more than 500,000 bytes, or 500,000 at the ceiling, so this
# is checked before the incomplete return. A smaller cut, a deadline cut of
# 500,000 bytes or fewer, a body_too_large row (nothing stored), a 206, a
# non-2xx status, a redirect or transport failure is left to the other
# cells. The count is the stored body's bytes, after any content decoding.
# It applies to every token the reader is given, though it was observed on
# Claude-User only (design/reader-token-model.md section 3.4).
claude_size_refused_v1 <- function(evidence, reader) {
  if (!identical(reader, "claude") || !claude_over_limit_v1(evidence)) {
    return(FALSE)
  }
  evidence$source_kind %in% c("supplied", "local") ||
    (evidence$evidence_status %in% c("usable_body", "incomplete") &&
       !isTRUE(evidence$final_http_status == 206L) &&
       http_status_within_v1(evidence$final_http_status, 200L, 299L))
}

# Whether a row's token is Claude-User, the token the refusal was measured
# on (ASCII case-insensitive).
claude_measured_token_v1 <- function(token) {
  !is.na(token) &
    !grepl("[^\\x01-\\x7F]", token, perl = TRUE, useBytes = TRUE) &
    ascii_lower(token) == ascii_lower(agent_preset_measured_token_v1("claude"))
}

# The plain-words diagnostic of a refused row (`policy_note`), with the
# evidence tier of this body's size (claude-blocklist.md): observed for an
# uncut file of 500,001 to 600,051 bytes, inferred for a cut (its length is
# not known) or another larger file. The 2026-12-07 probes added the 1
# and 5 MiB points and a same-site redirect target at 500,001 bytes.
# Cross-site redirects stay untested. On a row whose token is not
# Claude-User the tier is assumed, since the measurement was made on
# Claude-User (design/reader-token-model.md section 3.4).
claude_refusal_note_v1 <- function(evidence, token) {
  sparse <- isTRUE(evidence$stored_bytes %in% c(1048576L, 5242880L))
  observed <- !identical(evidence$evidence_status, "incomplete") &&
    (isTRUE(evidence$stored_bytes <= claude_refusal_observed_max_v1()) ||
       sparse)
  measured <- isTRUE(claude_measured_token_v1(token))
  tier <- if (sparse && observed) {
    paste0(
      if (measured) "" else "assumed: ",
      "observed refusal at ", format(evidence$stored_bytes, big.mark = ","),
      " bytes; size as its cause inferred"
    )
  } else {
    claude_refusal_tier_v1(observed, measured)
  }
  sprintf(
    paste(
      "Claude's API refuses every URL on this host because robots.txt is",
      "%s bytes, over its 500,000-byte limit (%s in robotstxtr's live tests,",
      "%s%s)"
    ),
    claude_refusal_size_v1(evidence), tier,
    if (sparse && observed) "2026-12-07" else "2026-11-12",
    claude_refusal_redirect_v1(evidence)
  )
}

# The evidence tier of a refusal in the probed range of sizes: `observed`,
# whether this body's size was in it, and `measured`, whether the token was
# the one probed.
claude_refusal_tier_v1 <- function(observed, measured) {
  if (observed && measured) {
    "observed for 500,001 to 600,051 bytes of plain text"
  } else if (measured) {
    "inferred: observed for 500,001 to 600,051 bytes of plain text"
  } else if (observed) {
    paste(
      "assumed: observed on Claude-User for 500,001 to 600,051 bytes of",
      "plain text"
    )
  } else {
    paste(
      "assumed: inferred on Claude-User, observed there for 500,001 to",
      "600,051 bytes of plain text"
    )
  }
}

# What the probes say of a refused file reached through a redirect; empty
# for one that was not.
claude_refusal_redirect_v1 <- function(evidence) {
  if (!isTRUE(evidence$redirect_count > 0L)) {
    return("")
  }
  urls <- unique(c(evidence$requested_url, evidence$effective_url,
                   unlist(lapply(evidence$redirect_hops, function(hop) {
                     c(hop$from_url, hop$location_target)
                   }))))
  hosts <- lapply(urls, redirect_url_parts)
  same_site <- length(hosts) > 1L && all(lengths(hosts) > 0L) &&
    length(unique(redirect_site_keys(vapply(hosts, `[[`, "", "host")))) == 1L
  if (same_site) {
    "; same-site redirect target measured 2026-12-07 at 500,001 bytes"
  } else {
    "; untested: reached through a redirect to another or unknown site"
  }
}

# A ceiling cut is longer than what it stored; a deadline cut at least as
# long.
claude_refusal_size_v1 <- function(evidence) {
  paste0(
    if (claude_ceiling_cut_v1(evidence)) {
      "more than "
    } else if (identical(evidence$evidence_status, "incomplete")) {
      "at least "
    },
    formatC(evidence$stored_bytes, format = "d", big.mark = ",")
  )
}

# One warning per call, giving each refused file's evidence row (the names of
# `sources`) and its size, never its source id (#83). When a refused row's
# token is not Claude-User, the message says the refusal is assumed for it
# (design/reader-token-model.md section 3.4).
warn_claude_host_refused_v1 <- function(sources, other_token = FALSE) {
  warning(structure(
    class = c("robotstxtr_claude_host_refused", "warning", "condition"),
    list(
      message = paste0(
        "reader = \"claude\": Claude's API refuses every URL on the ",
        if (length(sources) == 1L) {
          "host of the robots.txt file in evidence row "
        } else {
          "hosts of the robots.txt files in evidence rows "
        },
        paste0(names(sources), " (", sources, " bytes)", collapse = ", "),
        ", over its 500,000-byte limit. Those rows are `disallow_all` ",
        "(`reason = \"policy_disallow_all\"`); see `policy_note`.",
        if (other_token) {
          paste0(
            " For a token other than Claude-User this is assumed: it was ",
            "observed on Claude-User."
          )
        }
      ),
      call = NULL
    )
  ))
}

# Build-time invariant over the published capability object. Keeps the two
# axes from drifting apart: a bounded backend must publish a profile table and
# an unbounded one must not, and every published selection mode must be one the
# contract defines. A violation is a package bug, not user input, so it aborts.
validate_backend_capability_v1 <- function(capability) {
  profile_fields <- c(
    "product_token_role", "product_token_comparison", "supported_profiles"
  )

  for (backend in names(capability)) {
    entry <- capability[[backend]]
    bounded <- identical(entry$token_policy, "recorded_profiles")
    present <- profile_fields %in% names(entry)

    if (bounded && !all(present)) {
      capability_abort_v1(sprintf(
        "backend %s is recorded_profiles but omits: %s.",
        backend, toString(profile_fields[!present])
      ))
    }
    if (!bounded && any(present)) {
      capability_abort_v1(sprintf(
        "backend %s is not recorded_profiles but publishes: %s.",
        backend, toString(profile_fields[present])
      ))
    }
    if ("crawler_tokens" %in% names(entry)) {
      validate_crawler_tokens_v1(entry, backend)
    }
    validate_token_grammar_v1(entry, backend)
    validate_variant_points_v1(entry, backend)
    if (bounded) {
      validate_supported_profiles_v1(entry, backend)
    }
  }

  capability
}

# The `supported_profiles` a `recorded_profiles` backend publishes: a
# non-empty frame with the columns of supported_profiles_row_v1(), a
# published selection mode and a revision per row, and no token twice under
# ASCII case.
validate_supported_profiles_v1 <- function(entry, backend) {
  profiles <- entry$supported_profiles
  if (!is.data.frame(profiles) || nrow(profiles) == 0L) {
    capability_abort_v1(sprintf(
      "backend %s must publish a non-empty supported_profiles frame.", backend
    ))
  }
  expected_cols <- c(
    "profile_id", "accepted_token", "group_label", "group_selection",
    "profile_revision"
  )
  if (!identical(names(profiles), expected_cols)) {
    capability_abort_v1(sprintf(
      "backend %s supported_profiles columns must be exactly: %s.",
      backend, toString(expected_cols)
    ))
  }
  bad_mode <- !profiles$group_selection %in%
    supported_profile_selection_modes_v1()
  if (any(bad_mode)) {
    capability_abort_v1(sprintf(
      "backend %s publishes unknown group_selection: %s.",
      backend, toString(unique(profiles$group_selection[bad_mode]))
    ))
  }
  if (anyDuplicated(ascii_lower(profiles$accepted_token)) > 0L) {
    capability_abort_v1(sprintf(
      "backend %s publishes case-duplicate accepted_token values.", backend
    ))
  }
  if (any(is.na(profiles$profile_revision) |
            !nzchar(profiles$profile_revision))) {
    capability_abort_v1(sprintf(
      "backend %s publishes an empty profile_revision.", backend
    ))
  }
  invisible(entry)
}

# A published `crawler_tokens` table (ROBO-fbbmvbob): only an
# `arbitrary_valid` backend publishes one, with the columns of
# google_crawler_tokens_v1(), a google-only selection mode per row, a parent
# token exactly on the parent-mode rows, and no token twice under ASCII case.
validate_crawler_tokens_v1 <- function(entry, backend) {
  if (!identical(entry$token_policy, "arbitrary_valid")) {
    capability_abort_v1(sprintf(
      "backend %s is not arbitrary_valid but publishes crawler_tokens.",
      backend
    ))
  }
  table <- entry$crawler_tokens
  expected_cols <- c(
    "crawler_token", "parent_token", "group_selection", "token_comparison",
    "source"
  )
  if (!published_table_v1(table, expected_cols)) {
    capability_abort_v1(sprintf(
      "backend %s crawler_tokens must be a non-empty frame with columns: %s.",
      backend, toString(expected_cols)
    ))
  }
  bad_mode <- !table$group_selection %in% google_crawler_selection_modes_v1()
  if (any(bad_mode)) {
    capability_abort_v1(sprintf(
      "backend %s publishes unknown crawler group_selection: %s.",
      backend, toString(unique(table$group_selection[bad_mode]))
    ))
  }
  parent_mode <- table$group_selection == "exact_else_parent_else_wildcard"
  has_parent <- !is.na(table$parent_token) & nzchar(table$parent_token)
  if (!identical(parent_mode, has_parent)) {
    capability_abort_v1(sprintf(
      "backend %s crawler_tokens must name a parent token exactly on the %s",
      backend, "exact_else_parent_else_wildcard rows."
    ))
  }
  # An NA anywhere fails here, through the invariant abort.
  comparison <- table$token_comparison == "ascii_case_insensitive_exact"
  if (!isTRUE(all(comparison)) || anyNA(table$crawler_token) ||
        anyDuplicated(ascii_lower(table$crawler_token)) > 0L) {
    capability_abort_v1(sprintf(
      "backend %s crawler_tokens must compare tokens %s, each once.",
      backend, "ascii_case_insensitive_exact"
    ))
  }
  # The layer reads one parent token per row, so a parent may not itself be
  # a listed crawler token.
  chained <- ascii_lower(table$parent_token[has_parent]) %in%
    ascii_lower(table$crawler_token)
  if (any(chained)) {
    capability_abort_v1(sprintf(
      "backend %s crawler_tokens chains parent tokens: %s.",
      backend, toString(table$parent_token[has_parent][chained])
    ))
  }
  invisible(entry)
}

# A published `product_token_grammar` (ROBO-mtmkpwuf): every backend
# publishes it, with the one value `rfc9309_identifier`, since the screen
# is uniform across backends (ROBO-bqfdoimn, design/reader-token-model.md
# section 2.1). The facades screen the token on the backends that publish
# it (product_token_grammar_backends_v1()), so all of them.
validate_token_grammar_v1 <- function(entry, backend) {
  # A missing field reads as NULL, which is not the one value either.
  if (!identical(entry$product_token_grammar, "rfc9309_identifier")) {
    capability_abort_v1(sprintf(
      "backend %s must publish product_token_grammar \"rfc9309_identifier\".",
      backend
    ))
  }
  invisible(entry)
}

# The published register (ROBO-tcgppljp): only the `rfc9309` backend
# publishes `variant_points`, with the columns of
# rfc9309_variant_points_table_v1(), each id once, every `p` among its
# readings and in its R, and every R reading among the readings.
validate_variant_points_v1 <- function(entry, backend) {
  present <- "variant_points" %in% names(entry)
  if (!identical(present, identical(backend, "rfc9309"))) {
    capability_abort_v1(sprintf(
      "backend %s must publish variant_points exactly when it is rfc9309.",
      backend
    ))
  }
  if (!present) {
    return(invisible(entry))
  }
  table <- entry$variant_points
  expected_cols <- c("id", "clause", "keyword", "readings", "readings_in_r",
                     "p")
  if (!published_table_v1(table, expected_cols) || anyNA(table) ||
        anyDuplicated(table$id) > 0L) {
    capability_abort_v1(sprintf(
      "backend %s variant_points must be a frame with columns: %s, %s.",
      backend, toString(expected_cols), "each id once and no NA"
    ))
  }
  readings <- strsplit(table$readings, "; ", fixed = TRUE)
  in_r <- strsplit(table$readings_in_r, "; ", fixed = TRUE)
  ok <- vapply(seq_len(nrow(table)), function(k) {
    all(in_r[[k]] %in% readings[[k]]) && table$p[[k]] %in% in_r[[k]]
  }, logical(1L))
  if (!all(ok)) {
    capability_abort_v1(sprintf(
      "backend %s variant_points rows with p outside R or R outside C: %s.",
      backend, toString(table$id[!ok])
    ))
  }
  invisible(entry)
}

# Whether a published table is a frame of exactly these columns, with a row.
published_table_v1 <- function(table, columns) {
  is.data.frame(table) && identical(names(table), columns) &&
    nrow(table) > 0L
}

capability_abort_v1 <- function(detail) {
  robots_abort(
    sprintf("Matcher capability invariant failed: %s", detail),
    "robotstxtr_matcher_capability_invariant"
  )
}

# The capability boundary between a matcher backend's owned vendor SEMANTICS and
# the robots product TOKEN used for user-agent group selection. Keyed like
# engine_matcher_registry_v1(). This is descriptive metadata only: it changes no
# matching behavior. `token_policy` is `"arbitrary_valid"` for Google (accepts
# any valid Google robots product token), `"recorded_profiles"` for the
# bing and yandex backends (a published set of recorded tokens with the
# core's generic token mode as fallback; `"bounded_profiles"` until
# ROBO-bqfdoimn, when the cores refused every other token), and `"rfc9309"`
# for the RFC backend.
# `matcher_semantics` names the sole vendor/semantics a backend owns; a Google
# decision on any token reflects Google parsing/matching. Google alone also
# publishes `crawler_tokens` (google_crawler_tokens_v1(), ROBO-fbbmvbob): the
# crawler tokens whose group selection the google ruleset takes from Google's
# crawler documentation, a crawler-aware layer above the matcher. Outside
# that layer a Google decision is not a prediction of the crawler the token
# names.
#
# The two `recorded_profiles` backends additionally publish their recorded
# tokens, because those alone carry the vendor's observed group selection:
# any other token is decided by the core's generic mode, labeled
# `project_behavior`, which a caller should not read as the vendor's.
# `product_token_role` names what the token IS -- a
# robots.txt group selector, not an HTTP User-Agent crawler identity --
# `product_token_comparison` fixes how it is compared, and
# `supported_profiles` carries the accepted rows with their group-selection
# behavior. Backends whose `token_policy` is `arbitrary_valid` or `rfc9309`
# publish none of the three: the set is not closed, so there is nothing to
# enumerate. A `capability_unavailable` backend still publishes its capability
# entry. `rfc9309` is unbounded, so it publishes no profile table; it alone
# publishes `variant_points`, the register of its matcher's variant points
# (rfc9309_variant_points_table_v1(), ROBO-tcgppljp), so a consumer can read
# what each id in `rfc9309_basis_points` means.
#
# Every backend publishes `product_token_grammar = "rfc9309_identifier"`
# (ROBO-mtmkpwuf; on every backend since ROBO-bqfdoimn): the token must be
# an RFC 9309 `identifier`, one or more ASCII letters, `_` or `-` (section
# 2.2.1; its `product-token` is `identifier / "*"`, and `*` names no
# crawler). The v1 facades refuse any other token on every backend before
# any fetch, so it never reaches a core: Google cuts each file `User-agent`
# value at its first other character and compares the cut value with the
# token as given, so such a token can never name a group, and the bing and
# yandex cores refuse it as an unsupported profile.
engine_backend_capability_v1 <- function() {
  list(
    google = list(
      token_policy = "arbitrary_valid",
      matcher_semantics = "google",
      note = paste0(
        "Google backend accepts any valid Google robots product token for ",
        "user-agent group selection; the result reflects Google ",
        "parsing/matching semantics applied to that token. Under the google ",
        "ruleset, a token listed in crawler_tokens also selects its group as ",
        "Google documents for that crawler (a parent token's group before ",
        "`*`, or `*` ignored): a crawler-aware layer above the matcher, read ",
        "from Google's documentation, not from the crawler. Elsewhere, and ",
        "for any other token, the result is not a prediction of the crawler ",
        "the token names."
      ),
      crawler_tokens = google_crawler_tokens_v1(),
      product_token_grammar = "rfc9309_identifier"
    ),
    yandex = list(
      token_policy = "recorded_profiles",
      matcher_semantics = "yandex",
      note = paste0(
        "Yandex backend selects groups for its recorded Yandex vendor ",
        "profiles (supported_profiles, profile yandex-0.4.0) as Yandex was ",
        "observed to; any other token in RFC 9309's identifier grammar gets ",
        "a generic token mode (exact_else_wildcard), project ",
        "behavior rather than observed Yandex behavior. It is not backed by ",
        "Google matching."
      ),
      product_token_role = "matcher_profile_selector",
      product_token_comparison = "ascii_case_insensitive_exact",
      supported_profiles = yandex_supported_profiles_v1(),
      product_token_grammar = "rfc9309_identifier"
    ),
    bing = list(
      token_policy = "recorded_profiles",
      matcher_semantics = "bing",
      note = paste0(
        "Bing backend selects groups for its recorded Bing vendor profiles ",
        "(supported_profiles) as Bing was observed to; any other token in ",
        "RFC 9309's identifier grammar gets a generic token mode ",
        "(exact_else_wildcard), project behavior rather than observed Bing ",
        "behavior. It is not backed by Google matching."
      ),
      product_token_role = "matcher_profile_selector",
      product_token_comparison = "ascii_case_insensitive_exact",
      supported_profiles = bing_supported_profiles_v1(),
      product_token_grammar = "rfc9309_identifier"
    ),
    rfc9309 = list(
      token_policy = "rfc9309",
      matcher_semantics = "rfc9309",
      note = paste0(
        "RFC 9309 behavior is available only under the rfc9309 backend; ",
        "no other backend may be relabeled as RFC 9309 semantics. Its ",
        "matcher decides every row that reaches matching under one reading ",
        "of the RFC, and `rfc9309_basis` says how firmly the RFC settles ",
        "the answer over the variant points published in variant_points ",
        "(design/rfc9309-matcher.md)."
      ),
      product_token_grammar = "rfc9309_identifier",
      variant_points = rfc9309_variant_points_table_v1()
    )
  )
}

validated_backend_capability_v1 <- function() {
  validate_backend_capability_v1(engine_backend_capability_v1())
}

policy_rows_set_v1 <- function(table, category, ruleset, policy_status,
                               policy_action, policy_reason,
                               policy_provenance, policy_source) {
  selected <- table$category == category & table$ruleset %in% ruleset
  table$policy_status[selected] <- policy_status
  table$policy_action[selected] <- policy_action
  table$policy_reason[selected] <- policy_reason
  table$policy_provenance[selected] <- policy_provenance
  table$policy_source[selected] <- policy_source
  table
}

# The status-policy matrix from design/engine-profiles.md represented as data.
engine_policy_table_v1 <- function() {
  constant_once("engine_policy_table_v1", engine_policy_table_build_v1)
}

engine_policy_table_build_v1 <- function() {
  categories <- c(
    "status_200", "status_other_2xx", "status_206", "status_4xx",
    "status_429", "status_5xx", "transport", "unreachable_local",
    "redirect_over_budget", "protocol_error", "redirect_empty_authority",
    "redirect_past_engine_limit", "tls_failure", "client_limit"
  )
  table <- expand.grid(
    category = categories,
    ruleset = engine_rulesets_v1(),
    stringsAsFactors = FALSE
  )
  table$policy_status <- "documentation_gap"
  table$policy_action <- NA_character_
  table$policy_reason <- "policy_documentation_gap"
  table$policy_provenance <- "documentation_gap"
  table$policy_source <- "design/engine-profiles.md"

  acc <- new.env(parent = emptyenv())
  acc$table <- table

  set <- function(category, ruleset, status, action, reason, provenance,
                  source) {
    acc$table <- policy_rows_set_v1(
      acc$table, category, ruleset, status, action, reason, provenance, source
    )
  }

  set(
    "status_200", c("google", "yandex", "rfc9309"), "evaluated",
    "use_rules", "http_200_use_rules", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_200", "assumed_rfc9309", "evaluated", "use_rules",
    "http_200_use_rules", "application_choice",
    "design/engine-profiles.md#bing-policy"
  )
  set(
    "status_other_2xx", "google", "evaluated", "use_rules",
    "http_2xx_use_rules", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_other_2xx", "yandex", "evaluated", "allow_all",
    "non_200_allow_all", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_206", "google", "evaluated", "use_rules",
    "partial_policy_use_rules", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_206", "yandex", "evaluated", "allow_all",
    "non_200_allow_all", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_4xx", c("rfc9309", "assumed_rfc9309"), "evaluated",
    "allow_all", "http_4xx_allow_all", "application_choice",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_4xx", c("google", "yandex"), "evaluated", "allow_all",
    "http_4xx_allow_all", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_429", c("rfc9309", "assumed_rfc9309"), "evaluated",
    "allow_all", "http_429_allow_all", "application_choice",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_429", "yandex", "evaluated", "allow_all",
    "non_200_allow_all", "documented",
    "design/engine-profiles.md#status-policy"
  )
  # Google's page, changed 2 December 2026: a 429 is read as a 5xx (#139).
  set(
    "status_429", "google", "context_required", NA,
    "crawler_lifecycle_context_required", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_5xx", c("google", "rfc9309"), "context_required", NA,
    "crawler_lifecycle_context_required", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_5xx", "assumed_rfc9309", "context_required", NA,
    "crawler_lifecycle_context_required", "application_choice",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "status_5xx", "yandex", "evaluated", "allow_all",
    "non_200_allow_all", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "transport", c("google", "rfc9309"), "context_required", NA,
    "crawler_lifecycle_context_required", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "transport", "assumed_rfc9309", "context_required", NA,
    "crawler_lifecycle_context_required", "application_choice",
    "design/engine-profiles.md#status-policy"
  )
  # Two failures the transport cells don't fit under every ruleset (#139). A
  # TLS failure is a network error to RFC 9309, but Google's page names DNS
  # and networking issues only, so its cell is inferred. Our own limits
  # (acquire_cause_table()) say nothing of what a crawler would have read, so
  # no source documents that cell. yandex and bing keep the gap for both.
  set(
    "tls_failure", "google", "context_required", NA,
    "crawler_lifecycle_context_required", "inferred",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "tls_failure", "rfc9309", "context_required", NA,
    "crawler_lifecycle_context_required", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "tls_failure", "assumed_rfc9309", "context_required", NA,
    "crawler_lifecycle_context_required", "application_choice",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "client_limit", c("google", "rfc9309", "assumed_rfc9309"),
    "context_required", NA, "crawler_lifecycle_context_required",
    "application_choice", "design/engine-profiles.md#status-policy"
  )
  # An address-class refusal under `safety_level = "crawler"` reads as the
  # engine reads an unreachable file: the transport cells (ADR 0001 section 3,
  # ROBO-jqwukcog). yandex and bing keep the documentation_gap default.
  set(
    "unreachable_local", c("google", "rfc9309"), "context_required", NA,
    "crawler_lifecycle_context_required", "documented",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "unreachable_local", "assumed_rfc9309", "context_required", NA,
    "crawler_lifecycle_context_required", "application_choice",
    "design/engine-profiles.md#status-policy"
  )
  set(
    "redirect_over_budget", c("rfc9309", "assumed_rfc9309"),
    "evaluated", "allow_all", "redirect_over_budget_allow_all",
    "application_choice", "design/engine-profiles.md#redirect-handling"
  )
  set(
    "redirect_over_budget", "google", "evaluated", "allow_all",
    "redirect_over_budget_as_404", "documented",
    "design/engine-profiles.md#redirect-handling"
  )
  # A chain with more redirects than the engine follows, wherever the fetch
  # stopped: read as an over-budget chain, except under bing. Bingbot follows
  # ten and then crawled the host as if it had no robots.txt, on four dates
  # (design/crawler-fetch-probes.md, #125). Its `redirect_over_budget` keeps
  # the gap: a fetch that stopped short of ten does not show what lies there.
  set(
    "redirect_past_engine_limit", c("rfc9309", "assumed_rfc9309"),
    "evaluated", "allow_all", "redirect_over_budget_allow_all",
    "application_choice", "design/engine-profiles.md#redirect-handling"
  )
  set(
    "redirect_past_engine_limit", "google", "evaluated", "allow_all",
    "redirect_over_budget_as_404", "documented",
    "design/engine-profiles.md#redirect-handling"
  )
  set(
    "redirect_past_engine_limit", "bing", "evaluated", "allow_all",
    "redirect_past_limit_allow_all", "observed",
    "design/engine-profiles.md#redirect-handling"
  )
  # A Location with an empty authority (`https:///host/x`): Googlebot did not
  # follow it and crawled the host, a probe of 2026-12-11. Bing did not
  # follow it either, but whether it then crawls is pending, and Yandex had
  # not read the file; they, rfc9309 and assumed_rfc9309 keep the gap.
  set(
    "redirect_empty_authority", "google", "evaluated", "allow_all",
    "redirect_empty_authority_allow_all", "observed",
    "design/sitemap-url-crawler-readings.md#empty-authority-redirect"
  )
  acc$table
}

#' Inspect the versioned engine-aware robots contract
#'
#' Lists the identifiers, the allowed values, what each matcher can do and what
#' each ruleset does with a server's answer, for [robots_evaluate_text_v1()] and
#' [robots_evaluate_url_v1()]. It fetches and matches nothing.
#'
#' @return A named list of class `robots_engine_contract_v1`:
#' * `contract_id`, `schema_revision`: the contract and its revision, a date
#'   with
#'   a number. A program that keeps results can store it with them: results of
#'   another revision can have other columns, values or answers.
#' * `policy_revisions`, `matcher_revisions`, `matcher_availability`: the
#'   version of each ruleset and matcher, and whether this installation has it.
#' * `matcher_capability`: for each matcher, which crawler names it takes
#'   (`token_policy`, `note`) and the rule a name must follow
#'   (`product_token_grammar`, always `"rfc9309_identifier"`: one or more ASCII
#'   letters, `_` or `-`). Besides these:
#'     * `supported_profiles`, for Yandex and Bing: the crawlers whose choice of
#'       a group was observed. Any other name gets a generic rule.
#'     * `crawler_tokens`, for Google: the crawlers whose choice of a group the
#'       `google` ruleset takes from Google's documentation.
#'     * `variant_points`, for RFC 9309: each point that the RFC leaves open or
#'       only recommends (`id`, `clause`, `keyword`), the `readings` that differ
#'       there, those of them that follow every SHOULD (`readings_in_r`), and
#'       the one that the matcher takes (`p`).
#' * `matcher_identity`: for the Yandex and the Bing matcher, the library, its
#'   source commit and its profiles; for Yandex also the test corpus and the
#'   evidence snapshot, for Bing also the checksum of the release manifest.
#' * `robots_policy_rulesets`, `matcher_backends`, `safety_levels`,
#'   `url_normalizations`, `url_steps`: the values that the arguments take. The
#'   default of `url_normalization` comes first, and `url_steps` (experimental)
#'   are in the order in which they run.
#' * `readers`: what each value of `reader` stands for:
#'     * `readers`: one row per reader, with its ruleset, matcher, default and
#'       measured crawler name, URL steps, size limit and whose limit that is,
#'       the service that was tested (`surface`), and whether it takes
#'       `catch_all = TRUE`. Over the limit of `"claude"`, 500,000 bytes, every
#'       URL of the host is disallowed. Under the `yandex` ruleset, a fetched
#'       file over the limit is ignored, and a text that you supply is read in
#'       full. For the others, the file is read up to their limit.
#'     * `group_selection`: for each reader and crawler name, and for all other
#'       names together, whose group is used (`matcher_token`, such as
#'       `OAI-SearchBot` for ChatGPT-User), the parent name, how the group is
#'       chosen, on what evidence, from which source and when that was seen.
#'     * `behaviors`: for `"chatgpt"`, `"claude"` and `"gemini"`, what the real
#'       fetcher was seen to do, whether the reader does it too (`modeled`), how
#'       well it is known (`evidence_tier`), the `source`, the dates
#'       (`measured`) and a `note`. A source that starts with
#'       `agent-view-research:` is a file in our own notes on the tests, which
#'       are not public.
#'     * `evidence_tiers`: `observed` (seen in server logs or in many tests),
#'       `inferred` (deduced from which pages were fetched) and `unmeasured`
#'       (not modeled, never guessed).
#'     * `group_selection_provenances`: the values that
#'       `group_selection_provenance` takes in results. `inferred` means there
#'       that no test covered the case that decided the row.
#' * `policy_table`: what each ruleset does with each kind of answer from a
#'   server, one row per `category` and `ruleset`, with what that rests on
#'   (`policy_provenance`) and where it is written down (`policy_source`).
#' * `redirect_limits`: how many redirects the engine of each ruleset, and each
#'   AI reader, is taken to follow (`redirects_followed`, `NA` for no maximum),
#'   with its
#'   `provenance` and `source`.
#' * `sibling_versions`: the versions of related packages that this contract
#'   works with.
#'
#' Sources that start with `design/` are files in the source repository,
#' <https://gitlab.com/bart-turczynski/robotstxtr>.
#' @examples
#' # A plain offline accessor: it opens no socket and matches nothing.
#' contract <- robots_engine_contract_v1()
#' contract$contract_id
#' contract$schema_revision
#'
#' # Which matcher backends this installation can actually run.
#' contract$matcher_availability
#'
#' # The token/semantics boundary each backend is authoritative for.
#' contract$matcher_capability$yandex$token_policy
#'
#' # The recorded crawlers of a bounded backend, and how each one selects a
#' # group. `YandexBot` (alias `Yandex`) falls back to `User-agent: *`;
#' # `YandexAdditionalBot` never does, so the two are not interchangeable.
#' contract$matcher_capability$yandex$supported_profiles
#'
#' # The Google crawler tokens the google ruleset follows: a parent token's
#' # group before `*`, or `*` ignored.
#' contract$matcher_capability$google$crawler_tokens[
#'   c("crawler_token", "parent_token", "group_selection")
#' ]
#'
#' # The readers, the group each reader's tokens select, and the evidence
#' # each AI user agent behavior rests on.
#' contract$readers$readers[c("reader", "matcher_backend", "url_steps")]
#' contract$readers$group_selection[
#'   c("reader", "robots_product_token", "matcher_token", "group_selection",
#'     "group_selection_provenance")
#' ]
#' behaviors <- contract$readers$behaviors
#' behaviors[behaviors$reader == "claude",
#'           c("behavior", "modeled", "evidence_tier")]
#'
#' # Status policy is a lookup keyed by acquisition category and ruleset:
#' # how each ruleset treats a 4xx response to the robots.txt request.
#' policy <- contract$policy_table
#' policy[
#'   policy$category == "status_4xx",
#'   c("ruleset", "policy_status", "policy_action", "policy_provenance")
#' ]
#' @export
robots_engine_contract_v1 <- function() {
  matcher_registry <- validated_matcher_registry_v1()
  structure(
    list(
      contract_id = engine_contract_id_v1(),
      schema_revision = engine_schema_revision_v1(),
      policy_revisions = engine_policy_revisions_v1(),
      matcher_revisions = matcher_registry_field_v1(
        matcher_registry, "revision"
      ),
      matcher_availability = matcher_registry_field_v1(
        matcher_registry, "availability"
      ),
      matcher_capability = validated_backend_capability_v1(),
      matcher_identity = list(
        yandex = yandex_matcher_identity_v1(),
        bing = bing_matcher_identity_v1()
      ),
      robots_policy_rulesets = engine_rulesets_v1(),
      matcher_backends = engine_matchers_v1(),
      safety_levels = engine_safety_levels_v1(),
      url_normalizations = engine_url_normalizations_v1(),
      url_steps = engine_url_steps_v1(),
      readers = engine_readers_v1(),
      policy_table = engine_policy_table_v1(),
      redirect_limits = engine_redirect_limits_v1(),
      sibling_versions = c(
        sitemapr = ">= 0.0.0.9000, < 0.2.0",
        `sitemap-validator` = ">= 1.0.0, < 2.0.0"
      )
    ),
    class = "robots_engine_contract_v1"
  )
}

#' Inspect the engine-aware robots contract, version 2
#'
#' Has everything in [robots_engine_contract_v1()], at the same
#' `schema_revision`, under a `contract_id` of its own, and adds
#' `matcher_status_set`. It fetches and matches nothing.
#'
#' @return A named list of class `robots_engine_contract_v2`, with the parts
#'   that [robots_engine_contract_v1()] describes and `matcher_status_set`, the
#'   eight values that `matcher_status` can take in results.
#' @examples
#' v2 <- robots_engine_contract_v2()
#' v1 <- robots_engine_contract_v1()
#'
#' # v2 publishes its own contract id; the schema revision is shared.
#' c(v1 = v1$contract_id, v2 = v2$contract_id)
#' c(v1 = v1$schema_revision, v2 = v2$schema_revision)
#'
#' # The component v2 adds is the full eight-member matcher-status set.
#' setdiff(names(v2), names(v1))
#' v2$matcher_status_set
#'
#' # Everything else is read from the same shared matcher registry, so the
#' # Bing identity and backend availability agree across both accessors.
#' v2$matcher_identity$bing$contract_id
#' identical(v2$matcher_availability, v1$matcher_availability)
#' @seealso [robots_engine_contract_v1()]
#' @export
robots_engine_contract_v2 <- function() {
  matcher_registry <- validated_matcher_registry_v1()
  structure(
    list(
      contract_id = engine_contract_id_v2(),
      schema_revision = engine_schema_revision_v2(),
      matcher_status_set = engine_matcher_status_set_v2(),
      policy_revisions = engine_policy_revisions_v1(),
      matcher_revisions = matcher_registry_field_v1(
        matcher_registry, "revision"
      ),
      matcher_availability = matcher_registry_field_v1(
        matcher_registry, "availability"
      ),
      matcher_capability = validated_backend_capability_v1(),
      matcher_identity = list(
        yandex = yandex_matcher_identity_v1(),
        bing = bing_matcher_identity_v1()
      ),
      robots_policy_rulesets = engine_rulesets_v1(),
      matcher_backends = engine_matchers_v1(),
      safety_levels = engine_safety_levels_v1(),
      url_normalizations = engine_url_normalizations_v1(),
      url_steps = engine_url_steps_v1(),
      readers = engine_readers_v1(),
      policy_table = engine_policy_table_v1(),
      redirect_limits = engine_redirect_limits_v1(),
      sibling_versions = c(
        sitemapr = ">= 0.0.0.9000, < 0.2.0",
        `sitemap-validator` = ">= 1.0.0, < 2.0.0"
      )
    ),
    class = "robots_engine_contract_v2"
  )
}

expand_engine_argument_v1 <- function(x, n, argument, choices) {
  if (!is.character(x)) {
    robots_abort(
      sprintf("`%s` must be a character vector.", argument),
      paste0("robotstxtr_invalid_", argument)
    )
  }
  x <- bare_strings(x)
  if (length(x) == 1L) {
    x <- rep(x, length.out = n)
  } else if (length(x) != n) {
    robots_abort(
      sprintf(
        "`%s` must be length 1 or length(url) (%d); got length %d.",
        argument, n, length(x)
      ),
      "robotstxtr_length_mismatch"
    )
  }
  invalid <- is.na(x) | !nzchar(x) | !x %in% choices
  if (any(invalid)) {
    robots_abort(
      sprintf(
        "`%s` must contain only: %s.",
        argument, toString(choices)
      ),
      paste0("robotstxtr_invalid_", argument)
    )
  }
  x
}

expand_product_token_v1 <- function(token, n) {
  if (!is.character(token)) {
    robots_abort(
      "`robots_product_token` must be a character vector.",
      "robotstxtr_invalid_robots_product_token_type"
    )
  }
  token <- bytes_as_utf8_v1(bare_strings(token))
  if (length(token) == 1L) {
    return(rep(token, length.out = n))
  }
  if (length(token) == n) {
    return(token)
  }
  robots_abort(
    sprintf(
      paste0(
        "`robots_product_token` must be length 1 or length(url) (%d); ",
        "got length %d."
      ),
      n, length(token)
    ),
    "robotstxtr_length_mismatch"
  )
}

# The RFC 9309 identifier rule (section 2.2.1, ROBO-mtmkpwuf) as a
# PCRE class. The patterns run with `useBytes = TRUE`, so a latin1-marked or
# invalid UTF-8 token is read byte by byte, with no warning, and a byte
# outside ASCII never matches.
product_token_class_v1 <- function() {
  "[A-Za-z_-]"
}

# The backends whose capability entry publishes `product_token_grammar`:
# every backend since ROBO-bqfdoimn. The facades screen the token on these.
product_token_grammar_backends_v1 <- function() {
  capability <- engine_backend_capability_v1()
  names(capability)[vapply(capability, function(entry) {
    !is.null(entry$product_token_grammar)
  }, logical(1L))]
}

# TRUE where `token` is one or more grammar bytes and nothing else. `\z`,
# not `$`, so a trailing line feed is not read as the end.
product_token_in_grammar_v1 <- function(token) {
  pattern <- paste0("\\A", product_token_class_v1(), "+\\z")
  grepl(pattern, token, perl = TRUE, useBytes = TRUE)
}

# The facades' token screen, one vectorized pass: a token is valid when it
# is non-empty and, on a backend that publishes the grammar, inside it.
product_token_valid_v1 <- function(token, backend) {
  screened <- backend %in% product_token_grammar_backends_v1()
  !is.na(token) & nzchar(token) &
    (!screened | product_token_in_grammar_v1(token))
}

# The input-stage message for a refused token row. An NA or empty token is
# "missing or empty". Any other refused token is not an RFC 9309
# `identifier`: the message names its leading run of identifier bytes, when
# there is one, as a
# hint only, since a prefix need not name the intended crawler. The token
# itself is never echoed: it may be invalid UTF-8 or latin1, and
# `robots_product_token` already carries it.
product_token_error_message_v1 <- function(token) {
  out <- rep("Robots product token is missing or empty.", length(token))
  present <- !is.na(token) & nzchar(token)
  hint <- sub(
    paste0("(?s)\\A(", product_token_class_v1(), "*).*\\z"), "\\1",
    token[present], perl = TRUE, useBytes = TRUE
  )
  hint_text <- ifelse(
    nzchar(hint),
    paste0(
      " Its leading valid part is \"", hint, "\", offered, not applied: ",
      "pass it only if it names the intended crawler."
    ),
    ""
  )
  out[present] <- paste0(
    "Robots product token is not an RFC 9309 identifier (section 2.2.1: ",
    "ASCII letters, `_` and `-` only): a crawler's own product token must ",
    "be one, and `*` names no crawler. It is the robots.txt `User-agent:` ",
    "group token, not the HTTP `User-Agent` string.",
    hint_text
  )
  out
}

# A set `safety_block_reason` is tested first. Under `safety_level =
# "crawler"` an address-class code means `unreachable_local`: not dialed, as
# no public crawler could reach the address either; any other code, and every
# code under "strict", means `safety_refused` (ADR 0001 section 3,
# ROBO-jqwukcog).
source_evidence_status_v1 <- function(result, safety_level) {
  reason <- result$safety_block_reason
  if (!is.na(reason)) {
    if (identical(safety_level, "crawler") &&
          reason %in% acquire_address_class_reasons()) {
      return("unreachable_local")
    }
    return("safety_refused")
  }
  if (result$termination_reason %in% c("deadline", "ceiling") ||
        identical(result$fetch_outcome, "body_too_large")) {
    return("incomplete")
  }
  terminal <- result$terminal_redirect_reason
  if (identical(terminal, "over_budget")) {
    return("redirect_over_budget")
  }
  if (terminal %in% c("no_location", "loop", "empty_authority")) {
    return("http_protocol_error")
  }
  switch(
    result$fetch_outcome,
    partial_response = "partial",
    fetched = "usable_body",
    timeout = ,
    tls_error = ,
    network_error = "transport_fail",
    bodiless_evidence_status_v1(result$http_status)
  )
}

# The evidence status of a response that left no body to read.
bodiless_evidence_status_v1 <- function(status) {
  if (http_status_within_v1(status, 100L, 199L)) {
    "http_protocol_error"
  } else if (http_status_within_v1(status, 400L, 599L)) {
    "http_status"
  } else {
    "not_applicable"
  }
}

# The evidence schema: one zero-row frame that owns the column names, types and
# order (#58). It is also the evidence of a call with no source. The two
# builders below, one for fetched and one for supplied sources, name every
# value themselves, a typed NA where a field does not apply, and
# check_evidence_v1() holds their frames to this one.
evidence_prototype_v1 <- local({
  out <- data.frame(
    source_id = character(),
    source_kind = character(),
    requested_url = character(),
    effective_url = character(),
    redirect_count = integer(),
    terminal_redirect_reason = character(),
    final_http_status = integer(),
    location_header = character(),
    body_present = logical(),
    observed_bytes = integer(),
    stored_bytes = integer(),
    body_truncated = logical(),
    transport_error_kind = character(),
    safety_block_reason = character(),
    termination_reason = character(),
    evidence_status = character(),
    http_user_agent = character(),
    acquisition_timeout_seconds = numeric(),
    acquisition_connect_timeout_seconds = numeric(),
    acquisition_max_bytes = integer(),
    redirect_limit = integer(),
    safety_level = character(),
    https_downgrade_guard = logical(),
    legacy_fetch_outcome = character(),
    legacy_http_status = integer(),
    error_stage = character(),
    error_class = character(),
    error_message = character(),
    stringsAsFactors = FALSE
  )
  out$fetch_allow_ranges <- list()
  out$redirect_hops <- list()
  out$body <- list()
  out
})

empty_evidence_v1 <- function() {
  evidence_prototype_v1
}

# A builder's frame, held to the schema: every column once, none extra, each
# of the schema's type and as long as the frame. Returned in the schema's
# order. An omitted column is an error, never filled in. The byte counts may
# be doubles for a supplied body past the integer range, whose length() is one.
check_evidence_v1 <- function(out) {
  invalid <- function(detail) {
    robots_abort(
      paste("The evidence does not match its schema:", detail),
      "robotstxtr_evidence_invariant"
    )
  }
  columns <- names(evidence_prototype_v1)
  if (!is.data.frame(out)) {
    invalid("it is not a data frame.")
  }
  if (length(out) != length(columns) || !setequal(names(out), columns)) {
    invalid("a column is missing, duplicated or unknown.")
  }
  type <- vapply(out, typeof, character(1L))[columns]
  for (column in c("observed_bytes", "stored_bytes")) {
    bytes <- out[[column]]
    if (is.double(bytes) && any(bytes > .Machine$integer.max, na.rm = TRUE)) {
      type[[column]] <- "integer"
    }
  }
  if (!identical(type, vapply(evidence_prototype_v1, typeof, character(1L)))) {
    invalid("a column has the wrong type.")
  }
  if (any(lengths(out) != nrow(out))) {
    invalid("a column has the wrong length.")
  }
  if (identical(names(out), columns)) out else out[columns]
}

# The settings of a row with no fetch of its own: a typed NA for each, and no
# range reopened.
no_fetch_settings_v1 <- function() {
  list(
    timeout = NA_real_, max_bytes = NA_integer_,
    fetch_user_agent = NA_character_, safety_level = NA_character_,
    fetch_allow_ranges = character(), redirect_limit = NA_integer_,
    connect_timeout = NA_real_
  )
}

# The evidence of fetched sources: acquire_robots() results under the call's
# fetch settings (R/fetch-settings.R), or no_fetch_settings_v1() for a stored
# capture.
source_results_to_evidence_v1 <- function(results, source_ids, requested_url,
                                          settings) {
  n <- length(results)
  if (n == 0L) {
    return(empty_evidence_v1())
  }
  safety_level <- settings[["safety_level"]]
  out <- data.frame(
    source_id = source_ids,
    source_kind = rep("fetched", n),
    requested_url = requested_url,
    effective_url = vapply(results, `[[`, character(1L), "effective_url"),
    redirect_count = vapply(results, `[[`, integer(1L), "redirect_count"),
    terminal_redirect_reason = vapply(
      results, `[[`, character(1L), "terminal_redirect_reason"
    ),
    final_http_status = vapply(
      results, `[[`, integer(1L), "final_http_status"
    ),
    location_header = vapply(results, `[[`, character(1L), "location_header"),
    body_present = vapply(results, function(x) !is.null(x$body), logical(1L)),
    observed_bytes = vapply(results, `[[`, integer(1L), "observed_bytes"),
    stored_bytes = vapply(results, `[[`, integer(1L), "stored_bytes"),
    body_truncated = vapply(results, `[[`, logical(1L), "body_truncated"),
    transport_error_kind = vapply(
      results, `[[`, character(1L), "transport_error_kind"
    ),
    safety_block_reason = vapply(
      results, `[[`, character(1L), "safety_block_reason"
    ),
    termination_reason = vapply(
      results, `[[`, character(1L), "termination_reason"
    ),
    evidence_status = vapply(
      results, source_evidence_status_v1, character(1L),
      safety_level = safety_level
    ),
    http_user_agent = rep(settings[["fetch_user_agent"]], n),
    acquisition_timeout_seconds = rep(settings[["timeout"]], n),
    acquisition_connect_timeout_seconds = rep(
      settings[["connect_timeout"]], n
    ),
    acquisition_max_bytes = rep(settings[["max_bytes"]], n),
    redirect_limit = rep(settings[["redirect_limit"]], n),
    safety_level = rep(safety_level, n),
    https_downgrade_guard = rep(safety_level == "strict", n),
    legacy_fetch_outcome = vapply(
      results, `[[`, character(1L), "fetch_outcome"
    ),
    legacy_http_status = vapply(results, `[[`, integer(1L), "http_status"),
    error_stage = vapply(results, `[[`, character(1L), "error_stage"),
    error_class = vapply(results, `[[`, character(1L), "error_class"),
    error_message = vapply(results, `[[`, character(1L), "error_message"),
    stringsAsFactors = FALSE
  )
  # The ranges the caller listed, as passed (ROBO-bamcjvwn).
  out$fetch_allow_ranges <- rep(
    list(unname(settings[["fetch_allow_ranges"]])), n
  )
  out$redirect_hops <- lapply(results, `[[`, "redirect_hops")
  out$body <- lapply(results, `[[`, "body")
  check_evidence_v1(out)
}

# The URL robots_evaluate_url_v1() keys each row's origin from: the WHATWG
# serialization the matcher reads when the rows are read the "whatwg" way
# (url_normalization, or url_steps equal to that reading), else the URL as
# given. The mode is chosen as evaluate_rows_v1() chooses it, an agent
# reader's own steps included, which are never the "whatwg" reading. A URL
# the WHATWG serializer refuses is evaluated as given, so it keeps its own
# string here too.
url_origin_input_v1 <- function(url, url_normalization, url_steps, reader) {
  mode <- if (isTRUE(reader %in% agent_preset_ids_v1())) {
    reader
  } else {
    url_normalization
  }
  # As preprocess_matcher_url_v1() picks the reading, without its other work.
  if (!is.null(url_steps) &&
        !identical(url_steps, url_steps_default_v1(mode))) {
    mode <- url_steps_reading_v1(url_steps)
  }
  if (!identical(mode, "whatwg")) {
    return(url)
  }
  whatwg_matcher_urls_v1(url_native_as_utf8_v1(url))$url
}

# The evidence of the one body a caller supplied: no fetch took place.
supplied_evidence_v1 <- function(raw_body, source_id) {
  out <- data.frame(
    source_id = source_id,
    source_kind = "supplied",
    requested_url = NA_character_,
    effective_url = NA_character_,
    redirect_count = 0L,
    terminal_redirect_reason = "none",
    final_http_status = NA_integer_,
    location_header = NA_character_,
    body_present = TRUE,
    observed_bytes = length(raw_body),
    stored_bytes = length(raw_body),
    body_truncated = FALSE,
    transport_error_kind = NA_character_,
    safety_block_reason = NA_character_,
    termination_reason = "none",
    evidence_status = "usable_body",
    http_user_agent = NA_character_,
    acquisition_timeout_seconds = NA_real_,
    acquisition_connect_timeout_seconds = NA_real_,
    acquisition_max_bytes = NA_integer_,
    redirect_limit = NA_integer_,
    safety_level = NA_character_,
    https_downgrade_guard = NA,
    legacy_fetch_outcome = "supplied",
    legacy_http_status = NA_integer_,
    error_stage = NA_character_,
    error_class = NA_character_,
    error_message = NA_character_,
    stringsAsFactors = FALSE
  )
  out$fetch_allow_ranges <- list(NA_character_)
  out$redirect_hops <- list(list())
  out$body <- list(raw_body)
  check_evidence_v1(out)
}

policy_result_v1 <- function(status, action, reason, provenance, source) {
  list(
    policy_status = status,
    policy_action = action,
    policy_reason = reason,
    policy_provenance = provenance,
    policy_source = source
  )
}

# The policy of one cell of the policy table.
policy_table_result_v1 <- function(policy_table, category, ruleset) {
  row <- policy_table[
    policy_table$category == category & policy_table$ruleset == ruleset,
    , drop = FALSE
  ]
  policy_result_v1(
    row$policy_status[[1L]], row$policy_action[[1L]],
    row$policy_reason[[1L]], row$policy_provenance[[1L]],
    row$policy_source[[1L]]
  )
}

# The policy-table category of a final HTTP status. 206 is not reached here:
# its evidence status is `partial`. A 1xx or a status outside 100-599 is a
# protocol error. robots_validate_url() uses it too (ROBO-ybzbxfml).
http_status_category_v1 <- function(status) {
  if (length(status) == 1L) {
    status <- suppressWarnings(as.integer(status))
  }
  if (identical(status, 200L)) {
    "status_200"
  } else if (http_status_within_v1(status, 200L, 299L)) {
    "status_other_2xx"
  } else if (identical(status, 429L)) {
    "status_429"
  } else if (http_status_within_v1(status, 400L, 499L)) {
    "status_4xx"
  } else if (http_status_within_v1(status, 500L, 599L)) {
    "status_5xx"
  } else {
    "protocol_error"
  }
}

# Whether a status is known and lies from `from` to `to`.
http_status_within_v1 <- function(status, from, to) {
  !is.na(status) && status >= from && status <= to
}

# Whether `ruleset` reads a 2xx cut at `max_bytes` despite its `incomplete`
# evidence (ADR 0001 section 5: the cut is an L0 fact, the ruleset decides
# what it means). Yandex ignores a file over 500 KB, which robotstxtr reads
# as 512,000 bytes (ROBO-wjgpdpcv); a cut that proves the file over that
# line (yandex_over_line_v1(): a ceiling cut of 512,000 bytes or more, any
# other cut only past 512,000) goes on to the policy table and the yandex
# size branch (ROBO-arrtietl, ROBO-cikvvnrg).
# Google parses the first 512,000 bytes; a cut that stored at least that
# many holds the whole window, so it goes on to the policy table and is
# matched on its complete lines inside the window (ROBO-ptibdnvy). That
# reading is the google matcher's, so it needs `matcher_backend` "google":
# another backend would match the cut prefix on its own terms. The yandex
# reading resolves allow_all with no matcher, so it needs no backend.
# The rfc9309 matcher reads the first 512,000 bytes under its reading `p`
# (design/rfc9309-matcher.md section 4.3, D30), so the rfc9309 ruleset with
# the rfc9309 backend reads such a cut in the same way, and the evaluator
# forces that row's basis to `choice`, since the bytes past the cut are
# unknown. A body_too_large row is not cut (`body_truncated` FALSE) and
# stays incomplete. A cut that holds the bing matcher's whole window
# (bing_body_window(), #238) goes on to the bing ruleset's table too, where a
# fetched 2xx is a documentation gap at any length: more bytes would give no
# answer, so the row must not say that they are what is missing.
# assumed_rfc9309 keeps a cut incomplete, as do yandex short of its line,
# google, rfc9309 or bing below 512,000 stored bytes, and those three with any
# other backend.
ceiling_cut_readable_v1 <- function(evidence, ruleset,
                                    matcher_backend = NA_character_) {
  if (!isTRUE(evidence$body_truncated)) {
    return(FALSE)
  }
  if (identical(ruleset, "yandex")) {
    return(yandex_over_line_v1(evidence))
  }
  if (identical(ruleset, "google") && identical(matcher_backend, "google")) {
    return(evidence$stored_bytes >= 512000L)
  }
  if (identical(ruleset, "rfc9309") && identical(matcher_backend, "rfc9309")) {
    return(evidence$stored_bytes >= rfc9309_parse_limit_v1())
  }
  if (identical(ruleset, "bing") && identical(matcher_backend, "bing")) {
    return(evidence$stored_bytes >= bing_body_limit_v1())
  }
  FALSE
}

# The policy a redirect chain settles by itself, whatever it ended in, or
# NULL (redirect_reach_v1()). Past the engine's own limit it never saw that
# end, so the row is the ruleset's `redirect_past_engine_limit` cell, also
# when the fetch itself stops there. A chain a `redirect_limit` under five cut
# short says nothing of an engine that follows five. When the fetch ran out
# while the engine could go on ("fetch_exhausted"), the cell is
# `redirect_over_budget`, by its evidence status.
redirect_policy_v1 <- function(evidence, ruleset, policy_table, reader) {
  reach <- redirect_reach_v1(
    redirect_count = evidence$redirect_count,
    terminal_redirect_reason = evidence$terminal_redirect_reason,
    ruleset = ruleset, reader = reader
  )
  if (identical(reach, "cut_short")) {
    return(policy_result_v1(
      "not_evaluated", NA_character_, "redirect_limit_below_five",
      "application_choice", "design/engine-profiles.md#redirect-handling"
    ))
  }
  if (identical(reach, "past_engine_limit")) {
    return(policy_table_result_v1(
      policy_table, "redirect_past_engine_limit", ruleset
    ))
  }
  NULL
}

# The policy-table category of a fetch that failed before a response could be
# read, from its `error_class`: a TLS failure, a limit or check of our own, or
# any other failure of the network.
transport_category_v1 <- function(error_class) {
  if (identical(error_class, "robots_tls_error")) {
    "tls_failure"
  } else if (identical(error_class, "robots_client_limit")) {
    "client_limit"
  } else {
    "transport"
  }
}

# The policy-table category of fetched evidence.
policy_category_v1 <- function(evidence) {
  status <- evidence$evidence_status
  if (identical(status, "transport_fail")) {
    transport_category_v1(evidence$error_class)
  } else if (identical(status, "unreachable_local")) {
    "unreachable_local"
  } else if (identical(status, "redirect_over_budget")) {
    "redirect_over_budget"
  } else if (identical(evidence$terminal_redirect_reason, "empty_authority")) {
    # A malformed redirect too (http_protocol_error), but one an engine was
    # observed to read: a category of its own.
    "redirect_empty_authority"
  } else if (identical(status, "http_protocol_error")) {
    "protocol_error"
  } else if (identical(status, "partial")) {
    "status_206"
  } else {
    http_status_category_v1(evidence$final_http_status)
  }
}

# The policy the evidence settles by itself, before any policy table is read,
# or NULL. `reader` is the reader of the call, or NULL. Under `claude` a body
# over the Claude API's refusal limit is `disallow_all` before the incomplete
# and supplied returns (claude_size_refused_v1()): robotstxtr chooses to
# model an observed agent behavior, so the provenance is
# application_choice, and the evidence tier sits in the reader's behaviors.
evidence_policy_v1 <- function(evidence, ruleset, matcher_backend, reader) {
  evidence_status <- evidence$evidence_status
  neutral <- function(status, action, reason) {
    policy_result_v1(
      status, action, reason,
      "application_choice", "design/engine-profiles.md#neutral-fetch"
    )
  }
  if (identical(evidence_status, "safety_refused")) {
    return(neutral("not_evaluated", NA_character_, "safety_refused"))
  }
  observed <- agent_observed_status_policy_v1(evidence, reader)
  if (!is.null(observed)) {
    return(observed)
  }
  if (claude_size_refused_v1(evidence, reader)) {
    policy_result_v1(
      "evaluated", "disallow_all", "claude_file_over_500000_bytes",
      "application_choice", agent_preset_policy_source_v1()
    )
  } else if (identical(evidence_status, "incomplete") &&
               !ceiling_cut_readable_v1(evidence, ruleset, matcher_backend)) {
    neutral("not_evaluated", NA_character_, "incomplete_evidence")
  } else if (identical(evidence_status, "not_applicable")) {
    neutral("not_evaluated", NA_character_, "evidence_not_applicable")
  } else if (evidence$source_kind %in% c("supplied", "local")) {
    neutral("evaluated", "use_rules", "supplied_body_use_rules")
  }
}

# The policy of one row: what its redirect chain settles, then what its
# evidence does, then the ruleset's cell for it.
resolve_policy_v1 <- function(evidence, ruleset, policy_table,
                              matcher_backend = NA_character_,
                              reader = NULL) {
  policy <- redirect_policy_v1(evidence, ruleset, policy_table, reader)
  if (is.null(policy)) {
    policy <- evidence_policy_v1(evidence, ruleset, matcher_backend, reader)
  }
  if (!is.null(policy)) {
    return(policy)
  }
  policy <- policy_table_result_v1(
    policy_table, policy_category_v1(evidence), ruleset
  )
  # Yandex's "500 KB", read as 512,000 bytes (500 KiB), the line its tester
  # showed (ROBO-wjgpdpcv): a file over it is allow_all. A ceiling cut that
  # stored 512,000 bytes holds a file of at least 512,001, so it is over the
  # line too; a body of exactly 512,000 bytes not cut reads its rules.
  # Another cut proves the file over the line only when it stored more than
  # 512,000 bytes, so at 512,000 it stays incomplete. A fetch makes only
  # ceiling cuts (acquire_final_result()). Every cut short of the line has
  # already returned incomplete_evidence above (ceiling_cut_readable_v1()),
  # so a cut that reaches here is over it (ROBO-cikvvnrg). That holds
  # because every producer pairs body_truncated with evidence_status
  # "incomplete" (source_evidence_status_v1()); hand-built evidence that
  # marks a cut "usable_body" would skip that gate.
  if (identical(ruleset, "yandex") &&
        identical(policy$policy_action, "use_rules") &&
        yandex_over_line_v1(evidence)) {
    return(policy_result_v1(
      "evaluated", "allow_all", "yandex_file_over_512000_bytes",
      "documented", "design/engine-profiles.md#policy-matcher-limits"
    ))
  }
  policy
}

# Whether the file is provably over the yandex line of 512,000 bytes: it
# stored more, or a ceiling cut (claude_ceiling_cut_v1()) stored 512,000 or
# more, so the file has at least one byte more.
yandex_over_line_v1 <- function(evidence) {
  stored <- evidence$stored_bytes
  isTRUE(stored > 512000L) ||
    (claude_ceiling_cut_v1(evidence) && isTRUE(stored >= 512000L))
}

# Google's matcher reads the lines inside its window (google_body_window()).
# `matcher_input_bytes` counts the bytes fed to the matcher;
# `matcher_body_truncated` says the body exceeded the window.
#
# `crawler_profile` is one row of google_crawler_profiles_v1() (ROBO-fbbmvbob):
# with a parent token, the parent's group decides when no group names the
# token; with `ignore_global`, `*` never decides. NULL is no profile. The
# matcher runs each token on its own parse. `group_token` records which
# token's group decided: the caller's token, the parent token, "*" when no
# specific group was seen, or NA for a `*`-ignoring crawler with no group.
match_google_v1 <- function(body, url, product_token, crawler_profile = NULL) {
  parent <- crawler_profile$parent_token
  parent <- if (is.null(parent) || is.na(parent)) "" else parent
  ignore_global <- isTRUE(crawler_profile$ignore_global)
  matcher_body <- google_body_window(body)
  truncated <- length(matcher_body) < length(body)
  body_string <- matcher_string_v1(matcher_body)
  native <- robotstxtr_crawler_row_(
    body_string, url_native_as_utf8_v1(url), product_token, parent,
    ignore_global
  )
  allowed <- native$allowed
  line <- native$matching_line
  group_token <- google_group_token_v1(native$group, product_token, parent)
  matched_line <- if (line > 0L) line else NA_integer_
  matched_rule_type <- if (!allowed) {
    "disallow"
  } else if (line > 0L) {
    "allow"
  } else {
    "none"
  }
  matched_rule_value <- NA_character_
  if (line > 0L) {
    lookup <- collect_directive_lookup(body_string)
    matched <- match(line, lookup$line)
    if (is.na(matched)) {
      robots_abort(
        sprintf("matched line %d has no collected directive.", line),
        "robotstxtr_missing_collected_line"
      )
    }
    matched_rule_type <- lookup$type[[matched]]
    matched_rule_value <- lookup$value[[matched]]
    if (identical(matched_rule_value, "")) {
      matched_line <- NA_integer_
      matched_rule_type <- "none"
      matched_rule_value <- NA_character_
    }
  }
  reason <- if (!allowed) {
    "rule_disallow"
  } else if (!is.na(matched_line)) {
    "rule_allow"
  } else {
    "default_allow"
  }
  list(
    url_decision = if (allowed) "allow" else "disallow",
    reason = reason,
    matched_line = matched_line,
    matched_rule_type = matched_rule_type,
    matched_rule_value = matched_rule_value,
    matcher_input_bytes = length(matcher_body),
    matcher_body_truncated = truncated,
    group_token = group_token
  )
}

# The native group kind (src/matcher_binding.cpp, GroupKind) as `group_token`:
# 1 the caller's token, 2 the parent token, 3 "*", 0 NA. Vectorized.
google_group_token_v1 <- function(group, product_tokens, parents) {
  out <- rep(NA_character_, length(group))
  own <- group == 1L
  out[own] <- rep_len(product_tokens, length(group))[own]
  parent <- group == 2L
  out[parent] <- rep_len(parents, length(group))[parent]
  out[group == 3L] <- "*"
  out
}

# The selection tier the bing and yandex cores report from
# `Policy::PrepareToken` and `Policy::MatcherFor` (`named`, `wildcard`,
# `none`; NA on a row the core did not evaluate) as `group_token`
# (ROBO-bqfdoimn): the caller's token
# where groups naming it decided, as google_group_token_v1() reads the own
# group, `"*"` where the `*` groups decided, NA otherwise. The named tier
# keeps the caller's spelling even where the group's value is wider: under
# `bingbot` a `bingbot/2.0` group (Bing's B2 boundary) and under `YandexBot`
# a `Yandex` group (the prefix rule) both give the caller's token.
# Vectorized.
selection_group_token_v1 <- function(tier, product_tokens) {
  out <- rep(NA_character_, length(tier))
  named <- !is.na(tier) & tier == "named"
  out[named] <- rep_len(as.character(product_tokens), length(tier))[named]
  out[!is.na(tier) & tier == "wildcard"] <- "*"
  out
}

# Rows with no crawler profile: no parent token, `*` read as usual.
google_no_crawler_profiles_v1 <- function(n) {
  google_crawler_profiles_v1(rep(NA_character_, n), rep(FALSE, n))
}

# A decision frame from a row matcher: `row_match(body, url, product_token)`
# returns one row's fields as a list, called on each row in order. Every row
# is `evaluated` with no error; `matched_rule_value_raw` is NULL on every row.
# With `crawler_profiles` (one row per input row), each row's profile is
# passed as the fourth argument and the frame begins with the rows'
# `group_token`, where the Google adapter's frame carries it.
row_matcher_frame_v1 <- function(row_match, bodies, urls, product_tokens,
                                 crawler_profiles = NULL) {
  n <- length(bodies)
  rows <- lapply(seq_len(n), function(k) {
    if (is.null(crawler_profiles)) {
      return(row_match(bodies[[k]], urls[[k]], product_tokens[[k]]))
    }
    row_match(
      bodies[[k]], urls[[k]], product_tokens[[k]],
      as.list(crawler_profiles[k, , drop = FALSE])
    )
  })
  field <- function(name, type) vapply(rows, `[[`, type, name)
  out <- data.frame(
    matcher_status = rep("evaluated", n),
    url_decision = field("url_decision", character(1L)),
    reason = field("reason", character(1L)),
    matched_line = field("matched_line", integer(1L)),
    matched_rule_type = field("matched_rule_type", character(1L)),
    matched_rule_value = field("matched_rule_value", character(1L)),
    matcher_input_bytes = field("matcher_input_bytes", integer(1L)),
    matcher_body_truncated = field("matcher_body_truncated", logical(1L)),
    error_stage = rep(NA_character_, n),
    error_class = rep(NA_character_, n),
    error_message = rep(NA_character_, n),
    stringsAsFactors = FALSE
  )
  if (!is.null(crawler_profiles)) {
    out <- cbind(
      data.frame(
        group_token = field("group_token", character(1L)),
        stringsAsFactors = FALSE
      ),
      out
    )
  }
  out$matched_rule_value_raw <- vector("list", n)
  out
}

# The Google matcher adapter. Its matcher parses each distinct body once (the
# line collector reads each body with a matched row once more), through the
# shared batch module (R/matcher-batch-v1.R) like the Yandex and Bing
# adapters; its extractor, native batch and status mapping live in
# R/google-batch-v1.R (ROBO-iooslxvj). Each distinct body is cut to Google's
# 512,000-byte window there, and each row keeps its body's
# `matcher_body_truncated`. Row for row it gives what match_google_v1(), the
# reference row matcher, gives. A batch holding a row the row matcher refuses
# goes to the row matcher, so the same row fails first
# (google_batch_refused_v1()). Google rows carry no raw rule value yet
# (`matched_rule_value_raw` NULL).
#
# `crawler_profiles` is optional (ROBO-fbbmvbob): one row of
# google_crawler_profiles_v1() per input row, which evaluate_rows_v1() passes
# because this adapter's formals name it; NULL means no profile on any row.
# The frame's first column is `group_token`, carried as the batch module's
# one native column; the evaluator copies it into the results.
match_google_batch_v1 <- function(bodies, urls, product_tokens,
                                  crawler_profiles = NULL) {
  n <- length(bodies)
  if (is.null(crawler_profiles)) {
    crawler_profiles <- google_no_crawler_profiles_v1(n)
  }
  if (is.list(bodies) && n > 0L &&
        google_batch_refused_v1(bodies, urls, product_tokens)) {
    return(row_matcher_frame_v1(
      match_google_v1, bodies, rep(urls, length.out = n),
      rep(product_tokens, length.out = n), crawler_profiles
    ))
  }
  run_batch_matcher_v1(
    bodies, urls, product_tokens,
    bodies_class = "robotstxtr_invalid_google_bodies",
    extract_target = google_request_target_v1,
    native_eval = function(bodies, body_index, product_tokens, targets) {
      google_evaluate_batch_v1(
        bodies, body_index, product_tokens, targets,
        crawler_profiles = crawler_profiles
      )
    },
    map_status = google_map_native_v1,
    native_columns = "group_token"
  )
}

# The frozen identity of the vendored robotstxtyandex payload. These six fields
# single-source the Yandex matcher revision and the separately inspectable
# library/payload/profile/corpus/evidence/profile-source metadata published on
# the contract accessor. They MUST byte-equal the corresponding
# inst/vendor/robotstxtyandex/MANIFEST.dcf fields; the composed MatcherRevision
# below byte-equals that manifest's MatcherRevision field.
yandex_matcher_identity_v1 <- function() {
  list(
    library_version = "0.6.0",
    payload_commit = "a3599b02aede046ccb73ab7c28dc074ccc510def",
    profile_id = "yandex-0.4.0",
    accepted_corpus_revision = "d2a7221856e920c2e7a5f4c8f3c351de63a01d98",
    evidence_snapshot = paste0(
      "1273056693f01011f7d051f2101fb4e9",
      "d63a0e406b5852ba596f246e755955e7"
    ),
    profile_source_revision = "d2a7221856e920c2e7a5f4c8f3c351de63a01d98"
  )
}

# Compose the frozen Yandex identity into the serialized MatcherRevision string.
# The format is fixed by design/robotstxtyandex-integration-v1-spec.md (kept by
# design/robotstxtyandex-integration-v4-spec.md) and MUST byte-equal
# inst/vendor/robotstxtyandex/MANIFEST.dcf's MatcherRevision field.
yandex_matcher_revision_v1 <- function() {
  id <- yandex_matcher_identity_v1()
  paste0(
    "robotstxtyandex/", id$library_version,
    "+payload.", id$payload_commit,
    ";profile=", id$profile_id,
    ";corpus=", id$accepted_corpus_revision,
    ";evidence=", id$evidence_snapshot,
    ";profile-source=", id$profile_source_revision
  )
}

# The frozen identity of the vendored robotstxtbing 0.6.0 payload (BI-V2-PIN /
# BI-V2-IDENTITY, re-pinned by design/robotstxtbing-integration-v7-spec.md).
# These eight fields single-source the Bing matcher revision and the separately
# inspectable identity metadata published on the contract accessor. They MUST
# byte-equal the corresponding inst/vendor/robotstxtbing/MANIFEST.dcf fields;
# the seven contract_info() fields reconcile against the compiled ground truth
# bing_native_contract_info(), and the composed MatcherRevision below
# byte-equals the manifest's MatcherRevision. `payload_commit` is the
# owner-approved pin: the annotated tag object for tag 0.6.0 (the value the
# manifest's MatcherRevision embeds), not its target commit.
bing_matcher_identity_v1 <- function() {
  list(
    library_version = "0.6.0",
    payload_commit = "6d3c40f11257231bc2e3048283d767226c22f7cb",
    contract_id = "robotstxtbing-v2",
    contract_revision = "0.6.0",
    parser_revision = "0.6.0",
    bingbot_profile_revision = "bingbot-2027-01-01.1",
    adidxbot_profile_revision = "adidxbot-2027-01-01.1",
    release_manifest_sha256 = paste0(
      "c97a4c84a0d1ac39271adfdbd2b04fc8",
      "3757f816b06a8406d7d3bc424fd3a4ff"
    )
  )
}

# Compose the frozen Bing identity into the serialized MatcherRevision string.
# The format is fixed by design/robotstxtbing-integration-v2-spec.md SS14 (kept
# by design/robotstxtbing-integration-v7-spec.md) and MUST byte-equal the
# MatcherRevision field in inst/vendor/robotstxtbing/MANIFEST.dcf.
bing_matcher_revision_v1 <- function() {
  id <- bing_matcher_identity_v1()
  paste0(
    "robotstxtbing/", id$library_version,
    "+payload.", id$payload_commit,
    ";contract=", id$contract_id,
    ";contract-rev=", id$contract_revision,
    ";parser=", id$parser_revision,
    ";bingbot=", id$bingbot_profile_revision,
    ";adidxbot=", id$adidxbot_profile_revision,
    ";manifest=", id$release_manifest_sha256
  )
}

# The matcher registry: one entry per backend, its exact revision, its
# availability and, when available, its matcher adapter. Every adapter has
# the one batch interface `callable(bodies, urls, product_tokens)` and
# returns a decision frame (matcher_decision_columns_v1()); evaluate_rows_v1()
# dispatches on the entry alone, never on a backend's name. An adapter whose
# formals also name `crawler_profiles` (Google's, ROBO-fbbmvbob) receives the
# per-row crawler profiles too; that is read from the callable, not the name.
engine_matcher_registry_v1 <- function() {
  list(
    google = list(
      revision = paste0(
        "google-robotstxt-",
        "22b355ff855419e6a3ff8ff09c0ad7fdb17116f9"
      ),
      availability = "available",
      callable = match_google_batch_v1
    ),
    yandex = list(
      revision = yandex_matcher_revision_v1(),
      availability = "available",
      callable = match_yandex_v1
    ),
    rfc9309 = list(
      revision = rfc9309_matcher_revision_v1(),
      availability = "available",
      callable = match_rfc9309_v1
    ),
    bing = list(
      revision = bing_matcher_revision_v1(),
      availability = "available",
      callable = match_bing_v1
    )
  )
}

matcher_registry_abort_v1 <- function(detail) {
  robots_abort(
    sprintf("Matcher registry invariant failed: %s", detail),
    "robotstxtr_matcher_registry_invariant"
  )
}

validate_matcher_registry_v1 <- function(registry) {
  expected_backends <- engine_matchers_v1()
  if (!is.list(registry) ||
        !identical(names(registry), expected_backends)) {
    matcher_registry_abort_v1(sprintf(
      "registry names must be exactly: %s.", toString(expected_backends)
    ))
  }
  for (backend in expected_backends) {
    validate_registry_entry_v1(registry[[backend]], backend)
  }
  registry
}

# One backend's entry: its fields, a revision, an availability state, and a
# callable and a revision that agree with that state.
validate_registry_entry_v1 <- function(entry, backend) {
  if (!is.list(entry) ||
        !identical(names(entry), c("revision", "availability", "callable"))) {
    matcher_registry_abort_v1(sprintf(
      "backend `%s` must define revision, availability, and callable.",
      backend
    ))
  }
  if (!is_nonempty_string(entry$revision)) {
    matcher_registry_abort_v1(sprintf(
      "backend `%s` must have one non-empty revision.", backend
    ))
  }
  availability <- entry$availability
  if (!is_one_string(availability) ||
        !availability %in% c("available", "capability_unavailable")) {
    matcher_registry_abort_v1(sprintf(
      "backend `%s` has an invalid availability state.", backend
    ))
  }

  unavailable <- identical(availability, "capability_unavailable")
  registered <- is.function(entry$callable)
  if (identical(availability, "available") && !registered) {
    matcher_registry_abort_v1(sprintf(
      "available backend `%s` must have a registered callable.", backend
    ))
  }
  if (unavailable && registered) {
    matcher_registry_abort_v1(sprintf(
      "unavailable backend `%s` must not have a registered callable.",
      backend
    ))
  }
  if (identical(entry$revision, "capability-unavailable-v1") != unavailable) {
    matcher_registry_abort_v1(sprintf(
      "backend `%s` revision and availability disagree.", backend
    ))
  }
  invisible(entry)
}

validated_matcher_registry_v1 <- function() {
  validate_matcher_registry_v1(engine_matcher_registry_v1())
}

matcher_registry_field_v1 <- function(registry, field) {
  vapply(registry, `[[`, character(1L), field)
}

# The decision frame: the columns every matcher adapter returns, one row per
# input row, in input order. `matched_rule_value_raw` is a list column (raw
# bytes, raw(0) or NULL per row). An adapter may add columns (`native_*`) or
# attributes (`n_parse_calls`); the evaluator ignores them.
matcher_decision_columns_v1 <- function() {
  c(
    "matcher_status", "url_decision", "reason", "matched_line",
    "matched_rule_type", "matched_rule_value", "matcher_input_bytes",
    "matcher_body_truncated", "error_stage", "error_class", "error_message",
    "matched_rule_value_raw"
  )
}

matcher_output_abort_v1 <- function(backend, detail) {
  robots_abort(
    sprintf("Matcher adapter `%s` broke its output contract: %s", backend,
            detail),
    "robotstxtr_matcher_output_invariant"
  )
}

# Fail-closed guard on an adapter's decision frame, like
# validate_matcher_status_v2(): a frame with the wrong row count or without
# a required column is an internal invariant violation, never a row outcome.
# Returns the frame unchanged on success.
check_matcher_output_v1 <- function(output, n, backend) {
  if (!is.data.frame(output)) {
    matcher_output_abort_v1(backend, "it returned no data frame.")
  }
  if (nrow(output) != n) {
    matcher_output_abort_v1(backend, sprintf(
      "%d row(s) for %d input row(s).", nrow(output), n
    ))
  }
  missing <- setdiff(matcher_decision_columns_v1(), names(output))
  if (length(missing) > 0L) {
    matcher_output_abort_v1(backend, sprintf(
      "missing column(s): %s.", toString(missing)
    ))
  }
  if (!is.list(output$matched_rule_value_raw)) {
    matcher_output_abort_v1(
      backend, "`matched_rule_value_raw` is not a list column."
    )
  }
  output
}

# Run one backend's adapter over its rows and check what comes back. An
# adapter reports every per-row outcome as a row; it aborts only on an
# internal invariant violation, and that abort is not caught here.
#
# `crawler_profiles` (ROBO-fbbmvbob) goes only to a callable whose formals
# name it: the decision is the entry's, never the backend name's, and a
# three-argument adapter (Yandex, Bing, a test fake) is called as before.
dispatch_matcher_v1 <- function(registry, backend, bodies, urls,
                                product_tokens, crawler_profiles = NULL) {
  entry <- registry[[backend]]
  if (!is.list(entry) || !identical(entry$availability, "available") ||
        !is.function(entry$callable)) {
    robots_abort(
      sprintf("Matcher backend `%s` is unavailable or unregistered.", backend),
      "robotstxtr_matcher_backend_unavailable"
    )
  }
  # The cpp11 boundary would convert the URLs, but not every matcher has one:
  # rfc9309 read their bytes as they were (#124).
  urls <- url_as_boundary_v1(urls)
  output <- if (!is.null(crawler_profiles) &&
                  "crawler_profiles" %in% names(formals(entry$callable))) {
    entry$callable(
      bodies = bodies, urls = urls, product_tokens = product_tokens,
      crawler_profiles = crawler_profiles
    )
  } else {
    entry$callable(
      bodies = bodies, urls = urls, product_tokens = product_tokens
    )
  }
  check_matcher_output_v1(output, length(bodies), backend)
}

# `url_decision` for rows matched again with other URLs: one adapter call
# per backend, in row order, as the selected pass in evaluate_rows_v1().
decide_urls_v1 <- function(registry, backends, bodies, urls, product_tokens,
                           crawler_profiles) {
  out <- rep(NA_character_, length(urls))
  for (backend in unique(backends)) {
    picked <- backends == backend
    out[picked] <- dispatch_matcher_v1(
      registry, backend,
      bodies = bodies[picked], urls = urls[picked],
      product_tokens = product_tokens[picked],
      crawler_profiles = crawler_profiles[picked, , drop = FALSE]
    )$url_decision
  }
  out
}

# The size limit each ruleset states, its own reader's: Google's and Yandex's,
# the rfc9309 reader's window (ROBO-tcgppljp, D27) and Bing's observed one
# (#238). NA for assumed_rfc9309, which states none.
policy_limit_v1 <- function(ruleset) {
  table <- engine_reader_table_v1()
  table$body_limit_bytes[match(ruleset, table$reader)]
}

new_engine_decisions_v1 <- function(results, evidence) {
  structure(
    list(
      results = results,
      evidence = evidence,
      contract = robots_engine_contract_v1()
    ),
    class = "robots_engine_decisions_v1",
    contract_id = engine_contract_id_v1(),
    schema_revision = engine_schema_revision_v1(),
    package_version = as.character(getNamespaceVersion("robotstxtr"))
  )
}

# The result columns the policy and the matcher fill, one value per row, as a
# row refused as input keeps them: an invalid URL first, then a token outside
# the grammar.
settled_columns_v1 <- function(product_token, url_valid, token_valid) {
  n <- length(product_token)
  error_message <- rep("URL is missing, empty, malformed, or not HTTP(S).", n)
  # rep(), not ifelse(), here and below: a result with no rows keeps the
  # columns' types, where ifelse() would make them logical (#106).
  error_stage <- rep("origin", n)
  error_stage[url_valid] <- "input"
  error_class <- rep("robots_invalid_url", n)
  error_class[url_valid] <- "robots_invalid_product_token"
  # A valid row's message comes from its evidence; only a refused token row
  # needs one built here.
  token_refused <- url_valid & !token_valid
  error_message[token_refused] <- product_token_error_message_v1(
    product_token[token_refused]
  )
  list(
    evidence_status = rep("not_applicable", n),
    policy_status = rep("not_evaluated", n),
    policy_action = rep(NA_character_, n),
    policy_reason = rep("input_invalid", n),
    policy_provenance = rep("application_choice", n),
    policy_source = rep("design/engine-profiles.md#neutral-fetch", n),
    policy_note = rep(NA_character_, n),
    matcher_status = rep("not_evaluated", n),
    url_decision = rep(NA_character_, n),
    reason = rep("input_invalid", n),
    matched_line = rep(NA_integer_, n),
    matched_rule_type = rep("unknown", n),
    matched_rule_value = rep(NA_character_, n),
    matcher_input_bytes = rep(NA_integer_, n),
    matcher_body_truncated = rep(NA, n),
    error_stage = error_stage,
    error_class = error_class,
    error_message = error_message,
    matched_rule_value_raw = vector("list", n),
    group_token = rep(NA_character_, n),
    # The rfc9309 matcher's basis (ROBO-tcgppljp): NA on every row it did not
    # decide.
    rfc9309_basis = rep(NA_character_, n),
    rfc9309_basis_points = rep(NA_character_, n)
  )
}

# How a row ends that its policy settles before any matcher, as the columns
# of its outcome, or NULL for a row that needs one. `availability` is the
# row's matcher backend's.
settled_outcome_v1 <- function(policy, evidence_status, availability) {
  outcome <- function(reason, matcher_status = "not_evaluated",
                      url_decision = NA_character_,
                      matched_rule_type = "unknown") {
    list(reason = reason, matcher_status = matcher_status,
         url_decision = url_decision, matched_rule_type = matched_rule_type)
  }
  if (!identical(policy$policy_status, "evaluated")) {
    return(outcome(policy$policy_reason))
  }
  if (identical(policy$policy_action, "allow_all")) {
    return(outcome("policy_allow_all", "not_needed", "allow", "none"))
  }
  # A whole-host refusal (ROBO-osdvlmma): no rule is matched, so the row
  # carries no line, and `policy_note` says why every URL is disallowed.
  if (identical(policy$policy_action, "disallow_all")) {
    return(outcome("policy_disallow_all", "not_needed", "disallow", "none"))
  }
  if (identical(evidence_status, "partial")) {
    return(outcome("partial_evidence"))
  }
  if (!identical(availability, "available")) {
    return(outcome("matcher_capability_unavailable",
                   "capability_unavailable"))
  }
  NULL
}

# `columns` with what `groups` holds for each group of rows: a list of
# character values, all named alike, or NULL for a group whose rows keep their
# own. `rows` are the rows filled, `group` the group of each.
fill_columns_v1 <- function(columns, groups, rows, group) {
  filled <- which(lengths(groups) > 0L)
  at <- match(group, filled)
  rows <- rows[!is.na(at)]
  at <- at[!is.na(at)]
  for (column in if (length(filled) > 0L) names(groups[[filled[[1L]]]])) {
    columns[[column]][rows] <- vapply(
      groups[filled], `[[`, character(1L), column
    )[at]
  }
  columns
}

# The policy of each valid row, and what it settles. Returns `columns` with
# those rows filled, and for the rows left to a matcher (`needs_matcher`) the
# evidence row whose body they match (`source_of`), whether that body was cut
# at `max_bytes` (`body_cut`) and the bodies to read, one per evidence row
# (`readable_bodies`). `refused_sources` holds the sources Claude-User
# refuses whole, named by evidence row, valued by the size the warning gives.
# `evidence_rows` is one match() for every row: matching inside the loop is
# quadratic when each row has a source of its own (ROBO-wkxsizby). The loop
# runs once per group of rows with the same evidence row, ruleset and backend:
# nothing else decides a policy (#168).
settle_policies_v1 <- function(columns, valid, evidence, evidence_rows,
                               product_token, ruleset, matcher_backend,
                               matcher_availability, policy_table, reader,
                               agent) {
  n <- length(product_token)
  needs_matcher <- logical(n)
  source_of <- integer(n)
  body_cut <- rep(FALSE, n)
  readable_bodies <- vector("list", length(evidence$source_id))
  refused_sources <- character()
  refused_other <- FALSE
  keys <- paste(evidence_rows[valid], ruleset[valid], matcher_backend[valid])
  first <- valid[!duplicated(keys)]
  group <- match(keys, unique(keys))
  members <- split(valid, group)
  # Preallocated and set by index: growing them group by group is quadratic.
  policies <- vector("list", length(first))
  outcomes <- vector("list", length(first))
  refused <- vector("list", length(first)) # the evidence of a refused group
  for (g in seq_along(first)) {
    i <- first[[g]]
    evidence_index <- evidence_rows[[i]]
    ev <- lapply(evidence, function(column) column[[evidence_index]])
    policy <- resolve_policy_v1(
      ev, ruleset[[i]], policy_table, matcher_backend[[i]], reader
    )
    outcome <- settled_outcome_v1(
      policy, ev$evidence_status,
      matcher_availability[[matcher_backend[[i]]]]
    )
    policies[[g]] <- policy
    if (identical(policy$policy_reason, "claude_file_over_500000_bytes")) {
      refused[g] <- list(ev)
    }
    if (!is.null(outcome)) {
      outcomes[[g]] <- outcome
      next
    }
    # A cut body reaches here only under the google ruleset with the google
    # backend or the rfc9309 ruleset with the rfc9309 backend, once it
    # stored 512,000 bytes (ceiling_cut_readable_v1()). Its partial last line
    # is dropped before the window, so a cut of exactly 512,000 bytes is read
    # like a longer one; uncut bodies pass through unchanged (ROBO-ptibdnvy).
    # Each source's readable body is computed once, however many URLs share
    # it. Under `claude` each invalid UTF-8 sequence in it then reads as
    # U+FFFD (reader_body_v1(), ROBO-gjhhpmaf), so the matcher, its
    # `matcher_input_bytes` and the deciding-case parse of
    # reader_deciding_case_v1() all read the decoded bytes; the size refusal
    # above counted the stored ones.
    if (is.null(readable_bodies[[evidence_index]])) {
      readable_bodies[evidence_index] <- list(reader_body_v1(
        readable_body(ev$body, ev$body_truncated), agent
      ))
    }
    needs_matcher[members[[g]]] <- TRUE
    source_of[members[[g]]] <- evidence_index
    body_cut[members[[g]]] <- isTRUE(ev$body_truncated)
  }
  # A refused row's note names its own token, so these go row by row.
  policy_note <- columns$policy_note
  for (k in which(lengths(refused)[group] > 0L)) {
    i <- valid[[k]]
    ev <- refused[[group[[k]]]]
    policy_note[[i]] <- claude_refusal_note_v1(ev, product_token[[i]])
    refused_sources[[as.character(evidence_rows[[i]])]] <-
      claude_refusal_size_v1(ev)
    refused_other <- refused_other ||
      !claude_measured_token_v1(product_token[[i]])
  }
  columns$policy_note <- policy_note
  # Without a valid row the columns keep their own type too.
  if (length(valid) > 0L) {
    copied <- c("evidence_status", "error_stage", "error_class",
                "error_message")
    columns[copied] <- lapply(copied, function(column) {
      replace(columns[[column]], valid,
              evidence[[column]][evidence_rows[valid]])
    })
  }
  columns <- fill_columns_v1(columns, policies, valid, group)
  columns <- fill_columns_v1(columns, outcomes, valid, group)
  list(
    columns = columns, needs_matcher = needs_matcher, source_of = source_of,
    body_cut = body_cut, readable_bodies = readable_bodies,
    refused_sources = refused_sources, refused_other = refused_other
  )
}

# `columns` with the matcher's answers in `rows`: one adapter call per
# backend over all of its rows, in row order; the decision frame's row k
# scatters back to the backend's k-th row. Adapters whose matcher parses once
# per distinct body (google, yandex, bing; Google's line collector reads a
# body with a matched row once more) dedupe inside. Every other argument is
# parallel to `rows`.
match_rows_v1 <- function(columns, rows, matcher_registry, backends, bodies,
                          urls, product_tokens, crawler_profiles, body_cut) {
  for (backend in unique(backends)) {
    picked <- backends == backend
    decided <- dispatch_matcher_v1(
      matcher_registry, backend,
      bodies = bodies[picked], urls = urls[picked],
      product_tokens = product_tokens[picked],
      crawler_profiles = crawler_profiles[picked, , drop = FALSE]
    )
    # A cut of at least 512,000 bytes proves the file exceeded the window,
    # even when its complete lines fit inside it: each row's own cut joins
    # the adapter's flag.
    decided$matcher_body_truncated <- decided$matcher_body_truncated |
      body_cut[picked]
    # Adapters that do not report a group, or a basis, leave the column NA.
    filled <- intersect(
      c(matcher_decision_columns_v1(), "group_token", "rfc9309_basis",
        "rfc9309_basis_points"),
      names(decided)
    )
    for (column in filled) {
      columns[[column]][rows[picked]] <- decided[[column]]
    }
  }
  # The rfc9309 adapter never sees a cut (design/rfc9309-matcher.md 4.3):
  # the bytes past it are unknown, so a cut row it decided is `choice` with
  # `parse_limit` among its points.
  cut <- rows[body_cut & !is.na(columns$rfc9309_basis[rows])]
  columns$rfc9309_basis[cut] <- "choice"
  columns$rfc9309_basis_points[cut] <- rfc9309_with_parse_limit_v1(
    columns$rfc9309_basis_points[cut]
  )
  columns
}

# The second check of a reader that has one (`written_url`,
# agent_matcher_urls_v1(); #246): Claude-User refuses a URL if either the one
# with plain characters or the one with the escapes in its path as written is
# blocked. So a row of `rows` that the first allows is matched again on the
# second (`ask`, on some positions of `rows`), and where that one is blocked,
# it decides the row: its line and rule, its URL and its note. Where both are
# blocked the row keeps the first, the URL that Claude-User requests.
match_written_form_v1 <- function(columns, rows, preprocessed, ask) {
  again <- if (!is.null(preprocessed$written_url)) {
    which(!is.na(preprocessed$written_url[rows]) &
            columns$url_decision[rows] == "allow")
  }
  if (length(again) > 0L) {
    second <- ask(columns, again)
    at <- rows[again]
    at <- at[which(second$url_decision[at] == "disallow")]
    for (column in names(columns)) {
      columns[[column]][at] <- second[[column]][at]
    }
    preprocessed$matcher_url[at] <- preprocessed$written_url[at]
    preprocessed$note[at] <- preprocessed$written_note[at]
  }
  list(columns = columns, preprocessed = preprocessed)
}

# `matcher_registry` is internal: the public entry points never pass it, so
# it is the production registry, validated once per call. Tests pass a fake
# registry to swap matcher adapters.
evaluate_rows_v1 <- function(url, product_token, ruleset, matcher_backend,
                             source_id, evidence, url_valid, token_valid,
                             settings, url_normalization = "none",
                             matcher_registry = engine_matcher_registry_v1(),
                             reader = NULL, url_steps = NULL,
                             decision_only = FALSE, catch_all = FALSE) {
  n <- length(url)
  # Only the agent readers fix the URL steps, the status cells and the
  # matcher token; the engine readers read the call as it would be read
  # without them (design/reader-token-model.md section 2.4).
  agent <- if (isTRUE(reader %in% agent_preset_ids_v1())) reader
  # The URL each backend reads (ROBO-bnvdmdjr, ADR 0002); `url` stays the
  # input. Internal callers that pass no mode read the URL as given. An
  # agent reader reads it through its own URL steps (ROBO-uyfryhlz), and a
  # caller's `url_steps` replaces either list (ROBO-kcyfplaz).
  if (!is.null(agent)) {
    url_normalization <- agent
  }
  preprocessed <- preprocess_matcher_url_v1(
    bytes_as_utf8_v1(url), url_normalization, url_steps,
    decision_only = decision_only
  )
  policy_revisions <- engine_policy_revisions_v1()
  matcher_registry <- validate_matcher_registry_v1(matcher_registry)
  matcher_revisions <- matcher_registry_field_v1(
    matcher_registry, "revision"
  )
  matcher_availability <- matcher_registry_field_v1(
    matcher_registry, "availability"
  )
  policy_table <- engine_policy_table_v1()
  # The group each row selects, its tier, source and notes (ROBO-bqfdoimn).
  # Under an agent reader the matcher selects its group with the row's
  # matcher token and crawler profile (OAI-SearchBot for ChatGPT-User), not
  # the caller's token, which the results keep, and only the 2xx cells of
  # the google policy are read.
  selection <- reader_group_selection_v1(
    reader, product_token, ruleset, matcher_backend, url_valid & token_valid
  )
  matcher_token <- product_token
  if (!is.null(agent)) {
    matcher_token <- selection$matcher_token
    policy_table <- agent_preset_policy_table_v1(policy_table)
  }

  valid <- url_valid & token_valid
  if (catch_all) {
    selection$group_selection[valid] <- "wildcard_only"
  }
  settled <- settle_policies_v1(
    settled_columns_v1(product_token, url_valid, token_valid), which(valid),
    evidence, match(source_id, evidence$source_id), product_token, ruleset,
    matcher_backend, matcher_availability, policy_table, reader, agent
  )
  readable_bodies <- settled$readable_bodies
  source_of <- settled$source_of

  matcher_rows <- which(settled$needs_matcher)
  matcher_sources <- source_of[matcher_rows]
  row_backends <- matcher_backend[matcher_rows]
  if (catch_all) {
    matcher_token[matcher_rows] <- catch_all_tokens_v1(
      readable_bodies, matcher_sources
    )
  }
  # The crawler-token layer (ROBO-fbbmvbob): a row under the google ruleset
  # with the google backend follows Google's crawler tokens
  # (google_crawler_tokens_v1()); every other row gets no profile. The
  # profiles reach an adapter only through its formals (dispatch_matcher_v1()).
  crawler_profiles <- if (is.null(agent)) {
    google_crawler_profiles_v1(
      product_token[matcher_rows],
      google_crawler_layered_v1(ruleset[matcher_rows], row_backends)
    )
  } else {
    selection$profiles[matcher_rows, , drop = FALSE]
  }
  columns <- match_rows_v1(
    settled$columns, matcher_rows, matcher_registry, row_backends,
    bodies = readable_bodies[matcher_sources],
    urls = preprocessed$matcher_url[matcher_rows],
    product_tokens = matcher_token[matcher_rows],
    crawler_profiles = crawler_profiles,
    body_cut = settled$body_cut[matcher_rows]
  )
  written <- match_written_form_v1(
    columns, matcher_rows, preprocessed,
    ask = function(columns, at) {
      match_rows_v1(
        columns, matcher_rows[at], matcher_registry, row_backends[at],
        bodies = readable_bodies[matcher_sources[at]],
        urls = preprocessed$written_url[matcher_rows[at]],
        product_tokens = matcher_token[matcher_rows[at]],
        crawler_profiles = crawler_profiles[at, , drop = FALSE],
        body_cut = settled$body_cut[matcher_rows[at]]
      )
    }
  )
  columns <- written$columns
  preprocessed <- written$preprocessed

  # The disagreement flag (ROBO-bnvdmdjr, ADR 0002): a second pass reads the
  # other mode's target, only on matcher rows whose two targets differ.
  if (!decision_only) {
    disagreement <- url_disagreement_v1(
      preprocessed, matcher_rows, columns$url_decision,
      decide = function(rows, urls) {
        decide_urls_v1(
          matcher_registry, matcher_backend[rows],
          bodies = readable_bodies[source_of[rows]], urls = urls,
          product_tokens = matcher_token[rows],
          crawler_profiles = crawler_profiles[
            match(rows, matcher_rows), , drop = FALSE
          ]
        )
      }
    )
  }

  # Fail closed: no row may carry a matcher_status outside the published
  # engine-aware/v2 vocabulary, regardless of backend (BI-V2-SCHEMA).
  columns$matcher_status <- validate_matcher_status_v2(columns$matcher_status)
  # The measured token's tier follows the case that decided its row
  # (ROBO-wnctbqcu): Google's parse of the body the matcher read, its
  # `group_token` and its decision.
  selection <- reader_deciding_case_v1(
    selection, agent, product_token, matcher_rows,
    columns$url_decision, columns$group_token, readable_bodies[matcher_sources],
    matcher_sources
  )
  # Fail closed in the same way on the group selection tier (ROBO-bqfdoimn).
  selection$group_selection_provenance <-
    validate_group_selection_provenance_v1(
      selection$group_selection_provenance
    )

  # The ruleset's limit, or under an agent reader the reader's own: Google's
  # window for chatgpt, the refusal limit for claude.
  body_limit <- policy_limit_v1(ruleset)
  if (!is.null(agent)) {
    readers <- engine_reader_table_v1()
    body_limit <- rep(readers$body_limit_bytes[readers$reader == agent], n)
  }
  if (length(settled$refused_sources) > 0L) {
    warn_claude_host_refused_v1(settled$refused_sources, settled$refused_other)
  }

  results <- data.frame(
    input_id = seq_len(n),
    url = url,
    robots_product_token = product_token,
    robots_policy_ruleset = ruleset,
    policy_ruleset_revision = unname(policy_revisions[ruleset]),
    matcher_backend = matcher_backend,
    matcher_backend_revision = unname(matcher_revisions[matcher_backend]),
    matcher_availability = unname(matcher_availability[matcher_backend]),
    http_user_agent = rep(settings[["fetch_user_agent"]], length.out = n),
    acquisition_timeout_seconds = rep(settings[["timeout"]], length.out = n),
    acquisition_connect_timeout_seconds = rep(
      settings[["connect_timeout"]], length.out = n
    ),
    acquisition_max_bytes = rep(settings[["max_bytes"]], length.out = n),
    redirect_limit = rep(settings[["redirect_limit"]], length.out = n),
    # NA without a fetch, as its `safety_level` is.
    https_downgrade_guard = rep(
      settings[["safety_level"]] == "strict", length.out = n
    ),
    policy_body_limit_bytes = body_limit,
    source_id = source_id,
    evidence_status = columns$evidence_status,
    policy_status = columns$policy_status,
    policy_action = columns$policy_action,
    policy_reason = columns$policy_reason,
    policy_provenance = columns$policy_provenance,
    policy_source = columns$policy_source,
    # Set only on a claude whole-host refusal, in plain words
    # (ROBO-osdvlmma); NA on every other row.
    policy_note = columns$policy_note,
    matcher_status = columns$matcher_status,
    url_decision = columns$url_decision,
    reason = columns$reason,
    matched_line = columns$matched_line,
    matched_rule_type = columns$matched_rule_type,
    matched_rule_value = columns$matched_rule_value,
    matcher_input_bytes = columns$matcher_input_bytes,
    matcher_body_truncated = columns$matcher_body_truncated,
    error_stage = columns$error_stage,
    error_class = columns$error_class,
    error_message = columns$error_message,
    # Whose group decided a Google row (ROBO-fbbmvbob): the caller's token,
    # the crawler's parent token, "*", or NA (no adapter set it, or a
    # `*`-ignoring crawler with no group of its own).
    group_token = columns$group_token,
    # The reader of the call, NA without one, and the group selection the
    # (reader or backend, token) pair is assigned, with its evidence tier,
    # its source and the notes that apply (ROBO-bqfdoimn,
    # design/reader-token-model.md section 4.1); NA on an input-invalid row.
    # What was actually used is `group_token`; a measured token's tier
    # follows its deciding case (ROBO-wnctbqcu).
    reader = rep(if (is.null(reader)) NA_character_ else reader, n),
    group_selection = selection$group_selection,
    group_selection_provenance = selection$group_selection_provenance,
    group_selection_source = selection$group_selection_source,
    group_note = selection$group_note,
    # How firmly RFC 9309 settles an rfc9309 row's answer, and the variant
    # points that moved it (ROBO-tcgppljp, design/rfc9309-matcher.md
    # section 2); NA on every row the rfc9309 matcher did not decide.
    rfc9309_basis = columns$rfc9309_basis,
    rfc9309_basis_points = columns$rfc9309_basis_points,
    # The URL the matcher read and why it differs from `url`, if it does
    # (ROBO-bnvdmdjr, ADR 0002): `url` as given under "none".
    matcher_url = marked_as_given_v1(preprocessed$matcher_url, url),
    url_preprocessing_note = preprocessed$note,
    stringsAsFactors = FALSE
  )
  # A skipped comparison has no columns. FALSE would claim agreement.
  if (!decision_only) {
    results$preprocessing_disagreement <- disagreement$flag
    results$disagreement_clients <- disagreement$clients
  }
  # Public list column, unchanged since schema 2026-07-18.2: exactly one
  # element per row. Rows no adapter decided stay absent (NULL); adapter rows
  # carry what the adapter returned (raw bytes / raw(0) / NULL; NULL on every
  # Google row), so the present-empty raw(0) vs absent NULL distinction
  # survives verbatim.
  results$matched_rule_value_raw <- columns$matched_rule_value_raw
  results
}

#' Evaluate URLs against supplied robots.txt under an explicit engine profile
#'
#' Versioned, no-network entry point for the engine-aware v1 contract. The
#' robots status-policy ruleset and matcher backend are selected independently;
#' an unavailable backend produces `matcher_status = "capability_unavailable"`
#' rather than silently using Google's matcher.
#'
#' @details
#' [robots_evaluation_details] says how each backend chooses a group for a
#' crawler name, which names are refused, how a URL is read before matching,
#' what each `reader` stands for and what a file over the size limit does.
#'
#' @name robots_evaluate_text_v1
NULL

#' How the engine-aware functions reach a decision
#'
#' Details of [robots_evaluate_text_v1()] and [robots_evaluate_url_v1()], and
#' of the columns in their results.
#'
#' @section Crawler names and groups:
#' The `robots_product_token` is used ONLY for robots user-agent group
#' selection; it is never sent as an HTTP header. Each matcher backend is
#' authoritative only for its own vendor semantics: `google` for Google,
#' `yandex` for Yandex, `bing` for Bing, and RFC 9309 behavior only under the
#' `rfc9309` backend. The Google backend additionally accepts any valid Google
#' robots product token and returns Google parsing/matching semantics for it.
#' The Yandex and Bing backends decide their recorded vendor profiles
#' (`YandexBot`, with its alias `Yandex`, and `YandexAdditionalBot`;
#' `bingbot` and `adidxbot`) as the vendors were observed to select groups.
#' They decide any other token passing the grammar below too, by a generic
#' mode: the groups naming the token whole, else `*`, labeled
#' `group_selection = "exact_else_wildcard"` and provenance
#' `project_behavior`, not as the named crawler's behavior.
#' On both, `group_token` is the token as given
#' when a group names it, `"*"` when the `*` groups decided, and `NA` when
#' no group applies. This boundary is published as
#' `robots_engine_contract_v1()$matcher_capability`.
#' `YandexBot` and `Yandex` select the groups whose value is
#' the longest ASCII case-insensitive prefix of `YandexBot/3.0`, at least
#' `Yandex` long (`group_selection = "prefix_else_wildcard"`), and `bingbot`
#' also the groups naming `bingbot` followed by `/`, a space or `*`
#' (`"exact_or_suffix_else_wildcard"`). A dot or a digit
#' after the name counts too, for `bingbot` and for `adidxbot`
#' (`"exact_or_suffix_only"`, which never reads `*`).
#' `YandexAdditionalBot` selects the groups named `YandexAdditionalBot/1.0`,
#' else those named `YandexAdditional`, `YandexAdditional/`,
#' `YandexAdditional/1.0`, `YandexAdditionalBot`, `YandexAdditionalBot/`,
#' `YandexAdditionalBot/1` or `YandexAdditionalBot/1.`, in any ASCII case, and
#' never `*` (`"ranked_names_only"`).
#'
#' @section The RFC 9309 matcher:
#' The `rfc9309` backend has a matcher of this package's own
#' (`design/rfc9309-matcher.md`). It decides every row that reaches
#' matching, `allow` or `disallow`, under one reading of RFC 9309 that
#' follows every SHOULD and makes one documented choice wherever the RFC is
#' silent or gives a MAY. Two columns after `group_note` say how firmly the
#' RFC settles the answer: `rfc9309_basis` is `"required"` when every
#' permitted reading in the published model gives the same answer,
#' `"recommended"` when only a reading that departs from a SHOULD changes
#' it, and `"choice"` when a MAY or a silent point picks it; and
#' `rfc9309_basis_points` names the variant points that moved it (ids of
#' `matcher_capability$rfc9309$variant_points`, joined by `"; "`, `NA` when
#' `"required"`). A row whose basis would need more than 512 evaluations, or
#' too much work to match its rules under every reading, stops early: it is
#' `"choice"`, its points those found so far followed by the marker
#' `closure_limit`, and there `"choice"` means the stronger basis was not
#' established, not that readings disagree. The decision is never affected.
#' The work limit is for hostile files made to take long; it counts work,
#' not time, so a row gives the same answer on every machine.
#' `"required"` means invariance over that published model,
#' not a proof that every conforming implementation answers the same: the
#' RFC does not close the set of recoveries from malformed input. It speaks of
#' the readings this package knows, which
#' `matcher_capability$rfc9309$variant_points` lists. Section 4 of
#' `design/rfc9309-matcher.md` explains each one, and names those left out. A
#' later version can know more readings, and then call the same answer
#' `"choice"` or `"recommended"`. Both
#' columns are `NA` on every row the `rfc9309` matcher did not decide. The
#' target `/robots.txt` is allowed with `reason = "robots_txt_implicit_allow"`
#' (RFC 9309 section 2.2.2).
#'
#' @section Names that are refused:
#' On every backend, a row whose token is
#' not one or more ASCII letters, `_` or `-` (the `identifier` rule of
#' RFC 9309 section 2.2.1, published as
#' `matcher_capability$<backend>$product_token_grammar`) is refused under
#' every ruleset and every reader: `matcher_status = "not_evaluated"`,
#' `reason = "input_invalid"`, `error_stage = "input"` and
#' `error_class = "robots_invalid_product_token"`, one row each, with no
#' error raised. Google's matcher cuts each `User-agent` value in the file at
#' its first other character and compares the cut value with the token as
#' given, so such a token (`Googlebot/2.1`, a full HTTP `User-Agent` string,
#' a leading or trailing space, `*`, digits, a letter outside ASCII) could
#' never name a group and would silently read `User-agent: *`. RFC 9309's
#' `product-token` is `identifier / "*"`, but `*` names no crawler, so a
#' caller's token must be an `identifier`. The token is not trimmed or
#' rewritten: `error_message` names the leading valid part
#' (`Googlebot` for `Googlebot/2.1`) as a hint only.
#' [allowed_by_robots_text()] and [allowed_by_robots_url()] refuse no such
#' token: they match it as given.
#'
#' @section Google's crawlers:
#' Under the `google` ruleset with the `google` backend, the result is also a
#' crawler-aware layer above the matcher for the Google crawler tokens
#' published as `matcher_capability$google$crawler_tokens`. A crawler that
#' Google's common-crawlers page lists with a
#' parent token (`Googlebot-Image`, `Googlebot-Video`, `Googlebot-News`,
#' `Google-InspectionTool` and `Google-CloudVertexBot` list `Googlebot`;
#' `GoogleOther-Image` and `GoogleOther-Video` list `GoogleOther`) obeys the
#' groups naming its own token, else those naming its parent token, else
#' `*`; the two are never merged. `AdsBot-Google`, `AdsBot-Google-Mobile` and
#' `Mediapartners-Google` ignore `*`, so with no group of
#' their own they are allowed, with no line. The token is compared whole and
#' ASCII case-insensitively (`Googlebot-Image/1.0` is not listed). For these
#' tokens the result follows what Google documents for its crawlers; it is
#' read from Google's documentation, not observed from the crawlers. Under
#' every other ruleset, and for every other token, it is Google's matching
#' for the token, NOT a claim of compatibility with, or a prediction of, the
#' crawler the token names. The `group_token` column says whose group
#' decided a Google row: the token as given, its parent token, `"*"` when no
#' group names it (the `*` rules, if any), or `NA` for a `*`-ignoring
#' crawler with no group of its own. On the other backends it is the token
#' as given when a group names it, `"*"` when the `*` groups decided, and
#' `NA` when no group applies. It is `NA` on every row no matcher decided.
#' Under an agent reader (`"chatgpt"`, `"claude"` or
#' `"gemini"`) a recorded token's group is named as the contract spells its
#' matcher token (`"OAI-SearchBot"` for ChatGPT-User, `"Google-Extended"`
#' for GoogleAgent-URLContext, `"Claude-User"` for a caller's
#' `"claude-user"`), any other token's as given; see below.
#' [allowed_by_robots_text()] and [allowed_by_robots_url()] apply none of
#' this layer.
#'
#' @section Crawlers that ignore robots.txt:
#' Some crawlers ignore robots.txt, say their operators: always (`Slackbot`,
#' and `APIs-Google`, `Google-Safety`, `GoogleDocs` and others of Google's) or
#' generally (`Perplexity-User`, and Google's user-triggered fetchers, such as
#' `FeedFetcher-Google`, `Google-Agent` and `Google-Read-Aloud`). On the
#' `google` backend without an agent reader, a row for one of them is how
#' Google's matcher reads the file for that token, `*` included, not what the
#' crawler does: its `group_selection_provenance` is
#' `"application_choice"` and its `group_note` says so. The note also says
#' where an operator states that robots.txt may not always apply
#' (`Amzn-User`, `ChatGPT-User`, `Storebot-Google`) and that `Applebot`
#' follows a `Googlebot` group where the file has none of its own, another
#' `"application_choice"` row.
#'
#' @section What a Yandex row reports:
#' An evaluated Yandex row publishes `reason` as one of `default_allow`,
#' `rule_allow`, `rule_disallow`, or `effective_empty_disallow`; a non-evaluated
#' Yandex row reports `matcher_status = "not_evaluated"` with
#' `reason = "unsupported_product_token"`
#' (`error_class = "robots_unsupported_product_token"`; no token gets
#' there today, as one it would refuse is refused before) or
#' `reason = "invalid_request_target"`
#' (`error_class = "robots_invalid_request_target"`) at
#' `error_stage = "input"`. The
#' `matched_rule_value_raw` list column has one element per row (the exact bytes
#' of the rule that decided, `raw(0)` for an effective-empty Disallow, or `NULL`
#' for an absent
#' rule); it is populated for rows the Yandex, Bing and `rfc9309` matchers
#' evaluate, and `NULL` elsewhere. The
#' vendored-matcher identity is published as
#' `robots_engine_contract_v1()$matcher_identity$yandex`.
#'
#' @section Rules with an empty value:
#' A Google row reports no line for a rule with an empty value: when the
#' selected rule is an `Allow:` or `Disallow:` with nothing after the colon,
#' the row reports `url_decision = "allow"` with `reason = "default_allow"`,
#' `matched_rule_type = "none"`, `NA` `matched_line` and `matched_rule_value`,
#' and a `NULL` `matched_rule_value_raw`; the legacy functions report the
#' same decision source, type, line and value (`design/PRD.md` section 6.6,
#' "Match metadata rules"). When a Yandex row's selected rule is an empty
#' `Disallow`, it instead reports `effective_empty_disallow` with that line.
#'
#' @section How much of a file is read:
#' The Google backend reads the first 512,000 bytes of a body (Google's
#' documented 500 KiB limit) and matches their complete lines: a rule after
#' byte 512,000, or a line that byte splits, is not read. It looks one byte
#' past the window, so a line whose line break is byte 512,001 is kept. A
#' row over the window has `matcher_body_truncated = TRUE`, and
#' `matcher_input_bytes` counts the bytes matched (under `"claude"`, after
#' its replacement decoding, below). The `rfc9309` backend
#' reads the complete lines of the same 512,000 bytes but looks no further,
#' so a line whose line break is byte 512,001 is not read
#' (`design/rfc9309-matcher.md` section 4.3). The `bing` backend reads the
#' same lines as the Google one. Bing documents no limit: on one host, in
#' December 2026, Bingbot applied a rule that starts at byte 500,100 and none
#' that starts at byte 512,000 or later, so the exact byte is not known. That a
#' line cut there is not read is this package's choice.
#' [allowed_by_robots_text()]
#' has no window and reads the whole body; [allowed_by_robots_url()] reads
#' the complete lines of its `max_bytes` cut, 512,000 bytes by default
#' (`design/engine-profiles.md` section 7).
#'
#' @section How the URL is read:
#' `url_normalization` decides which
#' URL the matcher reads (`design/adr/0002-evaluator-url-preprocessing.md`).
#' Under `"rfc3986"`, the default, the URL is split the RFC 3986 way and
#' rebuilt as scheme, `//`, host and port, the path with its dot segments
#' removed (section 5.2.4), and the query: userinfo is left out, so that
#' Google's matcher doesn't read `https://u;v@host/x` from its `;`, and the
#' fragment is dropped. Only the literal segments `.` and `..` are removed; no
#' byte is
#' percent-encoded, decoded or case-folded, so `/%2e%2e/` is kept. A URL that
#' is not a valid RFC 3986 URI (a raw space, a byte outside ASCII, a
#' backslash, another character RFC 3986 excludes, or a `%` without two hex
#' digits) is still evaluated. A URL with no authority, such as `"/a/../b"`,
#' keeps the bytes before its first `/` and has its dot segments removed from
#' there on, unless that would start the path with `//` and so read as a
#' host (`"/a/..//h/x"`): then it is evaluated as given. Under `"none"` the
#' matcher reads the URL as given. The `url` column always holds
#' the input and `matcher_url` the URL the matcher read.
#' `url_preprocessing_note` is `NA` under `"none"`, and under `"rfc3986"`
#' when the input is a valid RFC 3986 URI with an authority and the
#' preprocessing changed nothing. Otherwise it says which of the faults
#' above it found, that the input has no authority, and which rule changed it
#' (or why its dot segments were left in place), joined by `"; "`. It is no
#' full check of the URI: it stays `NA` for `https://a.test/a?x[]=1` and
#' `https://a.test:x`, which are not valid either.
#' [allowed_by_robots_text()] and [allowed_by_robots_url()] read the URL as
#' given.
#'
#' `"whatwg"` reads the URL as the
#' WHATWG URL Standard serializes it (through `rurl::serialize_url()`),
#' which models browsers and Node `fetch`. It removes literal and encoded
#' dot segments (`/%2e%2e/` too) and, unlike `"rfc3986"`, changes the
#' encoding and host as that standard does (a space becomes `%20`, a byte
#' outside ASCII is percent-encoded, the host is put in lower case and a
#' default port dropped). Userinfo is left out and the fragment dropped, as
#' under `"rfc3986"`. The URL's bytes are read as UTF-8 whatever the
#' session's locale (a `"latin1"`-marked URL is converted from latin1). A
#' URL with no scheme, such as `"/a/../b"`, `"example.com/a/./b"` or
#' `"//h/a/../x"`, is split exactly as under `"rfc3986"`: only its path, when
#' that starts with `/`, is serialized (on the placeholder origin
#' `http://h.invalid`, with its query), and the serialized path and query
#' follow the same lead `"rfc3986"` keeps (`"/b"`, `"example.com/a/b"`,
#' `"//h/x"`). Any other scheme-less URL is read as under `"rfc3986"`, and
#' one whose serialized path would start with `//` after a lead with no
#' authority (`"/a/..//h/x"`) is evaluated as given. A URL it cannot parse is
#' evaluated as given, with the note
#' `not a valid WHATWG URL: evaluated as given`; a changed URL has the note
#' `WHATWG URL serialization changed the URL`, then `userinfo removed` or
#' `fragment dropped` where those apply. `"whatwg"` serializes a URL of any
#' length, and its cost grows faster than linearly on a long path with many
#' dot segments (in `rurl::serialize_url()`).
#'
#' @section Where the two URL readings disagree:
#' Under `"rfc3986"` and `"whatwg"`, `preprocessing_disagreement` compares
#' the URL the matcher reads under `"rfc3986"` with the one it reads under
#' `"whatwg"`, on the rows the matcher decided (`url_decision` not `NA`).
#' Under `"rfc3986"` the `"whatwg"` form is computed only for those rows;
#' under `"whatwg"` it is the URL the matcher reads, so it is computed for
#' every non-empty row. Under `"none"` the flag is never computed: a decided
#' row is `NA`, with `disagreement_clients`
#' `not compared under url_normalization = "none"`. It is `TRUE` when the two
#' differ and
#' are decided differently, or when `"whatwg"` cannot parse the URL, and
#' `FALSE` otherwise. Any other row (an `NA` or empty URL, an empty token,
#' `capability_unavailable`, a policy decision, a token or target the
#' backend refuses) is always `FALSE`, with `NA` `disagreement_clients`.
#' The second match runs only on rows whose two URLs differ in more than
#' the scheme or host case, a default port, an empty path against `/`, or
#' the fragment. `disagreement_clients` is `NA` when the flag is `FALSE`;
#' otherwise it gives each side's decision. When the two forms differ only
#' through encoded dot segments (`%2e`, `.%2e`, `%2e.` or `%2e%2e` as a
#' whole segment, either case), it also names the clients surveyed to
#' handle dot segments that way:
#' `dot segments as in: wget 1.25, curl/libcurl < 8.13.0` for `"rfc3986"`
#' and `dot segments as in: Chrome 157, Node 26 fetch, curl/libcurl >=
#' 8.13.0` for `"whatwg"`. When they differ only through raw bytes at or
#' above 0x80 in the path or the query, which `"whatwg"` escapes as
#' upper-case `%HH`, it names the clients surveyed on each side for each
#' component that holds such a byte: the path's `"rfc3986"` side says no
#' surveyed client sends raw bytes there and that curl and libcurl escape
#' them lower case, its `"whatwg"` side lists wget 1.25, Go 1.27, Java 21,
#' Node 26 fetch and Chrome 157; the query's `"rfc3986"` side lists
#' curl/libcurl and Go 1.27, its `"whatwg"` side wget 1.25, Java 21, Node 26
#' fetch and Chrome 157. A path with a literal `.` or `..` segment, which
#' Python, Go and Java send unchanged, or a path or query with a combining
#' mark, which Java sends in NFC, is never named this way. Other code points
#' NFC changes, such as Hangul conjoining jamo or U+212B, are still named,
#' with Java on the `"whatwg"` side. Otherwise it says the forms differ in
#' more than
#' dot segments and that no client survey covers this, or, when `"whatwg"`
#' cannot parse the URL, gives the `"rfc3986"` decision and says so. Under
#' `"rfc3986"`, a decided row
#' whose URL is longer than 2048 bytes is not compared: the `"whatwg"` form
#' is not computed, no second match runs, `preprocessing_disagreement` is
#' `NA` and `disagreement_clients` is
#' `not compared: URL longer than 2048 bytes`. Under `"whatwg"` every length
#' is compared.
#'
#' @section Readers:
#' `reader` names a parser together
#' with its policy cells (`design/reader-token-model.md`): `"google"`,
#' `"bing"`, `"yandex"` and `"rfc9309"` are those engines' own ruleset and
#' backend, reading `url_normalization` as given, and `"chatgpt"`,
#' `"claude"` and `"gemini"` are three measured AI user agents (below). A
#' reader fills the
#' ruleset and backend left out, and one given must agree with it (length
#' one or `length(url)`, compared ASCII case-insensitively), or the call
#' raises an error of class `robotstxtr_reader_conflict`; any other value
#' of `reader`, `NA` and the old `"chatgpt_user"` and `"claude_user"`
#' included, raises `robotstxtr_invalid_reader`. The engine readers need
#' `robots_product_token`, as a call without a reader does; a call without
#' a reader on a pair a reader matches returns that reader's rows, apart
#' from `reader`. Every reader takes any token that passes the grammar
#' above. Each row reports the group selection it is assigned, also when
#' its status cell never reaches the matcher, in five columns after
#' `group_token`: `reader` (`NA` without one); `group_selection`
#' (`"exact_else_wildcard"`, `"exact_only"`,
#' `"exact_else_parent_else_wildcard"`,
#' `"exact_or_suffix_else_wildcard"` for `bingbot`,
#' `"exact_or_suffix_only"` for `adidxbot`,
#' `"prefix_else_wildcard"` for `YandexBot` and `Yandex`,
#' `"ranked_names_only"` for `YandexAdditionalBot`, and
#' `"wildcard_only"` under `catch_all = TRUE`);
#' `group_selection_provenance`, one of
#' `robots_engine_contract_v1()$readers$group_selection_provenances`
#' (`documented`, `tester_observed`, `observed`, `assumed`,
#' `application_choice`, `project_behavior`, `inferred`);
#' `group_selection_source`;
#' and `group_note`, the notes that apply, joined by `"; "`. The three
#' selection columns and `group_note` are `NA` on an input-invalid row.
#' Every valid `rfc9309`-backend row
#' selects as RFC 9309 section 2.2.1 says: `"exact_else_wildcard"`,
#' `application_choice`, source
#' `"design/rfc9309-matcher.md#group-selection"`. A token Google's crawler
#' table lists keeps its mode under the `google` ruleset with the `google`
#' backend, and any other token on the google backend is Google's
#' documented own group, else `*` (`documented`). On `bing` and `yandex`
#' the recorded profiles keep their tester-observed mode, and any other
#' token is decided by the generic mode (`project_behavior`); `msnbot` on
#' the `bing` backend and a token starting with `yandex` on the `yandex`
#' backend carry a note on the
#' vendor tier this mode does not model. `group_token` keeps its meaning,
#' the group that decided. A
#' ChatGPT-User row under `"chatgpt"` or a Claude-User row under `"claude"`
#' that the matcher decided carries the tier of the case that decided it,
#' read from Google's parse of the body: `observed` where our live
#' tests covered that case, and `inferred` (Google's rule, with a note
#' saying what was measured) for `*` deciding
#' a Claude-User row beside a group naming another token, unless the file
#' has no `*` group and names only tokens whose groups were measured not to
#' bind it (`Claude-SearchBot`, `ClaudeBot`, `anthropic-ai`, `claude-web`,
#' `Claude`, `Anthropic`, `Claude-` and `OAI-SearchBot`), and ChatGPT-User
#' with no `OAI-SearchBot` group beside a group naming a token other than
#' ChatGPT-User, GPTBot, `ChatGPT`, `OpenAI` or `OAI`. Under `"gemini"` a
#' GoogleAgent-URLContext row is `inferred` where a
#' `Google-Extended` group decides beside a `*` group, where `*` decides
#' beside a group naming any token, or where no group applies beside a
#' group naming a token other than `GoogleAgent-URLContext`,
#' `Google-Agent`, `Google`, `OAI-SearchBot` and `Claude-User`. Every other
#' row keeps its pair's tier.
#' This `inferred` is not the `inferred` `evidence_tier` of the `behaviors`
#' table: that one labels a behavior deduced from verdicts, this one a row
#' whose deciding case no test covered.
#'
#' @section The ChatGPT, Claude and Gemini readers:
#' The `"chatgpt"` and `"claude"` readers read the file as one AI user agent
#' was seen to do in our live tests: we asked each agent to fetch pages of test
#' sites with many different robots.txt files, and compared what it fetched with
#' what the file allows. The first tests ran on one API each, from
#' 2026-11-12 to 2026-11-26; later ones added more behaviors.
#' `robots_engine_contract_v1()$readers` gives, for
#' each behavior, how well it is known (`evidence_tier`), the source and the
#' dates.
#' Either reader fixes the `"google"` ruleset and backend, the URL steps
#' and the status and size cells; `robots_policy_ruleset` and
#' `matcher_backend` may be left out, one given must agree, and
#' `url_normalization` must be left out (`robotstxtr_reader_conflict`).
#' `robots_product_token` defaults to the measured token, ChatGPT-User or
#' Claude-User, and may be any other: the reader's URL steps and cells then
#' apply to it, assumed (`group_note` says so), and its own group, else
#' `*`, is read (`application_choice`); ClaudeBot under `"claude"` is
#' `assumed`, with a note naming the three classes on which its own crawl
#' left Google's parser. `"chatgpt"` is ChatGPT-User
#' behind the OpenAI Responses API `web_search` tool: it obeys only a group
#' naming `OAI-SearchBot` (`group_token` `"OAI-SearchBot"`), never a
#' `User-agent: ChatGPT-User` group or `*`, so a file with no
#' `OAI-SearchBot` group allows it, with `group_token` `NA`, and every
#' ChatGPT-User row says so in `group_note`. OpenAI itself says of it:
#' "Because these actions are initiated by a user, robots.txt rules may not
#' apply" (<https://developers.openai.com/api/docs/bots>). It puts the
#' hex digits of every `%HH` escape in the URL in upper case, which was
#' seen in the request but, before matching, is inferred from one verdict;
#' it reads an escaped letter or digit and an escaped
#' `! $ & ' ( ) * , - : ; = @ _ ~` in the path as the plain
#' character, and a `+` there as `%2B` (below); and it rebuilds the query
#' (below), where it keeps a `/`. `"claude"` is Claude-User
#' behind the Claude API `web_fetch` tool (`web_fetch_20260309`), not the
#' ClaudeBot crawler: it selects its own group, else `*`, and, as edge logs
#' show, puts `%HH` hex digits in upper case, encodes each `/` in the query as
#' `%2F`, rebuilds the query (below),
#' and strips one trailing `/` from a path other than `/` when the
#' URL has no query or fragment, so `Allow: /dir/index.html` with
#' `Disallow: /` disallows `/dir/` for Claude-User and allows it for
#' ChatGPT-User. It reads the same escapes in the path as the plain character,
#' but for `%3B` (`;`), and checks more than that form (below).
#'
#' Both readers read the escapes in a path as both agents were seen to on two
#' test hosts (31 December 2026 and 1 January 2027):
#'
#' * `"chatgpt"` checks only the URL with the plain characters.
#'   `Disallow: /a$b` stops `/a%24b` too, and `Disallow: /a%24b` stops neither
#'   `/a%24b` nor `/a$b`.
#' * `"claude"` checks the URL with the plain characters and the URL with the
#'   escapes as written, and disallows it if either is blocked.
#'   `Disallow: /a$b` stops `/a%24b` too, and `Disallow: /a%24b` stops `/a%24b`
#'   but not `/a$b`.
#'
#' For `"claude"`, `matcher_url`, `matched_line` and the rule are those of the
#' form that decided. That is the plain one, also where both are blocked. Where
#' only the URL as written is blocked, it is that one, and
#' `url_preprocessing_note` says so.
#'
#' To close a page to both agents, write the rule with the plain character; for
#' a `$` at its end, which means the end of the URL, write `$*`. Two
#' characters need two rules, one with the character and one with its escape:
#' `+`, as ChatGPT-User asks for `/a+b` as `/a%2Bb` and checks that, and `;`, as
#' Claude-User doesn't decode `%3B`.
#'
#' The check itself was seen for some of the characters. For the others it is
#' inferred from the request (`behaviors`: `decode_path_escapes`,
#' `decode_path_semicolon`, `decode_path_unreserved`, `encode_path_plus` and
#' `escapes_as_written`). What the check does with a `%2E` that makes no dot
#' segment is not known: it is read as written, with a note.
#'
#' Both readers also rebuild a query from its parameters, as both agents were
#' seen to on the same two dates, and compare only the rebuilt one:
#'
#' | URL | `"claude"` | `"chatgpt"` |
#' |---|---|---|
#' | `/q?b=2&a=1` | `/q?a=1&b=2` | `/q?a=1&b=2` |
#' | `/q?x=2&x=1` | `/q?x=2` | `/q?x=1&x=2` |
#' | `/q?x=` | `/q` | `/q?x=` |
#' | `/q?flag` | `/q` | `/q?flag=` |
#' | `/q?x=a:b`, `/q?x=a%3Ab` | `/q?x=a%3Ab` | `/q?x=a:b` |
#' | `/q?x=a/b` | `/q?x=a%2Fb` | `/q?x=a/b` |
#' | `/q?x=a;b` | `/q?x=a` | `/q?x=a%3Bb` |
#' | `/q?x=a%20b` | `/q?x=a+b` | `/q?x=a+b` |
#'
#' These were seen on 1 January 2027 alone, in the request:
#'
#' | URL | `"claude"` | `"chatgpt"` |
#' |---|---|---|
#' | `/q?b_c=1&B=1&b=1` | `/q?B=1&b=1&b_c=1` | `/q?B=1&b=1&b_c=1` |
#' | `/q?f[c]=1` | `/q?f%5Bc%5D=1` | not known |
#' | `/q?%62=1` | `/q?b=1` | `/q?b=1` |
#' | `/q?u=a%2Fb%3Fc` | `/q?u=a%2Fb%3Fc` | `/q?u=a/b?c` |
#' | `/q?u=a=b` | `/q?u=a%3Db` | `/q?u=a%3Db` |
#' | `/q?x=50%` | `/q?x=50%25` | `/q?x=50%25` |
#' | `/q?x=&x=2&&=4` | `/q?x=2` | `/q?=4&x=&x=2` |
#'
#' `,`, `$` and `*` go as `:` does. So at `/q?x=a:b` and `/q?x=a%3Ab`,
#' `Disallow: /q?x=a:b` doesn't stop Claude-User and `Disallow: /q?x=a%3Ab`
#' doesn't stop ChatGPT-User, and `Disallow: /q?x=1` stops neither at
#' `/q?x=1&a=1`. `Disallow: /q?*x=1` closes that one too, and with it others,
#' such as `/q?max=1`.
#'
#' Not every query got an answer. Not known are a `'` in a query for both
#' agents, `! ( ) [ ]` in one for ChatGPT-User, and what happens to a long one.
#' A query with such a part, or with another one that was not measured, stays
#' as it is but for the `/` above and the case of its escapes, and
#' `url_preprocessing_note` says that the answer is approximate (`behaviors`:
#' `query_parts_not_asked`).
#'
#' Apart from that, no other escape is decoded, and a `%` without two hex
#' digits is left as it is. No other byte is changed: where the query is not
#' rebuilt, and in the rest of the URL, a raw space or byte outside ASCII, a
#' tab or other control byte, a backslash, a character RFC 3986 excludes
#' (`"<>^{|}` and the backquote), a `[` or `]` outside the host, a second `#`,
#' a `%` without two hex digits, an encoded `/` in the path (`%2f`,
#' `%2e%2e%2f`, `..%2f`; only its hex digits change case), a literal or
#' percent-encoded dot segment, a `//` run, userinfo, and the trailing-slash
#' cases not listed are read as given. Raw non-ASCII and spaces were observed
#' escaped on 2026-11-29, and target dot resolution inferred, on both APIs:
#' these steps remain unmodeled, and the note says `measured but not modeled`.
#' Other classes remain unmeasured.
#' `url_preprocessing_note` names these classes
#' only, and a byte class not listed here gets no note
#' (`left as given, unmeasured for <reader>: ...`, the inputs joined by
#' `", "`) after the steps that changed the URL, the parts joined by
#' `"; "`. A `"chatgpt"` or `"claude"` row is not compared for
#' disagreement: `preprocessing_disagreement` is `NA` with
#' `disagreement_clients`
#' `not compared under the chatgpt or claude reader`. `"chatgpt"` reads
#' Google's 512,000-byte window, labeled as Google's: an intentional
#' divergence from the measured cut near 1 MiB (2026-11-29). `"claude"` models
#' the Claude API refusing the whole host when robots.txt is over
#' 500,000 bytes, an allow-all file too (our live tests, 2026-11-12:
#' 500,000 bytes fetched, 500,001 refused; observed for 500,001 to 600,051
#' bytes of plain text, with additional refusal observations at 1 and
#' 5 MiB, and at 500,001 decoded bytes as gzip, HTML and a same-site
#' redirect target on 2026-12-07; other sizes inferred, cross-site
#' redirects untested): every row of a body
#' over that size is `policy_status = "evaluated"`, `policy_action =
#' "disallow_all"`, `policy_reason = "claude_file_over_500000_bytes"`
#' (provenance `application_choice`, source
#' `design/engine-profiles.md#agent-presets`), `matcher_status =
#' "not_needed"`, `url_decision = "disallow"` and `reason =
#' "policy_disallow_all"`, with no line and no rule. It is not a rule
#' match: `policy_note` says, in plain words, "Claude's API refuses every
#' URL on this host because robots.txt is N bytes, over its 500,000-byte
#' limit (observed for 500,001 to 600,051 bytes of plain text in
#' robotstxtr's live tests, 2026-11-12)". The tier is `"inferred: observed for
#' ..."` for other larger sizes or a cut; the 1 and 5 MiB points are
#' separately labeled observed, with size as the cause inferred.
#' A same-site redirect is recorded as measured at 500,001 bytes;
#' a cross-site or unknown-site redirect is labeled untested. On a row whose
#' token is not Claude-User (ClaudeBot or any
#' other) the refusal applies too, but its tier reads `"assumed: observed
#' on Claude-User for ..."` or `"assumed: inferred on Claude-User, observed
#' there for ..."`, since the measurement was made on Claude-User. The
#' print method repeats the note with its source, and the
#' call raises one warning of class `robotstxtr_claude_host_refused` naming
#' each refused source, which adds that the refusal is assumed for a token
#' other than Claude-User when one is refused. A body of exactly 500,000
#' bytes reads its rules.
#' The size is the body's bytes after the text encoding (see `robots_txt` in
#' [robots_evaluate_text_v1()]), so a
#' two-byte character counts
#' twice. The gzip twins support counting decoded bytes (inferred,
#' 2026-12-07). Refusal for an encoded-only oversized gzip body was also
#' observed on the API, but encoded size or decoder failure as its cause
#' is inferred and not modeled. `policy_note` is `NA` on every other
#' row and under every other reader; `policy_body_limit_bytes` is 500,000
#' on `"claude"` rows and the limit of the ruleset elsewhere.
#'
#' `"claude"` reads
#' a body that is not valid UTF-8 as
#' Claude-User did: each invalid sequence becomes U+FFFD (`EF BF BD`)
#' before parsing and matching, one per maximal subpart as the WHATWG
#' `TextDecoder` counts them (`readers$behaviors`, `replacement_decoding`).
#' So a partial byte-order mark (`EF`, `EF BB`) costs line 1, and
#' `Disallow: /t/` followed by a raw `\xFF` disallows `/t/%EF%BF%BD` and
#' allows `/t/%FF`. We measured this through the Claude API
#' `web_fetch_20250910` tool (`claude-haiku-5-5`) on 2026-12-07 and
#' 2026-12-08 UTC, 4 of 4 files served as `charset=utf-8`: `EF`, `EF BB`,
#' `FF` and a truncated `C3`. The crawlers and other surfaces were not
#' tested. Unmeasured, and this package's choices: the count for a
#' multi-byte invalid run, decoding as UTF-8 when the server declares
#' another charset, and Google's 512,000-byte window applied to the
#' decoded bytes. A valid UTF-8 body, a
#' leading byte-order mark included, is read byte for byte.
#' `matcher_input_bytes`, `matched_rule_value` and the deciding-case tier
#' read the decoded body; the 500,000-byte refusal counts the served
#' bytes, before this decoding. Every other reader, and a call without one,
#' still reads the bytes as Google's C++ does.
#'
#' `"gemini"` is
#' Gemini's user fetcher, GoogleAgent-URLContext, behind the Gemini API
#' `url_context` tool. This reader models two measured behaviors: which group it
#' obeys, and how it reads the escapes in a URL. Which group comes from our live
#' tests (2026-12-08 to 2026-12-10 on
#' the Gemini app, `gemini.google.com` and
#' the API, and 2026-11-20 on the API): it obeys a `Google-Extended` group, else
#' `*`,
#' and not a group naming only other vendors' agents (OAI-SearchBot and
#' Claude-User). On the API only, the `Google-Extended` token matched whole
#' and ASCII case-insensitively, and a lone group naming itself,
#' `Google-Agent` or `Google` did not bind it; the app and the web were not
#' asked those cells. So a
#' GoogleAgent-URLContext row selects with `Google-Extended`
#' (`group_token` `"Google-Extended"` where that group decided),
#' `"exact_else_wildcard"`, `observed`, source
#' `"agent-view-research:rendering/google.md"` (a file in our notes on those
#' tests, which are not public); the rule itself is inferred
#' from those cases (`readers$behaviors`, `group_binding`).
#'
#' Before it compares a URL with a rule, `"gemini"` writes an escaped letter,
#' digit, `-`, `.`, `_` or `~` in the path or the query as the plain character,
#' and the hex digits of every other escape in upper case. Nothing else changes:
#' it decodes no other escape and leaves a query's parameters as they are. So
#' `Disallow: /page.html` stops `/p%61ge.html` and `/page%2ehtml`, and
#' `Disallow: /a:b` doesn't stop `/a%3Ab`. The dot was seen on one date only,
#' 2 January 2027. Not measured:
#'
#' * The decoding of some characters. The check was seen for letters and `-` in
#'   a path, for `%2e` in a path and for a digit in a query. For the others,
#'   such as `%31` or `%2E` in a path or `%61` or `%2e` in a query, it is
#'   inferred.
#' * The upper case of any escape but `%2c`, such as `%3a` or `%c3%a9`. It is
#'   inferred.
#' * An escaped dot that makes a folder step, as in `/a/%2e%2e/b`. It stays an
#'   escape, and the step is not taken.
#' * A letter outside ASCII in the path: a raw one and an escaped one both stay.
#' * A `/` at the end of a path: it stays.
#' * An escaped letter, digit, `-`, `.`, `_` or `~` in a rule. The rule stays as
#'   it is, so `Disallow: /p%61ge` stops neither `/page` nor `/p%61ge`.
#'
#' `url_preprocessing_note` names an escape whose upper case is inferred, an
#' escaped dot whose decoding is, one that makes a folder step, a raw letter
#' outside ASCII, a `/` at the end of the path and a `/` in the query. A
#' `"gemini"` row is not compared for disagreement
#' (`not compared under the gemini reader`); it reads Google's 512,000-byte
#' window, labeled as Google's, and only the google 2xx status cells. Another
#' token under it is read with its own group, else `*` (`application_choice`),
#' and the same URL steps, which is an assumption. The fetcher requests the page
#' before refusing it, and its verdict comes from a stored copy or a later check
#' (inferred: no robots.txt read came near the asks). In one test, a new
#' Disallow took effect between about 2 minutes and 41 hours after the change.
#' None of this is modeled.
#'
#' @section How AI agents write a URL, and how we know:
#' * ChatGPT-User, Claude-User and Gemini's GoogleAgent-URLContext: seen in live
#'   tests through each vendor's API, on two dates each, from 31 December 2026
#'   to 2 January 2027 (Gemini's escaped dot on one). The section before this
#'   one says what each reader does, and what was not measured.
#' * ClaudeBot, GPTBot and OAI-SearchBot: not known. Our server logs have too
#'   few such requests. Under `"claude"` or `"chatgpt"` they get the URL steps
#'   of Claude-User or ChatGPT-User, which is an assumption.
#' * The vendors' own apps: not tested for this.
#'
#' @section What a robots.txt over the limit does:
#' What a robots.txt over the limit does, per reader, with its evidence
#' (`design/engine-profiles.md` section 7): Google ignores content after
#' 500 KiB and parses the first part (documented); robotstxtr matches the
#' complete lines of the first 512,000 bytes. Bing documents no limit, and
#' robotstxtr reads the same lines for it: Bingbot was observed to stop
#' somewhere from 500,100 to 512,000 bytes and to ignore the rules after that
#' (one host, December 2026). The `bing` ruleset gives no answer for a fetched
#' file of any length behind ten redirects or fewer: a cut that stored at least
#' 512,000 bytes is the documentation gap its uncut form is, with the `bing`
#' matcher, and any other cut `incomplete_evidence`. The `bing` matcher also has
#' limits of its own, the package's and not Bing's (see "Limits of the Bing
#' matcher" in [robots_evaluate_text_v1()]). Yandex documents a 500 KB limit
#' with no unit, over which the site is open (documented); a Yandex tester run
#' of 2026-07-17 showed no size message up to 512,000 bytes, its first
#' at 512,001, and every rule still evaluated (tester). robotstxtr takes
#' the line from the tester and the outcome from the documentation:
#' `allow_all` on a fetched body over 512,000 bytes, or a ceiling cut (the
#' only cut a fetch makes) that stored at least 512,000 bytes; a fetched 200
#' of 512,000 bytes or fewer reads its rules, a smaller cut stays
#' `incomplete_evidence` (the file may or may not be over the line), and a
#' supplied body keeps its rules. The
#' tester's rules still evaluated past the line are not modeled. RFC 9309
#' (section 2.5) asks a crawler to parse at least 500 KiB: the `rfc9309`
#' reader matches the complete lines of the first 512,000 bytes, with no
#' look past them, and reads a cut that stored at least 512,000 bytes the
#' same way; such a row's `rfc9309_basis` is `"choice"` with `parse_limit`
#' (`design/rfc9309-matcher.md` section 4.3). ChatGPT-User's cap lies
#' near 1 MiB (2026-11-29); `"chatgpt"` intentionally retains Google's
#' window. The newer exact-boundary, gzip and redirect measurements are
#' inconclusive on the strict reading. `"gemini"` retains Google's window
#' with its own cap unmeasured. Claude-User refuses the whole host over
#' 500,000 decoded bytes, with the measured points and limits above.
#' The agents' cached copies (ChatGPT
#' follows `OAI-SearchBot`'s stored copy; the Claude API reuses a recent
#' read and caches a refusal) are not modeled either: those readers read
#' the body they are given. ChatGPT Chat and `claude.ai` have earlier
#' observations
#' (the ChatGPT group binding was counted in Chat mode too, and the Claude
#' size refusal on `claude.ai`) but not the full set of tests, so the
#' two readers are scoped to the two APIs.
#'
#' @seealso [robots_engine_contract_v1()], which publishes these facts as data
#' @name robots_evaluation_details
NULL

#' @rdname robots_evaluate_text_v1
#' @param robots_txt The robots.txt body: a raw vector of its bytes, or a
#'   single, non-missing character value. A raw vector is used byte for byte,
#'   NUL bytes included, so each backend reads it as it reads the same bytes
#'   fetched: the Google backend ends a line at its first NUL, and the
#'   package's Bing and Yandex matchers read a NUL as an ordinary byte.
#'   (The ruleset still treats any supplied body as a usable file.) A
#'   character value cannot
#'   hold a NUL. A body marked UTF-8 is used as written. An unmarked body
#'   (as `rawToChar()` gives) is taken as UTF-8 bytes as written when the
#'   session's native encoding is UTF-8 or ASCII (the C locale), and converted
#'   from the native encoding otherwise; one marked `"latin1"` is converted,
#'   and one marked `Encoding = "bytes"` is used verbatim.
#' @param url A character vector of URLs to evaluate. The Yandex and Bing
#'   backends refuse a URL without a scheme, such as `"/go"` or `"a.test/go"`,
#'   under every `url_normalization`
#'   (`reason = "invalid_request_target"`).
#' @param robots_product_token A matcher-profile selector: a robots.txt
#'   `User-agent:` group label, NOT an HTTP `User-Agent` crawler identity. It is
#'   never sent as a header. A character vector of length one or `length(url)`.
#'   The Google backend accepts any valid Google robots product token and
#'   yields Google semantics for it. A token that is not an RFC 9309
#'   identifier (ASCII letters, `_` and `-`) leaves its row refused as input
#'   on every backend and under every reader (see
#'   [robots_evaluation_details]).
#'   Under the `"google"` ruleset, a token in
#'   `matcher_capability$google$crawler_tokens` also selects its group as
#'   Google documents for that crawler (see
#'   [robots_evaluation_details]); any other token, or any
#'   other ruleset, is not a prediction of the named crawler. The
#'   `"yandex"` and `"bing"` backends decide their recorded profiles,
#'   published on the engine contract as
#'   `matcher_capability$<backend>$supported_profiles`, as recorded, and any
#'   other token by a generic mode, labeled
#'   `project_behavior`; [robots_resolve_matcher_profile_v1()] says which
#'   up front. Under
#'   `reader = "chatgpt"`, `"claude"` or `"gemini"` it may be left out, and
#'   with `catch_all = TRUE` it must be.
#' @param robots_policy_ruleset An explicit ruleset, length one or
#'   `length(url)`: `"google"`, `"yandex"`, `"rfc9309"`, `"bing"`, or
#'   `"assumed_rfc9309"`. Under a `reader` it may be left out.
#' @param matcher_backend An explicit matcher backend, length one or
#'   `length(url)`: `"google"`, `"yandex"`, `"rfc9309"`, or `"bing"`. Under a
#'   `reader` it may be left out.
#' @param source_id A non-empty identifier for the supplied body.
#' @param url_normalization How the URL is read before matching, one of:
#'   `"rfc3986"` (the default) removes dot segments from the path (RFC 3986
#'   section 5.2.4), leaves userinfo out and drops the fragment, and never
#'   encodes, decodes or case-folds a byte, so `%2e` is kept; `"whatwg"`
#'   reads it as the WHATWG URL Standard serializes it, so `%2e` segments
#'   are removed and the encoding may change; `"none"` hands the URL to the
#'   matcher as given. See [robots_evaluation_details]. Leave it out under
#'   `reader = "chatgpt"`, `"claude"` or `"gemini"`, and when `url_steps` is
#'   given.
#' @param reader `NULL` (the default) for none, or one reader, a parser with
#'   its policy cells: `"google"`, `"bing"`, `"yandex"` or `"rfc9309"` (that
#'   engine's ruleset and backend), or `"chatgpt"` (ChatGPT-User, OpenAI
#'   Responses API `web_search`), `"claude"` (Claude-User, Claude API
#'   `web_fetch`) or `"gemini"` (GoogleAgent-URLContext, Gemini API
#'   `url_context`), which also fix the URL steps and the status and size
#'   cells. See [robots_evaluation_details].
#' @param url_steps Experimental. `NULL` (the default) for the reader's own
#'   URL steps, or a character vector of step names from
#'   `robots_engine_contract_v1()$url_steps`, which replaces them;
#'   `character()` reads the URL as given. Leave `url_normalization` out
#'   when it is given. See the section "Experimental URL steps" of
#'   [robots_evaluate_text_v1()].
#' @param catch_all `TRUE` to ask what a crawler may do when no group in the
#'   file names it; leave `robots_product_token` out then.
#'   `FALSE` (the default) asks about the crawler `robots_product_token`
#'   names. See the section "A crawler that no group names" of
#'   [robots_evaluate_text_v1()].
#'
#' @section A trailing wildcard:
#' With `Allow: /` and `Disallow: /*`, the `google` and `bing` backends block
#' every URL, and the `yandex` and `rfc9309` backends allow it. Google's
#' open-source matcher counts the trailing `*` in the length of the rule.
#' Google's page on robots.txt says that a trailing wildcard is ignored and
#' that the least restrictive of two equal rules wins, so by the page nothing
#' is blocked.
#'
#' @section Other columns:
#' `results` also repeats what the decision rests on:
#'
#' * `input_id`: the position of the URL in `url`.
#' * `policy_ruleset_revision` and `matcher_backend_revision`: the versions of
#'   the ruleset and of the matcher.
#' * `policy_provenance` and `policy_source`: what the policy answer rests
#'   on, and where that is written down.
#' * `http_user_agent`, `acquisition_timeout_seconds`,
#'   `acquisition_connect_timeout_seconds` and `acquisition_max_bytes`: the
#'   header and the limits of the fetch, `NA` for a supplied body.
#' * `https_downgrade_guard`: whether a redirect from `https` to `http` was to
#'   be refused, not whether one was met.
#'
#' `evidence` has one row per source. Besides the settings above, it holds:
#'
#' * `source_id`, `source_kind`: the source that `results` names, and
#'   `"fetched"` or `"supplied"`.
#' * `effective_url`, `final_http_status`, `redirect_count`, `redirect_hops`,
#'   `terminal_redirect_reason`: where the fetch ended, after which redirects,
#'   and why it followed no more.
#' * `evidence_status`: what kind of evidence the fetch gave, which the ruleset
#'   turns into a policy.
#' * `transport_error_kind`, `safety_block_reason`: the connection's failure,
#'   and why the guard refused an address.
#' * `termination_reason`, `body_truncated`: `"ceiling"` where the body was cut
#'   at `max_bytes`, and whether it was cut.
#' * `redirect_limit`, `safety_level`, `fetch_allow_ranges`: the settings used.
#' * `error_stage`, `error_class`, `error_message`: an error, as in `results`.
#' * `body`: the bytes, as a raw vector.
#' * `requested_url` and `location_header`: the URL asked for, and the
#'   `Location` of a redirect at which the fetch ended.
#' * `body_present`, `observed_bytes` and `stored_bytes`: whether a body was
#'   stored, how many bytes were seen and how many were kept.
#' * `legacy_fetch_outcome` and `legacy_http_status`: the `fetch_outcome` and
#'   status that [allowed_by_robots_url()] gives, such as `fetched`,
#'   `http_error` or `tls_error`, or `supplied` for a body you gave.
#'
#' `write.csv()` stops at a list column. Leave `matched_rule_value_raw` out of
#' `results`, and `fetch_allow_ranges`, `redirect_hops` and `body` out of
#' `evidence`.
#'
#' Files named `design/...` here and in the results are in the source
#' repository, <https://gitlab.com/bart-turczynski/robotstxtr>.
#'
#' @section A crawler that no group names:
#' The catch-all group of a robots.txt file is `User-agent: *`.
#' `catch_all = TRUE` asks what a crawler may do when no group in the file names
#' it. The `*` groups decide,
#' and without one the file's rules allow everything. The engine's size limit
#' and its answer to a failed fetch still apply. Leave
#' `robots_product_token` out, or `NULL`. A group that the engine reads as
#' naming another crawler never decides, whatever the name, so this is safer
#' than a token of your own that you expect no file to name.
#'
#' It is not an answer for every crawler. A URL allowed here can be blocked
#' for a crawler that the file names, and the reverse. Some crawlers never
#' read a `*` group: Bing's `adidxbot`, Yandex's `YandexAdditionalBot`,
#' Google's `AdsBot-Google` and ChatGPT-User. For one of those, ask with its
#' token. A token beside `catch_all = TRUE`, and `reader = "chatgpt"`, raise
#' `robotstxtr_catch_all_conflict`.
#'
#' Name the engine with `reader`, or with a ruleset and a backend. All four
#' backends have this mode, and they can disagree on a file with mistakes:
#' * Google's parser reads `disallow /private` (no colon), `useragent: *` and
#'   `user-agent: * foo` as their author meant them. The other three do not.
#' * A `User-agent` line that the engine does not read as a group leaves its
#'   rules in the group above it, as it does for every crawler. Under
#'   `"rfc9309"` that is any value with a character other than a letter, `_`
#'   or `-`, such as `MJ12bot`. After a `*` group its rules decide, and
#'   `rfc9309_basis_points` then holds `ua_value`.
#'
#' For a crawler whose parser you do not know, `reader = "google"` forgives
#' the most mistakes, and `reader = "rfc9309"` keeps to the standard.
#'
#' The rows have an `NA` `robots_product_token`, so select them by
#' `group_selection`, which is `"wildcard_only"` (`NA` on a row whose URL was
#' refused). `group_token` is `"*"`, or `NA` where the Bing, Yandex or
#' `rfc9309` backend found no `*` group; Google's matcher, which the
#' `"claude"` and `"gemini"` readers use too, reports `"*"` even then.
#'
#' Code that must also run on a robotstxtr without the mode can test
#' `"catch_all" %in% names(formals(robots_evaluate_text_v1))`. The column
#' `catch_all` of `robots_engine_contract_v1()$readers$readers` says which
#' readers take it.
#'
#' @section Index pages on Google and Bing:
#' Google's matcher and the Bing matcher for Bingbot and AdIdxBot also
#' try an `Allow` whose last segment starts with `index.htm` as the folder
#' ending in `$`. For `/d/`, `Allow: /d/index.html` competes as `Allow: /d/$`
#' (four bytes). If it wins, `matched_line` and `matched_rule_value` name the
#' original rule. The value alone need not match the URL as a pattern.
#'
#' @section Limits of the Bing matcher:
#' The `bing` backend gives no answer over the limits below, where the other
#' three backends read the file. They are this package's, set to bound the
#' work of a call, and say nothing about Bing. They count what is read, the
#' lines inside a file's first 512,000 bytes ("How much of a file is read" in
#' [robots_evaluation_details]). Over one of the first four, a
#' row has `matcher_status = "matcher_input_limit_exceeded"`,
#' `error_class = "robots_matcher_input_limit_exceeded"`, `url_decision = NA`
#' and one of these as its `reason`:
#'
#' * `line_length_limit_exceeded`: a line, comments included, has more than
#'   65,536 bytes;
#' * `record_limit_exceeded`: the file has more than 65,536 lines that Bing's
#'   parser reads as a directive;
#' * `rule_limit_exceeded`: the file has more than 16,384 `Allow` and
#'   `Disallow` lines. Lines read as rules for either Bing crawler count
#'   toward this limit for every token, including `AllowAITraining: /t/`
#'   and `Disallow /a:/b`;
#' * `request_target_limit_exceeded`: the URL's path and query have more than
#'   65,536 bytes. Only that URL's row is affected; the other three take every
#'   URL of the file.
#'
#' A URL that takes too much work to match, as a long one can with many
#' rules full of `*`, has
#' `matcher_status = "matcher_work_limit_exceeded"`,
#' `reason = "work_limit_exceeded"` and
#' `error_class = "robots_matcher_work_limit_exceeded"`. The third status of
#' this matcher that the contract lists, `unsupported_profile`, is for a token
#' outside the identifier rule, which is refused as input before it gets there
#' (see [robots_evaluation_details]).
#'
#' @section Experimental URL steps:
#' `url_steps` (`design/adr/0003-url-readings-and-step-layer.md`) is a
#' research tool for
#' learning how crawlers read URLs, not a measured reader surface, and may
#' change. It replaces the URL steps of any reader, or of the call without
#' one, with steps named from one catalog, published in catalog order as
#' `robots_engine_contract_v1()$url_steps`. They always run in that order,
#' whatever order they are given in, and a name given twice runs once:
#' `whatwg_serialize` (the `"whatwg"` reading), `remove_dot_segments` (the
#' `"rfc3986"` reading), `escape_high_bytes`, `uppercase_escapes`,
#' `decode_path_escapes`, `decode_path_semicolon`, `decode_path_dot` (below),
#' `decode_path_unreserved`, `decode_query_unreserved` (below),
#' `encode_path_plus` (this one and the other three for a path as under
#' `reader = "chatgpt"`),
#' `strip_trailing_slash` and `encode_query_slash` (these two as under
#' `reader = "claude"`), `rebuild_query_claude` and `rebuild_query_chatgpt`.
#' The last two write a query anew from its parameters, as `reader = "claude"`
#' and `reader = "chatgpt"` do; a query with a part that was not measured stays
#' as it is, and the answer is marked as approximate.
#' `decode_path_dot` writes an escaped dot in the path as a dot, unless it makes
#' a folder step (`/%2e%2e/`), and `decode_query_unreserved` an escaped letter,
#' digit, `-`, `.`, `_` or `~` in the query as the plain character, both as
#' `reader = "gemini"` does.
#' The second check of `"claude"` is no step: it runs with
#' the reader's own list only. An unknown name raises
#' `robotstxtr_invalid_url_steps`, and `url_steps` beside
#' `url_normalization` raises `robotstxtr_reader_conflict`, on any reader.
#'
#' `escape_high_bytes` is the opt-in Google target escape. Google's matcher
#' escapes each byte at or above `0x80` in a rule as upper-case `%HH` and
#' reads the URL as given, expecting it already escaped, so a raw non-ASCII
#' URL never matches a non-ASCII rule. The step escapes those bytes in the
#' URL's path and query the same way, so a path holding the raw UTF-8 bytes
#' `C3 A9` (an accented e) is read with `%C3%A9` in their place and decides
#' as that spelling does. It leaves a raw space and
#' every other byte below `0x80`, an existing escape and its case, the
#' scheme, the host and the fragment as given. A `"latin1"`-marked URL is
#' escaped as its UTF-8 twin, the bytes the matcher reads. It is not
#' this package's default for Google, although Google's page on robots.txt has
#' said since 23 October 2026 that its crawlers "compare rules against URLs
#' using their percent-encoded forms". So by default a rule with a raw letter
#' outside ASCII does not match the same raw letter in a URL. Escape the URL,
#' or use this step or `url_normalization = "whatwg"`.
#'
#' Without `url_steps`, or with the reader's own list (`remove_dot_segments`
#' for the call without a reader and the engine readers, the reader's
#' `url_steps` entry for `"chatgpt"`, `"claude"` and `"gemini"`), nothing
#' changes. Any
#' other list adds, after each non-empty row's `url_preprocessing_note`, the
#' notice `custom url_steps recipe, not a measured reader surface: ` and the
#' steps (or `none, the URL as given`); under an agent reader it
#' replaces the note on unmeasured inputs, which describes their own list.
#' The note names each byte step that changed the URL after the note of a
#' reading step. `preprocessing_disagreement` is computed as under
#' `url_normalization` for `remove_dot_segments` or `whatwg_serialize`
#' alone; for any other list a decided row is `NA`, with
#' `disagreement_clients`
#' `not available: the url_steps recipe is neither the rfc3986 nor the
#' whatwg reading`.
#'
#' @return A `robots_engine_decisions_v1` object with `results`, neutral
#'   `evidence`, and `contract` components.
#' @examples
#' # A non-Google-named token evaluated through the default Google backend
#' # yields Google parsing/matching semantics for that token. This is NOT a
#' # prediction of the named crawler's behavior.
#' decisions <- robots_evaluate_text_v1(
#'   "user-agent: *\ndisallow: /private",
#'   "https://example.com/private",
#'   robots_product_token = "Yandex",
#'   robots_policy_ruleset = "google",
#'   matcher_backend = "google"
#' )
#' decisions$results$matcher_backend  # "google" -- Google semantics, not Yandex
#' decisions$results$url_decision     # "disallow"
#'
#' # The same file read as two measured AI user agents: Claude-User strips
#' # the trailing slash, so the index.html shortcut no longer allows /dir/.
#' body <- paste0(
#'   "user-agent: *\nuser-agent: OAI-SearchBot\n",
#'   "allow: /dir/index.html\ndisallow: /"
#' )
#' claude <- robots_evaluate_text_v1(
#'   body, "https://example.com/dir/", reader = "claude"
#' )
#' claude$results[c("url_decision", "matcher_url", "url_preprocessing_note")]
#' chatgpt <- robots_evaluate_text_v1(
#'   body, "https://example.com/dir/", reader = "chatgpt"
#' )
#' chatgpt$results[c("url_decision", "group_token", "group_note")]
#'
#' # The Bing parser, read for its own crawler: the group selection it is
#' # assigned, with its evidence tier and source.
#' bing <- robots_evaluate_text_v1(
#'   body, "https://example.com/dir/", "bingbot", reader = "bing"
#' )
#' bing$results[c("url_decision", "group_selection",
#'                "group_selection_provenance")]
#'
#' # What may a crawler do when no group in the file names it?
#' other <- robots_evaluate_text_v1(
#'   "user-agent: BadBot\ndisallow: /\n\nuser-agent: *\ndisallow: /private",
#'   c("https://example.com/", "https://example.com/private"),
#'   reader = "google", catch_all = TRUE
#' )
#' other$results[c("url_decision", "group_token", "group_selection")]
#' @export
robots_evaluate_text_v1 <- function(robots_txt, url, robots_product_token,
                                    robots_policy_ruleset, matcher_backend,
                                    source_id = "supplied",
                                    url_normalization = "rfc3986",
                                    reader = NULL, url_steps = NULL,
                                    catch_all = FALSE) {
  evaluate_supplied_v1(
    robots_txt, url, robots_product_token, robots_policy_ruleset,
    matcher_backend, source_id, url_normalization, reader, url_steps,
    normalization_given = !missing(url_normalization), catch_all = catch_all
  )
}

# Forwarding a defaulted normalization makes it look explicitly supplied.
# The facade passes its own missingness for reader and recipe conflicts.
# Only internal supplied-text callers may request the primary rows alone.
evaluate_supplied_v1 <- function(robots_txt, url, robots_product_token,
                                 robots_policy_ruleset, matcher_backend,
                                 source_id = "supplied",
                                 url_normalization = "rfc3986",
                                 reader = NULL, url_steps = NULL,
                                 decision_only = FALSE,
                                 normalization_given =
                                   !missing(url_normalization),
                                 catch_all = FALSE) {
  validate_robots_txt(robots_txt)
  source_id <- validate_source_id(source_id)
  reader <- validate_reader_v1(reader)
  url_steps <- validate_url_steps_v1(url_steps)
  url_steps_conflict_v1(url_steps, normalization_given)
  if (validate_catch_all_v1(
    catch_all, !missing(robots_product_token) && !is.null(robots_product_token),
    reader
  )) {
    robots_product_token <- NA_character_
  }
  if (!is.null(reader)) {
    fixed <- reader_arguments_v1(
      reader, length(url),
      token = if (!missing(robots_product_token)) robots_product_token,
      ruleset = if (!missing(robots_policy_ruleset)) robots_policy_ruleset,
      backend = if (!missing(matcher_backend)) matcher_backend,
      normalization_given = normalization_given
    )
    if (!is.null(fixed$token)) {
      robots_product_token <- fixed$token
    }
    robots_policy_ruleset <- fixed$ruleset
    matcher_backend <- fixed$backend
  }
  url_normalization <- validate_url_normalization_v1(url_normalization)
  url <- validate_url_type(url)
  n <- length(url)
  token <- expand_product_token_v1(robots_product_token, n)
  ruleset <- expand_engine_argument_v1(
    robots_policy_ruleset, n, "robots_policy_ruleset", engine_rulesets_v1()
  )
  backend <- expand_engine_argument_v1(
    matcher_backend, n, "matcher_backend", engine_matchers_v1()
  )
  raw_body <- text_body_bytes_v1(robots_txt)
  evidence <- supplied_evidence_v1(raw_body, source_id)
  url_valid <- !is.na(url) & nzchar(url)
  token_valid <- catch_all | product_token_valid_v1(token, backend)
  mapped_source <- rep(NA_character_, n)
  mapped_source[url_valid & token_valid] <- source_id
  results <- evaluate_rows_v1(
    url, token, ruleset, backend, mapped_source, evidence, url_valid,
    token_valid, no_fetch_settings_v1(),
    url_normalization = url_normalization, reader = reader,
    url_steps = url_steps, decision_only = decision_only,
    catch_all = catch_all
  )
  if (decision_only) {
    return(results)
  }
  new_engine_decisions_v1(results, evidence)
}

#' Fetch and evaluate robots.txt under an explicit engine profile
#'
#' Versioned URL-first entry point for the engine-aware v1 contract. It records
#' neutral acquisition and safety evidence before applying the explicitly
#' selected policy ruleset and matcher backend. `fetch_user_agent` is the HTTP
#' request User-Agent and is never used as `robots_product_token`.
#'
#' @details
#' As with [robots_evaluate_text_v1()], the `robots_product_token` drives ONLY
#' user-agent group selection. Each matcher backend is authoritative only for
#' its own vendor semantics; the Google backend accepts any valid Google robots
#' product token and returns Google semantics for it, while the Yandex and Bing
#' backends decide their recorded vendor profiles as the vendors' testers
#' were observed to, and any other token by a generic rule labeled
#' `project_behavior`. RFC 9309
#' behavior is available only under the `rfc9309` backend. See
#' `robots_engine_contract_v1()$matcher_capability`. Under the `google`
#' ruleset with the `google` backend, the Google crawler tokens in
#' `matcher_capability$google$crawler_tokens` select their group as Google
#' documents for those crawlers, and `group_token` says whose group decided,
#' as in [robots_evaluate_text_v1()]; for any other token or ruleset the
#' result is not a claim of compatibility with the named crawler.
#'
#' A row whose token is outside the RFC 9309 identifier rule is refused as
#' input on every backend, as in [robots_evaluate_text_v1()], before any fetch:
#' no
#' request is made for it, its `source_id` is `NA`, an origin no valid row
#' shares is not fetched at all, and an origin whose `/robots.txt` would
#' answer 404 does not turn it into `allow_all`. A valid row on the same
#' origin is fetched as before.
#'
#' A Google row whose selected rule has an empty value reports
#' `reason = "default_allow"` with no line, as in [robots_evaluate_text_v1()].
#'
#' The Google backend reads a fetched body as [robots_evaluate_text_v1()]
#' does: the complete lines of its first 512,000 bytes, looking one byte past
#' them. `max_bytes` keeps the 524,288 default of [robots_fetch()], so a body
#' cut at it holds that window and the byte after it. With `max_bytes =
#' 512000`, the default of [allowed_by_robots_url()], the byte after the
#' window is not stored, and a line whose line break is byte 512,001 is
#' dropped. A cut body is matched under two pairs, the `google` ruleset with
#' the `google` backend and the `rfc9309` ruleset with the `rfc9309` backend,
#' and only when it stored at least 512,000 bytes; a smaller cut is
#' `incomplete_evidence`. What the other rulesets make of a cut is in
#' [robots_evaluation_details], under "What a robots.txt over the limit does".
#'
#' `url_normalization` decides the URL the matcher reads, as in
#' [robots_evaluate_text_v1()]. The `/robots.txt` to fetch is built from the
#' input URL, read as the WHATWG URL Standard reads it. The mode changes the
#' origin only for a URL that reading refuses or folds: a URL whose WHATWG
#' reading and raw string split apart (a raw `\` before the query; a tab,
#' LF or CR; a `;` in the authority; an authority RFC 3986 reads apart or
#' refuses), or one with an empty host such as `https:///@good.com/private`
#' (RFC 9110 section 4.2.1), or one without `//` after the scheme, such as
#' `http:127.0.0.1/private`, or with a space before it, is invalid input
#' (`reason = "input_invalid"`, no request) when the matcher reads the raw
#' string, but under `"whatwg"` (or `url_steps = "whatwg_serialize"`) the
#' matcher reads the WHATWG serialization, which splits nothing and keeps the
#' WHATWG slash folding, so the row keys that serialization's origin (`good.com`
#' for the URL above) and is fetched and matched. Every row carries
#' `preprocessing_disagreement` and `disagreement_clients`, as there. The
#' experimental `url_steps` replaces the reader's URL steps as there (its
#' section "Experimental URL steps"); apart from `"whatwg_serialize"`, as
#' above, it never changes what is fetched.
#'
#' `redirect_limit` decides how far the fetch goes, never how far an engine
#' does. The evidence records what the chain reached; a row whose chain met
#' more redirects than the engine of its ruleset follows (five for `google` and
#' `yandex`, ten for `bing`, six for the `"claude"` and `"chatgpt"` readers
#' and five for `"gemini"`; `robots_engine_contract_v1()$redirect_limits`)
#' gets the policy of a chain over that limit, whatever file or status lay
#' behind it: under `google` `allow_all` with `policy_reason =
#' "redirect_over_budget_as_404"`, and under `bing` `allow_all` with
#' `policy_reason = "redirect_past_limit_allow_all"`, as observed. A fetch
#' that stopped at five to nine redirects stays undecided under `bing`, which
#' would go on. `rfc9309` and `assumed_rfc9309` have no
#' maximum, since RFC 9309 section 2.3.1.2 only permits giving up after five,
#' so they read the file reached. A chain that a `redirect_limit` under five
#' cut short is `not_evaluated` with `policy_reason =
#' "redirect_limit_below_five"` under every ruleset.
#'
#' The `bing` ruleset, and so `reader = "bing"`, decides no fetched file:
#' Microsoft's pages do not say what Bingbot does with any HTTP status, a 200
#' included, so every row but those past ten redirects, above, has
#' `policy_reason = "policy_documentation_gap"` and `url_decision = NA`. To
#' match a fetched file with the Bing matcher, name the pair that takes the
#' statuses as RFC 9309 does: `robots_policy_ruleset = "assumed_rfc9309"` with
#' `matcher_backend = "bing"`. That pair gives no answer for a file cut at
#' `max_bytes`, so raise it for a longer file.
#'
#' `reader` reads the fetched file as in [robots_evaluate_text_v1()], and
#' fetches with `fetch_user_agent`, never as the agent. The `"claude"`
#' and `"chatgpt"` readers model only the HTTP failure codes measured on
#' 2026-12-07: 401, 403, 404 and 410 allow all; 429, 500 and 503 refuse
#' all under Claude and allow all under ChatGPT. Provenance is
#' `application_choice`; the observed behavior row gives the source, date
#' and limits (new hosts, one day, one host per variant; ChatGPT's single
#' Chat-mode asks carry the strict reading, the API control inconclusive).
#' A good file later failing is untested. Other 4xx/5xx, 206, transport and
#' over-budget redirects stay `documentation_gap`, including all Gemini
#' failure cells: a 300 s hang and a cut 200 body do not establish DNS,
#' TLS or refused-connection policy. A cut 200 is a transport failure, not
#' HTTP 206. Both vendors followed six redirects; `redirect_limit` stays five
#' by default because their actual limit is unknown.
#' A 200 or another 2xx body other than 206 is read with the rules, unless
#' Claude's size refusal applies. The live agents do not read the
#' file this call fetches: ChatGPT-User follows `OAI-SearchBot`'s stored
#' copy, the Claude API reuses a recent read of its own, and Gemini's
#' verdict comes from a stored copy or a later check.
#'
#' Under `reader = "claude"`, a 200 or another 2xx other than 206 that stored
#' more than 500,000 bytes is the whole-host refusal of
#' [robots_evaluate_text_v1()] (`disallow_all`, `policy_note`, one
#' `robotstxtr_claude_host_refused` warning per call), whether or not it was
#' cut at `max_bytes`: a cut at the `max_bytes` ceiling that stored 500,000
#' bytes or more, or a deadline cut that stored more than 500,000, proves
#' the file is over the limit, so its note says "more than N bytes" (a
#' ceiling cut) or "at least N bytes" (a deadline cut), its tier is
#' inferred, and its `evidence_status` stays `incomplete`. This holds for a
#' custom `max_bytes` from 500,000 to 511,999, which Google's window would
#' leave `incomplete_evidence`. A ceiling cut of fewer than 500,000 bytes
#' and a deadline cut of 500,000 or fewer stay `incomplete_evidence`. A 200
#' reached through a redirect is refused too; its note distinguishes a
#' measured same-site target from an untested cross-site target. A
#' 206, any other status, a redirect past the
#' budget, a transport failure and a `body_too_large` row keep the cells
#' above. Each source is counted on its own: only the rows of a source over
#' the limit are refused. What a file over the limit does for the other
#' readers is set out in [robots_evaluation_details].
#'
#' @inheritParams robots_evaluate_text_v1
#' @inheritParams robots_fetch
#'
#' @section What the guard refused:
#' The evidence column `safety_block_reason` says why the guard refused a
#' request, and is `NA` when it refused none. It holds \pkg{ssrfr}'s reason code
#' (such as `"loopback"`, `"private"` or `"cloud-metadata"`), with one spelled
#' differently: `"https_downgrade"` is `downgrade` in ssrfr. To find what was
#' refused, test this column, not `evidence_status`, which depends on the
#' level: an internal address is `"safety_refused"` under
#' `safety_level = "strict"` and `"unreachable_local"` under `"crawler"`, with
#' the same reason code.
#'
#' @return A `robots_engine_decisions_v1` object with `results`, neutral
#'   `evidence`, and `contract` components.
#' @examples
#' # A refused origin is decided before any request, so this runs offline. The
#' # evidence records why, apart from the (absent) decision.
#' refused <- robots_evaluate_url_v1(
#'   "http://[fd00:ec2::254]/latest",
#'   robots_product_token = "my-bot",
#'   robots_policy_ruleset = "google",
#'   matcher_backend = "google"
#' )
#' refused$evidence[c("source_id", "safety_block_reason", "evidence_status")]
#'
#' if (interactive()) {
#'   # A live fetch of https://example.com/robots.txt.
#'   decisions <- robots_evaluate_url_v1(
#'     c("https://example.com/page", "https://example.com/private"),
#'     robots_product_token = "my-bot",
#'     robots_policy_ruleset = "google",
#'     matcher_backend = "google"
#'   )
#'   print(
#'     decisions$results[c("url", "policy_status", "url_decision", "reason")]
#'   )
#'
#'   # Acquisition evidence is recorded neutrally, apart from the decision, so
#'   # the policy applied to the response stays auditable.
#'   print(
#'     decisions$evidence[
#'       c("source_id", "final_http_status", "evidence_status")
#'     ]
#'   )
#' }
#' @export
robots_evaluate_url_v1 <- function(url, robots_product_token,
# nolint start: object_length_linter
                                   robots_policy_ruleset, matcher_backend,
# nolint end
                                   timeout = 10, max_bytes = 524288L,
                                   fetch_user_agent = NULL,
                                   safety_level = "strict",
                                   fetch_allow_ranges = character(),
                                   url_normalization = "rfc3986",
                                   reader = NULL, url_steps = NULL,
                                   redirect_limit = 5L,
                                    connect_timeout = NULL,
                                    catch_all = FALSE) {
  url <- validate_url_type(url)
  settings <- checked_fetch_settings(
    timeout = timeout, max_bytes = max_bytes,
    fetch_user_agent = fetch_user_agent,
    safety_level = safety_level, fetch_allow_ranges = fetch_allow_ranges,
    redirect_limit = redirect_limit, connect_timeout = connect_timeout,
    limits_last = FALSE
  )
  reader <- validate_reader_v1(reader)
  url_steps <- validate_url_steps_v1(url_steps)
  url_steps_conflict_v1(url_steps, !missing(url_normalization))
  if (validate_catch_all_v1(
    catch_all, !missing(robots_product_token) && !is.null(robots_product_token),
    reader
  )) {
    robots_product_token <- NA_character_
  }
  if (!is.null(reader)) {
    fixed <- reader_arguments_v1(
      reader, length(url),
      token = if (!missing(robots_product_token)) robots_product_token,
      ruleset = if (!missing(robots_policy_ruleset)) robots_policy_ruleset,
      backend = if (!missing(matcher_backend)) matcher_backend,
      normalization_given = !missing(url_normalization)
    )
    if (!is.null(fixed$token)) {
      robots_product_token <- fixed$token
    }
    robots_policy_ruleset <- fixed$ruleset
    matcher_backend <- fixed$backend
  }
  url_normalization <- validate_url_normalization_v1(url_normalization)
  n <- length(url)
  token <- expand_product_token_v1(robots_product_token, n)
  ruleset <- expand_engine_argument_v1(
    robots_policy_ruleset, n, "robots_policy_ruleset", engine_rulesets_v1()
  )
  backend <- expand_engine_argument_v1(
    matcher_backend, n, "matcher_backend", engine_matchers_v1()
  )
  # The URL the origin is keyed from. robots_origin() refuses a URL whose
  # WHATWG reading and the raw string split apart (origin_raw_split(),
  # ROBO-bbnrfsky), because the matcher reads the raw string. Under the
  # "whatwg" reading the matcher reads the WHATWG serialization instead, so
  # no split exists: the origin is keyed from that serialization, the URL
  # the rows are matched on, as robots_evaluate_text_v1() matches it.
  key_url <- url_origin_input_v1(
    bytes_as_utf8_v1(url), url_normalization, url_steps, reader
  )
  origin <- robots_origin(key_url)
  url_valid <- !is.na(origin)
  # Screened before the fetch, so a refused row costs no request
  # (ROBO-mtmkpwuf).
  token_valid <- catch_all | product_token_valid_v1(token, backend)
  batch <- acquire_batch(origin, url_valid & token_valid, settings)
  evidence <- source_results_to_evidence_v1(
    batch$results, batch$source_ids, batch$robots_urls, settings
  )
  results <- evaluate_rows_v1(
    url, token, ruleset, backend, batch$source_id, evidence, url_valid,
    token_valid, settings, url_normalization = url_normalization,
    reader = reader, url_steps = url_steps, catch_all = catch_all
  )
  new_engine_decisions_v1(results, evidence)
}

#' Convert a v1 Google engine result to the legacy decision schema
#'
#' Explicit compatibility adapter for callers that still consume the original
#' `robots_decisions` schema. It accepts only results whose ruleset and matcher
#' backend are both `"google"`; unsupported legacy fetch outcomes remain
#' unknown exactly as in the original API.
#'
#' A source whose 2xx body was cut at `max_bytes` has
#' `fetch_outcome = "fetched"` and `body_truncated = TRUE`. When it stored
#' fewer than 512,000 bytes, its rows are `allowed = NA` /
#' `decision_source = "fetch_unknown"` with `NA` error fields: the v1 evidence
#' of a cut body is `incomplete`, the Google ruleset does not match a cut
#' that misses part of its 512,000-byte window, and the legacy `error_class`
#' set has no class for a cut body (the v1 result's `reason` is
#' `"incomplete_evidence"`). When it stored 512,000 bytes or more, its rows
#' are matched on the complete lines of the first 512,000 bytes and carry the
#' match as `allowed` and `decision_source`, unlike [allowed_by_robots_url()],
#' which matches the complete lines of the whole stored prefix.
#'
#' The rows it accepts carry the crawler-token layer of the `google` ruleset
#' (see [robots_evaluate_text_v1()]), so for a token in
#' `robots_engine_contract_v1()$matcher_capability$google$crawler_tokens` its
#' output can differ from [allowed_by_robots_text()] and
#' [allowed_by_robots_url()] on the same body: `Googlebot-Image` on a body
#' with only a `Googlebot` group and a `*` group gets the `Googlebot` group
#' here and the `*` group there, and `AdsBot-Google` on a body with only a
#' `*` group is allowed here and obeys `*` there. The `group_token` column is
#' not carried over.
#'
#' A row the v1 facade refused because its token is not an RFC 9309
#' `identifier` (such as `Googlebot/2.1`; see [robots_evaluate_text_v1()])
#' converts to `allowed = NA` with `decision_source = "input_unknown"`,
#' while [allowed_by_robots_text()] and [allowed_by_robots_url()] still
#' match that token as given and answer.
#'
#' The `reader`, `group_selection`, `group_selection_provenance`,
#' `group_selection_source` and `group_note` columns are not carried over
#' either. Rows built under
#' `reader = "google"`, `"chatgpt"`, `"claude"` or `"gemini"` are `google` /
#' `google` rows and convert; rows of the `bing`, `yandex` and `rfc9309` readers
#' are refused, as every other ruleset or backend is.
#'
#' For a file that was read, the decisions are the v1 result's. An `allow`
#' that comes from a failed fetch, such as a 403 under the `google` ruleset,
#' converts to `allowed = NA`, as [allowed_by_robots_url()] gives. The
#' decisions follow the `url_normalization` the result was built with: under the
#' default `"rfc3986"`, `https://example.com/a/../b` is decided as
#' `https://example.com/b`, where [allowed_by_robots_text()] reads it as given.
#' The `matcher_url`, `url_preprocessing_note`, `preprocessing_disagreement` and
#' `disagreement_clients` columns are not carried over.
#'
#' A reader status cell left as `documentation_gap` converts to
#' `allowed = NA` and `decision_source = "policy_documentation_gap"`.
#' Observed HTTP failure codes modeled by `"chatgpt"` and `"claude"`
#' retain their decisions: allow-all becomes `allowed = TRUE` with
#' `decision_source = "policy_allow_all"`; refuse-all becomes FALSE with
#' `decision_source = "policy_disallow_all"`. Fetch evidence remains as
#' fetched, so read `allowed` for the decision, not `fetch_outcome`.
#'
#' A `"claude"` reader row decided by the whole-host refusal of the Claude
#' API (`policy_action = "disallow_all"`, a robots.txt over 500,000 bytes; see
#' [robots_evaluate_text_v1()]) converts to `allowed = FALSE` with
#' `decision_source = "policy_disallow_all"` and no matched line, supplied
#' or fetched. The `policy_note` column is not carried over. Rows built
#' without those readers convert as before.
#'
#' A result saved by an earlier version converts too. What that version did not
#' record is `NA`.
#'
#' @param x A `robots_engine_decisions_v1` object using the Google policy and
#'   Google matcher backend for every row.
#'
#' @return A legacy `robots_decisions` object.
#' @examples
#' # Build a v1 engine result offline, then adapt it for a legacy consumer.
#' engine <- robots_evaluate_text_v1(
#'   "user-agent: *\nDisallow: /private\n",
#'   c("https://example.com/page", "https://example.com/private"),
#'   robots_product_token = "my-bot",
#'   robots_policy_ruleset = "google",
#'   matcher_backend = "google"
#' )
#' engine$results[c("url", "url_decision", "reason")]
#'
#' # The adapter collapses the three-valued `url_decision` into the legacy
#' # logical `allowed`, and carries `reason` over as `decision_source`.
#' legacy <- as_legacy_robots_decisions_v1(engine)
#' class(legacy)
#' legacy$results[c("url", "allowed", "decision_source", "matched_rule_type")]
#' @export
as_legacy_robots_decisions_v1 <- function(x) {
  if (!inherits(x, "robots_engine_decisions_v1")) {
    robots_abort(
      "`x` must be a `robots_engine_decisions_v1` object.",
      "robotstxtr_invalid_engine_result"
    )
  }
  result <- x$results
  if (any(result$robots_policy_ruleset != "google") ||
        any(result$matcher_backend != "google")) {
    robots_abort(
      "The legacy adapter requires the Google policy and matcher backend.",
      "robotstxtr_incompatible_legacy_adapter"
    )
  }
  evidence_index <- match(result$source_id, x$evidence$source_id)
  final_status <- x$evidence$final_http_status[evidence_index]
  legacy_status <- x$evidence$legacy_http_status[evidence_index]
  source_kind <- x$evidence$source_kind[evidence_index]
  matched <- result$matcher_status == "evaluated"
  # A status cell an agent reader leaves unmeasured (ROBO-uyfryhlz) is no
  # decision. Only a chatgpt or
  # claude row carries this source; every other row converts as before.
  preset_gap <- result$policy_status == "documentation_gap" &
    result$policy_source == agent_preset_policy_source_v1()
  # A 404 past the five redirects Google follows is not one it saw: like a
  # chain the fetch itself stopped there, it converts to `fetch_unknown`.
  past_limit <- !is.na(result$policy_reason) &
    result$policy_reason == "redirect_over_budget_as_404"
  missing <- !is.na(final_status) & final_status %in% c(404L, 410L) &
    !preset_gap & !past_limit
  supplied <- !is.na(source_kind) & source_kind == "supplied"
  input_invalid <- result$reason == "input_invalid"
  allowed <- rep(NA, nrow(result))
  allowed[matched] <- result$url_decision[matched] == "allow"
  allowed[missing] <- TRUE
  decision_source <- rep("fetch_unknown", nrow(result))
  decision_source[matched] <- result$reason[matched]
  decision_source[missing] <- "missing_allow"
  decision_source[preset_gap] <- "policy_documentation_gap"
  decision_source[input_invalid] <- "input_unknown"
  decision_source[supplied & !matched] <- "fetch_unknown"
  # Claude's whole-host refusal (ROBO-osdvlmma) is a decision, not an
  # unknown fetch: every URL is disallowed. Only a claude reader row carries
  # this action; every other row converts as before.
  refused <- !is.na(result$policy_action) &
    result$policy_action == "disallow_all"
  allowed[refused] <- FALSE
  decision_source[refused] <- "policy_disallow_all"
  observed_allow <- result$policy_reason == "observed_http_allow_all" &
    result$policy_status == "evaluated"
  allowed[observed_allow] <- TRUE
  decision_source[observed_allow] <- "policy_allow_all"
  matched_rule_type <- result$matched_rule_type
  matched_rule_type[!matched] <- "unknown"
  matched_line <- result$matched_line
  matched_line[!matched] <- NA_integer_
  matched_rule_value <- result$matched_rule_value
  matched_rule_value[!matched] <- NA_character_
  fetch_outcome <- rep("input_invalid", nrow(result))
  has_source <- !is.na(evidence_index)
  fetch_outcome[has_source] <- x$evidence$legacy_fetch_outcome[
    evidence_index[has_source]
  ]
  robots_url <- rep(NA_character_, nrow(result))
  http_status <- rep(NA_integer_, nrow(result))
  robots_url[has_source] <- x$evidence$requested_url[evidence_index[has_source]]
  http_status[has_source] <- legacy_status[has_source]
  results <- data.frame(
    input_id = result$input_id,
    url = result$url,
    user_agent = result$robots_product_token,
    allowed = allowed,
    decision_source = decision_source,
    source_id = result$source_id,
    robots_url = robots_url,
    http_status = http_status,
    fetch_outcome = fetch_outcome,
    error_stage = result$error_stage,
    error_class = result$error_class,
    error_message = result$error_message,
    matched_line = matched_line,
    matched_rule_type = matched_rule_type,
    matched_rule_value = matched_rule_value,
    stringsAsFactors = FALSE
  )
  evidence <- x$evidence
  # A result saved by robotstxtr 0.3.1 has no connect timeout (#146).
  if (is.null(evidence$acquisition_connect_timeout_seconds)) {
    evidence$acquisition_connect_timeout_seconds <- rep(
      NA_real_, nrow(evidence)
    )
  }
  body_size <- rep(NA_integer_, nrow(evidence))
  present <- which(evidence$body_present)
  body_size[present] <- evidence$stored_bytes[present]
  robots <- data.frame(
    source_id = evidence$source_id,
    source_type = evidence$source_kind,
    robots_url = evidence$requested_url,
    effective_url = evidence$effective_url,
    http_status = evidence$legacy_http_status,
    fetch_outcome = evidence$legacy_fetch_outcome,
    redirect_count = evidence$redirect_count,
    body_size = body_size,
    timeout = evidence$acquisition_timeout_seconds,
    max_bytes = evidence$acquisition_max_bytes,
    error_stage = evidence$error_stage,
    error_class = evidence$error_class,
    error_message = evidence$error_message,
    # The evidence frame keeps no Retry-After (ROBO-cthdyvlk) and no
    # Content-Type or content flag (ROBO-nhuirvrd): not available.
    retry_after = rep(NA_character_, nrow(evidence)),
    retry_after_seconds = rep(NA_real_, nrow(evidence)),
    content_type = rep(NA_character_, nrow(evidence)),
    content_flag = rep(NA_character_, nrow(evidence)),
    # Nor Content-Encoding (ROBO-rozvglkd) or the cache fields
    # (ROBO-zleohwyz): not available.
    content_encoding = rep(NA_character_, nrow(evidence)),
    cache_header_na_frame(nrow(evidence)),
    # A cut 2xx body (ROBO-ldpahknv); FALSE where the evidence has no value.
    body_truncated = !is.na(evidence$body_truncated) &
      evidence$body_truncated,
    # The evidence keeps both, so the legacy frame carries them as
    # robots_fetch() does (ROBO-bsloeclp).
    terminal_redirect_reason = evidence$terminal_redirect_reason,
    safety_block_reason = evidence$safety_block_reason,
    redirect_limit = evidence$redirect_limit,
    connect_timeout = evidence$acquisition_connect_timeout_seconds,
    stringsAsFactors = FALSE
  )
  # The evidence's hop log, as robots_fetch() carries it (ROBO-cscdbael).
  robots$redirect_hops <- evidence$redirect_hops
  robots$body <- evidence$body
  new_robots_decisions(results, robots)
}

#' @rdname robots_display
#' @export
print.robots_engine_decisions_v1 <- function(x, ...) {
  result <- x$results
  display_header(x)
  if (display_has_rows(result)) {
    cat("  decisions: ", display_tally(result$url_decision), "\n", sep = "")
    display_preview(result[c(
      "input_id", "robots_policy_ruleset", "matcher_backend",
      "policy_status", "matcher_status", "url_decision", "reason"
    )])
    # A claude whole-host refusal says so in plain words, once per refused
    # source (ROBO-osdvlmma), named by its row in `evidence`: the caller may
    # have chosen its ID. An object built before the column has no notes.
    if (!is.null(result$policy_note)) {
      noted <- !is.na(result$policy_note)
      notes <- unique(result[noted, c("source_id", "policy_note")])
      source_row <- match(notes$source_id, x$evidence$source_id)
      for (k in seq_len(nrow(notes))) {
        cat("Note (evidence row ", source_row[[k]], "): ",
            notes$policy_note[[k]], "\n", sep = "")
      }
    }
    # Each distinct group note once (ROBO-bqfdoimn). An object built before
    # the column has none.
    if (!is.null(result$group_note)) {
      for (note in unique(result$group_note[!is.na(result$group_note)])) {
        cat("Group note: ", note, "\n", sep = "")
      }
    }
    display_hint(x, "results", "evidence")
  }
  invisible(x)
}
