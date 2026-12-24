---
branch: fix/kg-vps-621-lint-parallel-name
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: faa9f12c6b33e01096749b401d1140ce885ea65d44882bd111acc363c654985f
reviewed_code_sha256: 606eeed2dac176425baa5d67e8c930e6b3e0c3be38d115c5f769815ab9a2a115
reviewed_head: 84e8206111a23291ed5379ae453f6159f5129552
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 109521
duration_min: 14
findings_fixed: 3
verdict: APPROVED
elenxo: true
reviewer: refutador isolado, uma rodada e a releitura do delta
nota: "o refutador leu a árvore antes do commit; depois dele só mudaram comentários e o rótulo do controle, e ele releu esse delta. Tokens e minutos são da 1ª rodada; os da releitura não foram medidos."
---

# Passada adversarial: `fix/kg-vps-621-lint-parallel-name`

## O que muda

O caso (f) do `lint-parallel`, dentro da família `lint_timing`, exige que o lint nomeie `check_kg_born_marker` quando a
espera por um trabalhador passa do teto. A `check_kg_radar_integrity` é esperada antes dela e herdava uma pausa de 0,5 s
do caso (b); com o teto de 1 s, contado em segundos inteiros, um atraso pequeno fazia o lint nomear a vizinha, e o caso
caía sem defeito no lint. Agora só a `born_marker` demora no caso (f), o teto dele é de 5 s, e a mensagem de falha mostra
a regra nomeada. O caso novo (f-CTL) põe a vizinha também lenta. `lint-artifacts.sh` não muda.

## Achados

1. (non-blocking) «Determinístico» seria forte demais: o caso ainda depende do relógio. A folga foi de menos de 1 s para uns
   4 s. Curado no comentário, que agora diz o limite.
2. (non-blocking) O comentário culpava a máquina ocupada, e a carga de CPU não reproduziu a troca nas rodadas do
   refutador; o atraso do trabalhador reproduz. Curado no comentário.
3. (non-blocking) O caso de controle estava listado entre os mutantes, e ele muda a fixture, não o lint. O rótulo passou a
   (f-CTL) e o cabeçalho separa controle de mutante.
4. (non-blocking) A família fica cerca de 9 s mais longa por rodada. Aceito: é o preço da folga e do controle.

Curados: 1, 2 e 3.

## Mutantes

- Pausa forçada da vizinha a 1,5 s, na base: rc 1, só o caso (f) cai. Com a cura: rc 0, 24 de 24.
- Atraso injetado no trabalhador da vizinha: com 0,8, 2 e 3,5 s o desenho antigo cai e o novo passa; com 7 s os dois caem.
- Teto apagado no lint: o critério do caso (f) recusa.
- Com 0, 25 e 60 laços em 5 CPUs, o caso (f) novo passou 12 de 12, e o cenário do controle nomeou a vizinha 6 de 6.

## Limites declarados

- Um travamento da vizinha além de 5 s ainda derruba o caso: vermelho falso, nunca verde falso.
- A queda original apareceu 1 vez em 9 rodadas numa cópia de outra cabeça e 1 vez em 4 numa cópia de diagnóstico da base;
  depois disso só se reproduziu com atraso injetado.
- Não medidos: disco ou memória travados, macOS, bash antigo e a bancada completa.

## Correção do selo

O `reviewed_code_sha256` gravado na entrega não correspondia ao commit lido. Medido com `onion_codehash_at`: o código do
`reviewed_head` e o da ponta dão o mesmo hash. O código revisado não mudou; o selo volta a `pendente` para o motor o
calcular e conferir.
