---
branch: feat/sac-712-cycle-stage-times
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 8a359a3fd7467a8ad978555485270fe650678e22fea14dbc0c6d09465407772c
reviewed_code_sha256: 034a90231603705740a06e71d99b4e0c99e115f0a42f3711506351286ec06b1a
reviewed_head: f5418c0e195f9928dffbaf463e4c135fc8d205a2
findings_total: 9
findings_real: 9
findings_blocking: 3
tokens: 290016
duration_min: 28
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em três leituras: o medidor (REPROVADO, 3 bloqueantes), as curas (APROVADO) e as frases e os casos finais (APROVADO)"
nota: "as leituras foram no 7f03fe86, no 8d1b397f e no f5418c0e, todos sobre a df26997f"
---

# Passada adversarial: `feat/sac-712-cycle-stage-times`

## O que muda

Nasce `.claude/validation/cycle-times.py`: lê os carimbos do ciclo, o estado local e o git, e diz a mediana e o p90 de cada intervalo
entre etapas, com o caminho completo e o leve separados. Só leitura; o motor do ciclo não muda. Medido em 25/12, no caminho completo: do
início ao merge, 326 min na mediana e 1561 no p90; do task-check ao pre-pr, 88 min, e 47 até a primeira aceitação.

## Achados

1ª leitura, **REPROVADO**. O leitor refez onze linhas por outro código e deu igual, e a hora do merge bateu com a do GitHub nos 169 cards.
Fora deste repositório, porém, o medidor errava:
- com ramo principal de outro nome, caía no ramo atual e inventava um merge. Curado: `origin/HEAD`, `origin/main`, `main`, e sem eles
  NÃO MEDIDO pedindo `--ref`;
- na entrega por push, dava a hora do commit como se fosse a da chegada. Curado: fica fora das linhas de merge, contada e com motivo;
- `--ref` inexistente saía com rc 0, contra o cabeçalho. Curado: rc 2.

Curados sem bloquear: 12 mutantes vivos, o motivo falso sem o binário `git` e a população não declarada.

2ª leitura, das curas: APROVADO, com duas frases imprecisas e casos faltando. As frases foram corrigidas. Entraram a hora de autor
diferente da de commit e a linha `pre-pr -> merge`. 3ª leitura, desse resto: APROVADO, sem achado novo.

## Mutantes

23 mutantes na família `cycle_times`, todos mortos, e a cópia limpa passa.

## Limites declarados

- O total de voltas não se mede: a volta apaga a etapa do estado e só comenta no card. Sai o piso, pelo histórico do carimbo.
- Fast-forward feito fora do GitHub guarda a hora do commit. A saída e o cabeçalho dizem.
- Seguem sem caso próprio: a ordem entre `origin/main` e `main`, a contagem de estados sem carimbo com `--since`, e carimbo sem pre-pr.
- Revert de PR não foi medido. O caminho leve tem 2 cards, sem valor estatístico.
