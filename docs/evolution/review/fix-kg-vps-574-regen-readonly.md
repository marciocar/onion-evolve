---
branch: fix/kg-vps-574-regen-readonly
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: d8c9bbc1161b2d2728523699f99b08c8622fb0c123c6c9604900820025d37ed4
reviewed_code_sha256: 0ea36525e9cc6794f6924bf08300fdea5f0a2f7a3ed4ae72bbe93bc344a01c74
reviewed_head: 493f16af18dc734b43db979affa38c60a38737f8
findings_total: 6
findings_real: 6
findings_blocking: 0
tokens: 119569
duration_min: 3
findings_fixed: 2
verdict: APPROVED
elenxo: true
reviewer: refutador isolado, duas rodadas
nota: "os dois leram a árvore antes do commit, sobre a base da KG-vps-580; o rebase para a main 0f302c83 manteve as linhas mudadas idênticas (diff conferido). Tokens somados das duas rodadas."
---

# Passada adversarial: `fix/kg-vps-574-regen-readonly`

## O que muda

- O caso (a) da família `regen_core_projections` confere as projeções com `--check`, sem escrever no repositório.
  Antes ele rodava o regenerador duas vezes no repo real e só olhava a segunda: projeção velha era curada em
  silêncio, o caso passava e o disco ficava sujo.
- Casos novos em raiz de brinquedo: (a-velha), que acusa a projeção velha pelo nome, e (a-2ª), que prova a
  idempotência do modo que escreve. Cada um com o seu mutante.

## Achados

| # | Achado | Classe | Desfecho |
|---|---|---|---|
| 1 | no regime postmerge o caso (a) pula, e o CI com pulo estrito ficaria vermelho | não bloqueia | declarado abaixo |
| 2 | a idempotência do modo que escreve tinha perdido cobertura | não bloqueia | curado: caso (a-2ª) e mutante |
| 3 | rc inesperado saía sem o motivo | não bloqueia | curado: o stderr entra na mensagem |
| 4 | com uma velha e um gerador quebrado, só a velha é nomeada | não bloqueia | declarado abaixo |
| 5 | interrupção no meio deixa a raiz de brinquedo no temporário | não bloqueia | declarado abaixo |
| 6 | o (a-2ª) julga pelo texto do regenerador, não pelo mtime do arquivo | não bloqueia | declarado abaixo |

## Limites declarados

- Se o core passar a `mode=postmerge`, o caso (a) pula com motivo; hoje o modo é `inpr`.
- Velha e quebrada na mesma rodada: a quebrada só aparece na rodada seguinte. O caso reprova nas duas.
- Interrupção no meio deixa a pasta de brinquedo no temporário, como o caso (b) já deixava.
- Um `cp` de conteúdo idêntico antes do «já em dia» não é visto pelo (a-2ª): só o mtime mudaria.
- Que nenhum gerador real escreve no repo sob `--check` não foi medido, só buscado no código.

## Correção do selo

O `reviewed_code_sha256` gravado na entrega não correspondia ao commit lido. Medido com `onion_codehash_at`: o código do
`reviewed_head` e o de agora dão o mesmo hash. O código revisado não mudou; o selo volta a `pendente` para o motor o
calcular e conferir.
