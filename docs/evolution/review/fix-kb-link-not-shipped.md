---
branch: fix/kb-link-not-shipped
pr: 2071
date: 2026-12-29
reviewed_diff_sha256: 25d8a91fd0691c62899819689b90a9fc6f485c120a01f0f570234cec9c82b819
reviewed_code_sha256: 0acb35359e6b3dbfeb83702a31882fc0dc57d0a493036d8dd967a159430ad23d
reviewed_head: 193f98e5d5a6ba20abdc17418c2e2232ed591980
findings_total: 1
findings_real: 1
findings_blocking: 0
tokens: 0
duration_min: 4
findings_fixed: 1
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, com mandato de refutar"
nota: "tokens: 0 = não medido. A leitura cobriu 58b181778; o commit seguinte aplica, palavra por palavra, a precisão que ela sugeriu."
---

# Passada adversarial: `fix/kb-link-not-shipped`

## O que muda

Um link da página do método apontava para uma pasta que não viaja a quem adota o Onion. Vira texto.

## Achados

1. O caminho dito no texto é o padrão, não o único: a casa pode declarar outro. Curado no texto.

A leitura confirmou, pelo manifesto de cópia, que os outros links da página viajam, e que não há outro link vivo para as pastas de contexto na base de conhecimento.

## Mutantes

Não se aplica: a mudança é uma linha de documento.

## Limites declarados

- A regra rápida de links ainda não pega este caminho. O card KG-vps-935 cuida disso.
