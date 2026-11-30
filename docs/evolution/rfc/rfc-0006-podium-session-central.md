---
title: 'RFC-0006 — Pódio: a central das sessões do maestro, pelo navegador'
status: protótipo aprovado em uso real (2026-11-30) — fases 0, 1, 10, 11 e 12 entregues; ver §16
drafted-in: onion-pessoal (cópia pessoal), para avaliação posterior com o core
scope: um repositório por vez; o MVP atende só o ~/granaai
relates-to: doutrina da batuta (baton-doctrine.md), /meta:baton, maestro-ask.sh, decide-panel
---

# RFC-0006 — Pódio: a central das sessões do maestro

> **Estado: PROTÓTIPO APROVADO EM USO REAL (2026-11-30).** O desenho abaixo foi escrito em
> 2026-11-26, antes do código; o que o uso confirmou, mudou ou deixou em aberto está no §16. "Pódio" é nome de trabalho
> (o lugar de onde o maestro rege); o nome definitivo está em aberto (§13).

## 1. Problema

O maestro trabalha com várias sessões do Claude Code em paralelo no mesmo repositório. Medido em
2026-11-26: **7 sessões vivas no `~/granaai`**, cada uma num terminal comum, nenhuma em tmux, todas
no mesmo checkout.

Três dores aparecem juntas:

1. **Não se sabe quem espera.** Uma sessão termina o turno ou pede permissão, e isso só é visto
   quando o maestro passa por aquela aba. Sessão parada esperando resposta é tempo perdido.
2. **Retomar custa contexto.** Ao voltar para uma sessão, o maestro precisa se lembrar do que ela
   estava fazendo, ou pedir para ela relembrar. Isso gasta tempo e tokens a cada troca.
3. **O terminal não é a melhor mesa.** Alternar entre muitas abas de terminal não escala, e o
   maestro quer trabalhar pelo navegador.

## 2. Objetivo

Uma página local, aberta no navegador do Windows, que seja **o lugar principal de trabalho com as
sessões**:

- uma **fila "esperando você"**, com as sessões que terminaram o turno ou pediram permissão,
  ordenada pelo tempo de espera;
- um **cartão de retomada** por sessão, para responder sem pedir que a sessão relembre;
- **responder e comandar** dali (texto livre, slash commands, aprovar ou negar permissão,
  interromper);
- **criar, nomear, reabrir e encerrar** sessões sem abrir terminal.

### Não-objetivos do MVP

- Vários repositórios numa central só. Cada repositório tem a sua instância; unificar é decisão
  futura (D3).
- Acesso pelo celular ou de fora da máquina.
- Resumo gerado por modelo (o cartão do MVP é determinístico; §7).
- Comando em lote (a mesma mensagem para várias sessões).
- Despachar trabalho entre sessões. Isso é o degrau 3 da batuta e continua fora.
- Substituir o Remote Control ou os apps da Anthropic. O Pódio existe para ser ajustado ao gosto do
  maestro, e não para competir com eles.

## 3. O que já existe e como o Pódio se encaixa

| Peça do Onion | O que faz hoje | Relação com o Pódio |
|---|---|---|
| `/meta:baton` + `baton-pulse.sh` | Mede as sessões vivas e as classifica (`ACTIVE`, `IDLE_WITH_QUEUE`, `PARKED`…), no terminal. | O pulso **mede**; o Pódio é onde o maestro **atende**. Na fase 3, a página pode mostrar a classe do pulso ao lado de cada sessão. |
| `session-beacon-hook.sh` | Farol de presença por sessão. | Continua igual. O Pódio não depende dele. |
| `maestro-ask.sh` | Registra a pergunta ao maestro com a sessão dona. | Fonte extra para a fila (fase 3): pergunta registrada vira item com prioridade. |
| `decide-panel` | Responde a rodada do `/meta:decide` por uma página com estado. | Precedente do padrão "a página devolve dados, e o que ela devolve é entrada não confiável". |
| Cláusula 9 da batuta | Sessão longa roda em tmux nomeado. | O Pódio **cumpre** a cláusula por construção: toda sessão que ele cria nasce em tmux. |

O Pódio não muda nenhuma dessas peças.

## 4. Decisões tomadas (2026-11-26)

