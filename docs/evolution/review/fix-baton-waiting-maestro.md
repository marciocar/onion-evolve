---
branch: fix/baton-waiting-maestro
pr: pendente
date: 2026-12-27
reviewed_diff_sha256: 4bf2da965dbbd9862521d9fb5f2773905cf305cfeaae4573220db16735df35f4
reviewed_code_sha256: 775bf27b2ac14cc91ff90a00755132fecc5ddd944b15830c5371994fc2a1022b
reviewed_head: 577b6e731ba844e34725d5287323b0a5d3d5ff57
findings_total: 19
findings_real: 19
findings_blocking: 3
tokens: 628007
duration_min: 12
findings_fixed: 18
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "quatro leituras isoladas, uma por versão; a quarta aprovou e releu o ajuste final"
nota: "A espera real foi medida na sessão da fábrica em 27/12. A cena 3D de ponta a ponta não foi medida."
---

# Passada adversarial: `fix/baton-waiting-maestro`

## O que muda

A batida diz na 1ª linha a sessão viva que espera uma resposta do maestro há 10 min ou mais, seja qual for a classe dela, e
há quanto tempo. O `--quiet` não cala enquanto a espera durar, e o tempo não muda o sha. A hora da 1ª batida que viu a
espera fica em `waiting-since.json`, no estado da batuta. No `--tsv` a espera vai na linha `session`, sem kind novo.

## Achados

1. **1ª versão, 1 bloqueante:** uma lista de sessões que falhava apagava a hora da espera e calava o aviso.
2. **2ª versão, 1 bloqueante:** a batida rodada com outra pasta de config apagava a hora das sessões da pasta padrão, porque
   o estado é um só. A regra ficou mais simples: a ausência numa lista nunca apaga a hora.
3. **3ª versão, 1 bloqueante:** com o mesmo id em duas linhas, o estado vinha do registro morto. Agora vem da linha viva, e a
   ordem da lista não muda mais a classe da sessão.
4. **4ª versão, nenhum bloqueante:** dois tetos mal ditos e um caso que faltava. Curados e relidos.

## Mutantes

Família `baton_pulse`: os casos (wm1) a (wm7c), cada regra com o mutante dela.

## Limites declarados

- O tempo é um piso, contado da 1ª batida que viu a espera: o harness não publica quando ela começou.
- Duas esperas em menos de 2 h, sem batida no meio, contam como uma. Com batidas a 2 h ou mais uma da outra, o aviso não sai.
- Relógio que volta mais de 1 h: o tempo dito passa do real até a resposta. Fica sem cura.
- Vista por duas contas ao mesmo tempo, a última gravação vence.
