#!/usr/bin/env bash
# PreModelSwitch + PostModelSwitch — guarda do modelo da SESSÃO (Onion). LIBERA, LOGA e CORRIGE; não veta.
# Selo de 2026-09-02 ("1 + 3": vetava downgrade, logava sempre) SUPERADO em 2026-12-22 (KG-365) pela palavra
# do maestro: «não precisam ser vetados, precisam ser liberados e trocados; quando acontece um problema, as
# coisas têm que ser ajustadas para o caminho correto» e, na pergunta seguinte, «Libera e corrige». O gatilho
# foi a guarda vetar o /model DELE duas vezes (Opus 5.5 em 2026-10-03, Opus 5.6 em 2026-12-22): o modelo era
# MAIS NOVO que a escada, e o defeito estava na escada, não na troca.
#
# ── O QUE MEDE (não o que declara) ────────────────────────────────────────────────────────────
# O evento existe e dispara (E_PREMODELSWITCH_DISPARO_MEDIDO_0902, Claude Code >= 2.1.251): payload
# com from_model/to_model/requested_model/source e o custo de cache da troca. exit 2 no Pre BLOQUEARIA a
# troca; esta guarda não usa mais esse poder (veja DECISÃO abaixo).
#
# ── DECISÃO (2026-12-22, KG-365) ──────────────────────────────────────────────────────────────
# A escada é `session_models:` + `session_floor:` no eixo E6-fronteira-modelos de docs/onion/radar-baselines.yaml.
# Sufixo de contexto (`[1m]`) é ignorado no match. Toda troca PASSA (rc 0); o que muda é o registro:
#  · na escada                      → allow, ladder = same | restored | degraded (posição na escada);
#  · piso pelo /model (picker)      → allow, ladder=degraded + aviso (antes era veto);
#  · fora da escada e MAIS NOVO     → allow, ladder=ahead, e dispara a CORREÇÃO: uma linha em
#    (mesma família com versão maior,   ${XDG_STATE_HOME:-~/.local/state}/onion/model-lineup/pending.tsv (data, de, para, fonte;
#     ou família ausente da escada      uma por modelo), mensagem no stderr com o próximo passo (selar o modelo em
#     com geração ≥ a maior dela)        session_models; settings.json:fallbackModel é PROJEÇÃO — REGRA 70) e, com o
#                                       tm.sh presente, UM card por modelo (`item.create --origin achado --no-match`,
#                                       o portão busca antes de abrir) em segundo plano, fora do teto de 5 s do hook;
#  · fora da escada e MAIS VELHO    → allow, ladder=degraded + aviso (o session-degraded-notice.sh repete a cada prompt);
#  · id que não se lê (alias, outro formato) → allow, ladder=unknown + aviso. ESCOLHA DECLARADA: SEM veto para id
#    malformado — não há medida de payload malformado vindo do harness, e vetar o que não se entende é o mesmo
#    defeito que esta mudança cura (o maestro barrado por uma lista).
#  · baseline presente sem `session_models:` legível → allow, `unreadable` + aviso alto (fail-LOUD, não fail-closed;
#    o lint cobra a chave pela REGRA 65 (baseline presente sem session_models legível)).
# Por isso o settings.json não declara mais `onFailure: block` neste hook: sem veto, o block só faria a FALHA
# do hook virar veto (o veto-onfailure-check.sh acusa block em hook que não veta).
#
# ── FRONTEIRAS DECLARADAS ─────────────────────────────────────────────────────────────────────
#  · Sem o arquivo de baselines (adotante via /meta:adopt não o carrega) a guarda se DESARMA e loga `disarmed`.
#  · Só a sessão principal emite o evento (subagentes herdam por env, não por /model).
#  · Em processo < 2.1.251 o hook NÃO É CHAMADO; session-version-drift.sh (UserPromptSubmit) denuncia o processo velho.
#  · "Mais novo" é inferido do id (claude-<família>-<versão>[-AAAAMMDD]), não de um catálogo: uma família nova
#    com geração menor que a maior da escada (ex.: haiku-4-5 com escada em 5) conta como MAIS VELHA.
#  · Log em .claude/sessions/model-switch.jsonl (gitignorado por default): Pre grava a decisão
#    (allow|disarmed|unreadable) com o campo ladder, Post grava `applied` — a série por modelo da REGRA 65.
#  · Mesmo modelo com outra grafia (data, prefixo de região `us.anthropic.`, `-v1:0`, `@data`) conta como o degrau dele.
#  · Id fora do alfabeto [a-z0-9.@:_-] (aspas, `;`, `$(`) é ilegível: vira `unknown`, nunca título de card. O log
#    tira aspas, barras e controles dos campos antes de gravar (o JSON não aceita chave injetada).
#  · O card corre num processo próprio (setsid quando há), sem stdin/stdout/stderr do hook; marcador por modelo
#    com noclobber (uma vez só), APAGADO se o tm.sh falha por outro motivo que «já existe» (rc 1), para tentar de novo.
set -uo pipefail
input="$(cat 2>/dev/null)" || input=""
[ -n "${input}" ] || exit 0
read -r ev from to req src ctx usd < <(printf '%s' "${input}" | python3 -I -c '
import json,sys
d=json.load(sys.stdin)
g=lambda k: "".join("_" if c.isspace() else c for c in str(d.get(k,"") or "")) or "-"
print(g("hook_event_name"),g("from_model"),g("to_model"),g("requested_model"),g("source"),g("context_tokens"),g("estimated_cache_write_usd"))' 2>/dev/null) || {
  # JSON ilegível cai aqui também (2026-11-04): o `{}` de antes dava evento vazio e exit 0, a falha virando permissão.
  # SEM python3 (ausente ou morto) o `read` falhava e a guarda saía 0 — downgrade liberado por dentro, que o
  # onFailure block não cobre (passada adversarial de fix/vetos-fail-closed, 2026-10-11). Os campos são
  # strings simples: o leitor de JSON em bash dos vetos basta (os numéricos ficam "-", só vão ao log).
  # shellcheck source=lib/invocation-lines.sh
  . "$(dirname "${BASH_SOURCE[0]}")/lib/invocation-lines.sh" 2>/dev/null || exit 0
  _f() { local v; v="$(printf '%s' "${input}" | onion_json_string_field "$1")" || v=""; v="${v// /_}"; printf '%s' "${v:--}"; }
  ev="$(_f hook_event_name)"; from="$(_f from_model)"; to="$(_f to_model)"; req="$(_f requested_model)"
  src="$(_f source)"; ctx=-; usd=-
}
[ -n "${ev:-}" ] && [ "${ev}" != "-" ] || exit 0
root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
bl="${ONION_RADAR_BASELINES:-${root}/docs/onion/radar-baselines.yaml}"
log="${ONION_MODEL_SWITCH_LOG:-${root}/.claude/sessions/model-switch.jsonl}"
_j() { local v="${1//\\/}"; v="${v//\"/}"; printf '%s' "${v//[$'\001'-$'\037']/}"; }   # campo seguro para o JSON do log
_log() {  # <decision>
  mkdir -p "$(dirname "${log}")" 2>/dev/null || return 0
  printf '{"ts":"%s","event":"%s","from":"%s","to":"%s","requested":"%s","source":"%s","context_tokens":"%s","cache_write_usd":"%s","decision":"%s","ladder":"%s","session":"%s"}\n' \
    "$(date -Is 2>/dev/null || date)" "$(_j "${ev}")" "$(_j "${from}")" "$(_j "${to}")" "$(_j "${req}")" "$(_j "${src}")" "$(_j "${ctx}")" "$(_j "${usd}")" "$1" "${ladder:-}" "$(_j "${CLAUDE_CODE_SESSION_ID:-}")" >> "${log}" 2>/dev/null || true
}
if [ "${ev}" = "PostModelSwitch" ]; then _log applied; exit 0; fi
[ "${ev}" = "PreModelSwitch" ] || exit 0
if [ ! -f "${bl}" ]; then _log disarmed; exit 0; fi
# lista sob `session_models:` (uma chave por linha; o radar é awk, e esta guarda também)
allowed="$(awk '
  /^[[:space:]]*session_models:[[:space:]]*(#.*)?$/ {f=1; next}
  f && /^[[:space:]]*-[[:space:]]*/ { sub(/^[[:space:]]*-[[:space:]]*/,""); sub(/[[:space:]]*#.*$/,""); gsub(/"/,""); if ($0!="") print; next }
  f { f=0 }' "${bl}" 2>/dev/null)"
if [ -z "${allowed}" ]; then
  ladder=unknown; _log unreadable
  echo "GUARDA-PREMODELSWITCH: troca ${from} → ${to} LIBERADA sem conferência — ${bl} existe mas não tem 'session_models:' legível. Corrija o eixo E6 do baseline (/meta:radar E6-fronteira-modelos); o lint (REGRA 65) cobra a chave." >&2
  exit 0
fi
to_base="${to%%\[*}"      # claude-fable-5-1[1m] → claude-fable-5-1
from_base="${from%%\[*}"
floor="$(awk '/^[[:space:]]*session_floor:[[:space:]]*/ { sub(/^[[:space:]]*session_floor:[[:space:]]*/,""); sub(/[[:space:]]*#.*$/,""); gsub(/"/,""); print; exit }' "${bl}" 2>/dev/null)"
ladder_all="$(printf '%s\n' "${allowed}"; [ -n "${floor}" ] && printf '%s\n' "${floor}")"
# posicao na escada (0 = primario … n = piso): sobe = restored, desce = degraded, igual = same
_pos() { local i=0 m; while IFS= read -r m; do [ "$m" = "$1" ] && { echo "$i"; return; }; i=$((i+1)); done <<< "${ladder_all}"; echo "-1"; }
# id → "família<TAB>versão" (versão = números separados por '-', sem o sufixo de data de 8 dígitos); vazio = ilegível
_parse() {
  local s="$1" fam ver
  [[ "${s}" =~ ^[a-z0-9.@:_-]+$ ]] || return 1   # alfabeto de id de modelo; o resto é ilegível (nunca vira argumento)
  if [[ "${s}" =~ claude-([a-z]+)-([0-9]+(-[0-9]+)*) ]]; then fam="${BASH_REMATCH[1]}"; ver="${BASH_REMATCH[2]}"
  elif [[ "${s}" =~ claude-([0-9]+(-[0-9]+)*)-([a-z]+) ]]; then fam="${BASH_REMATCH[3]}"; ver="${BASH_REMATCH[1]}"   # claude-3-5-sonnet-…
  else return 1; fi
  ver="$(sed -E 's/(^|-)[0-9]{8}$//' <<< "${ver}")"
  [ -n "${ver}" ] || return 1
  printf '%s\t%s\n' "${fam}" "${ver}"
}
_vgt() {  # <a> <b> → 0 se a > b (componentes numéricos separados por '-')
  local -a a b; local i n x y
  IFS=- read -r -a a <<< "$1"; IFS=- read -r -a b <<< "$2"
  n=${#a[@]}; [ "${#b[@]}" -gt "${n}" ] && n=${#b[@]}
  for ((i=0; i<n; i++)); do x=$((10#${a[i]:-0})); y=$((10#${b[i]:-0})); [ "${x}" -gt "${y}" ] && return 0; [ "${x}" -lt "${y}" ] && return 1; done
  return 1
}
# degrau de um id: igualdade exata, ou a mesma família+versão com outra grafia (data, prefixo de região, -v1:0)
_rung() {
  local p i=0 m q; p="$(_pos "$1")"; [ "${p}" -ge 0 ] && { echo "${p}"; return; }
  q="$(_parse "$1")" || { echo "-1"; return; }
  while IFS= read -r m; do [ "$(_parse "${m}")" = "${q}" ] && { echo "${i}"; return; }; i=$((i+1)); done <<< "${ladder_all}"
  echo "-1"
}
pf="$(_rung "${from_base}")"; pt="$(_rung "${to_base}")"
if [ "${pt}" -ge 0 ]; then
  [ "${pt}" -ne "$(_pos "${to_base}")" ] && to_base="$(sed -n "$((pt+1))p" <<< "${ladder_all}")"   # grafia → o degrau
  ladder=same; [ "${pt}" -gt "${pf}" ] && [ "${pf}" -ge 0 ] && ladder=degraded; [ "${pt}" -lt "${pf}" ] && ladder=restored
  # origem fora da escada (mais velho, mais novo ou ilegível): o primário RESTAURA (desliga o aviso), o resto degrada
  if [ "${pf}" -lt 0 ]; then if [ "${pt}" -eq 0 ]; then ladder=restored; else ladder=degraded; fi; fi
  if [ -n "${floor}" ] && [ "${to_base}" = "${floor}" ]; then
    ladder=degraded; _log allow
    echo "GUARDA-PREMODELSWITCH: sessão DEGRADADA ao piso '${floor}' (${src}). Volte ao primário com /model assim que der; o aviso repete a cada prompt." >&2
    exit 0
  fi
  _log allow; exit 0
fi
# fora da escada: situar pelo id
if ! parsed="$(_parse "${to_base}")"; then
  ladder=unknown; _log allow
  echo "GUARDA-PREMODELSWITCH: troca ${from} → ${to} LIBERADA — '${to_base}' não se lê como claude-<família>-<versão>, então não sei situá-lo na escada (docs/onion/radar-baselines.yaml, eixo E6). Registrado no log." >&2
  exit 0
fi
tfam="${parsed%%$'\t'*}"; tver="${parsed#*$'\t'}"
fam_max=""; gen_max=""
while IFS= read -r m; do
  p="$(_parse "${m}")" || continue
  pfam="${p%%$'\t'*}"; pver="${p#*$'\t'}"
  { [ -z "${gen_max}" ] || _vgt "${pver%%-*}" "${gen_max}"; } && gen_max="${pver%%-*}"
  [ "${pfam}" = "${tfam}" ] || continue
  { [ -z "${fam_max}" ] || _vgt "${pver}" "${fam_max}"; } && fam_max="${pver}"
done <<< "${ladder_all}"
newer=0
if [ -n "${fam_max}" ]; then _vgt "${tver}" "${fam_max}" && newer=1
elif [ -z "${gen_max}" ] || ! _vgt "${gen_max}" "${tver%%-*}"; then newer=1; fi
if [ "${newer}" = 0 ]; then
  ladder=degraded; _log allow
  echo "GUARDA-PREMODELSWITCH: troca ${from} → ${to} LIBERADA e DEGRADADA — '${to_base}' é mais velho que a escada ($(tr '\n' ' ' <<< "${ladder_all}")). O aviso repete a cada prompt até a volta ao primário com /model." >&2
  exit 0
fi
ladder=ahead; _log allow
to_base="claude-${tfam}-${tver}"   # canônico: outra grafia do mesmo modelo novo é UMA pendência e UM card
# CORREÇÃO: a escada ficou para trás do modelo. Registro local (uma linha por modelo) + card (uma vez por modelo).
if [ -n "${ONION_MODEL_LINEUP_STATE:-}" ]; then sdir="${ONION_MODEL_LINEUP_STATE}"
elif [ -n "${XDG_STATE_HOME:-}" ]; then sdir="${XDG_STATE_HOME}/onion/model-lineup"
elif [ -n "${HOME:-}" ]; then sdir="${HOME}/.local/state/onion/model-lineup"
else sdir="${root}/.claude/sessions/model-lineup"; fi   # sem HOME (env -i): o set -u não derruba a correção
pending="${sdir}/pending.tsv"
if mkdir -p "${sdir}" 2>/dev/null; then
  if ! awk -F'\t' -v m="${to_base}" '$3==m {f=1} END {exit !f}' "${pending}" 2>/dev/null; then
    printf '%s\t%s\t%s\t%s\n' "$(date -u +%FT%TZ 2>/dev/null || date)" "${from_base}" "${to_base}" "${src}" >> "${pending}" 2>/dev/null || true
  fi
fi
echo "GUARDA-PREMODELSWITCH: troca ${from} → ${to} LIBERADA — '${to_base}' é MAIS NOVO que a escada e ainda não está nela. Próximo passo: selar '${to_base}' em session_models do eixo E6 de docs/onion/radar-baselines.yaml e projetar settings.json:fallbackModel (REGRA 70 (fallbackModel do settings.json é PROJEÇÃO da escada de modelos)). Pendência em ${pending}." >&2
tm="${ONION_TM_SH:-${root}/.claude/utils/task-manager/tm.sh}"
mark="${sdir}/card-${to_base//[^A-Za-z0-9._-]/_}"
if [ -f "${tm}" ] && [ "${ONION_MODEL_LINEUP_CARD:-on}" != off ] && [ -d "${sdir}" ] && ( set -o noclobber; : > "${mark}" ) 2>/dev/null; then
  # fora do teto de 5 s do hook e do grupo de processos dele: o portão do item.create busca nos cards e nos grafos
  # antes de abrir (rc 1 = já existe, ou recusa do portão: o marcador fica); outra falha apaga o marcador
  card_sh='cd "$1" 2>/dev/null || exit 0
bash "$2" item.create --title "$3" --origin achado --priority 2 --no-match "$4" --description "$5" > "$6.out" 2>&1; rc=$?
[ "${rc}" = 0 ] || [ "${rc}" = 1 ] || rm -f "$6"'
  title="[core] escada de modelos: selar ${to_base} no eixo E6 (troca do maestro para modelo mais novo que a escada)"
  desc="A guarda PreModelSwitch liberou ${from_base} → ${to_base} (${src}) em $(date -u +%F): o modelo é mais novo que session_models de docs/onion/radar-baselines.yaml. Selar na escada e projetar settings.json:fallbackModel (REGRA 70). Pendência local: ${pending}."
  if command -v setsid >/dev/null 2>&1; then
    setsid -f bash -c "${card_sh}" _ "${root}" "${tm}" "${title}" "${to_base}" "${desc}" "${mark}" </dev/null >/dev/null 2>&1 && card_fg=0 || card_fg=1
  else card_fg=1; fi
  if [ "${card_fg}" = 1 ]; then   # sem setsid, ou setsid sem -f (busybox): subshell em segundo plano
    ( bash -c "${card_sh}" _ "${root}" "${tm}" "${title}" "${to_base}" "${desc}" "${mark}" ) </dev/null >/dev/null 2>&1 &
    disown 2>/dev/null || true
  fi
fi
exit 0
