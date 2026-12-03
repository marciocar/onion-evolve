---
branch: feat/cycle-receipt-canary
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: cef503cbb6b2897b7d7a139652ef2fdff25643a92ddb6c766ec0fcf9b447c03b
reviewed_code_sha256: 4f1d1af26f9f1b833a205b4ea05011684bf737f15ac8f9d82499f131a70419cb
reviewed_head: ce2c18d89
findings_total: 17
findings_real: 17
findings_blocking: 1
tokens: 577399
duration_min: 13
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente code-reviewer opus, só leitura e git -C na worktree, sem o raciocínio do autor), mandato: como a sessão forja ou pula o recibo; três passadas na fatia (36aa3a8a9 REPROVADO, 8aa76e1ec APROVADO-COM-RESSALVAS, 5e3da6be1 APROVADO) e duas na cura do pré-PR (556c19970 APROVADO-COM-RESSALVAS, a9c87879f APROVADO)"
nota: "SAC-708, fatia 1 do SAC-707: o recibo canário dos comandos da casa. A fatia só LÊ o recibo; exigir é a fatia 2, e os limites abaixo são pré-requisito dela."
---

# Passada adversarial: `feat/cycle-receipt-canary`

## O que muda

Um hook (`posttooluse-cycle-receipt.sh`) grava um recibo por comando da casa do ciclo, nas duas fontes medidas ao
vivo no spike SAC-716: o Skill chamado pelo modelo (PostToolUse com matcher Skill) e o comando digitado
(UserPromptSubmit). O recibo mora em `~/.local/state/onion/cycle/receipts/<CARD>/`, fora do repo. A sessão não
escreve lá: a guarda `pretooluse-cycle-receipt-guard.sh` veta Write/Edit e a linha `deploy path` do
`ops/moat-targets.tsv` faz o MOAT vetar o Bash (core-only). O `engineer-cycle.sh --status` mostra «recibo: sim/não»
por etapa. A família `cycle_receipt` da bancada tem 11 casos, cada um com mutante.

## Achados

1ª passada, sobre 36aa3a8a9: **REPROVADO**.

- **(1) BLOQUEANTE, curado.** `rm -rf`, `mv` e `ln -s` da pasta-mãe `~/.local/state/onion/cycle` passavam pelo MOAT
  com rc 0, o que permitia apagar todos os recibos ou trocar a pasta por um symlink controlado pela sessão. A
  defesa de pasta-mãe existia só para a batuta. Cura: `_MOAT_STATE_SUFFIXES` no juiz e as pastas-mãe dos recibos
  no pré-filtro do gate. Os quatro dão rc 2 (medido à mão e na bancada, caso j).
- **(2) Curado.** O hardlink de um recibo passava, e o leitor não conferia a forma do arquivo. Cura: o MOAT veta o
  hardlink pela mesma lista, e o leitor só conta arquivo regular, sem link e 0400 (caso k).
- **(5) Curado.** O leitor só entrava na pasta do card do ciclo, então não contava o recibo cujo card era o 2º
  id dos args. Cura: varre todas as pastas e filtra pelo campo `cards` (caso h).
- **(7) Parcial.** A worktree ausente virava o cwd (`realpath('')`), e isso foi curado. O casamento do recibo sem card
  pela worktree ainda erra para os dois lados e ficou nomeado no teto.
- **(3), (4), (6)**: declarados no teto (ver abaixo). Do (4), o hook passou a recusar payload sem o evento do modo,
  sem `session_id` ou sem `transcript_path` (caso i). Isso só levanta a barra.
- **(8) Menores, declarados:** a regex de card casa `UTF-8` e `SHA-256`; o pré-filtro do prompt não vê prompt que
  começa com quebra de linha; as pastas intermediárias nascem 755; o `_sem-card` não tem retenção; o leitor confia
  no `stage` do conteúdo.
- **(9) Teto herdado:** glob e chaves driblam o juiz textual; python escreve; ferramenta MCP que escreve arquivo
  não passa pela guarda; Skill invocado não quer dizer executado; skill com namespace de plugin não gera recibo.

2ª passada, sobre 8aa76e1ec: **APROVADO-COM-RESSALVAS**. Os itens 1, 2 e 5 foram curados, sem regressão na
batuta. Achados novos: **(10) curado**, as duas mensagens do juiz diziam «estado da batuta» também para os
recibos; **(11) declarado**, o leitor só checa se o último componente da pasta é symlink.

3ª passada, sobre 5e3da6be1: **APROVADO** para esta fatia. O delta só aplicou as duas ressalvas.

## Mutantes

São 11 casos, cada um com o seu mutante, e os 11 mordem (22/22 com `ONION_LOAD_PRIORITY=P2`). O refutador conferiu
cada âncora contra o caso. No (d), a menção no meio do prompt tem duas camadas (o pré-filtro do bash e a âncora do
regex), e o mutante de uma camada só não morde. Por isso o mutante do (d) prova o caminho do digitado, e a menção
fica como regressão das duas camadas juntas.

## Cura do pré-PR (2026-12-02/03)

Os quatro revisores do `/engineer:pre-pr` acharam 9 itens, nenhum bloqueante, e todos foram curados no delta
6e3249736..556c19970. Do que mudou código:
- **O recibo credita só o card PRINCIPAL** (o 1º id dos args, campo `card`), e o leitor lê só a pasta do card do
  ciclo. Antes, «SAC-1 ver SAC-2» virava recibo dos dois.
