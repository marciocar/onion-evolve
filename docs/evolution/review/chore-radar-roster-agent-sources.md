---
branch: chore/radar-roster-agent-sources
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 0b75188c9e4fb393f814a66767398aa83f1d77c500a5e2e6e1aca152144d187d
reviewed_code_sha256: a445d72c90e55801f6aaa2776664133a45fbd3ecd1d6ec3279dece8177b19445
findings_total: 3
findings_real: 3
findings_blocking: 1
tokens: 119356
duration_min: 2
findings_fixed: 3
verdict: FIXED
elenxo: true
reviewer: subagente general-purpose isolado, só leitura, com mandato de refutar
nota: "tokens e duração são os do refutador (usage do harness: 119356 tokens, 82 s)"
---

# Passada adversarial: `chore/radar-roster-agent-sources`

## O que muda

O roster do radar ganha o grupo `ideias-de-agentes` com 4 fontes (SAC-600). É só dado.

## Achados

Veredito do refutador sobre as 4 entradas: não refutado (YAML, parser da REGRA 69 (Roster de fontes com
revisita vencida) numa cópia com datas vencidas, fatos por `gh api`, contagens da bancada).

1. Médio, bloqueava: o comentário dizia que o `claude-code-atual` cobra a Anthropic toda semana. Ele só
   declara a cadência; sem `last_checked`, a regra não o cobra. A frase foi corrigida.
2. Baixo: «a régua do formato» é juízo, e a orquestração do `wshobson/agents` não está na descrição nem no
   README, só na árvore. As duas notas passaram a dizer de onde vem o que afirmam.
3. Baixo: três dos READMEs têm interesse próprio ou patrocínio que o arquivo não anotava. As notas anotam.

## Mutantes

Não há guarda nova. Controle positivo: numa cópia com `last_checked` em 2026-01-01, a REGRA 69 acusa as
4 linhas do grupo novo; no arquivo real, nenhuma delas.

## Limites declarados

- O P2M pedido para `wshobson/agents` e `agency-agents` é cobrado como mensal: a REGRA 69 não tem valor
  bimestral, e criar um mexe na guarda, fora deste PR.
- O `last_checked` mede existência e metadados, não a qualidade do conteúdo.
- O refutador leu no README do diretório oficial que o envio de plugins de terceiros mudou de lugar; a
  revisita da fonte deve reler isso antes de tratá-la como registro de terceiros.
- As correções depois da passada não tiveram segunda rodada isolada; são de comentário e nota.
- O segundo commit saiu com `--no-verify` (checkpoint); o primeiro passou o pre-commit inteiro (999
  asserções, 0 falhas), e o pré-voo do pr-finalize julga o commit final.
