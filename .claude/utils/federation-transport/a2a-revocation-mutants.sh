#!/usr/bin/env bash
# a2a-revocation-mutants.sh — prova que cada trava do leitor da lista de revogação é VIGIADA pela bancada.
# Para cada mutante: copia a2a-revocation.py para um dir temporário, remove ou afrouxa UMA trava e roda a
# a2a-revocation-bench.py contra a cópia (A2A_REVOCATION_READER). O mutante tem de REPROVAR a bancada; mutante que
# passa é trava sem teste. Âncora que não casa (o código mudou) também reprova: âncora velha não é prova.
# Ficam sem mutante, declarados: owner-not-dir-owner (forjar outro dono pede root, a bancada roda sem ele) e o io-error/internal-error (a bancada não provoca falha de disco).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="${HERE}/a2a-revocation.py"
BENCH="${HERE}/a2a-revocation-bench.py"
work="$(mktemp -d)"; trap 'rm -rf "${work}"' EXIT

killed=0; survived=0; broken=0
# nome @@ trecho original (literal) @@ substituto (literal)
mutants=(
  "sem-membro-revogado@@    if member in rm:
        return \"member-revoked\"@@    if False:
        return \"member-revoked\""
  "sem-kid-revogado@@    if kid is not None and kid in rk:@@    if False:"
  "sem-vencimento@@    if now >= nu:
        raise Unavailable(\"stale\")@@    if False:
        raise Unavailable(\"stale\")"
  "vencimento-frouxo@@    if now >= nu:@@    if now > nu:"
  "sem-teto-de-validade@@    if nu <= tu or nu - tu > MAX_VALIDITY_S:@@    if nu <= tu:"
  "sem-futuro@@    if tu > now + CLOCK_SKEW_S:@@    if False:"
  "pula-entrada-ruim@@        if not isinstance(e, dict) or not MEMBER_KEYS_REQ <= set(e) <= MEMBER_KEYS_REQ | MEMBER_KEYS_OPT:
            raise Unavailable(\"bad-member-entry\")@@        if not isinstance(e, dict) or not MEMBER_KEYS_REQ <= set(e) <= MEMBER_KEYS_REQ | MEMBER_KEYS_OPT:
            continue"
  "motivo-livre@@        if e[\"reason\"] not in REASONS:
            raise Unavailable(\"bad-member-entry\")@@        if False:
            raise Unavailable(\"bad-member-entry\")"
  "sem-dup@@    except _Dup:
        raise Unavailable(\"duplicate-key\")@@    except _Dup:
        raise Unavailable(\"not-json\")"
  "sem-chaves-de-topo@@    if set(doc) != TOP_KEYS:@@    if not TOP_KEYS <= set(doc):"
  "sem-versao@@    if doc[\"version\"] != 1 or isinstance(doc[\"version\"], bool):@@    if doc[\"version\"] != 1:"
  "sem-tipo@@    if doc[\"type\"] != LIST_TYPE:@@    if False:"
  "sem-sequencia@@    if not isinstance(seq, int) or isinstance(seq, bool) or seq < 1:@@    if not isinstance(seq, int):"
  "segue-symlink@@os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK@@os.O_RDONLY | os.O_NONBLOCK"
  "open-bloqueante@@os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK@@os.O_RDONLY | os.O_NOFOLLOW"
  "aceita-gravavel@@        if st.st_mode & 0o022:
            raise Unavailable(\"writable-by-others\")@@        if st.st_mode & 0o002:
            raise Unavailable(\"writable-by-others\")"
  "aceita-dir-gravavel@@    if dst.st_mode & 0o022:@@    if dst.st_mode & 0o002:"
  "sem-pino-de-dono@@        if pin and (not pin.isdigit() or st.st_uid != int(pin)):@@        if False:"
  "sem-teto-de-tamanho@@MAX_BYTES = 1024 * 1024@@MAX_BYTES = 1024 * 1024 * 1024"
  "relativo-aceito@@    if not os.path.isabs(p):
        raise Unavailable(\"path-not-absolute\")@@    if False:
        raise Unavailable(\"path-not-absolute\")"
  "ausente-vira-permitido@@        if e.errno == errno.ENOENT:
            raise Unavailable(\"absent\")@@        if e.errno == errno.ENOENT:
            return b'{\"version\":1,\"type\":\"onion-a2a-revocation-list\",\"issuer\":\"x\",\"sequence\":1,\"this_update\":\"2020-01-01T00:00:00Z\",\"next_update\":\"2099-01-01T00:00:00Z\",\"members\":[],\"keys\":[]}'"
  "ilegivel-vira-permitido@@        return _out({\"result\": \"unavailable\", \"reason\": f\"revocation-list-{e}\"}, EXIT_UNAVAILABLE)
    why = decide(parsed, a.member, a.kid)@@        return _out({\"result\": \"allowed\", \"reason\": \"ok\"}, EXIT_ALLOWED)
    why = decide(parsed, a.member, a.kid)"
  "escrita-gravavel@@    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644)
    try:
        os.fchmod(fd, 0o644)@@    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o664)
    try:
        os.fchmod(fd, 0o664)"
  "revoke-sem-sequencia@@    doc[\"sequence\"] += 1@@    doc[\"sequence\"] += 0"
  "sem-trava@@    fcntl.flock(lf, fcntl.LOCK_EX)@@    pass"
  "grava-no-lugar@@    os.rename(tmp, path)@@    open(path, \"wb\").write(open(tmp, \"rb\").read()); os.unlink(tmp)"
  "refresh-sem-prazo@@    doc[\"next_update\"] = _iso(now + days * 86400)@@    pass"
)

# CONTROLE POSITIVO (SAC-1002, 2026-12-08): a cópia SEM mutação, no MESMO arranjo dos mutantes (o dir temporário,
# apontada pela A2A_REVOCATION_READER), tem de passar a bancada antes de qualquer mutante contar. Sem isto, uma cópia
# que quebra fora do lugar (import, caminho relativo) faz TODO mutante "morrer" por acidente, e a saída da bancada vai
# para /dev/null: a catraca seria vácua sem ninguém ver (o achado do company-brain no SAC-994).
cp "${SRC}" "${work}/clean.py"
if ! A2A_REVOCATION_READER="${work}/clean.py" timeout 120 python3 "${BENCH}" >/dev/null 2>&1; then
  echo "  ✗ controle positivo: a cópia LIMPA reprova a bancada no arranjo dos mutantes — nenhum mutante conta"
  echo "a2a-revocation-mutants: controle positivo VERMELHO (rode a bancada com A2A_REVOCATION_READER=<cópia> para ver)"
  exit 1
fi
echo "  ✓ controle positivo: a cópia limpa passa a bancada no arranjo dos mutantes"

for m in "${mutants[@]}"; do
  name="${m%%@@*}"; rest="${m#*@@}"; from="${rest%%@@*}"; to="${rest#*@@}"
  mut="${work}/${name}.py"
  FROM="${from}" TO="${to}" perl -0pe 's/\Q$ENV{FROM}\E/$ENV{TO}/' "${SRC}" > "${mut}"
  if cmp -s "${SRC}" "${mut}"; then
    echo "  ✗ ${name}: âncora não casou (o código mudou) — mutante quebrado"; broken=$((broken + 1)); continue
  fi
  if A2A_REVOCATION_READER="${mut}" timeout 120 python3 "${BENCH}" >/dev/null 2>&1; then
    echo "  ✗ ${name}: SOBREVIVEU (a bancada não vigia esta trava)"; survived=$((survived + 1))
  else
    echo "  ✓ ${name}: morto"; killed=$((killed + 1))
  fi
done
total=${#mutants[@]}
echo "a2a-revocation-mutants: ${killed}/${total} mortos (sobreviventes ${survived}, quebrados ${broken})"
[ "${killed}" -eq "${total}" ]
