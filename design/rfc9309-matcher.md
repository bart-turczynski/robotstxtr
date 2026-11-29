# The RFC 9309 matcher and its decision basis (ROBO-tcgppljp)

Status: specification, 2026-11-29, for the maintainer's review. No code implements it yet. One
later code unit builds from it (section 9). Code claims were checked against origin/main 1ec2c57.
RFC 9309 is quoted from the RFC Editor's plain-text copy. Each quote joins the text's wrapped
lines with one space, and a word the text file splits at a hyphen (`user-` / `agent`) is joined
back. A quote from a figure's table cell joins the cell's lines the same way. An ABNF production
is quoted without its `;` comments. No other RFC is quoted: RFC 3986 and RFC 5234 were not fetched for this spec, so every
point that depends on them says so and quotes nothing from them.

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

The full product of section 4's readings has hundreds of millions of combinations. The matcher does
not enumerate it per row. Each variant point has a trigger: a predicate on the body, the rule set,
the URL and the token that is true whenever the point can change the answer. For each row:

1. Evaluate the row under `p`. Its answer is `d`.
2. Find the triggered points.
3. If none is triggered, the basis is `required`.
4. Otherwise evaluate the row under every combination of the triggered points' readings, with
   every untriggered point at its `p` reading, each combination a full rerun (2.2).
5. Apply 2.1 to those answers. A combination is in `R` when every point's reading in it is in
   that point's `R`.

A trigger MUST be conservative: when in doubt it fires. A trigger that fires without need only
costs time, and the answer comes out the same. A trigger that misses a case makes the basis claim
too much. One point is computed conservatively rather than exactly (`parse_limit`, 4.3): its
basis can only understate, never overstate. Section 8 tests the triggers.

The results also gain `rfc9309_basis_points`: the ids of the triggered points whose readings
changed the answer, joined by `"; "` in section 4's order. A point is listed when two evaluated
combinations that differ at that point alone give different answers. It is `NA` when the basis is
`required`. A `choice` answer is hard to use without knowing which point made it one.

Both columns are `NA` on every row the rfc9309 matcher did not decide: other backends, policy
decided rows (`not_needed`), partial evidence and input-invalid rows.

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
   the first `/` when there is no authority, as ADR 0002 §4 reads such input. Keep a `?` and the
   query. Drop a `#` and everything after it. An empty path is `/`.
2. **Rule operators first.** In a rule, a raw `*` and a raw `$` are operators (§2.2.3). They are
   recognized from the rule's spelling before anything is decoded. `%2A` and `%24` are never
   operators (4.10).
3. **Octet classes.** Every other octet, on both sides, is put in canonical form by class. The
   RFC 3986 sets are used by name only; their text was not fetched for this spec. The code unit
   copies the sets from RFC 3986 §2.2 and §2.3 and cites them.
   - Unreserved (`ALPHA`, `DIGIT`, `-`, `.`, `_`, `~`): raw. An escape of one, `%7E` or `%7e`, is
     decoded on the target side (the MUST) and, under `p`, on the rule side too (4.5).
   - Non-ASCII octets: encoded as `%HH` (the MUST).
   - Reserved octets fixed by the RFC's own figures: `/` in the path and the first `?` stay raw as
     delimiters (Figure 4, row 1). In the query, `=` stays raw, and `:` and `/` are encoded as data
     (Figure 4, row 2). `*` and `$` in the URI are data, encoded as `%2A` and `%24` (Figure 6). A
     delimiter never equals its own escape: `%2F` is not `/`.
   - Reserved octets no figure shows: data under `p`, encoded as `%HH`, so a raw `;` equals `%3B`
     (4.7).
   - Other ASCII octets (a space, `"`, `<`, `>`, `\`, `^`, `` ` ``, `{`, `|`, `}`, DEL, and a `%`
     not followed by two hex digits): encoded as `%HH` under `p`, so a raw octet equals its escape
     (4.8).
   - Every `%HH` the steps keep is written with uppercase hex. Figure 4 writes every encoded octet
     in uppercase (`%E3%83%84`, `https%3A%2F%2Ffoo.bar`), so the encoder's own output case is not a
     variant. The case of an escape written in the input is one (4.6).
4. **Match.** A rule matches when its canonical pattern matches the canonical target from the
   target's first octet: "The matching MUST start with the first octet of the path." A literal
   compares octet for octet. `*` matches any run of octets, including `/`. `$` asserts the end of
   the target. A pattern with no `$` matches any target it is a prefix of: "The match evaluates
   positively if and only if the end of the path from the rule is reached before a difference in
   octets is encountered."

The delimiter and data mapping is the point the maintainer should review hardest. Read literally,
the first MUST encodes every reserved octet, `/` and `?` included. Figure 4, row 1 keeps
`/foo/bar?baz=quz` as is, so the text's own example excludes that reading for the path's `/` and
the query's `?`. The literal reading would also flip `esc-pct2f-rule-slash-url`: the rule `/a%2Fb`
would match the URL `/a/b`, since both would encode to `%2Fa%2Fb`. Under this spec it does not.
`/a/b` is allowed and `/a%2Fb` is disallowed, both `required`.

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

