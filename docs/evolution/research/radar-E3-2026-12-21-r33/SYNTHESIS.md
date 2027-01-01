---
title: Radar E3 r33 — o delta do Claude Code de 2.1.352 para 2.1.353 contra o Onion
date: 2026-12-21
kg: docs/evolution/research/radar-E3-2026-12-21-r33/radar-E3-2026-12-21-r33.kg.yaml
run_id: "nenhum (sem Workflow: rodada conduzida por um agente de execução do core na worktree cc-r33; o juiz, subagente opus não-fork, é lançado pela sessão líder)"
tokens: null   # NÃO MEDIDO: os dois agentes rodaram como colegas de time em processo, e o transcript deles não ficou em subagents/ para somar o uso; o r32 somou pelo contador dos subagentes
agents: 2   # o agente de execução que conduziu e o juiz
duration_min: 56   # do esqueleto (11:29Z) à aplicação dos vereditos (12:25Z), antes do commit; 30 min foram espera do load-lease
review_after: 2027-01-20
type: research
mode: cc-update
---

# Radar E3 r33 — o delta do Claude Code de 2.1.352 para 2.1.353

Esta é a rodada 33 do radar do Claude Code, o eixo E3 do radar de mundo. Ela mede o que cada versão nova do Claude Code muda no Onion.

## O que mediu

**Versões.** A baseline estava na 2.1.352, a da rodada 32 (r32). O disco e o processo da sessão estão na 2.1.353. O delta tem 1 versão e 137 itens, copiados byte a byte em `data/2.1.353.txt`.

**Quem serve.** O host está na 2.1.353. O bridge segue no Agent SDK 0.3.323 (CLI 2.1.323). O medidor avisa: o CLI do SDK bridge está **25 versões publicadas atrás do host**. O revisor do CI usa a action v1.0.290 (CLI 2.1.332), e a atual medida é a v1.0.298. Isso é **lacuna de produção**: nada desta versão chega a quem serve pelo SDK nem ao revisor. O SDK atual é o 0.3.353 (`npm view`). O `currency-census.sh` declarou o registro npm inalcançável para o SDK (rc 1), e o `npm view` da mesma sessão respondeu. É regressão do medidor, não do mundo, e virou `Q_CURRENCY_CENSUS_DIZ_NPM_INALCANCAVEL_COM_O_NPM_RESPONDENDO_1221`.

**Guardas de deriva de binário** (só medem onde o Claude Code está instalado):

- `LC_ALL=C bash .claude/validation/lint-selftest.sh --families cited_directive`: **NÃO MEDIDO, rc 4.** O load-lease esperou 1800 s pela carga abaixo de 12 e estourou o teto com a carga em 29.67. O trabalho pesado não foi liberado e nenhum caso rodou.
- `--families channel_session`: **NÃO RODADA.** Com a carga em 30.74 depois do teto da primeira, ela esperaria o mesmo lease. Fica para quem rodar com a carga abaixo de 12. O lease não foi desligado, porque isso pede a palavra explícita do maestro.

O grafo tem 17 nós (teto 25): 2 do esqueleto, 12 da rodada, 2 das omissões do juiz e 1 pergunta sobre o defeito do `currency-census.sh`. O rascunho entregue ao juiz dizia 16 nós, e eram 14.

## O que toca a casa (medido no vivo)

- **O `.claude/settings.json` perde o poder de fixar `disableAllHooks` contra o usuário** (l.110). Isso vale também para `disableSkillShellExecution` e para `skipWebFetchPreflight: false`. A casa nunca fixou essas chaves. Por isso um `true` no settings do usuário já calava os 45 hooks do core (15 deles vetos com `onFailure=block`) antes da 2.1.353 e segue calando. A exposição é antiga, e o contrapeso perdido nunca foi usado. Os contrapesos que sobram vencem o usuário:
  - o `settings.local.json`, que existe no checkout do core e falta nas worktrees;
  - o `--settings`;
  - o `managed-settings.json`.

  O `ops/chat-runner.sh` não muda (l.656-659). Ação proposta: `Q_SENTINELA_DO_DISABLEALLHOOKS_NO_SETTINGS_DO_USUARIO_1221`, que escolhe entre o pin no managed-settings (ato do maestro), o pin no `settings.local.json` e uma sentinela de lint ou do pulso, nunca de hook.
