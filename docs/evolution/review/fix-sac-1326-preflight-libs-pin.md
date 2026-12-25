---
branch: fix/sac-1326-preflight-libs-pin
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 528e0e99f6ce3190c22a9ee37a3fa479fb67cd491c346e796796bb73e3d72f5d
reviewed_code_sha256: 8efb154919c1935d15215a66b636e470c9f647c4f7a1db8b3a73a8af2b4aea79
reviewed_head: 52fd1892a680965422c686b2df4dee61c6b9b7a2
findings_total: 6
findings_real: 6
findings_blocking: 0
tokens: 152721
duration_min: 3
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, uma leitura"
nota: "a leitura foi no commit de antes do rebase; o código é o mesmo, conferido pela identidade do código"
---

# Passada adversarial: `fix/sac-1326-preflight-libs-pin`

## O que muda

Antes de escolher famílias e de pedir a vaga de carga, o pré-voo compara as libs do `python3` do PATH com os pinos do vendor. Diferente:
rc 2 em cerca de 0,1 s, com o python, as versões e a cura. Pino ilegível também sai rc 2. Sem o `requirements.txt`, avisa e segue.

## Achados

APROVADO, seis não bloqueantes, todos declarados abaixo. O leitor tentou 12 formas de pino estranhas e não achou nenhuma que virasse
«igual»; a conferência usa o mesmo python e o mesmo ambiente da bancada.

## Mutantes

Oito na família `preflight_families`, entre eles o que tira a comparação e o que troca igualdade por «abaixo do pino».

## Limites declarados

- A conferência vem antes do cache: árvore já verde também é recusada com a lib fora do pino.
- Pelo `pr-finalize`, a recusa vem depois da vaga de carga e do lint, e a última linha dele diz «não descobri as famílias alteradas»; a causa
  certa sai logo acima. A cura está no SAC-1642.
- No `--quick`, a conferência vale para as famílias; o lint e o contrato herdam o ambiente de quem chama.
- Confere a versão declarada no dist-info, não o módulo importado.
- De uma subpasta, o aviso diz que não há `requirements.txt`; a rodada para logo depois com rc 2.
- Não compara a versão do próprio Python.