The reader's choices follow the independent reading in
`_scratch/bdv2-run-2026-11-29/ROBO-tcgppljp/consult-rfc9309-rules.md` (section 6 audits it),
with one exception: an empty pattern means no restriction (4.13).

Summary, in register order:

| Id | Point | Keyword | Readings in `C` | In `R` | `p` |
| --- | --- | --- | --- | --- | --- |
| `encoding` | a body that is not UTF-8 | MAY | 4 | 4 | no bridge; skip invalid lines |
| `bom` | U+FEFF bytes | silent | 3 | 3 | keep as bytes |
| `nul` | NUL octets | silent | 3 | 3 | the line is malformed |
| `final_line` | a last line with no line end | textual conflict | 2 | 2 | read it |
| `pattern_ws` | a space, tab or control inside a pattern | silent | 3 | 3 | skip the line |
| `misspelling` | a misspelled `allow`, `disallow` or `user-agent` | MAY | 2 | 2 | no leniency |
| `ua_value` | a `User-agent` value outside `product-token` | silent | 3 | 3 | skip the line |
| `pre_group_rule` | a rule outside any group | SHOULD | 2 | 1 | ignore it |
| `wildcard_groups` | several `*` groups | silent | 3 | 3 | merge them all |
| `parse_limit` | the size limit and a cut line | SHOULD + MUST | open | open | 512,000 bytes, drop the cut line |
| `slashless_star` | a pattern that starts with `*` | textual conflict | 2 | 2 | accept it |
| `slashless_other` | another pattern without a leading `/` | silent | 2 | 2 | skip the rule |
| `inner_dollar` | a `$` that is not last, or several | silent | 3 | 3 | an end assertion |
| `empty_pattern` | `Allow:` or `Disallow:` with no value | textual conflict | 2 | 2 | no restriction |
| `rule_decoding` | an escaped unreserved octet in a rule | silent | 2 | 2 | decode it |
| `hex_case` | `%3c` against `%3C` | silent | 2 | 2 | equal |
| `reserved_class` | reserved octets no figure shows | textual conflict | 2 | 2 | data |
| `other_ascii` | ASCII octets neither reserved nor unreserved | silent | 2 | 2 | a raw octet equals its escape |
| `star_unit` | what one `*` step consumes | silent | 2 | 2 | octets |
| `path_case` | letter case in matching | SHOULD | 2 | 1 | case sensitive |
| `specificity` | what "most octets" counts | silent | 4 | 4 | literal octets of the canonical pattern |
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
  NUL next to an ASCII letter.
- Isolating body. `User-agent: *` LF `Disallow: /caf` `E9` LF, URL `/caf%C3%A9`: `transcode`
  disallows, `p` allows.
- Note. A body that is not UTF-8 does not make every answer on it `choice`. The basis is about
  the answer. `enc-latin1-comment` has its bad byte in a comment, and every reading disallows
  `/a`, so it is `required`.

#### `bom`: U+FEFF bytes

- Clause. None. The RFC never mentions a byte-order mark. `EF BB BF` before `User-agent` fits no
  production of the §2.2 ABNF. Bounded by §2.3.1.5, as above.
- Keyword. Silent.
- Readings in `C`. `keep` (p): the bytes stay, so the line's key is not a known one and the line
  is skipped. `strip_leading`: strip one U+FEFF at byte 0. `strip_line`: strip every U+FEFF at the
  start of any line.
- In `R`. All three.
- `p`. `keep`. Reason: the independent reading's proposal, adopted as decided. It is the reading
  that adds the least to the text. Google strips a leading BOM; decision D1 asks whether to follow.
- Trigger. The body holds `EF BB BF` at the start of a line.
- Isolating body. `EF BB BF` `User-agent: *` LF `Disallow: /a` LF, URL `/a`: `strip_leading`
  disallows, `p` allows, since the rule is then outside any group (`pre_group_rule`).

#### `nul`: NUL octets

- Clause. None directly. NUL is `%x00`, outside `UTF8-char-noctl`, so a line holding one fits no
  production. Bounded by §2.3.1.5.
- Keyword. Silent.
- Readings in `C`. `malformed` (p): the line is skipped. `truncate`: the line ends at its first
  NUL. `strip`: every NUL is removed before line splitting.
- In `R`. All three.
- `p`. `malformed`. Reason: the independent reading's proposal; it neither truncates nor strips.
- Trigger. The body holds a NUL.
- Isolating body. `User-agent: *` LF `Disallow: /a` NUL `b` LF, URL `/a`: `truncate` disallows,
  `p` and `strip` allow.

#### `final_line`: a last line with no line end

- Clause. ABNF: `EOL = *WS [comment] NL`, and every `rule` and `startgroupline` ends in `EOL`. §2.1:
  "The group is terminated by a user-agent line or end of file." §2.3.1.5, as above.
- Keyword. Textual conflict. The ABNF ends every line with `NL`; the prose lets a group end at the
  end of the file.
