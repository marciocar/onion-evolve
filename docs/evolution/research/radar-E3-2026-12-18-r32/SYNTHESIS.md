---
title: Radar E3 r32 — o delta do Claude Code de 2.1.339 a 2.1.352 contra o Onion
date: 2026-12-18
kg: docs/evolution/research/radar-E3-2026-12-18-r32/radar-E3-2026-12-18-r32.kg.yaml
run_id: "nenhum (sem Workflow: rodada conduzida por um agente de execução do core no KG-105, juiz subagente opus não-fork)"
tokens: 451137   # juiz 283611 + Elenxo do PR 167526 (contador dos subagentes); o contexto do agente que conduziu não tem contador
agents: 2
duration_min: 50   # do esqueleto (11:59Z) ao 3º commit, antes do push e do PR; o juiz levou 15 e o Elenxo do PR 8
review_after: 2027-01-17
type: research
mode: cc-update
---

# Radar E3 r32 — o delta do Claude Code de 2.1.339 a 2.1.352

Esta é a rodada 32 do radar do Claude Code, o eixo E3 do radar de mundo. Ela mede o que cada versão nova do Claude Code muda no Onion.

## O que mediu

**Versões.** A baseline estava na 2.1.337, a da rodada 30 do radar do Claude Code (r30). O disco e o processo da sessão estão na 2.1.352. O delta tem 11 versões (2.1.339, .340, .341, .345 a .352) e 890 itens, copiados byte a byte em `data/`. O juiz conferiu as 11 cópias contra o CHANGELOG oficial, e o diff é vazio.

**Quem serve.** O host está na 2.1.352. O bridge e o `onion-brain-hub-app` estão no Agent SDK 0.3.323 (CLI 2.1.323), 24 versões publicadas atrás. O revisor do CI usa a action v1.0.290 (CLI 2.1.332), e a atual é a v1.0.298 (CLI 2.1.345). Isso é **lacuna de produção**: nada deste delta chega a quem serve pelo SDK. A subida é de outro repo e ato à parte. A do bridge segue na SAC-628 (a tarefa da subida do SDK da ponte, aberta, alvo antigo 0.3.333); a do hub e o pin do revisor estão no KG-107. A SAC-432 (a subida antiga do SDK e do pin) foi cancelada em 16/12. O comentário com o alvo novo na SAC-628 falhou no tm.sh com «Entity not found: Issue», embora o item.read dela funcione: NÃO FEITO, erro de ferramenta declarado.

**Nome da rodada.** O medidor propôs `r31`. Já existe uma r31 (`radar-E3-2026-12-07-r31`, só a 2.1.339, conduzida pela SAC-963, a tarefa da rodada 31), numa branch com 2 commits no origin e 36 locais sem push, sem PR. O medidor aceitou o `--write` em `r32`, e esta rodada usa esse nome para não haver dois r31. A r31 foi lida como insumo, e o que ela achou foi re-medido na main.

**Guardas de deriva de binário** (só medem onde o Claude Code está instalado):

- `LC_ALL=C bash .claude/validation/lint-selftest.sh --families cited_directive`: 9 de 9. O caso (f) diz que o binário 2.1.352 é só bytecode e que só as 3 regex foram conferidas, como substring.
- `--families channel_session`: 89 de 89.

O grafo tem 24 nós (teto 25).

## O que toca a casa (medido no vivo)

