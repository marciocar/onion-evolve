---
branch: fix/kg-72-cycle-rebind
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: 5b7cbbab97d59666a12776a13a4293aba0cfc15db5b5c383db00efc87c62e432
reviewed_code_sha256: 94f3bddff5650010675a6cf275c7592ce4096f016c477a7d83226d5a386aaa45
reviewed_head: 4778295b854574fc6c141ea5641229f811ec96ed
findings_total: 6
findings_real: 6
findings_blocking: 0
tokens: 233384
duration_min: 4
findings_fixed: 2
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose novo, sem o raciocínio do autor, só leitura numa cópia git archive em mktemp, padrão REPROVADO), em duas passadas: 9c6128d73 e o delta até 4778295b8"
nota: "KG-72: begin --worktree num ciclo aberto troca a worktree antes do pre-pr e recusa depois. 1ª passada APROVADO com 5 limites (achados 1 e 5 curados no 4778295b8); re-revisão do delta APROVADO com 1 limite novo."
---

# Passada adversarial: `fix/kg-72-cycle-rebind`

## O que muda

`engineer-cycle.sh begin <CARD> --worktree DIR` num ciclo já aberto passa a trocar a worktree gravada enquanto o
pre-pr não foi aceito. A troca vale só para uma DIR que exista e seja a raiz de uma worktree do mesmo repo; senão sai
rc 1. Ela comenta «worktree trocada: A → B» no card antes de gravar e mantém as etapas já aceitas. Depois do pre-pr,
o `begin` recusa e nomeia `rewind <CARD> pre-pr`. A troca é medida em `rebind_check`, que não tem efeito. O
`--target` da mesma chamada é julgado com a worktree nova, e só então `rebind_commit` comenta e grava. O cabeçalho
do script e a doutrina do ciclo ganharam uma frase cada.

## Achados

1. (non-blocking, curado no 4778295b8) Validação parcial antes de gravar. `--worktree` com
   `--delivery push --target` inválido trocava a worktree e comentava no card antes do rc 2 do destino.
2. (non-blocking) A referência do «mesmo repo», sumida a worktree gravada, é o repo do cwd. Limite declarado.
3. (non-blocking) As etapas aceitas não se re-medem na worktree nova. Limite declarado; é o que o card pede.
4. (non-blocking) Faltam na bancada casos de symlink, worktree gravada ausente e `--worktree` junto com
   `--delivery`. O último foi coberto no 4778295b8; os outros dois ficam como limite.
5. (non-blocking, curado no 4778295b8) O comentário no card não trazia a frase literal «worktree trocada: A → B».
6. (non-blocking, re-revisão) A troca de worktree num ciclo que já tem entrega push gravada não rejulga o destino
   no `begin`. Limite declarado.

## Mutantes

Seis casos KG-72 na família `engineer_cycle`, cada um com o seu mutante morto: ignorar o `--worktree`, aceitar
depois do pre-pr, aceitar outro repo, aceitar DIR que não é a raiz, gravar com o comentário falhando e gravar antes
de julgar o `--target`. A família passou 258/258, e o pré-voo P1 rodou neste head.

## Limites declarados

- Sumida a worktree gravada, o «mesmo repo» se mede contra o repo do cwd. Com `CYCLE_STATE_DIR` apontado para fora
  dele, essa medida não vale.
- As etapas aceitas antes da troca não se re-medem na worktree nova. Só o pre-pr e as seguintes medem a nova.
- A bancada KG-72 não cobre symlink nem worktree gravada ausente. A refutação os mediu à mão, numa cópia.
- Num ciclo com entrega push já gravada, a troca de worktree não rejulga o destino no `begin`. O B1 do SAC-774
  continua barrado no pre-pr e na etapa `pr`. Já a cláusula «destino que já contém o código do card» só se mede
  quando a entrega muda.
