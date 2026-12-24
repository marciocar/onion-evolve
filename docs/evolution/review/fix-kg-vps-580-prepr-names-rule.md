---
branch: fix/kg-vps-580-prepr-names-rule
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: dffa4193f90772bcd7df83bafe8070b64d64b1ff856f617e02205dde550875b6
reviewed_code_sha256: e8c7dd38f87addff484c39cadf2a8ce7c303f20e9fd29926230312b4026bc17b
reviewed_head: a1ebab30eaa2cf924127bfe8f72ee624fbef21b7
findings_total: 14
findings_real: 14
findings_blocking: 3
tokens: 553590
duration_min: 42
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "três leituras isoladas: 312e71c89 reprovada; o delta até 10893ead7 reprovado; o delta até 7d2a60d19 aprovado; o delta de uma linha até a1ebab30e aprovado"
nota: "tokens medidos nos transcritos dos três leitores. Duração: 7 + 28 + 2 min de leitura."
---

# Passada adversarial: `fix/kg-vps-580-prepr-names-rule`

## O que muda

- O pre-pr do `engineer-cycle.sh` diz quais violações HARD reprovaram, com regra e arquivo, até 20, e onde está o log inteiro.
- Projeção gerada velha é recusada antes do lint inteiro, com o comando que cura. Quem mede é o modo novo `--check` do
  `regen-core-projections.sh`, que gera em temporário, compara e não escreve. O que não se mede é dito, e o lint inteiro decide.
- O modo de escrita desse script passa a regenerar também o `kg-read-index.tsv`.

## Achados

**1ª leitura, em 312e71c89: reprovado, 1 bloqueante**

1. (bloqueante, curado) Quatro comportamentos podiam ser removidos com a bancada verde: a HARD da rodada anterior, o
   regenerador ausente, o rc inesperado do `--check` e o piso de linhas. Cada um ganhou caso e mutante.
2. (curado) Duas rodadas ao mesmo tempo misturavam a lista de HARD.
3. (curado) O texto dizia «em segundos» e que toda projeção velha recusava antes do lint.
4. (curado) A paridade passava sem julgar quando `--list-outputs` saía vazio.
5. (limite) O log sai com o modo padrão do diretório de estado, que o git ignora, e não filtra segredo.

**2ª leitura, só do delta até 10893ead7: reprovado, 2 bloqueantes**

6. (bloqueante, curado) Duas rodadas ao mesmo tempo ainda dividiam o log, e uma recusa saía com o título da outra. Cada
   rodada escreve no seu e o troca inteiro no fim.
7. (bloqueante, curado) A doutrina dizia que só o `docs/backlog.md` ficava para o lint; o núcleo de princípios também fica.
8. (limite) A limpeza do temporário do `--check` por sinal não tem caso; foi provada à mão.
9. (limite) A recusa da lista vazia na paridade não tem mutante; foi provada à mão.
10. (curado) `--check` com rc 1 e sem linhas não tinha caso.
11. (limite) O condutor morto por SIGTERM deixa um diretório temporário.

**3ª leitura, só do delta até 7d2a60d19: aprovado**

12. (limite) O condutor interrompido deixa `<CARD>.pre-pr.log.<pid>` no diretório de estado; nada o limpa.
13. (limite) A frase da doutrina não ressalva a projeção não medida, que segue para o lint com aviso.

## Mutantes

Na etapa pre-pr, cada comportamento tem caso e mutante, todos mortos. A família `engineer_cycle` inteira e a
`regen_core_projections` deram 353 passaram, 0 falharam, no notebook, em 10893ead7; depois disso mudaram o log e dois casos.

## Limites declarados

- Os achados 5, 8, 9, 11, 12 e 13, acima.
- A conferência levou 19 s com carga 1,7 e 37 a 47 s com carga 9.

## Quarta leitura: o delta até a1ebab30e

A completa de 24/12 reprovou 5 casos: o montador lia o caminho do regenerador como dependência do onion-engineering.
Cura de uma linha. O leitor montou o plugin antes (rc 2) e depois (rc 0). Aprovado.
Não bloqueante: o comentário não diz que a forma existe por causa do montador; quem a simplificar volta a quebrar a
montagem, que reprova alto. Fica como limite.
