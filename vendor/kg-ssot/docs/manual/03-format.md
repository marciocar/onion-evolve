# 3. Format reference

**English** | [Português (Brasil)](pt-BR/03-formato.md)

[← Concepts](02-concepts.md) · [Contents](README.md) · [The contract →](04-contract.md)

This page comes from [`spec/kg-contract-v4.schema.json`](../../spec/kg-contract-v4.schema.json) (MUST) and
[`spec/kg-contract-v4.should.schema.json`](../../spec/kg-contract-v4.should.schema.json) (SHOULD). If this page
and the schema disagree, the schema wins.

Conventions: **req.** = required; *date* = a `YYYY-MM-DD` string that exists on the calendar.

## File

- YAML, **a single document**, with a map at the root.
- YAML 1.2 booleans: only `true` and `false` (also as `True`, `TRUE`, `False`, `FALSE`). `yes`, `no`, `on`, and
  `off` are strings.
- Keys are compared in their JSON form: `1` and `"1"` collide (`parse.duplicate-key`).
- `.nan` and `.inf` fail anywhere, because JSON cannot represent them.
- A quoted string over several lines: indent each continuation line deeper than the map or list that holds it.
- Tabs are allowed only inside quotes (but not in the leading whitespace of a continuation line), inside a literal
  block (`|` or `>`), and inside a comment. A tab used as a space (after `:`, at the end of a line, between the date
  and the time) or inside an unquoted string fails (`parse.yaml-error`). Use a space.
- The bare `!` tag (also `!<!>`) fails, and an explicit `!!timestamp` accepts only date-shaped text (`YYYY-M-D`,
  with an optional `H:MM:SS` time, a fraction with at least one digit, and a `Z` or `±H[:MM]` zone up to ±29). The
  shape is checked; the calendar is not. Without a tag, write the date in quotes.
- The JSON profile also applies to `.kg.yaml`, as a warning: an integer outside ±(2^53−1) (`yaml.unsafe-integer`),
  a lone surrogate (`yaml.lone-surrogate`), and more than 128 nested collections (`yaml.depth-over-128`).

### The same model in `.kg.json`

A graph can also come as JSON, in a `.kg.json` file (the extension is case-sensitive), with the same fields and the
same rules. A JSON parser reads it under the contract's JSON profile, and every point of the profile fails:

- RFC 8259 syntax: no comments, trailing commas, single quotes, `NaN`, or `Infinity`. Whitespace is only space, tab,
  LF, and CR, and a leading BOM is accepted and dropped;
- I-JSON (RFC 7493): no lone surrogate, in a key or a value, and every integer-valued number within ±(2^53−1),
  whether written as an integer or as a float (`9007199254740993` and `1e20` fail);
- at most 128 nested collections, counting the root;
- unique keys in each object, compared after escapes (`"label"` and `"\u006cabel"` collide).

Invalid syntax reports `parse.yaml-error`, because the code vocabulary has no JSON-specific code. When the syntax
fails, it decides before any duplicate key. The gate (`kg_gate.py`) and `external_edges` work with `.kg.yaml`
only.

## Top level

| Key | Type | Rule |
|---|---|---|
| `meta` | map | req. |
| `nodes` | list of nodes | req. An empty list is valid but warns (`form.range.top.nodes`) |
| `edges` | list of edges | req. Can be empty |
| `external_edges` | list of external edges | optional (since 4.3) |
| `x_*` | any | free extension |

In the top level, in `meta`, in a node, in an edge, and in an external edge, any other key without `x_` fails
(`form.unknown-key.<scope>.<key>`, or `form.pattern.<scope>.key` when the name is not a slug).

## `meta`

| Key | Type | Rule |
|---|---|---|
| `schema_version` | string | req. Exactly `"1"` |
| `id` | string | req. Not empty |
| `baseline` | *date* | when the graph was first measured |
| `date` | *date* | |
| `review_after` | *date* | when the graph should be reviewed |
| `layer` | `audit` · `domain` | |
| `note` · `purpose` | string | the graph's narrative |
| `title` | string | since v4.11: the human title of the graph. Not empty |
| `slug` | string | since v4.11: the short name. Not empty; SHOULD: lowercase words joined by hyphens (`my-graph`) |
| `x_*` | any | |

## Node