| Id | Decisão | Porquê |
|---|---|---|
| D1 | **Roda local, no WSL.** Servidor em `127.0.0.1`, aberto pelo navegador do Windows. | É onde as sessões vivem. Acesso externo vem depois, se vier. |
| D2 | **Pedidos de permissão entram na fila**, não só os fins de turno. | Permissão parada trava a sessão do mesmo jeito que pergunta sem resposta. |
| D3 | **Uma instância por repositório.** O MVP atende só o `~/granaai`. | Centralizar repos diferentes fica para depois, decidido com uso real. |
| D4 | **O código nasce no `~/onion-pessoal`** e é instalado como extensão local no `.claude/` do granaai (que não é versionado). Depois de pronto, é mostrado ao Marcio para decidir se entra no core. | Ajustes pessoais vão para o repo pessoal; a peça precisa estar isolada para ser avaliada. |
| D5 | **Canal de entrada: ponte tmux, com as sessões criadas pela própria central.** As sessões rodam o Claude Code de verdade num tmux sem janela; a página fala com elas por `tmux send-keys`. | Preserva tudo que o Onion do granaai usa (hooks, skills, `/engineer:*`, o bloco ClickUp) sem revalidar nada. O maestro não precisa de terminal aberto. O `tmux attach` fica como alçapão. |
| D6 | **O desenho deixa a porta aberta para o Agent SDK** (a central hospedando as sessões). | Fila, cartão e página são os mesmos nos dois caminhos; só o canal de entrada muda (§6.4). |

Alternativa descartada para o MVP: **a central hospeda as sessões pelo Agent SDK.** Ela é mais
poderosa (streaming nativo, permissão por callback), mas exige provar que slash commands, skills e
hooks do Onion se comportam igual fora da CLI, e é um build bem maior. Fica como evolução (§11, fase 4).

## 5. Arquitetura

```
 navegador (Windows)                      WSL
 ┌───────────────┐   HTTP + SSE    ┌──────────────────────────────┐
 │  página       │ ◀────────────▶ │  podium server (127.0.0.1)   │
 │  fila/cartão/ │                 │   - estado (SQLite)          │
 │  resposta     │                 │   - leitor de transcript     │
 └───────────────┘                 │   - runner tmux              │
                                   └───────▲───────────┬──────────┘
                    eventos (POST local)   │           │ tmux new / send-keys / kill
                                           │           ▼
                          ┌────────────────┴──┐   ┌────────────────────────┐
                          │ hooks do Pódio    │◀──│ claude (no tmux sem    │
                          │ (no settings do   │   │ janela, 1 por sessão)  │
                          │  granaai)         │   └────────────────────────┘
                          └───────────────────┘
```

### 5.1 Componentes

1. **Hooks coletores** (no `settings.local.json` do granaai, ao lado dos 22 que já existem):
   - `SessionStart` / `SessionEnd`: ciclo de vida;
   - `UserPromptSubmit`: a sessão saiu da fila (o maestro respondeu, por qualquer caminho);
   - `PreToolUse`: a sessão está trabalhando (com tratamento especial para `AskUserQuestion`, §6.3);
   - `Stop`: fim de turno, e a sessão entra na fila;
   - `Notification`: aviso de ociosidade ou de permissão;
   - `PermissionRequest`: pedido de permissão, que pode esperar a decisão vinda da página (§6.2).

   Regra de ouro: **todo hook é fail-open.** Se o servidor estiver fora, o hook grava o evento num
   spool local e sai com 0 em milissegundos; a sessão nunca trava por causa do Pódio. A única espera
   permitida é a do `PermissionRequest`, e ela tem teto (§6.2). *(Atualizado em 2026-11-30: fail-open vale
   para ERRO do Pódio. O hook também nega de propósito, no PreToolUse: o veto da Mestra (§15, falha fechado)
   e a guarda do código do Pódio em toda sessão (§16).)*
2. **Servidor.** Um processo local que guarda o estado, lê os transcripts, serve a página e envia as
   atualizações por SSE (Server-Sent Events).
3. **Runner tmux.** Cria sessões (`tmux new -d -s podium-granaai-<nome> -c ~/granaai claude`),
   envia texto, envia Esc, reabre por `--resume` e encerra.
4. **Página.** Um único HTML com JavaScript puro, sem build, servido pelo próprio servidor.

### 5.2 Como o hook sabe a qual tmux pertence

O runner cria cada sessão com a variável `PODIUM_SLOT=<nome>` no ambiente. O processo `claude`
herda essa variável, e os hooks também. O primeiro evento liga `session_id ↔ slot` sem adivinhação.
Uma sessão aberta à mão num terminal (sem `PODIUM_SLOT`) aparece na página como **somente leitura**:
dá para ver e acompanhar, mas não para responder.

### 5.3 Pilha (proposta, aberta em §13)

- **Python 3.12 só com a biblioteca padrão**: `http.server` com threads, `sqlite3`, `json`. Zero
  dependências, nada para instalar, e o mesmo Python que os hooks do Onion já usam.
- Hooks em Python (o `jq` não está instalado, e os hooks precisam ler JSON da entrada).
- Página em HTML + JS puro.

## 6. Fluxos

### 6.1 Fim de turno

