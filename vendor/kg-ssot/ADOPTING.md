# Adopt the KG-SSOT contract

**English** | [Português (Brasil)](ADOPTING.pt-BR.md)

This guide is for a repository that keeps `.kg.yaml` graphs and wants to validate them against the formal contract:
the two-level JSON Schema 2020-12 (MUST and SHOULD), the conformance suite, and the reference reader. As an adopter,
you pin a **tag** of this repository and vendor the release surface with a script. You never copy the contract by
hand, and it is never shared code.

## What the release contains

The list lives in [`spec/release.json`](spec/release.json):
- contract v4, the current one (`spec/kg-contract-v4.schema.json` and `spec/kg-contract-v4.should.schema.json`);
- the conformance suite (`spec/conformance/`);
- the reference reader (`tools/kg_validate.py`, `tools/kg_conformance.py`);
- the gate (`tools/kg_gate.py`) and the vendor tool (`tools/kg_vendor.py`);
- the language of the human output (`tools/kg_i18n.py` and the pt-BR catalog in `locale/`): English by default,
  Brazilian Portuguese with `KG_SSOT_LANG=pt-BR` or a `pt_BR` locale;
- the gated store (`tools/kg_store.py`), for programs that write graphs: it only writes what the contract passes
  ([manual, chapter 5](docs/manual/05-tools.md));
- the reference MCP server (`tools/kg_mcp.py`), so a model can judge and write graphs through the contract, over stdio
  or local HTTP;
- the provenance exporter to PROV-O in JSON-LD (`tools/kg_prov_export.py`);
- the pinned dependencies (`tools/requirements.txt`: Python 3.12 or later with PyYAML and jsonschema). Each file
  carries its sha256, and pip checks it at install time; `--require-hashes` makes the install fail if the file ever
  loses its hashes;
- the PyPI package recipe (`packaging/python/`): the build script, the listing README, and the build tools pinned by
  hash. The same kit ships on PyPI as `kg-ssot`, to use as a library, a command, or an MCP server. For the gate in CI,
  vendoring by tag is still the recommended channel;
- the JS reader (`tools/runners/ajv/`) and the npm package recipe (`packaging/npm/`): the same reader ships on npm as
  `kg-ssot`, with the contract validator precompiled, for Node and React Native/Expo. In the vendor they travel as a
  recipe: to use the JS reader, install the package (`npm install kg-ssot`). An `npm install` or a build inside the
  vendor leaves extra files, and `kg_vendor.py check` reports them;
- the MCP Bundle recipe (`packaging/mcpb/`): the reference MCP server packaged for clients such as Claude Desktop,
  which install the `kg-ssot` package with `uv`, and the `server.json` template for the MCP Registry
  (`packaging/mcp-registry/`). These are recipes in the vendor too;
- this guide, `README.md`, and the product manual (`docs/manual/`), which explains the format, the contract, and the
  tools;
- `llms.txt` (an index for AI agents) and `llms-full.txt` (the whole documentation in one text, generated from the
  release files);
- the license (`LICENSE`, Apache-2.0) and `NOTICE`, which states its scope.

