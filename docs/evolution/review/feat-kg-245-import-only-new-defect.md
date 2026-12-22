---
branch: feat/kg-245-import-only-new-defect
pr: pendente
date: 2026-12-22
reviewed_diff_sha256: a29af8ae3e985a7a0d69da48d71624073c21e7c996ae123d1fb6ce27659137d8
reviewed_code_sha256: 3922736b996e4865ab914368d6cf977f86c8c5cad55923f68b025e692db53416
reviewed_head: ab004731c
findings_total: 9
findings_real: 9
findings_blocking: 2
tokens: 132674
duration_min: 5
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "opus: 1ª passada isolada (97ee390f3), 2ª passada isolada só da cura (98bcce828), 3ª conferência da cura pelo core (ab004731c, só comentário)"
nota: "tokens e duração são da 2ª passada (132674 tokens, ~5 min); a 1ª não foi medida aqui. Contagem somada: 1ª 5 reais/1 bloqueante, 2ª 4 reais/1 bloqueante"
---

# Passada adversarial: `feat/kg-245-import-only-new-defect`

## O que muda

O `import --baseline-main` de `ops/testing/preflight-receipt.sh` aceita um recibo vermelho (rc 1) do PR só quando todo
✗ dele já existe na base presa ao ponto de partida do PR: a base mais nova entre as que contêm
`merge-base(commit do recibo, origin/main)`. A conta é por Counter (multiplicidade) e por família. Aceito, o import
carimba o nível 0 com as famílias do recibo. É a regra «só o defeito novo» do nó `D_MERGE_PELO_DEFEITO_NOVO_1221`.
O `--as-base` guarda a completa vermelha da main em `bases/` sem carimbar o cache.

## Achados

**1ª passada isolada (head 97ee390f3): REJECTED, 5 reais, 1 bloqueante.** As 5 curas estão no 98bcce828:
1. a base tem de ser presa ao merge-base do PR, não à main corrente (bloqueante);
2. o caso `in_main`: base cujo commit saiu da main, e commit sem ponto de partida na main;
3. a comparação por Counter e por família, não por conjunto;
4. `named_reds` só vale com rc 1;
5. o nível 0 declarado no cabeçalho.

**2ª passada isolada, só da cura (head 98bcce828): REJECTED, 4 reais, 1 bloqueante.** Os achados 1, 2, 4 e 5 ficaram
fechados; o 3 ficou fechado em parte. A bancada do recibo rodou na cópia (60 ok, 53 mutantes mortos), mais ataques
extras A1 a A6.
- (blocking) O cabeçalho prometia pegar todo ✗ de mesmo nome que muda de família. Cenário A1: a base tem `alfa: C` e
  `beta: X`; o PR cura C e traz X contado em alfa; as contas empatam e o recibo é aceito («0 ✗ novo, 1 ✗ herdado»). A
  linha FAIL do report.tsv não traz a família, então a comparação não fecha isso. **Curado no ab004731c**: a frase
  virou limite declarado no cabeçalho (só comentário, comportamento igual). O caso de bancada que fixa o
  comportamento foi para o **SAC-1598**.
- (non-blocking) Três limites, abaixo.

**3ª conferência, pelo core (head ab004731c):** o diff 98bcce828..ab004731c é só o comentário do cabeçalho
(+3 −1); `bash -n` passa e `ops/testing/preflight-receipt-selftest.sh` deu 60 ok e 0 falhas.

**Pre-pr (4 agentes por diff):** nenhum bloqueante. Os não bloqueantes foram para o SAC-1598 (ver limites).

## Mutantes

A bancada `preflight_receipt` tem 60 casos e 53 mutantes, contagem fixada em `lint-selftest.sh`. Os mutantes que
aceitariam ✗ novo morrem: `novo-recusado` (`if new` → `if False`) e `duplicado` (Counter → set). A base anterior ao
ponto de partida morre em `base-anterior-ao-pr` (`fit = list(bases)`).

Bancada completa no notebook, no 98bcce828: rc 1, 11689 ✓ · 4 ✗ · 7 ⊘, recibo com sha256
`c31560642981ff3b9817e173ec8be44f67bf74a060fddaa513f5249bb39980be`. A família `preflight_receipt` deu 115/0. Os 4 ✗
são **herdados da main**, não deste PR:
- `selector-per-file (a)`;
- `act-trace (b)`;
- `plugin-bundle (a)`;
- `plugin-bundle (b2)`.

## Limites declarados

- A conta por família só pega o ✗ que mudou de família quando a família de destino passa a ter mais ✗ que na base;
  se ela curou outro ✗ na mesma rodada, a troca passa como herdada (o CI segue sendo o juiz do merge). Caso de
  bancada: SAC-1598.
- A base que julga pode ser um commit da main posterior ao ponto de partida do PR; um ✗ que a main ganhou depois dele
  conta como herdado, e uma cura da main posterior à base do dia não entra na conta.
- O nome do ✗ é o rótulo do `record_fail`; a família que repete o rótulo em casos diferentes deixa o caso novo passar
  como herdado quando outro caso do mesmo rótulo se curou na mesma rodada.
- A base que julga é a mais nova por data entre as que contêm o ponto de partida; se ela saiu da origin/main, o import
  recusa em vez de cair para a anterior: reimporte a base do dia.
- `main_base` lê todo arquivo de `bases/` sem filtrar `.json`: um `.receipt-*` órfão de uma queda entre `mkstemp` e
  `os.replace` faz o `--baseline-main` recusar até ser apagado à mão (falha fechada). Cura: SAC-1598.
- Sem mutante: `--as-base` com recibo parcial, o `return` do modo base, a chamada `in_main` do modo base e o PR com
  recibo completo (nível 1). Cura: SAC-1598.