1. A sessão termina o turno e o hook `Stop` envia `{session_id, slot, transcript_path, cwd, ts}`.
2. O servidor marca a sessão como `waiting_reply`, monta o cartão de retomada (§7) e a coloca na fila.
3. O maestro abre o cartão, escreve a resposta e envia.
4. O runner **digita** o texto no painel tmux (`send-keys -l` por linha, quebra por `M-Enter`) e manda
   Enter. *(A colagem por `paste-buffer`, do desenho original, caiu no spike: §10.1, H3.)*
5. O hook `UserPromptSubmit` confirma, e a sessão sai da fila. **A saída da fila é pela confirmação
   do hook, não pelo envio**: se a colagem falhar, a sessão continua na fila.

### 6.2 Pedido de permissão

1. O hook `PermissionRequest` envia o pedido (ferramenta, comando, arquivo) e **espera** a decisão
   do servidor, com teto (proposta: 10 min).
2. A página mostra o pedido com **Aprovar**, **Negar** e **Negar com instrução**.
3. A decisão volta ao hook, que responde ao Claude Code com allow ou deny.
4. Se o teto vencer ou o servidor estiver fora, o hook não decide, e o pedido cai no menu normal do
   Claude Code dentro do tmux. A página então mostra "permissão pendente no terminal", com o botão
   de abrir o alçapão.

> A existência, o formato e o comportamento de espera do `PermissionRequest` na versão 2.1.332
> **não estão medidos**. É a hipótese H1 do spike.

### 6.3 Pergunta com opções (`AskUserQuestion`)

O Claude Code desenha um menu. O `PreToolUse` com matcher `AskUserQuestion` dá à página as perguntas
e as opções; a página mostra botões, e o runner envia as teclas que escolhem a opção. Se o spike
mostrar que as teclas não são confiáveis, o MVP mostra a pergunta e manda o maestro ao alçapão (H2).

### 6.4 Comandar, interromper, criar e reabrir

- **Comandar:** slash commands são texto, e vão pelo mesmo caminho da resposta.
- **Interromper:** `send-keys Escape`.
- **Criar:** nome + prompt inicial opcional. O runner cria o tmux, e o prompt vai depois do
  `SessionStart`.
- **Reabrir:** a sessão encerrada fica na lista com **Reabrir**, que executa `claude --resume <id>`
  num novo tmux com o mesmo slot.
- **Encerrar:** `/exit` pelo canal normal; `kill-session` só como último recurso, com confirmação.

Na troca futura para o Agent SDK (D6), só esta seção e o runner mudam.

## 7. Cartão de retomada

O objetivo do cartão é **responder sem perguntar à sessão o que ela estava fazendo.** No MVP ele é
determinístico, montado do transcript `.jsonl` e do git:

| Campo | Fonte |
|---|---|
| **Pedido original**: a primeira mensagem do maestro na sessão | transcript |
| **Seu último pedido** | transcript |
| **Última resposta da sessão** (inteira, renderizada em Markdown) | transcript |
| **Lista de tarefas** atual (TodoWrite/Task), com o que está feito | transcript |
| **O que ela fez neste turno**: ferramentas usadas, arquivos lidos e editados, comandos rodados | transcript |
| **Branch e diff resumido** | git, no cwd da sessão |
| **Esperando desde** | evento `Stop` / `PermissionRequest` |
| **Tipo de espera**: resposta, permissão ou pergunta com opções | evento |

Fase 2: um **resumo de 3 linhas** (objetivo, o que foi feito, o que precisa de você), gerado por um
modelo barato no `Stop`, só quando o turno passou de um tamanho mínimo. Fica opcional e com o custo
visível na página.

## 8. A página (esboço)

```
┌─ Pódio · granaai ─────────────────────────────────────── [+ nova sessão] ┐
│ ESPERANDO VOCÊ (3)          │  backend-auth · espera resposta há 12 min  │
│ ● backend-auth    12m  resp │  ─────────────────────────────────────────  │
│ ● clickup-sync     4m  perm │  Pedido original: migrar auth para JWT…    │
│ ● infra-docker     1m  perg │  Seu último pedido: "pode seguir com o…"   │
│                             │  Tarefas: ✅ modelo  ✅ rotas  ⬜ testes    │
│ TRABALHANDO (2)             │  Neste turno: editou 4 arquivos, rodou     │
│ ◌ relatorios               │  jest (2 falhas)…                           │
│ ◌ onboarding-ui            │  Última resposta: (markdown completo)       │
│                             │  ─────────────────────────────────────────  │
│ ENCERRADAS (1)              │  ┌────────────────────────────────────────┐ │
│ ○ hotfix-pix   [reabrir]    │  │ sua resposta…                          │ │
│                             │  └────────────────────────────────────────┘ │
│                             │  [Enviar ⌘↵] [Interromper] [Abrir no tmux]  │
└─────────────────────────────┴─────────────────────────────────────────────┘
```

