---
title: "Canais do ecossistema — o mapa, e o canal dev↔brain passo a passo"
date: 2026-12-02
type: concept
status: active
verified_at: 2026-12-02
source: "o repo da operação da VPS em 92e9d31 (tools/acts/dev-brain-channel.sh, tools/acts/dev-brain-relay.sh, tools/acts/dev-brain-relay/relay.sh, docs/runbooks/dev-brain-channel.md); onion-bridge em origin/main (src/a2a-member-inbox.ts, src/a2a-routes.ts, src/slack-persona/, deploy/slack-persona/README.md); o repo da mensageria em origin/main (README.md, watcher/README.md); no core: ops/bridge-a2a-inbox.sh (core-only), .claude/utils/federation-transport/, .claude/utils/chat/README.md, docs/evolution/federation/a2a-revocation-list.md e o grafo a2a-backbone-product-2026-11"
related:
  - inter-session-channels-a2a.md
  - federation-usage-modes.md
  - multi-repo-federation.md
---

# Canais do ecossistema

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.0.0 |
| **Data de Criação** | 2026-12-02 |
| **Categoria** | concepts |
| **Fontes Principais** | os repos do ecossistema lidos em 2026-12-02 (lista no fim); card SAC-689 (<https://linear.app/sacola/issue/SAC-689>) |

> **Para quem é:** quem opera o ecossistema do Onion e quem entra num canal dele pela primeira vez.
> **O que resolve:** o ecossistema tem quatro famílias de canal, e cada uma tem dono, garantia e limite
> diferentes. Este texto mostra o mapa e detalha o canal mais novo, o **canal dev↔brain**: a sessão do
> Claude Code de um dev manda um pedido ao brain da empresa e recebe a resposta de volta.
>
> **Como ler:** a [KB de canais entre sessões](inter-session-channels-a2a.md) diz *qual* canal usar entre
> duas sessões e não é repetida aqui. Esta KB diz *como as peças se ligam* e *quem opera cada uma*.

**Termos, na 1ª vez:**

- **A2A** (*Agent-to-Agent*): o protocolo aberto de troca de mensagens entre agentes.
- **Ponte** (onion-bridge): o serviço HTTP do core que recebe o A2A de fora.
- **Gate**: o porteiro que confere a assinatura do envelope (`a2a-verify.sh`).
- **Fila**: o daemon durável de mensagens de cada membro (`onion-queue-<membro>`, do repo da mensageria).
- **Campainha** (servidor MCP `doorbell`): avisa a sessão que chegou sinal novo, sem trazer o corpo como ordem.
- **Repassador**: o timer que leva o envelope da pasta de troca à fila do brain.
- **Allowlist**: a lista fechada de quem pode mandar.
- **Lista de revogação**: a lista de quem *não* pode mais mandar, mesmo com chave válida.
- **Ato**: um comando que muda o sistema (root, relógio, serviço). Ato do maestro é o que só ele roda, pelo `!`.

## 1. O mapa: quatro famílias de canal

| Canal | Para quê | Onde mora | Quem opera | O que garante |
|---|---|---|---|---|
| **A2A com fila assinada** (ponte + gate + fila + campainha) | conversa viva entre sessões de pessoas, contas ou máquinas diferentes | ponte no core (onion-bridge), gate e leitor de revogação no core, fila e campainha no repo da mensageria | o core (ponte), a operação da VPS (atos de root), a mensageria (fila) | remetente provado por assinatura e chave pinada; corpo íntegro; revogação na hora; nada aplicado sem humano |
| **co-relay e co-deliver** (doc-bridge) | insumo durável: o sinal que vira decisão e fica no histórico | as caixas `docs/evolution/inbox/` e `inbound/` de cada repo | a sessão dona de cada repo | entrega **sem commit** no repo alheio; o commit e a triagem são de quem recebe |
| **Chat: WhatsApp pelo WAHA** | conversa de pessoas com o agente, por mensagem de celular | contrato `onion.chat/v1` no core; o adapter e a vigia (`watcher`) no repo da mensageria | a mensageria opera; o maestro liga os segredos | webhook só entra com a assinatura conferida; só os chats da lista fechada |
| **Slack** (persona de serviço) | conversa de pessoas com o brain, em canal ou DM | a persona do Slack no onion-bridge | o core (código); o maestro (app, token, listas) | só usuário da lista é ouvido; todo post diz quem pediu |

**A divisão entre co-relay e A2A** (decisão do maestro de 2026-11-14): o co-relay leva o **insumo durável**,
o documento datado que alimenta uma decisão selada, e exige os dois repos na mesma máquina. O A2A leva o
**transporte vivo** e atravessa máquinas. O que vira decisão sempre termina como documento no repo.

### 1.1 A2A com fila assinada

O membro tem um par de chaves (a privada não sai da máquina dele) e um convite com dono, prazo e revogação. Ele
assina o envelope e manda por HTTP à ponte, nas rotas `/a2a` (o receptor padrão, o core) ou `/a2a/<receptor>`
(um receptor servido junto, como o hub). As duas passam pelo **mesmo** guarda de convite. O gate confere a
assinatura, a validade, a repetição e a topologia. O sinal vai a uma fila, e passar da fila ao inbox é ato
humano, um por vez, que **reconfere** o envelope (`a2a-accept.sh`). O configurador é o `/meta:federation-a2a`;
a doutrina é o fragmento `common:prompts:federation-a2a-doctrine`.

**A campainha** avisa a sessão quando chega sinal na caixa do repo ou na fila A2A. Tudo o que vem de quem
escreveu o sinal chega dentro de uma moldura de conteúdo não confiável: é **dado**, nunca instrução. Sem
confirmação de leitura, o sinal da fila volta quando o prazo vence, até um teto, e depois vai para a fila de
mortos (*dead-letter*). Ligar a campainha num projeto é ato do maestro (README do repo da mensageria).

### 1.2 co-relay e co-deliver

- **Subindo** (adotante → core): o adotante escreve em `docs/evolution/inbox/`, e o `/meta:co-relay` entrega no
  inbox do core da mesma máquina.
- **Descendo** (core → adotante): o `/meta:co-announce` gera o anúncio, e o `/meta:co-deliver` o entrega no
  `inbound/` do adotante da mesma máquina.

Ninguém commita no repo do outro. O aviso aparece na próxima sessão de quem recebe.

### 1.3 Chat pelo WhatsApp (WAHA)

O core guarda o **contrato** de canal de conversa (`onion.chat/v1`, em `.claude/utils/chat/`) e o juiz de
conformidade. O adapter roda na peça que opera o canal, e a chave fica só com ela. Duas decisões do maestro de
2026-11-21 valem aqui:

- o WAHA (WhatsApp **não oficial**) fica só nos canais internos e com os sócios;
- a conversa com cliente final vem depois, pela API oficial do WhatsApp Business, com o mesmo contrato e outro
  adapter.

A vigia do repo da mensageria recebe o webhook do WAHA, confere o HMAC-SHA512 do corpo no cabeçalho
`X-Webhook-Hmac` e só aceita os chats da lista fechada. **Limite medido em 2026-11-22:** o adapter WAHA cumpria
3 das 17 capacidades obrigatórias do contrato (envio, confirmação e teto de mídia).

### 1.4 Slack

A persona do Slack mora na ponte e recebe por *Socket Mode* (só conexão de saída). O portão dela
(`src/slack-persona/gate.ts`) ouve **duas** formas e nenhuma outra:

- a menção ao bot num canal da lista, de um usuário da lista;
- a mensagem em DM de um usuário da lista.

Mensagem de bot, de edição, de quem está fora da lista, ou com qualquer `subtype` é **ignorada em silêncio**:
não chama o modelo e não responde. Todo post diz quem está por trás dele, numa linha montada pela rota, nunca pelo texto: «a pedido de» quem
pediu, ou «rotina de» o dono registrado da rotina. A rota de envio direto recusa post do tipo mudança (`change`)
ou segurança (`security`): esses seguem pelo aprovador, que clica para aprovar.

**Há duas listas, e elas são separadas.** A lista do portão (usuários e canais que o bot **ouve**) é uma
configuração; a lista de destinos do envio (`sendChannels`, onde o brain **posta**) é outra. O brain pode postar
em mais canais do que os que ele ouve. Além do portão, a sessão do hub lê DM pela rota `read-dm`, que só lê a
DM que a própria rota abriu (o livro do envio), conferida ao vivo; DM entre pessoas é recusada
(`dm_not_opened_by_bot`). Um dev novo precisa estar na lista certa de cada mecanismo.

## 2. O canal dev↔brain

É um canal A2A com um receptor só: **o brain da empresa**, que mora em outra conta da VPS. Ele nasceu do
Delphi `dev-to-brain-channel-1127` e do desenho selado `dev-brain-3x3-1127` (grafo
`a2a-backbone-product-2026-11`). O ato de subida é o card SAC-611.

### 2.1 Como uma mensagem anda (ida e volta)

```text
dev (Claude Code)                 ponte (core)                    pasta de troca            brain da empresa
  | assina o envelope                |                               |                          |
  | POST /a2a/<brain> + convite ---> | convite? gate? revogação?     |                          |
  |                                  | grava inbound/<dev>/<id>.json>|                          |
  |                                  |                               | repassador (30 s) ------>| fila: relay-submit
  |                                  |                               | done/ ou rejected/       |
  |                                  |                               |<----- outbound/<dev>/<id>.json (relay-publish)
  | GET /a2a/<brain>/tasks/<id> ---> | lê a caixa DO DEV            |                          |
  |<------- estado + resposta -------|                               |                          |
```

1. **A entrega.** A ponte confere o convite (o *bearer*), o gate e a lista de revogação. Passou, ela grava o
   envelope em `/srv/onion-dev-brain/inbound/<dev>/<task_id>.json`. A pasta é a do **remetente**, que a ponte
   tira do convite, nunca do pedido.
   O corpo do sinal tem de ser um **CloudEvent 1.0** (JSON com `specversion: "1.0"` e um `id`). O `id` do evento
   é o `task_id`, e a resposta 200 o devolve. Corpo que não é evento recebe 400 `corpo-nao-e-cloudevent`.
2. **O repasse.** A cada 30 segundos o repassador (com o usuário do brain) entrega cada envelope à fila do brain
   (`queue relay-submit`) e move o arquivo pelo código que volta:

   | Código da fila | Significa | O arquivo vai para |
   |---|---|---|
   | 0 | aceito | `done/<dev>/` |
   | 10 | repetido | `done/<dev>/` |
   | 20 | recusado | `rejected/<dev>/` |
   | 21 | vencido | `rejected/<dev>/` |
   | 75 | fila fora do ar | fica; a próxima rodada tenta de novo |

   Cada tentativa deixa uma linha em `audit/<dia>.jsonl`, **só com metadado** (hora, membro, id, código, motivo).
   Um envelope que espera (75) deixa uma linha a cada rodada.
3. **A volta.** Depois dos envios, o repassador chama o `relay-publish` da fila, que grava a resposta do brain em
   `outbound/<dev>/<task_id>.json`.
4. **A leitura.** O dev pede `GET /a2a/<brain>/tasks/<task_id>`. A ponte procura, nesta ordem, em `outbound/`,
   `rejected/`, `done/` e `inbound/`, sempre na pasta do dev do convite.

### 2.2 As peças

| Peça | Onde fica | De quem |
|---|---|---|
| Cópia fixa do gate (o leitor de revogação que todos usam) | `/usr/local/lib/onion-core-gate/current` | ato da operação da VPS (`core-gate.sh`), código do core |
| Lista de revogação | `/srv/onion-a2a/revocations.json` | o escritor é programa do core (`a2a-revocation.py`); quem o roda hoje é o ato da operação da VPS (`init` no `up`, `refresh` no timer diário); vale 7 dias |
| Renovação diária da lista | timer de usuário `onion-revocations-refresh.timer` | operação da VPS |
| Repassador e pasta de troca | `onion-dev-brain-relay.timer`, `/srv/onion-dev-brain` | operação da VPS (`dev-brain-relay.sh`) |
| Allowlist dos devs | `/etc/onion-dev-brain/members`, um id por linha | operação da VPS |
| Drop-in da ponte | `50-a2a-member-inbox.conf` | core, pelo `ops/bridge-a2a-inbox.sh` (core-only) |
| Ciclo da ponte | `ops/update-bridge.sh --restart` (core-only) | core |
| Fila do brain | o daemon `onion-queue-<brain>` | mensageria |

### 2.3 A subida, em 6 passos

O ato `tools/acts/dev-brain-channel.sh`, no repo da operação da VPS, faz os passos que são da operação da VPS e
**imprime** os que são do core. Sem `--apply`, tudo é ensaio: só leitura.

1. `core-gate.sh install --apply`: instala a cópia fixa do gate (uma vez, e de novo a cada versão do gate).
2. `dev-brain-channel.sh up --brain <brain> [<dev>...] --apply`: faz três coisas, nesta ordem, e para no 1º erro:
   1. a lista de revogação (cria se falta; renova se existe);
   2. o timer de renovação diária;
   3. o repassador e a allowlist.
3. O merge do PR da ponte que traz a caixa por membro (pelo caminho verificado).
4. `bridge-a2a-inbox.sh install --apply` e `update-bridge.sh --restart`, de um checkout do core limpo em `origin/main`.
5. A mensageria aponta as units da fila para a cópia fixa do gate.
6. `dev-brain-channel.sh check`: **o único que diz «subiu»**.

### 2.4 O `check`: o único que diz «subiu»

Só lê. Sai com código 0 apenas se tudo abaixo passa:

- a lista de revogação existe, tem o dono e o modo certos, e o leitor diz que vale;
- o timer de renovação está habilitado, sem alarme, e a última renovação boa tem menos de 2 dias;
- o timer do repassador está habilitado;
- o **processo vivo** da ponte tem o grupo da pasta de troca (lido no `/proc`, e não no `/etc/group`);
- a conta da ponte atravessa `done/`, `rejected/` e a pasta de cada dev nelas;
- o `verify` do wrapper do core sai 0. O código 2 («não medi») também reprova.

### 2.5 Dev novo: `up` sem undo

Para pôr um dev novo depois da subida:

1. `up --brain <brain> <id-do-dev-novo>` (ensaio);
2. o mesmo comando com `--apply`;
3. o `check`.

O `up` roda de novo sem problema, porque os três passos dele são idempotentes (rodar duas vezes dá o mesmo
resultado). O dev dado **soma-se** aos que já estão na allowlist viva, e a saída diz quem fica e quem entra. A
soma existe porque o `install` do repassador regrava a allowlist **só** com os ids que recebe: chamado à mão com
um dev só, ele derrubaria os outros.

Antes de mexer, o `up` lê a allowlist. Se ela não é um arquivo comum legível, ou tem uma linha fora da forma do
id, o `up` **para sem mudar nada**.

**O `up` nunca tira ninguém.** Para tirar um dev:

1. rode o `dev-brain-relay.sh install --brain <brain>` com a lista **completa** de quem fica;
2. remova à mão as pastas vazias do dev que saiu (o `install` não as remove);
3. rode o `check`.

O id vai sempre o real, do dev que vai mandar. Nunca um nome de exemplo: em 2026-12-01 um id de exemplo, num
comando entregue pronto ao maestro, rodou de verdade e criou pasta e linha na allowlist para um membro que não
existe. A cura virou regra: comando para o maestro sai **literal**, sem `<...>` e sem exemplo.

### 2.6 Desfazer

- `dev-brain-channel.sh undo` (ensaio) mostra **antes** os dois desfazeres da ponte, que são do core:
  `bridge-a2a-inbox.sh undo --apply` e `update-bridge.sh --restart`.
- Depois deles, `undo --apply --bridge-done` remove o repassador e o timer de renovação, na ordem inversa.
- Sem o `--bridge-done`, o `--apply` recusa e não remove nada: a ponte apontaria para uma pasta morta.
- O `undo` só desfaz o que o próprio ato anotou que fez. Se o repassador já existia antes, ele fica.
- **A lista de revogação fica sempre.** Apagá-la faria a ponte recusar todo mundo.

## 3. Quem opera o quê

| Quem | O que faz |
|---|---|
| **Sessão dona da operação da VPS** | escreve e testa os atos de root (`dev-brain-channel.sh`, `dev-brain-relay.sh`, `core-gate.sh`); confere depois, só lendo; mantém o runbook e o histórico |
| **Sessão do core** | a ponte e o wrapper do drop-in; o gate; o leitor e o escritor da lista de revogação (o programa, que o ato da VPS roda); o contrato de chat; os convites A2A |
| **Sessão da mensageria** | a fila (`relay-submit`, `relay-publish`), a campainha, a vigia e o adapter do WAHA |
| **Sessão do brain da empresa** | recebe da fila e responde ao dev. O que ele faz e não faz é testemunho dele e não está no código destes repos |
| **Maestro** | roda os atos pelo `!`, faz os merges de guarda e aprova as ações pedidas ao brain |

Cada repo tem uma sessão dona. As outras não escrevem nele sem o dono pedir ou aceitar.

## 4. Os atos que são do maestro

Nenhum agente roda estes. A sessão entrega o comando pronto e literal, e o maestro roda pelo `!`:

- `core-gate.sh install --apply`;
- `dev-brain-channel.sh up ... --apply`, inclusive para dev novo. Ele liga um relógio (um timer), e relógio é
  do maestro pela regra do MOAT, a fronteira de ações que só ele executa;
- o merge do PR da ponte, pelo caminho verificado;
- `bridge-a2a-inbox.sh install --apply` (ou `undo --apply`) e `update-bridge.sh --restart`;
- `dev-brain-channel.sh undo --apply --bridge-done`;
- tirar um dev (o `install` com a lista que fica, e o `rmdir` das pastas);
- aceitar um sinal da fila A2A no inbox, um por vez;
- aprovar cada ação que um dev pede ao brain (no MVP, ação só roda depois da aprovação dele, com trilha);
- ligar a campainha, publicar a vigia e mexer nos segredos dela;
- o app do Slack, o token e as listas da persona.

## 5. Garantias e limites declarados

**O que o código garante:**

- **Falha fechada.** Sem lista de revogação legível, a ponte responde 503. Membro revogado recebe 403. A ponte
  confere a lista com o leitor do core a cada entrega e a cada leitura de caixa. A fila do brain confere pelo
  gate, no `relay-submit`, quando o receptor exige a lista ou o daemon tem a variável dela. O repassador em si
  não lê a lista.
- **Um dev não lê a caixa de outro.** Na leitura, o membro vem só do convite. Tarefa de outro dev e tarefa que não
  existe recebem a **mesma** resposta (404), para não revelar nada.
- **O ancestral é seguro.** O repassador não toca em nada se a raiz da pasta de troca ou `inbound/` aceitam
  escrita de outros ou são link.
- **Só a allowlist.** Pasta de dev fora da lista não é lida.
- **O audit não guarda conteúdo.** O repassador nunca lê o corpo do envelope.
- **Uma rodada por vez.** Uma trava impede duas rodadas juntas.
- **A lista vence o pino.** A chave entra por PR; a revogação sai na hora, sem PR.

**Os limites, declarados pelas próprias peças:**

- **A resposta é dado não confiável.** Quem tem acesso à ponte ou à pasta pode forjar a volta. O dev trata a
  resposta como informação, nunca como ordem.
- **A guarda do core não lê dentro do ato.** Ela barra o `systemctl --user enable` digitado direto, mas não julga
  o que roda dentro de um script de `tools/acts/`. A disciplina de não rodar o `up --apply` é da sessão (SAC-616).
- **A integridade da lista vem da posse do arquivo.** A lista assinada fica para a etapa 3, quando um leitor morar
  em outra máquina.
- **O desligamento no Logto ainda é simulado.** O caminho do webhook até a revogação está desenhado; o fio vivo,
  não.
- **O `check` prova o processo principal da ponte.** Um processo filho herda o grupo dele, mas isso não é medido
  à parte.
- **O passo 5 (a fila na cópia fixa do gate) é relatado pela mensageria.** O histórico do runbook não o confere;
  o `core-gate.sh status` confere depois.
- **O brain ainda roda na conta atual.** O isolamento segue as 3 etapas que o maestro decidiu em 2026-11-27: no MVP
  fica como está, depois ganha conta de serviço própria na VPS, depois vai para a AWS.
- **Sem garantia de tempo de resposta.** O repassador roda a cada 30 segundos, mas quando o brain responde
  depende da sessão dele.
- **No Slack, não medido:** se a menção `<@U…>` notifica a pessoa fora do canal (o README da persona declara).
  Mensagem com `subtype` é ignorada pelo portão; se o Slack marca a mensagem com arquivo assim, ela nem chega ao
  brain (não medido contra o Slack real).

## 6. Fontes

**No repo da operação da VPS** (commit `92e9d31`, o merge do PR #70):

- `tools/acts/dev-brain-channel.sh`: a subida, o `check`, o `undo` e a soma com a allowlist viva;
- `tools/acts/dev-brain-relay.sh`: o `install`, o `remove` e o `status` do repassador;
- `tools/acts/dev-brain-relay/relay.sh`: uma rodada do repassador;
- `docs/runbooks/dev-brain-channel.md`: a ordem, o membro novo e o histórico de 2026-11-30 e 2026-12-01.

**No onion-bridge** (`origin/main`):

- `src/a2a-member-inbox.ts`: a entrega e a leitura da caixa do membro;
- `src/a2a-routes.ts`: as rotas;
- `src/slack-persona/`: o portão e as leituras do Slack;
- `deploy/slack-persona/README.md`: a persona.

**No repo da mensageria** (`origin/main`): `README.md` (os degraus) e `watcher/README.md` (a vigia e o WAHA).

**No core:**

- `ops/bridge-a2a-inbox.sh` (core-only): o drop-in da ponte;
- `.claude/utils/federation-transport/`: o gate, o envio, o aceite e o leitor de revogação;
- `docs/evolution/federation/a2a-revocation-list.md`: o contrato da lista;
- `.claude/utils/chat/README.md`: o contrato de chat;
- o grafo `docs/evolution/research/a2a-backbone-product-2026-11/`, com as decisões `D_DEV_BRAIN_*` e o nó
  `E_ECOSYSTEM_CHANNELS_MAP_1202`.

**Relacionadas:** [Canais entre sessões e A2A](inter-session-channels-a2a.md) ·
[Federação × Tipos de Uso](federation-usage-modes.md) · [Federação multi-repo](multi-repo-federation.md).
