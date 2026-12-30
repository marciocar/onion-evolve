# Changelog

**English** | [Português (Brasil)](CHANGELOG.pt-BR.md)

All notable changes to KG-SSOT are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and releases are tagged `kg-ssot-vX.Y.Z`.
The contract version (`v4.N`) is the version of the `.kg.yaml` / `.kg.json` contract that a release ships; it moves
only when the contract changes. Each release section is also the body of its GitHub release.
Releases before 4.16.0 are described in [ADOPTING.md](ADOPTING.md).

## [Unreleased]

## [4.83.0] - 2026-12-28

No contract change (it stays v4.37), and the conformance suite gives the same 1100 verdicts. A new tool finds a line in the private
texts your nodes cite, and three tools now say what they could not read or did not find. This release declares
`class: feature` with the scope `kg_texts build search verify`, `kg_ask unreadable` and `kg_ask --root, kg_gate and kg_validate
--corpus untracked graphs notice` (`contract_changed: false`, `verdicts_changed: true`). That `true` follows the rule that any change in
the code of the validator or the gate declares it; what changed there is only the notice on stderr. The contract identity does not change, and
the gate brings no ratchet debt to accept. **Like the 4.82.0, this release is signed with an SSH key and has no GitHub
attestation** (manual, chapter 6). It has no package either: PyPI, npm, GHCR, the MCP Registry and the MCPB file stay at 4.80.0, so the
pre-commit hook does not install from this tag; keep its `rev` at `kg-ssot-v4.80.0`.

### Added

- `tools/kg_texts.py`: a word index of the private texts that the nodes cite by `provenance.sha256`, kept outside git, with
  `build`, `search` and `verify`. It joins Portuguese plurals and verb forms, leaves out and reports a text that is
  missing or changed, and refuses to write inside a git repository.
- `kg_ask.py` names what it could not read (a graph that does not open or parse, a folder without permission) in the new
  field `unreadable`, only when there is any, and in a line of the human format. **When no node could be read because of
  that, the exit code is now `2`** instead of `1` (with `--index-vectors`, instead of `0`). The cache no longer answers for a graph you may no longer read. The order, the
  confidence and the other exit codes do not change.
- `kg_ask.py --root`, `kg_gate.py` and `kg_validate.py --corpus` warn on stderr when they read no graph
  because git tracks none in that folder, although it has graph files. The output, the verdict and the exit code do not change. `kg_query.py --root` reads by the same
  rule and does not warn yet. A tracked graph anywhere in the folder silences the notice, including the ones that come
  inside a vendored full release.

## [4.82.0] - 2026-12-23

No contract change (it stays v4.37) and no verdict change for the validator or the gate. A release can now be verified by an
SSH signature, and two tools now say what they used to
leave out: `kg_vendor.py update`, that it did not verify the release, and `kg_ask.py`, which question words it did not find. This
release declares `class: feature` with the scope `kg_vendor update --verify-ssh-signature --signer --manifest --signature`,
`kg_release_verify`, `kg_ask unmatched_terms` and `kg_vendor update check attestation_status`
(`contract_changed: false`, `verdicts_changed: false`). The contract identity does not change, and the gate brings no
ratchet debt to accept.

### Added

- **`kg_vendor.py update --verify-ssh-signature SIGNERS --signer NAME`**, a second proof of origin next to the GitHub attestation,
  for a release signed without GitHub Actions: the same manifest of the release, signed with an SSH key. It proves who
  approved these exact files, not that CI ran. SIGNERS is an `allowed_signers` file of yours: one inside the vendor, the local source
  or the kit is refused. The stamp records it in `signature`, with the fingerprint of the key. Going from one proof to
  the other is always explicit, and a tag older than the vendor is refused under this option. **This release is signed this way
  and has no GitHub attestation**: the steps of the first update are in the manual, chapter 6.
- **`tools/kg_release_verify.py`**, one file with no dependency besides Python, git and `ssh-keygen`, verifies a signed release
  before anything in it runs. A repository whose kit is older than 4.82.0 copies it in through a reviewed pull request.
- **`kg_vendor.py update` says when it did not verify the attestation.** Bringing in a tag from 4.47.0 on without
  `--verify-attestation` prints a notice on stderr with the command that verifies it; the return code does not change, and
  `--no-verify-attestation` silences it. The stamp keeps the reason in the new field `attestation_status` (`not-checked` or `waived`), and `check` shows it. Earlier
  kits read the new stamp unchanged. A malformed `--attestation-repo` now stops the update (exit code 2) even when nothing
  would be verified.
- `kg_ask.py` lists in `unmatched_terms` the question words that no node has in its label, id or narrative, and
  the human format adds a line with them. Such a word lowers the confidence even when the node returned is the right one; the confidence and the exit
  code stay as they were.

### Fixed

- `kg_conformance.py` now passes when the package is installed inside a git repository that does not track it, such as a
  project's `.venv`: 7 cases of `latest/` failed there with a false `integrity.dangling-external`.

## [4.81.0] - 2026-12-21

No contract change (it stays v4.37) and no verdict change for the validator or the gate. `tools/kg_ask.py`, until now
a repository tool, ships in the full release: a short answer to a question about the graphs, citing the node. This
release declares `class: feature` with the scope `kg_ask --rare-terms --vectors --local-rerank --index-vectors
--fetch-cross-encoder` (`contract_changed: false`, `verdicts_changed: false`). The contract
identity does not change, and the gate brings no ratchet debt to accept. Nothing that already shipped changes
behavior. **The hybrid options are not measured yet against their criterion:** they stay off by default (in the tuning set, on the
questions it answered, a new process per question had a p95 of 6.03 s with `--vectors` and 9.09 s with
`--vectors --local-rerank`, which takes 1.3 to 1.5 GB of memory), and the measurement against a
criterion registered before the blind test, in the work repository, runs after this tag.

### Added

- **`tools/kg_ask.py` in the full release.** It reads the corpus through `kg_query.py` (the same `--root` rules,
  plus `--with PREFIX=FOLDER`), scores with BM25F over label, id and narrative, and answers with the label, the
  maestro's seal when there is one, the date, the id and the graph, or abstains with exit code 1 below a confidence
  floor; the answer is never invented. A per-file index cache lives in `$XDG_CACHE_HOME/kg-ssot/ask/` (or
  `$KG_ASK_CACHE_DIR`), and `--no-cache` turns it off. Exit codes: 0 answered, 1 no answer, 2 usage error. Three
  retrieval options, all off by default:
  - `--rare-terms K` (`KG_ASK_RARE_TERMS`) scores only the K question terms of highest idf;
  - `--vectors` (`KG_ASK_VECTORS=1`) fuses the lexical list by reciprocal rank fusion (RRF, k = 60) with the nearest
    nodes of the vector extra's embedder, with a per-graph vector cache and `--index-vectors` to embed everything
    ahead;
  - `--local-rerank` (`KG_ASK_LOCAL_RERANK=1`) reorders the first 20 with a pinned local cross-encoder
    (`cross-encoder/mmarco-mMiniLMv2-L12-H384-v1`, ONNX qint8, revision and sha256 pinned in the code).
  The default output, exit code and confidence floor are those of the 4.80.0 repository tool; the new JSON fields are
  additive and only appear with the options; without the extra or the models the ask answers with BM25F and one
  stderr line. The optional `--rerank-socket` client of a local rerank service also ships, unchanged.
- **`kg_ask.py --fetch-cross-encoder`** downloads the two pinned files of the cross-encoder into
  `$KG_SSOT_MODEL_DIR` (default: `.cache/kg-ssot/models` in the home folder), checking each sha256 before putting it in place; a
  question never downloads anything. `kg_vector.py` does not change.

**What it does not do:** `kg_ask.py` is not in the `gate` profile, the PyPI package or the MCP Bundle; the MCP server
does not call it; its answer and its own messages are in English only (a message from `kg_query.py` or `kg_vector.py` follows
the language of the environment, `KG_SSOT_LANG` or the locale). **macOS is not tested.**

## [4.80.0] - 2026-12-18

No contract change (it stays v4.37) and no verdict change for the validator or the gate. A new tool ships in the full
release: `tools/kg_index.py`, a derived, read-only SQLite index of a graph corpus, with its two formats in
`spec/index-snapshot.schema.json` and `spec/index-delta.schema.json`. This release declares `class: feature` with the
scope `kg_index build export delta apply recipe` (`contract_changed: false`, `verdicts_changed: false`). The contract
identity does not change, and the gate brings no ratchet debt to accept. Nothing that already shipped changes
behavior: `kg_query.py` and the MCP server do not use the index. **macOS is not tested.** The repository tool
`tools/kg_ask.py` (outside the release surface) does change: its lexical core is now BM25F, with a new confidence scale
(see Changed below; this entry sat under 4.79.0 by mistake until 2026-12-18, but the code first lands in this tag).

### Added

- **`tools/kg_index.py`: a derived, read-only SQLite index (`kg-ssot.index.snapshot/1`) of a corpus of `.kg.yaml` and
  `.kg.json` graphs.** git stays the source, and the index is rebuilt from it. It reads the corpus through
  `kg_query.py`, with the same file rules as `--root` (the files git tracks, minus the default excludes and the vendor
  folders). Five verbs. `build` (`--root DIR`, the working tree, or `--repo DIR --commit REV`, the objects of a commit)
  writes the snapshot: the nodes, the internal and external edges, the graphs, a full-text index (FTS5) over label and
  narrative, and the meta. Two builds of the same commit, with the same Python and SQLite, give the same sha256; there
  is no timestamp, and `built_at` is the commit date. `export` prints the canonical export, one JSON line per table
  row, whose sha256 is the same across platforms and SQLite versions. `delta` writes the row operations
  (`kg-ssot.index.delta/1`) that take one snapshot to another, and `apply` checks that the snapshot is the source of
  the delta, applies it on a copy, checks that the copy reaches the promised target, and only then replaces `--out`.
  `recipe` answers the 17 recipes of `kg_query.py` (`spec/kg-query-recipes.json`) on the snapshot, with the semantics
  of `kg_query`: the same set, groups, fields and total as `kg_query --format json`, whole and without paging (the
  order outside the attention queue may differ); an option the index does not answer yet exits with code 2 and says to
  run `kg_query`. The build refuses, with exit code 2 and both keys in the message, two ids that the index would write
  as the same key (a lone surrogate and the same text written with a backslash). It needs a SQLite with FTS5 and the
  JSON functions, and says so when they are missing. Exit codes: 0 done, 2 broken input.
  **What it does not do:** `kg_query.py` and the MCP server (`kg_mcp.py`) do not read it, and no other tool of the
  release builds or reads it on its own; it never writes to the corpus, only to `--out`; the sha256 of a delta proves
  that it reaches its target, not who wrote it. It ships in the full release, not in the `gate` profile, not in the
  PyPI package and not in the MCP Bundle. **macOS is not tested:** CI runs it on Linux and Windows only.
  **Measured on 2026-12-18 against a criterion registered before the code (approved):** recipe parity with
  `kg_query` in 58 of 58 non-empty cases across three corpora; the same canonical export on Linux and on Windows
  (Python 3.12 and 3.15); three deltas reaching their targets, and a refusal of the wrong source; on an 8-CPU Linux
  machine at nice 19, a corpus of 302 graphs and 10,112 nodes built in 11.8 s, a delta with its proof in 7.0 s, a
  snapshot of 45,989,888 bytes, and a p95 of 98.66 ms for the slowest recipe (`field-holders`), against a limit of
  100 ms. **Caveat:** that p95 has little margin and was measured with a load average between 2.6 and 5.3 on 8 CPUs; under a
  heavier load the same recipe goes over 100 ms.
- **`tools/kg_ask.py` (a repository tool, not in the release surface) can ask a local rerank service to reorder its
  answers: `--rerank-socket PATH`, or the `KG_ASK_RERANK_SOCKET` variable (the option wins; there is no default
  path).** The client sends the question and the first 100 BM25F candidates (id, graph and the node text, label +
  narrative cut at 1500 characters) over a local Unix socket, one line of UTF-8 JSON each way (`"v": 1`, request up to
  256 KiB, response up to 64 KiB), and uses the order the service returns. The ceiling is 3 s of wall clock, from the
  connect to the last byte. **Any failure falls back to plain BM25F** with the same result and the same exit code, and
  one stderr line (`kg_ask: rerank unavailable (<status>); answered with BM25F`): a missing socket, a refused or
  denied connection, no full answer within 3 s, a malformed answer or a wrong protocol version, ids that are not in the
  BM25F result, a busy or failing service, or a platform without Unix sockets (CPython on Windows). With the socket
  set, the JSON gains `retrieval` (`bm25f` or `rerank`, the path that answered) and `rerank`
  (`{status, ms, server, dropped}`), and each item gains `rerank_score`; `confidence`, `score` and the exit code stay
  the BM25F ones. **Without the option and the variable, the output does not change by a single byte**, and the human
  format gains no field (with the service, the node it shows follows the reranked order). The exit code follows the
  BM25F top hit, so a reranked top hit may sit below the confidence floor with exit code 0. The BM25F ranking is untouched. The answer cache format moved to `kg-ask/5` (it now keeps the
  node text), so the first run after the update parses every graph again.

### Changed

- **Behavior change in `tools/kg_ask.py` (a repository tool, not in the release surface, consumed from the repository):
  the lexical core is now BM25F, and the confidence scale changed.** Each question term adds idf · tf~ · (k1 + 1) / (k1
  + tf~) (k1 1.2, b 0.75), with the field weights label 3, id 2, narrative 1, a node type weight (decision, evidence and
  rule 1; claim 0.95; question 0.85; others 0.9) and 0.7 for a node that is superseded or refuted, or that a SUPERSEDES
  edge in the same file reaches. The rule that a node needs at least half of the question terms is gone: a long,
  paraphrased question now finds the node it used to lose. With a decision intent («o que decidimos sobre X»), a
  decision node's score is multiplied by 1.4 (a weight, not a date). **The date no longer orders anything; the graph
  speaks through SUPERSEDES, which demotes the superseded node (x0.7) but does not put the new decision at the top: the
  new one's place follows its own lexical score.** Only `edges` inside one file are read; `external_edges` (SUPERSEDES
  between files) are not (6 in the curation corpus, 2 of them with a live target). A rule that put the newest decision
  on the subject first was tried and removed: it picked a newer decision that only touched the subject. Without it, the
  decision that is the answer comes first in the four cases the review raised in this repository: «o que decidimos sobre
  a licença?», «...sobre o espelho público?», «...sobre o servidor mcp?» and «...sobre o hook da release?». «O que
  decidimos sobre o rastreador próprio?» answers with the older tracker decision; even with SUPERSEDES from the newer
  one, the older one drops but the newer one may not come first (simulated: 10th to 14th, with an evidence node at the
  top). A version number becomes two terms, the exact one (`4.65.0` -> `4x65x0`, which does not collide with `4.6.50`)
  and the joined one (`4650`, as ids write it); `v4.36` also matches `V436`. **The confidence comes from the same score
  that orders the list** (the score over its maximum for the question), so it never rises down the list; every item of
  `alternatives` carries its own `confidence`, shown with 4 decimals, rounded down. The default floor is 0.2606: it was
  chosen on the same 60 development questions it is measured on, so it is optimistic; there it abstains on 18 of the 20
  unanswerable questions and on 26 of the 40 answerable ones. On those 60, with the floor, the right node is first in 10
  of 40 and in the top 3 in 11 of 40 (with equivalents), against 4 and 4 before. **A cut calibrated on the old scale
  (for example 0.65) must be recalibrated.** The `score` of an alternative is now the score that orders.

## [4.79.0] - 2026-12-17

No contract change (it stays v4.37) and no verdict change for the validator or the gate. The reference MCP server
(`tools/kg_mcp.py`) leaves out the same paths as `kg_query.py --root`, and `--read-only` writes nothing under the
store. This release declares `class: feature` with the scope `kg_mcp --exclude --no-default-excludes`,
`kg_mcp --read-only`, `kg_store open_store read_only` and `packaging mcpb include_vendor_and_fixtures`
(`contract_changed: false`, `verdicts_changed: false`). The contract identity does not change, and the gate brings no
ratchet debt to accept. **One behavior change for MCP server users:** if you keep graphs of your own under `vendor/`,
`fixtures/` or `docs/materials/`, start the server with `--no-default-excludes` (in the MCP Bundle, turn on
**Include vendor and fixtures**).

### Changed

- **Behavior change in the reference MCP server (`tools/kg_mcp.py`): it now leaves out the same paths as
  `kg_query.py --root`.** The server takes `--exclude GLOB` (repeatable) and `--no-default-excludes`, with the same
  defaults (`vendor/*`, `fixtures/*`, `*/fixtures/*`, `docs/materials/*`, and every folder with the vendor stamp
  `.kg-ssot-version`) and the same matching rule (`kg_query.file_kept`, fnmatch on the name in the store, `*` crosses
  `/`). An excluded graph is invisible to `kg_list`, `kg_get`, `kg_query`, `kg_terms` and `kg_history`: `kg_get` and
  `kg_history` answer "not found" with a message that says the path is excluded (the same whether the graph exists or
  not). `kg_write` and `kg_delete` on an excluded path are refused with that reason: the server does not write where
  it does not read. `kg_validate`, and the judgment of every write, still use the whole store as the corpus, excluded
  graphs included: the filter removes noise from reading, it does not change what the contract judges. In the
  behind-proxy profile the filter applies inside each area, on the name relative to it. Until 4.78.0 the server listed
  everything; on a clone of a repository that vendors the kit, `kg_list` returned the vendor's conformance fixtures
  next to the real graphs. **If you keep graphs of your own under `vendor/`, `fixtures/` or `docs/materials/`, start
  the server with `--no-default-excludes`** (and, if needed, your own `--exclude`). In the MCP Bundle (Claude Desktop
  and other clients), the same switch is the new user setting **Include vendor and fixtures**
  (`include_vendor_and_fixtures`, off by default): a store that kept graphs under `fixtures/` or `vendor/` through the
  bundle turns it on in the extension settings. `--max-graphs` still counts every graph in the store, excluded ones
  included, because it limits what the store holds, not what the server shows.

### Fixed

- **`kg_mcp.py --read-only` writes nothing.** With `--backend git` (outside `--serve-ref`), opening the store added the
  line `.kg-store.lock` to `.git/info/exclude` and created the file `.kg-store.lock` at the root, even with
  `--read-only`. The store now takes `read_only` (`kg_store.open_store(..., read_only=True)`, in the three backends):
  nothing is created, changed or removed under the root or its `.git`, and `write`, `delete` and `write_many` are
  refused. `--init` with `--read-only` creates nothing either: it has no effect, with a notice on stderr. So
  `--init --read-only` on a root that does not exist no longer starts (rc 2, the root does not open), unless
  `--store-optional` is given, which starts with only `kg_validate` and `kg_schema_help` and tells the model why. The
  MCP Bundle with the read-only setting no longer creates the store folder.

## [4.78.0] - 2026-12-16

No contract change (it stays v4.37) and no verdict change for any command. `tools/kg_change.py` ships: the change
plan by node id, with `check`, `apply` and `revert` (manual, chapter 8). This release declares `class: feature` with
the scope `kg_change check apply revert` (`contract_changed: false`, `verdicts_changed: false`). The contract identity
does not change, and the gate brings no ratchet debt to accept. The other tools and their output do not change.

### Added

- `tools/kg_change.py`, the change plan by node id for `.kg.yaml` files. A JSON plan lists operations by id: `set` (a
  scalar field at the top of a node, with `after` to place a new field and `value_file` to read the value from a
  file), `append` (text at the end of a text field), `add-node`, `add-edge` (between nodes of the same graph, with
  the `edge_type` read from the current MUST schema) and `invalidate` (`superseded` or `refuted`, with the contract
  edge from the successor and the reason in `x_invalidated`; it never deletes). `check` applies the plan in memory and
  prints the diff, the MUST verdict and the sha256 before and after, without writing. `apply` writes all the files or
  none, only when every file passes MUST and, with `--expect`, nothing changed since the check; it writes a receipt
  before the first file is replaced, and each replacement is atomic. `revert` returns the files to their bytes before,
  with the same sha256, and refuses a file that changed after the apply. The edit is surgical: comments, order and
  the format of the rest stay byte for byte, and a layout the tool cannot edit is refused, never edited silently. Its
  human output follows the output language, like the other tools. Limits: `.kg.yaml` only, no `external_edges`, no
  removal, and the form of the plan and of the receipt is not part of the contract. Exit codes: `0` done; `1`
  refused (including a plan or receipt that does not exist or cannot be read); `2` usage error; `3` writing failed
  partway: a replacement failed during `apply` (the ones done are undone, and if the undo fails the message says to
  run `revert`), a file did not end with the expected sha256 after `apply`, or `revert` could not restore a file or
  the restored file does not have the sha256 from before. It is in `files`, not in the `gate` profile, and not in the
  PyPI package.

## [4.77.0] - 2026-12-15

Contract v4.37, SHOULD only: no graph that passed fails, and no MUST verdict changes. An external event recorded on a
node gets a canonical profile, `x_event`, with the names of the CloudEvents 1.0 core, judged only when present.
`strict-1` does not change. The SHOULD contract changes, so the gate prints the `· identity` notice once; the new codes
are inherited debt on an intact node. What a consumer can see is new: the `x_event` warnings, only on a node that
carries the key. The suite goes from 1087 to 1100 cases. **This is a security release:** with PyYAML up to 6.0.4,
the human output of `kg_validate.py` (also under `--spike`), the projection check of `kg_trace.py` and `kg_migrate.py` build base-60 integers,
and a hostile YAML with long sexagesimal numbers costs quadratic CPU (25.0 s against 1.7 s on a 480 KB graph); the
pinned PyYAML moves to 6.0.5, which fixes CVE-2026-142207. What to do, by channel: with pip, `pip install -U kg-ssot` brings PyYAML 6.0.5, because the package now
requires `PyYAML>=6.0.5` (if you pin PyYAML yourself, move the pin to 6.0.5); with the vendor, reinstall the venv
with `--require-hashes -r vendor/kg-ssot/tools/requirements.txt`; with the image, pull the 4.77.0 one (the one of
4.76.0 carried 6.0.4); the Claude Desktop extension and the pre-commit hook (`kg-ssot-pre-commit`) install `kg-ssot==4.77.0` and get
the same floor; the npm
package does not use PyYAML (its reader is JavaScript, on `ajv` and `yaml`), so nothing changes there. This release declares
`class: security` (`contract_changed: true`, `verdicts_changed: true`), with that CVE in `advisories`.

### Added

- **Contract v4.37: the external event, `x_event`.** A node profile, on any node, judged only when present, with the
  names of the CloudEvents 1.0 core context attributes. It is option B of the event-profile decision (sealed on
  2026-10-30 as «A today, B at the trigger»), brought forward on 2026-12-14 without waiting for the trigger.
  - **Required:** `id`, `source`, `specversion` and `type`, in text that is not empty. A missing one warns as
    `form.required.node.x_event.<attribute>`, and an empty one as `form.range.node.x_event.<attribute>`.
  - **Optional:** `time`, `subject`, `datacontenttype` and `dataschema`, in text that is not empty when present (an
    empty `subject` warns as `form.range.node.x_event.subject`). `time` is an RFC 3339 date-time in quotes, such as
    `"2026-10-30T12:00:00Z"`; otherwise it warns as `form.pattern.node.x_event.time`, and without quotes it warns as
    `yaml.unquoted-date`, the code that already existed.
  - **`null` is absent.** In the CloudEvents JSON format, `null` means the attribute is not set, so a `null` attribute
    warns as `form.type.node.x_event.<attribute>`: leave it out instead. An `x_event` that is not a map warns as
    `form.type.node.x_event`.
  - **Open, and no duplicate check.** Extension attributes pass. Two nodes with the same `source` and `id` and a
    different `x_jti` in `provenance` are a legitimate resend (each signed delivery has its own token), and nothing
    warns.
  - **Three mapping cares, in the manual.** The payload (`data`, `data_base64`) does not go in the node: keep a pointer
    (`provenance.locator` or an `x_` key; `dataschema` stays for the schema) and a `sha256` if needed. `source` is
    never a machine path.
    `time` is a quoted string.
  - **What your gate sees.** The SHOULD contract changes, so the gate prints the `· identity` notice once, and
    `kg_gate.py --update` records the new identity. The new codes look only at the node itself, so they go in
    `INHERIT_SINCE` (v4.37): on an intact node they are inherited debt, not a regression. Measured on 2026-12-14, no
    tracked graph of this repository outside the suite, nor of the core at its head of that day, uses `x_event` as a
    key, so nobody gets new debt today. The JavaScript reader gives the same warnings with no change, because the
    profile is schema only. The suite gains 13 cases in `latest/form/event/`, the six fixtures pre-registered for the
    decision, one full event and the six below: it goes from 1087 to 1100 cases.
  - **Six more fixtures cover the profile in the suite (SAC-1271).** A `time` with no offset, a `time` with a space in
    place of the `T`, an `x_event` that is not a map, and an empty `source`, `datacontenttype` and `dataschema`, each
    with the code the reference reader emits. Before them, only the unit tests caught a reader without these checks,
    so a third-party reader could pass the whole suite without them.