- **A guarda de modelo veta a troca automática da salvaguarda para a Fable 5.1** (2.1.345 l.6). A salvaguarda de criptoanálise leva a Fable 5.2 para a 5.1 e o Opus 5.5 para o Opus 5. O juiz rodou o hook real com um payload: Fable 5.2 para 5.1 sai 2, e Opus 5.5 para Opus 5 sai 0. Não foi medido se a troca da salvaguarda passa pelo PreModelSwitch. Ação: KG-108.
- **Dois Stop hooks seguem julgando o turno anterior** quando o turno termina sem texto (a classe que a 2.1.339 l.36 curou no campo nativo). `rule-title-in-prose.sh` e `stop-superacao-guard.sh` não têm `is_turn_start`. A cura já existe: SAC-987, na branch `fix/stop-hooks-textless-turn`, sem PR. O PR é de guarda e espera a palavra do maestro. A SAC-987 foi comentada.
- **O parser de diretivas não é medido por comportamento desde a 2.1.345.** A main curou o binário só-bytecode pelo SAC-1076: confere as regex como substring e faz uma sonda manual. A r31 trazia um oráculo de 151 diretivas e uma catraca por sha256 que reprova binário novo até o oráculo rodar. Isso não está na main e não viaja neste PR. A sonda deve rodar em sessão interativa, porque na 2.1.348 (l.77) o `claude -p` deixa as linhas `!` com argumento para o Claude. Ação: KG-109, relacionado a SAC-963.
- **O MEMORY.md deixou de ser instrução** (2.1.348 l.73). A 2.1.345 (l.62), por outro lado, volta a deixar o Claude agir sobre uma autorização lembrada. O índice do core tem 222 linhas e o harness já corta as 22 últimas. Isso confirma a doutrina «a memória é ponte, não destino». Ação: KG-110, para subir as memórias de regra a mecanismo e o índice voltar ao teto.
- **O `pgrep -f` do comando de topo não acha mais o próprio shell** (2.1.348 l.61; omissão do juiz, re-medida). Na 2.1.352, um marcador escrito só no comando dá 0 no topo, 1 dentro de `bash -c` com o `pgrep` antes de outro comando e 0 com o `pgrep` como último comando (o bash se troca por ele). O aviso `PGREP-QUE-SE-ENCONTRA` da guarda de vazio virou falso positivo no topo: disparou duas vezes nesta rodada. No shell aninhado que segue vivo depois do `pgrep` ele segue certo. Ação: KG-111, relacionado a SAC-1437 (a tarefa de vetar `pkill -f` e `killall` de padrão largo).
- **A 2.1.347 quebra o Bash somente leitura com `$` ou colchetes nos apps do Agent SDK** (l.67). No bridge, o convidado não tem Bash. O admin roda em `bypassPermissions`, lido pelo `/health` público. A conferência entra como condição da subida (KG-107).
- **Subagente de fundo:** a 2.1.341 (l.22), a 2.1.348 (l.18) e a 2.1.352 (l.41) curam formas de espera e de mensagem perdida. O reteste SAC-810 (a tarefa de retestar se o fim de Bash de fundo e de Monitor acorda o subagente) passa a mirar a 2.1.352. A SAC-810 foi comentada.
- **Worktree e commit lento:** as curas da 2.1.339 à 2.1.352 acertam o jeito da casa, que tem dezenas de worktrees (57 na medição) e um pre-commit que roda o lint inteiro. Não há ação.
- **Comando movido ao fundo** (2.1.349 l.58-59): o PostToolUse recebe saída vazia. A guarda de vazio só se confunde quando há `sleep` longo e descoberta (`ls`, `find`, `git ls-files`) no mesmo comando. Impacto 1, sem ação.
- **Sem toque:** o frontmatter de 64 KB (o maior da casa tem 1844 bytes), o `$N` de um dígito, `CLAUDE_ENV_FILE`, `CLAUDE_CONFIG_DIR` (não há instrução do usuário a perder), a dica de teclado em minúscula, os requisitos de partida no Linux, o `git status` que pergunta (bypass e allow), `context: fork`, e o id `claude-haiku-4-5`. Esse id é o sinal do medidor e aparece só numa correção do Foundry; a casa só o usa como exemplo e fixture.

## Juiz

Juiz subagente opus, não-fork, effort high, com mandato de refutar. Os 7 critérios foram pré-registrados (CU1 a CU7) e o `judge-verdict-check.sh` saiu com rc 0. Resultado: **14 SUSTENTA, 5 EXAGERA, 1 REPROVA**, com 3 superações em vereditos negativos, que viraram nós `C_SUPERACAO_20261218_*`.

