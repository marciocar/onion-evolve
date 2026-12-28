---
title: "Manual de criação — cenas, adaptadores e objetos da cena do Onion"
category: concepts
tags: [scene, cena, scene.v1, adapter, schema, bancada, mutante, manual]
status: candidato
date: 2026-12-20
---

# Manual de criação — cenas, adaptadores e objetos da cena do Onion

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.0.0 |
| **Categoria** | Concepts |
| **Data** | 2026-12-20 (card KG-157) |
| **Aplicação** | Escrever uma cena scene.v1, ligar uma fonte nova, acrescentar estação, objeto, rótulo, cor, luz e som, e testar com a bancada |
| **KBs irmãs** | [scene-projection.md](scene-projection.md) (o que a cena garante) · [scene-user-manual.md](scene-user-manual.md) (como usar) |
| **Mapa** | `docs/onion/scene-map.html` (no core: HTML autocontido, abre no navegador sem rede) |

> As peças vivem em `.claude/utils/scene/`. Cada campo, flag e número daqui foi conferido no código em
> 2026-12-20. Mudou o código, mude este manual no mesmo PR.

---

## 1. O contrato scene.v1

A forma da cena tem uma fonte só: `schema/scene.v1.schema.json`. O lint lê esse arquivo. Não copie a forma
para outro lugar.

### Campos do topo (todos obrigatórios, salvo `transitions`)

| Campo | Tipo | Regra |
|---|---|---|
| `version` | texto | só `scene.v1` |
| `id` | texto | `^[a-z0-9][a-z0-9-]*$` |
| `title` | texto | o título da cena |
| `default_state` | texto | o estado do ator cuja classe medida não está no `map`; tem de existir em `states` |
| `sources` | mapa | as fontes do retrato |
| `states` | mapa | os estados que um ator pode ter |
| `rooms` | lista | as salas, com as estações |
| `actors` | lista | os atores |
| `transitions` | lista (opcional) | `{from, to, cue}`, com `cue` em `flash`, `pulse` ou `none` |

Nenhum campo fora da lista é aceito (`additionalProperties: false` em todos os níveis).

### `sources.<nome>`

| Campo | Regra |
|---|---|
| `adapter` | obrigatório; hoje só `baton-pulse` |
| `stale_after` | inteiro ≥ 1, em segundos; o lint exige (`source-without-stale-after`) |
| `title` | o nome que a faixa do ponto ao vivo mostra |

O nome da fonte é livre. O adaptador acha a fonte pelo `adapter`, não pelo nome.

### `states.<id>`

| Campo | Regra |
|---|---|
| `sentence` | a frase humana do estado; o lint exige (`state-without-sentence`) |
| `attention` | não declare `true`: quem acende é o servidor, com o pedido aberto. Sem `next.who: you` reprova com `attention-without-next`; com ele, com `owner-state-from-measure` |
| `next` | `{who, kind, label}`: `who` em `you`, `agent` ou `system`; `kind` é um slug; `label` não vazio. `who: you` exige `attention: true` (`needs-you-without-attention`) e reprova em qualquer estado (`owner-state-from-measure`): só um pedido na mesa chama o dono, e o servidor é quem o põe. `who: agent` só no estado da classe `ACTIVE` (`idle-state-as-working`) |
| `visual` | obrigatório: `pose` em `work`, `wave`, `rest`, `blocked`, `pass`, `fail` ou `away`; `color` `#RRGGBB`; `badge` opcional em `none`, `attention` ou `alarm` |

**«Ativa há pouco».** A classe `ACTIVE` do pulso cobre duas sessões diferentes: a que o harness diz ocupada e a que só mexeu no
transcript há menos de 20 minutos. O estado que diz que trabalha (`pose: work` ou `next.who: agent`) só aparece com a prova da
primeira, o campo `harness: busy` que o `baton-pulse.sh` escreve no detalhe da sessão. Sem a prova, ou na dúvida, o motor mostra
«Ativa há pouco» (estado `recent`, em descanso e sem próximo passo), e a cena não precisa declarar nada. O retrato que vem de outra
máquina pelo `ops/pulse-share.py` (core-only) traz só um sim ou não por
sessão, e só se o recebedor de cá já aceita o campo; sem ele, os postos dela dizem «Ativa há pouco» mesmo ocupados. Uma sessão que passa
de ocupada a ociosa costuma passar por «Ativa há pouco», e a transição declarada de `working` para `idle` pode não piscar.

Duas cores de estado iguais reprovam (`state-color-repeated`). A cor de uma estação igual à de um estado
também (`state-color-reused-by-station`).

### `rooms[]` e `stations[]`