### Changed

- The reference reader's pinned dependencies move to PyYAML 6.0.5 (`tools/requirements.txt`, installed with
  `--require-hashes`), which fixes the merge-key regressions of 6.0.4 and caps base-60 integer parsing (CVE-2026-142207),
  and the PyPI package requires `PyYAML>=6.0.5` (it required `>=6.0.2`), so `pip install -U kg-ssot` brings the fix.
  With 6.0.4, three paths built base-60 integers from untrusted YAML: the human output of `kg_validate.py` on the
  command line (also under `--spike`), the projection check of `kg_trace.py` (the front matter of a page) and `kg_migrate.py` (its profile
  file), with quadratic CPU on long sexagesimal numbers (measured: 25.0 s against 1.7 s for a control of the same size,
  on a 480 KB graph). The gate, the `--format json` output and the MCP server read through the YAML 1.2 core profile
  and were not exposed. The OCI image of 4.76.0 carried 6.0.4. The conformance suite gives the same result as with
  6.0.4.

## [4.76.0] - 2026-12-14

No contract change (it stays v4.36) and no verdict change for any command. The first token of `change.scope` in
`spec/release.json` also accepts `release`, for a change to the release's own metadata, and this release declares
`class: feature` with the scope `release change.scope` (`contract_changed: false`, `verdicts_changed: false`). The
contract identity does not change, and the gate brings no ratchet debt to accept. The tools and their output do not
change. Behind the release, and not shipped with it, each release is now measured on its consumers before it is cut: the
candidate runs the affected families of the core's test bench and its gate, against the vendor in use, and the release
hook refuses the tag without a clean receipt of that run. The definition of `feature` in ADOPTING and in chapter 6
of the manual now says «a new field or value»: a new value in a vocabulary that a consumer reads, as here, is a feature.

### Added

- `change.scope` in `spec/release.json` accepts `release` as its first token, for a change to the release's own
  metadata (such as `spec/release.json`), next to `contract`, `conformance`, `docs`, `packaging`, and `skill`. 4.75.0
  had to write `docs spec/release.json change` for lack of it. A consumer that checks the first token against a closed
  list should add `release`.

## [4.75.0] - 2026-12-13

No contract change (it stays v4.36) and no verdict change for any command: `spec/release.json` gains a `change` object
that declares the release's class for a tool that automates updates, and this release is the first to carry it
(`class: feature`, `contract_changed: false`, `verdicts_changed: false`): a `feature` is new behavior in a tool that
ships, or a new field that a consumer reads on a shipped surface, as this one. The contract identity does not change, and
the gate brings no ratchet debt to accept. What a consumer can see is new: the `change` object in `spec/release.json`
and its section in ADOPTING and in chapter 6 of the manual; the tools, their output and the other files do not change.

### Added

