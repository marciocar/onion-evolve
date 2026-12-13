---
branch: fix/kg-integrity-external-endpoints
pr: 1877
date: 2026-12-11
reviewed_diff_sha256: b45298248c7d068d802e4b348dccd8be9cd6c7c6d69fa156d11cd636001e9b77
reviewed_code_sha256: 337a4b4edf141a7531bdae3c8ff80ade570926aec3d712b0e41df1d546cb4ae0
reviewed_head: 56433e26892970c2fc659fa5eca5e9d92dd4c9dd
findings_total: 14
findings_real: 14
findings_blocking: 3
tokens: 167642
duration_min: 95
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: code-reviewer (passada isolada, só leitura numa cópia mktemp de cada head; 4 passadas)
nota: "tokens = subagent_tokens acumulados do refutador nas 4 passadas; duração somada, com ~25 min de espera do load-lease na 2ª"
---

# Passada adversarial: `fix/kg-integrity-external-endpoints`

## O que muda

- vendor kg-ssot 4.69.0 → 4.70.0
- REGRA 52 (Todo .kg.yaml do repo passa no radar de INTEGRIDADE)
  - modo completo (CI e lint): `--corpus`, e `integrity.dangling-external` no HARD_MUST
  - pre-commit: `kg_gate --staged` como filtro rápido, com os excludes de fonte única; a régua da casa decide

## Achados

Passada 1 (head 0c9cdf1d3) — REJECTED, 6 reais
- **BLOCKING.** O caminho rc 0 do pre-commit não tinha caso que exigisse a régua da casa: um mutante que zerava os
  grafos staged sobrevivia. CURADO: caso (ak) e mutante (ak-MUT).
- **IMPORTANTE.** O REFUTES que chega por external_edges só se conta com `--corpus`; no rc 0 o pre-commit deixava
  passar o que o CI reprova. CURADO: o grafo staged com REFUTES mantém o `--corpus`; caso (al) e mutante (al-MUT).
- **IMPORTANTE.** No rc 1 o disco desmentia o índice: o rename ia staged e o disco era restaurado. CURADO: HARD
  STAGED-DISCO-DIVERGE; caso (am).
- **NIT.** A família do CI não confere que os `--exclude` chegam ao `kg_gate`. LIMITE abaixo.
- **NIT.** A mensagem do SOFT omitia os excludes e as causas do rc 1. CURADO.
- **NIT.** Vendor anterior à 4.3 perde o leitor em silêncio. LIMITE abaixo.

Passada 2 (head 2724cd49d) — REJECTED, 4 reais
- **BLOCKING.** O STAGED-DISCO-DIVERGE travava commit legítimo com WIP em grafo alheio. CURADO: só pesa o grafo do
  veredito; caso de controle (an).
- **IMPORTANTE.** O awk por bloco perdia a forma inline, a chave entre aspas e o espaço antes dos dois-pontos.
  CURADO: qualquer REFUTES no blob staged mantém o `--corpus`; caso (ao).
- **NIT.** O (al-MUT) não tinha controle de identidade. CURADO.
- **NIT.** O cabeçalho sugeria cobertura geral da divergência entre disco e índice. CURADO: declara que só vale no
  rc 1.

Passada 3 (head 03067d3f5) — REJECTED, 3 reais
- **BLOCKING.** `git show | grep -q` sob pipefail dava verde falso em blob grande (SIGPIPE 141, medido a 292 KB).
  CURADO: `git grep --cached`; casos (ap) e (aq) com b grande.
- **IMPORTANTE.** O rename escondia o caminho antigo do cruzamento. CURADO: `--no-renames`; caso (aq).
- **NIT.** O `grep -qF` sem âncora casa o caminho como substring; o erro é para o lado estrito. LIMITE abaixo.

Passada 4 (head 56433e268) — APPROVED, 1 real
- **NIT, anterior ao PR.** `${GRAPHS}` sem aspas sofre expansão de glob: um grafo `r[1].kg.yaml` que conviva com
  um `r1.kg.yaml` some do julgamento, igual no pre-commit e no CI. Vai para o card SAC-1116 (PR próprio).

## Mutantes

Cada mutante tem controle de identidade: a cópia sem mutação, no mesmo caminho, reproduz o HARD.

| Mutante | O que remove | O que o mata |
|---|---|---|
| (aa) | `integrity.dangling-external` do HARD_MUST | caso (y) |
| (ab) | o `--corpus` | caso (y) |
| (o) | a escalada do REFUTES | caso (o); já existia antes do PR e era vacuo, morria por rc 2 fora de `.claude/validation/` |
| (ak-MUT) | os grafos staged | caso (ak) |
| (al-MUT) | o `--corpus` mantido | caso (al) |

- Os casos (ap) e (aq) reprovam 3 de 3 contra o helper do 03067d3f5.
- Família `kg_radar_integrity`: 50 de 50. Família `kg_gate_ci`: 9 de 9, com o caso (i).
- Bancada completa (ambiente do runner, `--jobs auto`, 5271 s): 9368 passaram e 3 falharam.
  - 2 das falhas eram o abort da `kg_gate_ci`: o sandbox não copiava a lista de excludes. O 585bb43be curou.
  - A 3ª é a `cited-directive (f)`: deriva do binário do Claude Code 2.1.345 no host. É falha do host, coberta pelo
    SAC-1076, e não toca este diff.
- Rodada focada no head 585bb43be: as famílias `kg_radar_integrity`, `kg_gate_ci`, `kg_vocab_ci` e
  `kg_criterion_ci` deram 67 de 67.

## Limites declarados

- **Corpus.** O endurecimento foi medido no corpus do core: 0 pontas quebradas e 0 HARD em 299 grafos. Os adotantes o
  recebem no próximo update, sem linha de base própria.
- **REFUTES que chega.** O `--corpus` também conta o REFUTES que chega por external_edges, e a casa o escala a HARD.
  O passivo medido no core é 0.
- **Disco e índice.** No rc 0, a régua da casa lê o disco e o filtro lê o índice (limite do `git add -p`).
- **REFUTES sobre grafo não staged.** Um REFUTES vindo de grafo staged sobre nó de grafo NÃO staged fica para o CI.
- **Família do CI e excludes.** A família do CI não prova que os `--exclude` chegam ao `kg_gate`. O efeito é só um
  falso vermelho alto, nunca um verde.
- **Vendor antigo.** Um vendor anterior à 4.3 recusa o `--corpus` e cai no radar grafo a grafo.
- **Substring.** O `grep -qF` do cruzamento casa o caminho como substring; o erro é para o lado estrito.
- **Glob.** A expansão de glob de `${GRAPHS}` fica para o SAC-1116.
- **Custo.** A REGRA 52 no CI e no lint sobe de ~17 s para ~22 a 24 s (29 s sob carga 10 no head final), o custo do
  `--corpus`. No pre-commit: 0,38 a 0,40 s sem nada staged e ~5,7 s com 5 grafos staged.
