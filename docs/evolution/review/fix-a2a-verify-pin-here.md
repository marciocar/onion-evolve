---
branch: fix/a2a-verify-pin-here
pr: pendente
date: 2026-12-04
reviewed_diff_sha256: 6f9dddd89368c88bda4da306c1a814041107de754144359d80381faf6975d7a3
reviewed_code_sha256: f596a41f70ec28cd1010911f080abf485de5f6936504fec17c09d43f7adf9135
reviewed_head: a2f8aa84b
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 1
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (agente geral, só leitura em mktemp -d)
nota: "tokens e duração não medidos (0). O refutador leu o diff numa pasta só de leitura e rodou uma sonda das l.117-118 numa cópia em mktemp."
---

# Passada adversarial: `fix/a2a-verify-pin-here`

## O que muda

- `a2a-verify.sh`: `HERE` e o fallback do `REAL_ROOT` passam de `pwd` para `pwd -P` (SAC-614). Chamado pelo link
  «current», o gate fica na versão em que começou, mesmo que o link troque no meio da verificação.
- Bancada (família `a2a_revocation`): o RV.10 usa um `git` à frente do PATH que troca o link na 1ª chamada, logo depois
  do HERE, e exige `verified`. O RV.MUT4 (pwd lógico) segue o link até a v2, que não tem o leitor, e fecha com no-verdict.

## Achados

1. **(curado)** O comentário da bancada citava a «l.116» para a 1ª chamada do git, mas ela está na l.118. Agora o
   comentário diz «a do REAL_ROOT», sem número.
2. **(limite)** Uma instalação com `.claude` em link para uma árvore fora de git mudaria o `REPO` default: antes
   ele caía no projeto (fallback lexical), agora cai na árvore compartilhada. Medido em 04/12: o `/meta:adopt` não
   cria esse link, e nenhum `.claude` em `/home/marcio/*/` é link. Quem passa `--repo` não é afetado.

## Mutantes

- RV.MUT4: `pwd -P` → `pwd` na linha do HERE (âncora com contagem 1). Com o link trocado, o gate abre o leitor
  da v2 e veta `revocation-list-unavailable:no-verdict`. O RV.10 reprova esse mutante.
- A sonda do refutador, feita à parte com as l.117-118 reais: no curado, `HERE=.../v1` e `ROOT=.../v1`. No
  mutante, `HERE=.../current` e `ROOT=.../v2`.
- Bancada: `bash .claude/validation/lint-selftest.sh --families a2a_revocation` → 17/0 exercidas. O RV.MUT3
  pulou (⊘) porque `/srv/onion-a2a/revocations.json` existe neste host, como já pulava antes desta mudança.

## Limites declarados

- A cura não cobre a janela entre o bash abrir o arquivo e chegar à linha do HERE. A cura principal é da
  messaging: o daemon passa o caminho resolvido por realpath no `--ft-dir`.
- O caso de `.claude` em link fora de git (achado 2) não foi medido em nenhum adotante real.
- Ajudantes, medido por grep em 04/12. O `a2a-ssrf-check.sh` (l.27-28) deriva o próprio HERE do `BASH_SOURCE`,
  que o gate agora passa físico, então ele fica na mesma versão. O `trust-topology-check.sh` já recusa diretório
  com link (l.75). O leitor só usa o caminho da lista. Os `pwd` lógicos do ssrf não foram trocados: com a
  entrada física, eles não alcançam link.
