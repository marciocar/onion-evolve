---
branch: fix/regra42-identifier-boundary
pr: pendente
date: 2026-12-13
reviewed_diff_sha256: bb4ddb06247492736b01156fd9f421a5713370018b362274bf473370543784e0
reviewed_code_sha256: 878046c149e33ed5de367e25c24bfa7fb611997b201b33c943433f8592543b67
reviewed_head: f5804921b
findings_total: 6
findings_real: 6
findings_blocking: 1
tokens: 52000
duration_min: 8
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refuter-1186 (code-reviewer, cópia mktemp só leitura; 2 passadas)
nota: "1ª passada (8b4744b68) REPROVOU pelo texto; a 2ª (65d542d02) aprovou com 1 nota, curada pelo core com o caso palavra (mutante medido pelo core)."
---

# Passada adversarial: `fix/regra42-identifier-boundary`

## O que muda

A rede lexical (Nível B) da REGRA 42 (Gate de FRESCOR DOUTRINÁRIO, com catraca), em `doctrine-freshness.sh`, deixa de ler trecho em crase e token colado a `-`, `_`, `.`, `/` ou a letra ou número (o ponto de fim de frase segue prosa). O falso positivo de campo (`pulse-latest.tsv` em crase, em scene-projection.md, que acendia SOFT nos adotantes) some: no core o aviso cai de 3 para 1 doc.

## Achados

1. (blocking, curado) O §8 e o cabeçalho omitiam o corte por letra ou número, que silencia «A versão atualizada é a 4.2.». Agora está declarado nos dois, como limite de palavra.
2. (non-blocking, limite declarado) Falsos negativos novos com 0 na KB: `__latest__`, latest/estável, atual-estável, «latest.Depois», v1.latest.
3. (non-blocking, curado) Cada lado da borda não tinha caso próprio; entraram identesq e identdir (M4, M5 e M6 do refutador morrem pelo caso deles).
4. (non-blocking, limite) A guarda «a mutação não foi aplicada» só prova que o texto original sumiu, não que o mutante entrou.
5. (non-blocking, medido) A crase sem par no meio da linha esconde a prosa até a crase seguinte; já declarado.
6. (non-blocking, curado) O corte por letra ou número não tinha caso próprio; entrou o caso palavra, e sem o `[:alnum:]` ele reprova (medido pelo core).

## Mutantes

M1 crase, M2 identificador, M3 fim de frase (do PR); M4, M5, M6 e M7 (do refutador); o mutante sem `[:alnum:]` (do core, sobre o caso palavra). A família doctrine_freshness deu 36/0.

## Limites declarados

- Rede SOFT-only: os falsos negativos do achado 2 e a crase sem par ficam declarados no helper.
- A guarda de mutação do achado 4 não confere a forma mutada; gatilho: o próximo mutante que morrer por âncora em vez do caso.
- A queda no adotante (2 → 3 → 2) só foi medida no core.
