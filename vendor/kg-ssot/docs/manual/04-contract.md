# 4. The contract

**English** | [Português (Brasil)](pt-BR/04-contrato.md)

[← Format reference](03-format.md) · [Contents](README.md) · [Tools →](05-tools.md)

## Two levels: MUST and SHOULD

| Level | File | Effect |
|---|---|---|
| **MUST** | `spec/kg-contract-v4.schema.json` | Fails the file. The reader exits with rc 1 |
| **SHOULD** | `spec/kg-contract-v4.should.schema.json` | Warns only. The file stays valid |

Both are hand-written JSON Schema 2020-12. On top of them, the contract has the **YAML profile** rules (a single
document, duplicate keys, the `on` key) and the **integrity** rules (ids, edge ends, orphans), which JSON Schema
cannot see. So a JSON Schema validator alone is not a complete reader: the reference reader applies all three
layers, and the conformance suite checks all three in every reader.

The schema's `format: date` is an **assertion**: the date must exist on the calendar (`2026-02-30` fails). Many
validators treat `format` as an annotation by default, so the suite has cases for it.

## Codes

Every violation has a stable code, shaped by its layer:

| Layer | Shape | Examples |
|---|---|---|
| parse | `parse.<reason>` | `parse.yaml-error`, `parse.duplicate-key`, `parse.not-single-document` |
| form | `form.<kind>.<scope>.<field>` | `form.required.node.label`, `form.enum.node.status`, `form.unknown-key.node.prioridade` |
| integrity | `integrity.<rule>` | `integrity.orphan-node`, `integrity.dangling-to` |
| yaml | `yaml.<rule>` | `yaml.forbidden-key-on` (MUST), `yaml.unquoted-date` (SHOULD) |

`<kind>` is one of `required`, `enum`, `type`, `pattern`, `range`, `const`, `unknown-key`, `exclusive` (two fields that exclude each other, v4.12), `misplaced` (a key out of place, v4.20) or `deprecated` (an accepted form on its way out, v4.21). `<scope>` is one of
`top`, `meta`, `node` or `edge`. For a nested field, the path uses dots: `form.required.node.provenance.locator`.
In `external_edges`, the scope is `top` and the field carries the list name
(`form.enum.top.external_edges.edge_type`). A date that is not on the calendar (`format: date`) fails as
`form.pattern.<scope>.<field>`.

