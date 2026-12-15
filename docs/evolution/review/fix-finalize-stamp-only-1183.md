---
branch: fix/finalize-stamp-only-1183
pr: 1902
date: 2026-12-15
reviewed_diff_sha256: d81b6a7f7a74880de0275a7e36a45ba1a8c0a17ae9dc1c6ed3583be100958e3b
reviewed_code_sha256: ca0a9baf37f9cc5c50cd92bfe1e739211ca1cefa84fe2bc52fd88fd87bf23de5
reviewed_head: 500ea2c3b1c184e8d90a5fa3d1b105a77774fc27
findings_total: 11
findings_real: 10
findings_blocking: 0
tokens: 259075
duration_min: 11
findings_fixed: 3
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "general-purpose (Opus 5.5), duas passadas isoladas, só leitura, em cópia mktemp (git archive)"
nota: "1ª passada no head a36194e7e (diff inteiro, 7 arquivos): 8 achados, 7 reais, 0 bloqueantes, APROVADO. 2ª passada no head 500ea2c3b (o delta das curas, 3 arquivos): 3 achados, 3 reais, 0 bloqueantes, APROVADO. Pré-voo verde nos dois heads antes do refutador (--stamped HEAD rc 0)."
---

# Passada adversarial: `fix/finalize-stamp-only-1183`

## O que muda

O cache do pré-voo (`ops/testing/preflight-run.sh`) ganha um 2º degrau (SAC-1183). Quando a chave exata (árvore do
índice, full, famílias) falha, `_stamp_scan` (o laço do `--stamped`, extraído) procura uma árvore verde do cache que
difere desta só por carimbo, pela régua `onion_is_stamp` da lib, e que rodou a completa ou um superconjunto das
famílias de agora. Achou: pula sem rodar a bancada e sem gravar a árvore. Fail-closed: a completa pedida, famílias
vazias, lib ausente, árvore ilegível, família nova ou código no delta rodam a bancada, e a linha diz por quê.
Bancada (st-k) a (st-p) e (st-r), com seis mutantes.

## Achados

1ª passada (head a36194e7e, diff inteiro):
1. `docs/onion/testing-inventory.md` defasado (3124 contra 3127 sítios), HARD no lint. Real. CURADO (regenerado).
2. O nó `D_PULO_PELO_CARIMBO_NO_CACHE_1183` dizia cinco mutantes; são seis. Real. CURADO.
3. O (st-r) não prova a guarda da lib: sem ela, `onion_is_stamp` some e tudo conta como código, então falha fechado
   por acidente. Real, limite (abaixo).
4. A guarda das famílias vazias não tem caso nem mutante. Real, limite (abaixo).
5. A linha «o carimbo não vale» deixava o prefixo nas linhas seguintes e trazia a cura «rode o pré-voo» com ele já
   rodando. Real, cosmético. CURADO.
6. O carimbo não é inerte para a bancada (rules_registry lê a lint-rules.md; cycle_map lê o carimbo do ciclo). Real,
   limite (abaixo).
7. A mensagem de lib ausente do `--stamped` ganhou o rev, e o rev inválido é checado antes da lib. rc igual, nenhum
   consumidor procura o texto. Real, limite.
8. «com as mesmas famílias» no pr.md e no pr-finalize, quando o código aceita também superconjunto ou a completa.
   Falso positivo: a linha aceita rodou pelo menos essas famílias.

2ª passada (head 500ea2c3b, delta das curas):
9. A narrative do nó diz «(st-k) a (st-r)», e não existe (st-q). Real, limite (texto).
10. O cabeçalho do bloco na bancada ainda diz «(st-k..st-n)» e cita dois mutantes. Real, limite (comentário).
11. `cut -c1-400` corta por byte e pode partir UTF-8 numa mensagem longa. Real, cosmético, herdado.

## Mutantes

- (st-k-MUT) sem o degrau do carimbo, a bancada roda: (st-k) reprova.
- (st-l-MUT) a régua que aceita tudo pula com código no delta: (st-l) reprova.
- (st-m-MUT) sem a cobertura de famílias, a linha que não rodou a família de agora pula: (st-m) reprova.
- (st-n-MUT) sem o `full != 1`, a completa pedida pula: (st-n) reprova.
- (st-o-MUT) sem a isenção da linha completa, a bancada roda: (st-o) reprova.
- (st-p-MUT) a linha sem cobertura encerra a busca: (st-p) reprova.
Medido: `lint-selftest.sh --families preflight_families` 59/0; `pre_push,machine_slots` 81/0; pré-voo 75/0 no head.

## Limites declarados

- Achados 3 e 4: a guarda da lib e a das famílias vazias seguem fail-closed, mas sem caso que as prove isoladas.
- Achado 6 e o limite do nó: projeção e carimbo do ciclo são carimbo pela régua, então a família que os lê não é
  retestada no pré-voo quando só eles mudam; a cobertura fica com o lint do commit (projeção fresca) e com o CI.
- No pre-push (worktree destacada, sem branch), o resíduo da branch conta como código: lado seguro.
- Achados 9, 10 e 11: texto do nó, cabeçalho da bancada e corte por byte, deixados para não reabrir o pre-pr por
  comentário; ficam no card.
- Fora do escopo desta fatia (comentários do card SAC-1183): o pr-finalize que falha deixando mudança staged, o
  carimbo verde por worktree e o «pendente» contra o selo atual da REGRA 56.