- Readings in `C`. `read` (p): an otherwise valid last line is read. `drop`: a line without `NL`
  is outside the grammar and skipped.
- In `R`. Both.
- `p`. `read`. Reason: §2.1's "end of file" and §2.3.1.5's "MUST try to parse each line".
- Trigger. The body does not end in CR or LF, and its last line is a rule or a `User-agent` line.
- Isolating body. `User-agent: *` LF `Disallow: /a` with no final LF, URL `/a`: `drop` allows.

#### `pattern_ws`: a space, tab or control inside a pattern

- Clause. ABNF: `path-pattern = "/" *UTF8-char-noctl` and `UTF8-1-noctl = %x21 / %x22 / %x24-7F`
  exclude the space, the tab, `#` and controls. `EOL = *WS [comment] NL` makes trailing white
  space part of the line end, so `Disallow: /a ` is the pattern `/a` (fixed, 4.9).
- Keyword. Silent for an inner space, tab or control (NUL is `nul`; CR and LF end the line).
- Readings in `C`. `skip` (p): the line is malformed. `cut`: the pattern ends at the first such
  octet and the rest is ignored. `keep`: the octet stays in the pattern as data, then goes
  through 3.2.
- In `R`. All three.
- `p`. `skip`. Reason: the independent reading's general recovery, a malformed line is skipped.
- Trigger. A pattern holds a space, a tab or a control octet before its line end.
- Isolating body. `User-agent: *` LF `Disallow: /a b` LF, URL `/a`: `cut` disallows.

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
- `p`. `skip`. Reason: the independent reading's proposal; no token is extracted from an invalid
  value.
- Trigger. A `User-agent` line's value is not a `product-token`.
- Isolating body. `User-agent: *` LF `Disallow: /b` LF `User-agent: FooBot/1.0` LF `Disallow: /a`
  LF, token `FooBot`, URL `/a`: `skip` and `prefix` disallow (the rule joins `*`, or FooBot's own
  group), `opaque` allows.

The caller's token is never in question. The facades refuse a token outside `identifier` on the
`rfc9309` backend before any fetch (schema revision `2026-11-22.1`), so the matcher only sees
valid tokens.

#### `pre_group_rule`: a rule outside any group

- Clause. §2.2.2: "The crawler SHOULD ignore "disallow" and "allow" rules that are not in any group
  (for example, any rule that precedes the first user-agent line)."
- Keyword. SHOULD.
- Readings in `C`. `ignore` (p). `global`: such a rule is read as if under `User-agent: *`. The
  RFC names no alternative; this one stands for the departures.
- In `R`. `ignore`.
- `p`. `ignore`. Reason: the SHOULD.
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
- `p`. 512,000 bytes, cut line dropped: a line is read when its line end lies within the first
  512,000 bytes, or the body ends within them. Reason: the smallest limit the MUST allows, and no
  partial rule.
- Trigger, conservative. The body is longer than 512,000 bytes, and some line at or past the
  boundary, the cut one included, is a rule or a `User-agent` line under any reading. The set of
  limits is open, so the basis is not computed exactly. A triggered row is `choice` unless the
  code unit proves the answer is the same under the 512,000-byte prefix and the whole body and
  under every prefix ending at a line end between them, with the cut line both dropped and kept.
  This can understate the basis, never overstate it.
- Isolating body. 512,000 bytes of comment lines, then `User-agent: *` LF `Disallow: /a` LF, URL
  `/a`: `p` allows; a larger limit disallows.
- Output. `matcher_input_bytes` counts the bytes read under `p`. `matcher_body_truncated` is `TRUE`
  when the body is longer than 512,000 bytes.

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
  in front. Reading it as written is the same as `skip`, since a target always starts with `/`
  and such a pattern can never match from its first octet.
- In `R`. Both.
- `p`. `skip`. Reason: the independent reading's proposal; only §5.1's `*` case has support.
- Trigger. A non-empty pattern starts with neither `/` nor `*`.
- Isolating body. `User-agent: *` LF `Disallow: a` LF, URL `/a`: `prefix_slash` disallows.

#### `inner_dollar`: a `$` that is not last, or several

- Clause. §2.2.3, Figure 5: `$` "Designates the end of the match pattern."
- Keyword. Silent on a `$` anywhere but the end.
- Readings in `C`. `assert` (p): each raw `$` asserts the end of the target, wherever it stands, so
  `/a$b` can never match and `/a$$` is `/a$`. `literal`: a `$` that is not last is the data octet
  `$`, compared as `%24`. `skip`: the rule is malformed and skipped.
- In `R`. All three.
- `p`. `assert`. Reason: the independent reading's proposal; it keeps one meaning for `$`.
- Trigger. A pattern holds a raw `$` that is not its last octet, or more than one.
- Isolating body. `User-agent: *` LF `Disallow: /a$b` LF, URL `/a$b`: `literal` disallows.

#### `empty_pattern`: `Allow:` or `Disallow:` with no value

