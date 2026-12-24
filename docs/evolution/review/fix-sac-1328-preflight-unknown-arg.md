---
branch: fix/sac-1328-preflight-unknown-arg
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 659faffbff8790512b5ff500e819433f45917b9545e9203fd386d4757e859b57
reviewed_code_sha256: 82b8a5855b26ec6e5b0c3a434242508dbe6933e3a004a27746f3a1a6800547eb
reviewed_head: 6567cf1646b0edf63ccfc2ea6ffdc013342969db
findings_total: 12
findings_real: 12
findings_blocking: 1
tokens: 493796
duration_min: 16
findings_fixed: 12
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "três leituras isoladas, pedidas pelo core: a primeira reprovou a 5fabfce2, a segunda aprovou a f5655dd2, a terceira aprovou as 6 linhas de caso da 6567cf16"
nota: "tokens = entrada, escrita de cache e saída das três leituras, medidos nos transcritos; o cache lido fica fora"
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
  opção no lugar do valor de `--jobs`, `--families`, `--report` e `--disk-report` sai 2. Com `--jobs --help` a completa
  rodava sem a vaga; com `--families --list` a opção virava nome de família inexistente. Achado junto, da mesma classe: `--affected -h` tomava o `-h` por arquivo e rodava uma família sem a vaga; agora é ajuda.
- `ops/pr-finalize.sh`, o quarto que o card manda conferir, já recusava na hora (rc 1) e não muda.

## Achados

Primeira leitura (`5fabfce2`, do core): REPROVADO, um bloqueante e três da mesma classe, todos curados acima; e seis
casos que faltavam, com o código já certo: a sobra depois do `--stamped`, do `--families-only` e do `--artifacts d --quick`,
o `''` no lint, o sinal que cala o aviso «MORREU» e o `-h` da bancada. Cada um ganhou caso e mutante.

Segunda leitura (`f5655dd2`): APROVADO, sem bloqueante; em 23 formas de chamada, nenhum chamador legítimo é recusado. Ela
deixou vivos dois mutantes, com o código já certo: `--jobs -h`, e o `--report` e o `--disk-report` fora da recusa. Os dois
ganharam caso num commit que não toca nos scripts.

## Mutantes

Vinte e um na família `heavy_args`, todos reprovados: nove no pré-voo, cinco no lint e sete na bancada. O caso de controle
prova que, sem argumento, o mesmo sandbox chega à bancada.

## Limites declarados

- Argumento desconhecido na bancada ainda pega a vaga antes de sair 2: a conferência dela fica depois da fila.
- Quem passava ao lint um argumento ignorado agora recebe rc 2. No repositório todos os chamadores usam só `--only=` e
  `--fix`; os de fora não foram medidos.
- `lint-artifacts.sh --help` com sobra ainda mostra o uso e sai 0: nada é varrido, e nenhum verde nasce daí.
- O rótulo do pre-commit para rc 2 do lint diz que «ele morreu antes do sumário», texto errado para argumento recusado. Hoje
  não ocorre: o hook chama o lint sem argumento.
- Caminho que começa por hífen no `--affected` sai 2, como opção desconhecida.
- `--families ''` segue virando a completa, com a vaga.
