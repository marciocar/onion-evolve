#!/usr/bin/env python3
"""O vendor do KG-SSOT por pin: o adotante traz a release por TAG, nunca à mão.

  update --tag T [--dest DIR] [--source REPO] [--force] [--profile P]
      Lê da TAG (git archive, nunca a árvore de trabalho) os arquivos que o spec/release.json DESSA tag lista,
      e substitui DIR inteiro (arquivo que saiu da release some). Grava o carimbo DIR/.kg-ssot-version: tag,
      commit, versão, contrato e o sha256 de cada arquivo. Da 4.8.1 em diante, grava DIR/.gitattributes com `* -text`: um
      atributo aninhado vence o do repo, e a regra de fim de linha do adotante (`*.json text eol=lf`, autocrlf)
      não reescreve no índice os bytes da release (as fixtures com CRLF de propósito). Não commita: quem
      commita é o adotante.
      DIR só é substituído se não existir, ou se tiver o carimbo E estiver íntegro (check rc 0); um vendor
      editado só é substituído com --force, para a edição local não sumir em silêncio.
      --source é o repo git (caminho ou URL, como o repositório público https://github.com/marciocar/kg-ssot) que
      tem a tag; o default é o repo deste script, e só vale quando
      ele é a raiz de um clone do KG-SSOT (dentro de um vendor, passe --source).
      --profile P traz só o perfil P do release.json da tag: `gate` é o mínimo para
      rodar o gate e o check (contrato, leitor, gate, vendor, requirements, guia e licença), sem a suíte. O carimbo
      registra o perfil, o check confere só o que ele trouxe, e o update seguinte HERDA o perfil do carimbo;
      --profile full volta à release inteira.
      --verify-attestation (desde a 4.47) só aceita a árvore se ela bater com o manifesto que a release atestou: baixa
      o <tag>.vendor-manifest.json da release, confere a atestação com o gh (o repositório, a tag e o workflow de
      release que assinou) e compara o sha256 de cada arquivo trazido e o do spec/release.json da tag. Qualquer falha
      (sem gh, sem manifesto, atestação que não verifica, arquivo diferente) dá rc 2 e não toca em DIR. É opcional porque
      pede o gh e a rede. --attestation-repo muda o repositório que atesta. O carimbo registra a verificação, e o update
      seguinte a HERDA; --no-verify-attestation a tira de propósito. Desde a 4.82, trazer sem conferir uma tag que tem
      manifesto avisa em destaque no stderr, com o comando que confere (o rc não muda), e o carimbo guarda em
      attestation_status por que ela falta: not-checked (ninguém pediu) ou waived (--no-verify-attestation). O check mostra.
      --verify-ssh-signature SIGNERS --signer NOME (desde a 4.82) é uma segunda prova, para a release assinada sem o
      GitHub Actions: o mesmo manifesto, assinado com uma chave SSH. SIGNERS é um allowed_signers de quem adota, fora do
      vendor. Uma prova nunca substitui a outra em silêncio, e com esta uma tag mais antiga que o vendor é recusada.
  update --ref COMMIT [--dest DIR] [--source REPO] [--force] [--profile P]
      Só para a bancada antes da tag (desde a 4.24): traz a árvore de um commit que ainda não é release, com o
      spec/release.json que ele tiver (a versão dele pode ser a anterior). O carimbo diz "unreleased" no lugar da
      tag e guarda o commit, e o check recusa esse vendor (rc 1) sem --allow-unreleased: um vendor de bancada nunca
      passa por release no CI do adotante.
  check [--dest DIR] [--index] [--allow-unreleased]
      Recalcula os sha256 e compara com o carimbo: arquivo editado, faltando ou sobrando (inclusive bytecode em
      __pycache__ e symlink) → rc 1. Com --index, confere os blobs do índice do git (o carimbo também lido do
      índice) em vez da árvore de trabalho: é o que o commit vai levar, e pega antes do commit uma normalização
      de fim de linha que a árvore de trabalho esconde. O contrato não se customiza no adotante; uma mudança necessária volta ao produto
      como issue no repositório público. LIMITE: o carimbo atesta a si mesmo; o check pega edição acidental, não quem edita um
      arquivo E recalcula o carimbo. Isso o review do PR do adotante pega (o diff do carimbo fica à vista).
  manifest --tag T --out ARQUIVO [--source REPO]
      Escreve o manifesto da release: a tag, o commit, a versão e o sha256 de cada arquivo. É o que o workflow de release
      atesta e anexa; o adotante não precisa rodar.

rc: 0 ok · 1 vendor divergente do carimbo · 2 entrada quebrada (tag inexistente, release.json ausente ou que
não bate com a tag, entrada da release sem arquivo, membro da tag que não é arquivo regular, carimbo ausente,
ilegível ou fora do formato, DIR sem carimbo ou editado sem --force, atestação que não verifica).
Os scripts do kit não gravam bytecode (sys.dont_write_bytecode): RODAR o gate como script não suja o vendor.
IMPORTAR um módulo do kit a partir de outro processo suja: o Python grava o .pyc do módulo antes de executar o
código dele. Por isso o guia roda tudo com `python3 -I -B`, e quem importa o kit usa -B ou PYTHONDONTWRITEBYTECODE=1.
"""
import sys

sys.dont_write_bytecode = True  # noqa: E402 — o vendor tem de continuar idêntico ao carimbo depois de usado

import argparse
import datetime
import hashlib
import io
import json
import os
import pathlib
import re
import shlex
import shutil
import subprocess
import tarfile
import tempfile
import urllib.request

if __package__:  # no pacote kg_ssot, o vizinho vem pelo pacote, sem mexer no sys.path de quem importa
    from . import kg_i18n
else:  # script ou vendor
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import kg_i18n  # noqa: E402
_ = kg_i18n._

