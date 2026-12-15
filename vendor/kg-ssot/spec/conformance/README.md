# Conformance suite for `.kg.yaml` and `.kg.json`

**English** | [Português (Brasil)](README.pt-BR.md)

> The cases measure contract v4: `spec/kg-contract-v4.schema.json` (MUST) and
> `spec/kg-contract-v4.should.schema.json` (SHOULD).

Every `.kg.yaml` reader must pass this suite: the reference reader `tools/kg_validate.py`, a viewer, a graph
extractor, or a port to another language. The cases are **pure data**, modeled on the
[JSON-Schema-Test-Suite](https://github.com/json-schema-org/JSON-Schema-Test-Suite), and they do not depend on any
agent harness.

## Format

A **group** is a folder with a `manifest.json` and one real `.kg.yaml` (or `.kg.json`) file per case. Each case is a
real file, not text embedded in the JSON, so any CLI can take the path and read it the way it reads a real graph.

```json
{
  "description": "enums do nó",
  "layer": "form",
  "pending_on": [],
  "cases": [
    { "file": "bad-node-type-enum.kg.yaml",
      "description": "node_type fora do enum",
      "valid": false,
      "codes": ["form.enum.node.node_type"],
      "warnings": [] }
  ]
}
```

| Field | Rule |
|---|---|
| `description` | Group and case. Required, non-empty text. It can carry the contract-version mark described below. |
| `layer` | Group. `parse`, `form`, `integrity`, `yaml`, or `semantic`: the layer the group exercises. `semantic` exists only in `optional/`. |
| `pending_on` | Group. Ids of the open decisions the verdict depends on. Empty in `latest/`, non-empty in `proposals/`. |
| `cases` | Group. The list of cases, with at least one. |
| `file` | Case. The case file, next to the manifest: a lowercase slug ending in `.kg.yaml`, `.yaml`, or `.kg.json`. |
| `corpus` | Case, optional (v4.3). A directory, relative to the manifest, that acts as the repository root when the reader checks the external end of `external_edges`. |
| `valid` | Case. `true` requires `codes: []`. `false` requires at least one code. |
| `codes` | Case. **MUST** violations: they fail the file. |
| `warnings` | Case. **SHOULD** violations: they only warn, and the file stays valid. Optional; when absent, it counts as `[]`. |
| `profiles` | Case, optional. For each opt-in strict profile of `spec/kg-strict-profiles.json` (`strict-1`, ...), whether the file conforms to it: `true` or `false`. See below. |

`manifest.schema.json` (JSON Schema 2020-12) validates every manifest. The suite validates itself with the same
technology as the contract, the way the JSON-Schema-Test-Suite does in its own CI. `metaschema-tests/` holds the
manifests the metaschema must accept (`good/`) and the ones it must reject (`bad/`).

**One case, one defect.** A reader passes a case when the **set** of codes it emits **equals** the expected set, in
both `codes` and `warnings`. Equality, not inclusion: a reader that flags everything cannot pass. Order and repetition
do not count.

**The description marks the contract version a case requires**, at the group or case level, in one of these forms:
"Desde o v4.6", "(v4.6)", or "do v4.6". The maintainer's check requires the highest mark to equal the version the
reference reader declares (`CONTRACT_VERSION` in `tools/kg_validate.py`), and requires the description of one of the
schemas to declare it ("No v4.6"). This way, a new rule that only the reader sees still changes the bytes of the
schemas, which `kg_gate.py` keeps as the contract identity.

## Codes

Each code is a stable slug per layer, and the metaschema checks its shape.

| Layer | Shape | Examples |
|---|---|---|
| parse | `parse.<reason>` | `parse.yaml-error`, `parse.duplicate-key`, `parse.empty-document`, `parse.not-single-document`, `parse.root-not-mapping` |
| form | `form.<kind>.<scope>.<field>` | `form.required.node.label`, `form.enum.node.node_type`, `form.range.node.impact`, `form.pattern.edge.to`, `form.type.node.item` |
| integrity | `integrity.<rule>` | `integrity.duplicate-id`, `integrity.dangling-from`, `integrity.dangling-to`, `integrity.dangling-trigger`, `integrity.orphan-node` (MUST); `integrity.testimony-in-prod`, `integrity.verified-before-fact`, `integrity.untraced-decision`, `integrity.refutes-unreconciled`, the five `integrity.criterion-*` and `integrity.measured-*` codes of v4.12, and `integrity.term-notation-duplicate` of v4.14 (SHOULD), `integrity.term-condition-field-duplicate` of v4.27 (SHOULD), `integrity.web-evidence-without-valid-from`, `integrity.valid-from-status-conflict` and `integrity.valid-from-status-none-on-evidence` of v4.28 (SHOULD); `integrity.answered-question-open` and `integrity.trace-not-a-path` of v4.29 (SHOULD); `integrity.inverted-supports` of v4.30 (SHOULD) |
| yaml | `yaml.<rule>` | `yaml.forbidden-key-on` (MUST), `yaml.unquoted-date` (SHOULD) |
| semantic | `semantic.<rule>` | `semantic.contradiction` (MUST); `semantic.supersedes-unreconciled`, `semantic.answered-question-open`, `semantic.decision-done-dev`, `semantic.stale-missing`, `semantic.stale-old`, `semantic.review-overdue`, `semantic.testimony-unmarked`, and the `semantic.domain-*` codes of the domain layer (SHOULD), only in `optional/` |

`<kind>` ∈ `required enum type pattern range const unknown-key exclusive misplaced deprecated`. `<scope>` ∈ `top meta node edge`.
In a nested object, `<field>` is the dotted path: `form.required.node.provenance.locator`.
`range` also covers text length: `label: ""` (MUST) and a `label` longer than 280 characters (SHOULD, because the
narrative goes in `narrative`). Length counts code points, like JSON Schema's `maxLength`: an emoji counts as 1, not
as 2 UTF-16 units (JavaScript's `str.length` would get it wrong), and there is no normalization: a letter followed
by a combining accent (NFD) counts as 2, and a reader that converts to NFC or counts graphemes would get it wrong.
A full date must exist on the calendar, and the code is `form.pattern`: the schema's `format: date` is an
**assertion**, and every reader must check it. `.nan` and `.inf` fail as `form.type` in any position, including under
an `x_` key and inside a list, because JSON cannot represent them. A list item that is not a mapping uses the `item`
field (`form.type.node.item`). A key name that is not a slug (`<<`, `1.0`, `a.b`) fails as `form.pattern.<scope>.key`;
with the `x_` prefix, it only warns. Keys are compared in their JSON form: `1` and `"1"` collide
(`parse.duplicate-key`), and `true` becomes `true`, not `True`. An edge with `on` fails with `yaml.forbidden-key-on`;
if the target of `on` does not exist, `integrity.dangling-on` comes out too. The `pattern` keywords follow ECMA-262
semantics, as in JSON Schema: `$` does not match before a final line break.

What v4 changed in severity, and what it added:

| Code | In v3 | In v4 |
|---|---|---|
| `form.required.node.provenance` (a `confirmed` or PROD node without `provenance`; `unverifiable` does not require it) | SHOULD | **MUST** |
| `form.unknown-key.<scope>.<key>` (a key outside the grammar and without `x_`, at the top level, in meta, in a node, or in an edge) | SHOULD | **MUST** |
| `form.pattern.<scope>.key` (a name that is not a slug, without `x_`) | SHOULD | **MUST** (with `x_`, still SHOULD) |
| `form.pattern.node.provenance.source` (a placeholder `source`: whitespace only, `desconhecida`, `unknown`, `n/a`, `none`, `null`, `sem fonte`, `tbd`, hyphens, an em dash, `?`...) | — | **MUST** (an empty value still gives `form.range`) |
| `form.pattern.node.provenance.source` (a `private-cite:` marker out of form, v4.22) | — | SHOULD |
| `form.pattern`, `form.type`, or `form.required` on `meta.x_dispose_by`, `meta.x_dispose_basis`, or `meta.x_hold` (the disposal deadline out of form, v4.23) | — | SHOULD |
| `form.misplaced.node.x_dispose_by`, `.x_dispose_basis`, `.x_hold` (the disposal profiles on a node, v4.23) | — | SHOULD |
| `form.type`, `form.range`, `form.required`, or `form.pattern` on `meta.x_downgrade` or its keys (the downgrade trail out of form, v4.24) | — | SHOULD |
| `form.misplaced.node.x_downgrade` (the downgrade trail on a node, v4.24) | — | SHOULD |
| `form.required`, `form.enum`, `form.pattern`, `form.type`, `form.range`, or `form.unknown-key` on `node.x_ritual` or its keys, `form.exclusive.node.x_ritual.calendar`, and, on a node with the profile, `form.required.node.owner` and `form.required.node.x_ritual.cadence` (the agent ritual out of form, v4.25) | — | SHOULD |
| `form.misplaced.node.x_ritual` (the agent ritual on a node that is not `rule` or `policy`, v4.25) | — | SHOULD |
| `form.type`, `form.range`, `form.required`, `form.pattern`, or `form.unknown-key` on `meta.x_processing_purpose` or its keys (the purpose of processing out of form, v4.26) | — | SHOULD |
| `form.misplaced.node.x_processing_purpose` (the purpose of processing on a node, v4.26) | — | SHOULD |
| `form.enum`, `form.required`, `form.type`, `form.range`, `form.pattern`, or `form.unknown-key` on `node.x_term.labels.scope.level` or `node.x_term.labels.scope.when` and its keys (the conditional scope of a synonym out of form, v4.27) | — | SHOULD |
| `form.misplaced.node.x_term.labels.scope.when` (a `when` with a `level` that is not `condition`, v4.27) | — | SHOULD |
| `form.enum.node.x_valid_from_status` (a value other than `unknown` or `none`, v4.28) | — | SHOULD |
| `form.pattern.node.provenance.method` (not in the form `'<class>: <detail>'`, with the class one of `measurement`, `reading`, `judges`, `derived`, or `testimony`, or, since v4.16, their Portuguese aliases `medição`, `leitura`, `juízes`, `derivado`, `testemunho`, which warn as `form.deprecated.node.provenance.method` since v4.21) | — | SHOULD |
| `form.unknown-key.node.provenance.<key>` (an unknown key inside `provenance`) | SHOULD | SHOULD |

v4.1 adds four SHOULD warnings (no verdict changes; `latest/form/unanchored/` and `latest/integrity/coherence/`).
The three `integrity.*` codes cross fields or edges, so the reader computes them outside the schema:

| Code | When it warns |
|---|---|
| `form.required.node.verified_against` | a `claim` with `verified_at` and without `verified_against`: a stamp with no target (the other node types already anchor themselves through another field) |
| `integrity.testimony-in-prod` | a PROD node whose basis is testimony (`evidence_class: testimony` or a `method` of class `testimony` or its alias `testemunho`) |
| `integrity.verified-before-fact` | `verified_at` earlier than `valid_from`, compared at the granularity of the shorter one (`YYYY`, `YYYY-MM`, `YYYY-MM-DD`); a date outside these forms is not compared |
| `integrity.untraced-decision` | a `decision` that is neither `superseded` nor `refuted`, with no `trace`, no `provenance`, and no outgoing `TRACES_TO` edge |

v4.3 adds `external_edges`, optional, at the top level: edges between graphs with **exactly one** external end,
`<path relative to the repository root>#<id>`, while the other end is an id in this file or absent (an absent `from`
stands for the whole graph). The types are `SUPERSEDES`, `CONSTRAINS`, `SUPPORTS`, `REFUTES`, `TRACES_TO`, and
`DEPENDS_ON`. The cases live in `latest/form/external-edges/`, `latest/integrity/external-local/`, and
`latest/integrity/external-corpus/`.

| Code | When it fails |
|---|---|
| `form.pattern.top.external_edges.to` (or `.from`) | both ends external, both ends local, or a reference outside the form (an absolute path, or no `.kg.yaml#` or `.kg.json#`) |
| `form.enum.top.external_edges.edge_type` | a type outside the six (the domain-layer types do not cross graphs) |
| `integrity.dangling-external-local` | the local end does not exist in this file |
| `integrity.dangling-external` | **with the corpus**: the file or the id of the external end does not exist |

An external edge counts as a link: a node linked only by one is not an orphan. Without the corpus, the reader does
not check the external end, and it says so in its output. The reference is relative and uses `/`: segments start with
a letter, a digit, or `_`, with no `.` or `..` segments, no `\`, and no `:`.

**The `.kg.json` format.** The same data model can come as JSON, in a `.kg.json` file, read by a JSON parser under
the contract's **JSON profile** (`latest/json/`). In it, these points are **MUST**:

| Point | What fails | Code |
|---|---|---|
| Numbers per I-JSON (RFC 7493) | an integer-valued number with magnitude above 2^53−1, written as an integer or as a float (`9007199254740992`, `1e20`); a value that overflows a double (`1e400`, a 401-digit integer) is already non-finite | `form.type.<scope>.<field>`, the same path as `.nan` |
| Strings without a lone surrogate (I-JSON) | `\ud800` without its pair, in a key or a value; the pair `😀` is a single character | `parse.yaml-error` |
| Depth | more than 128 nested collections (the root counts as 1) | `parse.yaml-error` |
| RFC 8259 whitespace | only space, tab, LF, and CR; a leading BOM is accepted and dropped, and anything else fails (NBSP and `\x1c` are not whitespace) | `parse.yaml-error` |
| RFC 8259 syntax | a comment, a trailing comma, an unquoted key, single quotes, `NaN`, `Infinity` | `parse.yaml-error` |
| Unique keys (ADR 002) | the same key twice in an object, compared after escapes are resolved | `parse.duplicate-key` |

An empty document, one with only RFC whitespace, or `null` is `parse.empty-document`. Invalid JSON syntax uses
`parse.yaml-error`: the vocabulary has no `parse.json-error`. In `.kg.yaml`, the first three points are **SHOULD**, and
the YAML MUST verdict does not change (`latest/yaml/json-profile/`):

| Code | When it warns |
|---|---|
| `yaml.unsafe-integer` | an integer-valued number outside ±(2^53−1) |
| `yaml.lone-surrogate` | a lone surrogate in a key or a text value |
| `yaml.depth-over-128` | more than 128 nested collections (the YAML parse limit stays at 1000) |

v4.2 adds `provenance.locality`, optional, with the enum `repo`, `web`, `host`, or `pessoa`. A value outside the enum
warns as `form.enum.node.provenance.locality` (`latest/form/provenance-locality/`), and no verdict changes.

v4.4 adds `integrity.refutes-unreconciled` (`latest/integrity/coherence/`): a node that receives `REFUTES` and stays
alive, that is, neither `superseded` nor `refuted`. A `question` that is `done` does not warn, because it is already
answered. The graph asserts and refutes the same thing. In `optional/semantic/`, the same graph fails as
`semantic.contradiction`, which is what the radar does; in the contract the case is SHOULD; no major version that would
make it MUST is planned (decided on 2026-11-28), and a future optional strict profile may enforce it on touched nodes.

v4.4 also closes three rare YAML constructs where readers disagreed (`latest/yaml/strict-profile/`), taking the
strictest verdict in all three, by a contract decision of 2026-10-19. All of them fail as `parse.yaml-error`:
- the unnamed `!` tag, also in the form `!<!>`, on a scalar or a collection;
- an explicit `!!timestamp` whose text is not a date in the strict form: the intersection of PyYAML's constructor and
  the one in the JavaScript `yaml` package (two-digit minute and second, a fraction with at least one digit, a time
  zone up to ±29, and only a space between the date and the time);
- a tab outside quotes, a literal block, or a comment (as whitespace or inside an unquoted text value), as in PyYAML's
  pure parser.

Measured on 2026-10-20: none of the 1,391 `.kg.yaml` files in four adopter repositories changes its verdict.

v4.5 adds four things:
- `verified_scope`, optional, the reach of `verified_at` (`latest/form/verified-scope/`). The MUST level only accepts
  the key; at the SHOULD level, the enum is `fato`, `mecanismo`, or `nenhum` (a value outside it warns as
  `form.enum.node.verified_scope`), and `verified_scope` without `verified_at` warns as
  `form.required.node.verified_at`.
- `privado` in the `provenance.locality` enum: a document outside the repository, not public, and re-verifiable by
  whoever has access.
- With the corpus, a `REFUTES` that arrives from another graph through `external_edges` at a live node counts toward
  `integrity.refutes-unreconciled` (`latest/integrity/external-corpus/`); without the corpus, it does not count.
- A tab in the leading whitespace of a continuation line of a quoted text value fails as `parse.yaml-error`, in both
  readers and by the same explicit rule (`latest/yaml/strict-profile/`).

Measured on 2026-10-20: none of the 1,457 `.kg.yaml` files in four adopter repositories changes at the MUST or SHOULD
level.

v4.6 closes three more YAML differences between the readers (`latest/yaml/strict-profile/`):
- the continuation line of a quoted text value must be indented more than the block collection that contains it (the
  column of the mapping or of the list's `-`; at the root, at least one space), as the specification requires; less
  than that fails as `parse.yaml-error`. A whitespace-only line does not count;
- `\r\n` and a lone `\r` are line breaks in both readers, as in the specification: the JavaScript reader no longer
  keeps `\r` as a character inside quotes;
- a quoted text value must close: an escaped quote (`''` or `\"`) at the end of a line does not close it, and the
  JavaScript reader no longer cuts the scalar there.

Measured on 2026-10-20: none of the 1,507 `.kg.yaml` files in four adopter repositories changes at the MUST or SHOULD
level.

v4.7 lets the external end of an edge point to a `.kg.json` file (`latest/form/external-edges/` and
`latest/integrity/external-corpus/`). Only `.kg.yaml` and `.kg.json` belong to the contract: `.kg.yml` and an
uppercase extension fail as `form.pattern.top.external_edges.to`. With the corpus, the extension is not normalized: a
reference to `alvo.kg.json` when only `alvo.kg.yaml` exists fails as `integrity.dangling-external`.

v4.8 adds three optional node keys for verification (`latest/form/reverify/`): `reverify_every`, the cadence;
`reverify_on`, the event trigger; and `retain_for`, the retention. The SHOULD level judges the values, and being due
never enters the verdict:
- `reverify_every` and `retain_for` warn when they are not an ISO 8601 duration with date parts only (uppercase, with
  at least one component), or when they are zero, like `P0D` (`form.pattern.node.reverify_every`,
  `form.pattern.node.retain_for`); a number instead of a duration warns as `form.type.node.reverify_every`;
- an empty `reverify_on` warns as `form.range.node.reverify_on`.

v4.9 stops warning about `reverify_every` without `verified_at`: a cadence with no verification yet is the starting
state of a collection rule. The due report lists it (`kg_validate.py --due`, in the `unstamped` list), outside the
verdict. A PROD node without `verified_at` still warns.

v4.10 aligns the reference reader and the JavaScript reader on three rare YAML points (`latest/yaml/profile/`):
- errors follow document order: a duplicate key that comes before a duplicate anchor or an undefined alias gives
  `parse.duplicate-key` (after them, `parse.yaml-error`);
- an empty line after an escaped line break inside double quotes becomes `\n`, as the specification requires;
- a leading BOM does not count as a column.

v4.12 adds the pre-registered criterion, so that changing the yardstick after seeing the data becomes a dated
amendment instead of a rewrite. Two SHOULD profiles (`latest/form/profiles/`): `x_criterion` on the node of each
criterion version (`id`, `version`, `registered_at`, `sha256`, and either `ref` or `text`; `amends` needs `reason`;
`ref` and `text` together warn as `form.exclusive.node.x_criterion`), and `x_measured_under` on the result
(`measured_at` and `criteria`, a list of `{criterion, sha256}`). Five coherence warnings between nodes of the same
graph (`latest/integrity/criterion/`):
- `integrity.criterion-unknown`: the cited criterion, or the `amends`, is not a node of this graph with `x_criterion`;
- `integrity.criterion-amends-mismatch`: the amendment points to a version of another criterion, or its chain of
  `amends` comes back to itself;
- `integrity.criterion-sha-mismatch`: the cited `sha256` is not the one of the version;
- `integrity.measured-post-hoc`: measured in the same `round` as the cited version (the round that motivated it), or
  before it was registered;
- `integrity.measured-order-unknown`: the dates cannot tell the order.

How the dates compare: both with a time, the instant in UTC; both only dates, the written day (the same day is
`measured-order-unknown`); one only a date, whose time zone is unknown, the day in UTC with a day of slack, so a gap of
up to one day is `measured-order-unknown` and `measured-post-hoc` takes two days or more. A different `round` does not
tell the order, because rounds are labels. A date on a day that does not exist (February 30) is not compared.

A reader computes no hash and reads no corpus for these: a `<path>#<id>` citation and the `sha256` against the text
or the file belong to `kg_criterion.py`, which is not part of the suite. No verdict changes.

v4.13 adds `role` to the `x_questionnaire` profile, in the SHOULD (`latest/form/profiles/`): `item`, the default,
`evidence_request` (a request to a person for evidence), or `evidence_requirement` (the evidence an item requires), which
tell those apart from a questionnaire item. Another value warns as
`form.enum.node.x_questionnaire.role`, and nothing that passed fails.

v4.14 adds `scheme` to the `x_term` profile (a slug; without it, the scheme is the graph) and the warning
`integrity.term-notation-duplicate` (`latest/integrity/term/`): two live terms (status neither `superseded` nor
`refuted`) with the same `notation` in the same scheme, between nodes of the same graph. The notation compares exactly.
The corpus as a whole and the codes in prose belong to `kg_vocab.py lint`, which is not part of the suite.

v4.20 adds the `x_classification` profile, in the SHOULD (`latest/form/classification/`): the sensitivity level of the
whole graph, in `meta`, as text in slug form (lowercase, digits, and hyphens). Outside that form it warns as
`form.pattern.meta.x_classification`, and a value that is not text as `form.type.meta.x_classification`. The levels and
their order belong to the organization, in the policy of whoever serves the graph, not in the graph. On a node,
`x_classification` is not a profile and warns as `form.misplaced.node.x_classification`, whatever the value: the unit
is the graph. On an edge it stays a free `x_` key. Nothing that passed fails.

v4.21 adds two SHOULD warnings. In `latest/form/method-vocabulary/`, the Portuguese class of `provenance.method` (`medição`, `leitura`, `juízes`, `derivado`, `testemunho`) still passes and warns as `form.deprecated.node.provenance.method` (a `not` with the `deprecated` keyword, which only annotates); a value that already fails the form keeps only `form.pattern.node.provenance.method`, and the alias stays a warning in v4 (no v5 is planned since the decision of 2026-11-28; the optional `strict-1` profile fails it on a touched node). In `latest/form/provenance-always/`, an `evidence` node without `provenance` in any status except `unverifiable`, and a `decision` `done` without it, warn as `form.required.node.provenance`, the code of the MUST rule; on a node where the MUST already flags it, the reader does not repeat it as a warning, and on another node of the same document it still warns (the deduplication is per occurrence). Nothing that passed fails.

v4.22 adds one SHOULD rule. In `latest/form/private-cite/`, a `provenance.source` that starts with `private-cite:` (case-sensitive, with no leading space) and is not `private-cite:` followed by 22 to 43 base64url characters (`A-Z`, `a-z`, `0-9`, `-`, `_`) warns as `form.pattern.node.provenance.source`, the code of the placeholder rule at the SHOULD level (an `if` on the prefix with a `then` on the form). The marker cites a node in a private repository; it is also valid in `locator`, `trace`, `verified_against`, and the detail of `method`, where its form is not judged. A text that does not start with the prefix is not judged. One case keeps the MUST code on a placeholder in one node and the SHOULD warning on a malformed marker in another: the deduplication is per occurrence.

v4.23 adds the disposal profiles, in the SHOULD (`latest/form/disposal/`), judged only when present and only by their form, never by the date coming due: in `meta`, `x_dispose_by` (a calendar date `YYYY-MM-DD`, the date by which the whole graph is to be disposed of), `x_dispose_basis` (text that is not empty: the law, the contract, or the decision; whitespace only, Unicode spaces such as NBSP, the ideographic space, and the BOM included, counts as empty, by an explicit character class that both readers match the same), and `x_hold` (a map with `reason`, text that is not empty, and `until`, a date). Out of form they warn as `form.pattern`, `form.type`, or `form.required` in `meta` (`form.required.meta.x_hold.until`, for example); an impossible date such as `2030-02-30` warns as `form.pattern`, as every date of the contract does. A date that has already passed is valid: the date coming due belongs to the due report (`kg_validate.py --due`), outside the verdict. `x_hold` is not a closed map. On a node, the three keys are not profiles and warn as `form.misplaced.node.<key>`, whatever the value; on an edge they stay free `x_` keys. Nothing that passed fails.

v4.24 adds the downgrade trail, in the SHOULD (`latest/form/downgrade/`), judged only when present and only by its form: in `meta`, `x_downgrade`, a list that is not empty of entries, each a map with `from` and `to` (levels, in the slug form of `x_classification`), `reason`, `approved_by`, and `ref` (text that is not empty, with the same character class for whitespace as v4.23), and `date` (a calendar date). Out of form it warns as `form.type.meta.x_downgrade` (not a list), `form.range.meta.x_downgrade` (an empty list), `form.type.meta.x_downgrade.item` (an entry that is not a map), `form.required.meta.x_downgrade.<key>`, and `form.pattern` or `form.type` on `meta.x_downgrade.<key>`. Every entry of the trail is judged, and another key inside an entry is free. Whether the level dropped, and whether the last entry matches the drop, is not the contract's to judge: it needs the base and the order of the policy's levels, and it belongs to `kg_gate.py --classification-downgrade`. On a node, `x_downgrade` warns as `form.misplaced.node.x_downgrade`; on an edge it is a free `x_` key. Nothing that passed fails.

v4.25 adds the agent ritual, in the SHOULD (`latest/form/ritual/`), judged only when present and only by its form, never by the clock: `x_ritual` on a `rule` or `policy` node, with `purpose` (text that is not empty), `kind` (`deterministic` or `judgment`), `autonomy` (`notify` or `act`), and `emits` (a CloudEvents `type` with a reverse-DNS prefix) required, and `sources`, `delivery` (lists of maps with a slug `channel`), `promote` (`on_failure`, `on_change`, or `every_run`), and `calendar` optional. With the profile, a node without `owner` warns as `form.required.node.owner`, and a node with neither `reverify_every` nor `reverify_on` as `form.required.node.x_ritual.cadence`, the `required` of a name that is not a key. `calendar` is `{rrule, dtstart, tz}`: `rrule` is the RFC 5545 RRULE value in a strict subset (uppercase, `FREQ` first and once, the 14 names, no part repeated, never `COUNT` with `UNTIL`, the ranges, the rules between parts of the RFC prose, `UNTIL` as a date-time in UTC when `dtstart` is in UTC or has `tz`), and every rule warns as `form.pattern.node.x_ritual.calendar.rrule`; `dtstart` is a date-time in the basic form, on the calendar; `tz` with a UTC `dtstart` warns as `form.exclusive.node.x_ritual.calendar`, and a local `dtstart` without `tz` as `form.required.node.x_ritual.calendar.tz`; `tz` has the form of an IANA time zone name (parts of up to 14 characters, none starting with `-`, never `.`, `..`, or `Etc/Unknown`, the rule of the tz database's `theory.html`, and each part starting with a letter or `_`, which rules out `+0300`), and whether it exists in the database is not judged (`UTC-3`, `GMT+3`, and `EST5` pass by their form). The year `0000` warns, as in every date of the contract. The 53 distinct RRULE values of the RFC 5545 examples are a valid case, with the `UNTIL` that erratum 3883 corrects. The patterns are generated from a table of the grammar, with no lookahead, and the case group runs in the JavaScript bench too. On another node type, `x_ritual` warns as `form.misplaced.node.x_ritual`; on an edge it is a free `x_` key. Nothing that passed fails.

v4.26 adds the purpose of processing, in the SHOULD (`latest/form/purpose/`), judged only when present and only by its form: in `meta`, `x_processing_purpose`, a list that is not empty of pointers to a vocabulary with a pinned version, never a catalog inside the contract. Each item is a map with `ref` (required: an absolute `https://` IRI, for an external vocabulary such as the DPV of the W3C privacy community group, or the `<path>.kg.yaml#<id>` form of `externalRef`, for an `x_term` node of the adopter's own vocabulary in the same repo), `scheme` (required: the slug of the vocabulary, in the form of `x_term.scheme`), `release` (the `https://` IRI of the dated release of the vocabulary, required when `ref` is an IRI, because it is what pins the version), and `label` (optional text that is not empty; never personal data or a client's name, because it goes to git). Another key without `x_` inside an item warns as `form.unknown-key`. Out of form it warns as `form.type.meta.x_processing_purpose` (not a list), `form.range.meta.x_processing_purpose` (an empty list), `form.type.meta.x_processing_purpose.item` (an item that is not a map), `form.required.meta.x_processing_purpose.<key>`, and `form.pattern` or `form.type` on `meta.x_processing_purpose.<key>`. The IRI form is simple (`https://` followed by text with no whitespace, in the whitespace class of v4.23) and does not validate the IRI. Only the form of a local `ref` is judged: whether the file and the node exist, and whether the node has `x_term`, is not this profile's. On a node, `x_processing_purpose` warns as `form.misplaced.node.x_processing_purpose`; on an edge it is a free `x_` key. Nothing that passed fails.

**Strict profiles.** A strict profile is an opt-in set of SHOULD codes that whoever turns it on treats as an error (`kg_gate.py --touched BASE --profile strict-1`, only on touched nodes). The groups `latest/form/strict-1/`, `latest/yaml/strict-1/`, and `latest/integrity/strict-1/` carry the `profiles` field: a file conforms to a profile when the codes the reader emits (`codes` and `warnings`) hold none of the profile's codes and the profile's schema (`spec/kg-contract-v4.strict-1.schema.json` for `strict-1`) accepts it. A warning is not a nonconformity: every case in these groups is `valid: true`, and the profile verdict never changes `valid`. The suite judges the whole file, and the gate charges only nodes: an unquoted date only in `meta` makes the file not conform (`fail-unquoted-date-in-meta`), while `kg_gate.py --touched --profile` and `--profile-report` do not charge it. A published profile is frozen; a new rule goes only into a new profile.

v4.27 adds the conditional synonym to the `x_term` profile, in the SHOULD (`latest/form/profiles/`): `scope.level: condition` with `scope.when`, a list that is not empty of conditions `{field, equals}` that must all hold (AND; OR is two synonyms with the same literal). `field` is in the form of the contract keys (`[A-Za-z_][A-Za-z0-9_-]*`), and `equals` is text that is not empty, compared exactly (a number without quotes warns as `form.type`). The issuing body is a condition with the conventional name `issuer`, not a key of its own. Out of form it warns as `form.enum.node.x_term.labels.scope.level`, `form.required.node.x_term.labels.scope.when` (a `condition` without the list), `form.type` or `form.range` on `node.x_term.labels.scope.when`, `form.type.node.x_term.labels.scope.when.item`, `form.required`, `form.pattern`, `form.type`, or `form.range` on `node.x_term.labels.scope.when.<key>`, and `form.unknown-key` on a key without `x_` inside a condition. A `when` with a `level` that is not `condition` warns as `form.misplaced.node.x_term.labels.scope.when`. The same `field` twice in one `when` warns as `integrity.term-condition-field-duplicate` (`latest/integrity/term/`), in any node and any `level`, once per repetition, because `uniqueItems` compares the whole condition. Nothing that passed fails.

v4.28 adds the date of the fact declared as absent, in the SHOULD (`latest/form/profiles/` and `latest/integrity/date/`): on a node, `x_valid_from_status`, with `unknown` (the fact has a date that nobody knows) or `none` (the fact has no date: a rule, a definition, a policy), judged only when present; another value warns as `form.enum.node.x_valid_from_status`. Three reader warnings come with it: `integrity.web-evidence-without-valid-from` (an `evidence` with `impact` 4 or more and `provenance.locality: web`, without `valid_from` and without `x_valid_from_status` in `unknown` or `none`: the warning the mark silences on its node), `integrity.valid-from-status-conflict` (the status together with `valid_from`) and `integrity.valid-from-status-none-on-evidence` (`none` on an `evidence`). Nothing that passed fails.

v4.29 adds two reader warnings from the v5 decision, in the SHOULD (`latest/integrity/answered/` and `latest/integrity/anchor/`): `integrity.answered-question-open`, on a pending `question` that a node of the same graph already answers (a settled node `SUPERSEDES` it, the radar's rule, or a `done` `decision` `SUPPORTS` it or `TRACES_TO` it, in the `edges` list), and `integrity.trace-not-a-path`, on a `trace` that is not a path, a URL, a node or a list of them. Eleven older cases with a `done` `decision` pointing to an open `question`, and the `trace` made only of U+FEFF, now also list the new warning; their verdict does not change.

v4.30 adds one reader warning from the v5 decision, in the SHOULD (`latest/integrity/inverted/`): `integrity.inverted-supports`, on a `SUPPORTS` edge in the `edges` list from a `claim`, `decision`, `rule` or `policy` to an `evidence` of the same graph (the inverted arrow), once per edge. An edge between graphs is not judged. One older case, `latest/integrity/references/valid-chain.kg.yaml`, now also lists the new warning; its verdict does not change.

v4.31 adds the measurement node, in the SHOULD (`latest/form/measurement/`, `latest/integrity/measurement/` and `latest/form/provenance-scheme/`): the node profile `x_measurement` (`metric` with `name`, `window` with `from` and `to`, `source` and `contestable_by` required; `fp_sample` optional, with `n`, `false_positives` and `method`), out of form as `form.<type>.node.x_measurement.<field>`; three reader warnings, `integrity.measurement-without-rule`, `integrity.measurement-window-inverted` (only when the order is certain) and `integrity.measurement-fp-exceeds-sample`; and the `receipt` value of `provenance.scheme`, with the locator `receipt:<repo>/<session>/<file>`. Control cases without `x_measurement` keep the verdict they had. Nothing that passed fails.

v4.32 adds the decision ledger, in the SHOULD (`latest/form/decision/` and `latest/integrity/decision/`): the node profile `x_decision` on a `decision` node (`decided_by`, `source_url`, `rejected` and `theme`, all required), out of form as `form.<type>.node.x_decision.<field>` and on another node type as `form.misplaced.node.x_decision`; and one reader warning, `integrity.decision-theme-without-supersedes`, on two closed decisions with the same `theme` and no path of `SUPERSEDES` edges between them (transitive, in either direction, only in `edges`). The suite compares the set of codes, so the three warnings of three decisions of the same theme show as one code there; the count and the place are checked by the reader tests. Control cases without `x_decision` keep the verdict they had. Nothing that passed fails.

v4.33 adds the verification profile, in the SHOULD (`latest/form/verification/` and `latest/integrity/verification/`): the node profile `x_verification` on an `evidence` node (`method`, `independent_path` and `verdict`, one of `confirmed`, `diverged` or `unverifiable`, required; `external_truth` optional; `divergence` optional, and required when the verdict is `diverged`), out of form as `form.<type>.node.x_verification.<field>`, with `external_truth` and the verdict `unverifiable` together as `form.exclusive.node.x_verification` (until v4.34 removed it), and on another node type as `form.misplaced.node.x_verification`; and two reader warnings on the edges that leave a live verification, in `edges` and `external_edges`: `integrity.verification-without-delivery` (no `SUPPORTS`, `REFUTES` or `TRACES_TO` leaves it) and `integrity.verification-verdict-edge-mismatch` (the edge contradicts the verdict). A wrong delivery that the `REFUTES` leaves alive warns `integrity.refutes-unreconciled` until the correction `SUPERSEDES` it. Control cases without `x_verification` keep the verdict they had. Nothing that passed fails.

v4.34 adds, in the SHOULD and in the same two groups, whose the external truth is and why a check stayed unverifiable: two optional keys in `x_verification`, `external_relation` (`third_party`, `organization` or `self`, out of the enum as `form.enum.node.x_verification.external_relation`) and `unresolved_reason` (text that is not empty, out of form as `form.type|pattern.node.x_verification.unresolved_reason`). `form.exclusive.node.x_verification` leaves; in its place, `external_truth` with the verdict `unverifiable` and no `unresolved_reason` warns as `form.required.node.x_verification.unresolved_reason`, so the case `warn-verification-unverifiable-with-external-truth` became `warn-verification-unverifiable-external-truth-without-reason`. One reader warning, on the node alone: `integrity.verification-diverged-without-third-party`, a live verification whose verdict is `diverged`, with a non-empty `external_truth` and `external_relation` `self` or `organization`: that source does not refute on its own. Without a valid `external_truth`, `external_relation` is not compared; without `external_relation`, nothing warns (until v4.36, which asks for the key in the form); and a superseded or refuted verification is not judged. Seventeen cases come in and one leaves: the suite goes from 1052 to 1068. Nothing that passed fails.

v4.35 adds the core of the price table item, in the SHOULD (`latest/form/price-item/`): the node profile `x_price_item`, open (no closed keys, no required field) and on any node. `price`, `unit_amount` and `flat_amount`, in the profile and in each item of `tiers`, are decimal text in quotes, in the major unit of the currency, with no ceiling of decimal places: a bare number warns as `form.type.node.x_price_item.<field>`, and text that is not decimal (a comma, an exponent, a currency sign) as `form.pattern.node.x_price_item.<field>` (`tiers.unit_amount` and `tiers.flat_amount` inside the tiers). `price_currency` is the ISO 4217 code in capitals, three letters A-Z, out of form as `form.type|pattern.node.x_price_item.price_currency`. A profile that is not a map is not judged. Six of the cases come from the three synthetic rows that the requesting hub sent (the open tier, the fixed amount plus a unit amount, and two versions with no overlap), written as they should be and as they came, with bare numbers; the monthly minimum goes as an item of its own. Fifteen cases come in: the suite goes from 1068 to 1083. Nothing that passed fails.

v4.36 adds, in the SHOULD and in `latest/form/verification/`, whose the external truth is whenever there is one: an `x_verification` with `external_truth` in text that is not empty and without `external_relation` warns as `form.required.node.x_verification.external_relation`, in any verdict. Without that key, `integrity.verification-diverged-without-third-party` cannot fire, so a refutation on a source of the organization itself went unnoticed. An empty, blank or non-text `external_truth` does not ask for the relation. Four cases come in (the truth without the relation, with `confirmed`; the relation `self` with `confirmed`, which does not warn; `unverifiable` with `unresolved_reason` and without the relation; and `unverifiable` without both, which gives both warnings): the suite goes from 1083 to 1087. Four older cases that carried an external truth without the relation now declare it (`valid-verification-full`, `warn-verification-unverifiable-external-truth-without-reason`, `valid-superseded-verification-not-judged` and `valid-verification-of-measurement`), and `valid-diverged-without-external-relation` now lists the new warning; no verdict changes. Nothing that passed fails.

v4.37 adds the external event, in the SHOULD (`latest/form/event/`): the node profile `x_event`, judged only when present and on any node, with the names of the CloudEvents 1.0 core. `id`, `source`, `specversion` and `type` are required, in text that is not empty (missing as `form.required.node.x_event.<attribute>`, empty as `form.range.node.x_event.<attribute>`); `time`, `subject`, `datacontenttype` and `dataschema` are optional, in text that is not empty, and `time` is an RFC 3339 date-time (otherwise `form.pattern.node.x_event.time`). A `null` attribute, which means absent in CloudEvents JSON, warns as `form.type.node.x_event.<attribute>`, and an `x_event` that is not a map as `form.type.node.x_event`. A `time` without quotes keeps the `yaml.unquoted-date` it already had. The profile is open and does not check duplicates: the same `source` and `id` with a different `x_jti` in `provenance` is a legitimate resend and warns nothing. Six cases are the fixtures pre-registered for the decision (`warn-x-event-null`, `warn-x-event-specversion-missing`, `warn-x-event-time-unquoted`, `warn-x-event-subject-empty`, `warn-x-event-required-missing` and `valid-x-event-resend`), and one is a full event. Six more cases close what only the unit tests checked, so a third-party reader without the time pattern, the map type or the non-empty `source`, `datacontenttype` and `dataschema` fails the suite: a `time` with no offset, a `time` with a space in place of the `T`, an `x_event` that is not a map, and an empty `source`, `datacontenttype` and `dataschema`. Thirteen cases come in: the suite goes from 1087 to 1100. Nothing that passed fails.

The same code can be MUST in one case and SHOULD in another, because severity belongs to the case, not to the code.

## Folders

The cases live in `fixtures/`, the test-directory convention that repository validators usually exempt. Without that,
the graphs that are broken on purpose would fail the repository itself. The exception is
`latest/parse/document/bad-yaml-syntax.yaml`: some validators scan every tracked `.kg.yaml` file without honoring the
convention, so the only unparseable case uses the `.yaml` extension (the metaschema accepts both). Inside each folder,
you can lay out groups freely; by convention, `latest/<layer>/<group>/`.

| Folder | What it means |
|---|---|
| `fixtures/latest/` | The current contract. A reader **must** pass every case. |
| `fixtures/optional/` | Behavior a reader **may** implement; today, `semantic/`, the semantic layer of the radar (the reader in the framework where the format was born). It runs and reports, but never fails the run. |
| `fixtures/proposals/` | The verdict depends on an open decision (`pending_on`). It runs and reports, but never fails the run. |

**Promotion rule.** A group moves from `proposals/` to `latest/` only when **all** the decisions in `pending_on` are
sealed, that is, merged into the product graph, **and** the schema in `spec/` already accepts what the group requires
(for example, `trigger` in `integrity-trigger`). The promotion PR empties `pending_on` and cites the sealed node.
Nothing gets ahead of an open decision.

**Today's score.** The reference reader passes 100% of `latest/`: 1100 cases against contract v4, 32 of them
`.kg.json`. The groups from the v4 draft moved from `proposals/` to `latest/form/` (`provenance-required`,
`placeholder-source`, `unknown-key`, `method-vocabulary`, `should-remains`), and the cases inherited from v3 whose
verdict v4 changes became `bad-*` cases. Every case uses a valid `method` in the canonical English class (`measurement: caso de conformidade`, since v4.21), so
the vocabulary warnings show up only where a case asks for them. `proposals/` is empty.

## Run

```bash
pip install --require-hashes -r tools/requirements.txt          # PyYAML and jsonschema, exact versions
python3 -I tools/kg_conformance.py             # --suite DIR, --schema F, --should-schema F, --json OUT
# proposals/ against a candidate contract, when there is a draft of a future version
python3 -I tools/kg_conformance.py --proposals-schema <candidate>.schema.json \
  --proposals-should-schema <candidate>.should.schema.json
```

The two `--proposals-*` options go together and measure only `proposals/` against a candidate contract; `latest/` and
`optional/` stay on `--schema`, and the rc does not change.

The tool prints one `PASS` or `FAIL` line per case, with the expected and emitted codes for each failure, and ends
with one summary line per folder. The human output is in English by default, and in pt-BR with `KG_SSOT_LANG=pt-BR`
or a `pt_BR` locale. Today the run ends like this:

```text
—
latest: 438/438 (gates the rc)
optional: 10/24 (report only)
```

The rc is `0` if all of `latest/` passes, `1` if any `latest/` case fails, and `2` if the suite itself is broken: an
unreadable or invalid metaschema or manifest, a `pending_on` that breaks the rule, an unknown folder, a case file that
is missing, repeated, or outside every manifest, a `corpus` that is not a directory, a contract schema that is not a
valid JSON Schema, or an empty `latest/`. Each defect of a broken suite prints as a `BROKEN SUITE` line. A reader
that crashes on a case counts as a failure of that case. `optional/` (today only the `semantic` layer, which the
reference reader does not implement) and `proposals/` report and never change the rc.

## A reader in another language

`kg_conformance.py` runs only the reference reader. A reader in another language runs the suite with its own code: it
iterates over the `manifest.json` files in `fixtures/latest/`, judges each case (with the repository root at
`<manifest folder>/<corpus>` when the case declares `corpus`), and compares the sets of `codes` and `warnings` for
equality. A reader that does not expose codes compares only the verdict: `valid: true` accepts, `valid: false`
rejects.

To compare readers side by side, the maintainer uses a **runner contract**, and any reader that implements it can be
measured the same way: `runner <case>` prints ONE JSON object on the last line of stdout and exits with rc 0:

```json
{"verdict": "accept" | "reject" | "error", "codes": [...] | null, "warnings": [...] | null, "detail": "..."}
```

- `verdict` is level 1, and every reader has it: does it accept or reject the file? A case with MUST `codes` expects
  `reject`; a valid case, even one with `warnings`, expects `accept`.
- `codes` is level 2, only for readers that expose a reason, compared as a set in the layers the reader implements.
  `null` means the reader does not say why.
- **Corpus case** (v4.3): a case that declares `corpus` in the manifest is judged with that directory as the
  repository root, and the runner gets `runner <case> --corpus <dir>`. A reader that does not check the external end
  of `external_edges` is `n/a` on these cases.
- `error` means the reader crashed. Output that is not JSON, an unknown `verdict`, a non-zero rc, or a timeout also
  becomes `error`. It is a divergence, not an absence of opinion.

## Hygiene

The cases are written here, without copying third-party graphs, and they use synthetic ids (`Q_A`, `EV_A`...), with no
machine paths and no private node ids. This file ships in the release (`spec/release.json`), and the maintainer's
hygiene check fails any private reference in `spec/` and in the release files.
