# Projeção em cena: os rituais e os agentes de um adotante vistos como um lugar

> **Versão**: 2.0.0 | **Última atualização**: 2026-12-20 | **Categoria**: Conceitos
> Uma **cena** é a projeção, só leitura, de um estado que o Onion já mede (o pulso da batuta, por
> exemplo) num lugar com salas, estações e atores. O contrato é o **scene.v1**: a cena declara as
> fontes, os estados e o mapa de classe medida para estado. O visor só desenha o que o adaptador
> resolveu. Nada é escrito em lugar nenhum.

Esta KB diz **o que a cena é e o que ela garante**. Para usar, leia o
[manual de uso](scene-user-manual.md). Para criar uma cena, um adaptador ou um objeto novo, leia o
[manual de criação](scene-authoring-guide.md). O desenho das peças está no mapa
`docs/onion/scene-map.html` (no core: HTML autocontido, abre no navegador sem rede).

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 2.0.0 |
| **Data de Criação** | 2026-12-12 |
| **Última Atualização** | 2026-12-20 (KG-157: reorganizada por tema, com o mapa e os dois manuais; antes, uma seção por fatia, da 1 à 12, veja o «Histórico das fatias») |
| **Categoria** | Conceitos |
| **Grafo** | `docs/evolution/dissect/codetavern-factory-2026-12/codetavern-factory-2026-12.kg.yaml` (decisão `D_CODETAVERN_VERDICT`, molde `P_MOLD_SCENE_V1_VISUAL`) |
| **Origem** | SAC-1154, selado pelo maestro em 2026-12-12 («Selar e construir»); fatia 2 no SAC-1211; fatia 3 no KG-76 (card local do core, sobre o SAC-1225 e o SAC-1174); fatia 4 no KG-114 (card local do core, nós `I_STATIONS_AS_DATA`, `I_NEEDS_YOU_QUEUE`, `I_V_YOUR_MOVE_FIRST`, `I_V_ONE_STATUS_TWO_RENDERS`); fatia 5 no KG-115 (`I_V_CAMERA_PRESETS_AND_KEYS`, `I_V_MINIMAP_AS_2D`, `I_V_TRANSITION_CUES`); fatia 6 no KG-116 (`I_REVISION_CONDITIONAL_POLL`); fatia 7 no KG-123 (`D_SCENE_3D_EXTRAS_1219`, `I_FROZEN_SNAPSHOT_TOUR`); fatia 8 no KG-124 (`I_V_PROPS_AND_TOUR`, revisão premium itens 1 e 7, `D_SCENE_3D_PREMIUM_SLICES_1219`); fatia 9 no KG-125 (`I_SYNTH_AUDIO_NO_FILES`); fatia 10 no KG-128 (`D_SCENE_3D_PREMIUM_SLICES_1219`); fatia 11 no KG-129 (card local do core); fatia 12 no KG-130 (card local do core, resposta a `C_OBJ_3D_IS_AESTHETIC`) |
| **Referência dissecada** | `docs/evolution/dissect/codetavern-factory-2026-12/` (veredito: rejeitar o código, colher 5 padrões) |
| **Peças** | `.claude/utils/scene/` (schema, lint, adaptador, servidor, visores 2D e 3D, guarda do visor, gerador do tour) |
| **Bancada** | duas famílias de `.claude/validation/lint-selftest.sh`, rodadas juntas por `LC_ALL=C bash .claude/validation/lint-selftest.sh --families scene,scene_tour`: `scene` (`run_scene_selftests`, 281 casos verdes no sha c4f24cd6a, com mutantes) e `scene_tour` (`run_scene_tour_selftests`, 11: t1 a t10 e t3b); a lista por tema está em «Bancada», abaixo |

---

## 🎯 O padrão

Cinco padrões de valor, colhidos da referência e selados no grafo de dissecação:

1. **Uma só função de estado, várias formas de desenhar.** O adaptador resolve cada ator para
   `{state, sentence, attention, visual}`, e a figura, a dica, o painel, o rótulo de leitor de tela e
   a lista «Sua vez» leem esse mesmo objeto. São duas formas: o 2D (SVG, em `/`) e o 3D (WebGL, em `/3d`),
   e a guarda do visor reprova o 3D que tira a aparência de outro lugar.
2. **Linguagem corporal por estado.** Cada estado tem uma pose (`work`, `wave`, `rest`, `blocked`,
   `pass`, `fail`, `away`), uma cor e um selo. A cor de estado nunca repete a cor de uma estação nem a
   de outro estado (o lint reprova `state-color-reused-by-station` e `state-color-repeated`).
3. **«Sua vez» primeiro.** O topo mostra quantos atores esperam o dono (`needs_you`, que nasce de um pedido
   aberto) e quem são, e o botão «Seu próximo passo» leva ao primeiro.
4. **O ponto ao vivo nomeia a fonte atrasada.** Fica verde com o retrato fresco. Fica âmbar quando
   a fonte passou do `stale_after`, quando o retrato saiu degradado ou quando o servidor parou de
   responder, e nos três casos diz qual fonte e por quê. Fica vermelho na recusa. O velho vence o
   degradado: um retrato degradado que passa do `stale_after` sai «stale», com a degradação no motivo.
5. **Degradação.** Com `prefers-reduced-motion` não há animação, e com a aba oculta o polling cai
   de 4 s para 30 s. O retrato ausente vira «não medido» em todo ator, nunca uma cena vazia.

Mais o **verbo do 3D** (fatia 12, resposta à objeção `C_OBJ_3D_IS_AESTHETIC`, «o 3D não soma verbo ao
retrato»): três coisas que a cena faz e uma tabela não faz. O retrato velho escurece a sala; a oferta de
card viaja do hub até a sala; o foco guiado leva ao que espera o dono. As três saem de funções do
`scene-core.js`, as mesmas nos dois visores, e o 2D segue como queda.

## 🗺️ Mapa resumido

O fluxo, em uma linha: **retrato da batuta** (ou a demo) → **adaptador** → estado JSON →
**servidor local** → **visor 2D e 3D**. A cena (`scene.yaml`) passa antes pelo **lint**. O **gerador do
tour** congela o mesmo estado numa pasta estática. O desenho completo, com a tabela de arquivos, as
garantias por peça e onde ficam os testes, está em `docs/onion/scene-map.html` (no core: HTML autocontido, abre no navegador sem rede).

### As peças

| Peça | O que faz | Retorno |
|---|---|---|
| `schema/scene.v1.schema.json` | a forma (fonte única) | — |
| `scene_lint.py <cena> [--json]` | chave YAML repetida (`duplicate-key`), forma (o `$` do pattern é o do JSON Schema: id com `\n` final reprova) + regras nomeadas (`unknown-source`, `actor-without-binding`, `state-without-sentence`, `source-without-stale-after`, `state-color-reused-by-station`, `state-color-repeated`, `unknown-state`, `unknown-station`, `duplicate-id`, `unknown-kind`, `empty-match`, `unknown-class`, `attention-without-next`, `needs-you-without-attention`, `owner-state-from-measure`, `idle-state-as-working`); flag desconhecida é uso errado | 0 ok · 1 defeito · 2 não mediu |
| `adapter_baton_pulse.py <cena> [--tsv F]` | lê o `pulse-latest.tsv` com o cabeçalho conferido contra o `SNAPSHOT_HEADER` do `baton-pulse.sh`; sai degradado com a linha `measure/sessions` DEGRADED, com o `.meta` em rc=3, com o retrato truncado (sem a linha final `sha`) e com o `.meta` fora de UTF-8 (ignorado, a lacuna no motivo); um `.meta` de outra rodada (`state_sha` diferente) é ignorado; entrega por ator `next` e `needs_you`, o total `needs_you` e as ofertas de card | 0 (medido, degradado, stale ou não medido, no JSON) · 1 recusa de cabeçalho · 2 não mediu |
| `scene_server.py --scene <cena> [--tsv F] [--port N] \| --demo` | serve o visor em `127.0.0.1` (fixo; porta padrão 4180), recusa Host fora do loopback (403), pedido com zero ou dois cabeçalhos Host (400, KG-159) e todo método que não é GET/HEAD (405); o `/api/state` sempre responde (falha do adaptador vira «não medido» com o motivo); porta ocupada sai rc 2 com «NOT MEASURED»; cena com defeito no lint sai rc 1 | — · 1 cena com defeito · 2 porta que não abre ou uso errado |
| `scene_calls.py <cena> [--calls F] [--operator]` | o bloco `calls` do `/api/state`: o que espera o maestro, com fonte e idade (KG-vps-543); a visão pública é o padrão, sem `label`; o `--operator` rege este bloco, o `work` e o estado das sessões pela lista viva (KG-vps-746); com `maestro-merge-repos.txt` na pasta do censo, só o PR dos repos dele vira pedido (SAC-1670) | 0 projetado · 2 não mediu |
| `scene_work.py <cena> [--calls F] [--repo D] [--operator]` | o bloco `work` do `/api/state`: os cards, os PRs abertos e os merges das últimas 24 h de cada posto, com fonte e idade (KG-vps-744); sem `--operator` sai vazio e não lê fonte nenhuma; os visores desta pasta ainda não o desenham | 0 projetado · 2 não mediu |
| `viewer/` | o 2D em SVG (`/`), o 3D em WebGL (`/3d`) e o `scene-core.js` que os dois carregam | — |
| `scene_viewer_check.py [viewer/]` | guarda estática do visor: `external-url`, `core-own-state`, `3d-own-state`, `shared-describe`, `shared-nav`, `shared-verb`, `mobile-touch`, `3d-no-fallback` (o que cada uma pega está em «Garantias e limites») | 0 ok · 1 defeito · 2 não mediu |
| `scene_tour.py --demo \| --scene <cena> --tsv <F>`, `--out <pasta>` `[--members F]` + `tour/tour-shim.js` | o tour público por retrato congelado e higienizado | 0 pronto e varrido · 1 recusado · 2 não mediu |

## ▶️ Como rodar

```bash
# a demo, com cena e retrato sintéticos
python3 -I .claude/utils/scene/scene_server.py --demo
# a cena de verdade, lendo o retrato da batuta (pasta de estado padrão)
python3 -I .claude/utils/scene/scene_server.py --scene <sua-cena>.yaml
# o tour público congelado
python3 -I .claude/utils/scene/scene_tour.py --demo --out <pasta>
python3 -I .claude/utils/scene/scene_tour.py --scene <cena.yaml> --tsv <pulse-latest.tsv> --out <pasta>
```

Abra o endereço impresso (`http://127.0.0.1:4180/`) para o 2D, ou `/3d` no mesmo endereço para o 3D. Para ver de
outra máquina, use um túnel SSH (`ssh -L 4180:127.0.0.1:4180 <host>`): o servidor nunca escuta fora do loopback. O
passo a passo da tela, das teclas e dos problemas comuns está no [manual de uso](scene-user-manual.md).

### Como agendar o retrato (`--snapshot`)

