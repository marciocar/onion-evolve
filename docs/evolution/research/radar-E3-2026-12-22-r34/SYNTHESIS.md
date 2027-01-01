---
title: Radar E3 r34 — o delta do Claude Code de 2.1.353 para 2.1.355 contra o Onion
date: 2026-12-22
kg: docs/evolution/research/radar-E3-2026-12-22-r34/radar-E3-2026-12-22-r34.kg.yaml
run_id: "nenhum (sem Workflow: rodada conduzida por um agente de execução do core na worktree cc-r34; o juiz é um subagente opus não-fork lançado por ele)"
tokens: null   # NÃO MEDIDO por inteiro: o juiz somou 230437 tokens (contador do subagente); o agente que conduziu roda como colega em processo e não tem contador próprio aqui
agents: 2   # o agente de execução que conduziu e o juiz
duration_min: 80   # do esqueleto (~15:55Z, 1ª medição 16:04Z) à aplicação dos vereditos e ao selo; ~30 min foram espera do load-lease e 28 min o juiz
review_after: 2027-01-21
type: research
mode: cc-update
---

# Radar E3 r34 — o delta do Claude Code de 2.1.353 para 2.1.355

> ⚠️ **Nota de 2027-01-01 (rodada r35).** Esta rodada ficou sem PR até hoje, e a parte de código dela não entrou. Não vale mais, aqui e nos nós do grafo:
> - «A cura, nesta branch»: a escada, o `fallbackModel`, o caso de bancada, a sonda e o exemplo do `claude-code-specialist.md` não entraram. A sonda e o exemplo vão no KG-360.
> - **Escada vigente:** Opus 5.6 primário, Sonnet 5.6 secundário, Opus 5.5 no 4º degrau e piso no Sonnet 5.5. Onde um nó chama o Sonnet 5.6 de piso ou põe o Opus 5.6 no 2º degrau, vale esta.
> - **Guarda PreModelSwitch:** libera e registra; não veta mais.
> - **Revisor do CI:** action v1.0.298, com o CLI 2.1.345.
> - **Hooks SubagentStop:** eram 0; desde 2026-12-24 há um, `session-waiting.sh`, assíncrono e sem veto.
>
> Síntese atual: `docs/evolution/research/radar-E3-2027-01-01-r35/SYNTHESIS.md`.

Esta é a rodada 34 do radar do Claude Code, o eixo E3 do radar de mundo. Ela mede o que cada versão nova do Claude Code muda no Onion. Desta vez a rodada também cura: por ordem direta do maestro de 22/12, a escada de modelos subiu para o 5.6 na mesma branch.

## O que mediu

**Versões.** A baseline estava na 2.1.353, a da r33. O disco e o processo da sessão estão na 2.1.355. O delta tem 2 versões e 161 itens (160 na 2.1.354 e 1 na 2.1.355, «bug fixes»), copiados byte a byte em `data/`.

**Quem serve.** O host está na 2.1.355. O bridge segue no Agent SDK 0.3.323 (CLI 2.1.323), 27 versões publicadas atrás do host. A subida para o 0.3.355 já é o PR #118 do onion-bridge, da sessão onion-messaging; o core não toca aquele repo. O SDK do onion-brain-hub-app segue no 0.3.323 (KG-107). O revisor do CI usa a action v1.0.290 (CLI 2.1.332). O `currency-census.sh` repetiu o defeito da r33: diz que o npm está inalcançável enquanto o `npm view` da mesma sessão responde.

**Guardas de deriva de binário**, rodadas sob o load-lease depois de ~25 min de espera:

- `LC_ALL=C bash .claude/validation/lint-selftest.sh --families cited_directive`: **rc 0**, 9 casos verdes. O caso (f) acha as 3 regex no pool de bytecode da 2.1.355, e declara que não mede máscara, laço, flags nem extensão.
- `--families channel_session`: **rc 0**, 90 casos verdes.

A deriva do (f) que o notebook viu **não se reproduz na VPS**. A diferença (binário, plataforma, locale ou estado) não foi medida.

O grafo tem 24 nós (teto 25): 2 do esqueleto, 20 da rodada e 2 depois do juiz.

## O que toca a casa (medido no vivo)

- **O Opus 5.6 e o Sonnet 5.6 viraram os defaults, e a guarda vetava os dois** (l.3-5). Medido: `claude -p --model opus` responde pelo `claude-opus-5-6` e `--model sonnet` pelo `claude-sonnet-5-6`. Com a baseline de antes, o `premodelswitch-guard.sh` dava rc 2 para os dois, por picker e por fallback. Era o caso de 2026-10-03 de novo. A sessão líder não sentiu porque foi aberta com o id `claude-opus-5-5` fixado.
- **A cura, nesta branch.**
  - A escada do E6 ficou fable-5-2, **opus-5-6**, opus-5-5, opus-5, com piso **sonnet-5-6**.
  - O `fallbackModel` acompanha (REGRA 70).
  - O exemplo do `claude-code-specialist.md` usa o alias `opus`, que acompanha versões novas. A tabela por tier da KB `agent-orchestration.md` está no 5.6, e o `docs/onion/ci.md` aponta o `REVIEW_MODEL` em vez do literal velho.
  - A bancada ganhou o caso «escada REAL» na família `premodelswitch_guard`: ele lê a baseline de verdade, e a cópia sem a linha do 5.6 tem de vetar. As famílias `premodelswitch_guard` e `model_ladder` saíram rc 0.
  - **O que sai:** o `claude-sonnet-5-5` deixa de ser piso e passa a ser vetado na troca. Ele segue disponível na conta (medido) e volta editando uma linha.