- **Em auto mode, o modelo passa a ver as regras de deny** (l.99). São 98 no `.claude/settings.json`, cerca de 555 tokens por turno, e 3 `soft_deny` no settings do usuário. O auto mode já as aplicava; agora o modelo esbarra menos nelas. A cura da checagem no Opus 5 (l.33) só toca sessão que caia nesse degrau de fallback da lista de modelos admitidos na sessão (o eixo E6 do radar de mundo, a fronteira de modelos). A l.36 não toca, porque nenhum hook reescreve input. A taxa de negação não foi medida.
- **Subagente nascendo em pasta vazia quando a pasta de partida da sessão some** (l.15, regressão da 2.1.348). Na casa, isso toca a 2ª sessão aberta por `claude --worktree` (`ops/session-open.sh` l.246 e l.487) quando a worktree dela é removida com a sessão viva. Não toca o subagente isolado, que parte da pasta do pai. Hoje são 80 worktrees. A l.59 (Grep e Glob dizendo «No files found» com a pasta ausente) não tem versão de regressão. A guarda de vazio só vê o Bash. Sem ação.
- **O SubagentStop passa a poder barrar o handback do subagente** (l.38). A casa não tem nenhum SubagentStop, e o `baton-pulse.sh` (l.1385) já trata o `SubagentHandback` como fim do agente. É capacidade oferecida. Ação proposta: `Q_SUBAGENTSTOP_CONFERE_O_RELATORIO_DO_BRIEF_1221`.
- **Workflow retomado não re-executa agentes que terminaram fora de ordem** (l.93). Não foi medido se a sessão da VPS, que liga o Remote Control na partida, conta como sessão de Remote Control para o workflow seguir sozinho depois do restart. A doutrina de orquestração conta com o cache do resume (`onion-orchestration/SKILL.md` l.69 e l.320). O diário de 2026-07-24 mediu re-execução depois de morte de processo, e a nota não diz se cura esse caso. Ação proposta: `Q_RETESTE_DO_RESUME_DE_WORKFLOW_NA_2_1_353_1221`.
- **Curas que acertam o jeito da casa**, todas sem ação:
  - compactação ociosa com instruções grandes (l.41): o `CLAUDE.md` tem 26 KB;
  - MCP por HTTP (l.43-45): o projeto tem um servidor MCP por HTTP;
  - MCP por stdio (l.46-47): o core tem o `doorbell` no `.mcp.json` local (gitignored), que as worktrees não herdam;
  - times de agentes (l.84): `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` ligado;
  - Stop no Remote Control (l.48).
- **Sessões de fundo e o `claude agents`** (l.72 e l.24, omissões do juiz). A casa lê as sessões de fundo pelo `claude agents --json`: o pulso da batuta (`baton-pulse.sh` l.16 e l.1354), o abridor (`ops/session-open.sh` l.257) e o attach. O `/meta:restart` também move sessões ao fundo. Uma 2ª pergunta que sumia podia esconder uma espera do maestro, e a cura a devolve. Não foi medido se a cura muda o `--json` ou só a tela. Sem ação.
- **A sessão a2a-rt abre com `--tools ""`** (l.30, omissão do juiz). A sessão que recebe do A2A abre com `--tools ""` e só o MCP dela (`install-a2a-rt.sh` l.24). É a configuração em que a 2.1.353 cura chamadas inventadas. Não foi medido se a cura vale quando sobram tools de MCP, e nenhuma sessão a2a-rt estava viva. Sem ação.
- **Sem toque**, medido:
  - hooks `mcp_tool` (l.111): 0;
  - reescrita de input (l.36): 0;
  - Opus 4.1 (l.9): 0 referências;
  - `find -prune -delete` (l.17): 0;
  - memória de subagente com worktree (l.69): 0 agentes;
  - telemetria desligada e `x-api-key` (l.23, l.98): nenhuma das variáveis no env do processo;
  - `$.mcp.call` (l.12, l.86): 0 de uso real (4 linhas, todas em cópias dentro de `.claude/worktrees/agent-*`);
  - `plugin validate --strict` (l.52): o `plugin.json` montado não tem `commands`, `outputStyles` nem `workflows`;
  - `structured_output` (l.27): o `--json-schema` do revisor foi revertido por outra causa, e ele roda o CLI 2.1.332.

## Juiz

Juiz subagente opus, não-fork, effort high, com mandato de refutar, lançado pela sessão líder. Os 7 critérios foram pré-registrados (CU1 a CU7) antes dele. O `judge-verdict-check.sh` saiu com rc 0. Resultado: **8 SUSTENTA, 6 EXAGERA e 1 REPROVA**, com 0 superações achadas, então nenhum nó `C_SUPERACAO_20261221_*` foi criado.

