---
title: Radar E3 r35 — o delta do Claude Code de 2.1.355 para 2.1.358 contra o Onion
date: 2027-01-01
kg: docs/evolution/research/radar-E3-2027-01-01-r35/radar-E3-2027-01-01-r35.kg.yaml
run_id: "nenhum (sem Workflow: a sessão do core conduziu na worktree cc-r35; o juiz é um subagente opus não-fork)"
tokens: null   # NÃO MEDIDO: o contador do juiz não chegou com o relatório
agents: 1   # o juiz
duration_min: null   # NÃO MEDIDO: a rodada dividiu o tempo com outro trabalho
review_after: 2027-01-31
type: research
mode: cc-update
---

# Radar E3 r35: o delta do Claude Code de 2.1.355 para 2.1.358

Esta é a rodada 35 do radar do Claude Code, o eixo E3 do radar de mundo. Ela entra na base junto com a r33 e a r34, prontas em dezembro e que ficaram sem PR. Onde a r34 e esta divergem, vale esta.

## O que mediu

O delta tem 3 versões e 3 itens, copiados byte a byte em `data/`. Duas só dizem correções gerais. A terceira muda o auto mode no Git Bash do Windows, que a casa não usa.

**Quem serve:** host, processo e bridge na 2.1.358, hub no SDK 0.3.358 e revisor do CI na action v1.0.298.

**Guardas de deriva de binário:** `cited_directive` rc 0 (9 casos) e `channel_session` rc 0 (89 casos).

## O que toca a casa

- **A escada de modelos vigente não é a da r34.** O Opus 5.6 é o primário, o Sonnet 5.6 o secundário, o piso segue no Sonnet 5.5, e a guarda PreModelSwitch libera e registra em vez de vetar. Foram duas palavras do maestro em 2026-12-22, posteriores à medição.
- **A sonda da escada mede só 1 de 6 modelos e sai verde.** A r34 a dizia curada, mas a cura ficou na branch. Vai num PR próprio do KG-360.
- **O revisor do CI** ainda não conhece o id do Sonnet 5.6, mesmo com o pin novo (KG-371).
- **O índice da memória** foi de 246 para 301 linhas, e 107 não carregam (KG-368).

## Lente de oportunidade

O maestro perguntou, em 2027-01-01, o que dá mais controle, poder ou ferramenta melhor. A r33 e a r34 tinham olhado mais o que quebra. Relidos os itens Added, Improved e Changed da 2.1.353 e da 2.1.354, saíram três perguntas com prova mínima:

- **`/goal`**: o critério do card vira a condição, conferida por outro modelo. A avaliação espera enquanto há trabalho de fundo.
- **Skills servidas por MCP**: a correção chega às casas de terminal sem um PR em cada. Não vale para `claude -p`, GitHub Actions nem Agent SDK.
- **Sandbox com `sandbox.credentials`**: uma camada a mais para segredos, a provar numa conta de teste.

**Como os outros seguem versões** (`docs/onion/graph/peek-ledger-2026-11.kg.yaml#E_PEEK_HOW_FRAMEWORKS_FOLLOW_CC_RELEASES_0101`): o gstack trava a versão exata no CI e tem um caso canário na versão mais nova. Daí a quarta pergunta: testar o comportamento numa sessão descartável antes de a versão chegar às sessões de trabalho.

## Juiz

Subagente opus não-fork, effort high, mandato REFUTAR, 6 critérios pré-registrados. Resultado: **10 SUSTENTA, 6 EXAGERA e 0 REPROVA em 16 alvos**. Todas as correções foram re-medidas e aplicadas, com 2 superações e 1 nó de omissões. A pergunta do canário, as superações e as omissões entraram depois e **não foram julgadas**.

**Aufhebung:** sete SUPERSEDES sobre a r34, o último apontado pelo juiz. O que envelheceu dentro de nós que seguem de pé está na nota datada no topo da síntese da r34.

## NÃO-VERIFICADOS

- O que as duas versões de correções gerais mudaram por dentro.
- `/goal`, skills por MCP e sandbox em modo estrito, no vivo.
- Se `/doctor prompt-audit` reduz o índice da memória.
- O processo do hub no ar (só o pacote instalado foi medido) e o notebook.