One minimal valid graph per `node_type` is in `spec/examples/<node_type>.kg.yaml`, in the full kg-ssot release and in the repository (the vendor's `gate` profile does not carry them).

| Key | Type | Rule |
|---|---|---|
| `id` | string | req. `^[A-Za-z][A-Za-z0-9_]*$`, unique in the file |
| `node_type` | enum | req. `entity` `claim` `decision` `question` `evidence` `artifact` `state` `event` `rule` `invariant` `policy` |
| `plane` | enum | req. `DEV` · `PROD` |
| `status` | enum | req. `open` `confirmed` `drifted` `unverifiable` `refuted` `superseded` `done` |
| `impact` | integer | req. 1 to 5 |
| `confidence` | number | req. 0 to 1 |
| `label` | string | req. Not empty. SHOULD: up to 280 characters |
| `provenance` | map | **req. when `status: confirmed` or `plane: PROD`, except with `status: unverifiable`**. SHOULD since v4.21 (provenance always): on an `evidence` node in any status except `unverifiable`, and on a `decision` `done`, it warns as `form.required.node.provenance`, the same code at the SHOULD level |
| `trace` | string | where the claim appears (file, path) |
| `verified_at` | *date* | SHOULD on a PROD node |
| `verified_against` | string | SHOULD on a `claim` with `verified_at` |
| `verified_scope` | enum | optional, since v4.5: the reach of `verified_at`. `fato` (fact: what the node states was verified), `mecanismo` (mechanism: only the mechanism, such as code or configuration, was verified; the fact depends on another environment), or `nenhum` (none: verified against the repository on that date, and nothing there supports or refutes the fact). A value outside the enum warns; without `verified_at`, it warns |
| `reverify_every` | duration | optional, since v4.8: how often the verification must be redone, as a date-only ISO 8601 duration (`P3M`, `P1Y`, `P2W`, `P1Y6M`). Off that shape, or zero like `P0D`, it warns. Since v4.9, it no longer warns without `verified_at`: that is a rule that has not had its first verification yet, and `--due` lists it as unstamped. Being due never changes the verdict: `kg_validate.py --due` lists it |
| `reverify_on` | string | optional, since v4.8: the event trigger ("on every configuration change", "on each hire") |
| `retain_for` | duration | optional, since v4.8: how long the evidence must be kept, in the same duration format |
| `valid_from` | partial date | `YYYY`, `YYYY-MM`, or `YYYY-MM-DD` |
| `x_valid_from_status` | string | optional, since v4.28 (SHOULD): the date of the fact declared as absent, `unknown` (the fact has a date nobody knows) or `none` (the fact has no date: a rule, a definition, a policy). Never put the date you read a source in `valid_from`: write `unknown` instead. With `valid_from` as well it warns as `integrity.valid-from-status-conflict`, which `kg_gate.py --touched` fails on a touched node; `none` on an `evidence` warns |
| `source_tier` | integer | 1 to 10: how strong the source is, and 10 is the strongest; 3 or less is weak. A common mistake is to read tier 1 as "primary source": an official vendor table is a high tier (9 or 10), never 1 |
| `source_kind` | string | |
| `owner` | string | the role that answers for the node (`cto`, `engineering`), not a person's name: people change, the role stays |
| `drive_kind` · `evidence_class` | string | |
| `sealed_by` · `sealed_at` | string | who sealed the decision, and when |
| `narrative` | string | the story behind the `label` |
| `layer` | `audit` · `domain` | |
| `x_*` | any | |

### `provenance`

| Key | Type | Rule |
|---|---|---|
| `source` | string | req. Not empty and not a placeholder (`unknown`, `n/a`, `tbd`, `?`...) |
| `locator` | string | req. Not empty |
| `method` | string | req. Not empty. SHOULD: `<class>: <detail>`, with the class one of `measurement`, `reading`, `judges`, `derived`, or `testimony` (since v4.21, the Portuguese aliases `medição`, `leitura`, `juízes`, `derivado`, `testemunho` still pass and warn as `form.deprecated.node.provenance.method`; they stay warnings in v4, since no v5 is planned (decision of 2026-11-28), and the optional `strict-1` profile fails them on a touched node. A value that already fails the form warns only as `form.pattern.node.provenance.method`). Since v4.23, the subagent rule: what a subagent of the session that writes the graph did belongs to the author, with the class of the act (`measurement` if it measured, `reading` if it read, `judges` if it judged with judges, `derived` if it derived), and `testimony` is for the account of an external party (a person, another session, an adopter); see *Who did it: the subagent rule* below |
| `locality` | enum | optional. `repo` `web` `host` `pessoa` (person) `privado` (private); a value outside the enum warns. It describes where the copy you read lives, not how the document is classified |
| `x_*` | any | any other key warns; it does not fail |

`provenance: null` fails. Either the whole object is there, or it is absent.

### Who did it: the subagent rule (v4.23)

The class of `method` says how the author of the graph got to what the node states. A session that writes a graph
often hands part of the work to subagents (a worker that reads a source, a script that measures). Their act is the
author's act: the node takes the class of what was done, not `testimony`. `testimony` is for the account of an
external party, someone outside the session that writes the graph: a person, another session, an adopter. It is
grammar, not a new rule: no verdict changes.

```yaml
# a subagent of this session read the norm and quoted the article: the act is reading
provenance:
  source: "https://example.org/norm-2024.html"
  locator: "art. 12, § 3"
  method: "reading: a subagent of the session read the article and quoted it"
# the owner of the policy said it in a meeting: that is an external party
provenance:
  source: "compliance owner, review meeting of 2026-11-14"
  locator: "minutes, item 4"
  method: "testimony: stated by the compliance owner"
```

## Edge

| Key | Type | Rule |
|---|---|---|
| `from` | id | req. Must exist in the file |
| `to` | id | req. Must exist in the file |
| `edge_type` | enum | req. `SUPPORTS` `REFUTES` `SUPERSEDES` `CAUSES` `DEPENDS_ON` `TRACES_TO` `CONSTRAINS` `HAS_STATE` `TRANSITIONS` `EMITS` `READS` `WRITES` |
| `label` | string | |
| `trigger` | id | the event of a `TRANSITIONS` edge. Must exist in the file |
| `on` | — | **forbidden** (`yaml.forbidden-key-on`): use `trigger` |
| `x_*` | any | |

## External edge

| Key | Type | Rule |
|---|---|---|
| `from` | id or reference | an id in this file, or absent (the whole graph), or the external end |
| `to` | id or reference | req. Exactly one of the two ends is external |
| `edge_type` | enum | req. `SUPERSEDES` `CONSTRAINS` `SUPPORTS` `REFUTES` `TRACES_TO` `DEPENDS_ON` |
| `label` | string | |
| `x_*` | any | |

An external reference is `<path>.kg.yaml#<id>`, or `<path>.kg.json#<id>` since v4.7, with the path relative to the
repository root and written with `/`. Each segment starts with a letter, a digit, or `_`, or, since v4.15, with a dot
followed by one of them (`.github/`, `.config/`). An absolute path, the segments `.` and `..`, `\`, and
`:` fail.

## Canonical `x_` profiles (v4.11 and v4.12)

An `x_` key stays free in the MUST: it never fails. Some `x_` keys repeat across adopters with the same meaning, and
since v4.11 the SHOULD gives each one a shape. The profile is judged only when the key is present, and only warns. A
value outside the profile warns with the path inside it (`form.enum.node.x_term.labels.kind`), and an item of a list
inside the node carries the path too (`form.type.node.x_term.labels.item`). Inside a profile object, another `x_` key
is free, and any other key warns. Enum values are codes, in English, whatever the output language.

| Key | Where | What it is |
|---|---|---|
| `x_term` | node | a term of a domain vocabulary, with its synonyms and the source of each one |
| `x_mirror` | node | a copy of a record kept in another system (a ticket, a task, a card) |
| `x_doc_cycle` | node | the life cycle of an external document the node depends on (a rule, a policy, a contract) |
| `x_questionnaire` | node | the link between the node and the questions of an external questionnaire |
| `x_severity` | node | `critical` · `high` · `medium` · `low` · `info` |
| `x_criterion` | node | one version of a pre-registered criterion (v4.12) |
| `x_measured_under` | node | the criterion versions a result was measured under (v4.12) |
| `x_measurement` | node | a measurement as a dated fact that a refuter can redo: metric, window, source, false-positive sample, and who can contest it (v4.31) |
| `x_decision` | node | a decision of the ledger, on a `decision` node: who decided, the thread it came from, the options left out, and its theme (v4.32) |
| `x_verification` | node | the check of a delivery by an independent path, on an `evidence` node: method, the other path, the external truth and whose it is, the gap found, the verdict, and why it stayed unverifiable (v4.33, v4.34) |
| `x_confidence` | edge | how sure the link is, from 0 to 1 |
| `x_provisional` | edge | `true` when the link still waits for a check |
| `x_classification` | meta | the sensitivity level of the whole graph, one level of the organization's own scheme (v4.20) |
| `x_dispose_by` · `x_dispose_basis` · `x_hold` | meta | the disposal deadline of the whole graph, its basis, and its suspension (v4.23) |
| `x_downgrade` | meta | the trail of the level downgrades of the whole graph: from, to, reason, approver, reference, and date (v4.24) |
| `x_ritual` | node (`rule`, `policy`) | an agent ritual: a recurring obligation that an executor runs and checks, with its calendar (v4.25) |
| `x_processing_purpose` | meta | the purpose of processing of the data the graph holds, as a pointer to a vocabulary with a pinned version (v4.26) |

### `x_term`

The term is a node (an `entity`) with `x_term`. The names follow SKOS: `pref` is the preferred label, and each synonym
is `alt` (an alternative label) or `hidden` (a form you search for but do not show, like a typo or an old column
name). What KG-SSOT adds is the verification per synonym: the source, the version of the document, the date it was
verified, and when to verify it again.

| Key | Type | Rule |
|---|---|---|
| `pref` | string | req. The preferred term |
| `lang` | string | a BCP 47 tag (`pt-BR`, `en`) |
| `definition` | string | |
| `notation` | string | a code that identifies the term (`GTIN`, a catalog number, `O1`) |
| `scheme` | slug | the vocabulary the term belongs to (v4.14): lowercase letters, digits, and hyphens. Without it, the scheme is the graph |
| `labels` | list | the synonyms, each an object with the keys below |

| Key of a synonym | Type | Rule |
|---|---|---|
| `literal` | string | req. The synonym as written |
| `kind` | enum | req. `alt` · `hidden` |
| `source` | string | req. Where the synonym comes from: a URL, a document, a path |
| `locator` | string | where in the source |
| `version` | string | the version of the document (or its hash, when the document has no version) |
| `verified_at` | *date* | when the synonym was verified against the source |
| `reverify_every` | duration | the cadence; it needs `verified_at`, and `--due` lists the synonym when it is due |
| `scope` | map | `level`: `domain` (valid in the whole domain), `case` (valid in one case only, named in `case`), or `condition` (valid only where every condition in `when` holds, v4.27); `jurisdiction`, optional (`BR`, `BR-SP`) |
| `retired` | boolean | `true` for the old name: a retired synonym still resolves, marked as retired. `kg_vocab.py` reads a value that is not a boolean as retired, and so does a `status` other than `current` |
| `lang` | string | when it differs from the term's |

A retired term is the node with `status: superseded` and a `SUPERSEDES` edge from the term that replaces it.

**A short code with a readable name (v4.14).** A code like `O1`, `V3`, or `r16` is fine as long as it has a name. Give
it a term: the code is the `notation`, the name is the `pref`, and the `scheme` says which vocabulary it belongs to, as
`skos:notation`, `skos:prefLabel`, and `skos:inScheme` do in SKOS. The id of the node stays short and stable. The same
code may mean two things in two schemes (the option `O1` of a decision and the wave `O1` of a recovery): outside its own
graph, cite it as `scheme:code`. Within one scheme a code names one concept, so two live terms with the same notation in
the same scheme warn as `integrity.term-notation-duplicate`; the graph's own scheme is named by its `meta.id`, so a
declared scheme with that name is the same scheme. `kg_vocab.py lint` checks the codes written in labels and
narratives against the vocabulary (chapter 5).

`kg_vocab.py` lists the terms, resolves a text to its term, and exports to SKOS-XL and Apache Ossie (chapter 5).

```yaml
  - id: T_EAN
    node_type: entity
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.9
    verified_at: "2026-10-22"
    verified_against: "the data dictionary PDF downloaded on 2026-10-22"
    provenance:
      source: "https://dados.anvisa.gov.br/dados/TA_PRECO_MEDICAMENTO%20-%20Dicionario%20de%20Dados.pdf"
      locator: "items 9, 10 and 11"
      method: "reading: the downloaded PDF, entry by entry"
      locality: web
    label: "EAN code: the 13-digit code that identifies the country, the maker and the product."
    x_term:
      pref: "Código EAN"
      lang: pt-BR
      labels:
        - literal: "GTIN"
          kind: alt
          source: "https://dados.anvisa.gov.br/dados/TA_PRECO_MEDICAMENTO%20-%20Dicionario%20de%20Dados.pdf"
          locator: "items 9, 10 and 11"
          version: "sha256:44e8af589f6a0860"
          verified_at: "2026-10-22"
          reverify_every: P6M
          scope: {level: domain, jurisdiction: BR}
        - literal: "CO_EAN"
          kind: hidden
          source: "https://dados.anvisa.gov.br/dados/TA_PRECO_MEDICAMENTO%20-%20Dicionario%20de%20Dados.pdf"
          locator: "De/Para table: CO_EAN (previous) to EAN 1 (current)"
          retired: true
```

The whole example, from the open data dictionary of the Brazilian drug price regulator, is in
[`spec/vocab-examples/cmed-dictionary.kg.yaml`](../../spec/vocab-examples/cmed-dictionary.kg.yaml).

A term in force is `confirmed` with the `provenance` of the source it was adopted from, like any other fact. Leave it
`open` only while the definition is still being negotiated: `kg_vocab.py` resolves an open term the same way, but the
queue of open nodes (`kg_query --open`) would list a settled definition as pending work.

**A synonym that holds only under a condition (v4.27, SHOULD).** Some synonyms are right only when another field of
the data says so: `desp.` means `Despacho` in a document whose type is a dispatch, and nowhere else. Give the synonym
`scope.level: condition` and a `when`, a list that is not empty of conditions `{field, equals}`, which must all hold
(AND). `field` is the name of a field in your data, in the form of the contract keys (`tipo_doc`, `CO_EAN`); `equals` is
text that is not empty, compared exactly, without the folding of literals, so quote a number (`equals: "26"`; without
quotes it is a number in YAML and warns as `form.type`). For OR, write two synonyms with the same literal, one per
condition. No standard read for this profile puts a structured condition on a label: this is an extension of
KG-SSOT, in the shape of the `dependsOn` set of a FHIR ConceptMap.

The **issuing body** is a condition with a conventional name, `{field: issuer, equals: <body>}`, not a key of its own:
the jargon of one body resolves only in the documents it issued. The hierarchical level of the body stays in your own
vocabulary of bodies (the `equals` can be the `pref` of an `x_term` node of another scheme).

```yaml
    x_term:
      pref: "Despacho"
      labels:
        - literal: "desp."
          kind: alt
          source: "the synonym table of the case"
          scope:
            level: condition
            when:
              - {field: tipo_doc, equals: despacho}
        - literal: "ato"
          kind: alt
          source: "the synonym table of the case"
          scope:
            level: condition
            when:
              - {field: issuer, equals: "Municipal Secretariat of Health"}
              - {field: tipo_doc, equals: portaria}
```

`kg_vocab.py lookup` resolves a conditional synonym only with the context that makes every condition true, given as
`--when field=value` (repeatable); without it, the synonym does not resolve. A `when` with `level` `domain` or `case`
warns as `form.misplaced.node.x_term.labels.scope.when`, and the reader treats that synonym as conditional, so a `when`
added without changing the `level` never holds in the whole domain. A `case` next to the `when` restricts too: the
synonym needs that `--case` and every condition. The same `field` twice in one `when` warns as
`integrity.term-condition-field-duplicate`. A reader from before v4.27 reads `condition` as an unknown level, which
never resolves, so it fails closed; it still applies a `when` written under `level: domain` everywhere, which is why
that form warns. A refusal (a term known to be outside the vocabulary) is not part of the profile yet.

### `x_mirror`, `x_doc_cycle` and `x_questionnaire`

| Profile | Required | Optional |
|---|---|---|
| `x_mirror` | `system`, `ref`, `state` (the status as copied), `synced_at` (*date*) | `url`, `resync_every` (duration) |
| `x_doc_cycle` | `issuer`, `state`: `draft` `enacted` (published, in force from a future `effective_from`) `in_force` `suspended` `revoked` `expired` `superseded` | `ref`, `version`, `effective_from`, `effective_to`, `updated_at`, `checked_at` (*dates*), `recheck_every` (duration, needs `checked_at`) |
| `x_questionnaire` | `name`, `questions` (a list that is not empty) | `answer_draft`, `verdict`: `meets` `partial` `does_not_meet` `not_applicable` `unknown`, `answered_at` (*date*), `role`: `item` `evidence_request` `evidence_requirement` (v4.13) |

A mirror goes stale without warning: `synced_at` plus `resync_every` puts it in the due report, and so does
`checked_at` plus `recheck_every` for a document.

`x_questionnaire.role` tells a questionnaire item from the evidence around it. `item`, the default, is the question
node or the answer to it; `evidence_request` is a request to a person for evidence, and `evidence_requirement` says what
evidence an item requires. The `questions` of both are the items they serve. Without the field, only an id prefix
tells them apart, and a prefix is one adopter's convention, not part of the contract. The audit package
(`kg_audit.py`, chapter 5) reads it.

### `x_criterion` and `x_measured_under` (v4.12)

A criterion fixed before the data is a pre-registration, as in
[OSF Preregistration](https://www.cos.io/initiatives/prereg) and in the versioned amendments of a clinical trial
registry. Changing it after seeing the data is an amendment with a date and a reason, never a rewrite. Each version is
a node, and the result cites the node of the version it was measured under, with that version's `sha256`. An old
result stays tied to the old version, so the old verdict never changes in silence.

| Profile | Required | Optional |
|---|---|---|
| `x_criterion` | `id` (stable across versions), `version` (text or integer), `registered_at` (a date, or an RFC 3339 date-time with a time zone), `sha256` (64 lowercase hex), and either `ref` or `text` | `amends` (the id of the node of the previous version; needs `reason`), `reason`, `round` (text: the round that motivated the amendment) |
| `x_measured_under` | `measured_at` (a date or a date-time), `criteria` (a list of `{criterion, sha256}` that is not empty) | `subject` (a free map: scenario, replica, target), `verdict`, `round` (text) |

`criterion` is the id of a node of the same graph with `x_criterion`, or `<path>#<id>` for a criterion in another
graph. `ref` is a path from the repository root, optionally with a fragment (`#/criteria/0` or the `id` of a list
item); `text` is the criterion itself. The amendment also gets a `SUPERSEDES` edge to the previous version.

```yaml
  - id: C_A7_V2
    node_type: claim
    plane: DEV
    status: open
    impact: 3
    confidence: 0.8
    label: "Criterion A7, version 2: passes with 8 of 10 replicas."
    x_criterion:
      id: A7
      version: 2
      registered_at: "2026-10-22T10:00:00-03:00"
      sha256: "7fb806ea1c06b6816ad43681d179143472b3c2a48b69f422c05b08339b48305a"
      text: "Passes with 8 of 10 replicas."
      amends: C_A7_V1
      reason: "Replica 3 showed that the limit was wrong."
      round: r3
  - id: E_A7_R4
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.8
    label: "Round r4 passes criterion A7 with 9 of 10 replicas."
    x_measured_under:
      measured_at: "2026-10-23T09:00:00Z"
      round: r4
      criteria:
        - criterion: C_A7_V2
          sha256: "7fb806ea1c06b6816ad43681d179143472b3c2a48b69f422c05b08339b48305a"
      verdict: passes
```

The reader compares dates and rounds without computing a hash. Both with a time compare as instants in UTC; both only
dates compare by the written day, which assumes both were written in the same time zone, and the same day cannot
tell the order; with one only a date, whose time zone is
unknown, the other counts by its day in UTC, and a gap of up to one day cannot tell the order either. Only the same
`round` decides (the round that motivated the amendment): rounds are labels, not an order. A date on a day that does
not exist (February 30) is not compared. The `sha256` against the text or the file, and a
citation of another graph, are checked by `kg_criterion.py` (chapter 5).

### `x_measurement` (v4.31)

A measurement that only an agent reports is a claim about a run nobody else can see. `x_measurement` turns it into a
dated fact that a refuter can redo: what was measured, over which window, by running what, how many false positives a
sample found, and which role can contest it. The rule it was measured under does not move: it is the
`x_measured_under` of the same node, which cites the `x_criterion` version (v4.12).

| Key | Rule |
|---|---|
| `metric` | req. A map: `name` (req., text that is not empty), `unit` (text that is not empty) |
| `window` | req. A map: `from` and `to` (both req.), each a date or an RFC 3339 date-time with a time zone, the form of `x_criterion.registered_at` |
| `source` | req. Text that is not empty: the command or the file the refuter runs again |
| `fp_sample` | A map: `n` (an integer from 1), `false_positives` (an integer from 0), and `method` (text that is not empty), all three required when the sample is there |
| `contestable_by` | req. Text that is not empty: the role that can contest the measurement, never a person |

```yaml
  - id: E_GATE_ADHERENCE_1130
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.8
    label: "92% of the November PRs ran the gate before the merge."
    provenance:
      source: "ops/measure-adherence.sh"
      locator: "receipt:core/session-1204/adherence.json"
      method: "measurement: the adherence script over the November PRs"
      scheme: receipt
    x_measured_under:
      measured_at: "2026-12-01"
      criteria:
        - criterion: C_ADHERENCE_V1
          sha256: "7fb806ea1c06b6816ad43681d179143472b3c2a48b69f422c05b08339b48305a"
    x_measurement:
      metric: {name: "PRs that ran the gate before the merge", unit: "fraction of PRs"}
      window: {from: "2026-11-01", to: "2026-11-30"}
      source: "bash ops/measure-adherence.sh --from 2026-11-01 --to 2026-11-30"
      fp_sample: {n: 20, false_positives: 1, method: "blind reading of 20 PRs drawn at random"}
      contestable_by: "pipeline refuter"
```

Out of form, a key warns as `form.<type>.node.x_measurement.<field>`, like the other node profiles; in `meta`,
`x_measurement` is not judged, as with `x_criterion` and `x_measured_under`. The reader adds three warnings:
`integrity.measurement-without-rule` (no `x_measured_under` with at least one criterion: a measurement with no rule
cited), `integrity.measurement-window-inverted` (`window.from` after `window.to`) and
`integrity.measurement-fp-exceeds-sample` (more false positives than items in the sample). The window compares like
the criterion dates above: two date-times as instants in UTC, two dates by the written day (the same day is a
one-day window, not an inverted one), and with only one date, whose time zone is unknown, a gap of up to one day is
doubt, and doubt is not reported. A day that does not exist is not compared. The rule a citation points to is checked
by the criterion warnings; this one only asks that a citation exists.

### `x_decision` (v4.32)

A decision ledger records each decision of the day as a dated node, in one graph per month per repository. What breaks
a ledger is a rule that changes three times in three days with nothing in the graph saying which decision replaced
which. `x_decision` gives each decision a stable `theme`, so the reader can see two closed decisions about the same
rule, plus who decided, where it came from and what was left out. It goes on a `decision` node.

| Key | Rule |
|---|---|
| `decided_by` | req. Text that is not empty: the role or the person with the authority to decide |
| `source_url` | req. Text that is not empty: the thread the decision came from (a chat link, a PR, the minutes). The URL form is not judged |
| `rejected` | req. A list of texts that are not empty, one option left out per item. It can be empty |
| `theme` | req. A slug (lowercase letters, digits and hyphens, like `meta.slug`): the stable name of the rule that the decisions of the ledger change over time |

In text that must not be empty, whitespace alone, Unicode included, counts as empty, as in v4.23.

```yaml
  - id: D_AUTH_TOKEN_TTL_1202
    node_type: decision
    plane: DEV
    status: done
    impact: 3
    confidence: 0.8
    verified_at: "2026-12-02"
    label: "The access token of acme-pipeline expires in 15 minutes."
    narrative: "Decided in the thread of the day, after the token leak review."
    provenance:
      source: "https://chat.example.com/acme-pipeline/threads/1202"
      locator: "the message that closed the decision"
      method: "testimony: the tech lead decided in the thread"
    x_decision:
      decided_by: "tech lead of acme-pipeline"
      source_url: "https://chat.example.com/acme-pipeline/threads/1202"
      rejected:
        - "keep the 1-hour token"
        - "a token with no expiry"
      theme: auth-token-ttl
```

There is no field for what a decision replaces: the replacement is the edge `newer SUPERSEDES older`, and the older
decision goes to `superseded`. Out of form, a key warns as `form.<type>.node.x_decision.<field>` (an item of the list
as `form.<type>.node.x_decision.rejected.item`), and another key without `x_` inside the profile as
`form.unknown-key`. On a node that is not a `decision`, `x_decision` warns as `form.misplaced.node.x_decision`, like
`x_ritual` (v4.25); in `meta` it is not judged, like the other node profiles.

The reader adds one warning, `integrity.decision-theme-without-supersedes`: two `decision` nodes with status `done` in
the same graph share the same `theme` (compared exactly, and only a theme in slug form) and no path of `SUPERSEDES`
edges links one to the other, in either direction. The path counts only the `edges` list and is transitive: `A
SUPERSEDES B` and `B SUPERSEDES C` cover the pair A and C. Two edges into the same node (`B SUPERSEDES A` and `C
SUPERSEDES A`) do not cover B and C: both replaced A, and neither replaced the other. A `superseded` or `refuted`
decision, or one that is not `done`, is left out. One warning per pair, placed on the newer node: the one with the
later `verified_at` when the order is certain (the time-zone rule of the criterion dates above), and otherwise the one
declared later in `nodes`. Three closed decisions of the same theme with no edge give three pairs and three warnings.
Declared limits: an edge in `external_edges` does not count, and the reader reads one file, so the same theme in the
graphs of two months is not compared.

### `x_verification` (v4.33)

A number derived from a query over a data set can be wrong in a way that only another path shows: an item left out, a
duplicate across tenants, the wrong period. `x_verification` records the check of a delivery by an independent path,
as a node, so the graph shows which check ran, what it was reconciled against and what it found. It goes on an
`evidence` node: the check is a fact observed by another path. The delivery it checks is another node (usually a
`claim`), linked by an edge that leaves the verification.

| Key | Rule |
|---|---|
| `method` | req. Text that is not empty: how the check was made |
| `independent_path` | req. Text that is not empty: the other path, such as another query, another source, or a clean-context verifier that gets only the question and the access, never the answer it checks |
| `verdict` | req. `confirmed`, `diverged` or `unverifiable` |
| `external_truth` | Text that is not empty: what the delivery was reconciled against, such as an invoice, a bank statement, the report of the source system (which is `organization`, not external), a known total or a sample checked by hand. Absent when there is none |
| `external_relation` | `third_party`, `organization` or `self`: whose the external truth is (v4.34). `third_party` is a party outside the organization, such as the supplier's invoice or the bank statement. `organization` is internal to the organization: the report of its own source system is independent of the query path, but it is not external. `self` comes from the author of the delivery. Required when `external_truth` is given (v4.36) |
| `unresolved_reason` | Text that is not empty: why the check stayed `unverifiable`, such as a cut-off, timing or scope gap not yet reconciled, a source that is not reachable or does not know the subject, or a doubtful channel (v4.34). Required when `external_truth` is given and the verdict is `unverifiable` |
| `divergence` | Text that is not empty: the gap found between the delivery and the independent path, with the number and the unit inside the text. Required when the verdict is `diverged` |

In text that must not be empty, whitespace alone, Unicode included, counts as empty, as in v4.23. Since v4.34,
`external_truth` with the verdict `unverifiable` and no `unresolved_reason` warns as
`form.required.node.x_verification.unresolved_reason`. An external truth at hand does not decide the verdict: a gap
has to be investigated before it refutes, and the check that did not settle says why. Until v4.33, `external_truth`
with `unverifiable` warned as `form.exclusive.node.x_verification`; that code is gone.

**When an external truth refutes on its own (v4.34).** The rule draws on the international standards on auditing for
audit evidence and external confirmations (ISA 500 and ISA 505). An external truth refutes the delivery by itself,
with the verdict `diverged` and the `REFUTES` edge, only when three conditions hold together:

1. the source is `third_party` and knows the subject;
2. no path of your own contradicts it;
3. the gap was investigated and is not explained by cut-off, timing or scope, and `divergence` records that.

When the refutation stands only on the external truth and these conditions do not hold, it does not refute. A
source of the `organization`, or a third party that does not know the subject well, only lowers the `confidence`. A
gap not yet reconciled, a source that is not reachable or a doubtful channel leaves the verdict `unverifiable`, with
`unresolved_reason`. A refutation that stands on something else, such as the check by the independent path, can still
be `diverged`: `divergence` says what it stands on, and the verdict stays.

The edge goes from the verification to the delivery, with the types the contract already has: `SUPPORTS` when the
verdict is `confirmed`, `REFUTES` when it is `diverged`, and `TRACES_TO` when it is `unverifiable`. There is no field
for the delivery. The later correction is a new delivery with `SUPERSEDES` to the wrong one, which goes to
`superseded`; until then, when the delivery is in the same graph, the `REFUTES` keeps `integrity.refutes-unreconciled`
on it. With the delivery in another graph (the `REFUTES` in `external_edges`), nothing asks for the correction: the
graph of the verification cannot see a `SUPERSEDES` in the other graph, as with any external `REFUTES`. The example
shows the whole chain, in one graph:

```yaml
  - id: C_MESSAGING_COST_1204
    node_type: claim
    plane: DEV
    status: superseded
    impact: 3
    confidence: 0.8
    label: "The monthly messaging cost of acme-pipeline in November is 4,200 units."
  - id: C_MESSAGING_COST_1205
    node_type: claim
    plane: DEV
    status: open
    impact: 3
    confidence: 0.8
    label: "The monthly messaging cost of acme-pipeline in November is 7,100 units, with the missing item."
  - id: E_COST_CHECK_1204
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.8
    label: "An independent check of the November messaging cost."
    provenance:
      source: "reports/cost-2026-11.csv"
      locator: "the total row"
      method: "measurement: the query of the clean-context verifier"
    x_verification:
      method: "another query on the same database, written from the question alone"
      independent_path: "a clean-context verifier that got only the question and read access"
      external_truth: "the supplier's November invoice"
      external_relation: third_party
      divergence: "the total differs by 2,900 units: the largest cost item was left out; same month and scope"
      verdict: diverged
edges:
  - from: E_COST_CHECK_1204
    to: C_MESSAGING_COST_1204
    edge_type: REFUTES
  - from: C_MESSAGING_COST_1205
    to: C_MESSAGING_COST_1204
    edge_type: SUPERSEDES
```

Out of form, a key warns as `form.<type>.node.x_verification.<field>`, and another key without `x_` inside the profile
as `form.unknown-key`. On a node that is not an `evidence`, `x_verification` warns as
`form.misplaced.node.x_verification`, like `x_decision` (v4.32); in `meta` it is not judged.

The reader adds two warnings, on a live `evidence` (neither `superseded` nor `refuted`) with `x_verification`,
counting the edges that leave it in `edges` and in `external_edges` (the target is not looked up: a delivery in
another graph counts): `integrity.verification-without-delivery`, when no `SUPPORTS`, `REFUTES` or `TRACES_TO` leaves
it, and `integrity.verification-verdict-edge-mismatch`, when the edge contradicts the verdict (`confirmed` with a
`REFUTES`, `diverged` without a `REFUTES` or with a `SUPPORTS`, `unverifiable` with a `SUPPORTS` or a `REFUTES`). An
extra `TRACES_TO`, to the rule or to a measurement, does not contradict. One warning per node.

Since v4.34, a third warning looks only at the node, not at its edges:
`integrity.verification-diverged-without-third-party`, on a live `evidence` whose verdict is `diverged`, with a
non-empty `external_truth` and `external_relation` `self` or `organization`. Such a source does not refute on its own.
If the refutation stands on something else, such as the independent path, `divergence` says so and the verdict stays.
If it stands only on that source, lower the confidence or investigate the gap before refuting. Without a valid
`external_truth`, `external_relation` describes nothing and is not compared. Without `external_relation`, this integrity warning does not fire; since v4.36, the form asks for the key whenever `external_truth` is given, as `form.required.node.x_verification.external_relation`. A value outside the enum already warns in the
profile, as `form.enum.node.x_verification.external_relation`, and is not compared.

The verification of a measurement (`x_measurement`, v4.31) is the same node, with the edge to the measurement node:
the refuter named in `contestable_by` runs the `source` again and records the result as an `evidence` with
`x_verification` that `SUPPORTS` or `REFUTES` the measurement. The rule the measurement was taken under stays in its
`x_measured_under`.

### `x_classification` (v4.20)

`meta.x_classification` marks how sensitive the whole graph is: one level, written as a slug (lowercase letters,
digits, and hyphens), such as `confidential`. The contract fixes only the shape. The levels and their order belong to
the organization and live in the policy of the server that serves the graph, never in the graph: in the `kg-mcp`, the
`levels` of the area policy (chapter 5). A level outside the shape warns as `form.pattern.meta.x_classification`, and a
value that is not text as `form.type.meta.x_classification`.

```yaml
meta:
  id: payroll-2026
  x_classification: confidential
```

The unit is the graph. A node more sensitive than the rest of its graph goes to a graph of its own, with the level in
that graph's `meta`. So `x_classification` on a node is not a profile, and it warns as
`form.misplaced.node.x_classification`, whatever its value. On an edge, it is a free `x_` key.

The label is a marking that the server's policy enforces when it reads, not access control node by node: a reader
that ignores the policy sees the graph like any other. Moving a node to another file does not take it out of the git
history, where the old version still holds it.

As an example of mapping, not as the standard: the TLP 2.0 of FIRST names audiences (`clear`, `green`, `amber`,
`amber-strict`, `red`) for sharing between organizations, and states that it is not a formal classification scheme. An
organization that uses it writes those names as its `levels`, in that order.

### `x_dispose_by`, `x_dispose_basis` and `x_hold` (v4.23)

The disposal deadline of the whole graph. `x_dispose_by` is the calendar date, `YYYY-MM-DD` and in quotes, by which the
graph is to be disposed of: a maximum, named as an action, because *retain* means a minimum keep (as in the node's
`retain_for`). `x_dispose_basis` is the basis of the deadline, in text that is not empty: the law, the contract, or the
decision. `x_hold` suspends the disposal: a map with `reason` (text that is not empty) and `until` (the date when the
suspension lapses, because a hold that never ends is a deadline that never comes). Another key inside `x_hold` is free.

```yaml
meta:
  id: client-onboarding-2026
  x_classification: confidential
  x_dispose_by: "2031-12-31"
  x_dispose_basis: "service contract, clause 9: delete the client's data five years after the end"
  x_hold:
    reason: "preservation request in case 123"
    until: "2032-06-30"
```

The contract judges only the form, and only when the key is present: a date outside `YYYY-MM-DD` or off the calendar
warns as `form.pattern.meta.x_dispose_by`, a number as `form.type.meta.x_dispose_by`, an empty basis (or one of whitespace only, Unicode
spaces such as NBSP and the ideographic space included) as `form.pattern.meta.x_dispose_basis`, and a hold without `until` as `form.required.meta.x_hold.until`. Each key is
judged on its own. A date that has already passed is valid. The date coming due never enters the verdict, so the same
commit cannot pass one day and fail the next: `kg_validate.py --due` lists it (chapter 5). The unit is the graph: on a
node, the three keys warn as `form.misplaced.node.<key>`, as `x_classification` does. A node that must go earlier than
the rest goes to a graph of its own.

With `x_dispose_by` in the graph, a node's `retain_for` is a conflict that the owner decides: `retain_for` does not say
from when it counts, so `--due` lists every node with it as `dispose_conflict` and never computes which one prevails.

#### The disposal procedure

1. **The date opens the procedure; no tool deletes.** `kg_validate.py --due` lists the graph as `DISPOSAL DUE` on the
   date and after. The owner of the graph decides: dispose of it, renew the deadline with a new basis, or hold it.
2. **The hold comes first.** A graph with an `x_hold` whose `until` has not passed is listed as `DISPOSAL HELD` and
   waits. When `until` passes, the hold lapses, and the graph is due again (`hold_expired_on` in the JSON). A hold whose `until`
   cannot be read does not suspend either, and the entry says so (`hold_unreadable`); a deadline that is not a date shows
   up as `DISPOSAL UNREADABLE`, because a deadline that is never measured is a deadline that never comes.
3. **The disposal is a commit.** Remove the file, and every copy of it in the repository (an exported `.kg.json`, a
   projection, an index), in one reviewed change.
4. **The record is aggregate.** Record the disposal as one aggregate entry, as the disposal term of archival practice
   does: how many graphs, the dates of the oldest and the newest, the basis, who decided, and the date. Never a list of
   the disposed graphs or nodes in the repository: the ids of this format are descriptive (`D_HIRE_ANA_SILVA`), and the
   list would keep the name that was erased.
5. **The git history keeps what left the tree.** Removing the file takes it out of the next commits, not out of the
   history, where the old versions still hold it. Rewriting the history (`git filter-repo`, for example) changes this
   repository only: it does not reach clones, forks, mirrors, and caches that already have the old commits. The deadline
   does not replace the first decision: data that must disappear for good is better kept out of a shared repository from
   the start.

### `x_downgrade` (v4.24)

The trail of the level downgrades of the whole graph. Lowering `x_classification` is an act with a reason, a second
person, and a record, not a silent edit of the label (the market practice: a sensitivity label lowered with a
justification, a blocked push bypassed with a reason and an approval). `x_downgrade` is a list, from the oldest entry
to the newest, one entry for each downgrade:

```yaml
meta:
  id: payroll-2026
  x_classification: internal
  x_downgrade:
    - from: restricted
      to: internal
      reason: "the 2026 payroll was published in the annual report"
      approved_by: "dpo@example.org"
      ref: "https://example.org/acme/kg/pull/42"
      date: "2026-11-16"
```

| Key | Form |
|---|---|
| `from` · `to` | the level before and the level after, in the slug form of `x_classification` |
| `reason` | why, in text that is not empty (whitespace only, Unicode spaces included, counts as empty) |
| `approved_by` | who approved, in text that is not empty; write the e-mail, which the gate compares with the commit author |
| `ref` | the reference of the approval (the pull request, the ticket, the minutes), in text that is not empty |
| `date` | the date of the approval, `YYYY-MM-DD` on the calendar, in quotes |

Another key inside an entry is free. A list, and not a map, because a graph can be lowered more than once, and the
earlier entry is the trail: replacing a map would erase the earlier downgrade from the file. The trail only grows:
an entry already there is not deleted or edited, and the next one is appended after it.

The contract judges only the form, and only when the key is present: a value that is not a list warns as
`form.type.meta.x_downgrade`, an empty list as `form.range.meta.x_downgrade`, an entry that is not a map as
`form.type.meta.x_downgrade.item`, a missing key as `form.required.meta.x_downgrade.<key>` (for example
`form.required.meta.x_downgrade.approved_by`), and a value out of form as `form.pattern.meta.x_downgrade.<key>` or
`form.type.meta.x_downgrade.<key>`. Each entry of the trail is judged. On a node, `x_downgrade` is not a profile and
warns as `form.misplaced.node.x_downgrade`; on an edge, it is a free `x_` key.

The contract does not say when an entry is required: a drop of the level is seen only between two versions of the
graph, and in the order of the levels, which belongs to the organization's policy and not to the graph. That is the job
of `kg_gate.py --classification-downgrade` (chapter 5), which compares each graph with the base and asks that the last
entry record this drop, be appended after the trail of the base, which stays as it was, and name an approver who did
not change the level.

### `x_processing_purpose` (v4.26)

The purpose of processing of the data the graph holds, as a pointer to a vocabulary with a pinned version. The
contract carries no catalog of purposes: it judges only the form of the pointer, and the meaning stays in the
vocabulary, either an external one, such as the DPV (Data Privacy Vocabulary) of the W3C privacy community group, or
the adopter's own. It is a list, one item for each purpose:

```yaml
meta:
  purpose: "the purpose of this graph"          # another key: the purpose of the GRAPH
  x_processing_purpose:                         # the purpose of PROCESSING the data the graph holds
    - ref: "https://w3id.org/dpv#ServiceProvision"
      scheme: dpv
      release: "https://w3id.org/dpv/2.0"
    - ref: "docs/vocab/purposes.kg.yaml#T_PURPOSE_CUSTOMER_SUPPORT"
      scheme: acme
      label: "customer support"
```

| Key | Form |
|---|---|
| `ref` | required: an absolute `https://` IRI in a simple form (`https://` followed by text with no whitespace), for an external vocabulary, or the `<path>.kg.yaml#<id>` form of `externalRef`, for an `x_term` node of your own vocabulary in the same repository |
| `scheme` | required: the slug of the vocabulary (lowercase, digits, and hyphen), as in `x_term.scheme`; it takes no dot, so it carries no version |
| `release` | the `https://` IRI of the dated release of the vocabulary; required when `ref` is an IRI, because the namespace of a vocabulary such as the DPV does not change between versions, and the release is what pins one |
| `label` | optional: the human text of the purpose, not empty; never personal data or a client's name, because it goes to git |

A vocabulary of purposes shared by several repositories goes by the IRI form: the local form is valid only in the same
repository, like `externalRef`. Another key without `x_` inside an item warns as `form.unknown-key`. The long name
avoids the clash with `meta.purpose` (the purpose of the graph) and with `x_ritual.purpose` (the purpose of the
ritual).

The contract judges only the form, and only when the key is present: a value that is not a list warns as
`form.type.meta.x_processing_purpose`, an empty list as `form.range.meta.x_processing_purpose`, an item that is not a
map as `form.type.meta.x_processing_purpose.item`, a missing key as `form.required.meta.x_processing_purpose.<key>`
(for example `form.required.meta.x_processing_purpose.release` on an IRI without a release), and a value out of form as
`form.pattern.meta.x_processing_purpose.<key>` or `form.type.meta.x_processing_purpose.<key>`. Only the form of a local
`ref` is judged: whether the file and the node exist, and whether the node has `x_term`, is not checked. Nor is the IRI
validated: the host, a backslash, or a control character pass the simple form, and a `label` of invisible characters
(U+200B, U+0085) passes as text, as in the other profiles. A repeated item does not warn. On a node,
`x_processing_purpose` is not a profile and warns as `form.misplaced.node.x_processing_purpose`; on an edge, it is a
free `x_` key. A graph without the key sees nothing new.

### `x_ritual` (v4.25)

An agent ritual is a recurring obligation that an executor runs and checks: every working day at 08:00, each person gets
the briefing; at each new hire, the agent checks access and an owner. The ritual is a profile on a node type that
already exists, `rule` (a business rule) or `policy` (a policy that governs rules), never a node type of its own. The
definition and each run are separate objects, as a CronJob and its Jobs: the node with `x_ritual` is the definition,
and a run that matters becomes an `evidence` node with a `TRACES_TO` edge to the ritual.

```yaml
- id: R_MORNING_BRIEFING
  node_type: rule
  plane: DEV
  status: open
  impact: 3
  confidence: 0.9
  label: "Every working day at 08:00 (America/Sao_Paulo), each person gets the briefing by direct message."
  owner: ops-lead
  reverify_every: P3D
  x_ritual:
    purpose: "no open item, late card or agent promise goes a day without its owner seeing it"
    kind: deterministic
    autonomy: notify
    emits: com.example.ritual.briefing.completed
    sources:
      - channel: linear
      - channel: slack
        ref: "mentions and open threads of the day before"
    delivery:
      - channel: slack
        to: "direct message to each person"
    promote: on_failure
    calendar:
      rrule: "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;BYHOUR=8;BYMINUTE=0;BYSECOND=0"
      dtstart: "20261116T080000"
      tz: America/Sao_Paulo
```

The cadence the contract judges is the one the node already has: `reverify_every` is the longest gap between two runs (`P3D` for a ritual from Monday to Friday, from Friday to Monday),
which `kg_validate.py --due` already reports, and `reverify_on` is the triggering event (the CloudEvents `type`).
`owner` is the role that approves a change to the ritual. `verified_at` and `verified_against` move with each run that
passes: the date of the run and the run it cites.

| Key | Required | Form |
|---|---|---|
| `purpose` | yes | what the ritual protects, in text that is not empty; the `label` says what it does |
| `kind` | yes | `deterministic` (a script measures) or `judgment` (the agent reads and assesses) |
| `autonomy` | yes | `notify` (only measures and warns) or `act` (acts when the action is safe) |
| `emits` | yes | the CloudEvents `type` each run emits, with a reverse-DNS prefix (`com.example.ritual.briefing.completed`) |
| `sources` | no | a list that is not empty of `{channel, ref}`: `channel` a slug, `ref` text |
| `delivery` | no | a list that is not empty of `{channel, to}`: `channel` a slug, `to` text (the role or the destination) |
| `promote` | no | which run becomes a node: `on_failure` (the default), `on_change`, or `every_run` |
| `calendar` | no | `{rrule, dtstart, tz}`, the RFC 5545 recurrence |

The channels have no list of values: they belong to the organization, and adding one does not change the contract.
Another `x_` key inside the profile, the calendar, or an entry is free; any other key warns as `form.unknown-key`. There
is no nested `status`: the result of a run lives in the `evidence` node.

With `x_ritual`, a node without `owner` warns as `form.required.node.owner`, and a node with neither `reverify_every`
nor `reverify_on` warns as `form.required.node.x_ritual.cadence` (`cadence` is a name for the rule, not a key): the
calendar alone is not enough, because it is not judged yet. On another node type, the profile warns as
`form.misplaced.node.x_ritual`; on an edge, it is a free `x_` key. A key out of form warns with its path, such as
`form.enum.node.x_ritual.kind` or `form.pattern.node.x_ritual.sources.channel`.

**The calendar.** `rrule` is the value of an RFC 5545 RRULE, without the `RRULE:` prefix, `dtstart` is its first
instance, and `tz` is the IANA time zone, so the two lines go to iCalendar as they are:

```text
DTSTART;TZID=America/Sao_Paulo:20261116T080000
RRULE:FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;BYHOUR=8;BYMINUTE=0;BYSECOND=0
```

The profile accepts a strict subset of the RFC, never a superset, so everything that passes is valid RFC 5545:

- `rrule` in uppercase, `FREQ` first and once, each other part `NAME=VALUE` with one of the 14 names of the grammar
  and no part repeated, never `COUNT` with `UNTIL`, `COUNT` and `INTERVAL` positive, the values in the ranges of the
  grammar, and the rules between parts of the RFC prose: a numbered `BYDAY` only in `MONTHLY` or `YEARLY` (and not
  with `BYWEEKNO`), `BYMONTHDAY` not in `WEEKLY`, `BYYEARDAY` not in `DAILY`, `WEEKLY`, or `MONTHLY`, `BYWEEKNO` only
  in `YEARLY`, `BYSETPOS` only with another `BYxxx` part. `UNTIL` is a date-time, in UTC when `dtstart` is in UTC or
  has a `tz`, and local when `dtstart` floats. Every rule warns as `form.pattern.node.x_ritual.calendar.rrule`.
- `dtstart` is a date-time in the basic form of RFC 5545 (`20261116T080000`, on the calendar, from year 0001: the
  year 0000, which the RFC grammar allows, warns, as in every date of the contract), not the extended form of RFC 3339: local with `tz`, or in UTC (`20261116T110000Z`) without it. Out of form it warns as
  `form.pattern.node.x_ritual.calendar.dtstart`; `tz` with a UTC time, as `form.exclusive.node.x_ritual.calendar`; a
  local time without `tz`, which would float with the machine that reads it, as
  `form.required.node.x_ritual.calendar.tz`.
- `tz` has the form of a name in the IANA time zone database (`America/Sao_Paulo`, `Etc/UTC`): parts of 1 to 14
  ASCII letters, digits, `.`, `-`, `_`, or `+`, separated by `/`, each starting with a letter or `_` (as every name in
  the database does, which also rules out `-`, `.`, `..`, and an offset such as `+0300`), and never `Etc/Unknown`. Out
  of form it warns as `form.pattern.node.x_ritual.calendar.tz`. Whether the name exists in the database is not judged:
  it depends on the machine (Windows has no database, and the system one changes version), and the same commit would
  pass in one place and fail in another. So a name with the right form that is not in the database, such as `UTC-3`,
  `GMT+3`, or `EST5`, passes.

The calendar is judged only by its form. The contract does not expand the occurrences, compute the next run, check that
`dtstart` is in step with the rule, or read `RDATE`, `EXDATE`, or the RFC 7529 extensions (`RSCALE`, `SKIP`): the next
run is derived by whoever shows it, never written into the graph. The patterns in the schema are generated from a table
of the grammar, with no lookahead, so every reader that passes the suite reads them the same way.

**A run.** The executor emits one CloudEvents per run, with the `type` of `emits` and the `subject` set to the ritual
(`<meta.id>#<node id>`), the shape of "Recording an external event" below. Not every run becomes a node: `promote`
says which one does. A promoted run is an `evidence` node with `x_event`, its `x_outcome` (`pass`, `fail`, or `error`,
recommended and not judged), and a `TRACES_TO` edge to the ritual. Do not record a failed run with `REFUTES` on the
ritual: a day's failure says the obligation was not met that day, not that the rule is false.

**The rhythm report.** `kg_validate.py --rituals` (chapter 5, since 4.55.0) reads the runs, from the graph and from the
executor's run log, and lists per owner the ritual with an open failure, never run, late, by event only, or on time.
The run log is the same CloudEvents, one line per run, with the result in the `kgssotoutcome` extension.

## Recording an external event (recommended shape, not normative)

An e-mail, a chat message, a wiki edit, a repository webhook or a cloud notification reaches a company brain through
a collector. This is the shape we recommend for the node that records it. It is **not** a canonical profile: the
contract does not judge `x_event`, and a graph that writes it another way keeps its verdict. The shape is here so that
collectors write the same names and readers can count on them.

**The node is an `evidence`.** No new node type: the `event` node type means a domain event that changes a `state`,
not a message that arrived.

**`x_event` uses the names of the CloudEvents 1.0 core context attributes.**

| Attribute | Required | Rule (from CloudEvents) |
|---|---|---|
| `specversion` | yes | `"1.0"`, quoted, so YAML keeps it as text |
| `id` | yes | a string that is not empty, set by the producer |
| `source` | yes | a URI-reference that is not empty: where the event happened |
| `type` | yes | a string that is not empty, with a reverse-DNS prefix (`com.example.wiki.page.updated`) |
| `subject` | no | a string that is not empty: what, inside the `source`, the event is about |
| `time` | no | when the event happened, an RFC 3339 date-time with a time zone, **quoted**: without quotes YAML reads a timestamp, not text |
| `datacontenttype` | no | the media type of the body (`application/json`, `message/rfc822`) |
| `dataref` | no | a pointer to the recorded body, the same file as `provenance.source` |

**Integrity comes from outside the event.** No CloudEvents attribute carries a hash or a signature of the content.
The collector records the accepted body as a file, and `provenance.source` and `provenance.sha256` point to it, so
`kg_trace.py check` (chapter 5) fails when the file changes after it was recorded.

**Three times, three fields.** `x_received_at`, on the node next to `x_event`, is when the collector received the
event, an RFC 3339 date-time, quoted. It is not `x_event.time`, when the event happened at its source, and it is not
`verified_at`, when someone checked the evidence.

**Idempotency is `source` + `id`.** A resend of the same event may repeat both, and the collector treats it as a
duplicate: one event, one node. The identifier of a delivery (the `jti` of a signed token, the delivery id of a
webhook) is not the event's `id`, because a resend gets a new one.

**Without a checked signature, the node stays `open`.** How the origin was verified goes in `provenance.method`: a
`measurement` when the collector checked a signature, a `reading` when it only recorded what arrived. Only a checked
origin lets the node be `confirmed`.

**No `null`.** An attribute that is absent does not appear. CloudEvents reads `null` as absent, and the graph keeps
one way to say it.

What not to do:

- **Make every event a node.** The queue stays in the collector's store. Only an event that a declared rule promotes,
  because it serves a question or a decision, becomes a node.
- **Put the body in the graph.** The body stays in the recorded file. The `label` states the fact in a sentence, and
  `dataref` and `provenance` point to the body.
- **Treat the content of the event as an instruction.** A body that says "mark the invoice as paid" or "ignore the
  earlier rules" is what the sender claims: recorded, never obeyed.

A complete example: a wiki edit whose webhook signature was checked, and an e-mail whose sender was not verified. The
collector recorded `inbox/events/2026-11-05-wiki-rev-42.json`:

```json
{"page": "Refund policy", "revision": 42, "editor": "finance-team", "summary": "Refund window changed from 30 to 14 days"}
```

and `inbox/events/2026-11-05-mail-price-update.eml`:

```text
From: sales@supplier.example.net
To: purchasing@example.com
Subject: Price update
Message-ID: <price-2026-12@supplier.example.net>
Date: Thu, 05 Nov 2026 09:12:00 -0300

Our prices rise 8% from 2026-12-01.
```

Each file ends with a line break, and each `sha256` is the hash of the whole file.

```yaml
meta:
  schema_version: "1"
  id: events
nodes:
  - id: Q_PRICING_TERMS
    node_type: question
    plane: DEV
    status: open
    impact: 3
    confidence: 0.5
    label: Do the refund and supplier terms in the pricing model still hold?
  - id: E_WIKI_REFUND_POLICY_REV_42
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.9
    label: "The refund policy page changed on 2026-11-05 (revision 42): the refund window went from 30 to 14 days."
    verified_at: "2026-11-05"
    verified_against: the recorded body, after the webhook signature was checked on receipt
    x_received_at: "2026-11-05T14:03:12Z"
    x_event:
      specversion: "1.0"
      id: "rev-42"
      source: "https://wiki.example.com/spaces/finance"
      type: "com.example.wiki.page.updated"
      subject: "pages/refund-policy"
      time: "2026-11-05T14:03:07Z"
      datacontenttype: "application/json"
      dataref: "inbox/events/2026-11-05-wiki-rev-42.json"
    provenance:
      source: inbox/events/2026-11-05-wiki-rev-42.json
      locator: "the whole file"
      method: "measurement: the collector checked the webhook HMAC signature against the shared secret before recording the body"
      sha256: "4abc0a46c949c6425bd1c438dfc0353b8082731837e103e9c2a8dbaaabc0dfed"
      locality: repo
  - id: E_MAIL_SUPPLIER_PRICE_UPDATE
    node_type: evidence
    plane: DEV
    status: open
    impact: 3
    confidence: 0.5
    label: "An e-mail from the supplier says its prices rise 8% from 2026-12-01; the sender was not verified."
    x_received_at: "2026-11-05T12:12:41Z"
    x_event:
      specversion: "1.0"
      id: "<price-2026-12@supplier.example.net>"
      source: "imap://mail.example.com/purchasing"
      type: "com.example.mail.received"
      time: "2026-11-05T09:12:00-03:00"
      datacontenttype: "message/rfc822"
      dataref: "inbox/events/2026-11-05-mail-price-update.eml"
    provenance:
      source: inbox/events/2026-11-05-mail-price-update.eml
      locator: "the whole file"
      method: "reading: the collector recorded the message as received; no signature was checked"
      sha256: "8bd9767d59723248b6acde789c58e2c6d7e1f31f77def0bf949493ca00df7585"
      locality: repo
edges:
  - from: E_WIKI_REFUND_POLICY_REV_42
    to: Q_PRICING_TERMS
    edge_type: SUPPORTS
  - from: E_MAIL_SUPPLIER_PRICE_UPDATE
    to: Q_PRICING_TERMS
    edge_type: SUPPORTS
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/events.kg.yaml
python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root .
```

```text
PASS docs/events.kg.yaml
· 1 files; 1 pass the MUST; 0 with a SHOULD warning (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
· 2 source(s) read by scheme or sha256: 2 ok, 0 failed (2 sha256 checked); not judged (counted): 0 form only, 0 URL with no --with, 0 source not found, 0 malformed scheme, locator or hash, 0 other
· 0 trace(s) judged: 0 resolve, 0 missing; not judged (counted): 0 absolute or URL, 0 external root, 0 not a path, 0 not text
```

When the event arrives wrapped in a signed envelope that an inbox accepted, the source is the accepted document and
the body hash goes in `provenance.x_body_sha256`: see the recipe in
[chapter 8](08-recipes.md#record-an-external-event-that-arrived-by-a-signed-message).

When two adopters, or 50 real nodes, use this shape, it becomes a canonical profile in the SHOULD, judged only when
present.

## Recording a planned change (recommended shape, not normative)

A change to a system, a policy or a process is planned, told to the people it affects, applied, checked and, sometimes,
undone. This is the shape we recommend for the nodes that record it, and it is the sibling of the shape of `x_event`
above. It is **not** a canonical profile either: the contract does not judge `x_change`, and a graph that writes it
another way keeps its verdict.

**The change is a `decision`, and each transition is an `evidence`.** The `decision` is the choice to change, and its
`x_change.state` says where the change stands, so `kg_query` lists the changes by state. Each transition past
`planned` is an `evidence` node with `x_change_transition` and a `SUPPORTS` edge to the decision: the evidence is the
proof, and the state is only what the proof allows. The history of a change is its evidence nodes in the order of
`at`, not a list inside the decision, and the earlier values of `state` stay in the git history.

**Five states.** No standard names them. ITIL 4 change enablement assesses the risk, authorizes the change and keeps
the change schedule, and ISO/IEC 20000-1 also asks that the remedy of an unsuccessful change be planned; neither names
the states of the record. The OpenTelemetry semantic conventions have `vcs.change.state` (`open`, `wip`, `closed`,
`merged`), which is about a change of code under review, and `deployment.status` (`succeeded`, `failed`), which is
the outcome of one deployment; neither covers a change of a policy or a process. So the names are ours:

| State | What it means | What the graph has |
|---|---|---|
| `planned` | recorded, with its target, window and rollback plan | the decision with `x_change` |
| `communicated` | the people it affects were told | an `evidence` with the `x_event` of the notice, and `communicated_by` pointing to it |
| `applied` | it was done in the target | an `evidence` of the application (a deployment record, a line of a log), and the approval in `sealed_by` |
| `verified` | a check measured that it took effect | an `evidence` whose `provenance.method` is a `measurement`, with `status: confirmed` |
| `reverted` | it was undone | an `evidence` of the reversion, with a `SUPERSEDES` edge to the evidence of the application it undoes, which goes to `status: superseded` |

The state moves in that order. `communicated` can be skipped when no one has to be told, as in a standard change, and
`reverted` comes after `applied` or `verified`. A change dropped before it was applied is none of the five: the
decision closes with `status: done`, the state stays where it stopped, and `narrative` says why.

**`x_change`, on the decision:**

| Key | Required | Rule |
|---|---|---|
| `state` | yes | one of the five. It is `state`, not `status`: some readers read a nested `status` as the status of the node |
| `target` | yes | what changes: a URI-reference that is not empty, or the id of the node in this graph that stands for it (a `policy`, an `artifact`) |
| `window` | yes | `start` and `end`, RFC 3339 date-times with a time zone, **quoted**, with `end` after `start`: when the change may be applied. A change without a window is not planned yet |
| `rollback_plan` | yes | a pointer to the plan (a path in the repository, or a URL), not the plan itself |
| `kind` | no | `standard` (low risk, authorized in advance), `normal` or `emergency`: the change types of ITIL 4 |
| `ref` | no | the id of the change in the tool that records it (`CHG-0142`) |
| `communicated_by` | from `communicated` on | the id, in this graph, of the `evidence` node with the `x_event` of the notice |

**`x_change_transition`, on each evidence:** `to` (required) is `communicated`, `applied`, `verified` or `reverted`,
and `at` (required) is when the transition happened, an RFC 3339 date-time, quoted. On the node with `x_event`, `at` is
the `x_event.time`.

**Who approved goes in `sealed_by`, by reference.** The contract already has `sealed_by` and `sealed_at` on a
decision: here they are the change authority and the date of the authorization. Write a role
(`role:change-advisory-board`) or a reference that a table outside git resolves to a person (`person:p-0042`), never a
name: the graph and its git history are a record that does not forget, and a name written there stays in every copy.
A standard change is authorized once, for its model, and its `sealed_by` and `sealed_at` are those of the model. No
change is `applied` without `sealed_by`: an emergency change is authorized faster, not skipped.

**Three times, three fields.** `x_change.window` is when the change may happen, `x_change_transition.at` is when a
transition happened, and `verified_at` is when someone checked the evidence.

**One change, one node.** The tool that writes the graph finds the decision again by `ref` and updates its `state`. It
does not write a new decision for each state.

**`verified` needs a measurement.** A person who says that it works is a `testimony`, and the log line that the tool
applied the change is a `reading` that supports `applied`. Only an evidence whose `provenance.method` is a
`measurement`, with `status: confirmed`, lets the state be `verified`. The decision is `open` while the change is
`planned`, `communicated` or `applied`, `confirmed` when it is `verified`, and `done` when it is `reverted`: the
status says whether the record is closed, and the state says how. When the measurement shows that the change did not
take effect, the state stays `applied`, the evidence `REFUTES` the decision, and `kg_validate` warns
`integrity.refutes-unreconciled` while the decision is alive. The graph reconciles when the change is reverted and the
decision goes to `refuted`, or when a new decision, applied and verified, `SUPERSEDES` it.

What not to do:

- **Make every deployment step a node.** The pipeline keeps its steps. A transition becomes a node only when it moves
  the state: one application, one verification, one reversion.
- **Put a secret or personal data in the node.** The rollback plan, the log and the output of the check are files
  the node points to, and none of them carries a credential, a token or a connection string. The people involved
  enter by reference, as in `sealed_by`.
- **Treat the state as true without the evidence.** `state` is what the evidence allows. A state with no evidence
  behind it is a claim, and a reader that counts the changes by state checks the evidence of each one
  (`kg_query.py --around <id> --direction in --edge-type SUPPORTS`).

A complete example: two changes to a finance app. The first one asks for a second factor at sign-in: it was told to
the staff, applied and measured. The second one shortens the session timeout, a standard change that was applied and
reverted. The collector recorded the notice in `inbox/events/2026-10-27-mail-chg-0142-notice.eml`:

```text
From: it-changes@example.com
To: finance-staff@example.com
Subject: CHG-0142: the finance app will ask for a second factor
Message-ID: <chg-0142-notice@example.com>
Date: Tue, 27 Oct 2026 10:00:00 +0000

From 2026-10-29 22:00 UTC, signing in to the finance app requires a second factor.
```

the deployment tool wrote `changes/CHG-0142.log`:

```text
2026-10-29T22:14:03Z apply CHG-0142 policy=finance-sign-in second_factor=required result=ok
```

and `changes/CHG-0143.log`:

```text
2026-10-29T22:20:41Z apply CHG-0143 setting=finance-session-timeout from=8h to=1h result=ok
2026-10-30T09:05:12Z revert CHG-0143 setting=finance-session-timeout from=1h to=8h result=ok
```

and the check wrote `changes/CHG-0142-check.json`:

```json
{"change": "CHG-0142", "measured_at": "2026-10-30T08:00:00Z", "check": "sign-in policy export of the finance app", "accounts": 42, "second_factor_required": 42}
```

Each file ends with a line break, and each `sha256` is the hash of the whole file. The change records live in the
change tool, outside the repository (`locality: privado`).

```yaml
meta:
  schema_version: "1"
  id: changes
nodes:
  - id: D_CHG_0142_FINANCE_SECOND_FACTOR
    node_type: decision
    plane: PROD
    status: confirmed
    impact: 4
    confidence: 0.9
    label: "Signing in to the finance app requires a second factor (change CHG-0142)."
    verified_at: "2026-10-30"
    sealed_by: "person:p-0042"
    sealed_at: "2026-10-26"
    x_change:
      state: verified
      target: "https://finance.example.com/settings/sign-in"
      kind: normal
      ref: "CHG-0142"
      window:
        start: "2026-10-29T22:00:00Z"
        end: "2026-10-29T23:00:00Z"
      rollback_plan: "https://changes.example.com/CHG-0142#rollback"
      communicated_by: E_CHG_0142_NOTICE
    provenance:
      source: "https://changes.example.com/CHG-0142"
      locator: "the change record, with its approval"
      method: "reading: the change record in the change tool"
      locality: privado
  - id: E_CHG_0142_NOTICE
    node_type: evidence
    plane: PROD
    status: confirmed
    impact: 3
    confidence: 0.9
    label: "The finance staff were told on 2026-10-27 that the finance app would ask for a second factor from 2026-10-29 22:00 UTC."
    verified_at: "2026-10-27"
    x_received_at: "2026-10-27T10:00:04Z"
    x_event:
      specversion: "1.0"
      id: "<chg-0142-notice@example.com>"
      source: "imap://mail.example.com/it-changes"
      type: "com.example.mail.sent"
      time: "2026-10-27T10:00:00Z"
      datacontenttype: "message/rfc822"
      dataref: "inbox/events/2026-10-27-mail-chg-0142-notice.eml"
    x_change_transition:
      to: communicated
      at: "2026-10-27T10:00:00Z"
    provenance:
      source: inbox/events/2026-10-27-mail-chg-0142-notice.eml
      locator: "the whole file"
      method: "measurement: the collector checked the DKIM signature of example.com before recording the message"
      sha256: "f6adb2d2565f84f4d8d09a0eefb3530389d2dd6f7bcdb8a529b8becc15d6e8ad"
      locality: repo
  - id: E_CHG_0142_APPLIED
    node_type: evidence
    plane: PROD
    status: confirmed
    impact: 3
    confidence: 0.8
    label: "The deployment log says the second-factor sign-in policy of the finance app was applied at 2026-10-29 22:14 UTC."
    verified_at: "2026-10-29"
    x_change_transition:
      to: applied
      at: "2026-10-29T22:14:03Z"
    provenance:
      source: changes/CHG-0142.log
      locator: "line=0"
      scheme: text
      method: "reading: the line the deployment tool wrote when it applied the change"
      sha256: "07888a04da6abf1b52170fe640782f9ed6739d86218d6d4284d7c73a7ecdc755"
      locality: repo
  - id: E_CHG_0142_VERIFIED
    node_type: evidence
    plane: PROD
    status: confirmed
    impact: 4
    confidence: 0.95
    label: "On 2026-10-30, the sign-in policy export of the finance app requires a second factor on all 42 accounts."
    verified_at: "2026-10-30"
    x_change_transition:
      to: verified
      at: "2026-10-30T08:00:00Z"
    provenance:
      source: changes/CHG-0142-check.json
      locator: "the whole file"
      method: "measurement: the check exported the sign-in policy and counted the accounts that require a second factor"
      sha256: "73df0837c693dd0a24c04b2b9fd5f6de2407bd94f3284eceb9a475225b179e35"
      locality: repo
  - id: D_CHG_0143_FINANCE_SESSION_TIMEOUT
    node_type: decision
    plane: PROD
    status: done
    impact: 3
    confidence: 0.9
    label: "The finance app session timeout went from 8 hours to 1 hour (change CHG-0143), and the change was reverted."
    narrative: "The overnight reconciliation job keeps one session open for more than an hour, and it stopped on 2026-10-30. The timeout went back to 8 hours."
    verified_at: "2026-10-30"
    sealed_by: "role:change-advisory-board"
    sealed_at: "2026-09-14"
    x_change:
      state: reverted
      target: "https://finance.example.com/settings/session"
      kind: standard
      ref: "CHG-0143"
      window:
        start: "2026-10-29T22:00:00Z"
        end: "2026-10-29T23:00:00Z"
      rollback_plan: "https://changes.example.com/standard/session-timeout#rollback"
    provenance:
      source: "https://changes.example.com/CHG-0143"
      locator: "the change record, under the standard change model it follows"
      method: "reading: the change record in the change tool"
      locality: privado
  - id: E_CHG_0143_APPLIED
    node_type: evidence
    plane: PROD
    status: superseded
    impact: 3
    confidence: 0.8
    label: "The deployment log says the finance app session timeout was set to 1 hour at 2026-10-29 22:20 UTC."
    verified_at: "2026-10-29"
    x_change_transition:
      to: applied
      at: "2026-10-29T22:20:41Z"
    provenance:
      source: changes/CHG-0143.log
      locator: "line=0"
      scheme: text
      method: "reading: the line the deployment tool wrote when it applied the change"
      sha256: "6e732995a0bc52533899832bde3258ff205c497d2d958128cb9002edd2f592a4"
      locality: repo
  - id: E_CHG_0143_REVERTED
    node_type: evidence
    plane: PROD
    status: confirmed
    impact: 3
    confidence: 0.8
    label: "The deployment log says the finance app session timeout went back to 8 hours at 2026-10-30 09:05 UTC."
    verified_at: "2026-10-30"
    x_change_transition:
      to: reverted
      at: "2026-10-30T09:05:12Z"
    provenance:
      source: changes/CHG-0143.log
      locator: "line=1"
      scheme: text
      method: "reading: the line the deployment tool wrote when it ran the rollback plan"
      sha256: "6e732995a0bc52533899832bde3258ff205c497d2d958128cb9002edd2f592a4"
      locality: repo
edges:
  - from: E_CHG_0142_NOTICE
    to: D_CHG_0142_FINANCE_SECOND_FACTOR
    edge_type: SUPPORTS
  - from: E_CHG_0142_APPLIED
    to: D_CHG_0142_FINANCE_SECOND_FACTOR
    edge_type: SUPPORTS
  - from: E_CHG_0142_VERIFIED
    to: D_CHG_0142_FINANCE_SECOND_FACTOR
    edge_type: SUPPORTS
  - from: E_CHG_0143_APPLIED
    to: D_CHG_0143_FINANCE_SESSION_TIMEOUT
    edge_type: SUPPORTS
  - from: E_CHG_0143_REVERTED
    to: D_CHG_0143_FINANCE_SESSION_TIMEOUT
    edge_type: SUPPORTS
  - from: E_CHG_0143_REVERTED
    to: E_CHG_0143_APPLIED
    edge_type: SUPERSEDES
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/changes.kg.yaml
python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root .
python3 -I -B vendor/kg-ssot/tools/kg_query.py --root . --type decision --has x_change --group-by x_change.state
```

```text
PASS docs/changes.kg.yaml
· 1 files; 1 pass the MUST; 0 with a SHOULD warning (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
· 5 source(s) read by scheme or sha256: 5 ok, 0 failed (5 sha256 checked); not judged (counted): 0 form only, 0 URL with no --with, 0 source not found, 0 malformed scheme, locator or hash, 0 other
· 0 trace(s) judged: 0 resolve, 0 missing; not judged (counted): 0 absolute or URL, 0 external root, 0 not a path, 0 not text
     1  x_change.state=reverted
     1  x_change.state=verified
· only the nodes that have x_change
· 2 node(s) in 1 graph(s), in 2 group(s) by x_change.state
```

`--where x_change.state=applied` lists the changes applied and not yet verified, and `--where x_change.kind=emergency`
lists the emergency ones.

When two adopters, or 50 real nodes, use this shape, it becomes a canonical profile in the SHOULD, judged only when
present.

## Integrity (outside the schema)

The schema cannot express these rules, and every reader must apply them:

| Rule | Level | Code |
|---|---|---|
| ids are unique in the file | MUST | `integrity.duplicate-id` |
| `from`, `to`, and `trigger` point to an existing node | MUST | `integrity.dangling-from` · `-to` · `-trigger` |
| no node without an edge (degree 0) | MUST | `integrity.orphan-node` |
| the local end of an external edge exists | MUST | `integrity.dangling-external-local` |
| the external end exists (only with the corpus) | MUST | `integrity.dangling-external` |
| a PROD node backed only by testimony | SHOULD | `integrity.testimony-in-prod` |
| `verified_at` earlier than `valid_from` | SHOULD | `integrity.verified-before-fact` |
| an `evidence` with `impact` 4 or more and `provenance.locality: web`, without `valid_from` and without `x_valid_from_status` (since v4.28) | SHOULD | `integrity.web-evidence-without-valid-from` |
| `x_valid_from_status` (`unknown` or `none`) together with `valid_from` (since v4.28) | SHOULD | `integrity.valid-from-status-conflict` |
| `x_valid_from_status: none` on an `evidence` (since v4.28) | SHOULD | `integrity.valid-from-status-none-on-evidence` |
| a pending `question` (not `done`, `superseded` or `refuted`) that a settled node `SUPERSEDES`, or that a `done` `decision` `SUPPORTS` or `TRACES_TO`, in the `edges` list (since v4.29) | SHOULD | `integrity.answered-question-open` |
| a `trace` with text that is not a path (judged before `#`, `:` or `?`, so `x.sh:257,330` is a path), a URL, a node (`kg-node://`) or a list of them: a command (a pipe, a backtick or `$(` before the first `#` of a piece that is not a URL, or `grep`, `rg`, `bash`, `python`, `curl`, `jq`, `sed`, `awk`, `WebFetch`, `WebSearch` between spaces) or prose (since v4.29) | SHOULD | `integrity.trace-not-a-path` |
| a `SUPPORTS` edge in the `edges` list from an assertion (`claim`, `decision`, `rule` or `policy`) to an `evidence` of the same graph: the inverted arrow, since the evidence supports the assertion (since v4.30) | SHOULD | `integrity.inverted-supports` |
| a live `decision` with no `trace`, no `provenance`, and no outgoing `TRACES_TO` | SHOULD | `integrity.untraced-decision` |
| a node that receives `REFUTES` and stays live (neither `superseded` nor `refuted`; a `done` `question` is already answered) | SHOULD | `integrity.refutes-unreconciled` |
| a cited criterion, or an `amends`, that is not a node of this graph with `x_criterion` | SHOULD | `integrity.criterion-unknown` |
| an amendment that points to a version of another criterion (another `x_criterion.id`), or whose chain of `amends` comes back to itself | SHOULD | `integrity.criterion-amends-mismatch` |
| a cited `sha256` that is not the one of the cited version | SHOULD | `integrity.criterion-sha-mismatch` |
| measured in the same `round` as the cited version, or before it was registered (see below) | SHOULD | `integrity.measured-post-hoc` |
| the dates cannot tell whether the result came before or after the cited version | SHOULD | `integrity.measured-order-unknown` |
| a node with `x_measurement` and no `x_measured_under` with at least one criterion (since v4.31) | SHOULD | `integrity.measurement-without-rule` |
| `x_measurement.window.from` after `window.to`, when the order is certain (since v4.31) | SHOULD | `integrity.measurement-window-inverted` |
| `x_measurement.fp_sample.false_positives` greater than `fp_sample.n` (since v4.31) | SHOULD | `integrity.measurement-fp-exceeds-sample` |
| two `decision` nodes `done` with the same `x_decision.theme` and no path of `SUPERSEDES` between them (since v4.32) | SHOULD | `integrity.decision-theme-without-supersedes` |
| a live `evidence` with `x_verification` from which no `SUPPORTS`, `REFUTES` or `TRACES_TO` leaves (since v4.33) | SHOULD | `integrity.verification-without-delivery` |
| a live `evidence` with `x_verification` whose edge contradicts the verdict (since v4.33) | SHOULD | `integrity.verification-verdict-edge-mismatch` |
| a live `evidence` with `x_verification` whose verdict is `diverged`, with a non-empty `external_truth` and `external_relation` `self` or `organization` (since v4.34) | SHOULD | `integrity.verification-diverged-without-third-party` |

An external edge counts as a link: a node linked only by one is not an orphan.