ROOT = pathlib.Path(__file__).resolve().parent.parent
STAMP = ".kg-ssot-version"
ATTRS = ".gitattributes"
# os bytes da release são os do carimbo: nenhuma conversão de fim de linha do repo do adotante (eol, autocrlf)
ATTRS_SINCE = (4, 8, 1)  # a release que passou a levar o .gitattributes no vendor
ATTRS_TEXT = "# Gravado pelo kg_vendor.py: os bytes do vendor são os do carimbo, sem conversão de fim de linha.\n* -text\n"
RELEASE = "spec/release.json"
VENDOR = "tools/kg_vendor.py"  # se a release o leva, todo perfil leva: sem ele não há check nem update
DEFAULT_DEST = "vendor/kg-ssot"
HEX64 = re.compile(r"^[0-9a-f]{64}$")
MANIFEST_SCHEMA = "kg-ssot.vendor-manifest/1"
ATTESTATION_REPO = "marciocar/kg-ssot"  # o espelho público, onde a release é construída e atestada
ATTESTED_SINCE = (4, 47, 0)  # a primeira release com manifesto atestado: antes dela não há o que conferir
SSH_SIGNATURE = "ssh-signature"
KEY_PRINT = re.compile(r"^SHA256:[A-Za-z0-9+/]{43}$")
NOT_CHECKED, WAIVED = "not-checked", "waived"  # por que falta a attestation no carimbo, num campo à parte dela
REPO_NAME = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
GH_TIMEOUT = 120  # segundos por chamada: a verificação vai à rede, e um gh pendurado não pode travar o update

class Broken(Exception):
    """Entrada quebrada: rc 2."""


def _shown(text):
    """Uma fonte, ou um erro do git que a cita, como pode aparecer num log: sem a credencial de nenhuma URL.
    Em http e ftp sai tudo até o último @ (o token pode vir como usuário, e a senha com uma barra crua), a query e o
    fragmento. Nas outras sai só a senha: em ssh://git@host o usuário faz parte do endereço."""
    text = re.sub(r"(?i)((?:https?|ftps?)://)[^\s'\"]*@", r"\1", str(text))
    text = re.sub(r"(?i)((?:https?|ftps?)://[^\s'\"?#]*)[?#][^\s'\"]*", r"\1", text)
    return re.sub(r"([A-Za-z][A-Za-z0-9+.-]*://[^\s'\":/@]*):[^\s'\"]*@", r"\1@", text)


def git(repo, *args, binary=False):
    # pathspec literal: um nome com *, ? ou [ nunca vira glob que traz arquivo fora da release
    env = dict(os.environ, GIT_LITERAL_PATHSPECS="1")
    out = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, env=env)
    if out.returncode != 0:
        raise Broken(f"git {' '.join(args[:2])}: {_shown(out.stderr.decode('utf-8', 'replace')).strip()[:200]}")
    return out.stdout if binary else out.stdout.decode("utf-8")


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def release_files(listed, entries):
    """As entradas da release (arquivo, ou diretório terminado em /) → os arquivos que elas cobrem."""
    files = []
    for entry in entries:
        hit = [f for f in listed if (f.startswith(entry) if entry.endswith("/") else f == entry)]
        if not hit:
            raise Broken(_("entry {entry} in {release} covers no file").format(entry=repr(entry), release=RELEASE))
        files += hit
    return sorted(set(files))


def read_release(text, where):
    try:
        release = json.loads(text)
    except json.JSONDecodeError as exc:
        raise Broken(_("{release} unreadable at {where}: {exc}").format(release=RELEASE, where=where, exc=exc)) from exc
    if not isinstance(release, dict):
        raise Broken(_("{release} at {where}: must be an object").format(release=RELEASE, where=where))
    if not isinstance(release.get("files"), list) or not release["files"] \
            or not all(isinstance(e, str) and e for e in release["files"]):
        raise Broken(_("{release} at {where}: files must be a non-empty list of paths").format(release=RELEASE,
                                                                                                 where=where))
    # mirror_only (4.31.0): arquivos que o espelho e o site publicam e o vendor NÃO traz, como o GIF da demo, que
    # pesaria no repositório de cada adotante sem uso lá
    mirror_only = release.get("mirror_only", [])
    if not isinstance(mirror_only, list) or not all(isinstance(e, str) and e for e in mirror_only):
        raise Broken(_("{release} at {where}: mirror_only must be a list of paths").format(release=RELEASE, where=where))
    contract = release.get("contract")
    if not isinstance(contract, dict) or not all(isinstance(contract.get(k), str) for k in ("must", "should")):
        raise Broken(_("{release} at {where}: contract must have must and should").format(release=RELEASE, where=where))
    profiles = release.get("profiles", {})
    if not isinstance(profiles, dict) or not all(
            isinstance(k, str) and isinstance(v, list) and v and all(isinstance(e, str) and e for e in v)
            for k, v in profiles.items()):
        raise Broken(_("{release} at {where}: profiles must map name → non-empty list of paths").format(
            release=RELEASE, where=where))
    return release


def profile_files(release, full, listed, profile):
    """Os arquivos de um perfil: as entradas dele, que têm de estar dentro da release e levar o release.json e o
    contrato (sem eles o carimbo e o leitor não funcionam)."""
    if profile not in release.get("profiles", {}):
        names = ", ".join(sorted(release.get("profiles", {})))
        text = (_("release {tag} has no profile {profile} (profiles: {profiles})") if names
                else _("release {tag} has no profile {profile} (no profiles)"))
        raise Broken(text.format(tag=repr(release.get("tag")), profile=repr(profile), profiles=names))
    files = release_files(listed, release["profiles"][profile])
    outside = sorted(set(files) - set(full))
    if outside:
        raise Broken(_("profile {profile} carries what the release does not: {files}").format(
            profile=repr(profile), files=", ".join(outside[:5])))
    # sem o release.json e o contrato o carimbo e o leitor não funcionam; sem o próprio vendor, o check e o update não rodam
    need = [RELEASE, *release["contract"].values()] + ([VENDOR] if VENDOR in full else [])
    missing = [f for f in need if f not in files]
    if missing:
        raise Broken(_("profile {profile} does not carry {files}").format(profile=repr(profile),
                                                                          files=", ".join(missing)))
    return files


