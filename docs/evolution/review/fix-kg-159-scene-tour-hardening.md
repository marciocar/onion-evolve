---
branch: fix/kg-159-scene-tour-hardening
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: e867b217d7b2b3c04bc6c207a9ca75b4f143f87572eaf66387236b63872f68b9
reviewed_code_sha256: c421e1d2505b96b514e8ec2fc26839a87dde4750a19bf31fa2b4df4e84606e37
reviewed_head: 6c8d335d9
findings_total: 3
findings_real: 3
findings_blocking: 0
tokens: 97221
duration_min: 1
findings_fixed: 0
verdict: APPROVED
elenxo: true
reviewer: refutador isolado (sonnet, só leitura, cópia em mktemp)
nota: "3 achados reais, todos LIMITE; nenhum muda o veredito do tour nem do servidor"
---

# Passada adversarial: `fix/kg-159-scene-tour-hardening`

## O que muda

- R1: o filtro do tour público recusa caminho absoluto de 2+ segmentos, IPv6, JWT e os tokens `gh[pousr]_`,
  `github_pat_`, `sk_live_`/`sk_test_`.
- R2: a estação leva `prop` (enum do schema, falha fechada) e `about` (pelo filtro); das ofertas vão só contagens.
- R4: o servidor responde 400 a zero ou dois cabeçalhos Host.

## Achados

1. (non-blocking) O filtro não pega `$HOME/x`, UNC, telefone, `localhost:porta`, `glpat-`, `npm_`, `AIza`, chave PEM e
   afins. O tour só carrega texto autoral da cena; sem cenário concreto de vazamento hoje.
2. (non-blocking) O caso (t11) pega a lista `cards` pelo id sintético `ZZQ-7`; se a lista entrasse na permissão com
   outro formato de id, só esse caso a veria.
3. (non-blocking) Host escondido em linha dobrada de outro cabeçalho e a forma absoluta da URL dão 200: há um só Host
   real, loopback e só leitura.

## Mutantes

Numa cópia por `git archive`: R4 sem o 400 → scene falha em (o2); R1 com a lista antiga → scene_tour falha em (t3c) e
(t11); R2 sem prop/about e sem a soma → scene_tour falha em (t11). Bancada no head: scene 282/0, scene_tour 13/0.

## Limites declarados

- Caminho absoluto de 1 segmento (`/opt`) passa de propósito, para não barrar `/meta:baton`.
- Os achados 1 a 3 acima ficam como limite: o filtro é por lista de padrões e só cobre o que nomeia.