The full list, with what each code catches, is in
[`spec/conformance/README.md`](../../spec/conformance/README.md#codes).

## Where in the source (v4.17)

A `locator` was free text: "lines 10 to 12", "the License section". People read it; a tool could not check it. Since
v4.17, a node can say how to read it, and keep a hash of what it read. Both are optional and only warn: nothing that
passed fails.

```yaml
provenance:
  source: "https://github.com/acme/brain/blob/9f2c1e0/docs/payments.md"
  locator: "line=41,44"
  method: "reading: the retry section"
  scheme: text
  sha256: "3f1d…"   # 64 lowercase hex digits: the SHA-256 of the file at that commit
```

| `scheme` | Standard | Locator | Counts from |
|---|---|---|---|
| `json-pointer` | RFC 6901 | `/a/b`, or `#/a/b` as a fragment (percent-encoded, no raw space) | — |
| `text` | RFC 5147 | `line=10`, `line=10,20`, `char=5,9`, with an optional `;length=N` | 0, positions between lines or characters; `char` counts code points, and each line ending (CRLF, LF or CR) is one character |
| `csv` | RFC 7111 | `row=4;6-*`, `col=2`, `cell=4,2-6,3`: one kind of selection each, `*` for the last | 1 |
| `pdf` | RFC 8118 and ISO 32000-2 | `page=3`, among other parameters | 1, the physical page |
| `media` | W3C Media Fragments | `t=10,20`, `t=npt:1:02:03` | seconds; the end is excluded |
| `quote` | W3C TextQuoteSelector | the exact text | — |
| `html` | an HTML fragment | `#id` | — |
| `kg-node` | this contract | `#ID` or `ID`, a node of the graph named in `source` | — |
| `receipt` | this contract (v4.31) | `receipt:<repo>/<session>/<file>`: three segments that are not empty, with no slash or space inside and no `..` anywhere | — |

The `conformsTo` URIs of the W3C Web Annotation model count as aliases, including the RFC 3778 URI that its table still
uses for PDF. The hash goes in its own field: the `md5=` of RFC 5147 is not used, because MD5 does not resist
collisions (RFC 6151). Warnings: `form.enum.node.provenance.scheme`, `form.pattern.node.provenance.locator` (the locator
does not fit its scheme) and `form.pattern.node.provenance.sha256`. `kg_trace check` then opens the source and checks
the locator and the hash (chapter 5). What the standards leave open is a decision of this contract, written as such: a
JSON Pointer that does not resolve in a JSON source fails `kg_trace`, `char` counts code points in every reader, rows
and columns of a CSV count from 1 and are written without a leading zero (RFC 7111 allows `0` and `01`), and the
media interval excludes its end. The form does not check what only the
source can say, such as a start after the end or a line that does not exist: that is the job of `kg_trace`.

## The hash of a cited node (v4.18)

A bridge to another graph (`scheme: kg-node`) points to one node inside a file. The `sha256` of the file breaks as soon
as any node of that file changes, even one the bridge does not cite. Since v4.18, `provenance.node_sha256` hashes only
the cited node: the SHA-256 of its canonical form by RFC 8785 (JCS, the JSON Canonicalization Scheme), computed over the
model the reader extracts from the graph, with keys in UTF-16 order and numbers and strings in ECMAScript form.

```yaml
provenance:
  source: "https://github.com/acme/core/blob/9f2c1e0/docs/graph/seals.kg.yaml#D_RETRY_POLICY"
  locator: "#D_RETRY_POLICY"
  method: "testimony: the seal of the core"
  scheme: kg-node
  node_sha256: "d4d7…"   # kg_trace.py digest docs/graph/seals.kg.yaml#D_RETRY_POLICY
```

It goes only with `scheme: kg-node` and only warns: `form.pattern.node.provenance.node_sha256` out of form,
`form.required.node.provenance.scheme` without a scheme, `form.const.node.provenance.scheme` with another one.
`kg_trace check` compares it with the cited node (chapter 5).

## What changed from v3 to v4

v4 is a **major** version: what used to warn now fails.

| Code | v3 | v4 |
|---|---|---|
| `form.required.node.provenance` (a `confirmed` or PROD node without `provenance`, except `unverifiable`) | SHOULD | **MUST** |
| `form.unknown-key.<scope>.<key>` (a key outside the grammar, without `x_`) | SHOULD | **MUST** |
| `form.pattern.<scope>.key` (a key name that is not a slug, without `x_`) | SHOULD | **MUST** |
| `form.pattern.node.provenance.source` (a placeholder `source`) | — | **MUST** |
| `form.pattern.node.provenance.source` (a `private-cite:` marker out of form, v4.22) | — | SHOULD |
| `form.pattern`, `form.type`, `form.required` on `meta.x_dispose_by`, `meta.x_dispose_basis`, `meta.x_hold` (the disposal deadline out of form, v4.23) | — | SHOULD |
| `form.misplaced.node.x_dispose_by`, `.x_dispose_basis`, `.x_hold` (the disposal profiles on a node, v4.23) | — | SHOULD |
| `form.type`, `form.range`, `form.required`, `form.pattern` on `meta.x_downgrade` and its keys (the downgrade trail out of form, v4.24) | — | SHOULD |
| `form.misplaced.node.x_downgrade` (the downgrade trail on a node, v4.24) | — | SHOULD |
| `form.required`, `form.enum`, `form.pattern`, `form.type`, `form.range`, `form.unknown-key` on `node.x_ritual` and its keys, `form.exclusive.node.x_ritual.calendar`, `form.required.node.owner` and `form.required.node.x_ritual.cadence` on a node with the profile (the agent ritual out of form, v4.25) | — | SHOULD |
| `form.misplaced.node.x_ritual` (the agent ritual on a node that is not `rule` or `policy`, v4.25) | — | SHOULD |
| `form.type`, `form.range`, `form.required`, `form.pattern`, `form.unknown-key` on `meta.x_processing_purpose` and its keys (the purpose of processing out of form, v4.26) | — | SHOULD |
| `form.misplaced.node.x_processing_purpose` (the purpose of processing on a node, v4.26) | — | SHOULD |
| `form.enum`, `form.required`, `form.type`, `form.range`, `form.pattern`, `form.unknown-key` on `node.x_term.labels.scope.level` and `node.x_term.labels.scope.when` and its keys (the conditional scope of a synonym out of form, v4.27) | — | SHOULD |
| `form.misplaced.node.x_term.labels.scope.when` (a `when` with a `level` that is not `condition`, v4.27) and `integrity.term-condition-field-duplicate` (the same `field` twice in one `when`, v4.27) | — | SHOULD |
| `form.enum.node.x_valid_from_status` (a value other than `unknown` or `none`, v4.28), `integrity.web-evidence-without-valid-from`, `integrity.valid-from-status-conflict` and `integrity.valid-from-status-none-on-evidence` (the date of the fact, v4.28) | — | SHOULD |
| `integrity.answered-question-open` (a pending `question` that a node of the same graph already answers, v4.29) and `integrity.trace-not-a-path` (a `trace` that is not a path, a URL or a node, v4.29) | — | SHOULD |
| `integrity.inverted-supports` (a `SUPPORTS` edge from a `claim`, `decision`, `rule` or `policy` to an `evidence` of the same graph, v4.30) | — | SHOULD |
| `integrity.measurement-without-rule`, `integrity.measurement-window-inverted`, `integrity.measurement-fp-exceeds-sample` (the measurement node, v4.31) | — | SHOULD |
| `form.<type>.node.x_decision.<field>`, `form.misplaced.node.x_decision` and `integrity.decision-theme-without-supersedes` (the decision ledger, v4.32) | — | SHOULD |
| `form.<type>.node.x_verification.<field>`, `form.misplaced.node.x_verification`, `integrity.verification-without-delivery` and `integrity.verification-verdict-edge-mismatch` (the verification profile, v4.33; its `form.exclusive.node.x_verification` left in v4.34) | — | SHOULD |
| `form.enum.node.x_verification.external_relation`, `form.required.node.x_verification.unresolved_reason` and `integrity.verification-diverged-without-third-party` (whose the external truth is, why the check stayed unverifiable, and a diverged verdict whose non-empty external truth is not a third party's, v4.34) | — | SHOULD |
| `form.type.node.x_price_item.<field>` and `form.pattern.node.x_price_item.<field>` (a price that is not decimal text, or a currency that is not the ISO 4217 code in capitals, in the price table item, v4.35) | — | SHOULD |
| `form.required.node.x_verification.external_relation` (an `external_truth` in text that is not empty and no `external_relation`, in any verdict, v4.36) | — | SHOULD |
| `form.required.node.x_event.<attribute>`, `form.range.node.x_event.<attribute>`, `form.type.node.x_event[.<attribute>]` and `form.pattern.node.x_event.time` (the external event with the CloudEvents 1.0 core names: a required attribute missing, an empty one, `null` or not text, or a `time` that is not an RFC 3339 date-time, v4.37) | — | SHOULD |
| `form.pattern.node.provenance.method` (not in the `<class>: <detail>` form) | — | SHOULD |

Since v4.21, there are two SHOULD warnings. `form.deprecated.node.provenance.method`: the Portuguese class of `provenance.method` (`medição`, `leitura`, `juízes`, `derivado`, `testemunho`) still passes, and the reader asks for the English one. In the JSON Schema it is a `not` with the alias form and the `deprecated` keyword of the 2020-12 meta-data vocabulary, which only annotates; a value that already fails the form keeps only `form.pattern.node.provenance.method`. There is no v5 planned (decision of 2026-11-28): the alias stays a warning in v4, and the optional `strict-1` profile fails it on a touched node (`kg_gate.py --touched BASE --profile strict-1`). And `form.required.node.provenance` at the SHOULD level (provenance always): an `evidence` node without `provenance` in any status except `unverifiable`, and a `decision` `done` without it. It is the code of the MUST rule above, on purpose: the field and the fix are the same. The MUST does not change, and on a node where the MUST already flags the code, the reader does not repeat it as a warning; on another node of the same document it still warns, because the deduplication is per occurrence. Demoting a node without giving it a source trades the MUST for a SHOULD on the same node: a `confirmed` `evidence` that goes to `open`, or a `decision` `done` that leaves PROD, still lacks `provenance`, and the gate reports `form.required.node.provenance` as new SHOULD debt and asks for `--accept-regression`. The path of the hints passes clean: `unverifiable` for an `evidence` with no recoverable source, and, for a decision, its source as who decided, with method `testimony`.

Since v4.22, a SHOULD rule for citing a node in a private repository. A public graph that cites a node of a private repository leaked the name and path of that repository, and sometimes a guessable content hash. The citation becomes the marker `private-cite:<id>`: `private-cite:` followed by a random id of at least 128 bits, one per citation, in base64url (`A-Z`, `a-z`, `0-9`, `-`, `_`) of 22 to 43 characters, such as the output of `kg_trace.py private-cite-id` (`secrets.token_urlsafe(16)`, 22 characters). The resolution of the id to repository, commit, and path lives in a table in the private repository of whoever owns the citation, never in the graph. `provenance.node_sha256` is left out (there is no salted opt-in in this version), and so is the real locator: since the MUST asks for a `locator` whenever there is a `provenance`, the public graph writes the marker there too. The marker is valid in `provenance.source`, `provenance.locator`, `trace`, `verified_against`, and in the detail of `provenance.method`; in prose (`narrative`, `label`), only the repository name is swapped for the marker, and the rest stays byte for byte. The reader judges the form only in `provenance.source`: a value that starts with `private-cite:` (case-sensitive, with no leading space) and does not have the form warns as `form.pattern.node.provenance.source`, the code of the placeholder rule, with a hint of its own; in the JSON Schema it is an `if` on the prefix with a `then` on the form. `kg_trace.py` never reads the marker in form, never counts it as missing, and never goes to the network for it; a value out of form is checked as an ordinary source and counts as missing. The form does not prove randomness or uniqueness; the id comes from `private-cite-id`. Knowing that a repository is private is not the graph's business, so the check of a private repository cited without the marker is a tool option, `kg_gate.py --private-repos FILE` (chapter 5), outside the verdict. Nothing that passed fails.

Since v4.23, the disposal deadline of the whole graph, SHOULD only: `x_dispose_by` (a calendar date), `x_dispose_basis` (text that is not empty), and `x_hold` (a map with `reason` and `until`), in `meta`, judged only when present and only by their form, never by the date coming due, which belongs to `kg_validate.py --due`, outside the verdict. On a node, the three keys warn as `form.misplaced.node.<key>`. The date opens the disposal procedure, and no tool deletes anything (chapter 3). The description of `provenance.method` gains the subagent rule: what a subagent of the session did belongs to the author, with the class of the act, and `testimony` is for an external party. The gate gains `--classification-floor LEVEL --area-policy FILE` (chapter 5). The MUST does not change, and nothing that passed fails.

Since v4.24, the trail of the level downgrades of the whole graph, SHOULD only: `x_downgrade` in `meta`, a list that is not empty of entries with `from` and `to` (levels), `reason`, `approved_by`, and `ref` (text that is not empty), and `date` (a calendar date), judged only when present and only by its form. On a node it warns as `form.misplaced.node.x_downgrade`. When an entry is required is not the contract's to say: a drop is seen only between two versions of the graph, in the order of the policy's levels, and `kg_gate.py --classification-downgrade` asks for it (chapters 3 and 5). Nothing that passed fails.

Since v4.25 (release 4.55.0), the agent ritual, SHOULD only: `x_ritual` on a `rule` or `policy` node, judged only when present and only by its form, never by the clock. The required keys are `purpose`, `kind` (`deterministic` or `judgment`), `autonomy` (`notify` or `act`), and `emits` (the CloudEvents `type` of each run); `sources`, `delivery`, `promote`, and `calendar` are optional. The judged cadence is the node's own `reverify_every` or `reverify_on`, and a node with the profile and neither warns as `form.required.node.x_ritual.cadence`; without `owner`, as `form.required.node.owner`. `calendar` is the RFC 5545 RRULE in a strict subset, with `dtstart` in the basic form and `tz` in the form of an IANA time zone name, whose existence in the database stays outside the verdict. On another node type it warns as `form.misplaced.node.x_ritual` (chapter 3). Nothing that passed fails.

Since v4.26 (release 4.56.0), the purpose of processing, SHOULD only: `x_processing_purpose` in `meta`, a list that is not empty of pointers to a vocabulary with a pinned version, each with `ref` (an `https://` IRI or the `<path>.kg.yaml#<id>` form of `externalRef`), `scheme` (a slug), `release` (an `https://` IRI, required when `ref` is an IRI), and `label` (optional text that is not empty), judged only when present and only by its form; the contract carries no catalog of purposes, and a local `ref` is not resolved. On a node it warns as `form.misplaced.node.x_processing_purpose` ([chapter 3](03-format.md)). Nothing that passed fails.

Since v4.27 (release 4.57.0), the conditional synonym, SHOULD only: a synonym of `x_term` with `scope.level: condition` and `scope.when`, a list that is not empty of conditions `{field, equals}` that must all hold, with `field` in the form of a key and `equals` as text that is not empty; the issuing body is the condition with the conventional name `issuer`. A `when` with another `level` warns as `form.misplaced.node.x_term.labels.scope.when`, and the same `field` twice in one `when` as `integrity.term-condition-field-duplicate` ([chapter 3](03-format.md)). A reader from before v4.27 reads `condition` as an unknown level, which never resolves. Nothing that passed fails.

Since v4.28 (release 4.57.0), the date of the fact declared as absent, SHOULD only: `x_valid_from_status` on a node, `unknown` (the fact has a date nobody knows) or `none` (the fact has no date). An `evidence` with `impact` 4 or more and `provenance.locality: web`, without `valid_from` and without the mark, warns as `integrity.web-evidence-without-valid-from`; the mark together with `valid_from` warns as `integrity.valid-from-status-conflict`, which `kg_gate.py --touched` fails on a touched node; `none` on an `evidence` warns as `integrity.valid-from-status-none-on-evidence`. The gate's ratchet also counts the nodes marked `unknown` (`ratchet.valid-from-status-unknown`), which cannot grow without `--accept-regression` ([chapter 3](03-format.md)). Nothing that passed fails.

Since v4.29 (release 4.58.0), two reader warnings from the v5 decision, SHOULD only. `integrity.answered-question-open`: a `question` still pending (not `done`, `superseded` or `refuted`) that a node of the same graph already answers, either because a settled node (not `open`, `refuted` or `superseded`) `SUPERSEDES` it, the rule of the radar's «answered question» warning, or because a `decision` that is `done` `SUPPORTS` it or `TRACES_TO` it; only the `edges` list counts, and the fix is the form of today (close the question, or turn the edge around when it really stays open), since the `edge_type` enum stays closed. `integrity.trace-not-a-path`: a `trace` with text that is not a path, a URL, a node (`kg-node://`) or a list of them, because it holds a command or prose; how it was measured goes in `provenance.method` and `provenance.locator` ([chapter 3](03-format.md)). Nothing that passed fails.

Since v4.30 (release 4.59.0), one reader warning from the v5 decision (candidate 7), SHOULD only. `integrity.inverted-supports`: a `SUPPORTS` edge in the `edges` list that leaves an assertion (`claim`, `decision`, `rule` or `policy`) and reaches an `evidence` of the same graph. The direction of the contract is the evidence supporting the assertion (`evidence SUPPORTS claim`): swap `from` and `to`, or, when the evidence aggregates or restates the assertion, or the assertion only led to the measurement, use `TRACES_TO` from the evidence instead of the swap. One warning per edge, placed on the edge. Declared limit: an edge between graphs (`external_edges`, or a target in another file) is not judged, because the reader reads one file and does not know the `node_type` of a node in another graph. No new field and no new edge type.

Since v4.31 (release 4.63.0), the measurement node, SHOULD only, asked for by the first adopter for the measured adherence of its pipeline: the node profile `x_measurement` (`metric`, `window`, `source`, an optional `fp_sample` and `contestable_by`; [chapter 3](03-format.md)) makes a measurement a dated fact that a refuter can redo, not an agent's report. The versioned rule does not change: it is `x_measured_under`, which cites `x_criterion` (v4.12). Three reader warnings come with it: `integrity.measurement-without-rule`, `integrity.measurement-window-inverted` (only when the order is certain, with the time-zone caution of the criterion) and `integrity.measurement-fp-exceeds-sample`. `provenance.scheme` gains `receipt`, the receipt of a session, whose locator is `receipt:<repo>/<session>/<file>`; it is judged by form only, and `kg_trace` counts it as `form_only`. Nothing that passed fails.

Since v4.32 (release 4.64.0), the decision ledger, SHOULD only, asked for by the first adopter, which records each decision of the day as a dated node, in one graph per month per repository: the node profile `x_decision` (`decided_by`, `source_url`, `rejected` and `theme`, all required; [chapter 3](03-format.md)), on a `decision` node only (elsewhere it warns as `form.misplaced.node.x_decision`). There is no field for what a decision replaces: that is the `SUPERSEDES` edge. One reader warning comes with it: `integrity.decision-theme-without-supersedes`, two closed decisions of the same graph with the same `theme` and no path of `SUPERSEDES` edges between them, in either direction, counted in the `edges` list and transitive, one warning per pair on the newer node. The warning depends on other nodes, so the gate does not inherit it: on an intact node that starts to warn because another decision of the same theme closed, it compares as before (worse, with acceptance). The form codes of `x_decision` look only at the node itself and are inherited. Nothing that passed fails.

Since v4.33 (release 4.65.0), the verification profile, SHOULD only, asked for by an adopter that checks every inference over a data set by an independent path before delivering it: the node profile `x_verification` (`method`, `independent_path` and `verdict` required, `external_truth` optional, `divergence` required when the verdict is `diverged`; [chapter 3](03-format.md)), on an `evidence` node only (elsewhere it warns as `form.misplaced.node.x_verification`), with `external_truth` and the verdict `unverifiable` together as `form.exclusive.node.x_verification` (until v4.34 removed it). There is no field for the delivery: it is the edge that leaves the verification, `SUPPORTS` for `confirmed`, `REFUTES` for `diverged`, `TRACES_TO` for `unverifiable`, and the later correction is a new delivery that `SUPERSEDES` the wrong one. Two reader warnings come with it: `integrity.verification-without-delivery` and `integrity.verification-verdict-edge-mismatch`, counted on the edges that leave a live verification, in `edges` and `external_edges`. The form codes and both warnings look only at the node and the edges that leave it, which the node hash covers, so the gate inherits them. Nothing that passed fails.

Since v4.34 (release 4.71.0), the profile says whose the external truth is and why a check stayed unverifiable, SHOULD only, by a decision sealed on 2026-12-11 that draws on the international standards on auditing for audit evidence and external confirmations (ISA 500 and ISA 505): two optional keys in `x_verification` ([chapter 3](03-format.md)). `external_relation` is `third_party` (a party outside the organization, such as the supplier's invoice or the bank statement), `organization` (internal to the organization: the report of its own source system is independent of the query path, but it is not external) or `self` (the author of the delivery). `unresolved_reason` is text that is not empty: why the check stayed `unverifiable`, such as a cut-off, timing or scope gap not yet reconciled, a source that is not reachable or does not know the subject, or a doubtful channel. `form.exclusive.node.x_verification` leaves: an external truth at hand does not decide the verdict, and a gap has to be investigated before it refutes. In its place, `external_truth` with the verdict `unverifiable` and no `unresolved_reason` warns as `form.required.node.x_verification.unresolved_reason`. One reader warning comes with it, on a live verification and on the node alone: `integrity.verification-diverged-without-third-party`, the verdict `diverged` with a non-empty `external_truth` and `external_relation` `self` or `organization`. An external truth refutes on its own only when the source is a third party that knows the subject, no path of your own contradicts it, and the gap was investigated and is not explained by cut-off, timing or scope, as `divergence` records; otherwise, a refutation that stands only on it lowers the confidence, or the check stays `unverifiable` with `unresolved_reason`. A refutation that stands on something else, such as the independent path, says so in `divergence` and keeps the verdict. Without a valid `external_truth`, `external_relation` is not compared, and without `external_relation`, this warning does not fire (since v4.36, the form asks for the key; see below). The new codes look only at the node, so the gate inherits them; the removed code leaves the inherited list. Nothing that passed fails, and `strict-1` does not change.

Since v4.35 (release 4.73.0), the price table item, SHOULD only, asked for by the hub of a managed adopter: the node profile `x_price_item`, open and on any node; see [The price table item](#the-price-table-item-contract-v435-release-4730) below.

Since v4.36 (release 4.73.0), the verification profile asks whose the external truth is whenever there is one, SHOULD only, by a decision sealed on 2026-12-11 on a suggestion of the first adopter of the profile: an `x_verification` with `external_truth` in text that is not empty and no `external_relation` warns as `form.required.node.x_verification.external_relation`, in any verdict. Without that key, `integrity.verification-diverged-without-third-party` cannot fire, so a refutation on a source of the organization itself went unnoticed, and that is the case the warning of v4.34 is there to catch. An empty, blank or non-text `external_truth` does not ask for the relation; it already warns on its own form. The code looks only at the node, so the gate inherits it. Nothing that passed fails, and `strict-1` does not change.

Since v4.37 (release 4.77.0), the external event, SHOULD only, option B of the event-profile decision (sealed on 2026-10-30 as «A today, B at the trigger» and brought forward on 2026-12-14): the node profile `x_event`, with the names of the CloudEvents 1.0 core, judged only when present and on any node; see [The external event](#the-external-event-contract-v437) below.

A known limit: a literal U+2028 inside a YAML string is a line break for the parser of the Python reference and ordinary text for the JavaScript reader. Right after `<class>: `, the reference warns `form.pattern.node.provenance.method`, and the JavaScript reader does not (with an alias, it warns `form.deprecated.node.provenance.method`). Both keep the file valid, and they already differed before v4.21. Written as the escape `\u2028`, both read the same value.

The minor releases of the 4.x line added features without changing the MUST verdict of a well-written graph, with one
recorded exception: 4.11.0, 4.12.0 and 4.13.0 started to fail rare YAML constructs (the strict profile). They
were minor because none of the real graphs measured in four adopter repositories changed its verdict. Even so, they
count as new MUST rules for the stability criterion, and each one reset the 30-day clock. Since 4.11.0, the contract
has its own version label (v4.4 in 4.11.0, v4.5 in 4.12.0, v4.6 in 4.13.0, v4.7 in 4.14.0, v4.8 in 4.15.0, v4.9 in 4.15.1
and 4.16.0, v4.10 from 4.16.1 to 4.18.0, v4.11 in 4.19.0 and 4.20.0, v4.12 in 4.21.0, v4.13 in 4.22.0, v4.14 from 4.23.0 to 4.26.0, v4.15 from 4.27.0 to 4.31.1, v4.16 from 4.32.0 to 4.36.0, v4.17 in 4.37.0, v4.18 from 4.38.0 to 4.45.0, v4.19 from 4.46.0 to 4.48.0, v4.20 and v4.21 from 4.49.0 to 4.50.0, v4.22 in 4.51.0, v4.23 from 4.52.0 to 4.53.0, v4.24 in 4.54.0, v4.25 in 4.55.0, v4.26 from 4.56.0 to 4.56.1, v4.27 and v4.28 in 4.57.0, v4.29 in 4.58.0, v4.30 from 4.59.0 to 4.62.0, v4.31 in 4.63.0, v4.32 in 4.64.0, v4.33 from 4.65.0 to 4.70.0, v4.34 from 4.71.0 to 4.72.0, v4.35 and v4.36 from 4.73.0 to 4.76.0, v4.37 since 4.77.0), which is not the release number.

| Release | What it added |
|---|---|
| 4.1 | Four SHOULD warnings: missing `verified_against` on a stamped claim, `testemunho` (testimony) in PROD, verification before the fact, a decision with no origin |
| 4.2 | `provenance.locality`, and the gate's SHOULD debt counted per occurrence, as an option |
| 4.3 | `external_edges`, with the external end verified against the corpus |
| 4.4 | The provenance exporter to PROV-O (`kg_prov_export.py`) |
| 4.5 | The structured verdict `kg-ssot.verdict/1` (`kg_validate.py --format json`) |
| 4.6 | The store that only writes what the contract approves (`kg_store.py`) |
| 4.7 | The reference MCP server (`kg_mcp.py`) and the reader's limits on nesting and aliases |
| 4.8 | `.kg.json` as a contract format, read under the JSON profile; the vendor with its own `.gitattributes` (4.8.1) and the verdict with the line of each occurrence (4.8.2) |
| 4.9 | The PyPI package (`kg-ssot`) and the npm package; in 4.9.1, the store on Windows |
| 4.10 | The production-ready MCP server: the behind-proxy profile, both protocol eras, the external gate by command and the OCI image |
| 4.11 | Contract v4.4: the `integrity.refutes-unreconciled` warning and the strict YAML profile on three rare constructs (new MUST) |
| 4.12 | Contract v4.5: `verified_scope`, `locality: privado`, external `REFUTES` edges counted with the corpus, and a tab at the start of a quoted continuation line (new MUST) |
| 4.13 | Contract v4.6: a quoted continuation indented more than its owning collection (new MUST) and `\r` as a line break in the JS reader; in 4.13.1, the contract identity flags a version that only the reader changes, and the migrator reads the gate's corpus |
| 4.14 | Contract v4.7: the external end can be a `.kg.json`; the store writes a set of graphs at once (`write_many`) |
| 4.15 | Contract v4.8: the verification cadence (`reverify_every`, `reverify_on`), retention (`retain_for`), `owner` as a role and the due report (`kg_validate.py --due`), outside the verdict; in 4.15.1, contract v4.9 stops warning about a cadence without `verified_at`, which is the initial state of a collection rule |
| 4.16 | Contract v4.9, unchanged. The frictionless gate: the baseline becomes a folder with one record per graph, and a contract identity change with no verdict change passes with a notice; in 4.16.1, contract v4.10 aligns the two readers on three points of the YAML profile, with no reference verdict changed |
| 4.17 | Contract v4.10, unchanged. Query and projection (`kg_query.py`, and the `kg_query` tool in the MCP server) and the diff by id between revisions (`kg_diff.py`); in 4.17.1, vendored code and fixtures left out of the corpus by default, and renamed fields detected by `kg_diff`; in 4.17.2, the tool annotations in the MCP server |
| 4.18 | Contract v4.10, unchanged. English becomes the source language of the docs, with the full pt-BR translation beside it; the tools print human output in English by default, and in pt-BR with `KG_SSOT_LANG=pt-BR` or a `pt_BR` locale |
| 4.19 | Contract v4.11: `meta.title` and `meta.slug` become known keys, and the SHOULD gets the canonical `x_` profiles (`x_term` for the domain vocabulary, `x_mirror`, `x_doc_cycle`, `x_questionnaire`, `x_severity`, and `x_confidence` and `x_provisional` on the edge); the vocabulary tool (`kg_vocab.py`, with exports to SKOS-XL and Apache Ossie, and the `kg_terms` tool in the MCP server) and `kg_migrate.py keys`, which renames a foreign key to `x_` |
| 4.20 | Contract v4.11, unchanged. The store keeps the verdict of each judged graph and stops judging again what did not change; the `.kg-ssot-version` stamp becomes the public vendor rule in every tool; `kg_diff.py` names the working tree (`WORKTREE`) |
| 4.21 | Contract v4.12: the pre-registered criterion, with the SHOULD profiles `x_criterion` and `x_measured_under`, five coherence warnings in both readers, and `kg_criterion.py`, which checks the `sha256` against the text or the file and follows a citation of another graph; `kg_migrate.py nest`, which moves an adopter's own `x_` keys into a canonical profile |
| 4.22 | Contract v4.13: `x_questionnaire.role` (`item`, `evidence_request`, or `evidence_requirement`) in the SHOULD; the audit package by question, `kg_audit.py`, in CSV, XLSX, or JSON |
| 4.23 | Contract v4.14: `x_term.scheme` and the warning `integrity.term-notation-duplicate`, so a short code carries a readable name in its own vocabulary; `kg_vocab.py` resolves a code (`scheme:code`) and gains `lint`, with a ratchet, for codes in prose; `kg_query.py --text` without accents, through the vocabulary, and with a hint on zero |
| 4.24 | `kg_vendor.py update --ref` for the bench before a tag; `check` and `kg_gate.py` refuse a bench vendor without `--allow-unreleased` |
| 4.25 | `kg_trace.py`, the trace that does not resolve: each node's `trace:` anchor against the files of the repository |
| 4.26 | `kg_query --semantic`, the optional search by similarity (the `vector` extra, `kg_vector.py`), fused with `--text` by RRF |
| 4.27 | Contract v4.15: an external end can start with a dot folder (`.github/`, `.config/`); `kg_trace` exits 3 on an empty corpus |
| 4.28 | Contract v4.15, unchanged. `kg_prov_export.py --edges`: the edges go to PROV-O as qualified relations |
| 4.29 | Contract v4.15, unchanged. The `rdf` extra reads the PROV export, and `kg_prov_export.py --full` exports the whole document; in 4.29.1, a malformed edge end goes as a literal |
| 4.30 | Contract v4.15, unchanged. The agent skill (`skills/kg-ssot/`, Agent Skills format) and the Claude Code plugin marketplace |
| 4.31 | Contract v4.15, unchanged. The documentation site and the demo, published only in the public repository (`mirror_only`); in 4.31.1, the site renders code blocks |
| 4.83 | Contract v4.37, unchanged. `tools/kg_texts.py` ships: a word index of the private texts that the nodes cite, kept outside git, and `kg_ask.py` names in `unreadable` what it could not read (chapter 5); `kg_ask.py --root`, `kg_gate.py` and `kg_validate.py --corpus` warn when git tracks no graph in the folder; this release declares `feature` with the scope `kg_texts build search verify`, `kg_ask unreadable` and `kg_ask --root, kg_gate and kg_validate --corpus untracked graphs notice`: no verdict changes (1100 cases) |
| 4.82 | Contract v4.37, unchanged. `kg_vendor.py update` says when it did not verify the attestation and keeps the reason in the stamp (chapter 6), and `kg_ask.py` lists the question words it did not find in `unmatched_terms` (chapter 5); this release declares `feature` with the scope `kg_ask unmatched_terms` and `kg_vendor update check attestation_status`: no verdict changes (1100 cases) |
| 4.81 | Contract v4.37, unchanged. `tools/kg_ask.py` ships: a short answer about the graphs, citing the node, with the opt-in `--rare-terms`, `--vectors` and `--local-rerank`, and `--fetch-cross-encoder` (chapter 5); this release declares `feature` with the scope `kg_ask --rare-terms --vectors --local-rerank --index-vectors --fetch-cross-encoder`: no verdict changes (1100 cases) |
| 4.80 | Contract v4.37, unchanged. `tools/kg_index.py` ships: a derived, read-only SQLite index with `build`, `export`, `delta`, `apply` and `recipe`, and its formats in `spec/index-snapshot.schema.json` and `spec/index-delta.schema.json` (chapter 5); this release declares `feature` with the scope `kg_index build export delta apply recipe`: no verdict changes (1100 cases) |
| 4.79 | Contract v4.37, unchanged. The MCP server (`kg_mcp.py`) leaves out the same paths as `kg_query.py --root` (`--exclude`, `--no-default-excludes`; in the MCP Bundle, the setting `include_vendor_and_fixtures`), and `--read-only` writes nothing under the store; this release declares `feature` with the scope `kg_mcp --exclude --no-default-excludes`, `kg_mcp --read-only`, `kg_store open_store read_only` and `packaging mcpb include_vendor_and_fixtures`: no verdict changes (1100 cases) |
| 4.78 | Contract v4.37, unchanged. `tools/kg_change.py` ships: the change plan by id, with `check`, `apply` and `revert` (chapter 8); this release declares `feature` with the scope `kg_change check apply revert`: no verdict changes (1100 cases) |
| 4.77 | Contract v4.37, SHOULD only: the external event `x_event`, an open node profile with the CloudEvents 1.0 core names, judged only when present (`id`, `source`, `specversion` and `type` required, in text that is not empty; `time` an RFC 3339 date-time in quotes; `subject`, `datacontenttype` and `dataschema` optional), warned as `form.required|range|type|pattern.node.x_event[.<attribute>]`; local to the node, so inherited debt in the adopter's gate; a security release: the pinned PyYAML moves to 6.0.5 (CVE-2026-142207, quadratic CPU on base-60 integers in the human output of `kg_validate`, in `kg_trace` and in `kg_migrate`); this release declares `security` (1100 cases) |
| 4.76 | Contract v4.36, unchanged. The first token of `change.scope` in `spec/release.json` also accepts `release`, for a change to the release's own metadata (chapter 6); this release declares `feature` with the scope `release change.scope`: no verdict changes (1087 cases) |
| 4.75 | Contract v4.36, unchanged. `spec/release.json` declares the change class in a `change` object (`class`, `contract_changed`, `verdicts_changed`, `scope`, `advisories`), for a tool that automates updates (chapter 6); this release declares `feature`: no verdict changes (1087 cases) |
| 4.74 | Contract v4.36, unchanged. In `xlsx`, `kg_audit --view profile` writes text that matches the contract's decimal as a numeric cell, with the text's decimal places as the format; a YAML number, non-decimal text, text with a leading zero in the integer part (`"007"`) and a decimal beyond 15 significant digits or 30 decimal places stay text; `csv` and `json` do not change: no verdict changes (1087 cases) |
| 4.73 | Contracts v4.35 and v4.36, SHOULD only: the price table item `x_price_item`, an open node profile whose price (`price`, `unit_amount`, `flat_amount`, also in `tiers`) is decimal text and whose `price_currency` is the ISO 4217 code in capitals, warned as `form.type|pattern.node.x_price_item.<field>`; `external_truth` in text that is not empty and no `external_relation` warns as `form.required.node.x_verification.external_relation`; local to the node, so inherited debt in the adopter's gate, which now counts every occurrence of a code in a node when it decides the inheritance (1087 cases) |
| 4.72 | Contract v4.34, unchanged. `kg_audit --view profile --profile <key>` lays any `x_` profile out as a spreadsheet derived from the graph (one row per node, one column per key; xlsx, csv, json with its own schema `spec/audit-profile.schema.json`, and human), such as a price table: no verdict changes (1068 cases) |
| 4.71 | Contract v4.34, SHOULD only: two optional keys in `x_verification`, `external_relation` (`third_party`, `organization` or `self`) and `unresolved_reason`; `form.exclusive.node.x_verification` leaves, and `external_truth` with the verdict `unverifiable` and no `unresolved_reason` warns as `form.required.node.x_verification.unresolved_reason`; `integrity.verification-diverged-without-third-party`; local to the node, so inherited debt in the adopter's gate; `kg_gate --staged` no longer breaks on an excluded graph that cannot be read (1068 cases) |
| 4.70 | Contract v4.33, unchanged. The gate gains `--staged`, the pre-commit mode: it judges what the git index carries, never the disk, the staged graphs and the graphs that cite them by `external_edges`, with the debt of the touched nodes; the mirror carries `.pre-commit-hooks.yaml`; the human output of `kg_query --fields` shows the fields: no verdict changes (1052 cases) |
| 4.69 | Contract v4.33, unchanged. The reader teaches at run time: `kg_validate.py --explain CODE` explains one code without reading any file, and the MCP `kg_schema_help` takes a `node_type`; `kg_migrate.py dates plan|apply` quotes the ISO dates in the contract's date places; the recipe `dissect-triggers`; `--json OUT` refuses a graph or a file read as destination (rc 2), and the `message` of the `integrity.dangling-*` codes changes text, with the same code and rc: no verdict changes (1052 cases) |
| 4.68 | Contract v4.33, unchanged. `kg_query` (chapter 5): named recipes (`--recipe`, from `spec/kg-query-recipes.json`), `--ids-file` and `--exclude-ids-file`, number comparisons and the core fields in `--where`, and `--format brief`; an unknown `--edge-type` is now rc 2 instead of rc 0 with only the center node: no verdict changes (1052 cases) |
| 4.67 | Contract v4.33, unchanged. The reader explains more: every MUST code of the conformance suite comes out with a hint, read from the schema that judged the text when no hand-written hint exists; the hint of the five `strict-1` codes shows at the SHOULD level and in `kg_gate.py --touched`; a minimal example per node type in `spec/examples/`, also positive cases of the suite; and, in the manual, which piece checks what, the recipe for editing a graph safely, and [There is no v5](#there-is-no-v5): no verdict changes (1052 cases) |
| 4.66 | Contract v4.33, unchanged. `kg_store`: several processes that open the same new, nested root with `init=True` at the same time no longer fail (the root is created with `exist_ok`, and in the git store `git init` runs under the store lock); in 4.66.1, the release surface no longer promises a v5 or a future MUST: text only, no verdict changes, and the contract identity changes because the description of the SHOULD schema changed; in 4.66.2, `kg_store` splits its records only at `\n` and writes U+2028, U+2029 and U+0085 escaped, so a line separator inside a message no longer corrupts the store, and the run log of `kg_rituals` splits JSON Lines only at `\n`: no verdict changes |
| 4.65 | Contract v4.33, SHOULD only: the verification profile, `x_verification` (`method`, `independent_path` and `verdict` required, an optional `external_truth`, and `divergence`, required when the verdict is `diverged`) on an `evidence` node, with `form.exclusive.node.x_verification` and `form.misplaced.node.x_verification`, and `integrity.verification-without-delivery` and `integrity.verification-verdict-edge-mismatch`; the delivery is the edge that leaves the verification; the form codes and both warnings look only at the node and the edges that leave it, so inherited debt in the adopter's gate, except an unknown key inside the profile (1041 cases) |
| 4.64 | Contract v4.32, SHOULD only: the decision ledger, the profile `x_decision` (`decided_by`, `source_url`, `rejected` and `theme`) on a `decision` node, with `form.misplaced.node.x_decision` elsewhere, and `integrity.decision-theme-without-supersedes`; the form codes are local to the node, so inherited debt in the adopter's gate, except an unknown key inside the profile; the warning depends on other decisions and is not inherited (995 cases) |
| 4.63 | Contract v4.31, SHOULD only: the measurement node, the profile `x_measurement` (`metric`, `window`, `source`, an optional `fp_sample` and `contestable_by`) with `integrity.measurement-without-rule`, `integrity.measurement-window-inverted` and `integrity.measurement-fp-exceeds-sample`, and `provenance.scheme: receipt`, judged by form only; local to the node, so inherited debt in the adopter's gate, except an unknown key inside the profile and a `receipt` locator out of form (946 cases) |
| 4.62 | Contract v4.30, unchanged. `kg_trace projection` gives the `kg:` pages their own warning buckets: what a page that declares the projection by `kg:` only fed into `uncited`, `elsewhere`, `outside` and `superseded_cited` since 4.60 now goes to `kg_uncited`, `kg_elsewhere`, `kg_outside` and `kg_superseded_cited` (additive in `kg-ssot.projection/1`; warnings only, the rc does not change) |
| 4.61 | Contract v4.30, unchanged. The final lot of the v5 decision closes: the short factual label (candidate 4) is the existing warning `form.range.node.label`, with 2 suite cases of a combining accent in the decomposed form (881 cases), and the direction of the `source_tier` scale is written in chapter 3 (candidate 11, documentation only: 10 is the strongest source) |
| 4.60 | Contract v4.30, unchanged. `kg_trace projection` reads the `kg:` key of a note or a summary as the declaration of its projection, from the v5 decision (candidate 15): the page is checked and counted in `kg_pages`, and nothing on it fails (`kg_missing`, `kg_unresolved`, `kg_mismatch` and `kg_broken` are warnings) |
| 4.59 | Contract v4.30, SHOULD only: `integrity.inverted-supports` (a `SUPPORTS` edge from a `claim`, `decision`, `rule` or `policy` to an `evidence` of the same graph), from the v5 decision; an edge between graphs is not judged, and it is not contract-carried debt in the adopter's gate |
| 4.58 | Contract v4.29, SHOULD only: `integrity.answered-question-open` (a pending `question` that a settled node `SUPERSEDES`, or that a `decision` `done` `SUPPORTS` or `TRACES_TO`) and `integrity.trace-not-a-path` (a `trace` with a command or prose instead of a path, a URL or a node), from the v5 decision; the second is contract-carried debt in the adopter's gate |
| 4.57 | Contract v4.27, SHOULD only: the conditional synonym of `x_term`, `scope.level: condition` with `scope.when` (conditions `{field, equals}` that must all hold), and the issuing body as the condition `issuer`; `form.misplaced.node.x_term.labels.scope.when` and `integrity.term-condition-field-duplicate`; `kg_vocab.py lookup --when` and `when` in the MCP `kg_terms` |
| 4.57 | Contract v4.28, SHOULD only: the date of the fact declared as absent, `x_valid_from_status` (`unknown` or `none`), with `integrity.web-evidence-without-valid-from`, `integrity.valid-from-status-conflict` (failed by `kg_gate.py --touched` on a touched node) and `integrity.valid-from-status-none-on-evidence`; the ratchet counts `ratchet.valid-from-status-unknown` |
| 4.56 | Contract v4.26, SHOULD only: the purpose of processing `x_processing_purpose` in `meta`, a pointer to a vocabulary with a pinned version (`ref`, `scheme`, `release`, `label`), judged only by its form; `form.misplaced.node.x_processing_purpose` on a node; and `kg_migrate.py format --to json`, which moves a graph to `.kg.json` and rewrites the paths of who cites it; in 4.56.1, the gate measures the tracked `.kg.json` graphs |
| 4.55 | Contract v4.25, SHOULD only: the agent ritual `x_ritual` on a `rule` or `policy` node, judged only by its form, with the RFC 5545 RRULE in a strict subset, `dtstart` in the basic form, and the form of the IANA time zone name; `form.misplaced.node.x_ritual` on another node type |
| 4.54 | Contract v4.24, SHOULD only: the downgrade trail `x_downgrade` in `meta`, judged only by its form, with `form.misplaced.node.x_downgrade` on a node; `kg_gate.py --classification-downgrade` fails a drop of the level against the base (`--touched`, or `--base REF`) without the entry, or approved by an author of the change of the level |
| 4.52 | Contract v4.23, SHOULD only: the disposal deadline in `meta` (`x_dispose_by`, `x_dispose_basis`, `x_hold`), judged only by its form, with `form.misplaced.node.<key>` on a node; `kg_validate.py --due` lists the disposal that came due, the one held, and the conflict with `retain_for`; `kg_gate.py --classification-floor LEVEL --area-policy FILE` fails a graph at the level or above, in the order of the policy's `levels`; the subagent rule in `provenance.method` |
| 4.51 | Contract v4.22, SHOULD only: the `private-cite:<id>` marker for a node in a private repository, whose `provenance.source` out of form warns as `form.pattern.node.provenance.source`; `kg_trace.py` counts it and never reads it, `kg_trace.py private-cite-id` makes a new one, and `kg_gate.py --private-repos FILE` fails a private repository cited without the marker |
| 4.49 | Contracts v4.20 and v4.21, SHOULD only: `x_classification` in `meta` (`form.misplaced.node.x_classification` on a node); the Portuguese class of `provenance.method` warns as `form.deprecated.node.provenance.method`, and an `evidence` that is not `unverifiable` or a `decision` `done` without `provenance` warns as `form.required.node.provenance` |
| 4.46 | Contract v4.19, SHOULD only: `integrity.bare-decision` (a decision `done` with no `narrative` and no `SUPPORTS` reaching it) and `integrity.superseded-without-successor` (a `superseded` node that no `SUPERSEDES` reaches); `kg_trace projection` lists `superseded_cited`, the page that cites a node its graphs replaced or overturned |
| 4.40 | Contract v4.18, unchanged. `kg_query --revisit` gains `pin-changed`, the decision whose pinned version changed (`kg-ssot.revisit/2`); `kg_trace.py digest` takes a batch where a missing or non-UTF-8 file is a result of its own reference (`kg-ssot.digest/2`) |
| 4.38 | Contract v4.18, SHOULD only: `provenance.node_sha256`, the canonical hash of the cited node (RFC 8785); `kg_query --revisit` and `--decision` read a support of another repository at its pinned commit with `--with`, and list the decisions whose support changed upstream; `kg_trace.py digest` |
| 4.37 | Contract v4.17, SHOULD only: `provenance.scheme` (how to read the locator: `json-pointer`, `text`, `csv`, `pdf`, `media`, `quote`, `html`, `kg-node`) and `provenance.sha256` (the hash of what was read, in its own field); `kg_trace check` reads the source by its scheme and hash, also at a pinned commit of another repository with `--with` |
| 4.36 | Contract v4.16, unchanged. `kg_query --sort attention` (the radar's formula), `--decision` (the history of a decision) and `--revisit` (the live decisions to revisit, with the reason) |
| 4.35 | Contract v4.16, unchanged. Python 3.12 or later. `kg_query --chain --with` follows a chain into another repository at the cited commit; `kg_trace.py projection` checks Markdown pages that declare `projection_of`; `kg_trace check` follows a JSON Pointer `provenance.locator` inside the JSON file |
| 4.34 | Contract v4.16, unchanged. `kg_query --chain` follows `provenance.source` first, and an origin with no `provenance.source` is marked and makes the chain `weak` |
| 4.33 | Contract v4.16, unchanged. `kg_query --chain`: the transmission chain from a node to its origin, with the weakest link and the strength of the origin on separate axes, and a strict and a lenient grade |
| 4.32 | Contract v4.16: the class of `provenance.method` has a canonical English form (`measurement`, `reading`, `judges`, `derived`, `testimony`), and the Portuguese words stay accepted as aliases |

## The price table item (contract v4.35, release 4.73.0)

This is contract v4.35, which ships from release 4.73.0; it is not release 4.35 in the table above. A price table
lives well in the graph: each billed item is a node with the profile `x_price_item`, and
`kg_audit --view profile --profile x_price_item` lays the items out as a spreadsheet ([chapter 5](05-tools.md)). The
contract judges only the core that a decision sealed on 2026-12-11 settled. The profile is open: it does not close its
keys, it requires no field, and it goes on any node. A profile that is not a map is not judged.

```yaml
  - id: PRICE_QUERY
    node_type: claim
    plane: DEV
    status: open
    impact: 2
    confidence: 0.9
    label: "Query, per answered query, in three tiers."
    provenance:
      source: "price-table-a-v1.pdf"
      locator: "page 3"
      method: "reading: the supplier's price table"
    x_price_item:
      category: "query"
      unit_text: "per_query"
      price_currency: "BRL"
      tiers:
        - {up_to: 1000, unit_amount: "0.10"}
        - {up_to: 10000, unit_amount: "0.08"}
        - {up_to: null, unit_amount: "0.05"}
```

- **The price is decimal text.** `price`, `unit_amount` and `flat_amount`, in the profile and in each item of
  `tiers`, go as decimal text in quotes (an optional minus sign, digits, and an optional point followed by digits),
  in the major unit of the currency: `"0.10"` is ten cents of a real. A bare number warns as
  `form.type.node.x_price_item.<field>`, because YAML reads `0.1` as a binary float, and `0.1 + 0.2` gives
  `0.30000000000000004`. Text that is not decimal (a comma, an exponent, a currency sign, a thousands separator)
  warns as `form.pattern.node.x_price_item.<field>`. In `tiers`, the field is `tiers.unit_amount` or
  `tiers.flat_amount`.
- **The item is not rounded.** The price has no ceiling of decimal places: `"0.000123456789012"` is a valid price
  below one cent. The contract never rounds it and never asks you to.
- **Rounding belongs to billing.** The mode, the step and the increment of rounding are a rule of the invoice, its
  lines and its total, outside the item. The contract prescribes no mode, because the market has no common one.
- **The currency is ISO 4217.** `price_currency` is the three-letter code in capitals (`BRL`, `USD`, `EUR`). Lowercase,
  as some billing APIs write it, warns as `form.pattern.node.x_price_item.price_currency`, and a number, such as the
  numeric code 986, as `form.type.node.x_price_item.price_currency`. Normalizing it is the job of the adapter that
  reads the supplier's data.
- **Free text, and the source in `provenance`.** The category and the other keys are free, under names you choose.
  The source with its page goes in the node's `provenance` (`source`, `locator`, `method`), which the contract already
  has: there is no source field in the profile.
- **Out of the profile, until there is a source.** Packages, a minimum or maximum with a period, a unit code
  (`unit_code`) and the precedence between validity periods have no field: the research behind the decision found no
  norm that settles them, and a field coined without one would invent vocabulary. Until then, a monthly minimum goes
  as an item of its own, with its price and a category such as `monthly_minimum`.

- **What the warning checks: the form, not the value or the list.** `"10"` written in cents passes: writing the
  major unit is the job of whoever writes the item. The currency is checked only as three capital letters, so a code
  outside the ISO 4217 list, such as `"XYZ"`, passes. A leading zero and `"-0"` pass, and a negative price is allowed
  (a discount).

The warnings look only at the node itself, so in your gate they are inherited debt on an intact node
(`INHERIT_SINCE` 4.35), not a regression.

## The external event (contract v4.37)

This is contract v4.37, which ships from release 4.77.0; it is not release 4.37 in the table above. An event that
comes from outside, such as an e-mail, a chat message, a wiki edit or a webhook that enters a Company Brain through its
inbox, is recorded as a node (usually an `evidence`) with the profile `x_event`. The names are those of the
[CloudEvents 1.0](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md) core context attributes, so an
adapter maps a CloudEvent onto the node without inventing a vocabulary. The profile is judged only when present, on any
node type; in `meta` or on an edge it is a free `x_` key.

```yaml
  - id: E_SALES_MESSAGE
    node_type: evidence
    plane: DEV
    status: open
    impact: 2
    confidence: 0.8
    label: "A message in the sales channel, received by the chat adapter."
    provenance:
      source: "docs/inbox/2026-10-30-a2a-hub-6f1c2a9e0b7d4c3e.md"
      locator: "the event block in the accepted document"
      method: "measurement: the acceptance re-verified the signature and the body hash of the envelope"
      x_jti: "6f1c2a9e0b7d4c3e8a5f1b2c3d4e5f60"
      x_body_sha256: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"
    x_event:
      id: "1730289600.000100"
      source: "https://chat.example.com/workspace/T0001/channel/C0001"
      specversion: "1.0"
      type: "com.example.chat.message.posted"
      time: "2026-10-30T12:00:00Z"
      subject: "C0001/1730289600.000100"
      datacontenttype: "application/json"
      dataschema: "https://chat.example.com/schemas/message-v1.json"
```

- **Required:** `id`, `source`, `specversion` and `type`, in text that is not empty. A missing one warns as
  `form.required.node.x_event.<attribute>`: without `specversion` the node is no longer a faithful CloudEvent, and
  without `id` or `source` the pair that identifies the event is broken. An empty one warns as
  `form.range.node.x_event.<attribute>`.
- **Optional:** `time`, `subject`, `datacontenttype` and `dataschema`, in text that is not empty when present (an
  empty `subject`, which CloudEvents forbids, warns as `form.range.node.x_event.subject`). `time` is an RFC 3339
  date-time, with the time and the offset (`Z` or `±HH:MM`); a date alone, a space instead of `T` or a missing offset
  warn as `form.pattern.node.x_event.time`.
- **`null` is absent.** In the CloudEvents JSON format, `null` means the attribute is not set. A `null` attribute
  warns as `form.type.node.x_event.<attribute>`, as does a number in place of text: leave an absent attribute out. An
  `x_event` that is not a map warns as `form.type.node.x_event`.
- **Open, and no duplicate check.** Extension attributes (such as `traceparent` or `partitionkey`) pass. CloudEvents
  lets a producer resend an event with the same `id`, so two nodes with the same `source` and `id` are a legitimate
  resend: each signed delivery has its own token, which goes in `provenance` as `x_jti`, and nothing warns.

Three cares when an adapter maps an event onto a node:

- **The payload does not go in the node.** `data` and `data_base64` stay out of `x_event`: the node keeps a pointer to
  the payload (`provenance.locator` in the accepted document, or an `x_` key) and, if the bytes matter, a `sha256`
  (in `provenance.sha256` when it is the hash of the cited source, or in an `x_` key such as `x_body_sha256` when it
  is the hash of the body inside a wrapping document). The contract does not check the payload; it is a rule for the
  adapter. `dataschema` is not that pointer: in CloudEvents it identifies the schema that `data` adheres to, so keep
  it for the schema.
- **`source` is never a machine path.** CloudEvents takes any URI-reference (`urn:…`, `https://…`, or a relative one
  such as `/sensors/tn-1234567/alerts`), and so does the profile. What the adapter must not write (a rule the contract does not check) is a path of the machine that
  received the event (a home directory, a temporary folder): it is not the producer's identity, and it leaks the host.
  Keep the `source` the producer gives.
- **`time` is a quoted string.** Without quotes, a YAML 1.1 reader reads `2026-10-30T12:00:00Z` as a date and not as
  text, and the contract warns `yaml.unquoted-date`, the code it already had, on the whole file. In quotes, the value
  is the same in every reader.

The warnings look only at the node itself, so in your gate they are inherited debt on an intact node
(`INHERIT_SINCE` 4.37), not a regression. The JavaScript reader gives the same warnings, because the profile is schema
only.

## Versions and tags

A release is a `kg-ssot-vX.Y.Z` tag (up to 4.3.0, the name was `contract-vX.Y.Z`; the old tags still exist).
Going by the release history:

| Part | When it goes up |
|---|---|
| **X**, major | A MUST verdict changes: something that passed now fails |
| **Y**, minor | The kit gains a SHOULD warning, an optional field, or a new tool or format, and no MUST verdict of a well-written graph changes |
| **Z**, patch | A fix or an improvement to the kit, the guide or the cases, with the same contract |

The gate stores the sha256 of both schemas as the contract identity. A tag that changes the bytes of the schemas,
even only in the description text (4.7.2) or in `$id` (4.7.3), changes the identity. Since 4.16.0, the identity is
composite: the gate reports the change on a `· identity` line, but the comparison, made with the new contract,
decides the rc. A change that changes no verdict passes with rc 0, and `--update` records the new identity when
you choose to. A new rule that makes a graph worse fails through the comparison. `--strict-identity` restores rc 1 on
every change, as before 4.16.0. When it runs from a vendor, the gate checks the sha256 of both schemas against the
stamp and fails a hand-edited schema. A rule that only the reader sees (the YAML profile, the line break) also goes
into the description of the MUST schema, as a line that starts with "No v4.6 ..." (the schema descriptions are in
Portuguese): since 4.13.1, release hygiene requires that line for the
version the reader declares, so every contract version moves the identity.

A new SHOULD warning can raise the debt the gate measures. That is intentional: you see the debt before it grows,
and under v4 a warning does not turn into a MUST failure (see [There is no v5](#there-is-no-v5)).

The surface that travels in each tag is listed in [`spec/release.json`](../../spec/release.json). You do not
customize the contract in your repository: the vendor fails a local edit, and a needed change goes back to the
product as an issue in the public repository.

## There is no v5

No v5 of the contract is planned, and there is no date for one: the decision of 2026-11-28 keeps v4. A new rule
enters v4 in one of two ways, and neither fails a graph that passes the MUST today:

- **as a SHOULD warning.** It never fails a file. The gate ratchet keeps the debt from going up, so you see it before
  it grows;
- **in an opt-in strict profile**, `strict-N`. `strict-1` is published and frozen, with five codes (chapter 6, the
  table «Which piece checks what»); a new rule goes into a new profile, never into `strict-1`. A profile fails only
  the nodes touched in a change, and only for whoever turns it on.

So there is no v4-to-v5 diff to read, and nothing to migrate.

**What would reopen a v5.** A candidate rule would have to meet all of these at once: most of the teams and agents
that reviewed it rate it high; at least two distinct, dated cases of harm in which the rule would have failed the
graph before the harm; a migration that `kg_migrate.py` measures as automatic or guided; no objection from the
adversarial review left standing; and a measurement against a draft v5 schema, which does not exist. Cutting a v5
would also need data from at least one adopter outside the project. No candidate met these conditions in the 2026-11
round. The way to ask for a rule is an issue in the public repository.

## The older contracts

The product repository keeps v1, v2 and v3 in `spec/` as history; the release ships only v4, the current one, which
is what the reader uses without `--schema`.
