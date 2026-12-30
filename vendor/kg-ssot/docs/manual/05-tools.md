# 5. Tools

**English** | [Português (Brasil)](pt-BR/05-ferramentas.md)

[← The contract](04-contract.md) · [Contents](README.md) · [Adoption and CI →](06-adoption-and-ci.md)

The tools that ship in the release live in `tools/`. They need only Python 3.12 or later and the pinned, hashed
versions in [`tools/requirements.txt`](../../tools/requirements.txt) (PyYAML and jsonschema, plus the jsonschema
dependencies).

```bash
python3 -m venv .venv && .venv/bin/pip install --require-hashes -r tools/requirements.txt
```

Every `rc` follows the same convention: **0** passed, **1** something failed, **2** the input is broken (an unreadable
file, a missing baseline, a tag that does not exist). An rc 2 never counts as green.

The examples below run in a demo repository with the kit in `vendor/kg-ssot`. In a clone of the product, replace
`vendor/kg-ssot/tools/` with `tools/`.

## Output language

Since 4.18.0, the tools print their human output in English by default, and in Brazilian Portuguese when you ask for
it. Each tool picks the language the gettext way and stops at the first variable that is set:

1. `KG_SSOT_LANG`, the override for KG-SSOT alone (`pt-BR`, `pt_BR`, or `en`);
2. `LANGUAGE`, a colon-separated list (`pt_BR:en`), where the first language with a catalog wins;
3. `LC_ALL`, then `LC_MESSAGES`, then `LANG` (`pt_BR.UTF-8`).

An empty variable counts as unset. `C` and `POSIX` mean English. So does a language with no catalog: the variable
that is set still decides, and the tools do not fall through to the next one. A bare `pt` matches `pt_BR`. A sentence that has no
translation yet prints in English. The catalog is `locale/pt_BR/LC_MESSAGES/kg-ssot.po`, and it travels in the
release and in the vendor (also in `--profile gate`).

```bash
KG_SSOT_LANG=pt-BR python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/broken.kg.yaml
KG_SSOT_LANG=en python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/broken.kg.yaml
```