If a collector of yours records external events (an e-mail, a webhook, a chat message) as nodes, write them in the
recommended shape of `x_event` ([manual, chapter 3](docs/manual/03-format.md#recording-an-external-event-recommended-shape-not-normative)).
It is not normative: the gate does not judge it, and your verdicts do not change.

If you record planned changes to a system, a policy or a process (planned, communicated, applied, verified, reverted),
write them in the recommended shape of `x_change` ([manual, chapter 3](docs/manual/03-format.md#recording-a-planned-change-recommended-shape-not-normative)),
the sibling of `x_event`. It is not normative either.

All of it is **Apache-2.0**, including the suite's `.kg.yaml` cases. Beyond copyright, Apache-2.0 grants a patent
license from the author and the contributors over what they contributed. That license ends for anyone who sues
claiming that the contract infringes a patent. If you write your own reader, you can use the contract and the suite,
commercially too, as long as you keep `LICENSE` and `NOTICE`.

On the maintainer's side, a hygiene check that does not ship verifies this list in CI:
- every entry is covered by a tracked file;
- the tag is `kg-ssot-v<version>` (up to 4.3.0, `contract-v<version>`; the old tags remain valid);
- the contract it names is the current one;
- no release file has a private reference.

As an adopter, you only use `update` and `check`.

## 1. Vendor the release

> **The tag name changed in 4.3.1:** from `contract-vX.Y.Z` to `kg-ssot-vX.Y.Z`, so the tag names the product in the
> adopter's stamp too. Nothing else changes: the old tags still exist, and your next update only changes the `--tag`
> string.

The public repository is `https://github.com/marciocar/kg-ssot`: each of its commits is a release, with its tag. It keeps
its own history, so a tag points there to a different commit than in the development repository, with byte-identical
files; the commit in the vendor stamp is the public repository's. The
first time, clone it outside your repository and run the vendor tool from the root of your repository (the adopter):

```bash
git clone https://github.com/marciocar/kg-ssot ../kg-ssot
python3 -I -B ../kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.19.1 --dest vendor/kg-ssot
```

To update, run it from the vendor, with `--source` required. It takes a path or a URL, and a URL becomes a
throwaway bare clone. Inside the vendor, the git repository is the adopter's, which does not have the tag:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.19.1 --source https://github.com/marciocar/kg-ssot
```

The published tags are listed by `git ls-remote --tags https://github.com/marciocar/kg-ssot`.

- **Reading:** the vendor tool reads the tag with `git archive`, never the working tree. Names are literal: a `*` in a
  file name does not become a glob.
- **What the release accepts:** regular files only. A symlink in the tag is broken input.
- **Swap:** the default `--dest` is `vendor/kg-ssot`. The directory is swapped by rename and is never left half
  written. A file that left the release disappears.
- **What the vendor tool refuses to replace:**
  - a directory without a stamp, because it never deletes someone else's directory;
  - a vendor that differs from its stamp, unless you pass `--force`. This keeps a local edit from vanishing
    silently.
- **Minimal profile:** if you only run the gate and the check, you can vendor the `gate` profile with
  `--profile gate`. It has 21 files: the contract (MUST and SHOULD), `release.json`, the reader, the gate, the reader of
  the kg-mcp area policy that the gate's `--classification-floor` uses (`tools/kg_policy.py`, since 4.52.0), the
  vocabulary lint that the house-codes check of an Onion-adopted repository imports (`tools/kg_vocab.py`, since
  4.53.0), the vendor tool, the trace check with the query module it imports and its output schema (`tools/kg_trace.py`,
  `tools/kg_query.py`, and `spec/trace.schema.json`, since 4.25.1), the vector module the query imports only for
  `--semantic` and its pinned requirements (`tools/kg_vector.py` and `tools/requirements-vector.txt`, since 4.26.0), the rhythm report that the reader's `--rituals` and the gate's `--rituals-overdue` import, with the pinned extra that expands its calendars (`tools/kg_rituals.py` and `tools/requirements-rituals.txt`, since 4.55.0), the language module and its catalog (`tools/kg_i18n.py` and `locale/pt_BR/LC_MESSAGES/kg-ssot.po`),
  `requirements.txt`, this guide, `LICENSE`, and `NOTICE`. The conformance suite stays out, so `kg_conformance.py` and
  the `spec/conformance/README.md` that this guide cites do not come along. The stamp records the profile, `check`
  verifies only what the profile brought, and the next update **inherits** the profile from the stamp
  (`--profile full` goes back to the whole release).
  If you are on a tag earlier than `contract-v4.1.1`, migrate in two steps, because the old vendor tool does not know
  `--profile`: first the normal update to 4.1.1, then the update with `--profile gate`.
- **Stamp:** `vendor/kg-ssot/.kg-ssot-version` keeps the tag, the commit, and the sha256 of each file.
- **The stamp marks the vendor (public rule since 4.20.0):** a folder with `.kg-ssot-version` is the KG-SSOT vendor,
  wherever it lives, and no file inside it is one of your graphs. The tools that read a repository (`kg_gate.py`,
  `kg_query.py`, `kg_vocab.py`, `kg_migrate.py`, and `kg_diff.py --from`) leave it out by default, and
  `--no-default-excludes` brings it back; a stamp at the root of what is read does not count, so reading the vendor
  folder itself reads its graphs. The store
  (`kg_store.py`) reads its own area and does not apply the rule; the MCP server over it (`kg_mcp.py`) does, since
  4.79.0, with the same defaults and `--exclude` / `--no-default-excludes` as `kg_query.py`.
  A tool of your own that walks your graphs can follow the same rule with `kg_validate.find_vendor_dirs(root)` and
  `kg_validate.in_vendor(path, dirs)`, instead of a fixed `vendor/` path.
- **Commit:** the vendor tool does not commit. In a PR of its own, you commit the whole directory with the stamp.

## 2. Write the baseline

At the adopter's root, **in this order**:

```bash
pip install --require-hashes -r vendor/kg-ssot/tools/requirements.txt         # or the venv from the environment note below
git add vendor/kg-ssot                                       # before the gate: it only measures tracked files
python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update      # writes the .kg-ssot/gate/ folder
```

The gate measures the `.kg.yaml` files that git tracks (`git ls-files`, read from the working tree). A file that is
not in git yet is left out. By default, `*/fixtures/*` and `docs/materials/*` are excluded, and so is the KG-SSOT vendor
itself, any folder with the `.kg-ssot-version` stamp (since 4.19.1; the 4.19.0 vendor brings an example graph outside
`fixtures/`). That is why
`git add vendor/kg-ssot` comes before `--update`: with the vendor tracked, the baseline you write is the same one CI
measures after the commit. A graph of yours that you have not added yet also needs `git add` first.

`--exclude GLOB` is repeatable and adds to those patterns. The glob is `fnmatch` over the relative path, and `*`
crosses `/`. `--no-default-excludes` turns the patterns off, and then the vendor's fixtures, broken on purpose, enter
the corpus.

The baseline is the `.kg-ssot/gate/` folder:
- `contract.json`: the contract identity (the name of the MUST schema and the sha256 of both schemas).
- `graphs/<meta.id>.json`: one record per graph, with the MUST codes it carries (the inherited debt) and the count of
  each SHOULD warning. The name is the `meta.id`, so a `git mv` does not change the record. A `meta.id` that repeats
  (even only in case, like `Foo` and `foo`, which macOS and Windows do not tell apart), that does not fit in a file
  name, or that is a Windows device name (`con`, `com1`) goes by the hash of the path.
- `accepted/`: one accepted regression per file, with its reason.

Nothing aggregated is written: the graph count and the debt per code come from the records. Two branches that touch
different graphs touch different files, and the git merge does not conflict. Commit the whole folder.

**Environment note.** On a system with PEP 668 (Ubuntu 24.04 and later, among others), `pip install` outside a venv
is refused (`externally-managed-environment`). Install the dependencies in a venv and run the kit with its Python:

```bash
python3 -m venv .venv && .venv/bin/pip install --require-hashes -r vendor/kg-ssot/tools/requirements.txt
echo .venv/ >> .gitignore                                    # the venv stays out of git
.venv/bin/python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
```

On GitHub Actions with `actions/setup-python`, the `pip install` in the CI step works without a venv.

### Read what fails

After the comparison, the gate lists each graph that fails the MUST level with its codes (`new`, `regressed`, or
`inherited`) and the SHOULD debt per code. To see the occurrences in one graph, run the reference reader without
`--schema`: it uses the same contract and the same vocabulary as the gate (`parse.*`, `form.*`, `integrity.*`,
`yaml.*`), with the count of each code:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/my-graph.kg.yaml
# FAIL docs/my-graph.kg.yaml
#   MUST   form.required.node.provenance ×1 · yaml.forbidden-key-on ×1
#   SHOULD form.required.node.verified_at ×1 · integrity.testimony-in-prod ×1
# · 1 files; 0 pass the MUST; 1 with a SHOULD warning (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

To find out **which node or edge** each code comes from, add `--where`. The default output stays the same; each
occurrence gets a line with its place, and each MUST occurrence gets the fix below it:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --where docs/my-graph.kg.yaml
# FAIL docs/my-graph.kg.yaml
#   MUST   form.required.node.provenance ×1 · yaml.forbidden-key-on ×1
#   SHOULD form.required.node.verified_at ×1 · integrity.testimony-in-prod ×1
#     MUST   form.required.node.provenance  nó C_RETRY_SAFE
#            → Add provenance with source, locator, and method; with no recoverable source, change the status to unverifiable.
#     MUST   yaml.forbidden-key-on  aresta #2 (C_X -> Q_A)
#            → Replace on: with trigger:.
#     SHOULD form.required.node.verified_at  nó C_RETRY_SAFE
#     SHOULD integrity.testimony-in-prod  nó C_SLA_99
# · 1 files; 0 pass the MUST; 1 with a SHOULD warning (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

The place is data, so it does not change with the output language: `nó <id>`, `aresta #<n> (<from> -> <to>)`,
`meta`, `topo` (the top level), or `arquivo` for what has no finer place (the parse error, `.nan`/`.inf`, and the
unquoted date).

rc 0 means every file passes the MUST level, 1 means some file fails, and 2 means broken input.

### The `on:` key on an edge becomes `trigger:`

`yaml.forbidden-key-on` is an edge with the `on:` key. It has been forbidden since v1 because a YAML 1.1 reader (the
default PyYAML, among others) reads `on` as the boolean `true`, so the referenced event looks orphaned to that reader
while another reader passes it. The trigger of a `TRANSITIONS` edge is written `trigger:`, and the integrity check
accepts `trigger` as a reference to the event:

```yaml
- from: ST_IDLE
  to: ST_BUSY
  edge_type: TRANSITIONS
  trigger: EV_START      # was: on: EV_START
```

The change is mechanical (only the key name), and it removes the code from the graph. If it comes after the baseline,
the gate shows the gain and asks you to lock it in with `--update`.

## 3. The CI step

On GitHub Actions, the whole workflow, in `.github/workflows/kg-ssot.yml`:

```yaml
name: KG-SSOT
on:
  pull_request:
  push:
    branches: [main]
permissions:
  contents: read
jobs:
  kg-ssot:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
        with:
          fetch-depth: 0  # the gate reads the commit that wrote an old baseline (contract-carried debt)
      - uses: actions/setup-python@v6
        with:
          python-version: '3.12'
      - name: KG-SSOT contract (intact vendor + per-graph gate)
        run: |
          pip install --require-hashes -r vendor/kg-ssot/tools/requirements.txt
          python3 -I -B vendor/kg-ssot/tools/kg_vendor.py check --dest vendor/kg-ssot
          python3 -I -B vendor/kg-ssot/tools/kg_gate.py
```

On another CI, the step is the same: Python 3.12 or later, the pinned dependencies with `--require-hashes`, and the
two commands.

**`check`** fails (rc 1) when a vendor file was edited, deleted, or added. That includes bytecode in a
`__pycache__`, which would swap the reader without changing the source, and symlinks. The kit's scripts do not write
bytecode when they run as scripts. But a tool of yours that **imports** a kit module writes that module's `.pyc` into
the vendor's `__pycache__`, because Python compiles a module before running it, and the next `check` fails. That is
why every command in this guide uses `python3 -I -B`, and why code that imports the kit should run with `-B` or
`PYTHONDONTWRITEBYTECODE=1`.

You do not customize the contract in your repository: a change you need goes back to the product as an issue in the
public repository and becomes a case or a contract decision.

Limit: the stamp vouches for itself. `check` catches an accidental edit, but not someone who edits a file and
recomputes the stamp. Review of the adopter's PR catches that, because the stamp diff is in plain sight.

**The gate** fails (rc 1) when:
- a graph outside `failing` fails the MUST level, including a new graph;
- a graph in `failing` gains a MUST code it did not have;
- the debt of a SHOULD code goes up, or a new code appears;
- the contract changed: the name of the MUST schema, or the sha256 of the schemas because of a new tag. The comparison
  still runs against the old baseline, and you write the new baseline with `--update` in the same PR.

At the MUST level, the comparison is per graph: fixing one graph does not make up for breaking another. The SHOULD
debt is per code, a total across graphs. Removing a warning from one graph and adding the same warning to another is
a tie.

**Touched nodes.** `kg_gate.py --touched <base>` is a separate mode for CI, next to the ratchet: it needs no baseline
and fails (rc 1) only when a node touched since the common ancestor of `<base>` and `HEAD` carries
`integrity.bare-decision` or `integrity.superseded-without-successor`. Touched means a new node, a node with any field
changed (`verified_at` and `verified_against` alone do not count, so a freshness round pays no debt, and since 4.50 neither does the `provenance.method` class swapped between the Portuguese alias and the canonical English class, in both directions, with the detail identical, so a `kg_migrate.py methods apply` batch does not fail on old debt), and a node that gained the debt in the diff, by losing the edge that reached it. So
old debt stays accepted until someone works on that node. It reads the working tree and needs the history: on GitHub
Actions, `fetch-depth: 0`; otherwise rc 2. A graph renamed with its `meta.id` is not touched; a node moved to another
graph counts as new there. In a pull request, pass the target branch (`origin/main`); on a push to the default branch,
`HEAD^1`, because there `origin/main` is `HEAD` and nothing is measured. It reads tracked `.kg.yaml` files only, and it
does not replace the ratchet: a graph that already fails the MUST level can hide a node (a repeated id, no id). If a
graph did not parse at the base, all of its nodes count as new. In a criss-cross merge, git picks one of the ancestors.

**Cited sources.** `kg_gate.py --sources` also runs the source check of `kg_trace.py check --strict-sources` on the
`.kg.yaml` graphs the gate measures, with the gate's excludes (not the `kg_trace` ones: the gate does not leave out
`testdata/` or `__snapshots__/`, for example) and with the vendor left out. A `.kg.json` is not checked here; run
`kg_trace.py check --strict-sources` for it. It fails (rc 1) when a `provenance.sha256` does not match the bytes of the
cited file, when a `node_sha256` does not match the cited node, when a locator read by its `scheme` is not found, or when
the cited file is gone from git. In the ratchet mode it checks the whole corpus; with `--touched`, only the changed graphs
and the nodes, in any graph, whose cited source changed since the ancestor, so an old stale hash in a graph that nobody
touched, with a source nobody touched, does not fail the pull request.

Only a file that git tracks is read, and what is read is its blob in the index, never the disk, so the `sha256` you cite
is the one of the blob (`git show :<path> | sha256sum`), as in 4.48.0, and not the one of a checkout with `autocrlf`: a tracked file the CI
rewrites before the tests is judged by its versioned content, and a local edit is not judged until `git add`. A source
that is not in the index is missing, whether or not the file exists on disk, so the rc never says whether a path
exists: a cited file you forgot to `git add` fails, and so do a file the CI generates and an ignored file (leave those
graphs out with `--exclude`). A file in a submodule that is not checked out, a tracked link that leaves the root or
points into `.git`, and a path with a `.git` segment in any case or a `.` or `..` segment are counted as not checked.
None of them is read, so a node cannot turn a file the CI created, or `.git/config`, into a yes or no in the log. A
source the pull request deletes or renames is missing too. If a source you cite lives in a submodule or an ignored folder, leave those graphs out with
`--exclude`. The gate does not go to the network: a URL source is not read (`kg_trace.py check --with` reads one at a
pinned commit). The `· --sources` line counts each kind apart: URL, absolute path, not readable from git (submodule, link), form-only scheme,
out of form (scheme, locator, or hash), and other. A node with no `scheme`, `sha256`, or `node_sha256` is not judged.

It is off by default, so an adopter that does not turn it on pays nothing; one that does pays one read of each cited
file. There is no baseline for it, and it does not go with `--update`: a hash that is already stale fails the ratchet
mode on the first run, so run it once locally before adding it. In the CI step above, the last line becomes
`python3 -I -B vendor/kg-ssot/tools/kg_gate.py --sources`.

**Debt per node.** Per graph, a spread-out improvement shows up as a regression: fixing 3 occurrences in one graph and
creating 1 in another counts as +1 graph. Since `contract-v4.2.0`, `kg_gate.py --update --granularity node` counts and
locks the SHOULD debt per occurrence, summed across all graphs. The baseline keeps the granularity, and the gate uses
it without the option again; `--granularity graph` goes back to the default. Switching is not a regression: on the run
that switches, the debt is compared at the baseline's granularity, and `--update` only asks for a reason if it really
got worse. The MUST level stays per graph at both granularities. An occurrence is per node or edge for most codes; the
ones that apply to the whole file (`yaml.unquoted-date`, `form.range.top.nodes`) count 1 per graph.

A gain passes and asks you to lock it in: the graph left `failing` because it was fixed, or the debt went down. A
deleted graph does not count as a fix: the gate says it left the corpus, and it says when the corpus shrinks, so the
PR shows the removal. To lock it in, run `kg_gate.py --update` in the same PR.

About `--update`:
- with no baseline yet, it writes the first one (rc 0);
- with a regression and no `--accept-regression "<reason>"`, it refuses (rc 1) and writes nothing;
- with the reason, it writes, and the reason stays in the baseline (one file in `accepted/`; accepted regressions
  accumulate).

**rc 0:** nothing got worse, or the vendor is intact. **rc 1:** something got worse, or the vendor differs from its
stamp. **rc 2:** broken input, which never passes as green:
- in `kg_gate.py`:
  - `--repo` is not a git repository;
  - the baseline is missing (without `--update`), unreadable, or out of format. In the folder: `contract.json` with
    `contract` and `contract_sha256` as text and, optionally, `granularity` as `graph` or `node`; each record in
    `graphs/` with `graph` (the path), `id` (text or null), `must` as [codes], and `should` as code → integer > 0. In
    the file from before 4.16.0: `contract` as text, `failing` as path → [codes], `debt` as code → integer ≥ 0,
    `accepted_regressions` as a list and, optionally, `granularity`;
  - a `.kg.yaml` could not be read.
- in `kg_vendor.py`:
  - `--source` is not a git repository, the tag does not exist, or its `spec/release.json` is missing, unreadable, or
    declares another tag;
  - a release entry covers no file, or a member of the tag is not a regular file;
  - the stamp is missing, unreadable, or out of format;
  - in `update`: the destination is not a vendor, or it is an edited vendor without `--force`, or `--source` is
    missing inside a vendor, or `--ref` names no commit of `--source`.

Since 4.24, a vendor brought by `update --ref` (the bench before a tag) is not a release: `check` and `kg_gate.py`
give **rc 1** on it unless you pass `--allow-unreleased`, and the gate never writes the baseline from one. Keep that
option in the bench command, never in the CI that guards your releases.

Before the commit (since 4.70): `kg_gate.py --staged` judges what the git index carries, the staged graphs and the
graphs that cite them by `external_edges`, in a pre-commit hook; the mirror brings `.pre-commit-hooks.yaml` for the
pre-commit framework (manual, chapter 5, "Check what the commit carries"). It does not replace the CI step.

## 4. Update the tag

The PR that changes the tag does three things:
1. runs `kg_vendor.py update` with the new tag, `git add vendor/kg-ssot` (the gate only measures tracked files), and
   `kg_vendor.py check --dest vendor/kg-ssot --index`, which verifies what the commit will carry. Since 4.8.1, the
   vendor brings its own `.gitattributes` (`* -text`), so the repository's line-ending rule does not rewrite the
   release bytes in the index. If you come from a tag earlier than 4.8.1, run `update` twice (the note below
   explains);
2. runs `kg_gate.py` and explains in the PR any difference that shows up;
3. writes the baseline with `--update` when the contract changes its identity. Since 4.16.0, this is not required:
   with no changed verdict, the gate passes with a `· identity` warning, and the `--update` can come later.

From 4.47.0 on, add `--verify-attestation` to the update to refuse a tree that does not match the manifest the release
attested; it needs `gh` and the network ([manual, chapter 6](docs/manual/06-adoption-and-ci.md)). In a sandbox where
the user cache (`.cache` in the home directory) is read-only, run it with `XDG_CACHE_HOME` pointing to a writable directory, since `gh` writes the Sigstore
trust root there; if the data directory (`.local/share`) is read-only too, point `XDG_DATA_HOME` to a writable directory as well (seen in an adopter in 2026-11). The verification stays whole. Since 4.82.0, an update that brings such a tag in unverified says so on stderr, unless you pass `--no-verify-attestation`; the stamp and `check` show it. When the Sigstore verifier of `gh` does not start, the update says so instead of reporting a failed release.

The 4.82.0 and the 4.83.0 have no attestation: their owner signed the manifest with an SSH key. If your stamp records an attestation, a plain update
to one of them is refused, and that is right: follow "A release signed with an SSH key" in the
[manual, chapter 6](docs/manual/06-adoption-and-ci.md), and never `--no-verify-attestation` as a shortcut.

A new SHOULD warning raises the debt by design. The contract's ramps (SHOULD today, MUST later) arrive this way, as a
measured commitment.

From contract v4.28 on, the baseline records the contract version and a hash per node. With such a baseline, a
SHOULD code that a later contract starts to emit, on a node that did not change (its content and the edges that
touch it), is contract-carried debt: the gate reports it on its own line, it is not a worsening, and `--update`
records it without `--accept-regression`; it may only fall. A changed or new node is charged as before. The update
to v4.28 meets a baseline written before: in the `.kg-ssot/gate/` folder, with the git history (`fetch-depth: 0` in
CI), the gate reads the graphs from the commit that last wrote the baseline and the contract version from the kit's
table of published identities (`spec/kg-contract-identities.json`), so the v4.28 warnings on nodes unchanged since
that commit need no `--accept-regression`, with the vendored kit or the package. Only these cases go with
`--accept-regression "<reason>"` once, as before, and the gate says why: the single file `--baseline X.json`, a
shallow clone, a baseline changed since its commit or in no commit, and an identity outside the table. Either way, the `--update` of
that PR writes the new baseline.

From `contract-v4.0.x` to `contract-v4.1.x`, no verdict changes: four SHOULD warnings come in (a stamp without a
target, testimony in PROD, verification before the fact, and a decision without an origin; the table is in
[`spec/conformance/README.md`](spec/conformance/README.md)). If the SHOULD debt goes up (by design, when the corpus has
what the new warnings flag), that PR's `--update` goes with `--accept-regression "<reason>"`; if it does not, the
`--update` writes the new identity without a reason.

From `kg-ssot-v4.7.x` to `kg-ssot-v4.8.0`, the sha256 of the schemas does not change, and no MUST verdict on a
`.kg.yaml` changes. Three SHOULD warnings come into `.kg.yaml`, the points of the JSON profile on a ramp:
`yaml.unsafe-integer` (an integer outside ±(2^53−1)), `yaml.lone-surrogate` (a lone surrogate), and
`yaml.depth-over-128` (more than 128 nested collections). A graph that has one of them gains a new debt code, and
`kg_gate.py` fails until the `--update` with `--accept-regression "<reason>"`, or until the graph is fixed. 4.8.0 was
measured on the 454 `.kg.yaml` files of one adopter repository and on this repository's, and none of them triggers
the new warnings.

From `kg-ssot-v4.8.0` to `kg-ssot-v4.8.1`, neither the contract nor the reader changes. The vendor tool changes:
`update` writes `vendor/kg-ssot/.gitattributes` with `* -text`, and the stamp starts verifying it. In 4.8.0, a
repository with a line-ending rule for `*.json` (`*.json text eol=lf`, for example) normalized in the index the two
suite fixtures that have CRLF on purpose, and `kg_vendor.py check` failed on a fresh checkout, like CI's, even though
it passed on the working tree.

**From any tag earlier than 4.8.1, run the update twice.** `update` runs through the `kg_vendor.py` already in the
vendor, and the one from an earlier tag brings 4.8.1 without writing `.gitattributes`. The 4.8.1 `check` reports
this ("run the update again"). The second `update`, now with the new kit, writes the file without needing `--force`.
After `git add`, `check --index` confirms that the index holds the release bytes. Another way is to run the update
once, from the clone of the tag (`../kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.8.1 --dest vendor/kg-ssot`).
A rule of your own for the vendor in the root `.gitattributes` (`vendor/kg-ssot/** -text`) still works and can stay.

From `kg-ssot-v4.53.0` to `kg-ssot-v4.54.0`, contract v4.24 comes in, SHOULD only: no graph that passed fails, and no MUST
verdict changes. **One behavior change comes first:** an area policy with `levels` must give a ceiling to every shared
area (the canonical area and each group, so every area a role reads). A policy that leaves one out, which loaded in
4.53.0, is now invalid (`ceilings: with levels, every shared area has a ceiling; without one: AREAS`): the `kg-mcp`
does not start with it (rc 2), one already running closes on the next reload, and `kg_gate.py --classification-floor`
stops with `GATE BROKEN` (rc 2), even if you use the policy only for the floor. Before you update, give every shared
area a ceiling; for an area that should serve every level you know, use the last of `levels`. A policy without `levels`
is unchanged. To pin the policy, print its digest with `python3 -I -B vendor/kg-ssot/tools/kg_policy.py digest FILE`
(with the package, `python3 -m kg_ssot.kg_policy digest FILE`), commit it to a file, and pass the same
`--area-policy-digest @FILE` (or `sha256:HEX`) to `kg_gate.py` and to `kg_mcp.py`, both on this release: a policy with
another digest stops the gate (rc 2) and keeps the server from starting. Two gate options are new and off by default,
both with `--area-policy`: `--classification-cites` fails a graph that cites, in a structured field, a tracked graph of
a higher level, and `--classification-downgrade` fails a drop of a graph's level against the base (`--touched`, or
`--base REF` in the ratchet mode) without its entry in `meta.x_downgrade`, the new canonical profile of the trail
(`from`, `to`, `reason`, `approved_by`, `ref`, `date`), approved by someone other than whoever changed the level. The
SHOULD schema changes, so the gate prints the `· identity` notice on the first run and passes (unless
`--strict-identity`), and `kg_gate.py --update` records the new identity. A graph that already carries an
`x_downgrade` out of form, or on a node, gets a SHOULD warning that a baseline per graph or per node sees as new debt:
fix the form (manual, chapter 3), or record it with the reason, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
--accept-regression "contract v4.24: the downgrade trail, debt that already existed"`. A graph without the key sees
nothing new. One check is tighter: `kg_trace.py` (and so `kg_gate.py --sources`) now reads a trace or a
`provenance.source` without the `<>` around it and without the `kg-node://` prefix, and stops at a `?`, so such a value
that names a missing file is now `missing` (rc 1) where before it went unjudged. The vendor brings no new tool: the full
release adds the 25 conformance cases of `spec/conformance/fixtures/latest/form/downgrade/`, and the `gate` profile keeps its 19 files. If you classify by sensitivity, read the rule that chapter 6 now declares ("Who
reads through what"): a reader who is not a developer reads only through the `kg-mcp` over HTTP behind an
authenticating proxy, and the command-line tools, `kg_audit.py`, and the `kg-mcp` over stdio or with a single store
read every level, so give them only to developers.

From `kg-ssot-v4.55.0` to `kg-ssot-v4.56.0`, contract v4.26 comes in, SHOULD only: no graph that passed fails, and no MUST
verdict changes. The new canonical profile is `x_processing_purpose`, in `meta`: the purpose of processing of the data
the graph holds, as a list of pointers to a vocabulary with a pinned version (`ref`, `scheme`, `release`, `label`),
judged only by its form, with no catalog of purposes in the contract (manual, chapter 3). The SHOULD schema changes, so
the gate prints the `· identity` notice on the first run and passes (unless `--strict-identity`), and `kg_gate.py
--update` records the new identity. A graph that already carries an `x_processing_purpose` out of form, or on a node,
gets a SHOULD warning that a baseline per graph or per node sees as new debt: fix the form, or record it with the
reason, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.26: the purpose of
processing, debt that already existed"`. A graph without the key sees nothing new. One tool gains a subcommand and
changes no verdict: `kg_migrate.py format --to json` moves a graph from `.kg.yaml` to `.kg.json` and rewrites the
pointers of the graphs that cite it, with the gate before and after on every file touched (manual, chapter 5). The
vendor brings no new file, and the `gate` profile keeps its 21 files. The full release adds the 42 conformance cases of
`spec/conformance/fixtures/latest/form/purpose/` (the suite goes from 745 to 787), and the links of the README and of the
Brazilian Portuguese manual that a vendored copy could not resolve are fixed.

From `kg-ssot-v4.56.0` to `kg-ssot-v4.56.1`, the contract does not change. The gate now measures the tracked `.kg.json`
graphs as it measures the `.kg.yaml` ones, in every mode. A repository without `.kg.json` sees nothing new. One that
tracks `.kg.json` outside fixtures, the vendor and `docs/materials` sees new graphs on the first run: those that pass
MUST without SHOULD debt are recorded by `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update`; for one that raises
the debt or fails MUST, fix it or record it,
`python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "the .kg.json graphs entered the gate: debt
that already existed"`. To keep a file out on purpose, use `--exclude GLOB`.

From `kg-ssot-v4.82.0` to `kg-ssot-v4.83.0`, nothing is required for the gate: the contract (v4.37), its identity and
the verdicts are the same, and there is no ratchet debt to accept. `kg_gate.py`, `kg_validate.py --corpus` and `kg_ask.py --root` have one new notice, on stderr and with the same exit
code: when git tracks no graph in the folder although it has graph files. With the full release vendored and tracked, its own graphs count, and the notice does not show. `spec/release.json` declares `verdicts_changed: true` because the code of the gate and the validator changed; only that notice did. What you gain, in the full release: `tools/kg_texts.py`, a word index of the
private texts your nodes cite, kept outside git, and the field `unreadable` in `kg_ask.py`, which names what it could not
read (manual, chapter 5). If a script reads the exit code of `kg_ask.py`: when no node could be read because of that, it is now
`2` instead of `1` (with `--index-vectors`, instead of `0`). The full vendor brings one new file, `tools/kg_texts.py`. In the `gate` profile there is no new file, and
`ADOPTING.md`, `spec/release.json`, `tools/kg_gate.py`, `tools/kg_validate.py`, `locale/` and the table
`spec/kg-contract-identities.json` (which gains the tag 4.83.0 on the 4.37 identity) change. This release is signed with an SSH
key and has no GitHub attestation: bring it with the steps in the manual, chapter 6, "A release signed with an SSH key". It has no package: PyPI, npm, GHCR, the MCP Registry and the MCPB file stay at 4.80.0, and so does the `rev` of the pre-commit hook.

From `kg-ssot-v4.81.0` to `kg-ssot-v4.82.0`, nothing is required for the gate: the contract (v4.37), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. What you gain: once this kit is
in your repository, an update that brings in a tag from 4.47.0 on without verifying its attestation says so on stderr, with the
command that verifies it (`--no-verify-attestation` silences it), and the stamp keeps the reason in `attestation_status` (manual,
chapter 6). A plain update to 4.82.0 run from the kit in your repository still runs the old one: it verifies nothing and does not say so. In the full release, `kg_ask.py` lists in `unmatched_terms` the
question words that no node has in its label, id or narrative (manual, chapter 5). The vendor brings one new file, `tools/kg_release_verify.py`. In the `gate`
profile, that file is new, and `ADOPTING.md`, `spec/release.json`, `tools/kg_vendor.py`, `locale/` and the table `spec/kg-contract-identities.json`
(which gains the tag 4.82.0 on the 4.37 identity) change. This release is signed with an SSH key and has no GitHub
attestation: bring it with the steps in the manual, chapter 6, "A release signed with an SSH key".

From `kg-ssot-v4.80.0` to `kg-ssot-v4.81.0`, nothing is required for the gate: the contract (v4.37), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. What you gain is a
new tool in the full release, `tools/kg_ask.py`: a short answer to a question about your graphs, citing the node, or
an abstention with exit code 1 when nothing matches well enough (manual, chapter 5). Its hybrid options
(`--vectors`, `--local-rerank`) are off by default and not measured yet against their criterion (in the
tuning set, on the questions it answered, a p95 of 6.03 s with `--vectors` and 9.09 s with `--vectors --local-rerank`, a
new process per question); they need the `vector` extra, and
`kg_ask.py --fetch-cross-encoder` brings the pinned cross-encoder. Its cache goes to `$XDG_CACHE_HOME/kg-ssot/ask/`,
never to your repository. macOS is not tested. It is not in the `gate` profile, so a vendor with `--profile gate` does
not bring it. In the `gate` profile, `ADOPTING.md`, `spec/release.json` and the table
`spec/kg-contract-identities.json` (which gains the tag 4.81.0 on the 4.37 identity) change, and the vendor brings no new file; the full release gains `tools/kg_ask.py`. Bring the release with
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.81.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.79.0` to `kg-ssot-v4.80.0`, nothing is required for the gate: the contract (v4.37), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. What you gain is a
new tool in the full release, `tools/kg_index.py`: a derived, read-only SQLite index of your graphs, with `build`,
`export`, `delta`, `apply` and `recipe` (manual, chapter 5). It never writes to your graphs, and `kg_query.py` and the
MCP server do not read it; using it is optional, and the snapshot goes wherever `--out` says, so keep it out of git.
macOS is not tested. It is not in the `gate` profile, so a vendor with `--profile gate` does not bring it. In the
`gate` profile, `ADOPTING.md`, `spec/release.json`, `locale/` (the Portuguese messages of the new tool) and the table
`spec/kg-contract-identities.json` (which gains the tag 4.80.0 on the 4.37 identity) change, and the vendor brings no
new file; the full release gains `tools/kg_index.py`, `spec/index-snapshot.schema.json` and
`spec/index-delta.schema.json`. Bring the release with
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.80.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.78.0` to `kg-ssot-v4.79.0`, nothing changes for the gate, and **one behavior change comes in the
reference MCP server** (`kg_mcp.py`): it leaves out the same paths as `kg_query.py --root`. By default `vendor/*`,
`fixtures/*`, `*/fixtures/*`, `docs/materials/*` and every folder with the vendor stamp are invisible to `kg_list`,
`kg_get`, `kg_query`, `kg_terms` and `kg_history` (`kg_get` of an excluded path answers "not found" and says the path
is excluded), and `kg_write` / `kg_delete` there are refused. `--exclude GLOB` (repeatable) adds patterns, and
`--no-default-excludes` drops the defaults and the stamp rule. **If you keep graphs of your own under `vendor/`,
`fixtures/` or `docs/materials/` and serve them through the MCP server, add `--no-default-excludes`** to the server's
command line (or to the client configuration that starts it). In the MCP Bundle (Claude Desktop), turn on the
extension setting **Include vendor and fixtures** instead: the bundle does not take command-line options. `kg_validate`
and the judgment of each write keep the whole store as the corpus, and `--max-graphs` still counts the excluded
graphs. A second fix: `--read-only` no longer writes anything (with `--backend git` it used to add
`.kg-store.lock` to `.git/info/exclude` and create that file at the root), and `--init` with `--read-only` has no
effect. The contract (v4.37), its identity and the verdicts are the same, the gate prints no new notice, and there is
no ratchet debt to accept. In the `gate` profile, `ADOPTING.md`, `spec/release.json`, `locale/` (the Portuguese
messages of the server) and the table `spec/kg-contract-identities.json` (which gains the tag 4.79.0 on the 4.37
identity) change, and the vendor brings no new file; in the full release, `tools/kg_mcp.py`, `tools/kg_store.py` and
`packaging/mcpb/` change. Bring the release with
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.79.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.77.0` to `kg-ssot-v4.78.0`, nothing is required for the gate: the contract (v4.37), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. What you gain is a
new tool in the full release, `tools/kg_change.py`: a change plan by node id for `.kg.yaml` files, with `check` (the
diff and the MUST verdict, without writing), `apply` (all the files or none, with a receipt) and `revert` (back to the
bytes before, with the same sha256). The recipe, the operations and the limits are in the manual, chapter 8. Using it
is optional; if you do, add `.kg-change/` (where the receipts go) to your `.gitignore` unless you mean to keep them.
It is not in the `gate` profile, so a vendor with `--profile gate` does not bring it. In the `gate` profile,
`ADOPTING.md`, `spec/release.json`, `locale/` (the Portuguese messages of the new tool) and the table
`spec/kg-contract-identities.json` (which gains the tag 4.78.0 on the 4.37 identity) change, and the vendor brings no
new file; the full release gains `tools/kg_change.py`. Bring the release with
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.78.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.76.0` to `kg-ssot-v4.77.0`, contract v4.37 comes in, SHOULD only: no graph that passed
fails, and no MUST verdict changes. An external event recorded on a node gets a canonical node profile, `x_event`, with
the names of the CloudEvents 1.0 core, judged only when present (manual, chapter 4): `id`, `source`, `specversion` and
`type` are required, in text that is not empty, and a missing one warns as `form.required.node.x_event.<attribute>`,
an empty one as `form.range.node.x_event.<attribute>`; `time`, `subject`, `datacontenttype` and `dataschema` are
optional, in text that is not empty; `time` is an RFC 3339 date-time in quotes (otherwise
`form.pattern.node.x_event.time`, and `yaml.unquoted-date` without quotes); a `null` attribute, which means absent in
CloudEvents JSON, warns as `form.type.node.x_event.<attribute>`. The profile is open and does not check duplicates: the
same `source` and `id` with a different `x_jti` in `provenance` is a legitimate resend. When an adapter writes the
event, keep three cares: the payload (`data`, `data_base64`) stays out of the node, with a pointer (`provenance.locator`
or an `x_` key; `dataschema` stays for the schema) and a `sha256` if needed; `source` is never a machine path; and
`time` is a quoted string. The SHOULD contract changes, so the gate prints the `· identity` notice once, and
`python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` records the new identity. The new codes look only at the node
itself, so they are inherited debt on an intact node (`INHERIT_SINCE` 4.37), not a regression. Where the gate cannot
inherit (a node you change, a shallow clone, a single `--baseline X.json`), a baseline per graph or per node sees an
`x_event` out of form as new debt: fix the profile, or record it with the reason, `python3 -I -B
vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.37: the external event profile, debt that
already existed"`. A graph without the key sees nothing new. Measured on 2026-12-14, no tracked graph of this
repository outside the suite, nor of the core at its head of that day, uses `x_event` as a key. The vendor brings no
new file; the full release gains 13 conformance cases (the suite goes from 1087 to 1100). `strict-1` does not change.
**This is a security release.** With PyYAML up to 6.0.4, three paths of the release build base-60 integers: the
human output of `kg_validate.py` on the command line (its `check()`, also under `--spike`), the projection check of `kg_trace.py` (the front
matter of a page) and `kg_migrate.py` (its profile file). A hostile YAML with long sexagesimal numbers then costs
quadratic CPU: measured on a 480 KB graph, 25.0 s against 1.7 s for a control of the same size. The gate, the
`--format json` output and the MCP server parse through the YAML 1.2 core profile and do not build them. The OCI image
of 4.76.0 carried 6.0.4. The pinned dependencies move to PyYAML 6.0.5 (`tools/requirements.txt`), which fixes
CVE-2026-142207. What to do, by channel: with pip, `pip install -U kg-ssot` brings PyYAML 6.0.5, because the package now
requires `PyYAML>=6.0.5` (if you pin PyYAML yourself, move the pin to 6.0.5); with the vendor, reinstall the venv
with `--require-hashes -r vendor/kg-ssot/tools/requirements.txt`; with the image, pull the 4.77.0 one (the one of
4.76.0 carried 6.0.4); the Claude Desktop extension and the pre-commit hook (`kg-ssot-pre-commit`) install `kg-ssot==4.77.0` and get
the same floor; the npm
package does not use PyYAML (its reader is JavaScript, on `ajv` and `yaml`), so nothing changes there.
`spec/release.json` declares `class: security`, with `contract_changed` and `verdicts_changed` true and the CVE in
`advisories`. In the `gate` profile, the SHOULD schema, `tools/kg_validate.py`, `tools/kg_gate.py`, `locale/`,
`tools/requirements.txt`, `ADOPTING.md`, `spec/release.json` and the table `spec/kg-contract-identities.json` (which
gains the 4.37 identity with the tag 4.77.0) change, and the vendor brings no new file. Bring the release with
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.77.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.75.0` to `kg-ssot-v4.76.0`, nothing is required for the gate: the contract (v4.36), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. What changes is the
vocabulary of `change.scope` in `spec/release.json`: its first token also accepts `release`, for a change to the
release's own metadata, and this release uses it (`feature`, scope `release change.scope`). If your update tool checks
that first token against a closed list, add `release` (see [Read the change class](#read-the-change-class-since-4750)).
The tools and their output do not change. In the `gate` profile, `ADOPTING.md`, `spec/release.json` and the table
`spec/kg-contract-identities.json` (which gains the tag 4.76.0 on the 4.36 identity) change, and the vendor brings no new
file. Bring the release with
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.76.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.74.0` to `kg-ssot-v4.75.0`, nothing is required for the gate: the contract (v4.36), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. What changes is
metadata for a tool that automates updates: `spec/release.json` gains a `change` object with the class of the release
(this one declares `feature`, with `contract_changed` and `verdicts_changed` false), described in
[Read the change class](#read-the-change-class-since-4750) and in the manual, chapter 6. The tools and their output do
not change. In the `gate` profile, `ADOPTING.md`, `spec/release.json` and the table `spec/kg-contract-identities.json`
(which gains the tag 4.75.0 on the 4.36 identity) change, and the vendor brings no new file. Bring the release with
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.75.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.73.0` to `kg-ssot-v4.74.0`, nothing is required for the gate: the contract (v4.36), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. What changes is in the
full release, outside the gate: in `xlsx`, `kg_audit --view profile` writes a value that is text matching the
contract's decimal (`"340.00"`) as a numeric cell, with the text's own decimal places as the format, so a price table
sums in the spreadsheet (manual, chapter 5). A YAML number, text that is not decimal, text with a leading zero in the integer part (`"007"`, a code that would lose its zeros) and a decimal beyond what Excel
keeps (more than 15 significant digits or more than 30 decimal places) stay text; `csv` and `json` do not change. In
the `gate` profile, `ADOPTING.md`, `spec/release.json` and the table `spec/kg-contract-identities.json` (which gains
the tag 4.74.0 on the 4.36 identity) change, and the vendor brings no new file. Bring the release with
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.74.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.72.0` to `kg-ssot-v4.73.0`, contract v4.35 comes in, SHOULD only: no graph that
passed fails, and no MUST verdict changes. The price table item gets a canonical node profile, `x_price_item`, with only
the core that a decision sealed on 2026-12-11 settled (manual, chapter 4): `price`, `unit_amount` and `flat_amount`,
in the profile and in each item of `tiers`, go as decimal text in quotes, in the major unit of the currency, and a bare
number warns as `form.type.node.x_price_item.<field>`, text that is not decimal as
`form.pattern.node.x_price_item.<field>`; `price_currency` is the ISO 4217 code in capitals, and otherwise warns as
`form.type|pattern.node.x_price_item.price_currency`. The profile is open: other keys are free, and the source goes in
`provenance`. The SHOULD contract changes, so the gate prints the `· identity` notice once, and
`python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` records the new identity. The new codes look only at the node
itself, so they are inherited debt on an intact node (`INHERIT_SINCE` 4.35), not a regression; the gate now counts
every occurrence of a code in a node when it decides the inheritance, so a node whose tiers all carry a bare number is
inherited whole. **Correction:** this also fixes a false `PIOROU` 0 → 1 on an intact node for inherited codes that
repeat in a node, such as `form.type.node.x_decision.rejected.item` (since v4.32). If you already use the key `x_price_item` with numbers, quote them when you next touch the node.
Measured on 2026-12-11, no tracked graph of this repository outside the suite and the test fixtures, nor of the core at
its head of that day, uses `x_price_item` as a key. The vendor brings no new file; the full release gains 15
conformance cases (the suite goes from 1068 to 1083). `strict-1` does not change.
In the same release, contract v4.36 comes in, also SHOULD only: an `x_verification` with `external_truth` in text that
is not empty and no `external_relation` warns as `form.required.node.x_verification.external_relation`, in any verdict,
because without that key `integrity.verification-diverged-without-third-party` (v4.34) cannot fire. The single
`--update` above records the identity of both versions. The code looks only at the node itself, so it is inherited
debt on an intact node (`INHERIT_SINCE` 4.36); when you next touch such a node, declare `external_relation`
(`third_party`, `organization` or `self`). Measured on 2026-12-11, no node of a tracked graph of this repository
outside the suite, nor of the core at its head of that day, carries `x_verification.external_truth`. The full release
gains 4 more cases (the suite goes from 1083 to 1087). In the `gate` profile, the SHOULD schema, `tools/kg_validate.py`,
`tools/kg_gate.py`, `locale/`, `ADOPTING.md`, `spec/release.json` and the table `spec/kg-contract-identities.json`
(which gains the 4.36 identity with the tag 4.73.0) change, and the vendor brings no new file. Bring the release with
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.73.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.71.0` to `kg-ssot-v4.72.0`, nothing is required for the gate: the contract (v4.34), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. What changes is in the
full release, outside the gate: `tools/kg_audit.py` gains `--view profile --profile <key>`, which lays any `x_` profile
out as a spreadsheet derived from the graph, one row per node that has the profile and one column per key of it, in
xlsx, csv, json and human (manual, chapter 5). The use case is a price table: each billed item is a node with an `x_`
profile, and the spreadsheet never drifts from the graph. The json output has its own schema,
`spec/audit-profile.schema.json`, new in the full release. In the `gate` profile, `locale/`, `ADOPTING.md`,
`spec/release.json` and the table `spec/kg-contract-identities.json` (which gains the tag 4.72.0 on the 4.34 identity)
change, and the vendor brings no new file. Bring the release with `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py
update --tag kg-ssot-v4.72.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.70.0` to `kg-ssot-v4.71.0`, contract v4.34 comes in, SHOULD only: no graph that
passed fails, and no MUST verdict changes. The verification profile (`x_verification`, v4.33) learns whose the
external truth is and why a check stayed unverifiable, by a decision sealed on 2026-12-11 that draws on the
international standards on auditing for audit evidence and external confirmations, ISA 500 and ISA 505 (manual, chapters 3 and 4):
two optional keys, `external_relation` (`third_party`, `organization` or `self`) and `unresolved_reason` (text that is
not empty), and one reader warning, `integrity.verification-diverged-without-third-party` (the verdict `diverged` with
a non-empty `external_truth` and `external_relation` `self` or `organization`: that source does not refute on its own,
so `divergence` says what else the refutation stands on, or the confidence goes down). Without `external_relation`,
nothing warns (until v4.36). **One code is traded for
another:** `form.exclusive.node.x_verification` leaves, and `external_truth` with the verdict `unverifiable` and no
`unresolved_reason` now warns as `form.required.node.x_verification.unresolved_reason`. The SHOULD contract changes,
so the gate prints the `· identity` notice once, and `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` records
the new identity. The new codes look only at the node itself, which the node hash covers, so they are inherited debt
on an intact node (`INHERIT_SINCE` 4.34), not a regression, and the removed code leaves `INHERIT_SINCE`. If your
baseline keeps debt per code, it sees `form.exclusive.node.x_verification` disappear and
`form.required.node.x_verification.unresolved_reason` appear on the same node. If it still reports that as worse, add
`unresolved_reason` to the profile, or record it with the reason, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py
--update --accept-regression "contract v4.34: the unresolved reason replaces the exclusive warning, debt that already
existed"`. Measured on 2026-12-11, no tracked graph of this repository outside the suite and the test fixtures, nor of
the first adopter at its head of that day, carries `external_truth` with the verdict `unverifiable` or uses
`external_relation`, so nobody gets new debt today. The release also fixes `tools/kg_gate.py --staged`, which broke
with rc 2 on an excluded graph in the git index that is not UTF-8: now such a graph is not judged, as in the full mode,
and a judged graph that cites it through `external_edges` and loses the end still fails. The vendor brings no new file.
In the `gate` profile, the SHOULD schema, `tools/kg_validate.py`, `tools/kg_gate.py`, `locale/`, `ADOPTING.md`,
`spec/release.json` and the table `spec/kg-contract-identities.json` (which gains the 4.34 identity with the tag
4.71.0) change; the full release gains 17 conformance cases and loses 1 (the suite goes from 1052 to 1068). Bring the
release with `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.71.0 --source
https://github.com/marciocar/kg-ssot`. `strict-1` does not change.

From `kg-ssot-v4.69.0` to `kg-ssot-v4.70.0`, nothing is required for the gate: the contract (v4.33), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. Two things change for
you. `tools/kg_gate.py` gains `--staged`, the pre-commit mode: it judges what the git index carries, the staged graphs
and the graphs that cite them by `external_edges`, and never reads the disk; the mirror carries a
`.pre-commit-hooks.yaml` for the pre-commit framework (manual, chapter 5, "Check what the commit carries"). And the
human output of `tools/kg_query.py --fields` shows each field asked for on an indented line under the node; the JSON
and the brief form do not change. In the `gate` profile, `tools/kg_gate.py`, `tools/kg_query.py`, `locale/`,
`ADOPTING.md`, `spec/release.json` and the table `spec/kg-contract-identities.json` (which gains the tag 4.70.0 on the
4.33 identity) change, and the vendor brings no new file. Bring the release with `python3 -I -B
vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.70.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.68.0` to `kg-ssot-v4.69.0`, nothing is required for the gate: the contract (v4.33), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. What changes for you
is two behaviors of `tools/kg_validate.py`. First, `--json OUT` now refuses a destination that ends in `.kg.yaml` or
`.kg.json`, or that is one of the files read (the same path resolved, or a hardlink): it is rc 2 and nothing is written,
where before the graph was replaced by the spike report without a warning; a folder that does not exist is rc 2 with a
message, instead of a traceback with rc 1. A script that wrote the report over a graph, or into a folder it had not
created, now fails: point `--json` to a report file in a folder that exists. Second, the `message` of
`integrity.dangling-from`, `-to`, `-trigger` and `-on` changes text, also in the `--format json` verdict; the `code`
and the rc do not change, so a script that decides by `code` sees nothing, and one that compared the `message` text
must compare the `code` instead. The reader also gains `--explain CODE` (it explains one code without reading any
file), and `spec/kg-query-recipes.json` gains the recipe `dissect-triggers` (19 recipes); outside the `gate` profile,
`tools/kg_migrate.py` gains `dates plan|apply` and the MCP `kg_schema_help` takes a `node_type` (manual, chapters 5 and
9). In the `gate` profile, `tools/kg_validate.py`, `locale/`, `spec/kg-query-recipes.json`, `ADOPTING.md`,
`spec/release.json` and the table `spec/kg-contract-identities.json` (which gains the tag 4.69.0 on the 4.33 identity)
change, and the vendor brings no new file. Bring the release with `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py
update --tag kg-ssot-v4.69.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.67.0` to `kg-ssot-v4.68.0`, nothing is required for the gate: the contract (v4.33), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. Exit codes of
`tools/kg_query.py` change: an unknown `--edge-type` (a type that is neither in the contract's `edge_type` enum nor used
by the corpus) was rc 0 with only the center node and is now rc 2, with the value and the valid list; lower case is
read as the type, with a warning on stderr, and `--edge-type` on a query that walks no edge is refused (rc 2) instead of
ignored, while `--edges --edge-type`, rc 2 until now, now filters the edges. A script that called `kg_query` with such a type and expected rc 0 now fails: fix the type, or drop the option where no edge is walked. `kg_query` also
gains named recipes (`--recipe`, from `spec/kg-query-recipes.json`), `--ids-file` and `--exclude-ids-file`, number
comparisons in `--where`, and `--format brief` (manual, chapter 5). In the `gate` profile, `tools/kg_query.py`,
`locale/`, `ADOPTING.md`, `spec/release.json` and the table `spec/kg-contract-identities.json` (which gains the tag
4.68.0 on the 4.33 identity) change, and the vendor brings one new file, `spec/kg-query-recipes.json`. Bring the release
with `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.68.0 --source
https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.66.2` to `kg-ssot-v4.67.0`, nothing is required for the gate: the contract (v4.33), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. The reader explains
more. Every MUST code of the conformance suite now comes out with a `hint` (manual, chapter 6); the hint of the five
`strict-1` codes shows below the warning in `kg_validate.py --where`, and `kg_gate.py --touched` prints the reader's
hint below each debt on a touched node. Only text is added: codes, keys and exit codes do not change, so a CI that
decides by `code` sees nothing new. The full release gains `spec/examples/`, a minimal graph per node type, which is
not in the `gate` profile. In the `gate` profile, `tools/kg_validate.py`, `tools/kg_gate.py`, `locale/`,
`ADOPTING.md`, `spec/release.json` and the table `spec/kg-contract-identities.json` (which gains the tag 4.67.0 on the
4.33 identity) change; the vendor brings no new file. Bring the release with `python3 -I -B
vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.67.0 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.66.1` to `kg-ssot-v4.66.2`, nothing is required for the gate: the contract (v4.33), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. It is a fix to
`tools/kg_store.py` (manual, chapter 5) and to the run log of `tools/kg_rituals.py`: both now split JSON Lines records
only at `\n`, so a U+2028, U+2029 or U+0085 inside a message no longer corrupts the store or hides a run, and the
store writes those three escaped. In the `gate` profile, `tools/kg_rituals.py`, `ADOPTING.md`, `spec/release.json` and
the table `spec/kg-contract-identities.json` (which gains the 4.33 identity of 4.66.1, with the tags 4.66.1 and 4.66.2)
change; the vendor brings no new file. Bring the release with `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update
--tag kg-ssot-v4.66.2 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.66.0` to `kg-ssot-v4.66.1`, nothing is required for the gate unless you run it with
`--strict-identity`, and no verdict changes: the contract stays v4.33, and the release surface no longer promises a v5
or a future MUST. There is no v5 planned (decided on 2026-11-28): the contract stays v4, with the optional `strict-1`
profile, which does not change. Only text changes: the descriptions of the SHOULD schema, of
`spec/kg-migrate-profile.schema.json` and of two fixture manifests, the hint of
`form.deprecated.node.provenance.method` in `tools/kg_validate.py` and its Brazilian Portuguese translation (with the translation of the `form.pattern` hint), this
guide, the manual and the conformance suite README. The contract identity is the sha256 of the bytes of both schemas,
so it changes while the contract version stays v4.33: the gate prints the `· identity` notice on the first run and
passes (unless `--strict-identity`), and `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` records the new
identity. There is no ratchet debt to accept. In the `gate` profile, the SHOULD schema, `tools/kg_validate.py`,
`locale/`, `ADOPTING.md`, `spec/release.json` and the table `spec/kg-contract-identities.json` (which gains the tag
4.66.0 on the 4.33 identity) change; the vendor brings no new file. Bring the release with `python3 -I -B
vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.66.1 --source https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.65.0` to `kg-ssot-v4.66.0`, nothing is required for the gate: the contract (v4.33), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. It is a fix to
`tools/kg_store.py` (manual, chapter 5), asked for by an adopter: several processes that open
`kg_store.open_store(..., init=True)` on the same new, nested root at the same time no longer fail. The root is created
with `exist_ok` (ancestors too), and the directory-and-not-a-symlink check still runs after it; in the git store,
`git init` runs under the store lock (`.kg-store.lock`), and whoever arrives after it finds the `.git` ready. The vendor
brings no new file. In the `gate` profile, only the table `spec/kg-contract-identities.json` changes, which gains the
4.33 identity with the tag 4.65.0 (the identity itself does not change); `tools/kg_store.py` is in the full release,
not in the `gate` profile. Measured on 2026-12-06 with 4 processes opening the same new root, 30 rounds per backend:
before, 30, 29 and 28 rounds failed on `disk`, `versioned` and `git`; after, 0 of 30 on each. Bring the release with
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.66.0 --source
https://github.com/marciocar/kg-ssot`.

From `kg-ssot-v4.64.0` to `kg-ssot-v4.65.0`, contract v4.33 comes in, SHOULD only: no graph that passed fails, and no
MUST verdict changes. It is the verification profile, asked for by an adopter that checks every inference over a data
set by an independent path before delivering it (manual, chapters 3 and 4): the node profile `x_verification`
(`method`, `independent_path` and `verdict` required, an optional `external_truth`, and `divergence`, required when the
verdict is `diverged`) on an `evidence` node, `form.exclusive.node.x_verification` for `external_truth` with the verdict
`unverifiable`, `form.misplaced.node.x_verification` on another node type, and two reader warnings,
`integrity.verification-without-delivery` and `integrity.verification-verdict-edge-mismatch`. The delivery is the edge
that leaves the verification (`SUPPORTS`, `REFUTES` or `TRACES_TO`), not a field. The vendor brings no new file. In the
`gate` profile, the SHOULD schema, `tools/kg_validate.py`, `tools/kg_gate.py`, the Brazilian Portuguese messages in
`locale/` and the table `spec/kg-contract-identities.json` (which gains the 4.32 identity with the tag 4.64.0) change;
the full release also gets 46 new conformance cases (the suite goes from 995 to 1041). The SHOULD contract changes, so
the gate prints the `· identity` notice once, and `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` records the
new identity. The form codes of `x_verification` and both warnings look only at the node itself and the edges that
leave it, which the node hash covers, so they are inherited debt on an intact node (`INHERIT_SINCE` 4.33), not a
regression, except an unknown key inside the profile (`form.unknown-key.node.x_verification.<name>`), which compares as
before. If a baseline per node still reports it as worse, fix the profile or record it with the reason, `python3 -I -B
vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.33: the verification profile, debt that
already existed"`. Measured on 2026-12-05, no tracked graph of this repository outside the suite nor of the first
adopter, at its pinned commit and at its head of that day, uses `x_verification`, so nobody gets new debt today. Bring
the release with `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.65.0 --source
https://github.com/marciocar/kg-ssot`. `strict-1` does not change.

From `kg-ssot-v4.63.0` to `kg-ssot-v4.64.0`, contract v4.32 comes in, SHOULD only: no graph that passed fails, and no
MUST verdict changes. It is the decision ledger, asked for by the first adopter, which records each decision of the day
as a dated node, in one graph per month per repository (manual, chapters 3 and 4): the node profile `x_decision`
(`decided_by`, `source_url`, `rejected` and `theme`, all required) on a `decision` node, `form.misplaced.node.x_decision`
on another node type, and one reader warning, `integrity.decision-theme-without-supersedes`. What a decision replaces is
the `SUPERSEDES` edge, not a field. The vendor brings no new file. In the `gate` profile, the SHOULD schema,
`tools/kg_validate.py`, `tools/kg_gate.py`, the Brazilian Portuguese messages in `locale/` and the table
`spec/kg-contract-identities.json` (which gains the 4.31 identity with the tag 4.63.0) change; the full release also
gets 49 new conformance cases (the suite goes from 946 to 995). The SHOULD contract changes, so the gate prints the
`· identity` notice once, and `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` records the new identity. The
form codes of `x_decision` look only at the node itself, so they are inherited debt on an intact node (`INHERIT_SINCE`
4.32), not a regression, except an unknown key inside the profile (`form.unknown-key.node.x_decision.<name>`), which
compares as before. The new warning is not inherited: it depends on the theme, the status and the edges of another
decision, so an intact decision that starts to warn because another decision of the same theme closed compares as before
and asks for `--accept-regression`, or for the missing `SUPERSEDES` edge. Measured on 2026-12-05, no tracked graph of
this repository outside the suite nor of the first adopter, at its commit of that day, uses `x_decision` or a `theme`
key, so nobody gets new debt today. Bring the release with `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag
kg-ssot-v4.64.0 --source https://github.com/marciocar/kg-ssot`. `strict-1` does not change.

From `kg-ssot-v4.62.0` to `kg-ssot-v4.63.0`, contract v4.31 comes in, SHOULD only: no graph that passed fails, and no
MUST verdict changes. It is the measurement node, asked for by the first adopter for the measured adherence of its
pipeline (manual, chapters 3 and 4): the node profile `x_measurement` (`metric`, `window`, `source`, an optional
`fp_sample` and `contestable_by`), three reader warnings, `integrity.measurement-without-rule`,
`integrity.measurement-window-inverted` and `integrity.measurement-fp-exceeds-sample`, and `provenance.scheme: receipt`,
judged by form only. The versioned rule (`x_criterion` and `x_measured_under`, v4.12) does not change. The vendor brings
no new file. In the `gate` profile, the SHOULD schema, `tools/kg_validate.py`, `tools/kg_gate.py`, `tools/kg_trace.py`,
the Brazilian Portuguese messages in `locale/` and the table `spec/kg-contract-identities.json` (which gains the tag
4.62.0 on the 4.30 identity) change; the full release also gets 65 new conformance cases (the suite goes from 881 to
946). The SHOULD contract changes, so the gate prints the `· identity` notice once, and `python3 -I -B
vendor/kg-ssot/tools/kg_gate.py --update` records the new identity. The three warnings and the form codes of
`x_measurement` look only at the node itself, so they are inherited debt on an intact node, not a regression. Two cases
compare as before and would ask for `--accept-regression`: an unknown key inside the profile
(`form.unknown-key.node.x_measurement.<name>`) and a `receipt` locator out of form
(`form.pattern.node.provenance.locator`). Measured on 2026-12-04, no tracked graph of this repository outside the suite
nor of the first adopter, at its commit of that day, uses `x_measurement` or `scheme: receipt`, so nobody gets new debt
today. Bring the release with `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.63.0 --source
https://github.com/marciocar/kg-ssot`. `strict-1` does not change.

From `kg-ssot-v4.61.0` to `kg-ssot-v4.62.0`, nothing is required for the gate: the contract (v4.30), its identity and
the verdicts are the same, the gate prints no new notice, and there is no ratchet debt to accept. It is a fix to the
`kg_trace projection` output of 4.60.0 (manual, chapter 5), reported by the first adopter when it moved its pin to
4.61.0. The vendor brings no new file. In the `gate` profile, `tools/kg_trace.py` changes, and so do its Brazilian
Portuguese messages in `locale/` and the table `spec/kg-contract-identities.json`, which gains the tag 4.61.0 (the
4.30 identity does not change); the full release also gets the new `spec/projection.schema.json`. Since 4.60.0, a page that declares the projection by `kg:` only also
fed `uncited`, `elsewhere`, `outside` and `superseded_cited`, mixed with the `projection_of` pages. Those entries now go
to `kg_uncited`, `kg_elsewhere`, `kg_outside` and `kg_superseded_cited`, with the same shape, and the four old keys hold
only `projection_of` pages again, as before 4.60.0. They are all warnings, so the rc does not change. If you read
`uncited`, `elsewhere`, `outside` or `superseded_cited` from the JSON of the projection to see `kg:` pages, read the
`kg_*` keys now. The four keys are additive in `kg-ssot.projection/1`, outside `required`; if you validate the output
against your own copy of `spec/projection.schema.json`, which has `additionalProperties: false`, update the copy, as in
4.60.0. Measured on 2026-12-02, rc 0 before and after, with the same pages: on the first adopter, at its commit of that
day and without `--with`, every entry of the four old keys came from `kg:` pages and moves (46 pages that cite no id, 123 ids elsewhere, 31
in another repository not read and 36 superseded or refuted); in this repository, 3, 62, 6 and 14 move, and 1, 8 and
14 `projection_of` entries stay in `elsewhere`, `outside` and `superseded_cited`.

From `kg-ssot-v4.60.0` to `kg-ssot-v4.61.0`, nothing is required: the contract (v4.30), its identity and the verdicts
are the same, the gate prints no new notice, and there is no ratchet debt to accept. The `gate` profile brings no new
file and keeps its 21 files. It closes the final lot of the v5 decision with candidates 4 and 11. Candidate 4, the short
factual label, was already the warning `form.range.node.label` (a SHOULD of the contract since v2, up to 280 characters
counted in Unicode code points): the limit does not change, so the count of labels above 280 is the same before and
after (2,160 nodes on the first adopter, at its commit of 2026-11-30; 220 nodes in 9 of the 51 graphs of this
repository). The full release adds 2 conformance cases to `spec/conformance/fixtures/latest/form/narrative/` (the suite
goes from 879 to 881): a label of 140 letters, each followed by a combining accent in the decomposed Unicode form (NFD),
has 280 code points and does not warn, and one more letter warns; a reader of your own that counts bytes, converts to
the composed form (NFC) or counts what a person sees as a character will fail one of them. Candidate 11 is
documentation only (manual, chapter 3): the direction of the `source_tier` scale is now written down. If you stamp a
tier, 10 is the strongest source and 3 or less is weak; tier 1 is not "primary source". Measured on 2026-11-30, about
one inverted reading in 3,366 nodes with a tier (2,040 on the first adopter, at its commit of that day, and 1,326 in
this repository); the destination of candidate 11 stays open with the maintainer.

From `kg-ssot-v4.59.0` to `kg-ssot-v4.60.0`, nothing is required: the contract (v4.30) and the verdicts are the same,
the vendor brings no new file, the gate prints no new notice, and there is no ratchet debt to accept. It is a tool
change, candidate 15 of the v5 decision (manual, chapter 5). `kg_trace projection` now reads the `kg:` key of a note or a
summary as the declaration of its projection: a page with `kg:` and no `projection_of`, which the scan used to skip, is
checked and counted in `kg_pages`. Nothing on it fails, so the rc does not change: an id that resolves in no graph of the
`kg:` goes to `kg_missing`, a `kg:` that names no graph that reads goes to `kg_unresolved`, a graph of the `kg:` that
`projection_of` does not list goes to `kg_mismatch`, and a page that only `kg:` brings in and that does not read (a front
matter that does not read or a body that is not UTF-8), or that has a malformed `projection_ignore` or
`projection_faithful`, goes to `kg_broken`, all warnings. Measured on 2026-11-30, rc 0 before and after: on the first adopter, at its commit of that
day, 1 page checked before and 174 after; in this repository, 48 and 73. The new pages also feed `elsewhere`, `outside`,
`uncited` and `superseded_cited`. The five keys are additive in `kg-ssot.projection/1`; if you validate the output
against your own copy of `spec/projection.schema.json`, which has `additionalProperties: false`, update the copy, as
with `superseded_cited` in 4.46.0. To make a page fail on a missing id, declare `projection_of`.

From `kg-ssot-v4.58.0` to `kg-ssot-v4.59.0`, contract v4.30 comes in, SHOULD only: no graph that passed fails, and no
MUST verdict changes. One reader warning from the v5 decision (manual, chapter 4). `integrity.inverted-supports` warns on
a `SUPPORTS` edge of the `edges` list that leaves a `claim`, `decision`, `rule` or `policy` and reaches an `evidence` of
the same graph; it is rare (9 edges in 4 graphs of this repository outside the fixtures of the conformance suite, and 47 edges in the core). The fix is to swap `from`
and `to`, or, when the `evidence` aggregates or restates the assertion, or the assertion only led to the measurement, to
use `TRACES_TO` from the `evidence` instead of the swap. An edge between graphs is not judged. The SHOULD contract
changes, so the gate prints the `· identity` notice once, and `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update`
records the new identity. The warning depends on the `node_type` of both ends of the edge, which a node's hash does not
see, so it is not inherited debt: where it appears, turn the arrow around, or record the debt once, `python3 -I -B
vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.30: inverted SUPPORTS edges"`. `strict-1`
does not change.

From `kg-ssot-v4.57.0` to `kg-ssot-v4.58.0`, contract v4.29 comes in, SHOULD only: no graph that passed fails, and no
MUST verdict changes. Two reader warnings from the v5 decision (manual, chapter 4). `integrity.trace-not-a-path` warns on
a `trace` with a command or prose instead of a path, a URL or a node; it is frequent (913 of the 3324 nodes of this
repository and 1673 of the 9507 nodes of the core, 18% to 27%), and the fix is to keep only the
anchor in `trace` and move how it was measured to `provenance.method` and the place inside the source to
`provenance.locator`. It is contract-carried debt: with the `.kg-ssot/gate/` folder and the git history (`fetch-depth: 0`
in CI), a node unchanged since the commit that wrote the baseline does not worsen and needs no `--accept-regression`; run
`python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` to record the new identity. `integrity.answered-question-open`
warns on a pending `question` that a settled node `SUPERSEDES`, or that a `decision` `done` `SUPPORTS` or `TRACES_TO`; it
depends on the status of another node, so it is not inherited debt. Where it appears, close the question (`done`), or,
if it really stays open, turn the edge around (the question `TRACES_TO` the decision it came from), or record the debt
once, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.29: answered questions
still open"`. The same command covers `integrity.trace-not-a-path` in the four cases where inherited debt does not apply
(the single file `--baseline X.json`, a shallow clone, a baseline changed since its commit or in no commit, and an identity
outside the table). `strict-1` does not change.

From `kg-ssot-v4.56.1` to `kg-ssot-v4.57.0`, contracts v4.27 and v4.28 come in, SHOULD only: no graph that passed
fails, and no MUST verdict changes (one exception in the gate: a touched node that already used an `x_valid_from_status`
key of its own next to `valid_from` now fails `--touched`). v4.27 brings the conditional synonym of `x_term` (`scope.level: condition` with
`scope.when`); v4.28 brings `x_valid_from_status` (`unknown` or `none`) and four warnings, among them
`integrity.web-evidence-without-valid-from` for a web evidence of impact 4 or more without `valid_from` (manual,
chapter 4). The gate gains the opt-in strict profile `strict-1` (`--touched BASE --profile strict-1`) and
`--profile-report`, and contract-carried debt (above): with the `.kg-ssot/gate/` folder and the git history
(`fetch-depth: 0` in CI), the new v4.28 warnings on nodes unchanged since the commit that wrote the baseline need no
`--accept-regression`, with the vendored kit or the package; run `python3 -I -B vendor/kg-ssot/tools/kg_gate.py
--update` to record the new identity and the per-node hashes. In the four cases that still ask for it (the single
file `--baseline X.json`, a shallow clone, a baseline changed since its commit or in no commit, and an identity
outside the table), fix the graphs or record the debt once, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
--accept-regression "contract v4.28: web evidence without valid_from, debt that already existed"`. The vendor
brings `spec/kg-contract-identities.json` and the strict profile files.

From `kg-ssot-v4.54.0` to `kg-ssot-v4.55.0`, contract v4.25 comes in, SHOULD only: no graph that passed fails, and no MUST
verdict changes. The new canonical profile is `x_ritual`, the agent ritual, on a `rule` or `policy` node, with its
calendar (an RFC 5545 RRULE in a strict subset, `dtstart`, and an IANA time zone), judged only by its form (manual,
chapter 3). The SHOULD schema changes, so the gate prints the `· identity` notice on the first run and passes (unless
`--strict-identity`), and `kg_gate.py --update` records the new identity. A graph that already carries an `x_ritual` out
of form, or on another node type, gets a SHOULD warning that a baseline per graph or per node sees as new debt: fix the
form, or record it with the reason, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression
"contract v4.25: the agent ritual, debt that already existed"`. A graph without the key sees nothing new. Two tools are
new and change no verdict: `kg_validate.py --rituals WHEN` lists the rituals per owner (open failure, never run, late,
by event, on time), reading the graph and, with `--runs`, the executor's run log in CloudEvents; and `kg_gate.py
--rituals-overdue`, off by default, fails an overdue ritual (run it in a scheduled job, since it reads the clock). The
calendar is expanded only with the new `rituals` extra (`tools/requirements-rituals.txt`, with hashes, or `pip install
"kg-ssot[rituals]"`). So the `gate` profile goes from 19 to 21 files (`tools/kg_rituals.py` and
`tools/requirements-rituals.txt`), and `update` brings them. The `kg-mcp` gains `--serve-ref` (serve exactly the tree
of a branch or a signed tag, with `--verify-signers` and `--serve-state`) and `--secret-file`. The full release adds
the 124 conformance cases of `spec/conformance/fixtures/latest/form/ritual/` (the suite goes from 621 to 745).

From `kg-ssot-v4.52.0` to `kg-ssot-v4.53.0`, nothing is required: the contract (v4.23) and the verdicts are the same, and
the full release brings no new file. The `gate` profile now carries `tools/kg_vocab.py`, which was already in the full
release, and has 19 files. One output can differ: `kg_audit.py` now checks the graphs the package reads with the
reference reader, and a graph among them that fails the MUST is broken input (rc 2, no package) instead of a package with
a false gap; a confirmed piece of evidence whose `verified_at` is not a date stops the package instead of showing an
`evidence-unstamped` gap.

From `kg-ssot-v4.51.0` to `kg-ssot-v4.52.0`, contract v4.23 comes in, SHOULD only: no graph that passed fails, and no MUST
verdict changes. It adds the disposal deadline of the whole graph, in `meta`: `x_dispose_by` (a calendar date),
`x_dispose_basis` (the basis, text that is not empty), and `x_hold` (a suspension with `reason` and `until`), judged
only by their form, never by the date coming due; on a node, the three keys warn as `form.misplaced.node.<key>`. A graph
that already used one of these names as a free `x_` key with another shape gets a SHOULD warning: a baseline per graph
or per node sees it as a new debt code, and the fix is the shape (manual, chapter 3), or, to record it as debt with the
reason, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.23: disposal profile
out of form, debt recorded"`. `kg_validate.py --due` lists the disposal that came due, the one held, and the conflict
with a node's `retain_for`; the lists show up only when they have something, so a scheduled job that reads the
`kg-ssot.due/1` JSON of a graph without the profile reads the same bytes; a report that carries the new lists does not
validate against the 4.51 schema, so a job that validates it brings the new `spec/due.schema.json`. A `days_late` of 0
now reads `(on the date)`. The date opens the disposal procedure, and no
tool deletes anything. The vendor brings one new file, `tools/kg_policy.py`, the pure reader of the kg-mcp area policy,
also in the `gate` profile, which now has 18 files. Opt-in: `kg_gate.py --classification-floor LEVEL --area-policy FILE`
fails a graph at the level or above, in the order of the policy's `levels`; it reads every tracked `.kg.yaml` and
`.kg.json`, the vendor included, so with the full release vendored add `--exclude 'vendor/kg-ssot/*'`; in CI it blocks the merge, not the entry
of the data, and the manual gives the pre-commit recipe with `--touched`.

From `kg-ssot-v4.50.0` to `kg-ssot-v4.51.0`, contract v4.22 comes in, SHOULD only: no graph that passed fails, and no MUST
verdict changes. It adds the `private-cite:<id>` marker for citing a node in a private repository from a public graph:
`private-cite:` and a random id of 22 to 43 base64url characters, one per citation (`kg_trace.py private-cite-id`
prints one), with the repository, commit, and path kept in a resolution table inside the private repository, never in
the graph, and with `provenance.node_sha256` left out. A `provenance.source` that starts with `private-cite:` and is out
of that form warns as `form.pattern.node.provenance.source`. No graph uses the marker before this version, so the
update itself brings no new debt. If your gate fails later, while you migrate citations, the fix is the id: write a
marker from `private-cite-id`. A baseline per graph or per node (`--granularity node`) sees that warning as a new SHOULD
debt code; to accept it as debt instead, with the reason, which keeps the ratchet against growth: `python3 -I -B
vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.22: private-cite marker out of form, debt
recorded while migrating"`, or your own gate's equivalent. The form does not prove randomness or uniqueness; the id
comes from `private-cite-id`. `kg_trace.py check` never reads the marker in form and never counts it as missing; its JSON
output gains `schemes.private_cite` and `skipped.private_cite` only when they are above 0. A value that starts with
`private-cite:` and is out of form is checked as an ordinary source and counts as missing, so `--strict-sources` and
`kg_gate.py --sources` fail on it. Opt-in: `kg_gate.py --private-repos FILE` fails a private repository cited without the
marker; FILE is private, one pattern per line (a URL prefix, `owner/repo`, or `repo@`; `#` starts a comment only at the
beginning of a line, and a pattern with a space or a `#` inside is rc 2), and the output names graph, node, and field,
never the pattern, with a key, node id, or graph path that contains a pattern masked. It searches values and keys,
after `%xx` decoding (once: double encoding is not covered) and NFC; look-alike characters are not covered, and a pattern
with an invisible format character (Unicode Cf) is rc 2. A YAML comment in a graph that parses is not read, and it does
not read a `.kg.json`, nor, by default, the fixtures, `docs/materials/`, and the vendor, nor what `--exclude` leaves out
(manual, chapter 5). In a `trace`, and only there, the marker may carry the node fragment, since the prose rule swaps
only the repository name: `plans#D_PLAN_1112` becomes `private-cite:Qm3x7Rk2vTz9LpWc4HnYa8#D_PLAN_1112`, counted as a
private citation, never as missing. After the `#` goes only the node id; the path, the commit, and the file name
stay in the private table. A trace whose fragment carries `/`, `.`, `:`, `#`, `@`, or a space counts as missing, loudly. A commit hash alone or a bare word is a valid id and cannot be told apart, so the node id after the `#` is public: it must not name a private subject, file, path, or commit. In `provenance.source` and `provenance.locator` the marker is the whole value.

From `kg-ssot-v4.49.0` to `kg-ssot-v4.50.0`, the contract (v4.21) and its verdicts are the same, and the vendor brings no new
file. Two things can change. If you run `kg-mcp --area-policy`, a key repeated in the same object or a policy file
larger than 1 MiB now makes the policy invalid, even without `roles`: the server does not start with it, and one
already running closes reading on the next reload, so check the policy before you update. `kg_gate.py --touched` no
longer counts as a touch the `provenance.method` class swapped between the Portuguese alias and the canonical English
one with the detail identical, which lets a `kg_migrate.py methods apply` batch pass without old debt on the nodes it
only retyped. Opt-in: `roles` and `members` in the area policy, and `kg_migrate.py methods apply --manifest-out`.

From `kg-ssot-v4.48.0` to `kg-ssot-v4.49.0`, contracts v4.20 and v4.21 come in, SHOULD only: no graph that passed
fails, and no MUST verdict changes. v4.20 adds the `x_classification` profile in `meta`. v4.21 adds two warnings:
`form.deprecated.node.provenance.method`, the Portuguese class of `provenance.method` (`medição`, `leitura`, `juízes`,
`derivado`, `testemunho`), which still passes and stays a warning in v4 (no v5 is planned since the decision of 2026-11-28; the optional
`strict-1` profile fails it on a touched node) (write `measurement`, `reading`,
`judges`, `derived`, or `testimony`); and `form.required.node.provenance` at the SHOULD level, an `evidence` node that is
not `unverifiable` or a `decision` `done` without `provenance`. When your graphs carry them, both are new SHOULD debt
codes, and `kg_gate.py` fails after the update, with a baseline per graph or per node (`--granularity node`). Measured on the first adopter, at the
version this repository pins: the alias in 5318 occurrences and provenance always in 157 nodes. Accept them as baseline with the
reason, which keeps the ratchet against growth: `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
--accept-regression "contract v4.21: the Portuguese method alias and provenance always, debt that already existed"`, or your own gate's equivalent. To pay the alias instead, `kg_migrate.py methods apply` swaps it for the English class. Demoting a node without giving it a source trades the MUST for a SHOULD on the same node: a `confirmed` `evidence` that goes to `open`, or a `decision` `done` that leaves PROD, still lacks `provenance`, and the gate reports `form.required.node.provenance` as new SHOULD debt and asks for `--accept-regression`. The path of the hints passes clean: `unverifiable` for an `evidence` with no recoverable source, and, for a decision, its source as who decided, with method `testimony`.

From `kg-ssot-v4.47.0` to `kg-ssot-v4.48.0`, nothing is required: the contract (v4.19) and the verdicts are the same, and
the vendor brings no new file. One thing is opt-in: `kg-mcp --area-policy FILE`, on top of `--identity-header`, for an
identity to read shared areas as well as its own.

From `kg-ssot-v4.46.0` to `kg-ssot-v4.47.0`, nothing is required: the contract (v4.19) and the verdicts are the same. The
vendor brings one new file, `tools/kg_screen.py`. Two outputs can differ. `kg-mcp` screens the text it returns from users'
content: a text with concealment and an instruction together is withheld, and anything found is listed in a new `kg_screen`
key. The default output of `kg_prov_export.py` now carries the value of `sealed_by` and `owner` on the nodes that have
them, so keep `sealed_by` a role or a reference. Three things are opt-in: `projection_faithful: true` on a page,
`kg_gate.py --touched <base>` in CI, and `kg_vendor.py update --verify-attestation`, which works from this tag on, since
earlier releases have no attested manifest.

From `kg-ssot-v4.45.0` to `kg-ssot-v4.46.0`, contract v4.19 comes in, SHOULD only: no graph that passed fails. Two
new warnings may appear: `integrity.bare-decision`, a decision `done` with no `narrative` and no `SUPPORTS` edge reaching
it, and `integrity.superseded-without-successor`, a `superseded` node that no `SUPERSEDES` edge reaches. Both count the
edge declared in the graph itself, local or in `external_edges` with an external `from`; when the successor lives in
another graph, declare it there (`from: <path>#<id>`, `to:` the node). The gate reports the new contract identity; a
gate that counts SHOULD debt sees the new warnings as debt of the old graphs, which is the ramp: an old graph is not
charged for what it already had, only for making it worse (refresh the baseline with `kg_gate.py --update`). `kg_trace
projection` gains `superseded_cited`, additive in `kg-ssot.projection/1`. Measured on the first adopter: a gate that
keeps a SHOULD baseline per node fails on the new codes (in the core, `integrity.bare-decision` went from 0 to 736
and `integrity.superseded-without-successor` from 0 to 63). Accept them as baseline with the reason, which keeps the
ratchet against growth: `kg_gate.py --update`, or your own gate's equivalent.

From `kg-ssot-v4.44.0` to `kg-ssot-v4.45.0`, nothing is required: the contract (v4.18), the verdicts and everything a
reader, the gate or the store prints are the same. The vendor brings two new files, `SECURITY.md` and the SBOM generator in
`packaging/sbom/`, and each release artifact now comes with its CycloneDX 1.7 SBOM, attested next to its provenance. The
recommended shapes of `x_event` and `x_change` ([manual, chapter 3](docs/manual/03-format.md)) are new and not normative: a
graph that does not use them stays as it is. The section [Personal data, LGPD and GDPR](#personal-data-lgpd-and-gdpr) is
reading, for whoever keeps a person in a graph.

From `kg-ssot-v4.43.0` to `kg-ssot-v4.44.0`, nothing changes for a graph or a gate: the contract (v4.18) and the verdicts are
the same, `kg_query` prints the same, and `kg_trace check` keeps its exit codes and its `kg-ssot.trace/1`. `kg_refs.py` is new,
with a new output, `kg-ssot.refs/1`, and `kg_trace check --strict-sources` is new, with `kg-ssot.trace/2` and rc 4. A corpus that writes a
source in the form `repo#id@commit` also gets `kg-ssot.trace/2`, with the count in `schemes.repo_refs`, and one more line in the human
output: if yours does and you validate the output against a copy of `spec/trace.schema.json`, update the copy.

From `kg-ssot-v4.42.0` to `kg-ssot-v4.43.0`, nothing changes for a graph or a gate: the contract (v4.18) and the
verdicts are the same, and a query that worked before prints the same `kg-ssot.query/1`. `kg_query --due` is new and
prints `kg-ssot.query/2` (the fields `due_on` and `days_late`); `--has`, `--missing`, the degree and the `^=` and `*=`
operators in `--where`, and `label` and `narrative` in `--group-by` are new too. A repeated `--chain` is new, with a new
output, `kg-ssot.chains/1`; one `--chain` prints `kg-ssot.chain/1`, as before. A consumer that used to repeat `--chain`
got only the last id, and now gets all of them. A `--where` key that still ends in `^ * $ ! < > ~ |` after the operator
is read used to answer 0 and is now rc 2, and the MCP tool with `edges` no longer takes `open`, `in_narrative` or `narrative`.

From `kg-ssot-v4.41.0` to `kg-ssot-v4.42.0`, nothing changes for a graph or a gate: the contract (v4.18) and the
verdicts are the same, and `kg-ssot.query/1` does not change. `kg_query --edges`, `--count-distinct` and `--min-count`
are new, with a new output, `kg-ssot.edges/1`. The grouped output moves from `kg-ssot.groups/1` to `kg-ssot.groups/2`
(the fields `subject` and `counted`); a consumer that checks `schema_version` should accept `/2`.

From `kg-ssot-v4.40.2` to `kg-ssot-v4.41.0`, nothing changes for a graph or a gate: the contract (v4.18) and the
verdicts are the same, and `kg-ssot.query/1` does not change. `kg_query --group-by` and the `group_by` of the MCP
`kg_query` tool are new, with a new output, `kg-ssot.groups/1` (`spec/groups.schema.json`).

From `kg-ssot-v4.40.1` to `kg-ssot-v4.40.2`, nothing changes for a graph or a gate: the contract (v4.18), the
schemas and the verdicts are the same. The manual and the vocabulary example are new: the terms of the example are now
`confirmed` with `provenance`, and the manual shows `--fields owner` for the queue of each owner.

From `kg-ssot-v4.40.0` to `kg-ssot-v4.40.1`, nothing changes for a graph or a gate: the contract (v4.18), the
schemas and the verdicts are the same. The README, the package descriptions and the `--help` of `kg-query --revisit`
are new.

From `kg-ssot-v4.39.1` to `kg-ssot-v4.40.0`, the contract does not change (v4.18) and no verdict changes. Two JSON
outputs move to a new schema version, because a closed schema gained values: `kg-ssot.revisit/2` (the `pin-changed`
reason, with its fields, and the `pin_malformed`, `pin_source_missing` and `pin_unchecked` reasons in `unresolved`) and
`kg-ssot.digest/2` (`file_missing`, `unreadable` for a non-UTF-8 file, and `node_sha256` tied to `ok`). A consumer
that checks `schema_version` should accept `/2`. In the text of `digest`, a missing file is `FILE MISSING` and no
longer stops the batch with rc 2.

From `kg-ssot-v4.39.0` to `kg-ssot-v4.39.1`, the contract does not change (v4.18) and no verdict changes. In the JSON
of `kg-trace digest`, a graph that does not parse comes as `unreadable`, with a `code`, instead of `not_found`, and the
text line says `UNREADABLE FILE#ID CODE` instead of `NOT FOUND`. A consumer that validates against the 4.39.0 schema,
or handles `status` with an exhaustive switch, must take the new value and field.

From `kg-ssot-v4.38.0` to `kg-ssot-v4.39.0`, the contract does not change (v4.18) and no verdict changes. The query JSON
gains `query.where`, and the revisit JSON gains `where`, only when `--where` was asked.

From `kg-ssot-v4.37.0` to `kg-ssot-v4.38.0` (contract v4.18), no verdict changes for an existing graph:
`provenance.node_sha256` is optional and only warns when present. The contract identity changes, so the gate
passes with the `· identity` warning. `kg_query --revisit` now returns `upstream_changed`, and each item of
`unresolved` carries a `reason`: a consumer that reads the JSON gets one new key and one new field.

From `kg-ssot-v4.36.0` to `kg-ssot-v4.37.0` (contract v4.17), no verdict changes for an existing graph: the new
fields (`provenance.scheme` and `provenance.sha256`) are optional and only warn when present, so the
SHOULD debt stays the same. The contract identity changes, so the gate passes with the `· identity` warning, and the
`--update` can come later. `kg_trace check` reads a source by its scheme and hash only for the nodes that declare them;
a graph that declares neither sees no new failure.

From `kg-ssot-v4.35.0` to `kg-ssot-v4.36.0`, nothing changes in the contract or the gate's verdict: the release
adds `kg_query --sort attention`, `--decision` and `--revisit`, which only run if you call them.

From `kg-ssot-v4.34.0` to `kg-ssot-v4.35.0`, nothing changes in the contract or the gate's verdict, but the
**Python floor is now 3.12**: a CI that still pins 3.11 must move to 3.12 or later before updating. `kg_trace check`
can now fail on a JSON Pointer `provenance.locator` that does not resolve; if your graphs carry such locators, run it
before updating. `kg_trace.py projection` is new and only runs if you call it.

From `kg-ssot-v4.33.0` to `kg-ssot-v4.34.0`, nothing changes in the contract or the gate: only the output of
`kg_query --chain` changes, as described in the changelog.

From `kg-ssot-v4.32.0` to `kg-ssot-v4.33.0`, nothing changes in the contract or the gate: the release adds
`kg_query --chain`, and no verdict and no identity change.

From `kg-ssot-v4.31.1` to `kg-ssot-v4.32.0` (contract v4.16), no verdict changes for an existing graph: the English
classes of `provenance.method` are added, and the Portuguese ones stay accepted with no warning. The contract's
identity changes, so the gate passes with the `· identity` warning, and the `--update` can come later. A graph that
already wrote `reading:` or another English class loses the `form.pattern.node.provenance.method` warning, and the SHOULD
debt goes down. Exception: a PROD node whose method already starts with `testimony:` trades the
`form.pattern.node.provenance.method` warning for `integrity.testimony-in-prod`; that debt goes up and the gate fails.
Move the node to DEV, or record the change with `kg_gate.py --update --accept-regression "<reason>"`.

From `kg-ssot-v4.31.0` to `kg-ssot-v4.31.1`, nothing changes for an adopter: only `zensical.toml`, the documentation site
configuration, changes.

From `kg-ssot-v4.30.0` to `kg-ssot-v4.31.0`, nothing changes in the gate or the vendored tools: the release adds
`tools/kg_site.py`, `tools/requirements-site.txt` and `zensical.toml`, which `kg_vendor.py` brings along and which no
tool of the gate reads. The demo in `docs/demo/` is published only in the public repository and on the site (the new
`mirror_only` list of `spec/release.json`), so the vendor does not grow by its GIF.

From `kg-ssot-v4.29.1` to `kg-ssot-v4.30.0`, nothing changes in the gate or the vendored tools: the release adds
`skills/kg-ssot/` and `.claude-plugin/`, which `kg_vendor.py` brings along and which no tool reads.

From `kg-ssot-v4.29.0` to `kg-ssot-v4.29.1`, nothing changes for a valid graph: an edge end that is neither a valid
node id nor an external reference (input the contract rejects) now goes to RDF as a literal instead of a broken IRI.

From `kg-ssot-v4.28.0` to `kg-ssot-v4.29.0`, the contract stays at v4.15, and the gate and the validator do not
change. The full profile brings a new file, `tools/requirements-rdf.txt` (rdflib, with hashes), for whoever wants to
read the PROV export in RDF tools; the `gate` profile does not change. `kg_prov_export.py` gains `--full`, which
exports the whole document; without it, and with `--edges`, the output is byte for byte the same.

From `kg-ssot-v4.27.0` to `kg-ssot-v4.28.0`, the contract stays at v4.15, and the gate and the validator do not
change. `kg_prov_export.py` gains `--edges`, off by default: without it the output is byte for byte the same.

From `kg-ssot-v4.26.0` to `kg-ssot-v4.27.0`, the contract goes to v4.15 and only widens: nothing that passed fails,
and the gate asks for no `--update` (it shows the identity notice, since the schema bytes change). An external end
`<path>#<id>` can now start with a dot folder (`.github/x.kg.yaml#ID`), at either end of the edge; `./` and `../`
still fail. If you use the git store, it now reads the tracked graphs in dot folders when it checks external ends.
`kg_trace.py check` exits 3 when it reads no graph: a script that treats any rc other than 0 and 1 as broken input
must accept 3 as "empty corpus", and if your CI wraps the check in another tool, update that tool first.

From `kg-ssot-v4.25.1` to `kg-ssot-v4.26.0`, the contract does not change (still v4.14), and the gate asks for no
`--update`. Nothing changes unless you want the search by meaning: install `tools/requirements-vector.txt` with
`--require-hashes` (or `pip install "kg-ssot[vector]"`), run `kg_vector.py fetch` once and `kg_vector.py index --root .`
with the same `--exclude` you query with, and call `kg_query --text <term> --semantic "<question>"`. Without the
extra, `--semantic` exits with rc 3, so a script can fall back to `--text` and say so. The `.kg-ssot/vector/` cache
comes with its own `.gitignore`. If you vendor the `gate` profile, the next `update` brings 17 files. `kg_query`,
`kg_diff` and `kg_migrate` now write UTF-8 to a file or pipe on Windows too.

From `kg-ssot-v4.25.0` to `kg-ssot-v4.25.1`, the contract does not change (still v4.14), and the gate asks for no
`--update`. The JSON of `kg_trace.py check` gains `resolved_targets`, with the `path` where each trace resolved and its
`kind` (`file` or `dir`); the field is additive, so a reader of 4.25.0 output keeps working. If you vendor the `gate`
profile, the next `update` brings 15 files: `tools/kg_trace.py`, `tools/kg_query.py`, and `spec/trace.schema.json`
come along, so the trace check runs from the minimal vendor.

From `kg-ssot-v4.24.0` to `kg-ssot-v4.25.0`, the contract does not change (still v4.14), and the gate asks for no
`--update`. `kg_trace.py check --root .` checks each node's `trace:` against the files of the repository and reports
`integrity.trace-target-missing`; it judges only what looks like a path of the repository and counts the rest apart.
If your graphs anchor in a folder outside the repository, declare it with `--external-root <prefix>`. To run it in
CI, add `python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root .` next to the gate.

From `kg-ssot-v4.23.0` to `kg-ssot-v4.24.0`, the contract does not change (still v4.14), and the gate asks for no
`--update`. `kg_vendor.py update --ref <commit>` brings a commit that is not a release yet, for the bench before a
tag; `check` and `kg_gate.py` give rc 1 on that vendor unless `--allow-unreleased` is given, and the gate never
writes the baseline from one. If you run the bench, pass the option only in the bench command; your CI, without it,
keeps refusing a bench vendor.

From `kg-ssot-v4.22.0` to `kg-ssot-v4.23.0`, the contract goes to v4.14, and only the SHOULD level changes: nothing that
passed fails, and the gate notes the new contract identity without asking for `--update` while no verdict changes
(measured on the core's 185 graphs before the tag). What you may see and do:

- `x_term` gets `scheme`, the vocabulary a term belongs to (a slug; without it, the graph, named by its `meta.id`).
  Two live terms with the same `notation` in the same scheme warn as `integrity.term-notation-duplicate`.
- To give your short codes (`A7`, `O1`, `r16`) a readable name, write one `x_term` node per code: the code is the
  `notation`, the name is the `pref`, and the `scheme` is the family of codes. The node id stays as it is.
- `kg_vocab.py lint` checks the codes written in labels and narratives. Start with the ratchet, so that the codes
  that exist do not block and the new ones must be born with a name:
  `python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lint --root . --baseline .kg-ssot/vocab-lint.json --update`, then the
  same without `--update` in CI. Declare an outside code system with `--external soc2='CC[0-9]+'`. The default regex
  does not take `RULE N`, `SAC-N`, or node ids, which have their own mechanisms; `--pattern` replaces it.
- `kg_query.py --text` now compares without accents and expands through the vocabulary; a script that counted on a
  case-sensitive match, or on an empty result for an accent-free spelling, sees more matches.

From `kg-ssot-v4.21.1` to `kg-ssot-v4.22.0`, the contract goes to v4.13, and only the SHOULD level changes: nothing that
passed fails, and the gate notes the new contract identity without asking for `--update` while no verdict changes
(measured on the core's 184 graphs before the tag). What you may see and do:

- `x_questionnaire` gets `role`: `item` (the default), `evidence_request` (a request to a person for evidence), or
  `evidence_requirement` (the evidence an item requires). Another value warns as `form.enum.node.x_questionnaire.role`.
  If you tell requests or requirements apart by an id prefix, give them the `role` (`kg_migrate.py nest` with a `const`
  field does it).
- If an auditor asks for the package by question, `kg_audit.py --root .` exports it (CSV, XLSX, or JSON). Write the
  numbers in `questions` as text (`["7"]`, not `[7]`): a number that is not text is skipped and reported. Set
  `KG_SSOT_LANG=pt-BR` for headers in Portuguese. In CI, `--fail-on-gap` gives rc 1 when an item has a gap or something
  was skipped.

From `kg-ssot-v4.21.0` to `kg-ssot-v4.21.1`, the contract does not change (still v4.12), and the gate asks for no
`--update`. Only `kg_criterion.py check` changes: what it cannot check now comes out as `integrity.criterion-malformed`,
with rc 1, instead of leaving the check in silence. The typical case is a `sha256` of digits alone without quotes,
which YAML reads as a number. If you run the check in CI and it fails after the update, quote the `sha256` and give
each version exactly one of `ref` and `text`.

From `kg-ssot-v4.20.0` to `kg-ssot-v4.21.0`, the contract goes to v4.12, and only the SHOULD level changes: nothing that
passed fails, and the gate notes the new contract identity without asking for `--update` while no verdict changes.
What you may see and do:

- If your graphs record a yardstick and results measured under it, use `x_criterion` (one node per version, with its
  `sha256` from `kg_criterion.py digest`) and `x_measured_under` on the result. Then add
  `python3 -I -B vendor/kg-ssot/tools/kg_criterion.py check --root .` next to the gate in CI: the reader computes no
  hash, so a criterion edited in place is caught only there.
- If your graphs carry `x_` keys of your own that match a canonical profile (`x_mirror`, `x_doc_cycle`,
  `x_questionnaire`), `kg_migrate.py nest --map <map>` shows the plan and, with `--apply`, moves them.
- The reference reader now counts a missing required field once; counts in a per-occurrence baseline only go down.
- Since 4.20.0, `kg_store` calls `kg_validate.judge(..., cache=...)`. A test double that replaces `judge` with the old
  signature fails with `TypeError`, and the store answers "not judged": accept `cache=None` in the double.

From `kg-ssot-v4.19.1` to `kg-ssot-v4.20.0`, the contract does not change (still v4.11), and nothing in your graphs
needs editing. A folder with the `.kg-ssot-version` stamp is now left out by `kg_query.py`, `kg_vocab.py`,
`kg_migrate.py`, and `kg_diff.py --from` too, not only by the gate; a stamp at the root of what is read no longer counts
in any tool. If a tool of your own walks your graphs with a fixed `vendor/` path, it can switch to
`kg_validate.find_vendor_dirs(root)` and `kg_validate.in_vendor(path, dirs)`. A long process that keeps a `kg_store`
object open (the MCP server, an app) now judges a pointing graph once while it does not change. In `kg_diff --format
json` without `--to`, `after` is now `WORKTREE`.

From `kg-ssot-v4.19.0` to `kg-ssot-v4.19.1`, the contract does not change (still v4.11). The gate leaves out of its
corpus, by default, every file in a folder with the vendor stamp `.kg-ssot-version`, wherever the vendor lives. The
4.19.0 vendor brings an example graph (`spec/vocab-examples/cmed-dictionary.kg.yaml`) outside `fixtures/`, and the
gate counted it as one of your graphs: a `--update` on 4.19.0 would write it into your baseline. If you already ran
`--update` on 4.19.0, run it again on 4.19.1: the example leaves the corpus, and the gate reports that graph as gone.

From `kg-ssot-v4.18.0` to `kg-ssot-v4.19.0`, contract v4.11 comes in. The gate reports the new identity on the
`· identity` line and decides by what each graph gets, as since 4.16.0:
- **`meta.title` and `meta.slug` become known keys.** A graph that failed the MUST only because of one of them now
  passes; the gate shows the gain and asks you to lock it in with `--update`.
- **The canonical `x_` profiles are SHOULD,** and they only judge a key that is present: `x_term`, `x_mirror`,
  `x_doc_cycle`, `x_questionnaire`, and `x_severity` on the node, `x_confidence` and `x_provisional` on the edge
  ([manual, chapter 3](docs/manual/03-format.md)). If you already use one of these names with another shape, the new
  warning is a new debt code, and the gate fails. Either convert the values (an `x_severity` written in another
  language becomes `critical`, `high`, `medium`, `low`, or `info`) or accept it once with
  `kg_gate.py --update --accept-regression "<reason>"`. Measured before the tag on the three adopters: one uses one of
  the names (`x_severity` with values in Portuguese, already converted); the other graphs keep their verdict and their codes.
- **`kg_migrate.py keys`** renames to `x_<key>` each key the contract does not know, which is what kept most of the
  inherited MUST debt in one adopter. Run the plan first, then `--apply`.
- **The due report** (`--due`) also lists the synonyms of `x_term`, `x_mirror`, and `x_doc_cycle`, with `subject` and
  `detail` in the JSON; a node's entry is unchanged, and so is `schema_version`.
- **The release brings** `tools/kg_vocab.py`, `spec/vocab.schema.json`, and `spec/vocab-examples/`; the `gate` profile
  does not change. The MCP server gets the read tool `kg_terms`.

One `update` is enough. The gate needs `--update` only to lock in a gain, or to accept a profile warning.

From `kg-ssot-v4.17.2` to `kg-ssot-v4.18.0`, the contract does not change (still v4.10, with the same identity), and
no verdict or code changes. What changes is the language of the human output:
- **The tools print in English by default.** They pick the language the gettext way: `KG_SSOT_LANG`, then
  `LANGUAGE`, `LC_ALL`, `LC_MESSAGES`, and `LANG`. A `pt_BR` locale or `KG_SSOT_LANG=pt-BR` gives Brazilian
  Portuguese; `C`, `POSIX`, and any language without a catalog give English. A CI runner with `LANG=C.UTF-8` gets
  English.
- **If your CI searches the human output for text**, set `KG_SSOT_LANG=pt-BR` on that step, or match both languages:
  `PASS` or `PASSA`, `FAIL` or `REPROVA`, `✗ WORSE` or `✗ PIOROU`, `BROKEN INPUT` or `ENTRADA QUEBRADA`. Better yet,
  decide on the exit code.
- **Data does not change language.** JSON keys and structure, codes, exit codes, the verdict `place` (`nó X`,
  `aresta #n`, `arquivo`) and `path`, and the `kg_migrate` TSV stay exactly as before. The `message`, `hint` and
  `error` strings inside JSON are text for people: they were always Portuguese and now follow the language, so compare
  by code, never by message. The MCP server speaks English in every locale.
- **The vendor brings two more files:** `tools/kg_i18n.py` and the catalog `locale/pt_BR/LC_MESSAGES/kg-ssot.po`. Both
  are in the `gate` profile, which now has 12 files. The vendored tools do not start without `kg_i18n.py`, and without
  the catalog they print only in English.
- **A partial vendor takes both files too.** `kg_store.py` imports `kg_i18n` since 4.18.0, so a harness that copies
  only `kg_store.py` (or any single tool) fails with `ModuleNotFoundError`: copy `tools/kg_i18n.py` and `locale/`
  along with it.

One `update` is enough, and the gate does not need `--update`.

From `kg-ssot-v4.17.1` to `kg-ssot-v4.17.2`, the contract does not change (still v4.10), and neither does the gate.
The MCP server starts announcing tool annotations: the six read tools are marked read-only and idempotent, and
`kg_write` and `kg_delete` as destructive, all of them without an open world. An MCP client can skip the confirmation
for what only reads.

From `kg-ssot-v4.17.0` to `kg-ssot-v4.17.1`, the contract does not change (still v4.10), and the gate changes neither
verdict nor identity. Two field fixes in the read tools, found by adopters on first use:
- **`kg_query --root` leaves out the vendor and the fixtures by default** (`vendor/*`, `fixtures/*`, `*/fixtures/*`,
  `docs/materials/*`). In one adopter, `--root` read 411 graphs for 29 real ones, and 35 of the first 50 open nodes came
  from fixtures. `--no-default-excludes` reads everything again. `kg_diff --from` without paths gets the same default,
  so the vendor update does not drown the graph diff. The query JSON now states the root it read (`root`).
- **A renamed field with the same value shows up as a rename** in `kg_diff`, and no longer as a separate removal and
  addition: in one adopter, two key renames showed up 21 times each. In the JSON both entries stay, linked by
  `renamed_to` and `renamed_from`, so anyone who already read the `kg-ssot.diff/1` format loses nothing; only a
  non-trivial value that is unique on both sides is paired. The query and diff tests now run in CI.

From `kg-ssot-v4.16.1` to `kg-ssot-v4.17.0`, the contract does not change (still v4.10, with the same identity). Two
read tools come in, and they neither judge nor write:
- **`kg_query.py`, the query and the projection.** It selects nodes across a whole corpus (id, prefix, type, status,
  plane, layer, words in the label, the queue of open nodes, nodes without a stamp or verified before a date, the
  neighborhood of a node) and projects each edge with the label of the other end, local or external, paginated, in the
  `kg-ssot.query/1` format. In the MCP server, it is the `kg_query` tool, over the store's area; in the behind-proxy
  profile, only the identity's area.
- **`kg_diff.py`, the diff by id.** It compares two graphs, or everything that changed between two git revisions, node
  by node and field by field, in the `kg-ssot.diff/1` format; `--ignore` drops from the comparison a field that a
  generator restamps.
- **The suite gains 2 cases** (356), two findings from the v4.10 review that only had unit tests: two repeated keys in
  document order, and the escaped line break in a flow mapping at the root. No reference verdict changes, and the gate
  keeps its identity. In 4.16.1, the README and `llms-full.txt` still said 349 cases in two places; 4.17.0 fixes that.

From `kg-ssot-v4.16.0` to `kg-ssot-v4.16.1`, contract v4.10 comes in: three points of the YAML profile where the
reference reader and the JS reader disagreed, found by fuzzing and settled by the YAML specification. None of the real
graphs measured has these cases, and no verdict of the reference reader changes.
- **Error order follows the document.** A repeated key that comes before a repeated anchor or an undefined alias gives
  `parse.duplicate-key`, as in the JS reader; before, the reference gave `parse.yaml-error`. The repeated anchor, the
  undefined alias, and the alias followed by `:` (`*x:`, which in YAML 1.2 is an alias named `x:`) are still refused.
- **An empty line after an escaped line break inside double quotes becomes `\n`**, as the specification requires and
  as the reference already read it; the JS reader (the npm package) folded it into a space.
- **The BOM at the start of the file does not count as a column.** The JS reader refused a document indented after
  it; the reference already accepted it.
- **The suite gains 5 cases** (354). The contract identity changes, and `kg_gate.py` shows the identity line with rc 0,
  without asking for `--update`. The exception is an inherited graph that failed with `parse.yaml-error` and now fails
  with `parse.duplicate-key`: the verdict is the same, but the code changed, and the gate reports a regression until
  `--update` records the switch. None of the 1,633 real graphs measured across four repositories has the case.

From `kg-ssot-v4.15.1` to `kg-ssot-v4.16.0`, the contract does not change (still v4.9, with the same identity). The
gate changes, on the two pains that the three adopters measured.
- **The baseline becomes a folder, `.kg-ssot/gate/`, with one record per graph.** The single file conflicted in
  almost every merge between branches that rewrote the baseline: in one adopter, all 4 merges of the week. Redone with
  the folder, the same 4 merge without conflict, and the gate passes on the merged tree. The 4.16.0 gate still reads
  `gate.json`, and the first `--update` writes the folder and deletes the file, with no changed verdict (measured in
  the three adopters). Commit the folder and the file removal together.
- **The first merge between an already migrated branch and one that still touches `gate.json` conflicts once.** Git
  sees the file removal as a rename to `.kg-ssot/gate/contract.json` (both are small and similar), or as
  modify/delete, and the conflict lands on one of them. Measured in one adopter: it happened when merging the long
  branch after the migration. The cure is the same in both cases: keep the migrated branch's folder
  (`git checkout --theirs .kg-ssot/gate`, or `--ours`, depending on the side), remove `gate.json`
  (`git rm .kg-ssot/gate.json`), and run `kg_gate.py --update`, which rewrites the records with the merged corpus. To
  avoid the conflict, migrate the live branches before merging between them: with both on the folder, the merge does
  not conflict.
- **A `trace:` that points to `.kg-ssot/gate.json` loses its target after the migration.** Change it to
  `.kg-ssot/gate/` (or `.kg-ssot/gate/contract.json`) in the same PR. Found by an adopter whose trace lint flagged the
  moved path: `git grep -n 'kg-ssot/gate.json' -- '*.kg.yaml' '*.kg.json'` lists the cases before the update.
- **A change of contract identity with no changed verdict passes with a warning.** The gate still reports the identity
  on a `· identity` line, but the rc comes from the comparison, made with the new contract: a new rule that makes a
  graph worse still fails. A tag that only changes the schemas without changing a verdict no longer requires a PR just
  for the `--update`. If you want the old behavior, pass `--strict-identity`. What the identity change used to protect,
  a vendored schema edited by hand, the gate now verifies on its own: when it runs from a vendor, it compares the sha256
  of both schemas with the stamp (`.kg-ssot-version`) and fails when they differ or when the stamp is gone, and
  `--update` refuses to write the baseline, even with `--accept-regression`. Someone who edits the schema and rewrites
  the stamp along with it gets past the gate, as they used to by editing the schema and the baseline: the defense there
  is the PR diff, which shows the touched stamp.
- **The baseline keeps the kit version** (`kit` in `contract.json`). Measuring with a kit older than the baseline's
  fails: a rule that only the new release had would stop being measured. A deliberate rollback passes with
  `--update --accept-regression "<reason>"`.
- **The record follows the `meta.id` through a `git mv`.** The gate reports the mapping on a line
  `· A → B: the baseline record followed meta.id`. It cannot tell a `git mv` from "delete a graph and create another
  with the same `meta.id`", and that is why the line exists: whoever reviews the PR sees where the inherited debt came
  from. A `meta.id` that repeats in the baseline is never followed.
- **After a merge, `contract.json` can come from one side and a record from the other**, measured with the old
  contract. The verdict stays correct, because the comparison is always made with the current contract. What can go
  stale is the recorded identity; the next `--update` fixes it.
- **A script that passes `--baseline <file>.json`** still reads and writes the single file. Without `--baseline`, the
  default is the folder.

From `kg-ssot-v4.15.0` to `kg-ssot-v4.15.1`, contract v4.9 comes in. It fixes a design flaw in 4.15.0 that an adopter
found while writing evidence-collection rules.
- **`reverify_every` without `verified_at` no longer warns.** A rule with a cadence and no collection yet is in its
  initial state, not in debt: in 4.15.0, `kg_gate.py` reported a regression in `form.required.node.verified_at` for
  every new rule. The due report (`kg_validate.py --due`, in the `unstamped` list) lists this case, outside the
  verdict. A PROD node without `verified_at` still warns.
- **The suite stays at 349 cases**, and the case of a cadence without a stamp becomes valid, with no warning. The
  contract identity changes (`kg_gate.py` asks for `--update`). The SHOULD debt can only go down, and no MUST verdict
  changes.

From `kg-ssot-v4.14.0` to `kg-ssot-v4.15.0`, contract v4.8 comes in: the verification keys, designed with two adopters
from a real continuous-audit case. All of them are optional, and if you do not use them you gain no debt.
- **`reverify_every`**: how often a node's verification has to be redone, as an ISO 8601 date-only duration (`P3M`,
  `P1Y`). Zero (`P0D`) warns. In 4.15.0 it also warned without `verified_at`; 4.15.1 removed that warning.
- **`reverify_on`**: the event trigger, as text ("on hire", "on every configuration change").
- **`retain_for`**: how long the evidence has to be kept, in the same duration format.
- **`owner`** is the role answerable for the node, not a person. It changes nothing in the verdict.
- **`kg_validate.py --due YYYY-MM-DD`**: the due report, which never changes the gate's verdict. A verdict that changed
  with the calendar, without a commit, would break the baseline and the ratchet. Run the report in a scheduled job if
  you want to enforce the cadence.
- **The suite gains 13 cases** (349). The contract identity changes (`kg_gate.py` asks for `--update`), with no
  changed verdict.

From `kg-ssot-v4.13.1` to `kg-ssot-v4.14.0`, contract v4.7 and set writes in the store come in. Both gaps were found
by an adopter that writes part of its graphs as `.kg.json`.
- **The external end of `external_edges` can be a `.kg.json`** (`<path>.kg.json#<id>`), the JSON format of the same
  model. The corpus that verifies the end (`kg_gate.py`, the `--corpus` of both readers, and `kg_store.py`) now reads
  both formats. It is a widening: nothing that passed fails. The contract identity changes (`kg_gate.py` asks for
  `--update`), with no changed verdict.
- **`kg_store.write_many`** (and `kg_store.py write-many`) writes a set of graphs at once, or nothing. It is the way to
  regenerate graphs that cite each other.
- **The suite gains 8 cases** (336), three of them to refuse an extension out of shape (`.kg.yml`, `.KG.JSON`) and a
  `.kg.json` that does not exist when only the `.kg.yaml` with the same base name exists.

From `kg-ssot-v4.13.0` to `kg-ssot-v4.13.1`, the contract identity starts reporting v4.6. The two new rules of 4.13.0
live only in the reader, and the sha256 of the schemas, which `kg_gate.py` keeps as the identity, did not change: a
baseline written on 4.12.0 kept judging with a new rule without the identity reporting it. The description of the
MUST schema now declares v4.6, and the release hygiene requires every contract version to appear in the description
of one of the schemas. `kg_gate.py` shows the new identity and asks for `--update`; no verdict changes.
- **`kg_migrate.py` reads the same corpus as the gate.** Without a list of graphs, the `kg_gate.py` patterns
  (`*/fixtures/*`, `docs/materials/*`) and `vendor/*` are left out, and `--exclude` uses the gate's semantics (`*`
  crosses `/`), without losing the earlier `**/`, which matches zero folders;
  `--no-default-excludes` removes the patterns. Before, the plan picked up the fixtures, and `*/fixtures/*` did not
  match a nested path.
- **`kg_migrate.py` does not write bytecode into the vendor**, even when run without `-B`; before, the next `check`
  failed because of the `kg_validate` `.pyc` in `__pycache__`.
- **A node whose `verified_scope` already matches the profile shows up as `same`** in the plan, apart from what
  changes.

From `kg-ssot-v4.12.0` to `kg-ssot-v4.13.0`, contract v4.6 (a rare YAML MUST and `\r` normalized in the JS reader)
and the profile-driven migrator come in.
- **`kg_migrate.py`** proposes the `provenance` that v4 requires, from the rules of a profile you keep under version
  control ([manual, chapter 5](docs/manual/05-tools.md); example in `spec/migrate-examples/`). `plan` writes nothing,
  and `apply` writes only what the plan proposed. The acceptance fixture, an anonymized real corpus of 1,024 nodes,
  lives in `tools/fixtures/migrate/adopter-hub/`.
- **The continuation line of a quoted string** has to be indented more than the mapping or list that contains it;
  less than that fails as `parse.yaml-error`, as the specification requires.
- **The JS reader treats `\r\n` and a lone `\r` as line breaks**, like the reference, and refuses a quoted string that
  does not close (an escaped quote at the end of the line), which it used to cut there.
- **The suite gains 16 cases** (328).
- **On Windows, the update to 4.13.0 or later runs through the new tag's kit.** The `kg_vendor.py` of earlier tags
  passes `git archive` the whole list of release files, and in 4.13.0 that list exceeds the Windows command-line limit
  (`WinError 206`). Run the update from the clone of the tag (`../kg-ssot/tools/kg_vendor.py update --tag
  kg-ssot-v4.19.1 --dest vendor/kg-ssot`). Since 4.13.0, the kit passes only the release entries. On Linux and macOS
  the limit is much higher, and the usual update works.

Measured on 2026-10-20, none of the 1,507 `.kg.yaml` files in four adopter repositories changes at the MUST or SHOULD
level. The sha256 of the schemas did not change in 4.13.0, and `kg_gate.py` did not ask for `--update`: the identity
did not report the reader's new rules. 4.13.1 fixes that.

From `kg-ssot-v4.11.0` to `kg-ssot-v4.12.0`, contract v4.5 comes in: a rare YAML MUST and three SHOULD widenings.
- **A tab in the leading whitespace of a quoted string's continuation line** fails as `parse.yaml-error`.
- **`verified_scope`**, optional: `fato`, `mecanismo`, or `nenhum`, the reach of `verified_at`.
- **`locality: privado`**, for a document outside the repository, not public, and re-verifiable by whoever has access.
- **With `--corpus`, a `REFUTES` that arrives from another graph** at a live node counts toward
  `integrity.refutes-unreconciled`.
- **The suite gains 18 cases** (312).

Measured on 2026-10-20, none of the 1,457 `.kg.yaml` files in four adopter repositories changes at the MUST or SHOULD
level. The sha256 of both schemas changes, so the `update` PR runs `kg_gate.py --update` after vendoring the tag;
without the case in the corpus, no reason is needed.

From `kg-ssot-v4.10.0` to `kg-ssot-v4.11.0`, contract v4.4 comes in: one SHOULD warning and three rare YAML MUST
verdicts.
- **`integrity.refutes-unreconciled`:** a node that receives `REFUTES` and stays live (neither `superseded` nor
  `refuted`; only a `question` that is `done` does not warn). The graph asserts and refutes the same thing. One
  adopter's radar already fails this case as a contradiction; here it warns, and no major version that would make it MUST is planned.
- **The strict YAML profile:** the unnamed `!` tag (also `!<!>`), a `!!timestamp` whose text is not a date, and a tab
  outside quotes, blocks, and comments fail as `parse.yaml-error`, in the reference and in the JS reader. The tab
  already failed in the reference; the `!` tag and `!!timestamp` change. Measured on 2026-10-20, none of the 1,391
  `.kg.yaml` files in four adopter repositories changes verdict.
- **The suite gains 31 cases** (294): 10 in `latest/integrity/coherence/` and 21 in `latest/yaml/strict-profile/`.

The sha256 of the SHOULD schema changes, so the `update` PR runs `kg_gate.py --update` after vendoring the tag. If the
corpus does not have the case, it writes the new identity without a reason. If it does, the debt goes up by design,
and the `--update` goes with `--accept-regression "<reason>"`; or reconcile the target first (`refuted` or
`superseded`).

From `kg-ssot-v4.9.1` to `kg-ssot-v4.10.0`, no MUST verdict changes. The MCP server and the JS reader change:
- **The "behind proxy" profile of `kg_mcp.py`** (`--identity-header`, `--secret-env`): a header identity that refuses
  by default, a secret compared with hmac, one area and one author per identity, per request, the limits
  `--max-graphs` and `--max-concurrent`, and the `untrusted_data` envelope. Outside the profile, nothing changes.
- **The two eras of the MCP protocol:** `kg_mcp.py` speaks 2026-07-28, stateless (`server/discover` and the
  per-request `_meta`), and still speaks 2025-11-25, with `initialize` and no session. The era is chosen per request.
- **The external gate** (`--gate-cmd`, in `kg_store.py` and `kg_mcp.py`): a command of yours, without a shell, that
  judges after the contract on every write and delete and returns a `kg-ssot.verdict/1`. The store only writes with a
  PASS from both, and a gate that crashes never becomes a PASS. This is how you plug a gate of your own (a radar, a
  policy) into the server. Without the option, nothing changes. Since 4.18.0, a gate that `kg_mcp.py` runs gets
  `KG_SSOT_LANG=en`, because its verdict goes to the model; from `kg_store.py` it inherits your language.
- **The OCI image** `ghcr.io/marciocar/kg-ssot:4.10.0`: the `kg-mcp` from the same PyPI wheel, without root, with the
  store in `/data` and the MCP Registry ownership label, to run next to LibreChat (the manual, under "The OCI image",
  has the compose file and `librechat.yaml`).
- **A behavior change:** `--allow-remote` now requires `--secret-env`. If you served beyond loopback without a secret,
  behind a proxy, you need to set a secret and send it in the header (`--secret-header`, default `X-Api-Key`).
- **The JS reader measures the SHOULD warnings,** with the same codes as the reference on every suite case, and the
  npm package carries `should.mjs` precompiled.
- **The suite gains 2 cases** (263), about a `trace` that is only whitespace.

One `update` is enough, and the gate does not need `--update`.

From `kg-ssot-v4.9.0` to `kg-ssot-v4.9.1`, no verdict changes. The store and the MCP server change:
- **The store runs on Windows.** In 4.9.0 it refused to open there, and the MCPB in Claude Desktop on Windows started
  with judging only. On Windows, which has no `dir_fd`, each step of the path is checked with `lstat` (symlinks,
  junctions, and mount points are refused; an on-demand OneDrive file passes), the opened file has to be the one that
  `lstat` saw, and the path is checked again after the read and before the final swap on a write. The cross-process
  lock is `msvcrt`'s. It is weaker than on POSIX, and the manual says where.
- **Portable names.** The store refuses to create a name with a reserved Windows segment (`CON`, `NUL`, `COM1`...) or
  one that ends in a dot; a name like that already in the store still reads, writes, and can be removed. No operation
  (read, write, delete, history) accepts a name that differs only in case from one in the store: on Windows and macOS
  the two would be the same file, and deleting `ALVO.kg.yaml` would erase `alvo.kg.yaml` without judging who points to
  it. An old pair with both cases, on a disk that tells them apart, keeps working by exact case.
- **The server says why it started without a store.** With `--store-optional`, a root that does not open does not
  bring `kg_mcp.py` down: it starts with only `kg_validate` and `kg_schema_help` and puts the reason in the
  instructions, in the description of both tools, and in `kg_schema_help`. Without the option, a root without
  permission now gives rc 2 with the message, instead of a traceback. The MCPB uses the option, and a root that arrives
  with an unexpanded `${...}` does not create a store.
- **The modules find `spec/` from their own path.** `kg_store.py`, `kg_mcp.py`, and `kg_conformance.py` stop using
  the `_ROOT` of the imported `kg_validate`; a fake `kg_validate` in a test no longer diverts its neighbors' spec.

One `update` is enough, and the gate does not need `--update`.

From `kg-ssot-v4.8.2` to `kg-ssot-v4.9.0`, no verdict changes. On a value that ends with `\n`, the reference stops
emitting a redundant code: it now matches regexes in full, like the ECMA-262 of the contract's patterns. The kit also
ships on PyPI as `kg-ssot`, the JS reader on npm as `kg-ssot`, and the MCP server as an MCP Bundle (the recipes in
`packaging/` travel with the release), and the modules find `spec/` next to themselves in the installed package or in
the parent directory in the vendor. If you use the vendor, nothing changes: one `update` is enough, and the gate does
not need `--update`.

From `kg-ssot-v4.8.1` to `kg-ssot-v4.8.2`, no verdict or code changes. Only the output improves: the `.kg.json`
verdict now carries the line of each occurrence, the hint for `integrity.orphan-node` carries the node id and the edge
that fixes it, the message and hint for `integrity.verified-before-fact` state both readings (future validity or
swapped dates), and `--where` shows the fix below each MUST occurrence. One `update` is enough, and the gate does not
need `--update`.

**`.kg.json`.** 4.8.0 reads the same data model from a `.kg.json` file, with a JSON parser, under the contract's JSON
profile: RFC 8259 with a leading BOM accepted, I-JSON (RFC 7493, no lone surrogate and integers within ±(2^53−1)), at
most 128 nested collections, and unique keys. In `.kg.json`, these points fail (MUST). `kg_validate.py`,
`kg_conformance.py`, `kg_store.py`, and `kg_mcp.py` read both formats by extension (case-sensitive: `.kg.json`).
**The gate still measures only `.kg.yaml`**: a `.kg.json` committed to the repository is not measured by
`kg_gate.py`. Since 4.14.0 (contract v4.7), `external_edges` can also point to `.kg.json`, and the gate reads those as
targets. If you keep `.kg.json` in the repository and want CI to enforce it, run `kg_validate.py` on them in a step of
its own. (This held up to 4.56.0. After it, the gate measures a tracked `.kg.json` like a `.kg.yaml`, in every mode;
the changelog says what the first run after the update shows.)

### Read the change class (since 4.75.0)

From 4.75.0 on, `spec/release.json` carries a `change` object that says what kind of release it is, so a tool that
automates updates can decide without reading the changelog:

```json
"change": {
  "class": "feature",
  "contract_changed": false,
  "verdicts_changed": false,
  "scope": ["kg_audit --view profile xlsx"],
  "advisories": []
}
```

- `class`: one per release, the highest that applies, in this order: `security` (fixes a vulnerability, and
  `advisories` lists the GHSA or OSV id, or a URL; that includes a vulnerability that reaches a published artifact
  through a pinned dependency that ships, such as the hashed pin or the image), `breaking` (a major version: you have to change something),
  `contract` (the contract changed), `feature` (new behavior in a tool that ships, or a new field or value that a consumer reads on a shipped surface, such as
  the `change` object of `spec/release.json` in 4.75.0 or the `release` token of `change.scope` in 4.76.0; same contract), `fix` (a correction
  with no new behavior), and `cosmetic` (documentation and metadata only: no shipped file under `tools/` or `spec/`
  changes or disappears, in this release or in the previous one, except `spec/release.json` and the table of
  published identities; `spec/release.json` itself differs from the previous tag's only in `version`, `tag`, and
  `change`, so `files`, `profiles`, `mirror_only`, and every other key stay the same; the set of files you receive
  under `tools/` and `spec/`, in `files` and in each profile, is the same, with no file added, even one that already
  existed unchanged; and neither flag below is `true`). A file under `tools/` or `spec/` that you received from
  the previous tag (in `files`, which is what the vendor brings, or in a profile such as `gate`) and no longer receive
  is a break: the release declares `breaking` (or `security`). That covers a deleted file, a file moved out of `files`
  or out of a profile, a file moved to `mirror_only` (the mirror publishes it, the vendor does not bring it), and a
  rename, including the rename of the MUST or SHOULD schema: the old name no longer arrives. The suite
  (`spec/conformance/`) is the exception, as a whole: it is for those who write readers, so a file fewer there changes
  coverage and does not break your graphs; it still counts in the diff for `verdicts_changed` and `cosmetic`.
- `contract_changed`: the contract differs from the previous tag's: the reader's contract version, or the name or the
  content of the MUST and SHOULD schemas the release cites. One byte in a shipped schema is enough, even with the same version
  (4.66.1, for instance, changed only the schema's description, and would declare `true`).
- `verdicts_changed`: some verdict of the validator or the gate may change for the same graph. When it is `false`,
  these are byte-identical to the previous tag's: the contract schemas, the strict-profile map, the code of the
  validator and the gate with what they import, and, on the conservative side, the conformance suite and the schema of
  each strict profile (the suite does not judge your graph, and the profile schema only matters if you turn the
  profile on, but a change there counts). Out of the check, on purpose: `tools/kg_i18n.py` (it only translates the
  message text), the table of published identities (`spec/kg-contract-identities.json`, which every release extends
  with its own row), `spec/release.json` (the kit's version and tag: metadata), `spec/examples/` (only the text of a
  hint), the output schemas (such as `spec/query.schema.json`), and the query recipes.
- `scope`: what changed, as you call it: the tool (`kg_audit`, `kg_gate`, `kg_validate`, `kg_query`, ...) or one of
  `contract`, `conformance`, `docs`, `packaging`, `skill`, and `release` (the release's own metadata, such as
  `spec/release.json`; since 4.76.0), then, after a space, the flag or the view.
- `advisories`: the security advisories that the release fixes.

The release's CI checks the declaration against the previous tag before the new tag exists: the class matches the
version bump (`breaking` if and only if major; `contract` and `feature`, minor; `fix` and `cosmetic`, patch;
`security`, any), `contract_changed` matches the contract, `verdicts_changed: false` and `cosmetic` match the
diff, and a file that stops shipping asks for `breaking`. A release without the field (every tag before 4.75.0) has an **undeclared** class: read its changelog section.
The field describes the release; what you do with each class (update at once, wait for a window, review first) is
your policy.

## 5. From v3 to v4

v4 is a major version: what warned in v3 now fails. If you are on a `contract-v3.x` tag (earlier than the public
repository, which starts at v4), you move up through the gate's **ramp**, with no date trick in the schema and without
fixing the whole corpus at once. If you are adopting now, you start on v4 and can skip to the list of what changes,
which also works as a summary of the contract.

What changes in v4:
- **`provenance` is MUST** on a `confirmed` or PROD node (`form.required.node.provenance`), with non-empty `source`,
  `locator`, and `method`. An `unverifiable` node does not require it, not even in PROD.
- **A placeholder `provenance.source` fails** (`form.pattern.node.provenance.source`): only whitespace,
  `desconhecida`, `desconhecido`, `unknown`, `n/a`, `na`, `n.a.`, `none`, `null`, `sem fonte`, `tbd`, hyphens, a dash,
  or `?`, case-insensitive and ignoring trailing punctuation and surrounding whitespace.
- **An unknown key without the `x_` prefix fails** at the top level, in `meta`, in a node, and in an edge
  (`form.unknown-key.<scope>.<key>`), and a name without `x_` that is not even a slug fails as
  `form.pattern.<scope>.key`. Inside `provenance`, an unknown key still only warns.
- **`provenance.method` has a vocabulary** (SHOULD in v4; no v5 is planned): `'<class>: <detail>'`. The class says **what
  kind of evidence supports the claim**: `medição` (measurement: whoever established the claim ran and recorded the
  command), `leitura` (reading: a primary document), `juízes` (judges: a panel of agents or judges), `testemunho`
  (testimony: a person or session stated it; this includes a third party's measurement read here), or `derivado`
  (derived: the claim is concluded from other claims or fields, with no evidence of its own). Anything else warns as
  `form.pattern.node.provenance.method`.
  When a migration fills `provenance` from what the node already had, the class is that of the original evidence, and
  the detail says the migration did not re-verify, for example
  `medição: <what was measured>; não reverificado na migração` (maintainer decision, 2026-10-09).
  Your team's internal prose (a `docs/*.md` written by someone on the team) is `testemunho`, not `leitura`: it is the
  account of whoever wrote it, and that way the radar shows which `confirmed` nodes have only prose behind them.
  Since contract v4.16 the canonical class names are in English (`measurement`, `reading`, `judges`, `derived`,
  `testimony`); the five Portuguese words above are still accepted as aliases, with no warning.
  **Watch out:** if your CI requires new graphs to come out clean at the SHOULD level too, this warning already fails
  there in v4. Adjust the generators that write `provenance` first.

The path, in a single PR:
1. `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.19.1 --source https://github.com/marciocar/kg-ssot`
   twice (the v3 kit does not write the vendor's `.gitattributes`, and the second update, now with the new kit,
   does), `git add vendor/kg-ssot`, and `kg_vendor.py check --dest vendor/kg-ssot --index`;
2. `python3 -I -B vendor/kg-ssot/tools/kg_gate.py` shows the new contract identity and the graphs that start failing
   the MUST level;
3. `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "<reason>"` writes those graphs into
   `failing`, as **inherited debt**. Without the reason, `--update` refuses, because a graph that passed and now fails
   is a regression. From then on the ratchet applies: a new graph has to pass v4, a graph in `failing` gains no new MUST
   code, and the debt only shrinks, with an `--update` after each fix.

**Where the source lives** (`provenance.locality`, optional, since `contract-v4.2.0`): `repo` (a versioned file in
the repository itself), `web` (a public address), `host` (exists only on one machine: a local journal, a path outside
the repository), or `pessoa` (someone's account). Any other value warns as `form.enum.node.provenance.locality`. It
lets you measure what a third party can re-verify and block `host` when the graph goes public. Since v4.5 there is
also `privado`: a document outside the repository, not public, and re-verifiable by whoever has access (Google Drive,
an internal wiki). The value follows where the copy you read lives, not the document's classification: a PDF that the
issuer marks as public, read from a copy in Drive, is `privado` until someone finds the public URL, when it becomes
`web` with the new locator.

**A reference to a node in another graph** (`external_edges`, optional, since `contract-v4.3.0`): a list at the top of
the graph, each edge with exactly one external end `<path relative to the repository root>#<id>` and the other end an
id in this file. Without `from`, the whole graph is what points.

```yaml
external_edges:
  - to: docs/research/other.kg.yaml#C_OLD          # this graph supersedes a node in another graph
    edge_type: SUPERSEDES
  - from: docs/graph/ports.kg.yaml#D_MATRIX        # a node from outside constrains a node here
    to: D_CUT
    edge_type: CONSTRAINS
```

The types are `SUPERSEDES`, `CONSTRAINS`, `SUPPORTS`, `REFUTES`, `TRACES_TO`, and `DEPENDS_ON`. The gate checks the
target against the repository's tracked `.kg.yaml` and `.kg.json` files, including the ones `--exclude` removes from
the corpus, and reads only the ones some reference cites: a target that does not exist, or a deleted target graph,
fails the graph that points (`integrity.dangling-external`). Outside the gate, `kg_validate.py --corpus <repository
root>` does the same check: in a git repository, against the tracked `.kg.yaml` and `.kg.json` files; outside one,
against every graph under the directory. Without `--corpus`, the reader checks only the shape and the local end, and
it says how many files were left with an unchecked external end. A reference to the same file passes as external; use
`edges` for that. A custom `x_` key that played this role migrates here; one that only declares something, without
being an edge, stays as `x_`.

**Corrected label.** When a revision changes a node's label, the previous label goes into `narrative`, starting with
`label anterior: …`. Git keeps the rest of the history; the contract has no dedicated field for it.

What to do with a `confirmed` or PROD node **with no recoverable source**:
- **the default is to downgrade** the `status` to `unverifiable`, which does not require `provenance`: what cannot be
  traced is not confirmed;
- **when the origin is a recoverable person or session**, `provenance` points to that origin, with a `method` of
  class `testimony`, and the node stays `confirmed`;
- **never a placeholder** in `source`: it fails.

Changing a node's `status` is a decision about the truth of the graph, and it belongs to whoever owns the graph. A
migration can propose `provenance` from fields the node already has, but the `method` is declared by whoever reviews
it, never invented. `kg_migrate.py` does this from a profile you write: `plan` shows the proposal for each node
without writing anything, and `apply` writes only what the plan proposed, verifying that nothing else changed
([manual, chapter 5](docs/manual/05-tools.md)). A custom key without `x_` is resolved by renaming it to `x_<name>`.

## Personal data, LGPD and GDPR

A graph records who said what and where it came from, so it can hold personal data: a person who testified, the owner
of a document, the author of a decision. Erasure has to be designed in from the start, because a git history keeps
everything it ever saw.

- **You are the controller.** Whoever adopts the contract is the controller of the personal data in its graphs and
  in their git history, under the LGPD and the GDPR. The tools run on your machine and send the graph to no one on
  their own: `kg_mcp.py` answers only the clients you start it for (stdio, or HTTP on loopback by default, and off
  loopback only with `--allow-remote` and a shared secret); `kg_store.py` and `kg_migrate.py apply` write files (the
  git backend of the store commits locally and never pushes); and the network the kit uses goes the other way, to
  download the release (`kg_vendor.py`) or the model of the `vector` extra (`kg_vector.py fetch`), never the graph.
  Where the graph goes after that (a push, a CI log, a model you connect to the MCP server) is your decision.
- **A person enters by reference.** Write a reference in the `<scheme>:<id>` form, such as
  `provenance.source: "person:p-0042"` with `locality: pessoa`, and not the person's name. The table that maps the
  reference to the person lives outside git, where an erasure request deletes one row: the graph keeps the claim and
  loses the person. While that table exists, the reference is pseudonymous data, and pseudonymous data is still
  personal data. The `label` and the `narrative` must not identify the person either.
- **A published hash can be personal data.** `provenance.node_sha256` and `provenance.sha256` have no salt: anyone
  who holds or guesses the hashed content can recompute the hash and match it, and the EDPB (Guidelines 02/2025 on
  blockchain, v2.0, §52) holds that an unsalted hash is, in general, not enough to keep personal data in a public
  record. So a `node_sha256` published over a node that can identify a person is itself personal data: do not publish
  it in a public mirror. A salted hash is not in the contract yet.
- **No public mirror with personal data.** A graph that holds personal data stays in a private repository. A public
  mirror, a published site or a package copies it to places you do not control.
- **Rewriting history does not erase.** Removing a commit by rewriting history breaks every check by hash that cited
  the old content (`provenance.sha256`, `provenance.node_sha256`, a pinned commit), and it does not reach forks,
  clones or archives. Design erasure as deleting a row outside git, not as rewriting git.
- **`owner` is a role, not a person.** Write "the credit area owner", not a name: the role outlives a change of staff
  and holds no personal data.
- **`sealed_by` is a role or a reference, not a name.** Write `role:change-advisory-board` or `person:p-0042`. The
  PROV export carries it by default since 4.47.0, as one agent linked to every node it sealed, which makes a name an
  index of what that person approved. A pseudonymous reference is still personal data if you hold the key.
- **An account handle and a machine path with a user name are personal data too.** A code-host handle in a `source`,
  a `label` or a `narrative`, and a path that carries a user name, such as a home folder, point to a person as much as
  a name does. They are the easiest to miss: in a sample of 200 nodes of real graphs, an account handle showed up in
  15. Replace them with a role or a reference.

## Conformance of another reader

To prove that a reader of your own agrees with the contract, run the suite with the reference reader, **after**
`git add vendor/kg-ssot`:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_conformance.py
```

The order matters: the corpus cases check the external end against the tracked graphs when the suite lives in a git
repository, and with the vendor still outside git, those cases fail (`latest: 384/390`). Then compare with the codes
your reader emits. The case format, and how to run the suite with a reader in another language, are in
[`spec/conformance/README.md`](spec/conformance/README.md).
