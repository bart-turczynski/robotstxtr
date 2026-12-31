# Context: robotstxtr's domain words

A glossary of the words this package's code, tests and design docs use with a
fixed meaning. The contract each word belongs to is linked; this file only
names things.

## Evaluation

**Engine-aware evaluation.** `robots_evaluate_text_v1()` and
`robots_evaluate_url_v1()`: each row is evaluated under an explicit policy
ruleset and an explicit matcher backend, chosen independently
([design/engine-contract-v1.md](design/engine-contract-v1.md)).

**Policy ruleset.** The vendor reading of a fetch outcome (a 404, a 5xx, a
cut body): `google`, `yandex`, `rfc9309`, `bing` or `assumed_rfc9309`. It
decides whether the rules are used at all (`policy_action`).

**Evidence.** The neutral record of how a robots.txt was acquired, one row
per source, apart from any decision (`$evidence`).

## Readers

**Reader.** A parser of robots.txt together with its policy cells: which
statuses and sizes it uses, and which steps it takes on a URL. The public
readers are `google`, `bing`, `yandex`, `rfc9309`, `chatgpt`, `claude` and
`gemini`; the last three read a file with Google's parser. Which groups apply
depends on the product token, which is asked beside the reader and is not part
of it ([design/reader-token-model.md](design/reader-token-model.md)).

**Reader view.** How one parser other than Google's reads and groups a file,
from its own parse of it. The validator takes them all from one source,
`engine_views()`, which parses a body once per view and only when asked. The
views are `yandex`, `rfc9309` and three of Bing's: `bing` for any token but its
crawlers', and `bingbot` and `adidxbot`, whose parse can hold lines the first
does not. Google's own reading is the Google body reading.

## Matching

**Matcher backend.** The engine that matches a URL against robots.txt rules
under one vendor's semantics: `google`, `yandex`, `rfc9309` or `bing`. A
backend is available or `capability_unavailable`; an unavailable backend is
never routed to another.

**Matcher registry.** `engine_matcher_registry_v1()`: per backend, its exact
revision, its availability and, when available, its matcher adapter. The
evaluator reads it once per call and dispatches on its entries alone.

**Matcher adapter.** A backend's one entry point,
`callable(bodies, urls, product_tokens)`, called once per evaluation with
every row that backend matches. It returns a decision frame. In the Google,
Yandex and Bing adapters the matcher parses each distinct body once; Google's
line collector reads each body that has a matched row once more.

**Decision frame.** What an adapter returns: one row per input row, in input
order, with the twelve columns of `matcher_decision_columns_v1()`. The
evaluator checks its row count and columns and scatters its rows back.

**Row matcher.** A function that matches one row,
`function(body, url, product_token)`, such as `match_google_v1()`. It is
never dispatched to directly; `match_google_v1()` is the reference the Google
adapter's batch must equal row for row.

**Product token.** The robots.txt `User-agent:` group selector a row is
evaluated for. It is never sent as an HTTP header; the HTTP request carries
the fetch user agent instead.

**Supported profile.** One of the closed set of product tokens a
`bounded_profiles` backend (Yandex, Bing) accepts. Any other token leaves the
row undecided (reason `unsupported_product_token` on Yandex,
`unsupported_profile` on Bing); it is not an error.

## Redirects

**Redirects followed.** The redirects a fetch acted on (`redirect_count`),
one whose target then failed or was refused by its address included.

**Redirects met.** Those followed, and the one the fetch stopped at without
following it, such as the sixth under a `redirect_limit` of five. A 3xx that
names no target adds none, nor does one left when `max_requests` ran out. Six followed and five followed with a sixth
pending both met six, so this count alone does not say how a chain ended.

**Fetch limit.** The caller's `redirect_limit`, five by default. It decides
how far the fetch goes and nothing else.

**Recommended minimum.** The five consecutive redirects RFC 9309 section
2.3.1.2 asks crawlers to follow at least. It is not a maximum.

**Reader limit.** How many redirects one ruleset's engine or one AI reader
follows (`robots_engine_contract_v1()$redirect_limits`); the RFC 9309 rulesets
have none.

**Redirect reach.** What a chain says of one reader (`redirect_reach_v1()`):
`cut_short` when the fetch limit stopped it before five were followed,
`past_engine_limit` when it met more than the reader follows,
`fetch_exhausted` when the fetch limit stopped it where the reader could go
on, `within_limit` otherwise.

## Bodies

**Cut body.** A 2xx body stored only up to `max_bytes` (`body_truncated` in
the evidence). Only the `google` ruleset with the `google` backend matches
one, and only once it holds the whole Google window; its partial last line is
dropped first.

**Google window.** The first 512,000 bytes of a body, which Google's matcher
reads; a longer body is matched on its complete lines inside the window and
flagged `matcher_body_truncated`.

**Bing window.** The first 512,000 bytes of a body, which the package's Bing
matcher reads, on the same complete lines as the Google window. Bing documents
no limit: Bingbot was observed to stop between 500,100 and 512,000 bytes.

**Google body reading.** What Google's parser and matcher take from a
robots.txt body: its lines, their field names and values, the agent tokens and
the groups. It covers the whole body and marks which lines lie inside the
Google window; callers get only those unless they ask for the rest. How Bing,
Yandex and RFC 9309 read the body is not part of it.
