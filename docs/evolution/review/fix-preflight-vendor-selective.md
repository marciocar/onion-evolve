---
branch: fix/preflight-vendor-selective
pr: pendente
date: 2026-12-13
reviewed_diff_sha256: 340fd837e00dd4db8b7457616f37f223cb9caf04461df244394a8071f15c1c82
reviewed_code_sha256: 8ebcd684f231b2b9aec439c58a1b3105471b813d2bef7cdea744f36ce3b4f1d0
reviewed_head: 87efde9e9
findings_total: 12
findings_real: 12
findings_blocking: 1
tokens: 115000
duration_min: 48
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refuter-1130 (code-reviewer, cópia mktemp só leitura; 3 passadas)
nota: "A 1ª passada (5984e8e1a) aprovou com 7 achados não bloqueantes. A 2ª (518ec8678) REPROVOU: a 1ª cura do parser derrubava família no modo diff. A 3ª (b23ea5d65) aprovou com 1 nota. Depois da 3ª, o contrato KG-SSOT do pr-finalize barrou um rótulo de 343 caracteres; a nota de superação saiu do rótulo (já estava na narrativa). Essa mudança o core conferiu (radar 0), não o refutador. Depois do CI: renomeados _mc, _m3 e _a2 da família (colidiam com funções homônimas e o seletor do nível PR caía na completa por failsafe); troca mecânica de nomes, conferida pelo core com selector_per_file, preflight_families e two_tier_bench 92/0."
---

# Passada adversarial: `fix/preflight-vendor-selective`

## O que muda

Pré-voo seletivo na subida de vendor (SAC-1130, decisão do maestro «Sim», opção b). O diff que toca `vendor/kg-ssot/`
roda as famílias alteradas mais as que exercitam a kg-ssot (`preflight-families.sh --kgssot`, derivadas por grep do
corpo, 115 de 388). A completa fica no CI, e a regra 2b nova do `selftest-pr-selection.sh` faz o PR de vendor sair
COMPLETO no CI (antes saía seletivo, com 123 famílias). Supera a parte de vendor do SAC-647.

## Achados

1ª passada (head 5984e8e1a, APPROVED):
1. (non-blocking, curado) `door` e `pr_merge_verified` chamam `kg-trace.sh`, que executa o vendor, e ficavam fora: o vocabulário ganhou `kg-[a-z-]+\.sh`.
2. (non-blocking, curado) Heredoc com `}` na coluna 0 cortava 5 famílias (moat_gate, radar_json_format, load_lease, env_exposure, shard_plan).
3. (non-blocking, curado no texto) O ramo «sem merge-base» do vendor é inalcançável: o pré-voo recusa antes, com rc 2. O texto agora diz isso.
4. (non-blocking, curado) Nenhum caso fixava a troca do corte; entraram eps, o2-MUT, o3-MUT, (a2) e a2-MUT.
5. (non-blocking, limite) `preflight_families` e `two_tier_bench` entram no próprio conjunto.
6. (non-blocking, curado) O número no comentário e no nó (67) não batia com o medido.
7. (non-blocking, curado) O LIMITE e o fail-closed prometiam menos ou mais do que o código.

2ª passada (head 518ec8678, REJECTED):
8. (blocking, curado) Cortar em qualquer `nome() {` da coluna 0 deixava sem dona 2343 linhas da bancada viva, por 11 `nome() {` de heredoc. No modo diff a família sumia do pré-voo (two_tier_bench, linha j3). Cura: o corte só no próximo `run_*_selftests() {`, nos dois modos. Contra a main: 0 linhas sem dona, 0 com dona trocada.
9. (non-blocking, curado) O o2-MUT não cobria o modo diff: entraram (a2) e a2-MUT.
10. (non-blocking, limite) Inflação: 15 famílias entram por código de topo engolido, e o `kg-*.sh` traz scripts que não chamam o vendor.
11. (non-blocking, curado) O texto dizia «97» e «erra para o seguro» onde o modo diff errava para o inseguro.

3ª passada (head b23ea5d65, APPROVED):
12. (non-blocking, limite) `kg-fixture-paths.sh` cita o vendor num comentário, não numa chamada; o texto não mente.

## Mutantes

o-MUT (vocabulário sem vendor, kg_*.py e kg-*.sh ⇒ kg_projection sai), o2-MUT (fecha no 1º `}` ⇒ eps sai), o3-MUT
(corta em qualquer `nome() {` ⇒ eps sai), a2-MUT (o mesmo no modo diff ⇒ beta some), m-MUT, m-MUT2, m-MUT3, n-MUT e
c2-MUT. Medido: as famílias preflight_families e two_tier_bench passaram com rc 0, os 12 mutantes com ✓, e o pré-voo
saiu verde com 83 casos.

## Limites declarados

- O conjunto da kg-ssot é grep de corpo, não fecho transitivo. Fica fora a família que chega à kg-ssot por indireção que o vocabulário não nomeia (o lint-artifacts.sh ou um script do core sem kg no nome). A rede é a completa do CI no PR de vendor.
- Inflação de 115 contra cerca de 97 reais: custa tempo, nunca segurança. Gatilho para cortar: quando o tempo do pré-voo de vendor medido passar de 20 min, cortar no último `}` cujo corpo passa no `bash -n`.
- O worker da bancada em faixas que aborta na família corelay sob carga é de outro card (SAC-1188), sob o épico de PR em menos de 1h.
- A trava de atalho do pr-finalize do comentário de 12/12 ficou fora; o card SAC-1183 a carrega.

## Os `confirmed` do grafo editado

O PR edita `merge-accel-2026-11.kg.yaml` (nó `D_COMPLETA_DE_VENDOR_SO_NO_CI_2026_12_13`). Os três `confirmed` de maior
impacto foram lidos, e nenhum é contrariado:
- `E_MERGE_QUEUE_SO_EM_ORGANIZACAO`: a fila de merge do GitHub só existe em organização. Este PR não depende dela; a completa vai para o CI do próprio PR.
- `E_MEDICAO_ESPERAS_POS_REBASE_2026_11_30`: mediu a espera depois do rebase. Este PR encurta o pré-voo local antes do PR (40 min → famílias da kg-ssot) e não muda o rebase.
- `E_TREM_SUSPENSO_RESIDUO_POR_BRANCH_2026_12_01`: o trem de merge está suspenso e o resíduo vai por branch. Este PR segue o resíduo por branch (este arquivo).