- Atalhos de teclado para pular para a próxima da fila e enviar.
- Notificação do navegador quando uma sessão entra na fila (opt-in).
- A coluna da esquerda é a fila; a da direita é o cartão da sessão selecionada.

## 9. Segurança

O servidor escreve dentro de sessões com acesso total ao repositório, então ele próprio é uma
superfície de ataque:

- **Só `127.0.0.1`.** Nunca `0.0.0.0`.
- **Token de sessão + conferência de `Origin`** em toda escrita. Sem isso, qualquer site aberto no
  navegador poderia fazer um POST para o `localhost` e digitar numa sessão (CSRF).
- **O transcript é dado não confiável** (R15.2): conteúdo de PR, de task e de página da web passa
  por ele. A página escapa tudo o que renderiza, e o Markdown passa por um renderizador sem HTML cru.
- **O texto do maestro vai para o prompt do Claude, nunca para um shell.** O runner chama o `tmux`
  com lista de argumentos, sem interpolar texto em comando.
- **Segredos:** *(pendente, não construído)* o desenho previa que o cartão não mostrasse o conteúdo de
  arquivos `.env` lidos, pela lista do `pretooluse-env-guard.sh`. Hoje o spool guarda o começo das saídas de
  ferramenta como vieram, só no disco do maestro e fora do git.

## 10. Spike (antes de qualquer código de produto)

Cada hipótese tem o critério de morte escrito antes da amostra.

