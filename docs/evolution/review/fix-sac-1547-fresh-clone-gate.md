---
branch: fix/sac-1547-fresh-clone-gate
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 070017183110ab81a245bfc4f85aef2b1e59af373df205e8803d36541a97df18
reviewed_code_sha256: db2a500ce942b7f4afe9dc3f992e6d7c7790963c932c82d2824c47b41904e04a
reviewed_head: 87ff474bf0475dd65487c44eb7780d20aa47035d
findings_total: 15
findings_real: 15
findings_blocking: 3
tokens: 136499
duration_min: 8
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, duas leituras: a primeira reprovou com 3 bloqueantes, a segunda aprovou"
nota: "as leituras foram no 7bbcf151 e no 87ff474b; os 8 que não se curaram estão nos limites"
---

# Passada adversarial: `fix/sac-1547-fresh-clone-gate`

## O que muda

O `core.hooksPath` é config local e não viaja no clone. Um clone novo de repo adotado nasce com o `.githooks/` presente e o gate desligado, e
ninguém percebe. O `session-plugin-write-scan.sh`, que já roda na abertura da sessão, passa a dizer isso numa linha, com o comando da cura. Só lê.

## Achados

1ª leitura, no `7bbcf151`, **REPROVADO**. Bloqueantes:
- a cura para quem já tem outro pre-commit anulava o teste dele, não ligava nada em hook que termina em `exec`, e quebrava outros repos com
  `core.hooksPath` global. Curado: nesse caso a linha diz o que viu e não traz comando.
- falha do `git ls-files` virava silêncio. Curado: só o rc 1 cala.
- uma citação sem relação (script do `package.json`, `lefthook.yml` sem lefthook) calava com o gate morto. Curado: a config do gestor só vale se o
  hook ativo o invoca, e o `package.json` saiu.

Curados sem bloquear: a soma dos tetos passava dos 5 s do hook; a subpasta com git travado calava; o `chmod` falhava colado numa subpasta; faltava a
ressalva para gestor de hooks por instalar.

2ª leitura, no `87ff474b`, **APROVADO**, com seis achados que não bloqueiam, nos limites.

## Mutantes

71 casos na família `plugin_write_guard`, 34 com mutante morto. O leitor plantou 8 erros na segunda leitura: 7 morreram. O vivo está nos limites.

## Limites declarados

- Mede a ligação, e não se o gate funciona. Citar o gate é texto: um lefthook ativo com o gate só em `pre-push` cala.
- Husky que chama o gate por outro gestor, ou por script npm, sai como «não vi», em toda sessão.
- Husky sem `.husky/pre-commit`: o gate está desligado mesmo, mas o caminho mostrado não existe.
- Repo bare dentro de um repo com o Onion sai como «não medi».
- `core.hooksPath` errado no `config.worktree` vence a cura; raiz com quebra de linha no nome não é medida.
- Git acima de 0,4 s por chamada sai como «não medi». Medido aqui com carga 16: 1.600 chamadas, máximo de 53 ms. Não medido em WSL com disco do Windows.
- O caso da bancada repete até 3 vezes o «não medi»: estabiliza, e esconde um falso esporádico. Falta caso com `.lefthook.yml`.
- NÃO MEDIDO: bash 3.2 e macOS, gestores de hooks reais, e uma sessão real do Claude Code.
