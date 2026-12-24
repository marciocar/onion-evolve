#!/usr/bin/env bash
# session-waiting.sh: publica, por sessão, se ela está parada esperando uma pessoa (KG-vps-543, fatia 2).
#
# POR QUÊ (2026-12-24): o bloco `calls` da cena não sabia dizer se uma sessão espera resposta, e por isso a tela nunca
#   podia afirmar «nada precisa de você». Quem lê é o .claude/utils/scene/scene_calls.py.
# O QUE GRAVA: lib/session-waiting.py diz o formato e os eventos. Nunca o texto da pergunta, do comando ou do prompt.
# CONTRATO: sempre sai 0, sem saída, sem rede, teto de 3 s. No settings.json roda com `async: true` (não atrasa a
#   sessão), menos em dois eventos síncronos: o SessionEnd, porque a sessão fecha logo depois, e o Interrupt, em que o
#   Claude Code ignora o `async` (doc oficial de hooks); nele o próximo prompt já pode ser enviado enquanto o hook roda.
# Bancada: run_session_waiting_selftests em .claude/validation/lint-selftest.sh.
lib="$(dirname "${BASH_SOURCE[0]}")/lib/session-waiting.py"
if command -v timeout >/dev/null 2>&1; then timeout 3 python3 -I -S "$lib" >/dev/null 2>&1
else python3 -I -S "$lib" >/dev/null 2>&1; fi
exit 0
