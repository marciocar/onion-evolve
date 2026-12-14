---
title: "Aparte do Maestro — protocolo de entrada lateral (side-channel)"
category: agentic-patterns/harness
tags:
  - steering
  - side-channel
  - out-of-band
  - hooks
  - human-in-the-loop
  - user-prompt-submit
status: reference
date: 2026-12-05
---

# Aparte do Maestro — protocolo de entrada lateral

> **Aparte** (teatro): a fala que o ator dirige à cena — ou à plateia — **sem parar a peça**. Aqui: o maestro
> injeta, no meio da sessão, um sinal lateral (dica, correção, lembrete, pergunta, +/− etapa, memória, pesquisa
> paralela) **sem descarrilhar a tarefa principal**, e o framework **roteia** cada intenção ao mecanismo certo.

## O que é (e o que NÃO é)

É um **DISPATCHER tipado**: um vocabulário fechado de marcadores que o maestro escreve **no início** da
mensagem (com uma exceção sem marcador, a pergunta da batuta: ver [abaixo](#a-pergunta-da-batuta-sem-marcador-sac-827-2026-12-05)); um hook (`UserPromptSubmit`) detecta o marcador e **injeta a rota canônica** como `additionalContext`.
Não é um armazém novo — **roteia para o diário, a memória, o `STATE.md`, a orquestração que já existem**.

**Não é um gate.** Injeta o *mapa* da rota, nunca bloqueia. Alinha com a doutrina do Onion de *recall
recognition-primed > bloqueio* ([onion-working-method](../../concepts/onion-working-method.md) §5): o maestro
não depende de "lembrar de reconhecer" — a **estrutura** (hook) faz a rota emergir no canal de maior absorção.

Três invariantes que o protocolo respeita:
- **Maestro é fonte confiável** (R15.2, [untrusted-content-provenance](../../../../.claude/commands/common/prompts/untrusted-content-provenance.md)): o aparte do maestro **não** é envelopado como untrusted — isso é só para conteúdo de terceiros.
- **Efeito irreversível cruza gate** (Ato 3 / W6 — ADR de work-models/topologias de sessão, `../../decisions/onion-adr-work-models-session-topologies-2026-07.md`, interno do core): `-etapa:` e `guarda-regra:` injetam **propor→confirmar**, não auto-executam.
- **Custo-zero quando vazio**: mensagem sem marcador não emite nada (não polui o contexto), salvo a pergunta da batuta, que roteia por desenho — mesma disciplina de motd dos hooks `session-beacon`/`co-evolution-inbox-check`.

## O vocabulário (conjunto FECHADO)

Marcador tipado **ancorado no início** da mensagem, case-insensitive, `:` canônico (a pergunta da batuta é a única rota sem marcador e fora do início). Sem match → **silêncio**
(falso-negativo é inócuo; nunca descarrilha).

| Marcador | Intenção | Gate |
|---|---|---|
| `dúvida:` | pergunta sem descarrilhar | — |
| `corrige:` | dica / correção / orientação | — |
| `reforço:` | **reforço de ordem ou diretriz** (aplicar já; durável vira memória de feedback) | — |
| `nota:` | pendência que vira **card** no task manager do dono | — (escrita externa reversível) |
| `guarda:` | memória **durável** (guardar/relembrar) | leve |
| `+etapa:` | adicionar etapa | leve (propor se muda escopo commitado) |
| `-etapa:` | remover/pular etapa | **propor→confirmar (W6)** |
| `paralelo:` | pesquisa/atividade em paralelo | — (I3 se escrever) |
| `tarefa:` | tarefa a executar **pela maquinaria do Onion** | — (Workflow só com opt-in) |
| `guarda-regra:` | instalar guardrail durável de comportamento | **propor→confirmar (Ato 3)** |

**Aliases naturais** (opcionais; o tipado é o canônico): `pergunta:`→`dúvida:` · `dica:`/`orienta:`→`corrige:` ·
`fyi:`/`avisa:` são **aviso só desta sessão** (`notes.md`, sem card; separados de `nota:` em 2026-11-20) · `lembre-se,`/`relembra:`→`guarda:` · `em paralelo,`/`enquanto isso,`/`pesquisa:`→`paralelo:` ·
`faça:`/`faca:`→`tarefa:` (`task:` ficou de fora: `Task:` em texto colado em inglês daria falso-positivo) · `dpuvida:`/`dívida:`→`dúvida:` (digitação medida). Os fluídos aceitam `,` além de `:`. `mandou bem,` saiu em
2026-11-20: era alias de elogio, e `reforço:` deixou de ser elogio.

## A tabela de roteamento

Cada marcador aponta o mecanismo **nativo do Claude Code** + o **mecanismo Onion** que já existe.

| Marcador | Nativo Claude Code | Onion (reusa) |
|---|---|---|
| `dúvida:` | **`/btw`** — pergunta lateral efêmera enquanto trabalha (vê o contexto, não entra no histórico); `f` forka p/ ter ferramentas | — |
| `corrige:` | **agora** → `Esc` (interrompe **mantendo** o trabalho) e reorienta · **depois** → `Enter` (ENFILEIRA; aplica na próxima fronteira de passo, custo-zero) | worklog: registrar a virada em `notes.md` |
| `reforço:` | auto-memory `type: feedback` (frase verbatim + data) | aplicar já ao que está em curso; não é diário |
| `nota:` | — | card via `tm.sh item.create` no dono certo, depois da busca nos cards e nos grafos que ele faz (`--related` ou `--no-match`) (core ou sessão dona), número confirmado ao maestro; sem provider ou sem `tm.sh`, `notes.md` declarado ([worklog-protocol](../../concepts/worklog-protocol.md)) |
| `guarda:` | **auto-memory** ("lembre que…" → grava em `~/.claude/projects/<proj>/memory/`); `/memory` p/ navegar | `/meta:diary` (aprendizado, com `conflict_class`+`review_after`); [session-memory-lifecycle](../../concepts/session-memory-lifecycle.md) |
| `+etapa:` | TodoWrite / plano | `STATE.md` bloco `NEXT` / `plan.md` |
| `-etapa:` | — | `STATE.md` `NEXT` (propor remoção) |
| `paralelo:` | **`Ctrl+B`** (background) · `/tasks` · subagentes bg | [`onion-orchestration`](../../../../.claude/skills/onion-orchestration/SKILL.md) + `Workflow` (fan-out) |
| `tarefa:` | Skill / slash command | o mapa intenção → peça do motor (`TASK_MAP`): só cita a peça cujo arquivo existe |
| `guarda-regra:` | `.claude/rules/*.md` (path-scoped) ou hook | diário (`decision`); **forcing-function, não prosa "never do X"** |

### A rota `tarefa:` (2026-11-20)

Nasceu de medição nos transcripts do core (19/10 a 20/11): de 1441 turnos de texto do maestro, **43** levaram a
sessão a chamar uma Skill; nos **232** apartes roteados, **3**. A maquinaria existe, mas a tarefa é feita à mão.
A rota `tarefa:` pede quatro coisas: (1) escolher a peça do inventário pela intenção (decisão → `/meta:decide`,
peça nova → `/meta:forge`, guarda → `/meta:forge-guard`, feature → `/engineer:plan`, objeto externo →
`/meta:dissect`, pesquisa → skill `onion-research`, plano longo → `/meta:drive`, dúvida de desenho contra o mercado
→ `/meta:peek`), e dizer qual peça faltou se nada encaixa; (2) declarar o custo estimado antes de rodar, com
Workflow só por opt-in; (3) dogfood, rodando o artefato, com o irreversível (merge, push na main, apagar) passando pela confirmação do maestro; (4) fechar com o comando rodado e a saída observada.

O mapa é **dado** (`TASK_MAP` no motor), não prosa: a rota impressa só cita a peça cujo arquivo existe na
instalação (o plugin e as portas não levam tudo), e `aside-router.sh task-map --check` reprova no core a linha
cujo comando sumiu. **Limite declarado:** o mapa resolve pelo caminho do core (`commands/<categoria>/<cmd>.md`); no
plugin os comandos vivem soltos como `/<plugin>:<cmd>`, então ali a rota não cita peça e manda conferir a lista
instalada em vez de afirmar que falta (resolver pelo `plugin-namespace-check.sh --map` fica para outro PR). A família `aside_router_task` do `lint-selftest.sh` cobre reconhecimento (com e sem acento,
maiúscula, `LC_ALL=C` e UTF-8, no meio da frase mudo), mapa, rota citada, derivação e hook, com um mutante por
contrato.

### A pergunta da batuta, sem marcador (SAC-827, 2026-12-05)

Exceção única à regra do marcador no início: a **pergunta de estado da batuta** («como está a batuta», «como esta a
batuta», «próximos passos e tempos», com ou sem acento, maiúscula, `?`) roteia em qualquer lugar de uma mensagem
curta (até 280 bytes) e injeta «invoque o Skill meta:baton antes de responder; relatório no formato fixo». Pedido do
maestro em 05/12: «quando eu pergunto como esta a batuta a chamada da batuta deve auto chamar». Linha de base medida
no transcrito de 04 e 05/12: **11 perguntas, 8 seguidas do Skill** (das 3 restantes, 2 respondidas de cabeça e 1
perdida no limite de uso). Fica **muda** em menção: depois de marcador de efeito (`reforço:`, `nota:`, `tarefa:`…), em
«quando eu pergunto como está a batuta…» (condicional com verbo de dizer), na frase entre aspas, em «batuta dourada», «solta a batuta», «passe a batuta» e em mensagem
longa. Depois de `dúvida:` ou `paralelo:` soma-se às outras rotas. Sem o `/meta:baton` na instalação, muda. Um filtro
sem fork (`batuta`/`tempos`) deixa o custo zero nas outras mensagens. Bancada: família `aside_router_baton`
(fixtures `pos-baton*`, `neg-baton*` e `mix-baton*`, hook ponta a ponta, derivação, dez mutantes).

### Revisão por medição (2026-11-20)

Transcripts do core de 19/10 a 20/11, decisão do maestro no mesmo dia:
- `reforço:` (80 usos) é **reforço de ordem**, não elogio ("ir até o final", "converse com o kg-ssot"). A rota
  antiga mandava ao `/meta:diary`, usado 0 vezes; a sessão gravava memória em 40. Agora a rota manda aplicar já e,
  se a diretriz é durável, gravar memória de feedback com a frase e a data.
- `nota:` (16 usos) é **pendência futura** ("precisamos de um manual…"), que o `notes.md` perdia. Agora vira card.
- **Prefixo composto** (2 usos: `paralelo: dúvida:`, `dúvida: reforço:`): até 3 marcadores seguidos emitem as
  rotas na ordem escrita, sem repetir, numa linha só (o fallback sem `jq` do hook não escapa quebra de linha).
  Depois de `dúvida:`, marcador de efeito (`nota:`, `±etapa:`, `guarda:`, `guarda-regra:`) é o assunto da
  pergunta e não encadeia (`dúvida: nota: vira card?` só responde).
- A rota de `nota:` cita os caminhos com `%q` e manda a frase do maestro por heredoc de delimitador citado:
  entre aspas duplas, crase e `$( )` da frase rodariam no shell.
- **Digitação**: `dpuvida:` 2 vezes (no ABNT2 o acento agudo fica ao lado do P) e `dívida:` 1 vez, querendo dúvida;
  `dívida:` como palavra própria, 0 vezes. Viraram alias.
- **Maiúscula com acento**: `grep -i` em `LC_ALL=C` não dobra multibyte; `DÚVIDA:`/`REFORÇO:` ficavam mudos. O Ú, o
  Í e o Ç vão explícitos na regex.
- Sem uso no período: `corrige:`, `guarda:`, `guarda-regra:`, `+etapa:`, `-etapa:`.

A família `aside_router_routes` do `lint-selftest.sh` cobre cada caso com um mutante que morre pelo contrato certo.

### A raia "agora vs depois" (o consenso *STEER, don't stop*)

Para `corrige:`, o maestro escolhe a raia — e é onde mora a confusão mais comum do Claude Code:
- **`Enter` = ENFILEIRA** (FIFO). A mensagem **não** interrompe; dispara no fim do turno. Use para "corrija no
  próximo passo" — custo-zero, o modelo incorpora na ação seguinte.
- **`Esc` = interrompe AGORA** mantendo o trabalho já feito. Use para "pare e reoriente já".
- **`Esc Esc`** (input vazio) = rewind/checkpoint (voltar atrás no que o agente fez).

O estado-da-arte (LangGraph, OpenAI Agents SDK, LangChain, Roo-Code) convergiu em: **input lateral é
enfileirado e injetado nos *step boundaries*, nunca no meio de uma computação**; `interrupt()`/aprovação só em
ações irreversíveis. É exatamente o que este protocolo codifica.

## Como funciona (mecânica)

1. Maestro escreve, ex.: `guarda: o dump fresco é _hostinger_202608030442`.
2. Hook `UserPromptSubmit` → `.claude/hooks/aside-router-hook.sh` (wrapper fino) extrai o `.prompt`.
3. Motor `.claude/validation/aside-router.sh detect` reconhece o marcador e imprime a **diretiva de rota**.
4. O wrapper injeta a diretiva como `additionalContext` (≤~150 tokens, 1 por prompt) + a cláusula anti-gate
   *"rota canônica sugerida; use julgamento se conflitar. Isto é recall, não regra."*
5. O modelo **executa** a rota (o gesto físico — apertar `Esc`, `Ctrl+B`, gravar memória — é do maestro+modelo;
   o hook só **notifica** a rota, nunca aperta teclas). Marcadores irreversíveis injetam propor→confirmar.

O hook **nunca** bloqueia (sem `exit 2`) e **nunca** falha a sessão (`exit 0` sempre). Determinístico, sem LLM.

## Testabilidade

Motor testável com fixtures em `.claude/validation/fixtures/aside/` (`pos-*` devem rotear; `neg-*` devem
ficar mudas: prosa casual, marcador sem `:`, palavra no meio, menção à batuta), registradas em `lint-selftest.sh`
(`run_aside_router_selftests`). As `mix-baton*` roteiam outra rota e nunca a batuta; quem as lê é
`run_aside_router_baton_selftests`. Rodar à mão:

```bash
echo '{"prompt":"dúvida: usa pull ou flat?"}' | bash .claude/hooks/aside-router-hook.sh
bash .claude/validation/aside-router.sh detect <<< 'paralelo: pesquisa X'
```

## Status e evolução

MVP: **KB (esta) + hook** (wrapper + motor + fixtures + wiring). Deliberadamente **fora** do MVP, por doutrina
(`gated-until-trigger`; [identity](../../meta/onion-framework-identity.md) §1.5 — "primeiro a casa, depois o
nome"): registro como invenção nomeada no KG de identidade, integração no `/warm-up`, comando `/meta:aside`,
recall global em `~/.claude/rules/`, e propagação aos adotantes — **só após dogfood real** do maestro.

## Ver também

- [claude-code-internals](claude-code-internals.md) — o modelo de hooks/memória/background do harness.
- [breadcrumb-patterns](../ai-strategies/breadcrumb-patterns.md) — os 3 gêneros de migalha (o `reforço:`/`guarda:` desembocam aqui).
- [session-memory-lifecycle](../../concepts/session-memory-lifecycle.md) — quando persistir vs descartar (o `guarda:` escolhe o tier).
- [onion-working-method](../../concepts/onion-working-method.md) §5 — a doutrina anti guarda-hard que molda o "recall, não gate".