A cena lê o retrato e **nunca roda o pulso**. Entre dois retratos, o servidor corrige o estado das sessões desta máquina
pela lista viva ([bloco `live`](scene-authoring-guide.md#o-bloco-live-o-estado-da-sessão-em-segundos-kg-vps-746)). Quem grava o retrato é o
`.claude/validation/baton-pulse.sh <repo> --snapshot`. Ele escreve `pulse-latest.tsv` e
`pulse-latest.meta` (0600) na pasta de estado da batuta (`${BATON_STATE_DIR}` ou
`${XDG_STATE_HOME:-~/.local/state}/onion/baton`). Desde o SAC-1521 o cabeçalho termina na coluna opcional `host`
(a máquina da sessão: o `host` que o peer declara vence o pid vivo em `/proc`, e o farol só preenche o vazio; vazia sem medida),
que o adaptador usa em `room_by: host`.

- **No core:** o relógio já existe, `ops/baton-pulse-timer.sh` (core-only). É um timer systemd de
  usuário que roda a cada 10 min e só mede com o checkout na `main`. Ligar o relógio é **ato do
  maestro** (MOAT): `! bash ops/baton-pulse-timer.sh status` (core-only), depois `install` (dry-run) e
  `install --apply`.
- **No adotante que não tem o `--snapshot`** (o hub, pelo testemunho registrado em `E_HUB_PULSE_ABSENT`: Onion f75412b, sem `--snapshot`):
  1. atualize o Onion do repo; o `--snapshot` chega com a atualização;
  2. agende a rodada por um relógio que o dono do repo controla, por exemplo um timer de usuário
     com o mesmo desenho (oneshot, `Nice=10`, a cada 10 min).
  Até lá, a cena mostra «não medido» com a razão, e isso é o comportamento certo.
- **Sem relógio nenhum:** rode o `--snapshot` à mão antes de abrir a cena. O ponto fica âmbar
  assim que o retrato passa do `stale_after` da fonte.

## 🧩 Como a cena funciona, por tema

### O estado e «o que espera você»

- **A próxima ação é dado, não render.** Cada estado pode declarar `next: {who, kind, label}` (`who` é `you`, `agent`
  ou `system`; `kind` é um slug como `review` ou `restart`; `label` é a frase da ação). A ação vem do estado porque o
  estado é o que se mede: o ator herda o `next` do estado em que o adaptador o resolveu.
- **Só um pedido chama o dono (KG-vps-634, 2026-12-24).** O maestro abriu um posto que dizia «Precisa de você: fila
  pronta» e não achou questão nenhuma: a classe ociosa com fila levava a `who: you`. Agora o lint reprova
  (`owner-state-from-measure`) todo estado com `who: you`, e quem acende o posto é o
  servidor, a partir dos pedidos abertos do `calls`. Sessão ociosa ou fora do ar é da batuta (`who: system`); `who: agent`
  nela reprova com `idle-state-as-working`, porque quem desenha lê `agent` como luz de trabalho.
- **`needs_you` é derivado, nunca escrito.** Quem marca o ator e soma o total é o servidor, no `light()`, pelo pedido aberto; o
  adaptador só chegaria a isso por um estado com `next.who == you`, que o lint reprova. O lint amarra os dois sinais: `attention` sem `next.who=you` reprova com `attention-without-next`, e
  `next.who=you` sem `attention` reprova com `needs-you-without-attention`, para que o sinal verde e a cápsula nunca divirjam.
- **Uma só função nos dois visores.** `viewer/scene-core.js` (`window.SceneCore`) tem `describe(a)` (classe `you`, `live`
  ou `idle`, a frase do estado e o rótulo da ação), `yourMove(actors)` (contagem, lista na ordem da cena e primeiro
  item), `factsOf` (o painel) e `renderYourMove` (cápsula, lista e o botão «Seu próximo passo»). O 2D e o 3D só o
  chamam; a guarda `shared-describe` barra quem derive a fila por conta própria. No 3D o botão também foca o ator.
- **Visto no navegador:** com duas perguntas vivas, o Chromium headless mostra «Sua vez 2» e «Seu próximo passo: Responder ao pedido»
  no 2D e no 3D (WebGL por SwiftShader, captura conferida). A bancada mede o mesmo DOM em `/` e `/3d` sem WebGL.
- **`unmeasured` não é mudança.** Quando a fonte some, o adaptador põe todo ator em `unmeasured`; `trackMoved` ignora esse
  estado e guarda o último medido (um `unmeasured` nunca vira o estado de referência, nem na entrada nem num ator novo),
  então a perda e a volta da medição não acendem `moved` nem piscam a fábrica inteira.
- **Painel em pt-BR.** O painel não mostra chave crua: a classe medida vira frase («Medido como: em atividade»), e só as
  colunas conhecidas entram, legíveis («Ociosa há 34 min», «Fila: 3 cards», «Detalhe», «Referência»); coluna e classe
  sem tradução não aparecem, e «Ociosa há» não aparece para quem está em atividade. Com o retrato não lido (fonte
  ausente ou recusada) o painel diz «Não medido: o retrato não foi lido» e nada do retrato; «sem linha no retrato» fica
  para o retrato lido em que o ator não casou nenhuma linha. A frase do estado aparece uma vez só, abaixo do título.

### O visor 3D

- **Biblioteca: nenhuma.** WebGL 1 cru com primitivas próprias (cubo, esfera e cilindro de poucos polígonos, luz
  difusa). A cena só precisa disso, e o three.js (MIT, padrão de mercado) traria ~700 KB de terceiro vendorizados
  num repo público, mais a conferência de integridade a cada subida. O three.js segue como caminho de subida se a
  cena pedir modelos, sombras ou texturas (decisão `D_SCENE_3D_PRIMITIVES` no grafo).
- **Salas e estações são caixas:** cada sala é uma faixa, cada estação um nicho com piso tingido e parede na cor
  dela. Cada ator tem uma pose por estado: `work` (bancada e ferramenta batendo), `wave` (braço acenando), `rest`
  (cabeça baixa), `blocked` (barreira amarela à frente), `pass` (visto verde), `fail` («!» vermelho piscando) e
  `away` (translúcido). A lâmpada sob o ator tem a cor do estado, e o anel verde marca a «sua vez».
- **Rótulos em HTML sobre o canvas** (o padrão do CSS2DRenderer, sem ele): focáveis, lidos pelo leitor de tela,
  abrem o mesmo painel do 2D.
- **O mesmo cabeçalho:** «Sua vez» no topo e o ponto ao vivo que nomeia a fonte atrasada.
- **Objeto de cena por estação.** A estação ganha dois campos opcionais: `prop`, de vocabulário fechado
  (`shelf` estante de ideias, `camera` câmera com a luz vermelha de ON AIR, `monitor` mesa com monitor, `antenna` mastro
  com parabólica, `rack` rack com luzes), e `about`, o ofício numa frase de até 90 caracteres. O lint recusa (`shape`) o
  `prop` de fora e o `about` longo. O 3D desenha o objeto no canto do fundo do nicho só com cubo, esfera e cilindro
  (`D_SCENE_3D_PRIMITIVES`), sem asset nem arquivo de modelo; estação sem `prop` não ganha objeto. O texto «ON AIR» não
  é desenhado (sem texto no WebGL): a luz vermelha diz o mesmo.
- **Custo de desenho, medido no Chromium com a demo:** 68 chamadas por quadro, das quais 29 são os quatro objetos e 2 a
  seta do próximo passo; antes eram 37. O palco expõe `data-draws` e `data-prop-draws` para a medida.
- **Para ver o WebGL num Chromium headless** (sem GPU), use o SwiftShader:
  `--use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader` (medido em 2026-12-14 com o
  `chrome-headless-shell` 1243 nas capturas do SAC-1211; a bancada não usa essas flags, porque só mede o caminho sem
  WebGL).

### Navegação, minimapa e o que mudou

- **Teclas, uma tabela só.** `SceneCore.keyAction(key, count)` devolve `station` (1–9, só até o número de estações),
  `all` (0), `walk` (WASD, maiúscula vale), `tour` (T), `sound` (M) e `guide` (G). O 2D foca a estação; o 3D **voa a
  câmera** até ela (700 ms, suavizado) ou ao chão inteiro, e o WASD anda o alvo da câmera, limitado ao chão (só no 3D).
  A câmera é `(tx, tz, k)`: alvo no chão e fração da distância do chão inteiro (`k = 1` é a vista de antes, `0.4` a
  estação). A tecla da estação (1–9) voa (ou foca, no 2D) e já abre o painel do primeiro ator dela; estação vazia só voa.
  As teclas exatas e o que cada uma faz estão no [manual de uso](scene-user-manual.md).
- **Minimapa 2D no canto do 3D.** `SceneCore.miniMap` monta as células (uma por estação, na grade sala × posição) e
  `renderMiniMap` as desenha num SVG `role="img"` com `aria-label` («Minimapa da fábrica: 4 estações, 2 esperam você»).
  A cor da célula é a identidade da estação; o contorno é o estado, pela **mesma `describe().c`** (you verde, live azul,
  idle sem realce). Clicar numa célula voa à estação, no fundo volta ao chão inteiro; a estação atual leva `cur`.
- **O que mudou vira sinal.** `SceneCore.trackMoved(prev, actors)` compara cada retrato com o anterior (id → estado):
  o 1º retrato não move ninguém, e o ator que mudou ganha a classe `moved` (até o próximo retrato) enquanto a estação
  dele **pisca na cor dela** (1,2 s: no 2D a classe `pulse`, no 3D o piso do nicho clareia; o 3D publica
  `data-pulses` no palco). Com `prefers-reduced-motion` não há pisca e a câmera **salta** em vez de voar; o `moved`
  estático segue dizendo o que mudou.
- **Corte seco.** Com `prefers-reduced-motion`, todo voo da câmera (tecla, minimapa, tour, foco guiado) vira corte seco
  (`SceneCore.planFlight`), e a seta e as luzes dos objetos ficam paradas.
- **O que espera você, no chão.** A estação do primeiro item da «Sua vez» ganha uma seta acima no 3D e uma seta e borda
  verdes no 2D, que flutuam e ficam paradas com reduced-motion.

### O tour guiado

- O botão «Tour» e a tecla T iniciam e param; Esc interrompe, e qualquer tecla de navegação (e, no 3D, o gesto de
  arrastar, rodar ou pinçar) toma o controle e para o tour; segurar o T não o liga e desliga em rajada (`e.repeat` é ignorado).
- O plano (`SceneCore.tourPlan`) abre no chão inteiro, para em cada estação e fecha: 180 s divididos pelas N+2 paradas,
  entre 8 s e 40 s cada, e o fecho limitado a 6 s. O total fica abaixo dos ~3 min pedidos até 21 estações: na demo de 4
  estações, 5 paradas de 30 s e o fecho de 6 s, 156 s. O botão 1,5× encurta cada parada.
- A legenda tem duas linhas em pt-BR: o número, o nome e o `about` da estação, e quem está lá agora pela mesma
  `describe`. O relógio (`SceneCore.makeTour`) é um só para os dois visores: no 3D cada parada voa a câmera, no 2D
  destaca a estação e mostra a legenda embaixo do chão, sem voo. Por ler só a cena e o retrato, o tour roda sobre
  qualquer retrato, o congelado incluso. `?tour=1` inicia o tour sozinho (quiosque, captura).

### O som

- **Sintetizado, sem arquivo.** O som sai do Web Audio (osciladores senoidais com envelope curto, volume baixo) em
  `SceneCore.makeAudio`; o pacote do visor não tem arquivo de áudio. Há três sons discretos: **chegada de estado novo**
  (dois tons subindo), **parada do tour** (um tom) e **mudança de classe de um ator** (dois tons descendo, e vence a
  chegada quando as duas acontecem no mesmo retrato).
- **Desligado por padrão, com chave.** O botão «Som: desligado/ligado» (`aria-pressed`) e a tecla **M** alternam, nos
  dois visores; a escolha fica no `localStorage` (`onion-scene-audio`) e volta na visita seguinte. Storage bloqueado não
  quebra: a escolha vale só naquela visita.
- **Nada toca antes do gesto.** O `AudioContext` só nasce depois de um gesto do usuário (qualquer `pointerdown` ou
  `keydown` arma o áudio; o clique no botão e a tecla M já são gesto). Com a escolha «ligado» guardada de uma visita
  anterior, o primeiro som só vem depois do primeiro gesto.
- **Movimento reduzido.** Com `prefers-reduced-motion` o som fica mudo, o botão diz «Som: ligado (mudo)» e avisa isso no `title`.
- **Uma lógica para os dois visores.** `trackClass` compara a classe (you, live, idle) com a do retrato anterior,
  `pickCue` escolhe o som e o primeiro retrato não toca nada, como o `trackMoved`; «unmeasured» não conta como mudança.

### O verbo do 3D: luz, ofertas de card e foco guiado

- **O retrato velho escurece a sala.** `SceneCore.lightOf(state, segundos desde a última resposta, servidor calado)`
  dá um nível de 0 a 1: o retrato fresco vale 1 e desce até 0,55 quando a idade chega ao `stale_after` da fonte; o
  degradado fica em 0,8 no máximo; `stale` vale 0,4; servidor calado, `unmeasured` e `refused`, 0,3. A idade cresce
  entre dois polls. `SceneCore.roomLights` põe no escuro a sala cujos atores estão todos sem linha no retrato. O 3D
  multiplica piso, paredes, hub e cards pelo nível; o 2D aplica `filter: brightness(var(--light))` por estação.
- **A oferta de card viaja do hub até a sala.** O adaptador lê as linhas `dispatch` do retrato, que são OFERTAS
  (o `DESPACHAR` do pulso), não atendimento: cada uma vira `state.cards[] = {id, to}`. A coluna repo da linha dispatch
  é o stag do `baton-pulse.sh` (`nome·sid8`); o `to` é o ator (binding `kind: session`, numa fonte cujo `adapter` é
  `baton-pulse`, qualquer que seja o nome dela) que casa a linha session ÚNICA daquele sid, ou `null` (sid ausente ou
  ambíguo). O nome da sessão não conta: duas sessões podem ter o mesmo nome. Só sai o id com forma de id
  (`PREFIXO-123`): o título pode carregar nome de cliente (REGRA 36) e o visor pode ser servido por túnel; pelo mesmo
  motivo o ator ligado a uma linha dispatch sai sem o `detail`. A linha com outra forma no ref vira `cards_unnamed`;
  acima do teto de 64 o excedente vira `cards_over` e entra no «+N».
- O hub de despacho é um piso fixo do visor, na frente da 1ª sala (fora do schema). `SceneCore.cardTrips` diz quais
  ids são novos desde o retrato anterior: só esses voam (o 1º retrato não move ninguém, e o card que muda de destino
  não voa de novo), e o retrato sem medida guarda a memória. `SceneCore.cardsView` mostra as 8 mais novas pela ordem
  de chegada e põe o resto em «+N fora da cena» no hub. Pela ordem do retrato, a oferta nova depois da 8ª nem seria
  desenhada (visto no navegador). O rótulo é «oferta: KG-x», um por pilha (`SceneCore.placeLabel`).
- **Ofertas não medidas.** O `baton-pulse.sh` só emite dispatch com `--self` (ou `CLAUDE_CODE_SESSION_ID`), e o
  retrato agendado (`--snapshot` do timer) roda sem nenhum dos dois: ele nunca traz ofertas. O TSV não diz se rodou com
  `--self`, então o adaptador só dá as ofertas por medidas (`cards_measured`) quando há ao menos uma linha dispatch, e
  sem elas o hub diz «ofertas não medidas neste retrato» (`SceneCore.hubNote`), nunca um zero.
- **Foco guiado.** A tecla G, o botão «Seu próximo passo» e os itens da lista «Sua vez» levam ao ator
  (`SceneCore.guide` dá o 1º que espera o dono). No 3D a câmera voa até a estação, as outras escurecem, um caminho se
  acende do hub até ela e o painel abre. No 2D a estação ganha `guided`, as outras esmaecem e a vista rola até ela.
  Esc desfaz. Só esses gestos mexem no foco do teclado.
- **Movimento reduzido.** Com `prefers-reduced-motion`, o card aparece direto no destino, a câmera salta e o caminho
  aparece inteiro; o 2D rola sem animação. Medido no Chrome do Windows por CDP (o Windows desta máquina já reporta
  `reduce`): com `no-preference` o card voa e pousa, com `reduce` não voa.

### Mouse, toque e celular

A conta fica no `scene-core.js`, e o `scene3d.js` só liga os eventos.

- **Mouse e toque na câmera.** Arrastar (mouse ou um dedo) desloca o alvo no chão (`SceneCore.camPan`: o chão segue o
  dedo, o eixo z é esticado pela inclinação da câmera, o alvo fica no mesmo limite do WASD). A roda e a pinça (dois
  dedos) mudam a distância (`SceneCore.camZoom`, entre 0,15 e 1,6 do chão inteiro; `wheelFactor` e `pinchFactor`). É
  manipulação direta, sem voo nem inércia: vale igual com movimento reduzido. O gesto corta o voo, o foco guiado e o
  tour, como o WASD. Os eventos são do PALCO, não do canvas: no celular os rótulos cobrem o chão e engoliam o gesto
  (visto no navegador). O arrasto só começa depois de 6 px; antes disso o toque num ator é o clique que abre o painel.
  O palco tem `touch-action: none` (o gesto é da cena, não da página).
- **Arrasto só com o botão esquerdo.** No mouse, só o botão esquerdo desloca a câmera; o direito e o do meio ficam
  com o navegador, e um movimento com o botão já solto (o `pointerup` engolido por um menu ou fora do palco) solta o
  ponteiro em vez de a câmera seguir o cursor.
- **Celular (≤ 480 px).** O cabeçalho esconde o texto das teclas e fica com o link do outro modo, e o «próximo passo»
  encolhe com reticências na linha do Tour e do 1× (medido: de 183 para 128 px a 390×844). A página do 3D é uma coluna
  da altura da tela (também no desktop: com o palco de altura fixa, o texto das teclas em 2 linhas empurrava o minimapa
  para baixo da dobra, medido a 1400×900), e o palco ocupa o resto. Em pé, o 3D enquadra pela LARGURA
  (`SceneCore.fitOf`: com a tela mais alta que larga, a profundidade se percorre arrastando). Os rótulos de ator e de
  estação cabem no vão projetado entre duas estações (`--colpx`, medido a cada quadro) e cortam com reticências; o texto
  inteiro segue no `aria-label` e no painel. O rótulo do hub sobe para cima da pilha quando a linha de ofertas desceria
  sobre ele. Nenhum texto fica abaixo de 12 px. O 2D fica na escala 1 e rola de lado (o `viewBox` encolhido punha o
  texto em 6 px). O minimapa encolhe para 128 px e continua visível.
- **Painel sobreposto.** No 3D de desktop o painel do ator flutua sobre o palco, que não encolhe ao abri-lo
  (`body.three .panel`); no 2D de desktop o chão segue encolhendo, porque o painel sobreposto cobriria as estações da
  direita. No celular ele é uma gaveta no rodapé, com até 55% da altura.
- **Ordem do Tab.** O 1º Tab da página, com o foco ainda no body, vai ao 1º ator (`SceneCore.firstTab`); Shift+Tab a
  partir dele volta ao cabeçalho pela ordem do DOM. O h1 nunca entra no foco.
- **Resumo de uma linha.** A faixa do ponto ao vivo é uma linha só: veredito, fonte e hora (`SceneCore.liveLine`, a
  mesma nos dois visores). O motivo inteiro vai ao `title` do ponto e a um texto só para o leitor de tela
  (`#live-detail`), nunca à faixa. No recusado e no não medido a faixa leva só a 1ª oração do motivo, cortada em 48
  caracteres.
- **Medido no Chrome do Windows por CDP**, a 1400×900 e a 390×844 com toque emulado: a faixa tem 21 px de altura, uma
  linha, com o motivo no detalhe; o 1º Tab vai ao 1º ator, e o h1 fica fora do foco; o painel no desktop é `absolute` e
  o palco fica com os mesmos 1360 px, no celular é gaveta de 0 a 390 px colada no rodapé; o arrasto, a roda, o dedo e a
  pinça movem a câmera, com `reduce` também, e a página não rola; o toque curto num ator abre o painel, e o arrasto que
  começa nele só move a câmera; no celular, o menor texto tem 12 px no 3D e no 2D, o minimapa fica dentro da tela e as
  estações cabem na largura.

### O servidor: polling, cache e o estado da tela

- **Polling condicional por revisão.** O visor manda `GET /api/state?sig=<revisão>`. Se a revisão é a atual, o servidor
  responde `{"same": true, "age_s": N, "calls_ages": [...]}`: nenhum corpo de estado, só a idade do retrato, que a frase
  ao vivo usa, e a de cada fonte do [`calls`](scene-authoring-guide.md#o-bloco-calls-o-que-espera-o-maestro-kg-vps-543). Com
  `sig` diferente ou ausente, a resposta é o estado inteiro, com a revisão nova em `rev`. O parâmetro se chama `sig` e o
  campo da resposta continua `rev`; o `?rev=` antigo não é mais lido, e uma aba velha que ainda o mande recebe o estado
  inteiro a cada pedido, sem quebrar.
- **Por que o same não leva `status`.** A revisão cobre a rev, o status e a hora do retrato, e o `calls` sem as idades: status novo muda a revisão,
  então o ramo same nunca esconde um status. Medido no demo: 31 bytes contra 2064 do estado inteiro.
- **Ritmo e luz âmbar.** 4 s com a aba visível e 30 s com ela oculta, nos dois visores. Toda resposta 200, o same
  inclusive, renova o `lastOk`; a queda do servidor cai no `catch` e não renova, e depois de 60 s (`LATE_MS`) o ponto
  fica âmbar com «Servidor calado há mais de 1 min».
- **Cache.** Os arquivos do visor e o `/api/scene` levam ETag forte (sha256 do corpo como vai) e `Cache-Control:
  no-cache`: o navegador revalida, e o `If-None-Match` igual recebe 304 sem corpo. Com `Accept-Encoding: gzip`
  (sem `q=0`) e corpo de 256 bytes ou mais, o corpo vai comprimido, com ETag próprio (sufixo `-gz`) e `Vary:
  Accept-Encoding`. O `/api/state` segue `no-store` e sem ETag: o polling condicional dele é o `?sig=`.
- **Atalho.** `/index3d.html` responde 301 para `/3d`, com a query, para o link antigo não dar 404.
- **A lista única dos cards (`GET /api/work/cards`, SAC-1696).** Só com `--operator`: sem ele, e na `--demo`, a resposta é a de rota
  desconhecida, byte a byte, e nada é lido. Traz todos os cards abertos do provider e do armazém local (`kg`), com ou sem posto,
  com ou sem dono. O card local que já subiu sai uma vez, pelo id do provider: só o id em comum os funde, e título igual não (o
  `/api/state` ainda funde por título). O card só declarado por uma sessão, que nenhuma das duas fontes trouxe (o `KG-5` de outro
  repo, por exemplo), **não** entra aqui, e segue no `/api/state`.

  ```json
  {"rev": "…", "as_of": "2026-12-27T17:24:24Z", "total": 1, "truncated": false,
   "sources": [{"id": "linear", "status": "measured", "as_of": "2026-12-27T17:24:24Z"},
               {"id": "kg", "status": "measured", "as_of": "2026-12-27T17:31:44Z"},
               {"id": "seats", "status": "measured", "as_of": "2026-12-27T17:31:44Z"},
               {"id": "cycle", "status": "degraded", "as_of": "2026-12-27T17:31:50Z", "unreadable": 1}],
   "items": [{"ref": "SAC-1", "title": "[core] exemplo", "state": "in_progress", "priority": 2, "station": "sala/posto",
              "since": "2026-12-27T15:00:00Z", "url": "https://linear.app/…", "stage": "work"}]}
  ```

  A forma está em `schema/scene-work.v1.schema.json`, em `$defs.card_list`. A lista é aberta: campo ou fonte nova é aditiva, e quem
  não a conhece a ignora.

  - **`state`:** `in_progress` e `ready`, como no `work`, e `waiting`, o card aberto que espera alguém ou uma data (o `work` não o mostra).
  - **`station`:** o posto, com a regra do `/api/state`, também para o card que uma sessão viva declarou. Com dois postos ou mais (dois
    donos, o repo com dois postos, duas sessões) sai `null`, e `stations` traz todos; fora disso, `stations` não sai. O card declarado
    por sessão viva de repo sem posto na cena sai `in_progress`, com `station` null e sem marca.
  - **`seat_unmeasured: true`:** a falha de leitura, ou a disputa, pode mudar o posto deste card. Sai com `station` null e com o estado e
    a hora que o provider diz; nos outros cards o campo não aparece. Sem ele e sem `stations`, `station` null quer dizer «sem posto na cena».
  - **A fonte `seats`:** o posto nasce não medido. Ela só é `measured` quando todas as leituras da tabela terminaram bem, e `stale` se
    um retrato está velho e o resto foi lido. Com alguma falha é `degraded`, e `unmeasured` se nem retrato, nem sessões, nem rótulos,
    nem posse se leram. Não mexe no `total` nem no `as_of` de fora. Tudo mora na classe `SeatReads` (`scene_work.py`): leitura nova
    que decida posto se anota ali, e a que falha sem regra própria tira o posto de todo card com dono.

    | O que falhou | Card que sai com `seat_unmeasured` |
    |---|---|
    | retrato desta máquina: ausente, recusado, cortado ou sem as sessões medidas | todo card com dono, menos o declarado por sessão viva; com `discover`, também o declarado cujo repo ficou sem posto (segue `in_progress`) |
    | retrato de outra máquina | o do dono sem posto nesta |
    | lista de sessões vivas | o declarado há menos de 24 h por sessão que não se sabe se vive |
    | registro de card, ou a lista deles | nenhum: não se sabe que card é, e só a fonte o diz |
    | pasta de uma sessão viva (o `.git` não se lê) | o declarado por ela |
    | `owners.tsv`, inteiro ou uma linha | todo card com dono, menos o declarado por sessão viva |
    | registro de posse (`members.yaml`, lista privada) | o do dono cujo rótulo o `owners.tsv` dá pelo caminho da pasta |
    | `.onion-version` | o do dono `core` |
    | `owner_labels` que já é de outro posto | o desse dono |

    A lista de sessões e a posse são lidas em segundo plano: até a primeira leitura chegar, valem as linhas delas.
  - **`stage` (opcional, SAC-1704):** a etapa do ciclo que o card **deve** agora, a primeira ainda não aceita: `collect`, `refine`,
    `start`, `task`, `validate-task`, `work`, `task-check`, `pre-pr`, `pr` ou `done`. É a lista do `engineer-cycle.sh`, e a bancada a
    compara com o `describe-json` dele. Vem do estado que o motor grava em `.claude/sessions/_cycle/<CARD>.json`,
    no checkout do core ou no de outro repo do registro de posse, e só o nome da etapa sai dali. A worktree conta como o checkout
    principal dela. Com ciclo em mais de um repo, vale o do repo do posto do card; se o posto não aponta um só, o campo não sai.
    Card sem ciclo gravado não leva o campo. O ciclo do id próprio do card vem primeiro, em qualquer repo; o do id local (`KG-<n>`) do
    card que já subiu só vale na falta dele e só no core, que é quem o numera. Com ciclo num repo só, vale esse. A exceção é o
    card que só tem o `KG-<n>`, que cada armazém numera por si: se o único ciclo está num repo que não é o core nem o do posto do card, pode ser outro
    card, e o campo não sai. Limite: sem posto único não há o que contradizer, e o ciclo achado vale.
    **`done` sozinho** diz que o PR foi aceito e falta o merge. **Com `cycle_closed: true`** (opcional, ausente nos outros casos), o
    ciclo todo foi aceito e o card segue aberto.
    A conta mora numa função só, `cycle_stage`, e a escolha da pasta noutra, `CycleHomes.of` (`scene_work.py`).
  - **A fonte `cycle`:** `degraded` com `unreadable`, o número de cards da lista cujo ciclo gravado não se lê ou tem forma
    desconhecida (eles saem sem `stage`), ou com `ambiguous`, o número de cards com ciclo em mais de um repo e sem posto que decida, ou com o `KG-<n>` contradito pelo posto. Também
    `degraded` se uma pasta de ciclos existe e não se lê, ou se o registro de posse não se leu inteiro; `unmeasured` se nenhuma se
    lê. Checkout sem a pasta não é falha. Não mexe no `total` nem no
    `as_of` de fora.
  - **`priority`:** a do provider, de 0 (sem prioridade) a 4; `null` se não veio. **`url`:** só `https`, no endereço do provider ativo e sem aspas, `<`, `>`, espaço ou barra invertida; senão `null`.
  - **`sources[].status`:** `measured`, `degraded`, `stale` ou `unmeasured`, como nos outros blocos. A fonte que falhou segue com a última
    leitura boa deste processo e a hora dela. O `id` do provider é `provider` quando ele não é Linear nem ClickUp. O `as_of` de fora é o da leitura de cards mais velha.
  - **`total`** é `null` quando falta, falhou ou veio em parte alguma leitura; `truncated` diz que o teto cortou a lista do provider.
  - **`?sig=<rev>`** igual responde `{"same": true, "age_s": N, "ages": {"linear": N, "kg": N, "seats": N, "cycle": N}}`. A hora da leitura não muda a `rev`.
  - **Leituras:** as mesmas do `work`. A rota não pergunta ao provider nem acorda os avisos: quem os mantém é a página que lê o `/api/state`.
  - **Limite:** o posto que só a lista viva conhece (sessão aberta depois do último retrato) aparece depois do primeiro `/api/state`;
    quem pede só esta rota o vê sem posto até o retrato seguinte.
- **As entregas de hoje (`GET /api/work/deliveries`, SAC-1704).** Só com `--operator`, como a lista dos cards: sem ele, e na `--demo`, é
  a rota desconhecida. Traz os PRs mesclados hoje nos repos dos postos da cena, todos, o mais novo antes.

  ```json
  {"rev": "…", "day": "2026-12-27", "utc_offset": "-03:00", "measured_at": "2026-12-27T17:31:44Z", "seats_known": true, "total": null,
   "sources": [{"station": "sala/a", "status": "measured", "as_of": "2026-12-27T17:30:02Z", "age_s": 108, "total": 1, "reason": ""},
               {"station": "sala/b", "status": "unmeasured", "as_of": null, "age_s": null, "total": null,
                "reason": "o origin/main do checkout não pôde ser lido"}],
   "items": [{"station": "sala/a", "number": 12, "title": "feat: exemplo (SAC-1)", "at": "2026-12-27T15:00:00Z",
              "url": "https://github.com/…/pull/12", "card": "SAC-1"}]}
  ```

  - **De onde vem:** do `git log` de `origin/main` no checkout de cada posto, lido em segundo plano pelo bloco `work`. Sem rede, sem
    GitHub e sem fetch: o merge feito no forge aparece depois do próximo fetch daquele checkout. Entre a meia-noite de Brasília e o
    primeiro fetch do dia, o posto sai `degraded` com `total: null`: ainda não se leu o dia, e isso não é zero. Conta o «Merge pull request #N» e o
    squash «título (#N)», como no `work`.
  - **Hoje** é o dia de Brasília (UTC-3), de meia-noite a meia-noite, também com `BATON_TZ` em outro fuso. `measured_at` é a hora em
    que o git foi lido; `as_of` e `age_s` dizem quando o `origin/main` do posto foi confirmado pela última vez.
  - **O que falta** sai na fonte do posto, com o motivo e `total` null, e deixa null o `total` de fora: checkout ausente ou ilegível
    (`unmeasured`), `origin/main` atrasado (`stale`), commit de hoje sem número de PR ou leitura cortada no teto (`degraded`). Os itens
    lidos ficam. `seats_known: false` diz que um retrato não se leu e pode faltar posto.
  - **`card`** (opcional) é o primeiro id citado no título, senão no ramo, com prefixo que as listas de cards conhecem. O `KG-<n>` é
    numerado por repo: é o do repo da entrega.
  - **`stations`** só sai com mais de um posto (dois postos do repo, ou dois checkouts do mesmo remoto), e aí `station` é null: a
    entrega conta uma vez.
  - **`?sig=<rev>`** igual responde `{"same": true, "age_s": N, "ages": {"<posto>": N}}`. A forma está em `$defs.deliveries` do schema.
- **As previsões (`GET /api/work/forecasts`, KG-vps-867).** Só com `--operator`, como as duas acima. Traz a faixa de hora prometida ao
  maestro para cada card, do registro local que o `scene_forecasts.py` grava.

  ```json
  {"rev": "…", "status": "measured", "as_of": "2026-12-28T05:30:00Z", "reason": "", "unreadable": 0,
   "items": [{"ref": "KG-1", "title": "Exemplo", "from": "2026-12-28T06:00:00Z", "until": "2026-12-28T06:40:00Z",
              "said_at": "2026-12-28T04:57:00Z", "by": "core", "cause": "a revisão achou um erro", "moved": 1,
              "first": {"from": "2026-12-28T05:15:00Z", "until": "2026-12-28T06:00:00Z"}, "done_at": null, "overdue": false}]}
  ```

  - **Quem grava** é o dono da cena, na máquina que a serve: `scene_forecasts.py add <ref> --from <hora> --until <hora> --by <quem>`, e
    `done <ref> --by <quem>` na entrega. A hora leva fuso. Trocar a hora exige `--cause`.
  - **O registro** só cresce: `${XDG_STATE_HOME:-~/.local/state}/onion/forecasts/forecasts.jsonl`, 0600, fora do repo. A pasta que a peça
    cria nasce 0700, e a padrão que já existe mais aberta é fechada na gravação. A pasta que o `ONION_FORECASTS_DIR` aponta e já existe pode
    ser de outros: a peça não muda o modo dela. A previsão nova do mesmo card substitui a que valia; `moved` conta as trocas e `first`
    guarda a primeira.
  - **A entrega** fica na resposta por 30 dias, com `done_at` ao lado da faixa. **Se o card reabre** (outra previsão depois da entrega), começa um
    ciclo novo: a entrega anterior sai da resposta na hora e fica só no arquivo. A previsão vencida sem entrega continua, com `overdue: true`.
  - **Recusa** sem gravar, e sem criar o registro: hora sem fuso, `from` depois de `until` ou mais de um dia antes de quando a previsão foi
    dada, `until` que já passou, texto vazio ou longo demais (`title` 200, `by` 60, `cause` 300), texto com caminho absoluto de máquina, `by`
    com id de sessão (UUID), troca igual à que vale, entrega sem previsão aberta, no futuro ou antes da previsão. A linha escrita à mão que
    quebra a forma, o `from` ou o texto conta como ilegível.
  - **`title`, `by` e `cause` são texto puro.** Caractere de controle ou invisível sai antes de gravar, mas HTML fica como veio: a tela
    escreve os três como texto (`textContent`), nunca como marcação.
  - **O que falta** sai no `status`: `absent` (ninguém registrou nada), `degraded` (linhas ilegíveis, contadas em `unreadable`; as boas
    ficam) e `unmeasured` (o registro não se lê). Nenhum deles quer dizer «nada previsto».
  - **Limites:** a hora é a que alguém deu, nunca calculada; o card não é conferido no provider; a data do provider (`dueDate`) não entra
    aqui. A previsão não é espera ([doutrina da data](../../../.claude/commands/common/prompts/commitment-date-doctrine.md)).
  - **`?sig=<rev>`** igual responde `{"same": true, "as_of": "<hora>"}`. A forma está em `schema/scene-forecasts.v1.schema.json`.
- **O histórico das etapas (`GET /api/work/stages`, SAC-1705).** Só com `--operator`; sem ele, e na `--demo`, é a rota desconhecida.
  Traz cada mudança de etapa dos cards nos últimos 14 dias, a mais nova antes, inclusive a dos cards já fechados.

  ```json
  {"rev": "…", "as_of": "2026-12-27T23:10:00Z", "days": 14, "houses_known": true,
   "sources": [{"house": "casa-a", "status": "measured", "total": 1, "reason": ""},
               {"house": "casa-b", "status": "unmeasured", "total": null, "reason": "sem ciclo gravado"}],
   "items": [{"card": "SAC-1", "house": "casa-a", "from": "work", "to": "task-check", "at": "2026-12-27T20:58Z"}],
   "wip": {"status": "measured", "warn_from": 4, "over_above": 5}}
  ```

  - **De onde vem:** dos ciclos que o `engineer-cycle.sh` grava em cada casa, os mesmos do `stage` da lista. A mudança é o aceite de uma
    etapa: `from` é a aceita, `to` a seguinte da régua, e `to` null diz que o ciclo fechou. `at` é UTC, ao minuto.
  - **A casa** de um card do provider é a que a lista escolhe (`CycleHomes.of`). O `KG-<n>` é numerado por casa: em duas casas são dois
    cards, e a chave é `card` com `house`. O ciclo corrido pelo id local sai com o id do card que já subiu, se ele está na lista de abertos.
  - **O que falta:** casa sem ciclo gravado sai `unmeasured`, com `total` null, nunca zero; zero é de casa com ciclo e sem mudança na janela.
    Arquivo que não se lê, de forma desconhecida ou com hora ilegível ou futura conta em `unreadable`; card fechado com ciclo em duas
    casas, sem posto que decida, conta em `ambiguous`. Os dois deixam a casa `degraded` e o total null, e o resto fica. O defeito
    mais velho que a janela não conta. Casa sem sessão dona no registro de posse, com ciclo gravado ou com pasta de ciclos que não se lê, sai `unmeasured`, com o motivo, e o
    ciclo dela não é lido. `houses_known: false` diz que há casa assim, que o registro não se leu inteiro ou que uma pasta de ciclos não
    se lê.
  - **`wip`** é a faixa de cards em andamento por dono: avisa a partir de `warn_from`, estoura acima de `over_above`. Os números são lidos do
    `baton-pulse.sh`, com `BATON_WIP_WARN` e `BATON_WIP_CAP` do ambiente do servidor. Se o pulso roda com outro ambiente, os dois podem diferir.
  - **Limite:** o motor só guarda o último aceite de cada etapa. A volta de etapa (`rewind`) e o aceite que ela desfez não aparecem.
  - **`?sig=<rev>`** igual responde `{"same": true, "as_of": "…"}`. A forma está em `$defs.stage_history` do schema.
- **O estado da tela.** O `/api/state` diz ao visor o que desenhar em `view`: `error` (retrato recusado, ou o
  adaptador falhou), `empty` (a cena sem ator, ou nenhum ator casou uma linha do retrato) ou `ready`, com o motivo em
  pt-BR em `view_reason`. O `error` vence o `empty`. O «carregando» é do visor (antes da 1ª resposta). Os visores ainda
  não desenham uma tela própria para o `view`: essa é a parte 2 da fatia 11, ainda aberta.
- **Arquivo do visor ausente.** Responde 500 com um JSON curto que nomeia o arquivo, com o CSP, em vez de fechar a
  conexão sem resposta.

### O tour público por retrato congelado

Decisão do maestro `D_SCENE_3D_EXTRAS_1219`, nó `I_FROZEN_SNAPSHOT_TOUR`. O tour mostra a cena (2D e 3D) a quem não
roda o core: uma pasta estática que abre sem servidor, inclusive por `file://`.

- **Retrato congelado:** o gerador grava em `tour-data.js` o estado de `/api/scene` e `/api/state` naquele instante,
  com `frozen: true`, depois de passar pela lista de permissão. Não é tudo o que o `scene_server.py` serviria: a lista
  descarta o que não nomeia (veja o LIMITE da lista de permissão, abaixo). Os dois visores leem o `frozen` e mostram «Retrato congelado em
  <data>» no lugar do veredito de frescor, sem o âmbar de atraso; o aviso no topo diz que nada ali é ao vivo. É o único
  toque do tour nos visores.
- **Shim** (`tour/tour-shim.js`): GET (ou HEAD) de `/api/scene` e `/api/state` na MESMA origem da página (o caminho
  absoluto que os visores usam ou o relativo à pasta do tour) responde pelo retrato; outra origem, outro caminho ou
  outro GET dá 404; todo outro método (POST, PUT, DELETE) devolve 405 com `{"ok": false}`; o `EventSource` é um stub que
  nasce fechado e nunca conecta. O CSP da página, em `<meta>`, traz `connect-src 'none'`: nem um visor futuro consegue
  buscar na rede.
- **Higiene por lista de permissão:** cada campo do retrato tem tipo declarado (`SCENE_SPEC`, `STATE_SPEC`); campo fora
  da lista é descartado e nomeado na saída (a linha crua do pulso, `row`, sai assim); valor fora da forma (id, cor,
  data, enum) recusa; o `class` de cada ator só passa se for chave do `binding.map` dele. O texto livre (título, frase,
  rótulo, motivo, `about` da estação) recusa com rc 1 e o campo nomeado se casar caminho de máquina (inclusive `~/`,
  `~conta` e qualquer caminho absoluto de 2+ segmentos, como `/opt/x`), `..` como segmento de caminho, drive do Windows,
  e-mail, IPv4, IPv6, URL, JWT ou token (`sk-`, `sk_live_`/`sk_test_`, `session_`, `gh[pousr]_`, `github_pat_`,
  `xox[abp]-`, `AKIA`); texto comum como «Carregando... ~5 min», «2D/3D» e «12:30:45» passa. A estação leva `prop` e
  `about` (KG-159); das ofertas vão só as contagens (`cards_over` soma as ofertas, a lista `cards` é descartada).
- **Varredura das portas:** o gerador escreve numa pasta temporária irmã e roda nela o `door-leak-scan.sh` (o passo 5a
  da publicação), com o registro da federação (famílias `sub,word,home`) ou, sem registro legível, só `home`, e diz
  qual na saída. Achado apaga a temporária e sai rc 1; só com tudo verde a temporária vira `--out` (`os.replace`), e
  falha no meio nunca deixa pasta parcial; a pasta publicada leva o modo do umask (o 0700 do `mkdtemp` não chega ao
  destino). `--out` que é link simbólico recusa com rc 2, e `--out` que existe e não está vazia também.
- **Visores:** fora o `frozen`, o tour copia os visores de `viewer/` e reescreve só os caminhos absolutos
  (`/scene.css`, `/3d`, `/`, `/?3d=`). Cada reescrita é uma âncora que tem de casar exatamente uma vez; visor que mudou
  sem o gerador acompanhar sai rc 2, nunca um tour que aponta para o servidor.

### Descoberta de estações (`discover`, SAC-1513)

Uma cena com o bloco opcional `discover` ganha uma estação e um ator por sessão do retrato, sem editar o YAML:

```yaml
discover:
  source: baton-pulse          # fonte de adapter baton-pulse
  kind: session                # só session, por ora
  key: repo                    # a coluna que identifica a estação
  room_by: host                # opcional: a coluna host manda para a sala do host
  room_default: nucleo         # sala das estações sem host
  prop_cycle: [monitor, rack]  # ou prop: monitor
  map: {ACTIVE: working, IDLE_NO_QUEUE: idle}
  functions: {demo-hub: signal-hub}  # opcional: chave da descoberta → função da estação
  absent_after: 3600           # segundos até quem sumiu sair da cena
```

- **Função da estação (`function` e `functions`, KG-vps-504):** a cena diz só **qual** é a função, num slug
  (`^[a-z0-9][a-z0-9-]*$`, até 40 caracteres); quem lê a cena decide o objeto e a frase. A estação declarada leva
  `function`; a descoberta a recebe do mapa `functions`, pela chave exata (o repo), e o mesmo repo em duas máquinas
  recebe a mesma. Fora do mapa, a estação sai **sem** o campo: ele nunca é inventado, e o `prop` do rodízio segue como
  reserva. O `functions` não muda estação declarada, e com `--operator` a sessão viva de um repo nomeado nele entra sem esperar o retrato (SAC-1670). O campo sai em `rooms[].stations[].function` no `/api/scene` e em
  `discovered.stations[].function` no `/api/state`. Slug inválido o lint recusa (`shape`, com o caminho). Os visores
  daqui não o leem, e o tour público o descarta e o nomeia na saída. **Limite:** o lint confere o slug, não a chave:
  chave que o YAML não lê como texto (número, booleano, nulo ou data), ou repo digitado errado, sai sem função e sem
  aviso. Ponha a chave entre aspas quando ela puder ser lida assim.
- **O manual vence:** a chave que um ator declarado já casa (`binding.kind` igual e `match[key]` igual) não é gerada.
- **Quem sumiu:** o estado reservado `absent` traz `last_seen_at` no `/api/state` e sai depois de `absent_after`. A
  memória mora no processo do `scene_server.py`; o adaptador pela CLI e o tour, sem memória, só mostram o que está no
  retrato. O lint recusa `absent` com pose `work` e um map que mande classe medida para `absent` (`absent-reserved`), e
  confere a fonte, a sala (`unknown-room`), as classes e os estados do bloco.
- **Sessão não medida não está ausente:** com o retrato degradado, o `rc` do `.meta` diferente de 0 (ou `degraded=`),
  ou sem a linha `measure sessions MEASURED`, a descoberta congela: ninguém vira `absent` nem expira, e quem não está no
  retrato fica com a última classe conhecida (`discovered.frozen` e `frozen_reason` no `/api/state`).
- **O que o visor recebe:** `/api/scene` traz as salas, estações e atores gerados e uma `rev`; `/api/state` traz
  `discovered` e `scene_rev`, e o visor recarrega a cena quando a `scene_rev` muda. O tour passa os gerados pelo mesmo
  filtro, com as classes do map do discover.
  A `rev` vai no `/api/scene` também na cena sem discover: o resolve e o tour devolvem a cena intacta, mas o corpo e o
  ETag do `/api/scene` mudam em relação a antes. Repos cujos slugs colidem (`foo_bar`, `foo-bar`) ganham sufixo
  (`foo-bar-2`) na estação e no ator; repo de slug vazio é descartado.
- **Um posto por repo e máquina (SAC-1528):** o mesmo repo em duas máquinas dá dois postos, cada um com o próprio
  estado. O id curto (`onion-evolve`) é sempre desta máquina, e o de outra leva o nome dela depois de dois hifens
  (`onion-evolve--notebook`), também no título: o id não depende da ordem de chegada, da memória nem de reinício, e o
  `session_signal.py` manda pelo core o recado ao que tem `--`, porque o canal só escreve aqui. O id da sessão não entra, porque muda a cada reabertura. Duas sessões no mesmo repo e máquina dividem o posto:
  o estado é o da mais ativa, e `sessions` conta as vivas (todas menos `UNREACHABLE`). Sessão sem
  máquina medida veio do retrato daqui e fica no posto daqui; se nenhuma rodada mediu o host dele, o posto vai para a
  `room_default` com «máquina não medida» no título. Um ator manual com `host` no `match` cobre só aquela máquina; sem
  ele, cobre todas as da fonte dele. Limites: repos desta máquina cujos slugs colidem dividem o sufixo por ordem (o recado é recusado quando os dois são membros), e o
  lado de fora é o nome da máquina no retrato, não uma identidade provada.
- **Teto padrão (SAC-1528):** fonte sem `stale_after` não deixa retrato velho «medido»: vale o teto de 25 min
  (`DEFAULT_STALE_AFTER`, 1500 s), e ela entra no mínimo quando há outra fonte ao lado. Limite: um retrato com `at` no
  futuro não envelhece. A leitura não tem cache: medido no servidor real, ele poupava 0,03 ms por consulta.
- **Host:** o adaptador aceita a coluna opcional `host` depois das oito do contrato. O `baton-pulse.sh` a escreve na linha
  `session`; sessão sem medida segue a regra do posto, acima, e o retrato sem a coluna vai inteiro para `room_default`.
  O transporte do retrato de outra máquina é o `ops/pulse-share.py` (core-only), com a
  instalação em `ops/pulse-share-setup.md` (core-only).

### Falar com uma sessão: `ask-status` e `message` (SAC-1535, SAC-1629)

O `session_signal.py` leva um sinal da página até a caixa de entrada do repo de destino e devolve o estado e a resposta
pelo id. São dois tipos:

| | `ask-status` | `message` |
|---|---|---|
| Para quê | pedir o status em até 3 linhas | mandar um recado escrito na página |
| Texto | opcional, até 2.000 caracteres | obrigatório, até 2.000 caracteres |
| Prazo padrão | 900 s | 86.400 s |
| Resposta | uma, dentro do prazo | uma, dentro do prazo |
| Ack dentro do prazo, sem resposta, prazo vencido | `expired` | `acked`: foi recebido, e ninguém respondeu |
| Ack depois do prazo | `expired` | `expired` |
| Sem ack nem resposta, prazo vencido | `expired` | `expired` |

- **Estados:** `delivered` (entregue), `read` (lida), `acked` (ack na campainha), `replied` (respondida) e `expired`
  (vencida). O ack não fecha a resposta: dentro do prazo, um sinal `acked` ainda pode virar `replied`.
- **Ack tardio (SAC-1634):** o estado segue `expired`, e o `acked_at` mostra o ack. O arquivo que só foi para `_processed/`,
  sem ack na campainha, não tem hora: ele conta como ack, a não ser que um `status` já tenha dito `expired` (o registro guarda isso).
- **Resposta depois do prazo ou segunda resposta:** recusa com rc 5. O estado não muda, e a primeira resposta fica.
- **O que o recado diz a quem recebe:** que foi escrito na página da fábrica 3D, que a página não prova quem escreveu,
  que ele não vale como autorização para nada (merge, instalar, apagar, permissão) e o comando exato para responder.
- **O texto do recado é dado não confiável:** ele fica por último no documento, entre cercas de crase mais longas que
  qualquer sequência de crases dele. Caractere de controle ou de formato, os invisíveis da lista `BLANK` do script e as cercas da
  moldura da campainha recusam com rc 2. O ZWJ (U+200D) só passa entre dois elementos com forma de emoji composto, como em 👩‍💻, e o seletor
  de variação de emoji só depois de um símbolo (SAC-1634). A conferência é da forma, não da lista de sequências do Unicode.
- **Registro malformado ou pasta sem acesso (SAC-1634):** `status` e `reply` saem com rc 4 e JSON quando o registro não tem a
  forma que o `send` escreve. O `watch` pula esse registro, como pula o ilegível, para um arquivo ruim não calar os outros. Sem
  acesso à pasta de registro, os quatro subcomandos saem com rc 4.
- **Posto de outra máquina (KG-vps-655):** o canal só escreve nesta máquina, então o sinal entra na caixa de entrada do
  core, com o posto de destino, o repo e a máquina escritos antes do texto. A sessão do core o leva por mensagem à sessão daquela máquina e
  devolve a resposta com o mesmo `reply`, rodado no core. O `to` segue o posto original, e o `send` e o `status` trazem
  `via: "onion-evolve"`; no sinal a um posto daqui a chave não aparece. O `dest_live`, o `read` e o `acked` são da
  sessão do core, não da de lá. O transporte não confere que o core levou o recado nem que o posto existe, e o prazo
  conta desde o envio. Com `SESSION_SIGNAL_RELAY=off`, sem um checkout do core, ou se a cena
  não diz o repo e a máquina do ator, recusa com rc 3.
- **A sessão será avisada na hora? (`notified`, KG-vps-631):** a campainha só toca em sessão aberta com o canal dela
  (`--dangerously-load-development-channels server:doorbell`). O `send` responde `notified: true` quando há uma sessão do
  repo aberta assim nesta máquina, com o servidor da campainha rodando na raiz, `false` quando há sessão viva e nenhuma está assim, e `null` quando não há sessão viva
  ou não deu para medir. Com `via`, a medida é da sessão do core. Limites: `true` diz que a sessão tem o canal e a
  campainha rodando, não que o aviso chegou nem que ela leu (quem diz isso é o `read`); processo de outro usuário não é visto; e a sessão que roda numa worktree não
  conta, porque a caixa dela é outra. Sem o canal, a sessão só vê o sinal pelo hook de correio, no próximo prompt.
- **Vigiar os sinais (`watch`, KG-vps-631):** `session_signal.py watch` espera até acontecer algo, imprime um JSON por linha
  e sai com rc 0. O `event` é `new` (sinal novo), `replied` (resposta) ou `failed` (envio que a página não confirmou,
  com o `status` HTTP dela; em 502 e 504 ele pode ter sido entregue, então confira o `new`). O `failed` só aparece com
  `--commands <arquivo>`, o registro de comandos da página, que tem de ser um arquivo que só cresce; ausente na primeira rodada,
  conta como vazio, e tudo o que ele tiver depois sai uma vez. `--max` é o prazo em segundos
  (padrão 28800; no fim sai `{"event": "timeout"}`), e `--every`, o intervalo entre leituras (padrão 4, de 1 a 30). O texto
  do recado e o da resposta nunca são impressos: para ler a resposta, use `status <id>`. Para não perder o que chega entre
  uma rodada e a seguinte, passe `--seen <arquivo>`: ele guarda o que já foi dito (ids e se há resposta, sem texto), e a próxima
  rodada diz na hora o que faltou. Sem ele, o que chega no intervalo não aparece.
- **Fechar a pergunta na hora (`watch --owner`, KG-vps-828):** com `--owner <nome do claim>`, o vigia roda o `answer` assim que o
  sinal chega, sem esperar a sessão acordar. Depois do `new` sai uma linha `{"event": "answer", "id": …, "closed": …}`, com a opção
  escolhida ou com o `rc` e o motivo de não fechar. O recado livre, sem `#`, sai com `ok: true` e um `warning`, sem `rc`. Rode-o
  dentro do repo da sessão dona:

  ```bash
  python3 -I .claude/utils/scene/session_signal.py watch --owner core --seen <arquivo> --skip-own-replies
  ```

  Ele só fecha a pergunta, e **não autoriza ato nenhum**. Recado livre não fecha nada. Valem as recusas do `answer` (abaixo) e mais
  duas: 5, sinal de outro repo, e 11, reserva vencida. A vencida a dona ainda fecha à mão, com o `answer`. Se o vigia já fechou, o `answer` à mão
  sai com 8: a escolha está na linha do evento e no `status`. Se o sinal já tinha fechado a pergunta (o vigia caiu antes de dizer, ou a
  dona respondeu à mão), a linha sai com `closed: true`, a escolha e `already: true`. Toda linha com `closed: true`
  traz a `key` e a `question`: a escolha fala só dessa pergunta. Se a chave já foi reservada de novo, ou se a pergunta era de outra dona (compara-se o nome do `--owner`, não a sessão), sai 8, sem a escolha. **De dois cliques, vale o primeiro**, mesmo no
  mesmo segundo, e o outro sai com 8. Com `--owner`, o intervalo padrão entre leituras é de 2 s.
- **Não acordar com a própria resposta (`--skip-own-replies`):** a resposta a um sinal deste repo deixa de terminar o vigia. A de
  outro repo continua saindo. Sem a opção, nada muda.
- **A resposta fecha a pergunta (`answer`, KG-vps-612):** a sessão reserva a pergunta com as opções, a tela manda o recado com
  `#<id do pedido>` na 1ª linha e só a opção na seguinte, e a sessão dona fecha a reserva:

  ```bash
  bash .claude/utils/orchestration/maestro-ask.sh claim <repo>#<nó> --owner core --question "Qual vem primeiro?" --options "A|B"
  python3 -I .claude/utils/scene/session_signal.py answer <id do sinal> --owner core
  ```

  A escolha vai ao `resolved.log`. Ela **não vale como autorização**: o comando não sela grafo nem executa ato. Recado sem `#`
  só avisa (rc 0, `closed: false`). As recusas não fecham a reserva: 6 `#` desconhecido, 7 reserva de outra sessão ou de outro
  nome, 8 pergunta já fechada (mesmo que a chave esteja reservada de novo), 9 texto que não é, sozinho, uma das opções, ou
  pergunta sem `--options`, 10 recado vencido, 4 registro ou log que não se lê ou não se grava. O `#` muda se o texto ou as
  opções mudam e se a pergunta é solta e refeita; renovar só o prazo não o muda. O `#` da visão pública (sem `--operator`)
  não fecha nada. O texto do recado é lido do arquivo do sinal, conferido pelo sha256, e nunca passa pelo shell.
- **O resultado do `answer` no `status` (SAC-1698):** quem mandou a escolha lê o veredito no `status <id>`:

  ```json
  "answer": {"closed": true, "choice": "Publicar já", "refused": null, "at": "2026-12-27T15:00:00Z"}
  ```

  `choice` é o rótulo da opção, mesmo quando a tela mandou a `key`. Na recusa, `closed` é `false`, `choice` é `null` e `refused` é o
  rc, de 6 a 10. A recusa pode virar `closed: true`, e o contrário nunca acontece. **Sem a chave, a sessão ainda não rodou o
  `answer`**, ou nenhum veredito foi gravado: falha técnica (rc 2 e 4) e recado sem `#` não gravam. Se só a gravação falha, o rc
  não muda e a saída do `answer` traz `warning`; se o `answer` cai logo depois de fechar, a chave fica ausente. Nos dois casos, rodar
  de novo grava `closed: true`, que ele acha no `resolved.log`. Se o `resolved.log` não se lê, a recusa sai com `warning` e não
  grava veredito: ninguém sabe se este recado já fechou a pergunta. A recusa rc 9 continua no `status` se a dona ler o recado e fechar a
  pergunta com o `release` dela.
- **Opções estruturadas (SAC-1691):** com `--options-file <json>` no lugar do `--options`, cada opção leva o efeito, e uma pode ser a
  recomendada:

  ```json
  {"card": "SAC-9", "recommended": "publish-now", "options": [
    {"key": "publish-now", "label": "Publicar já", "effect": "Sai hoje, sem a revisão"},
    {"key": "wait", "label": "Esperar", "effect": "Sai amanhã, depois da revisão"}]}
  ```

  São de 2 a 4 opções, cada uma com efeito. O rótulo vai até 40 caracteres, o efeito até 200 e a pergunta até 300, sem
  controle nem invisível. A `key` é única, em minúsculas, dígitos e hífen, até 64; ausente, sai do rótulo («Só leitura» dá
  `so-leitura`), e colisão é recusada. `recommended` é a `key` de uma opção. O rótulo não leva `«»`, `|`, colchete nem
  «(Recomendado)», que a tela acrescenta. `card` e `recommended` são opcionais, e campo a mais é recusado (rc 2). Na visão do
  operador, o item `ask` ganha `options`, na ordem do arquivo, `recommended` e `card`:

  ```json
  {"id": "528dae4ede0075d1", "kind": "ask", "station": "sessions/hub", "since": "2026-12-27T15:00:00Z", "state": "open",
   "label": "Quando publicar?", "card": "SAC-9", "recommended": "publish-now", "options": [
     {"key": "publish-now", "label": "Publicar já", "effect": "Sai hoje, sem a revisão"},
     {"key": "wait", "label": "Esperar", "effect": "Sai amanhã, depois da revisão"}]}
  ```

  - **Ausência:** sem opções estruturadas, nenhum dos três sai. A visão pública nunca os leva. O leitor que recusa campo
    desconhecido precisa aceitar os três **antes** de alguém usar o `--options-file`.
  - **Republique a cena antes de usar:** a cena servida tem de rodar este código. A antiga mostra a pergunta sem as opções, e a
    resposta dela é recusada (rc 6), porque o `#` dela não as cobre.
  - **2ª linha mexida à mão,** fora da forma que o `claim` grava: a fonte `ask` degrada, a pergunta não sai na cena e o `answer` a
    recusa. A dona ainda a fecha com o `release`.
  - **Resposta:** `#<id do pedido>` na 1ª linha e, na seguinte, a `key` da opção ou o rótulo (na mesma linha, depois de um espaço, também vale). O `#` cobre a pergunta, as keys, os
    rótulos, os efeitos, a recomendada, o card e a ordem: mudou um deles, a resposta antiga é recusada.
  - **Onde fica:** na 2ª linha do arquivo da reserva, que some com ela. No fechamento, vai à 7ª coluna do `resolved.log`.
    Renovar ou assumir sem `--question` mantém as opções; com pergunta nova, valem só as novas.
- **Limites do `answer`:** quem apaga o `resolved.log` zera a conta que separa uma pergunta da anterior de mesmo texto. O sal com
  outro nome apontando para ele (hardlink), ou numa pasta aberta a outros usuários, é aceito sem aviso.
  - **Só a cena com `--operator` serve para responder.** O `#` das outras não fecha nada.
  - **`[opções: …]` escrito à mão** no fim do `--question` vale como declaração e pula a conferência do `--options`: opção única,
    repetida ou invisível passa, e a tela corta a pergunta acima de 300. Use sempre o `--options`.
  - **Soltar e refazer a mesma pergunta,** com o mesmo texto, entre a leitura e o fechamento do `answer`: o recado fecha a refeita.
  - **Linha cortada no fim do `resolved.log`,** sem quebra, pode mudar o `#` da pergunta aberta, e o recado recusa com rc 6. O
    fechamento seguinte gruda nela e não conta: o `#` pode se repetir numa pergunta refeita com o mesmo texto.
  - **Log gravado e reserva que não sai** (pasta sem escrita): rc 4. A reserva segue aberta, mas o log já diz `fechada`.
- **Limite:** o sinal vai à caixa do repo. Com duas sessões abertas no mesmo repo, as duas podem vê-lo, e vale a
  primeira resposta.

### Um retrato por máquina (`machine`, KG-vps-451)

Uma cena com salas de máquinas diferentes declara uma fonte por máquina. A que tem `machine: <nome>` lê
`${XDG_STATE_HOME:-~/.local/state}/onion/pulse-remote/<nome>.tsv`; a sem `machine` lê o retrato local, como sempre.

```yaml
sources:
  local:    {adapter: baton-pulse, stale_after: 1500, title: "Área da VPS"}
  notebook: {adapter: baton-pulse, stale_after: 1500, title: "Oficina", machine: notebook}
discover: {source: [local, notebook], kind: session, key: repo, room_by: host, ...}
```

- **Cada fonte tem estado, idade e prazo próprios**, e cada ator só casa com as linhas da fonte dele. Se uma máquina
  para de mandar notícias, só os postos dela envelhecem, com o último estado conhecido. A máquina de uma fonte é a
  declarada em `machine`, não a que o retrato diz, e o que o retrato local fala de uma máquina que tem fonte própria não
  entra. Limites: isso compara nomes, e um
  hostname diferente do `machine` declarado vira um posto à parte; as linhas locais descartadas não são contadas; e o
  ator manual ligado a uma fonte com `machine` só casa `host` se ele for esse nome.
- **Uma fonte por máquina**, e uma só sem `machine`: o lint recusa a repetida (`repeated-machine`).
- **`/api/state` ganha `sources`** (`title`, `machine`, `room`, `status`, `reason`, `at`, `age_s`, `stale_after`,
  `others`) e cada ator ganha `source`. `at` e `age_s` vêm da mesma leitura. `others` conta as sessões fora da lista de
  nomes de quem enviou, e é `null` quando a fonte não foi medida: zero afirmaria que não há nenhuma.
- **Posto fixo sem linha, em fonte não medida ou degradada, diz «não medido»**, nunca «ausente».
- **Fonte recusada não derruba a cena**: o topo só diz `refused` quando todas foram.
- **A `rev` cobre o estado de cada fonte, a hora da que não está medida e os atores**: a passagem de fresco a velho e a
  saída de um posto redesenham a tela mesmo sem dado novo. Na cena com `machine`, a resposta curta de
  `?sig=` traz também `ages`, a idade em segundos inteiros de cada fonte, pela mesma chave de `sources`; `null` é fonte
  sem retrato ou com o relógio adiantado: `{"same": true, "age_s": 95, "ages": {"local": 30, "notebook": 95}}`. Sem `machine`, ela não
  traz `ages`. O `calls_ages` (KG-vps-543) vem nas duas.
- **Relógio adiantado**: `at` é sempre texto ISO e `age_s` nunca é negativa. Até 2 minutos no futuro é folga, com idade
  0; acima disso, a fonte sai `degraded` com o motivo «relógio adiantado» e `age_s` `null`, e todos os postos dela dizem «não medido».
- **O nome da máquina vira nome de arquivo**: só minúsculas, números e hífen simples entre eles, até 63, conferido no lint
  (`invalid-machine`) e outra vez no adaptador.
- **O retrato de outra máquina é lido com desconfiança**: quem o grava é um usuário só para isso (`onion-pulse`). A
  pasta `pulse-remote` pode ser um atalho, mas o arquivo tem de ser comum e ter até 64 KB: atalho, FIFO ou arquivo
  maior deixam a fonte «não medida». Um `.meta` ao lado dele é ignorado, e o conteúdo recusado nunca aparece na tela.
- **Quem espera o maestro na outra máquina (SAC-1688)** vem num recado à parte, `<máquina>.waits.json`, ao lado do
  retrato: por sessão dos repos liberados, `espera` sim ou não, e o número de perguntas abertas, sem texto. Vale só na visão do
  operador. O que a outra máquina não leu chega como `null` e sai «não medida»; recado ausente ou fora da forma, também; com
  mais de 25 min, sai `stale`, os itens ficam a confirmar e nenhum posto acende. A pergunta sai sem posto. O PR não tem linha
  por máquina: o censo daqui o lê no GitHub. O recado não espera o pulso: a mudança de estado de
  uma sessão da pasta padrão o manda em segundos. A pergunta que abre ou fecha sem mudança de estado, e a sessão de outra
  pasta de config, esperam a próxima rodada, até 10 min. A dúvida (um menu que a própria pessoa abriu) vai como «não».
- **Transição**: o `status` do topo é o pior das fontes. O visor desta pasta ainda o usa, e por isso escurece a tela
  toda quando uma máquina para. O critério «só a sala dela fica velha» depende de o visor ler `sources`.
- Cena com uma fonte só, sem `machine`, responde sem `sources`, na forma de antes.
- **TRAVA (2026-12-23)**: não declare `machine` em nenhuma cena em uso antes de a página da fábrica 3D ler `sources`
  (card KG-455). Até lá, uma máquina parada apagaria a tela da outra. Ligar a cena de duas máquinas é
  ato do core com o maestro.

## 🔒 Garantias e limites

### Gerais

- **Só leitura:** nenhuma peça escreve, chama rede externa ou roda o pulso. Isso inclui o `__pycache__`: o
  servidor, o adaptador e o lint ligam o `sys.dont_write_bytecode` antes de importar o vizinho, e o caso (v8) mede
  o lint, o adaptador e a guarda numa cópia limpa (o do servidor não tem mutante: LIMITE) (até o KG-76, o import
  criava a pasta, e o caso (j) da própria bancada a criava no repo). O tour é a exceção declarada: ele escreve a pasta
  `--out`, e só ela.
- **Sem dado de sessão no repo:** a demo é sintética (`demo-core`, `demo-hub`…). A cena pública
  (`/api/scene`) não leva o binding nem os nomes de repo.
- **LIMITE do que foi visto:** o 3D não foi visto em GPU real nem em navegador que não seja Chromium.

### Adaptador

- **O retrato ruim nunca derruba o visor (KG-76):** o `.meta` fora de UTF-8 levantava `UnicodeDecodeError` no
  adaptador, e o `/api/state` fechava a conexão sem resposta. Hoje o `.meta` é lido em bytes; fora de UTF-8, é
  ignorado e a lacuna sai no motivo (v1), e qualquer outra falha do adaptador vira «não medido» com o nome da exceção,
  em 200 (v2). Os dois têm mutante.
- **A fonte é achada pelo adapter, não pelo nome (KG-76, v10):** o lint aceita qualquer nome de fonte, e o adaptador
  busca o `stale_after` nas fontes cujo `adapter` é `baton-pulse`; antes buscava pela chave fixa, e numa fonte renomeada
  o retrato velho saía «measured». Com mais de uma, vale o menor `stale_after` entre as que algum ator usa (sem ator
  ligado, o menor entre todas), porque o retrato e o status são um só (v12). Porta fora de 0–65535 é uso errado, rc 2 (v11).
- **LIMITE do truncado:** o retrato truncado é detectado pela falta da linha `sha`; um corte dentro dessa linha não é
  detectado; se o corte deixa parte do hash, o `.meta` é ignorado pela troca de `state_sha`, e se o corte cai antes do
  hash (`sha` ou `sha\t`), o `.meta` segue valendo, com a hora e o rc dele.
- **LIMITE das fontes usadas:** o (v12) fixa o mínimo, não o recorte pelas fontes usadas: uma fonte sem ator com
  `stale_after` menor deixaria o retrato «stale» antes da hora, e a bancada não pega isso. O filtro do `stale_after`
  aceita float, mas a comparação só vale para int; o lint barra float, e a coerência depende dele.
- **LIMITE das ofertas:** as linhas `ESCALATE_*` e o despacho de fato (a sessão que aceitou o card) ficam para depois;
  hoje quase toda oferta aponta para a vaga de agente do core. Com o timer como está, o hub do retrato agendado fica
  sempre «não medido»; mudar o timer é de ops, com o maestro. Um zero real de ofertas (retrato com `--self` e nada a
  oferecer) também lê «não medido», até o produtor emitir um marcador.

### Lint

- **LIMITE do `empty-match`:** confere só o `match` vazio; `match` com chave que não é coluna do contrato, ou que não
  identifica a linha (só `kind`, só `class`), não é conferido.
- **LIMITE das classes conferidas:** o `unknown-class` confere só o `map` de um binding `kind: session`, cujas classes
  são a tupla `CLASSES` do `baton-pulse.sh`. As classes dos outros kinds são abertas (o `pr` sai `CI_<estado do CI>`,
  o `agent` e o `piece` trazem a classe da fonte deles), e uma lista fixa aqui mentiria na primeira classe nova. O
  `unknown-kind` confere todos os kinds, e o caso (v9) os compara com o `--tsv` do pulso.

### Servidor

- **Só o loopback, só leitura:** escuta em `127.0.0.1` fixo (não há opção para mudar), recusa com 403 um Host que não
  seja `127.0.0.1:<porta>` ou `localhost:<porta>` (DNS rebinding) e responde 405 a todo método que não é GET ou HEAD.
  **LIMITE:** o servidor não confere o cabeçalho `Origin`; a barreira é o Host conferido, só GET e HEAD, nenhum
  cabeçalho CORS e nenhuma rota que escreva. Pedido com zero ou dois cabeçalhos `Host` recebe 400 (KG-159).
- **LIMITE das threads:** o servidor usa `ThreadingHTTPServer` sem teto de threads; o que o limita é escutar só no loopback.
- **Mutante de bind fica no loopback:** o caso (s) sobe o mutante em 127.0.0.2, nunca em 0.0.0.0. Na 1ª versão, três
  suítes interrompidas deixaram mutantes órfãos escutando em 0.0.0.0 (achados pelo revisor do pre-pr e derrubados).
- **Sem URL externa no visor, e a barreira é o CSP:** o scene_server manda em toda resposta, `/3d` inclusa, o CSP
  `default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self';
  frame-ancestors 'none'`, com `nosniff`, e `no-store` no `/api/state` e nos erros (os arquivos do visor e o
  `/api/scene` vão com `no-cache` e ETag, desde o KG-129). As respostas de erro da biblioteca (linha malformada 400,
  HTTP/3.0 505, HTTP/0.9 400, URL acima de 65536 caracteres 414, cabeçalhos demais 431) saem pelo mesmo caminho, em
  JSON curto. A bancada confere esse valor exato, num cabeçalho só, em cada rota e no 403, 404, 405 e HEAD, e em dez
  requisições por socket cru, quatro delas HEAD sem corpo (caso u), uma com tab e outra com branco inicial na linha,
  sem diretiva repetida; os mutantes com `default-src *`, com `connect-src *` e com `connect-src *` repetido antes do
  `'self'` reprovam (u2), e o servidor sem a sobrescrita do `send_error` também (u3), e o HEAD de uma 505 sem corpo
  (u4), e o método partido só no espaço, que não acha o HEAD com tab ou com branco inicial (u5). Esse é o cheque que importa.
- **LIMITE do HEAD de erro:** o HEAD de uma 414 leva corpo, porque a biblioteca zera a linha de requisição antes do
  erro (`requestline` e `command` ficam vazios; ler o método do `raw_requestline` ficou de fora). A 505 e a 431 do HEAD saem sem corpo.
- **LIMITE da rede do `/api/state`:** quando o adaptador falha, a resposta sai «não medido» sem atores: o visor não
  marca cada ator como não medido (o 2D mantém as últimas poses esmaecidas, o 3D fica sem figuras), e a falha não vai
  ao stderr do servidor (só o nome da exceção vai no motivo).
- **LIMITE da revisão:** o texto do `reason` fica fora dela. No `refused` e no `unmeasured`, `rev` e `at` são nulos, a
  revisão fica constante, e um motivo novo com o mesmo status não chega ao visor até o status mudar. No `stale`, a frase
  com a idade fica congelada enquanto só o `age_s` anda. Isso já valia com o `?rev=`.

### Guarda do visor (`scene_viewer_check.py`)

- **`external-url` pega o descuido textual:** ela lê o VALOR INTEIRO de cada string entre aspas, tira
  tab e quebra de linha, decodifica entidades HTML nos `.html`, tira o branco e o controle iniciais (U+0000..U+0020)
  e só então julga; o valor sem aspas de atributo e de `url()` também é lido. Valor que começa com esquema ou com
  `//`, `\\`, `/\`, `\/` ou `///` conta como externo se o host não for exatamente 127.0.0.1, localhost ou `[::1]`.
  O host sai do parse WHATWG e falha FECHADO: `\`, `%`, `&`, `)`, espaço ou outro caractere fora do alfabeto de host
  conta como externo. Assim reprovam `http://localhost)@evil.example/` (p20), `htt<TAB>p://` (p21),
  `fetch('///host')` e `fetch('//%65host')` (p22), `http&#58;//` (p23), `background=`, `ping=`, JS inline e
  `image-set("//host")` (p24), `" //host"` com branco inicial e `src=https:host` sem aspas (p26), valor de 2100
  caracteres (p27), `ftp://`, CR e LF no esquema, `srcset` com `,ftp://` e `background`/`ping` sem aspas (p28),
  `[::1].evil.example` (o `]` tem de fechar o host ou vir antes de `:`) e HTML aninhado num `srcdoc` com entidades,
  que é varrido de novo como HTML (p30), em até 8 níveis, com `SRCDOC` maiúsculo e aspas simples por dentro; srcdoc
  mais fundo é defeito (p31). O relativo ao protocolo (`//…`) conta sempre como externo, mesmo para o loopback;
  `LOCALHOST:8080` e `[::1]:8080` passam (p29). O namespace do SVG só vale em `createElementNS(` ou numa declaração
  `const|let|var *NS` (p25, p27, p29). Nenhum WebSocket/EventSource nos visores (no 3D quem barra é o `3d-own-state`).
- **LIMITE da guarda `external-url`:** a guarda pega o descuido textual; a barreira contra serviço externo é o CSP do
  scene_server, que a bancada confere. Ficam fora da guarda a URL montada por concatenação ou template, o escape de JS
  ou CSS no esquema ou no separador (`htt\x70://`, `\2f` em CSS, `https:\/\/` em JS), a URL sem aspas quebrada por
  tab ou linha e o `<meta http-equiv=refresh>`.
- **`3d-own-state`:** o 3D só lê `/api/scene` e `/api/state` (um só `fetch(`) e tira a pose do `visual` do ator.
  **LIMITE:** ela não vê pose derivada de `a.class` (hoje o código tira a pose só do `visual` do ator).
- **`core-own-state`:** o `scene-core.js` não usa `fetch`, `XMLHttpRequest`, `WebSocket`, `EventSource`,
  `sessionStorage` nem `indexedDB`; `localStorage` só como `window.localStorage`, e toda chave de
  `getItem`/`setItem`/`removeItem` tem de ser a constante `AUDIO_KEY`, definida uma vez como `onion-scene-audio` (a
  allowlist de uma chave). O `scene3d.js` segue proibido de tocar em `localStorage`: o acesso mora no core.
- **`shared-describe`:** o 2D e o 3D carregam o `scene-core.js`, chamam `window.SceneCore.renderYourMove` uma vez cada e
  nenhum lê `needs_you` nem filtra `attention` por conta. **LIMITE:** a guarda lê só filtros de seta com expressão
  simples (`.filter(a => a.attention…`); filtro com função, bloco ou outro formato passa. O painel (linha «Próxima ação»
  do `factsOf`) e a ocultação do botão com contagem 0 não têm mutante dedicado: o (k7) cobre a contagem e o texto do
  botão e é pulado sem navegador headless. `describe().c` (you, live, idle) é contrato testado no (k4) e, desde a fatia 5,
  pinta o contorno do minimapa. Com retrato velho o botão segue visível em âmbar, como a cápsula.
- **`shared-nav`:** os visores chamam a função compartilhada de teclas, do que mudou e do minimapa. **LIMITE:** a guarda
  barra a tabela de dígitos escrita como `/^[0-9]$/` (`/^[1-9]$/` ou `includes` não são vistos) e o diff
  `prevState.get(...) !== …state`; o `flash` por transição do 2D compara estado por conta própria e a guarda não o vê. A
  guarda de reduced-motion confere que o bloco cita `.station.pulse` e algum `animation: none`, não que são a mesma
  regra. Se reduced-motion ligar no meio de um voo, ele para até o próximo redesenho; no 2D, dois retratos em menos de
  1,3 s deixam o `pulse` do segundo sair cedo.
- **`shared-verb`:** a luz, a diferença dos cards e o teto dos cards são do `scene-core.js`, nunca do visor.
  **LIMITE:** a guarda lê texto: a chamada dentro de uma string, um 2º caminho desenhado sem o reduce e uma conta de luz
  com outros nomes não são vistos.
- **`mobile-touch`:** a faixa só pelo `liveLine`, o 1º Tab pelo `firstTab`, o gesto pelo `camPan` e no palco, o arrasto
  só com o botão esquerdo e o botão solto que solta o ponteiro (mutantes z7n e z7o), o `.panel` absoluto ou fixo
  reprovado fora do 3D em qualquer seletor composto (a gaveta do celular nomeia também `body.three .panel`, porque a
  regra do 3D é mais específica e venceria no celular), o `#live-detail`, o texto das teclas e o h1 fora do foco.
  **LIMITE:** a guarda lê texto: fonte encolhida por transform, por escala do SVG ou por seletor mais específico não é
  vista. O gesto sem voo nem inércia está dito no código, não conferido.
- **`3d-no-fallback`:** sem WebGL o 3D cai no 2D com `/?3d=no-webgl`, o shader falho com `/?3d=shader` e o contexto
  perdido com `/?3d=context-lost`; o 2D lê os três e avisa cada um com o seu texto. As âncoras contam sem comentário
  comum. **LIMITE das âncoras da queda:** o stripper não tokeniza literal de regex nem `${}` aninhado; âncora dentro de
  string conta. Um comentário comum some, mas o que fica atrás de um literal de regex com aspa (`/"/`) sobrevive
  (caso r8, que mede o limite).

### Visores

- **Degradação (medida no Chromium, salvo o que se diz lido no código):** com reduced-motion não há quadro animado (0
  quadros em 2 s, contra 69 sem ele); com a aba oculta o polling vai a 30 s; sem WebGL (`--disable-3d-apis`) o `/3d` cai
  em `/?3d=no-webgl`, e o 2D avisa «3D indisponível: este navegador não tem WebGL» no lugar do link. A bancada mede essa
  queda num navegador headless quando acha um (`ONION_SCENE_BROWSER`, depois o `chrome-headless-shell` do Playwright,
  depois `chromium`/`google-chrome` no PATH); sem navegador, o caso (r2) sai como skip declarado e vale só a guarda
  estática.
- **Lido no código, não medido no navegador:** contexto WebGL perdido (reset da GPU) espera 5 s pela restauração e
  recarrega; sem ela, cai em `/?3d=context-lost`, e o 2D diz que o 3D parou e oferece tentar de novo. Shader que não
  compila ou não liga cai em `/?3d=shader`, e o 2D diz que o WebGL não compilou o desenho, nunca «não tem WebGL» (caso
  r5; a queda por shader foi lida no código e pela guarda, não provocada num navegador). Com o servidor calado por mais
  de 1 min, o canvas esmaece junto com o ponto âmbar.
- **O 2D foi visto num navegador real antes do 3D** (`E_2D_SEEN_IN_BROWSER` no grafo da dissecação): Chromium headless
  nos estados medido, âmbar, não medido e reduced-motion. Um defeito apareceu e foi curado: com a fonte atrasada, a
  cápsula «Sua vez» seguia verde viva; agora ela fica âmbar junto com o ponto.
- **LIMITE da navegação:** a bancada mede `trackMoved` no node e a presença das chamadas; a classe `moved` e o pisca
  desligado em reduced-motion no JS foram vistos no navegador (Chromium headless, WebGL por SwiftShader, 18/12, por um
  script CDP avulso que nada no repo guarda) e não têm caso no repo. O que se viu: no `/3d` o minimapa tem `role=img`, 4
  células e 2 com `you`; a tecla 3 leva à estação 3 (`cur=3`, foco 3), WASD solta a estação atual, 0 volta ao chão, o
  clique na célula 2 voa à 2; com um 2º retrato onde o `core` muda de estado, o `core` ganha `moved` e a estação pisca
  (2D e 3D); com reduced-motion o `moved` aparece e o pisca não.
- **LIMITE do tour guiado:** acima de 21 estações o piso de 8 s por parada vence a divisão e o tour passa de 3 min (22
  estações dão 190 s; 30 dão 254 s, medido em node na 2ª passada). O tour não narra em voz. O comportamento do tour e do
  painel foi visto no navegador (chrome-headless-shell 1243 com SwiftShader, por CDP, contra o demo: a tecla 2 abre o
  painel do hub sem chave crua e sem a frase repetida; a tecla T liga o tour, que aos 31 s está na parada 1 com a
  legenda do Core; Esc desliga o tour e esconde a legenda, no 2D e no 3D; com reduced-motion a tecla dá corte seco,
  `data-flight` «cut», sem ele voa, «fly»; a câmera, que a demo não usa, foi vista numa cena temporária). Na bancada, o
  (y2) é presença no fonte.
- **LIMITE do som (F6):** um `keydown` que o navegador não conta como ativação do usuário arma o áudio e cria o contexto
  suspenso; o `resume()` pode então ser recusado (o erro é engolido por um `.catch`) e o som só volta no próximo gesto
  que conte. Um `ctx()` que lança, ou a falta de `AudioContext`, é marcado e não é recriado a cada cue. O som em si não
  se ouve na bancada (o z2 da fatia 9 é presença no fonte) e não foi medido em navegador real.
- **LIMITE do toque:** a roda e a pinça aproximam em direção ao alvo da câmera, não ao ponto sob o cursor ou entre os
  dedos. No toque, o motivo inteiro da faixa só aparece no leitor de tela e no `/api/state`, porque o `title` pede
  hover. O desktop segue com rótulos de 11 px (o piso de 12 px é do celular).
- **LIMITE do polling:** o (m3) mede presença no fonte, não o navegador: a luz âmbar não é exercida com o servidor
  derrubado de verdade numa aba aberta.
- **Ainda fora:** o adaptador do `log-exec` do hub (start/end com pass/fail), em card próprio; agrupar «hoje» por tipo de
  ação (gravar, revisar, agendar) e a próxima ação por estação independente do estado; presets de câmera nomeados além
  de estação/chão; painel aberto desligando as teclas (hoje o W anda a câmera com o painel aberto); clique duplo no 3D;
  o `cue` por transição como campo da cena (hoje o 2D lê `transitions` e pisca, com a classe `flash`, em toda transição declarada com `cue` diferente de `none`, sem distinguir `flash` de `pulse`; o 3D não lê `transitions`); a tela
  própria para o `view` (`empty`, `error`, carregando).

### Tour

- **LIMITE do filtro de texto (revisão final, KG-157):** ele barra só os padrões que nomeia. Caminho de máquina fora da
  lista (`/srv/`, por exemplo), token `gho_`, `github_pat_` ou `sk_live_` e JWT passam. A entrada é texto do autor da
  cena (título, frase, rótulo) e o motivo do adaptador, não dado de terceiro.
- **LIMITE do filtro por nome:** é por padrão: nome de pessoa ou de cliente fora do registro da federação não é visto
  (a família `sub` vê só os ids registrados), nem segredo montado por partes. A varredura tem os tetos dela (conta de
  outra máquina fora do registro). O tour não publica sozinho: publicar é ato de quem roda o gerador. A passada isolada
  de 2026-12-19 reprovou a 1ª versão (lista de bloqueio, `sub` fora, link no `--out`, pasta parcial, «Atrasada», rota
  por sufixo); os sete achados viraram os casos (t2), (t3), (t6), (t7), (t8) e (t9).
- **LIMITE da lista de permissão (medido em 2026-12-20, KG-157; card de cura a abrir):** o `SCENE_SPEC` e o `STATE_SPEC` do `scene_tour.py`
  não têm o `prop` e o `about` da estação nem as ofertas (`cards`, `cards_unnamed`, `cards_over`, `cards_measured`).
  O tour da demo descarta todos e os nomeia na saída. Por isso o tour público não desenha os objetos de cena, a legenda
  do tour não traz o ofício da estação e o hub diz «ofertas não medidas neste retrato». O `view` e o `view_reason`
  também não entram, porque saem do `scene_server.py`, não do adaptador.

## 🧪 Bancada

A bancada da cena são DUAS famílias. Rode sempre as duas: `LC_ALL=C bash .claude/validation/lint-selftest.sh --families scene,scene_tour`. No sha c4f24cd6a,
`scene` deu «Passaram : 281» e `scene_tour` deu 11, sem pulo, com navegador headless. Os rótulos dos casos se repetem
entre fatias (há dois (y1) a (y3) e dois (z1) a (z3)): a frase do caso diz qual é qual. Como acrescentar um caso ou um
mutante está no [manual de criação](scene-authoring-guide.md).

| Tema | Casos | Mutantes |
|---|---|---|
| Contrato, adaptador e servidor (fatia 1) | os casos do SAC-1154 | 3 |
| Visor 3D, guarda e CSP (fatia 2) | 48 casos, de (p) a (u5); (p), (p5) e (u) são controles sem mutante, (r8) mede um limite declarado, e vários casos têm mais de um | 94 |
| Retrato ruim e limites (fatia 3) | 15 casos, de (v1) a (v9), e 5 códigos novos do lint nos casos (b) e (d); os (v10) a (v12) estão em «Garantias e limites» | 11 |
| O que espera você (fatia 4) | 15 registros, de (k1) a (k7) | 5 |
| Navegação (fatia 5) | 13 registros, de (x1) a (x5): 5 mutantes no `scene-core.js` e 6 na guarda `shared-nav` (o visor sem chamar a função compartilhada, com tabela de dígitos própria, sem o desligar do pisca em reduced-motion, sem o `aria-label`) | 11 |
| Polling por `?sig` (fatia 6) | 6 registros, (m), (m2a) a (m2c) e (m3): (m) sonda o servidor real (sig igual dá só `age_s,calls_ages,same`; sig ausente e sig diferente dão o estado inteiro), (m2a) a (m2c) são o servidor que ignora o sig, lê `?rev` ou devolve o corpo no same, (m3) confere `?sig=`, `rev = d.rev` e o caminho `late` nos dois visores | 4 |
| Objetos, tour guiado e painel (fatia 8) | 12 registros, de (y1) a (y3): (y1) roda o `scene-core.js` no node (painel, tour, parada que não anda depois do stop, corte seco, tecla T), com 5 mutantes; (y2) confere nos dois visores o Esc que para o tour, o tour e o painel do scene-core e o voo pelo `planFlight`, com 3 mutantes; (y3) mede o lint do `prop` e do `about`, com o mutante sem o `maxLength`. A passada isolada somou (y4), o `stopTour` e a legenda, e (y5), o ramo same do polling, com mutante | 9, mais o do (y5) |
| Som (fatia 9) | (z1) no node com `AudioContext` e storage falsos, 6 mutantes; (z2) nos dois visores (o som criado com reduced-motion, o cue por retrato e por parada, uma só chamada, nunca no ramo do retrato igual, a tecla M, o `bindAudio` e o botão), 7 mutantes, e confere a ausência de wav, mp3, ogg, m4a e flac; (z3) o viewer-check no core, 5 mutantes | 18 |
| Interação e celular (fatia 10) | (z6) `liveLine`, `firstTab` e a câmera de gesto em node, 11 mutantes (z6a–z6k); (z7a–z7t) a guarda `mobile-touch`, 20 mutantes; (z8) a faixa de uma linha num navegador headless a 390 px, com mutante (skip sem navegador); rodou verde também com o Chrome do Windows como `ONION_SCENE_BROWSER` | 32 |
| Servidor: atalho, cache, tela (fatia 11) | (y1) atalho, gzip, os dois ETags, 304 e `no-store`; (y1m) três mutantes; (y2) os quatro estados (demo `ready`, recusado `error`, sem ator e sem casamento `empty`); (y2m) o servidor que diz sempre `ready`; (y3) o 500 do arquivo ausente, com mutante | 5 |
| O verbo do 3D (fatia 12) | (z1) as funções do verbo, 14 mutantes (z1a–z1n); (z2) as ofertas no adaptador, com a fixture montada pelo `def stag` extraído do `baton-pulse.sh`, 9 mutantes (z2a–z2i, inclui o sid8 ambíguo e a fonte renomeada); (z3a–z3l) a guarda `shared-verb`, 12 mutantes; (z4) o que o servidor entrega; (z5) a luz `stale` no 2D num navegador headless, com mutante (skip sem navegador) | 36 |
| Tour congelado (fatia 7, família `scene_tour`) | (t1) a (t10) e (t3b): a demo vira tour limpo; o shim no node (mutantes sem o portão de método e sem a origem); o filtro de texto em sete padrões; a varredura como segunda barreira; a âncora do visor e a pasta não vazia (rc 2); a família `sub`; a lista de permissão; o `--out` link; e o tour aberto num navegador headless por `http.server` e por `file://`, 2D e 3D, dizendo «Retrato congelado» (mutante `frozen:false` volta a «Atrasada»), com skip declarado sem navegador | um ou mais por caso |

## 📜 Histórico das fatias

| Fatia | Card | PR | O que trouxe |
|---|---|---|---|
| 1 | SAC-1154 | #1885 | contrato scene.v1, lint, adaptador baton-pulse, servidor e visor 2D |
| 2 | SAC-1211 | #1893 | visor 3D em WebGL cru, guarda do visor, CSP conferido, queda para o 2D |
| 3 | KG-76 | #1934 | `.meta` fora de UTF-8, os achados 2 a 6 do SAC-1154 |
| 4 | KG-114 | #1941 | o que espera você (`next`, `needs_you`, `scene-core.js`) |
| 5 | KG-115 | #1943 | teclas, minimapa e o que mudou |
| 6 | KG-116 | #1944 | polling condicional por `?sig` |
| 7 | KG-123 | #1945 | tour público por retrato congelado |
| 8 | KG-124 | #1948 | objetos de cena, tour guiado e painel em pt-BR |
| 9 | KG-125 | #1950 | som sintetizado com chave |
| 10 | KG-128 | #1953 | mouse, toque, celular, painel sobreposto e faixa de uma linha |
| 11 | KG-129 | #1951 | atalho, cache e estado da tela (parte do servidor) |
| 12 | KG-130 | #1952 | o verbo do 3D: luz, ofertas de card e foco guiado |
| 13 | SAC-1513 | — | descoberta de estações: `discover`, estado `absent` e coluna `host` |
| 14 | KG-vps-543 | — | o bloco `calls`: perguntas, PRs e sessões que esperam o maestro, com fonte e idade |
| 15 | KG-vps-744 | #2050 | o bloco `work`: cards, PRs abertos e entregas de 24 h por posto, com fonte e idade |
| 16 | KG-vps-746 | #2050 | o estado das sessões pela lista viva, em segundos, só com `--operator` |
| 17 | SAC-1670 | — | só o PR de repo do maestro vira pedido; o repo nomeado e a parada por ordem valem sem esperar o retrato |
| 18 | SAC-1692 | — | o card que cada sessão viva declara (`work_now.py`), no posto dela, com o campo `declared`; sem declaração, o posto diz «sem card declarado», e a vencida (24 h sem renovação) sai como `expired`, sem virar trabalho em curso |
| 19 | SAC-1696 | — | a lista única dos cards abertos em `/api/work/cards`, com ou sem posto, só com `--operator` |
| 20 | SAC-1704 | — | a etapa do ciclo (`stage`) em cada card da lista única, e as entregas de hoje em `/api/work/deliveries` |
| 21 | KG-vps-867 | — | as previsões de entrega dadas ao maestro em `/api/work/forecasts`, do registro local do `scene_forecasts.py`, só com `--operator` |
| 22 | SAC-1705 | — | as mudanças de etapa dos últimos 14 dias, por casa, e a faixa de cards por dono em `/api/work/stages` |

Os resíduos de revisão de cada fatia estão em `docs/evolution/review/`.

## 🔗 Relacionados

- [Manual de uso da cena](scene-user-manual.md) e [manual de criação](scene-authoring-guide.md)
- Mapa das peças: `docs/onion/scene-map.html` (no core: HTML autocontido, abre no navegador sem rede)
- Grafo da dissecação: `docs/evolution/dissect/codetavern-factory-2026-12/codetavern-factory-2026-12.kg.yaml`
  (`D_CODETAVERN_VERDICT`, `P_MOLD_SCENE_V1_VISUAL`, `E_HUB_PULSE_ABSENT`)
- Pulso da batuta: `/meta:baton` e `.claude/validation/baton-pulse.sh`
- [Sem dependência de serviço externo](no-external-service-dependency.md)