- Clause. ABNF: `rule = *WS ("allow" / "disallow") *WS ":" *WS (path-pattern / empty-pattern) EOL`
  and `empty-pattern = *WS`. §2.2.2: "The match evaluates positively if and only if the end of the
  path from the rule is reached before a difference in octets is encountered."
- Keyword. Textual conflict. Read literally, an empty pattern's end is reached at once, so it
  matches every target, and `Disallow:` alone disallows everything. The grammar makes the empty
  pattern a separate production from `path-pattern`, which suggests it is not a path.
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
  (`/foo/bar/%62%61%7A` matched as `/foo/bar/baz`) reads naturally as a rule.
- Trigger. A rule holds an escape of an unreserved octet.
- Isolating body. `User-agent: *` LF `Disallow: /%7Ea` LF, URL `/~a`: `as_written` allows.
- Manifest. `esc-pct7e-rule-tilde-url` moves to `choice` on both its rows, `/~joe` and `/%7Ejoe`.
  Under `as_written`, `/%7Ejoe` is decoded on the URI side to `/~joe` and no longer equals the
  rule's `%7Ejoe`.

#### `hex_case`: `%3c` against `%3C`

- Clause. None. RFC 9309 never says whether hex digits in an escape compare without regard to
  case. Any argument from RFC 3986's equivalence rules needs RFC 3986's text, which this spec does
  not quote.
- Keyword. Silent.
- Readings in `C`. `equal` (p): an escape the steps keep is compared in uppercase hex. `as_written`:
  escapes compare octet for octet.
- In `R`. Both.
- `p`. `equal`. Reason: the encoder's own output is uppercase (Figure 4), so input escapes are
  folded to match it.
- Trigger. A kept escape on either side holds a lowercase hex digit.
- Isolating body. `User-agent: *` LF `Disallow: /a%3cb` LF, URL `/a%3Cb`: `as_written` allows.
- Fixed. Decoding an unreserved escape does not depend on its case: `%7e` is the octet `~`.

#### `reserved_class`: reserved octets no figure shows

- Clause. §2.2.2's first MUST, quoted in 3.2, against Figure 4 rows 1 and 2.
- Keyword. Textual conflict. Read literally, the MUST encodes every reserved octet; Figure 4 keeps
  `/`, the first `?` and the query's `=` raw. So the figure treats some reserved octets as
  delimiters, which stay raw and never equal their escape, and others (`:` and `/` in a query
  value) as data. It does not classify the rest: in the path every reserved octet but `/`, `*` and
  `$`; in the query every one but the first `?`, `=`, `:`, `/`, `*` and `$`.
- Readings in `C`. `data` (p): those octets are data, encoded as `%HH`, so a raw `;` equals `%3B`.
  `delimiter`: they stay raw, and a raw `;` does not equal `%3B`.
- Excluded. The literal reading for `/` in the path, the first `?` and `=` in the query, which
  Figure 4 keeps raw. And a `delimiter` reading of `*` and `$` in the URI: Figure 6 matches the
  pattern `/path/file-with-a-%2A.html` against the URI `.../file-with-a-*.html`, so a raw `*` there
  must equal `%2A`.
- In `R`. Both.
- `p`. `data`. Reason: the MUST's own text, wherever no figure overrides it.
- Trigger. A rule or the target holds one of those octets, raw or escaped.
- Isolating body. `User-agent: *` LF `Disallow: /a;b` LF, URL `/a%3Bb`: `delimiter` allows.

#### `other_ascii`: ASCII octets neither reserved nor unreserved

- Clause. §2.2.2's MUSTs cover non-ASCII octets, reserved octets and unreserved escapes. An ASCII
  octet outside both RFC 3986 sets (a space, `"`, `<`, `>`, `\`, `^`, `` ` ``, `{`, `|`, `}`, DEL,
  or a `%` with no two hex digits after it) is in neither. The decoding MUST exempts its escape
  ("unless ... the character is outside the unreserved character range") without forbidding a
  decode.
- Keyword. Silent.
- Readings in `C`. `equal` (p): the raw octet and its escape are one form (`%HH`). `distinct`: the
  raw octet and its escape stay different.
- In `R`. Both.
- `p`. `equal`. Reason: such an octet cannot appear raw in a valid URI, so its escaped form is the
  one a client sends.
- Trigger. Such an octet appears raw on one side and escaped on the other.
- Isolating body. `User-agent: *` LF `Disallow: /a%5Cb` LF, URL `/a\b` under `"none"`: `distinct`
  allows.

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
  with each operator counted as one. `as_written`: the octets of the pattern as written in the
  file, operators included. `matched`: the octets of the target the match consumed, a `*`'s run
  included.
- In `R`. All four.
- `p`. `canonical_literal`. Reason: the independent reading's proposal; operators carry no
  specificity of their own, and the count is taken where comparison happens.
- Trigger. An allow rule and a disallow rule both match the target.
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
- In `R`. The first three; each follows the SHOULD under its own definition of "equivalent".
  `disallow_all` departs from it for identical rules.
