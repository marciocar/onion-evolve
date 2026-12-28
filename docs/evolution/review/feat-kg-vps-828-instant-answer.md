---
branch: feat/kg-vps-828-instant-answer
pr: pendente
date: 2026-12-28
reviewed_diff_sha256: 733c0cfad3f242a087c9fe92c86f335d598e5bcfc2cdb92651f14a83f534505f
reviewed_code_sha256: 0f14c49ecdc0597a9315fb77c49d5af3640c31f29903ff180b9408cab0e53e33
reviewed_head: cb9df721630b888050c4fb0deff243ace534a6bc
findings_total: 12
findings_real: 12
findings_blocking: 2
tokens: 0
duration_min: 0
findings_fixed: 11
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, com mandato de refutar, em quatro rodadas"
nota: "tokens e duration_min: 0 = não medido. A família session_signal roda à parte, no notebook."
---

# Passada adversarial: `feat/kg-vps-828-instant-answer`

## O que muda

`session_signal.py watch --owner <nome>` fecha a pergunta do maestro assim que o clique chega, sem esperar o turno da sessão. A linha do vigia traz a chave, a pergunta e a escolha.

## Achados

1. **(blocking)** Se o vigia caísse entre o fechamento e a impressão, a linha seguinte dizia que a escolha não valeu. Curado: ela sai `already: true`.
2. **(blocking)** Nascido da cura do 1: com a chave reaberta para outra pergunta, a linha mostrava a escolha antiga sem dizer de qual pergunta. Curado: sai rc 8, sem escolha, e toda linha de fechamento leva a chave e a pergunta.
3. Dois cliques no mesmo segundo, arquivo que chega depois do registro, intervalo padrão sem teste, worktree removida, git medido a cada sinal e textos. Curados.
4. Vigia de outra dona recebia a escolha, custo alto do filtro das respostas próprias (de 12,5 s para 0,4 s de CPU em 20 s) e espera que somava por sinal. Curados.

## Mutantes

São 33 do `watch`, todos mortos. A cópia limpa passa antes.

## Limites declarados

- A dona se compara pelo nome: duas sessões com o mesmo `--owner` não se distinguem, e a ajuda diz isso. A linha traz a pergunta certa mesmo assim.
- Se o próprio script morar numa worktree apagada, a pergunta não fecha.
- O `answer` à mão ganhou o campo `question` ao fechar.
