---
branch: feat/kg-vps-517-baton-decided-stalled
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: fa5c0a15ba12cf8996cb2946a66d1ab91eefa04077049152ce4a05e08a8f582f
reviewed_code_sha256: e3a1673f3c435cbe0400ee84ced909e0b2bb28f463b811aadd4142139bd02695
reviewed_head: 97804f0911eed2a5492c22710f772c69d04d3783
findings_total: 13
findings_real: 13
findings_blocking: 6
tokens: 210407
duration_min: 10
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado (Opus), só leitura, duas leituras"
nota: "tokens são o contexto do refutador na última resposta"
---

# Passada adversarial: `feat/kg-vps-517-baton-decided-stalled`

## O que muda

- A batida acusa, no topo, o card que o maestro decidiu e que segue parado há 24 h ou mais (KG-vps-517).
- A sessão com dois processos deixa de contar em dobro: vence o que não está suspenso (KG-vps-502).
- O relatório diz há quanto tempo a sessão não roda a própria batida.

## Achados

A 1ª leitura REPROVOU, com 10 achados e 6 bloqueantes; a 2ª, só do delta, APROVOU, com 3 limites novos. Os bloqueantes curados:

- os três tipos novos do pulso faltavam no adaptador da cena;
- comentário não lido deixava o `--quiet` calar, mesmo com card já acusado;
- byte inválido na resposta do task manager derrubava o pulso;
- cache com forma errada derrubava todas as batidas;
- CR ou U+2028 no nome de uma sessão cegava todas as outras;
- `ADIADO` com data que não existe segurava o card.

## Mutantes

Cada caso novo tem o seu: 27 casos passam e 27 mutantes morrem, na cópia do refutador.

## Limites declarados

- Sem data de nascimento, a decisão da descrição não é datada.
- Comentário com data futura atrasa a acusação.
- A marca exige acento composto (NFC).
- Card cujo comentário nunca se lê mantém a batida falando até ser lido ou sair do Backlog.
- As linhas `offer` e `DESPACHAR` ainda levam o título sem limpeza; já era assim antes.
- Nome de sessão com surrogate solto ainda derruba o pulso; o defeito está no `session-liveness.sh`, fora deste diff.