| Id | Hipótese | Como medir | Morre se… | Plano B |
|---|---|---|---|---|
| H1 | O hook `PermissionRequest` existe na 2.1.332, recebe o pedido completo e pode segurar a decisão por minutos. | Hook de teste que grava a entrada e dorme 60 s antes de responder allow. | O hook não existe, não pode responder allow/deny, ou o Claude Code ignora a espera. | Permissão vai para a fila como "pendente", e a aprovação é por `send-keys` no menu (H2), ou pelo alçapão. |
| H2 | Menus da interface (permissão e `AskUserQuestion`) podem ser respondidos por `send-keys` de forma confiável. | 10 rodadas de cada menu, conferindo a opção escolhida no transcript. | Qualquer rodada escolhe a opção errada. | A página mostra o menu e manda ao alçapão. |
| H3 | Texto multilinha colado por `paste-buffer` chega ao prompt inteiro e só é enviado no Enter final. | Colar um texto de 30 linhas com blocos de código. | Envio parcial, ou quebra de linha virando envio. | Trocar quebras por `\` + Enter, ou limitar a uma linha no MVP. |
| H4 | O WSL mantém as sessões tmux vivas sem nenhuma janela aberta (o systemd está ativo, mas nada foi medido). | Criar 2 sessões, fechar todas as janelas do WSL, voltar após 30 min. | As sessões morrem. | Manter o servidor como serviço do systemd de usuário com `loginctl enable-linger`, ou ajustar o `.wslconfig`. |
| H5 | O transcript `.jsonl` da 2.1.332 traz o que o cartão precisa (§7). | Ler o transcript de uma sessão real do granaai e montar o cartão à mão. | Falta o pedido, a resposta ou a lista de tarefas. | Complementar com dados dos próprios hooks. |
| H6 | Os hooks do Pódio convivem com os 22 do granaai sem atrasar a sessão. | Medir a latência do `UserPromptSubmit` com e sem os hooks do Pódio. | Mais de 100 ms a mais por evento. | Hook mínimo que só grava no spool; o servidor lê o spool. |

Tempo-caixa: 1 dia. O resultado volta para este RFC como evidência, e as decisões são ajustadas.

### 10.1 Resultado do spike (2026-11-26, Claude Code 2.1.332, sessões de laboratório em Haiku)

Duas hipóteses entraram durante o desenho: **H7** (o navegador do Windows alcança o servidor do WSL
ligado a `127.0.0.1`) e **H5b** (o recap nativo `away_summary` é gerado numa sessão em tmux
desanexado).

| Id | Veredito | Evidência e consequência |
|---|---|---|
| H7 | ✅ passou | `curl.exe` do Windows leu o servidor por `localhost` e por `127.0.0.1`. Não é preciso expor porta. |
| H3 | ⚠️ passou **mudando o método** | A colagem (`paste-buffer -p`) chegou inteira, mas embrulhada em `<pasted_content>`, a marca que a sessão trata como material de terceiros: a resposta do maestro chegaria rebaixada. **Digitar** (`send-keys -l` por linha, quebra por `M-Enter`, `Enter` no fim) chegou **idêntico** (30 linhas, acentos, crases, `$`, aspas) em 1 s. Esse é o método. |
| H1 | ✅ passou | O `PermissionRequest` recebe `tool_name`, `tool_input` e `permission_suggestions`. O hook pode segurar o pedido e devolver `{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}` (ou `deny` com `message`). **O menu do terminal aparece em paralelo**, e vale quem responder primeiro: o fallback é natural, sem esperar teto. Após um `deny` com instrução, o modelo tentou o mesmo comando de novo; por isso **"negar com instrução" também interrompe** (Esc). |
| H2 | ✅ passou | Teclas respondem aos menus: confiar na pasta (`Down` + `Enter`), permissão (`1`) e `AskUserQuestion` (`2` escolheu a 2ª opção). O `AskUserQuestion` **também passa pelo `PermissionRequest`**, com perguntas e opções completas, e o `PostToolUse` traz a resposta escolhida (confirmação de entrega). |
| H5 | ✅ passou | No transcript real de 170 MB, o cartão saiu em 0,1 s (cauda de 8 MB + cabeça): título, recap, primeiro e último pedido, última resposta, PR, modo e worklogs tocados. O recap anterior ao último pedido foi detectado como vencido. Além disso, o `Stop` já traz `last_assistant_message` e `background_tasks`. |
| H5b | ⚠️ passou **com foco simulado** | Em tmux desanexado, **nenhum recap em 15 min**. Depois de enviar ao painel a sequência de foco perdido (`ESC [ O`), o recap veio em ~3 min. O runner envia essa sequência depois de cada `Stop`. É comportamento não documentado: se mudar, o cartão cai para a última resposta. O sufixo varia ("disable recaps" / "turn off recaps"). |
| H6 | ✅ passou | Hook em Python com append: mediana de 25 ms (meta: < 100 ms). |
| H4 | ❌ reprovou | Batimento a cada 30 s num arquivo da home. A última linha (2026-11-26 18:31:08) ainda mostra as 8 sessões do maestro abertas; nenhuma linha posterior. O maestro só fechou o terminal. **O WSL desliga em menos de 30 s depois da última janela, levando o tmux junto.** Plano B: H4b. |
| H4b | ✅ passou (2026-11-27) | Um `wsl.exe --exec /bin/sleep infinity` aberto pelo Windows com `Start-Process -WindowStyle Hidden` manteve o WSL vivo: de 08:47 a 09:08 o batimento mostrou **zero** sessões do maestro, a sessão de teste viva e o mesmo boot. **Decisão de desenho (D10):** o Pódio sobe por um atalho do Windows que abre o WSL sem janela e roda o servidor; esse processo é o que segura o WSL, e as sessões no tmux sobrevivem sem terminal aberto. |

Outros fatos medidos: o `PODIUM_SLOT` passado por `tmux new -e` chega aos hooks (vínculo sessão↔tmux
confirmado); o `Notification` traz `notification_type` (`permission_prompt`, `idle_prompt`), e o
`idle_prompt` chega ~27 s depois do fim do turno; uma pasta nova com hooks pede confirmação de
confiança na 1ª abertura (no granaai, já confiado, isso não ocorre).

## 11. Fases

| Fase | Entrega | Pronto quando |
|---|---|---|
| 0 | Spike (§10) | As seis hipóteses têm veredito registrado aqui. |
| 1 | MVP: fila, cartão determinístico, resposta em texto, interromper, criar, reabrir e encerrar; permissão pela página se H1 passar. | O maestro passa um dia inteiro no granaai sem abrir terminal. |
| 2 | Resumo de 3 linhas por modelo, notificações do navegador, atalhos de teclado. | O maestro responde sem ler a última resposta inteira na maioria das vezes. |
| 3 | Integração com a batuta: classe do pulso, perguntas do `maestro-ask.sh` na fila. | A fila do Pódio e o `/meta:baton` contam a mesma história. |
| 4 | Decisões abertas: vários repositórios, celular, Agent SDK como canal. | Decidido com uso real das fases 1 a 3. |

## 12. Instalação no granaai

- O código fica em `~/onion-pessoal/.claude/utils/podium/` (local exato a confirmar).
- A instalação no granaai é um link ou cópia para `~/granaai/.claude/utils/podium/`, mais os hooks
  no **`settings.local.json`**, para não tocar no `settings.json` que vem do Onion e é atualizado pelo
  3-way.
- O estado mora em `~/granaai/.claude/podium/` (SQLite, spool e logs), fora de qualquer commit.
- As 7 sessões que já estão vivas não migram sozinhas. Cada uma pode ser reaberta pela página com
  `--resume`, quando o maestro quiser.

## 13. Questões abertas

1. **Nome.** "Pódio" é provisório.
2. ~~**Pilha.**~~ Fechada em 2026-11-26 (D7).
3. **Porta.** Porta fixa por repositório (proposta) ou escolhida na subida? O início foi fechado (D8).
4. **Teto da espera de permissão** (padrão em uso: 10 min, a recalibrar com o uso).
5. **Cartão para sessões abertas fora do Pódio.** Padrão em uso: somente leitura.
6. ~~**Sessões do mesmo checkout.**~~ Fechada em 2026-11-26 (D9).

Decisões do start (2026-11-26), em sequência às do §4:

| Id | Decisão |
|---|---|
| D7 | Pilha: **Python 3.12 só com a biblioteca padrão** (`http.server`, `sqlite3`, `json`) para servidor e hooks; página em HTML + JS puro, sem build. |
| D8 | No MVP, o servidor sobe por **comando manual**, num tmux próprio. O serviço systemd de usuário fica para depois de o H4 provar que o WSL segura as sessões sem janela. |
| D10 | (2026-11-27, pelo resultado de H4/H4b; supera a parte "num tmux próprio" do D8) O servidor sobe por um **atalho do Windows** que roda `wsl.exe` sem janela (`Start-Process -WindowStyle Hidden`), e esse processo mantém o WSL vivo. Rodar o servidor num tmux não basta: o WSL desliga em segundos quando a última janela fecha. A subida continua manual (o maestro clica no atalho); iniciar no login do Windows fica para depois. |
| D9 | **"Criar em worktree" entra no MVP** como opção na criação de sessão, na convenção do granaai: worktree irmã por `git worktree add ~/granaai-<slug>`, sessão aberta em `~/granaai` com `--add-dir`. O `claude --worktree` foi descartado: o `.claude/` do granaai não é versionado, e a sessão nasceria sem o Onion e sem os hooks do Pódio. |

## 14. Riscos

- **Mudança de versão do Claude Code.** O formato do transcript, os hooks e os menus mudam entre
  versões. Mitigação: o leitor de transcript é tolerante a campos novos, e o `/meta:cc-update` passa
  a reler este RFC.
- **`send-keys` em sessão ocupada.** Texto enviado enquanto a sessão trabalha entra na fila de
  entrada do Claude Code. *(Superado no uso: o envio durante o trabalho é aceito e entregue no meio do
  turno; a confirmação vem da caixa de entrada vazia, porque nesse caso o Claude Code não dispara hook.)*
- **Falsa sensação de controle.** Uma sessão aberta fora do Pódio não pode ser respondida por ele, e
  isso precisa estar evidente na página, não escondido.

## 15. A Mestra: a sessão que orquestra as outras (2026-11-27)

O pedido original do maestro era uma central que **orquestrasse** as sessões, não só as mostrasse.
O Pódio entregou a visão (fila, cartão, resposta pela página). A Mestra é a parte que falta: uma
sessão do Claude Code cujo trabalho é cuidar das outras. O desenho saiu de seis rodadas de perguntas
com o maestro; cada decisão abaixo é dele.

### 15.1 Decisões

| Id | Decisão | Porquê |
|---|---|---|
| D11 | **A Mestra é uma sessão do Claude Code aberta pelo Pódio**, com o mesmo modelo das outras e o papel no prompt de sistema (`--append-system-prompt-file`, repassado a cada reabertura). | O papel sobrevive à compactação; julgar rotina e montar lote é onde um julgamento ruim custa mais. |
| D12 | **Ela é a tela inicial do Pódio**: resumo, "Precisam de você" com as opções da sessão e a recomendação dela, "Resolvi sozinha (N)" e o botão de pausa. As sessões ficam a um clique. | O maestro fala com uma só e decide ali mesmo. |
| D13 | **Gerente da rotina.** Sozinha: mandar seguir o plano aprovado, pedir checagens (testes, tsc, lint, pre-pr, validate-task), abrir PR, lembrar padrões da casa. Com recomendação ao maestro: produto, escolha entre caminhos, merge, deploy, produção, permissões. | Economiza o tempo do maestro sem tirar dele o que tem risco. |
| D14 | **Ela filtra os avisos.** Quando uma sessão para, a Mestra olha primeiro; o maestro só é avisado do que ela escala. Se ela estiver pausada, caída ou parada por alguns minutos, os avisos voltam direto ao maestro. | Menos interrupção, sem sessão esquecida por falha dela. |
| D15 | **As regras dela valem no servidor, não na palavra dela.** Toda mensagem sai assinada "[Mestra]"; ela nunca aprova permissão, nunca encerra nem interrompe; 15 min longe de sessão em que o maestro mexeu; insistência (mesma pergunta 2 vezes sem progresso, ou 8 mensagens por hora para a mesma sessão) devolve a sessão ao maestro até ele responder; pausa a qualquer momento. | Mecanismo, não memória (doutrina da batuta). A assinatura impede que uma frase dela seja lida como ordem do maestro. |
| D16 | **Esteira de merge por lote aprovado.** Ela monta o lote (PRs prontos, ordem, base, commit exato, checks verdes); o maestro aprova uma vez; o **Pódio** faz cada merge preso ao commit aprovado (`--match-head-commit`), a sessão acompanha a pipeline e faz as finalizações (task, aviso a quem pediu, limpeza da worktree e da branch, `/meta:diary`, encerrar a sessão), e a Mestra puxa o próximo. Qualquer falha (pipeline, conflito, check vermelho) para a esteira inteira e chama o maestro. Commit mudado depois da aprovação também para a esteira (o PR volta para o maestro aprovar de novo). | Merge no master é deploy em produção. A guarda de merge do granaai continua vetando merge digitado por sessão; o merge sai de um ato aprovado pelo maestro, não de um caminho por fora da guarda. |
| D17 | **Trabalho novo por proposta**: ela sugere tasks do ClickUp (atribuídas ao maestro, em "to do") e a ordem; aprovada, abre a sessão com o `/engineer:start`. | O maestro segue dono da prioridade. |
| D18 | **Uma Mestra por dia, com passagem.** Fecha o dia às 20h com a nota de passagem; a do dia seguinte começa por ela e dá o "bom dia" na primeira abertura. | Contexto sempre leve, e a nota vira histórico. |
| D19 | **Carga pela saúde da máquina**: com a máquina apertada, ela segura o próximo passo pesado de uma sessão até aliviar. | O travamento do WSL de 2026-11-27 veio de quatro suítes de teste ao mesmo tempo. |

### 15.2 Fases

| Fase | Entrega | Pronto quando |
|---|---|---|
| 10 | Mestra básica: `podium ctl`, a sessão e o papel, acordar e filtrar avisos, tela inicial e registro. | O maestro passa uma manhã falando só com a Mestra, e ela resolve sozinha a rotina sem pisar no que é dele. |
| 11 | Esteira de merge. | Um lote aprovado entra em produção do começo ao fim sem o maestro tocar em nada, e uma falha para a esteira. |
| 12 | Propostas do ClickUp, bom dia, fechamento às 20h, carga pela saúde da máquina. | Um dia começa e termina pela Mestra. |

### 15.3 Aprendizado da Mestra (2026-11-28)

Pedido do maestro: "precisamos de uma estratégia de aprendizado para a Mestra ir melhorando conforme as
decisões que tomaremos no dia a dia". Decisões dele, numa rodada de perguntas:

| Id | Decisão | Porquê |
|---|---|---|
| D20 | **Livro de decisões gravado pelo Pódio**: cada escalada (recomendação dela × escolha do maestro, tempo de resposta), cada correção do maestro dirigida a ela, a rotina que ela resolveu, recusas, laços e eventos da esteira. | O sinal de aprendizado já existe e se perdia na conversa; quem grava é o mecanismo, não a memória dela. |
| D21 | **Fechamento às 20h com lições propostas**: a Mestra lê o livro do dia, escreve a nota de passagem e propõe poucas lições curtas com evidência. **O maestro aprova, edita ou descarta cada uma**; só as aprovadas mudam o comportamento dela. | Evita que um caso isolado vire regra. |
| D22 | **Caderno local + diário do Onion**: as lições aprovadas entram no papel da Mestra ("Caderno"); as que valem além do repositório também viram entrada do `/meta:diary`. Lição pode ser aposentada. | Regra do granaai fica no granaai; o que serve à orquestração em geral volta para o Onion. |
| D23 | **Painel "como ela vem indo"**: acerto das recomendações (total e por tipo), rotina perdida, tempo poupado (estimado, com a base do cálculo à mostra), tempo de resposta do maestro, recusas e laços, esteira (entregues e paradas), lições aprovadas × descartadas. | O maestro vê se o aprendizado está funcionando. |

## 16. Veredito do protótipo (2026-11-30)

Construído em `.claude/utils/podium/` (branch `feature/podium-session-central`, 241 testes de unidade e 38
checagens do autoteste no navegador) e usado num repositório adotante de
2026-11-27 a 2026-11-30, com 9 a 10 sessões vivas.

| Fase | Pronto quando | Veredito |
|---|---|---|
| 0 | As seis hipóteses têm veredito. | **Passou** (§10.1). |
| 1 | O maestro passa um dia inteiro sem abrir terminal. | **Passou, com ressalva.** O registro de 27/11 19:43 a 30/11 tem 53 respostas do maestro pela página e 4 pelo terminal; cada ida ao terminal virou correção no mesmo dia (Enter virando quebra de linha, aviso falso de "não confirmou", opção cortada). |
| 2 | Responde sem ler a resposta inteira. | **Parcial, por outro caminho.** Atalhos e notificações entraram; o resumo de 3 linhas por modelo virou o pedido "Mestra: resumir" do cartão. |
| 3 | Fila do Pódio e `/meta:baton` contam a mesma história. | **Não feita.** A Mestra ocupou esse lugar; a integração com a batuta fica para o core. |
| 10 | Uma manhã falando só com a Mestra. | **Passou.** 19 mensagens de rotina dela, 7 escaladas aceitas e 3 recusadas pelo servidor sem insistência; as 2 escaladas decididas no livro bateram com a recomendação. |
| 11 | Um lote entra em produção sem o maestro tocar em nada. | **Passou.** 8 lotes (#2155 a #2175, cada um com a gêmea da develop), com os merges delegados à Mestra; duas paradas reais pararam a esteira como o D16 manda. |
| 12 | Um dia começa e termina pela Mestra. | **Passou.** Fechamento das 20h real com nota de passagem e 8 lições propostas, todas aprovadas; Mestra nova de manhã pela nota. |

**O que o uso mudou no desenho.**
- **Delegação dos merges** (supera a aprovação lote a lote do D16): o maestro pode delegar os merges
  à Mestra para todas as sessões, sem prazo, e revogar a qualquer hora. Motivo dele: aprovar cada
  merge tirava o sentido de passar a rotina para ela.
- **Ajudantes** (`claude -p` com a mesma chave e o mesmo veto da Mestra, no máximo 3, e 1 com a
  máquina apertada) atendem os pedidos do cartão sem parar a rotina dela.
- **Check só aviso**, decidido só pelo maestro: o trufflehog da develop fica vermelho por um problema de conta no
  GitHub, não por segredo.
- **Parada inofensiva se limpa sozinha** quando o GitHub confirma o merge; a de risco segura a esteira
  até o maestro.

- **Guarda do código do Pódio** (2026-11-30): uma sessão do granaai editou o Pódio para resolver o
  próprio problema. Agora o hook nega, em toda sessão atendida, gravar no código do Pódio ou no estado
  dele; ler continua livre. Só a sessão que trabalha no repositório do Pódio grava nele.

**Achados que valem para o core.**
- Mensagem enfileirada enquanto a sessão trabalha é entregue no meio do turno **sem**
  `UserPromptSubmit` nem prompt no transcript; a linha com `!` também não dispara o hook. Quem
  confirma entrega precisa olhar a caixa de entrada.
- Digitação rápida de linha longa é lida como colagem, e o Enter vira quebra de linha.
- `--system-prompt-snapshot` (ligado por padrão) faz o `--resume` reusar o papel antigo; papel que
  muda precisa de `off`.
- Regra de orquestração vale no servidor, não na palavra do modelo (D15): todas as recusas do
  período vieram do servidor, nenhuma da memória dela.

**Em aberto.**
- Nome definitivo (§13.1), vários repositórios, celular.
- Levar ao core: o Pódio e a Mestra como utilitário opcional do Onion, com a doutrina da batuta. A
  demonstração para o Marcio é o próximo passo.

**Passada adversarial (2026-11-30): o que ficou como limite, com o porquê.** Três refutadores (maquinaria, "o
artefato mente?", lado do adotante) acharam 39 pontos; os defeitos foram curados neste PR (trava da esteira,
marcador em linha própria, caracteres de controle, guarda do código por caminho e no layout vendorizado, desvios
do veto da Mestra, primeiro pedido de sessão nova com as regras da resposta, a Mestra sem o "trazer do
terminal"). O maestro decidiu deixar estes como limite declarado, para o core opinar:
- **Texto depois de um comando "/" da lista sai sem a assinatura.** Bloquear tiraria o `/compact` com instrução;
  no uso real a Mestra nunca mandou "/" com texto.
- **Com a delegação, o servidor não confere se o PR proposto é da sessão indicada.** Conferir pelo cartão recusaria
  PR recém-aberto; o caminho confiável é comparar o branch do PR com o da sessão no GitHub.
- **Sessão encerrada antes de confirmar a pipeline conta como parada inofensiva.** Tratar como risco devolveria o
  merge ao maestro, que delegou para não aprovar cada um; nunca aconteceu no uso.
- **Check preso em "pendente" segura a esteira sem prazo nem aviso.**
- **A ajudante fica numa sessão só pelo prompt**, não por uma chave própria no servidor.
- **A guarda contra a Mestra usar o token do maestro é por texto.** Ela roda com o mesmo usuário do sistema; o
  reforço seria o servidor identificar o processo que pede. A ameaça medida é erro, não malícia.
- **Os 15 min de "mãos fora" não contam o que o maestro digita direto no terminal da sessão.**