Data does not change language. The JSON structure and its keys, the codes (`form.required.node.label`), the exit
codes, the place of an occurrence (`nó C_RETRY_SAFE`, `aresta #3`, `arquivo`), and the TSV sheet of `kg_migrate.py`
stay the same in every language. The `message` and `hint` fields of a verdict are text for people: they follow the
language on the command line. The MCP server speaks English in every locale, because its descriptions, errors and
results are protocol and prompt for the model. As in gettext, `LANGUAGE` only applies when the effective locale is
not `C`, so `LC_ALL=C` forces English. To make a CI step independent of the language, decide on the rc, as
[chapter 6](06-adoption-and-ci.md#output-language-in-ci) shows.

## `kg_validate.py`: the reference reader

Validates one or more files against the current contract.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/example.kg.yaml docs/broken.kg.yaml
```

```text
PASS docs/example.kg.yaml
FAIL docs/broken.kg.yaml
  MUST   form.required.node.provenance ×1 · form.unknown-key.node.priority ×1
  SHOULD form.required.node.verified_against ×1 · integrity.untraced-decision ×1 · yaml.unquoted-date ×1
· 2 files; 1 pass the MUST; 1 with a SHOULD warning (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

rc 1. To see **which node** each code comes from, use `--where`:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --where docs/broken.kg.yaml
```

```text
FAIL docs/broken.kg.yaml
  MUST   form.required.node.provenance ×1 · form.unknown-key.node.priority ×1
  SHOULD form.required.node.verified_against ×1 · integrity.untraced-decision ×1 · yaml.unquoted-date ×1
    MUST   form.required.node.provenance  nó C_RETRY_SAFE
           → Add provenance with source, locator, and method; with no recoverable source, change the status to unverifiable.
    MUST   form.unknown-key.node.priority  nó C_RETRY_SAFE
           → Rename the key with the x_ prefix (an extension that readers ignore) or remove it.
    SHOULD form.required.node.verified_against  nó C_RETRY_SAFE
    SHOULD integrity.untraced-decision  nó D_RETRY_POLICY
    SHOULD yaml.unquoted-date  arquivo
· 1 files; 0 pass the MUST; 1 with a SHOULD warning (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

Useful options:

| Option | Effect |
|---|---|
| `--where` | One line per occurrence, with the node or the edge; on a MUST occurrence, the fix comes right below |
| `--corpus DIR` | Checks the external end of each `external_edges` entry against the `.kg.yaml` and `.kg.json` files that git tracks under `DIR` (outside a git repository, all of them) |
| `--schema F` | Validates against another MUST schema (the SHOULD schema next to it comes along, if there is one) |
| `--format json` | The structured verdict on stdout (see below), for tools and MCP servers |
| `--limit N` | With `--format json`, how many occurrences per file (default 50); the summary counts all of them |
| `-` in place of the file | Reads the graph from stdin, with no temporary file; `--stdin-format json` reads a `.kg.json` graph (default `yaml`) |
| `--should-schema F` | With `--schema`, the SHOULD schema that goes with it (in place of the one next to it) |
| `--due YYYY-MM-DD` | Instead of the verdict, the due report on that date (since 4.15.0): each node with `reverify_every` whose `verified_at` plus the cadence falls on or before the date, each node that has a cadence but no stamp, and each node that has only `reverify_on`. Since 4.19.0 it also lists the canonical profiles with a cadence: each synonym of an `x_term` that is not retired, `x_mirror` (`synced_at` plus `resync_every`), and `x_doc_cycle` (`checked_at` plus `recheck_every`), with `subject` and `detail` in the JSON. The rc is 0 (or 2 on broken input): being due never fails, and the report does not judge the graph (the gate is still `kg_gate.py`). A file that does not parse shows up as `UNREADABLE`; in a scheduled job, check that list, because the rc does not flag it. A malformed or zero cadence stays out of the report (the SHOULD warning flags it), and so does a due date after the year 9999. With `--format json`, the output uses the `kg-ssot.due/1` format (`spec/due.schema.json`). Since 4.52.0 (contract v4.23) it also lists the disposal deadline of the whole graph (`meta.x_dispose_by`, chapter 3): the graph whose date falls on or before the date (`DISPOSAL DUE`, `dispose` in the JSON), the same graph held by an `x_hold` whose `until` has not passed (`DISPOSAL HELD`, `dispose_held`), and, in a graph with `x_dispose_by`, every node with `retain_for` as a conflict for the owner (`CONFLICT`, `dispose_conflict`), without computing which one prevails. A graph whose `x_dispose_by` is not a `YYYY-MM-DD` date shows up as `DISPOSAL UNREADABLE` (`dispose_malformed`), on any date, and an `x_hold` whose `until` cannot be read is named on the entry (`hold_unreadable`) and does not suspend. The lists show up only when they have something, so the report of a graph without the profile is the same as before and stays valid in the earlier schema: the `schema_version` does not change. A report that carries the new lists does not validate against the earlier schema, which closes the top level with `additionalProperties: false`: if you validate the report, bring the new `spec/due.schema.json`. A `days_late` of 0 is printed as `(on the date)`, the date given to `--due`. The date opens the disposal procedure; nothing is deleted |

The `--json OUT`, `--spike`, `--git`, `--rev`, and `--list` options belong to the measurement instrument that gave
rise to the contract (the "spike"). They write and replay a frozen legacy format and are not part of the stable
interface. For tools, use `--format json`. `OUT` is the file to write, not a switch: since 4.69 a path that ends in
`.kg.yaml` or `.kg.json`, or that is one of the files read, is refused with rc 2 before anything is written.

With `external_edges` and no `--corpus`, the reader warns that it did not check the external end:

```text
PASS docs/decision.kg.yaml
· 1 files; 1 pass the MUST; 0 with a SHOULD warning (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
· 1 file(s) with external_edges: the external end was NOT verified (run with --corpus <repository root>)
```

### One code, without a file: `--explain` (4.69)

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --explain form.required.node.provenance
```

```text
form.required.node.provenance
  severity: MUST or SHOULD
  (the same form fails in one case and warns in another: the --where output says which)
  emitted by: kg_validate.py
  what it means: Missing required field "provenance" in the node.
  how to fix: Add provenance with source, locator, and method; with no recoverable source, change the status to unverifiable (on a decision, cite who decided, as testimony).
  example: spec/examples/evidence.kg.yaml
  manual: docs/manual/09-troubleshooting.md#common-must-codes
```

`--explain CODE` answers before reading any file, so it works for a code someone pasted from a CI log. The severity
comes from the layer that emits the code, the same split the output uses: parse, structural integrity and the `on` key
fail (MUST); coherence and the YAML profile points warn (SHOULD); a `form.*` code follows the schema that holds its rule.
A code whose form fails in one case and warns in another says `MUST or SHOULD`, and a code that only a corpus tool
emits (`kg_trace.py`, `kg_criterion.py`) says `CHECK` and names the tool. The example comes from an explicit map of
codes to `spec/examples/`; a code with no example of its own points to `spec/examples/minimal.kg.yaml`. The manual entry
is a section of [chapter 9](09-troubleshooting.md). `--format json` gives the same as one object
(`kg-ssot.explain/1`: `code`, `severity`, `emitted_by`, `message`, `hint`, `example_path`, `manual`). An unknown code,
or `--explain` mixed with files or another mode, is broken input (rc 2), with no traceback.

### The structured verdict (`--format json`)

If you call the reader from a program (a CI job, an MCP server, a chat), `--format json` returns the verdict in a
versioned format, `kg-ssot.verdict/1`, with a JSON Schema in `spec/verdict.schema.json`. Real output for a suite
case:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --format json \
  vendor/kg-ssot/spec/conformance/fixtures/latest/form/minimal/bad-node-missing-label.kg.yaml
```

```text
{
 "schema_version": "kg-ssot.verdict/1",
 "contract": {
  "must": "spec/kg-contract-v4.schema.json",
  "should": "spec/kg-contract-v4.should.schema.json",
  "release": "kg-ssot-v4.39.0",
  "sha256": { "must": "6a05cb1e…", "should": "04327d29…" }
 },
 "results": [
  {
   "source": "…/bad-node-missing-label.kg.yaml",
   "verdict": "FAIL",
   "summary": { "MUST": { "form.required.node.label": 1 }, "SHOULD": {} },
   "occurrences": [
    {
     "level": "MUST",
     "code": "form.required.node.label",
     "place": "nó Q_A",
     "path": "nodes[0]",
     "line": 5,
     "message": "Missing required field \"label\" in the node.",
     "hint": "Add label: the node's short claim, up to 280 characters."
    }
   ],
   "total": 1,
   "truncated": false,
   "external_checked": true
  }
 ]
}
```

(The two sha256 values and the path are shortened here, and a few objects sit on one line.)

- **What is stable:** `code` is the vocabulary of the suite and the gate, and a tool decides by it. `message` and
  `hint` are text for people: they follow the [output language](#output-language) and may change.
- **Where the occurrence is:** `path` points into the document (`nodes[7].provenance.method`) and `line` is the line
  in the file, in `.kg.yaml` and in `.kg.json`, so an editor can fix the right spot without rewriting the graph.
- **The cutoff:** `summary` counts every occurrence. `occurrences` holds up to `--limit`, and `truncated` and `total`
  tell you whether the list was cut. That way a large graph does not flood a model's context.
- **The contract that judged:** `contract` holds the path, the sha256 of each schema, and the release, for anyone who
  needs to prove which contract judged.
- **The rc:** 0 when every file passes, 1 when any file fails (a file that does not parse fails with `parse.*`, as in
  the suite), and 2 when the input is broken (an unreadable file, an invalid option).
- **Performance:** with libyaml installed (the common case for PyYAML), parsing uses the C parser with the same YAML
  1.2 profile. It falls back to the slower pure parser only for the rare texts where the two can differ (a tab,
  `%YAML`, a surrogate or `\U` escape, a BOM past the start).

### The rhythm report (`--rituals`, 4.55.0)

`--rituals WHEN` replaces the verdict with the rhythm report of the rituals, the nodes with `x_ritual` (chapter 3).
Each one is listed under its `owner`, in one state:

| State | When |
|---|---|
| `OPEN FAILURE` (`failing`) | the most recent run that the report sees ended in `fail` or `error`, and no run passed after it |
| `NEVER RUN` (`never_run`) | no `verified_at`, no `evidence` with `TRACES_TO` to the ritual, and no event in the run log |
| `LATE` (`late`) | by the calendar, when it is expanded (an occurrence of the RRULE after the last run that passed, or after `dtstart` when none passed, and before `WHEN` minus the slack); without it, by the cadence (`verified_at` plus `reverify_every` falls before the day of `WHEN`) |
| `BY EVENT` (`event_only`) | only `reverify_on`, with no cadence and no calendar: there is no deadline to measure |
| `ON TIME` (`on_time`) | the rest, with the last run and the next one by the calendar |

`WHEN` is a date `YYYY-MM-DD`, read as the end of the day in the time zone of each ritual, or an RFC 3339 date-time
with an offset. A ritual whose cadence falls due on that day is not late yet; it is late the day after. With the
calendar expanded, the calendar decides: the cadence counts calendar days, and the calendar knows the weekend, so a
ritual from Monday to Friday is not late on Sunday. The late states add up: a ritual whose first run failed, or that
never ran, also carries `late_by` when occurrences went by, and that is what the gate counts.

**Two sources.** The graph, always: the `verified_at` of the ritual, which has the precision of a day, and the
promoted runs, `evidence` nodes with `TRACES_TO` to the ritual, `x_outcome`, and `x_event.time`. And the run log of the
executor, with `--runs FILE` (repeatable): the CloudEvents it emits, one per run, as JSON Lines, an object, or an
array. The log gives the hour, so an hourly ritual is measured only with it:

```json
{"specversion":"1.0","id":"run-2026-11-17-1400","source":"urn:example:agent:rituals","type":"com.example.ritual.watch.completed","subject":"rituals#R_WATCH","time":"2026-11-17T17:00:40Z","kgssotstarted":"2026-11-17T17:00:02Z","kgssotoutcome":"pass"}
```

`type` is the `emits` of the ritual and `subject` is `<meta.id>#<node id>`. `time` is when the run ended. CloudEvents
has no attribute for the result, so the report reads two extension attributes of KG-SSOT: `kgssotoutcome` (`pass`,
`fail`, or `error`; without it, the run passed) and `kgssotstarted` (when the run started: a run covers the occurrence it started in, so a run from 09:00 to 10:10 does not cover the 10:00 one).
`dataref` points to what the run produced; a run that produced nothing leaves it out, because for CloudEvents `none`
would be a reference to a resource named `none`. The report does not read it. A
conditional ritual that had nothing to say still writes its line, with `pass`: running with nothing to report is not
the same as not running. A line that cannot be read (not JSON, not CloudEvents 1.0, no `type`, `subject`, or `time`,
an unknown outcome) is skipped and counted with its reason, never guessed. A run after `WHEN` does not count, and neither does a day
stamp after the day of `WHEN`. A promoted run without `x_outcome` counts as a run, not as a pass. The day of a
`verified_at` (and of an `evidence` without `x_event.time`) is read in the time zone of the ritual, and it is shown as a
date. When the
log has a run that passed, with its time, on the day of the `verified_at` or later (in the time zone of the ritual or in UTC, for an executor that stamps the UTC date), the day stamp leaves the count, so
the end of the day does not hide the run that was missed at 17:00. Against a failure, the day stamp counts as the start
of its day: a failure at 17:31 is not cleared by a `verified_at` of the same day.

**The calendar.** It is expanded only with the `rituals` extra, `python-dateutil` (`pip install "kg-ssot[rituals]"`,
or `tools/requirements-rituals.txt` with `--require-hashes`; on Windows, the extra also brings `tzdata`, the time zone database the system lacks), and only after the calendar passes the form of the
SHOULD: the expander is lenient and is not the judge. Without the extra, the report measures lateness by the cadence
only, per day, and says so. A time zone that the machine does not know is not expanded either, and the line says why;
the JSON carries the version of the machine's time zone database (`tzdata`). `--grace PT30M` (an ISO 8601 duration
with time only) gives the executor its slack, so the 10:00 occurrence is not late at 10:00:30. The count of missed
occurrences stops at 1000, and the next run is searched up to about two years ahead. A calendar whose `COUNT` or
`UNTIL` was reached says so: what was missed before the end still counts, and nothing after it does. A rule that never occurs (`BYMONTH=2;BYMONTHDAY=30` passes the form) takes
the expander a few seconds per ritual to rule out.

```bash
kg-validate --rituals 2026-11-17T21:10:00Z --runs runs.jsonl --grace PT30M docs/rituals.kg.yaml
```

```text
owner hub-brain
  OPEN FAILURE docs/rituals.kg.yaml  R_REPORT_1730: failed at 2026-11-17T17:31:00-03:00 (evidence:E_RUN_1730_FAIL), no run passed after it; calendar: 1 run(s) missed since 2026-11-17T17:30:00-03:00; last pass 2026-11-16; next 2026-11-18T17:30:00-03:00
  LATE         docs/rituals.kg.yaml  R_WATCH: calendar: 1 run(s) missed since 2026-11-17T17:00:00-03:00; last pass 2026-11-17T16:00:30-03:00; next 2026-11-17T19:00:00-03:00
  ON TIME      docs/rituals.kg.yaml  R_REPORT_1200: last pass 2026-11-17; next 2026-11-18T12:00:00-03:00
· on 2026-11-17T21:10:00Z: 1 with an open failure, 0 never run, 1 late, 0 by event, 1 on time; the report does not change the verdict
· run log: 9 event(s) read, 0 ignored
```

It never changes the verdict: rc is 0, or 2 on broken input (an unreadable log, `WHEN` out of form). With
`--format json`, the output uses the `kg-ssot.rituals/1` format (`spec/rituals.schema.json`); `kg-ssot.due/1` does not
change. To fail a CI on an overdue ritual, see `--rituals-overdue` in `kg_gate.py` below.

## `kg_conformance.py`: the suite

Runs the conformance suite against the reference reader. First the metaschema tests itself, then each manifest is
validated, then each case runs.

```bash
python3 -I tools/kg_conformance.py
```

The last lines:

```text
—
latest: 1100/1100 (gates the rc)
optional: 10/24 (report only)
```

rc 0. `latest/` is the current contract, and a case that fails there fails the run (rc 1). `optional/` is behavior
that a reader **may** implement (today, the semantic layer of freshness and domain, which the reference reader does
not implement), and it never changes the rc. rc 2 means the suite itself is broken: an invalid manifest, a file
outside any manifest, an unknown folder.

## `kg_gate.py`: the per-graph ratchet

The gate is for the CI of a repository that keeps graphs. It measures every `.kg.yaml` and `.kg.json` file **that git
tracks** and compares the result with a baseline (the `.kg-ssot/gate/` folder). The rule: **nothing gets worse**. A
graph that already failed is recorded as inherited debt; a new graph has to pass. A `.kg.json` is read by the same
reader as `kg_validate.py`, under the contract's JSON profile, and goes everywhere a `.kg.yaml` goes: the corpus and
its excludes, the baseline, `--touched`, the output, and the optional checks. Up to 4.56.0 the gate measured only
`.kg.yaml`, and a new graph in `.kg.json` got in with no gate looking at it.

Without a baseline, the gate refuses to run:

```text
GATE BROKEN  missing baseline (.kg-ssot/gate): write the first one with --update
```

rc 2. The first baseline:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
```

```text
  MUST   docs/broken.kg.yaml (inherited): form.required.node.provenance · form.unknown-key.node.priority
  SHOULD form.required.node.verified_against: 1 graph
  SHOULD integrity.untraced-decision: 1 graph
  SHOULD yaml.unquoted-date: 1 graph
baseline written: .kg-ssot/gate (2 graphs, 1 in the inherited debt)
```

A new graph that fails, after `git add`:

```text
✗ WORSE  docs/new.kg.yaml fails MUST: form.required.node.provenance, form.unknown-key.node.priority
✗ WORSE  debt.form.required.node.verified_against: 1 → 2
✗ WORSE  debt.integrity.untraced-decision: 1 → 2
✗ WORSE  debt.yaml.unquoted-date: 1 → 2
· 3 graphs; 1 pass MUST; 1 in the inherited debt
  MUST   docs/broken.kg.yaml (inherited): form.required.node.provenance · form.unknown-key.node.priority
  MUST   docs/new.kg.yaml (new): form.required.node.provenance · form.unknown-key.node.priority
  SHOULD form.required.node.verified_against: 2 graphs
  SHOULD integrity.untraced-decision: 2 graphs
  SHOULD yaml.unquoted-date: 2 graphs
```

rc 1. And when the debt is paid (the inherited graph fixed):

```text
↑ improved docs/broken.kg.yaml: passes MUST (lock in the gain: kg_gate.py --update)
↑ improved debt.form.required.node.verified_against: 1 → 0 (lock in the gain: kg_gate.py --update)
↑ improved debt.integrity.untraced-decision: 1 → 0 (lock in the gain: kg_gate.py --update)
↑ improved debt.yaml.unquoted-date: 1 → 0 (lock in the gain: kg_gate.py --update)
· 2 graphs; 2 pass MUST; 0 in the inherited debt
```

rc 0, with a request to lock in the gain. Run `--update` in the same PR so the debt does not come back.

| Option | Effect |
|---|---|
| `--update` | Writes the baseline. If something got worse, it refuses unless you pass `--accept-regression` |
| `--accept-regression "<reason>"` | Accepts a regression; the reason is recorded in the baseline |
| `--exclude GLOB` | Removes paths from the corpus (repeatable). `*/fixtures/*`, `docs/materials/*`, and the KG-SSOT vendor (any folder with the `.kg-ssot-version` stamp, since 4.19.1) are excluded by default; `--no-default-excludes` brings them back |
| `--granularity node` | With `--update`: counts the SHOULD debt per occurrence, not per graph |
| `--touched BASE` | Since 4.47, another mode, with no baseline: fails only when a node touched since the common ancestor of `BASE` and `HEAD` carries `integrity.bare-decision` or `integrity.superseded-without-successor`. The freshness stamp (`verified_at`, `verified_against`) and, since 4.50, the `provenance.method` class swapped between a Portuguese alias and its canonical English class with the detail after `: ` byte for byte the same (the `kg_migrate.py methods` swap) do not touch a node; any other change does, the method's included. `--touched` does not look at the MUST level; with two nodes of the same id, which the MUST level already fails, the last one counts |
| `--sources` | Off by default. Also checks each cited source of the measured graphs, as `kg_trace.py check --strict-sources` does: a `sha256` or `node_sha256` that does not match, a locator read by its `scheme` that is not found, or a cited file that is gone from git fails (rc 1). With `--touched`, only the changed graphs and the nodes whose cited source changed. Only tracked files are read, from the index blob (a local edit counts after `git add`); a source outside the index is missing, and a submodule not checked out, a `.git`, `.` or `..` segment, and a URL are counted as not checked. The sources of a `.kg.json` are checked too, since 4.56.1. Not with `--update` |
| `--private-repos FILE` | Since 4.51. Off by default. Fails (rc 1) when a private repository is cited without the `private-cite:<id>` marker (contract v4.22); see *A private repository cited without the marker* below. Not with `--update` |
| `--classification-floor LEVEL --area-policy FILE` | Since 4.52. Off by default. Fails (rc 1) when a tracked `.kg.yaml` or `.kg.json` (with `--touched`, a changed one; the default excludes do not apply, only `--exclude`) has its `meta.x_classification` at `LEVEL` or above, in the order of the policy's `levels` (contract v4.23); see *A classification floor* below. Not with `--update` |
| `--classification-cites --area-policy FILE` | Since 4.54.0. Off by default, with or without the floor. Fails (rc 1) when a graph cites, in a structured field, a tracked graph of a higher level than its own, in the order of the policy's `levels`; see *Citations between levels* below. Not with `--update` |
| `--classification-downgrade --area-policy FILE` | Since 4.54.0 (contract v4.24). Off by default, with or without the other two. Fails (rc 1) when the level of a graph dropped against the base (the one of `--touched`, or `--base REF` in the ratchet mode) without the entry of the drop in `meta.x_downgrade`, or with an approver who changed the level; see *A downgrade asks for a trail* below. Not with `--update` |
| `--base REF` | Since 4.54.0. Only with `--classification-downgrade`, in the ratchet mode: the base is the common ancestor of `REF` and `HEAD`. Not with `--touched`, which has its own base |
| `--area-policy-digest sha256:HEX\|@FILE` | Only with `--area-policy`. The digest the policy must have, as printed by `kg_policy.py digest FILE`, given as the value or as `@FILE`, a committed file that holds it on one line. A policy with another digest, a malformed value, and the option without `--area-policy` are broken input (rc 2); see *Pin the policy* below |
| `--no-default-excludes` | Turns off the default excludes (and then the vendor fixtures enter the corpus) |
| `--repo DIR` · `--baseline FILE` | Another repository, another baseline |

### Check what the commit carries: `--staged` (4.70.0)

`--staged` is the pre-commit mode. It reads the graphs from the **git index**, never from the disk, so it judges what
the commit will carry, and it fails (rc 1) on three things:

- a staged graph that fails the MUST, with every external end resolved against the corpus **of the index**;
- a graph that is not staged but cites a staged one by `external_edges` (a reverse dependent) and is left with
  `integrity.dangling-external`: renaming or deleting a node, or deleting or moving a graph, breaks the graphs that
  point at it, and validating only the changed files never sees that. In a reverse dependent only that code is charged:
  its older debt is not the commit's;
- a node touched since `HEAD` that carries the debt of `--touched` (and of `--profile`, when given).

It judges the whole index from the root of the git repository, wherever `--repo` points, because external ends are relative to the root (so `--exclude` globs match paths from the root too). When the index changes no graph, it stops before reading the corpus. Options it does not apply yet (`--sources`,
`--private-repos`, the classification checks, `--rituals-overdue`) are broken input (rc 2), never ignored.

```bash
python3 -I vendor/kg-ssot/tools/kg_gate.py --staged
```

With the [pre-commit](https://pre-commit.com) framework, the mirror carries `.pre-commit-hooks.yaml` (it is not in the vendored kit); the hook runs on
every commit (a deleted graph is not a staged file, and the hook still has to run), with no file names:

```yaml
- repo: https://github.com/marciocar/kg-ssot
  rev: kg-ssot-v4.80.0
  hooks:
    - id: kg-gate-staged
```

The CI keeps the full gate: `--staged` judges the commit, the ratchet judges the corpus.

### A private repository cited without the marker: `--private-repos` (4.51.0)

The contract (v4.22, chapter 4) gives a public graph the `private-cite:<id>` marker for a node in a private repository,
but the graph cannot know which repositories are private. Their owner does. `--private-repos FILE` takes that knowledge
from a private file and fails (rc 1) each text value that cites one of them without the marker. The rule, for any tool
that ports it:

1. **The file.** UTF-8, one pattern per line: a URL prefix (`https://git.example.com/acme/`), `owner/repo`
   (`acme/plans`), or `repo@` (`plans@`, the form `repo@commit`). The spaces at the ends of a line are trimmed; a blank
   line and a line that starts with `#` are skipped. `#` starts a comment only at the beginning of a line: a pattern
   with a space or a `#` inside (a comment at the end of the line, say) is broken input (rc 2), reported with its line
   number and never its content, because it would otherwise become part of the pattern and the gate would pass in
   silence. A file that cannot be read, or that has no pattern, is broken input (rc 2) too: an empty list checks
   nothing.
2. **Where it looks.** Every text value and every mapping key of every measured graph: `meta`, every field of every node
   (`provenance.source`, `provenance.locator`, `provenance.method`, `trace`, `verified_against`, `narrative`, `label`,
   and `x_` keys at any depth, list items included), and the edges. A graph that does not parse is read as text, line by
   line, so it never escapes. A YAML comment in a graph that parses is not read.
3. **How it matches.** The pattern as literal text, case-insensitive, after decoding `%xx` and normalizing Unicode to
   NFC, in the text and in the pattern (`acme%2Fplans` and a decomposed accent match). An end of the pattern that is a
   letter, digit, `_` or `-` must not touch another one of those in the value: `acme/plans` does not match
   `acme/plans-public` or `xacme/plans`, and does match `acme/plans.git`, `github.com/acme/plans#C_X@3f2a9c1`, and
   `ACME/Plans`. Not covered: fullwidth characters, zero-width spaces, a backslash instead of the slash, a name
   broken across the lines of a folded block, double percent-encoding (`%xx` is decoded once: `%252F` stays `%2F`), and
   look-alike characters (homoglyphs, such as a Cyrillic `а` for a Latin `a`). A pattern with an invisible format
   character (Unicode category Cf, such as a zero-width space) is broken input (rc 2), by line number.
4. **What it prints.** One line per field or key that cites a pattern: graph, node id (`meta`, `edge #i`, or `#i` for a
   node without an id), the field as a dotted path (`provenance.source`, `x_ref.deep[1]`, with ` (key)` when the hit is
   the key itself), and the line numbers of the patterns in the file. Never the pattern and never the value: the pattern
   file is private, and so is what matched it. A key, a node id, or a graph path that contains a pattern is masked
   (`<key #i>`, the position in the field path; `<node #i>`, the index of the node; `<graph #i>`), because next to the
   line number it would tie the line to the name. A summary line counts patterns, graphs, and fields.
5. **What it does not read.** It reads only the graphs the gate measures, `.kg.yaml` and `.kg.json` (the `.kg.json`
   since 4.56.1): never, by default, the fixtures, `docs/materials/`, and the vendor, nor what
   `--exclude` leaves out.

Off by default, nothing changes without it. It works in both modes: in the ratchet, and with `--touched` (where it reads
every measured graph, not only the touched ones). It does not go with `--update`: the check is not part of the baseline.

```bash
cat > "$PRIVATE_REPOS_FILE" <<'EOF'
# private repositories of the house; this file lives outside any public repository
https://git.example.com/acme/
acme/plans
plans@
EOF
python3 -I vendor/kg-ssot/tools/kg_gate.py --private-repos "$PRIVATE_REPOS_FILE"
```

```text
✗ private repository cited without the private-cite: marker: docs/a.kg.yaml#EV_A provenance.source (pattern on line 3 of --private-repos)
· --private-repos: 3 pattern(s) in 12 graph(s): 1 field(s) cite a private repository without the marker
```

The fix is the marker: `python3 -I tools/kg_trace.py private-cite-id` prints a new one (`private-cite:` and 22
base64url characters, `secrets.token_urlsafe(16)`), one per citation. The form does not prove randomness or
uniqueness; the id comes from `private-cite-id`. Write it where the repository was, record the
id, the repository, the commit, and the path in the resolution table of the private repository, and leave
`provenance.node_sha256` out. In prose, swap only the repository name for the marker.

### A classification floor: `--classification-floor` (4.52.0)

`x_classification` (contract v4.20, chapter 3) marks how sensitive a graph is, and the `kg-mcp` enforces it when it
serves. `--classification-floor LEVEL --area-policy FILE` enforces it where the graph enters a repository: it fails
(rc 1) each graph whose `meta.x_classification` is at `LEVEL` or above. A public repository, say, runs it with
the first level it must never hold.

1. **What it reads.** Every `.kg.yaml` and `.kg.json` that git tracks, wherever it is. The ratchet's default excludes
   do not apply: the fixtures (`*/fixtures/*`), `docs/materials/`, and the vendor are read too, because they hold data
   as well, and `--no-default-excludes` changes nothing here. Only an explicit `--exclude GLOB` leaves a path out. The
   vendor of the full release carries the suite's fixtures, with levels such as `confidential` and levels your
   policy does not know: exclude it explicitly (`--exclude 'vendor/kg-ssot/*'`), or vendor the `gate` profile, which
   brings no fixture.
2. **The order comes from the policy.** `FILE` is the area policy of the `kg-mcp` (`levels`, `ceilings`,
   `default_level`), read by the same strict reader. The order of `levels`, from the least to the most sensitive, says
   what is above what: the gate never guesses an order from the names.
3. **It fails closed.** A graph without the key has the policy's `default_level`. A graph that does not parse, is not
   UTF-8, whose `meta` is not a map, or whose level is not in `levels` fails, because its level is unknown. A missing,
   unreadable, or invalid policy (one that leaves a shared area out of `ceilings` included), a policy without `levels`,
   and a `LEVEL` that `levels` does not have are broken input (rc 2), and so are one option without the other and an
   empty value (`--classification-floor ""` would otherwise switch the floor off in silence).
4. **What it prints.** One line per graph that fails, with its path and its level, and a summary line.

It works in both modes: in the ratchet, every graph it reads; with `--touched`, only those changed since the common
ancestor (a new path counts as changed, a `.kg.json` included), and those are read from the git index, never from
the disk, because the index is what the commit takes; the bytes are compared before decoding, so an unchanged file
that is not UTF-8 does not count, so a graph that was already there does not block an unrelated change. It does not go with `--update`: the
check is not part of the baseline.

```bash
python3 -I vendor/kg-ssot/tools/kg_gate.py --classification-floor confidential --area-policy "$KG_AREA_POLICY"
```

```text
✗ classification floor: docs/payroll.kg.yaml is at restricted, at or above confidential
· --classification-floor confidential: 12 graph(s) checked, 1 at or above the floor or with an unknown level
```

**The limit in CI.** In CI, the gate blocks the merge, not the entry of the data: by the time it runs, the commit with
the graph already exists on the branch, in the pushed remote, and in every fork of the pull request. To block it before
the commit, run the same gate with `--touched` in a pre-commit hook:

```sh
#!/bin/sh
# .git/hooks/pre-commit: refuses the commit when a changed graph is at the floor or above
exec python3 -I vendor/kg-ssot/tools/kg_gate.py --touched HEAD \
  --classification-floor confidential --area-policy "$KG_AREA_POLICY"
```

The hook has its own limits. It lives in each clone, and each person installs it; `git commit --no-verify` skips it.
For the floor, `--touched` judges the git index, the bytes the commit will take, not the working tree: a graph staged
at a level above the floor fails even if the disk now holds another version, and a graph added and then deleted from
the disk still counts. A graph that is only on disk, never added, is not judged (and is not committed). The other
checks of `--touched` (the debt on touched nodes) still compare the working tree. In a repository with no commit yet, `HEAD` does not resolve, and the gate stops with
rc 2. That is why the CI keeps the same check: the hook catches the mistake early, and the CI catches the hook that
did not run.

#### Pin the policy: `--area-policy-digest`

The floor and the `kg-mcp` each read the policy file they are given, usually from different places (a CI secret, a
file on the server). Two copies that drift apart judge the same graph in two ways: with another `default_level`, a
graph without the key fails the floor with one and is served with the other. To make both ends read the same policy,
pin its digest, as a lockfile pins a dependency:

```bash
mkdir -p .kg-ssot
python3 -I vendor/kg-ssot/tools/kg_policy.py digest "$KG_AREA_POLICY" > .kg-ssot/area-policy.digest
python3 -I vendor/kg-ssot/tools/kg_gate.py --classification-floor confidential --area-policy "$KG_AREA_POLICY" \
  --area-policy-digest @.kg-ssot/area-policy.digest
```

`kg_policy.py digest FILE` prints `sha256:<hex>` (rc 0), or says why the policy is invalid (rc 2). The digest is the
SHA-256 of the canonical JSON (sorted keys, no spaces, UTF-8) of the policy as the strict reader sees it. It changes
whenever what the gate or the server would do can change, and sometimes also when it cannot: a role ceiling equal to
the area's ceiling and no role ceiling give the same access and different digests, as do a role that no one holds and
the policy without it. Such a difference fails closed (the pin does not match and the policy is refused), never open.

- the same: the indentation, the order of the keys, the order and repetition of the members of a group, of the `read`
  of a role and of the roles of a member, the case of an e-mail, `write` left out or `["own"]`, `canonical` left out or
  `null`, and `roles` or `members` left out or empty;
- different: the order of `levels` (it is the order of sensitivity), any ceiling, the `default_level`, a member, a
  group, a role, and `write: []`.

The digest covers the whole policy, the roles and ceilings that the floor does not use included: the point is that
both ends read one policy, not only the part the gate needs. With `--area-policy-digest`, the policy read must have
that digest, or the gate stops with `GATE BROKEN` (rc 2), before it judges any graph. The message prints neither the
digest read nor the one pinned, because a CI log can be public: run `kg_policy.py digest` on your copy to compare.
`@FILE` reads the value from a file (the spaces and line breaks at the ends do not count, nor a UTF-8 byte order
mark; a UTF-16 file, which the `>` of Windows PowerShell 5.1 writes, is refused with a hint to save it as UTF-8, and
the file holds nothing else). Without the option, nothing is checked, as before. The `kg-mcp` takes the same option
(below). With the package (`pip install kg-ssot`) instead of a vendor, the same command is
`python3 -m kg_ssot.kg_policy digest FILE`.

**What a public digest gives away.** The digest does not reveal the policy, but it lets anyone test a guess: someone
who knows the shape of your policy (the levels, the areas, the roles, all fairly predictable) and has a list of your
staff can try combinations of members offline until one matches, and so confirm who is in a group. If membership is
itself sensitive, keep the value in a CI variable and the file on the server, not committed in a public repository.
On the server, pass it as `@FILE`, a local file outside `--root`, and not as a literal on the command line, which
any user of the machine can read in `ps`.

**Same version at both ends.** The digest is computed by the `kg_policy.py` of the release you run. A release that
changes the normalization changes the digest of the same file: the gate and the server on different releases then
disagree and fail closed (rc 2), and the fix is to bring both to the same tag. A release that changes only how the
reader judges a policy keeps the same digest, so the pin still matches while the verdict on a graph may change: read
the changelog before you update one end.

#### Citations between levels: `--classification-cites` (since 4.54.0)

The level applies to the whole graph, so a node more sensitive than its graph goes to a graph of its own, with the
level in that graph's `meta`. The separation holds only if the lower graph does not point at it: an id is often
descriptive, and an edge from an `internal` graph to `payroll.kg.yaml#SALARY_CUT_2027` already tells what the
`restricted` graph holds. `--classification-cites --area-policy FILE` fails (rc 1) each graph that cites, in a
structured field, a tracked graph of a higher level than its own, in the order of the policy's `levels`.

1. **What counts as a citation.** The fields read are both ends of each `external_edges` item, a node's `trace`,
   `provenance.source`, and `provenance.locator` (as text, a list, or a map, at any depth, and with any `scheme`), and
   the `criterion` of `x_measured_under.criteria`. A value in any of them that mentions `.kg.yaml`, `.kg.yml`, or
   `.kg.json`, in any case, is a citation, with or without an id: the whole file is cited too. It is resolved by the
   same resolver as `kg_trace.py check`, with its rules: the `trace` as a trace, the other fields as a source; quotes,
   `<>`, the `kg-node://` prefix of the contract's scheme (also with an empty authority, `kg-node:///`), and what follows
   a `#`, `:`, or `?` are cut; and the target is looked for from the root, the graph's folder, and its parent. One rule
   is added for the gate: a value that is exactly the path of a graph in the git index resolves to it, even with an
   accent, a space, `+`, or `@`, or as a bare name next to the graph. The index is the truth; there is no matching by
   suffix, file name, or case. A citation that resolves in more than one place is judged by the highest level among
   them.
2. **The direction.** Lower citing higher fails. Higher citing lower, and the same level, pass: a `restricted` graph
   may point at the `internal` one it builds on. A graph without the key has the policy's `default_level`.
3. **It fails closed (deny by default).** A value that has the form of a relative path and does not resolve to a
   tracked graph fails: a path that does not exist (another case included, on a file system that tells case apart), a
   `..` that leaves the root, a graph of another area or repository named by a relative path. In `provenance.source`,
   `provenance.locator`, the ends of `external_edges`, and the `criterion`, which are resolved by the git index, any
   `.` or `..` segment and a repeated slash (`docs//x`) also fail; a `trace` is resolved on the disk, as
   `kg_trace.py check` resolves it, so `docs//x` and a `..` that stays inside the root resolve there and are judged by
   level. So does an unknown level in the citing graph or in any candidate, and a citing graph that does not parse or is
   not UTF-8, since its citations are unknown.
4. **The scan of the value.** Besides resolving it, the gate looks in every value it reads, resolved or not, URL or
   not, for the path of each graph in the git index, the rule of a secret scanner (known values searched in the text),
   with the index as the truth. Each graph is looked for by its path from the root and, as the resolver does, from the
   citing graph's folder and its parent. The value is taken in Unicode NFC, without case (folded on both sides), with
   `\` read as `/` and the `kg-node://` prefix (with any number of slashes) removed, and a path counts only with a path
   boundary: the character before it is not a letter or digit (ASCII), `_`, `-`, or `/` (a leading `./` is accepted), and
   the character after it is not a letter or digit (ASCII), `/`, or `-` (a full stop, `!`, `?`, quotes of any kind, `)`,
   `]`, `*`, `_`, `|`, `}`, and a zero-width space are boundaries). So prose (`verified_against of node X in
   docs/a.kg.yaml.`), Markdown, typographic quotes, a `rev:path` of git, a path after a URL or an absolute path, and a
   graph hidden after a path that resolves are all found. Each graph found is a citation judged by its level: it fails
   only when it is of a higher level. A citation of an old revision (`docs/a.kg.yaml@c8e0dcab`, `HEAD~1:docs/a.kg.yaml`)
   is judged by the level the graph has today. The scan never replaces the fail-closed rule: a value with the form of a
   path that does not resolve fails, whatever the scan finds in it, with one exception: the whole value, without the
   boundary punctuation at its ends (quotes of any kind, `.,;:!?)]}*_|`, and a zero-width space), is exactly a graph of
   the index (`docs/a.kg.yaml.`, with a full stop). Prose that names no graph of the index is counted apart and passes,
   as `kg_trace.py check` does not judge it either, and so is a value that names only the citing graph itself. Every
   URL, an absolute path (a Windows one such as `C:\r\docs\a.kg.yaml` included), and a `private-cite:` marker (a node
   in another repository, contract v4.22) are counted and pass, unless the scan finds a graph of the index in them. What
   stays out: free text (`label`, `narrative`, `verified_against`, other `x_` fields; chapter 6, "Free text is not cut")
   and a graph of another repository, which is not in this index.
5. **What it reads.** Every tracked `.kg.yaml` and `.kg.json`, like the floor: the default excludes do not apply.
   `--exclude GLOB` leaves out a citing graph, never a cited one, because a graph's level does not change when it is
   not measured.
6. **What it prints.** One line per pair of graphs that fails, with both paths, both levels, how many citations, and
   in which kinds of field, and one line per citing graph with citations that do not resolve; never the cited id or any
   content, since a CI log can be public. A summary line counts the graphs, the pairs, the failing graphs, and what
   was not judged: the citations to an absolute path, a URL, or a private-cite, those in prose, and those that name
   only the citing graph itself.

With `--touched`, only a pair with a changed end counts, read from the git index: a changed graph that cites, and an
unchanged graph that cites a changed one, whose level may have gone up. A change of the policy alone (a new order of
`levels`, another `default_level`) changes no graph, so the pre-commit hook does not judge it again; the CI run without
`--touched` reads every pair and covers it. It goes with `--classification-floor` and `--area-policy-digest`, and not
with `--update`.

Like the floor, it reads every tracked graph, fixtures and vendor included, and a graph that does not parse fails it.
A repository with test fixtures that do not parse on purpose (this one has dozens), or with the full vendor, leaves
them out explicitly:

```bash
python3 -I vendor/kg-ssot/tools/kg_gate.py --classification-cites --area-policy "$KG_AREA_POLICY" \
  --exclude 'vendor/kg-ssot/*' --exclude 'tests/fixtures/*'
```

```text
✗ classification cites: docs/team.kg.yaml (internal) cites docs/payroll.kg.yaml (restricted), a higher level, in 1 place(s) (external_edges)
· --classification-cites: 14 graph(s) checked, 3 pair(s) of graphs cited, 1 failing; not judged: 0 citation(s) to an absolute path, a URL or a private-cite, 5 in prose and 2 to the citing graph itself
```

The gate of one repository sees only that repository: a relative citation of a graph of another area does not
resolve here and fails, as the contract already fails an external end that is not in the corpus
(`integrity.dangling-external`); cite another area by a URL or a `private-cite:` marker, which are counted and not
judged. On the server, the `kg-mcp` cuts an edge to a graph the reader may not see (chapter 6, step 5).

#### A downgrade asks for a trail: `--classification-downgrade` (since 4.54.0)

The floor and the server trust `x_classification`, so lowering the label is the shortest way past both: change
`restricted` to `internal`, and the floor lets the graph in and the `kg-mcp` serves it to a wider audience.
`--classification-downgrade --area-policy FILE` makes the drop an act with a record: it compares the level of each
graph with the base and fails (rc 1) a drop without the entry of `meta.x_downgrade` (chapter 3) that records it.

1. **The base.** With `--touched BASE`, the common ancestor the mode already uses, compared with the git index (what
   the commit takes). In the ratchet mode, `--base REF` gives it (the common ancestor of `REF` and `HEAD`, usually
   `--base origin/main` in the CI of a pull request), compared with the tree of the checkout; without `--base`, the
   option is broken input (rc 2). Fetch the history (`fetch-depth: 0`): a shallow clone has no ancestor.
2. **The pair.** Each tracked `.kg.yaml` and `.kg.json` that changed (the default excludes do not apply, only
   `--exclude`) is paired with the graphs of the base that git says can be it: the one at the same path; every one with
   the same `meta.id` (so a rename does not hide the drop); and the source of the rename that git detects, with rewrites
   broken (`git diff -B -M`), also for a path that already existed, so a graph moved over another one is paired too. The
   level at the base is the highest among them. A graph with no pair is new and is not judged here (the floor judges
   it). What this pairing does not see is listed below the steps.
3. **The drop.** The level of each end is read as by the floor: a graph without the key has the `default_level`, so
   removing the key can be a drop. An unknown level now fails; an unknown level at the base counts as the highest of
   `levels`, and an entry from that level cures it.
4. **The entry.** On a drop, the last entry of `meta.x_downgrade` must have `from` and `to` equal to the two levels,
   `reason`, `approved_by`, and `ref` not empty, and `date` a calendar date. The trail of the base must stay as it was,
   a prefix of the trail now (deleting or editing an earlier entry fails), and the last entry must be appended after it
   and be none of the entries of the base: an old entry, or an old entry with only its `date` changed, does not serve a
   new drop. A second drop with the same `from` and `to`, after the level went up again, takes a new entry appended to
   the trail.
5. **The approver is another person.** `approved_by` must not name the author or the committer of a commit since the
   base that changed the level, nor the identity about to commit, as author or committer (`git var GIT_AUTHOR_IDENT` and
   `GIT_COMMITTER_IDENT`), when the index or the tree differs from `HEAD`. It is compared by e-mail and by name, without
   case; from `Name <e-mail>`, the e-mail counts. A person who only wrote the entry, in a commit that did not change the
   level, is not an author of the drop. Whoever rebases the branch becomes the committer of its commits: let the
   approver approve, not rebase.
6. **What it prints.** One line per graph that fails, with its path and the two levels, and a summary line. Never the
   reason, the approver, the reference, or a node id.

```bash
python3 -I vendor/kg-ssot/tools/kg_gate.py --classification-downgrade --base origin/main \
  --area-policy "$KG_AREA_POLICY" --exclude 'vendor/kg-ssot/*'
```

```text
✗ classification downgrade: docs/payroll.kg.yaml went from restricted to internal without a downgrade record (the last entry of meta.x_downgrade, from restricted to internal, with reason, approved_by, ref and date)
· --classification-downgrade: 3 changed graph(s) compared with 4f2a9c1e07b3, 1 downgrade(s), 1 failed
```

**What the pairing does not see.** The pairing is the one git gives (path, `meta.id`, rename and rewrite); four
cases stay out, declared:

- **Deleted and recreated, diluted.** A graph deleted and recreated under another path and another `meta.id`, with its
  content diluted below the similarity git asks for, has no pair, and its drop passes. Pairing by the overlap of node
  ids was tried and removed: on the history of a real repository it matched 125 of the 150 new graphs by their ids
  alone, because graphs built from one template share their node ids. This is left to the content detector.
- **Split in three.** A graph split into several, each with a new path and a new `meta.id`, pairs at most the piece git
  takes for the rename; the other pieces are new graphs.
- **Merged, or moved over a similar graph.** A graph of the base taken in by another one that stays at its own path is
  paired only when git breaks the rewrite of that destination (`-B`); below that, git gives no rename, and the drop
  passes: deleting a `restricted` graph and putting its nodes into a `public` one that changes little, or `git mv -f`
  over a destination with similar content, gives rc 0. This is left to the content detector. When the pair does come,
  the graph is judged against the highest level among its pairs, and only the trail of the pair at that level is
  checked as the prefix to keep.
- **A drop in several steps.** The base and now are compared, not each commit: lowering from `restricted` to
  `confidential` and then to `internal` within one branch asks for one entry of the whole jump, from `restricted` to
  `internal`.

**The gate does not authenticate the approver.** It checks that the entry exists, has its form, and does not name an
author of the change of the level; it cannot check that the person named did approve, because anyone who writes the
graph can write another name. The real lock is the review of the pull request with branch protection: require an
approving review, and add a `CODEOWNERS` entry for the graphs and for the policy, so the person who approves is the one
the forge authenticates. The gate runs offline and never reads the review from the forge's API. It does not go with
`--update`. Copying the content to a new graph, or to another repository, is not a drop for this gate (chapter 6,
*What is not covered yet*).

### Overdue rituals: `--rituals-overdue` (4.55.0)

`--rituals-overdue` fails (rc 1) when a ritual is overdue: any entry with `late_by`, by the calendar or (without it) by
the cadence, including a ritual never run, or whose last run failed, once occurrences went by. A ritual by event only,
and a failure with no occurrence missed yet, show up in the rhythm report, not here.
It is off by default and stays out of the verdict and the baseline, because it reads the clock: the same commit passes
today and fails tomorrow. `--as-of WHEN` fixes the moment (without it, the machine's clock, in UTC), and `--runs` and
`--grace` are those of `kg_validate.py --rituals` above. It does not go with `--update` or `--touched`.

```bash
python3 -I vendor/kg-ssot/tools/kg_gate.py --rituals-overdue --as-of 2026-11-17T21:10:00Z --runs "$RUN_LOG" --grace PT30M
```

```text
· rituals at 2026-11-17T21:10:00Z: 2 overdue of 3
✗ ritual overdue: docs/rituals.kg.yaml R_REPORT_1730 (owner hub-brain)
✗ ritual overdue: docs/rituals.kg.yaml R_WATCH (owner hub-brain)
```

Run it in a scheduled job, not on every pull request: a change that does not touch the rituals should not fail because
an executor stopped.

## `kg_vendor.py`: bring in and verify the release

An adopter never copies the contract by hand. The vendor tool reads a **tag** with `git archive` and writes a stamp
with the sha256 of each file.

Run it from the adopter's root, with a clone of the public repository in `../kg-ssot`. The outputs below come from
real runs of the 4.18.0 tool (both `update` and `check`) with tag `kg-ssot-v4.17.2`. Tools from releases before 4.18.0
print in Portuguese. With a newer release, the tag, the commit, and the file count change:

```bash
git clone https://github.com/marciocar/kg-ssot ../kg-ssot
python3 -I -B ../kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.17.2 --dest vendor/kg-ssot
```

```text
vendor updated: vendor/kg-ssot ← kg-ssot-v4.17.2 (d5a6cab1cb09), 504 files
```

`update` also writes `vendor/kg-ssot/.gitattributes` with `* -text`. A nested attribute wins over the repository's,
so the adopter's line-ending rules (`*.json text eol=lf`, `core.autocrlf`) do not rewrite the release bytes in the
index. The suite has fixtures with CRLF on purpose, and without this they would reach CI altered.

`check` recomputes the sha256 values and compares them with the stamp. A file that was edited, deleted, or added
(including bytecode in a `__pycache__`) gives rc 1, and `check` also verifies the vendor's `.gitattributes`. With
`--index`, `check` verifies the blobs in the git index, which is what the commit will carry, instead of the working
tree. Run it after `git add vendor/kg-ssot`: it catches, before the commit, a normalization that the working tree
hides.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_vendor.py check --dest vendor/kg-ssot
```

```text
✓ vendor intact: vendor/kg-ssot = kg-ssot-v4.17.2 (d5a6cab1cb09), 504 files
```

| Option | Effect |
|---|---|
| `--source REPO` | The repository (a path or a URL, such as `https://github.com/marciocar/kg-ssot`) that has the tag. Required when you run it from inside a vendor |
| `--dest DIR` | Where the vendor lives (default `vendor/kg-ssot`) |
| `--profile gate` | Brings only the minimum to run the gate and the check (19 files since 4.53.0, without the suite); `--profile full` goes back to the whole release |
| `--force` | Replaces a locally edited vendor |
| `--index` (on `check`) | Verifies the git index instead of the working tree |
| `--ref COMMIT` (on `update`) | The bench before a tag (4.24): brings a commit that is not a release yet, from a repository where you can reach it. The stamp says `unreleased` |
| `--allow-unreleased` (on `check` and on `kg_gate.py`) | Accepts a bench vendor. Without it, the check and the gate fail on one (`kg_gate.py` never writes the baseline from a bench vendor) |

**Why `-B`?** The kit's scripts do not write bytecode, but a tool of yours that **imports** a kit module writes the
`.pyc` file inside the vendor, and the next `check` fails. Run everything with `python3 -I -B`, or with
`PYTHONDONTWRITEBYTECODE=1`.

## `kg_store.py`: the store that writes only what passes

If you write graphs from a program (a write server, a chat, a pipeline that generates the graph of a case),
`kg_store.py` is a library, with a CLI on top, that writes only after the contract's PASS verdict. There are three
stores with the same interface (`read`, `list`, `write`, `delete`, `history`). The format comes from the name:
`.kg.yaml` is judged under the YAML profile and `.kg.json` under the contract's JSON profile
([chapter 3](03-format.md#the-same-model-in-kgjson)):

- `DiskStore`: only the head on disk, with no history;
- `GitStore`: one commit per write or delete. Git runs isolated at the store root and never climbs up to an outer
  repository. The author comes from the writer (`author="Name <email>"`), and the committer is a fixed service
  identity;
- `VersionedStore`: the head on disk plus an event log and the versions in the hidden `.kg-store/` directory, with no
  git.

From the PyPI package, it is `from kg_ssot import kg_store`. To import it from the vendor, put `vendor/kg-ssot/tools`
on `sys.path` and run without writing bytecode, as in [chapter 6](06-adoption-and-ci.md#in-an-app):

```python
import kg_store

store = kg_store.GitStore("areas/ana", init=True)
r = store.write("graphs/case.kg.yaml", text, message="first graph", author="Ana <ana@example.org>",
                expected_sha256=kg_store.NEW)
if not r["written"]:
    print(r["reason"], r["verdict"])   # "gate", "conflict", "missing", or "not_judged"
```

The gate judges more than the candidate. The external end of each `external_edges` entry is checked against the
store's corpus (in `GitStore`, also the tracked graphs in dot folders, since 4.27.0), with the candidate already in place. Every graph that points to the written name is judged again,
because replacing or deleting a graph can leave another graph's external edge without an end. The store writes only
when all of them PASS.

Since 4.20.0, a store object keeps, in memory, the verdict of each graph it has judged, keyed by everything the verdict
depends on: the text and its format, the two schemas, `limit`, the language of the messages, whether there is a
corpus, and, for each external end, whether the cited id exists. A graph that points to the written name and has not
changed is not judged again while its ends still resolve, so a long process (the MCP server, an app that keeps the
store open) pays the cost once. Writing the same text again does not re-judge it against the contract either; the
external gate (`--gate-cmd`), if there is one, still runs on every write. A new process starts with an empty cache,
and the first write pays the full cost.

The corpus is the same one the repository gate would see. In `GitStore`, that means only what is tracked: a
`.kg.yaml` file on disk with no commit does not count, not in the list, not in the judgment, and not in the lock (for
the lock, the name is free, and the write replaces the file). Since 4.27.0 (contract v4.15), the `GitStore` judgment
also reads the tracked graphs in dot folders (`.github/`), as the gate does, so an external end there resolves and a
change there can stop a write that leaves it without an end; the store still never writes there, and `list()`,
`read()` and the MCP `kg_query` and `kg_terms` tools see only the store's own names. `DiskStore` and `VersionedStore`
judge only the store's own names (a dot folder outside git is not read), and they refuse a root inside a git
repository, where the gate would read what is tracked and the store would read the disk. And the head changes
only once the record is made: if the commit or the event fails, the head goes back to what it was, and the exception
reaches the caller.

To regenerate graphs that cite each other, use `write_many` (since 4.14.0). One at a time, replacing the first graph
would leave the second graph's external edge without an end, and the re-judgment would block it. The whole set,
including removals (text `None`), is judged at once with every change in place, and it goes into a single record (one
commit, or one block of events), or nothing goes in:

```python
r = store.write_many([("case.kg.yaml", case), ("crossing.kg.json", crossing), ("old.kg.yaml", None)],
                     message="regenerate the case", expected={"case.kg.yaml": sha_read})
if not r["written"]:
    print(r["reason"], [x["reason"] for x in r["results"]])
```

On `conflict` and `missing`, the name that blocked the set carries the reason, and the others come back as
`skipped`. On `gate` and `not_judged`, the judgment covers the whole set, and every name comes back with that reason.
The external gate (`--gate-cmd`), if there is one, judges each change on its own, as in `write`. Names in the set that
differ only by case are refused, as in the store.

The CLI has one subcommand per operation, with JSON output on stdout:

```text
kg_store.py --backend disk|git|versioned --root DIR [--init] [--gate-cmd CMD [--gate-timeout S]] list
kg_store.py ... read NAME [--ref REF]
kg_store.py ... write NAME [FILE|-] [--message M] [--author "Name <email>"] [--expected-sha256 S|new]
kg_store.py ... delete NAME [--message M] [--author A] [--expected-sha256 S]
kg_store.py ... write-many SET.json [--message M] [--author A]
kg_store.py ... history NAME
```

From the CLI, a graph that passes and one that fails:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_store.py --backend git --root areas/ana --init \
  write graphs/valid-minimal.kg.yaml vendor/kg-ssot/spec/conformance/fixtures/latest/form/minimal/valid-minimal.kg.yaml \
  --author "Ana <ana@example.org>" --message "first graph"
```

```text
{
 "written": true,
 "reason": null,
 "name": "graphs/valid-minimal.kg.yaml",
 "sha256": "b725f37669f2e5979ed8c02eaae3c59ba80a490177e2f28c0cb8a580cf51cfd7",
 "ref": "2c6e97cc668be073020246d673228ec11dddb9aa",
 "verdict": { … },
 "error": null,
 "unchanged": false
}
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_store.py --backend git --root areas/ana \
  write graphs/x.kg.yaml vendor/kg-ssot/spec/conformance/fixtures/latest/form/minimal/bad-node-missing-label.kg.yaml
```

```text
{
 "written": false,
 "reason": "gate",
 "name": "graphs/x.kg.yaml",
 ...
 "verdict": { "results": [ { "source": "graphs/x.kg.yaml", "verdict": "FAIL",
              "summary": { "MUST": { "form.required.node.label": 1 }, "SHOULD": {} }, ... } ] }
}
```

(The `verdict` is shortened here; it is the whole `kg-ssot.verdict/1` document.)

- **`reason`:** `null` when the write happened. `"gate"` means the contract failed the graph, and the `verdict` says
  where. `"conflict"` means `expected_sha256` does not match the head. `"missing"` shows up when you remove something
  that does not exist. `"not_judged"` shows up when the judgment failed or came out outside
  `spec/verdict.schema.json`: it never turns into PASS or `"gate"`, so the caller can tell "failed" from "could not be
  judged". With an external gate, `"gate"` with `error: "rejected by the external gate"` means the contract passed
  and the outside gate failed the graph; the `verdict` is the external gate's.
- **Optimistic locking:** `expected_sha256` is the sha256 of the head the writer read, or `NEW` (on the CLI, `new`) to
  require that the name does not exist yet. Writing the same text as the head returns `written` with `unchanged` and
  no commit.
- **The path:** the name is relative, ends in `.kg.yaml` or `.kg.json`, and has no `..` and no hidden segment. To keep
  a store portable across systems, it refuses to create a name with a reserved Windows segment (`CON`, `NUL`,
  `COM1`...) or one that ends in a period (what already exists keeps working), and no operation accepts a name that
  differs only by case from one already in the store. The root, the folders, and the file cannot be links:
  - **on macOS and Linux (POSIX),** everything opens through `dir_fd` with `O_NOFOLLOW`, and swapping a folder in the
    middle of an operation redirects nothing;
  - **on Windows,** which has no `dir_fd`, each step of the path is checked with `lstat` (symbolic links, junctions,
    and mount points are refused; a reparse point that does not redirect the name, such as a OneDrive on-demand file,
    passes), the opened file has to be the same one `lstat` saw, and the path is checked again after the read and, on
    a write, before the final swap. This is weaker: someone who can write inside the root can swap a folder between
    the check and the use. On a file system with no file id (the FAT of a USB drive), comparing the opened file proves
    nothing, and only the link refusal remains. In a single-person store, in that person's folder, this changes
    nothing; for a shared store, prefer POSIX.
- **History:** `history(name)` lists the operations, newest first, with `ref`, `op` (`write` or `delete`), author,
  date, and message. `read(name, ref=...)` reads an earlier version: the commit sha in git, the event `seq` in the
  versioned store.
- **Isolated git:** `GitStore` reads neither the system config nor the user config (no hooks, no gpg, no `autocrlf`,
  no excludes file), so what it stores is byte for byte the approved text, with the sha256 of the result.
- **The external gate (`--gate-cmd`):** the hook through which an adopter plugs in a second gate, its own, without
  the product depending on that gate. The command runs after the contract passes, on every write and every delete,
  and the store writes only when both PASS. A graph that the contract fails never reaches the command. A gate run by
  `kg_mcp.py` gets `KG_SSOT_LANG=en`, because its verdict goes to the model; run by `kg_store.py`, it inherits your
  language.
  - **Input:** the candidate text goes in on stdin as UTF-8 (empty on a delete); read it as bytes and decode it, so
    you do not depend on the system code page. The name and the operation go in the environment, as `KG_GATE_NAME`
    and `KG_GATE_OP` (`write` or `delete`). The command inherits the rest of the process environment, except the
    `kg_mcp` secret variable (`--secret-env`).
  - **Output:** a `kg-ssot.verdict/1` document that is valid under `spec/verdict.schema.json`, with at least one
    result, rc 0 when everything passes and rc 1 when something fails, and at most 16 MiB (the cap applies while it
    runs). The gate's stderr is discarded: to diagnose, run the command by hand with the same stdin and the same
    environment. An occurrence code has to start with a contract layer (`parse.`, `form.`, `integrity.`, or
    `yaml.`); an outside gate uses, for example, `integrity.external.<name>`.
  - **Fail-closed:** a command that does not run, that runs past `--gate-timeout` (default 60 s, at most 86,400), that
    exits with no JSON, with output that is too large, with JSON outside the schema or with no result, with an rc
    other than 0 or 1, or with an rc that does not match the verdict gives `"not_judged"`, never PASS, and nothing is
    written. On a timeout, an interrupt (Ctrl+C), a SIGTERM to the process, or output that is too large, the command
    and the processes it started are killed. On Windows, killing the process by force ("End task") gives no handler a
    chance to act, and a gate that is running may stay behind. On macOS and Linux, a process the gate leaves running
    after it ends cleanly is killed too (its process group); on Windows it is not, so an adopter's gate should leave
    nothing behind. `--gate-cmd ""` gives rc 2, so an empty variable never starts a server without its gate;
    `--gate-timeout` without `--gate-cmd` and, in `kg_mcp.py`, `--gate-cmd` with `--read-only` (the gate would never
    run) also give rc 2.
  - **The lock:** the gate runs under the write lock. A slow gate holds the other writes to the same store until
    `--gate-timeout`; over stdio, it holds the server.
  - **The same text:** writing the text of the latest version again also goes through the gate. If the gate fails it
    now, the answer is `"gate"`, even with nothing to change.
  - **No shell:** the command is a list of arguments, never a shell line. On macOS and Linux, the line follows the
    `shlex` rules (a backslash escapes; put the path in quotes). On Windows, double quotes group and a backslash stays
    as it is, as in the command `"C:\Program Files\Python\python.exe" C:\gates\x.py`. Quotes count around the whole
    argument: `--opt="a b"` becomes two arguments, and single quotes do not group. The graph text arrives only on
    stdin, so `$(...)` or `;` inside it runs nothing.
  - **From the library:** `open_store(..., gate=CommandGate(argv, timeout))`, or any callable
    `(name, text, op) -> (verdict, error)`. A callable that raises also gives `"not_judged"`.

  An example gate, with only the standard library, that fails any text containing the word FORBIDDEN:

  ```python
  import json, os, sys
  bad = "FORBIDDEN" in sys.stdin.buffer.read().decode("utf-8")
  occ = [{"level": "MUST", "code": "integrity.external.forbidden-word", "place": "arquivo", "path": "",
          "line": None, "message": "the text has a forbidden word"}] if bad else []
  print(json.dumps({"schema_version": "kg-ssot.verdict/1",
                    "contract": {"must": None, "should": None, "release": None, "sha256": {"must": None, "should": None}},
                    "results": [{"source": os.environ["KG_GATE_NAME"], "verdict": "FAIL" if bad else "PASS",
                                 "summary": {"MUST": {occ[0]["code"]: 1} if bad else {}, "SHOULD": {}},
                                 "occurrences": occ, "total": len(occ), "truncated": False,
                                 "external_checked": False}]}))
  sys.exit(1 if bad else 0)
  ```

  ```bash
  python3 -I tools/kg_store.py --backend versioned --root areas/ana --init \
    --gate-cmd "python3 -I gates/forbidden.py" write graphs/a.kg.yaml graph.kg.yaml
  ```
- **What stays with the adopter, on purpose:** authentication, identity, a per-user area (one root per user), maximum
  size, number of graphs, timeout, and the cross-process lock where there is neither `flock` nor `msvcrt`.
- **The CLI rc:** 0 written or read, 1 refused (`gate`, `conflict`, `missing`, a name that does not exist), and 2
  broken input or `not_judged`.

## `kg_change.py`: the change plan by id

Since 4.78.0. `kg_change.py` applies a JSON plan of operations by node id (`set`, `append`, `add-node`, `add-edge`,
`invalidate`) to `.kg.yaml` files: `check` shows the diff and the MUST verdict without writing, `apply` writes all the
files or none after the same check and keeps a receipt, and `revert` returns the files to their bytes before, with the
same sha256. The recipe, the operations and the limits are in
[chapter 8](08-recipes.md#change-a-graph-by-node-id-with-a-plan).

```text
kg_change.py check PLAN.json --root DIR [--out CHECK.json]
kg_change.py apply PLAN.json --root DIR [--expect CHECK.json] [--receipt PATH.json]
kg_change.py revert RECEIPT.json --root DIR
```

It ships in the full release, not in the `gate` profile, and not in the PyPI package.

## `kg_index.py`: the derived SQLite index

Since 4.80.0. `kg_index.py` builds a derived, read-only SQLite index of a graph corpus, the snapshot
(`kg-ssot.index.snapshot/1`, in `spec/index-snapshot.schema.json`). git stays the source: the snapshot is rebuilt from
it and never written back. The corpus is read through `kg_query.py`, with the same file rules as `--root`.

- `build` writes the snapshot from the working tree (`--root`) or from the objects of a commit (`--repo` and
  `--commit`): the nodes, the internal and external edges, the graphs, a full-text index (FTS5) over label and
  narrative, and the meta. Two builds of the same commit, with the same Python and SQLite, give the same sha256.
- `export` prints the canonical export, one JSON line per table row; its sha256 (`--sha256`) is the same across
  platforms and SQLite versions.
- `delta` writes the row operations (`kg-ssot.index.delta/1`, in `spec/index-delta.schema.json`) from one snapshot to
  another, and `apply` checks that the snapshot is the source of the delta, applies it on a copy, checks the copy
  against the promised target, and only then replaces `--out`.
- `recipe` answers a recipe of `kg_query.py` (`spec/kg-query-recipes.json`) on the snapshot, with the same set,
  groups, fields and total as `kg_query --format json`, whole and without paging; an option the index does not answer
  yet exits with code 2 and says to run `kg_query`.

```text
kg_index.py build (--root DIR | --repo DIR --commit REV) --out FILE
kg_index.py export FILE [--sha256]
kg_index.py delta SOURCE TARGET --out DELTA
kg_index.py apply SNAPSHOT DELTA --out NEW
kg_index.py recipe SNAPSHOT NAME [PARAM=VALUE ...] [--format json|brief]
```

The exit code is `0` when it worked and `2` on broken input (a SQLite without FTS5 or the JSON functions, a commit
that does not read, two ids that the index would write as the same key, a file that is not a snapshot, a delta out of
shape or from another source). `kg_query.py` and the MCP server do not read the snapshot, and the tool never writes
to the corpus. macOS is not tested. It ships in the full release, not in the `gate` profile, and not in the PyPI
package.

## `kg_texts.py`: the word index of private texts

Since 4.83.0, `kg_texts.py` finds a line of a private text, such as a conversation, by the words in it. The text
stays outside git, and the graph keeps only a node that cites it: `provenance.source` (a path that starts with a prefix
you choose), `provenance.sha256` (the whole file), `provenance.locality: privado`, `provenance.scheme: text` and
`provenance.locator`: `line=0,` for the whole file, or `line=0,10` for part of it (it counts from 0, and the end is not
included).

- `build` reads the graphs as `kg_query.py --root` does, checks the `sha256` of each cited text and writes one SQLite
  file, with one entry per line of text. `--texts PREFIX=FOLDER` says where the texts are on this machine; repeat it for
  each prefix.
- `search` returns the lines that have every word asked for, with the date, the line number (from 1), an excerpt and the
  nodes that cite the line. A line cited by several nodes comes once, with the node of the shortest range first.
  It first checks every text again: one that changed or is gone since the build is left out and reported.
- `verify` compares the index with the graphs and the texts as they are now: missing, changed, left over or not indexed
  yet. It also lists the files of the folder that no node cites, which is not a problem.

When you delete a text on purpose, for instance because its retention period ended, keep the node, set
`status: unverifiable` and drop its `sha256`: the missing text is then counted in `expired` and is not a problem. If you
edit a text, update the `sha256` in every node that cites it.

The date is the one that opens the line (`2026-12-23` or `[2026-12-23`), or that of the line above, or the `valid_from`
of the node.

The search ignores accents and case, and joins Portuguese plurals and verb forms by cutting endings: `comprar` finds
`comprei`. A phrase in double quotes must appear as is, apart from accents, case and punctuation; in a shell, wrap it in
single quotes too: `'"reunião das oito"'`. On 300 invented messages and 80 queries, written after the rules were
frozen, it answered 79 as expected, 59 of 60 on plurals and verb forms. The cut is approximate: it can join different
words (`país` and `pai`, `casa` and `casar`), misses some plurals (`pé` and `pés`, `perfil` and `perfis`), and knows no
synonyms. A quoted phrase only matches inside one line. It has no rules for other languages.

**The index holds the private text.** It is created readable only by its owner (`0600`). `build` refuses to write it
inside a git repository, or in a folder whose file system would leave it more open than the texts. On Windows the
permission is that of the folder, and it is not checked. After you delete a text, `search` stops showing it at once, but
it leaves the index file only on the next `build`, so run `build` after every deletion. If `build` fails, or you
deleted the whole folder, delete the index file yourself. `build` writes a new file in place of the old one and does not
wipe the old disk blocks. `verify` finds a damaged index in most cases, not all: when in doubt, run `build` again.

```text
kg_texts.py build --root DIR --texts PREFIX=FOLDER [--texts ...] --out FILE [--json]
kg_texts.py search INDEX WORD... [--limit N] [--json]
kg_texts.py verify INDEX [--root DIR] [--texts PREFIX=FOLDER ...] [--json]
```

`build` and `verify` exit with `0` when there is no problem and `1` when there is one; `build` still writes the index,
without the texts that have a problem. `search` exits with `0` when it finds something and `1` when it does not. Broken
input is `2`. A graph that git does not track, and a prefix that no node uses, are only warnings, repeated by `search`.
`kg_query.py` and the MCP server do not read this index. `kg_trace.py check --strict-sources` and `kg_gate.py --sources`
look only inside the repository, so they report these texts as missing; use `verify` here instead. macOS is not tested.
It ships in the full release, not in the `gate` profile, and not in the PyPI package.

## `kg_ask.py`: a short answer about the graphs

Since 4.81.0. `kg_ask.py` turns a question in natural language into a short answer about the graphs, citing the node
it came from. It reads the corpus through `kg_query.py`, with the same file rules as `--root`; `--with PREFIX=FOLDER`
adds every graph of another folder, shown as `PREFIX:<path>`. The question is folded (lower case, no accents), cut
into words, and cleared of the Portuguese and English stopwords; the nodes are scored by BM25F over the label, the id
and the narrative. The answer is the label, the maestro's seal when the node carries one, the date, the id and the
graph, with up to `--limit` alternatives. Below a confidence floor the tool abstains: the answer is empty, never
invented.

```text
kg_ask.py [--root .] [--with PREFIX=FOLDER ...] [--limit N] [--format human|json] [--no-cache]
          [--rerank-socket PATH] [--rare-terms K] [--vectors] [--local-rerank] -- "<question>"
kg_ask.py [--root .] [--with PREFIX=FOLDER ...] --index-vectors
kg_ask.py --fetch-cross-encoder
```

Put the question after `--`, so a message that starts with a dash is not read as an option. The exit code is `0`
when it answered, `1` when the question has no searchable term, no node matches or the best one is below the floor,
and `2` on a usage error, a failed `--fetch-cross-encoder` or when no node could be read (with `--format json`, also `{"error": "..."}` on stdout). A per-file index cache lives in
`$XDG_CACHE_HOME/kg-ssot/ask/` (default: `.cache` in the home folder; or `$KG_ASK_CACHE_DIR`), and `--no-cache` turns it off; the
answer is the same with or without it.

A graph that does not open or does not parse, and a folder without read permission, do not stop the answer: the JSON lists
them in `unreadable` (`[{"graph", "code"}]`, only when there are any; a folder ends with `/`), the human format adds a
line, and the message of a question with no answer says how many. When no node could be read because of that, the exit
code is `2`, so a missing permission does not pass for a missing answer. In a git repository only tracked graphs are
known, so a graph that git does not track is not listed. A question with no searchable term reads no graph and warns of
nothing. On Windows this covers what the system refuses to open.

A question word that no node has in its label, id or narrative lowers the confidence, even when the node returned is the
right one: it weighs in the highest score possible and never matches. Those are the only fields it searches, so the
word may still exist in another field. The JSON lists those words in `unmatched_terms`, in the normalized form of `terms`
and only when there are any, with or without an answer; the human format adds the line
`not found in any node's label, id or narrative:`. With `--rare-terms`, only the words that score are listed. The
confidence and the exit code do not change, because such a word is also a sign that the graphs do not hold the answer.

Three retrieval options, all off by default. `--vectors` and `--local-rerank` change which node answers but not the
exit code: the floor is judged on the first node of the lexical list. `--rare-terms` changes the lexical list itself,
and with it the confidence scale and the exit code of a question with more than K terms.

- `--rare-terms K` (or `KG_ASK_RARE_TERMS=K`) scores only the K question terms of highest idf.
- `--vectors` (or `KG_ASK_VECTORS=1`) fuses the lexical list by reciprocal rank fusion (RRF, k = 60) with the
  nearest nodes of the embedder of the `vector` extra (the model of `kg_vector.py`). The vectors live in the ask
  cache, one file per graph; `--index-vectors` embeds every node ahead of the first question.
- `--local-rerank` (or `KG_ASK_LOCAL_RERANK=1`) reorders the first 20 with a pinned local cross-encoder
  (`cross-encoder/mmarco-mMiniLMv2-L12-H384-v1`, ONNX qint8). A question never downloads it:
  `kg_ask.py --fetch-cross-encoder` brings the two pinned files into `$KG_SSOT_MODEL_DIR` (default:
  `.cache/kg-ssot/models` in the home folder), checking each sha256.

Without the extra, without the model or on any failure, the option falls back to the step before it, with one
stderr line; the JSON gains `retrieval`, `gate_confidence` and a status per option. `--rerank-socket PATH` sends the
candidates to a local rerank service on a Unix socket, with a 3 s ceiling and the same fallback; it does not combine
with the other two. The options are not measured yet against the criterion registered for them, which is why they
are off by default. In the tuning set, on a shared Linux machine and on the questions it answered, a new
process per question had a p95 of 6.03 s with `--vectors` and 9.09 s with `--local-rerank` too, which also takes 1.3
to 1.5 GB of memory; the pinned cross-encoder is built for AVX-512 VNNI. The answer and the tool's own messages are in English only (a message from `kg_query.py` or `kg_vector.py` follows
the language of the environment, `KG_SSOT_LANG` or the locale), and macOS is not tested. It ships in the full release, not
in the `gate` profile and not in the PyPI package.

## `kg_mcp.py`: the reference MCP server

To give a model the contract and the store without writing a server, `kg_mcp.py` speaks the
[Model Context Protocol](https://modelcontextprotocol.io) over stdio (one JSON-RPC message per line) or over HTTP
(`POST /mcp`, JSON response, no stream). It uses only the standard library, the reader, and the store, and it is an
adapter: the product does not depend on it, and it does not depend on any particular client.

| Tool | What it does |
|---|---|
| `kg_validate` | Judges `.kg.yaml` text without writing it and returns the `kg-ssot.verdict/1` (with the store as the corpus, if there is a store) |
| `kg_write` | Writes through the store, only on PASS; returns the `kg_store` result with the verdict |
| `kg_delete` | Removes through the store, if no graph that points to the name fails without it |
| `kg_get` | Reads a graph, or an earlier version with `ref` |
| `kg_list` | Lists the graphs in the store |
| `kg_history` | The operations on a graph, newest first |
| `kg_query` | The `kg_query.py` query and projection over the store: filters, the open queue, the neighborhood, and `fields`, paginated by cursor; since 4.43.0, also `due`, `as_of`, `has`, `missing` and `chain` |
| `kg_terms` | Since 4.19.0: resolves a domain term by its preferred name or a synonym (the `x_term` profile), with the source, version, and verification date of each synonym and the term that replaces a superseded one; since contract v4.27, `when` (`{field: value}`) is the context in which a conditional synonym matches; without `text`, lists the terms |
| `kg_schema_help` | The current contract, for a model: the full MUST and SHOULD schemas, a minimal example that passes, the integrity rules, and the fix for the most common codes. Since 4.69, with `node_type` (one of the 11 types with an example in `spec/examples/`, announced as an enum in the `inputSchema`), only that type: `{node_type, example, required, required_when, hints}`, with the example text, the fields its node requires in the MUST (and the conditional `provenance`, with the schema's own `if`), and the fixes that apply to it. Without the argument, the answer is byte for byte the one from before; a type outside the enum is a tool error |

Since 4.17.2, each tool announces the MCP annotations in `tools/list`: the read tools (`kg_validate`, `kg_get`,
`kg_list`, `kg_query`, `kg_terms`, `kg_history`, `kg_schema_help`) with `readOnlyHint` and `idempotentHint`, and `kg_write` and
`kg_delete` with `destructiveHint`; all of them with `openWorldHint: false`, because the store is local. They are
hints for the client to ask for or skip confirmation; the store's gate still decides what gets written.

Without `--root`, only `kg_validate` and `kg_schema_help` appear. With `--read-only`, `kg_write` and `kg_delete` drop
out of the list, and the store opens read-only: nothing is created, changed or removed under the root or its `.git`
(not even the `.kg-store.lock` lock or its line in `.git/info/exclude`), and `--init` has no effect.

The server leaves out the same paths as `kg_query.py --root`: by default `vendor/*`, `fixtures/*`, `*/fixtures/*`,
`docs/materials/*` and every folder with the vendor stamp (`.kg-ssot-version`). `--exclude GLOB` (repeatable) adds
patterns, matched with fnmatch on the name in the store (`*` crosses `/`), and `--no-default-excludes` drops the
defaults and the stamp rule. An excluded graph is invisible to `kg_list`, `kg_get`, `kg_query`, `kg_terms` and
`kg_history` (`kg_get` and `kg_history` answer "not found", saying the path is excluded), and `kg_write` and
`kg_delete` on it are refused: the server does not write where it does not read. `kg_validate` and the judgment of
each write still use the whole store as the corpus. In the behind-proxy profile the filter applies inside each area.
Until 4.78.0 the server listed everything: if you keep graphs of your own under `vendor/` or `fixtures/`, pass
`--no-default-excludes`.

With `--store-optional`, a root that does not open (a file in place of the folder, a folder without permission) does
not bring the server down. It starts with only `kg_validate` and `kg_schema_help` and tells the model why, in the
instructions, in the description of those two tools, and in a `store` field of `kg_schema_help`. That way the model
tells the user why there is no `kg_write`, instead of assuming a read-only mode. Without the option, a root that does
not open is rc 2, with the message on stderr.

A client configuration over stdio, with a versioned store outside the repository:

```json
{
  "mcpServers": {
    "kg-ssot": {
      "command": "python3",
      "args": ["-I", "-B", "vendor/kg-ssot/tools/kg_mcp.py",
               "--root", "/path/to/store", "--backend", "versioned", "--init",
               "--author", "Assistant <assistant@example.org>"]
    }
  }
}
```

| Option | Effect |
|---|---|
| `--root DIR` | The store. Without it, only `kg_validate` and `kg_schema_help` |
| `--backend disk\|git\|versioned` | The kind of store (default `disk`) |
| `--init` | Creates the root if it does not exist |
| `--author "Name <email>"` | Who signs the writes |
| `--read-only` | Removes `kg_write` and `kg_delete`; the store opens read-only and nothing under the root or its `.git` is written |
| `--exclude GLOB` · `--no-default-excludes` | Paths left out of every read tool, added to the defaults of `kg_query.py` (`vendor/*`, `fixtures/*`, `*/fixtures/*`, `docs/materials/*`, the vendor stamp); writes there are refused. `--no-default-excludes` drops the defaults |
| `--http PORT` · `--host H` · `--allow-remote` | HTTP instead of stdio; off the loopback, only with `--allow-remote`, which requires `--secret-env` or `--secret-file` |
| `--secret-env VAR` · `--secret-header H` | The shared secret, read from the variable `VAR`, that each HTTP request carries in header `H` (default `X-Api-Key`), compared with hmac |
| `--secret-file @FILE` | Instead of `--secret-env` (the two are exclusive): the shared secret read from a file, on one line, and read again when the file changes; the value never shows in output or errors (see *The secret from a file* below) |
| `--identity-header H` | The "behind a proxy" profile: each request's identity comes from header `H` (an email address), with its own area and author; requires `--secret-env` or `--secret-file` |
| `--area-policy FILE` | JSON file, outside `--root`, naming the shared areas each identity reads; requires `--identity-header` |
| `--area-policy-digest sha256:HEX\|@FILE` | Only with `--area-policy`: the digest the policy must have (`kg_policy.py digest FILE`), read once at startup; with another digest the server does not start (rc 2), and a policy changed to another digest while it runs closes reading (when the change moves the file's stamp: see the area filter) |
| `--serve-ref REF` | Only with `--backend git` and `--read-only`: serves exactly the tree of a ref of the clone, `refs/heads/NAME` (or `NAME`), `refs/tags/NAME`, or a pattern such as `refs/tags/hub-v*`, never its working tree (see *The served ref* below) |
| `--verify-signers @FILE` | Only with `--serve-ref`, and required for a tag: the git `allowed_signers` file; the tag, or the tip commit of the branch, must carry a valid SSH signature, at startup and at every change of the ref |
| `--serve-state DIR` | Only with a tag pattern of `--serve-ref`, and required with one: a directory outside the clone and outside `--root` that keeps the highest version already served (the version floor); a lower version is never served, also after a restart |
| `--max-bytes N` | The maximum size of a graph (default 2,000,000) |
| `--max-graphs N` | Graphs per store, or per area in the profile; past that, a new name is refused. The count includes the graphs the path filter leaves out |
| `--max-concurrent N` | HTTP requests at the same time; past that, 503 |
| `--store-optional` | A root that does not open does not bring the server down: it starts without a store and tells the model why |
| `--gate-cmd CMD` · `--gate-timeout S` | An external gate after the contract, on every write and removal, also per area in the profile (see `kg_store.py`) |

A refused write, as the model receives it (the `structuredContent`, shortened):

```text
{
 "written": false,
 "reason": "gate",
 "name": "graphs/x.kg.yaml",
 "verdict": { "results": [ { "verdict": "FAIL",
   "occurrences": [ { "code": "form.required.node.label", "place": "nó Q_A", "path": "nodes[0]", "line": 5,
                      "message": "Missing required field \"label\" in the node.",
                      "hint": "Add label: the node's short claim, up to 280 characters." } ] } ] },
 ...
}
```

The `tools/call` response carries the same object in `structuredContent` and, as JSON text, in `content`. A refused
write or a name that does not exist comes with `isError: true`, so the model can fix it and try again.

- **Who signs:** the author of the writes is the server's `--author` or, in the "behind a proxy" profile, the
  request's authenticated identity. It is never a tool argument: the model does not choose who signs.
- **Limits:** `--max-bytes` (default 2,000,000) caps the text of a graph. The arguments are checked against the
  `inputSchema` that `tools/list` announces: a wrong type, a missing required field, and an unknown field come back
  as `isError`. An internal failure becomes JSON-RPC error -32603, and the process keeps serving.
- **The reader behind it:** a document that opens more than 1,000 collections at once (in flow style, in block style,
  or by indentation), or whose aliases expand to more than twice the size of the text, fails with `parse.yaml-error`
  before it is built. Without that cap, a 60 KB message brought the process down. A bracket inside text does not
  count.
- **The protocol:** one message at a time; a JSON-RPC batch is refused (it left MCP in 2025-06-18), and the id has to
  be a string or an integer. The stdio transport reads and writes UTF-8 as bytes, whatever the locale, and the
  response goes out as ASCII JSON.
- **HTTP:** listens on `127.0.0.1` by default. It refuses an `Origin` whose host is not loopback (against DNS
  rebinding), an unknown `MCP-Protocol-Version` (400), and a body without `Content-Length`. There is no TLS: the
  server leaves the loopback only with `--allow-remote`, which requires `--secret-env`, to run on a private network
  behind a proxy with TLS.
- **The "behind a proxy" profile (`--identity-header`):** the mode for a client with many users, such as LibreChat,
  that sends the logged-in user in a header.
  - **Refuses by default:** every request carries the identity (an email address) and the shared secret. With no
    identity, with an empty identity (LibreChat replaces a missing placeholder with empty text) or a malformed one, or
    with the wrong secret, the response is 401, before any tool runs.
  - **Area and author:** each identity writes to its own area under `--root`, in a `u-<name>-<hash>` directory, and
    cannot see anyone else's. Its writes are signed in the form `local-part <email>`. The email address is not
    case-sensitive: `Ana@X.org` and `ana@x.org` are the same identity.
  - **Per request:** identity, area, and author travel in a per-request context, never in a server attribute, which
    is shared across threads. Keeping them on the server would let a concurrent request write to another request's
    area, the class of CVE-2026-25536 in the TypeScript SDK. A deterministic test verifies that no request leaves or
    changes state on the server, and another test, with two identities in parallel, exercises the isolation end to
    end. A repeated identity or secret header is refused, so a proxy that appends the header instead of replacing it
    does not let the client choose the identity.
  - **The trust model:** whoever holds the secret can claim any identity. The secret authenticates the proxy
    (LibreChat), and the proxy authenticates the user. That is why the secret never goes to an end client, and the
    server sits on a network that only the proxy can reach.
  - **Limits:** `--max-graphs` applies per area and is counted under the write lock, so parallel writes cannot get
    past it together. `initialize`, `ping`, and notifications neither open nor create an area, and with
    `--read-only` an area that does not exist yet is not created. The number of areas has no limit: whoever holds the
    secret creates one per new identity (the trust model above), and the server keeps the open areas in memory while
    it runs.
  - **The root of the areas:** checked at startup. An empty value, a missing root without `--init`, a file, or a link
    gives rc 2, unless you pass `--store-optional`, as with a root outside the profile.
  - **The `untrusted_data` envelope:** `kg_get`, `kg_list`, `kg_history`, `kg_query`, and `kg_terms` return `{"untrusted_data": ...,
    "notice": ...}`, so the model treats text written by others as data, never as instructions.
  - **What the profile is not:** it is "behind a proxy", on a private network. It is not the OAuth profile of the MCP
    specification, which waits until there is a measured matrix of clients.
- **The area filter (4.48.0, `--area-policy`):** read access to shared areas, on top of the "behind a proxy" profile. Without
  the flag, nothing changes.
  - **The policy file:** JSON, outside `--root`, written only by the operator:
    `{"schema_version": 1, "canonical": "c-company", "groups": {"g-finance": ["ana@x.org"]}}`. Canonical areas are named
    `c-<name>` and groups `g-<name>`, each a directory under `--root`. Everyone reads the canonical area, and a group is
    read by its members. The file is read again when it changes, so removing someone takes effect on the next request.
    After startup, a file that disappears or breaks closes reading: each identity keeps only its own area until the file
    is valid again.
  - **The pinned policy:** with `--area-policy-digest` (the value of `kg_policy.py digest`, or `@FILE`), the policy
    must have that digest. With another one the server does not start (rc 2, `--area-policy did not load`), and a
    file changed to another digest while it runs counts as an invalid policy and closes reading, with
    `the policy has the digest ..., not the pinned ...` on stderr; the same policy with another formatting keeps
    serving. The stderr is the operator's, who holds both the policy and the pin, so it names both digests; no client
    sees it. The server rereads the file only when its stamp (modification time, size, inode) changes: a change that
    keeps all three, as `cp -p` over a file of the same size or `touch -r` can, is not reread until the next change or
    a restart. The pin is read once, at startup: to change the policy, change the file and the pin and restart, and
    reading stays closed in between. The gate checks the same value (*Pin the policy*, above).
  - **What an identity reads:** the union of its own area, with the usual names, and the areas it may read, whose graphs
    appear as `@<area>/<graph>`. Only those areas are opened, so the filter comes before the read. Writing stays in the
    identity's own area, and `kg_write` or `kg_delete` on an `@` name is refused.
  - **The end that cannot be reached:** an edge with an end that no readable node resolves leaves `kg_get` (with `ref`
    too), `kg_list`, `kg_history`, `kg_query` (nodes, `edges`, and `chain`), and `kg_terms` whole: no id, no file, and
    not counted in a total, a group, or a degree. The same goes for a pointer to such a graph in `provenance` (the whole
    pointer: `source`, `scheme`, `locator`, and the hashes), `trace`, `verified_against`, `verified_scope`,
    `reverify_on`, or an edge's `trigger`, with or without `#`, as a URL, or in the middle of a sentence. A test compares the answers of `kg_list`,
    `kg_get`, `kg_query`, and `kg_terms` with those of a graph that never had the end, and they are equal.
  - **No way to tell:** an unreadable area answers exactly like an area that does not exist. A graph from another area
    always comes back normalized, as JSON (which is also YAML) and without comments, whether or not something was cut.
    A graph from the identity's own area comes back as written, because only that identity writes there and the
    `sha256` must still work for writing it back.
  - **It fails closed:** a pointer in a form the filter cannot resolve, such as one inside backticks or a publisher's URL,
    is cut even if the graph it names is readable.
  - **What it does not see:** an id or a path written in free text (`label`, `narrative`, the `meta` section, an `x_` field,
    which includes the `x_term` labels that `kg_terms` returns, or a commit message in `kg_history`) stays, and so do a
    `provenance.source` pointing at a file that is not a graph and a path spelled with percent-encoding. To keep something apart, keep it in a graph of an area
    that the reader cannot read, and do not name it in text that others can read.
  - **The ceiling by area (contract v4.20):** three keys that come together, `levels` (the organization's levels in
    order, from the least to the most sensitive, each a slug and none repeated), `ceilings` (each shared area, `c-<name>`
    or `g-<name>`, to the highest level it serves) and `default_level` (the level of a graph whose `meta` has no
    `x_classification`, chapter 3). In an area with a ceiling, a graph whose level is above it, or whose
    `x_classification` is not one of `levels` (an unknown level, a value that is not text, or a file that does not
    parse), is not served: it leaves `kg_list`, `kg_get` (with `ref` too), `kg_history`, `kg_query` (nodes, `edges`, and
    `chain`), and `kg_terms`, and answers exactly like a graph that does not exist. It never enters the corpus, so the
    edges and pointers to it leave the other graphs by the cut above, with no id, no file, and no count. With `ref`, the
    current version and the asked one are both judged, and the more restrictive wins: an old version with a lower level
    does not open a graph whose current version is above the ceiling. A deleted graph has no current version, so its
    last written version decides, for `kg_history` and for `kg_get` with `ref`: an old `public` version of a graph whose
    last version was `restricted` stays hidden after the delete. The form of `ref` is checked before anything about the
    name, so a malformed `ref` gets the same refusal for a hidden graph, a missing one, and a visible one, whatever the
    case of the name. Without `ref`, a name that differs from a hidden graph only by case, or a folder in another case
    that holds only hidden graphs, answers like a graph in a folder that does not exist; the refusal by case comes only
    when the other spelling holds a graph the reader can see. The identity's own area has no ceiling, and without the
    three keys nothing changes. With them, **every shared area has a ceiling** (deny by default): the canonical area and
    each group must be keys of `ceilings`, and a policy that leaves one out is invalid, with
    `ceilings: with levels, every shared area has a ceiling; without one: AREAS`, the areas in alphabetical order. Up to
    4.53.0 such an area was not judged and served every level, an unknown one too. For an area that should serve every
    level you know, give it the last of `levels`. The policy is parsed strictly: a ceiling outside `levels`, an area
    that is neither the canonical one nor a group, a shared area without a ceiling, or a missing `default_level` makes
    the file invalid, and an invalid file closes reading, as above.

    ```json
    {"schema_version": 1, "canonical": "c-company",
     "groups": {"g-finance": ["ana@x.org"], "g-board": ["bia@x.org"]},
     "levels": ["public", "internal", "confidential", "restricted"],
     "ceilings": {"c-company": "internal", "g-finance": "confidential", "g-board": "restricted"},
     "default_level": "internal"}
    ```

    Here `c-company` serves up to `internal`, `g-finance` up to `confidential`, `g-board` up to `restricted` (every
    level of the list, while an unknown one stays hidden), and a graph with no level counts as `internal`. Without the
    `g-board` entry, the file would be invalid. The label is a marking that this policy enforces, not access control
    node by node: the unit is the graph, so a node more sensitive than its graph goes to a graph of its own (chapter 3).
    The git
    history of the area still holds a node that was moved to another file, and `ref` reaches the old version wherever
    its level allows: move it before the graph is shared, or keep the old history out of the shared area. The same limit
    works the other way: `kg_history` of a visible graph lists every old version, those above the ceiling too, with
    their `ref` and commit message, and `kg_get` on such a version answers like a graph that does not exist. The content
    stays out, but the list shows that a more sensitive version once existed.
  - **Roles, with a ceiling by role (4.50.0):** two optional keys. `roles` names each role (a slug: lowercase,
    digits, dot, dash, or underscore) and gives it `read` (the shared areas it reads, at least one, each the canonical
    area or a group of the policy), `write` (optional, and only `[]` or `["own"]`: `own` is the identity's own area, the
    only area where the server writes, so `write` restricts or declares and never widens; without the key, `["own"]`),
    and `ceilings` (optional: an area the role reads to a level of `levels`, equal to or below the ceiling of that area,
    never on the canonical area). `members` gives roles to an e-mail identity or to every member of a group:
    `{"aud@x.org": ["auditor"], "g-audit": ["auditor"]}`. A person's access is the union of the grants: the canonical
    area and each group they belong to (each one is the same as a role that reads the area with the area's ceiling),
    and each of their roles. **When two grants give different ceilings to the same area, the higher one wins**, in any
    order, and it can never pass the ceiling of the area. So a role with a lower ceiling only restricts someone who
    reads the area through that role alone: someone in the group `g-compliance` reads it with the area's ceiling,
    whatever their roles. Someone
    with at least one role writes in their own area if any of their roles has `write: ["own"]`; with only `write: []`
    roles, `kg_write` and `kg_delete` leave the tool list, a call to them is refused as an unavailable tool, and the own
    area is not created (an own area written earlier stays readable, and an own folder that does not open, such as one
    without `.git` in the git backend, is left as it is while the shared areas are still read). Someone with no role writes as before. The five
    read tools judge the ceiling of each area with the ceiling of that person, with everything above (the same answer as
    a graph that does not exist, the same `ref` and case rules). Without `roles`, the policy is the one of the ceiling by
    area above, with the same verdicts but one: a key repeated in the same object and a file larger than 1 MiB now
    make a policy without roles invalid too, where 4.49.0 accepted them. The server does not start with such a file, and
    one already running closes on the next reload, so check the policy before you update. The policy is parsed strictly, and any of these makes the file invalid, which
    closes reading as above: a role with no area, an area that is neither the canonical one nor a group, a level that is
    not in `levels`, a role ceiling above the ceiling of the area or on an area the role does not read, a role ceiling
    without `levels`, a `write` other than `own`, a member that cites a role that does not exist, a key of `members`
    that is neither an e-mail nor a group, an empty list, a wrong type, a key repeated in the same object (at any level),
    or a file larger than 1 MiB. While the file is closed, nobody writes if the last valid file had `roles`, so a role
    with `write: []` never gains writing because the file broke (a role deleted but still cited in `members`, or a
    group deleted but still cited); if the last valid file had no `roles`, writing stays as in 4.49.0. When the file is
    loaded, the server warns on stderr about each role ceiling that another grant overrides for a member, naming the
    member, the role, and the area, never a graph. The warning writes the member's e-mail to the server's stderr, which
    is personal data in the operator's log.
  - **Limits of roles:** the ceiling of a role restricts only someone who reads the area only through roles with a
    ceiling; a group of the area, or another role without a role ceiling of its own (which uses the area's), gives the
    higher ceiling, and the kg-mcp does not yet have a ceiling per person that no grant passes (the deny of the market).
    The response time can tell a hidden graph from a missing one: to judge the ceiling, the server reads and parses the
    text of the graph before refusing, so a large hidden graph takes longer to refuse than a name that does not exist,
    and someone who guesses the name can
    infer that the graph exists. The kg-mcp does not equalize that time.

    ```json
    {"schema_version": 1, "canonical": "c-company",
     "groups": {"g-compliance": ["dpo@x.org"], "g-audit": ["aud@x.org"]},
     "levels": ["public", "internal", "confidential", "restricted"],
     "ceilings": {"c-company": "internal", "g-compliance": "restricted", "g-audit": "internal"},
     "default_level": "internal",
     "roles": {"auditor": {"read": ["g-compliance"], "write": [], "ceilings": {"g-compliance": "confidential"}},
               "officer": {"read": ["g-compliance"]}},
     "members": {"g-audit": ["auditor"], "off@x.org": ["officer"]}}
    ```

    Here `aud@x.org` reads `g-compliance` up to `confidential`, does not see its `restricted` graph and does not write;
    `off@x.org` and `dpo@x.org` read it up to `restricted`. Giving `aud@x.org` the `officer` role too would show the
    `restricted` graph and allow writing, because the higher grant wins.
- **The served ref (`--serve-ref`):** a read-only server for readers who are not developers serves what was published,
  not what sits in the clone. Without the option, the git store reads the tracked files (`git ls-files`) with their text
  from the working tree, so a change that was never committed is served. With `--serve-ref REF`, it reads the tree of
  the commit that the ref names (`git ls-tree` and `git cat-file`): a changed or untracked file in the working tree does
  not count, and a symbolic link or a submodule never enters. The server writes nothing in the clone, not even
  `.git/info/exclude`, so it can run without write access to it. The option needs `--backend git` and `--read-only`,
  and it does not go with `--init`.
  - **A branch** (`refs/heads/NAME`, or just `NAME`): the tree of its tip commit, and only while the `HEAD` of the clone
    descends from it (`git merge-base --is-ancestor`); a branch rewritten, or on a line the clone does not have, does
    not start (rc 2). With `--verify-signers`, the tip commit must carry a valid SSH signature (`git verify-commit`). A
    branch has no version floor: moved back, by whoever can write to the clone, to an older commit that is validly
    signed and that `HEAD` still contains, it is served. For readers who must never see a withdrawn version, serve a
    tag pattern with `--serve-state`.
  - **A tag** (`refs/tags/NAME`): the exact tree of `NAME^{commit}`, only with `--verify-signers`. The tag must be
    annotated and signed with SSH, and `git -c gpg.format=ssh -c gpg.ssh.allowedSignersFile=FILE verify-tag` must pass
    with the file given. The `tag` header of the signed object must be `NAME` itself, so a signed tag of one version,
    copied under the name of a higher one, is refused. A lightweight tag, an unsigned one, and one signed by a key that
    is not in the file do not start (rc 2).
  - **A tag pattern** (`refs/tags/hub-v*`): one `*`, where a semver 2.0.0 version without a pre-release goes. The
    highest version by the semver precedence wins: numbers compare as numbers (`1.10.0` beats `1.2.0`), and the build
    metadata (`+...`) does not count. This is the semver order, not the one of `git tag --sort=v:refname`, which puts
    `1.0.0-rc1` after `1.0.0`. A pre-release (`hub-v2.0.0-rc.1`) does not count, so a candidate tag never reaches the
    readers; a tag outside semver (`hub-vlatest`, `hub-v01.2.0`, a digit that is not ASCII) does not count either, no
    matching tag gives rc 2, and two tags of the same precedence are refused.
  - **The version floor (`--serve-state DIR`, required with a pattern):** the highest version already served is kept in
    a file of that directory, one per area and pattern, written atomically. A version below it is never served: it
    closes reading, with the reason on stderr, also after a restart. Without the floor, whoever can delete the highest
    tag on the remote (and a fetch with `--prune-tags` deletes it here) would make the server serve the previous,
    validly signed one, a rollback to content that was withdrawn. The directory stays outside the clone and outside
    `--root`, so neither a push nor the served content can lower it. The floor is written under a lock of the directory
    (`flock`), reading the file again first, so two servers on the same directory keep the highest of the two. On the
    same precedence as the floor, only the same tag is served, by name and by object: a tag cut again with the version
    already served, or the same version with another build (`+...`), closes reading. A state file out of form, or a
    directory or file that the group or others can write (`g+w`, `o+w`), is refused.
  - **Trust on first use:** the floor protects from the first version served on. A first start without a state file
    accepts the highest valid tag the clone has, whatever it is, and deleting the state file resets the floor, so the
    directory is the operator's and backed up like a configuration file.
  - **Read again, and it fails closed:** the server checks the stamp (modification time, size, inode) of `HEAD` (and
    its content), `packed-refs`, `reftable/tables.list`, `config`, `config.worktree`, `commondir`, `info/grafts`,
    `shallow`, `objects/info/alternates`, each loose ref under `refs/heads`, `refs/tags`, and `refs/replace`, and the
    signers file, once per request, and resolves the ref again when one of them changed. A file that the configuration
    includes (`include.path`, `includeIf`) is not in the stamp; the check for a partial clone, below, runs at every
    request instead. A ref that no longer verifies (a branch moved off the history of `HEAD`, a new highest tag that is not
    validly signed, a version below the floor, a signers file changed or removed) closes reading, as an invalid policy
    does: `kg_list` is empty, a graph answers like one that does not exist, and the reason goes once to stderr. It
    reopens when the ref verifies again. When the highest tag of a pattern fails, the server does not fall back to the
    previous one: it serves the version the pattern names, or nothing.
  - **One snapshot per request:** each request reads one resolution of the ref, from its first read to its last, so a
    `kg_query` or a `kg_validate` never mixes two tags, and a ref that closes in the middle closes the whole answer.
  - **A failure to run is not a verdict:** every git the server runs in this mode (and the `ssh-keygen` it calls) has
    30 seconds, in a process group of its own that is killed whole when the time runs out. A git that does not run,
    dies by a signal, or runs out of time closes that answer but is not recorded against the ref: the next request
    tries again, with no change to the ref needed.
  - **What the clone cannot change:** the server runs `git` and `ssh-keygen` by the absolute paths found at startup
    in the absolute folders of `PATH` (never the current folder nor a relative entry), with no system or global
    configuration, and fixes on the command line a list of keys. A key fixed there wins over the same key in the
    `.git/config` of the clone and in what it includes; a key it does not name still comes from the clone, so each key
    that matters is named: what verifies (`gpg.format=ssh`, `gpg.ssh.program` with that `ssh-keygen`,
    `gpg.minTrustLevel=fully`, GPG and X.509 programs that never run), what could run code (`core.fsmonitor`,
    `core.hooksPath`, `core.pager`, `diff.external`, `core.sshCommand`, `core.gitProxy`, `core.askPass`,
    `credential.helper`, `log.showSignature`), and no transport: `protocol.allow=never` and, because
    `protocol.<name>.allow` is more specific and would win over it, `never` for each protocol by name (`ext`, `fd`,
    `file`, `git`, `http`, `https`, `ftp`, `ftps`, `ssh`, `git+ssh`, `ssh+git`, `rsync`). It runs with
    `GIT_NO_LAZY_FETCH`, `GIT_PROTOCOL_FROM_USER=0`, `GIT_NO_REPLACE_OBJECTS`, and an empty graft file. The signature
    git checks is the block of the last `-----BEGIN` line of the tag, and it must be the SSH one: an SSH marker in the
    message with a GPG block after it is refused.
  - **The minimum git:** `GIT_NO_LAZY_FETCH` came with the fix of May 2024: git 2.45.1, or 2.39.4, 2.40.2, 2.41.1,
    2.42.2, 2.43.4, 2.44.1 (and the builds of distributions that carry the fix). At startup the server proves that the
    git it found honors it, in a temporary repository with a promisor remote and a missing object, and does not start
    (rc 2) with a git that does not, naming the version and the minimum.
  - **What the clone cannot be:** the server does not start, with the reason on stderr, if the clone is one of these:
    a partial clone (`extensions.partialClone`, or any `remote.*.promisor`), where a missing object would be fetched by
    running a command of the clone's own configuration; a clone with `.git/info/grafts`; a shallow clone
    (`.git/shallow`); a clone that borrows objects from outside it (`objects/info/alternates`); a linked worktree
    (`.git/commondir`); and a clone with a symbolic link in `.git` (`HEAD`, `config`, `packed-refs`, or under `objects`
    or `refs`). With the server running, the partial clone is checked at every request, in the configuration git reads
    (`config`, `config.worktree`, and what `include.path` and `includeIf` include), and closes that answer; the others
    close reading when the stamp sees them. Three layers keep a missing object from being fetched, and each holds on its
    own: `GIT_NO_LAZY_FETCH`, the protocols fixed by name, and the refusal of the partial clone. The server fetches
    nothing and runs no command of the clone.
  - **History up to the ref:** `kg_history` lists the commits up to the served one, and `kg_get` with `ref` reads only
    a commit in that history; a commit ahead of it, such as the tip of the clone past the tag, answers like a name that
    does not exist at that `ref`.
  - **In the "behind a proxy" profile:** it holds for every area the server opens. At startup, each shared area of the
    policy that exists as a directory must serve the ref, or the server does not start (rc 2); with the server running,
    an area whose ref stops verifying closes on its own, and the other areas keep serving. An identity's own area that
    does not serve the ref is left out, and the shared areas are still read.
  - **The date that the key validity is judged at:** git passes `ssh-keygen` the date written in the tag (the tagger
    date) or in the commit (`-Overify-time`), and the signer writes that date. So `valid-after` and `valid-before` in
    the `allowed_signers` file are judged against a date the signer chose, not against the clock: a key that left keeps
    validating the tags it dated before its `valid-before`. To retire a key, remove its line from the file; every tag
    it signed then stops verifying, and an area whose highest tag it signed closes until a tag signed by another key is
    cut.
  - **Out of this version:** a GPG or X.509 signature (refused before git checks it), the revocation file of SSH keys,
    pre-releases in a pattern, an expiry by the clock, and a floor for a branch. The server fetches nothing (see what
    the clone cannot be, above): bringing new commits and tags into the clone is the operator's (chapter 6, step 5).
- **The secret from a file (`--secret-file @FILE`):** instead of `--secret-env`, and never with it. The file follows the
  rules of the `@FILE` of `--area-policy-digest`: one line, with the blanks at both ends ignored and the UTF-8 BOM
  accepted, up to 4,096 bytes; a file in UTF-16 is refused with the hint to save it as UTF-8, and an empty file, a second
  line, or a control character is refused. A file that does not pass gives rc 2 at startup. The server reads it again
  when its stamp changes, so a rotation takes effect on the next request without a restart; a file that breaks or
  disappears while it runs closes the server, and every request gets 401 until the file is valid again, with the reason
  once on stderr. The value never shows in output, in an error, or in the log: the messages name the path and the
  reason only. Unlike a variable, the file does not show in `/proc/<pid>/environ` and is not inherited by a child
  process.
- **The content screen (4.47.0):** in any profile, every text that `kg_get`, `kg_list`, `kg_history`, `kg_query`, and
  `kg_terms` return is screened before it reaches the model (`tools/kg_screen.py`, standard library only, a pure
  function of the text). Three verdicts: `pass` (nothing found); `quarantine` (one signal alone: an invisible
  character, a hidden region such as an HTML comment or an element hidden by its own attributes, or a phrase aimed at a
  model), which goes through unchanged; and `block` (concealment and an instruction together), which is replaced by a
  `[withheld ...]` marker. When anything is found, the result gains a `kg_screen` key with the path, the verdict and the
  findings of each text. Measured on this repository: 2 of 5,913 node texts in quarantine (template comments), none
  blocked. What a `pass` does not guarantee: homoglyphs, encoded payloads (base64, hex), directives in languages
  other than English and Portuguese, and CSS hiding declared outside the element.
- **The OCI image:** `ghcr.io/marciocar/kg-ssot:<version>` ships `kg-mcp` ready to run as a service next to a client
  without Python, such as LibreChat. It is built from the same wheel as PyPI, with the dependencies pinned by hash and
  the base pinned by digest (`packaging/oci/Dockerfile`), runs as an unprivileged user (uid 10001), and keeps the
  store in the `/data` volume. It carries the `io.modelcontextprotocol.server.name` label, which the MCP Registry uses
  to verify ownership. The mirror workflow publishes it behind an approval, with the provenance attestation
  (`gh attestation verify oci://ghcr.io/marciocar/kg-ssot:<version> --repo marciocar/kg-ssot`).
  - **Over stdio:** `docker run -i --rm ghcr.io/marciocar/kg-ssot:<version>` only judges. With `-v kg-data:/data` and
    `--root /data/graphs --init`, it writes.
  - **Next to LibreChat:** the "behind a proxy" profile, on the compose network and with no port published on the
    host:

    ```yaml
    # docker-compose.override.yml
    services:
      kg-ssot:
        image: ghcr.io/marciocar/kg-ssot:<version>
        command: ["--http", "8080", "--host", "0.0.0.0", "--allow-remote",
                  "--identity-header", "X-User-Email", "--secret-env", "KG_MCP_SECRET",
                  "--root", "/data/areas", "--init", "--backend", "versioned"]
        environment:
          KG_MCP_SECRET: ${KG_MCP_SECRET}
        volumes:
          - kg-data:/data
    volumes:
      kg-data:
    ```

    ```yaml
    # librechat.yaml
    mcpSettings:
      allowedDomains:  # a CLOSED list: only the listed domains pass, for every MCP server reached by URL
        - kg-ssot        # the service name in compose
        # - the domains of the other MCP servers this librechat.yaml already uses
    mcpServers:
      kg-ssot:
        type: streamable-http
        url: http://kg-ssot:8080/mcp
        headers:
          X-User-Email: "{{LIBRECHAT_USER_EMAIL}}"
          X-Api-Key: "${KG_MCP_SECRET}"
    ```

    An `allowedDomains` list that is not empty is closed: only its domains pass, for every MCP server reached by URL.
    If your `librechat.yaml` already has other servers, put their domains in the same list, or they stop working.

    The `--host 0.0.0.0` is the one inside the container: with no published port, only the containers on the compose
    network can reach the service (the default compose network is not `internal`, so the container can still reach
    the internet). Without `KG_MCP_SECRET`, the container exits with rc 2 and serves nothing. The secret lives in the
    compose `.env`, never in the versioned `librechat.yaml`. Like any container environment variable, it shows up in
    `docker inspect`: anyone with access to the host's docker can read it, just as they can already read the `.env`.
  - **The volume:** with a named volume, as in the compose file above, `/data` starts out owned by the image's user.
    With a host folder mounted at `/data`, the folder has to belong to uid 10001 (`chown 10001:10001 <folder>`);
    otherwise the container exits with rc 2 and `Permission denied`.
  - **The platform:** the image ships only for `linux/amd64`.
  - **What the image does not do:** TLS and exposure outside the compose network stay with the adopter's proxy, as
    in the profile.
- **In a repository:** the disk store and the versioned store refuse a root inside a git repository (see
  `kg_store.py`). Inside the repository, use `--backend git --root .`, which makes one commit per write on the current
  branch, outside any PR (run it on a work branch), or run without `--root` to only judge.
- **What stays with the adopter, on purpose:** TLS, the OAuth profile, per-user quotas, and per-tool timeouts.
- **A client that caches `tools/list`:** some clients, such as LibreChat, validate arguments against the
  `tools/list` they cached at startup. After an update that changes a tool's `inputSchema` (a new argument, a new
  value in an enum), restart the client, or it refuses the new argument before it calls the server. An adopter has
  already tripped on this and now restarts the client on deploy whenever `tools/list` changes.
- **The two protocol eras:** the server speaks both, and each request picks its era.
  - **The new era, `2026-07-28`, stateless:** every request carries in `params._meta` the version
    (`io.modelcontextprotocol/protocolVersion`) and the client capabilities
    (`io.modelcontextprotocol/clientCapabilities`).
    - **What the server implements:** `server/discover`.
    - **What every result carries:** `resultType` and the `serverInfo` in `_meta`.
    - **Cache hints:** `server/discover` and `tools/list` carry `ttlMs` and `cacheScope`, which is `private` in the
      "behind a proxy" profile, because the list depends on the area.
    - **Errors, with the HTTP status from the specification:**
      - a required `_meta` field is missing: -32602, with 400;
      - a version the server does not support: -32022, with 400 and, in `data.supported`, the same list as
        `server/discover` (both eras), by any path; a version from the old era requested in `_meta` also gives
        -32022, with a message saying it only works through `initialize`;
      - an unknown method: -32601, with 404;
      - a header that is missing or differs from the body (`MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name`, with the
        base64 sentinel): -32020, with 400.
  - **The old era (`2025-11-25`, `2025-06-18`, `2025-03-26`, `2024-11-05`):** keeps using `initialize`, which answers
    with the requested version when it knows it. The server never issues `Mcp-Session-Id`, and GET and DELETE give
    405.
  - **Measured with official clients:** the Python `mcp` SDK 2.3.0, which is v2, in the new era, over stdio and over
    HTTP; and the TypeScript SDKs 1.30.0, the one LibreChat uses, and 1.32.1 in the old era. CI runs all three.

## `skills/kg-ssot/`: the agent skill (4.30.0)

The release carries a skill in the [Agent Skills](https://agentskills.io) format: a `SKILL.md` that tells a coding
agent how to write a graph that passes, how to fix by code, how to query, and when to read one of its references
(the contract, the fixes, the domain vocabulary, the edge to another graph, the pre-registered criterion and the gate
in CI). It has no code of its own: it points to the tools on this page.

- **Install it** with `npx skills add marciocar/kg-ssot -s kg-ssot`, which copies the folder into the skills
  directory of each client you pick (Claude Code, Codex and others).
- **In Claude Code**, it is also a plugin: `/plugin marketplace add marciocar/kg-ssot`, then
  `/plugin install kg-ssot@kg-ssot`.
- **What it buys:** in a pre-registered test of 24 runs, agents with and without the skill got 12 of 12 right; with
  it, they used 45% of the output tokens and 54% of the tool calls. Without it, they read the schemas inside the
  package and wrote by trial and error.

## `kg_query.py`: query and projection over the corpus

Reads many graphs at once and selects nodes, without judging them (the verdict belongs to `kg_validate.py`). Each node
comes out projected: its outgoing and incoming edges, with the other end resolved to its label, local or external,
and whether that end exists in the corpus that was read. With `--root`, the corpus is the `.kg.yaml` and `.kg.json`
files that git tracks under the folder (outside git, all of them under it), and paths come out relative to it, since
it is the root that an external end `<path>#<id>` resolves against.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_query.py --root . --open --sort impact          # the open queue
python3 -I -B vendor/kg-ssot/tools/kg_query.py --root . --around alvo.kg.yaml#EV_A    # the neighborhood of a node
python3 -I -B vendor/kg-ssot/tools/kg_query.py --root . --text "gate base" --type decision --format json
```

Real output in the suite's `external-corpus` folder (trimmed):

```text
alvo.kg.yaml  EV_A  evidence/confirmed/DEV imp=3  A evidência sintética que sustenta A.
    → SUPPORTS Q_A  A pergunta sintética A.
    → REFUTES valid-corpus-external-refutes-refuted.kg.yaml#EV_A  A evidência sintética que sustenta A.
    → REFUTES warn-corpus-external-refutes-live.kg.yaml#EV_A  A evidência sintética que sustenta A.
    ← REFUTES valid-corpus-external-refutes-outgoing.kg.yaml#EV_A  A evidência sintética que sustenta A.
    ← SUPERSEDES valid-corpus-target-exists.kg.yaml (the whole graph)
```

| Option | What it does |
|---|---|
| `--root DIR` or files | The corpus. With `--root`, the vendor and the fixtures stay out by default (`vendor/*`, `fixtures/*`, `*/fixtures/*`, `docs/materials/*`, and, since 4.20.0, any folder with the `.kg-ssot-version` stamp); `--exclude GLOB` (repeatable) removes more paths, and `--no-default-excludes` reads everything. A file you name one by one is never excluded |
| `--id`, `--id-prefix`, `--type`, `--status`, `--plane`, `--layer`, `--file` | Filters, all combined with AND |
| `--text WORDS` | Words that the label contains, all of them, without case or accents (`verificacao` matches `Verificação`, since 4.23); `--in-narrative` also searches the narrative. When the whole text is a term of the vocabulary (its `pref` or a current domain synonym, folded, or its `notation`, exactly), the term and every node that has any of its forms as a whole word match too, and `expanded` says which term; a case-scoped or retired synonym does not expand. No match gives a `hint`, which says when the zero comes from the other filters, so a zero does not pass for "there is none" |
| `--semantic QUESTION` | Since 4.26, with the `vector` extra: orders the nodes that pass the other filters by similarity to the question (`--model`, `--model-dir`; see `kg_vector.py` below). Alone, the order is the vector's; with `--text`, the text's list (in corpus order) and the vector's are fused by RRF (k=60), ties going to the vector position. Give the short term to `--text` and the whole question to `--semantic`: that is what the bench measured (14 of 20 hits, against 12 for the vector and 9 for the text). The filters apply to both, both lists are complete, and `--limit` only pages the fused list, so in hybrid mode `total` counts every candidate and `semantic.text_matches` says how many match `--text`. The JSON gains `semantic` (mode, model with revision and sha256, and where each vector came from: the index, embedded now, the process memory, or no text) and a `rank` per node; without `--semantic` the output does not change |
| `--open` | The open queue (status `open`) |
| `--group-by FIELD` | Since 4.41.0: count the nodes by field instead of listing them (`kg-ssot.groups/2` since 4.42.0). See "How many, by field" and, for `label`, `narrative` and the degree, "Overdue nodes, degree, presence and text" below |
| `--edges`, `--count-distinct FIELD`, `--min-count N` | Since 4.42.0: edges as the subject, distinct counts and a minimum count. See "Edges as the subject" below |
| `--where KEY=VALUE` | Since 4.39.0: only the nodes where `owner`, an `x_*` field or (since 4.42.0) `provenance.<key>` (a dot for a nested key) has the value; repeatable, all of them must hold. See "The queue of an owner" below; since 4.43.0, also the degree and the operators `^=` and `*=`, in "Overdue nodes, degree, presence and text" below |
| `--due [--as-of YYYY-MM-DD]`, `--has FIELD`, `--missing FIELD` | Since 4.43.0: what is overdue, and whether a field is there. See "Overdue nodes, degree, presence and text" below |
| `--verified-before YYYY-MM-DD` | Nodes with no `verified_at`, or verified before the date |
| `--around ID` | The neighborhood: `<path>#<id>`, or an id that is unique in the corpus; `--depth`, `--edge-type` (repeatable), `--direction out\|in\|both` |
| `--sort corpus\|impact\|attention` | Corpus order, declared impact, or attention (impact × confidence × status factor × (1 + degree), the radar's value) |
| `--limit N` and `--cursor C` | The page (up to 1000) and the cursor for the next one, valid for the same query over the same corpus |
| `--fields GLOB` | Node keys that come out in `extra`, as they are in the graph: `--fields 'x_*'`; in the human output, one indented `key: value` line per field under the node |
| `--narrative` | Includes each node's narrative |
| `--format json` | The stable `kg-ssot.query/1` format; `kg-ssot.query/2` with `--due`, which adds `due_on` and `days_late` (`spec/query.schema.json`) |

A graph that does not parse shows up in `unreadable`, with its `parse.*` code, and does not bring the query down. The
label of the other end of each edge is cut at 200 characters: a node with a long label cited by thousands of edges
does not multiply the response. rc 0 when the query ran, even with no node; 2 on broken input; 3 when `--semantic`
cannot run here (the `vector` extra or the model is missing), so a caller falls back to `--text` and says so, never in
silence. In the MCP server, the
same query is the `kg_query` tool, over the store: the page stops at the server's byte cap (with at least one node),
and `next_cursor` picks up where it stopped. Each call rereads and reparses the area's store, and in a store of tens
of MB the first call takes tens of seconds; the judgment cache comes in 4.19.

### The transmission chain (`--chain`, 4.33.0)

`--chain <id>` follows a claim back to its origin: from each node to the one it came from, along the `#<id>` fragment
of its `provenance.source`, or, for a node with no `provenance.source`, along its outgoing `TRACES_TO` edges (another
type with `--edge-type`). It answers who passed the claim to whom, where the chain is weakest, and whether it breaks.

```bash
kg-query --root . --chain E_RELAY_B
```

```text
chain: complete
    E_RELAY_B  confidence=0.7  method=measurement  session B checked it against the repo
    E_RELAY_A  confidence=0.7  method=testimony  session A relayed it
    D_ORIGIN  confidence=0.9  method=testimony  the owner decided
  weakest link: 0.7 at E_RELAY_B, E_RELAY_A
  origin: D_ORIGIN, method testimony, confidence 0.9 (a separate axis)
  grade: strict weak, lenient acceptable
```

- **Two axes, never added up:** the weakest link is the lowest `confidence` among the relays; the origin's strength is
  its method class and its own `confidence`.
- **The grade:** `strong` (≥ 0.85), `acceptable` (≥ 0.60), `weak` (below). The lenient grade is the weakest link's band.
  The strict grade also takes the origin, and an origin that rests on `testimony` (or has no `method`) counts as `weak`,
  because nobody measured it.
- **A broken chain** (a step to a node outside the corpus) ends there, marked `found: false`, and is `weak` in both
  modes. A chain that forks comes out as one path per branch; a cycle is cut and marked.
- `--format json` gives the same projection as `kg-ssot.chain/1`.
- **A step by `provenance.source`:** a fragment becomes a step when the part before `#` is empty, is the file's own
  path, is a URL that ends in the graph's `meta.id`, is a file of the corpus, or has a graph extension. If the node it
  names does not exist, the chain is broken. Any other fragment (a README section, an outside URL) is the origin, and
  it never falls on a local node with the same id.
- **The path before `#`** is relative to the repository root, as in an external reference, and a query string is
  dropped. A node whose `source` names itself is a cycle.
- **Provenance first (4.34.0):** a node with a `provenance.source` follows only its fragment, and a `source` that names
  no graph node (a person, a URL, a README) makes the node the origin, whatever edges leave it. An edge says what a node
  answers or rests on; the `source` says where it came from. A decision sealed by its owner that `TRACES_TO` the
  question it answers is the origin, not the first link of the question's history.
- **An origin with no `provenance.source`** comes out with `declared: false`, and the output says that the chain may go
  on outside what the graph records. A chain that ends there is `weak` in both modes, however long, and a `source` of
  only `#` declares nothing. The edges that a node's provenance leaves out are named in the output
  (`edges_not_followed`), so a type asked with `--edge-type` is never skipped in silence.
- **A claim relayed from another repository** writes the bridge in its `provenance.source` as the URL of that graph
  pinned to the commit that was read (`…/blob/<sha>/<path>.kg.yaml#<id>`), with a `testimony` method. The chain shows
  that link outside the corpus, so it is visible and `weak`, never a silent one-node chain.
- **`--with PREFIX=FOLDER` (4.35.0)** reads that other graph from a local folder, so the chain goes on through it.
  The prefix is the URL before the commit (`https://github.com/acme/core/blob`). When the folder is a git repository
  that has the commit in the URL, the graph is read at that commit (what was cited, not what is there today); otherwise
  it is read from the working tree, and the link comes out with `pinned: false` and a warning. Without `--with`, or with
  a prefix that does not match, the link stays outside the corpus. A relative path inside that graph resolves in that
  repository, never in yours. The ref is the first segment after the prefix, so a branch name with a slash
  (`feature/x`) does not resolve; `pinned: true` means "read at the ref in the URL", which is a fixed commit only when
  the URL gives a sha. When the ref exists and the file is not in it, the link is broken: the working tree is never
  read in its place. The folder is only read: a ref that starts with `-` is refused.
- **A link with no numeric `confidence`,** or one outside [0, 1], is the weakest one, shown with a null value, and the
  lenient grade is `weak`. Links count by file and id, and `weakest_link.at` gives the file of each.
- **Limits:** up to 200 steps (beyond that, `too_long`) and 1000 paths (beyond that, `truncated`). A chain that is
  broken, a cycle or too long is `weak` in both modes.
- **The lenient grade leaves the origin out:** a chain of strong relays from a weak origin is `strong` lenient and
  `weak` strict. A relay that rests on `testimony` is not marked down by its class, because its own `confidence`
  already prices the relay; the origin is, because it is where the claim is made.

The chain is declared by whoever writes the graph: the projection measures it, it does not prove who really said what.

Since 4.43.0, `--chain` is repeatable, up to 50 ids (more is rc 2), and a repeated id counts once. One id prints
`kg-ssot.chain/1`, and an id that does not resolve is rc 2. More than one prints `kg-ssot.chains/1`
(`spec/chains.schema.json`), in the order asked: each entry has the whole `kg-ssot.chain/1` in `chain` and, in `origins`,
each origin with the `status` of its node. An id that does not exist, or that exists in more than one graph, stays in its
own entry with `outcome: not_resolved` and the reason in `error`, and the batch is still rc 0. The batch stops opening
chains after 1000 paths, the limit of one chain: the rest come out with `outcome: not_run`, and `truncated` is true. Ask
those ids in a smaller batch. `--edge-type` applies to the whole batch. In the MCP server, `chain` takes a list of ids and
only `edge_types` next to it, and an answer above the server's byte cap is refused with a request to ask fewer ids.

### Attention, and the decisions to revisit (4.36.0)

A decision is a node like any other, and the graph already keeps its history: a new decision `SUPERSEDES` the old one,
a refutation keeps the refuted node, and nothing is deleted. Three views make that history something you can ask.

- **`--sort attention`** orders the nodes by their weight on the radar: `impact × confidence × status factor × (1 +
  degree)`, where degree counts the edges that touch the node and the status factor is 1.0 for `open`, `confirmed` and
  `unverifiable`, 1.3 for `drifted`, 0.2 for `superseded`, 0.1 for `done` and 0 for `refuted`. A tie goes to the id in
  descending order. It is the same formula and the same tie-break as the radar of the framework where the format was
  born, so both give the same queue on the same graph that passes the MUST. The degree is scoped to the node's file, as
  in the radar: an edge counts for the local ends of the file that declares it, the event of a `trigger` counts too,
  and an edge that arrives from another file does not, so the attention does not change with `--root`. Each node of the
  page carries its `attention`; the order uses the unrounded value.
- **`--decision <id>`** gives the history of one decision: what it replaced and what replaced it, along the whole
  `SUPERSEDES` line, what refutes it, what supports it, and what it rests on (the `SUPPORTS` that reach it, its outgoing
  `TRACES_TO` and `DEPENDS_ON`, and the step of its `provenance.source`; an outgoing `SUPPORTS` says what the decision
  supports, not what it rests on), each with its status. `--format json` gives
  `kg-ssot.decision/1` (`spec/decision.schema.json`).
- **`--revisit`** lists the live decisions (not `superseded` nor `refuted`) that ask for a review, by attention, each
  with its reasons: `pin-changed` (since 4.40.0: a support, or the node it cites by `kg-node`, one step away, no longer
  matches the version it was pinned to, by `provenance.node_sha256` or by `provenance.sha256`; the same check as
  `kg_trace check`, and the item carries `changed`, `pin`, `source`, `recorded` and `current`; since 4.49.0 it judges by
  the git index, so a local edit or deletion without `git add` does not show as `pin-changed`), `evidence-due` (something it rests on is past its `reverify_every`), `review-due` (the decision itself is past its
  `reverify_every`) and `contested` (it receives a `REFUTES` and is still live). A decision with only `reverify_on`
  waits for its event and is listed apart; a decision with a cadence but no `verified_at` is listed in `unstamped`, and
  a support outside the corpus in `unresolved`, so nothing is dropped in silence. A support that was refuted or
  superseded is not a reason: inferred from the edges, it gave 1 useful warning in 10 on the corpus of the framework
  where the format was born, so the fall shows in `--decision`, where the reader sees the status of each support. `--as-of YYYY-MM-DD` sets the date; the default is today. `--format json`
  gives `kg-ssot.revisit/2` (`spec/revisit.schema.json`; `/2` since 4.40.0, for the new reason). A pin that cannot be
  checked goes to `unresolved`: `pin_malformed` (the hash is not 64 lowercase hex, or a `node_sha256` lacks the
  `kg-node` scheme), `pin_source_missing` (the pinned source no longer exists) or `pin_unchecked` (the source is a URL
  without `--with`, a moving ref, outside the root, or not a path). A pinned node that disappeared from its document
  also fires `pin-changed`, with `current` null. The pins are checked only with `--root`, and a support read from
  another repository through `--with` does not have its pin checked yet, as in `kg_trace check`. This is the approval of a controlled
  document: the decision is the testimony, and an evidence that `SUPPORTS` it pins the approved version.

```bash
kg-query --root . --open --sort attention --limit 10
kg-query --root . --decision D_RETRY_3
kg-query --root . --revisit
```

Rejected options need no new field: write each option as a node, and let the chosen decision refute or supersede the
others, with the reason in its narrative. An automatic detector of contradictions was measured for this release and
left out: it found sibling claims, not contradictions. A tension is a refutation someone records, and attention says
which one to look at first.

### Supports in another repository (4.38.0)

`--with PREFIX=FOLDER` works with `--revisit` and `--decision` too, as with `--chain` since 4.35.0: a support given by a
`provenance.source` URL (`<prefix>/<commit>/<path>#<id>`) is read at the pinned commit, from a local clone. The
prefix ends right before the commit: for GitHub it includes `/blob` (`https://github.com/acme/core/blob=../core`).
Without `/blob`, the reference read would be `blob`, which pins nothing, and the support comes out `unpinned`.

- `--revisit` judges only the decisions of the local corpus; a graph read from another repository is a support, not a
  decision to revisit. A support that does not resolve carries its reason: `no_with`, `not_found`, `not_pinned_url` (a
  source that is not a URL with a commit, such as `owner/repo@ref:path`), `unpinned` (read without a real pin: the
  commit is not in the clone, the folder is not a git repository, or the reference is a branch or tag) or
  `outside_corpus`. An unpinned support is never judged against the working tree.
- `upstream_changed` lists, apart and never as a reason to revisit, the local decisions whose support has another status,
  or is gone, at the head of the clone: the pinned commit fell behind. Inferred from the edges, a fallen support gave 1
  useful warning in 10 (4.36.0); this list says something else, that the source moved since it was read.
- `--decision` shows each external support with its status at the pinned commit, `pinned`, and, as `head_status`, at
  the head. The head is the local `HEAD` of the clone: run `git fetch` and update it before, or the list stays empty.

```bash
kg-query --root . --revisit --with https://github.com/acme/core/blob=../core
```

### The queue of an owner: `--where` (4.39.0)

`--where KEY=VALUE` keeps only the nodes where the key has the value. The key is `owner` or an `x_*` field, with a dot
for a nested key (`x_raci.responsible`); a scalar matches by its text, a list when one of its items does, and a node
without the key does not match. Repeat it to add conditions, all of which must hold. It works with `--open`, the other
filters and `--sort`, and with `--revisit`, which then judges only the decisions that match; the JSON output echoes the
conditions in `where`, and the human output says the list is filtered. With `--revisit`, every list (the decisions,
`on_event`, `unstamped`, `unresolved` and `upstream_changed`) keeps only the matching decisions. The MCP `kg_query`
tool takes the same `where`. A key outside `owner` and `x_*`, or a condition without `=`, is a broken input (rc 2).
It is not the `--where` of `kg_validate`, which shows the node each code comes from. A number in the graph matches
by its value as Python writes it (`owner: 1e3` matches `owner=1000.0`), text is compared in NFC, so the same accented
word matches however it was typed, and case and spaces count. A list of maps is not searched, and a map never matches.

It is the queue a session opens with when several sessions share one coordination graph, each with its `owner`:

```bash
kg-query --root . --open --where owner=kg-ssot --sort attention
kg-query --root . --revisit --where owner=core
```

The JSON output does not carry `owner` unless asked: `--fields owner` returns it in each node's `extra`, which is how
you count every owner's queue from one query. A page holds 50 nodes by default and up to 1000 with `--limit`; past
that, follow `next_cursor`. A node without `owner` is in nobody's queue; count it apart.

```bash
kg-query --root . --open --fields owner --format json --limit 1000
```

### How many, by field: `--group-by` (4.41.0)

`--group-by FIELD` counts the nodes the query finds, by the value of the field, instead of listing them. The field is
`file` (the graph path), `node_type`, `status`, `plane`, `layer`, `owner`, an `x_*` field (a dot for a nested key, as in
`--where`) or `meta.<key>`, a field of the `meta` of the node's graph (`meta.id`, `meta.x_study_destination`). Repeat it
to group by the combination, up to 5 fields. A missing field is `null` and forms its own group; a date comes out in ISO,
and a list or a map comes out as its JSON text, so each node falls in exactly one group and the counts add up to `total`.
Every group comes out, without pages, from the largest count to the smallest. All the filters apply first. The JSON
output is `kg-ssot.groups/2` (`spec/groups.schema.json`; `/1` until 4.41.0), and `kg-ssot.query/1` does not change. It does not combine
with `--semantic` or `--cursor`, nor with `--decision`, `--chain` or `--revisit` (rc 2). The MCP `kg_query` tool takes
the same fields in `group_by`, where `file` is the graph name in the store; groups have no pages, so an answer larger
than the server's size limit is refused with a request to narrow the filters. `true` and `1` are separate groups, as in
`--where`. A few values do fall in one group with the text that writes them: `1` and `1.0` are one group; a date and
the same date written as text are one; a list or a map and the text of its JSON are one; and `.nan` or `.inf` and the
text `nan` or `inf` are one. In the human output, a value that is not text comes out as JSON (`true`, `1`, `null`), and
a text that is valid JSON, empty, padded with spaces, holding two spaces in a row or a control character comes out in
quotes, so two different groups never print the same.

```bash
kg-query --root . --type decision --open --group-by file                  # open decisions per graph
kg-query --root . --group-by node_type --group-by status                  # the shape of the corpus
kg-query --root . --type evidence --status confirmed --group-by meta.id --format json
```

A count is a question for the reader of the contract, not for code over the YAML: the reader skips the vendor and the
fixtures, reports a graph that does not parse in `unreadable` instead of guessing it, and applies the same filters as
every other query. The in-degree of a node and the other edge counts are in "Edges as the subject" below.

### Edges as the subject: `--edges` (4.42.0)

`--edges` makes the query count and list edges instead of nodes: the internal ones (`edges`, scope `internal`) and the
external ones (`external_edges`, scope `external`), in corpus order. `--where` and `--group-by` then take the edge
fields: `edge_type`, `scope`, `file` (the graph that declares the edge), `meta.<key>` of that graph, and `from.<field>`
and `to.<field>`, where the end field is `id`, `file`, `found` (whether the end exists in the corpus), `node_type`,
`status`, `plane`, `layer`, `owner`, an `x_*` field or `provenance.<key>`. An end outside the corpus keeps its `id` and
`file` and has the node fields null. Without `--group-by`, the output is the paged list `kg-ssot.edges/1`
(`spec/edges.schema.json`); with it, `kg-ssot.groups/2` with `subject: edges`. Node filters (`--type`, `--status`,
`--text`, `--around`, `--chain` and the like) do not combine with `--edges` (rc 2): filter the edges with `--where`.
In the edge `--where`, a missing key matches `null`, as it groups under `null` (in the node `--where` a missing key
never matches). An external edge without `from` has the whole graph as its source: `from.id` is null and `from.found`
says whether that graph is in the corpus. An edge whose ends are not text is left out of the count, as in the graph
reading of the other commands.

Two counting options work with `--group-by`, for nodes and for edges:

- `--count-distinct FIELD` counts, in each group, the distinct values of the field instead of the rows; repeat it to
  count distinct combinations (a node is `to.file` plus `to.id`). A null value does not count, as in Cypher's
  `count(DISTINCT)`; a combination with any null does not count either, as in SQL's `COUNT(DISTINCT a, b)`. The count
  can then be 0, and `counted` says `distinct:<fields>`.
- `--min-count N` keeps only the groups with a count from N, like SPARQL's `HAVING`; the counts then no longer add up to
  `total`.

```bash
kg-query --root . --edges --group-by edge_type --group-by scope                     # the shape of the edges
kg-query --root . --edges --where scope=internal --group-by to.file --group-by to.id \
  --count-distinct from.id --min-count 9                                            # in-degree from 9 distinct sources
kg-query --root . --edges --where edge_type=SUPERSEDES --where from.status=confirmed \
  --where to.status=superseded --group-by scope --count-distinct to.file --count-distinct to.id
kg-query --root . --where provenance.locality=web --group-by file                  # 4.42.0: provenance in nodes too
```

Since 4.42.0 the node `--where` and `--group-by` also take `provenance.<key>`. Two-hop questions (an evidence that
constrains a decision that traces to a question) are not covered by a single query yet. Absence (a node that receives no
`SUPPORTS`) is, since 4.43.0, in the next section.

### Overdue nodes, degree, presence and text (4.43.0)

`--due` takes no date, unlike `kg_validate --due`. It lists the nodes of any type whose `verified_at` plus `reverify_every` is due by `--as-of` (default: today), the
most overdue first and, on the same date, in corpus order. Each node gains `due_on` and `days_late` (0 is due that very
day). The sum is that of `kg_validate --due`, so the two agree. What that report adds for `x_term`, `x_mirror` and
`x_doc_cycle` stays there, and so does the list of nodes that only have a `reverify_on`. A node with `reverify_every` and no
readable `verified_at` never comes due, and the `hint` says how many there are: that includes a `verified_at` with an
hour, which is not a date in the contract. A cadence outside the form never comes due either, in both readers. On a graph
that already fails the contract, the two lists can differ: a repeated id comes out once here, the first node, and a
numeric id does not come out here, while `kg_validate --due` lists every line. `--due` is a filter: it combines with
the others and with `--group-by`, but not with `--sort impact`, `--sort attention` or `--semantic`, which ask for another
order (rc 2). The JSON output is `kg-ssot.query/2`, the `/1` plus those fields; every other query stays in `/1`.

The `--where` of nodes has these forms, and every condition must hold:

| Form | Matches |
|---|---|
| `KEY=VALUE` | The text of the value: `x_n=12` matches the number 12, `x_b=true` the boolean. A list matches when one of its items does. A missing key does not match |
| `KEY^=VALUE` | Text that starts with the value |
| `KEY*=VALUE` | Text that contains the value |
| `KEY>N`, `KEY>=N`, `KEY<N`, `KEY<=N` | A number compared with N (4.68.0); text, booleans and `null` do not match |
| `degree.in=N`, `degree.out=N`, `degree.total=N` | The count of the node's internal edges, a whole number (also with `>`, `>=`, `<`, `<=`) |
| `degree.in.TYPE=N` (also `out` and `total`) | The same count, for one edge type |
| `label.length>N` (and the other comparisons) | The length of the label, in code points (4.68.0) |

The key is `owner`, `trace`, `impact`, `confidence`, `label.length`, an `x_*` field (a dot for a nested key), `provenance.<key>` or a degree; `label^=` is refused (rc 2),
since `--text` and `--id-prefix` answer that. The `--where` of `--edges` takes `^=` and `*=` on the edge fields, as
`from.id^=D_`, and there the degree does not exist. A key that still ends in `^ * $ ! < > ~ |` after the operator is read
is refused (rc 2), for nodes and edges: `x_n!=12` is not "different from", and there is no such operator.

- **Text operators.** Case-sensitive, both sides in NFC. Only text matches: `null`, a missing key, a number, a boolean and
  `.nan` never do, as with Cypher's `STARTS WITH` and `CONTAINS`. A date is read as the text that writes it, as in a
  `.kg.json`, so `x_when^=2026-11` matches. In a list, one text item is enough, which is the
  rule of `=` here (in Cypher a list gives null). An empty value matches any text and nothing else. The key ends at the
  first `=`, and after it the value is literal: `x_f^=a=b` looks for `a=b`, and `owner=^a` looks for `^a`.
- **Degree.** It counts the internal edges of the node's own graph, line by line: a repeated edge counts again, a loop
  counts in `in` and in `out`, and so twice in `total`, and an edge whose other end is missing counts for the end that
  exists. An external edge does not count, and neither does an edge that comes from another graph. It is not the degree of
  the attention formula, which follows the radar and counts other things. If a graph repeats an id, its lines add up in the
  first node, the only one the query keeps. The value is a whole number with `=`: `degree.in=x`, `degree.in=01` and
  `degree.in^=1` are refused (rc 2). An edge type that no internal edge of the corpus has counts 0, and the `hint` says
  so, because the zero of a typo must not pass for "there is none". The same holds for `--group-by` and `--count-distinct`.
  In `--revisit`, whose output has no `hint`, such a type is refused (rc 2). Every answer with the degree says in its `hint` that an edge from another graph does not count. So `degree.in.SUPPORTS=0` means no internal
  `SUPPORTS` edge in the node's own graph, and no more than that: a `SUPPORTS` from another graph is not counted, and
  `--edges --where edge_type=SUPPORTS --where scope=external` lists those to complete the answer.
- **Presence.** `--has FIELD` and `--missing FIELD` take any field of the node, with a dot for a nested key, up to 10 of
  each. A missing field and `null` are the same: they lack it. Empty text, `0`, `false`, an empty list and an empty map
  have a value, as with Cypher's `IS NOT NULL`. The path does not go into a list. The same field in both is refused (rc 2),
  and so is any path that starts with `degree`, since the degree is derived and is not a field of the node. A path that no
  node of the corpus has with a value gets a `hint`, because `--has trce` would answer 0 and `--missing trce` the whole
  corpus.
- **Which queries.** `--due`, `--has` and `--missing` filter the node queries: with `--edges`, `--decision`, `--chain` or
  `--revisit` they are rc 2. `--where` with a degree or an operator also works in `--revisit`.
- **Grouping by text.** `--group-by` also takes `label` and `narrative`, with the whole text, and `true` and `1` stay in
  separate groups. With `--min-count 2`, they find the nodes with the same text. The group joins text in NFC and in NFD
  under one NFC key, and the node itself stays as it is. A node without the field falls in the `null` group, as in any
  `--group-by`: `--has narrative` leaves it out.
- **Group-by fields, for nodes.** `file`, `node_type`, `status`, `plane`, `layer`, `owner`, `label`, `narrative`, an `x_*`
  field, `provenance.<key>`, `meta.<key>`, and `degree.in`, `degree.out` and `degree.total`, with an optional edge type.

```bash
kg-query --root . --due --type evidence --where owner=ana                      # what is overdue, on one owner's plate
kg-query --root . --due --as-of 2027-01-01 --group-by file                     # what will be overdue, per graph
kg-query --root . --type decision --status done --where degree.in.SUPPORTS=0   # finished decisions with no internal SUPPORTS edge in their own graph
kg-query --root . --group-by degree.total                                      # the histogram of the degree
kg-query --root . --type evidence --missing trace --has provenance.source      # evidence with a source and no trace
kg-query --root . --group-by label --min-count 2                               # nodes with the same label
kg-query --root . --edges --where from.id^=D_ --group-by edge_type             # what leaves the decisions, by a prefix
```

The MCP `kg_query` tool takes the same forms in `where` and `group_by`, plus `due`, `as_of`, `has` and `missing`, with the
same refusals in the same words.

### Recipes, lists of ids, numbers and the short form (4.68.0)

Six sessions were asked which questions they put to their graphs. Of 30 questions, 17 already had an answer in
`kg_query`, but behind a command nobody found. Those commands are now **named recipes**, in the data table
`spec/kg-query-recipes.json` (`kg-ssot.query-recipes/1`), which travels with the release. A recipe expands to options
that already exist; it has no query logic of its own.

```bash
kg-query --recipe list                                       # every recipe, with the question it answers
kg-query --root . --recipe my-open-queue OWNER=core          # the five open nodes of an owner, by attention, one line each
kg-query --root . --recipe edges-into-decision ID=D_RELEASE  # what supports, constrains or refutes a decision
kg-query --root . --recipe long-labels                       # the labels longer than the contract recommends (280)
kg-query --recipe changed-since FROM=HEAD~5                  # prints the kg_diff command; it does not run it
```

Each recipe has a name, the question, the tool (`kg_query` or `kg_diff`), the argv with `{PARAM}` slots, and the
parameters, each with a description and, when it has one, a default. `--recipe NAME PARAM=VALUE ...` fills the slots and
reads the result like any other command line, and whatever comes after it also counts: an option that repeats
(`--where`, `--edge-type`, `--id`, `--has`, `--missing`, `--fields`, `--group-by`) adds to the recipe's, and an option
that takes a single value (`--root`, `--format`, `--limit`, `--direction`, `--sort`) replaces it. A missing parameter, one the recipe does not have, or a recipe that does not exist is rc 2. A
`kg_diff` recipe prints the `kg_diff.py` command and exits with rc 0. The MCP `kg_query` tool takes `recipe: {name,
params}`, expanded by the same parser and under the same rule: a list given beside it (`where`, `edge_types`, `ids`, `has`,
`missing`) adds to the recipe's, without repeating an item, and a single value replaces it; `name: list` lists the
recipes.

**Two trigger fields, two recipes (4.69).** `parked-triggers` reads only `x_park_trigger`, and `dissect-triggers` reads
`x_dissect_trigger`, the field a dissected node carries. They are separate because `--has` repeated means AND: one
recipe with both fields would find only a node that has both. There are 19 recipes.

**The edge type is checked (4.68.0).** `--edge-type` takes a type of the contract (the `edge_type` enum, internal and
external) or one that the edges of the corpus use, in `--around`, `--chain` and `--edges`; `--where edge_type=VALUE` of
`--edges` is checked the same way. `A,B` is the same as repeating the option. Lower case (`supports`) is read as the
type, with a warning on stderr. An unknown type was rc 0 with only the center node; now it is rc 2, with the value and
the list of valid types. Where no edge is walked (a node query without `--around`, `--decision`, `--revisit`), the
option is refused (rc 2), instead of being ignored.

**Lists of ids.** `--ids-file FILE` keeps only the ids of the file and `--exclude-ids-file FILE` leaves them out: one id
per line, a line that starts with `#` is a comment, and a `#` after a space starts a comment at the end of the line.
Both repeat and add to `--id`. With `--edges`, `--ids-file` keeps the edges whose two ends are in the list, and
`--exclude-ids-file` drops the edges with either end in it. An `--ids-file` with no id is rc 2: an empty list must not
pass for "all".

**Numbers and the core fields.** `--where` compares numbers with `>`, `>=`, `<` and `<=`, and only numbers match
(text, booleans and `null` do not). The keys now include `trace` (text: `=`, `^=` and `*=`), `impact`, `confidence`,
and `label.length`, the length of the label in code points, the same count as the contract's `maxLength`. So
`--where label.length>280` counts what `kg_validate` reports as `form.range.node.label`, `--where impact>=4` the
high-impact nodes, and `--where trace^=_material/` the nodes that cite material under a root outside the repository.
`impact`, `confidence` and `label.length` are numbers with `=` too: the value must be a finite number and the comparison
is numeric (`impact=4.0` matches 4, `confidence=.9` matches 0.9); text, `^=` and `*=` are rc 2, and so is an operator
written backwards, such as `impact=>4`, with a message that names the right one (`impact>=4`). The degree takes the
comparisons too (`degree.in>=2`).

**The short form.** `--format brief` prints one line per result and nothing else: the id and the `--fields` as
`KEY=VALUE` for nodes, `FROM -TYPE-> TO` for edges, the count and the key for groups. It keeps to `--limit`, and a last
line, `… N more`, says how many were left out. A `hint` goes to stderr. `--chain`, `--decision` and `--revisit` do not
take it (rc 2).

```text
$ kg-query --root . --open --fields owner --format brief --limit 2
D_RELEASE_TRAIN  owner=core
Q_RETRY_BUDGET  owner=core
… 5 more
```

## `kg_diff.py`: diff by id between revisions

Compares two graphs, or every graph that changed between two git revisions, aligning nodes by id and edges by their
ends and type. Whatever exists on only one side was added or removed, and whatever exists on both sides comes out with
each field that changed, before and after. Node order in the file does not count; an id change is a removal plus an
addition; a list inside a node is compared as a whole; an edge that changes type with the same ends comes out as an
`edge_type` change. The revision is read with `git show`, with no checkout. It is not a patch: the diff informs, it
does not apply.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_diff.py notice.kg.yaml erratum.kg.yaml
python3 -I -B vendor/kg-ssot/tools/kg_diff.py HEAD~1:docs/x.kg.yaml HEAD:docs/x.kg.yaml
python3 -I -B vendor/kg-ssot/tools/kg_diff.py --from origin/main --ignore verified_at      # everything that changed on the branch
```

Real output, between two suite cases:

```text
valid-node-touched-only-as-target.kg.yaml (modified)
  ~ meta.id: valid-chain → valid-node-touched-only-as-target
  + C_ALVO  Nó sintético C_ALVO.
  - C_B  Nó sintético C_B.
  + edge EV_A -SUPPORTS-> C_ALVO
  - edge C_B -SUPPORTS-> EV_A
· 1 graph(s): 1 modified, 0 added, 0 removed, 0 unreadable; nodes +1 -1 ~0; edges +1 -1 ~0
```

A field that leaves one path and enters another with the same value, in a node, an edge, or the meta, shows up as a
rename (`x_location → x_storage (renamed)`) when the value is not trivial and is unique on both sides. In the JSON,
both entries stay, each with the value at its own path, linked by `renamed_to` and `renamed_from`; the human text and
the per-field summary show a single line. With `--from` and no paths, the vendor and the fixtures stay out (also a
`fixtures/` folder at the root, and, since 4.20.0, any folder with the `.kg-ssot-version` stamp on either side), as in
`kg_query`: a vendor update changes the suite fixtures by the hundreds.
`--exclude` and `--no-default-excludes` work the same way. The meta comes out together with the other root keys,
values are compared in the contract's JSON form, a renamed file comes out as a removal plus an addition, and without
`--to` (or with `--to WORKTREE`, since 4.20.0) the working tree is the after side, and the new graphs not yet added to
git come in too. `WORKTREE:PATH` reads the working-tree file, from the repository root like `REV:PATH` and never
outside it (git's `./` and `../`, relative to the current directory, do not apply), to review an edit before the
commit
(`HEAD:docs/x.kg.yaml WORKTREE:docs/x.kg.yaml`); a branch named `WORKTREE` is read as `refs/heads/WORKTREE`. A
side that cannot be read (not UTF-8, or does not parse) shows up in `unreadable` and counts as a difference; a
revision that starts with `-` is broken input. In an argument, a path that exists on disk wins over a `REV:PATH` read.

`--ignore FIELD` (repeatable) removes a field from the comparison, together with everything below it (`provenance`
removes all three; in the meta, `meta.date`): a `verified_at` that a generator restamps on every run hides the signal,
and the summary counts nodes per changed field to show it. `--format json` gives `kg-ssot.diff/1`
(`spec/diff.schema.json`). rc 0 with no difference, 1 with a difference, 2 on broken input.

## `kg_vocab.py`: the domain vocabulary

Reads the terms of the `x_term` profile (chapter 3) from a corpus, with `--root` or the files, and does four things:
lists them, resolves a text or a code to its term, exports them, and checks the codes written in prose against them.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py terms --root . --as-of 2027-05-01      # terms, synonyms, what is due
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lookup "codigo de barras" --root .     # the term behind a text
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lookup "cod barras" --case "edital 12" --root .
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lookup "desp." --when tipo_doc=despacho --when issuer=conselho --root .
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py export --to skos --root . > vocab.ttl
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py export --to ossie --root . > vocab.ossie.json
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lookup rodada:O1 --root .              # a code, qualified by scheme
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lint --root . --baseline .kg-ssot/vocab-lint.json --external soc2='CC[0-9]+'
```

- **`lookup` compares without case, accents, or repeated spaces.** It matches the preferred term or a synonym. A
  synonym scoped to a case only matches with `--case` set to that case. A conditional synonym (contract v4.27) only
  matches when every condition of its `when` holds in the context given by `--when field=value` (repeatable, one value
  per field, compared exactly); without the context, or with a `when` that cannot be read, it does not match, and the
  JSON output carries the context as `when`. A retired synonym still matches, marked as
  retired, and a superseded term comes with the terms that replace it. rc 1 when nothing matches.
- **`terms` shows when each synonym is due** (`verified_at` plus `reverify_every`, on the `--as-of` date, today by
  default). A retired synonym is never due.
- **`export --to skos`** writes Turtle in SKOS-XL with the ISO 25964 names (iso-thes). The concept gets
  `skos:prefLabel`, plus `skos:altLabel` and `skos:hiddenLabel` for the current domain synonyms, so a plain SKOS reader
  sees them. Each label becomes an `skosxl:Label` with its literal form and its provenance (`dc:source`, `kg:locator`,
  `kg:sourceVersion`, `kg:verifiedAt`, `kg:reverifyEvery`). A case-scoped synonym is linked by `kg:caseLabel`, with
  `kg:scope` and `kg:case`, and not by `skosxl:altLabel`, which would imply an `skos:altLabel` valid for the whole
  concept. A conditional synonym goes, for the same reason, by `kg:conditionLabel`, with `kg:scope "condition"` and
  one `kg:when [ kg:field ... ; kg:equals ... ]` per condition. A scope that cannot be read counts as a case that never matches. A retired one goes as `isothes:status "retired"`
  and an `skos:historyNote`. A synonym that repeats a literal already said in the concept goes by `kg:repeatedLabel`, so the concept
  never has the same label twice. A superseded term gets `dct:isReplacedBy`. The concept IRI is `<base><meta.id>#<id>`, the
  same one `kg_prov_export.py` gives the node (`--base`, `urn:kg-ssot:graph:` by default); without `meta.id`, the
  relative path given, or the file name, never an absolute path.
- **`export --to ossie`** writes one item per live term for [Apache Ossie](https://github.com/open-semantic-interchange/OSI):
  `name` (the preferred term), `description`, `ai_context.synonyms` (the current domain synonyms; a case-scoped or
  conditional one stays out, because Ossie synonyms carry no context), and a
  `custom_extensions` entry from `KG_SSOT` with the provenance of each synonym, because Ossie has no field for it. You
  merge each item into the entity of your semantic model (dataset, field, or metric) by name.
- **The scheme and the code (4.23, contract v4.14).** `terms` gives each term its effective `scheme` (the declared
  `x_term.scheme`, or the graph) and `scheme_declared`. `lookup` also matches a `notation`, exactly (a code is a code:
  `o1` is not `O1`), alone or qualified as `scheme:notation`. `export --to skos` writes `skos:inScheme` for each concept
  and each scheme once as an `skos:ConceptScheme`.
- **`lint` checks the codes in prose against the vocabulary.** It reads the label and the narrative of every node, finds
  the codes by a regex (`--pattern`; the default takes one to three capitals and one to three digits, like `A7`, `O1`,
  `S14`, and `r` with digits, like `r16`; it does not take `RULE 87`, `SAC-234`, or node ids, which have their own
  mechanisms), and reports:
  - `vocab.notation-duplicate`: the same notation in two live terms of the same scheme, across the corpus;
  - `vocab.code-unresolved`: a code that is the notation of no live term (a `scheme:code` looks only in that scheme);
  - `vocab.code-ambiguous`: a code without a scheme that is a notation in two or more schemes of the graph's own, or,
    with none of its own, in two or more schemes of the corpus. Write `scheme:code`.

  A code resolves in this order: a term of the graph itself, then an outside system, then the corpus. The scheme of a
  `scheme:code` is a slug right before the code, on a word border (`my_sa:T7` and `urn:kg:E5` are not qualified). A
  declared scheme and a graph's own scheme (its `meta.id`) share one namespace, here, in the SKOS export, and in both
  readers. The rules for a duplicate are the reader's, and a term's own code resolves in its own label.

  `--external soc2='CC[0-9]+'` (repeatable) declares the codes of an outside system (SOC 2, CVE, ISO) that resolve
  without a term. A regex that matches the empty text is refused. The ratchet is the gate's: `--baseline <file> --update` writes the findings of today, and from then on
  `--baseline <file>` fails only on a finding that is new or above the count in the base, so the codes that already
  exist do not block and the new ones are born with a name; a base written with another `--pattern` is refused. An
  occurrence the base already had in the other state of the same code (no term ↔ ambiguous, same file and code) comes
  out as `reclassified` and does not fail: naming the first term of a colliding code changes the state of the old
  mentions, and whoever names it does not pay for them. rc 1 with a failing finding or a graph that does not read,
  2 on broken input.
- With `--format json`, `terms`, `lookup`, and `lint` use the `kg-ssot.vocab/1` format (`spec/vocab.schema.json`). The tool does
  not judge: an `x_term` outside the profile is read as far as it can be, and the SHOULD flags the rest.

## `kg_criterion.py`: the pre-registered criterion (4.21.0)

The reader already warns, between nodes of the same graph, about a criterion that is not there, a cited `sha256` that
is not the one of the version, and a result measured after seeing the data (chapter 3, `x_criterion` and
`x_measured_under`). It computes no hash and reads no corpus, so that a JavaScript reader stays free of crypto. This
tool does the rest, from the repository root:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_criterion.py digest --text "Passes with 9 of 10 replicas."
python3 -I -B vendor/kg-ssot/tools/kg_criterion.py digest --ref criteria/a7.tsv                  # the whole file
python3 -I -B vendor/kg-ssot/tools/kg_criterion.py digest --ref data/judge-verdicts.json#CU1      # one list item
python3 -I -B vendor/kg-ssot/tools/kg_criterion.py check --root .
```

- **`digest`** prints the `sha256` to write in `x_criterion`. The forms:
  - `text`: UTF-8, with CRLF and a lone CR turned into LF, and without the space (U+0020) at the end of each line. A
    tab stays.
  - `ref` without a fragment: the bytes of the file with CRLF turned into LF, and nothing else. A TSV keeps its empty
    columns, with a tab at the end of the line.
  - `ref` with a fragment: the item in the canonical JCS form ([RFC 8785](https://www.rfc-editor.org/rfc/rfc8785)),
    from a `.json`, `.yaml`, or `.yml` file. The fragment is a JSON Pointer (`#/criteria/0`) or the `id` of a list
    item (`#CU1`), unique in the file.
- **`check`** checks every `x_criterion` with exactly one of `ref` and `text` against it:
  - `integrity.criterion-digest` when the `sha256` does not match;
  - `integrity.criterion-ref-unreadable` when the file, the fragment, or a value does not read: a JSON NaN, an integer
    beyond ±(2^53−1), a repeated key, a YAML map key that is not text, or a path that is not a regular file or is
    larger than 64 MiB;
  - `integrity.criterion-malformed` when the version cannot be checked: the `sha256` is not text (a hash of digits
    alone, without quotes, reads as a number), or there is not exactly one of `ref` and `text`, in text. An
    `x_measured_under` that is not a map with a list of citation maps, and a citation of another graph whose `sha256`
    is not text (even when that graph was not given), come out the same way. Since 4.21.1; before, the check skipped
    them.
- **Citations of another graph.** `check` also follows each `<path>#<id>` citation in an `x_measured_under`, with the
  same rule as the reader: `integrity.criterion-unknown`, `integrity.criterion-sha-mismatch`,
  `integrity.measured-post-hoc`, and `integrity.measured-order-unknown`.
- **What it reads.** With `--root` alone, `check` reads the graphs git tracks under it, without the vendor. With files,
  it reads only those, each by its path relative to `--root` (the current folder without it), which is also where each
  `ref` starts, so `g/a.kg.yaml#C1` finds the file however it was typed; a citation of a graph that was not given is
  counted as unchecked, not as a finding, and a given `--exclude` applies to the files too.
- **Paths.** A `ref` cannot leave the root. The last `#` splits the path from the fragment, and an empty fragment
  (`a.json#`) is the whole document. A `.yaml` file needs a map at its root. A byte-order mark at the start of
  `--text-file` is not part of the text.
- **Output and rc.** `--format json` gives `kg-ssot.criterion/1` (`spec/criterion.schema.json`). rc 0 with no
  finding, 1 with a finding or a graph that does not read, and 2 on broken input.
- **What it does not check.** `check` checks that each version matches its text today, not its history: editing a
  criterion in place and writing the new `sha256` passes, and only a result that cites the old `sha256` shows it. Review
  a changed `x_criterion.sha256` in `kg_diff` (it shows as a changed field of the node): a new rule is an amendment, a
  new node with `amends`.
- **In CI.** The reader does not hash, so a criterion edited in place without a new `sha256` is caught only here: if
  your graphs use `x_criterion`, add `python3 -I -B vendor/kg-ssot/tools/kg_criterion.py check --root .` next to the
  gate.

## `kg_audit.py`: the audit package by question (4.22.0)

An auditor asks for the package by question: the answer, the claims, the dated evidence, the gap, and the owner, in a
spreadsheet. The graph already holds all of it; this tool lays it out, one row per questionnaire item, in CSV, XLSX, or
JSON. It does not judge the form (that is `kg_validate.py`), but it does not read a graph outside it either, and it
writes nothing to the graph.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_audit.py --root . --questionnaire "Q-2026" --as-of 2026-10-23
python3 -I -B vendor/kg-ssot/tools/kg_audit.py --root . --format xlsx --output package.xlsx
python3 -I -B vendor/kg-ssot/tools/kg_audit.py --root . --format csv --view evidence > evidence.csv
```

- **The item** is the pair (questionnaire, number) that `x_questionnaire` names (`name` and `questions`). Who comes in:
  - the question: the `question` node with the profile;
  - the answer: a node (not `question`) with the profile for the item, and a node without the profile tied to the
    question by `DEPENDS_ON`, in either direction (both live in real graphs; the answer comes out once). A node with
    the profile has already said which item it answers, so an edge never pulls it into another item;
  - the evidence: a node with `SUPPORTS` to an answer, or with `SUPPORTS` or `TRACES_TO` to the question, to an evidence
    request, or to an evidence requirement of the item, local or from another graph (`external_edges`); a question, a
    request, or a requirement is never evidence;
  - the contradiction: a node with `REFUTES` to the answer or the question. Only a live answer brings evidence and
    contradictions: one that is `superseded` or `refuted` (a refutation already reconciled) neither closes nor opens a
    gap of the item;
  - the evidence request (`role: evidence_request`) and the evidence requirement (`role: evidence_requirement`, "what
    evidence this item requires", in its own column): never taken for a question or an answer. Each piece of evidence
    says which request it came from (the request it points to by `SUPPORTS` or `TRACES_TO`). An item that only a
    request or a requirement cites comes out too, with the gaps of what is missing.
- **The gaps** are computed, never written by hand:
  - `no-answer`: no live answer (an answer that is `refuted` or `superseded` is listed, with its status, but does not
    count);
  - `contradicted`: a `REFUTES` from a node that is neither `refuted` nor `superseded`;
  - `no-confirmed-evidence`: no evidence with `status: confirmed` (evidence that is not confirmed is listed, but does
    not close a gap);
  - `evidence-unstamped`: confirmed evidence without a `verified_at` (a `verified_at` that is not a date fails the MUST,
    so it stops the package before it gets here);
  - `evidence-cadence-invalid`: confirmed evidence whose `reverify_every` is not a duration, so it would never be due;
  - `evidence-due`: confirmed evidence whose `verified_at` plus `reverify_every` falls on or before `--as-of` (today by
    default);
  - `verdict-open`: no live verdict, or one other than `meets` and `not_applicable`.
- **Nothing drops in silence.** A node whose `x_questionnaire` lacks `name` or a `questions` list that is not empty, a node whose `role`
  is outside the enum, and a number in `questions` that is not text (`questions: [7]` without quotes) do not come in:
  they come out in `skipped`, in the package itself (the Skipped sheet of the XLSX, `--view skipped` in CSV, the JSON),
  on standard error, and in the human listing, and `--fail-on-gap` gives rc 1 with them.
- **Your own columns.** `--column <key>` adds a key of the answer node (an `x_` key of yours, such as a list of
  remediation cards) as one more column. A list becomes items separated by `; `.
- **The formats.**
  - `csv`: the questions (one row per item) or, with `--view evidence`, the evidence (one row per item and piece of
    evidence, with the problems of its stamp), or, with `--view skipped`, what was skipped, in UTF-8 with a byte-order mark so that Excel reads it. A cell that starts
    with `=`, `+`, `-`, `@`, a tab, or a carriage return gets a leading apostrophe, so it never runs as a formula (the
    OWASP rule for CSV injection).
  - `xlsx`: the three sheets (questions, evidence, skipped) in one workbook, written with the standard library only, every value as text, the header
    frozen, and a cell cut at Excel's limit of 32,767 UTF-16 units. The same package gives the same bytes.
  - `json`: `kg-ssot.audit/1` (`spec/audit.schema.json`), with everything nested.
  - `human`: a short listing for the terminal.
- **It fails closed on a graph outside the contract.** Before it builds the package, it checks the graphs the package
  reads against the MUST of the current contract with the reference reader (`kg_validate.py`): the graphs with a node
  that carries `x_questionnaire` (within `--questionnaire`, when given), the graphs of the answers that `DEPENDS_ON`
  pulls, and the graphs that declare an edge, local or in `external_edges`, touching one of those nodes. A graph with no
  relation to the package does not block it, even with MUST debt that the adopter tolerates by baseline. An external end
  is checked against the graphs loaded: one that points to a missing node in a loaded graph fails, and one that points
  outside what was loaded, such as the vendor or a fixture that `--root` leaves out, is not checked. A graph that parses but fails the MUST is broken input: rc 2, no package on the output, and one line per graph
  on standard error, with its codes (`BROKEN INPUT  <file> does not pass the contract MUST (form.enum.edge.edge_type)
  ...`). Without this, an edge whose `edge_type` is outside the enum (`ANSWERS`, or a truncated `SUPPORT`) would make the
  evidence vanish and show a false `no-confirmed-evidence` with rc 0. Fix the graph with `kg_validate.py <file>`, which
  lists each occurrence, and run the package again.
- **Output and rc.** rc 0 when it exported, 1 when a graph does not read (the package would be incomplete in silence)
  or, with `--fail-on-gap`, when an item has a gap or something was skipped, and 2 on broken input, which includes a
  graph that fails the MUST. `xlsx` needs `--output`. Give the corpus with
  `--root`: an edge to another graph resolves by its path from the root.

### A profile as a spreadsheet: `--view profile` (4.72.0)

Some tables live better in the graph than in a spreadsheet, such as a price table. Each billed item is a node with an
`x_` profile, and `--view profile --profile <key>` lays the profile out as a spreadsheet. The spreadsheet comes from
the graph, so it never drifts from it. Any `x_` key works. For a price table, the contract has the canonical profile
`x_price_item` since v4.35 ([chapter 4](04-contract.md#the-price-table-item-contract-v435-release-4730)): it judges only the price, as
decimal text in quotes, and the ISO 4217 currency, and the other keys are yours:

```yaml
  - id: PRICE_QUERY
    node_type: claim
    plane: DEV
    status: open
    impact: 2
    confidence: 0.9
    label: "Query, per answered query."
    x_price_item:
      category: usage
      unit_text: per_query
      tiers: [{up_to: 1000, unit_amount: "0.10"}, {up_to: null, unit_amount: "0.05"}]
      valid: {from: "2026-01-01", to: null}
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_audit.py --root . --view profile --profile x_price_item --format csv --group-by category
python3 -I -B vendor/kg-ssot/tools/kg_audit.py --root . --view profile --profile x_price_item --format xlsx --output prices.xlsx
```

With a second item (`PRICE_SEAT`, category `license`), the CSV is:

```text
Graph,Node,Label,Status,Type,category,unit_text,tiers,valid.from,valid.to
prices.kg.yaml,PRICE_SEAT,"Seat, per user and month.",open,claim,license,per_seat_month,"{""unit_amount"": ""20"", ""up_to"": null}",2026-01-01,2026-12-31
prices.kg.yaml,PRICE_QUERY,"Query, per answered query.",open,claim,usage,per_query,"{""unit_amount"": ""0.10"", ""up_to"": 1000}; {""unit_amount"": ""0.05"", ""up_to"": null}",2026-01-01,
```

- **One row per node** that has the profile as a map. A node without the key, or with the key as text or a list, stays
  out.
- **The columns.** Graph, Node, Label, Status and Type are fixed. Then comes one column per key of the profile, in the
  order of first appearance. A nested map is flattened by dot (`valid.from`), and a list becomes text, with items
  separated by `; `.
- **The formats.** `xlsx` has one sheet per source graph and a comparison sheet last. The graph sheet takes the file
  name without `.kg.yaml`, with the characters Excel refuses replaced, cut at 31 characters, and with a suffix when
  two names clash. A leading or trailing apostrophe is dropped, and `History`, a name Excel reserves, gets a `_`. The
  comparison sheet is ordered by `--group-by <field>` and named `By <field>`, or named `All` without it. Numbers sort
  by value, text in natural order, and a node without the field comes last. Since 4.74.0, in `xlsx` a cell is numeric
  when its value is text that matches the contract's decimal (`"340.00"`, `"-5"`), with the text's own decimal places
  as the cell format (`0.00` for `"340.00"`, `0.000` for `"0.105"`), so the sheet sums. Anything else stays text: a
  YAML number (`340.00` without quotes, already read as `340.0`), `"1,5"`, `"1e3"`, text with a leading zero in the integer part (`"007"`, `"00123"`, a code that would lose its zeros), a decimal with more than 15
  significant digits (what Excel keeps) or more than 30 decimal places (what Excel's number format shows), and a list
  such as `tiers`, which is one text cell. `csv` carries the comparison sheet, with a formula neutralized by an
  apostrophe, as in the package. `json` has its own schema, `kg-ssot.audit-profile/1`
  (`spec/audit-profile.schema.json`). `human` also works. The same graphs give the same bytes.
- **It fails closed and refuses what makes no sense.** A graph that mentions the profile key and fails the MUST gives
  rc 2, as in the package, even when the failure drops the node itself (a duplicated id). Two keys that fall in the
  same column, such as a literal `"a.b"` next to a nested `a: {b: …}`, give rc 2 instead of losing one of them.
  `--questionnaire`, `--column`, `--as-of` and `--fail-on-gap` give rc 2 with `--view profile`. So do `--profile` or
  `--group-by` without `--view profile`, and a `--group-by` that is not a column of the profile. A graph that cannot be
  read gives a partial sheet, rc 1, and an `UNREADABLE` line on stderr.

## `kg_trace.py`: the trace that does not resolve (4.25.0)

A node's `trace:` says where its "why" lives. The reader checks that it is there, never that it still points to
something: the reader does not touch the disk, so it runs anywhere, in JavaScript too. A `trace:` that points to a
moved or renamed file passes the gate and misleads whoever goes back to it. This tool checks the anchor from the
repository root, as `kg_criterion.py` checks a `sha256`.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root .
python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root . --external-root memory/ --format json
```

- **What it reads.** The `.kg.yaml` and `.kg.json` files that git tracks under the root, outside the vendor,
  `docs/materials/`, and the fixture folders (`fixture/`, `fixtures/`, `__fixtures__/`, `testdata/`, `__snapshots__/`,
  at any depth). `--exclude` adds patterns, and `--no-default-excludes` drops the defaults. A trace that is not text
  is counted as `not_text`; a node with a repeated or non-text id, which the gate already fails on MUST, is not read
  here. If your graphs anchor in a folder outside the repository (a session's memory), the check stays red until you
  declare it with `--external-root`. With no graph read, it says so.
- **What is judged.** The text of the trace up to its first `:`, `#`, or `?` (`file:line`, `file#section`, a query),
  without the quotes and `<>` around it and without the `kg-node://` prefix of the contract's scheme (since 4.54.0), and
  only when it looks like a path of the repository. A target that resolves only after normalizing (`docs//x`,
  `docs/./x`) is not read. Not judged, and counted apart, never in silence:
  - `absolute`: an absolute path or a URL (another machine or network);
  - `external_root`: a prefix you declare with `--external-root` (a folder that lives outside the repository);
  - `not_path`: a character outside `[A-Za-z0-9_./-]` (a command, prose), a name without a slash (a loose word, a
    config key), or a first segment with a dot that does not start with one (a hostname, `support.example.com/...`).

  A name without a slash comes in only when it is a file tracked at the repository root with the exact name
  (`ARCHITECTURE.md`), and no file of the same name sits next to the graph or in its parent folder. `./x` and `x` are the
  same target.
- **Where it resolves.** At the repository root, in the graph's folder, or in the graph's parent folder (only when the
  graph is not at the root). A target that leaves the root (`../sibling/x`) does not resolve: the CI clone does not
  have it.
- **Output and rc.** Each target that does not resolve is `integrity.trace-target-missing`. `--format json` gives
  `kg-ssot.trace/1` (`spec/trace.schema.json`). Since 4.25.1 it also lists `resolved_targets`: for each trace that
  resolves, the file and the node id, the judged target, the `path` of what the check saw exist, relative to the root
  and with links followed (so a link followed by `..` cannot point to another file), and its `kind`, `file` or `dir`,
  which is what a read index needs. When the trace goes through a link, `path` is the real destination, not the text (on Windows the system resolves
  `..` on the text before the link, so `link/../x` is judged as `x`); a
  trace that lands on the root itself is the directory `.`; `path` never ends in a slash, not even for a directory
  (`kind` says it is one); and `path` keeps the case that the file system returns. The field is additive, and the output of
  4.25.0 stays valid. rc 0 when every judged trace resolves, 1 with a missing target or a
  graph that does not read, 2 on broken input, and 3 when no graph was read (since 4.27: an empty corpus is not "every
  trace resolves" for a CI that reads only the rc). These rules come from an adopter's resolver measured on thousands of
  traces; each cut was paid for by a false positive.

### The JSON locator (4.35.0)

When a node points into a JSON file, its `provenance.locator` can be a JSON Pointer in fragment form (`#/color/brand/primary`,
RFC 6901), and `kg_trace check` follows it inside the file, so a token or a key that disappears from the JSON is caught,
not only the file.

- **What is judged.** A `provenance.locator` that is `#` or starts with `#/`, against a `.json` file of the repository:
  the path of `provenance.source` when it is a path of the repository, otherwise the path of `trace:`. A source path
  that no longer exists is `integrity.trace-locator-missing` itself: the locator is never judged in another file. For
  the source, a bare file name with an extension (`tokens.json`) is a path, since a source is not prose; a source that
  leaves the repository root (`../x.json`) is counted as `outside_root`, not judged. The fragment loses
  its percent-encoding, then `~1` becomes `/` and `~0` becomes `~`; an object is followed by key and a list by a decimal
  index with no leading zero.
- **Not judged, counted:** a locator that is not a pointer (`not_pointer`), a source given by URL or absolute path
  (`absolute`), and a pointer with no `.json` file of the repository to read (`no_json_file`).
- **Output and rc.** A pointer that does not resolve is `integrity.trace-locator-missing`, and a JSON file that does not
  read is `integrity.trace-locator-unreadable`; both give rc 1. The JSON output gains `locators`, additive and outside
  `required`, so the output of 4.25 stays valid. Write the path in `trace:` too: that is what says the file itself is gone.

### The locator by scheme, and the hash of the source (4.37.0)

When a node declares `provenance.scheme` or `provenance.sha256` (contract v4.17), `kg_trace check` opens the source and
checks them.

- **The source.** The file of the repository that `provenance.source` names, or, with `--with PREFIX=FOLDER`, the file
  that a URL names at the commit of the URL (`<prefix>/<commit>/<path>`), read from a local clone of the other
  repository with `git show`. The folder must be the root of a git clone, and the reference in the URL must be a
  commit name: a commit that the clone does not have, or a folder that is not the root of a clone, is
  `missing_source`, and a branch or tag name (`main`, `HEAD`) is `unpinned`, since it moves. A pinned source is never
  checked against another version. A URL with no `--with` that matches is counted as `absolute`.
- **The hash.** `provenance.sha256` against the content of the source as git stores it: a tracked file with no
  change since the index is read from its blob, so a checkout that converts line endings (`core.autocrlf`, the git
  default on Windows) gives the same hash as on Linux, and the same as `git show <commit>:<path> | sha256sum`. A file
  with a change, or outside git, is read from disk. A difference is `integrity.trace-sha256-mismatch`, the source
  changed after it was read.
- **The locator.** `text` (the line or character range exists, characters counted as code points and each line
  ending as one, as RFC 5147 asks), `csv` (the row, column or cell exists, the column of a cell against its own row),
  `quote` (the exact text appears, with runs of spaces counted as one), `kg-node` (the node exists in the graph) and
  `json-pointer` (it resolves in a `.json` source, in both forms of RFC 6901). Out of range is
  `integrity.trace-locator-out-of-range`; a quote that is not there, `integrity.trace-quote-missing`. Not judged, and
  counted, never as ok: `pdf`, `media`, `html` and, since v4.31, `receipt` (`form_only`, judged by form in the schema), a locator outside the
  grammar of its scheme, a scheme outside the table or a `sha256` out of form (`malformed`, which the schema already
  warns about), a JSON Pointer on a source that is not JSON (`not_json`) and a source that is not UTF-8
  (`not_text`). A pointer judged here is not judged again in `locators`; one that could not be judged here (a source
  that is gone, an anchor in `trace:`) still is, as in 4.35.0.
- **Output and rc.** Each failure gives rc 1. The JSON output gains `schemes`, additive and outside `required`.

```bash
kg-trace check --root . \
  --with https://github.com/acme/core/blob=../core
```

### The hash of a cited node, and `digest` (4.38.0)

With `scheme: kg-node`, `provenance.node_sha256` (contract v4.18) is compared with the canonical hash of the cited node,
read at the pinned commit: a difference is `integrity.trace-node-sha256-mismatch`, and the JSON output counts
`node_sha256_checked`. A change in another node of the same file does not touch it. `kg_trace.py digest FILE#ID...`
prints the hash to record; the JavaScript reader exports `nodeCanonical(doc, id)`, the same canonical string, to hash
with the platform's SHA-256. The hash covers the whole cited node, `verified_at` included, so a re-stamp of the cited
node breaks the bridges to it, which is the point. A cited node that repeats, or has no JCS form (a number with an
integer value outside ±(2^53−1)), has no hash to check and counts as `not_canonical`. When a bridge carries both
hashes, the file `sha256` is checked first and a change in a neighbor still breaks it: on a `kg-node` bridge, keep
only `node_sha256`. `digest` reads the working tree under the root; for a pinned source, read the file at the commit
(`git show <commit>:<path>`) first.

```bash
kg-trace digest docs/graph/seals.kg.yaml#D_RETRY_POLICY
```

With `--format json` (4.39.0), `digest` returns `kg-ssot.digest/2` (`spec/digest.schema.json`; `/2` since 4.40.0):
one result per reference, with `node_sha256` and a `status` of `ok`, `not_found`, `file_missing`, `unreadable` or
`no_canonical_form`, and the same exit code as the text output. `node_sha256` is present with `ok` and null otherwise.
Since 4.40.0, a file that does not exist is `file_missing` (text: `FILE MISSING`), and a file that is not UTF-8 is
`unreadable` with `code` `encoding.not-utf8` (or `io.unreadable`, when it exists but cannot be read): each is the
result of its own reference, and the batch goes on. Since 4.39.1, a graph that does not parse is `unreadable`, with the reader's `code`, and
no longer `not_found`: the node was not looked for, so it is not missing. Read the value from the field instead of splitting the text line. Only a broken call stops the batch before any result, in both
formats, with rc 2: a path outside the root, or a reference without `FILE#ID`.

### The projection checker (`kg_trace.py projection`, 4.35.0)

A context page in Markdown (business, technical, design) can declare that it is a projection of graphs: `projection_of`
in its front matter lists the graphs, and the page cites node ids between backticks. The checker makes that discipline
verifiable.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_trace.py projection --root .
python3 -I -B vendor/kg-ssot/tools/kg_trace.py projection --root . --with https://github.com/acme/core/blob=../core
```

```yaml
---
projection_of:
  - docs/graph/product.kg.yaml
  - https://github.com/acme/core/blob/<sha>/docs/graph/core.kg.yaml   # another repository, pinned to the commit
projection_ignore:   # names between backticks that are not node ids
  - BUILD_TOKEN
---
```

- **What is read.** Every tracked `.md` whose front matter has `projection_of` or `kg:`, or the pages you name. A page
  named without either is counted as `no_projection`; in the scan, a front matter without them is not read at all.
- **What counts as a cited id.** Text between backticks shaped like an id (`D_SOMETHING`, `E_X_1027`), in the prose
  or inside a code block alike. An id in running text, outside backticks, is not read; a page that declares
  `projection_of` and cites no id between backticks is listed in `uncited`, with a warning, since nothing was checked. The contract's
  own words (edge types such as `TRACES_TO`, enum values) and the names in `projection_ignore` are counted apart.
- **Four buckets.** `resolved` (in a graph of `projection_of`); `elsewhere` (only in another graph of the repository: a
  warning, not a failure); `outside` (`projection_of` names a graph of another repository by URL that `--with` did not
  read: not judged, counted); `missing` (`integrity.projection-id-missing`).
- **A faithful page (4.47.0).** A page that declares `projection_faithful: true` in its front matter has every prose
  block checked: a paragraph or a list item with eight words or more, outside code, headings, tables and quotes, has
  to cite, between backticks, a node id that resolves in a graph of `projection_of` (an id in `projection_ignore` or
  in another graph does not count), or sit under a heading that cites one. A block that does not is listed in
  `unanchored` (`integrity.projection-unanchored`, with the line and the first 120 characters) and fails (rc 1). It checks that a citation is
  there, not that the sentence is supported by the node: that part is still a human read. A value other than `true`
  or `false` is broken input (rc 2). Measured on this repository before the rule: 363 of 878 blocks of the 44
  projection pages cite nothing, which is why the rule is opt-in per page.
- **A cited node that its graphs replaced (4.46.0).** An id that resolves only to `superseded` or `refuted` nodes of
  the graphs of `projection_of` is also listed in `superseded_cited`, with a warning: the page rests on what the graph
  replaced or overturned. If one of those graphs has the id alive, there is no warning. The rc does not change, and the
  key is additive in `kg-ssot.projection/1`.
- **`--with PREFIX=FOLDER`** reads that other graph from a local folder, at the commit in the URL when the folder is a
  git repository that has it, as in `kg_query --chain`. A URL that `--with` covers and that does not read (absent at
  the ref, not UTF-8, not a graph) is a graph error (rc 1), never `outside`. A graph read from the working tree because
  the ref of the URL is not in that folder is listed in `unpinned`, with a warning.
- **A page with `kg:` declares the projection too (4.60.0, candidate 15 of the v5 decision).** The `kg:` key that a note or a
  summary uses to say which graph it came from is read as `projection_of` for that graph: a page with `kg:` and no
  `projection_of` is checked, and counted in `kg_pages`. The value is a path, a list, or a path followed by a comment
  (`kg: docs/graph/x.kg.yaml — where this came from`): the text is split on spaces, commas, semicolons and the `](` of a
  Markdown link, quotes, brackets and trailing punctuation are cut, and the pieces that end in `.kg.yaml` or `.kg.json`,
  a path or a URL, are the graphs; the rest is a comment, another URL included. A comment with `: ` in it breaks the
  YAML: quote the value. There, nothing fails, so that what passed keeps passing: an id that resolves in no graph of the
  `kg:` goes to `kg_missing`, and a `kg:` that names no graph, or names one that does not read, goes to `kg_unresolved`,
  both warnings. Since 4.62.0, a `kg:` page that cites no id goes to `kg_uncited`, and an id of it that lives in another graph, or
  gets no verdict because a graph of the `kg:` was not read, goes to `kg_elsewhere` and `kg_outside`, and an id of it
  that resolves only to `superseded` or `refuted` nodes goes to `kg_superseded_cited`, also warnings: `uncited`,
  `elsewhere`, `outside` and `superseded_cited` keep only the `projection_of` pages. In the scan, a page that only `kg:` brings in, with a front matter that does not read, a body that is
  not UTF-8, or a `projection_ignore` that is not a list or a `projection_faithful` that is not a boolean, goes to
  `kg_broken`, a warning, and is not checked: before, the scan skipped it with rc 0. With both keys,
  `projection_of` rules, and a graph of the `kg:` that it does not list goes to `kg_mismatch` (a warning; a `kg:` that is
  a subset of `projection_of` does not warn). `projection_faithful` only applies with `projection_of`. To make the page
  fail on a missing id, declare `projection_of`. Measured on 2026-11-30: in the first adopter, 173 pages with `kg:` and
  no `projection_of` (1 page declared `projection_of`), 132 ids in `kg_missing` on 54 pages and 8 `kg:` that do not
  resolve, rc 0 before and after; in this repository, 25 such pages, 5 ids in `kg_missing` and 3 in `kg_unresolved`, rc
  0 before and after. It is a heuristic: a name between backticks that is not a node (an environment variable, a
  token) also lands in `kg_missing`; list it in `projection_ignore`.
- **Output and rc.** `--format json` gives `kg-ssot.projection/1` (`spec/projection.schema.json`). rc 0 with no `missing`,
  no `unanchored` and every graph of `projection_of` read; 1 otherwise; 2 on broken input (a front matter that does not read, a
  `--root` that is not a folder).

### The sources that are absent: `--strict-sources` (4.44.0)

A source with a `provenance.scheme` or a `provenance.sha256` that is not there, in the repository or at the commit of a URL read
with `--with`, is counted in `skipped.missing_source`, and `check` still gives rc 0: that stays, for compatibility.
`--strict-sources` lists each one (`SOURCE MISSING`) and gives its own rc, 4, after any finding of rc 1, and the JSON output is
`kg-ssot.trace/2`, with `schemes.missing_sources`. A source with neither is not judged, with or without the option, and
that includes a URL with a commit and no hash: to compare those, use `kg_refs.py pins`.

Since 4.49.0, inside a git repository, a source is read only when git tracks it, and what is read is its blob in the
index, never the disk: a local edit is not judged until `git add`, and a tracked file rewritten on disk (a secret in place
of the placeholder) is judged by its versioned content. The `sha256` to cite is the one of the blob (`git show :<path>`),
as in 4.48.0, not the one of a checkout with `autocrlf`. A source that is not in the index is `missing_source`, whether
or not the file exists on disk (a cited file without `git add`, a generated or ignored file); a file in a submodule that
is not checked out, or a tracked link that leaves the root or points into `.git`, is counted in
`schemes.skipped.untracked` and never read; a path with a `.git` segment in any case, or with a `.` or `..` segment, is
counted in `outside_root`. A JSON locator reached through `trace:` follows
the same rule. The `untracked` key appears only when it is above 0, so an output with none still validates against the
4.48 schema. Outside a git repository, the disk is read, as before.

A `provenance.source` in the form `repo#id@commit` is not read here, and `kg_refs.py pins` is what compares it. When the form
occurs, with or without the option, it is counted in a line of its own in the human output and in `schemes.repo_refs`, and the
JSON output is `kg-ssot.trace/2`. A corpus without that form and without the option gets the same `kg-ssot.trace/1` as before.

A `provenance.source` or a `trace` that is the marker in form, `private-cite:` and 22 to 43 base64url characters and
nothing else (contract v4.22, since 4.51.0), cites a node in a private repository and is declared not checkable. It is never read, never counted as missing, and never goes to the
network, with or without `--strict-sources` or `--with`; the locator of a node with a private source belongs to that
source and is not judged against the `trace`. The JSON output counts the sources in `schemes.private_cite` and the traces
in `skipped.private_cite`, each only when above 0, so an output with none still validates against the 4.50 schema; the
human output gives them a line of their own. Only the marker in form leaves the check: a value that starts with
`private-cite:` and is out of form (a short id, a space at the end, a repository name) is checked as an ordinary source
or trace and, since it names no file, counts as missing (`--strict-sources` gives rc 4, and `kg_gate.py --sources`
fails). The form does not prove randomness or uniqueness; the id comes from `private-cite-id`.
`kg_trace.py private-cite-id` prints a new marker, `private-cite:` and 22 base64url characters from
`secrets.token_urlsafe(16)`; run it once per citation. `kg_gate.py --sources` does not fail on the marker either.

In a `trace`, and only there, the marker may carry the fragment of the cited node: the sealed rule for prose swaps only
the repository name, so a trace `plans#D_PLAN_1112` becomes `private-cite:Qm3x7Rk2vTz9LpWc4HnYa8#D_PLAN_1112`, counted
in `skipped.private_cite` and never as missing. After the `#` goes only the node id, in the form of an id of the contract (`^[A-Za-z][A-Za-z0-9_]*$`: `D_PLAN_1112`, `D_ponte_de_planos`, `REUNIAO`, `Q1`); the path, the commit, and the file name stay in the private table. A trace whose fragment carries `/`, `.`, `:`, `#`, `@`, or a space counts as missing, loudly (`#docs/plans.md`, `#da53ec3:docs/x.md`, `#C_X#D_Y`). A commit hash alone or a bare word is a valid id and cannot be told apart, so the node id after the `#` is public: it must not name a private subject, file, path, or commit. In
`provenance.source` and `provenance.locator`, the marker is the whole value: the path belongs in the private table, and
`private-cite:<id>#...` there is out of form and counts as missing.

## `kg_refs.py`: citations across repositories (4.44.0)

Who cites this node, before you delete it? And what changed in what you cite? A pinned citation stays valid at its commit,
so nothing warns the graph that cites it. This tool asks, over a list you declare, and it is a query, not an alarm: **a
change never alters the exit code**, and no option makes it.

```bash
kg-refs cited-by billing:D_LIMIT --repo billing=../billing --repo platform=../platform
kg-refs cited-by billing:D_LIMIT --repo billing=../billing --repo platform=../platform --at billing=abc1234  # an earlier state
kg-refs pins --repos repos.txt --ignore '*' --format json
kg-refs pins --repos repos.txt --drift  # also what moved in each cited node since its base
```

The list is `--repo NAME=FOLDER`, repeatable, or `--repos FILE`, with one `NAME=FOLDER` per line (`#` comments, and a relative
folder starts from the file). Without a list the tool refuses (rc 2): it does not guess repositories. An alias is one more
name for the same folder: when your graphs write a repository in two ways, repeat `--repo` (`--repo billing=../billing --repo
billing-old=../billing`), and both names resolve to the same clone, read once. `--known NAME`, repeatable, declares your network,
with a folder or without one: a name that also has a folder in the list is simply covered, with the owner written or not. A folder is read only from git objects, at its `HEAD` or at the commit of `--at`, without network and
without the working tree, so what you have not committed does not count. The graphs follow the file rules of `kg_query`
(the vendor and the fixtures stay out; `--exclude`, `--no-default-excludes`). Only node fields are read.

**The forms it reads**, in any node field:

| Form | Example |
|---|---|
| URL, including `raw` | `https://host/owner/repo/blob/<commit>/path.kg.yaml#ID` |
| Owner and repository | `owner/repo@<sha>:path` |
| Repository and commit | `repo@<sha>:path#ID`, or `repo@<sha>#ID` |
| Repository, path, commit | `repo:path@<sha>#ID` |
| Without a path | `repo#ID@<commit>`, with `provenance.node_sha256` if there is one |
| Source and locator | `provenance.source` with the commit, and the id in `provenance.locator` |

Without a path, the id is searched in the graphs of that commit, and two nodes give `ambiguous`, never a guess. In a file that
is not a graph, `#` is a section, not an id. An id or a path that only appears in the prose next to the citation, and exists at that
commit, is marked `inferred`; an id that also exists in the repository of who cites does not enter: there it names the node of that
repository. A
citation without a commit (a branch in a URL, `repo:path`) cannot be compared and is counted in `unpinned`.

**`cited-by REPO:ID`** lists each citing field, with its form and `certainty`: `explicit` (a citation of the node, or an edge in
its repository), `same_repo` or `by_id` (a mention by id), `local_homonym` (a mention, and the id also exists where it is
written, so it may name the node there), and `contains_file` (a citation of the whole file that contains the node, in the state
read). A citation of the same id in another repository of the list is counted in `elsewhere`; a mention next to a citation of
something else stays a mention. Every pinned commit of a citation of the node or of its file is checked. `target.found_in` empty means the node is not in that state: `--at` reads an earlier one, and the citers still
appear.

**`pins`** compares each citation, at its pinned commit, against the tip, and hides nothing: `summary.groups` only says what
to look at first, `gone` and `status` at the top, and `file` appears like the rest. `--from REPO` lists only the citations written
in that repository, and `--status gone,changed` lists only those statuses. Both only cut the list, and say so in a line: the scan,
`summary` and the rc stay those of the whole list. The edges of a node are compared across the whole repository, at both commits,
so an edge that another graph adds, like a `REFUTES`, gives `changed edges`, and a node that moved gives `same`, even when an edge now
writes it as `path#ID` or stays in the graph it left.

| Status | Meaning |
|---|---|
| `same` | Nothing changed in the node or the file, even if it moved (`moved_to`) |
| `changed` | With `classes`: `status`, `text` (a change only in spaces is here, not in `stamp_only`), `edges`, `other`, `file` (a citation of a file without a node), `stamp_only` (only `verified_at` and the fields of its axis). A node also brings `current_status`, its status today |
| `gone` | Not at the tip |
| `ambiguous` | More than one node has the id, at the commit or at the tip; `candidates` lists them |
| `unchecked` | With `reason`: `commit_missing`, `tip_behind_pin` (the local tip is older than the pin, so comparing would accuse in the wrong direction), `no_access` (the form `repo#ID@commit` of a repository that counts and has no folder here), `no_target` (the whole repository at that commit, with no id or path next to it that exists there), `path_absent_at_commit`, `id_absent_at_commit`, `hash_mismatch_at_commit`, `no_graphs` (a node of a repository with no graph at the tip, or a file that is gone from a tip with no graph and the pin outside its history, which proves nothing about either), a graph that writes the id and does not read, at the commit or at the tip (`graph_unreadable_at_commit`, `graph_unreadable_at_tip`), or objects missing there, as in a partial clone, so nobody can say which graph writes the id (`objects_missing_at_commit`, `objects_missing_at_tip`). A graph that does not read and does not write the id changes nothing |

`relation` says how the pin relates to the tip: `on_history`, or `apart` (outside its history, as after a rebase, and still
compared). The hash is the `node_digest` of `kg_trace.py digest`.

**`pins --drift`** adds what moved in each cited node since the base of the citation, two things that `changed` does not see:
the date of review of the graph that holds the node, which lives in its `meta` and not in the node, and a delivery, which reaches
the node as a new edge, like a `SUPPORTS`, without changing its status. The output is `kg-ssot.refs/2`: the `/1` plus a `drift`
block, and everything else, the rc included, comes out as without the option (a query, not an alarm). Without `--drift`,
the output stays `kg-ssot.refs/1`, byte for byte.

| Field | Meaning |
|---|---|
| `base` | The pinned commit (`source: pinned`). For a citation without a commit, including the form `repo#ID`, read only with `--drift` and only for a name of the list, the state of the mainline (first-parent) of the cited repository at the end of the day `verified_at` of the citing node, in UTC: its last commit with a committer date up to then (`source: verified_at`). The first-parent walk leaves out the commits of a branch that was merged into the mainline later. It is not the reflog: when the mainline took by fast-forward a merge made inside a branch (as `git pull` in merge mode does), the first parent is the branch, and the base can be a commit the mainline never had, with a false `delivered` or `review_moved`. Pinning the commit in the citation (`repo#ID@commit`) avoids this limit |
| `review_moved` | The `meta.review_after` of the graph of the cited node, `from` the base `to` the tip, when it changed; `null` when it is the same. Moved includes a base graph without `review_after` (`from: null`) and a node that is now in another graph (`graph_changed: true`, with `path_at_base` and `path_at_tip`). A node that changed graph with the same date gives `review_moved: null`: the change of graph shows only in `path_at_base` and `path_at_tip`, which every checked row carries |
| `delivered` | The edges that reach the node at the tip and did not at the base, with `edge_type` and `from` (file and id), one per file when the same source id lives in two files. A file that lost the edge counts as the source moving to a new file only when the source node is gone from it at the tip; if the node is still there, the new file is a delivery, from a homonym. Which new file is the move is decided by the `node_digest` of the source node, the one equal to the node that left (two candidates with the same digest: the tie also falls to path order); without a match, as a last resort, the first new files by path are the move. A graph that does not read at the tip counts as still holding the node, so in doubt the new file is a delivery: the edges of its graph and the external ones that write it as `path#ID`, read across the repository as `changed edges` reads them |
| `status` | `checked`, or `unchecked` with `reason`: `no_verified_at`, `verified_at_not_a_date` (also an impossible date, as `2026-13-45`), `no_commit_by_verified_at` (the repository has no commit up to that day), `no_node_id` (a citation of a file, not of a node), `commit_missing`, `repo_unreadable`, `tip_behind_base`, `id_absent_at_base`, `id_absent_at_tip`, `many_at_base`, `many_at_tip`, or a graph that writes the id and does not read (`graph_unreadable_at_base`, `graph_unreadable_at_tip`, `objects_missing_at_base`, `objects_missing_at_tip`) |

`drift.summary` counts every citation, how many were checked, how many have the review moved, how many have a new edge
arriving, and the unchecked ones by reason. `--from` cuts `drift.citations` as it cuts `citations`; `--status` does not touch
the block. The human output lists only the citations with something that moved, then the summary. A citation in prose, outside
the forms above, is still not read.

**Coverage is the central rule, because an empty answer does not prove absence.** Every output has `scanned` and
`not_scanned`, with the reason, and `rc` repeats the exit code:

| rc | When |
|---|---|
| 0 | The scan of the declared list was complete, and everything cited was checked |
| 2 | Usage error, including no list |
| 3 | Partial: a folder missing, not the root of a clone, or without the commit; no graph read where one was needed (`no_graphs`: the file rules took them all out, with `--exclude '*'` or only `fixtures/`; `--at` read a state with none; the repository of the `cited-by` target, or one that `pins` cites by a node, has none; or the whole scan has none; an ordinary member, not cited or cited only by a file, of the list with no graph at all is not partial, and stays in `scanned` with `graphs: 0`); a commit or a graph that does not read; a pinned commit missing, in any form (in a shallow clone, `detail: shallow`); a `--known` repository, which has no folder; or a name cited with a commit that is not in the list |
| 4 | Only in `pins`, on a complete scan: something is `ambiguous` or `unchecked` |

A name outside the list counts only with a commit. With a path or an id, as in `billing@<sha>:path`, it is a repository. A bare
`name@<sha>` needs an owner in front (not a dot and not a remote, as in `origin/main`) or a hyphen in the name, so `53@<sha>` and
`tools@<sha>` are just text. Then there are three ways. Without any option, it enters `not_scanned`, which is the safe path: you find
out who you did not read. With `--known`, only the list and the known repositories count in the rc: the rest goes to
`mentioned_undeclared`, with its count, and each citation with an id goes to `outside_citations`, with who cites, the field and the id,
without changing the rc. `--ignore NAME`
takes out a false one, and takes a glob; `--ignore '*'` declares the list complete. Coverage wins over rc 4. In a corpus with
whole-repository citations (`repo@<sha>` with no target), `pins` gives rc 4 for those.

The human output puts what the list declared and failed first, in a block of its own, and the names outside the list in one line
with the count; the names are in the JSON.

**The limit: it finds a wrong citation, not a missing one.** It reads what the graphs wrote, in the folders you listed. A claim
of absence that cites nothing does not appear, nor does a citation outside a node field, in a comment or in a file that is not a
graph. It says nothing about a repository you have no folder for, and it has not been tried by a third party without access to
them. It does not make anyone run it. The MCP server does not have it: it reads other folders.

Five more limits, so you do not read more into the answer than it says:

- **Two homonyms at the other end of an edge count as one.** That end is compared by id only, so an edge of the node that starts or
  stops pointing to a node with the same id in another file does not change the verdict of the node.
- **An ordinary member on the wrong branch looks like a member with no graphs.** It stays in `scanned` with `graphs: 0` and rc 0: look at
  `scanned` if you expected graphs there. Only the repository of the target and `--at` give rc 3 for it.
- **Identity is by name only.** A fork with another owner and the same repository name resolves to the folder of that name; the
  tool compares commits, it does not check the owner.
- **Empty with rc 0 means among the listed ones.** It is a complete answer about the list you declared, not about the world. Rc 0
  says nothing about a repository outside the list, or one you took out with `--ignore`. In `cited-by`, a `repo@<sha>` with no path
  and no id stays out too, even with its commit missing: nothing ties it to the node.
- **A graph that was reordered as a whole gives `changed file`, without changing the rc.** A citation of the file compares the
  object, so it does not know the nodes are the same; a citation of the node gives `same`, because it compares the node.

## `kg_vector.py`: the model and the index of the semantic search (4.26.0)

`kg_query --semantic` finds a node when the question uses other words than the label. It is optional: it needs the
`vector` extra (`pip install "kg-ssot[vector]"`, which brings onnxruntime, tokenizers and numpy; in the vendor, install
`tools/requirements-vector.txt` with `--require-hashes`). Without it, the kit runs as always, and only `--semantic` and
this script refuse, with rc 3 and rc 2 and what to install. Nothing here enters a verdict: the contract, the gate and
`--text` do not depend on the vector.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_vector.py fetch                 # the model, once (about 250 MB)
python3 -I -B vendor/kg-ssot/tools/kg_vector.py index --root .        # the cache, redone only where a node changed
python3 -I -B vendor/kg-ssot/tools/kg_query.py --root . --text "busca vetorial" --semantic "vale a pena adotar busca vetorial?"
```

- **The model** is an ONNX file with its revision and sha256 pinned in the script (`kg_vector.py models`): the default
  is the multilingual model that the bench measured (about 50 languages, 128 tokens). `fetch` downloads it from
  Hugging Face into `$KG_SSOT_MODEL_DIR` (or `.cache/kg-ssot/models in the home folder`) and checks the sha256 before putting it in
  place; each load checks it again, and a query never goes to the network. Without network, put the files there.
- **The text of a node** is its label and narrative joined by a space; the vector is the mean of the tokens,
  normalized. It reproduces the bench's embedder: on its 403 nodes, the smallest cosine was 0.9999999.
- **The index** is a cache in `<root>/.kg-ssot/vector/<model>/index.npz`, with a `.gitignore` that keeps it out of
  git: one vector per node and the sha256 of the text that made it, in a single file replaced at once and checked on
  load (shape, dimension, finite values, unique keys); an index that fails the check is ignored and rebuilt. A node edited after the index does not keep an old vector:
  the query embeds it on the spot and counts it in `embedded_now`, and the next `index` redoes only what changed.
  Without an index the query embeds every candidate (on the bench's 403 nodes, about 15 s; with the index, about 2 s).
  On a corpus of 6,385 nodes, the first `index` took about 10 minutes on 8 cores, the next one 7 s, and a hybrid query
  with the index 7 s. Give `index` and the query the same `--exclude`: a node the index left out is embedded on the
  spot at every query.
- **In the MCP server**, `kg_query` takes `semantic` when the server has the extra and the model; otherwise the tool
  answers with an error that says what is missing, never with text alone. The server has no index on disk: it embeds
  each node once per process and keeps the vector in memory by the sha256 of its text, so the first semantic call on a
  large store is the slow one.
- **A node without text** (no label and no narrative) goes to the end of the vector order: the vector of an empty text
  says nothing about it. The MCPB bundle, the GHCR image and the npm
  package do not carry the vector: it is the PyPI package with the extra, or the vendor with
  `tools/requirements-vector.txt`.

rc 0 done; 2 on broken input, a missing extra or model, a file that does not match, or a failed download.

## `kg_prov_export.py`: provenance in PROV-O

Exports a `.kg.yaml` to [PROV-O](https://www.w3.org/TR/prov-o/) in JSON-LD, for anyone who already uses tools from the
W3C PROV ecosystem. Each node becomes a `prov:Entity`. A node with `provenance` gets `prov:wasDerivedFrom` pointing to
the source and a `prov:Derivation` whose activity carries the `method`; `locator` and `locality` go in as `kg:`
properties. A source that is entirely one http(s) URL becomes the IRI itself; any other source (a path, a command, two
URLs together) becomes a labeled blank node, one per distinct text, so nodes with the same source point to the same
entity.

The contract has no author field, and the export does not invent one. Two fields say who answers, and each becomes a
`prov:Agent`. `sealed_by` goes as `prov:wasAttributedTo` with a qualified `prov:Attribution` (role `kg:SealerRole`,
with `sealed_at` as `kg:sealedAt`). `owner` goes as `prov:wasInfluencedBy` with a qualified `prov:Influence` (role
`kg:OwnerRole`), because attribution in PROV implies the agent took part in generating the entity, and the graph does
not say that of the role that answers for a node. A node without those fields gets no agent, so its output is the same
as before. A blank-node agent is local to one export: `_:agent0` in two exports is not the same agent.

The value of `sealed_by` goes out in the default output, and an agent that seals several nodes is one resource linked to
all of them. Keep it a role or a reference (`role:change-advisory-board`), not a name, as in
[Personal data](../../ADOPTING.md#personal-data-lgpd-and-gdpr).

```bash
python3 -I -B vendor/kg-ssot/tools/kg_prov_export.py \
  vendor/kg-ssot/spec/conformance/fixtures/latest/form/method-vocabulary/valid-method-reading.kg.yaml
```

An excerpt of the output, the node with `provenance`:

```text
   "@id": "urn:kg-ssot:graph:valid-method-reading#EV_A",
   "@type": "prov:Entity",
   ...
   "prov:wasDerivedFrom": {
    "@id": "_:source0"
   },
   "prov:qualifiedDerivation": {
    "@type": "prov:Derivation",
    "prov:entity": {
     "@id": "_:source0",
     "rdfs:label": "Fonte A"
    },
    "prov:hadActivity": {
     "@type": "prov:Activity",
     "rdfs:label": "reading: section 3 of document A"
    },
    "kg:locator": "caso de conformidade"
   }
```

What it does **not** export, on purpose:

- **The edges, by default.** `SUPPORTS`, `REFUTES`, and the others are evidence relations, and derivation in PROV is a
  production relation. Exporting them as `wasDerivedFrom` would say something the graph does not say. With `--edges`
  they come out in a different way, described below.
- **The stamp as a generation time.** `verified_at` comes out as `kg:verifiedAt` (typed `xsd:date` when it is a
  date), not as `prov:generatedAtTime`: in PROV, the generation time marks when the entity came into existence, not
  when it was verified.

### The edges, with `--edges`

`--edges` exports every edge, from `edges` and `external_edges`, without loss and without a false derivation:

- **Every edge becomes a `kg:Edge` resource.** It carries `kg:edgeType`, `kg:from`, `kg:to`, the label as
  `rdfs:label`, and any other key (`trigger`, `x_*`) as `kg:<key>`, with the key name percent-encoded so that an `x_` key with a space still gives a valid IRI. A value that is not text goes as JSON, typed
  `kg:json`. So any type, including the domain ones, can be rebuilt from the RDF.
- **An external end** (`<path>#<id>`) goes as the literal `kg:fromRef` or `kg:toRef`, because the IRI of a node in
  another graph depends on that file's `meta.id`. An end that is not a valid node id (input the contract rejects, such
  as an absolute path) also goes as a literal, so it never becomes a broken IRI that each RDF reader reads its own way. A missing `from` (the whole graph) goes as `kg:fromGraph true`.
- **Between two local nodes, three types also get a standard triple:**
  - `SUPPORTS` gets `cito:supports`, from [CiTO](https://sparontologies.github.io/cito/current/cito.html);
  - `REFUTES` gets `cito:refutes`;
  - `SUPERSEDES` gets `dcterms:replaces`, from [DCMI Terms](https://www.dublincore.org/specifications/dublin-core/dcmi-terms/).

  The other types get none, because PROV has no pair for any of the three and no standard term was found for the rest.
- **No edge produces `prov:wasDerivedFrom`.**

Without the option, the output is byte for byte what it was before. Before release, the mapping was measured on 213
graphs and 9,988 edges against criteria registered in advance. Every edge was rebuilt from the RDF read by rdflib, and
the cost was 1.7 times the plain export.

### The whole document, with `--full`

`--full` implies `--edges` and also exports every field of every node and of `meta`, so the loaded YAML can be rebuilt
from the RDF:

- **Every field of every node goes as `kg:<key>`,** including the ones that already go out under another term
  (`label`, `status`, `provenance`...). Text goes as a plain literal, and any other value (number, boolean, null, list,
  map) goes as JSON, typed `kg:json`.
- **A `kg:Graph` resource at `<base><meta.id>`** carries each `meta` key as `kg:<key>`, and each extra top-level key
  (the `x_*`) as `kg:top-<key>`.
- **A value that does not fit in JSON** makes the exporter exit with rc 2, naming the field.

The order of the items and the surface form (quotes, comments, style) are not kept. Before release it was measured on
209 graphs, 7,778 nodes and 9,906 edges, against criteria registered in advance. The loaded YAML came back equal from
the RDF in every graph, and exporting the whole core corpus took 0.25 s and 19.7 MB on a CI runner.

To read the output in RDF tools, install the `rdf` extra: `pip install "kg-ssot[rdf]"` (rdflib), or, in the vendor,
`tools/requirements-rdf.txt` with `--require-hashes`. It stays out of the gate profile, and the exporter itself does
not need it. The CI reads the `--edges` output of the whole suite and of the repository's graphs with rdflib and
rebuilds every edge from the RDF alone:

```python
import rdflib, subprocess
out = subprocess.run(["kg-prov-export", "--edges", "graph.kg.yaml"], capture_output=True, text=True, check=True).stdout
g = rdflib.Graph().parse(data=out, format="json-ld")
print(len(g), "triples")
```

The exporter does not validate the graph: run `kg_validate.py` first. `--base IRI` changes the prefix of the node IRIs
(the default is `urn:kg-ssot:graph:`, and each node sits at `<base><meta.id>#<id>`); the `kg:` vocabulary lives at
`urn:kg-ssot:vocab#`, outside that space. rc 2 when the file is unreadable, is not a single YAML document, or has a
malformed `meta` or `nodes`.

## `kg_migrate.py`: the profile-driven migrator

Proposes the `provenance` that contract v4 requires on `confirmed` or PROD nodes that do not have it yet, from a
**profile** that the adopter writes and versions: an ordered list of rules (`spec/kg-migrate-profile.schema.json`),
where the first rule that matches decides. There is a commented example in
`spec/migrate-examples/company-brain.profile.yaml`, measured on a real corpus of 25 graphs and 1,024 nodes.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py plan  --profile kg-migrate.profile.yaml --out proposals.tsv
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py apply --profile kg-migrate.profile.yaml
```

- **`plan` writes nothing.** It prints the counts per rule and, with `--out`, writes the proposal sheet, one row per
  node, with what goes to the reviewer and why. Read the sheet before you run `apply`.
- **Each rule does one of three things:** propose the `provenance`, demote the node to `unverifiable` (the source is
  unrecoverable, which is the contract's default), or only send the node to review. A node that no rule matches also
  goes to review and gets nothing.
- **`when` matches on what the node already carries:** the trace (empty, URL, path, glob, existence in the tree,
  regular expression), the type, the status, the plane, `verified_against`, `source_kind`, and the `SUPPORTS` edges
  that reach the node, with `not` and `any_of`.
- **Templates use the node's fields:** `{trace}`, `{trace_path}`, `{trace_line}`, `{verified_against}`, `{supports}`,
  and `{source_kind}`, and `{a|b}` takes the first one that is not empty. The profile's `note` goes at the end of
  every `method` detail, for example `não reverificado na migração de 2026-10-20` (the note in the example profile).
- **`scopes` gives `verified_scope` only by a list of ids**, never by a text pattern.
- **The profile chooses within the contract and never relaxes it.** Every proposal is checked against the MUST schema
  and the SHOULD form schema before it becomes a proposal. A proposal that would fail goes to review with the reason,
  and so does a template that resolves to empty. A coherence warning that the proposal raises does not block it,
  because the warning tells the truth about the node. For example, a `testimony` on a PROD node raises
  `integrity.testimony-in-prod`: the proposal goes ahead, and the node goes to the reviewer with the warning named.
- **`apply` writes file by file, as text, and comments stay.** Afterward it rereads the file and checks the
  invariance: each node stays as it was, except the keys the action authorizes, and the diff only adds lines, except
  the line of a demoted status. A file that would gain a new MUST code, or a SHOULD warning that the plan did not
  announce, stays as it was. The file's line ending is kept (CRLF stays CRLF), and a file with mixed line endings is
  refused. Running it again changes nothing.
- **Without a list of graphs, the tool reads the `.kg.yaml` files from `git ls-files`.** It leaves out the
  `kg_gate.py` patterns (`*/fixtures/*` and `docs/materials/*`), `vendor/*`, any folder with the `.kg-ssot-version`
  stamp (since 4.20.0), and the `--exclude` globs, with the
  gate's semantics: `fnmatch` on the relative path, where `*` crosses `/`; the profile dialect's `**/`, which matches
  zero folders, also works. `--no-default-excludes` removes the patterns. Note: in the profile's `trace_path_glob`,
  `*` does not cross `/`. A listed graph that does not parse becomes a review row and does not abort the run.
- **A node whose `verified_scope` already matches the profile comes out as `same`**, separate from the nodes that change, and
  `apply` does not touch it.
- **The trace path is lexical and stays inside the repository root.** It is normalized (`./`, `a/../b`), and a path
  that leaves the root with `../` stops being a path. An absolute path or one with `~` counts as nonexistent, without
  looking at the machine's disk.

What stays out, on purpose, because it is judgment: rewriting a label, changing a plane, re-measuring, refuting,
reconciling with `SUPERSEDES`, and promoting an `unverifiable` node. rc 0 when the plan comes out or `apply`
finishes; rc 1 when `apply` refused a file, which stays as it was, with the reason in the report; rc 2 on broken input
(a profile outside the schema, a repeated rule or id, an invalid regular expression, a `when` that would match every
node, a graph given on the command line that does not parse). The migrator travels in the vendor, not in the PyPI or
npm package.

### `keys`: a foreign key becomes `x_<key>` (4.19.0)

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py keys            # the plan: what would be renamed, and what goes to review
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py keys --apply    # writes the renames
```

A key the contract does not know fails in the MUST. `keys` renames it to `x_<key>`, the extension prefix, in the top
level, `meta`, nodes, edges, and external edges, by text, so comments stay. The known keys come from the MUST schema of
the release, never from a list in the code. A key goes to the reviewer instead when it is not a slug, when `x_<key>`
already exists in the same mapping, or when the new name is a canonical profile (`severity` would become `x_severity`,
whose value the profile judges). With `--apply`, each file is written only if the reread document equals the old one
with only the renamed keys, the diff touches only those lines, and the file gains no MUST code or SHOULD warning. The
line ending is kept, a file with mixed line endings is refused, and running it again changes nothing. Measured on a copy
of the 15 graphs of the core that failed the MUST on a foreign key: with `meta.title` known since v4.11 and 76 keys
renamed in 12 files, 14 of them pass; the one left also lacks provenance. Run by the core on its own corpus
(2026-10-23), with the gate's excludes: the gate went from 170 to 182 of 184 graphs in the MUST, and the inherited debt
from 14 graphs to 2, both lacking provenance.

### `nest`: your own `x_` keys become a canonical profile (4.21.0)

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py nest --map nest-map.yaml            # the plan
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py nest --map nest-map.yaml --apply    # writes the profiles
```

`keys` gives a foreign key the `x_` prefix; `nest` goes one step further and moves the `x_` keys an adopter invented
into the canonical node profiles of [chapter 3](03-format.md), `x_mirror`, `x_doc_cycle`, and `x_questionnaire`. The map
(`spec/kg-migrate-nest.schema.json`) has one rule per profile. A rule applies to the node that has its `when` key, and
each field of the profile comes from one source: `const` (a fixed value), `move` (an `x_` key that leaves the node), or
`copy` (any key, which stays, such as `verified_at`). A source can go through `match` (a regex with one group, read as
ECMA-262 reads it: `\w` and `\d` in ASCII, `\s` with the Unicode spaces, `.` without line breaks, `$` only at the end of
the text; what the two engines read differently is broken input, and a value with a character beyond U+FFFF goes to the
reviewer) and through a value table, `values` for exact values and `prefixes` for the longest matching prefix. With
`raw: true`, the original value of each moved key that had text beyond the code (it came in by a prefix, or the regex
cut part of it) stays in `<profile>.x_raw`; an exact value of the table does not. A key moved through `match` or
`prefixes` loses the text the code leaves out, so such a rule needs `raw: true` (the map is broken input without it):

```yaml
nest_version: "1"
nest:
  - into: x_mirror
    when: x_board_status
    fields:
      system: {const: board}
      state: {move: x_board_status}
      ref: {copy: verified_against, match: "/t/([a-z0-9]+)$"}
      url: {copy: verified_against}
      synced_at: {copy: verified_at}
  - into: x_doc_cycle
    when: x_issuer
    raw: true
    fields:
      issuer: {move: x_issuer}
      state: {move: x_in_force, values: {in force: in_force}, prefixes: {"in force (": in_force}}
```

Nothing is guessed. A node goes to the reviewer, untouched, when a value has no code in the table, when the source of a
required field is missing, when the node already has the profile, when the profile it would get fails the profile's
SHOULD schema (a `synced_at` that is not a date, a `state` outside the enum), when the node is written in flow style
(`{...}`), when its `when` key is null, when a value is `.nan` or `.inf`, or when the text edit of that node would not
reread the same (a moved value with an anchor `&x` or an alias `*x`). The plan tries the text edit of the whole file
once, and splits it only when it fails, so a node it cannot edit goes to the reviewer there, and `--apply` writes the
others. `--apply` writes each file under the same checks as `keys`: the reread document must equal the old one with only
the moved keys and the new profiles, and the file must gain no MUST code or SHOULD warning. The line ending is kept,
comments outside the moved keys stay, and running it again changes nothing. Measured on a copy of an adopter's two
graphs (108 nodes with 168 such keys): 106 profiles built, 2 left for the reviewer (two `x_in_force` values with free
text the map did not cover), both files written with the same verdict as before.

### `methods`: the Portuguese class alias becomes the English one

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py methods plan                                  # what would change, and the tail
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py methods apply --confirmed-out confirmed.tsv --manifest-out swaps.tsv   # writes the swaps
```

Since v4.16 the class of `provenance.method` has a canonical English form (`measurement`, `reading`, `judges`,
`derived`, `testimony`), and the five Portuguese ones (`medição`, `leitura`, `juízes`, `derivado`, `testemunho`) are
accepted as aliases. Since contract v4.21 the alias warns (`form.deprecated.node.provenance.method`); `methods` lets each
owner migrate their own corpus, mechanically. It swaps only the class at the start of the value: the detail
after `: ` stays byte for byte, colons and accents included, and so do comments and the line's quoting style. The set of
ten classes is checked against the pattern of the release's SHOULD schema, and a contract that changes the list makes
the run broken input (rc 2), never a guessed swap.

- **The tail is only pointed out, never rewritten:** a value that starts with a quote inside the string
  (`"'medição: x'"`), a class outside the list, no `: ` after the class, uppercase in the class (`Medição: x`), a
  detail that is empty or starts with a space (`leitura:  x`), and a class with a decomposed accent (NFD). The plan
  counts it by reason.
- **The reviewer gets, untouched,** a node in flow style (`{...}`), an anchor (`&p`) or alias (`*p`) on the
  `method`, on the whole `provenance`, on the node or on the `nodes` list, a merge key (`<<`) in the node or in the `provenance`, a block
  scalar (`|` or `>`), and a value whose text does not carry the alias as written (an escape such as `\u00e7`): one
  text edit there would change more than one node, and the plan has to predict the apply.
- **`plan` writes nothing** and prints each swap, the counts by class and by graph, the tail, and what goes to the
  reviewer; `--json` gives the same as data, with the tail's code in `reason` and the readable sentence in
  `message`. The universe is the one the other subcommands read, with the same excludes.
- **`apply` writes file by file, by text,** under the same checks as `keys`: the reread document must equal the old one
  with only `provenance.method` changed, each new value must be the old one with the prefix swapped, only `method` lines
  may change, and the file must gain no MUST code or SHOULD warning. The report counts the SHOULD warnings that fall
  (none under the current contract, which accepts the alias). The line ending is kept, and running it again changes
  nothing.
- **`--confirmed-out FILE.tsv`** writes `graph`, `id`, and `status` of each `confirmed` node touched (in `plan`, the
  proposed swaps; in `apply`, the ones written), the list a pull request that edits a graph shows.
- **`--manifest-out FILE.tsv`** (only in `apply`, since 4.50) writes `graph`, `id`, `old` and `new` of each swap
  written, the receipt for the pull request. The gate does not need it: `kg_gate.py --touched` already counts the bare
  class swap as no change, so a node whose only change is the swap does not bring its old debt into the pull request.
  Both outputs refuse, with rc 2 and before anything is written, a path that is one of the graphs read: the same path resolved (a symlink, a `..`) or the same file (a hardlink, or the name in another case on a file system that does not tell case apart).

rc 0 when the plan comes out or `apply` finishes; rc 1 when a file was refused (by `apply`, or by either one for mixed
line endings, with the reason in `refused` in the `--json`); rc 2 on broken input. Run on a copy
of this product's own corpus (37 graphs read): 1,230 aliases swapped in 21 graphs (412 `testemunho`, 333 `leitura`,
264 `juízes`, 157 `medição`, 64 `derivado`), 1 value in the tail, 1,138 `confirmed` nodes touched, and the conformance
suite and every graph's verdict unchanged.

### `dates`: the unquoted ISO dates get quotes (4.69)

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py dates plan     # file:line, key and value of each date, and what goes to the reviewer
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py dates apply    # writes the quotes
```

`yaml.unquoted-date` warns once per file, so a large graph with one bare date and one with three hundred look the same.
`dates` finds each unquoted ISO value (`YYYY-MM-DD`, with or without a time) in a date place of the contract and puts
double quotes around the value alone: the comment, the indentation, the rest of the line and the line ending stay. A
date place is a key where the MUST or SHOULD schema of the release defines a date, matched by its **path**, never by
the name alone: `meta.baseline`, `meta.review_after`, a node's `verified_at` and `valid_from`, the `window` of
`x_measurement`, and the others. The same name inside your own `x_` field (`x_kpi.baseline`) or in an edge
(`from`, `to`) is not a date. `YYYY` and `YYYY-MM` get quotes only where the schema takes a partial date (`valid_from`).

- **The reviewer gets, untouched,** a date in flow style (`{...}` or `[...]`), with an anchor or an alias, a block
  scalar, a value of a date place that is not a date (or only a year where the place takes a full date), an unquoted
  date outside a date place (your own `x_created`, an `x_` field, an edge) or used as a key, and a year or a year and
  month under a key named like a contract date outside its place (`x_kpi.date: 2026`).
- **`plan` writes nothing**; `--json` gives the rows (`file`, `line`, `key`, `value`, `action`, `reason`) and the counts.
- **`apply` writes file by file** under the same checks as `methods`: the reread document must equal the old one with
  only those values as text, only their lines may change, and the file must gain no MUST code or SHOULD warning. The
  report counts the SHOULD warnings that fall and the files with `yaml.unquoted-date` before and after. Running it
  again writes nothing.

rc 0 when the plan comes out or `apply` finishes; rc 1 when a file was refused; rc 2 on broken input. Run on a copy of
the 7 graphs of this product's corpus that had the warning: 320 dates quoted, 4 for the reviewer (the adopter's own
`x_created` and `x_updated` in `meta`), the warning down from 7 files to 2, 5 SHOULD warnings fewer, and a second
`apply` that wrote nothing.

### `format`: a graph moves from `.kg.yaml` to `.kg.json`, and who cites it follows (4.56.0)

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py format --to json docs/graph/product.kg.yaml           # the plan
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py format --to json --apply docs/graph/product.kg.yaml   # writes it
```

The same data model has two serializations, and each graph lives in one of them. Converting a graph by hand breaks its
citers: an `external_edges` end, a `trace` or a `verified_against` that names `docs/graph/product.kg.yaml` now points
at a file that is gone, and `kg_validate.py --corpus` fails them with `integrity.dangling-external`. `format` does the
move and the follow-up together:

- **The graph goes through the contract's parse** (the canonical document, with JSON keys), is written as JSON, and is
  read back by the reader in the JSON profile; the document must come back equal. A value JSON cannot hold (NaN,
  infinity, a lone surrogate) refuses the graph, and so do a destination `.kg.json` that already exists and a graph
  that git does not track or that has uncommitted changes (the `.kg.yaml` leaves, so git must hold exactly what leaves).
  Comments do not go to JSON: the plan counts the graph's lines that start with `#` (an approximate count, since a
  `#` line inside a block scalar also counts).
- **Every citer in the tracked corpus is rewritten by text:** any string value of a tracked `.kg.yaml` or `.kg.json`
  that starts with the old path, alone, followed by `#`, or followed by `:` and a digit (a `trace` line), also in the
  `<repo>:<path>` form with this repository's name (the last part of the `origin` URL, or `--repo-name`). Each
  occurrence is tried alone and kept only if it changes exactly that one string, so comments and quoting stay. A path
  in the middle of prose, or followed by `:` and text, stays as written and is counted, and the files outside the graphs
  that mention the path (docs, workflows) are listed for review by hand. A `trace` with a line number keeps the number,
  which pointed into the YAML file: the plan counts those for review.
- **The gate runs on every file touched, before and after,** with the corpus: neither the converted graph nor any citer
  may gain a MUST code or a SHOULD warning (the `yaml.*` codes of the YAML profile are left out on both sides). A citer
  that cannot be rewritten (a pointer written with an escape or a line continuation, one shared through a YAML anchor,
  a vendored folder, uncommitted changes, so that git can restore it) or a file that would fail refuses the graphs it
  cites, and the plan runs again without them, so a refused graph leaves no citer half rewritten.
- **`plan` (the default) writes nothing;** `--apply` writes the citers, moves the graph with `git mv` and writes the
  JSON body, so the tracked corpus sees the `.kg.json` at once and git keeps the old `.kg.yaml`. Every `git mv` runs
  before any other write, after a check that every citer and destination folder accepts writes. If a move or a write
  fails (a locked index, a full disk), everything is undone: the citers go back to their original text and the graphs
  move back. If the undo itself fails, the error names what stayed moved and how to restore it. Several graphs in one call may cite each other, and their pointers move together.
  `--json` gives the plan as data.

rc 0 when the plan comes out or `apply` finishes with nothing refused; rc 1 when `apply` refused a graph; rc 2 on broken
input (a file that is not a `.kg.yaml`, one outside `--root`, or a `git mv` that failed). A citer that does not parse
and mentions the path, or holds a backslash, goes to the reviewer. Run on a copy of this product's own corpus on
2026-11-19: the main graph alone moved with 29 citers rewritten (117 lines, each differing only in the path), all 49
working graphs at once
moved with no pointer to a `.kg.yaml` left behind, and in both cases every one of the 842 tracked graphs kept its
verdict and codes under `--corpus`; with the citers left unrewritten, 26 of them fail with `integrity.dangling-external`.
