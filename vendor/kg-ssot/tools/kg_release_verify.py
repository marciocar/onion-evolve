#!/usr/bin/env python3
"""Verify a KG-SSOT release signed with an SSH key, before running anything that came with it.

For the first update to a release signed this way: the kit already in your repository does not know this proof, and a new
kit must not vouch for itself. Copy this file into your repository through a reviewed pull request, with the signers file,
and run your copy. It needs only Python, git and ssh-keygen (OpenSSH 8.1 or later).

  python3 -I -B kg_release_verify.py --tag kg-ssot-vX.Y.Z --source REPO --signers FILE --signer NAME \\
      --manifest FILE --signature FILE --out DIR

It checks, in this order: the signature of the manifest, by that signer, in the namespace kg-ssot-release; that the
manifest names the tag you asked for and the commit the tag points to; and the sha256 of every file the manifest lists,
read from the git objects. Only then those files, and no other, appear in DIR, all at once. DIR must not exist, and the
folder that will hold it must.
--signers is an OpenSSH allowed_signers file of yours. Never take it from the release: compare the key fingerprint with
what the owner of the key tells you through another channel.

rc: 0 verified and written · 2 refused or broken input: nothing is written. Any other code (a killed run, an
output that cannot be written) is not a verification, even if DIR is there.
"""
import argparse
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile

NAMESPACE = "kg-ssot-release"
SCHEMA = "kg-ssot.vendor-manifest/1"
GOOD = re.compile(r'^Good "([^"]*)" signature for (.*) with (\S+) key (SHA256:\S+)$')


# what git keeps from the environment: how to reach the source, never which repository, index or objects to read
GIT_KEEP = ("GIT_SSH", "GIT_SSL", "GIT_ASKPASS", "GIT_TERMINAL_PROMPT", "GIT_PROXY", "GIT_ALLOW_PROTOCOL",
            "GIT_PROTOCOL_FROM_USER", "GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM")


class Refused(Exception):
    """rc 2."""


def run(cmd, data=None):
    env = {k: v for k, v in os.environ.items() if not k.upper().startswith("GIT_") or k.upper().startswith(GIT_KEEP)}
    try:
        out = subprocess.run(cmd, input=data, capture_output=True, timeout=600, env=env)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise Refused(f"{cmd[0]} did not run: {exc}") from None
    if out.returncode != 0:
        raise Refused(f"{pathlib.Path(cmd[0]).name}: {(out.stderr or out.stdout).decode('utf-8', 'replace').strip()[:300]}")
    return out.stdout


def program(name):
    """Only from the absolute folders of PATH, never the current one, which shutil.which adds on Windows."""
    for folder in os.environ.get("PATH", "").split(os.pathsep):
        found = os.path.join(folder, name + (".exe" if sys.platform == "win32" else ""))
        whole = os.path.isabs(folder) and (sys.platform != "win32" or os.path.splitdrive(folder)[0])  # \\bin is of the current disk
        if whole and os.path.isfile(found) and os.access(found, os.X_OK):
            return found
    raise Refused(f"{name} was not found on the PATH")


def signed_by(manifest, signature, signers, signer):
    """The fingerprint of the key that signed these bytes, or Refused."""
    out = run([program("ssh-keygen"), "-Y", "verify", "-f", signers, "-I", signer, "-n", NAMESPACE, "-s", signature], manifest)
    said = GOOD.match(out.decode("utf-8", "replace").strip())
    if not said or said.group(1) != NAMESPACE or said.group(2) != signer:
        raise Refused("ssh-keygen did not confirm the signature in the expected form")
    return said.group(4)


def verify(args, tmp, staged):
    manifest = pathlib.Path(args.manifest).read_bytes()
    key = signed_by(manifest, args.signature, args.signers, args.signer)
    try:
        data = json.loads(manifest)
        files, tag, commit = data["files"], data["tag"], data["commit"]
        if data["schema"] != SCHEMA or not isinstance(files, dict) or not files:
            raise ValueError
    except (ValueError, KeyError, TypeError, RecursionError):
        raise Refused("the signed file is not a KG-SSOT release manifest") from None
    if tag != args.tag:
        raise Refused(f"the signed manifest is of {tag}, not of {args.tag}")
    git, repo = program("git"), os.path.join(tmp, "src.git")
    source = os.path.abspath(args.source) if os.path.isdir(args.source) else args.source
    run([git, "clone", "--quiet", "--bare", "--no-local", "--", source, repo])
    there = run([git, f"--git-dir={repo}", "rev-parse", "--verify", "--end-of-options", f"refs/tags/{tag}^{{commit}}"]).decode().strip()
    if there != commit:
        raise Refused(f"{tag} points to {there[:12]} in the source, and the signed commit is {str(commit)[:12]}")
    blobs = {}
    for line in run([git, f"--git-dir={repo}", "ls-tree", "-r", "-z", commit]).decode("utf-8", "surrogateescape").split("\0"):
        if line:
            (mode, _kind, sha), path = line.split("\t", 1)[0].split(), line.split("\t", 1)[1]
            if mode in ("100644", "100755"):  # never a symlink nor a submodule
                blobs[path] = mode, sha
    for path, digest in files.items():
        target = staged / path
        if path not in blobs or staged.resolve() not in target.resolve().parents:
            raise Refused(f"{path} is in the signed manifest and is not a regular file of {tag}")
        content = run([git, f"--git-dir={repo}", "cat-file", "blob", blobs[path][1]])
        if hashlib.sha256(content).hexdigest() != digest:
            raise Refused(f"{path} differs from the signed manifest")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(content)
        if blobs[path][0] == "100755":
            target.chmod(target.stat().st_mode | 0o111)
    os.rename(staged, args.out)
    print(f"✓ {tag} verified: {len(files)} files written to {args.out}\n  proof: ssh-signature\n  signer: {args.signer}\n"
          f"  key: {key}\n  manifest sha256: {hashlib.sha256(manifest).hexdigest()}\n  commit: {commit}")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("tag", "source", "signers", "signer", "manifest", "signature", "out"):
        ap.add_argument(f"--{name}", required=True)
    args = ap.parse_args(argv)
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8", errors="backslashreplace")
    out = pathlib.Path(args.out)
    try:
        if out.exists() or out.is_symlink():
            raise Refused(f"{out} exists: give a new folder")
        # staged beside DIR, on the same disk: a rename shows every file or none
        with tempfile.TemporaryDirectory(prefix="kg-release-") as tmp, \
                tempfile.TemporaryDirectory(prefix=".kg-release-", dir=out.absolute().parent) as beside:
            verify(args, tmp, pathlib.Path(beside) / "staged")
    except (Refused, OSError) as exc:
        print(f"REFUSED  {exc}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
