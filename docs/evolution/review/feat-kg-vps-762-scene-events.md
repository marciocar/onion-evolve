---
branch: feat/kg-vps-762-scene-events
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: de058ad7cdce4ebd0edbd26c6f53cbdd01278ef6b53d0c132d57c863bc7c1743
reviewed_code_sha256: 3809ae334ffa5b0c847e1e89e66aa86dff8f2813e342a3b9ecc6420184897c7c
reviewed_head: 42f5bd796f5091057974ad9eadf4db15e2c0c5e7
findings_total: 41
findings_real: 41
findings_blocking: 13
tokens: 1312313
duration_min: 67
findings_fixed: 40
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "sete leituras isoladas: duas dos avisos da cena, duas da limpeza da bancada e três da busca nos grafos"
nota: "Lote de três cards numa conferência só. As curas depois da última leitura de cada parte foram lidas pelo core, sem leitor isolado."
---

# Passada adversarial: `feat/kg-vps-762-scene-events`

## O que muda

- **Trabalho por evento (KG-vps-762):** o servidor da cena pergunta ao GitHub a cada 60 s por repo, com pergunta condicional, e relê os cards quando o `tm.sh` avisa. A releitura completa, a cada 10 min, segue como rede. Só com `--operator`.
- **Limpeza da bancada (SAC-1673):** cancelar a bancada paralela não deixa mais pasta no disco. O pai avisa os workers, apaga a raiz dele e espera, até 30 s; a saída ignora o segundo sinal.
- **Busca nos grafos (SAC-1542, parte a):** `kg-corpus-grep.sh --recipe` responde às consultas prontas pelo motor do kg-ssot, com cache local.
- **Alarmes:** a batuta espera as fontes `disk-floor` e `whatsapp-recording`.

## Achados

Bloqueantes, todos curados:

1. **Cena, 1ª leitura (4):** repo renomeado contava o PR em dobro; um verbo do `tm.sh` mudava a tela sem avisar; a rede de 10 min não vencia enquanto o GitHub respondia «nada mudou»; PR de censo velho saía como recém-medido.
2. **Cena, 2ª leitura (3):** card sem posto não mudava a revisão; renomear com a página aberta ainda dobrava; um `git log` que falhava derrubava o total com a fonte dita medida.
3. **Bancada (1):** um segundo sinal durante a espera deixava a raiz do pai no disco.
4. **Busca (3):** grafo rastreado sumia da resposta; grafo que saía e voltava durante a montagem ficava de fora; a primeira cura contava grafos em vez de os comparar.

A bancada achou dois depois das leituras, os dois curados: a busca nova não declarava o que cobre e rodaria em todo PR; e o
aviso de card do `tm.sh`, chamado por uma bancada, gravava na pasta de estado do usuário e faria a cena real reler. Com
`TM_CARD_NODES_ROOT` trocado, o `tm.sh` não avisa mais. Essa cura foi lida pelo core.

Dois casos antigos da bancada reprovavam só com a máquina cheia: o do neto órfão das vagas, que o vigia de órfão às vezes
matava antes, e o da troca de estado sobreposta a um comentário, em que os dois processos nem se cruzavam. O primeiro agora
solta o neto na hora; o segundo repete com pausa maior.

O core achou mais um antes de servir: um campo novo no bloco do trabalho faria a página da fábrica recusar tudo, porque ela tem o contrato fechado. Ele agora fica dentro do servidor.

## Mutantes

Cena: 164 da mudança, todos mortos, mais um para o campo interno. Bancada: (d-MUT) e (e-MUT), com a limpeza lenta de propósito. Busca: 47 mortos.

## Limites declarados

- Enquanto sobrar no censo um PR de repo que não é relido, a hora da fonte `pr` é a do censo, até uns 10 min.
- Card mudado à mão no Linear espera a releitura de 10 min.
- INT ou QUIT só no pid do `tm.sh` não para o verbo; se o verbo morre por sinal, o bash acrescenta uma linha ao stderr e o rc passa a 128 mais o sinal.
- Bancada: `kill -9` nela deixa a raiz; com o dono morto, o vigia corta a limpeza lenta de um worker.
- Busca: troca durante a leitura pode misturar dois momentos do disco; `index.commit` sai nulo com link simbólico ou filtro do git; grafo de submódulo fica fora. O texto livre pelo `kg_ask` é o SAC-1672.
