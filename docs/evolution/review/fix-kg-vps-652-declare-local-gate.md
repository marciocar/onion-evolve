---
branch: fix/kg-vps-652-declare-local-gate
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 8a032f500e6abc88da0890d4dee187f294e30f2e00396314cf1a9967816f6892
reviewed_code_sha256: a04b37fe7d9f8306da642642e272e24a15483fc820bfefba75220c71cfae066b
reviewed_head: 9439e2c304ee1a4d80225dfcb93e7a89a86c7968
findings_total: 10
findings_real: 10
findings_blocking: 0
tokens: 177001
duration_min: 6
findings_fixed: 5
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em duas leituras: a mudança e, depois, as curas; aprovou as duas"
nota: "a base subiu de 479dd4f6 para 7a9b64a9 e, depois, para 8cafc031; as linhas mudadas são as mesmas, conferidas por sha256"
---

# Passada adversarial: `fix/kg-vps-652-declare-local-gate`

## O que muda

No modo «repo sem CI», o `ops/pr-merge-verified.sh` rodava a bancada vendorizada do core num repo adotado sem gate declarado.
Medido no onion-construction em 2026-12-24: 567 s até a recusa, por peças que só o core tem.

Agora ele lê o papel no carimbo `.claude/.onion-version` e recusa antes de rodar, pedindo um `ops/local-gate.sh` versionado.
Vale para adopted, hub, standalone e o carimbo sem role. Seguem como eram: `role: source`, a porta (`kind: door`), o repo sem
carimbo, o que já declara o gate e o `--ci-inoperante`.

## Achados

1ª leitura, APROVADO, seis limites. Curados: a mensagem dizia que a bancada só passa no core, mais do que foi medido, e a fonte
desacoplada a contradizia; a porta era mandada declarar um gate que a próxima materialização apagaria; o cabeçalho não citava a
recusa; e a bancada não cobria hub, standalone nem porta, com matadores frouxos.

2ª leitura, das curas, APROVADO: quatro limites, abaixo com o que sobrou da primeira. O refutador rodou a função extraída, nas
versões antiga, nova e mutantes, com lint e bancada de mentira.

## Casos

Na família `pr_merge_verified`: (nc14) a (nc17), com (nc15b) e (nc16b), e os mutantes (ncm8) a (ncm11), com as cópias limpas
(ncm8-0) e (ncm10-0). A família e a `shell_pipefail_robustness`: 523 passaram, 0 falhou. O pre-commit na 485385ae: 4249 passaram, 0 falhou.

## Limites declarados

- Um adotado cuja bancada vendorizada passasse mergeava e agora precisa declarar o gate. Nenhum assim foi achado.
- A porta com carimbo antigo, sem `kind: door`, é recusada; a republicada já traz o campo.
- O projeto que nasceu de um clone da porta herda o `kind: door` e segue pagando a bancada inteira, como antes.
- Carimbo fora da forma dos escritores da casa (aspas ou CRLF em `source`, `kind: "door"`): recusa, para o lado seguro.
- O comentário do bloco acima da função ainda descreve a ordem antiga; o cabeçalho e o comentário interno já dizem a nova.
- Não exercitados: um PR real com o `gh`, o tempo real da recusa e a bancada real num adotado, num hub ou numa porta.