- **`spec/release.json` declares the change class (SAC-1184).** A `change` object at the top says what kind of
  release it is, for a tool that automates updates: `class` (`security`, `breaking`, `contract`, `feature`, `fix`, or
  `cosmetic`, one per release, the highest that applies), `contract_changed`, `verdicts_changed`, `scope` (the tool
  and the flag or view, such as `kg_audit --view profile xlsx`), and `advisories` (the GHSA or OSV id, or a URL, of
  what a `security` release fixes). The release's CI checks the declaration against the previous tag: the class
  matches the version bump, `contract_changed` matches the contract (its version and the name and content of its
  schemas), `verdicts_changed: false` and `cosmetic` match the diff (for verdicts, the contract schemas, the
  strict-profile map, the validator and the gate with their imports, and, conservatively, the suite and the strict
  profile schema; without `kg_i18n.py`, the identity table, `spec/release.json`, `spec/examples/`, or the output
  schemas), and a file under `tools/` or `spec/` that the adopter stops receiving (deleted, renamed, out of `files` or of a
  profile, or moved to `mirror_only`) asks for `breaking`; the suite (`spec/conformance/`), which is for those who
  write readers, only counts in the diff. A `cosmetic` release also changes `spec/release.json` only in `version`,
  `tag`, and `change`, and delivers the same set of files under `tools/` and `spec/`, in `files` and in each profile. A release without the field (every tag before this one) has an undeclared class. The meaning of
  each key is in [ADOPTING.md](ADOPTING.md#read-the-change-class-since-4750).

## [4.74.0] - 2026-12-13

No contract change (it stays v4.36) and no verdict change for any command: in `xlsx`, `kg_audit --view profile` writes
the contract's decimal text as a numeric cell, so a price table sums. The contract identity does not change, and the
gate brings no ratchet debt to accept. What a consumer can see is new: the numeric cells of the `xlsx` output of the
profile view; `csv`, `json` and the other views and commands do not change.

### Changed

- **`kg_audit --view profile`: the decimal text is a numeric cell in `xlsx` (SAC-1138).** Before, every value was a
  text cell, so a price such as `"340.00"` did not sum. Now a value that is text and matches the contract's decimal
  (`^-?[0-9]+(\.[0-9]+)?$`, the pattern of `x_price_item` in v4.35) is written as a number, with the text's decimal
  places as the format (`0.00` for `"340.00"`, `0.000` for `"0.105"`). A YAML number, text that is not decimal
  (`"1,5"`, `"1e3"`), text with a leading zero in the integer part (`"007"`, `"00123"`, a code or a ZIP that would lose its zeros) and a decimal with more than 15 significant digits or more than 30 decimal places (Excel's limit)
  stay text, so no precision is lost silently. `csv` and `json` do not change, and the same graphs still give the same
  bytes.

## [4.73.0] - 2026-12-12

Contracts v4.35 and v4.36, SHOULD only: no graph that passed fails, and no MUST verdict changes. The price table item
gets a canonical profile, `x_price_item`, with only the core that a decision sealed on 2026-12-11 settled, and the
verification profile asks whose the external truth is whenever there is one. `strict-1` does not change. The SHOULD
contract changes, so the gate prints the `· identity` notice once; the new codes are inherited debt on an intact node.
What a consumer can see is new: the `x_price_item` warnings, `form.required.node.x_verification.external_relation`,
and the correction of the gate's inherited debt for a code that repeats in a node. The suite goes from 1068 to 1087
cases.

### Added

- **Contract v4.35: the price table item, `x_price_item`.** An open node profile, on any node: it does not close its
  keys and requires no field, and a profile that is not a map is not judged.
  - **The price is decimal text.** `price`, `unit_amount` and `flat_amount`, in the profile and in each item of
    `tiers`, go as decimal text in quotes (`"0.10"`, `"-1.75"`, `"300"`), in the major unit of the currency. A bare
    number warns as `form.type.node.x_price_item.<field>`: YAML reads `0.1` as a binary float, and `0.1 + 0.2` gives
    `0.30000000000000004`. Text that is not decimal (a comma, an exponent, a currency sign) warns as
    `form.pattern.node.x_price_item.<field>`. In `tiers`, the field is `tiers.unit_amount` or `tiers.flat_amount`.
  - **The item is not rounded, and rounding belongs to billing.** The price has no ceiling of decimal places. The
    mode, the step and the increment of rounding are a rule of the invoice, outside the item, and the contract
    prescribes no mode.
  - **The currency is ISO 4217 in capitals.** `price_currency` is three letters A-Z; otherwise it warns as
    `form.pattern.node.x_price_item.price_currency` (lowercase, such as `brl`) or
    `form.type.node.x_price_item.price_currency` (a number, such as 986).
  - **Free text, and the source in `provenance`.** The category and the other keys are free; the source with its page
    goes in the node's `provenance`, with no new field. Packages, a minimum or maximum with a period, `unit_code` and
    the precedence between validity periods stay out of the profile until a source settles them.
  - **What your gate sees.** The SHOULD contract changes, so the gate prints the `· identity` notice once, and
    `kg_gate.py --update` records the new identity. The new codes look only at the node itself, so they go in
    `INHERIT_SINCE` (v4.35): on an intact node they are inherited debt, not a regression. The gate now counts every
    occurrence of a code in a node when it decides the inheritance, so a node whose three tiers carry a bare number is
    inherited whole. Measured on 2026-12-11, no tracked graph of this repository outside the suite and the test
    fixtures, nor of the core at its head of that day, uses `x_price_item` as a key, so nobody gets new debt today. The
    suite gains 15 cases in `latest/form/price-item/`, six of them from the three synthetic rows the requesting hub
    sent: it goes from 1068 to 1083 cases.
- **Contract v4.36: the external truth asks for its relation.** An `x_verification` with `external_truth` in text that
  is not empty and no `external_relation` warns as `form.required.node.x_verification.external_relation`, in any
  verdict. Without that key, `integrity.verification-diverged-without-third-party` (v4.34) cannot fire, so a
  refutation on a source of the organization itself went unnoticed, which is the case that warning is there to catch.
  The suggestion came from the first adopter of the profile, and a decision sealed on 2026-12-11 made it a warning
  only. An empty, blank or non-text `external_truth` does not ask for the relation.
  - **What your gate sees.** The SHOULD contract changes again, so the `· identity` notice and `kg_gate.py --update`
    cover both versions at once. The code looks only at the node itself, so it goes in `INHERIT_SINCE` (v4.36): on an
    intact node it is inherited debt, not a regression; a touched node is charged, and declaring `external_relation`
    pays it. Measured on 2026-12-11, no node of a tracked graph of this repository outside the suite, nor of the core
    at its head of that day, carries `x_verification.external_truth`, so nobody gets new debt today. The suite gains 4
    cases in `latest/form/verification/`, and five older cases now declare the relation or list the new warning, with
    no verdict change: it goes from 1083 to 1087 cases.

### Fixed

- **CORRECTION: the gate's inherited debt counts every occurrence of a code in a node.** Before, a node counted once
  and was compared with the occurrences of the whole graph, so an inheritable code that repeats in one node came out
  as a false `PIOROU` (worse) 0 → 1 on an intact node. This already happened since v4.32 with
  `form.type.node.x_decision.rejected.item`, one per item of `rejected` that is not text, and it would happen with
  `x_price_item` tiers. Now such a node is inherited debt brought by the contract, and a touched node is still
  charged.

## [4.72.0] - 2026-12-11

No contract change (it stays v4.34) and no verdict change for any existing command: `kg_audit` gains a view that
lays any `x_` profile out as a spreadsheet derived from the graph. The contract identity does not change, and the gate
brings no ratchet debt to accept. What a consumer can see is new: `kg_audit --view profile --profile <key>`, with its
own JSON schema (`spec/audit-profile.schema.json`); the other views and commands do not change.

### Added

- **`kg_audit --view profile`: any `x_` profile as a spreadsheet derived from the graph.** `--profile <key>` gives one
  row per node that has the profile as a map: the fixed columns Graph, Node, Label, Status and Type, then one column
  per key of the profile (a nested map flattened by dot, such as `valid.from`, and a list as text). The XLSX has one
  sheet per source graph (the name sanitized, cut at 31 characters and made unique) and a comparison sheet, ordered by
  `--group-by <field>` or named `All` without it; csv (with formulas neutralized), json (its own schema,
  `kg-ssot.audit-profile/1`, in `spec/audit-profile.schema.json`) and human also work. It fails closed on the MUST of
  every graph that mentions the profile key (rc 2), two keys that fall in the same column give rc 2, and `--questionnaire`, `--column`, `--as-of`,
  `--fail-on-gap`, `--profile` without the view, and a `--group-by` that is not a column give rc 2. The output is
  deterministic. The use case is a price table: each billed item is a node with an `x_` profile, and the spreadsheet
  never drifts from the graph. The profile name is the adopter's choice until the contract has a canonical one.

## [4.71.0] - 2026-12-11

Contract v4.34, SHOULD only: no graph that passed fails, and no MUST verdict changes. The verification profile
(`x_verification`, v4.33) learns whose the external truth is and why a check stayed unverifiable, by a decision sealed
on 2026-12-11 that draws on the international standards on auditing for audit evidence and external confirmations
(ISA 500 and ISA 505). `strict-1` does not change. The SHOULD contract changes, so the gate prints the `· identity`
notice once; the new codes are inherited debt on an intact node. Two things a consumer can see: one SHOULD code is
traded for another (`form.exclusive.node.x_verification` leaves, `form.required.node.x_verification.unresolved_reason`
comes in) next to a new reader warning, and `kg_gate.py --staged` no longer breaks on an excluded graph that cannot be
read.

- **Contract v4.34: `external_relation` and `unresolved_reason`.** Two optional keys in `x_verification`.
  `external_relation` says whose the external truth is: `third_party` (a party outside the organization, such as the
  supplier's invoice or the bank statement), `organization` (internal to the organization: the report of its own
  source system is independent of the query path, but it is not external) or `self` (the author of the delivery); out
  of the enum it warns as `form.enum.node.x_verification.external_relation`. `unresolved_reason` is text that is not
  empty, as in v4.23: why the check stayed `unverifiable`, such as a cut-off, timing or scope gap not yet reconciled, a
  source that is not reachable or does not know the subject, or a doubtful channel; out of form it warns as
  `form.type.node.x_verification.unresolved_reason` or `form.pattern.node.x_verification.unresolved_reason`.
- **`form.exclusive.node.x_verification` leaves, and `form.required.node.x_verification.unresolved_reason` comes in.**
  An external truth at hand does not decide the verdict, and a gap has to be investigated before it refutes. So
  `external_truth` with the verdict `unverifiable` no longer warns by itself: it warns only when `unresolved_reason` is
  missing.
- **The refutation rule, in the manual (chapter 3).** An external truth refutes on its own (`diverged` and `REFUTES`)
  only when three conditions hold together: the source is `third_party` and knows the subject; no path of your own
  contradicts it; and the gap was investigated and is not explained by cut-off, timing or scope, as `divergence`
  records. When the refutation stands only on the external truth and these conditions do not hold, a source of the
  `organization`, or a third party that does not know the subject well, only lowers the confidence; a gap not yet
  reconciled, a source that is not reachable or a doubtful channel leaves the verdict `unverifiable`, with
  `unresolved_reason`. A refutation that stands on something else, such as the check by the independent path, can
  still be `diverged`, and `divergence` says what it stands on.
- **One reader warning, in both readers:** `integrity.verification-diverged-without-third-party`, on a live `evidence`
  (neither `superseded` nor `refuted`) whose verdict is `diverged`, with a non-empty `external_truth` and
  `external_relation` `self` or `organization`: that source does not refute on its own. If the refutation stands on
  something else, such as the independent path, `divergence` says so and the verdict stays; if it stands only on that
  source, lower the confidence or investigate the gap before refuting. It looks only at the node, not at its edges.
  Without a valid `external_truth`, `external_relation` is not compared, and without `external_relation`, nothing
  warns.
- **What your gate sees.** The SHOULD contract changes, so the gate prints the `· identity` notice once, and
  `kg_gate.py --update` records the new identity. The new codes look only at the node itself, which the node hash
  covers, so they go in `INHERIT_SINCE` (v4.34); the removed code leaves it. A baseline that keeps debt per code sees,
  on the same node, `form.exclusive.node.x_verification` disappear and
  `form.required.node.x_verification.unresolved_reason` appear, on a verification with `external_truth`, the verdict
  `unverifiable` and no `unresolved_reason`. On an intact node it is inherited debt, not a regression. If a baseline
  still reports it as worse, add `unresolved_reason` or record it with the reason, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
  --accept-regression "contract v4.34: the unresolved reason replaces the exclusive warning, debt that already
  existed"`. Measured on 2026-12-11: no tracked graph of this repository outside the suite and the test fixtures, nor of
  the first adopter at its current head, carries `external_truth` with the verdict `unverifiable` or uses
  `external_relation`, so nobody gets new debt today. The suite gains 17 cases and loses 1 (the case
  `warn-verification-unverifiable-with-external-truth` became `warn-verification-unverifiable-external-truth-without-reason`):
  it goes from 1052 to 1068 cases.

- **Fix: `kg_gate --staged` no longer breaks on an excluded graph that is not UTF-8.** It decoded every graph in the
  git index before applying the excludes, so a fixture under `*/fixtures/*` that is not UTF-8 gave `GATE BROKEN`
  (rc 2) on every commit with a staged graph. Now an excluded or vendored graph that cannot be read is not judged, as
  in the full mode, and still counts as changed: a judged graph that cites it through `external_edges` and loses the
  end fails with `integrity.dangling-external`, as in the full mode. A judged graph that cannot be read still gives
  rc 2.

## [4.70.0] - 2026-12-11

No contract change (it stays v4.33) and no verdict change for any existing command: the gate gains a mode for the
pre-commit, and the human output of `kg_query --fields` shows the fields asked for. The contract identity does not
change, and the gate brings no ratchet debt to accept. Two things a consumer can see: `kg_gate.py --staged` is new (it
reads the git index, judges the graphs that cite a staged one, and goes with a `.pre-commit-hooks.yaml` that the mirror
carries), and the human output of `kg_query` gains one indented line per field when `--fields` is given.

### Added

- **`kg_gate --staged`, the pre-commit mode.** It judges what the commit carries, read from the git index and never
  from the disk: the MUST of each staged graph against the corpus of the index, the broken external end
  (`integrity.dangling-external`) in every graph that cites a staged one by `external_edges` (a reverse dependent), and
  the debt of the nodes touched since `HEAD` (with `--profile`, when given). Validating only the changed files missed
  the edge that arrives: renaming or deleting a node broke the graphs that point at it with every check green. A
  reverse dependent pays only that code, never its older debt. With no graph staged it stops before reading the corpus;
  an option it does not apply yet is rc 2. Measured on a corpus of 1365 graphs with 5 staged: about 6 s.
- **`.pre-commit-hooks.yaml`** (hook `kg-gate-staged`, `pass_filenames: false`, `always_run: true`) and the
  installable shim `pyproject.toml` it needs, which pins the `kg-ssot` package of the release; `kg_hygiene.py` checks
  the pin against `spec/release.json`. Both go to the mirror only (the pre-commit framework reads the hook from there), not to the vendored kit, and the hook's dependencies install without hash pinning.

### Fixed

- **`kg_query --fields` in the human output.** Until 4.69.0 the fields asked for came out only in `--format json` (in
  `extra`) and in `--format brief`; the human output printed the node and its edges and dropped them, so the
  `parked-triggers` and `dissect-triggers` recipes hid the trigger they exist to show. Now each matched field comes out
  on an indented line under the node, before its edges (`    key: value`), with the key and the value on one line and the value cut
  at 160 characters with an ellipsis. **Visible change:** the human output gains these lines only when `--fields` is given; the node line, the JSON
  and the brief form do not change.

## [4.69.0] - 2026-12-09

No contract change (it stays v4.33) and no verdict change: the reader teaches at run time, and the migrator gains a verb
for dates. The contract identity does not change, and the gate brings no ratchet debt to accept. Two behaviors a
consumer can see change: `kg_validate.py --json OUT` now refuses (rc 2, nothing written) a destination that ends in
`.kg.yaml` or `.kg.json` or is one of the files read, and a folder that does not exist is rc 2 instead of a traceback
with rc 1; and the `message` of `integrity.dangling-from`, `-to`, `-trigger` and `-on` changes text in the
`--format json` verdict (the `code` and the rc do not change).

- **`kg_validate.py --explain CODE [--format json]`.** Explains one code without reading any file: the severity, the
  message, the fix, the example in `spec/examples/` and the section of the Troubleshooting chapter. The severity comes
  from the layer that emits the code, the same split as the output; a code whose form fails in one case and warns in
  another says `MUST or SHOULD`, and a code that only `kg_trace.py` or `kg_criterion.py` emits says `CHECK` and names
  the tool. The example comes from an explicit map (`EXPLAIN_EXAMPLES`); a code with no example of its own points to
  `spec/examples/minimal.kg.yaml`. `--format json` gives the `kg-ssot.explain/1` object. An unknown code, or
  `--explain` mixed with files, another mode, or an option of the verdict (`--schema`, `--should-schema`, `--limit`,
  `--stdin-format`), is rc 2; the option's default written out explicitly (`--limit 50`) passes, because it is the same
  call. `integrity.dangling-from`, `-to`, `-trigger` and `-on` gain a message of their own, and the `message` of those
  occurrences changes text in the `--format json` verdict too; the code and the rc do not change. The Troubleshooting chapter gains the section on the codes of
  the corpus checks.
- **MCP: `kg_schema_help` by `node_type`.** The optional argument (an enum of the 11 types with an example in
  `spec/examples/`, announced in the `inputSchema`) returns `{node_type, example, required, required_when, hints}` for
  that type: the example text, the fields its node requires in the MUST (and the conditional `provenance`, with the
  schema's own `if`), and the fixes that apply to it. Without the argument, the answer is byte for byte the one from
  before. A type outside the enum is a tool error.
- **`kg_migrate.py dates plan|apply`.** Quotes each unquoted ISO date (`YYYY-MM-DD`, with or without a time) in a date
  place of the contract, by text: only the value changes. A date place is matched by its path in the MUST and SHOULD
  schemas, never by the name alone, so `baseline` or `from` inside your own `x_` field is not touched; `YYYY` and
  `YYYY-MM` get quotes only where the schema takes a partial date (`valid_from`). A date in flow style, with an anchor
  or an alias, a block scalar, a value of a date place that is not a date, and an unquoted date outside a date place go
  to the reviewer. `apply` runs the same checks as `methods`, counts the
  warnings that fall and the files with `yaml.unquoted-date` before and after, and a second run writes nothing. On a
  copy of the 7 graphs of this product's corpus with the warning: 320 dates quoted, 4 for the reviewer, the warning down
  from 7 files to 2.
- **Recipe `dissect-triggers`.** `spec/kg-query-recipes.json` gains `dissect-triggers` (`--has x_dissect_trigger
  --fields x_dissect_trigger`), the trigger field of a dissected node, which `parked-triggers` (only `x_park_trigger`)
  never found. They stay two recipes because `--has` repeated means AND. There are now 19 recipes.
- **Limits.** `--explain` answers "unknown code" for `semantic.*` and `ratchet.*` on purpose: those belong to the gate
  and the ratchet, not to the reader. `kg_schema_help` by type gives only the MUST's `required`; the SHOULD of a type
  is in the whole schema. The manual path that `--explain` gives is always the English one, and the manual is not in
  the PyPI package. The example path it gives is in the release and the PyPI package, but not in the `gate` vendor
  profile, which does not carry `spec/examples/`. `kg-migrate` is not an entry point of the package: run `tools/kg_migrate.py` from the release or
  the vendor.
- **Fixed: `kg_validate.py --json` no longer overwrites a graph.** `--json OUT` takes the file to write, so
  `kg_validate.py --json team.kg.yaml` replaced the graph with the spike report, without a warning. A destination that
  ends in `.kg.yaml` or `.kg.json`, or that is one of the files read (the same path resolved, or a hardlink), is now
  broken input (rc 2), and nothing is written. A folder that does not exist is rc 2 with a message too, instead of a
  traceback with rc 1.

## [4.68.0] - 2026-12-09

No contract change (it stays v4.33) and no verdict change. `kg_query` gains named recipes for the questions sessions
ask their graphs, is honest in the rc for `--edge-type`, and closes three gaps found by the same survey. The contract
identity does not change, and the gate brings no ratchet debt to accept. Exit codes of `kg_query` change: an unknown
`--edge-type`, and `--edge-type` where no edge is walked, were rc 0 and are now rc 2; `--edges --edge-type` was rc 2 and
now filters the edges.

- **Changed: `--edge-type` is checked, and an unknown type is now rc 2.** Until now, an unknown, lower-case or
  comma-separated type gave rc 0 and only the center node. `--edge-type` now goes through one point: the valid types
  are the contract's `edge_type` enum (internal and external) plus the types the corpus uses; `A,B` is the same as
  repeating the option; lower case is read as the type, with a warning on stderr; and an unknown type is broken input
  (rc 2), with the value and the valid list. This changes the rc of a call that passed an unknown type, from 0 to 2,
  and that is the point. It holds in `--around`, `--chain` and `--edges` (where `--edge-type` now filters the edges, and
  `--where edge_type=VALUE` is checked the same way). Where no edge is walked (a node query without `--around`,
  `--decision`, `--revisit`), the option is refused (rc 2) instead of ignored. The MCP `kg_query` tool follows; the
  lower-case warning goes in its `hint`.
- **Named recipes: `--recipe`.** `spec/kg-query-recipes.json` (`kg-ssot.query-recipes/1`, in the release) holds 18
  recipes, each a question with the options that answer it. `kg_query --recipe NAME PARAM=VALUE ...` expands one and
  runs it, and the rest of the command line still counts: an option that repeats (`--where`, `--edge-type`) adds to the
  recipe's, and a single-value option (`--limit`) replaces it; `--recipe list` lists them; a `kg_diff` recipe prints the
  command (rc 0). The MCP `kg_query` tool takes `recipe: {name, params}` under the same rule (a list given beside it
  adds, a single value replaces), and its `sort` gains `attention`.
- **Lists of ids: `--ids-file` and `--exclude-ids-file`.** One id per line, `#` for comments. On `--edges`, the include
  list keeps the edges with both ends in it, and the exclude list drops the edges with either end in it. The query echo
  gains `exclude_ids` (`spec/query.schema.json`).
- **`--where` compares numbers and reads the core fields.** `>`, `>=`, `<` and `<=` compare numbers; the keys gain
  `trace`, `impact`, `confidence` and the virtual `label.length`. `--where label.length>280` gives the same count as
  the `form.range.node.label` of `kg_validate`. The degree takes the comparisons too. `impact` and `confidence` are
  numbers with `=` as well (`impact=4.0` matches 4); text, `^=`, `*=` and an operator written backwards (`impact=>4`)
  are rc 2.
- **The short form: `--format brief`.** One line per result (the id and the `--fields`), within `--limit`, and a last
  line `… N more`.

## [4.67.0] - 2026-12-08

No contract change (it stays v4.33) and no verdict change: the reader explains more. Every MUST code of the
conformance suite now comes out with a hint, the hint of the `strict-1` codes shows at the SHOULD level and in
`kg_gate.py --touched`, the suite gains a minimal example per node type (it goes from 1041 to 1052 cases), and the
manual gains the table of which piece checks what, the recipe for editing a graph safely, and «There is no v5». The
contract identity does not change: only the `hint` field of the verdict gains text, and the gate brings no ratchet
debt to accept.

- **Every MUST code of the conformance suite now carries a hint.** The suite exercises 86 MUST codes, and 73 of them
  came out with no `hint` in the verdict; now all 86 do (209 of 209 occurrences, up from 49). The hand-written maps
  (`HINTS`, the profile and provenance hints) still win; after them, `hint_of()` gains a last step by family for
  `form.{required,enum,type,pattern,range,const}.<scope>.<field>`, read from the contract schema that judged the
  text: the `enum` list, the `const` value, the type with its bounds, and the form of a known `$defs` (date, partial
  date, node id, external reference), so the hint does not go stale when the contract changes. It ends by pointing to
  the section of `docs/manual/03-format.md` (the pt-BR one in pt-BR). `integrity.dangling-{from,to,trigger,external,
  external-local}` and `parse.*` gain hints of their own, with the fix. Every new hint has its pt-BR translation. No
  contract change (it stays v4.33), no verdict change, and the contract identity does not change: only the `hint`
  field of the verdict gains text. A test in `tools/test_kg_validate.py` fails if a MUST code of the suite comes out
  without a hint.
- **The hint of the strict-1 codes now shows at the SHOULD level too.** In the human output (`kg_validate.py
  --where`), the five codes that a strict profile charges on a touched node (`form.deprecated.node.provenance.method`,
  `yaml.unquoted-date`, `integrity.bare-decision`, `integrity.untraced-decision`,
  `integrity.superseded-without-successor`, read from `spec/kg-strict-profiles.json`) come out with their hint below
  the warning, before the profile fails them. The other SHOULD warnings stay without the long hint, so the output does
  not grow heavy; `--format json` carries the hint of every code. `kg_gate.py --touched` prints the reader's hint below
  each debt on a touched node. No contract change and no verdict change.
- **A minimal example per node type, in the suite.** `spec/examples/<type>.kg.yaml`, one per `node_type` of the
  contract (11: `entity`, `claim`, `decision`, `question`, `evidence`, `artifact`, `state`, `event`, `rule`,
  `invariant`, `policy`), each a small graph that passes the MUST with no SHOULD warning and conforms to `strict-1`.
  They enter the conformance suite as positive cases in `latest/form/examples/` (the suite goes from 1041 to 1052
  cases); the manifest only takes files from its own folder, so each case is a copy, and a test requires it to stay
  byte for byte equal to the example. The hint of a node field (`form.*.node.*`) now points to the example of the
  node's type.
- **Documentation: which piece checks what, safe editing, and «there is no v5».** Chapter 6 of the manual gains the
  table of the five pieces that check a graph (the MUST and the SHOULD of `kg_validate.py`, the gate ratchet,
  `--touched` and the `strict-1` profile), with what each checks, when it runs and the exact command, checked in a
  demo repository. Chapter 8 gains the recipe for editing a graph safely with today's tools (a branch, the validation,
  retiring with `superseded` or `refuted` instead of deleting, the `kg_diff.py` diff, and undoing through git or the
  `kg_store.py` history), and says what does not exist yet: the patch by node id, the plan validated before it is
  applied, and its revert, planned with no date. Chapter 4 gains the section «There is no v5», with what would reopen one,
  and chapter 9 the question «What does v5 change for me?». The `kg-ssot` skill points to the examples by node type,
  `strict-1` and «there is no v5», and no longer says that the Portuguese method class passes with no warning. All
  with the pt-BR translation.
- **The generated hint follows the rule that failed.** Reviewing the branch, the family hint picks the schema branch by
  the kind of rule: a `pattern` gives the form (never the type), a `range` gives the bounds, an `enum` gives a list
  that is not empty; a field that the next schema explains is read there, and a `form.type` on a list or a map also
  says that a value inside it may be outside the JSON model. The family never joins the `if`/`then`/`else` branches
  of a rule, nor reads a pattern inside a `not`: a field whose rule is conditional or negated (the ends of an
  external edge, `provenance.locator` by its `scheme`, the zero duration of `reverify_every` and `retain_for`, the
  `scheme` of a `node_sha256`) gets a hand-written hint, and a test sweeps the suite for a hint of pattern, enum
  or const that the value it is about already meets (a hint that offers alternatives is held instead by a test over
  the conditional codes), and the date hint says a real calendar date. The references in the hints name the chapter of
  the kg-ssot manual and its path in the full release; the example of a node type is cited only when it has the
  field, and chapters 3, 6 and 8 say that the examples are in the full release and the repository, not in the
  vendor's `gate` profile.

## [4.66.2] - 2026-12-07

No contract change (it stays v4.33) and no verdict change: a fix to the versioned store (`kg_store.py`) and to the run
log of `kg_rituals.py`, which now split JSON Lines records only at `\n`. The `.kg.yaml` contract, its identity and the
conformance suite (1041 cases) do not change, and the gate prints no new notice: there is no ratchet debt to accept.

- **Fix: line separators inside a message no longer corrupt the versioned store.** `kg_store.py` read
  `.kg-store/events.jsonl` with `str.splitlines()`, which also breaks a line at U+2028, U+2029, U+0085, `\x1c`-`\x1e`,
  `\x0b`, `\x0c` and `\r`. `json.dumps(ensure_ascii=False)` leaves the first three raw inside a string, so a `write`
  whose message or author had one of them left a store that then failed every read with "is corrupted: Unterminated
  string". The store now splits its records only at `\n`, and writes U+2028, U+2029 and U+0085 escaped (`\u2028`,
  `\u2029`, `\u0085`), so an outside reader that uses `splitlines()` also reads it. A store written by an older
  version, with those characters raw, reads again with no migration. The git store's `history` had the same split in
  the `git log` output (an author with one of those characters raised a `ValueError`, and one with `\x1f` shifted the
  fields): it now splits only at `\n` and separates the fields with NUL, which the message and the author never
  contain.
- **Fix: the run log of `kg_rituals.py` splits JSON Lines only at `\n`.** An event with U+2028, U+2029 or U+0085 raw
  inside a string (as a JavaScript producer writes it) was counted as `not-json` and ignored. `kg_rituals.py` is in
  the `gate` profile; the `.kg.yaml` contract, the conformance suite and the verdicts do not change.

## [4.66.1] - 2026-12-06

No contract version change (it stays v4.33) and no verdict change: the release surface no longer promises a v5 or a
future MUST. There is no v5 planned (decided on 2026-11-28): the contract stays v4, with the optional `strict-1`
profile. The conformance suite does not change (1041 cases), and `strict-1` does not change.

- **Docs: no v5 promise.** The README, ADOPTING, the manual and the conformance suite README no longer say that a
  warning will fail in v5 or in a future version. The README status says it: there is no v5 planned, the contract
  stays v4, with the optional `strict-1` profile. The Portuguese alias of the `provenance.method` class
  (`form.deprecated.node.provenance.method`) stays a warning in v4, and `strict-1` fails it on a touched node; a
  `method` outside the `<class>: <detail>` form (`form.pattern.node.provenance.method`) stays a warning, and
  `strict-1` does not cover it; `integrity.refutes-unreconciled` stays SHOULD, with no major version planned that
  would make it MUST.
- **Text only in `spec/` and `tools/`.** The descriptions of the SHOULD schema, of `spec/kg-migrate-profile.schema.json`
  and of two fixture manifests change, and so does the hint of `form.deprecated.node.provenance.method` in
  `kg_validate.py` (the alias "still passes; the strict-1 profile fails it on a touched node", instead of "leaves in
  v5"), with its Brazilian Portuguese translation; the Brazilian Portuguese translation of the `form.pattern.node.provenance.method` hint also drops "until v5". No warning code, severity or suite case changes.
- **What your gate sees.** The contract identity is the sha256 of the bytes of the MUST and SHOULD schemas, and the
  description of the SHOULD schema changed, so the identity changes while the contract version stays v4.33. On the
  update, the gate prints the `· identity` notice once and passes; with `--strict-identity` it fails until
  `kg_gate.py --update` records the new identity. No verdict changes, so there is no ratchet debt to accept.

## [4.66.0] - 2026-12-06

No contract change (it stays v4.33) and no verdict change: a fix to `kg_store.py`, asked for by an adopter. The
`.kg.yaml` contract does not change, the conformance suite does not change (1041 cases), and the vendored gate does
not change: `kg_store.py` is not in the `gate` profile.

- **Fix: concurrent creation of a new store.** Several processes opening `kg_store.open_store(..., init=True)` on
  the same new, nested root at the same time no longer fail: the root is created with `exist_ok` (ancestors too), and
  the directory-and-not-a-symlink check still runs after it; in the git store, `git init` runs under the store lock
  (`.kg-store.lock`), and whoever arrives after it finds the `.git` ready. Asked for by an adopter.

## [4.65.0] - 2026-12-05

Contract v4.33, SHOULD only: no graph that passed fails, and no MUST verdict changes. The verification profile, asked
for by an adopter that checks every inference over a data set by an independent path before delivering it, so that a
number derived from a query does not reach a person unchecked, and the graph shows which check ran. `strict-1` does not
change.

- **Contract v4.33: the `x_verification` profile.** On an `evidence` node, the verification of a delivery: `method`
  (how it was checked), `independent_path` (the other query, the other source, or a clean-context verifier that gets
  only the question and the access, never the answer) and `verdict` (`confirmed`, `diverged` or `unverifiable`),
  required; `external_truth` (what it was reconciled against, such as the invoice or a known total), optional and
  absent when there is none; and `divergence` (the gap found, with the number and the unit inside the text), optional,
  and required when the verdict is `diverged`. All are text that is not empty, as in v4.23. `external_truth` with the
  verdict `unverifiable` warns as `form.exclusive.node.x_verification`. Out of form it warns as
  `form.<type>.node.x_verification.<field>`; on another node type as `form.misplaced.node.x_verification`, like
  `x_decision`; in `meta` it is not judged. There is no field for the delivery: it is the edge that leaves the
  verification, with the types the contract already has, `SUPPORTS` for `confirmed`, `REFUTES` for `diverged` and
  `TRACES_TO` for `unverifiable`. The later correction is a new delivery that `SUPERSEDES` the wrong one; until then,
  the `REFUTES` keeps `integrity.refutes-unreconciled` on it when the delivery is in the same graph. With the delivery
  in another graph (the `REFUTES` in `external_edges`), nothing asks for the correction, as with any external
  `REFUTES`. The verification of a measurement (`x_measurement`,
  v4.31) is the same node, with the edge to the measurement node.
- **Two reader warnings, in both readers**, on a live `evidence` (neither `superseded` nor `refuted`) with
  `x_verification`, counting the edges that leave it in `edges` and in `external_edges`:
  `integrity.verification-without-delivery` (no `SUPPORTS`, `REFUTES` or `TRACES_TO` leaves it) and
  `integrity.verification-verdict-edge-mismatch` (`confirmed` with a `REFUTES`, `diverged` without a `REFUTES` or
  with a `SUPPORTS`, `unverifiable` with a `SUPPORTS` or a `REFUTES`). One warning per node.
- **What your gate sees.** The SHOULD contract changes, so the gate prints the `· identity` notice once, and
  `kg_gate.py --update` records the new identity. The form codes of `x_verification` and both warnings look only at
  the node itself and the edges that leave it, which the node hash covers, so they go in `INHERIT_SINCE` (v4.33),
  except an unknown key inside the profile, which has no fixed name. Measured on 2026-12-05: no graph of this
  repository nor of the first adopter, at its pinned commit and at its current head, uses `x_verification`, so nobody
  gets new debt today. Two new suite groups (`latest/form/verification/` and `latest/integrity/verification/`): the
  suite goes from 995 to 1041 cases.

## [4.64.0] - 2026-12-05

Contract v4.32, SHOULD only: no graph that passed fails, and no MUST verdict changes. The decision ledger, asked for by
the first adopter, which records each decision of the day as a dated node, in one graph per month per repository: it
changed a technical rule three times in three days, and nothing in the graph said which decision replaced which.
`strict-1` does not change.

- **Contract v4.32: the `x_decision` profile.** On a `decision` node: `decided_by` (the role or the person with the
  authority to decide), `source_url` (the thread it came from; the URL form is not judged), `rejected` (a list of the
  options left out, one text per item, which can be empty) and `theme` (a slug, the form of `meta.slug`), all required.
  Whitespace alone, Unicode included, counts as empty, as in v4.23. Out of form it warns as
  `form.<type>.node.x_decision.<field>`; on another node type as `form.misplaced.node.x_decision`, like `x_ritual`; in
  `meta` it is not judged. There is no field for what a decision replaces: that is the `SUPERSEDES` edge, from the new
  decision to the old one.
- **One reader warning, in both readers.** `integrity.decision-theme-without-supersedes`: two `decision` nodes `done`
  in the same graph with the same `theme` and no path of `SUPERSEDES` edges between them, in either direction. The
  path counts only the `edges` list and is transitive (`A SUPERSEDES B SUPERSEDES C` covers A and C; two edges into the
  same node do not). One warning per pair, on the newer node: the later `verified_at` when the order is certain,
  otherwise the one declared later. A `superseded` or `refuted` decision, or one that is not `done`, is left out.
- **What your gate sees.** The SHOULD contract changes, so the gate prints the `· identity` notice once, and
  `kg_gate.py --update` records the new identity. The form codes of `x_decision` look only at the node itself, so they
  go in `INHERIT_SINCE` (v4.32), except an unknown key inside the profile, which has no fixed name. The new warning
  depends on the theme, the status and the edges of another decision, so it stays out, like
  `integrity.answered-question-open`: an intact decision that starts to warn because another decision of the same theme
  closed compares as before and asks for `--accept-regression`. Measured on 2026-12-05: no graph of this repository nor
  of the first adopter, at its pinned commit and at its current head, uses `x_decision` or a `theme` key, so nobody
  gets new debt today. Two new suite groups (`latest/form/decision/` and `latest/integrity/decision/`): the suite goes
  from 946 to 995 cases.

## [4.63.0] - 2026-12-04

Contract v4.31, SHOULD only: no graph that passed fails, and no MUST verdict changes. The measurement node, asked for
by the first adopter for the measured adherence of its pipeline: a measurement as a dated fact that a refuter can redo,
not an agent's report. `strict-1` does not change.

- **Contract v4.31: the `x_measurement` profile.** On a node: `metric` (`name`, and an optional `unit`), `window`
  (`from` and `to`, dates or RFC 3339 date-times, the form of `x_criterion.registered_at`), `source` (the command or
  the file the refuter runs again), an optional `fp_sample` (`n` from 1, `false_positives` from 0, and `method`) and
  `contestable_by` (a role, never a person); `metric`, `window`, `source` and `contestable_by` are required. Out of
  form it warns as `form.<type>.node.x_measurement.<field>`; in `meta` it is not judged, like the other node profiles.
  The versioned rule does not change: `x_criterion` and `x_measured_under` (v4.12) stay as they were.
- **Three reader warnings, in both readers.** `integrity.measurement-without-rule` (a node with `x_measurement` and no
  `x_measured_under` with at least one criterion), `integrity.measurement-window-inverted` (`window.from` after
  `window.to`, only when the order is certain: with only one date, the unknown time zone gives a day of slack, as in
  the criterion) and `integrity.measurement-fp-exceeds-sample` (`fp_sample.false_positives` greater than
  `fp_sample.n`).
- **`provenance.scheme: receipt`.** The receipt of a session, with the locator `receipt:<repo>/<session>/<file>`:
  three segments that are not empty, with no slash or space inside and no `..` anywhere. Out of form it warns as
  `form.pattern.node.provenance.locator`. `kg_trace check` counts it as `form_only`, like `pdf`, `media` and `html`.
- **What your gate sees.** The SHOULD contract changes, so the gate prints the `· identity` notice once, and
  `kg_gate.py --update` records the new identity. The three warnings and the form codes of `x_measurement` look only
  at the node itself, so they go in `INHERIT_SINCE` (v4.31): on an intact node, debt they bring is inherited, not a
  regression. Two cases stay out and compare as before: an unknown key inside the profile
  (`form.unknown-key.node.x_measurement.<name>`, which has no fixed name) and `form.pattern.node.provenance.locator`
  on a `receipt` locator, a code that already existed for the other schemes. Measured on 2026-12-04: no graph of this
  repository nor of the first adopter, at its pinned commit and at its current head, uses `x_measurement` or
  `scheme: receipt`, so nobody gets new debt today. Three new suite groups or cases
  (`latest/form/measurement/`, `latest/integrity/measurement/`, and the `receipt` cases in
  `latest/form/provenance-scheme/`): the suite goes from 881 to 946 cases.

## [4.62.0] - 2026-12-02

No contract change (it stays v4.30) and no verdict change: a fix to the `kg_trace.py projection` output from 4.60.0,
reported by the first adopter when it moved its pin to 4.61.0. The `.kg.yaml` contract does not change, the
conformance suite does not change (881 cases), and the rc of the projection does not change.

- **`kg_trace projection`: the `kg:` pages get their own warning buckets.** Since 4.60.0, a page that declares the
  projection by `kg:` only also fed `uncited`, `elsewhere`, `outside` and `superseded_cited`, with nothing to tell it
  from a `projection_of` page. Those entries now go to `kg_uncited`, `kg_elsewhere`, `kg_outside` and
  `kg_superseded_cited` (same shape, additive in `kg-ssot.projection/1`, outside `required`), and the four old keys
  hold only `projection_of` pages again, as before 4.60.0. Warnings only: the rc does not change. The text output
  gives `kg_uncited`, `kg_elsewhere` and `kg_superseded_cited` one line per item, labelled as `kg:` warnings, and
  counts all four in the `kg:` summary line; `kg_outside`, like `outside`, appears only in that count. The `kg:` items
  changed key since 4.60.0: a consumer that reads them from the old keys has to read the new ones, and if you validate
  the output against your own copy of `spec/projection.schema.json`, which has `additionalProperties: false`, update
  the copy.

## [4.61.0] - 2026-11-30

No contract change (it stays v4.30) and no verdict change: candidate 4 of the v5 decision, the last of the final lot
("a short factual label, kept apart from the narrative"), approved as a warning only, at 280 characters, without
failing anything. The warning already exists, with that exact limit: `form.range.node.label`, a SHOULD of the contract
since v2 (`maxLength: 280` on the node's `label`), counted in code points, outside every strict profile. So there is
no new code, no v4.31, and no new debt for anyone; `strict-1` does not change, and there is no `strict-2`.

- **Conformance: the label length does not normalize and does not count graphemes.** Two cases in
  `latest/form/narrative/` pin what the suite already said in prose: a label of 140 letters each followed by a
  combining acute accent (NFD) is 280 code points and does not warn (a reader that counts UTF-8 bytes would see 420),
  and one more letter makes 281 code points in 141 graphemes, which warns (a reader that converts to NFC, or counts
  graphemes, would see 141). The suite grows from 879 to 881 cases; the reference reader and the JS reader pass both.
- **Docs: the direction of the `source_tier` scale is written down.** The manual's format reference (both languages)
  and the skill's contract reference now say that `source_tier` goes from 1 to 10, that 10 is the strongest source and
  3 or less is weak, and warn against the common mistake of reading tier 1 as "primary source". Documentation only,
  with no contract change (it stays v4.30) and no new reader warning: the integer 1 to 10 is already closed by the MUST,
  the two readings that were in use (10 strongest and "tier 1 = primary") share the same values and cannot be told
  apart by a reader, and no graph declares a scale. The schema descriptions are left untouched, because they are part
  of the bytes of the contract identity. This is the documentation fix of candidate 11 of the v5 decision ("tier scale
  declared in the graph"), whose destination stays with the maintainer, measured before building: about one inverted
  reading in 3,366 tiered nodes.

## [4.60.0] - 2026-11-30

No contract change (it stays v4.30) and no verdict change: candidate 15 of the v5 decision, the second of the final
lot, as a tool change of `kg_trace.py projection`, as every change of the projection checker since 4.35.0 has been.
The `.kg.yaml` contract does not change, the conformance suite does not change (879 cases), `strict-1` does not
change, and there is no `strict-2`.

- **`kg_trace projection`: a page with `kg:` declares the projection.** The `kg:` key of a note or a summary, which says
  which graph it came from, is read as `projection_of` for that graph: a page with `kg:` and no `projection_of` is
  checked, and counted in `kg_pages`. A path, a list, or a path followed by a comment (`path — why`) is accepted: the
  pieces that end in `.kg.yaml` or `.kg.json`, a path or a URL, are the graphs (quotes, brackets, a Markdown link and
  trailing punctuation are cut), and the rest is a comment, another URL included. There, nothing fails, so that what
  passed keeps passing: an id that resolves in no graph goes to `kg_missing`, and a `kg:` that names no graph that reads
  goes to `kg_unresolved`, both warnings. In the scan, a page that only `kg:` brings in, and that the checker used to
  skip, never gives rc 2: a front matter that does not read (a comment with `: ` in it, for instance), a body that is
  not UTF-8, or a malformed `projection_ignore` or `projection_faithful` goes to `kg_broken`, a warning, and the page is
  not checked; the separate review caught that regression before the merge. With both keys, `projection_of` rules, and
  a graph of the `kg:` that it does not list goes to `kg_mismatch` (a warning). `projection_faithful` only applies with
  `projection_of`. The five keys are additive in `kg-ssot.projection/1`, outside `required`; a consumer that validates
  against an old copy of the schema, with `additionalProperties: false`, has to update it, as with `superseded_cited` in
  4.46.0.
- **Measured on 2026-11-30, before and after.** On the first adopter, at its current commit: 1 page checked before
  (by `projection_of`), 174 after (173 by `kg:` only), 132 ids in `kg_missing` on 54 pages, 8 `kg:` that do not
  resolve, rc 0 before and after. In this repository: 48 pages before, 73 after (25 by `kg:` only), 5 ids in
  `kg_missing` and 3 in `kg_unresolved`, rc 0 before and after. No page in either has a `kg:` outside its
  `projection_of`. The new pages also feed `elsewhere`, `outside`, `uncited` and `superseded_cited`: in this
  repository `elsewhere` goes from 1 to 63 and `superseded_cited` from 14 to 28, and on the first adopter
  `superseded_cited` goes from 0 to 36; every new entry comes from a new page, and the rc does not change. It is a heuristic: a name between backticks that is not a node (an environment variable) also lands in
  `kg_missing`; list it in `projection_ignore`, or declare `projection_of` to make the page fail on a missing id.

## [4.59.0] - 2026-11-30

Contract v4.30, SHOULD only: no graph that passed fails, and no MUST verdict changes. One reader warning from the v5
decision (candidate 7, the first of the final lot: 7, 15, 11 and 4, one minor each), in both readers; `strict-1` does
not change, and there is no `strict-2`.

- **Contract v4.30: the inverted arrow.** `integrity.inverted-supports` warns on a `SUPPORTS` edge in the `edges` list
  that leaves an assertion (`claim`, `decision`, `rule` or `policy`) and reaches an `evidence` of the same graph. The
  direction of the contract is the evidence supporting the assertion (`evidence SUPPORTS claim`): swap `from` and
  `to`, or, when the assertion only led to the measurement, say so with `TRACES_TO` from the evidence. One warning per
  edge, placed on the edge, since the edge is what gets fixed. The set of assertion types is
  the one the v5 measurement used, without `hypothesis`, which is not in the `node_type` enum; `question`, `entity`,
  `artifact`, `invariant`, `state` and `event` are not judged. Measured on 2026-11-30: 47 edges in the core at
  the pinned commit (the 46 and 47 of the v5 measurement) and 9 edges in 4 graphs of this repository outside the fixtures of the conformance suite, all from a
  `claim`. Reading the 9 by hand: one is a synthetic fixture, and in 7 the `evidence` is an aggregate (the summary
  of a research round, or the evidence a «superação» claim restates), and in one it is an objection the claim feeds;
  there the fix may be another edge, not the swap.
  It is a heuristic, which is why it stays a warning.
- **Declared limit: edges between graphs.** An edge in `external_edges`, or one whose target lives in another file, is
  not judged: the reader reads one file and does not know the `node_type` of a node in another graph. The inverted
  arrow across graphs still passes.
- **What your gate sees.** The SHOULD contract changes, so the gate prints the `· identity` notice once, and
  `kg_gate.py --update` records the new identity. `integrity.inverted-supports` depends on the `node_type` of both
  ends of the edge, and a node's hash sees the edge but not the type of the node on the other side, so it stays out
  of `INHERIT_SINCE` (as `integrity.answered-question-open` did in v4.29; v4.30 goes in `INHERIT_NONE`): where it
  appears, turn the arrow around or accept the debt with the reason, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py
  --update --accept-regression "contract v4.30: inverted SUPPORTS edges"`. A new suite group,
  `latest/integrity/inverted/`, and one older case (`latest/integrity/references/valid-chain.kg.yaml`) that now also
  carries the new warning: the suite goes from 866 to 879 cases.

## [4.58.0] - 2026-11-29

Contract v4.29, SHOULD only: no graph that passed fails, and no MUST verdict changes. Two reader warnings from the v5
decision (candidates 8 and 14), in both readers; `strict-1` does not change.

- **Contract v4.29: the answered question that stays open.** `integrity.answered-question-open` warns on a `question`
  still pending (not `done`, `superseded` or `refuted`) that a node of the same graph already answers, in one of two
  forms: a settled node (not `open`, `refuted` or `superseded`) `SUPERSEDES` it, which is the rule of the radar's
  «answered question» warning, or a `decision` that is `done` `SUPPORTS` it or `TRACES_TO` it. Only the `edges` list
  counts: a node in another graph has no status read here. There is no new edge type (the `edge_type` enum stays
  closed): close the question (`done`; answered is not superseded), or, if it really stays open, say why in the
  narrative and use the edge that says what it is (the question `TRACES_TO` the decision it came from, or `CONSTRAINS`
  when it only refines).
- **Contract v4.29: the trace that is not an anchor.** `integrity.trace-not-a-path` warns on a `trace` with text that
  is not a path, a URL, a node (`kg-node://`) or a list of them (separated by spaces, `·`, commas or semicolons): a
  trace with a command (a pipe, a backtick or `$(` before the first `#` of a piece that is not a URL, or `grep`, `rg`,
  `bash`, `python`, `curl`, `jq`, `sed`, `awk`, `WebFetch` or `WebSearch` between spaces) or with prose. The part before
  `#`, `:` or `?` is what is judged, as in `kg_trace.py`, so `ops/x.sh:257,330` and `docs/a.md:232-233,310-314` are
  paths, and a `|` in the query of a URL is not a command; a letter of any script is a path character. How it was
  measured goes in `provenance.method`, and the place inside the source in `provenance.locator`. No disk is read:
  `kg_trace.py` is still what checks that the path exists. A root file without a dot (`LICENSE`), a bare node id, a
  brace expansion (`docs/x-{a,b}.md`), a repository prefix (`repo:docs/x.md`), the home-directory tilde and a Windows path read as words; after the first `:` of a piece nothing is judged (as in `kg_trace.py`), and an accent written decomposed (NFD, a letter followed by a combining mark) reads as prose. Only an http(s) URL is exempt from the command marks: `/var/log/x.log|sort` is a command.
  It is a lot of real debt: measured on 2026-11-29, it hits 913 of the 3324 nodes of this repository (27%, 37% of the
  traces) and 1673 of the 9507 nodes of the core (18%, 24% of the traces), and a random sample of 20 hits was 20 traces
  that are not anchors (commands and prose). On an adopter's gate it is contract-carried debt (below).
- **What your gate sees.** The SHOULD contract changes, so the gate prints the `· identity` notice once, and
  `kg_gate.py --update` records the new identity. `integrity.trace-not-a-path` reads only the node's own field and is
  contract-carried debt (`INHERIT_SINCE`): on a node unchanged since the baseline, no worsening and no
  `--accept-regression`. `integrity.answered-question-open` depends on the status of another node, which the
  question's hash does not see, so it stays out of that table: where it appears, close the question or accept the debt
  with the reason, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.29:
  answered questions still open"`. Two new suite groups, `latest/integrity/answered/` and `latest/integrity/anchor/`,
  and eleven older cases that now also carry the new warning: the suite goes from 831 to 866 cases.

## [4.57.0] - 2026-11-29

Contracts v4.27 and v4.28, SHOULD only: no graph that passed fails, and no MUST verdict changes. The conditional synonym of `x_term`, the date of the fact declared as absent (`x_valid_from_status`), the opt-in strict profile `strict-1` in `kg_gate.py --touched --profile`, and contract-carried debt, so a new SHOULD code on an unchanged node is not a worsening.

- **Contract-carried debt in the adopter's gate.** The baseline now records the contract version (`contract_version`
  in `contract.json`) and a hash per node (`nodes` in each graph record: the node as `--touched` compares it, plus the
  edges that leave or reach it). A SHOULD code that the contract started to emit after the baseline's version
  (`INHERIT_SINCE` in `kg_gate.py`, today the four v4.28 codes), on a node whose hash matches the baseline's, is
  contract-carried debt: its own report line, no worsening, recorded by `--update` (`inherited` in the graph record)
  without `--accept-regression`, and it may only fall. A baseline written before (no contract version, no hashes) in
  the `.kg-ssot/gate/` folder is completed from the commit that last wrote it: the graphs as they were there give the
  hashes, and the new table of published identities (`spec/kg-contract-identities.json`, generated from the
  `kg-ssot-v*` tags and shipped with the kit) gives the contract version by the identity the baseline recorded, with
  the vendored kit or the package. So whoever updates to v4.28 with the `.kg-ssot/gate/` folder and the git history
  does not need `--accept-regression` for the v4.28 warnings on nodes unchanged since that commit; the command to accept
  is only for the single file `--baseline X.json`, a shallow clone, a baseline that changed since its commit or is in
  no commit, and an identity outside the table, and the gate says why on its own line. Only a code the baseline
  never recorded is carried, and never more than the rise. A new graph, a new or changed node and a code outside the
  table or already known to the baseline's version compare as before. The content of a file cited in `trace` is not in
  the hash. `kg_ratchet.py`, which keeps aggregate counts, does not change. Decided after a Delphi with three adopter
  sessions.
- **Contract v4.28, SHOULD only: the date of the fact declared as absent.** A node can say `x_valid_from_status:
  unknown` (the fact has a date that nobody knows) or `none` (the fact has no date: a rule, a definition, a policy),
  judged only when present; another value warns as `form.enum.node.x_valid_from_status`. Three reader warnings, in both
  readers: `integrity.web-evidence-without-valid-from` (an `evidence` with `impact` 4 or more and
  `provenance.locality: web`, without `valid_from` and without the mark, which silences it on its node),
  `integrity.valid-from-status-conflict` (the mark together with `valid_from`: the date is either known or not; it covers `none` as well as `unknown`, an extension of the sealed guard, because `none` with a date is also a contradiction) and
  `integrity.valid-from-status-none-on-evidence`. `kg_gate.py --touched` now also fails a touched node that carries
  the conflict, and both ratchets (the adopter's gate and `kg_ratchet.py`) count the nodes marked `unknown` as
  `ratchet.valid-from-status-unknown`, per node in any granularity (the gate prints it on a `RATCHET` line, not as a
  SHOULD warning), which cannot grow without `--accept-regression`, so `unknown` never becomes a
  silent mute. A date of access never goes in `valid_from`. New suite group `latest/integrity/date/` and four cases in
  `latest/form/profiles/`: the suite goes from 818 to 831 cases. Nothing that passed fails.
- **Your gate's contract identity changes, and a new SHOULD code arrives.** The SHOULD schema changes, so the gate
  prints the `· identity` notice on the first run after the update and passes, unless you run it with
  `--strict-identity`; `kg_gate.py --update` records the new identity. A web `evidence` of `impact` 4 or more and no `valid_from` gets the
  new code `integrity.web-evidence-without-valid-from` (in the core corpus measured on 2026-11-28: 674 nodes in 88
  graphs). On a node unchanged since the baseline, with the `.kg-ssot/gate/` folder and the git history, it is
  contract-carried debt: its own line in the report, no worsening, and no `--accept-regression`. Only on a new or
  changed node, or in the four cases that still ask for it (the single file `--baseline X.json`, a shallow clone, a
  baseline changed since its commit or in no commit, and an identity outside the table), it is new SHOULD debt that
  fails the ratchet: write the date of the fact, or `x_valid_from_status: unknown` where the source gives none, or
  accept the debt with the reason, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression
  "contract v4.28: web evidence without the date of the fact, debt that already existed"`. A graph without such
  evidence sees nothing new.
- **Opt-in strict profile `strict-1` (gate only, the contract does not change).** `kg_gate.py --touched BASE --profile
  strict-1` also charges, on the nodes touched since the common ancestor of BASE and HEAD, five SHOULD codes that the
  reader already reports: `form.deprecated.node.provenance.method`, `yaml.unquoted-date`, `integrity.bare-decision`,
  `integrity.untraced-decision` and `integrity.superseded-without-successor`. Untouched nodes keep their debt. An
  unquoted date falls on the node whose subtree has it; one outside a node (meta, an edge) is not charged by the
  profile, nor one written only in the stamp (verified_at or verified_against alone do not touch the node), and quoting a date does not touch the node. The profiles live in `spec/kg-strict-profiles.json`
  (`kg-ssot.strict-profiles/1`, validated by `spec/strict-profiles.schema.json`): a published profile is frozen, and a
  new rule goes only into a new profile, so a minor version never changes a profile someone turned on.
  `spec/kg-contract-v4.strict-1.schema.json` is the part that an off-the-shelf JSON Schema validator can check on one
  file (it refuses only the Portuguese alias of the `provenance.method` class); a warning is not a nonconformity. An unknown profile,
  or `--profile` without `--touched`, is rc 2. Nothing that passed fails.
- **The strict profile in the conformance suite, a full report, and a lock on frozen profiles.** A conformance case
  may carry `profiles` (`{"strict-1": true}`): the file conforms to a profile when the codes the reader emits hold
  none of the profile's codes and the profile's schema accepts it; `kg_conformance.py` compares that verdict too, and
  a profile the map does not have is a broken suite (rc 2). The suite judges the whole file, and the gate charges only
  nodes, so an unquoted date only in `meta` fails the suite's profile verdict and is not charged by the gate. Nine new cases in `latest/form/strict-1/`,
  `latest/yaml/strict-1/`, and `latest/integrity/strict-1/`, all `valid: true`. `kg_gate.py --profile-report NAME`
  is a mode that never fails: it lists, per graph and per code, the profile's debt on every node of the corpus, to run
  at every tag and to size the debt before turning the profile on. Which graphs turned a profile on is not measured,
  because the profile is turned on in the adopter's CI and not in the graph; that is left to a design decision. In
  this repository, `spec/kg-strict-profiles.lock` holds, for each frozen profile, the sha256 of its codes and the path
  and sha256 of its schema; the release hygiene fails when a frozen profile changes codes or schema, leaves the map,
  unfreezes, or has a `frozen` that is not a boolean. A line of the lock that is in the newest `kg-ssot-v*` tag carrying
  the file must stay the same (lines are only added), so editing the map and the lock in the same change fails too;
  that anchor applies from the first release that ships the lock. Nothing that passed fails.
- **Contract v4.27, SHOULD only: the conditional synonym of `x_term`.** A synonym takes `scope.level: condition` with
  `scope.when`, a list that is not empty of conditions `{field, equals}` that must all hold (OR is two synonyms with the
  same literal); the issuing body is the condition with the conventional name `issuer`. A `when` with another `level`
  warns as `form.misplaced.node.x_term.labels.scope.when`, and the same `field` twice in one `when` as
  `integrity.term-condition-field-duplicate`, in both readers. `kg_vocab.py lookup --when field=value` (repeatable) and
  `when` in the MCP `kg_terms` give the context; without it a conditional synonym does not resolve, and the exports
  keep it out of the plain SKOS labels and of the Ossie synonyms (`kg:conditionLabel` in SKOS-XL). A reader from before
  v4.27 reads `condition` as an unknown level, which never resolves: it fails closed (it still applies a `when` under
  `level: domain` everywhere, which is why that form warns). A `case` next to the `when` restricts too. The suite goes from 787 to 809
  cases. Nothing that passed fails.
- The reference reader's pinned dependencies move to PyYAML 6.0.4 (`tools/requirements.txt`, installed with
  `--require-hashes`), which ships wheels with libyaml for Python 3.15. The conformance suite gives the same result
  as with 6.0.3.
- The manual tells whoever writes their own reader to list both `*.kg.yaml` and `*.kg.json` when walking a corpus
  (chapter 7, Write a reader). A reader that lists only `*.kg.yaml` is blind to the graphs in the JSON profile.

## [4.56.1] - 2026-11-22

No contract change: the gate now measures the `.kg.json` graphs it used to skip.

- **`kg_gate.py` measures the tracked `.kg.json` like the `.kg.yaml`** (a field report on 4.56.0). Up to 4.56.0 the
  gate, with its baseline and with `--touched`, returned rc 0 without ever reading a `.kg.json`: the baseline did not
  ask for its record and the output did not list it, while `kg_validate.py` measured the same file. A new graph in
  `.kg.json` got in with no gate looking at it, and `kg_migrate.py format --to json` (4.56.0) encourages the format.
  Now a `.kg.json` is read by the `kg_validate.py` reader under the contract's JSON profile and goes everywhere a
  `.kg.yaml` goes: the corpus with the same default excludes (`*/fixtures/*`, `docs/materials/*`, the vendor) and
  `--exclude`, the baseline (`--update` writes its record; a new one without a record is judged as a new `.kg.yaml`
  is), `--granularity node`, `--touched` (a changed `.kg.json` is compared node by node, and its base is read under the
  JSON profile too), the output, `--sources`, `--private-repos`, and `--rituals-overdue`. The external end of an
  `external_edges` entry in a `.kg.json` is now checked by the gate as well (`integrity.dangling-external`). The
  classification checks already read both formats. A tracked `.kg.json` that is not UTF-8 is broken input (rc 2),
  as an unreadable `.kg.yaml` already was.
- **If you already track `.kg.json` files, the ratchet sees new graphs on the first run after the update.** One that
  passes MUST and carries no SHOULD debt passes, and `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` records
  it. One that raises the SHOULD debt or fails MUST fails the run: fix it, or record it as inherited debt with the
  reason, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "the .kg.json graphs entered the
  gate: debt that already existed"`. To keep a file out on purpose, use `--exclude GLOB`. A repository without
  `.kg.json` sees nothing new.
- "`external_edges` cannot be used in the JSON profile" (the same report): they can. The contract allows them in a
  `.kg.json`, pointing to a `.kg.yaml` or to a `.kg.json` (the suite case
  `latest/integrity/external-corpus/valid-corpus-json-to-json.kg.json`), and `kg_validate.py --corpus <root>` checks
  the end. What was missing was the gate measuring the `.kg.json` that points.

## [4.56.0] - 2026-11-21

Contract v4.26, SHOULD only: nothing that passed fails, and no MUST verdict changes.

- Contract v4.26: the canonical profile `x_processing_purpose`, in `meta` only and judged only when present and only
  by its form: the purpose of processing of the data the graph holds, as a pointer to a vocabulary with a pinned
  version. The contract carries no catalog of purposes; the meaning stays in the vocabulary, an external one such as
  the DPV (Data Privacy Vocabulary) of the W3C, or your own. It is a list that is not empty of items `{ref, scheme,
  release, label}`: `ref` is required, an `https://` IRI in a simple form (for an external vocabulary) or the
  `<path>.kg.yaml#<id>` (or `.kg.json`) form of `externalRef` (for an `x_term` node of your own vocabulary in the same repository);
  `scheme` is required, a slug as in `x_term.scheme`, with no dot, so it carries no version; `release` is the `https://`
  IRI of the dated release of the vocabulary, required when `ref` is an IRI, because the release is what pins the
  version; and `label` is optional text that is not empty, never personal data, since it goes to git. The item is
  closed: another key without `x_` warns as `form.unknown-key`. Out of form it warns as `form.type`, `form.range`,
  `form.required`, or `form.pattern` on `meta.x_processing_purpose` and its keys; on a node, as
  `form.misplaced.node.x_processing_purpose`; on an edge it is a free `x_` key. The IRI form uses the explicit whitespace
  class of v4.23, not `\s`, which differs between the Python and JavaScript regular expressions: U+FEFF anywhere in `ref`
  or `release`, or a `label` made only of whitespace and U+FEFF, warns, and U+0085 passes, in both readers. Declared limits: only the form of a local `ref` is
  judged (whether the file and the node exist is not checked), the IRI itself is not validated, a `label` of invisible
  characters passes as text, and a repeated item does not warn. Both readers give the same verdict; the suite goes from
  745 to 787 cases (`latest/form/purpose/`).
- **Your gate's contract identity changes.** The SHOULD schema changes, so the gate prints the `· identity` notice on
  the first run after the update and passes, unless you run it with `--strict-identity`; `kg_gate.py --update` records
  the new identity. A graph that already carries an `x_processing_purpose` out of form, or on a node, sees new SHOULD
  debt and fails the ratchet: fix the form, or accept it as baseline with the reason, `python3 -I -B
  vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.26: the purpose of processing, debt that
  already existed"`. A graph without the key sees nothing new.
- `kg_migrate.py format --to json [--apply] [--json] [--root DIR] [--repo-name NAME] GRAPH...`: a graph moves from `.kg.yaml` to
  `.kg.json`, and who cites it follows. The graph goes through the contract's parse, is written as JSON, and is read
  back by the reader in the JSON profile; the document must come back equal. A value JSON cannot hold, a destination
  that already exists, and a graph that git does not track or that has uncommitted changes refuse the graph; comments
  do not go to JSON, and the plan counts them. Every string value of a tracked graph that starts with the old path
  (alone, followed by `#`, or followed by `:` and a digit, also in the `<repo>:<path>` form) is rewritten by text,
  occurrence by occurrence, so comments and quoting stay; a path in the middle of prose stays and is counted, and the
  files outside the graphs that mention the path are listed for review by hand. The gate runs on every file touched,
  before and after, with the corpus: no file may gain a MUST code or a SHOULD warning, and a citer that cannot be
  rewritten refuses the graphs it cites. `plan` (the default) writes nothing; `--apply` is a transaction: it checks that
  every write can happen, moves the graph with `git mv`, and undoes everything if a move or a write fails. rc 0 on a
  plan or a clean apply, 1 when `apply` refused a graph, 2 on broken input (manual, chapter 5).
- Fixed: relative links that a vendored copy of the release could not resolve, which an adopter's documentation
  checker flagged in `vendor/kg-ssot`. The demo GIFs of the README live in `docs/demo/`, which only the public
  repository carries, and now point to it by absolute URL; in the Brazilian Portuguese manual, the personal data anchor
  of chapter 5 and the `SECURITY.md` link of chapter 6 now resolve.

## [4.55.0] - 2026-11-18

Contract v4.25, SHOULD only: nothing that passed fails, and no MUST verdict changes.

- Contract v4.25: the canonical profile `x_ritual`, the agent ritual, on a `rule` or `policy` node, judged only when
  present and only by its form, never by the clock. `purpose` (text that is not empty), `kind` (`deterministic` or
  `judgment`), `autonomy` (`notify` or `act`), and `emits` (the CloudEvents `type` of each run, with a reverse-DNS
  prefix) are required; `sources` and `delivery` (lists of `{channel, ref}` and `{channel, to}`, with `channel` a slug
  and no list of values), `promote` (`on_failure`, `on_change`, or `every_run`), and `calendar` are optional. The
  judged cadence is the node's own `reverify_every` or `reverify_on`, which `kg_validate.py --due` already reads: with
  the profile, a node with neither warns as `form.required.node.x_ritual.cadence`, and a node without `owner` as
  `form.required.node.owner`. `calendar` is `{rrule, dtstart, tz}`: the RFC 5545 RRULE value in a strict subset
  (uppercase, `FREQ` first and once, the 14 names of the grammar, no part repeated, never `COUNT` with `UNTIL`, the
  ranges, and the rules between parts of the RFC prose), with every rule warning as
  `form.pattern.node.x_ritual.calendar.rrule`; `dtstart` in the basic RFC 5545 form, on the calendar; and `tz` in the
  form of an IANA time zone name (the rule of the tz database's `theory.html`: parts of up to 14 characters separated
  by `/`, none starting with `-`, never `.` or `..`, and never `Etc/Unknown`; the profile also asks each part to start
  with a letter or `_`, as every name in the database does, which rules out an offset such as `+0300`, while `UTC-3`,
  `GMT+3`, and `EST5` still pass by their form). The year `0000` warns in `dtstart` and `UNTIL`, as in every date of the
  contract, a declared departure from the RFC grammar. `tz` with a UTC `dtstart` warns as `form.exclusive.node.x_ritual.calendar`, and a local `dtstart` without
  `tz` as `form.required.node.x_ritual.calendar.tz`. Whether the zone exists in the database is not judged: it depends
  on the machine. On another node type, the profile warns as `form.misplaced.node.x_ritual`. The patterns are generated
  from a table of the grammar, with no lookahead and no new dependency. Both readers give the same verdict; the suite
  goes from 621 to 745 cases (`latest/form/ritual/`, with the 53 distinct RRULE values of the RFC 5545 examples as a
  valid case).
- **Your gate's contract identity changes.** The SHOULD schema changes, so the gate prints the `· identity` notice on
  the first run after the update and passes, unless you run it with `--strict-identity`; `kg_gate.py --update` records
  the new identity. A graph that already carries an `x_ritual` out of form, or on a node that is not `rule` or
  `policy`, sees new SHOULD debt and fails the ratchet: fix the form, or accept it as baseline with the reason,
  `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.25: the agent ritual, debt
  that already existed"`. A graph without the key sees nothing new.
- `kg-mcp --serve-ref REF`, only with `--backend git` and `--read-only`: the store serves exactly the tree of a ref of
  the clone (`git ls-tree` and `git cat-file`), not its working tree, which the git store read until now (the tracked
  names of `git ls-files`, with the text from the disk, uncommitted changes included). A branch (`refs/heads/NAME` or
  `NAME`) is served while the `HEAD` of the clone descends from it (`git merge-base --is-ancestor`); a tag
  (`refs/tags/NAME`) is served at the exact tree of `NAME^{commit}`; a pattern with one `*` (`refs/tags/hub-v*`) serves
  the highest semver version, by the semver precedence, and a tag outside semver does not count. The ref is read again
  when `HEAD`, `packed-refs`, a loose ref, or the signers file changes; a ref that no longer verifies closes reading,
  as an invalid area policy does, and it reopens when the ref verifies again, without falling back to an earlier tag.
  `kg_history` and `kg_get` with `ref` stop at the served commit. A ref that does not verify at startup is rc 2, even
  with `--store-optional`; in the "behind a proxy" profile, the rule holds for every area, and each shared area of the
  policy that exists must serve the ref at startup. Nothing is written in the clone.
- `kg-mcp --verify-signers @FILE`, only with `--serve-ref` and required for a tag: the git `allowed_signers` file. The
  tag must be annotated and carry a valid SSH signature (`git -c gpg.format=ssh -c gpg.ssh.allowedSignersFile=FILE
  verify-tag`), with its own name in the `tag` header of the signed object; with a branch, the tip commit is checked
  with `git verify-commit`. A missing or invalid signature does not start (rc 2) or closes reading. GPG and X.509 are
  out of this version, and the file must stay outside `--root`.
- `kg-mcp --secret-file @FILE`, exclusive with `--secret-env`: the shared secret read from a file with the rules of the
  `@FILE` of `--area-policy-digest` (one line, blanks at both ends ignored, up to 4,096 bytes, UTF-8 BOM accepted,
  UTF-16 refused with the hint to save it as UTF-8), read again when the file changes. A file that breaks while the
  server runs closes it (401 for every request) until it is valid again. The value never shows in output or errors.
- `kg-mcp --serve-state DIR`, required with a tag pattern: the version floor. The highest version already served is
  kept outside the clone and outside `--root`, and a lower one is never served, also after a restart, so deleting the
  highest tag on the remote (and fetching with `--prune-tags`) does not roll the readers back. A pre-release does not
  count in a pattern.
- The served mode is hardened: the `.git/config` of the clone cannot change the program that verifies the signature or
  run code (the server fixes `gpg.ssh.program`, `gpg.minTrustLevel`, the GPG and X.509 programs, `core.fsmonitor`,
  `core.hooksPath`, `core.pager`, `diff.external`, and more on the command line); `git replace` and grafts do not change
  the content after the check (`GIT_NO_REPLACE_OBJECTS`, an empty graft file), and a clone with grafts, a shallow one,
  or one that borrows objects from outside is refused; the signature checked is the block of the last `-----BEGIN`
  line, which must be SSH. Each git has 30 seconds, and a failure to run closes only that answer, without being
  recorded against the ref. Each request reads one snapshot of the ref.
- The served mode fetches nothing and runs no command of the clone: git runs with `GIT_NO_LAZY_FETCH` and
  `protocol.allow=never`, and a partial clone (`extensions.partialClone` or a promisor remote), a linked worktree
  (`.git/commondir`), and a symbolic link in `.git` are refused, like grafts, a shallow clone, and outside alternates.
  `git` and `ssh-keygen` are run by the absolute paths found at startup. The floor is written under a lock, keeping
  the highest, and on the same precedence only the same tag (name and object) is served; a state directory or file
  that the group or others can write is refused. Declared: the floor is trust on first use, and a branch has none.
- The served mode needs a git that honors `GIT_NO_LAZY_FETCH` (2.45.1, or 2.39.4, 2.40.2, 2.41.1, 2.42.2, 2.43.4,
  2.44.1), proved at startup in a temporary repository; every protocol git knows is fixed to `never` by name, since a
  `protocol.<name>.allow` in the clone would win over `protocol.allow`; and the partial clone is refused at every
  request, so a promisor put in an included file after startup closes reading.
- Chapter 6, step 5: serving the signed hub tag as a systemd service, with `LoadCredential=` for the policy, its digest,
  the secret, and the `allowed_signers` file, with `StateDirectory=` for the floor and a fetch without `--prune-tags`.
- The rhythm report, `kg_validate.py --rituals WHEN [--runs FILE]... [--grace PT30M]`: outside the verdict, like
  `--due`, it lists per `owner` each ritual (a node with `x_ritual`) with an open failure, never run, late (by the
  cadence, or by the calendar), by event only, or on time, with the last run and the next one. `WHEN` is a date or an
  RFC 3339 date-time. It reads the graph (`verified_at`, which has day precision, and the `evidence` runs with
  `TRACES_TO` to the ritual) and, with `--runs`, the executor's run log: the CloudEvents of each run, with `type` equal
  to `emits` and `subject` equal to `<meta.id>#<node id>`, and two extension attributes of KG-SSOT, `kgssotoutcome`
  (`pass`, `fail`, or `error`) and `kgssotstarted` (the run covers the occurrence it started in). The log gives the
  hour, so an hourly ritual is measured with it. With the calendar expanded, the calendar decides lateness (the cadence
  counts calendar days and does not know the weekend); without it, the cadence does. The
  calendar is expanded only with the new `rituals` extra (`python-dateutil`, `pip install "kg-ssot[rituals]"` or
  `tools/requirements-rituals.txt` with hashes), and only after it passes the form of the SHOULD; without the extra,
  the report says lateness is by the cadence only. The JSON is the new `kg-ssot.rituals/1` (`spec/rituals.schema.json`);
  `kg-ssot.due/1` does not change.
- `kg_gate.py --rituals-overdue [--as-of WHEN] [--runs FILE]... [--grace PT30M]`, off by default: fails (rc 1) when a
  ritual is overdue. It reads the clock, so it stays out of the verdict and the baseline, and does not go with
  `--update` or `--touched`; run it in a scheduled job.
- The contract does not change with the report: `x_ritual` is still judged only by its form. The examples of a ritual
  from Monday to Friday in chapters 3 and 8 now use `reverify_every: P3D`, the longest gap between two runs (Friday to
  Monday), as chapter 3 defines it.

## [4.54.0] - 2026-11-17

Contract v4.24, SHOULD only: nothing that passed fails, and no MUST verdict changes. What changes for an
adopter: the area policy of the `kg-mcp` and of `kg_gate.py --classification-floor`, where a policy with `levels` that
leaves a shared area out of `ceilings` is now invalid. Give each shared area a ceiling before you update.

- Contract v4.24: the canonical profile `x_downgrade`, in `meta` only and judged only when present and only by its
  form: the trail of the level downgrades of the whole graph, a list that is not empty of entries with `from` and `to`
  (levels), `reason`, `approved_by`, and `ref` (text that is not empty), and `date` (a calendar date). Out of form it
  warns as `form.type`, `form.range`, `form.required`, or `form.pattern` on `meta.x_downgrade` and its keys; on a node,
  as `form.misplaced.node.x_downgrade`. Both readers give the same verdict; the suite goes from 597 to 621 cases
  (`latest/form/downgrade/`).
- `kg_gate.py --classification-downgrade --area-policy FILE`, off by default, in both modes, with or without the floor
  and the citation check: fails (rc 1) a drop of the level of a graph against the base without its trail. This is the
  design chosen for the gap "The level is declared, not checked": lowering the label is an act with a reason, a second
  person, and a reference. The base is that of `--touched` (against the git index) or, in the ratchet mode, `--base REF`
  (the common ancestor of `REF` and `HEAD`, against the checkout). A changed graph is paired with the base by path, by
  `meta.id`, and by the rename git detects with rewrites broken (`-B -M`, so a graph moved over an existing path counts); the
  level at the base is the highest among the pairs. A graph deleted and recreated under another path and `meta.id`,
  diluted below git's similarity, is not paired (declared, for the content detector). On a drop, the last entry of `meta.x_downgrade` must record it (`from` and `to` equal to
  the two levels, the texts not empty, a calendar `date`) and be appended after the trail of the base, which stays as
  it was, and its `approved_by` must not name, by e-mail or name and without case, the author or the committer of a
  commit that changed the level since the base, nor the identity about to commit. An unknown level now
  fails; an unknown level at the base counts as the highest. The output names the file and the levels, never the
  reason, the approver, or the reference. Without a base, without `--area-policy`, with `--update`, `--base` with
  `--touched`, and `--base` alone are broken input (rc 2). The gate does not authenticate the approver: the review of
  the pull request, with branch protection and `CODEOWNERS`, is the lock (manual, chapter 6, step 7). What stays out: a
  graph born with a low label, or copied to another repository, has no base to compare with (the gap "A level that
  starts too low is not checked"); the content detector comes later.
- **Your gate's contract identity changes.** The SHOULD schema changes, so the gate prints the `· identity` notice on
  the first run after the update and passes, unless you run it with `--strict-identity`; `kg_gate.py --update` records
  the new identity. A graph that already carries an `x_downgrade` out of form, or on a node, sees new SHOULD debt and
  fails the ratchet: fix the form, or accept it as baseline with the reason, `python3 -I -B
  vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.24: the downgrade trail, debt that already
  existed"`. A graph without the key sees nothing new.

- `kg_trace.py` (and so `kg_gate.py --sources` and `--classification-cites`, which use the same resolver): a trace or a
  `provenance.source` is now read without the `<>` around it (the URI delimiter of RFC 3986, appendix C) and without the
  `kg-node://` prefix of the contract's scheme, and the path stops at a `?` (a query), as it already stopped at `#` and
  `:`. `<docs/a.md>` and `docs/a.md?plain=1` resolve, where before they were `not_path` and went unjudged, and
  `kg-node://docs/a.kg.yaml#N` (also `kg-node:///…`) resolves, where before it was `absolute`; `<https://…>` is
  `absolute`. **A tighter check:** the same forms naming a file that does not exist (`<docs/gone.md>`,
  `docs/gone.md?x`) were `not_path` (rc 0) and are now `missing` (rc 1, `integrity.trace-target-missing`), and so are
  `kg-node://docs/gone.md` and `kg-node:///docs/gone.md`, which were `absolute` (rc 0). The output
  of `kg_trace.py check` on this repository and on the framework's corpus is byte for byte the same before and after.
  A target that resolves only after normalizing (`docs//x`) is still not read.

- `kg_gate.py --classification-cites --area-policy FILE`, off by default, with or without `--classification-floor`:
  fails (rc 1) a graph that cites, in a structured field, a tracked graph of a higher level than its own, in the order
  of the policy's `levels`. This is the design chosen for the gap "No redaction node by node": the node more sensitive
  than its graph goes to a graph of its own, and the lower graph may not point at it. The fields read are both ends
  of `external_edges`, `trace`, `provenance.source` and `provenance.locator` (text, list or map, any `scheme`) and the
  `criterion` of `x_measured_under`; a value that mentions a graph is resolved by the resolver of `kg_trace.py` (one
  source for both), and a citation that resolves in more than one place is judged by the highest level among them.
  Free text is not read. Higher citing lower passes. The output names both files and levels, never the cited id. An unknown level at
  either end and a citing graph that does not parse fail closed; a value with the form of a relative path that does
  not resolve fails too (deny by default), and a value that is exactly the path of a graph in the git index resolves to
  it (with an accent, a space, `+` or `@` too); every value read is also scanned for the path of each graph of the
  index (from the root, the graph's folder and its parent, without case), with a path boundary (the rule of a secret
  scanner), and each graph found is judged by its level, a citation of an old revision by the level of today. The scan
  never lifts the fail-closed rule, except when the whole value, without the boundary punctuation at its ends, is
  exactly a graph of the index (a path with a full stop). Prose that names no graph, a value that names only the citing
  graph, every URL, an absolute path (a Windows one included) and a `private-cite:` marker are counted and not judged. With `--touched`, only a pair with a changed end, read from the index. `--area-policy`
  now goes with either option, and an empty one is broken input (rc 2). Not with `--update`. Without the option
  nothing changes. Chapter 5 documents it ("Citations between levels"), and chapter 6 gains the step "Separate the
  sensitive node"; the gap becomes "No label by node, by design", with what stays out (a node labelled inside a lower
  graph, free text, a citation to another repository). No contract change.

- Area policy: with `levels`, every shared area has a ceiling (deny by default). The canonical area and each group
  (and so every area a role reads) must be a key of `ceilings`; a policy that leaves one out is invalid, with
  `ceilings: with levels, every shared area has a ceiling; without one: AREAS`, which names each area without one, in
  alphabetical order. Before, such an area was not judged and served every level to everyone who read it, an unknown
  level and a file that does not parse included. **Behavior change:** a policy that loaded in 4.53.0 can now be
  refused. The `kg-mcp` does not start with it (rc 2, `--area-policy did not load`), one already running closes on the
  next reload (no shared area is served until the file is fixed, and nobody writes if the last valid file had
  `roles`), and `kg_gate.py --classification-floor` stops with `GATE BROKEN` (rc 2) before judging any graph. This
  holds even if you use the policy only for the floor of the gate and never run the `kg-mcp`. What to do: give every
  shared area a ceiling; for an area that should serve every level you know, use the last of `levels` (an unknown
  level is then hidden there too). The `kg-mcp` also refuses, outside the reader, to serve a shared area without a
  ceiling under a policy with `levels`. A policy without
  `levels` (no classification) and the identity's own area are unchanged. The gap "An area without a ceiling serves
  every level" leaves the list of chapter 6, and chapters 5 and 6 state the rule and the message.

- Area policy pinned by digest: `--area-policy-digest sha256:HEX|@FILE`, new and optional in `kg_gate.py` (with
  `--area-policy`) and in `kg_mcp.py` (with `--area-policy`), and `python3 -I tools/kg_policy.py digest FILE`, which
  prints the digest of a policy (rc 0) or why it is invalid (rc 2). The digest is the SHA-256 of the canonical JSON of
  the policy as the reader sees it: formatting, key order, the order and repetition of group members, of a role's
  `read` and of a member's roles, and the case of an e-mail do not change it; the order of `levels`, a ceiling, a
  member, a role, and the `default_level` do. Pin the same value, a literal or a committed file read with `@FILE`, at
  both ends: a policy with another digest stops the gate with `GATE BROKEN` (rc 2) before it judges any graph, with no
  digest in the message (a CI log can be public), keeps the `kg-mcp` from starting (rc 2), and, changed while the
  server runs, closes reading like an invalid policy once the file's stamp changes. Both ends must run the same
  release. With the package, the command is `python3 -m kg_ssot.kg_policy digest FILE`. A UTF-8 byte order mark in
  the `@FILE` is accepted, and a UTF-16 file is refused with a hint. A
  malformed value, and the option without `--area-policy`, are broken input (rc 2). Without the option nothing
  changes. The gap "Nothing checks that the gate and the server read the same policy" leaves the list of chapter 6,
  which now recommends pinning; whoever does not pass the option still has no check.

- The manual gains an end-to-end guide to sensitivity classification, in chapter 6 ("Classify by sensitivity, end to
  end"): choose the levels, mark `x_classification`, write one area policy with ceilings and roles, turn on
  `kg_gate.py --classification-floor` in CI, and serve with `kg-mcp --area-policy` under the same file. It says what
  the audit package does not do (`kg_audit.py` reads no level and no audience) and lists the gaps found against
  this release, each marked as measured or stated: a level that is declared and never checked against the content, no
  redaction node by node, free text that is not cut, no check that the gate and the server read the same policy or that
  the floor sits above the ceiling, an excluded path that the floor does not judge, a graph that enters and leaves a
  branch and stays in its history, the ceiling applied only in the behind-a-proxy profile, the own area without a
  ceiling, the history that lists a more sensitive
  version, and a role ceiling that another grant overrides. Chapter 5 no longer marks roles as unreleased: they shipped
  in 4.50.0. No tool changes.

- The end-to-end guide of chapter 6 closes the design of the classification with two new parts. "Who reads through
  what" declares the rule: a reader who is not a developer reads only through the `kg-mcp` over HTTP behind an
  authenticating proxy, with the identity set by the proxy from a verified e-mail, never by the client; the
  command-line tools (`kg_query.py`, `kg_trace.py`, `kg_diff.py`, `kg_prov_export.py`), the audit package
  (`kg_audit.py`), and the `kg-mcp` over stdio or with a single store are for developers only, out of reach of a
  business role. A ceiling for those tools is a later improvement, pulled by demand. "Out of the first version" lists
  three choices left out, each with what reopens it: a label per node (a repeated measurement that meets both
  conditions registered before it), a deny per person and precedence between roles (the first adopter who needs it),
  and the purpose of the processing under data protection law (an open question of its own, based on the retention the
  contract already has, with the limit that the git history keeps every version). No tool changes.

- `kg_vendor.py update --verify-attestation` now tells apart a Sigstore verifier that did not start from a release that
  did not verify. When `gh attestation verify` fails with `no valid Sigstore verifiers could be initialized` or
  `error creating Sigstore verifier` (it could not write its TUF cache, as in a sandbox with a read-only home), the
  message says the check did not run, that this says nothing about the release, and to set `XDG_CACHE_HOME` to a
  writable folder and run again. Still rc 2, and the vendor is untouched; any other failure keeps the old message.

## [4.53.0] - 2026-11-16

No contract change: no MUST or SHOULD verdict changes.

- `kg_audit.py` fails closed on a graph that fails the MUST of the contract. Before, it built the package without
  validating the graph and recognized evidence only through `SUPPORTS` or `TRACES_TO` edges: an edge whose `edge_type` is
  outside the enum (`ANSWERS`, or a truncated `SUPPORT`) made the evidence vanish from the package, showed a false
  `no-confirmed-evidence` gap, and exited with rc 0. Now it checks the graphs the package reads (those with
  `x_questionnaire`, the answers `DEPENDS_ON` pulls, and the graphs with an edge touching them) with the reference reader,
  external ends included when their graph was loaded; a graph with no relation to the package does not block it, and a graph that parses but fails the MUST is
  broken input: rc 2, no package, and one line per graph on standard error with its codes. This changes documented
  behavior: a confirmed piece of evidence whose `verified_at` is not a date used to come out as an
  `evidence-unstamped` gap, and now stops the package, because that `verified_at` already fails the MUST. A graph that
  does not parse still comes out in `unreadable` with rc 1. `kg_query.load` gains `keep_texts`, which keeps the text of
  each graph it read.

- The `gate` vendor profile now carries `tools/kg_vocab.py` (19 files): the house-codes check of an Onion-adopted
  repository imports it, and an adopter that vendors only the `gate` profile hit exit 1 when it was missing. Its
  dependencies (`kg_i18n`, `kg_query`, `kg_validate`) were already in the profile. No verdict changes.

## [4.52.0] - 2026-11-15

Contract v4.23, SHOULD only: nothing that passed fails, and no MUST verdict changes.

- Contract v4.23: the disposal deadline of the whole graph, in `meta`, judged only when present and only by its form,
  never by the date coming due. `x_dispose_by` is a calendar date (`YYYY-MM-DD`), named as an action because *retain*
  means a minimum keep; `x_dispose_basis` is the basis, in text that is not empty; `x_hold` suspends the disposal, a map
  with `reason` and `until`. Out of form they warn as `form.pattern`, `form.type`, or `form.required` in `meta`; on a
  node, as `form.misplaced.node.<key>`, as `x_classification` does. The description of `provenance.method` gains the
  subagent rule: what a subagent of the session did belongs to the author, with the class of the act, and `testimony` is
  for an external party. Both readers give the same verdict; the suite goes from 570 to 597 cases.
- `kg_validate.py --due` lists the disposal that came due (`dispose`), the one held by an `x_hold` in force
  (`dispose_held`), and, in a graph with `x_dispose_by`, every node with `retain_for` as a conflict for the owner
  (`dispose_conflict`), without computing which one prevails. The date opens the disposal procedure; no tool deletes
  anything. A deadline that is not a date shows up in `dispose_malformed`, and an `x_hold` whose `until` cannot be read is
  named on the entry (`hold_unreadable`). The lists show up only when they have something, so the `kg-ssot.due/1`
  version does not change and the report of a graph without the profile is the same as before. A report that carries
  the new lists does not validate against the 4.51 schema (its top level is closed): if you validate the report, bring
  the new `spec/due.schema.json`. A `days_late` of 0 now reads `(on the date)`, not `(today)`.
- `kg_gate.py --classification-floor LEVEL --area-policy FILE`, opt-in, in both modes: fails a measured graph (with
  `--touched`, a changed graph) whose `meta.x_classification` is at the level or above, in the order of `levels` in the
  kg-mcp policy file. It reads every tracked `.kg.yaml` and `.kg.json`, fixtures, `docs/materials/`, and the vendor
  included; only an explicit `--exclude` leaves a path out, and an empty value is broken input. A graph without the key has the policy's `default_level`; an unknown level fails. A missing,
  unreadable, or invalid policy, one without `levels`, and a level it does not have are broken input (rc 2).
- `tools/kg_policy.py`: the pure reader of the kg-mcp area policy, which `kg_mcp.py` and the gate share; it enters the
  `gate` profile. `kg_mcp.py` behaves the same.
- Manual: the disposal procedure with an aggregate record, the limit of the git history, the pre-commit recipe with
  `--touched`, and the limit that in CI the gate blocks the merge, not the entry of the data.

## [4.51.0] - 2026-11-12

Contract v4.22, SHOULD only: nothing that passed fails, and no MUST verdict changes. A public graph that cited a node of
a private repository leaked the name and path of that repository, and sometimes a guessable content hash; on the first
adopter, 202 nodes cite a private repository in `provenance.source`, `locator`, `trace`, `verified_against`, the detail
of `method`, and the prose.

- Contract v4.22: the `private-cite:<id>` marker. The private repository becomes `private-cite:` and a random id of at
  least 128 bits, one per citation, in base64url of 22 to 43 characters. The resolution of the id to repository, commit,
  and path lives in a table inside the private repository of whoever owns the citation, never in the graph.
  `provenance.node_sha256` is left out (no salted opt-in in this version), and so is the real locator. The marker is
  valid in `provenance.source`, `provenance.locator`, `trace`, `verified_against`, and the detail of `provenance.method`;
  in prose, only the repository name is swapped for it. A `provenance.source` that starts with `private-cite:` and is out
  of the form warns as `form.pattern.node.provenance.source`, with a hint of its own; the form is judged only there.
  Both readers give the same verdict; the suite goes from 555 to 570 cases.
- `kg_trace.py`: a `provenance.source` or `trace` that is the marker in form is a citation declared not checkable. It
  is never read, never counted as missing, and never goes to the network; the JSON output counts it in `schemes.private_cite` and
  `skipped.private_cite`, only when above 0, so an output without it still validates against the 4.50 schema. The
  locator of a private source is not judged against the `trace`. `kg_trace.py private-cite-id` prints a new marker
  (`secrets.token_urlsafe(16)`); the form does not prove randomness or uniqueness, so the id comes from it.
  `kg_gate.py --sources` does not fail on it. A value that starts with `private-cite:` and is out of form is checked as
  an ordinary source or trace and counts as missing. In a `trace`, and only there, the marker may carry the node
  fragment (`private-cite:<id>#D_PLAN_1112`, from swapping only the repository name in `repo#D_PLAN_1112`), counted as
  a private citation. After the `#` goes only the node id, in the form of an id of the contract; the path, the commit,
  and the file name stay in the private table. A trace whose fragment carries `/`, `.`, `:`, `#`, `@`, or a space counts as missing, loudly. A commit hash alone or a bare word is a valid id and cannot be told apart, so the node id after the `#` is public: it must not name a private subject, file, path, or commit.
- `kg_gate.py --private-repos FILE`, opt-in, in both modes: the graph does not know that a repository is private, so the
  owner lists one pattern per line in a private file (a URL prefix, `owner/repo`, or `repo@`; `#` starts a comment only at
  the beginning of a line, and a pattern with a space or a `#` inside is rc 2, by line number). Each text value and each
  mapping key of the measured graphs (meta, every node field at any depth, the edges) that cites a pattern without the
  marker fails (rc 1), after `%xx` decoding and NFC, named by graph, node, and field, never by the pattern or the value;
  a key, node id, or graph path that contains a pattern is masked. A file that cannot be read or has no pattern is rc 2.
  A pattern with an invisible format character (Unicode Cf) is rc 2 too. Not covered: fullwidth characters, zero-width
  spaces, backslashes, a name broken across a folded block, double percent-encoding (`%xx` is decoded once), look-alike
  characters, and a YAML comment in a graph that parses; not read: `.kg.json`, and by default the fixtures, `docs/materials/`, and the vendor. The rule is written in manual chapter 5 for other tools to port.
- A bench of 24 mutants, one per rule, all killed, in both readers where the rule is the schema's.

## [4.50.0] - 2026-11-12

No contract change (still v4.21), and no verdicts of the contract change. What changes for an adopter: the `kg-mcp`
area policy, where a repeated key or a file larger than 1 MiB now makes the policy invalid; and `kg_gate.py --touched`,
which no longer counts the `kg_migrate.py methods` swap as a touch.

- `kg-mcp`: roles in the area policy, with a ceiling by role (item 1 of the first piece of the Company Brain). Two
  optional keys in `--area-policy`: `roles` gives each role `read` (the shared areas it reads), `write` (only `[]` or
  `["own"]`, the identity's own area: it restricts or declares, and never widens writing) and `ceilings` (a ceiling for
  an area the role reads, equal to or below the ceiling of the area); `members` gives roles to an e-mail or to every
  member of a group. A person's access is the union of the grants, and a group is the same as a role that reads the
  area with the area's ceiling. When two grants give different ceilings to the same area, the higher one wins, never
  above the ceiling of the area. With only `write: []` roles, `kg_write` and `kg_delete` leave the tool list and the
  own area is not created. The five read tools apply the ceiling of each person, with the same answer as a graph that
  does not exist. A malformed role (no area, an unknown level, a ceiling above the area's, a role that does not exist,
  a wrong type, a key repeated in the same object, a file larger than 1 MiB) makes the policy invalid, which closes
  reading as before; while it is closed, nobody writes if the last valid policy had `roles`. On load, stderr names each
  member (by e-mail, personal data in the operator's log) for whom another grant overrides a role ceiling. Without
  `roles`, the verdicts are those of 4.49.0 but one: a key repeated in the same object and a file larger than 1 MiB now
  make a policy without roles invalid too. The server does not start with such a file, and one already running closes
  on the next reload: check the policy before you update. No contract change.
- `kg_gate.py --touched`: the `provenance.method` class swapped between a Portuguese alias and its canonical English
  class (`medição`/`measurement`, `leitura`/`reading`, `juízes`/`judges`, `derivado`/`derived`,
  `testemunho`/`testimony`), with the detail after `: ` byte for byte the same, no longer touches a node, as the
  freshness stamp does not. A `kg_migrate.py methods apply` batch measured on a large corpus swapped 5,327 aliases and
  failed on 718 old debts it did not create. Any other change still touches the node, in the method too: another
  detail, another canonical class, a change of case, accent or spacing, or a provenance added or removed. The alias
  map now lives in `kg_validate.py`, which both tools read. `kg_migrate.py methods apply --manifest-out FILE.tsv`
  writes `graph`, `id`, `old` and `new` of each swap written, the receipt for the pull request. No contract change.
- Docs: in a sandbox where the user cache (`.cache` in the home directory) is read-only, run `kg_vendor.py update --verify-attestation` with `XDG_CACHE_HOME`
  pointing to a writable directory (ADOPTING and manual chapter 6).

### Added

- `kg_capture.py cloudevents`, in the maintainer's capture adapter, which is not part of the release: it reads
  CloudEvents 1.0 in structured JSON (one object, an array or JSON Lines, UTF-8 with or without a BOM, up to 64 MiB,
  from a file or from `-`, standard input) and writes PROV-JSON for `kg_capture.py prov`, which is still the step that
  proposes nodes. Each event becomes the activity `ce:<source>#<id>`, with `type` as `prov:type` and `prov:label` and
  `time` as `prov:startTime`; it used the `source`, the `subject` and the `dataschema`, when they come.
  - Identity: the same raw (`source`, `id`) pair in a batch becomes one activity (the first one wins), and stderr gives
    the count and, when the repeat differs in `type`, `time`, `subject` or a `--fields` value, the pair and what
    differs. In the ids, `%`, `#`, `|`, `~` and control characters are percent-encoded (a newline becomes `%0A`), so
    different parts never give the same id (the `dataschema` too). The userinfo, the query and the fragment leave the
    `source`, and the id then carries a `~<8 hex>` suffix, an HMAC-SHA256 of the raw `source`, so sources that differ
    only in what left stay apart. In labels, control characters become spaces.
  - The HMAC key is local: `--key-file FILE` (which wins) or `KG_CAPTURE_KEY`, at least 32 bytes once the spaces at the
    ends are trimmed and 16 distinct bytes (the error names the minimum, never the key; the minimum is about length and
    variety, not entropy: generate the key with `secrets`, do not type it), kept by whoever runs the capture, outside
    the graph and the repository. `--key-file` must be a regular file (a symlink is refused, not followed, and the file
    opened must be the one checked, so a FIFO swapped in does not hang), at most 4 KiB, outside the git tree of the
    working directory (the guard refuses only a file inside the git tree of the working directory; a file from another
    repository or a hard link passes), and it warns when the group or others can read it; an unsalted short hash would
    give a weak password or a short query back to a dictionary. Without a key, a batch where some `source` needs
    cleaning is refused (rc 2, fail closed); with no such `source`, no key is needed. The same key gives the same
    proposal; changing or losing it changes the suffix, and with it the ids of the next captures of those sources.
  - Data minimization covers `data` only: only the top-level fields named in `--fields` go in (none by default; a dot
    is part of the name, not a nested path), and only scalar values (up to 60 characters); an object or a list becomes
    `<objeto omitido>` or `<lista omitida>`. The raw body, `data_base64` and extension attributes never go in;
    `source`, `id`, `type`, `subject` and `dataschema` go in as they come.
  - Rejecting the whole batch (rc 2), naming each event: a missing `specversion` "1.0", `id`, `source` or `type`; a
    `source` that is not a URI-reference (its value is not echoed); a `subject`, `dataschema` or `time` that is not a
    non-empty string; a `time` outside the RFC 3339 form or impossible on the calendar (second 60 is accepted; second 60
    and the offset minute are checked only against the range that `datetime.fromisoformat` accepts, with no leap-second
    table); an empty batch. The 64 MiB ceiling is checked with `stat` before reading a regular file, and standard input
    or a FIFO is read up to the ceiling plus one byte and refused above it.
  - The proposals keep the sealed rules: born `open`, method `derived: runtime capture`, and the label says the event
    type and the source. A bench of 64 mutants, one per rule, all killed; the one for unindented lists needs the radar
    in the checkout.
- `kg_capture.py prov` writes the lists indented (`nodes:` / `  - id:`), the form the radar reads; a label that does
  not fit keeps the activity's name and cuts a long id in the middle, keeping its tail, so two steps with similar ids
  no longer get the same label. Text that is not valid UTF-8 (a lone surrogate) gives rc 2 in every subcommand,
  instead of a traceback or an empty file, and `--out` is written as UTF-8 with LF line endings on every system.

## [4.49.0] - 2026-11-11

Contracts v4.20 and v4.21, SHOULD only: no graph that passed fails.

### Contract v4.21

The plan for the `provenance.method` vocabulary, agreed with the first adopter and its curation repository. Two new
warnings, the same codes in both readers (Python and JavaScript), and 17 new cases in the suite (555 in `latest/`).

- The Portuguese class of `provenance.method` (`medição`, `leitura`, `juízes`, `derivado`, `testemunho`) still passes,
  and now warns as `form.deprecated.node.provenance.method`: write the class in English (`measurement`, `reading`,
  `judges`, `derived`, `testimony`). `form.deprecated` is a new kind of form code: in the JSON Schema, a `not` with the
  alias form and the `deprecated` keyword of the 2020-12 meta-data vocabulary, which only annotates. A value that
  already fails the form (an embedded quote, a class outside the list, no `: <detail>`) keeps only
  `form.pattern.node.provenance.method`, with no second warning, and `testemunho` still counts like `testimony` for
  `integrity.testimony-in-prod`. The alias leaves in v5, not before 2027-03-31, and only when the measurement on the
  first adopter and on its curation repository reaches zero.
- Provenance always: an `evidence` node without `provenance`, in any status except `unverifiable`, and a `decision`
  `done` without `provenance` warn as `form.required.node.provenance`, the code the MUST already gives a `confirmed` or
  `PROD` node. Same field, same fix, and the code stays the same when v5 promotes the rule. The MUST does not change. On a node where the MUST already flags that
  code, the reader does not repeat it as a warning; on another node of the same document it still warns, because
  the deduplication is per occurrence (code and path), so paying the MUST debt does not show up as new SHOULD debt.
- The suite fixtures that are not about the alias now write the class in English (293 files, only the `method` line
  changes), and 45 fixtures gained a `provenance`, so each case keeps testing what it tested. The five alias cases are now `warn-method-alias-*`.
- `kg_migrate.py plan` writes the English class when the profile still names the Portuguese one (`class:
  leitura` becomes `reading: <detail>`): a proposal with the alias would carry the new warning and go to review.
- The new debt, measured with `kg_validate` on the `.kg.yaml` graphs that the gate measures: on this repository (37
  graphs), the alias in 0 graphs and 0 occurrences (the 1230 aliases went to the English class with
  `kg_migrate.py methods apply`), and provenance always in 10 graphs and 102 nodes (98 `evidence`,
  4 `decision` `done`); on the first adopter, at the version this repository pins (239
  graphs), the alias in 205 graphs and 5318 occurrences, and provenance always in 60 graphs and 157 nodes (42 `evidence`,
  115 `decision` `done`); on its curation repository (75 graphs), the
  alias in 41 graphs and 433 occurrences, and provenance always in 29 graphs and 97 nodes (83 `evidence`, 14 `decision`
  `done`). No other code changes on the three, and no MUST verdict changes.
- **Your gate sees new debt.** When your graphs carry them, both are new SHOULD debt codes, so `kg_gate.py` fails
  after the update, with a baseline per graph or per node (`--granularity node`). Accept them as baseline with the reason, which keeps the
  ratchet against growth: `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.21:
  the Portuguese method alias and provenance always, debt that already existed"`, or your own gate's equivalent. To pay the alias
  instead, `kg_migrate.py methods apply` swaps it for the English class. Demoting a node without giving it a source
  (a `confirmed` `evidence` to `open`, a `decision` `done` out of PROD) trades the MUST for this SHOULD on the same
  node and asks for `--accept-regression`; the path of the hints (`unverifiable`, or the decision's source as
  `testimony`) passes clean.

### Contract v4.20 and the rest

- Contract: the canonical profile `x_classification`, in `meta` only and judged only when present. It is the
  sensitivity level of the whole graph, as text in slug form (lowercase, digits, and hyphens), such as `confidential`.
  Outside that form it warns as `form.pattern.meta.x_classification`, and a value that is not text as
  `form.type.meta.x_classification`. The levels and their order belong to the organization and live in the policy of
  the server, not in the graph; the TLP 2.0 of FIRST is an example of mapping in the manual, not the standard. On a node,
  `x_classification` warns as `form.misplaced.node.x_classification`, a new kind of form code: the unit is the graph, and
  a node more sensitive than its graph goes to a graph of its own. Both readers emit the same codes, and the suite has
  14 new cases (538).
- `kg-mcp`: the ceiling by area. The area policy takes three optional keys that come together: `levels` (the ordered
  levels), `ceilings` (each shared area to its highest level), and `default_level` (the level of a graph without
  `x_classification`). In an area with a ceiling, a graph above it, or with a level that `levels` does not know, leaves
  `kg_list`, `kg_get` (with `ref` too, where the current and the asked version are both judged), `kg_history`,
  `kg_query`, and `kg_terms`, and answers like a graph that does not exist; the edges and pointers to it leave with the
  area filter's cut. The identity's own area has no ceiling, and without `ceilings` nothing changes. The label is a
  marking the policy enforces, not access control node by node, and the git history still holds a node that was moved
  to another file.
- `kg_gate.py --sources`: the gate also runs the source check of `kg_trace.py check --strict-sources` on the `.kg.yaml`
  graphs it measures, with its own excludes, and fails (rc 1) when a cited `sha256` or `node_sha256` does not match, a
  locator read by its `scheme` is not found, or the cited file is gone from git. With `--touched`, only the changed graphs
  and the nodes whose cited source changed. No network: a URL source is counted as not checked. Off by default, so
  nothing changes for an adopter that does not turn it on.
- Security fix in `kg_trace.py`: inside a git repository, a `provenance.source` is read only from the index. Before, a
  node could name `.git/config/.` (where `actions/checkout` keeps the token), a file the CI created, or a tracked file the
  CI rewrote, and a `quote` locator turned it into a yes or no in the log. Now what is read is the blob in the index, never
  the disk, and a source that is not in the index is missing, whether or not the file exists on disk, with no look at the
  history. A path with a `.git` segment in any case, or with a `.` or `..` segment, is counted in `outside_root`, and a
  file in a submodule that is not checked out, or a tracked link that leaves the root or points into `.git`, is counted in
  `schemes.skipped.untracked`; none of them is read, and the same goes for a JSON locator reached through `trace:`. The
  `untracked` key appears only when it is above 0, so an output without one still validates against the 4.48 schema.
  What a local user can see change: a cited source that has not gone through `git add` now counts as missing (rc 4 with
  `--strict-sources`; before, it was read from the disk), a generated or ignored file counts as missing too (leave those
  graphs out with `--exclude`), and a file edited without `git add` is judged by its version in the index, which also
  applies to the pins that `kg_query --revisit` compares. Measured with the 4.48.0 `kg_trace check` against this one, with
  and without `--strict-sources`: on this repository, with the default excludes and with `--no-default-excludes`
  (1 source read, 30 missing, 5 JSON locators missing), and on the first adopter (4 JSON locators read), the rc and every
  count are the same, because every cited source there is tracked and unchanged on disk. The check reads the index once
  per run: on the first adopter it took 6.9 to 7.9 s against 6.4 to 6.8 s before.
- `kg_migrate.py methods plan|apply`: swaps the Portuguese alias of the `provenance.method` class (`medição`,
  `leitura`, `juízes`, `derivado`, `testemunho`) for the canonical English one, by text, so a graph pays the alias that contract v4.21 now
  warns on. Only the class changes; the detail after `: ` stays byte for byte, and comments and quoting stay. The
  tail (a value that starts with a quote inside the string, a class outside the list, no `: ` after the class,
  uppercase in the class) is only pointed out. `apply` writes under the same checks as `keys`, and `--confirmed-out`
  lists the `confirmed` nodes touched. No contract change, and no verdicts change.

## [4.48.0] - 2026-11-09

No contract change (still v4.19), and no verdicts change. Everything here applies only when you ask for it.

- `kg-mcp`: the area filter (`--area-policy FILE`, on top of `--identity-header`). A JSON file outside the root names the
  shared areas each identity reads: the canonical one and the groups it belongs to. Reading is the union of the identity's
  own area and those areas, whose graphs appear as `@<area>/<graph>`, and only those areas are opened. An edge with an end
  that no readable node resolves leaves `kg_get`, `kg_list`, `kg_history`, `kg_query`, and `kg_terms` whole, with no id, no
  file, and no count, and so does a pointer to such a graph in `provenance`, `trace`, `verified_against`, `verified_scope`,
  or `reverify_on`. Writing stays in the identity's own area. Without the flag, nothing changes. An id written in free text,
  in an `x_` field, or in a commit message is not filtered.

## [4.47.0] - 2026-11-09

No contract change (still v4.19), and no verdict changes. What a consumer can see: `kg-mcp` may withhold a text, the
default output of `kg_prov_export.py` now carries the value of `sealed_by` and `owner`, and the release assets gain the
vendor manifest (`<tag>.vendor-manifest.json`). The other additions apply only when you ask for them.

- `kg-mcp`: the content screen (`tools/kg_screen.py`). Every text returned by the tools that read users' content
  is screened; a text with concealment and an instruction together is withheld, and anything found is listed in a new
  `kg_screen` key. A `pass` does not cover homoglyphs, encoded payloads or other languages.
- `kg_trace projection`: a page that declares `projection_faithful: true` has every prose block checked, and a block
  that cites no node id (nor sits under a heading that cites one) is listed in `unanchored`
  (`integrity.projection-unanchored`) and fails. Opt-in per page; additive in `kg-ssot.projection/1`.
- `kg_prov_export.py` emits `prov:Agent`: `sealed_by` as `prov:wasAttributedTo` (role `kg:SealerRole`) and `owner` as
  `prov:wasInfluencedBy` (role `kg:OwnerRole`), each with its qualified form. `owner` is not an attribution because
  attribution in PROV implies taking part in generating the entity. The default output changes only for nodes with
  those fields, and it now carries their values, which `--full` already did: keep `sealed_by` a role or a reference.
- `kg_vendor.py update --verify-attestation`: the vendored tree must match a manifest the release attested
  (`<tag>.vendor-manifest.json`, new in the release assets from this version on), or the update gives rc 2 and leaves
  the vendor untouched. Optional, since it needs `gh` and the network; the stamp records it and the next update
  inherits it.
- `kg_gate.py --touched <base>`: a CI mode, with no baseline, that fails only when a node touched since the common
  ancestor of `<base>` and `HEAD` carries `integrity.bare-decision` or `integrity.superseded-without-successor`. Old debt
  stays accepted until someone works on that node, and re-stamping `verified_at` or `verified_against` alone does not count. Needs the git history (`fetch-depth: 0` on GitHub Actions).

## [4.46.0] - 2026-11-09

Contract v4.19, SHOULD only: nothing that passed fails, and no MUST verdict changes.

- Two new warnings in both readers (Python and JavaScript), with 12 new cases in the suite (524 in `latest/`):
  `integrity.bare-decision`, a decision `done` with no `narrative` and no `SUPPORTS` edge reaching it (closed without
  saying why or on what it rests), and `integrity.superseded-without-successor`, a `superseded` node that no
  `SUPERSEDES` edge reaches (the graph does not say what replaced it). Both count the edge declared in the graph
  itself, local or in `external_edges` with an external `from`, with or without the corpus.
- `kg_trace projection` lists `superseded_cited`: an id cited by a page that resolves only to `superseded` or
  `refuted` nodes of its graphs. It is a warning, the rc does not change, and the key is additive in
  `kg-ssot.projection/1`.
- Six older suite fixtures gained a `narrative` or a successor, so each keeps testing what it tested.

## [4.45.0] - 2026-11-07

No contract change (still v4.18), and no verdict changes. Nothing that a reader, the gate or the store prints changes.

- Every artifact of the release has an SBOM in CycloneDX 1.7 JSON: the wheel and the sdist on PyPI, the npm tarball, the
  MCP Bundle and the OCI image. Each `<artifact>.cdx.json` is attached to the GitHub release and attested with the
  CycloneDX predicate (`gh attestation verify <artifact> --repo marciocar/kg-ssot --predicate-type
  https://cyclonedx.org/bom`); the image SBOM is also attested in the registry. It lists the dependencies that the
  artifact declares, read from inside it, as external (`isExternal`, with the declared range in `versionRange`), with
  the license, the tested version and the transitive dependencies of the environment where the suite passed. The
  bundle SBOM lists every package of its `uv.lock`, with the hash of each file, and the image SBOM lists the base
  image by digest, its Debian packages (with the source package in the purl `upstream` qualifier, which is how a scanner
  finds the Debian advisory), the Python interpreter (with its CPE) and every installed Python distribution. A declared
  range carries no purl: a purl without a version would match every version in a scanner. On grype 0.121.2 the image
  SBOM gives the same 189 matches as syft's, and the wheel, sdist, npm and bundle SBOMs give none below the declared
  range.
- The build lockfile of the JavaScript reader moves `fast-uri` to 3.1.9, within ajv's range.
- The generator is `packaging/sbom/sbom.py`, with the Python standard library only, and it ships in the release. It
  refuses an artifact that embeds third-party code (`node_modules`, `site-packages`, a wheel inside a package): none
  does today, and the SBOM's claim is checked on every release.
- `SECURITY.md` is new: only the latest release gets security fixes, reports go through GitHub Private Vulnerability
  Reporting on the public repository (no e-mail), with acknowledgement within 7 days, a first assessment within 14
  and a fix within 90, the scope, and a 90-day coordinated disclosure.
- The release hygiene fails a release without `SECURITY.md` (with its five sections and the private channel), without
  the generator, or with a release workflow that does not generate, attach and attest the SBOM of each artifact.
- The manual has a new section, "Verify a release: provenance and SBOM", in chapter 6.
- **The recommended shape of `x_event`, not normative** ([manual, chapter 3](docs/manual/03-format.md#recording-an-external-event-recommended-shape-not-normative)).
  An external event is an `evidence` node whose `x_event` uses the CloudEvents 1.0 core names (`id`, `source`, `type`,
  `specversion: "1.0"`, and optionally `subject`, a quoted RFC 3339 `time`, `datacontenttype` and `dataref`). The
  collector records the body as a file that `provenance.source` and `provenance.sha256` point to; `x_received_at` is
  apart from `time` and `verified_at`; `source` + `id` is the idempotency key; without a checked signature the node
  stays `open`. With a complete example that passes `kg_validate` and `kg_trace check`. The contract does not change
  (still v4.18): with two adopters, or 50 real nodes in this shape, it becomes a canonical profile in the SHOULD.
- **The recommended shape of `x_change`, not normative** ([manual, chapter 3](docs/manual/03-format.md#recording-a-planned-change-recommended-shape-not-normative)),
  the sibling of `x_event`. A planned change to a system, a policy or a process is a `decision` whose `x_change` has
  `state` (`planned`, `communicated`, `applied`, `verified`, `reverted`), `target`, a quoted RFC 3339 `window`,
  `rollback_plan` (a pointer), and optionally `kind` (the ITIL 4 types), `ref` and `communicated_by` (the `evidence`
  with the `x_event` of the notice). Each transition is an `evidence` with `x_change_transition` (`to`, `at`) that
  `SUPPORTS` the decision; `verified` needs a `measurement`, and a reversion `SUPERSEDES` the application it undoes.
  Who approved goes in `sealed_by`, by reference, never by name. `kg_query --where x_change.state=applied` lists the
  changes by state. With a complete example that passes `kg_validate` and `kg_trace check`. The contract does not
  change (still v4.18): with two adopters, or 50 real nodes in this shape, it becomes a canonical profile in the SHOULD.
- Why: a buyer subject to the EU Cyber Resilience Act owes due diligence on the free components it integrates, and
  will ask for an SBOM and a vulnerability policy. The maintainer of a free project outside commercial activity has no
  legal duty here; the release ships both anyway.
- **Personal data, LGPD and GDPR** ([ADOPTING.md](ADOPTING.md#personal-data-lgpd-and-gdpr)): a new section on erasure
  by design, with no contract change. The adopter is the controller of the personal data in the graph and in its git
  history, and the tools send the graph to no one on their own; a person enters by reference, with the table that maps
  the reference to the person kept out of git, and the reference stays pseudonymous personal data while that table
  exists, so `label` and `narrative` must not identify the person either; a `node_sha256` published over a node that
  can identify a person is itself personal data and stays out of a public mirror (a salted hash is not in the contract
  yet); no public mirror holds personal data; rewriting history breaks hash verification and does not reach forks or
  archives; `owner` is a role; and an account handle or a machine path with a user name is personal data too.

## [4.44.0] - 2026-11-05

No contract change (still v4.18), and no verdict changes. `kg_query` prints the same, and `kg_trace check` without `--strict-sources` keeps its exit codes and, in a corpus without the form `repo#id@commit`, the same `kg-ssot.trace/1`.

- `kg_refs.py` (`kg-refs`) is new, with a new output, `kg-ssot.refs/1` (`spec/refs.schema.json`). It reads a declared list of
  local clones (`--repo NAME=FOLDER`, or `--repos FILE`), only from git objects, without network. `cited-by REPO:ID` says who
  cites a node, in any node field and in which form, and `--at NAME=COMMIT` reads an earlier state. `pins` compares each
  citation to another repository of the list, at its pinned commit, against the tip: `same`, `changed` (`status`, `text`,
  `edges`, `file`, `stamp_only`, `other`, with the current status of the node), `gone`, `ambiguous` or `unchecked`, which also covers a graph that writes the id and does not read, and objects missing, as in a partial clone. `--from REPO`
  and `--status gone,changed` only cut what it lists; the scan, `summary` and the rc stay those of the whole list, with `gone` and
  `status` first.
- It is a query, not an alarm: a change never alters the exit code, and no option makes it. Every output has `scanned` and
  `not_scanned`, because an empty answer does not prove absence: rc 0 complete, rc 3 partial (a folder missing or unreadable, no graph read where one was needed, because the file rules took them all out, an `--at` read a state with none, the `cited-by` target has none or the whole scan has none, a pinned commit missing in any form, a `--known` repository with no folder, a name
  cited with a commit outside the list), rc 4 only in `pins`, on a complete scan, when something is `ambiguous` or `unchecked`, and
  rc 2 without a declared list. `--known NAME` declares the network, with a folder or without one: with it, the names outside go to
  `mentioned_undeclared` and their citations with an id to `outside_citations`, without changing the rc. `cited-by` also lists who cites the whole file that contains the node
  (`contains_file`).
- `kg_trace check` counts `provenance.source` in the form `repo#id@commit`, without changing any rc: when the form occurs, a new line
  in the human output and `schemes.repo_refs` in the JSON, which is then `kg-ssot.trace/2`. `--strict-sources` lists each source with a
  scheme or a sha256 that is absent and gives its own rc, 4, with `kg-ssot.trace/2` too; a source with neither is not judged, and that
  includes a URL with a commit and no hash.
- The limit: it finds a wrong citation, not a missing one. It reads node fields and the folders you list, and it says nothing
  about a repository you have no folder for; it has not been tried by a third party without access to them.
  Why: the five losses measured in 157 citations across three repositories were an answer nobody looked up, not a broken file.

## [4.43.0] - 2026-11-04

No contract change (still v4.18), and no verdict changes. A query that worked in 4.42.0 prints the same `kg-ssot.query/1`, except for the two new refusals at the end of this list.

- `kg_query --due [--as-of YYYY-MM-DD]` lists the nodes of any type whose `verified_at` plus `reverify_every` is due, the
  most overdue first, with `due_on` and `days_late`. The sum is that of `kg_validate --due`, called, not copied; what that
  report adds for `x_term`, `x_mirror` and `x_doc_cycle` stays there. Only this query prints `kg-ssot.query/2`: the schema
  is closed and the new fields need a new version. A consumer that uses `--due` and checks `schema_version` should accept `/2`.
- The node `--where` and `--group-by` take the degree derived from the internal edges of the node's graph: `degree.in`,
  `degree.out`, `degree.total`, with an optional edge type. `--where degree.in.SUPPORTS=0` finds the nodes with no internal
  `SUPPORTS` edge in their own graph. A `SUPPORTS` from another graph is not counted: complete it with
  `--edges --where edge_type=SUPPORTS --where scope=external`; every answer with the degree says so in its `hint`. An edge
  type that no internal edge has counts 0 with a
  `hint`, and in `--revisit`, which has no `hint`, it is refused (rc 2).
- `--has FIELD` and `--missing FIELD` (repeatable, a dot for a nested key) test any field of a node. A missing field and
  `null` are the same; empty text and `0` have a value. Only when asked, the request echo gains `has` and `missing`. A path
  that no node of the corpus has with a value gets a `hint`, and a path that starts with `degree` is refused (rc 2).
- `--group-by` takes `label` and `narrative`, with the whole text: with `--min-count 2`, the nodes with the same text.
- `--where` takes `KEY^=VALUE` (starts with) and `KEY*=VALUE` (contains), for nodes and edges: case-sensitive, in NFC, and
  only text matches, as Cypher's `STARTS WITH` and `CONTAINS`. After the `=`, the value is literal.
- `--chain` is repeatable, up to 50 ids, and more than one prints the new `kg-ssot.chains/1` (`spec/chains.schema.json`):
  one `kg-ssot.chain/1` per id, with the status of each origin. One id still prints `kg-ssot.chain/1`.
- The MCP `kg_query` tool takes `due`, `as_of`, `has`, `missing` and `chain`, and its description gives the new grammar.
- The `kg_query --help` no longer describes the tool as of release 4.17.
- New refusal: a `--where` key that still ends in `^ * $ ! < > ~ |` after the operator is read is rc 2, for nodes and edges.
  `x_n!=12` used to look for a key named `x_n!` and answer 0 without a word; no real key ended that way in the corpora measured.
- New refusal: the MCP `kg_query` tool with `edges` no longer takes `open`, `in_narrative` or `narrative`, which it used to ignore.
  Why: how many finished decisions have no internal `SUPPORTS` edge, a question no single query answered, now comes out of
  one, with the same 14 as an answer key and an independent count on a real corpus.

## [4.42.0] - 2026-11-04

No contract change (still v4.18), and no verdict changes. `kg-ssot.query/1` does not change.

- `kg_query --edges` counts and lists edges instead of nodes: the internal and the external ones. `--where` and
  `--group-by` take `edge_type`, `scope`, `file`, `meta.<key>`, and `from.<field>` and `to.<field>` (`id`, `file`,
  `found`, `node_type`, `status`, `plane`, `layer`, `owner`, `x_*` or `provenance.<key>`). Without `--group-by` it
  prints the paged list `kg-ssot.edges/1` (`spec/edges.schema.json`).
- `--count-distinct FIELD` (repeatable) counts the distinct values or combinations in each group; a null value does not
  count, as in Cypher's `count(DISTINCT)`, and neither does a combination with any null, as in SQL's
  `COUNT(DISTINCT a, b)`; `--min-count N` keeps the groups from N, as SPARQL's `HAVING`. Both work for nodes and
  edges. Together they give the in-degree of a node from distinct sources.
- The node `--where` and `--group-by` take `provenance.<key>`, such as `provenance.locality`.
- The grouped output moves to `kg-ssot.groups/2`: it gains `subject` (`nodes` or `edges`) and `counted` (`rows` or
  `distinct:<fields>`), and a distinct count can be 0. A consumer that checks `schema_version` should accept `/2`.
- The MCP `kg_query` tool takes `edges`, `count_distinct` and `min_count`.
  Why: in the curation's bench of 15 counting questions over a corpus, five more now come out of `kg_query` alone,
  equal to the answer key (counts by edge type, in-degree, external targets, provenance and supersession).

## [4.41.0] - 2026-11-03

No contract change (still v4.18), and no verdict changes. `kg-ssot.query/1` does not change.

- `kg_query --group-by FIELD` counts the nodes a query finds, by the value of a field, instead of listing them: `file`,
  `node_type`, `status`, `plane`, `layer`, `owner`, an `x_*` field (a dot for a nested key) or `meta.<key>` of the
  node's graph, repeatable up to 5 for the combination. The filters apply first, every group comes out without pages,
  a missing field is its own `null` group, and the counts add up to `total`. The output is the new
  `kg-ssot.groups/1`, with its schema in `spec/groups.schema.json`. The MCP `kg_query` tool takes the same fields in
  `group_by`. It does not combine with `--semantic`, `--cursor`, `--decision`, `--chain` or `--revisit` (rc 2).
  Why: in a test where an agent answered 15 counting and filtering questions over a corpus, it wrote code over the
  YAML instead of using `kg_query`, which skips the reader of the contract. The in-degree of a node is not covered yet.

## [4.40.2] - 2026-11-03

No contract change (still v4.18), and no verdict changes.

- The manual shows how to count every owner's queue from one query: the JSON output of `kg_query --open` carries `owner`
  only when asked, with `--fields owner`, which returns it in each node's `extra`, with `--limit` up to 1000 and `next_cursor` past that.
- A term in force is `confirmed` with the `provenance` of its source. The term example in the manual and the terms of
  `spec/vocab-examples/cmed-dictionary.kg.yaml` were `open`, which put settled definitions in the queue of open nodes.

## [4.40.1] - 2026-10-30

No contract change (still v4.18), and no verdict changes.

- The README and the package descriptions on PyPI, npm, the MCP Registry and the MCPB bundle now say what KG-SSOT is
  for: the trust layer for a company brain, where a confirmed claim cites its source, a decision records what it
  replaced and what it rests on, and a decision comes back for review when a source it pinned by hash changes. A new section maps each need to the
  command that answers it.
- The manual has a recipe for an external event (an e-mail, a chat message, a wiki edit) that arrived by a signed
  message: an `evidence` node with the CloudEvents 1.0.2 names in `x_event`, pinned to the accepted inbox document.
- `kg-query --revisit --help` now names the reasons it really uses, including `pin-changed`; it named a refuted or
  superseded support, which was never a reason (4.36.0 left it out before the release).

## [4.40.0] - 2026-10-30

No contract change (still v4.18). An approved document now comes back to the review queue when it changes.

- `kg_query --revisit` gains the `pin-changed` reason: a live decision comes back when a support, or the node that
  support cites by `kg-node` one step away, no longer matches the version it was pinned to, by
  `provenance.node_sha256` (the node was rewritten) or by `provenance.sha256` (the text of the file changed without
  touching the graph). It is the same check as `kg_trace check`, and the item says what changed, which pin, the
  recorded hash and the current one; a pinned node that disappeared from its document fires too, with `current`
  null. A pin that cannot be checked goes to `unresolved` (`pin_malformed`, `pin_source_missing`, `pin_unchecked`).
  Pins are checked with `--root`; a support read through `--with` is not checked yet. This is the approval of a controlled document: the decision is the testimony, and an
  evidence that supports it pins the approved version. The JSON is now `kg-ssot.revisit/2`.
- `kg_trace.py digest` takes a batch: a file that does not exist is `file_missing`, and a file that is not UTF-8 is
  `unreadable` with `code` `encoding.not-utf8` (or `io.unreadable`), each as the result of its own reference, and the batch goes on (rc
  1). Only a path outside the root, or a reference without `FILE#ID`, stops the batch with rc 2. The schema now ties
  `node_sha256` to `ok`. The JSON is now `kg-ssot.digest/2`.
- From now on, a JSON output with a closed schema that gains a value or a field moves to a new schema version. The
  4.39.1 widened `kg-ssot.digest/1` in place, which broke a consumer that validated strictly against the 4.39.0
  schema; it stays as published, and this release names the change.

## [4.39.1] - 2026-10-29

No contract change (still v4.18).

- `kg-trace digest`: a graph that does not parse is now `unreadable`, with the reader's `code` (text: `UNREADABLE
  FILE#ID CODE`), and no longer `not_found`. The node was not looked for, so it is not missing. The exit code stays 1.
  Found in a field test of 4.39.0.

## [4.39.0] - 2026-10-29

No contract change (still v4.18). When several long-lived sessions share one coordination graph, each with its
`owner`, each one opens with its own queue.

- `kg_query --where KEY=VALUE`: only the nodes where `owner` or an `x_*` field (a dot for a nested key, such as
  `x_raci.responsible`) has the value; a list matches when one of its items does, and the conditions add up. It works
  with `--open`, the other filters and `--revisit`, which then judges only the matching decisions; the JSON echoes the
  conditions in `where`, and the MCP `kg_query` tool takes the same filter. On the Onion core, the queue of each of its
  five owners matches an independent count exactly.
- `kg-trace digest --format json` returns `kg-ssot.digest/1` (`spec/digest.schema.json`), with `node_sha256` and a
  `status` per reference, so nobody has to split the text line. With a broken input, `digest` now stops before
  printing any result, in both formats (it used to print the good lines before the error).
- Left out before any code, with the trigger written: turning a REFUTES between graphs of different verticals into a
  `question` with an owner (no such edge exists yet in the corpus it was meant for), and a `--due` listing of overdue
  nodes of any type (no overdue cadence there yet).

## [4.38.0] - 2026-10-28

Contract v4.18, SHOULD only: nothing that passed fails. A company brain spans several repositories, and a decision in one
rests on a seal in another. This release reads that support where it was pinned, says when its source moved, and gives a
bridge to a node a hash that only that node can break.

- `kg_query --revisit` and `--decision` accept `--with PREFIX=FOLDER`: a support given by a `provenance.source` URL is
  read at its pinned commit from a local clone. `--revisit` judges only local decisions, and a support that does not
  resolve carries its reason (`no_with`, `not_found`, `not_pinned_url`, `unpinned`, `outside_corpus`); a support read
  without a real pin is never judged against the working tree.
- `upstream_changed` lists, apart and never as a reason to revisit, the local decisions whose support has another
  status, or is gone, at the head of the clone; `--decision` shows that status as `head_status`.
- `provenance.node_sha256` is the SHA-256 of the RFC 8785 (JCS) canonical form of the cited node, with `scheme: kg-node`:
  a change in a neighbor node of the same file does not break it. `kg_trace check` compares it
  (`integrity.trace-node-sha256-mismatch`), `kg_trace.py digest FILE#ID` prints it, and the JavaScript reader exports
  `nodeCanonical`. There is one JCS in the product, the strict one of `kg_criterion`, and a node with no JCS form
  (a repeated id, an integer value outside ±(2^53−1)) counts as `not_canonical` instead of failing.
- `kg_trace` no longer emits the Python 3.15 `DeprecationWarning` of a positional `maxsplit`.
- The conformance suite goes from 508 to 512 cases.

## [4.37.0] - 2026-10-28

Contract v4.17, SHOULD only: nothing that passed fails. A claim already says where it came from; now it can say exactly
where in the source, and keep a hash of what it read, so a tool can check both.

- `provenance.scheme` says how to read the locator: `json-pointer` (RFC 6901), `text` (RFC 5147, positions from 0,
  characters as code points and each line ending as one), `csv` (RFC 7111, one kind of selection, from 1), `pdf` (RFC
  8118, the physical page from 1), `media` (Media Fragments, npt, the end excluded), `quote` (the exact text), `html`
  (`#id`) and `kg-node` (a node of the graph named in `source`). The W3C Web Annotation `conformsTo` URIs count as
  aliases, including the RFC 3778 one. A locator that does not fit its scheme warns as
  `form.pattern.node.provenance.locator`.
- `provenance.sha256` is the SHA-256 of what was read, in its own field (`form.pattern.node.provenance.sha256`);
  `kg_trace` hashes a repository source as git stores it, so the hash is the same on Windows and on Linux.
- `kg_trace check` reads the source by its scheme and hash: the line, character, row, column, quote, node or JSON
  Pointer exists, and the hash matches (`integrity.trace-locator-out-of-range`, `integrity.trace-quote-missing`,
  `integrity.trace-sha256-mismatch`). With `--with PREFIX=FOLDER`, a source given by URL is read at its pinned commit
  from the root of a local git clone; a commit the clone does not have, or a folder that is not the root of a clone,
  is never read from the working tree, and a branch name (`main`) counts as `unpinned`. What is not judged is counted
  (`form_only`, `unpinned`, `malformed`, `not_json`, `not_text`), never as ok. The JSON output gains `schemes`.
- The JS reader exports `textInRange`, which counts code points and line endings like the Python reader. The
  conformance suite goes from 463 to 508 cases.
- The open tension between two claims, planned for this release, was measured against its pre-registered criterion and
  left out (2 of 10 with a blind evaluator, against a floor of 3).

## [4.36.0] - 2026-10-28

Contract v4.16, unchanged. A graph already keeps the history of its decisions: a new decision supersedes the old one,
a refutation keeps the refuted node, and nothing is deleted. This release makes that history something you can ask.

- `kg_query --sort attention` orders nodes by their weight on the radar, `impact × confidence × status factor × (1 +
  degree)`, with the degree scoped to the node's file and ties broken by id in descending order, so it gives the same
  queue as the radar of the framework where the format was born on a graph that passes the MUST.
- `kg_query --decision <id>` gives the history of a decision: what it replaced and what replaced it along the whole
  `SUPERSEDES` line, what refutes and supports it, and what it rests on, with the status of each
  (`kg-ssot.decision/1`).
- `kg_query --revisit [--as-of DATE]` lists the live decisions to revisit, by attention, with the reason:
  `evidence-due`, `review-due` or `contested`, where the support is what reaches the decision by `SUPPORTS` and what it
  traces to or depends on; a support that was refuted or superseded is history shown by `--decision`, not a reason; decisions that wait for an event, have a cadence
  but no stamp, or rest on something outside the corpus are listed apart (`kg-ssot.revisit/1`).
- `kg_trace.py projection`: an id of a page whose declared graph does not read is no longer `missing`; the graph error
  still fails the page.

## [4.35.0] - 2026-10-27

Contract v4.16, unchanged. **Python 3.12 or later** (it was 3.11): the package, the MCPB bundle and the docs say so, CI
runs 3.12, 3.14 and 3.15, and the optional `vector` extra stops at 3.14 until `onnxruntime` ships for 3.15.

- `kg_query --chain --with PREFIX=FOLDER` follows a `provenance.source` URL into a graph of another repository, read
  only, at the commit the URL cites when the folder has it (`pinned`), otherwise from the working tree with a warning.
  A ref that is absent, or a file that is not at it, gives a broken link; a ref that starts with `-` is refused.
- `kg_trace.py projection` checks Markdown pages that declare `projection_of` in their front matter: each node id they
  cite between backticks is `resolved`, `elsewhere` (a warning), `outside` (in another repository not read) or
  `missing` (`integrity.projection-id-missing`, rc 1). Contract words and `projection_ignore` are counted apart.
  `--format json` gives `kg-ssot.projection/1` (`spec/projection.schema.json`).
- `kg_trace check` follows a JSON Pointer `provenance.locator` (`#/a/b`) inside the `.json` file the node's source
  names: `integrity.trace-locator-missing` and `integrity.trace-locator-unreadable`, rc 1. The output gains
  `locators`, additive.
- `kg_hygiene` fails a release file that still cites the old Python floor.

## [4.34.0] - 2026-10-27

Contract v4.16, unchanged. `kg_query --chain` follows `provenance.source` first: a node with a `provenance.source`
takes only its `#<id>` fragment as the next step, and a `source` that names no graph node makes the node the origin,
whatever edges leave it. Edges (`TRACES_TO`, or `--edge-type`) are followed only for a node with no
`provenance.source`, and the ones a node's provenance leaves out are named (`edges_not_followed`). An origin with no
`provenance.source` comes out with `declared: false` and makes the chain `weak` in both modes. Found in a field test
on real graphs: a decision sealed by its owner that traces to the question it answers showed up as the first link of
the question's history instead of the origin.

## [4.33.0] - 2026-10-27

Contract v4.16, unchanged. `kg_query --chain <id>` projects the transmission chain from a node back to its origin: each
path in edge order (`TRACES_TO` by default, `--edge-type` for others), and the `provenance.source` fragment when it
names a node of a graph. Each path carries a status (`complete`, `broken`, `cycle`, `too_long`), the weakest link and
the strength of the origin on separate axes, and two grades: strict, which counts the origin, and lenient, which leaves
it out. A broken, cyclic or too long chain is `weak` in both modes, and a link with no numeric `confidence` is the
weakest one. The output is human or `--format json` (`kg-ssot.chain/1`), with caps of 200 steps and 1000 paths. The
criteria were committed before the code, and the projection passes them on the probes of an outside session.

## [4.32.0] - 2026-10-27

Contract v4.16: the class of `provenance.method` has a canonical English form, `measurement`, `reading`, `judges`,
`derived` and `testimony`, and the five Portuguese words (`medição`, `leitura`, `juízes`, `derivado`, `testemunho`)
stay accepted as aliases, with no warning. `testimony` and `testemunho` count the same for
`integrity.testimony-in-prod`, in the Python and the JavaScript readers. The examples, the agent skill, the
`kg_schema_help` example (now `spec/examples/minimal.kg.yaml`), `kg_capture.py` and the demo use the English form; six
new conformance cases (463 in `latest/`). No existing graph changes its verdict, except a PROD node that already
used `testimony:`, which now gets `integrity.testimony-in-prod` (see ADOPTING.md).

## [4.31.1] - 2026-10-27

The documentation site renders code blocks and diagrams: without declared Markdown extensions, Zensical left the fenced
code of the README and the manual as raw backticks. `zensical.toml` now declares them, and the site check in CI fails on
raw Markdown in the HTML. The README's first links are now one Documentation link to the site, in place of a separate docs-site
link and a manual link that opened the same pages. Contract v4.15, unchanged.

## [4.31.0] - 2026-10-26

A documentation site at https://marciocar.github.io/kg-ssot/, built from the README, the adoption guide, the changelog
and the manual by `tools/kg_site.py` and Zensical, and published to GitHub Pages by the release workflow; a 40-second
demo in the README, recorded from `docs/demo/demo.sh` and listed in the new `mirror_only` of `spec/release.json`, so it is
published in the public repository and on the site but not vendored by adopters. The README and the manual counted the conformance suite as 438
cases while `latest/` had 457; the count is fixed and the hygiene check now ties it to the suite manifests. Contract
v4.15, unchanged.

## [4.30.0] - 2026-10-26

The release carries the agent skill `skills/kg-ssot/` (Agent Skills format) and a Claude Code plugin marketplace in
`.claude-plugin/`. In a pre-registered test, agents with the skill matched the agents without it (12 of 12) with 45%
of the output tokens and 54% of the tool calls. Contract v4.15, unchanged.

## [4.29.1] - 2026-10-26

`kg_prov_export.py` no longer emits a broken IRI for a malformed edge end. Contract v4.15, unchanged.

### Fixed

- **`kg_prov_export.py` no longer emits a broken IRI for a malformed edge end.** With `--edges` or `--full`, an end
  that was neither a valid node id nor an external reference (an absolute path, for example, which the contract
  rejects) became a local IRI with `/` or a second `#`. rdflib kept that triple, but pyoxigraph and pyrudof dropped it
  without an error, so the same output became different graphs depending on the reader. Such an end now goes as the
  literal `kg:fromRef` or `kg:toRef`. Found by a dissection of the RDF readers in another repository that uses KG-SSOT.

## [4.29.0] - 2026-10-26

The `rdf` extra brings rdflib to read the PROV export, with a CI job that rebuilds every edge from the RDF; and
`kg_prov_export.py --full` exports the whole document, so the loaded YAML can be rebuilt from the RDF. Contract v4.15,
unchanged.

### Added

- **`kg_prov_export.py --full` exports the whole document.** It implies `--edges` and also carries every field of
  every node and of `meta` as `kg:<key>` (text as a literal, anything else as JSON typed `kg:json`). So the loaded YAML
  can be rebuilt from the RDF, for SPARQL or SHACL over the same data. Measured against criteria registered in
  advance:
  - **Correctness:** structural equality of the loaded YAML in 209 graphs.
  - **Cost:** 0.25 s and 19.7 MB for the whole core corpus on a CI runner, against ceilings of 10 s and 100 MB.

  A first series failed on a ceiling of 3 times the plain export: the real ratio is about 3.6. That ceiling was
  replaced, after the result, by absolute ceilings set knowing the cost was about 1 s. The measurement page says so,
  and the code was frozen before the second series ran.
- **The `rdf` extra.** `pip install "kg-ssot[rdf]"`, or `tools/requirements-rdf.txt` with hashes in the vendor,
  brings rdflib, to read the `kg-prov-export --edges` output in RDF tools. It stays out of the gate profile. A new CI
  job reads the `--edges` output of every valid suite case and of the repository's graphs, rebuilds every edge from
  the RDF alone, checks the standard triples, and serializes to N-Triples.

## [4.28.0] - 2026-10-25

`kg_prov_export.py --edges` exports the edges, with `cito:supports`, `cito:refutes` and `dcterms:replaces` where a
standard term exists; without the option the output does not change. Contract v4.15, unchanged.

### Added

- **`kg_prov_export.py --edges` exports the edges.** By default the exporter still leaves the edges out, since
  derivation in PROV is production, not evidential support, and PROV has no pair for `REFUTES`. With `--edges`, every
  edge, from `edges` and `external_edges`, becomes a `kg:Edge` resource with its type, ends and every key, so it can be
  rebuilt from the RDF. Between two local nodes, `SUPPORTS`, `REFUTES` and `SUPERSEDES` also get the standard
  `cito:supports`, `cito:refutes` and `dcterms:replaces` triples. No edge produces `prov:wasDerivedFrom`, and without
  the option the output does not change.
  - **How it was measured:** against criteria registered before the measurement, on 213 graphs and 9,988 edges. Every
    edge came back from the RDF read by rdflib 7.6.0, every standard triple had the right direction, and the cost was
    1.7 times the plain export.

## [4.27.0] - 2026-10-25

Contract v4.15: an external end can live in a dot folder such as `.github/`, while `.` and `..` still fail; the git
store judges with the same corpus as the gate; `kg_trace` exits 3 on an empty corpus.

### Changed

- **Contract v4.15: an external end can live in a dot folder.** `<path>#<id>` used to require every segment to start
  with a letter, a digit, or `_`, so `.github/` and `.config/`, where a repository keeps its machinery,
  could not be pointed at. A segment can now start with a dot followed by one of those; the segments `.` and `..`
  still fail, since the rule exists to stop traversal. Nothing that passed fails. Both readers change together, for the
  outgoing and the incoming end, with eight new cases in the suite (five of form, three of corpus with a target in a
  dot folder). Found by an adopter whose studies point to a registry under a dot folder.
- **The git store judges with the same corpus as the gate.** `kg_store` (`GitStore`) now reads the tracked graphs
  in dot folders when it checks external ends, so a graph that points there can be written, and a change there can stop
  a write that would leave an end dangling. It still never writes in a dot folder, and `list()`, `read()` and the MCP
  `kg_query` and `kg_terms` tools see only the store's own names.
- **`kg_trace.py check` exits 3 when no graph was read.** It used to print "no graph read" with rc 0, which a CI that
  reads only the rc took as "every trace resolves". The JSON already said `graphs: 0`.

## [4.26.0] - 2026-10-25

`kg_query --semantic` finds the node when the question uses other words than the label, fusing the text search and a
local embedding model; optional, and outside every verdict. Contract v4.14, unchanged.

### Added

- **`kg_query --semantic`, the search by meaning.** A question with other words than the label used to find nothing:
  `--text` matches words. `--semantic "<question>"` orders the nodes that pass the other filters by similarity, using
  a local multilingual embedding model; with `--text <term>`, both lists are fused by RRF (k=60). On a curator's
  pre-registered bench of 20 questions, the fusion found 14, the vector alone 12 and the text alone 9. The JSON gains
  `semantic` (mode, model with revision and sha256, index use) and a `rank` per node; rc 3 says the vector cannot run
  here, so a caller falls back to `--text` and says so. Without `--semantic`, the output does not change. The MCP
  `kg_query` tool takes `semantic` too.
- **`kg_vector.py`, the model and the index.** `fetch` downloads the ONNX model pinned by revision and sha256, and
  `index` keeps a cache in `.kg-ssot/vector/` that redoes only the nodes that changed. Optional: `pip install
  "kg-ssot[vector]"` (onnxruntime, tokenizers, numpy), or `tools/requirements-vector.txt` with hashes in the vendor.
  Nothing here enters a verdict. Also on PyPI as `kg-vector`. The `gate` profile carries `tools/kg_vector.py` and
  `tools/requirements-vector.txt` (17 files), because `kg_query` imports the module for `--semantic`.

### Fixed

- **`kg_query`, `kg_diff` and `kg_migrate` write UTF-8 when the output goes to a file or a pipe.** On Windows the
  default was cp1252, and a label with `→` or a character outside it crashed the command; an accented label came out
  in another encoding. Found by the new CI job, which saved a query's JSON to a file.

## [4.25.1] - 2026-10-24

`kg_trace.py` now says where each trace resolves, and the `gate` profile carries what it needs to run. Contract v4.14,
unchanged.

### Added

- **`kg_trace.py` lists where each trace resolves.** The JSON (`kg-ssot.trace/1`) gains `resolved_targets`: for each
  trace that resolves, the file, the node id and type, the judged target, the `path` of what the check saw exist,
  relative to the root and with links followed, and its `kind` (`file` or `dir`). An adopter that builds a read index from the traces no longer needs
  its own resolver. The field is additive and not required, so the output of 4.25.0 stays valid.

### Fixed

- **The `gate` profile carries what `kg_trace.py` imports.** The profile now has 15 files: `tools/kg_trace.py`,
  `tools/kg_query.py`, which it imports, and `spec/trace.schema.json`, which defines its output, come along. Before, an adopter on `--profile gate` could not run the trace
  check. The release check now requires every tool of a profile to bring the `kg_*` modules it imports.

## [4.25.0] - 2026-10-24

A node's `trace:` that points to a moved file no longer passes in silence: `kg_trace.py` checks each anchor against the
files of the repository. Contract v4.14, unchanged.

### Added

- **`kg_trace.py`, the trace that does not resolve.** A node's `trace:` that points to a moved or renamed file passed
  the gate in silence: the reader does not touch the disk. `kg_trace.py check --root .` checks each anchor from the
  repository root and reports `integrity.trace-target-missing` (`kg-ssot.trace/1`). It judges only the text that looks
  like a path of the repository, and counts apart what it does not judge (absolute or URL, a declared
  `--external-root`, not a path). A name without a slash comes in only as a file tracked at the root with the exact
  name. It resolves at the root, in the graph's folder, or in its parent, and a target that leaves the root does not
  resolve. The rules are an adopter's resolver, measured on thousands of traces; on that adopter's corpus the tool
  judges the same 2,500 nodes, with 0 missing. Also on PyPI as `kg-trace`.

## [4.24.0] - 2026-10-24

An adopter can bench a commit before its tag without retagging it, and the bench vendor never passes for a release.
Contract v4.14, unchanged.

### Added

- **`kg_vendor.py update --ref <commit>`, for the bench before a tag.** An adopter that tests a release before it
  exists had to retag a commit locally, because `--tag` rightly refuses a commit whose `spec/release.json` declares
  another version. `--ref` brings the tree of a commit as it is; the stamp says `unreleased` and keeps the commit, and
  `check` fails on that vendor (`UNRELEASED VENDOR`, rc 1) unless `--allow-unreleased` is given, so a bench vendor
  never passes for a release in CI. `kg_gate.py` refuses one the same way (`--allow-unreleased`, and never
  `--update` from a bench vendor), so a CI that runs only the gate does not take the bench for a release. A later
  `update --tag` replaces it without `--force`. Requested by an adopter's bench.

## [4.23.0] - 2026-10-23

A short code gets a readable name in its own vocabulary, and the codes in prose are checked against it, with a
ratchet. Contract v4.14: `x_term.scheme` and one warning in the SHOULD, nothing that passed fails.

### Added

- **A short code with a readable name (contract v4.14).** A code like `O1` or `r16` keeps its short, stable id and
  gets a name in a vocabulary: the code is the `notation` of an `x_term`, the name is the `pref`, and the new
  `x_term.scheme` (a slug) says which vocabulary it belongs to, as `skos:notation`, `skos:prefLabel`, and
  `skos:inScheme` do in SKOS. Without a scheme, the scheme is the graph. Both readers warn
  `integrity.term-notation-duplicate` when two live terms share a notation in the same scheme (SKOS §6.5.3). SHOULD
  only: nothing that passed fails. Measured before the design: 71 opaque codes in the product's own graphs, with two
  real collisions (`O1` and `V1` each meant two things), and hundreds in an adopter's.
- **`kg_vocab.py` resolves codes and checks them in prose.** `lookup` matches a `notation` exactly, alone or as
  `scheme:notation`; `terms` gives each term its effective `scheme`; `export --to skos` writes `skos:inScheme` and the
  `skos:ConceptScheme`. The new `lint` reads labels and narratives, finds codes by a regex (`--pattern`), and reports
  `vocab.notation-duplicate` across the corpus, `vocab.code-unresolved`, and `vocab.code-ambiguous` (a code in two
  schemes, none of them the graph's own). `--external soc2='CC[0-9]+'` declares an outside code system, and
  `--baseline <file> [--update]` is the gate's ratchet: the codes that exist do not block, a new one must be born with
  a name, and naming the first term of a colliding code does not charge for the old mentions (`reclassified`).

### Changed

- **`kg_query.py --text` no longer gives a silent zero.** It compares without case or accents (`verificacao` matches
  `Verificação`); when the whole text is a term of the vocabulary (its `pref`, a current synonym, or its `notation`),
  the term and every node with any of its forms as a whole word match too (`expanded`; a case-scoped or retired synonym
  does not expand, and a notation matches exactly); and an empty result carries a `hint` that says when the zero comes
  from the other filters. Requested
  by an adopter that measured «PDF digitalizado», «reconhecimento óptico», and «verificacao» each giving 0 in silence.

## [4.22.0] - 2026-10-23

The audit package by question: one row per questionnaire item, with the answer, the dated evidence, and the gaps it
computes, in CSV, XLSX, or JSON. Contract v4.13: `x_questionnaire.role` in the SHOULD, nothing that passed fails.

### Added

- **The audit package by question (`kg_audit.py`).** An auditor asks for the package by question; until now an adopter
  kept it by hand next to the graph. The tool exports one row per questionnaire item (the pair of name and number that
  `x_questionnaire` gives): the question, the answer (by the profile, and a node without the profile by `DEPENDS_ON` in
  either direction), the verdict, the required evidence, the evidence (`SUPPORTS` to the answer, or `SUPPORTS` or
  `TRACES_TO` to the question, a request, or a requirement, also from another graph) with its date, scope, and due
  date, the contradictions (`REFUTES`), the evidence requests, the owner, and the gaps it computes: `no-answer` (no live
  answer: a `refuted` or `superseded` one does not count, nor does its evidence), `contradicted`, `no-confirmed-evidence`,
  `evidence-unstamped`, `evidence-cadence-invalid`, `evidence-due`, and `verdict-open`. What it cannot use (a `role`
  outside the enum, a question number that is not text, a malformed profile) comes out in `skipped`, in the package
  itself, never in silence. Formats:
  - CSV, with the questions or the evidence, and a leading apostrophe on a cell that would run as a formula;
  - XLSX with the questions, the evidence, and what was skipped, written with the standard library only, with stable bytes;
  - JSON, `kg-ssot.audit/1` (`spec/audit.schema.json`).

  `--column` brings an adopter's own key of the answer as a column, `--as-of` sets the day the evidence is due against,
  and `--fail-on-gap` gives rc 1 for CI. A graph that does not read gives rc 1, because the package would be incomplete
  in silence. Also on PyPI as `kg-audit`. Measured on an adopter's graphs before the cut.
- **`x_questionnaire.role` (contract v4.13).** `item`, the default; `evidence_request`, a request to a person for
  evidence; or `evidence_requirement`, the evidence an item requires. Without it, only an id prefix told them apart.
  SHOULD only: another value warns as `form.enum.node.x_questionnaire.role`, and nothing that passed fails.

## [4.21.1] - 2026-10-23

`kg_criterion.py check` reports what it cannot check instead of skipping it. Contract v4.12, unchanged.

### Fixed

- **`kg_criterion.py check` no longer skips a criterion it cannot check.** A `sha256` of digits alone without quotes
  reads as a number in YAML, and the version left the check with rc 0 and no finding. Now a version whose `sha256` is
  not text, or that lacks exactly one of `ref` and `text` in text, an `x_measured_under` that is not a map with a list
  of citation maps, and a citation of another graph whose `sha256` is not text (even when that graph was not given)
  come out as `integrity.criterion-malformed`, with rc 1. The reader already warned about the type
  (`form.type`); only the check passed in silence. Found by an adopter's test bench.

## [4.21.0] - 2026-10-23

A yardstick fixed before the data becomes part of the contract, and an adopter's own `x_` keys move into the
canonical profiles. Contract v4.12: two SHOULD profiles and five warnings, nothing that passed fails.

### Added

- **The pre-registered criterion (contract v4.12).** Changing a yardstick after seeing the data becomes a dated
  amendment instead of a rewrite, as in OSF Preregistration and the versioned amendments of a clinical trial registry.
  Two SHOULD profiles: `x_criterion`, one node per version of a criterion (`id`, `version`, `registered_at`, `sha256`,
  and either `ref` or `text`; `amends` with `reason` for an amendment), and `x_measured_under`, on the result
  (`measured_at`, and `criteria`, a list of `{criterion, sha256}`). Both readers, Python and JavaScript, warn about
  five things between nodes of the same graph, without computing a hash:
  - `integrity.criterion-unknown`: the cited criterion, or the `amends`, is not a criterion node of the graph;
  - `integrity.criterion-amends-mismatch`: the amendment points to a version of another criterion, or comes back to
    itself;
  - `integrity.criterion-sha-mismatch`: the cited `sha256` is not the one of the version;
  - `integrity.measured-post-hoc`: measured in the round that motivated the version, or before it was registered;
  - `integrity.measured-order-unknown`: the dates cannot tell the order (the same day, or a day apart when one of them
    has no time zone).

  `ref` and `text` together warn as `form.exclusive.node.x_criterion`, a new form kind. Requested by an adopter whose
  own reviewer caught a yardstick changed after the data.
- **`kg_criterion.py`** prints the `sha256` of a criterion (`digest`):
  - for `text`: UTF-8, LF, without trailing spaces;
  - for a whole file: the bytes, with CRLF turned into LF;
  - for a list item in a JSON or YAML file: its JCS form (RFC 8785), selected by JSON Pointer or by `id`.

  `check` verifies every version against its text or file, and every `<path>#<id>` citation of another graph
  (`kg-ssot.criterion/1`, `spec/criterion.schema.json`); it fails on a finding or on a graph that does not read, and
  belongs next to the gate in CI, because the reader computes no hash. It is also the `kg-criterion` command of the PyPI package.
- The suite goes from 390 to 438 cases (`latest/form/profiles/` and the new `latest/integrity/criterion/`).
- **`kg_migrate.py nest` moves an adopter's own `x_` keys into a canonical node profile** (`x_mirror`, `x_doc_cycle`,
  `x_questionnaire`), as a map says (`spec/kg-migrate-nest.schema.json`): each field from a constant, from an `x_` key
  that leaves the node, or from a key that stays, through an optional regex and value table. A key moved through a
  regex or a prefix needs `raw: true`, which keeps its original value in `x_raw`, so no text is lost. A value with no
  code, a missing required source, a profile that fails its schema, an alias, or a node in flow style goes to the
  reviewer in the plan, never guessed. Requested by an adopter; on a copy of their two graphs (108 nodes, 168 keys),
  106 profiles built and 2 left for review.

### Fixed

- **A missing required field counts once.** In the reference reader, an object with N required fields missing counted
  each of them N times: a `meta` with neither `schema_version` nor `id` showed `form.required.meta.id ×2`, and a node
  with three missing fields, `×3` for each. The JavaScript reader already counted right. The verdict, the set of codes,
  and the suite do not change; the counts in the summary, in `--where`, in the JSON verdict, and in the gate's
  per-occurrence baseline go down to the real number. Found by an adopter's test bench.

## [4.20.0] - 2026-10-23

The store stops re-judging graphs that did not change, the vendor stamp becomes a public rule in every tool, and
`kg_diff` names the working tree. Contract v4.11, unchanged.

### Added

- **`kg_diff.py` compares with the working tree by name.** `--to WORKTREE` is the same as leaving `--to` out, and
  `WORKTREE:PATH` reads the working-tree file, so `HEAD:x.kg.yaml WORKTREE:x.kg.yaml` reviews an edit before the commit
  (requested by an adopter; `--to WORKTREE` was a bad revision). `WORKTREE:PATH` starts from the repository root, like
  `REV:PATH`, and a path that leaves the repository is broken input. In the JSON, `after` is now `WORKTREE` instead of
  the Portuguese label the working tree had. A branch or tag named `WORKTREE` is now reached as `refs/heads/WORKTREE` or
  `refs/tags/WORKTREE`.

### Changed

- **The store no longer re-judges a graph that points to the written one and has not changed.** `kg_store` keeps the
  verdict of each judged graph in memory (`kg_validate.JudgeCache`), keyed by the text, both schemas, the language,
  the limit, and whether each external end resolves. With 50 pointing graphs of 820 KB, the second write of the target
  went from 41 s to 3.3 s, and writing the same text again from 44 s to 0.35 s; the first write in a process costs the
  same. A broken external end still fails, and a new contract judges everything again. `kg_validate.judge()` takes the
  cache as an optional `cache=` argument.
- **A folder with the `.kg-ssot-version` stamp is the vendor, in every tool that reads a repository.** Since 4.19.1
  only `kg_gate.py` left it out of the corpus; `kg_query.py`, `kg_vocab.py`, `kg_migrate.py`, and `kg_diff.py --from`
  excluded only `vendor/*` at the root, so a vendor elsewhere brought its example graphs in. A stamp at the root of
  what is read does not count, in every tool, the gate included: reading a folder that is the vendor reads its graphs.
  The rule is now public (`kg_validate.VENDOR_STAMP`, `vendor_dirs`, `in_vendor`, `find_vendor_dirs`) and documented
  in ADOPTING, for an adopter's own tools to follow
  (requested by an adopter whose trace resolver counted the vendor's example graph).

### Fixed

- **A gate test depended on the date.** Each accepted regression lives in `accepted/<hash>.json`, and the hash
  includes the date, so the reading order changed from one day to the next. The test now checks that the regressions
  accumulate, not their order.

## [4.19.1] - 2026-10-22

The gate leaves the KG-SSOT vendor out of the adopter's corpus. Contract v4.11, unchanged.

### Fixed

- **`kg_gate.py` counted the vendor's example graph as an adopter graph.** The 4.19.0 vendor brings
  `spec/vocab-examples/cmed-dictionary.kg.yaml` outside `fixtures/`, and a `--update` would write it into the baseline
  (found by an adopter before any `--update`). The gate now leaves out, by default, every file in a folder with the
  `.kg-ssot-version` stamp, wherever the vendor lives; `--no-default-excludes` brings it back.

## [4.19.0] - 2026-10-22

A domain vocabulary you can verify, synonym by synonym, and a shape for the `x_` keys that adopters repeat. Contract
v4.11.

### Added

- **The `x_term` profile (contract v4.11, SHOULD):** a term is a node with the preferred label (`pref`) and its
  synonyms, each with `kind` (`alt` or `hidden`, as in SKOS), `source`, `locator`, the `version` of the document,
  `verified_at`, `reverify_every`, `scope` (`domain`, or `case` with the case named, and an optional jurisdiction)
  and `retired` (`true` for the old name). A retired term is the node with `status: superseded` and a `SUPERSEDES` edge
  from the term that replaces it. A real example from the open data dictionary of the Brazilian drug price regulator
  ships in `spec/vocab-examples/cmed-dictionary.kg.yaml`.
- **`kg_vocab.py`:** `terms` lists the terms and what is due, `lookup` resolves a text to its term (without case,
  accents or repeated spaces; a case-scoped synonym only with `--case`), and `export` writes SKOS-XL with the
  ISO 25964 names in Turtle (`--to skos`) or one item per term for Apache Ossie, with `ai_context.synonyms` and the
  provenance of each synonym in `custom_extensions` (`--to ossie`). JSON output: `kg-ssot.vocab/1`
  (`spec/vocab.schema.json`). It also ships as the `kg-vocab` command in the PyPI package.
- **The `kg_terms` tool in the MCP server:** the same lookup over the store, read-only, with the synonyms' provenance
  and the term that replaces a superseded one.
- **The other canonical `x_` profiles (SHOULD, judged only when the key is present):** `x_mirror` (a record copied
  from another system, with `synced_at` and `resync_every`), `x_doc_cycle` (the life cycle of an external document),
  `x_questionnaire` (the link to the questions of an external questionnaire), `x_severity` (`critical` to `info`), and
  `x_confidence` and `x_provisional` on the edge.
- **`kg_migrate.py keys`:** renames each key the contract does not know to `x_<key>`, by text and with invariance
  checks; the known keys come from the MUST schema. Measured on a copy of the core's 15 graphs that failed the MUST on
  a foreign key: 14 pass afterwards.
- **`meta.title` and `meta.slug`** become known keys (MUST, a widening: nothing that passed fails).

### Changed

- **The due report** (`kg_validate.py --due`) also lists the synonyms of `x_term`, `x_mirror` and `x_doc_cycle`,
  with `subject` and `detail`; a node's entry and `schema_version` stay the same.
- **A list item inside a node keeps its path in the code** (`form.type.node.x_term.labels.item`), in both readers.
- **Upgrade note:** if you already use one of the profile names with another shape, the gate shows a new SHOULD code.
  Measured before the tag on the three adopters: one does (`x_severity` with values in Portuguese, already converted). Convert
  the values or accept it once with `--accept-regression`. The suite goes to 390 cases.

## [4.18.0] - 2026-10-22

KG-SSOT now speaks English first. The tools, the documentation and the listings are in English, and the full
Brazilian Portuguese translation ships next to them. Contract v4.10, unchanged.

### Changed

- **The tools print in English by default.** `kg_validate`, `kg_gate`, `kg_vendor`, `kg_store`, `kg_migrate`,
  `kg_query`, `kg_diff`, `kg_conformance`, `kg_mcp`, `kg_prov_export`, `kg_release_notes` and the npm CLI pick the
  language the gettext way: `KG_SSOT_LANG`, then `LANGUAGE`, `LC_ALL`, `LC_MESSAGES` and `LANG`. A `pt_BR` locale (or
  `KG_SSOT_LANG=pt-BR`) gives Brazilian Portuguese; `C`, `POSIX` and anything without a catalog give English.
- **Upgrade note:** machine-readable data does not change with the language: JSON keys and structure, error codes,
  exit codes, the verdict `place` (`nó X`, `aresta #n`) and `path`, the `--where` location and the `kg_migrate` TSV.
  Human text does: the terminal output and, inside JSON, the `message`, `hint` and `error` strings, which were always
  Portuguese before and are now English unless the locale is `pt_BR` (a CI runner with `LANG=C.UTF-8` gets English).
  Compare by code, never by message. If your CI greps the human output (`PASSA`, `✗ PIOROU`, `ENTRADA QUEBRADA`),
  either set `KG_SSOT_LANG=pt-BR` or match both languages (`PASS`, `✗ WORSE`, `BROKEN INPUT`); better yet, decide on
  the exit code.
- The MCP server speaks English in every locale: tool descriptions, instructions, errors and the text inside results
  are protocol (and prompt for the model), so they no longer depend on the server's environment. An external gate
  (`--gate-cmd`) run by the server gets `KG_SSOT_LANG=en` for the same reason. The Claude Desktop listing is
  translated by the extension's localization instead.
- As in gettext, `LANGUAGE` only applies when the effective locale is not `C`: `LC_ALL=C` forces English even on a
  desktop with `LANGUAGE=pt_BR:en`.
- The documentation is written in English and translated to Brazilian Portuguese: `README.md` and `README.pt-BR.md`,
  `ADOPTING.md` and `ADOPTING.pt-BR.md`, `spec/conformance/README.md` and its `.pt-BR.md`, and the manual in
  `docs/manual/` with the translation in `docs/manual/pt-BR/`. The manual chapters have English file names now
  (`04-contract.md`, `05-tools.md`, ...); the Portuguese chapters keep their old names under `pt-BR/`.
- The listings are in English: the PyPI and npm READMEs, the MCP Registry description and the Claude Desktop extension
  (`.mcpb`), which carries a pt-BR localization (`mcpb-resources/pt-BR.json`) for clients set to Portuguese.
- `llms.txt` and `llms-full.txt` are in English and read the English documentation.

### Added

- `tools/kg_i18n.py` and the catalog `locale/pt_BR/LC_MESSAGES/kg-ssot.po` (gettext format, 446 messages). They ship
  in the release, in the `gate` profile and in the Python package; `kg_vendor.py update` brings them with the tag.
  Without them, the vendored tools cannot start.
- `kg_migrate plan --json` reports broken input as JSON too (`{"error": ..., "reason": "broken_input"}`, exit 2).
  A usage error from the argument parser also exits 2 but writes nothing to stdout, so a script can tell them apart
  without matching text.
- `kg_store.InsideGitWorktree`, a `StoreError` subclass for a disk or versioned root inside a git worktree, so code
  that picks the backend decides by type instead of by message.

## [4.17.2] - 2026-10-22

The MCP server tells clients which tools only read. Contract v4.10, unchanged.

### Added

- Every tool in `kg_mcp` now announces MCP tool annotations: `kg_validate`, `kg_get`, `kg_list`, `kg_query`,
  `kg_history` and `kg_schema_help` are read-only and idempotent; `kg_write` and `kg_delete` are destructive. None
  reaches outside the local store (`openWorldHint: false`). A client can skip confirmation for reads and ask before a
  write or delete. They are hints; the store gate still decides what is written.

## [4.17.1] - 2026-10-22

Field fixes to the query and diff tools, found by adopters on their first real use of 4.17.0. Contract v4.10, unchanged.

### Changed

- `kg_query --root` and `kg_diff --from` now leave vendored code and test fixtures out by default (`vendor/*`,
  `fixtures/*`, `*/fixtures/*`, `docs/materials/*`). In one adopter, `--root` read 411 graphs for 29 real ones.
  `--no-default-excludes` reads everything; a path given explicitly is never excluded.
- `kg_query` JSON output now reports the corpus `root`.

### Added

- `kg_diff` marks a field renamed with the same value as a rename (`renamed_from` / `renamed_to`). Both entries stay in
  the JSON, so the `kg-ssot.diff/1` format is unchanged; only a non-trivial value that is unique on both sides is paired.
- The query and diff tests run in CI.

## [4.17.0] - 2026-10-21

Query, projection and diff for a whole corpus of graphs. Contract v4.10, unchanged.

### Added

- `kg_query.py`: select nodes across many graphs (id, prefix, type, status, plane, layer, label words, the open
  queue, nodes not verified since a date, the neighborhood of a node) and project every edge with the label of the
  other end, local or external, with cursor pagination. Output format `kg-ssot.query/1` (`spec/query.schema.json`).
- `kg_query` tool in the MCP server, scoped to the caller's store area, with a byte ceiling per page.
- `kg_diff.py`: diff two graphs, or everything that changed between two git revisions, aligned by node id and field by
  field, read from git without a checkout. `--ignore` drops a field a generator re-stamps. Output format
  `kg-ssot.diff/1` (`spec/diff.schema.json`).
- PyPI commands `kg-query` and `kg-diff`; the MCPB lists 8 tools.
- Two conformance cases (356 in `latest/`).

## [4.16.1] - 2026-10-21

Contract v4.10: the reference reader and the JavaScript reader agree on three rare YAML cases. No reference verdict
changes, and none of the 1,633 real graphs measured in four repositories changes its codes.

### Fixed

- Error order follows the document: a duplicate key that comes before a duplicate anchor or an undefined alias gives
  `parse.duplicate-key`, as in the JavaScript reader.
- JavaScript reader: an empty line after an escaped line break inside double quotes is a line feed, as the YAML spec
  says; a leading byte-order mark does not count as a column.
- Five conformance cases (354).

## [4.16.0] - 2026-10-21

The frictionless gate. Contract v4.9, unchanged.

### Changed

- The gate baseline is a folder, `.kg-ssot/gate/`, with one record per graph keyed by `meta.id`: branches that touch
  different graphs touch different files, so the baseline merges without conflict.
- A contract identity change with no verdict change passes with a notice (rc 0); `--strict-identity` restores the old
  behavior. The vendor checks the schemas against their stamp.

[Unreleased]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.19.1...HEAD
[4.19.1]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.19.0...kg-ssot-v4.19.1
[4.19.0]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.18.0...kg-ssot-v4.19.0
[4.18.0]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.17.2...kg-ssot-v4.18.0
[4.17.2]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.17.1...kg-ssot-v4.17.2
[4.17.1]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.17.0...kg-ssot-v4.17.1
[4.17.0]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.16.1...kg-ssot-v4.17.0
[4.16.1]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.16.0...kg-ssot-v4.16.1
[4.16.0]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.15.1...kg-ssot-v4.16.0
