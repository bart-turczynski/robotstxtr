# The RFC 9309 matcher and its decision basis (ROBO-tcgppljp)

Status: specification, 2026-11-29, for the maintainer's review, revised the same day after two
reviews. Implemented 2026-12-04 by U-match (ROBO-tcgppljp, `R/match-rfc9309-v1.R`, schema
revision `2026-12-04.1`), the code unit of section 9; its amendments are dated in 8.4, and those of 2026-12-31 (#245) where they stand. Code claims
were checked against origin/main 1ec2c57. RFC 9309, RFC 3986, RFC 3629 and RFC 5234 are quoted
from the RFC Editor's plain-text copies. Each quote joins the text's wrapped lines with one space,
and a word the text file splits at a hyphen (`user-` / `agent`) is joined back. A quote from a
figure's table cell joins the cell's lines the same way. An ABNF production is quoted without its
`;` comments, except in `del_octet`, where the comments are the point, and in 4.8.

MUST, MUST NOT, SHOULD and MAY in this document's own requirements carry their RFC 2119 meaning,
as in `design/engine-contract-v1.md`. In quotes, they are the RFC's.

## 1. Purpose and scope

The `rfc9309` reader is public (`engine_readers_ids_v1()`), but it has no matcher.
`engine_matcher_registry_v1()` registers the `rfc9309` backend with
`revision = "capability-unavailable-v1"`, `availability = "capability_unavailable"` and
`callable = NULL`. So `evaluate_rows_v1()` gives every row that reaches matching
`matcher_status = "capability_unavailable"` and `reason = "matcher_capability_unavailable"`.

This spec defines that matcher. The maintainer decided on 2026-11-29: one `rfc9309` reader that
always decides, plus a column that says how firmly the RFC settles each answer. There is no second
MUST-only reader and no third `url_decision` value. A MUST-only view is a filter on the column.

The matcher answers one question: given a robots.txt body, a URL and a product token, does
RFC 9309 allow or disallow the URL? It answers it for every row on the `rfc9309` backend that
reaches matching, under any ruleset. That includes `assumed_rfc9309` rows and reader-less rows
that pair another ruleset with the `rfc9309` backend (`design/reader-token-model.md` §2.4).

It never answers the fetch questions. Redirects (§2.3.1.2), "unavailable" and "unreachable"
statuses (§2.3.1.3, §2.3.1.4) and caching (§2.4) stay with the policy cells, which are already
sourced clause by clause (`design/engine-profiles.md` §4). They need inputs beyond a body, a URL
and a token. A row whose policy cell decides before the matcher keeps doing so, and gets no basis.

Two passages of the RFC are not used as rules:

- §3 says "Out-of-bound characters should be rejected as invalid, which limits the available
  attack vectors that attempt to compromise the system." The key words count "when, and only
  when, they appear in all capitals" (§1.1). This "should" is lowercase, so it is advice, not a
  requirement, and it does not exclude any reading below.
- §5.2's example is broken. It says "/example/page/disallowed.gif MUST be used for the URI
  example.com/example/page/disallow.gif.", but the rule `/example/page/disallowed.gif` does not
  match `/example/page/disallow.gif`. No test pins §5.2 verbatim. A test may pin it with the URI
  corrected to `/example/page/disallowed.gif`, and must say so.

## 2. The basis column

### 2.1 The rule

The results gain `rfc9309_basis`, with three values: `required`, `recommended` and `choice`. It
is computed from a published reading model:

- `C` is the documented set of complete permitted readings. A reading fixes one choice at every
  variant point in section 4. A reading is in `C` when it respects every MUST, and it may depart
  from a SHOULD.
- `R` ⊆ `C` is the set of readings that follow every SHOULD. `R` is never empty.
- The reader uses one reading `p` ∈ `R`. Its answer on the row is `d`.
- `rfc9309_basis` is `required` iff every reading in `C` gives `d`.
- Otherwise it is `recommended` iff every reading in `R` gives `d`.
- Otherwise it is `choice`.

So `recommended` means a SHOULD settles the answer: only a reading that departs from a SHOULD can
change it. `choice` means a MAY, a silent point or a textual conflict picks it: two readings that
follow every SHOULD disagree. The mixed case is `choice` too. If SHOULD-following readings still
disagree because of a silent point, picking one of them does not make the answer `recommended`.

The basis is never "the strongest keyword the matcher passed on the way". A MUST step followed by
a discretionary step does not give a `required` answer.

### 2.2 Every reading reruns the whole chain

Each reading is evaluated from the body bytes up: decoding and line splitting, record parsing,
grouping, group selection, canonicalization of the rules and the URL, matching, specificity and
the tie. No step reuses another reading's intermediate result. Encoding can change which patterns
match, their specificity, whether two rules are equivalent and so which tie rule applies. A cached
score from one reading is wrong for the next.

### 2.3 What `required` means

`required` means the answer is invariant over the published reading model, `C` as section 4
defines it. It is not a proof that every conforming implementation gives that answer. The RFC
does not close the set of recoveries from malformed input, and it does not resolve its own textual
conflicts. A reader can always invent a recovery this model does not list. Where the model keeps a
single reading for a point the RFC leaves open, section 4 says so. The contract text for the
column MUST carry this caveat.

### 2.4 Computing it at run time

The full product of section 4's readings has billions of combinations. The matcher does
not enumerate it per row. Each variant point has a trigger. A trigger is a predicate on one
combination's evaluation: the lines, groups, rules, canonical forms and matches that combination
produces for the row's body, URL and token. It is not a predicate on `p`'s evaluation alone.

The trigger contract: if a point's trigger is false under a combination `X`, then setting that
point to any of its readings in `X` gives the same answer as `X` and leaves every other point's
trigger with the same value. A trigger MUST meet the contract; when in doubt it fires. A trigger
that fires without need only costs time. A trigger that misses a case makes the basis claim too
much.

For each row:

1. Evaluate the row under `p`. Its answer is `d`.
2. Let `T` be the points whose trigger holds under `p`.
3. Close `T`. Evaluate every combination of the readings of the points in `T`, with every other
   point at its `p` reading, each combination a full rerun (2.2). Add to `T` every point whose
   trigger holds under any of those combinations. Repeat until `T` stops growing. It stops,
   since there are finitely many points.
4. If `T` is empty, the basis is `required`.
5. Otherwise apply 2.1 to the answers of every combination over the closed `T`. A combination is
   in `R` when every point's reading in it is in that point's `R`.

Step 3 is what catches interactions. Take `Allow: /a` and `Disallow: /A` under `User-agent: *`, URL
`/a`. Under `p` only `path_case` fires: the disallow rule matches with letters folded. Under
`path_case = insensitive` both rules match, so `specificity` and `tie` fire too. The closed `T`
holds all three, and `insensitive` with `tie = disallow_all` disallows. Every reading in `R` is
case sensitive and allows, so the basis is `recommended`. Without step 3 the row would wrongly
come out `required`.

Why the closed `T` is enough: take any complete reading `Y`. Start from `Y`'s readings on `T` and
`p` elsewhere, then move the other points to `Y`'s readings one at a time. Each of them has a
false trigger at the start, by the closure, and by the contract each move keeps the answer and
keeps the remaining triggers false. So `Y`'s answer is among the answers step 5 sees.

One point is computed conservatively unless the code enumerates it in full (`parse_limit`, 4.3):
its basis can only understate, never overstate. Section 8 tests the triggers and the contract.

The results also gain `rfc9309_basis_points`: the ids of the triggered points whose readings
changed the answer, joined by `"; "` in section 4's order. A point is listed when two evaluated
combinations that differ at that point alone give different answers. It is `NA` when the basis is
`required`. A `choice` answer is hard to use without knowing which point made it one.

Both columns are `NA` on every row the rfc9309 matcher did not decide: other backends, policy
decided rows (`not_needed`), partial evidence and input-invalid rows.

**Amendment (2026-12-05, review round 1): the evaluation ceiling.** Step 3 has no bound of its
own: each point that joins `T` multiplies the combinations, and a body whose closure reaches a
dozen points took minutes a row. The matcher caps the evaluations one row may make at a package
constant `C` (`rfc9309_closure_ceiling_v1()`), counting `p`'s evaluation and every evaluation
in every closure round and in the final classification; a combination already evaluated for the
row is not counted again. Each round evaluates every combination over `T`, which holds every
earlier round's, so after a round the row has made exactly the product, over the points in `T`,
of their readings counts in `C`. Since `T` only grows, once that product passes `C` finishing is
impossible, so the matcher checks it before each round and stops at once, without evaluating
further. A stopped row keeps the decision `d` from `p`; its `rfc9309_basis` is `choice`, and
its `rfc9309_basis_points` lists the points of `T` discovered so far, in section 4's order,
followed by the marker `closure_limit`, always last (after `parse_limit` too). On such a row
`choice` means "the stronger basis was not established", not "readings disagree": the answer
may hold under every reading.

`C` is 512. It was chosen after the closure's stages were cached per body, rule and target, by
measurement on the development machine: a full grid of combinations costs about 1.6 ms an
evaluation on a 110-line body (512 evaluations, 0.8 s) and 5 to 7 ms on a 420-line body when
line-stage points vary (512 evaluations, about 3 s). 512 is the largest power of two from 512
to 4,096 at which a row at the ceiling costs under about a second on the smaller body; no
power of two in that range does on the larger. No manifest row reaches the ceiling.

**Amendment (2026-12-25): the work limit.** The ceiling bounds how many evaluations a row makes,
not what one costs. A file made for it, thousands of `*` against a long path, took minutes within
the ceiling. So the matcher also counts the work of a row's rule matches and stops the closure once
the count passes a second constant, `W` (`rfc9309_work_limit_v1()`). A row stopped this way is
reported as one the ceiling stops: the decision `d` from `p`, `choice`, and the points of the last
finished round followed by `closure_limit`.

- **The unit** is about 100 ns of CPU time on the machine it was measured on. The matcher counts its
  own steps where it makes them, so no kind of rule is left out: a fixed part for each rule and
  for each `*`, `$` and literal of it, and a fifth of a unit for each position of the target that a
  step looks at. An `=` or a `/` is a literal of its own under the readings of `reserved_class`
  that depend on where it stands. Ruling out the rules that cannot match, because the target lacks
  one of their literals, counts too. A match kept from an earlier evaluation of the row is not
  counted again.
- **Work, not time.** The count depends on the file, the URL and the token alone, so the basis is
  the same on every machine, and in every order of a batch's rows.
- **What it does not bound.** `p`'s own evaluation always runs in full, since it gives the
  decision: the count is checked before each further one, so a row can pass `W` by one evaluation.
  Not counted either is the work of the other stages, and of splitting the rules into tokens: the
  ceiling and the parse limit bound it, and a line is read again only under a reading of a point it
  can fire: 72 times at most for one reading of the file's bytes, however many evaluations the row
  makes.

`W` is 100 million, about 10 seconds when it was chosen. Of the 643,528 distinct files in the million-robots crawl of
November 2026, the 420 with the most rules and `*` were evaluated for `/`, a URL with a query and up
to eight paths made from their own rules, the longest of 1,838 octets. An earlier form of the
count, which charged long literals more, gave 13.9 million at most. The four files that needed the
most then were measured again with the count above: 6.1 million for that longest path, 16 times less
than `W`, and 4.7 million for a path of 15 octets. Nor does any manifest row reach `W`.

The costs an evaluation was given above for choosing `C` are older than the matcher's work of
2026-12-25, which made most evaluations several times cheaper. `C` stays: raising it would change
the basis of real rows.

**Costs since 2026-12-31 (#202, #219).** `C`, `W` and the unit keep their values, since the basis
depends on them, but a unit now costs 10 to 20 ns. Three things changed, none of
them in an answer:

- Rows of one body and token are evaluated together: each reading reads the body once, and the steps
  that read the target take all targets at once. The closure parts rows whose triggers differ, so
  each row's readings, their order and its count are those it has alone.
- The line and group stages work on positions in the body's octets, not line by line, and the match
  of a rule with a target is C++ (`src/rfc9309_binding.cpp`). It decides nothing: it returns the
  counts that the decision reads, and the work.
- Once a row's count has passed `W`, no one reads it. The matcher can finish the evaluation in
  time per rule that grows with the sum of the rule and target lengths. Within one component,
  placing each run of literals as early as possible leaves room for every later run. The last
  run goes as far as it can, subject to a final `$`.

When a literal has different forms in the path and query, the matcher also works backward from
the end of the query. A match can stop in the path, or a `*` or a literal `?` can take the separator.
For each such token the matcher combines the two sides. With a literal `?`, both sides must touch
the separator. Across all matches it keeps the largest literal count and the farthest end separately.
A time limit or an interrupt can still stop the matcher.

## 3. The URL and the rules: canonicalization

### 3.1 The pre-stage stays as ADR 0002 defines it

`url_normalization` stays a target-only pre-stage (ADR 0002 §1, §2). Its output is `matcher_url`,
and the rfc9309 adapter receives that URL like any other adapter. ADR 0002's consequence stands:
"The rule paths in the robots.txt are not normalized." A rule with dot segments still matches only
a URL that keeps them.

What each mode can still change before the matcher sees the URL:

- `"rfc3986"` removes dot segments (RFC 3986 §5.2.4, as ADR 0002 implements it) and drops
  userinfo and the fragment.
- `"whatwg"` applies the WHATWG serialization through `rurl`: a backslash becomes `/`, some bytes
  are percent-encoded, `%2e` dot segments are removed, and so on.
- `"none"` passes the URL byte for byte.

These are pre-stage effects. They describe the client that sends the request, not a reading of
RFC 9309, so they never enter the basis. The `preprocessing_disagreement` pass (ADR 0002 §7)
runs on rfc9309 rows as on any other. The basis is computed for the row's own `matcher_url` only.

### 3.2 The matcher canonicalizes both sides, in every mode

§2.2.2 gives two MUSTs before comparison:

- "Octets in the URI and robots.txt paths outside the range of the ASCII coded character set, and
  those in the reserved range defined by [RFC3986], MUST be percent-encoded as defined by
  [RFC3986] prior to comparison."
- "If a percent-encoded ASCII octet is encountered in the URI, it MUST be unencoded prior to
  comparison, unless it is a reserved character in the URI as defined by [RFC3986] or the
  character is outside the unreserved character range."

The matcher applies both inside the adapter, to the target and to every rule, under every
`url_normalization` mode. So the MUSTs hold even under `"none"`. This is the matcher's comparison
form, not URL normalization in ADR 0002's sense: the `matcher_url` column still shows what the
pre-stage produced. ADR 0002 left encoding to the backends ("Encoding stays with the backends");
this is the rfc9309 backend's encoding.

The steps, under `p`:

1. **Target.** From `matcher_url`, take the path, from the first `/` after the authority, or from
   the first `/` before any `?` when there is no authority, as ADR 0002 §4 reads such input (`//h`
   holds one). Keep a `?` and the query. Drop a `#` and everything after it. An empty path is `/`.
2. **Rule operators first.** In a rule, a raw `*` and a raw `$` are operators (§2.2.3). They are
   recognized from the rule's spelling before anything is decoded. `%2A` and `%24` are never
   operators (see the closing paragraph of 4.7).
3. **Octet classes.** Every other octet, on both sides, is put in canonical form by its class.
   Under `p` the form depends only on the octet and its side, never on where it stands, so a `*`
   that spans the target's `?` compares like forms on both sides. The sets are RFC 3986's:
   `unreserved = ALPHA / DIGIT / "-" / "." / "_" / "~"` (§2.3), and `reserved = gen-delims /
   sub-delims`, with `gen-delims = ":" / "/" / "?" / "#" / "[" / "]" / "@"` and `sub-delims =
   "!" / "$" / "&" / "'" / "(" / ")" / "*" / "+" / "," / ";" / "="` (§2.2).
   - Unreserved octets: raw. An escape of one, `%7E` or `%7e`, is decoded on the target side (the
     MUST) and, under `p`, on the rule side too (`rule_decoding`).
   - Non-ASCII octets: encoded as `%HH` (the MUST).
   - Reserved octets: compared as written under `p`. A raw reserved octet equals only itself, and
     an escaped one equals only the same escape, so `/` is not `%2F` and `;` is not `%3B`. RFC 3986
     §2.2: "URIs that differ in the replacement of a reserved character with its corresponding
     percent-encoded octet are not equivalent." The readings that encode some reserved octets as
     data, after Figure 4's second row, are `reserved_class`'s other readings.
   - One exception is fixed by Figure 6: a raw `*` or `$` in the target is compared as `%2A` or
     `%24`. The figure matches the pattern `/path/file-with-a-%2A.html` against the URI
     `https://www.example.com/path/file-with-a-*.html`. A rule cannot hold them raw as data, since
     there they are operators.
   - Other ASCII octets (a space, `"`, `<`, `>`, `\`, `^`, `` ` ``, `{`, `|`, `}` and DEL): encoded
     as `%HH` under `p`, so a raw octet equals its escape (`other_ascii`). DEL is a pattern octet
     under `p` (`del_octet`).
   - A `%` not followed by two hex digits stays a plain `%` under `p` (`lone_percent`), so it does
     not equal `%25`.
   - Every `%HH` the steps keep is written with uppercase hex, and an escape in the input compares
     without regard to the case of its hex digits. RFC 3986 §2.1, which defines the
     percent-encoding §2.2.2 cites: "The uppercase hexadecimal digits 'A' through 'F' are
     equivalent to the lowercase digits 'a' through 'f', respectively." That sentence is about the
     hex digits of the encoding, not scoped to URIs, and §2.2.2 applies that encoding to "robots.txt
     paths" as well as the URI ("percent-encoded as defined by [RFC3986]"), so it reaches rules.
     The next sentence's equivalence of two URIs is not relied on, since a rule is not a URI. That
     is fixed (4.7).
4. **Match.** A rule matches when its canonical pattern matches the canonical target from the
   target's first octet: "The matching MUST start with the first octet of the path." A literal
   compares octet for octet. `*` matches any run of octets, including `/`. `$` asserts the end of
   the target. A pattern with no `$` matches any target it is a prefix of: "The match evaluates
   positively if and only if the end of the path from the rule is reached before a difference in
   octets is encountered."

Under `p`, `Disallow: /*&sort=` blocks `/shop?a=1&sort=price`, `Disallow: /*/private` blocks
`/s?next=/private`, and `Disallow: /*?c` blocks `/a?b?c`. Each rule means what it says, as Google's
matcher reads it too.

Reserved octets are the point the maintainer should review hardest (`reserved_class`, D5). Read
literally, the first MUST encodes every reserved octet, `/` and `?` included. Figure 4, row 1 keeps
`/foo/bar?baz=quz` as is in its "Encoded Path" column, so the text's own example excludes that
reading. The literal reading would also flip `esc-pct2f-rule-slash-url`: the rule `/a%2Fb` would
match the URL `/a/b`, since both would encode to `%2Fa%2Fb`. Every reading this spec keeps in `C`
tells `/` from `%2F` in the path. So `/a/b` is allowed and `/a%2Fb` is disallowed, both
`required`. In the query, the readings differ (`reserved_class`).

### 3.3 The query participates; the fragment does not

Figure 4's first row matches `/foo/bar?baz=quz` with its query, so the query takes part in
matching. That is fixed, not a variant. A reading that matches the path alone is excluded by the
figure. The fragment never takes part. The matcher's input is a request target, which carries no
fragment, and the `rfc3986` and `whatwg` pre-stages already drop it. The RFC says nothing of a
fragment. The model keeps this one reading, under the caveat of 2.3.

## 4. The variant-point register

### 4.1 Reading this register

Each point has an id, the value `rfc9309_basis_points` uses. Each entry gives the clause, the
keyword (MUST, SHOULD, MAY, silent, or textual conflict where the RFC's prose, ABNF or figures
disagree), the readings in `C`, which of them are in `R`, the reader's choice `p` with its reason,
the trigger, a body that isolates the point (section 8 tests it), and the manifest rows it moves.

The permitted set follows one rule: a reading is in `C` unless the RFC's prose, ABNF or a figure
rules it out, and the exclusion is cited. Where the text conflicts with itself, both readings are
in `C`, unless a figure settles it.

Each entry gives its own reason for `p`, so this file stands alone. Many of the choices agree
with an independent reading of the RFC (a Codex consult, 2026-11-29), which section 6 audits
claim by claim. This spec departs from that reading in four places. It keeps the literal "matches
everything" reading of an empty pattern in `C`; that reading proposed "no restriction" too, but
did not list the literal reading. It ignores a leading BOM as a signature, after RFC 3629 §6
(D1). It compares reserved octets as written, where that reading had none of its own (D5). And it
makes hex case a fixed point, after RFC 3986 §2.1 (D6).

Summary, in register order:

| Id | Point | Keyword | Readings in `C` | In `R` | `p` |
| --- | --- | --- | --- | --- | --- |
| `encoding` | a body that is not UTF-8 | MAY | 4 | 4 | no bridge; skip invalid lines |
| `bom` | a U+FEFF at byte 0 | SHOULD and MAY (RFC 3629 §6) | 2 | 2 | ignore it as a signature |
| `nul` | NUL octets | silent | 3 | 3 | the line is malformed |
| `final_line` | a last line with no line end | silent | 2 | 2 | read it |
| `pattern_ws` | a space, tab or control inside a pattern | silent | 3 | 3 | skip the line |
| `del_octet` | DEL, or U+0080 to U+009F, inside a pattern | textual conflict | 3 | 3 | pattern octets |
| `misspelling` | a misspelled `allow`, `disallow` or `user-agent` | MAY | 2 | 2 | no leniency |
| `ua_value` | a `User-agent` value outside `product-token` | silent | 3 | 3 | skip the line |
| `refused_rule` | a rule the reader can't read, after a `User-agent` line | silent | 2 | 2 | it ends the list of agents |
| `pre_group_rule` | a rule outside any group | SHOULD | 2 | 1 | ignore it |
| `wildcard_groups` | several `*` groups | silent | 3 | 3 | merge them all |
| `parse_limit` | the size limit and a cut line | SHOULD + MUST | finite per body | all with a limit | 512,000 bytes, drop the cut line |
| `slashless_star` | a pattern that starts with `*` | textual conflict | 2 | 2 | accept it |
| `slashless_other` | another pattern without a leading `/` | silent | 2 | 2 | skip the rule |
| `inner_dollar` | a `$` that is not last, or several | silent | 4 | 4 | an end assertion |
| `empty_pattern` | `Allow:` or `Disallow:` with no value | silent | 2 | 2 | no restriction |
| `rule_decoding` | an escaped unreserved octet in a rule | silent | 2 | 2 | decode it |
| `reserved_class` | reserved octets as data or as written | textual conflict | 3 | 3 | as written |
| `other_ascii` | ASCII octets neither reserved nor unreserved | silent | 2 | 2 | a raw octet equals its escape |
| `lone_percent` | a `%` without two hex digits after it | silent | 2 | 2 | a plain `%` |
| `star_unit` | what one `*` step consumes | silent | 2 | 2 | octets |
| `path_case` | letter case in matching | SHOULD | 2 | 1 | case sensitive |
| `specificity` | what "most octets" counts | silent | 5 | 5 | literal octets of the canonical pattern |
| `tie` | equal specificity, allow against disallow | SHOULD | 4 | 3 | allow |
| `robots_txt_query` | `/robots.txt` with a query | silent | 2 | 2 | the exact target only |

The line-level points come first because they run first: a reading changes the lines before any
group or rule exists.

### 4.2 Line and record points

#### `encoding`: a body that is not UTF-8

- Clause. §2.3: "The file MUST be UTF-8 encoded (as defined in [RFC3629]) and Internet Media
  Type "text/plain" (as defined in [RFC2046])." §2.2.2: "Implementors MAY bridge encoding
  mismatches if they detect that the robots.txt file is not UTF-8 encoded." Bounded by §2.3.1.5:
  "Crawlers MUST try to parse each line of the robots.txt file. Crawlers MUST use the parseable
  rules."
- Keyword. MAY. The MAY is one sentence: detection, conversion and error recovery are unstated.
- Readings in `C`. `skip` (p): no bridge; a line holding an invalid UTF-8 sequence is malformed
  and skipped. `transcode`: detect a legacy encoding (Latin-1 for stray high bytes, UTF-16 by a
  byte-order mark or by NULs between ASCII letters) and convert to UTF-8 first. `keep`: keep each
  invalid octet as data, so a rule's `\xE9` is compared as `%E9`. `drop`: drop each invalid octet.
- Excluded. A reading that ignores the whole body. §2.3.1.5 requires parsing each line and using
  the parseable rules, so a body with one bad byte cannot lose its good lines.
- In `R`. All four. No SHOULD speaks to encoding.
- `p`. `skip`. Reason: it processes the valid UTF-8 lines and invents no bytes.
- Trigger. The body holds an invalid UTF-8 sequence, or a UTF-16 or UTF-32 byte-order mark, or a
  NUL next to an ASCII letter. `transcode` consumes the byte-order mark it detected the encoding
  by, as RFC 3629 §6 allows ("using the signature to identify the character encoding as
  necessary"), so a UTF-16 body does not reach `bom` with a leading U+FEFF.
- Isolating body. `User-agent: *` LF `Disallow: /caf` `E9` LF, URL `/caf%C3%A9`: `transcode`
  disallows, `p` allows.
- Note. A body that is not UTF-8 does not make every answer on it `choice`. The basis is about
  the answer. `enc-latin1-comment` has its bad byte in a comment, and every reading disallows
  `/a`, so it is `required`.
- Why not Windows-1251 (#147). A path written in Windows-1251 bytes matches its URL under no reading
  here, so that answer is `required`, where the same mistake in Latin-1 is `choice`. `transcode`
  reads stray high bytes as Latin-1 alone. Telling one 8-bit encoding from another takes a guess
  from letter frequencies. The RFC's MAY names no way to do it, so any such guess would be ours,
  and `C` holds readings of the RFC.

#### `bom`: a U+FEFF at byte 0

- Clause. RFC 9309 never mentions a byte-order mark, but §2.3 defines the file's encoding by
  reference: "The file MUST be UTF-8 encoded (as defined in [RFC3629])". RFC 3629 §6: "the
  character U+FEFF appearing at any position other than the beginning of a stream MUST be
  interpreted with the semantics for the zero-width non-breaking space, and MUST NOT be
  interpreted as a signature." And: "When a protocol does NOT forbid use of U+FEFF as a signature
  for a certain protocol element, then implementations SHOULD be prepared to handle a signature
  in that element and react appropriately: using the signature to identify the character encoding
  as necessary and stripping or ignoring the signature as appropriate." And: "U+FEFF in the first
  position of a stream MAY be interpreted as a zero-width non-breaking space, and is not always a
  signature." RFC 9309 forbids no signature.
- Keyword. SHOULD (handle a signature) and MAY (read it as a no-break space), through RFC 3629,
  for a U+FEFF at byte 0. MUST for any other U+FEFF.
- Readings in `C`. `ignore` (p): `EF BB BF` at byte 0 is a signature and is ignored. RFC 3629 §6
  prefers ignoring to stripping: "It is therefore RECOMMENDED to avoid stripping an initial U+FEFF
  interpreted as a signature without a good reason, to ignore it instead of stripping it when
  appropriate (such as for display) and to strip it only when really necessary." For parsing the
  two are one reading: ignoring the signature and stripping it give the same lines. `keep`: it
  stays as text, so the first line's key is not a known one and the line is skipped.
- Excluded. Reading any other U+FEFF as a signature, such as stripping one at the start of a later
  line. RFC 3629's MUST makes it a zero-width no-break space, a character of its line, so a line
  it starts has an unknown key and is skipped under every reading (4.7, other malformed lines).
- In `R`. Both. `ignore` follows the SHOULD; `keep` takes the MAY, which lets the initial U+FEFF be
  read as text, so it departs from no SHOULD.
- `p`. `ignore`. Reason: it handles the signature as the SHOULD asks, and it is Google's behavior,
  which strips a leading BOM (the same parse).
- Another view, not taken. A reader could hold that RFC 9309 forbids a signature, since its ABNF
  has no place for one and RFC 3629 §6 says "A protocol SHOULD forbid use of U+FEFF as a
  signature for those textual protocol elements that the protocol mandates to be always UTF-8".
  Then "any initial U+FEFF in that protocol element MUST be interpreted as a "ZERO WIDTH NO-BREAK
  SPACE"", and `keep` would be the only reading. This spec does not take that view. RFC 3629's
  word is "forbid", and RFC 9309 states no ban. A grammar that lists no signature is not a ban,
  or every protocol with an ABNF would forbid one. That bullet is robots.txt's case: §2.3 mandates
  UTF-8, so RFC 3629 advises RFC 9309 to forbid the signature. It points toward `keep`, not away
  from it, and the HTTP case of RFC 3629's third bullet does not apply to an element whose encoding
  is mandated. But the advice binds the protocol's authors, who did not follow it, not a reader of
  the file. D1 asks the maintainer to choose.
- Trigger. The body, after the `encoding` reading's decoding, starts with `EF BB BF`.
- Isolating body. `EF BB BF` `User-agent: *` LF `Disallow: /a` LF, URL `/a`: `p` disallows; `keep`
  allows, since the rule is then outside any group (`pre_group_rule`). So `/a` is disallowed,
  `choice`.
- Note. In `EF BB BF EF BB BF User-agent: *`, only the first U+FEFF is at byte 0. The second is a
  no-break space under every reading, so the line is skipped either way.

#### `nul`: NUL octets

- Clause. None directly. NUL is `%x00`, outside `UTF8-char-noctl`, so a line holding one fits no
  production. Bounded by §2.3.1.5.
- Keyword. Silent.
- Readings in `C`. `malformed` (p): the line is skipped. `truncate`: the line ends at its first
  NUL. `strip`: every NUL is removed before line splitting.
- In `R`. All three.
- `p`. `malformed`. Reason: it treats a NUL like any octet outside the grammar, and it neither
  invents a shorter rule (`truncate`) nor joins octets the file kept apart (`strip`).
- Trigger. The body holds a NUL.
- Isolating body. `User-agent: *` LF `Disallow: /a` NUL `b` LF, URL `/a`: `truncate` disallows,
  `p` and `strip` allow.

#### `final_line`: a last line with no line end

- Clause. ABNF: `EOL = *WS [comment] NL`, and every `rule` and `startgroupline` ends in `EOL`. §2.1:
  "The group is terminated by a user-agent line or end of file." §2.3.1.5, as above.
- Keyword. Silent. The ABNF ends every line with `NL`, so a last line without one is outside the
  grammar. The prose lets a group end at the end of the file, but a group whose last line ends in
  `NL` also ends there, so the two do not contradict each other. Neither says what to do with the
  unterminated line.
- Readings in `C`. `read` (p): an otherwise valid last line is read. `drop`: a line without `NL`
  is outside the grammar and skipped.
- In `R`. Both.
- `p`. `read`. Reason: §2.1's "end of file" and §2.3.1.5's "MUST try to parse each line".
- Trigger. The body does not end in CR or LF, and its last line is a rule or a `User-agent` line.
- Isolating body. `User-agent: *` LF `Disallow: /a` with no final LF, URL `/a`: `drop` allows.

#### `pattern_ws`: a space, tab or control inside a pattern

- Clause. ABNF: `path-pattern = "/" *UTF8-char-noctl` and `UTF8-1-noctl = %x21 / %x22 / %x24-7F`
  exclude the space (`%x20`), the tab, `#` and the controls `%x00-1F`. DEL (`%x7F`) is inside the
  range; it is `del_octet`. `EOL = *WS [comment] NL` makes trailing white space part of the line
  end, so `Disallow: /a ` is the pattern `/a` (fixed, 4.7).
- Keyword. Silent for an inner space, tab or control `%x01-08`, `%x0B-0C` or `%x0E-1F` (NUL is
  `nul`; CR and LF end the line).
- Readings in `C`. `skip` (p): the line is malformed. `cut`: the pattern ends at the first such
  octet and the rest is ignored. `keep`: the octet stays in the pattern as data, then goes
  through 3.2.
- In `R`. All three.
- `p`. `skip`. Reason: the line fits no production, and `skip` is the one recovery this model
  applies to every such line (4.7, other malformed lines). `cut` would invent a shorter rule,
  `keep` a longer one than the grammar allows.
- Trigger. A pattern holds a space, a tab or one of those control octets before its line end.
- Isolating body. `User-agent: *` LF `Disallow: /a b` LF, URL `/a`: `cut` disallows.

#### `del_octet`: DEL, or U+0080 to U+009F, inside a pattern

- Clause. ABNF: "UTF8 derived from RFC 3629, but excluding control characters", the comment over
  `UTF8-char-noctl = UTF8-1-noctl / UTF8-2 / UTF8-3 / UTF8-4`; `UTF8-1-noctl = %x21 / %x22 / %x24-7F
  ; excluding control, space, "#"`; and `UTF8-2 = %xC2-DF UTF8-tail`. The range `%x24-7F` holds DEL
  (`%x7F`), and `UTF8-2` holds U+0080 to U+009F (`%xC2 %x80-9F`). The comments say that the
  productions exclude controls, and all of these are controls. §2.3.1.5: "Crawlers MUST use the
  parseable rules."
- Keyword. Textual conflict, between the ranges and their own comments.
- Readings in `C`. `octet` (p): they are pattern octets, as the ranges say. DEL is compared through
  3.2 as an other-ASCII octet (`other_ascii`), the others as non-ASCII octets. `control`: DEL is a
  control, as the comment on its own range says, and the line goes through `pattern_ws` like a line
  holding a tab. `control_c1`: so are U+0080 to U+009F, as the comment on the whole says.
- In `R`. All three.
- `p`. `octet`. Reason: the ranges are the formal syntax and the comments explain them. Under the
  ranges, a line with such a character is a parseable rule, and §2.3.1.5's MUST says to use it.
- Trigger. A pattern holds `%x7F`, or `%xC2` followed by `%x80-9F`.
- Isolating bodies. `User-agent: *` LF `Disallow: /a` DEL `b` LF, URL `/a%7Fb`: `p` disallows;
  `control` with `pattern_ws = skip` allows. `User-agent: *` LF `Disallow: /a` `C2 85` LF, URL
  `/a%C2%85`: `p` disallows; `control_c1` with `pattern_ws = skip` allows.
- Until 2026-12-31 the point had DEL only, so the second body was `required` (#245).

#### `misspelling`: a misspelled `allow`, `disallow` or `user-agent`

- Clause. §2.2.4: "Crawlers MAY be lenient when interpreting other records. For example, crawlers
  may accept common misspellings of the record."
- Keyword. MAY, of ambiguous reach. The sentence is about "other records". Whether its leniency
  reaches a misspelled defined record (`Dissallow`) is not said.
- Readings in `C`. `none` (p): only the exact keys count. `one_edit`: a key one ASCII-letter edit
  (one insertion, deletion, substitution, or swap of adjacent letters) from `allow`, `disallow` or
  `user-agent`, and from no other of them, is read as that key. The model needs a closed set, and
  "common misspellings" gives none, so this one is the model's. A wider leniency is outside it
  (2.3).
- In `R`. Both.
- `p`. `none`. Reason: the reader enables no extension.
- Trigger. A line's key is one ASCII-letter edit from a defined key.
- Isolating body. `User-agent: *` LF `Dissallow: /a` LF, URL `/a`: `one_edit` disallows.

The other half of §2.2.4 is fixed, not a variant: "Crawlers MAY interpret other records that are
not part of the robots.txt protocol" and "Parsing of other records MUST NOT interfere with the
parsing of explicitly defined records in Section 2. For example, a "Sitemaps" record MUST NOT
terminate a group." The model reads two things from this. An unknown record keeps the parser's
state, so `Crawl-delay` between two `User-agent` lines does not split them. And no reading lets
another record change an allow or disallow answer, since §2.2.2's MUSTs define the answer from the
`allow` and `disallow` rules alone. A reading where `Noindex: /x` blocks `/x` is outside `C`
(decision D9).

### 4.3 Group points

#### `ua_value`: a `User-agent` value outside `product-token`

- Clause. ABNF: `startgroupline = *WS "user-agent" *WS ":" *WS product-token EOL`,
  `product-token = identifier / "*"`, `identifier = 1*(%x2D / %x41-5A / %x5F / %x61-7A)`.
  §2.2.1: "The product token MUST contain only uppercase and lowercase letters ("a-z" and "A-Z"),
  underscores ("_"), and hyphens ("-")."
- Keyword. Silent. The MUST binds the crawler's own token. How a file value such as
  `Googlebot/2.1`, `Foo Bot`, `Bot2`, `*bot`, `googlebot*` or `Mozilla/5.0 (compatible; X)` is read
  is a recovery question.
- Readings in `C`. `skip` (p): the line is malformed, skipped, and the state is kept. `prefix`: the
  value is cut to its longest prefix that is a `product-token` (`Googlebot/2.1` names `Googlebot`,
  `*bot` names `*`), and an empty prefix names no crawler. `opaque`: the line starts a group that no
  token matches.
- Excluded. Searching the value for an embedded token (`Mozilla/5.0 (compatible; X)` naming `X`).
  §2.2.1's substring SHOULD is about "the identification string that the crawler sends to the
  service", not the file.
- In `R`. All three.
- `p`. `skip`. Reason: the line fits no production, so it is skipped like any malformed line, and
  no token is guessed out of an invalid value.
- Trigger. A `User-agent` line's value is not a `product-token`.
- Isolating body. `User-agent: *` LF `Disallow: /b` LF `User-agent: FooBot/1.0` LF `Disallow: /a`
  LF, token `FooBot`, URL `/a`: `skip` and `prefix` disallow (the rule joins `*`, or FooBot's own
  group), `opaque` allows.

The caller's token is never in question. The facades refuse a token outside `identifier` on the
`rfc9309` backend before any fetch (schema revision `2026-11-22.1`), so the matcher only sees
valid tokens.

#### `refused_rule`: a rule the reader can't read, after a `User-agent` line

- Clause. §2.1 calls a rule "A line with a key-value pair that defines how a crawler may access
  URIs.", and the ABNF `group` lists only lines that fit its grammar. Neither says what a line
  that is recognizably a rule (`allow` or `disallow`, then a colon) does to its group when its value
  can't be read: white space inside, no leading `/`, a byte that is not UTF-8, a NUL.
- Keyword. Silent.
- Readings in `C`. `ends_agents` (p): it has no effect of its own, but ends the list of `User-agent`
  lines, so the next one starts a new group. `ignored`: it is as if it were not there, and a
  `User-agent` line after it joins the agents before it.
- In `R`. Both.
- `p`. `ends_agents`. This is our reading, not the RFC's. Reason: a typo must not hand one crawler
  another crawler's rules. With `Disallow: /my folder/` as its only rule, a crawler would get the
  `Disallow: /` of the next. The matchers of Google (a rule sets `seen_separator_` whatever its
  value), Bing and Yandex do the same. Until 2026-12-26 `p` was `ignored`, without a point (#136).
- What does not end the list. A line with an unknown key or `Sitemap` (4.7), and a misspelled rule
  key unless `misspelling` reads it. A `User-agent` line that is skipped changes nothing either.
- Trigger. A refused rule stands between two `User-agent` lines with no rule that is read.
- Isolating body. `User-agent: a` LF `Disallow: b` LF `User-agent: *` LF `Disallow: /` LF, token
  `a`, URL `/x`: `ignored` disallows.

#### `pre_group_rule`: a rule outside any group

- Clause. §2.2.2: "The crawler SHOULD ignore "disallow" and "allow" rules that are not in any group
  (for example, any rule that precedes the first user-agent line)."
- Keyword. SHOULD.
- Readings in `C`. `ignore` (p). `global`: such a rule is read as if under `User-agent: *`. The
  RFC names no alternative; this one stands for the departures.
- In `R`. `ignore`.
- `p`. `ignore`. Reason: the SHOULD.
- Why a crawler with a group of its own is not touched (#147). `global` puts the rule under
  `User-agent: *`, and a crawler obeys that group only when no group names it. So with a rule
  before the first group and then a group for `FooBot`, the answer for FooBot is `required`, where
  a crawler that no group names gets `recommended`. A reading that adds such rules to every group
  would go against §2.2.1's MUST, which gives a crawler the rules of its group.
- Trigger. A rule outside any group, including one left outside by a skipped line.
- Isolating body. `Disallow: /a` LF `User-agent: *` LF, URL `/a`: `global` disallows, so `/a` is
  allowed, `recommended`.

#### `wildcard_groups`: several `*` groups

- Clause. §2.2.1: "If there is more than one group matching the user-agent, the matching groups'
  rules MUST be combined into one group and parsed according to Section 2.2.2." and "If no
  matching group exists, crawlers MUST obey the group with a user-agent line with the "*" value,
  if present."
- Keyword. Silent. The merge sentence covers groups that match the token. The fallback sentence
  says "the group", singular.
- Readings in `C`. `merge` (p): merge every `*` group. `first`: the first `*` group only. `last`:
  the last only.
- In `R`. All three.
- `p`. `merge`. Reason: the natural extension of the combining rule, and what
  `exact_else_wildcard` already means in this package (5).
- Trigger. No group names the token, and the body has two or more `*` groups.
- Isolating body. `User-agent: *` LF `Disallow: /a` LF LF `User-agent: *` LF `Disallow: /b` LF,
  URL `/b`: `first` allows.

`*` groups are never added to a token's own groups. §2.2.1 reads `*` only "If no matching group
exists". That is fixed.

#### `parse_limit`: the size limit and a cut line

- Clause. §2.5: "Crawlers SHOULD impose a parsing limit to protect their systems; see Section 3.
  The parsing limit MUST be at least 500 kibibytes [KiB]." 500 KiB is 512,000 bytes.
- Keyword. SHOULD (impose a limit) plus MUST (at least 512,000 bytes). How a line the limit cuts
  is read is silent.
- Readings in `C`. `none`: no limit. A limit of `k` bytes for every `k` ≥ 512,000, with the line
  the limit cuts either dropped or kept as cut. A line limit, or any limit below 512,000 bytes, is
  excluded by the MUST: §3 calls §2.5 "the lower limit of bytes that must be processed".
- In `R`. Every reading with a limit. `none` departs from the SHOULD.
- Finite per body. For a body of `L` bytes, a limit `k` ≥ `L` reads the whole body, the same parse
  as `none`. So the readings that differ are the cutoffs `k` from 512,000 to `L`, each with the
  cut line dropped or kept: at most 2 × (`L` − 511,999) parses. With the cut line kept, every byte
  of the cut line is a cutoff of its own: `Disallow: /abcdef` cut after `/a` is the rule `/a`.
- `p`. 512,000 bytes, cut line dropped: a line is read when its line end lies within the first
  512,000 bytes, or the body ends within them. Reason: the smallest limit the MUST allows, and no
  partial rule. A line whose content ends at byte 512,000 and whose LF is byte 512,001 is dropped
  too: the ABNF ends every rule in `EOL`, so the line is not whole within the window, and keeping
  it (Google's reading) is the cut line kept, a reading in `R` that the basis already counts.
- Trigger. The body is longer than 512,000 bytes.
- Computation. Exact, or conservative. Exact: every cutoff from 512,000 to `L`, with the cut line
  both dropped and kept, under every combination of the other closed points (2.4), each a full
  rerun. A check of line-end cutoffs only is not enough: a run of 256,000 `#` LF lines followed by
  `User-agent: *` LF `Disallow: /abcdef` puts the cut inside the rule, and the cut line kept at
  byte 512,026 is `Disallow: /a`, which blocks `/a` where every line-end cutoff allows it.
  Conservative: when the code does not enumerate every cutoff, a triggered row is `choice`, with
  `parse_limit` in `rfc9309_basis_points`. That can understate the basis, never overstate it.
- A cut fetched body. When a fetch stored at least 512,000 bytes and cut the rest, the bytes past
  the cut are unknown, and any of them could hold a rule that changes the answer. The adapter
  cannot see the cut: `evaluate_rows_v1()` hands it `readable_body()`'s output, the stored bytes
  up to their last line end, and `callable(bodies, urls, product_tokens)` carries no cut flag. So
  a cut of exactly 512,000 bytes arrives shorter than the limit, and `parse_limit`'s trigger is
  false. The evaluator's own `body_cut` flag therefore forces the basis: on a row whose body was
  cut, `rfc9309_basis` is `choice` and `rfc9309_basis_points` includes `parse_limit`, whatever
  the adapter computed. The row is decided under `p` on that readable body, so the cut's partial last
  line is never read, under `p` or any other reading.
- Isolating body. 512,000 bytes of comment lines, then `User-agent: *` LF `Disallow: /a` LF, URL
  `/a`: `p` allows; a larger limit disallows.
- Output. `matcher_input_bytes` counts the bytes read under `p`. `matcher_body_truncated` is `TRUE`
  when the body is longer than 512,000 bytes. Section 7 says what moves in the policy cells.

### 4.4 Pattern points

#### `slashless_star`: a pattern that starts with `*`

- Clause. ABNF: `path-pattern = "/" *UTF8-char-noctl`. §5.1 shows `Disallow: *.gif$` and says
  "The "*" character designates any character, including the otherwise-required forward slash;
  see Section 2.2."
- Keyword. Textual conflict. The ABNF requires a leading `/`; the example uses a leading `*`.
  Both are permitted readings of a text that disagrees with itself. Neither is a MAY.
- Readings in `C`. `accept` (p): a pattern may start with `*`. `grammar`: it may not, and the rule
  is skipped.
- In `R`. Both.
- `p`. `accept`. Reason: §5.1 is the RFC's own example and explains the leading `*`.
- Trigger. A rule's pattern starts with `*`.
- Isolating body. `User-agent: *` LF `Disallow: *.gif` LF, URL `/x.gif`: `grammar` allows.

#### `slashless_other`: another pattern without a leading `/`

- Clause. The same ABNF line. No example shows such a pattern.
- Keyword. Silent.
- Readings in `C`. `skip` (p): the rule is skipped. `prefix_slash`: the pattern is read with a `/`
  in front. Reading it as written gives the rule no effect either, since a target always starts
  with `/` and such a pattern can never match from its first octet. What the skipped rule does to
  its group is `refused_rule`.
- In `R`. Both.
- `p`. `skip`. Reason: the grammar requires a leading `/`, and only §5.1's `*` case has an example
  against it. Adding a `/` would invent a pattern the file does not hold.
- Trigger. A non-empty pattern starts with neither `/` nor `*`.
- Isolating body. `User-agent: *` LF `Disallow: a` LF, URL `/a`: `prefix_slash` disallows.

#### `inner_dollar`: a `$` that is not last, or several

- Clause. §2.2.3, Figure 5: `$` "Designates the end of the match pattern."
- Keyword. Silent on a `$` anywhere but the end.
- Readings in `C`. `assert` (p): each raw `$` asserts the end of the target, wherever it stands, so
  `/a$b` can never match and `/a$$` is `/a$`. `literal`: a `$` that is not last is the data octet
  `$`, compared as `%24`. `skip`: the rule is malformed and skipped. `ends_pattern`: the pattern ends
  at its first `$`, so `/a$b` is `/a$`, and its length is that of `/a$`. That is the plain sense of
  Figure 5's sentence, which does not say what becomes of the octets after the `$` (added
  2026-12-31, #245).
- In `R`. All four.
- `p`. `assert`. Reason: Figure 5 gives a raw `$` one meaning, and `assert` keeps it wherever the
  `$` stands. A literal `$` has its own spelling, `%24` (Figure 6).
- Trigger. A pattern holds a raw `$` that is not its last octet, or more than one.
- Isolating body. `User-agent: *` LF `Disallow: /a$b` LF: `p` allows both URLs `/a$b`, which
  `literal` disallows, and `/a`, which `ends_pattern` disallows.

#### `empty_pattern`: `Allow:` or `Disallow:` with no value

- Clause. ABNF: `rule = *WS ("allow" / "disallow") *WS ":" *WS (path-pattern / empty-pattern) EOL`
  and `empty-pattern = *WS`. §2.2.2: "The match evaluates positively if and only if the end of the
  path from the rule is reached before a difference in octets is encountered."
- Keyword. Silent. Read literally, the matching sentence reaches an empty pattern's end at once,
  so it matches every target, and `Disallow:` alone disallows everything. But the grammar makes
  `empty-pattern` a separate production from `path-pattern`, so an empty rule may have no "path
  from the rule" for that sentence to apply to. No clause contradicts either reading; none says
  what an empty rule does.
- Readings in `C`. `none` (p): an empty pattern matches nothing. `all`: it matches every target
  with specificity zero.
- In `R`. Both.
- `p`. `none`. Reason: decided for this spec. It is the conventional reading, and the literal
  reading would turn the common `Disallow:` into a block on the whole site. The literal reading
  stays in `C`.
- Trigger. The selected group holds an empty rule.
- Isolating body. `User-agent: *` LF `Disallow:` LF, URL `/a`: `all` disallows.
- Fixed. An empty rule is still a `rule` for grouping, so a `User-agent` line after it starts a new
  group.

### 4.5 Encoding and comparison points

#### `rule_decoding`: an escaped unreserved octet in a rule

- Clause. §2.2.2: "If a percent-encoded ASCII octet is encountered in the URI, it MUST be unencoded
  prior to comparison, unless it is a reserved character in the URI as defined by [RFC3986] or the
  character is outside the unreserved character range." Figure 4's caption is "Examples of matching
  percent-encoded URI components", and its columns are "Path", "Encoded Path" and "Path to Match",
  with no rule or URI label.
- Keyword. Silent for the rule side. The MUST is stated "in the URI". Figure 4 does not say which
  side its rows are.
- Readings in `C`. `decode` (p): a rule's escape of an unreserved octet is decoded, like the URI's.
  `as_written`: it stays as written, so it never matches the URI's decoded form.
- In `R`. Both.
- `p`. `decode`. Reason: both sides then compare in one form, and Figure 4's last row
  (`/foo/bar/%62%61%7A` matched as `/foo/bar/baz`) reads naturally as a rule. RFC 3986 §2.3 agrees
  for URIs: "URIs that differ in the replacement of an unreserved character with its
  corresponding percent-encoded US-ASCII octet are equivalent". `as_written` stays in `C`, since
  RFC 9309 scopes its decoding MUST to "the URI", and a rule is not one.
- Trigger. A rule holds an escape of an unreserved octet.
- Isolating body. `User-agent: *` LF `Disallow: /%7Ea` LF, URL `/~a`: `as_written` allows.
- Manifest. `esc-pct7e-rule-tilde-url` moves to `choice` on both its rows, `/~joe` and `/%7Ejoe`.
  Under `as_written`, `/%7Ejoe` is decoded on the URI side to `/~joe` and no longer equals the
  rule's `%7Ejoe`.

#### `reserved_class`: reserved octets as data or as written

- Clause. §2.2.2's first MUST, quoted in 3.2, against Figure 4 rows 1 and 2. Row 2's "Path"
  `/foo/bar?baz=https://foo.bar` has the "Encoded Path" `/foo/bar?baz=https%3A%2F%2Ffoo.bar`. RFC
  3986 §2.2: "URIs that differ in the replacement of a reserved character with its corresponding
  percent-encoded octet are not equivalent." RFC 3986 §2.4: "Once produced, a URI is always in its
  percent-encoded form."
- Keyword. Textual conflict. Read literally, the MUST encodes every reserved octet. Figure 4 row 1
  keeps `/`, the first `?` and `=` raw, so the figure does not do that. Row 2 encodes `:` and `/`
  inside a query value, so the figure does encode some reserved octets, by their role. The figure
  does not say which side of the comparison its rows are. And RFC 3986, which the MUST cites,
  treats a URI that is already produced as encoded, and its raw and escaped reserved octets as
  different.
- Readings in `C`.
  - `as_written` (p): every reserved octet compares as written, raw to raw and escape to escape,
    on both sides and in every position (3.2). Row 2 then describes how a client produces the URI,
    not a step of the matcher.
  - `figure4_data`: row 2 read as the matcher's own step, applied to both sides. Each octet's form
    depends on the target component it is compared against: the path, before the target's first
    raw `?`, or the query, after it. In the path, `/` stays raw and every other reserved octet is
    data, `%HH`. The target's first `?` stays raw. In the query, `=` stays raw and every other
    reserved octet, `/`, `:` and `?` included, is data. A rule's literal octet takes the form of
    the target component it lands on in the match, so a rule's `/` after a `*` that reaches the
    query is compared as `%2F`. A raw data octet then equals its escape.
  - `figure4_delimiter`: as `figure4_data` for `/`, `?`, `=`, and `:` and `/` in the query, the
    octets Figure 4 shows; every other reserved octet stays raw and never equals its escape.
- Excluded. The literal reading, which encodes `/` in the path and the first `?` too. Figure 4
  row 1's "Encoded Path" keeps them raw, so the figure rules it out (D2). One can object that the
  figure only gives examples of a MUST, and that 4.1 would then keep both, which would make
  `Disallow: /a%2Fb` with the URL `/a/b` a `choice`. The maintainer decided for the figure (D5, kept
  under #245), so that answer is `required`. And any reading in which a
  raw `*` or `$` in the target differs from `%2A` or `%24`, which Figure 6 rules out. A reading
  that classes a rule's octets by the rule's own first `?`, rather than by where they land, is not
  modeled: it compares a rule's path form with the target's query form across a `*`.
- In `R`. All three.
- `p`. `as_written`. Reason: its form does not depend on position, so a `*` can span the `?`
  without changing what the rule's literals mean (3.2's three examples). It follows RFC 3986's
  equivalence for reserved octets, and it is how Google's matcher reads them.
- Trigger. The target has a query; or a rule or the target holds an escaped reserved octet; or a
  rule, or the target's path, holds a raw reserved octet other than `/`, `*` and `$`. The trigger
  covers specificity too: under `figure4_data` a raw `;` is counted as the three octets of `%3B`.
  A raw reserved octet in the target alone is enough: under `figure4_data` the target `/a:b` is
  `/a%3Ab`, and with `star_unit = octet` the rule `/a*3Ab` matches it, the `*` taking the `%`.
  So `User-agent: *` LF `Disallow: /a*3Ab` LF, URL `/a:b`, allowed under `p`, is `choice`.
- Isolating body. `User-agent: *` LF `Disallow: /a;b` LF, URL `/a%3Bb`: `p` and
  `figure4_delimiter` allow; `figure4_data` disallows. With the URL `/a?x=/b` and `Disallow:
  /a?x=%2Fb`, `p` allows and both `figure4` readings disallow.
- Not moved. The three examples of 3.2 match under all three readings, so they stay `required`.

#### `other_ascii`: ASCII octets neither reserved nor unreserved

- Clause. §2.2.2's MUSTs cover non-ASCII octets, reserved octets and unreserved escapes. An ASCII
  octet outside both RFC 3986 sets (a space, `"`, `<`, `>`, `\`, `^`, `` ` ``, `{`, `|`, `}` or
  DEL) is in neither. A `%` alone is a point of its own (`lone_percent`). The decoding
  MUST exempts its escape ("unless ... the character is outside the unreserved character range")
  without forbidding a decode.
- Keyword. Silent.
- Readings in `C`. `equal` (p): the raw octet and its escape are one form (`%HH`). `distinct`: the
  raw octet and its escape stay different.
- In `R`. Both.
- `p`. `equal`. Reason: such an octet cannot appear raw in a valid URI, so its escaped form is the
  one a client sends.
- Trigger. A rule or the target holds such an octet, raw or escaped. A raw octet on both sides is
  not enough to rule the point out: it changes specificity. Under `distinct` a raw `<` counts one
  octet; under `equal` it is `%3C` and counts three.
- Isolating body. `User-agent: *` LF `Disallow: /a%5Cb` LF, URL `/a\b` under `"none"`: `distinct`
  allows. Specificity: `Allow: /<**` and `Disallow: /*a`, URL `/<ab` under `"none"`: under `p`
  the allow rule counts 4 against 2 and allows; under `distinct` both count 2, and
  `tie = allow_identical` disallows, so the row is `choice`.

#### `lone_percent`: a `%` without two hex digits after it

- Clause. None of §2.2.2's MUSTs names it. RFC 3986 §2.4: "Because the percent ("%") character
  serves as the indicator for percent-encoded octets, it must be percent-encoded as "%25" for that
  octet to be used as data within a URI." So such a `%` is an error in a URI, and neither RFC says
  what a matcher does with it.
- Keyword. Silent.
- Readings in `C`. `as_written` (p): it is the octet `%`, on both sides. `escaped`: it is the data
  octet `%`, compared as `%25`.
- In `R`. Both.
- `p`. `as_written`. Reason: §2.2.2 compares octets, and the matchers of Google, Bing and Yandex
  in this package all read it so, as do Bing's and Yandex's testers
  ([reserved-escapes.md](reserved-escapes.md)). Until 2026-12-26 it was one of the octets of
  `other_ascii`, with `%25` as `p` (#126).
- What follows. A plain `%` at the end of a pattern without `$` is the start of any escape, so
  `Disallow: /e/%` covers `/e/%25` and `/e/%2F`, as it does for the three engines.
- Trigger. A rule or the target holds such a `%`.
- Isolating body. `User-agent: *` LF `Disallow: /e/%$` LF, URL `/e/%25`: `as_written` allows,
  `escaped` disallows.

#### `star_unit`: what one `*` step consumes

- Clause. §2.2.3, Figure 5: `*` "Designates 0 or more instances of any character."
- Keyword. Silent. "Character" is not defined on the canonical form, where an escape is three
  octets.
- Readings in `C`. `octet` (p): `*` consumes octets of the canonical form, so it can end inside an
  escape. `unit`: `*` consumes whole units, an escape being one unit.
- In `R`. Both.
- `p`. `octet`. Reason: §2.2.2 compares octets ("a difference in octets").
- Trigger. A literal after a `*` in a pattern starts with a hex digit, and the target holds an
  escape.
- Isolating body. `User-agent: *` LF `Disallow: /a*3Cb` LF, URL `/a%3Cb`: `unit` allows.

### 4.6 Decision points

#### `path_case`: letter case in matching

- Clause. §2.2.2: "The matching SHOULD be case sensitive."
- Keyword. SHOULD.
- Readings in `C`. `sensitive` (p). `insensitive`: ASCII letters fold, independent of the host's
  locale.
- In `R`. `sensitive`.
- `p`. `sensitive`. Reason: the SHOULD.
- Trigger. A rule matches the target with ASCII letters folded and not without, or the reverse.
- Isolating body. `User-agent: *` LF `Disallow: /A` LF, URL `/a`: allowed, `recommended`.

#### `specificity`: what "most octets" counts

- Clause. §2.2.2: "The most specific match found MUST be used. The most specific match is the
  match that has the most octets."
- Keyword. Silent on what is counted. The sentence does not say pattern octets or matched target
  octets, before or after encoding, with or without operators.
- Readings in `C`. `canonical_literal` (p): the literal octets of the canonical pattern; a kept
  escape counts three, a decoded escape one, and `*` and `$` count zero. `canonical_all`: the same
  with each operator counted as one. `represented`: as `canonical_literal`, but a kept escape
  counts one, the octet it represents (RFC 3986 §2.1: "A percent-encoded octet is encoded as a
  character triplet"). `as_written`: the octets of the pattern as written in the file, operators
  included. `matched`: the octets of the target the match consumed, a `*`'s run included. A
  pattern can match one target in several ways (`/a*` against `/abc`); `matched` takes the
  largest count over them, so a final `*` consumes to the end. The clause is the reason: each way is
  a match, and the most specific one "is the match that has the most octets". So a reading that
  counts the shortest way is not in `C`: with `Allow: *b` and `Disallow: /a*`, `/aba` is
  disallowed, `required`.
- Where a reading makes a rule's canonical form depend on where its literals land
  (`reserved_class = figure4_*`), the count is the largest over the rule's successful matches.
- In `R`. All five.
- `p`. `canonical_literal`. Reason: operators carry no specificity of their own, and the count is
  taken on the form the comparison uses, octet for octet, as §2.2.2 compares ("a difference in
  octets").
- Trigger. Under the combination, an allow rule and a disallow rule both match the target.
- Isolating body. `User-agent: *` LF `Allow: /a*z` LF `Disallow: /abc` LF, URL `/abcz`: `p`
  disallows (`/abc` has 4 literal octets, `/a*z` 3); `matched` allows (5 against 4).

#### `tie`: equal specificity, allow against disallow

- Clause. §2.2.2: "If an "allow" rule and a "disallow" rule are equivalent, then the "allow" rule
  SHOULD be used."
- Keyword. SHOULD, for "equivalent" rules, which the RFC does not define. Two different patterns
  of the same count (`/a*` and `/a$`) are a tie the SHOULD may not reach.
- Readings in `C`. `allow_all` (p): every tie goes to allow. `allow_identical`: allow when the two
  canonical patterns are identical, else disallow. `allow_same_set`: allow when the two patterns
  match the same set of targets, else disallow. `disallow_all`: every tie goes to disallow. A tie
  broken by file order is not modeled (2.3).
- Three rules or more. Several allow and disallow rules can tie. Under `allow_identical` and
  `allow_same_set` the row is then allowed when each of those disallow rules is equivalent to one of
  those allow rules. The SHOULD puts an allow before the disallow it is equivalent to, and says
  nothing of another disallow of the same count, which still stands. Until 2026-12-31 one equivalent
  pair was enough, so the second body below was `recommended` (#245).
- In `R`. The first three; each follows the SHOULD under its own definition of "equivalent".
  `disallow_all` departs from it for identical rules.
- `p`. `allow_all`. Reason: it follows the SHOULD under every definition of "equivalent", since
  it sends every equivalent pair to allow whatever "equivalent" means.
- Trigger. Under the combination, with any `specificity` reading, the best allow and the best
  disallow match tie. Under 2.4's closure the combination ranges over every other closed point
  too. `Disallow: /A*` and `Allow: /a$`, URL `/a`: neither `path_case = insensitive` nor
  `tie = allow_identical` alone changes the allow, but together they disallow. Both rules match
  only under `insensitive`, so `tie` joins the closed set there.
- Isolating body. `User-agent: *` LF `Disallow: /a*` LF `Allow: /a$` LF, URL `/a`: every count
  ties; `allow_identical` disallows, so `/a` is allowed, `choice`. With `Allow: /a` and
  `Disallow: /a`, every reading in `R` allows: `recommended`. With `Allow: /a*`, `Disallow: /a*` and
  `Disallow: /*a`, URL `/a`, the third rule is equivalent to no allow: `allow_identical` disallows,
  so the row is `choice`.
- Fixed. "Duplicate rules in a group MAY be deduplicated." changes no answer: a duplicate has the
  same type, pattern and count as the rule it duplicates. Not a variant.

#### `robots_txt_query`: `/robots.txt` with a query

- Clause. §2.2.2: "The /robots.txt URI is implicitly allowed."
- Keyword. The allow itself is fixed. Though it has no capital keyword, it states the protocol's
  meaning, as "the URI is allowed" does for a URI no rule matches. Its reach over a query is
  silent.
- Readings in `C`. `exact` (p): the canonical target `/robots.txt`, with no `?`, is allowed whatever
  the rules say. `any_query`: `/robots.txt` with any query is allowed too.
- In `R`. Both.
- `p`. `exact`. Reason: a query names another resource; a nonempty query goes through ordinary
  matching.
- Trigger. The canonical target is `/robots.txt?` plus anything, and a disallow rule matches it.
- Isolating body. `User-agent: *` LF `Disallow: /` LF, URL `/robots.txt?x=1`: `any_query` allows.
  The URL `/robots.txt` is allowed, `required`, with the new reason (7).

### 4.7 Fixed points: not variants

These follow from a MUST, the ABNF or a figure, so `C` holds one reading. Each was checked against
the text.

| Point | Clause | Fixed reading |
| --- | --- | --- |
| Line ends | ABNF `NL = %x0D / %x0A / %x0D.0A` | CR alone, LF alone and CRLF each end a line (`blank-cr-only`, `blank-mixed-endings`) |
| White space around the colon, at line start and before a comment | ABNF `*WS` in `startgroupline`, `rule` and `EOL` | ignored (`oth-space-before-colon`, `oth-indented-lines`, `blank-trailing-whitespace`) |
| Comments | ABNF `comment = "#" *(UTF8-char-noctl / WS / "#")`; `UTF8-1-noctl` excludes `#` | `#` ends the pattern (`cmt-hash-in-rule`, `cmt-inline-comment`). A control octet in a comment changes nothing, though the ABNF has no place for it: the rule before the `#` is parseable, and §2.3.1.5 says to use it. NUL and invalid UTF-8 have points of their own, since they can change how the bytes become lines and text (#147). A control character does neither, so the reading that drops the whole line for it, as `rule` includes `EOL` and its comment, stays out, and `Disallow: / #` followed by `%x01` blocks `/`, `required` (#245) |
| Blank and comment lines inside a group | ABNF `group = startgroupline *(startgroupline / emptyline) *(rule / emptyline)`, `emptyline = EOL` | they change no state (`grp-blank-line-in-group`, `grp-blank-line-between-agents`) |
| `User-agent` after a rule | the same `group` production; §2.1 "The group is terminated by a user-agent line or end of file." | starts a new group (`grp-user-agent-after-rule`) |
| Unknown records | §2.2.4 MUST NOT, quoted in 4.2 | keep the state and change no answer (`grp-sitemap-mid-group`, `grp-unknown-between-agents`) |
| Other malformed lines | §2.3.1.5 MUSTs | skipped, state kept, but for a line with a rule's key (`refused_rule`). The model keeps this one reading (2.3) |
| Token case | §2.2.1 "Crawlers MUST use case-insensitive matching to find the group that matches the product token and then obey the rules of the group." | ASCII case-insensitive (`grp-token-letter-case-in-file`) |
| Whole-token equality | ABNF `product-token`; Figure 2's heading "Two groups that match the same product token exactly" | a group matches when its value equals the token, whole. Prefix and substring matching are excluded (D3) (`grp-googlebot-image-fallback`) |
| Merging the token's groups | §2.2.1 MUST, quoted in 4.3 | all merged (`grp-same-agent-twice`) |
| No group | §2.2.1 "If no group matches the product token and there is no group with a user-agent line with the "*" value, or no groups are present at all, no rules apply." | allow (`blank-whitespace-only`, `cmt-only`, `content-*`) |
| An empty group | §2.1 "The last group may have no rules, which means it implicitly allows everything."; §2.2.2 "If no match is found amongst the rules in a group for a matching user-agent or there are no rules in the group, the URI is allowed." | allow (`cmt-user-agent-only`) |
| No match | the same §2.2.2 sentence | allow |
| `*` and `$` support | §2.2.3 "Crawlers MUST support the following special characters:" | `*` matches any run (`**` is `*`); a final `$` ends the match (`esc-double-star`, `esc-star-dollar`) |
| Query in matching | Figure 4, row 1 | the query takes part (`esc-query-wildcard`) |
| Non-ASCII octets | §2.2.2 first MUST | encoded on both sides (`enc-nonascii-rule-raw-url`, `enc-escaped-rule-raw-url`) |
| `%2F` against `/` in the path | §2.2.2 second MUST's reserved exemption; Figure 4, row 1 | distinct under every reading in `C` (`esc-pct2f-rule-slash-url`, `esc-slash-rule-pct2f-url`). In the query it is `reserved_class` |
| Hex case in an escape | RFC 3986 §2.1, the percent-encoding §2.2.2 applies to the URI and to "robots.txt paths": "The uppercase hexadecimal digits 'A' through 'F' are equivalent to the lowercase digits 'a' through 'f', respectively." The sentence is about the encoding's digits, not scoped to URIs (3.2) | `%3c` equals `%3C`, on both sides (`esc-lower-hex-rule`) |
| DEL in the grammar | ABNF `UTF8-1-noctl = %x21 / %x22 / %x24-7F` | in the range; whether it is a pattern octet is `del_octet` |
| A U+FEFF not at byte 0 | RFC 3629 §6 MUST, quoted in `bom` | a character of its line, never a signature; a line it starts has an unknown key and is skipped (`enc-bom-mid-file`, `enc-bom-before-user-agent`, the second mark of `enc-bom-doubled`) |
| A line limit below 512,000 bytes | §2.5 MUST | excluded (`size-long-line`) |
| Keyword case (`USER-AGENT`, `DISALLOW`) | §2.2 "Below is an Augmented Backus-Naur Form (ABNF) description, as described in [RFC5234]."; RFC 5234 §2.3: "ABNF strings are case insensitive and the character set for these strings is US-ASCII." | case-insensitive (`oth-directive-letter-case`) |

One SHOULD is not a variant point. §2.2.3: "If crawlers match special characters verbatim in the
URI, crawlers SHOULD use "%" encoding." with Figure 6 (`/path/file-with-a-%2A.html`,
`/path/foo-%24`). It tells a file's author how to spell a literal `*` or `$`. It gives the matcher
no choice: 3.2's step 2 already reads `%2A` and `%24` as literals and never as operators. So it
contributes no reading to `C`.

### 4.8 Readings left out for now

A comparison with a model written from the RFC alone (#245) found readings that the register lacks.
Three of them are in it since 2026-12-31: `ends_pattern`, `control_c1`, and the tie of three rules.
The rest are left out, so an answer that only one of them would change is `required`, or as firm as
the register makes it. Each has its reason here. The first three have the best case in the text, and
a later version may add them, which would make some labels weaker and change no answer.

| Reading | Rule and URL it would change | Why it is left out |
| --- | --- | --- |
| `*` takes whole characters (Figure 5: "any character"), so it can't stop inside one of several octets | `Disallow: /*%84$`, `/%E3%83%84` | Only a rule that goes on in the middle of a character after a `*` shows it, and such a rule was written in octets, which is how §2.2.2 compares ("a difference in octets"). It would be a third reading of `star_unit`, which fires on common rules such as `/*add`, so each of those rows would take half as many evaluations again |
| A file with one octet that is not UTF-8 is read as Latin-1 as a whole, not only that octet (§2.2.2's MAY speaks of "the robots.txt file") | `#` `E9` LF `Disallow: /é`, `/é` | It shows only where the same file also holds whole UTF-8 sequences, which text in Latin-1 almost never does by chance. So the file is better read as UTF-8 with a damaged place. The MAY names no way to detect an encoding (`encoding`, #147) |
| A lone `%` makes the rule malformed, since the ABNF's comment on `path-pattern` says "valid URI path pattern" | `Disallow: /100%`, `/100%` | Read as a condition, the comment would also refuse `Disallow: /é`, which is no valid URI path either, but §2.2.2 says how to compare "Octets in the URI and robots.txt paths outside the range of the ASCII coded character set". So it describes the production and adds no condition; the range admits `%`, and §2.3.1.5 says to use the rule |
| `User-agent: a, b` names both | token `b` | The ABNF has one `product-token` a line, and a comma is in no token. Only a reported erratum asks for lists |
| An escape is one unit in the comparison too, so a final `%` is not the start of `%25` | `Disallow: /a%`, `/a%25` | §2.2.2 compares octets. `star_unit` is about what a `*` takes |
| A NUL stays in the pattern as data | `Disallow: /1%00` beside `Allow: /1` NUL, `/1%00` | A NUL in a rule is damage, such as text in UTF-16, and no production admits one. `nul` has the three recoveries for it: the line is lost, it ends there, or the NUL is not there |
| `*` counts for the length and `$` does not | `Allow: /*a`, `Disallow: /ab$`, `/ab` | Both are operators (§2.2.3), and nothing tells them apart; `canonical_all` counts both |
| The length as written, without `*` and `$` | `Allow: /%C3%A9`, `Disallow: /éb****`, `/%C3%A9b` | `as_written` counts the pattern as it stands in the file. To leave the operators out is to read it, and then its canonical form is what §2.2.2 compares |

## 5. Group selection for the rfc9309 reader

<a id="group-selection"></a>

The rfc9309 matcher selects groups by §2.2.1: the token's own groups, merged, else every `*`
group, merged. That is the package's `exact_else_wildcard` mode as `supported_profiles_row_v1()`'s
comment defines it ("Merge every group naming this token exactly; only if no such group exists,
merge the `User-agent: *` groups"). Merging several `*` groups is the reader's choice
(`wildcard_groups`, 4.3).

On every valid `rfc9309`-backend row, under any ruleset, with or without a reader:

- `group_selection = "exact_else_wildcard"`;
- `group_selection_provenance = "application_choice"`. The published set
  (`engine_group_selection_provenances_v1()`) defines `documented` as "a vendor's documentation
  says so", and RFC 9309 is no vendor's. `application_choice` is "robotstxtr's reading where no
  record binds the token on that surface", and the `*` merge is such a reading;
- `group_selection_source = "design/rfc9309-matcher.md#group-selection"`, a new source string
  (S13 in `reader_selection_sources_v1()`), naming the explicit anchor above. The code unit
  extends `scripts/check-policy-anchors.R`, which today checks only
  `design/engine-profiles.md#x` strings, to check this file's anchors too;
- `group_note` `NA`: no note applies;
- `group_token`: the token whose groups decided, as the caller gave it; `"*"` when the `*` groups
  did; `NA` when no group applied.

This is a contract change. Today `reader_group_selection_v1()` gives every rfc9309-backend row
`NA` selection columns, and `engine_reader_group_selection_v1()` has one `rfc9309` row with `NA`
mode, tier and source. The code unit makes that row `exact_else_wildcard` / `application_choice`
/ S13.
It amends `design/reader-token-model.md` §2.3 ("rfc9309: no selection") and the §2.4 table's
rfc9309 line to match. ROBO-wnctbqcu edits that file in this run, so the amendment lands after it.

## 6. Audit of the independent reading

Each claim of the independent reading (a Codex consult, 2026-11-29) was checked against the RFC
text. "C" numbers follow its list.

| Claim | Verdict | Note |
| --- | --- | --- |
| §2 ends at §2.5 | holds | |
| C1 equivalent against equal-length | holds | `tie` |
| C2 path case | holds with correction | the RFC writes "case sensitive", unhyphenated |
| C3 rules before a group | holds | `pre_group_rule` |
| C4 limits and the cut line | holds | `parse_limit` |
| C5 encoding bridge, a family of choices | holds | `encoding` |
| C6 malformed records, BOM, NUL, final newline | holds with correction | silent points bounded by §2.3.1.5, except the BOM: RFC 3629 §6, which §2.3 cites, makes a leading U+FEFF a SHOULD to handle or a MAY to read as text, and any other one a MUST to read as text. Its "do not strip a leading BOM" stays in `R` as `keep`, but `p` ignores the signature instead (`bom`, D1); its other proposals are `p` |
| C7 slashless patterns | holds | a textual conflict, `slashless_star` |
| C8 wildcard merging | holds | `wildcard_groups` |
| C9 token matching | holds | the substring SHOULD is about the identification string, not the file |
| C10 rule-side decoding | holds | `rule_decoding` |
| C11 hex case | holds, understated | RFC 9309 is silent, but RFC 3986 §2.1, the percent-encoding §2.2.2 cites, makes the two cases equivalent; so hex case is fixed, not a variant (4.7) |
| C12 reserved encoding against Figure 4 | holds, understated | the literal reading would flip `esc-pct2f-rule-slash-url`; Figure 4 row 1 excludes it. The rest is a conflict with three readings in `C` (`reserved_class`) |
| C13 query in, fragment silent | holds | Figure 4 settles the query without its RFC 3986 citation (3.3) |
| C14 `%2A` and `%24` stay literals | holds with addition | it misses §2.2.3's SHOULD, classified in 4.7 as no variant |
| C15 inner or repeated `$` | holds | `inner_dollar` |
| C16 specificity counting | holds | `specificity`, a major point; this spec adds the represented-octet count |
| C17 empty patterns | holds | silent; the matching sentence, read literally, makes an empty pattern match everything, so that reading stays in `C` (`empty_pattern`) |
| C18 other records | holds | the misspelling MAY's reach is ambiguous (`misspelling`) |
| C19 defaults and `/robots.txt` | holds | `robots_txt_query` |
| Concrete `User-agent`, special-character and grouping proposals | hold | consistent with the ABNF; they are proposals, adopted as `p` |
| The basis definition | holds | 2.1 |
| Its worked example | holds with correction | `Disallow: /Case` past 600 KiB, URL `/case`: exactly, `choice` allow, not `recommended`. Its two limits leave out the cutoffs inside the rule: one with the cut line kept (in `R`) reads `Disallow: /`, which disallows `/case`, the mechanism of 4.3's `/abcdef`. With `Disallow: /case`, `choice` too. Under the conservative `parse_limit` computation the matcher reports both as `choice` (4.3) |
| The coverage caveat | holds | 2.3 |
| Retrieval, redirects and caching are not matcher variants | holds | 1 |

Points neither the ticket nor that reading listed, now in the register or in 4.7: §5.2's broken
example (1), CR alone as a line end, keyword case, `pattern_ws`, `del_octet`, `other_ascii`,
`star_unit`, the RFC 3629 rules for U+FEFF, and the reach of the implicit `/robots.txt` allow over
a query.

## 7. The output

On an rfc9309-backend row the matcher decides:

- `matcher_status = "evaluated"`; `url_decision` `"allow"` or `"disallow"`.
- `reason`: `"rule_allow"` or `"rule_disallow"` when a rule decided; `"default_allow"` when no rule
  matched, no group applied or the group had no rules, as on the other backends; and a new
  `"robots_txt_implicit_allow"` when the target is `/robots.txt` (`robots_txt_query`), whatever
  the rules say.
- `matched_line`, `matched_rule_type` (`"allow"`, `"disallow"` or `"none"`), `matched_rule_value`
  (the pattern as written, after the key and white space) and `matched_rule_value_raw` (its exact
  bytes, as the yandex adapter fills it): the deciding rule's. On `"default_allow"` and
  `"robots_txt_implicit_allow"`, `NA`, `"none"`, `NA` and `NULL`. Under `p` an empty rule never
  decides, so it is never reported.
- `matcher_input_bytes` and `matcher_body_truncated`: as `parse_limit` says (4.3).
- `group_token` and the selection columns: as section 5 says.
- `rfc9309_basis` and `rfc9309_basis_points`: as section 2 says.

The two new columns sit after `group_note`, before `matcher_url`. Both are `NA` on every row the
rfc9309 matcher did not decide (2.4).

What else moves:

- `engine_matcher_registry_v1()`: the `rfc9309` entry becomes `availability = "available"`, with
  the new adapter (`match_rfc9309_v1()`, in a new `R/match-rfc9309-v1.R`) as `callable`, and a new
  revision. `validate_matcher_registry_v1()` ties `"capability-unavailable-v1"` to
  `capability_unavailable` both ways, so the revision must change. It names the matcher and the
  reading model, and it moves whenever a point, a reading or `p` changes, since each such change
  moves basis values.
- `engine_backend_capability_v1()$rfc9309`: its note says the matcher exists, and the entry
  publishes the register as a table, `variant_points` (id, clause, keyword, readings, the readings
  in `R`, `p`), so a consumer can read what each point id means.
  `validate_backend_capability_v1()` checks the table.
- `engine_reader_table_v1()`: the `rfc9309` row's `body_limit_bytes` becomes 512,000, with source
  `"rfc9309"`, as `parse_limit`'s `p`. The fetch policy cells do not move.
- `policy_limit_v1()` gains `rfc9309` at 512,000, so a row's `policy_body_limit_bytes` agrees
  with the reader table instead of staying `NA` while the reader publishes a limit. The
  `assumed_rfc9309` and `bing` rulesets keep `NA`: a ruleset paired with the rfc9309 backend
  without its reader states no limit of its own, and `matcher_input_bytes` shows what the matcher
  read. (Since 2026-12-31, #238, `bing` states 512,000.)
- `ceiling_cut_readable_v1()` gains a branch, as Google's: ruleset `rfc9309` with
  `matcher_backend` `rfc9309` reads a 2xx cut that stored at least 512,000 bytes, since the cut
  holds `p`'s whole window. Such a row goes on to the policy table and the matcher instead of
  stopping in `resolve_policy_v1()`, where today it keeps `evidence_status = "incomplete"` and
  gets `policy_reason = "incomplete_evidence"`, and its basis is `choice`, forced from `body_cut`
  (`parse_limit`, 4.3). The comment that
  says "rfc9309, assumed_rfc9309 and bing keep a cut incomplete" is amended; `assumed_rfc9309`
  and `bing` still do. (Since 2026-12-31, #238, a cut that stored at least 512,000 bytes goes on
  to the `bing` ruleset's table with the `bing` backend, where a fetched 2xx is a documentation
  gap.)
- Both schema revisions (`engine_schema_revision_v1()`, `engine_schema_revision_v2()`) move, with
  a history comment, since both facades share the results schema. The rfc9309 policy revision does
  not move: its cells are unchanged.
- The roxygen for both facades and the regenerated `man/` pages.

## 8. Verification

### 8.1 One test per variant point

For each point in section 4, the isolating body given there: a row where changing that point's
reading alone, with every other point at `p`, changes the answer. The test asserts the `p` answer,
the answer under the other reading, that the basis moves off `required`, and that
`rfc9309_basis_points` names the point. Each fixed point in 4.7 gets one test that it does not
move. The interaction bodies of 2.4 (`path_case` with `tie`), `tie` (`Disallow: /A*`,
`Allow: /a$`), `other_ascii` (`Allow: /<**`, `Disallow: /*a`) and `parse_limit` (the cut inside
`Disallow: /abcdef`) get a test each, asserting the basis the closure computes.

### 8.2 The invariance self-tests

The self-tests check the triggers against something the triggers do not compute. That is an
applicability predicate per point: a byte-level test that the point's readings are all the same
function on this input, because what they act on is absent. `bom` is inapplicable when no decoded
body starts with `EF BB BF`; `path_case` when no rule or target holds an ASCII letter, raw or as
an escape that decodes to one (`Disallow: /%41` against the URL `/%61` holds two); `specificity`
and `tie` when the body lacks either a line whose key is within one ASCII-letter edit of `allow` or
one within one edit of `disallow`; and so on. It is computed on the union of the bodies under every
combination of the line-level readings that change bytes (`encoding`, `bom` and `nul`), so a key
that only `nul = strip` creates counts. An inapplicable point cannot change any evaluation, by its
readings' definition, so the product over the applicable points is the full declared model for
that input.

- **A, exhaustive per row.** For each manifest row, every combination of the applicable points'
  readings, each a full rerun. The basis computed this way must equal 2.4's. When a row's product
  passes 4,096 combinations, the test names the row and runs B and C on it instead.
- **B, the trigger contract.** For each combination A evaluates and each point whose trigger is
  false under it, every other reading of that point gives the same answer and leaves every other
  trigger unchanged (2.4's contract).
- **C, generated bodies.** 500 bodies built from the isolating and interaction bodies of section 4,
  joined two or three at a time with a fixed seed, each run through A and B.

A is exhaustive over the declared model on every manifest row within its 4,096 bound, so there it
does not rely on the triggers; a row past the bound gets only B and C. B
tests the contract the closure's proof needs. C reaches combinations the manifest lacks. A failure
in any of them is a trigger bug, never a reason to weaken a pin.

**Amendment (2026-12-05, review round 1).** The fast test tier (`ROBOTSTXTR_SLOW_TESTS=false`)
samples: A in full, B over 24 of A's combinations a manifest row and 4 a generated body, and C
over the first 100 of the 500 bodies. The slow tier is the full self-test above: A, B over every
combination A evaluates, and C over 500 bodies. A row the evaluation ceiling stops (2.4's
amendment) is checked to be `choice` with `closure_limit` last instead of against A's basis.

### 8.3 Re-deriving the manifest

`tests/testthat/fixtures/edge-cases/manifest.csv` has 107 rows over 60 case ids. Its
`rfc9309_decision` column today holds "what RFC 9309 requires, or `unspecified` where the RFC does
not settle it" (`design/edge-case-catalog.md`, "Reading the fixtures"): `disallow` 44 times,
`allow` 33 and `unspecified` 30.

The new format: `rfc9309_decision` is the reader's `allow` or `disallow` (the answer under `p`),
or an empty cell on a row the rfc9309 backend refuses as input, which has no answer. Two columns
join it: `rfc9309_basis` (`required`, `recommended`, `choice`, or empty with an empty decision)
and `rfc9309_clause`, the clause that fixes a `required` answer, the point ids that moved it, or
the reason for the refusal. `unspecified` disappears; it reads as a basis that is not `required`.
Every manifest loader read with `na.strings = character()`, so an empty cell was `""`, not `NA`.
(The loaders, three test files and a sampling script, were retired in December 2026 with the
manifest's test. No test holds the manifest now.) The column test then checks
`rfc9309_decision %in% c("allow", "disallow", "")` and that the decision and the basis are empty
together, and `sample.R` tests for `""` the same way.

The method, row by row:

1. Read the body (`.txt` verbatim, `.hex` decoded), the path on `https://example.com` and the
   token.
2. Find the closed set of triggered points for that body, path and token (2.4, step 3).
3. Evaluate the row under every combination of the closed points' readings, each a full rerun,
   and under `p`.
4. `rfc9309_decision` is `p`'s answer. `rfc9309_basis` is `required` if every reading in `C`
   agrees, else `recommended` if every reading in `R` agrees, else `choice`.
5. Record the deciding clause.
6. Reconcile with the old column. An old `allow` or `disallow` that comes out `required` with the
   same answer is confirmed. An old answer that keeps its decision but is no longer `required` is a
   mover: listed with its clause, and its catalog row updated. An old `unspecified` gains a
   decision and a basis. An old `allow` or `disallow` whose `p` answer differs is stopped and
   reported to the maintainer, never silently rewritten.
7. Pin each row's decision and basis in the test, with its clause, and run 8.2 over the result.

The manifest covers the hard inputs the method must get right: invalid UTF-8
(`enc-invalid-utf8-key`), Latin-1 (`enc-latin1-rule`, `enc-latin1-comment`), NUL (the three UTF-16
bodies), BOM (four bodies), size (`size-long-line`, `size-many-groups`) and the empty and
white-space-only bodies (`blank-*`). No manifest body holds an empty rule, so `empty_pattern` is
pinned only by its own test. The largest body is 36,892 bytes, so `parse_limit` never fires on
the manifest. No manifest row asks for `/robots.txt`.

### 8.4 The predicted re-derivation

This spec's own hand evaluation, for the code unit to confirm, done with 2.4's closure. A row the
code computes differently is reported, not adjusted to match. The prediction: 78 rows `required`,
4 `recommended`, 24 `choice`, and 1 row refused as input. No old `allow` or `disallow` changes its
decision under `p`.
Seven change basis only: both `esc-pct7e-rule-tilde-url` rows, `esc-path-letter-case` `/private`,
`esc-space-in-rule` `/a`, both `esc-star-longer-pattern-wins` rows and
`grp-rule-before-user-agent` `/x`.

Every row not in the table is `required` with its old decision. That covers the other rows of
`blank-mixed-endings` and `size-long-line`, and these case ids whole: `enc-nonascii-rule-raw-url`,
`enc-escaped-rule-raw-url`, `esc-pct2f-rule-slash-url`, `esc-slash-rule-pct2f-url`,
`esc-tilde-rule-pct7e-url`, `esc-double-star`, `esc-star-dollar`, `esc-query-wildcard`,
`blank-whitespace-only`, `blank-crlf`, `blank-cr-only`, `blank-trailing-whitespace`, all six
`cmt-*`, `grp-shared-group`, `grp-user-agent-after-rule`, `grp-blank-line-in-group`,
`grp-blank-line-between-agents`, `grp-same-agent-twice`, `grp-token-letter-case-in-file`,
`grp-googlebot-image-fallback`, `grp-sitemap-mid-group`, `size-many-groups`, both `content-*`
bodies, `redirect-cross-host-html` and all three `oth-*`.

| Case id | Path (token FooBot unless named) | Old | New decision | Basis | Points or clause |
| --- | --- | --- | --- | --- | --- |
| `enc-bom-start` | `/a` | unspecified | disallow | choice | `bom` (`keep`, in `R` under RFC 3629 §6's MAY, allows), `pre_group_rule` |
| `enc-bom-start` | `/b` | allow | allow | required | no rule matches `/b` |
| `enc-bom-mid-file` | `/a` | unspecified | allow | required | RFC 3629 §6 MUST: the U+FEFF is text, so `Disallow: /a` is a malformed line and the `*` group has no rules |
| `enc-bom-before-user-agent` | `/a` | unspecified | disallow | required | RFC 3629 §6 MUST: the U+FEFF line is skipped, so FooBot has no group and the `*` group holds `/a` and `/b` |
| `enc-bom-before-user-agent` | `/b` | unspecified | disallow | required | disallowed with or without RFC 3629 §6's MUST: skipped, the U+FEFF line leaves `/b` in the `*` group; read as a signature (the excluded reading), it starts FooBot's group, which holds `/b` |
| `enc-bom-doubled` | `/a` | unspecified | allow | recommended | `pre_group_rule`: the second U+FEFF is text under every reading, so only `global` disallows |
| `enc-utf16le-bom` | `/a` | unspecified | allow | choice | `encoding`, `nul`, `pre_group_rule` |
| `enc-utf16le-no-bom` | `/a` | unspecified | allow | choice | `encoding`, `nul` |
| `enc-utf16be-bom` | `/a` | unspecified | allow | choice | `encoding`, `nul`, `pre_group_rule` |
| `enc-latin1-rule` | `/caf%E9` | unspecified | allow | choice | `encoding` (`keep` disallows) |
| `enc-latin1-rule` | `/caf%C3%A9` | unspecified | allow | choice | `encoding` (`transcode` disallows) |
| `enc-latin1-comment` | `/a` | unspecified | disallow | required | the bad byte is in a comment; every `encoding` reading disallows |
| `enc-invalid-utf8-key` | `/a` | unspecified | allow | choice | `encoding` (`drop` gives `Disallow`) |
| `esc-pct7e-rule-tilde-url` | `/~joe` | disallow | disallow | choice | `rule_decoding` |
| `esc-pct7e-rule-tilde-url` | `/%7Ejoe` | disallow | disallow | choice | `rule_decoding` |
| `esc-lower-hex-rule` | `/a%3Cb` | unspecified | disallow | required | RFC 3986 §2.1: `%3c` equals `%3C` (4.7) |
| `esc-lower-hex-rule` | `/a%3cb` | disallow | disallow | required | identical escapes |
| `esc-path-letter-case` | `/Private` | disallow | disallow | required | exact match |
| `esc-path-letter-case` | `/private` | allow | allow | recommended | `path_case` |
| `esc-space-in-rule` | `/a%20b` | unspecified | allow | choice | `pattern_ws`, `other_ascii` |
| `esc-space-in-rule` | `/a` | allow | allow | choice | `pattern_ws` (`cut` gives `/a`) |
| `esc-star-leading` | `/x.pdf` | unspecified | disallow | choice | `slashless_star` |
| `esc-star-leading` | `/x.html` | unspecified | allow | required | no reading matches |
| `esc-dollar-then-star` | `/a` | unspecified | disallow | choice | `inner_dollar` |
| `esc-dollar-then-star` | `/a$` | unspecified | allow | choice | `inner_dollar` (`literal` disallows) |
| `esc-dollar-then-star` | `/a$b` | unspecified | allow | choice | `inner_dollar` (`literal` disallows) |
| `esc-lone-dollar` | `/` | unspecified | allow | choice | `slashless_other` (`prefix_slash` gives `/$`) |
| `esc-lone-dollar` | `/a` | unspecified | allow | required | no reading matches `/a` |
| `esc-star-longer-pattern-wins` | `/p` | allow | allow | choice | `tie` (`allow_identical`), `specificity` |
| `esc-star-longer-pattern-wins` | `/px` | allow | allow | choice | `tie`, `specificity` |
| `blank-mixed-endings` | `/c` | unspecified | disallow | choice | `final_line` |
| `blank-no-final-newline` | `/a` | unspecified | disallow | choice | `final_line` |
| `grp-rule-before-user-agent` | `/x` | allow | allow | recommended | `pre_group_rule` |
| `grp-rule-before-user-agent` | `/y` | disallow | disallow | required | §2.2.2 |
| `grp-token-version-in-file` | `/x`, Googlebot | unspecified | allow | choice | `ua_value` (`prefix` disallows), `pre_group_rule` |
| `grp-user-agent-with-space` | `/x`, Foo | unspecified | allow | choice | `ua_value` (`prefix` disallows), `pre_group_rule` |
| `grp-user-agent-with-space` | `/x`, FooBot | unspecified | allow | recommended | `ua_value`, `pre_group_rule`: only `ua_value = skip` with `global` disallows; `prefix` with `global` allows, since the rule then sits in Foo's group |
| `grp-star-prefixed-token` | `/x` | unspecified | allow | choice | `ua_value` (`prefix` reads `*`), `pre_group_rule` |
| `grp-unknown-between-agents` | `/x` | unspecified | disallow | required | §2.2.4 MUST NOT: `Crawl-delay` does not split the two `User-agent` lines |
| `grp-unknown-between-agents` | `/x`, BarBot | disallow | disallow | required | §2.2.4 |
| `grp-digit-in-token` | `/x`, Bot2 | unspecified | — | — | refused as input: `Bot2` is not an identifier (§2.2.1 MUST); see D22 |
| `grp-digit-in-token` | `/x`, Bot | unspecified | allow | choice | `ua_value` (`prefix` names `Bot`), `pre_group_rule` |
| `size-long-line` | `/aaa…/public` | allow | allow | required | the rule does not match; a line limit is excluded (4.7) |

Four old `unspecified` rows are settled as `required` on a MUST. `grp-unknown-between-agents` for
FooBot rests on §2.2.4's MUST NOT: the other readings would let a non-protocol record change group
parsing (D8). `enc-bom-mid-file` and `enc-bom-before-user-agent` `/a` rest on RFC 3629 §6's MUST
for a U+FEFF after byte 0 (D1). `esc-lower-hex-rule` `/a%3Cb` rests on RFC 3986 §2.1's hex-case
equivalence (D6). Each depends on a referenced RFC that §2.2.2 or §2.3 cites, which D1 and D6 ask
the maintainer to confirm.

Rows the revisions moved, against the first draft: `enc-bom-start` `/a` (allow, `choice` to
disallow, still `choice`), `enc-bom-mid-file` `/a` (`choice` to `required`),
`enc-bom-before-user-agent` `/a` (`choice` to `required`), `enc-bom-doubled` `/a` (`choice` to
`recommended`) and `esc-lower-hex-rule` `/a%3Cb` (`choice` to `required`). The second review
moved `enc-bom-start` `/a` from `recommended` back to `choice`, once `keep` joined `R`. The
reserved-octet change (`reserved_class`) moves no manifest row: `esc-query-wildcard` and both
`%2F` cases come out the same under all three readings. Its wider trigger fires on no further
row: no manifest target path holds a raw reserved octet other than `/` and `$`.

**Amendment (2026-12-04, U-match).** The code computed the manifest with 2.4's closure; the
derivation is in `dev/library-comparison/fixtures/edge-cases/manifest.csv`; no test has held it
since 2026-12-11, and `test-edge-decisions.R` and `test-matcher-rules.R` hold the points. It agrees with the table above on every row
but one, and the manifest has two rows the table does not list:

- `grp-rule-before-user-agent` `/y` is `recommended`, not `required` (decision `disallow`
  unchanged; points `pre_group_rule`, `wildcard_groups`). Under `pre_group_rule = global` the
  rule before the first `User-agent` line forms a `*` group of its own, and under
  `wildcard_groups = first` that group alone applies, so `/y` is allowed. `first` is in `R`
  and `global` is not (`pre_group_rule`'s `R` is `ignore` alone), so the answer holds over `R`
  and not over `C`. The hand evaluation missed the combination. Reported, not adjusted.
- `grp-rule-before-user-agent` `/x` keeps the table's decision and basis (`allow`,
  `recommended`), but its points are `pre_group_rule; wildcard_groups`, not `pre_group_rule`
  alone: under `global` the same two `*` groups form, and `wildcard_groups` then decides which
  of them applies.
- `grp-browser-user-agent` (added to the manifest after this table was written), FooBot is not
  its token: `/x` for `Mozilla` is `allow`, `choice` (`ua_value`, `pre_group_rule`), and `/x`
  for `Googlebot` is `allow`, `recommended` (`ua_value`, `pre_group_rule`). Both were derived
  by the enumerator, not by hand.

The totals over the manifest's 109 rows are 77 `required`, 6 `recommended`, 25 `choice` and 1
refused as input. No old `allow` or `disallow` changed its decision under `p`.

**Figure 6 stands (ROBO-yzkpvkfg, #69; read on 2026-12-31).** Figure 6 (3.2: a raw `*` or `$` in
the target compares as `%2A` or `%24`) is built as this spec states, in one helper of
`R/match-rfc9309-v1.R` (`rfc9309_figure6_form_v1()`). No other backend reads it that way
([reserved-escapes.md](reserved-escapes.md)), and the live probes agree with them: Bingbot does not
follow it for `%2A` or `%24`, and Googlebot not for `%24`
([crawler-fetch-probes.md](crawler-fetch-probes.md)). The reading stays, because this matcher answers
for what the RFC says. `esc-dollar-then-star`'s `choice` basis is as predicted. The lone `%` is
settled as `lone_percent` (4.5, #126).

## 9. Units and the order of work

1. **U-spec, this merge request.** This file only, docs-only, so the T0 gate. No code, test,
   manifest or other doc changes.
2. **U-match, one code unit, after the maintainer approves this spec.** It waits for ROBO-wnctbqcu
   to land, since both edit `design/reader-token-model.md`. ROBO-qktwitkk, which also edits
   `design/target-encoding-matrix.md`, has landed on main (57b8e19). Its commits, in order:
   1. pins of today's behavior that the unit will move (the `capability_unavailable` rows);
   2. the matcher under `p` (`R/match-rfc9309-v1.R`), with the fixed-point tests and each
      per-point test's assertions on the `p` answer and the other reading's answer;
   3. the basis: triggers, the closure, enumeration and the two columns, with the per-point
      tests' basis and `rfc9309_basis_points` assertions, the interaction tests and the
      self-tests;
   4. the wiring: registry, capability entry and validator, selection, reader table, results
      schema, both schema revisions and the history comment, roxygen and `man/`;
   5. the manifest re-derivation, its pins, the two `dev/blind-reader` scripts and the catalog;
   6. the amendments of section 10 and one `NEWS.md` bullet.

U-match owns these files: `R/engine-contract-v1.R`; the new `R/match-rfc9309-v1.R`; `man/`; a
new matcher test file; the per-row manifest pins; the edge-case catalog's
column test, which today asserts the exact 10 columns and `rfc9309_decision %in% c("allow",
"disallow", "unspecified")`; the raw-file test, which runs the
manifest under every reader, `rfc9309` with `FooBot`, and so gains decisions; the 16 test files
that mention `capability_unavailable`, the registry's test helper among them; the seam
pin's `seam_new_columns`; `tests/testthat/fixtures/edge-cases/manifest.csv`;
`dev/blind-reader/sample.R` and `dev/blind-reader/score.R`, whose `differ`, `silent` and
`rfc_differs` sets key on `"unspecified"` and move to `rfc9309_basis != "required"`;
`design/edge-case-catalog.md`; `design/library-comparison.md`; `design/PRD.md`;
`vignettes/articles/coming-from-robotstxt.Rmd`; `scripts/check-policy-anchors.R`; the docs of
section 10; and `NEWS.md`.

## 10. Amendments for the code unit

The "no RFC matcher" statements U-match amends. This is a list, not edits; this merge request
touches none of them.

- `design/engine-profiles.md` §6, the capability table's `rfc9309` row ("capability_unavailable —
  no strict-RFC matcher built"), and the sentence after the table ("Requesting
  matching/group-selection for an unavailable backend"). This file is on the gate's
  `docs_exclude` list, so its edit belongs in the T1 code merge request.
- `design/target-encoding-matrix.md`, the "Proposal" bullet "**rfc9309 backend:**
  `capability_unavailable`; no proposal", as it stands on main since ROBO-qktwitkk landed
  (57b8e19).
- `design/adr/0002-evaluator-url-preprocessing.md`, Consequences: "the rfc9309 backend is
  `capability_unavailable` in every mode". The symmetry check then covers rfc9309 too.
- `design/engine-contract-v1.md`: "The rfc9309 backend is `capability_unavailable` whatever the
  mode"; "on every `rfc9309` row, which has no matcher"; "RFC 9309 matcher requests return
  `matcher_status = "capability_unavailable"`"; "`rfc9309` is both `capability_unavailable` and
  unbounded"; and "moves from `capability_unavailable` to `input_invalid`", a historical sentence
  to keep with a dated note.
- `R/engine-contract-v1.R`: the roxygen "on every `rfc9309` row, which has no matcher" and its
  output in `man/robots_evaluate_text_v1.Rd`; the comment above `engine_backend_capability_v1()`
  ("`rfc9309` is unavailable AND unbounded"); the comments on `reader_group_selection_v1()` ("every
  rfc9309 row, has NA selection columns") and on the results frame ("and on every rfc9309 row");
  and the comment above `ceiling_cut_readable_v1()` ("rfc9309, assumed_rfc9309 and bing keep a
  cut incomplete"), as section 7 says.
- `design/PRD.md` §13, Amendment A: "`rfc9309`/`yandex` are `capability_unavailable` until the
  ADR-009 §4 gating (reproducible differential + conformance corpus + ABI/provenance/licensing
  review) is met", and the 2026-07-19 update's "`rfc9309` and `bing` stay
  `capability_unavailable`". A dated update note says how U-match meets that gate (D33).
- `vignettes/articles/coming-from-robotstxt.Rmd`: "The `rfc9309` matcher is not built yet, and
  says so instead of falling back". This file is not `design/**/*.md`, so its edit belongs in the
  T1 code merge request.
- `design/reader-token-model.md`, after ROBO-wnctbqcu: §1 "**rfc9309 has no matcher.**" and the
  table's Matcher cell "none"; §2.3 "rfc9309: no selection"; §2.4 "They are NA where no matcher
  exists, the rfc9309 backend." and the table's `rfc9309` line; §7's "rfc9309 × any | none: no
  matcher" row; and a one-line pointer from §1 to this file.
- `design/edge-case-catalog.md`: the `rfc9309_decision` column definition in "Reading the
  fixtures", the `esc-pct7e-rule-tilde-url` row (its "reads as the rule side too" becomes the
  `rule_decoding` choice), and every row whose RFC column says `unspecified`.
- `design/library-comparison.md`: its RFC verdicts (§2.2.2 tie "prefers Allow", "most octets",
  inner `$` unspecified, the §2.2.1 token, §2.2.2 unreserved decoding, CR as a line end, §2.3
  UTF-8), re-checked against section 4.

## 11. Decisions for the maintainer

Each choice this spec makes that you may want to change, with the recommended answer. D1 to D19
and D28 are readings; D20 to D27 and D29 on are output and process. Entries the review revision
added or changed say "Revised".

- **D1 BOM.** Revised. RFC 3629 §6, which §2.3 cites, makes handling a leading U+FEFF a SHOULD,
  reading it as text a MAY, and reading any later one as text a MUST. So both readings of a
  leading BOM are in `R`, and stripping a later U+FEFF leaves `C`. The choice is `p`'s: strip
  (Google's behavior, the recommended reading; §6 calls it ignoring the signature, the same
  parse), which disallows `enc-bom-start` `/a`, `choice`; or keep, which allows it, `choice`,
  as the first draft decided. Either way three other BOM rows become `required` or `recommended`
  (8.4). Recommended: strip.
- **D2 The permitted set.** A reading is in `C` unless the prose, ABNF or a figure rules it out.
  Recommended: keep.
- **D3 Token matching.** Whole-token equality only; prefix and substring matching are outside `C`.
  Recommended: keep (ABNF `product-token`, Figure 2).
- **D4 Malformed `User-agent` values.** `p` skips the line, so `Googlebot/2.1` names no group.
  Recommended: keep. Google reads it as `Googlebot`, so this row departs from Google.
- **D5 Reserved octets.** Revised. `p` compares every reserved octet as written, on both sides and
  in every position, so a `*` that spans the `?` keeps the rule's meaning. Figure 4 row 2's
  reading, which encodes reserved octets as data by the target component they land in, stays in
  `C` and `R` twice (`figure4_data`, `figure4_delimiter`). The literal reading, which encodes
  every reserved octet, stays excluded by Figure 4 row 1, so `/` against `%2F` in the path is
  `required`. Recommended: keep. Including the literal reading would make both `%2F` cases
  `choice`.
- **D6 Hex case.** Revised. No longer a variant: RFC 3986 §2.1's sentence on hex digits, part of
  the percent-encoding §2.2.2 applies to robots.txt paths and the URI alike and not scoped to
  URIs, makes `%3c` and `%3C` equivalent (3.2). `esc-lower-hex-rule` `/a%3Cb` becomes
  `required`. Recommended: keep it fixed.
- **D7 Rule-side decoding.** `p` decodes unreserved escapes in rules. Recommended: keep.
- **D8 Unknown records between `User-agent` lines.** The splitting reading is outside `C` under
  §2.2.4, so `grp-unknown-between-agents` is `required`. Recommended: keep.
- **D9 Other records.** No reading lets another record change an answer. Recommended: keep.
- **D10 Specificity.** Revised. `p` counts the canonical pattern's literal octets. `C` gains
  `represented` (a kept escape counts one), and `matched` takes the largest count over a
  pattern's matches. Recommended: keep `p`.
- **D11 Ties.** `p` sends every tie to allow. Recommended: keep.
- **D12 Empty pattern.** `p` reads it as no restriction; matching everything stays in `C`. Revised
  keyword: silent, not a textual conflict. Recommended: keep, as decided.
- **D13 Slashless patterns.** `p` accepts a leading `*` and skips other slashless patterns.
  Recommended: keep.
- **D14 Inner `$`.** `p` reads every raw `$` as an end assertion. Recommended: keep.
- **D15 Limit.** Revised. `p` reads 512,000 bytes and drops the cut line. The basis is exact only
  when every byte cutoff is enumerated, else `choice`; a cut fetched body is always `choice`.
  Recommended: keep, and let the code unit choose exact or conservative by cost.
- **D16 Final line.** `p` reads a last line with no line end. Revised keyword: silent.
  Recommended: keep.
- **D17 NUL.** `p` skips a line holding a NUL. Recommended: keep.
- **D18 Encoding.** `p` bridges nothing and skips invalid lines. Recommended: keep.
- **D19 Misspellings.** `p` has no leniency; `C` models one ASCII-letter edit. Recommended: keep.
- **D20 Columns.** `rfc9309_basis` and `rfc9309_basis_points`, after `group_note`. Recommended:
  both, there.
- **D21 Policy-decided rows.** Basis `NA` on rows the matcher did not decide. Recommended: `NA`.
- **D22 The `Bot2` manifest row.** The token screen refuses it, so it has no rfc9309 answer.
  Recommended: an empty `rfc9309_decision` and basis, clause "§2.2.1 MUST (token refused)", with
  the column's value set stated as `allow`, `disallow` or `""`, as the loaders read an empty cell
  (8.3).
- **D23 Keyword case.** Revised. RFC 5234 §2.3 is now quoted (4.7), so `oth-directive-letter-case`
  is `required` on it. Recommended: pin it.
- **D24 Publishing the register.** `engine_backend_capability_v1()$rfc9309$variant_points`.
  Recommended: publish.
- **D25 Self-test bound.** Revised. 4,096 combinations per row for self-test A, now over the
  applicable points, which makes A exhaustive over the declared model on the rows within the
  bound; a row past it gets B and C only. Recommended: keep.
- **D26 Reasons.** A new `robots_txt_implicit_allow`; `default_allow` for no group, no match and
  an empty group. Recommended: keep.
- **D27 Reader size cell.** The `rfc9309` reader's `body_limit_bytes` becomes 512,000, and
  `policy_limit_v1()` gives the `rfc9309` ruleset 512,000 too, so `policy_body_limit_bytes`
  agrees. Recommended: yes, both.
- **D28 DEL.** Added. The ABNF range admits DEL and its comment excludes controls. `p` reads DEL
  as a pattern octet; the control reading stays in `C` (`del_octet`). Recommended: keep. Since
  2026-12-31 the point also covers U+0080 to U+009F (#245).
- **D29 Trigger closure.** Added. Triggers are evaluated under every combination of the closed
  points, to a fixed point, with a stated contract (2.4). Recommended: keep; the cost is a few
  extra reruns on rows where readings interact.
- **D30 Cut bodies.** Added. `ceiling_cut_readable_v1()` reads a cut of at least 512,000 bytes for
  ruleset `rfc9309` with backend `rfc9309`, decided under `p` with basis `choice`, which the
  evaluator forces from its `body_cut` flag, since the adapter never sees the cut (4.3); the
  `assumed_rfc9309` and `bing` rulesets keep a cut incomplete (`bing` only below 512,000 stored
  bytes since 2026-12-31, #238). Recommended: yes.
- **D31 Group selection provenance.** Revised. `application_choice`, not `documented`, since the
  published `documented` means a vendor's documentation. Recommended: `application_choice`.
- **D32 Selection source.** Revised. `design/rfc9309-matcher.md#group-selection`, an explicit
  anchor, with `scripts/check-policy-anchors.R` extended to check it. Recommended: yes.
- **D33 The PRD's ADR-009 §4 gate.** Added. `design/PRD.md` keeps `rfc9309` unavailable "until
  the ADR-009 §4 gating (reproducible differential + conformance corpus + ABI/provenance/licensing
  review) is met". ADR-009 is not in this tree, so this spec quotes only the PRD's summary.
  Recommended: U-match meets the gate in its merge request and records it in a dated PRD note:
  the conformance corpus is the re-derived manifest and the per-point tests; the differential is
  the rfc9309 matcher against the google backend over the manifest, reported, not required to
  agree; ABI and licensing do not apply to package-own R code with no vendored core; provenance is
  this file and the published register. If you read the gate as needing more, U-match waits.

**Settled 2026-12-02.** The maintainer accepted every recommendation above, with one change to
D33: the differential runs the rfc9309 matcher against the google, bing and yandex backends over
the manifest, reported per backend and not required to agree. A row whose token a backend cannot
take yet (bing and yandex take only their profile tokens until ROBO-bqfdoimn's generic token
mode) is reported as unsupported for that backend, never dropped. D5 stands, pending
ROBO-nchzlupa's check of the RFCs, engine documents, code and live engines; a change it finds is
an amendment to this spec, not a hold on U-match. The validator reports the risks the D1 and D4
readings depend on (ROBO-wjdzqtcu for a leading BOM; `user_agent_cut` for a cut
`User-agent` value).

ROBO-nchzlupa's offline layers for D5, the RFC clauses and the backends' code, are in
[reserved-escapes.md](reserved-escapes.md); its documents and live layers are not, so D5 stands.
