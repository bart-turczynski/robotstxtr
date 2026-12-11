# AI reader evidence

These are offline imports of the public agent-view-research exports at the
commit in `provenance.json`. Original and imported SHA-256 values and row counts
are pinned there. Reproduce them with `data-raw/import-ai-reader-evidence.py`:
it reads committed blobs only and removes tracker references for this portable
specification. Bodies, targets, verdicts, surfaces and evidence tiers stay intact.
No test contacts a probe host.

`lab-cases.jsonl` has 204 asks. Each `read` or confirmed `refused` verdict is
executed against its named reader. The 17 `refused_unconfirmed` and one
`inconclusive` row are explicitly non-verdicts: they are preserved, counted and
validated, but never promoted to allow or disallow. Repeated asks stay separate.
No intentional decision divergence is needed for these group-binding cases.

`bindings.tsv` describes 142 cells across more surfaces than the three readers
model. The runner checks each primary API rule against the reader metadata and
validator token explanations, and exercises every decisive exported group case
for the supported API and chat/app surfaces. Other behaviors are compared with
an explicit projection: observed HTTP codes, a five-hop acquisition budget,
Claude's decoded size refusal, ChatGPT's retained Google window, and unmodeled
stored-copy timing. Unknown and unmodeled surfaces remain explicit exclusions;
they must never silently become reader promises. Updating the exports requires
reviewing these mappings and counts as well as the pins.
