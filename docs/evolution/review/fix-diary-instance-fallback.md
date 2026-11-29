---
branch: fix/diary-instance-fallback
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 455913ccd85577879068f0cf80d0646278b4ca00d01d398814d28b72acf8fff6
reviewed_code_sha256: 3289ae106f8de18007d39d98425ad2edf8d24ffd3f17245cdc250a5efd577de1
findings_total: 3
findings_real: 3
findings_blocking: 0
findings_fixed: 0
tokens: 113804
duration_min: 4
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose (refutador isolado, só leitura, sem o contexto da conversa)
nota: "ciclo leve declarado (SAC-587): o refutador isolado fez o papel dos quatro agentes do pre-pr, com 1 subagente em voo; o lint-selftest.sh é catraca e o merge espera o maestro"
---

# Passada: `fix/diary-instance-fallback`

## O que muda
Sem a linha `instance:` no `.claude/.onion-version`, o awk sai 0 sem saída e o `|| basename` não disparava. O fallback
passa a testar a saída vazia no `diary-index.sh`, no trecho do `/meta:diary create` e no `detector.md` de trust (mesma
classe). A bancada ganha o caso `diary-crumbs (j)`, com mutante.

## Veredito do refutador: não refutado
Medido por ele em cópia própria: (j) passa na cópia limpa (também sob `-euo pipefail` e `LC_ALL=C`) e reprova com o
`diary-index.sh` antigo sozinho, com o `diary.md` antigo sozinho, com os dois, e com a linha de fallback apagada em cada
alvo. O `detector.md`, que o (j) não cobre, foi testado à parte.

## Achados (reais, nenhum bloqueia; todos anteriores a este PR e fora do escopo)
1. **Em worktree sem `.onion-version`, o basename é o nome da pasta, não o da instância.** O comportamento antigo era o
   mesmo (arquivo ausente: awk rc≠0). Candidato a card.
2. **Valor malformado em `instance:` passa direto** (aspas, comentário, CRLF).
3. **A classe segue em pontos cosméticos:** campos `date`/`type` das entradas no `diary-index.sh` (`|| echo "?"`),
   o `exit 1` prometido pelo `detect_tier` para ID ausente e o `recover.md`.

## Catraca
O PR toca o `lint-selftest.sh`: o merge é do maestro.