- `p`. `allow_all`. Reason: the independent reading's proposal; it follows the SHOULD under every
  definition of "equivalent".
- Trigger. Under some `specificity` reading, the best allow and the best disallow match tie.
- Isolating body. `User-agent: *` LF `Disallow: /a*` LF `Allow: /a$` LF, URL `/a`: every count
  ties; `allow_identical` disallows, so `/a` is allowed, `choice`. With `Allow: /a` and
  `Disallow: /a`, every reading in `R` allows: `recommended`.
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
| Comments | ABNF `comment = "#" *(UTF8-char-noctl / WS / "#")`; `UTF8-1-noctl` excludes `#` | `#` ends the pattern (`cmt-hash-in-rule`, `cmt-inline-comment`) |
| Blank and comment lines inside a group | ABNF `group = startgroupline *(startgroupline / emptyline) *(rule / emptyline)`, `emptyline = EOL` | they change no state (`grp-blank-line-in-group`, `grp-blank-line-between-agents`) |
| `User-agent` after a rule | the same `group` production; §2.1 "The group is terminated by a user-agent line or end of file." | starts a new group (`grp-user-agent-after-rule`) |
| Unknown records | §2.2.4 MUST NOT, quoted in 4.2 | keep the state and change no answer (`grp-sitemap-mid-group`, `grp-unknown-between-agents`) |
| Other malformed lines | §2.3.1.5 MUSTs | skipped, state kept. The model keeps this one reading (2.3) |
| Token case | §2.2.1 "Crawlers MUST use case-insensitive matching to find the group that matches the product token and then obey the rules of the group." | ASCII case-insensitive (`grp-token-letter-case-in-file`) |
| Whole-token equality | ABNF `product-token`; Figure 2's heading "Two groups that match the same product token exactly" | a group matches when its value equals the token, whole. Prefix and substring matching are excluded (D3) (`grp-googlebot-image-fallback`) |
| Merging the token's groups | §2.2.1 MUST, quoted in 4.3 | all merged (`grp-same-agent-twice`) |
| No group | §2.2.1 "If no group matches the product token and there is no group with a user-agent line with the "*" value, or no groups are present at all, no rules apply." | allow (`blank-whitespace-only`, `cmt-only`, `content-*`) |
| An empty group | §2.1 "The last group may have no rules, which means it implicitly allows everything."; §2.2.2 "If no match is found amongst the rules in a group for a matching user-agent or there are no rules in the group, the URI is allowed." | allow (`cmt-user-agent-only`) |
| No match | the same §2.2.2 sentence | allow |
| `*` and `$` support | §2.2.3 "Crawlers MUST support the following special characters:" | `*` matches any run (`**` is `*`); a final `$` ends the match (`esc-double-star`, `esc-star-dollar`) |
| Query in matching | Figure 4, row 1 | the query takes part (`esc-query-wildcard`) |
| Non-ASCII octets | §2.2.2 first MUST | encoded on both sides (`enc-nonascii-rule-raw-url`, `enc-escaped-rule-raw-url`) |
| `%2F` against `/` | §2.2.2 second MUST's reserved exemption; Figure 4, row 1 | distinct (`esc-pct2f-rule-slash-url`, `esc-slash-rule-pct2f-url`) |
| A line limit below 512,000 bytes | §2.5 MUST | excluded (`size-long-line`) |
| Keyword case (`USER-AGENT`, `DISALLOW`) | ABNF quoted strings, case-insensitive under RFC 5234 | case-insensitive (`oth-directive-letter-case`). RFC 5234's text was not fetched, so this is recorded unquoted. The code unit MUST quote RFC 5234 §2.3 before pinning the row as `required` (D23) |

One SHOULD is not a variant point. §2.2.3: "If crawlers match special characters verbatim in the
URI, crawlers SHOULD use "%" encoding." with Figure 6 (`/path/file-with-a-%2A.html`,
`/path/foo-%24`). It tells a file's author how to spell a literal `*` or `$`. It gives the matcher
no choice: 3.2's step 2 already reads `%2A` and `%24` as literals and never as operators. So it
contributes no reading to `C`.

## 5. Group selection for the rfc9309 reader

