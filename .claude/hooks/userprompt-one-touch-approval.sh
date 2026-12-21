#!/usr/bin/env bash
# Hook UserPromptSubmit do «PODE RODAR» (autorização de um toque, nível 1) — Onion.
#
# DEFEITO DATADO (2026-11-18): o ato que só o maestro roda (o merge de PR que toca a própria catraca) exigia que ele
# copiasse o comando para o terminal dele. Ele aprovou o desenho no mesmo dia: dizer «pode rodar» no prompt da sessão
# e o ato preparado rodar ali, com NÍVEL por ato («isso pode virar até 2fa no futuro»).
#
# O que faz: quando o prompt é EXATAMENTE a frase (aparadas as bordas) e a sessão tem um pedido pendente, grava a
# aprovação (hash do pedido, TTL de 10 min, uso único conferido pelo executor). Mensagem com moldura de outra sessão
# ou de sistema, ou a frase dentro de texto maior, NÃO autoriza, e o hook diz isso em uma linha. Sem a frase: silêncio.
# PALAVRA COM NÚMERO (2026-11-25, pedido do maestro): «pode rodar 1763», «pode rodar #1763», «merge 1763», «pode mergear
# 1763», «pode rodar 1763 e 1765», como mensagem inteira, gravam SEM pedido prévio uma aprovação por PR (repo do cwd, head
# lido no forge agora, nível 1, 10 min, uso único); a saída diz o comando que a sessão roda, um por PR (o executor do
# merge verificado com `<n> --one-touch`), e ele confere todos os gates na hora. Frase com número e texto a mais: recusa.
# NUNCA bloqueia o prompt (exit 0 sempre) e NÃO usa "ask" (relatado como auto-aprovado em bypassPermissions).
# Falha FECHADA: sem python3, sem payload legível ou com qualquer erro, não autoriza.
#
# TETO (honestidade): camada de CONFORMIDADE, não fronteira de segurança — no mesmo usuário Unix o agente pode forjar o
# arquivo de aprovação. O hook não vê a entrada do transcript da mensagem atual (o harness a grava depois do hook,
# medido em 2026-11-18); quem confere origin.kind=human no transcript é o executor, na hora do ato.
# Motor e esquema: .claude/utils/approval/ (one_touch.py, act-request.schema.json, README.md).
#
# A BATUTA (SAC-671, 2026-12-02), o mesmo hook estendido em vez de um segundo: «batuta dourada até 18h», «batuta até
# amanhã 9h», «batuta dourada por 4h» (teto 24 h, sem prazo não concede) e «solta a batuta», como mensagem inteira,
# gravam ou apagam a CONCESSÃO fora do repo (motor .claude/utils/approval/baton_grant.py); com ela o veto do MOAT deixa a
# sessão rodar o merge de guarda do core com --maestro, e cada uso vai ao diário. As frases não se cruzam com as do
# «pode rodar»; se uma mensagem acender as duas, vale a da batuta (um só JSON no stdout). Mesmo teto: conformidade.
# A CONCESSÃO DISPARA O PULSO (SAC-1580, 2026-12-21): o motor grava o marcador grant-pulse-<sessão>.tsv e o auxiliar
# lib/grant_pulse_kick.py lança o pulso completo em fundo com --self; o hook de fim de turno cobra o carimbo (barra 7).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE="${HERE}/../utils/approval/one_touch.py"
BATON="${HERE}/../utils/approval/baton_grant.py"
command -v python3 >/dev/null 2>&1 || exit 0
input="$(cat)"
if [ -f "${BATON}" ]; then
  out="$(printf '%s' "${input}" | python3 -I "${BATON}" hook 2>/dev/null)"
  if [ -n "${out}" ]; then
    # SAC-1580: a concessão grava o marcador grant-pulse-<sessão>.tsv e o auxiliar dispara o pulso completo em fundo (sem
    # marcador fresco ele não faz nada); fica fora do motor para o pulso não virar fecho do veto (REGRA 117)
    [ -f "${HERE}/lib/grant_pulse_kick.py" ] && printf '%s' "${input}" | python3 -I "${HERE}/lib/grant_pulse_kick.py" >/dev/null || true
    printf '%s\n' "${out}"; exit 0
  fi
fi
[ -f "${ENGINE}" ] || exit 0
printf '%s' "${input}" | python3 -I "${ENGINE}" hook 2>/dev/null
exit 0
