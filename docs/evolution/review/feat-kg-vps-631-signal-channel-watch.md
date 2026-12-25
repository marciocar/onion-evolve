---
branch: feat/kg-vps-631-signal-channel-watch
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 3cd31c8bfd44d978bbbe6334c04340e4bcadf3b208456bbe55818de87e3cb80e
reviewed_code_sha256: a272072da468d429a671b11f7259beb446cc14a682f566625664b37389e554d7
reviewed_head: 9f09866972ca36065a3f41561226de0c23d8df5e
findings_total: 17
findings_real: 17
findings_blocking: 6
tokens: 363688
duration_min: 12
findings_fixed: 13
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "três refutadores isolados, quatro leituras: a primeira reprovou, a segunda aprovou, a terceira reprovou a cura de um achado da segunda e aprovou a correção"
nota: "a contagem soma as listas das leituras; quem escreveu o código não o julgou"
---

# Passada adversarial: `feat/kg-vps-631-signal-channel-watch`

## O que muda

O `send` do `session_signal.py` diz, em `notified`, se há sessão viva que receba o aviso na hora. O subcomando `watch` espera um
sinal novo, uma resposta ou um envio que a página não confirmou, e com `--seen` não perde o que chega entre duas rodadas.

## Achados

1ª leitura, REPROVADO, cinco bloqueantes: `notified: true` para uma sessão com a flag do canal e sem a campainha rodando (caso real,
medido nesta máquina); `failed` dito como «não virou sinal» num 504 que tinha entregue; histórico despejado quando o `--commands`
entrava na segunda rodada; repetição quando o registro de comandos sumia e voltava; `claude -cp` contado como sessão. Todos curados.

2ª leitura, APROVADO, seis não bloqueantes: quatro curados, no código ou no texto.

3ª leitura, REPROVADO, um bloqueante: a cura de um achado da 2ª gravava como dito um recado que ainda não tinha saído. Curado com uma
palavra, um caso e um mutante. Relida, APROVADO sem achados.

## Mutantes

Os da família `session_signal` morrem pelo caso que os nomeia. A bancada tem 96 casos.

## Limites declarados

- `true` diz que a sessão tem o canal e a campainha rodando, não que o aviso chegou nem que ela leu.
- Processo de outro usuário não é visto; a campainha que não é filha direta da sessão não conta.
- O `--commands` tem de ser um arquivo que só cresce: uma falha ainda não dita se perde se ele for trocado entre rodadas.
- O registro do sinal nasce antes do arquivo na caixa: um `send` que morre entre os dois sai como `new`.
- Se o `--seen` não puder ser gravado, o mesmo evento sai a cada rodada; quem rearma deve parar no rc diferente de 0.
- Um valor colado a uma flag curta com «p» no meio (`claude -nshop`) sai como execução sem terminal.
- Não exercitados: a campainha real de ponta a ponta e a página lendo a chave nova.