| Campo | Regra |
|---|---|
| sala `id`, `title`, `stations` | obrigatórios |
| estação `id`, `title` | obrigatórios |
| estação `color` | `#RRGGBB`, opcional; sem ela, o visor usa a paleta própria pela ordem da estação |
| estação `prop` | opcional: `shelf`, `camera`, `monitor`, `antenna` ou `rack` |
| estação `about` | opcional, até 90 caracteres: o ofício da estação, lido no tour |
| estação `function` | opcional: um slug (`graph`, `messaging`), até 40 caracteres; diz a função da estação para quem lê a cena. Os visores daqui não a leem: o objeto deles segue vindo do `prop`. Na estação descoberta ela vem de `discover.functions` ([Descoberta de estações](scene-projection.md#descoberta-de-estações-discover-sac-1513)) |

### `actors[]`

| Campo | Regra |
|---|---|
| `id`, `title` | obrigatórios |
| `station` | `sala/estação`, que tem de existir (`unknown-station`) |
| `owner_labels` | opcional: lista dos prefixos de dono, no título do card, que também são deste ator, como `[apelido]`; só o [bloco `work`](#o-bloco-work-o-trabalho-de-cada-posto-kg-vps-744) a lê. O mesmo rótulo em dois atores reprova (`repeated-owner-label`) |
| `binding` | `{source, kind, match, map}`; sem ele, `actor-without-binding` |
| `absent_sentence` | opcional, até 80 caracteres: a frase deste posto quando nenhuma linha casa. Ela diz a causa verdadeira: «Ainda sem fonte de sinal» no posto que ninguém mede, «Sem sessão aberta agora» no da sessão que só fechou |

- `source` tem de existir em `sources` (`unknown-source`).
- `kind` é o valor da coluna `kind` do retrato. Para `baton-pulse`, só os kinds que o pulso escreve
  (`unknown-kind`).
- `match` é um mapa coluna → valor. Vazio reprova (`empty-match`): casaria a 1ª linha de qualquer repo.
- `map` é classe medida → estado. O estado tem de existir (`unknown-state`). No `kind: session`, a classe tem de
  ser uma das classes de sessão do pulso (`unknown-class`).

Ids repetidos (duas salas, duas estações da mesma sala, dois atores) reprovam com `duplicate-id`. Chave YAML
repetida no mesmo mapa reprova com `duplicate-key`.

### Exemplo mínimo válido

Tirado da demo (`demo/scene.demo.yaml`), com uma estação e um ator. Passa no lint com código 0:

```yaml
version: scene.v1
id: minha-cena
title: Minha cena
default_state: unknown
sources:
  baton-pulse:
    adapter: baton-pulse
    title: Retrato do pulso da batuta
    stale_after: 1200
states:
  working:
    sentence: "Trabalhando agora"
    next: {who: agent, kind: work, label: "Aguardar a sessão terminar"}
    visual: {pose: work, color: "#4F9DDE"}
  waiting:
    sentence: "Ociosa, com fila"
    next: {who: system, kind: dispatch, label: "A batuta despacha o próximo card"}
    visual: {pose: rest, color: "#5B8E9B"}
  unknown:
    sentence: "Bloqueada: estado desconhecido"
    visual: {pose: blocked, color: "#B07CC6"}
rooms:
  - id: sessions
    title: Sessões
    stations:
      - {id: core, title: Core, color: "#F2A65A", prop: monitor, about: "onde o framework evolui, card a card"}
actors:
  - id: core
    title: Sessão do core
    station: sessions/core
    binding:
      source: baton-pulse
      kind: session
      match: {repo: demo-core}
      map: {ACTIVE: working, IDLE_WITH_QUEUE: waiting}
```

Confira assim:

```bash
python3 -I .claude/utils/scene/scene_lint.py minha-cena.yaml          # rc 0 ok · 1 defeito · 2 não mediu
python3 -I .claude/utils/scene/scene_lint.py minha-cena.yaml --json   # o mesmo, em JSON
python3 -I .claude/utils/scene/adapter_baton_pulse.py minha-cena.yaml --tsv .claude/utils/scene/demo/pulse-latest.demo.tsv
```

Cada defeito sai numa linha: `scene-lint: <código> <caminho>: <mensagem>`.

### Como o adaptador resolve o ator

Para cada ator, o adaptador procura as linhas do retrato com o `kind` do binding e todas as colunas do `match`
iguais. Usa a primeira que casar.

- Casou: o estado é `map[classe da linha]`; classe fora do `map` cai no `default_state`.
- Não casou: o estado é `absent`, com a frase «Sem linha no retrato para este ator». Se a cena declarar um
  estado chamado `absent`, ele vale; e a `absent_sentence` do ator troca só a frase, só neste caso.
- Sem retrato: todo ator fica `unmeasured`, «Não medido: sem retrato do pulso».

## 2. Escrever um adaptador novo

O molde é `adapter_baton_pulse.py`. Hoje há um adaptador só, e ele está ligado em quatro lugares. Um
adaptador novo passa por todos eles, no mesmo PR.

### O contrato do adaptador

Uma função `resolve(scene, caminho, now=None)` que devolve `(resultado, recusa)`:

- `recusa` é um texto quando o retrato tem outra forma (o cabeçalho mudou). Nunca adivinhe colunas.
- `resultado` é o JSON que o visor lê:

| Campo | O que é |
|---|---|
| `scene`, `source` | o id da cena e o nome do adaptador |
| `status` | `measured`, `degraded`, `stale` ou `unmeasured` (o servidor põe `refused` na recusa) |
| `rev`, `at`, `age_s` | o sha256 do retrato, a hora ISO e a idade em segundos (ou `null`) |
| `reason` | o motivo, quando não está medido |
| `stale_after` | o limite de frescor usado |
| `attention`, `needs_you` | as contagens |
| `actors[]` | `{id, title, station, state, class, sentence, attention, next, needs_you, visual, matches, row}` |
| `cards`, `cards_unnamed`, `cards_over`, `cards_measured` | as ofertas de card (próprio do pulso; outro adaptador devolve vazio e `cards_measured: false`) |

E uma linha de comando `adaptador.py <cena.yaml> [--tsv <arquivo>]` com os códigos 0 (medido, degradado, stale ou
não medido, no JSON), 1 (recusa) e 2 (não mediu).

### As regras que o molde segue

1. **Cabeçalho é contrato.** O `CONTRACT_HEADER` do molde, seguido das `OPTIONAL_COLUMNS`, é o
   `SNAPSHOT_HEADER` do `baton-pulse.sh`, e a bancada compara os dois. Faça o mesmo com a sua fonte.
2. **Retrato ausente não é cena vazia.** Todo ator vira `unmeasured`, com o motivo.
3. **Falha nunca derruba.** Leia o arquivo em bytes. Texto fora de UTF-8 vira lacuna no motivo, nunca exceção.
4. **O velho vence o degradado.** Passou do `stale_after`, sai `stale`, com a degradação no motivo.
5. **Só leitura.** Ligue `sys.dont_write_bytecode = True` antes de importar o vizinho. Não escreva, não use rede,
   não rode a fonte: só leia o retrato que ela gravou.
6. **Nada de dado sensível no estado.** O molde não devolve o título do card nem o `detail` da linha dispatch,
   porque podem ter nome de cliente.

### Os quatro lugares a ligar

| Onde | O que mudar |
|---|---|
| `schema/scene.v1.schema.json` | acrescentar o nome ao `enum` de `sources.*.adapter` |
| `scene_lint.py` | as regras `unknown-kind` e `unknown-class` só valem para `baton-pulse` (`_baton_pulse_contract`); dê ao adaptador novo o contrato dele |
| `scene_server.py` | o `state_payload` chama `adapter_baton_pulse.resolve`; escolha o adaptador pelo `adapter` da fonte |
| `scene_tour.py` | o `frozen_snapshot` chama `adapter_baton_pulse.resolve` e passa o resultado pela lista de permissão (`STATE_SPEC`) |

Depois, um caso na bancada para cada regra acima, com mutante (seção 6).

## 3. Acrescentar à cena

### Estação

Acrescente a estação na sala, com `id`, `title` e, de preferência, `color`, `prop` e `about`. Ligue um ator a
ela pelo `station: sala/estação`.

- As teclas 1 a 9 só alcançam as nove primeiras estações, pela ordem da cena. As outras se alcançam pelo minimapa
  e pelo mouse.
- Sem `color`, a estação ganha uma cor da paleta própria do visor (`RAMP`, em `scene.js` e `scene3d.js`), pela ordem.
- O tour faz uma parada por estação: acima de 21 estações ele passa de 3 min.

### Objeto de cena (`prop`)

Para usar um objeto que já existe, ponha `prop` na estação. Para criar um objeto novo:

1. acrescente o nome ao `enum` de `prop` no schema;
2. desenhe o objeto em `drawProp` (`viewer/scene3d.js`), só com as primitivas `M.cube`, `M.sphere` e `M.cyl`
   (decisão `D_SCENE_3D_PRIMITIVES`: sem asset, sem arquivo de modelo, sem texto no WebGL);
3. respeite o movimento reduzido: luz que pisca fica parada com ele;
4. confira o custo: o palco publica `data-draws` e `data-prop-draws`;
5. atualize o caso (y3) da bancada, que mede o vocabulário do `prop`.

### Rótulo

Os rótulos não são desenhados no WebGL. No 3D eles são HTML sobre o canvas (`buildLabels` em `scene3d.js`), e no
2D são texto do SVG.

- O rótulo do ator usa o `title` do ator e a frase do estado. O da estação usa o número e o `title`.
- No celular os rótulos cortam com reticências; o texto inteiro fica no `aria-label` e no painel. Nenhum texto
  pode ficar abaixo de 12 px no celular: a guarda `mobile-touch` confere a regra do CSS.
- O rótulo de oferta sai de `SceneCore.cardLabel` («oferta: <id>») e `SceneCore.placeLabel`. Nunca ponha o
  título do card.
- Toda frase para o usuário vai em pt-BR.

### Cor e luz

- A cor de **estado** é o sinal (`visual.color`). A cor de **estação** é identidade. O lint impede que uma se
  confunda com a outra.
- A **luz** sai de `SceneCore.lightOf` em `viewer/scene-core.js`: as constantes `LIGHT_DARK` (0,3),
  `LIGHT_STALE` (0,4), `LIGHT_DEGRADED` (0,8) e `DIM_SPAN` (0,45). A sala sem linha no retrato sai de
  `SceneCore.roomLights`. Mude a luz só ali: a guarda `shared-verb` reprova a conta de luz escrita num visor.
- A cor do ponto ao vivo e do âmbar mora no `viewer/scene.css` (`--go`, `--amber`, `--red`, `--muted`).

### Som

Os sons moram em `SceneCore.makeAudio`, em `viewer/scene-core.js`:

- `CUES` é o mapa nome → lista de `[frequência em Hz, duração em s]`. Hoje: `arrive`, `stop` e `class`.
- Um som novo é uma entrada em `CUES` e uma chamada `audio.cue('<nome>')` nos dois visores.
- Sem arquivo de áudio: a bancada confere que o visor não tem wav, mp3, ogg, m4a nem flac.
- Nada toca antes do gesto do usuário, nem com movimento reduzido. Não contorne isso.
- A única chave de armazenamento é `AUDIO_KEY` (`onion-scene-audio`). A guarda `core-own-state` reprova outra.

### Uma regra para os dois visores

Toda conta que o 2D e o 3D fazem igual mora em `viewer/scene-core.js` (`window.SceneCore`). Os visores só
chamam. As guardas `shared-describe`, `shared-nav`, `shared-verb` e `mobile-touch` reprovam a conta copiada
num visor.

## 4. O servidor

`scene_server.py` serve uma lista fixa de arquivos de `viewer/` e duas rotas de dados. Nunca serve um caminho
tirado da URL.

| Rota | O que entrega | Cache |
|---|---|---|
| `/` e `/index.html` | o 2D | ETag forte e `no-cache` |
| `/3d` | o 3D | ETag forte e `no-cache` |
| `/index3d.html` | 301 para `/3d`, com a query | — |
| `/scene.js`, `/scene-core.js`, `/scene3d.js`, `/scene.css` | os arquivos do visor | ETag forte e `no-cache` |
| `/api/scene` | a cena pública: salas, estações, estados, títulos dos atores, fontes; **sem** o binding | ETag forte e `no-cache` |
| `/api/state` | o estado resolvido, mais `view`, `view_reason`, [`live`](#o-bloco-live-o-estado-da-sessão-em-segundos-kg-vps-746), [`calls`](#o-bloco-calls-o-que-espera-o-maestro-kg-vps-543) e [`work`](#o-bloco-work-o-trabalho-de-cada-posto-kg-vps-744) | `no-store`, sem ETag |
| outro caminho | 404 | — |

- **Loopback:** escuta só em `127.0.0.1`. Não há opção para mudar.
- **Host:** recusa com 403 o `Host` que não seja `127.0.0.1:<porta>` ou `localhost:<porta>` (DNS rebinding).
  O servidor **não** confere o `Origin` (LIMITE: a barreira é o Host, só GET e HEAD, sem cabeçalho CORS). Pedido com zero
  ou dois cabeçalhos `Host` recebe 400 (KG-159).
- **Threads:** `ThreadingHTTPServer` sem teto de threads (LIMITE; só escuta no loopback).
- **Métodos:** só GET e HEAD; o resto recebe 405 com `Allow: GET, HEAD`.
- **CSP** em toda resposta, os erros inclusos:
  `default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; frame-ancestors 'none'`.
- **ETag e gzip:** `If-None-Match` igual responde 304 sem corpo. Com `Accept-Encoding: gzip` e corpo de 256 bytes
  ou mais, o corpo vai comprimido, com ETag próprio (sufixo `-gz`) e `Vary: Accept-Encoding`.
- **`?sig` e `same: true`:** o visor manda `GET /api/state?sig=<rev>`. Igual à revisão atual, a resposta é
  `{"same": true, "age_s": N, "calls_ages": [...]}`, sem corpo de estado; com `--operator`, também `work_ages` e `live_age_s`. Diferente ou ausente, vem o estado inteiro com
  a `rev` nova. A revisão cobre a rev, o status e a hora do retrato, o estado de cada ator e a fonte dele, o `calls` sem as idades, e o `work` sem as idades, as horas de leitura e o motivo da fonte medida: reler os mesmos números não muda a revisão, e o motivo novo aparece na mudança seguinte.
- **Falhas:** o adaptador que falha vira «não medido» em 200; arquivo do visor ausente vira 500 com JSON curto;
  porta ocupada sai rc 2 com `NOT MEASURED`; cena com defeito no lint sai rc 1 sem subir.
- **Log:** calado por padrão. `ONION_SCENE_LOG=1` liga o log no stderr.
- **Flags:** `--scene <cena>`, `--tsv <arquivo>`, `--port <N>` (0 a 65535; `0` deixa o sistema escolher), `--calls <censo.tsv>`,
  `--repo <checkout do core>`, `--operator` e `--demo`.

### O bloco `live`: o estado da sessão em segundos (KG-vps-746)

O retrato é refeito a cada 10 min. Entre um e outro, o servidor corrige o estado das sessões desta máquina com a lista viva
(`claude agents --json`), renovada a cada 10 s enquanto a página pergunta. Só com `--operator`: sem ele, e na
`--demo`, o estado é o do retrato, e nada deste bloco sai.

| Na lista viva | O posto sai |
|---|---|
| ocupada | trabalhando (`ACTIVE`) |
| ociosa, ou esperando uma resposta | ociosa, com fila ou backlog se o retrato os trouxe |
| faltou em duas leituras seguidas | ausente; na primeira falta, fica como estava por até 20 s desde que foi vista, e depois «Não medido» |
| nova, de repo que já tem posto | presente: o repo de um ator declarado, o que o retrato trouxe, o que a descoberta já viu ou o que a cena nomeia em `discover.functions` |
| nova, de repo sem posto | nada: ela só entra com o próximo retrato, e o nome do repo não sai antes |
| parada por ordem (`PARKED`) | parada, listada ou não; o id novo e ocioso do mesmo repo também |
| parada no `parked.tsv` da pasta do pulso, e não ocupada (com ou sem estado claro) | parada, sem esperar o retrato; a chave e o prazo valem como no pulso. Outra sessão aberta no mesmo posto vence a parada |
| não ocupada, com o `parked.tsv` ilegível ou acima de 64 KB | «Aberta: estado não medido»; a sem estado que o retrato dava fora do ar continua fora do ar |
| de fundo, terminada (`done`, `failed` ou `stopped`, sem `status`) | como se não estivesse na lista |
| listada sem estado claro, com o `parked.tsv` lido e sem parada dela | como no retrato; se é nova, «Aberta: estado não medido» |
| conhecida só pelo farol | como no retrato |

- **As listas lidas** são a padrão e a de cada pasta de config declarada em `config-dirs.tsv`, na pasta de estado do pulso.
- **Leitura que falha** ou vem torta mantém a última boa até ela completar 20 s. Depois de uma falha, a leitura se repete em
  2 s; da segunda falha seguida em diante, a cada 10 s. Passados os 20 s, ou se a lista de uma pasta vem
  vazia onde o retrato tem sessão, só as sessões daquela pasta voltam ao retrato: `live.status` sai `degraded`, e o `reason`
  diz qual lista, sem o caminho. Sem nenhuma lista boa, vale o retrato inteiro, e `live.status` sai `unmeasured`.
- **Lista vazia sem erro:** o `claude agents` a devolve também quando não lê a pasta `sessions` da config. Por isso essa
  pasta tem de se ler, e a lista vazia nunca prova ausência: o posto espera o próximo retrato.
- **Nunca volta ao valor antigo:** a sessão que a lista já mostrou depois do retrato, e que nenhuma leitura mostra mais sem se
  saber se saiu, fica «Não medido», com a hora em que foi vista. É o caso da última sessão de uma pasta que fecha. O estado do
  retrato só vale para ela quando chega um retrato mais novo que essa hora (com 120 s de folga, o tempo da rodada do pulso).
- **Quem saiu não volta:** a saída que a lista confirmou fica lembrada por 2 h, com a hora. Enquanto não chega um retrato mais novo que
  ela (com a mesma folga de 120 s), a linha velha não reaparece e o posto segue «Ausente», também com a página parada, a
  leitura falha ou a lista vazia. O id que volta à lista sai desse registro.
- **Limites:** o que a lista já viu fica na memória do servidor, e se perde quando ele reinicia. Um arquivo de sessão quebrado de
  forma persistente some da lista do `claude agents` sem erro, e o posto dele acaba ausente.
- **Retrato novo** não derruba a lista fresca: o pulso lê as sessões no começo da rodada, e o que ele traz é mais velho.
- **O detalhe acompanha o estado:** `idle_min` sai vazio e «espera o maestro» sai do texto quando a lista mostra outro
  estado, ou quando viu a sessão ocupada desde o retrato. `idle_min` também sai vazio se a lista não acompanhou a sessão sem
  buraco (mais de 20 s) desde 120 s antes do retrato: num buraco ela pode ter trabalhado.
- **Outra máquina** segue o retrato dela.
- **Para o posto descoberto nascer em segundos, nomeie o repo em `discover.functions` (SAC-1670).** Sem isso, a sessão que abre
  depois do retrato espera o seguinte, até 10 min, se o servidor reiniciou ou se o posto dela já expirou (`absent_after`). O
  ator tem o mesmo `id` e a mesma estação pelas duas fontes.
- **`actors[].state_from`** é `{"source": "live" | "snapshot", "at", "age_s"}`: de onde o estado veio e com que idade. O
  `live` do topo é `{"status", "at", "age_s", "reason"}`.
- **A mudança chega ao `/api/state` em até 12 s**, mais o intervalo de quem pergunta. A ausência leva uma leitura a mais, e o
  posto pode mostrar «Não medido» por cerca de 1 s antes de «Ausente»: a segunda leitura chega perto dos 20 s em que o visto vence.

### O bloco `work`: o trabalho de cada posto (KG-vps-744)

O `/api/state` leva `work`, projetado por `scene_work.py`, só com `--operator`. Tudo é lido desta máquina: o servidor não
chama o `gh`, não faz fetch e não usa a rede. A forma está em `schema/scene-work.v1.schema.json`.

```json
{"sources": [{"kind": "card", "machine": null, "status": "measured", "at": "2026-12-26T15:15:18+00:00", "age_s": 135,
              "reason": "sem posto na cena: 2; desde quando o card está pronto não é medido"}],
 "items": [{"id": "528dae4ede0075d1", "kind": "card", "station": "sessions/hub", "actor": "hub", "ref": "X-12",
            "label": "[demo-hub] …", "state": "in_progress", "since": "2026-12-26T14:00:00Z"}],
 "totals": {"hub": {"in_progress": 1, "ready": 5, "prs": 0, "merged_24h": null}},
 "counted_at": {"hub--laptop": "hub"}}
```

| Fonte | De onde vem | O que entra em `items` |
|---|---|---|
| `card` | os caches do `baton-pulse.sh`, `wip-cache-<repo>.json` (em andamento) e `backlog-cache-<repo>.json` (prontos), mais os cards da queda por cota que ainda não subiram (`quota-fallback.py local.pending`); o que já está no provider (uuid, id ou título) não conta de novo | todos os `in_progress` e até 3 `ready` por posto, por prioridade |
| `pr` | o censo que a fonte `merge` do `calls` lê, com PR de qualquer responsável | todos os abertos do repo do posto |
| `merge` | `git log` de `origin/main` no checkout do posto, achado pelo `ownership.sh list` | os das últimas 24 h, até 3 por posto, o mais novo primeiro |

- **`id`** é opaco, com o mesmo sal do `calls`: único no bloco e estável entre leituras e reinícios.
- **`ref`** é o id do card, ou a URL https do PR (até 200 caracteres). O commit de merge sem PR leva o sha curto. O PR sem
  URL conhecida não entra, e a fonte sai `degraded`.
- **`state`:** card `in_progress` ou `ready`; PR `open` (`draft` está reservado: o censo não diz se é rascunho); merge
  `merged`. Card de estado desconhecido não entra, e a fonte sai `degraded`.
- **`since`** é desde quando o item está naquele estado, ou `null`. Hoje só o têm o merge e o card em andamento do provider.
- **`null` em `totals` é «não medido», nunca zero.** Sai `null` o total de card sem o provider ou sem o armazém local, ou com
  lista cortada ou torta; o de PR do repo que o censo não pediu ou não mediu; e o de merge do posto sem checkout no registro, com
  o `origin/main` atrasado, ou com
  commit comum em `origin/main` sem número de PR (não dá para saber se veio de um).
- **Dono do card:** o prefixo do título, e «[a/b]» vale para os dois. O rótulo do posto segue o pulso: a linha do
  `owners.tsv`, senão o nome do repo com e sem `onion-`, e `core` no checkout da fonte. A eles se somam os
  `owner_labels` do ator na cena. O que já é de outro posto por essa regra conta só nele, e a fonte sai `degraded` com o
  rótulo no `reason`. «Pronto» também é o do pulso, e a
  bancada compara as regras dos dois arquivos.
- **Item sem posto na cena** não entra: é contado no `reason` da fonte, e o do card nomeia os donos sem posto. O merge só entra no posto de
  mesmo repo. O PR também entra no posto da sessão dona, quando o repo dele não tem posto e o registro de posse diz de quem é;
  o total `prs` desse posto só sai com todos os repos dele no censo. Sem o registro lido, todo `prs` sai `null`.
- **A hora do `merge` é a da leitura mais velha entre os postos em dia.** Está em dia o posto cujo `origin/main` foi
  confirmado há até 25 min: por um fetch que trouxe o `main` (não conta o que falhou, o de outra branch, nem o por URL que não moveu `origin/main`) ou por um fetch
  ou push que o moveu. O atrasado fica com o total em `null`, é nomeado no `reason` e deixa a fonte `degraded`; todos
  atrasados, `stale`. Sem a leitura do GitHub (abaixo), o merge feito no forge só aparece depois de um fetch naquele checkout.
- **O `card` soma o provider e o armazém local** e leva o pior status dos dois. Com um deles sem leitura sai `unmeasured`:
  os itens do outro ficam, e `in_progress` e `ready` saem `null`.
- **Um repo conta num posto só**, e nada se soma duas vezes:

  | Postos do repo | Onde o trabalho sai |
  |---|---|
  | um nesta máquina, e outro em outra | no desta. O ator da outra não tem linha em `totals`: `counted_at` diz o ator em que o trabalho dele conta |
  | só um, em outra máquina | nele, com o que as fontes daqui sabem do repo |
  | dois nesta máquina, ou dois em outras e nenhum nesta | em nenhum: totais `null` e sem itens, porque não dá para saber de qual é |

- **`counted_at`** é opcional: `{"<id do ator de outra máquina>": "<id do ator onde o trabalho conta>"}`. Quem não o conhece segue
  mostrando «não medido» naquele posto. Os `owner_labels` do ator da outra máquina valem para o posto onde o
  trabalho conta, salvo se outro posto já tem o rótulo: aí ele conta só no outro, e a fonte sai `degraded`.
- **`sources[].machine` é quem mediu.** Aqui é sempre `null`, esta máquina, também para o posto de outra: os cards e os PRs
  vêm das mesmas fontes. O merge pede um clone do repo nesta máquina, no registro de posse; sem ele, `merged_24h` sai `null`.
  O PR de repo que o censo não mediu sai `null`. Nos dois casos o `reason` nomeia o posto.
- **Dois checkouts do mesmo remoto** contam os merges uma vez, no posto em dia ou no que tem o nome do remoto. O outro sai
  `null`, e o `reason` diz.
- **Fonte `stale` mantém os números:** são os últimos conhecidos. A tela mostra o estado da fonte ao lado do número.
- **O armazém local, o registro de posse e o `git log` são lidos em segundo plano**, no máximo uma vez por minuto e só com
  página aberta. O pedido não espera: até a primeira leitura acabar, `merge` e `card` saem `unmeasured`, com o
  motivo: a leitura em curso, a que falhou ou a que venceu.
- **Com o servidor do operador e a página aberta, o trabalho novo não espera o pulso** (KG-vps-762, `scene_live.py`). A lista
  completa a cada 10 min segue como rede, e dois avisos a adiantam:

  | O que mudou | Como se sabe | Em quanto tempo aparece |
  |---|---|---|
  | PR aberto, fechado ou mesclado | uma pergunta ao GitHub por repo com posto e clone nesta máquina, a cada 30 s, com `If-None-Match`. O 304 não gasta a cota | até 60 s |
  | card mudado pelo `tm.sh` | o `tm.sh` troca `${XDG_STATE_HOME:-~/.local/state}/onion/tm/changed`, e os cards são relidos, no máximo a cada 20 s | até 30 s |
  | card mudado à mão no provider | ninguém avisa | na próxima lista completa |

  - Avisam os verbos que mudam o que a cena mostra: criar card ou subtarefa, mudar estado, texto, prioridade ou prazo, arquivar,
    desarquivar e `sync`. Comentário não avisa.
  - Por repo, vale a leitura mais nova. O censo e o fetch só vencem a do GitHub quando são mais novos por mais de 2 min. O merge
    não se desfaz: os do git e os do GitHub se somam, um por PR.
  - A cada 10 min o repo é relido por inteiro, sem `If-None-Match`: o 304 fala da lista de PRs mexidos, não da de abertos. Medido com
    14 repos: 28 pedidos por volta, até 168 por hora de uma cota de 5.000, mais os dos PRs que mudarem.
  - Repo renomeado conta uma vez, com a URL do nome de hoje.
  - O `at` do `pr` é o da leitura mais velha entre as que estão na tela. Se sobrou item ou total do censo, valem a hora e o estado dele.
  - No repo lido no GitHub, o commit comum sem PR não deixa mais `merged_24h` em `null`. O merge feito à mão, sem PR, só aparece
    depois de um fetch, e o `reason` diz.
  - Falha, limite de taxa ou falta de rede: vale a última leitura, com a hora dela, e a espera dobra até 10 min. No limite de
    taxa sem prazo no cabeçalho, ninguém pergunta por 1 min, o mínimo que o GitHub pede.
    O `retry-after` e o `x-ratelimit-reset` param as perguntas de todos os repos.
  - São lidas até 10 páginas de 30 PRs mexidos em 24 h, e até 5 de 100 abertos. Passou disso, o total sai `null`.
- **Visão pública e `--demo`:** `items` e `totals` vazios, sem `counted_at`, as fontes `unmeasured`, e nenhuma delas é lida.
- **`--repo`** diz de que checkout são os caches. O padrão é o repo onde o servidor mora; fora de um git, `card` e
  `merge` saem `unmeasured`.

### O bloco `calls`: o que espera o maestro (KG-vps-543)

O `/api/state` leva `calls`, projetado por `scene_calls.py` das fontes que já existem. Quem desenha só lê: não chama o
`gh` e não guarda fila própria. A forma está em `schema/scene-calls.v1.schema.json`.

```json
{"sources": [
   {"kind": "session", "machine": null, "status": "measured", "at": "2026-12-24T03:45:38+00:00", "age_s": 3,
    "stale_after": 1500, "reason": "sessões vivas: 10; sem registro legível do sinal: 2"},
   {"kind": "ask", "machine": null, "status": "measured", "at": "2026-12-24T03:45:41+00:00", "age_s": 0,
    "stale_after": 1500, "reason": ""},
   {"kind": "merge", "machine": null, "status": "stale", "at": "2026-12-24T00:45:41+00:00", "age_s": 10800,
    "stale_after": 1500, "reason": "repos medidos: 2 de 2; o censo está velho"}],
 "items": [
   {"id": "528dae4ede0075d1", "kind": "ask", "station": "sessions/hub", "since": "2026-12-24T03:35:30Z", "state": "open"}]}
```

| Campo | Regra |
|---|---|
| `sources[].status` | `measured`, `degraded` (medido em parte), `stale` (acima do `stale_after`) ou `unmeasured`. Fonte ausente ou inválida é `unmeasured`, nunca uma lista vazia calada |
| `sources[].reason` | o motivo em pt-BR, sem idade: ela está em `age_s`, porque o motivo entra na revisão do `?sig=` |
| `sources[].machine` | `null` é esta máquina. A outra sai `machine-1` na visão pública e com o nome na do operador; as três classes dela saem `unmeasured` |
| `items[].kind` | `ask` (`maestro-ask.sh`, relido no máximo a cada 2,5 s no servidor), `merge` (só a linha do censo com actor `maestro-com-!`, e só dos repos cujo merge é do maestro; veja abaixo) ou `session` (a sessão viva parada numa pergunta ou permissão; veja abaixo) |
| `items[].id` | opaco, e diferente na visão pública, cujo id não fecha nada. O mesmo pedido mantém o id depois de o servidor reiniciar (KG-vps-612); a pergunta que muda de texto ou de opções, ou é solta e refeita, ganha outro: o sal fica em `call-id-salt`, 0600, na pasta do censo. Se o arquivo não serve (permissão frouxa, link, conteúdo torto), o servidor avisa no stderr e o id volta a durar só até reiniciar. Na `--demo` é sempre assim |
| `items[].station` | o posto desta máquina com o mesmo repo, ou `null`. O posto gerado pelo `discover` só sai ao operador, porque o id dele é o nome do repo |
| `items[].since` | na pergunta, quando foi reservada; no PR, a última atividade dele (`updatedAt`), ou `null`. Na visão pública, a do PR sai arredondada à hora, para baixo. Na sessão, desde quando ela espera, ou `null` sem registro |
| `items[].state` | `open`, ou `unconfirmed` na pergunta com o prazo vencido e na sessão em que o registro e a lista discordam |
| `items[].label` | **só** com `--operator`. O padrão é a visão pública, sem `label`. Na pergunta é só o texto dela (a chave, se não há texto): quem responde usa o `id` |
| `items[].options`, `items[].recommended`, `items[].card` | **só** com `--operator` e só na pergunta reservada com `--options-file`; sem isso, o campo não sai. `options` tem de 2 a 4 `{key, label, effect}`, `recommended` é a `key` de uma delas, e o `label` do item não as repete. Forma e resposta em [scene-projection.md](scene-projection.md) (SAC-1691) |

- **A frase «nada espera você» exige todas as fontes `measured` e zero item.** Fora disso, diga o que não foi medido.
- **Fonte velha mantém os itens:** é o último conhecido, com a hora em `at`.
- **Sessão ociosa com fila pronta não entra:** despachar é da batuta, e o ator dela não fica com `needs_you`.
- **O pedido acende o posto (KG-vps-634):** o servidor põe `needs_you` no ator do repo que tem item `open` de fonte
  `measured` ou `degraded` (com mais de um ator do repo no posto, o primeiro com sessão viva). A frase é uma só, sem tipo, repo, número nem texto do pedido. Item `unconfirmed`, de fonte
  velha ou sem posto não acende nada. O `state` e a classe medida do ator não mudam.
- **As idades entre redesenhos** vêm na resposta curta do `?sig=`, em `calls_ages`, na ordem de `sources`.
- **O estado do ator** pode vir da lista viva: veja o [bloco `live`](#o-bloco-live-o-estado-da-sessão-em-segundos-kg-vps-746).
- **O `--operator` rege o `calls`, o `work` e o `live`.** O resto do `/api/state` (títulos, estações e linhas dos atores) sai com ou
  sem ele; o que muda é o estado das sessões, que com ele vem da lista viva. Por isso a visão pública do `calls` não torna
  pública a resposta inteira. Para publicar, use o tour congelado (§5).
- **Linha `merge` com `actor` desconhecido** deixa a fonte `degraded`, com a contagem no motivo; o PR não vira item.
- **O que a SAC-1670 muda na visão pública** é só este bloco: quais PRs são pedido, o posto que eles acendem e o `reason` da
  fonte. O estado das sessões lá segue o retrato, sem a lista viva e sem o `parked.tsv`.
- **De quem é o merge (SAC-1670):** o censo diz que o PR de outro repo está verde, não quem o mescla. O arquivo
  `maestro-merge-repos.txt`, na pasta do censo, diz em que repos o merge é do maestro: um `dono/nome` por linha, sem
  distinguir maiúscula, `#` comenta. Só o PR desses repos vira pedido e acende o posto. O dos outros é contado no
  `reason` da fonte e segue no [bloco `work`](#o-bloco-work-o-trabalho-de-cada-posto-kg-vps-744) do posto. O arquivo só com
  comentário, ou vazio, quer dizer nenhum repo. Grave em outro nome na mesma pasta e renomeie (`mv`): a cena lê o arquivo a
  cada pedido, e um escrito pela metade esconderia pedidos.
  - **Sem o arquivo**, todo PR verde de outro repo é pedido, e o `reason` diz que ele falta.
  - **Repo que o censo não pede** em `foreign-repos.txt`, e que não é o próprio, nunca casa um PR: é contado no `reason`, e a
    fonte sai `degraded`. Os outros seguem valendo. Sem o `foreign-repos.txt`, nada é conferido.
  - **Arquivo que não se lê (link pendente também), ou com linha fora da forma** (`.git` no fim, comentário colado): todo PR verde de outro repo é pedido, e a fonte sai `degraded`
    com o motivo. O pedido a mais se vê na tela; o que falta, não.
- **Pasta de perguntas que o dono não pode abrir** (sem leitura ou sem execução) é `unmeasured`, nunca zero pergunta.
- **`--demo` não lê fonte real.** O tour público não leva `calls`.

**De onde vem `session`.** São duas leituras, e cada uma responde uma coisa:

- `claude agents --json`, a forma suportada de ler as sessões vivas, diz quem está viva e quem espera agora (`status` e
  `waitingFor`). O servidor a lê em segundo plano, no máximo uma vez a cada 10 s, e responde com a última leitura enquanto
  a nova corre. Sem leitura recente, o pedido espera no máximo 1 s. O comando tem teto de 3 s, e no teto cai o grupo de
  processos inteiro. Se ela falha, a fonte sai `unmeasured`. O `/api/scene` não a pede.
- O registro que o hook `session-waiting.sh` grava por sessão, em `${XDG_STATE_HOME:-~/.local/state}/onion/session-waiting/`,
  diz desde quando e por quê (`permission`, `question` ou `idle_input`). Ele nunca leva o texto da pergunta, do comando
  ou do prompt. Sem registro legível, o item sai com `since` nulo e a sessão entra na conta do `reason`; a fonte segue
  `measured`, porque a lista basta. O hook apaga o registro, e o temporário dele, sem escrita há mais de 7 dias.
  Com o disco cheio, ele apaga o registro que não conseguiu trocar: a falta é contada, e o velho mentiria.
- `degraded` fica para a entrada da lista ou o estado que o leitor não conhece, e para o registro que diz que espera com a
  lista em `busy` ou `idle`.
- **Texto de fora** (nome da sessão, `waitingFor`, pergunta, título do PR) entra no `label` sem caractere de controle, marca
  invisível nem surrogate solto, e cortado.

| Lista diz | Registro diz | Sai |
|---|---|---|
| `waiting` | qualquer coisa, ou nada | item `open` (`unconfirmed` quando é só um menu aberto, `dialog open`) |
| `busy` | espera permissão ou pergunta | item `unconfirmed` e fonte `degraded`: nenhum evento avisa que a permissão foi dada, e um comando longo tem essa cara |
| `idle` | espera permissão ou pergunta | nenhum item, e fonte `degraded`: os dois discordam |
| `idle` | outra coisa, ou nada | nenhum item; se terminou o turno e está no prompt, entra na conta do `reason` |

#### O campo `wait`: o que a sessão espera (KG-vps-861)

Só na visão do operador, e só na sessão desta máquina. As cinco chaves vêm sempre; a que não tem o que dizer é `null`.

| `waitingFor` na lista | `kind` | `options` |
|---|---|---|
| `permission prompt`, `sandbox request` | `permission` | o efeito do sim e o do não, sem ressalva no `why` |
| `input needed` | `question` | `null` |
| `dialog open` | `dialog`, ou o motivo do registro quando ele diz que a sessão pediu algo | `null` |
| não veio | o motivo do registro, ou `unknown` sem ele | `null` |
| `worker request`, ou qualquer outro | `unknown` | `null` |

- **Os valores** são os da [documentação do Claude Code](https://code.claude.com/docs/en/agent-view), lida em 2026-12-28. Só
  `input needed` e `dialog open` foram vistos numa sessão real. A documentação não explica `worker request`, e por isso ele é dúvida.
- **O comando e a pergunta não aparecem.** Nenhuma fonte da cena os traz: a lista só dá o tipo, e o registro do hook não os
  grava. O `what` diz isso. O texto cru do `waitingFor` não entra no `wait`.
- **`why`** é a ressalva, e com ela nunca há `options`. São dois casos, e os dois pedem um registro de pedido:
  - a lista não confirma a espera (nem `waiting` nem `blocked`: `busy`, `shell` ou um estado novo): o pedido pode já ter sido atendido;
  - a lista confirma a espera, mas não o motivo: o do registro pode ser de um pedido anterior.
- **O «sim» que libera mais do que a ação.** O terminal pode oferecê-lo, e o texto do «Sim» avisa: para um comando, ele grava uma regra
  no repo ([documentação das permissões](https://code.claude.com/docs/en/permissions)). Para edição de arquivo, vale até o fim da sessão;
  em alguns pedidos ele troca a sessão para o modo automático.
- **`where`** diz onde responder: no terminal da sessão ou, para a de fundo, no painel do `claude agents`, abrindo a sessão
  com a seta para a direita (a resposta escrita na prévia do painel não atende um pedido de licença). Leva o nome do repo, nunca
  a pasta nem o id; sem nome confiável (o `..` que um submódulo pode dar), diz só «no terminal da sessão». Com duas sessões no mesmo repo, o nome da sessão está no `label`.
- **A tela não autoriza nada.** O campo só explica.

**Espera de subagente:** só a apagam os eventos do próprio subagente e o `Stop` da conversa principal cuja lista
`background_tasks` não traz agente. `Interrupt` e `UserPromptSubmit` da principal não a apagam: um subagente de fundo pode
seguir esperando depois deles. O `SessionStart` com `source: resume` apaga só a espera da principal, e com `startup` ou
`clear` apaga todas. Até o próximo `Stop` sem agente, a fonte fica `degraded` com a lista em `idle` ou `busy`. Com a lista
em `waiting` o item aparece e a fonte sai `measured`, mas o motivo e a hora são os da espera mais antiga, que pode ser a do
subagente e não a da pergunta aberta.

**LIMITE:** a sessão que terminou o turno com uma pergunta em texto corrido conta como parada no prompt, não como
chamada. E só aparecem as sessões da pasta de configuração do usuário que roda o servidor.

O servidor não roda o censo de PRs: ele lê o último arquivo gravado. Quem o grava é o `baton-pulse.sh`
com `--pr-census`, pelo relógio de 10 min (`--snapshot --pr-census`) ou pela batida, com os repos de fora em
`foreign-repos.txt` na mesma pasta. À mão, troque o arquivo de uma vez:

```bash
d="${ONION_CALLS_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/onion/calls}"; mkdir -p "$d"
bash .claude/validation/decide-census.sh . --tsv --measure --foreign-repo <dono/nome> > "$d/.new" && mv "$d/.new" "$d/decide-latest.tsv"
```

**LIMITES:** sem rodada com `--pr-census` o arquivo envelhece (`stale` depois de 25 min), e sem ele a fonte `merge` sai `unmeasured`. O censo só vê
os repos pedidos em `--foreign-repo` (repetido conta uma vez, sem distinguir maiúscula). Sem nenhum, `merge` sai
`degraded`: o PR deste repo nunca entra, porque a sessão o mergeia, e a medição não podia trazer item.

## 5. O tour congelado

`scene_tour.py` grava numa pasta estática o estado daquele instante, com `frozen: true`, filtrado pela lista de
permissão (não é tudo o que o servidor serviria: veja o LIMITE no fim desta seção).

```bash
python3 -I .claude/utils/scene/scene_tour.py --demo --out <pasta>
python3 -I .claude/utils/scene/scene_tour.py --scene <cena.yaml> --tsv <pulse-latest.tsv> --out <pasta> [--members <members.yaml>]
```

O que ele faz, na ordem:

1. **Recusa a saída ruim:** `--out` link simbólico ou pasta com conteúdo saem rc 2.
2. **Lint da cena:** cena com defeito sai rc 1.
3. **Higiene por lista de permissão:** cada campo tem tipo em `SCENE_SPEC` e `STATE_SPEC`. Campo fora da lista é
   descartado e nomeado na saída. Valor fora da forma recusa. A `class` do ator só passa se for chave do
   `binding.map` dele. Texto livre com caminho de máquina, `..`, drive do Windows, e-mail, IPv4, URL ou token
   (`sk-`, `session_`, `ghp_`, `xox[abp]-`, `AKIA`) recusa com rc 1 e o campo nomeado.
4. **Cópia dos visores:** reescreve só os caminhos absolutos. Cada reescrita (`REWRITES`) é uma âncora que tem de
   casar uma vez; visor que mudou sem o gerador acompanhar sai rc 2. As páginas saem como `index.html` e `3d.html`.
   O CSP vai em `<meta>`, com `connect-src 'none'`. O `tour/tour-shim.js` responde `/api/scene` e `/api/state`
   pelo retrato.
5. **Varredura:** escreve numa pasta temporária irmã e roda nela o `.claude/validation/door-leak-scan.sh`, com o
   registro da federação (`docs/evolution/federation/members.yaml` por padrão, ou o `--members`; famílias
   `sub,word,home`) ou, sem registro legível, só `home`. Achado apaga a temporária e sai rc 1.
6. **Publica atômico:** só com tudo verde a temporária vira `--out`, por `os.replace`.

**LIMITE de hoje:** a lista de permissão não tem o `prop` e o `about` da estação, nem as ofertas de card
(`cards`, `cards_unnamed`, `cards_over`, `cards_measured`). O tour da demo descarta todos e diz isso na saída.
Por isso o tour público não desenha os objetos de cena, a legenda do tour não traz o ofício da estação e o hub
diz «ofertas não medidas neste retrato». Ao acrescentar um campo à cena ou ao estado, decida se ele entra na
lista de permissão, com tipo, e cubra no caso (t8) da família `scene_tour`.

## 6. Testar

### As três ferramentas

```bash
python3 -I .claude/utils/scene/scene_lint.py <cena.yaml>           # a cena
python3 -I .claude/utils/scene/scene_viewer_check.py [<viewer/>]   # a guarda estática dos visores
LC_ALL=C bash .claude/validation/lint-selftest.sh --families scene,scene_tour   # a bancada da cena: as DUAS famílias
```

A guarda do visor sai `viewer-check: <código> <arquivo>: <mensagem>` por defeito, com rc 0 ok, 1 defeito e 2
não mediu. Os códigos são `external-url`, `core-own-state`, `3d-own-state`, `shared-describe`, `shared-nav`,
`shared-verb`, `mobile-touch` e `3d-no-fallback`.

A bancada termina com o sumário. Conte a linha «Passaram : N». No sha c4f24cd6a a família `scene`
deu **«Passaram : 281»** e a `scene_tour` deu **11**, com «Pularam : 0» e «Falharam : 0». Os casos de navegador (r2, k7, z5, z8 e outros) precisam
de um navegador headless: `ONION_SCENE_BROWSER` aponta o binário; sem ele, a bancada procura o
`chrome-headless-shell` do Playwright e depois `chromium` ou `google-chrome` no PATH, e sem nenhum o caso sai
como pulo declarado.

### Onde ficam os casos

As famílias moram em `.claude/validation/lint-selftest.sh`: `run_scene_selftests` e `run_scene_tour_selftests`.
A linha `# selftest-covers:` no começo de cada família lista os arquivos que ela cobre. Mudou um arquivo da lista,
a bancada sabe qual família rodar.

### Como acrescentar um mutante

Todo caso novo vem em par: o código real passa, e um **mutante** (o código com o defeito plantado) reprova. Sem o
mutante, um caso verde pode não estar medindo nada.

Os mutantes da guarda `mobile-touch` (z7a a z7t) são o molde mais simples. Cada um é uma linha
`"<id>~<arquivo>~<âncora>~<troca>~<o que quebra>"`:

```bash
for mut in "z7a~scene.js~window.SceneCore.liveLine(cls, state, src.title~SceneCoreX.liveLine(cls, state, src.title~a faixa do 2D sem liveLine" \
           "z7g~scene.css~.stage { touch-action: none; }~.stage { }~o palco sem touch-action"; do
  IFS='~' read -r mid file anc sub why <<< "${mut}"
  _scene3d_viewer_copy "mut${mid}"
  if _scene3d_mutate "${sc}/viewer/${file}" "${sb}/mut${mid}/${file}" "${anc}" "${sub}"; then
    _scene3d_vc "${sb}/mut${mid}"
    if [ "${rc}" = "1" ] && grep -q "viewer-check: mobile-touch ${file}" <<< "${out}"; then record_pass "scene: (${mid}) mutante com ${why} reprova com mobile-touch (rc 1)"
    else record_fail "scene: (${mid})" "esperado rc 1 mobile-touch ${file}, veio rc=${rc}"; fi
  else record_fail "scene: (${mid})" "âncora não casou 1 vez no ${file}"; fi
done
```

As peças do molde, todas dentro de `run_scene_selftests`:

| Peça | O que faz |
|---|---|
| `_scene3d_viewer_copy <nome>` | copia o `viewer/` para uma pasta temporária da bancada |
| `_scene3d_mutate <fonte> <destino> <âncora> <troca>` | troca a âncora no arquivo copiado; a âncora tem de casar **exatamente uma vez**, senão o caso reprova (mutação não aplicada seria verde vazio) |
| `_scene3d_vc <pasta>` | roda a guarda do visor na pasta e guarda `rc` e `out` |
| `record_pass`, `record_fail`, `record_skip` | registram o resultado; o skip é sempre declarado com o motivo |

Passos:

1. Escolha uma âncora curta e única no arquivo real (confira com `grep -c`).
2. Escreva a troca que planta o defeito.
3. Diga, na frase, o que o mutante quebra.
4. Rode a família e confira que o «Passaram» subiu do número de casos novos.
5. Use um rótulo novo. Os rótulos já se repetem entre fatias (há dois (y1) a (y3) e dois (z1) a (z3)); não
   aumente a confusão.

Os outros moldes da família:

- **Lint:** uma cena da demo com **um** defeito plantado, escrita pelo bloco Python do começo da família, e o
  código esperado na saída.
- **Funções do `scene-core.js`:** um script de node que roda a função e imprime um resultado; o caso compara com
  uma string esperada, e cada mutante (como z6a a z6k) tem de mudar essa string.
- **Servidor:** sobe o servidor numa porta livre, sonda por `curl` ou socket cru e compara; o mutante de bind
  sobe em `127.0.0.2`, nunca em `0.0.0.0`.
- **Navegador:** roda o Chromium headless com `--dump-dom` e lê o DOM; sem navegador, `record_skip`.

### Antes do PR

```bash
bash .claude/validation/lint-artifacts.sh
LC_ALL=C bash .claude/validation/lint-selftest.sh --families scene,scene_tour
```

Atualize, no mesmo PR, a KB [scene-projection.md](scene-projection.md) (garantia ou limite novo), este manual
(campo, flag ou passo novo) e o mapa `docs/onion/scene-map.html`, que vive só no core (peça nova).
