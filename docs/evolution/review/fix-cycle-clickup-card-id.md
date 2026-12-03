---
branch: fix/cycle-clickup-card-id
pr: pendente
date: 2026-12-03
reviewed_diff_sha256: 499690366a51b307426bd660cc3f51154f90b7cc9ba1f8158246df03fe84ea0c
reviewed_code_sha256: 03791a52cd41d6f1d7cfe2841bc99741aba3102af1dbf8e9df4ed2842f7e4414
reviewed_head: 429c1540b
findings_total: 9
findings_real: 9
findings_blocking: 4
tokens: 162041
duration_min: 6
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (sonnet, só leitura), três passadas"
nota: "a bancada 100/0 foi rodada pela sessão; o refutador mediu as regex com strings literais"
---

# Passada adversarial: `fix/cycle-clickup-card-id`

## O que muda

O hub pediu o /engineer:cycle para um card do ClickUp (id nativo wdqp10u2t9) e o condutor recusava («card inválido», forma ABC-123). Agora o condutor aceita o id nativo (5 a 15, a janela do adapter; a invocação é explícita e o tm.sh confere o card), o hook do recibo o credita com contexto e o cycle-classify o lê na branch.

## Achados

1. (blocking, passada 1) a forma sozinha casava 98% dos sha curtos e palavras com dígito (utf8mb4) no hook — curado com contexto: 1º token, etapa do ciclo de task, provider clickup, não-commit do repo.
2. (blocking, passada 1) o cycle-classify não via o id — curado: lê na branch com provider clickup.
3. (blocking, passada 2) a janela 5-15 aceitava fase1/phase2 como 1º token — curado: forma estreita 9-10 com 2+ dígitos.
4. (blocking, passada 2) o classificador tirava card de qualquer token da branch (oauth2, utf8mb4) — curado: só o 1º segmento depois do tipo.
5. (non-blocking) a forma documentada (86 + 7) não fecha com o id real do hub (10 caracteres, sem 86): a regra segue o dado medido.

## Mutantes

Cada guarda com caso que a isola e mutante que morde: forma estreita, etapa fora do ciclo (meta:peek), sha de commit, provider linear, classificador (provider e 1º segmento), condutor (id nativo × palavra). engineer_cycle + cycle_receipt: 100/0.

## Limites declarados

- Tokens de 9-10 com 2+ dígitos (base64enc, 20241203a) ainda casam no 1º token de etapa do ciclo num repo ClickUp, e no 1º segmento de branch: o custo é recibo ou evidência espúria. Conferir no task manager exigiria rede no hook.
- O classificador não confere se o segmento é commit; branch sem / é lida inteira; o provider do classificador é medido no cwd do processo.
- O # é aceito no hook e recusado no condutor (falha alta, não silenciosa).
- Cura do CI (lane 2, zoho_adapter): o comentário do CARD_RE enumerava providers sem o zoho; reescrito sem enumerar (só comentário, nenhuma lógica mudou).
- Cura do CI (cycle_receipt): o caso do sha de commit era vácuo quando o sha aleatório caía fora da forma; agora commita até cair nela (só bancada).
- Passada 4 (só leitura, HEAD 429c1540b): APROVADO; o laço do caso de sha é limitado (40), falha fechado, e o critério concorda com a regex do hook em 200 mil shas simulados.