def read_stamp(dest):
    path = pathlib.Path(dest) / STAMP
    try:
        stamp = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise Broken(_("stamp {path} missing or unreadable: {exc}").format(path=path, exc=exc)) from exc
    files = stamp.get("files") if isinstance(stamp, dict) else None
    if not isinstance(files, dict) or not files \
            or not all(isinstance(k, str) and isinstance(v, str) and HEX64.match(v) for k, v in files.items()):
        raise Broken(_("stamp {path} malformed: files must map path → sha256").format(path=path))
    if not all(isinstance(stamp.get(k), str) and stamp[k] for k in ("tag", "commit")) or RELEASE not in files:
        raise Broken(_("stamp {path} malformed: missing tag, commit or {release}").format(path=path, release=RELEASE))
    return stamp


def default_source():
    """O repo deste script, só quando ele é a raiz de um clone (num vendor, a raiz git é a do adotante)."""
    try:
        top = git(ROOT, "rev-parse", "--show-toplevel").strip()
    except Broken:
        top = ""
    if not top or pathlib.Path(top).resolve() != ROOT:
        raise Broken(_("{root} is not the root of a KG-SSOT clone (a vendor?): pass --source <path or URL>").format(
            root=ROOT))
    return str(ROOT)


FULL = "full"


UNRELEASED = "unreleased"