- **REPROVA** `Q_CURAR_STOP_HOOKS…`: a rodada dizia que a pergunta da r31 ficou sem card, mas o card existe (SAC-987, com a cura na branch). O nó foi corrigido e não se criou card novo.
- **EXAGERA**, todos reescritos:
  - SDK: a SAC-432 está cancelada, e o hub é um 2º consumidor do SDK.
  - Sonda: não fixava o modo de execução.
  - Guarda de vazio: citava uma linha errada (l.318 em vez de l.382-386). O impacto caiu para 1, e a pergunta saiu do grafo.
  - Itens sem toque: dois «só» não reproduziam.
  - r31: o nó dizia que a branch não tinha upstream e contava o diff errado.
- **Transversal:** as perguntas diziam «Card criado» antes de o passo 8 acontecer. Agora citam os ids reais.

**Elenxo do PR** (refutador isolado, opus, sobre o HEAD 6eaba0b84): 8 achados reais, 1 bloqueava. O KG-107 duplicava a SAC-628, a subida viva do SDK do bridge, que a busca por «SDK» não acha. Corrigido: o bridge fica na SAC-628 e o KG-107 com o pin e o hub. Os outros 7 foram corrigidos no grafo e aqui: posição do `pgrep`, contagem das omissões, citação de linha deslocada pelo próprio PR, número de worktrees, custo escrito antes do fim, duas ressalvas do juiz e o rebase.

**Aufhebung:** três SUPERSEDES sobre a r30.

- Quem serve: o host saiu da 2.1.337.
- A pergunta da subida: alvos 0.3.352 e v1.0.298.
- O estado da deriva do cited-directive: desde a 2.1.339 o binário é só bytecode e o molde do caso (f) não roda nele (achado do juiz, CU4).

A pergunta do reteste do subagente de fundo da r30 segue aberta, com o alvo atualizado na SAC-810.

## NÃO-VERIFICADOS

Omissões do juiz que esta rodada não mediu:

- 2.1.348 l.77 e 2.1.346 l.57: linhas `!` no `claude -p` com argumento de várias palavras, e o `-p` saindo 1 quando a linha falha. Tocam a skill `onion-research` (`SKILL.md` l.23, com `$ARGUMENTS`) e a sonda do parser (esta, coberta no KG-109).
- 2.1.345 l.10: `model` e `context_window` na entrada dos hooks. É um caminho para medir a troca da salvaguarda sem o PreModelSwitch (citado no KG-108).
- 2.1.346 l.22, 2.1.347 l.34 e 2.1.348 l.39: o InstructionsLoaded passa a disparar para `AGENTS.md` de subpasta. O `instructions-loaded-log.sh` pode registrar mais linhas.
- 2.1.345 l.26: `$CLAUDE_PROJECT_DIR` errado nos hooks do projeto depois de `/cd`.
- 2.1.345 l.28 e l.29: worktree e subagente recusando laços e `source`; Bash de subagentes paralelos esperando quando o `git status` é lento.
- 2.1.352 l.28: transcrito crescendo gigabytes a cada compactação. Toca os leitores de transcrito dos hooks.
- 2.1.349 l.7: Bash acima de 10 mil caracteres barrado quando um heredoc de commit cita comando da deny (regressão da 2.1.347, curada).
- 2.1.339 l.17, 2.1.341 l.9 e 2.1.352 l.48: tarefa agendada que pulava execução depois de resume, e acordar agendado virando `/loop`. Toca o `/loop /meta:baton`.
- 2.1.347 l.44: colegas em painéis tmux saindo do time ao apertar `←` ou `/background`. Toca o time em painéis.
- O Remote Control: a VPS o liga por `remoteControlAtStartup: true` no settings do usuário. Se a pergunta da 2.1.339 (l.56) aparece mesmo assim numa sessão reaberta não foi medido. A r31 também não mediu.
- Os NÃO-VERIFICADOS da r31 (l.4-5, l.15, l.48, l.55 e l.60-61 da 2.1.339) seguem não verificados.
- O valor de `PERMISSION_MODE` no `.env` do bridge não foi lido. O modo do admin veio do `/health`.
- O resto dos 890 itens (VS Code, web, Windows, desktop, Bedrock, Vertex, Foundry, runner self-hosted, Claude Tag) não toca superfície do core e não foi medido.
