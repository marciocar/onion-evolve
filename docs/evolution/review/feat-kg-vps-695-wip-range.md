---
branch: feat/kg-vps-695-wip-range
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: d1842173e61bf9036365e90e600d0748cafe4151f82a573deaa127dd3fef4d6c
reviewed_code_sha256: cd314330dd028d9aab4b091ef997c224c2158a2c8d87c4e73567c1e84895cccc
reviewed_head: e0788eb0da7f8f08af90664005ab28cb8dd01e5f
findings_total: 13
findings_real: 13
findings_blocking: 1
tokens: 863982
duration_min: 22
findings_fixed: 5
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em quatro leituras: a mudança (APROVADO), as curas (REPROVADO, 1 bloqueante), a cura do bloqueante (APROVADO) e a cura dos casos de teste (APROVADO)"
nota: "as leituras foram no 16536039, no 3a7e941c, no 39d6e894 e no e0788eb0; o rebase para a fd6aed2b manteve as linhas de código idênticas, conferidas por sha256"
---

# Passada adversarial: `feat/kg-vps-695-wip-range`

## O que muda

O pulso da batuta passa a dizer a faixa de cards em andamento por dono: até 3 é livre, 4 ou 5 é aviso, acima de 5 passou. Diz também
quantas ofertas o teto teria segurado. **Nada é segurado**: oferta, DESPACHAR e escada não mudam. Cada batida com sessão grava a medida
em `wip-history.tsv`, por 14 dias, porque a fase 2 (ligar o teto) se decide por ela.

## Achados

1ª leitura: 72 comparações entre a versão velha e a nova, 0 diferentes fora das linhas `wip`, sha, hora e carga. Seis limites. Curados:
a semana de medida não ficava gravada; faltava dizer que a leitura que falha também faz a batida falar; e quatro mutantes sobreviviam.

2ª leitura, **REPROVADO**: com a lista de cards cortada, o histórico gravava `0` em «teria segurado» para um dono que parecia em aviso e
estava acima do teto. O erro iria sempre para baixo, na medida que decide a fase 2. Curado: com medida que não é MEASURED, o campo sai `-`.

3ª leitura, só da cura: APROVADO.

Depois dela o pré-voo reprovou os casos (wh2) a (wh5): copiavam um estado em que casos anteriores já tinham gravado o histórico. As
rodadas parciais não viam isso. Curado só no teste, e a 4ª leitura aprovou, com o estado sujo de propósito.

## Mutantes

Cada caso novo (`wr*`, `wh*`) tem o mutante dele morto, e a cópia limpa passa. O (wh2b) mata o que devolve o zero falso.

## Limites declarados

- OFFLOAD e DRENAR não saíram em nenhuma das comparações: só a leitura do código diz que não usam a faixa.
- Sem `--self` a batida não grava, e a saída não avisa. Na batida calada, a linha torta tirada do arquivo também não sai dita.
- «Sem dono» dá sempre zero no «teria segurado», porque card sem prefixo não é ofertado a ninguém.
- O card de dois donos pode contar nos dois: não some os donos.
- Com medida parcial acima do teto, a tela diz a conta daquela batida, e o histórico grava `-`.
- Um FIFO no lugar do arquivo prende o pulso. É improvável, e não foi curado.
- Nenhum caso cobre «acima do teto com vagas de agente não medidas»; o código grava `-`.
- Nenhum caso cobre a leitura que falha sobre um histórico que já existia.
- Não medidos: disco cheio de verdade e o tamanho do arquivo depois de 14 dias.