def _stamped(dest):
    """O carimbo que já está em dest, como dicionário; {} se não há ou se não dá para ler (o check é quem reclama)."""
    try:
        loaded = json.loads((pathlib.Path(dest) / STAMP).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return loaded if isinstance(loaded, dict) else {}


def _gh(*args):
    exe = shutil.which("gh")
    if not exe:
        raise Broken(_("checking a release needs the GitHub CLI (gh) on the PATH: nothing was changed (--verify-ssh-signature "
                       "does without it when you give --manifest and --signature)"))
    try:
        return subprocess.run([exe, *args], capture_output=True, timeout=GH_TIMEOUT)
    except subprocess.TimeoutExpired:
        raise Broken(_("gh took more than {seconds} s: nothing was changed").format(seconds=GH_TIMEOUT)) from None


# o sintoma do gh quando não consegue gravar o cache TUF do Sigstore (achado de campo: sandbox com pasta pessoal só de leitura)
SIGSTORE_VERIFIER_DOWN = ("no valid Sigstore verifiers could be initialized", "error creating Sigstore verifier")


def _gh_error(out):
    return (out.stderr or out.stdout).decode("utf-8", "replace").strip()[:300]


def _download(tag, name, repo, folder, signed=False):
    """Um arquivo da release da tag, baixado para folder; Broken se não veio."""
    folder.mkdir(exist_ok=True)
    out = _gh("release", "download", tag, "--repo", repo, "--pattern", name, "--dir", str(folder))
    if out.returncode != 0 or not (folder / name).is_file():
        text = (_("signature of {tag}: could not download {name} from {repo} (not every release is signed; if you have the files, "
                  "give --manifest and --signature): {error}") if signed
                else _("attestation of {tag}: could not download {name} from {repo} (releases before 4.47.0 have none, "
                       "and one signed with an SSH key takes --verify-ssh-signature): {error}"))
        raise Broken(text.format(tag=tag, name=name, repo=repo, error=_gh_error(out)))
    return folder / name


def verify_attestation(tag, hashes, release_blob, repo, workdir, expected):
    """Confere o que o update trouxe contra o manifesto atestado da tag. Levanta Broken em qualquer falha.
    expected(caminhos) → os arquivos que este update deveria trazer, se a tag tivesse exatamente esses caminhos."""
    name = f"{tag}.vendor-manifest.json"
    folder = pathlib.Path(workdir) / "attestation"
    _download(tag, name, repo, folder)
    # o manifesto tem de ter nascido na release DESTA tag, pelo workflow de release, e não só em algum run do repositório
    # a identidade exata: --signer-workflow é regex sem âncora, e .../workflows/rel passaria
    out = _gh("attestation", "verify", str(folder / name), "--repo", repo, "--source-ref", f"refs/tags/{tag}",
              "--cert-identity", f"https://github.com/{repo}/.github/workflows/release.yml@refs/tags/{tag}",
              "--deny-self-hosted-runners")
    if out.returncode != 0:
        error = _gh_error(out)
        # o verificador do Sigstore não subiu (o gh não grava o cache TUF numa pasta pessoal só de leitura): a falha é da máquina,
        # não da release; o veredito segue fail-closed, mas a mensagem diz o que é e o que fazer
        if any(symptom in error for symptom in SIGSTORE_VERIFIER_DOWN):
            raise Broken(_("attestation of {tag} was not checked: the Sigstore verifier of gh did not start (it could not "
                           "write its TUF cache), so this says nothing about the release; set XDG_CACHE_HOME to a "
                           "writable folder and run again: {error}").format(tag=tag, error=error))
        raise Broken(_("attestation of {tag} did not verify in {repo}: {error}").format(tag=tag, repo=repo, error=error))
    data = (folder / name).read_bytes()
    match_manifest(data, tag, hashes, release_blob, expected)
    return {"repo": repo, "manifest_sha256": sha256(data)}


def match_manifest(data, tag, hashes, release_blob, expected):
    """O manifesto, já provado, contra o que o update trouxe: a tag, cada sha256 e o que falta. Devolve o manifesto."""
    try:
        manifest = json.loads(data)
    except ValueError:
        raise Broken(_("the manifest of {tag} is not JSON").format(tag=tag)) from None
    listed = manifest.get("files") if isinstance(manifest, dict) else None
    if not isinstance(listed, dict) or manifest.get("schema") != MANIFEST_SCHEMA or manifest.get("tag") != tag:
        raise Broken(_("the manifest of {tag} is out of shape or names another tag").format(tag=tag))
    # o release.json entra sempre: é ele que define a lista e os perfis, e num perfil ele pode não vir entre os arquivos
    wrong = {f for f, digest in {**hashes, RELEASE: sha256(release_blob)}.items() if listed.get(f) != digest}
    # e o que falta: uma entrada de diretório do release.json continua igual se a fonte tira um arquivo de dentro dela
    wrong |= set(expected(sorted(listed))) - set(hashes)
    wrong = sorted(wrong)
    if wrong:
        raise Broken(_("the tree brought from {tag} differs from the manifest of the release: {files}").format(
            tag=tag, files=", ".join(wrong[:5])))
    return manifest


def _local_source(source):
    """As pastas de uma fonte local, também dada como file:// ou pelo .git dela, com a principal de uma worktree ligada;
    vazio se a fonte é uma URL."""
    text = str(source or "")
    if text.startswith("file://"):
        text = urllib.request.url2pathname(re.sub(r"^file://(localhost)?", "", text))
    folder = pathlib.Path(text)
    if not text or not folder.is_dir():
        return []
    folder = folder.resolve()
    folders = [folder.parent if folder.name == ".git" else folder]
    try:  # numa worktree ligada, o .git é um arquivo que aponta para a principal
        linked = re.match(r"gitdir: (.+)[/\\]\.git[/\\]worktrees[/\\]", (folders[0] / ".git").read_text(encoding="utf-8"))
    except (OSError, ValueError):
        linked = None
    return folders + ([folders[0] / linked.group(1)] if linked else [])


def signers_outside(signers, *places):
    """O allowed_signers é de quem adota: o que viesse do vendor, da fonte ou deste kit validaria a si mesmo."""
    path = pathlib.Path(signers).resolve()
    for place in places:
        place = pathlib.Path(place).resolve()
        if path == place or place in path.parents:
            raise Broken(_("the signers file {path} is inside {place}, which it is meant to verify: keep your own copy "
                           "in your repository, outside the vendor").format(path=signers, place=place))
    if not path.is_file():
        raise Broken(_("the signers file {path} cannot be read").format(path=signers))
    return path


def verify_signature(tag, commit, hashes, release_blob, repo, workdir, expected, proof):
    """A mesma conferência, com o manifesto assinado por uma chave SSH do allowed_signers de quem adota. proof: signers,
    signer, manifest e signature (os dois últimos, None: baixados da release)."""
    if __package__:
        from . import kg_release_verify
    else:
        import kg_release_verify  # noqa: E402
    name = f"{tag}.vendor-manifest.json"
    folder = pathlib.Path(workdir) / "signature"
    manifest = proof["manifest"] or _download(tag, name, repo, folder, True)
    signature = proof["signature"] or (f"{manifest}.sig" if proof["manifest"] else _download(tag, name + ".sig", repo, folder, True))
    data = pathlib.Path(manifest).read_bytes()
    try:
        key = kg_release_verify.signed_by(data, str(signature), str(proof["signers"]), proof["signer"])
    except kg_release_verify.Refused as exc:
        raise Broken(_("the SSH signature of {tag} did not verify: {error}").format(tag=tag, error=exc)) from None
    signed = match_manifest(data, tag, hashes, release_blob, expected).get("commit")
    if signed != commit:
        raise Broken(_("{tag} points to commit {commit} in the source, and the signed manifest names {signed}").format(
            tag=tag, commit=commit[:12], signed=str(signed)[:12]))
    return {"method": SSH_SIGNATURE, "signer": proof["signer"], "key": key, "manifest_sha256": sha256(data)}


def write_manifest(tag, source, out):
    """O manifesto da release, feito pelo próprio caminho do update: o que se atesta é o que o update traz."""
    with tempfile.TemporaryDirectory(prefix=".kg-ssot-manifest-") as tmp:
        dest = pathlib.Path(tmp) / "vendor"
        update(dest, tag, source, profile=FULL, verify=False)
        stamp = json.loads((dest / STAMP).read_text(encoding="utf-8"))
    payload = {"schema": MANIFEST_SCHEMA, "tag": stamp["tag"], "commit": stamp["commit"], "version": stamp["version"],
               "files": stamp["files"]}
    out = pathlib.Path(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    print(_("manifest written: {out} ({n} files)").format(out=out, n=len(payload["files"])))
    return 0


def update(dest, tag, source, force=False, profile=None, ref=None, mirror=False, verify=None, attestation_repo=None,
           proof=None):
    """mirror True (só o kg_mirror.py) traz também os arquivos de mirror_only, que o adotante nunca recebe. profile None herda o perfil do carimbo que já existe (um update não tira o adotante do perfil em silêncio);
    'full' traz a release inteira. ref (no lugar de tag): o commit de bancada, que o carimbo marca como unreleased.
    verify None herda do carimbo (quem verificou não deixa de verificar em silêncio); True exige a atestação; False não confere.
    proof: a outra prova, a assinatura SSH (ver verify_signature); trocar de uma para a outra é sempre explícito."""
    dest = pathlib.Path(dest)
    if profile is not None and not profile.strip():
        raise Broken(_("empty --profile: name the profile, or full for the whole release"))
    stamped = _stamped(dest)
    attested = stamped.get("attestation")
    if attested is not None and not _sound(attested):
        if verify is None and not proof and "signature" not in stamped:  # um carimbo estragado não pode desligar a conferência em silêncio; a opção dada o substitui
            raise Broken(_("stamp in {dest}: attestation is malformed (--no-verify-attestation replaces it)").format(dest=dest))
        attested = None
    verify_asked = verify
    if proof:
        if ref is not None:
            raise Broken(_("--verify-ssh-signature needs --tag: a bench commit has no signed release"))
        proof = {**proof, "signers": signers_outside(proof["signers"], dest, pathlib.Path(__file__).resolve().parent.parent,
                                                     *_local_source(source))}
        have = max(_release_number(stamped.get("version")), _release_number(stamped.get("tag")))
        if _release_number(tag) < have:
            raise Broken(_("{tag} is older than the vendor in {dest} ({version}): a signed release does not go back").format(
                tag=tag, dest=dest, version=".".join(map(str, have))))
        verify = False
    elif "signature" in stamped and not verify and ref is None and not mirror:  # --no-verify-attestation também não a dispensa
        raise Broken(_("the vendor in {dest} was verified by an SSH signature: give --verify-ssh-signature again, or choose "
                       "--verify-attestation (--no-verify-attestation does not drop a signature)").format(dest=dest))
    if verify is None:
        verify = attested is not None and ref is None and not mirror
        if verify:
            print(_("attestation check inherited from the stamp (--no-verify-attestation drops it)"))
    if verify and ref is not None:
        raise Broken(_("--verify-attestation needs --tag: a bench commit has no release to attest it"))
    asked_tag, given_repo = tag, attestation_repo
    attestation_repo = attestation_repo or (attested or {}).get("repo") or ATTESTATION_REPO
    if not REPO_NAME.match(attestation_repo):  # também sem conferir: o aviso não pode sugerir um repositório trocado
        raise Broken(_("--attestation-repo {repo}: expected owner/name").format(repo=repr(attestation_repo)))
    if profile is None:
        inherited = stamped.get("profile")
        if isinstance(inherited, str) and inherited:
            profile = inherited
            print(_("profile {profile} inherited from the stamp (--profile {full} brings the whole release)").format(
                profile=profile, full=FULL))
    if profile == FULL:
        profile = None
    if dest.exists():
        if not (dest / STAMP).is_file():
            raise Broken(_("{dest} exists and has no stamp {stamp}: not replacing a directory that is not a vendor")
                         .format(dest=dest, stamp=STAMP))
        if not force:
            with io.StringIO() as sink:
                stdout, sys.stdout = sys.stdout, sink
                try:
                    clean = check(dest, legacy_ok=True, allow_unreleased=True) == 0
                finally:
                    sys.stdout = stdout
            if not clean:
                raise Broken(_("{dest} diverges from the stamp (run check): the local edit would be lost; use --force"
                               " if you mean it").format(dest=dest))
    source = source or default_source()
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent, prefix=".kg-ssot-tmp-") as tmp:
        repo = pathlib.Path(source)
        # URL: clone nu, descartável; "--" impede que a URL vire opção do git. Sob verificação, o caminho local também:
        # o git archive aplica os filtros do .git/config da fonte, e uma fonte hostil rodaria código antes da conferência
        if not repo.is_dir() or verify or proof:
            url = str(repo.resolve()) if repo.is_dir() else str(source)
            git(tmp, "clone", "--quiet", "--bare", "--", url, "src.git")
            repo = pathlib.Path(tmp) / "src.git"
        try:
            git(repo, "rev-parse", "--git-dir")
        except Broken:
            raise Broken(_("--source {source} is not a git repository").format(source=_shown(source))) from None
        if ref is not None:
            if not ref.strip() or ref.startswith("-"):
                raise Broken(_("--ref {ref}: give a commit").format(ref=repr(ref)))
            try:
                commit = git(repo, "rev-parse", "--verify", "--quiet", f"{ref}^{{commit}}").strip()
            except Broken:
                raise Broken(_("commit {ref} does not exist in {source}").format(ref=ref, source=_shown(source))) from None
            release = read_release(git(repo, "show", f"{commit}:{RELEASE}"), commit[:12])
            tag = UNRELEASED  # a bancada antes da tag: nenhuma release declara este commit
        else:
            try:
                git(repo, "rev-parse", "--verify", "--quiet", f"refs/tags/{tag}")
            except Broken:
                raise Broken(_("tag {tag} does not exist in {source}").format(tag=tag, source=_shown(source))) from None
            commit = git(repo, "rev-parse", f"refs/tags/{tag}^{{commit}}").strip()
            release = read_release(git(repo, "show", f"{commit}:{RELEASE}"), tag)
            if release.get("tag") != tag:
                raise Broken(_("the {release} of tag {tag} declares tag {declared}: mislabeled release").format(
                    release=RELEASE, tag=tag, declared=repr(release.get("tag"))))
        listed = git(repo, "ls-tree", "-r", "--name-only", commit).splitlines()
        entries = release["files"] + (release.get("mirror_only", []) if mirror else [])
        files = release_files(listed, entries)
        if profile:
            files = profile_files(release, files, listed, profile)
        # o archive vai pelas entradas da release, não arquivo a arquivo: a lista inteira passa do limite da linha de
        # comando do Windows (32.767 caracteres, WinError 206) desde a 4.13.0; o que a entrada cobre e o perfil tira
        # é descartado abaixo
        specs = sorted({e.rstrip("/") for e in entries})
        # sem conversão de fim de linha: com autocrlf (o padrão do Git no Windows), o archive reescreveria os bytes da release
        tar = tarfile.open(fileobj=io.BytesIO(git(repo, "-c", "core.autocrlf=false", "-c", "core.eol=lf", "archive", "--format=tar", commit, "--", *specs, binary=True)))
        wanted = set(files)
        staged = pathlib.Path(tmp) / "staged"
        staged.mkdir()
        hashes = {}
        for member in tar.getmembers():
            if member.isdir() or member.type == tarfile.XGLTYPE:  # o pax global do git archive (o commit)
                continue
            target = staged / member.name
            if staged.resolve() not in target.resolve().parents:
                raise Broken(_("path outside the destination in the tag archive: {name}").format(name=member.name))
            if member.name not in wanted:
                continue
            if not member.isfile():
                raise Broken(_("{name} in the tag is not a regular file (symlink?): the release carries only files")
                             .format(name=member.name))
            data = tar.extractfile(member).read()
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            hashes[member.name] = sha256(data)
        if set(hashes) != set(files):
            raise Broken(_("the tag brought {got} files and the release lists {want}: {diff}").format(
                got=len(hashes), want=len(files), diff=", ".join(sorted(set(files) ^ set(hashes))[:5])))
        attestation = signature = None

        def expected(paths):
            full = release_files(paths, release["files"])
            return profile_files(release, full, paths, profile) if profile else full
        if verify:
            attestation = verify_attestation(tag, hashes, git(repo, "show", f"{commit}:{RELEASE}", binary=True),
                                             attestation_repo, tmp, expected)
        elif proof:
            signature = verify_signature(tag, commit, hashes, git(repo, "show", f"{commit}:{RELEASE}", binary=True),
                                         attestation_repo, tmp, expected, proof)
        stamp = {"product": "kg-ssot", "tag": tag, "commit": commit, "version": release.get("version"),
                 "contract": release["contract"], "vendored_at": datetime.date.today().isoformat(),
                 "files": dict(sorted(hashes.items()))}
        if profile:
            stamp["profile"] = profile
        if ref is not None:
            stamp["unreleased"] = True
        if attestation:
            stamp["attestation"] = attestation
        elif signature:
            stamp["signature"] = signature
        elif ref is None and not mirror and _has_manifest(asked_tag):
            stamp["attestation_status"] = WAIVED if verify_asked is False else NOT_CHECKED
        if _version(release.get("version")) >= ATTRS_SINCE:
            # só nas releases que o conhecem: o kit vendorizado de uma tag anterior acusaria o arquivo como sobrando
            (staged / ATTRS).write_bytes(ATTRS_TEXT.encode("utf-8"))
            stamp["gitattributes"] = sha256(ATTRS_TEXT.encode("utf-8"))
        (staged / STAMP).write_text(json.dumps(stamp, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        # troca por rename no mesmo diretório: o vendor nunca fica pela metade
        old = pathlib.Path(tmp) / "old"
        if dest.exists():
            dest.rename(old)
        try:
            staged.rename(dest)
        except OSError:
            if old.exists():
                old.rename(dest)  # devolve o vendor anterior
            raise
    if ref is not None:
        print(_("BENCH ONLY  the stamp says unreleased: check fails on this vendor without --allow-unreleased"))
    done = (_("vendor updated: {dest} ← {tag} ({commit}), {n} files, profile {profile}") if profile
            else _("vendor updated: {dest} ← {tag} ({commit}), {n} files"))
    print(done.format(dest=dest, tag=tag, commit=commit[:12], n=len(hashes), profile=profile))
    if stamp.get("attestation_status") == NOT_CHECKED:
        again = ["python" if os.name == "nt" else "python3", "-I", "-B", os.path.abspath(__file__), "update", "--tag", tag,
                 "--dest", str(dest), "--source", _shown(source), "--verify-attestation"]
        again += ["--attestation-repo", given_repo] if given_repo else []
        again = subprocess.list2cmdline(again) if os.name == "nt" else shlex.join(again)
        _notice("\n" + _("!! ATTESTATION NOT CHECKED  the files of {tag} were not compared with the manifest the release attested. "
                      "To verify them (needs gh and the network):").format(tag=tag) + "\n   " + again + "\n   "
                + _("To record that you chose not to verify, pass --no-verify-attestation."))
    return 0


def _index_tree(dest):
    """{caminho relativo a DIR: bytes} e a lista de symlinks, lidos do índice do git (o que o commit vai levar)."""
    if not dest.is_dir():
        raise Broken(_("{dest} does not exist").format(dest=dest))
    try:
        prefix = git(dest, "rev-parse", "--show-prefix").strip()
    except Broken as exc:
        raise Broken(_("{dest} is not in a git repo: --index needs the index ({exc})").format(dest=dest, exc=exc)) \
            from exc
    # --full-name: o caminho vem da raiz do repo, e só o prefixo exato de DIR sai (um vendor aninhado dentro do
    # vendor não se confunde com ele); surrogateescape: um nome que não é UTF-8 vira sobrando, não traceback
    out = git(dest, "ls-files", "-z", "--stage", "--full-name", "--", ".", binary=True)
    files, links = {}, []
    for entry in filter(None, out.decode("utf-8", "surrogateescape").split("\0")):
        meta, path = entry.split("\t", 1)
        mode, blob, _stage = meta.split()
        if not path.startswith(prefix):
            raise Broken(_("the index returned {path} outside {prefix}").format(path=repr(path), prefix=repr(prefix)))
        rel = path[len(prefix):]
        if mode == "120000":
            links.append(rel)
        else:
            files[rel] = git(dest, "cat-file", "blob", blob, binary=True)
    return files, links


def _version(text):
    try:
        return tuple(int(x) for x in str(text).split("."))
    except ValueError:
        return ()


def _release_number(text):
    """O X.Y.Z dentro de uma versão ou de uma tag; () se não há."""
    found = re.search(r"(\d{1,9})\.(\d{1,9})\.(\d{1,9})", str(text))
    return tuple(map(int, found.groups())) if found else ()


def _sound(attested):
    """O registro de conferência do carimbo está na forma que o update grava?"""
    if not isinstance(attested, dict):
        return False
    repo, digest = attested.get("repo"), attested.get("manifest_sha256")
    return isinstance(repo, str) and bool(REPO_NAME.match(repo)) and isinstance(digest, str) and bool(HEX64.match(digest))


def _signed(signature):
    """O registro da assinatura SSH no carimbo está na forma que o update grava?"""
    return isinstance(signature, dict) and signature.get("method") == SSH_SIGNATURE \
        and isinstance(signature.get("signer"), str) and bool(signature["signer"]) \
        and isinstance(signature.get("key"), str) and bool(KEY_PRINT.match(signature["key"])) \
        and isinstance(signature.get("manifest_sha256"), str) and bool(HEX64.match(signature["manifest_sha256"]))


def _has_manifest(tag):
    """A tag PEDIDA é da 4.47.0 em diante? A versão que a fonte declara não serve: uma fonte adulterada calaria o aviso.
    Tag sem versão legível conta como sim: na dúvida, avisa."""
    found = re.search(r"v(\d+)\.(\d+)\.(\d+)", tag)
    return not found or tuple(int(x) for x in found.groups()) >= ATTESTED_SINCE


def _notice(text):
    """Um aviso no stderr que nunca muda o rc: o vendor já foi trocado quando ele sai."""
    if sys.stderr is None:
        return
    try:
        sys.stderr.write(text + "\n")
        sys.stderr.flush()
    except (OSError, ValueError):
        try:  # o que ficou no buffer faria o Python sair com rc 120
            os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stderr.fileno())
        except (OSError, ValueError):
            pass


def attestation_line(stamp):
    """O que o carimbo registra da atestação, ou None no que não registra nada. Não muda o rc: o check não vai à rede."""
    attested, status = stamp.get("attestation"), stamp.get("attestation_status")
    if "signature" in stamp:
        if _signed(stamp["signature"]):
            return _("· ssh-signature: the stamp records a signature by {signer} ({key})").format(
                signer=_shown(stamp["signature"]["signer"]), key=stamp["signature"]["key"])
        return _("· ssh-signature: MALFORMED in the stamp (update --verify-ssh-signature checks it again)")
    if attested is not None:
        if _sound(attested):
            return _("· attestation: the stamp records a verification against {repo}").format(repo=attested["repo"])
        return _("· attestation: MALFORMED in the stamp (update --verify-attestation checks it again)")
    if status == NOT_CHECKED:
        return _("· attestation: NOT CHECKED (update --verify-attestation checks it)")
    if status == WAIVED:
        return _("· attestation: waived with --no-verify-attestation")
    return None


def check(dest, index=False, legacy_ok=False, allow_unreleased=False):
    """legacy_ok: o update aceita refazer um vendor da 4.8.1 gravado por um kit anterior (sem o .gitattributes).
    allow_unreleased: aceita o vendor de bancada (update --ref); sem ele, esse vendor dá rc 1."""
    dest = pathlib.Path(dest)
    if index:
        tree, links = _index_tree(dest)
        if STAMP not in tree:
            raise Broken(_("stamp {path} missing from the index: run git add on the vendor before check --index")
                         .format(path=dest / STAMP))
        with tempfile.TemporaryDirectory() as tmp:
            (pathlib.Path(tmp) / STAMP).write_bytes(tree[STAMP])
            stamp = read_stamp(tmp)
    else:
        stamp = read_stamp(dest)
        tree, links = {}, []
        for p in dest.rglob("*"):
            rel = p.relative_to(dest).as_posix()
            if p.is_symlink():
                links.append(rel)
            elif p.is_file():
                tree[rel] = p.read_bytes()
    if (stamp.get("unreleased") or stamp.get("tag") == UNRELEASED) and not allow_unreleased:
        print(_("UNRELEASED VENDOR  {dest} came from commit {commit} (update --ref, the bench before a tag), not from a "
                "release: bring a tag with update --tag").format(dest=dest, commit=str(stamp.get("commit"))[:12]))
        return 1
    want = stamp["files"]
    attrs = tree.pop(ATTRS, None)
    tree.pop(STAMP, None)
    got = {rel: sha256(data) for rel, data in tree.items()}
    lines = []
    if "gitattributes" in stamp:  # carimbo da 4.8.1 em diante: o .gitattributes do vendor é parte dele
        if attrs is None:
            lines.append(_("✗ missing  {path}").format(path=ATTRS))
        elif sha256(attrs) != stamp["gitattributes"]:
            lines.append(_("✗ edited   {path}").format(path=ATTRS))
    else:
        if attrs is not None:
            got[ATTRS] = sha256(attrs)
        if _version(stamp.get("version")) >= ATTRS_SINCE and not legacy_ok:
            # o kit da 4.8.0 trouxe a 4.8.1 sem gravar o .gitattributes: o vendor fica exposto à regra de fim de
            # linha do repo, e o update de novo, já com o kit novo, o grava
            lines.append(_("✗ missing  {path} (the stamp for {version} was written by an earlier kg_vendor: run the"
                           " update again, now with the new kit)").format(path=ATTRS, version=stamp["version"]))
    lines += [_("✗ edited   {path}").format(path=f) for f in sorted(want.keys() & got.keys()) if want[f] != got[f]]
    lines += [_("✗ missing  {path}").format(path=f) for f in sorted(want.keys() - got.keys() - set(links))]
    lines += [_("✗ extra    {path}").format(path=f) for f in sorted(got.keys() - want.keys())]
    lines += [_("✗ symlink  {path}").format(path=f) for f in sorted(links)]
    if lines:
        print("\n".join(lines))
        print(_("vendor diverges from tag {tag}: do not customize the contract in the adopter — redo the update,"
                " and if you need the change, send it to the product as a signal").format(tag=stamp["tag"]))
        return 1
    print(_("✓ vendor intact: {dest} = {tag} ({commit}), {n} files").format(
        dest=dest, tag=stamp["tag"], commit=stamp["commit"][:12], n=len(want)))
    status = attestation_line(stamp)
    if status:
        print(status)
    return 0


def _utf8_stdio():
    """A saída que vai para pipe ou arquivo sai em UTF-8 (no Windows, o padrão seria cp1252, que derruba o ✓ e entrega
    a quem consome o JSON outra codificação); no terminal, fica a do console, trocando o caractere que ela não tem."""
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            try:
                tty = stream.isatty()
            except ValueError:
                continue
            if tty:
                stream.reconfigure(errors="replace")
            else:
                stream.reconfigure(encoding="utf-8", errors="replace")


# o texto do --help em inglês (a fonte da tradução); a docstring do módulo é a versão pt-BR dele
DESCRIPTION = """Vendor KG-SSOT by pin: the adopter brings in the release by TAG, never by hand.

  update --tag T [--dest DIR] [--source REPO] [--force] [--profile P]
      Reads from the TAG (git archive, never the working tree) the files that the spec/release.json OF THAT tag
      lists, and replaces DIR entirely (a file that left the release goes away). Writes the vendor stamp
      DIR/.kg-ssot-version: tag, commit, version, contract and the sha256 of each file. From 4.8.1 on, writes
      DIR/.gitattributes with `* -text`: a nested attribute beats the repo's, and the adopter's line-ending rule
      (`*.json text eol=lf`, autocrlf) does not rewrite the release bytes in the index (the fixtures with CRLF on
      purpose). It does not commit: the adopter commits.
      DIR is replaced only if it does not exist, or if it has the stamp AND is intact (check rc 0); an edited
      vendor is replaced only with --force, so the local edit does not vanish silently.
      --source is the git repo (path or URL, such as the public repository https://github.com/marciocar/kg-ssot)
      that has the tag; the default is this script's repo, and it only works when that is the root of a
      KG-SSOT clone (inside a vendor, pass --source).
      --profile P brings only profile P from the tag's release.json: `gate` is the minimum to run the gate and
      the check (contract, reader, gate, vendor, language module, the trace check with the query module it
      imports and its schema, the vector module and its requirements, requirements, guide and license), without the suite. The stamp
      records the profile, check verifies only what the profile brought, and the next update INHERITS the
      profile from the stamp; --profile full goes back to the whole release.
      --verify-attestation (since 4.47) accepts the tree only if it matches the manifest the release attested: it
      downloads the release's <tag>.vendor-manifest.json, verifies its attestation with gh (the repository, the tag
      and the release workflow that signed it) and compares the sha256 of every file brought in and of the tag's
      spec/release.json. Any failure (no gh, no manifest, an attestation that does not verify, a differing file) gives
      rc 2 and leaves DIR untouched. It is optional because it needs gh and the network. --attestation-repo changes the
      attesting repository. The stamp records the verification, and the next update INHERITS it;
      --no-verify-attestation drops it on purpose. Since 4.82, bringing in an unverified tag that has a manifest prints
      a notice on stderr with the command that verifies it (the rc does not change), and the stamp keeps in
      attestation_status why it is missing: not-checked (nobody asked) or waived (--no-verify-attestation). check shows it.
      --verify-ssh-signature SIGNERS --signer NAME (since 4.82) is a second proof, for a release signed without GitHub
      Actions: the same manifest, signed with an SSH key in the namespace kg-ssot-release. It proves who approved these
      exact files, not that CI ran. SIGNERS is an allowed_signers file of yours, outside the vendor: never take it
      from the source. The manifest and its .sig come from the release, or from --manifest and --signature. The stamp
      records it as signature, with the fingerprint of the key. Going from one proof to the other is always explicit,
      and a tag older than the vendor is refused. The first update to such a release runs kg_release_verify.py first.
  update --ref COMMIT [--dest DIR] [--source REPO] [--force] [--profile P]
      Only for the bench before a tag (since 4.24): brings the tree of a commit that is not a release yet, with
      whatever spec/release.json it has (its version may still be the previous one). The stamp says "unreleased"
      in place of the tag and keeps the commit, and check refuses that vendor (rc 1) without --allow-unreleased:
      a bench vendor never passes for a release in an adopter's CI.
  check [--dest DIR] [--index] [--allow-unreleased]
      Recomputes the sha256 values and compares them with the stamp: a file edited, missing or extra (including
      bytecode in __pycache__ and symlinks) → rc 1. With --index, verifies the blobs in the git index (the stamp
      is also read from the index) instead of the working tree: that is what the commit will carry, and it
      catches, before the commit, a line-ending normalization that the working tree hides. You do not customize
      the contract in the adopter; a needed change goes back to the product as an issue in the public
      repository. LIMIT: the stamp vouches for itself; check catches an accidental edit, not someone who edits a
      file AND recomputes the stamp. The review of the adopter's PR catches that (the stamp diff is in plain
      view).
  manifest --tag T --out FILE [--source REPO]
      Writes the release manifest: the tag, the commit, the version and the sha256 of every file. The release workflow
      attests and attaches it; an adopter does not need to run it.

rc: 0 ok · 1 vendor diverges from the stamp · 2 broken input (tag does not exist, release.json missing or not
matching the tag, release entry with no file, tag member that is not a regular file, stamp missing, unreadable
or malformed, DIR without a stamp or edited without --force, an attestation that does not verify).
The kit's scripts do not write bytecode (sys.dont_write_bytecode): RUNNING the gate as a script does not dirty
the vendor. IMPORTING a kit module from another process does: Python writes the module's .pyc before it runs the
module's code. That is why the guide runs everything with `python3 -I -B`, and whoever imports the kit uses -B or
PYTHONDONTWRITEBYTECODE=1.
"""


def main(argv=None):
    ap = argparse.ArgumentParser(description=_(DESCRIPTION), formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    up = sub.add_parser("update", help=_("brings the release from the tag into the destination"))
    which = up.add_mutually_exclusive_group(required=True)
    which.add_argument("--tag")
    which.add_argument("--ref", help=_("a commit that is not a release yet, only for the bench before a tag"))
    up.add_argument("--dest", default=DEFAULT_DEST)
    up.add_argument("--source", help=_("git repo (path or URL) that has the tag (default: this script's clone)"))
    up.add_argument("--force", action="store_true", help=_("replaces a vendor that diverges from the stamp"))
    up.add_argument("--profile", help=_("brings only one profile of the release (e.g. gate, without the suite)"))
    up.add_argument("--verify-attestation", action=argparse.BooleanOptionalAction, default=None,
                    help=_("refuses a tree that does not match the manifest the release attested (needs gh)"))
    up.add_argument("--verify-ssh-signature", metavar="SIGNERS",
                    help=_("refuses a tree that does not match the manifest signed by --signer, a key of this "
                           "allowed_signers file of yours"))
    up.add_argument("--signer", help=_("the name of the signer in the SIGNERS file"))
    up.add_argument("--manifest", help=_("the signed manifest (default: downloaded from the release)"))
    up.add_argument("--signature", help=_("the signature of the manifest (default: the manifest plus .sig)"))
    up.add_argument("--attestation-repo", help=_("the owner/name repository that attests the release"))
    man = sub.add_parser("manifest", help=_("writes the release manifest that the release workflow attests"))
    man.add_argument("--tag", required=True)
    man.add_argument("--source", help=_("git repo (path or URL) that has the tag (default: this script's clone)"))
    man.add_argument("--out", required=True)
    ck = sub.add_parser("check", help=_("verifies the destination against the stamp"))
    ck.add_argument("--dest", default=DEFAULT_DEST)
    ck.add_argument("--index", action="store_true", help=_("verifies the git index blobs, not the working tree"))
    ck.add_argument("--allow-unreleased", action="store_true",
                    help=_("accepts a bench vendor (update --ref); without it, that vendor fails"))
    args = ap.parse_args(argv)
    _utf8_stdio()
    try:
        if args.cmd == "update":
            proof = None
            if args.verify_ssh_signature is not None:
                if args.verify_attestation is not None or not args.verify_ssh_signature or not args.signer \
                        or "" in (args.manifest, args.signature):
                    raise Broken(_("--verify-ssh-signature needs --signer, takes no empty value and does not combine with the "
                                   "attestation options"))
                proof = {"signers": args.verify_ssh_signature, "signer": args.signer, "manifest": args.manifest,
                         "signature": args.signature}
            elif (args.signer, args.manifest, args.signature) != (None, None, None):
                raise Broken(_("--signer, --manifest and --signature only go with --verify-ssh-signature"))
            return update(args.dest, args.tag, args.source, args.force, args.profile, args.ref,
                          verify=args.verify_attestation, attestation_repo=args.attestation_repo, proof=proof)
        if args.cmd == "manifest":
            return write_manifest(args.tag, args.source, args.out)
        return check(args.dest, args.index, allow_unreleased=args.allow_unreleased)
    except (Broken, OSError, tarfile.TarError) as exc:
        print(_("BROKEN VENDOR  {error}").format(error=exc))
        return 2


if __name__ == "__main__":
    sys.exit(main())
