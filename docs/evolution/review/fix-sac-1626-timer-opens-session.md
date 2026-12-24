---
branch: fix/sac-1626-timer-opens-session
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 8d8283c8444b917e58b21095a789aa1fa4c6067da6bb4e0e41e65991f3214220
reviewed_code_sha256: 0b2c635abbfe430524945578f9508983e7b3a3eae19aa3b59511e24614764964
reviewed_head: e9055fbacbb6a0fcc3c224ee4e8bf64d6817a84a
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 0
duration_min: 8
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, agente novo, só leitura; refez a leitura no commit que entra, porque o lido antes (19c586d1) só existia no notebook"
nota: "tokens não medidos; o refutador provou por execução a montagem do texto, com um claude falso; a família baton_pulse não rodou com ele, por carga, e quem a cobra neste head é o pré-voo do fechamento"
---

# Passada adversarial: `fix/sac-1626-timer-opens-session`

## O que muda

- O texto da unit do timer da batuta é um heredoc expansível, e um comentário dele citava o claude entre crases: montar o
  texto abria uma sessão de verdade. As crases viram aspas angulares.
- O caso `tm1` ganha um claude falso que denuncia pelo rastro, e o mutante com a crase de volta.

## Achados

Dois, nenhum bloqueante, os dois nos limites. Na montagem do texto com um `claude` falso, a versão nova não deixou rastro e
a antiga deixou; a única diferença entre os dois textos é a linha do comentário.

## Limites declarados

- Medido antes da cura: 12 sessões reais por rodada da `baton_pulse`, gravadas no registro da árvore. Unit já instalada
  com o texto antigo não é reescrita: basta rodar o ato de novo.
- Só este instalador foi curado; a busca pelo mesmo erro em `ops/` não achou outro.
- A proteção do caso `tm1` cobre só o `claude`: uma crase futura com outro comando nesse texto não deixaria rastro.
- A unit já instalada nesta máquina tem o comentário estragado; as diretivas estão certas, e o `status` acusa a diferença.
