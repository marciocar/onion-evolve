---
branch: fix/sac-1328-preflight-unknown-arg
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: pendente
reviewed_head: pendente
findings_total: 0
findings_real: 0
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 0
verdict: NO_FINDINGS
elenxo: false
reviewer: "a leitura isolada é do core; este resíduo nasce antes dela"
nota: "0 = não medido: a passada isolada ainda não rodou"
---

# Passada adversarial: `fix/sac-1328-preflight-unknown-arg`

## O que muda

- `ops/testing/preflight-run.sh` confere os argumentos antes de tudo: `-h`/`--help` imprime o uso e sai 0; argumento
  desconhecido, vazio ou sobrando sai 2. Nenhum dos dois roda nada.
- `.claude/validation/lint-artifacts.sh` ganha a mesma ajuda e a mesma recusa. Antes ignorava o que não conhecia e
  varria o repositório inteiro: `--only x`, com espaço, dava o verde de outra pergunta.
- `.claude/validation/lint-selftest.sh --help` não pede mais vaga pesada: esperou 35 s com a vaga ocupada, e agora sai em 0,02 s.
- O caso (f) da família `plugin_bundle` chamava `--only` com espaço; o lint o ignorava e varria o repositório de teste
  inteiro. Passou a `--only=`, e o caso segue acusando a catraca.
- Na segunda volta, pela leitura isolada: `preflight-run.sh --stamped ''` sai 2 (o vazio virava HEAD, e o verde falava de
  outro commit); `--help x` sai 2; `lint-artifacts.sh --only=` vazio sai 2 (varria o repositório inteiro); e na bancada
  `--jobs --help`, `--families --list` e afins saem 2 (a opção virava valor, e a completa rodava sem a vaga). Achado
  junto, da mesma classe: `--affected -h` tomava o `-h` por arquivo e rodava uma família sem a vaga; agora é ajuda.
- `ops/pr-finalize.sh`, o quarto que o card manda conferir, já recusava na hora (rc 1) e não muda.

## Achados

Primeira leitura (`5fabfce2`, do core): REPROVADO, um bloqueante e três da mesma classe, todos curados acima; e cinco
casos que faltavam, com o código já certo: a sobra depois do `--stamped`, do `--families-only` e do `--artifacts d --quick`,
o `''` no lint, o sinal que cala o aviso «MORREU» e o `-h` da bancada. Cada um ganhou caso e mutante. A segunda leitura, só do
delta, está pendente.

## Mutantes

Dezoito na família `heavy_args`, todos reprovados: nove no pré-voo, cinco no lint e quatro na bancada. O caso de controle
prova que, sem argumento, o mesmo sandbox chega à bancada.

## Limites declarados

- Argumento desconhecido na bancada ainda pega a vaga antes de sair 2: a conferência dela fica depois da fila.
- Quem passava ao lint um argumento ignorado agora recebe rc 2. No repositório todos os chamadores usam só `--only=` e
  `--fix`; os de fora não foram medidos.
- `lint-artifacts.sh --help` com sobra ainda mostra o uso e sai 0: nada é varrido, e nenhum verde nasce daí.
- O rótulo do pre-commit para rc 2 do lint diz que «ele morreu antes do sumário», texto errado para argumento recusado. Hoje
  não ocorre: o hook chama o lint sem argumento.
