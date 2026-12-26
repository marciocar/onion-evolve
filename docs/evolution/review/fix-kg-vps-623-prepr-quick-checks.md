---
branch: fix/kg-vps-623-prepr-quick-checks
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 31e4eadabea7def53ca439d15068ecd20ef2a9e95c63d510a32fa994e1be67a7
reviewed_code_sha256: 5c15fa41867180bae17a9e65983beb90d326acb504eaa482f9de77383d740e19
reviewed_head: 2808cf7a3d527ec8897f44e8d1f45bb20b68a538
findings_total: 20
findings_real: 20
findings_blocking: 3
tokens: 741152
duration_min: 24
findings_fixed: 18
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "quatro refutadores isolados: as três primeiras leituras reprovaram (1 bloqueante cada), a 4ª aprovou"
nota: "as leituras foram no 54ca4764, no 30394022, no 8ad33509 e no 2808cf7a; a 4ª leu só o delta"
---

# Passada adversarial: `fix/kg-vps-623-prepr-quick-checks`

## O que muda

O passo `pre-pr` do condutor do ciclo roda, antes do lint longo, duas checagens de segundos que só rodavam no fechamento do PR: o cano no
veredito (`pipe-verdict-check.sh`, contra a base) e a sigla sem termo em grafo (`ops/kg-vocab-ci.sh`). A recusa nomeia o arquivo e a cura. O que
não se mede vira uma linha «não medi», e o texto diz quem julga depois: no core, a bancada e o gate dos grafos; sem essas peças, ninguém.

## Achados

1ª leitura, no `54ca4764`, **REPROVADO**. O que bloqueia:
- shell sem a extensão `.sh` passava calado. Curado: julga qualquer arquivo do diff nas pastas que a ferramenta varre.

2ª leitura, no `30394022`, **REPROVADO**. O que bloqueia:
- o texto dizia que o lint inteiro julga depois, e ele não chama nenhuma das duas. Curado na mensagem, na docstring, na doutrina e no mapa.

3ª leitura, no `8ad33509`, **REPROVADO**. O que bloqueia:
- mudar só a base ou a ferramenta dos nomes, sem grafo no diff, não era julgado. Curado, com caso e mutante.

Curados sem bloquear, em grupos: o que não se mede (nome cortado, base ilegível, saída vazia, teto de 60 s, pastas estranhas); o que é da base e
não do ramo; sítio curado sem baixar a base; sinais que deixavam a ferramenta viva; e mutantes que sobreviviam.

4ª leitura, no `2808cf7a`, **APROVADO**, com um achado que não bloqueia, nos limites.

## Mutantes

Cada caso novo tem o seu, e todos morrem. Famílias `engineer_cycle`, `cycle_receipt`, `cycle_map` e `shell_pipefail_robustness`: 541 verdes, 0 falhas.

## Limites declarados

- O `grep` da bancada do cano não ancora o caminho: um sufixo igual ao de outro arquivo da base é tolerado lá, e o condutor recusa.
- Nome com espaço cujo começo é outro arquivo que existe conta para esse outro, sem aviso.
- Neto que abre sessão própria (`setsid`) sobrevive ao teto de tempo.
- Com `CYCLE_PREPR_GATE` as duas checagens não rodam.
- NÃO MEDIDO: um adotante real, e o passo inteiro de ponta a ponta com as ferramentas reais e o lint real.