The rfc9309 matcher selects groups by §2.2.1: the token's own groups, merged, else every `*`
group, merged. That is the package's `exact_else_wildcard` mode as `supported_profiles_row_v1()`'s
comment defines it ("Merge every group naming this token exactly; only if no such group exists,
merge the `User-agent: *` groups"). Merging several `*` groups is the reader's choice
(`wildcard_groups`, 4.3).

On every valid `rfc9309`-backend row, under any ruleset, with or without a reader:

- `group_selection = "exact_else_wildcard"`;
- `group_selection_provenance = "documented"`;
- `group_selection_source = "design/rfc9309-matcher.md#5-group-selection-for-the-rfc9309-reader"`,
  a new source string (S13 in `reader_selection_sources_v1()`);
- `group_note` `NA`: no note applies;
- `group_token`: the token whose groups decided, as the caller gave it; `"*"` when the `*` groups
  did; `NA` when no group applied.

This is a contract change. Today `reader_group_selection_v1()` gives every rfc9309-backend row
`NA` selection columns, and `engine_reader_group_selection_v1()` has one `rfc9309` row with `NA`
mode, tier and source. The code unit makes that row `exact_else_wildcard` / `documented` / S13.
It amends `design/reader-token-model.md` §2.3 ("rfc9309: no selection") and the §2.4 table's
rfc9309 line to match. ROBO-wnctbqcu edits that file in this run, so the amendment lands after it.

## 6. Audit of the independent reading

Each claim of `consult-rfc9309-rules.md` was checked against the RFC text. "C" numbers follow its
list.

| Claim | Verdict | Note |
| --- | --- | --- |
| §2 ends at §2.5 | holds | |
| C1 equivalent against equal-length | holds | `tie` |
| C2 path case | holds with correction | the RFC writes "case sensitive", unhyphenated |
| C3 rules before a group | holds | `pre_group_rule` |
| C4 limits and the cut line | holds | `parse_limit` |
| C5 encoding bridge, a family of choices | holds | `encoding` |
| C6 malformed records, BOM, NUL, final newline | holds | silent points bounded by §2.3.1.5; its proposals are `p` |
| C7 slashless patterns | holds | a textual conflict, `slashless_star` |
| C8 wildcard merging | holds | `wildcard_groups` |
| C9 token matching | holds | the substring SHOULD is about the identification string, not the file |
| C10 rule-side decoding | holds | `rule_decoding` |
| C11 hex case | holds with correction | only as RFC 9309's silence; its RFC 3986 citation is unverified and not used |
| C12 reserved encoding against Figure 4 | holds, understated | the literal reading would flip `esc-pct2f-rule-slash-url`; Figure 4 row 1 excludes it for `/` and `?` (3.2, `reserved_class`) |
| C13 query in, fragment silent | holds | its RFC 3986 §§3.3 to 3.5 citation is unverified and not used (3.3) |
| C14 `%2A` and `%24` stay literals | holds with addition | it misses §2.2.3's SHOULD, classified in 4.7 as no variant |
| C15 inner or repeated `$` | holds | `inner_dollar` |
| C16 specificity counting | holds | `specificity`, a major point |
| C17 empty patterns | holds with correction | the text is stronger than "not expressly defined": read literally, an empty pattern matches everything (`empty_pattern`) |
| C18 other records | holds | the misspelling MAY's reach is ambiguous (`misspelling`) |
| C19 defaults and `/robots.txt` | holds | `robots_txt_query` |
| Concrete `User-agent`, special-character and grouping proposals | hold | consistent with the ABNF; they are proposals, adopted as `p` |
| The basis definition | holds | 2.1 |
| Its worked example | holds | `Disallow: /Case` past 600 KiB, URL `/case`: `recommended` allow; with `/case`, `choice` |
| The coverage caveat | holds | 2.3 |
| Retrieval, redirects and caching are not matcher variants | holds | 1 |

Points neither the ticket nor that reading listed, now in the register or in 4.7: §5.2's broken
example (1), CR alone as a line end, keyword case, `pattern_ws`, `other_ascii`, `star_unit` and
the reach of the implicit `/robots.txt` allow over a query.

## 7. The output

On an rfc9309-backend row the matcher decides:

- `matcher_status = "evaluated"`; `url_decision` `"allow"` or `"disallow"`.
- `reason`: `"rule_allow"` or `"rule_disallow"` when a rule decided; `"default_allow"` when no rule
  matched, no group applied or the group had no rules, as on the other backends; and a new
  `"robots_txt_implicit_allow"` when the target is `/robots.txt` (4.6), whatever the rules say.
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
move.

### 8.2 The invariance self-tests

- **A, per body.** For each manifest body, the full product of the readings of every point whose
  trigger fires on that body for any of its URLs and tokens. Every row's basis computed this way
  must equal the triggered computation of 2.4. When a body's product passes 4,096 combinations,
  the test says so and uses B and C for that body instead.
- **B, untriggered points.** For each manifest row and each point not triggered on it, each other
  reading of that point, combined with each combination of the triggered points, leaves the answer
  unchanged.
- **C, sampled interactions.** For each `required` row, 200 combinations over every point, drawn
  with a fixed seed, all give `d`.

A and B prove the triggers on the manifest. C samples interactions the triggers might miss. A
failure in any of them is a trigger bug, never a reason to weaken a pin.

### 8.3 Re-deriving the manifest

`tests/testthat/fixtures/edge-cases/manifest.csv` has 107 rows over 60 case ids. Its
`rfc9309_decision` column today holds "what RFC 9309 requires, or `unspecified` where the RFC does
not settle it" (`design/edge-case-catalog.md`, "Reading the fixtures"): `disallow` 44 times,
`allow` 33 and `unspecified` 30.

The new format: `rfc9309_decision` is the reader's `allow` or `disallow` (the answer under `p`).
Two columns join it: `rfc9309_basis` and `rfc9309_clause`, the clause that fixes a `required`
answer or the point ids that moved it. `unspecified` disappears; it reads as a basis that is not
`required`.

The method, row by row:

1. Read the body (`.txt` verbatim, `.hex` decoded), the path on `https://example.com` and the
   token.
2. Find the triggered points for that body, path and token.
3. Evaluate the row under every combination of the triggered points' readings, each a full rerun,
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

This spec's own hand evaluation, for the code unit to confirm. A row the code computes differently
is reported, not adjusted to match. The prediction: 75 rows `required`, 3 `recommended`, 28
`choice`, and 1 row refused as input. No old `allow` or `disallow` changes its decision under `p`.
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
| `enc-bom-start` | `/a` | unspecified | allow | choice | `bom`, `pre_group_rule` |
| `enc-bom-start` | `/b` | allow | allow | required | no rule matches `/b` |
| `enc-bom-mid-file` | `/a` | unspecified | allow | choice | `bom` |
| `enc-bom-before-user-agent` | `/a` | unspecified | disallow | choice | `bom` |
| `enc-bom-before-user-agent` | `/b` | unspecified | disallow | required | `/b` is disallowed under every reading, in `*` or FooBot's group |
| `enc-bom-doubled` | `/a` | unspecified | allow | choice | `bom`, `pre_group_rule` |
| `enc-utf16le-bom` | `/a` | unspecified | allow | choice | `encoding`, `nul`, `pre_group_rule` |
| `enc-utf16le-no-bom` | `/a` | unspecified | allow | choice | `encoding`, `nul` |
| `enc-utf16be-bom` | `/a` | unspecified | allow | choice | `encoding`, `nul`, `pre_group_rule` |
| `enc-latin1-rule` | `/caf%E9` | unspecified | allow | choice | `encoding` (`keep` disallows) |
| `enc-latin1-rule` | `/caf%C3%A9` | unspecified | allow | choice | `encoding` (`transcode` disallows) |
| `enc-latin1-comment` | `/a` | unspecified | disallow | required | the bad byte is in a comment; every `encoding` reading disallows |
| `enc-invalid-utf8-key` | `/a` | unspecified | allow | choice | `encoding` (`drop` gives `Disallow`) |
| `esc-pct7e-rule-tilde-url` | `/~joe` | disallow | disallow | choice | `rule_decoding` |
| `esc-pct7e-rule-tilde-url` | `/%7Ejoe` | disallow | disallow | choice | `rule_decoding` |
| `esc-lower-hex-rule` | `/a%3Cb` | unspecified | disallow | choice | `hex_case` |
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
| `grp-user-agent-with-space` | `/x`, FooBot | unspecified | allow | recommended | `pre_group_rule`: only `global` disallows |
| `grp-star-prefixed-token` | `/x` | unspecified | allow | choice | `ua_value` (`prefix` reads `*`), `pre_group_rule` |
| `grp-unknown-between-agents` | `/x` | unspecified | disallow | required | §2.2.4 MUST NOT: `Crawl-delay` does not split the two `User-agent` lines |
| `grp-unknown-between-agents` | `/x`, BarBot | disallow | disallow | required | §2.2.4 |
| `grp-digit-in-token` | `/x`, Bot2 | unspecified | — | — | refused as input: `Bot2` is not an identifier (§2.2.1 MUST); see D22 |
| `grp-digit-in-token` | `/x`, Bot | unspecified | allow | choice | `ua_value` (`prefix` names `Bot`), `pre_group_rule` |
| `size-long-line` | `/aaa…/public` | allow | allow | required | the rule does not match; a line limit is excluded (4.7) |

`grp-unknown-between-agents` for FooBot is the one old `unspecified` row this spec settles as
`required` on a MUST NOT. The other readings would let a non-protocol record change group
parsing, which §2.2.4 forbids (D8).

## 9. Units and the order of work

1. **U-spec, this merge request.** This file only, docs-only, so the T0 gate. No code, test,
   manifest or other doc changes.
2. **U-match, one code unit, after the maintainer approves this spec.** It waits for ROBO-wnctbqcu
   to land, since both edit `design/reader-token-model.md`, and for ROBO-qktwitkk, since both edit
   `design/target-encoding-matrix.md`. Its commits, in order:
   1. pins of today's behavior that the unit will move (the `capability_unavailable` rows);
   2. the matcher under `p` (`R/match-rfc9309-v1.R`), with the per-point and fixed-point tests;
   3. the basis: triggers, enumeration and the two columns, with the self-tests;
   4. the wiring: registry, capability entry and validator, selection, reader table, results
      schema, both schema revisions and the history comment, roxygen and `man/`;
   5. the manifest re-derivation, its pins, the two `dev/blind-reader` scripts and the catalog;
   6. the amendments of section 10 and one `NEWS.md` bullet.

U-match owns these files: `R/engine-contract-v1.R`; the new `R/match-rfc9309-v1.R`; `man/`; a
new matcher test file; the per-row manifest pins; `tests/testthat/test-edge-cases-mxermwed.R`'s
column test, which today asserts the exact 10 columns and `rfc9309_decision %in% c("allow",
"disallow", "unspecified")`; `tests/testthat/test-raw-robots-txt-fgapczut.R`, which runs the
manifest under every reader, `rfc9309` with `FooBot`, and so gains decisions; the 16 test files
that mention `capability_unavailable`, `helper-matcher-registry-bukqpjli.R` among them; the seam
pin's `seam_new_columns`; `tests/testthat/fixtures/edge-cases/manifest.csv`;
`dev/blind-reader/sample.R` and `dev/blind-reader/score.R`, whose `differ`, `silent` and
`rfc_differs` sets key on `"unspecified"` and move to `rfc9309_basis != "required"`;
`design/edge-case-catalog.md`; `design/library-comparison.md`; the docs of section 10; and
`NEWS.md`.

## 10. Amendments for the code unit

The "no RFC matcher" statements U-match amends. This is a list, not edits; this merge request
touches none of them.

- `design/engine-profiles.md` §6, the capability table's `rfc9309` row ("capability_unavailable —
  no strict-RFC matcher built"), and the sentence after the table ("Requesting
  matching/group-selection for an unavailable backend"). This file is on the gate's
  `docs_exclude` list, so its edit belongs in the T1 code merge request.
- `design/target-encoding-matrix.md`, the "Proposal" bullet "**rfc9309 backend:**
  `capability_unavailable`; no proposal", after ROBO-qktwitkk.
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
  rfc9309 row, has NA selection columns") and on the results frame ("and on every rfc9309 row").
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
are readings; D20 on are output and process.

- **D1 BOM.** `p` keeps a leading BOM, so `enc-bom-start` `/a` is allowed. Recommended: keep, as
  decided. The alternative, `strip_leading`, is Google's and would disallow it.
- **D2 The permitted set.** A reading is in `C` unless the prose, ABNF or a figure rules it out.
  Recommended: keep.
- **D3 Token matching.** Whole-token equality only; prefix and substring matching are outside `C`.
  Recommended: keep (ABNF `product-token`, Figure 2).
- **D4 Malformed `User-agent` values.** `p` skips the line, so `Googlebot/2.1` names no group.
  Recommended: keep. Google reads it as `Googlebot`, so this row departs from Google.
- **D5 Reserved octets no figure shows.** `p` reads them as data. Recommended: keep.
- **D6 Hex case.** `p` folds kept escapes to uppercase. Recommended: keep.
- **D7 Rule-side decoding.** `p` decodes unreserved escapes in rules. Recommended: keep.
- **D8 Unknown records between `User-agent` lines.** The splitting reading is outside `C` under
  §2.2.4, so `grp-unknown-between-agents` is `required`. Recommended: keep.
- **D9 Other records.** No reading lets another record change an answer. Recommended: keep.
- **D10 Specificity.** `p` counts the canonical pattern's literal octets. Recommended: keep.
- **D11 Ties.** `p` sends every tie to allow. Recommended: keep.
- **D12 Empty pattern.** `p` reads it as no restriction; matching everything stays in `C`.
  Recommended: keep, as decided.
- **D13 Slashless patterns.** `p` accepts a leading `*` and skips other slashless patterns.
  Recommended: keep.
- **D14 Inner `$`.** `p` reads every raw `$` as an end assertion. Recommended: keep.
- **D15 Limit.** `p` reads 512,000 bytes and drops the cut line; the basis is conservative there.
  Recommended: keep.
- **D16 Final line.** `p` reads a last line with no line end. Recommended: keep.
- **D17 NUL.** `p` skips a line holding a NUL. Recommended: keep.
- **D18 Encoding.** `p` bridges nothing and skips invalid lines. Recommended: keep.
- **D19 Misspellings.** `p` has no leniency; `C` models one ASCII-letter edit. Recommended: keep.
- **D20 Columns.** `rfc9309_basis` and `rfc9309_basis_points`, after `group_note`. Recommended:
  both, there.
- **D21 Policy-decided rows.** Basis `NA` on rows the matcher did not decide. Recommended: `NA`.
- **D22 The `Bot2` manifest row.** The token screen refuses it, so it has no rfc9309 answer.
  Recommended: an empty `rfc9309_decision`, `NA` basis, clause "§2.2.1 MUST (token refused)".
- **D23 Keyword case.** Recorded unquoted until RFC 5234 §2.3 is fetched and quoted. Recommended:
  the code unit fetches it before pinning `oth-directive-letter-case`.
- **D24 Publishing the register.** `engine_backend_capability_v1()$rfc9309$variant_points`.
  Recommended: publish.
- **D25 Self-test bound.** 4,096 combinations per body for self-test A. Recommended: keep.
- **D26 Reasons.** A new `robots_txt_implicit_allow`; `default_allow` for no group, no match and
  an empty group. Recommended: keep.
- **D27 Reader size cell.** The `rfc9309` reader's `body_limit_bytes` becomes 512,000.
  Recommended: yes, so the reader table states the matcher's limit.
