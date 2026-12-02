---
branch: feat/cycle-receipt-canary
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: pendente
reviewed_head: 5e3da6be1f79f68a7e360ce92213af931ea761ef
findings_total: 11
findings_real: 11
findings_blocking: 1
tokens: 337065
duration_min: 7
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente code-reviewer opus, só leitura e git -C na worktree, sem o raciocínio do autor), mandato: como a sessão forja ou pula o recibo; três passadas (36aa3a8a9 REPROVADO, 8aa76e1ec APROVADO-COM-RESSALVAS, 5e3da6be1 APROVADO)"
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
