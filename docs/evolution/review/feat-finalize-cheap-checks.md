---
branch: feat/finalize-cheap-checks
pr: pendente
date: 2027-01-02
reviewed_diff_sha256: d9823c74b28d4bf80931c537a608ca8374eafb2ee44c000c4db1564af1775260
reviewed_code_sha256: 68cf8ae94f1365b026a807c36047fdf8758e85650643f9ecdfb6a5509adb3e39
reviewed_head: a77b8ce74f2ccee20598fa2539a546082af9be23
findings_total: 23
findings_real: 23
findings_blocking: 7
tokens: 0
duration_min: 0
findings_fixed: 17
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "leitor isolado que não escreveu o código, em cinco leituras, com os juízes de verdade num clone descartável"
nota: "tokens e duration_min = 0: não medidos. A 1ª leitura cobriu 1451c0cf8 e a ponta cc4c48528; as duas últimas, só o delta até d466ebf5f e até 65432f478. O 36d49dab0 acrescenta uma linha de dado, a cura exata que a última leitura pediu, sem nova leitura."
---

# Passada adversarial: `feat/finalize-cheap-checks`

## O que muda

O `ops/pr-finalize.sh` ganha um passo antes da espera pela carga. Ele roda os juízes que já julgavam no fim (carimbo do
ciclo, contrato dos grafos, repositório privado) e procura resíduo de outra branch no diff. As faltas saem juntas, cada
uma com a cura. Nenhum juiz do fim saiu. Card KG-47, com os dois primeiros critérios do KG-vps-499.

## Achados

Sete bloqueantes, todos curados:

1. Verde falso no contrato: o `--touched` só cobra três códigos. Status inválido, label de 720 caracteres e aresta solta
   passavam. Cura: com grafo no diff, roda o gate do fim. O autor achou o primeiro caso; o leitor, os outros dois.
2. Verde falso no hex de repositório privado: só rodava com grafo no diff, e a bancada usava uma severidade que o juiz
   nunca emite. Cura: fora da condição, com o par real de severidade e código.
3. Recusa falsa por arquivo não rastreado ou edição fora do índice. Cura: os juízes leem uma cópia descartável do índice.
4. Recusa falsa na pilha, quando a branch de baixo recarimba depois. Cura: vale qualquer versão que ela já teve no remoto.
5. A cura impressa apagava da main o resíduo da branch de baixo que só existe aqui. Cura: manda empurrá-la.
6. Recusa falsa com merge da main em curso. Cura: a cópia nasce dos dois pais, aqui e no `--check`.
7. A cura impressa voltava o resíduo da branch de baixo a uma versão antiga. Cura: a branch local se olha antes do remoto.

Oito menores curados: texto com juiz que não julgou, mensagem final, nome da etapa de espera, comentário do `--touched`,
rc do kc6, caso do resíduo antigo editado, cópia no disco durante a espera e limite do contrato declarado no código.

O lint do pre-pr acusou a REGRA 117 (Ato de deploy tem assinatura no veto): o juiz de repositório privado e o
`private_repos.py` entraram no fecho do `ops/moat-targets.tsv`. O leitor conferiu as duas linhas e achou que faltava o
`machine_path.py`, que também entrou.

## Cura de fora do card que veio junto

Uma linha da bancada da fábrica 3D (SAC-1753), em commit próprio. O mutante que alarga a janela de 24 h usava `--since=@1`,
que o git lê como dia 1º do mês corrente: no dia 2 ele ficava igual ao código certo, e a bateria deste PR reprovou só por
isso. Agora usa `@100000001`, lido como época. Veio aqui, e não em PR próprio, porque o arquivo da bancada paga a bateria
completa em qualquer PR, e este já a pagava. Um leitor isolado leu só essa linha e aprovou: em 12 combinações de dia e fuso o
código limpo passou e o mutante novo reprovou. Achado dele, curado no texto: o dia 3 também era instável.

## Mutantes

Nove, todos reprovados pela bancada: um por causa (carimbo, contrato, repositório privado, resíduo) e cinco de desenho
(condição do grafo, árvore viva, merge em curso, branch adiantada, só a ponta da branch de baixo). Casos kc1 a kc14.

## Limites declarados

- limite: sem `.kg.yaml` no diff, o contrato só se julga no fim, mesmo que o PR mexa na base do gate ou no vendor.
- limite: com grafo no diff o passo leva cerca de 30 s; sem grafo, de 2 a 3 s.
- limite: resíduo sem o campo `branch:` recebe a cura de branch que não existe, e não «não diz de que branch é».
- limite: o caso kc13 confere o texto, não o rc.
- limite: o leitor leu os casos da bancada, não os rodou; quem os rodou foi o autor, na família pre_push.
- limite: a REGRA 117 não vê dois executados do fecho: `kg-vocab-ci.sh` e `kg-criterion-ci.sh`.
- limite: depois da última leitura veio só o rebase sobre o PR 2086: os commits de código são idênticos no range-diff.