- **REPROVA** `E_DISABLEALLHOOKS…`. A rodada leu a l.110 como exposição nova e disse que o projeto não podia reagir. A leitura certa: a casa nunca fixou a chave, a exposição já existia, e o `settings.local.json`, o `--settings` e o managed-settings seguem vencendo o usuário. O nó foi reescrito, e o impacto caiu para 1.
- **EXAGERA**, todos reescritos:
  - `Q_SENTINELA`: herdava a premissa reprovada e omitia os dois contrapesos;
  - `E_AUTO_MODE`: o sujeito é o modelo, não o auto mode, e o Opus 5 só vale no fallback;
  - `E_SUBAGENTE`: contou 82 linhas como 82 worktrees e chamou de «caso exato» um gatilho que não é o da nota;
  - `E_WORKFLOW`: afirmou o «can continue» como fato;
  - `E_CURAS`: pôs a l.70 (cura do sandbox, que a casa não usa) sob times, e disse que o repo não tinha `.mcp.json`;
  - a contagem: 16 nós declarados, eram 14.
- **Omissões** (l.72, l.30, l.46-47 e l.24): medidas no checkout do core. Duas viraram nós, e a l.46-47 entrou em `E_CURAS`.
- **SAC-628 e KG-107** (medidos pelo juiz): os títulos ainda têm alvos antigos (0.3.333 e 0.3.352) e sobem para 0.3.353 no selo.

**Classe do erro, para não repetir: medir configuração na worktree mente.** O `.claude/settings.local.json` e o `.mcp.json` são gitignored e só existem no checkout principal do core. A rodada mediu os dois na worktree `cc-r33` e concluiu «não existe». Isso derrubou um nó (REPROVA) e meio outro. Configuração local se mede no checkout principal, e o nó diz em qual checkout mediu.

**Aufhebung:** dois SUPERSEDES sobre a r32, que o juiz sustentou (CU4). O primeiro derruba as versões de quem serve, porque o host saiu da 2.1.352. O segundo derruba o alvo da subida do SDK, que passou de 0.3.352 para 0.3.353. Nenhum outro nó da r32 caiu: os Stop hooks seguem sem a cura e o cited-directive não foi re-medido.

## NÃO-VERIFICADOS

- As duas guardas de deriva de binário na 2.1.353 (cited_directive rc 4 por teto do load-lease, channel_session não rodada). Até rodarem, a deriva do binário 2.1.353 contra o parser de diretivas e o canal de sessão não está medida.
- l.3: skills de servidores MCP em GA. O core tem o `doorbell` (stdio, `.mcp.json` local) e um servidor por HTTP. Não medi se algum dos dois serve skills.
- l.4: `earlier_results` no `claude -p --output-format json`. Os 6 scripts da casa que citam `claude -p` não foram lidos um a um.
- l.23 e l.98 no bridge: o env do bridge (telemetria, `ANTHROPIC_AUTH_TOKEN`) não foi lido, e o bridge roda a 2.1.323 de qualquer modo.
- l.26 e l.48 no SDK: resultado vazio com modelo de fallback e Stop que não encerrava o Bash em sessão de SDK. Valem para o bridge só depois da subida.
- l.31: o «No» a uma chamada da fila contado como recusa de todas. Toca os vetos da casa em fila, e não foi medido.
- l.32: chamadas depois de um `sleep` curto rodando antes de a espera acabar. Pode tocar os scripts que esperam, e não foi medido.
- l.35, l.37, l.92 e l.115: prompts do auto mode. São de interface, sem medição.
- l.57: arquivos de login com `exec` deixando o Bash sem rodar. O `.bash_profile` da conta não foi lido.
- l.30, alcance: se a cura do `--tools ""` vale para a sessão a2a-rt, que ainda tem tools de MCP.
- l.72, alcance: se a cura muda o `claude agents --json` que o pulso lê ou só a tela.
- l.24: o drain do `/meta:restart` com terminal fechado durante a ida ao fundo não foi reproduzido.
- O pin de `disableAllHooks: false` no managed-settings: o efeito sobre o `--managed-settings` do chat-runner (l.659) não foi medido.
- l.93, primeira metade: se uma sessão da VPS com Remote Control na partida conta como «Remote Control session» para o workflow seguir sozinho.
- l.100: confirmação do login MCP com «No» selecionado. Pode tocar a primeira conexão de um servidor MCP novo.
- l.101: o diálogo de confiança da pasta, que passa a mostrar só a pasta. Toca a adoção (`/meta:adopt`) em repo novo, e não foi medido.
- l.105: o web fetch como uma só chamada, sem a linha do subagente `@web-fetch`.
- l.110, comportamento: a precedência foi lida do CHANGELOG, e a chave não foi posta numa sessão para ver os hooks calarem.
- l.114: a instalação nativa que não volta de versão quando o canal recua.
- O resto dos 137 itens não toca superfície do core e não foi medido: VS Code, web, Windows, desktop, Bedrock, Vertex, Foundry, runner self-hosted, Code Review, leitores de tela e interface do fullscreen.