- **O `--status` não cai** por pasta ilegível nem por cwd com NUL.
- **O MOAT segue o `XDG_STATE_HOME`**: o juiz usa `_moat_state_twins`, e o gate leva a base do ambiente ao
  juiz. Isso vale também para a batuta, com o mesmo limite.
- **A mensagem de falha** do hook não sai mais em dobro.

Na bancada entraram casos para o card principal, a pasta ilegível, o NUL, o XDG no MOAT, os três registros do
`settings.json`, a tabela `CYCLE` contra as etapas do condutor, e um caso por condição do payload. Também entraram
a doutrina (§4 e `cycle.md`) e o grafo `cycle-receipt-canary-2026-12`. Três itens viraram card: SAC-729, SAC-730
e SAC-731.

**Refutador sobre o delta 556c19970: APROVADO-COM-RESSALVAS**, com 6 achados e nenhum bloqueante. Do que exigiu
mudança:
- o caso (n) não media o pré-filtro (o XDG estava dentro do mundo);
- o leitor caía por `RecursionError`;
- o hook caía por `ValueError` (transcript com NUL), e o comentário do rc 1 era falso;
- o caso (l) falhava como root.

Ficaram declarados, não curados: a regex do card casa sigla técnica (`SHA-256`, `UTF-8`), então o recibo pode
creditar a sigla; e um `XDG_STATE_HOME` relativo deixa o twin do MOAT sem efeito.

**Refutador sobre o delta a9c87879f: APROVADO.** Ele reproduziu o (n) com os dois mutantes mordendo: `2 0 0`
para o mutante do pré-filtro e `0 0 0` para o do juiz. Opcionais não feitos: um caso para o `RecursionError` e os
dois limites novos no `label` do nó do grafo.

Família `cycle_receipt`: 19 casos, cada um com mutante, 38/38.

**O grafo que o PR cria** (`docs/evolution/research/cycle-receipt-canary-2026-12/cycle-receipt-canary-2026-12.kg.yaml`):
os `confirmed` de maior impacto (4) são `E_SPIKE_POSTTOOLUSE_SKILL_DISPARA`, o payload real do spike, e
`E_REFUTADOR_PASTA_MAE_E_HARDLINK`, o achado bloqueante desta passada e a sua cura. Os dois foram lidos contra o que
este resíduo registra e batem. Os abertos (`C_RECIBO_PROVA_INVOCACAO_NAO_EXECUCAO`, `C_LIMITES_PARA_A_FATIA_2`) são os
limites declarados abaixo.

## Limites declarados

São pré-requisito da fatia 2 (o leitor passar a EXIGIR o recibo) e estão no cabeçalho do hook:

- **O leitor confia no ambiente de quem o chama.** `CYCLE_RECEIPT_DIR` e `XDG_STATE_HOME` decidem onde ele lê, e
  isso anula a guarda e o MOAT sem tocar o diretório protegido.
- **O leitor não confere sessão nem transcript.** Um `claude -p "/product:refine X"` pelo Bash, ou este hook com um
  payload montado, gera recibo que conta.
- **Não há corte por tempo (begin, rewind) nem por HEAD.**
- **O casamento do recibo sem card pela worktree** erra quando a sessão está no checkout principal, e quando o ciclo
  é aberto sem `--worktree`.
- **Teto da casa:** mesmo uid, o que faz disto conformidade e não fronteira; o `$HOME` indireto do SAC-690; glob e
  chaves.
- **Medido no dogfood:** o recibo prova a INVOCAÇÃO do Skill, não que o comando foi seguido. Um task-check que parou
  no teto de turnos deixou recibo. O recibo digitado do 1º prompt de uma sessão nova sai sem hash, porque o transcript
  ainda não existe.
- **Da cura do pré-PR:** o card principal é o 1º id dos args, e a regex casa sigla técnica (escreva o card
  primeiro). Um `XDG_STATE_HOME` relativo não ganha twin útil no MOAT.

## Passadas sobre o grafo (03/12, sessão do core)

O pr-finalize reprovou na catraca do contrato KG-SSOT (form.required.node.provenance 157→158). A 1ª cura (b7cd54c53) inventou a proveniência para passar: o refutador isolado (sonnet) REPROVOU (classe derived inventada, locality errada, número velho). A 2ª (c71b1aff7) REPROVOU de novo: leitura e execução afirmadas sem comando registrado. A 3ª (2d155427e) rodou os comandos e os citou (item.read do card; lint-selftest --families cycle_receipt → 38/0): APROVADO, com a ressalva de que o refutador não reexecutou a bancada (só leitura). Declarados, não curados: a circularidade entre o resíduo e o nó do refutador, e a proveniência em nós done (que o contrato só exige em confirmed).

## Cura do CI (03/12)

O CI do #1824 reprovou no caso (c) do veto-onfailure: a contagem fixa (12) não incluía o guarda novo do recibo. Cura em ce2c18d89 (13 vetos e o guarda exigido na lista); família veto_onfailure 14/0 rodada na worktree; refutador isolado (sonnet) APROVADO: nenhuma checagem afrouxada, 12 PreToolUse com block + 1 PreModelSwitch = 13 medidos no settings.json da HEAD.