- **A sonda da escada media só o 1º degrau** (achado da rodada, curado). O `ops/model-lineup-probe.sh` lia a lista de modelos pelo stdin do laço, e o `claude -p` engolia o resto. Com 5 degraus, ela mediu um e saiu rc 0. Isso vinha desde 2026-09-03. Com `< /dev/null`, os 5 degraus responderam ok. O claude falso da bancada passou a ler o stdin, e assim o defeito volta a ser pego.
- **Os agentes por tier acompanham sozinhos.** São 8 opus e 43 sonnet, e nenhum fixa versão (REGRA 3). O juiz despachou o `research-agent` (`model: sonnet`) na 2.1.355, e ele rodou no `claude-sonnet-5-6`. Sessão aberta antes da 2.1.354 segue no 5.5 até reiniciar.
- **Nada da casa desliga o thinking** (l.128). Zero `CLAUDE_CODE_EXTRA_BODY` no repo, no env e nos settings. A quebra do Sonnet 5.6 não atinge o piso novo nem os agentes sonnet.
- **O esforço recomeça em medium no 5.6** (l.6). A casa não fixa `effortLevel` nem `effort:` no frontmatter. Os workflows salvos e o juiz fixam por chamada. Pergunta: `Q_ESFORCO_PADRAO_DA_CASA_NO_5_6_1222` (KG-369).
- **O Opus padrão exige retenção de dados** (l.11). A casa não fixa `ANTHROPIC_DEFAULT_OPUS_MODEL`. A retenção zero da organização não é medível daqui. Decisão do maestro: `Q_RETENCAO_DO_OPUS_5_6_ACEITA_OU_FIXAR_5_5_1222` (KG-370).
- **O índice da memória passa do teto de carga** (l.23). O `MEMORY.md` do core tem 246 linhas e 33569 bytes, contra o teto de 200 linhas e 25 KB. As últimas 46 entradas não carregam. Pergunta: `Q_PODAR_O_INDICE_DA_MEMORIA_ABAIXO_DE_200_LINHAS_1222` (KG-368).
- **O revisor do CI segue no Sonnet 5.5.** O `REVIEW_MODEL` está nos dois workflows de review. O CLI 2.1.332 da action atende o `claude-sonnet-5-6` e escreve `unrecognized_model` só no stderr. Pergunta: `Q_REVIEW_MODEL_SOBE_PARA_O_SONNET_5_6_COM_O_PIN_1222` (KG-371), junto com o pin da action.
- **O SubagentStop perde o veto do relatório** (l.114). A 2.1.354 reverteu o que a r33 registrou. A rota oficial passa a ser um PreToolUse no StructuredOutput. Pergunta: `Q_CONFERIR_O_RELATORIO_DO_AGENTE_SEM_SUBAGENTSTOP_1222` (KG-373).
- **Curas de worktree e fundo** (l.30-32, l.45). Uma delas tocava o I3 (um escritor por repo): o subagente isolado que, retomado, escrevia no checkout principal. A casa tem 101 worktrees. Sem ação.
- **Omissões do juiz, viradas nó.**
  - l.26: workflow com schema dava sucesso sobre resposta cortada pelo filtro. Os 3 workflows salvos usam schema, e há processos ainda na 2.1.353.
  - l.105: o Remote Control apagava a worktree de uma sessão que voltava.
  - l.50: o `/loop` disparava duas vezes com a sessão em duas janelas.

## Juiz

Subagente opus não-fork, effort high, mandato REFUTAR, com 7 critérios pré-registrados (CU1 a CU7) em `data/judge-verdicts.json`. Resultado: **21 SUSTENTA, 5 EXAGERA e 1 REPROVA em 27 alvos** (22 nós, a cura e as 4 SUPERSEDES). O `judge-verdict-check.sh` saiu rc 0, com 6 superações achadas e 0 recusas. Todos os vereditos foram aplicados:

- reescritos o alias (a sessão nova não depende de model no settings), os agentes por tier (medição direta do juiz), o esforço, o grep e a pergunta da subida (que perdia o hub);
- corrigidas as linhas de sandbox e de provedor do nó dos itens sem toque.

A cura (CU6) se sustentou. As 3 omissões viraram um nó. Os 3 lugares vivos com id defasado foram curados. Os 2 nós acrescentados depois do juiz (guardas de deriva e omissões) **não foram julgados**: o primeiro registra rc de bancada, o segundo é medição do próprio juiz.

**Aufhebung:** quatro SUPERSEDES sobre a r33. São as versões de quem serve, a pergunta da subida e o par do SubagentStop.

## NÃO-VERIFICADOS

- Se a guarda PreModelSwitch corre no início de uma sessão nova (o evento é de troca).
- A retenção zero da organização com o Opus 5.6.
- O esforço da sessão do maestro hoje.
- O efeito da linha `unrecognized_model` no CI real do revisor.
- Se o PreToolUse no StructuredOutput também pega o SubagentHandback.
- Se o to-do list some no Sonnet 5.6 fora do Bedrock e do Claude Platform on AWS (l.14 só fala desses provedores).
- A deriva do caso (f) no notebook contra o verde da VPS.
- Nenhuma das curas de worktree, fundo, `/loop` e Remote Control foi reproduzida antes e depois.
