---
kg: docs/evolution/dissect/codetavern-factory-2026-12/codetavern-factory-2026-12.kg.yaml
run_id: dissect-codetavern-factory-2026-12-12
tokens: 180000
agents: 1
duration_min: 40
---

# Dissecação da fábrica 3D da codetavern (12/12/2026)

> Esta página é a projeção do grafo [`codetavern-factory-2026-12.kg.yaml`](codetavern-factory-2026-12.kg.yaml).
> O radar saiu 0 e o contrato também. Se página e nó divergirem, vale o nó.
>
> - **Etapa 0:** está em [`STAGE0.md`](STAGE0.md), mas foi escrita **depois** da leitura da superfície. O desvio
>   está declarado no próprio plano.
> - **Enquadramento:** família `ferramenta`, destino `core`, régua `onion`, nível-alvo N3 (transferibilidade).
> - **Veredito:** nasceu `open` e foi selado pelo maestro em 2026-12-12 («Selar e construir»): `D_CODETAVERN_VERDICT`, com destino no SAC-1154. O uso do código, rejeitado ali, foi superado em 2026-12-22 por `D_CODETAVERN_APPROPRIATE_1222`: o maestro decidiu usar o kit como base. Os conceitos e o destino seguem válidos.
> - **Custo:** os números do cabeçalho são estimativa de quem conduziu, não medida do harness.
>
> Pedido do card SAC-1154: o padrão do core para um ambiente 3D que projeta os rituais e os agentes de um adotante,
> com o hub como piloto.

## Veredito: rejeitar o uso do código, colher dez ideias

O código fica de fora por três razões:

1. **Não há licença.** O `package.json` não tem o campo `license` e marca `private: true`, e a página não declara
   termo nenhum.
2. **A cena é código de domínio.** São 362 KB de three.js imperativo com 18 estações de produção de vídeo, e não
   um molde.
3. **O servidor escreve.** Tem 8 verbos POST, e o molde do core é só leitura.

O conceito transfere, reescrito. A superação é o **molde mínimo** abaixo (nó `P_MOLD_MINIMAL`).

## O que a fábrica é (N0 a N2, lidos sem executar)

- **Kit:** 34 MB e 320 arquivos. Os 165 modelos `.glb` somam 29 MB, todos CC0 ou CC-BY 3.0 e listados num
  `ASSET-CREDITS.md`. O three.js vem vendorizado (MIT, 1,2 MB). Não há nenhuma dependência npm.
- **Processo:** um só, `node server.mjs`, que usa só a stdlib.
  - Escuta **só em 127.0.0.1:4170**.
  - Recusa `Host` diferente de 127.0.0.1 ou localhost, o que barra DNS rebinding.
  - Nas escritas, confere o `Origin`, limita o corpo a 16 KiB e prende o conteúdo estático à pasta `public/`.
  - Não executa comando e não chama rede de fora.
- **Estado:** fica em `.local/conveyor.json`. As escritas entram numa fila e são gravadas em arquivo temporário
  com modo 0600, trocado por rename.
- **Como o estado chega ao 3D:** por **polling condicional**. O cliente pergunta `GET /api/conveyor?sig=<revisão>`
  e recebe `{same:true}` quando nada mudou. Pergunta a cada 4 s com a aba visível e a cada 30 s com ela oculta.
  O servidor não tem websocket nem SSE. O tour troca o EventSource por um stub, o que sugere SSE só na produção
  (não medido).
- **Cena:** o three.js entra por import map. O único dado é a lista de 9 estações (`fixtures.mjs`); o resto da
  cena é código.
- **ffmpeg e Whisper:** não estão no kit.
- **Instrução achada na fonte:** o `CLAUDE.md` do kit manda o agente rodar `npm start`. Foi reportada e não
  seguida.

## As três lentes

- **Padrão consolidado:** painel 2D alimentado por eventos de hook (disler, agents-observe) e escritório 2D lido
  do transcrito (Pixel Agents, em Canvas 2D).
- **Emergente:**
  - cenas espaciais de agentes, como o AI Town (MIT) e a própria fábrica. O AI Town depende do Convex, então
    não serve como requisito;
  - não achei produto 3D para agentes do Claude Code.
- **Nossa trajetória:**
  - o retrato do `baton-pulse --snapshot` já tem um **contrato de colunas** (`kind ref class repo idle_min queue
    source detail`), que o painel da vps-ops consome;
  - o `cycle-map.html` é HTML 2D gerado;
  - não há 3D no corpus;
  - medido hoje: o `pulse-latest.tsv` **não existe** no diretório de estado da batuta.

## Superação: o molde mínimo do core

1. **Contrato de cena `scene.v1`.** É um YAML versionado com schema e lint no core:
   - `rooms[]`: os rituais (batuta, ciclo, fila de PR);
   - `stations[]`: as etapas;
   - `actors[]`: as sessões e os agentes;
   - para cada ator, o `binding` com a fonte: `{source: baton-pulse, key: ref, map: class→estado}`.

   O lint recusa fonte desconhecida e ator sem binding.
2. **Adaptador da batuta.**
   - Lê o `pulse-latest.tsv` e confere o cabeçalho contratual: se o cabeçalho mudou, recusa.
   - Lê o `.meta`: rc 3 (degradado) acende a luz âmbar.
   - Devolve `{rev: sha256 do arquivo, at, actors[]}`.
   - Sem retrato, o estado sai «não medido», nunca vazio.
3. **Visor local só leitura.**
   - Servidor em 127.0.0.1, com checagem de Host e só GET.
   - Polling condicional por `rev`.
   - Render **2D (SVG) obrigatório**. O **3D é camada opcional**, com primitivas e sem asset de terceiro no core.
4. **Retrato congelado e higienizado** para demonstração pública, como faz o tour da fábrica.

**Piloto:** o hub, lendo a própria batuta.

## Ideias colhidas, com o que acontece com cada uma

| Ideia | Comparação com a régua | Valor | O que acontece |
|---|---|---|---|
| Polling condicional por revisão | diferente | 4 | molde |
| Estações como dado | diferente | 4 | molde (vira o contrato de cena inteiro) |
| Tour sobre retrato congelado | não temos | 4 | molde |
| Guarda de loopback, Host e Origin | não temos | 4 | molde, com bancada |
| Luz âmbar quando o dado envelhece | diferente | 3 | molde |
| Créditos por asset | diferente | 3 | molde (se o 3D usar asset) |
| Fila «precisa de você» | temos | 2 | só reforço visual |
| Áudio sintetizado | não temos | — | não entra (nenhum) |
| Escrita atômica | temos | — | não entra (nenhum) |
| Conversa por estação | diferente | — | não entra (quebra o só leitura) |

## Riscos e o que não foi medido

- **Nada foi executado.** O N2 inteiro é leitura de código.
- **A Etapa 0 veio depois da leitura.** É risco de viés, declarado.
- **Ainda não houve passada adversarial isolada.** O resíduo da REGRA 56 (PR aberto carrega o resíduo da passada
  adversarial) fica pendente para o PR.
- **O 3D pode ser só estética.** Essa objeção limita o molde (nó `C_OBJ_3D_IS_AESTHETIC`), e é por isso que o 2D é
  obrigatório.
- **O hub ainda não foi conferido.** Não verifiquei se o hub gera `pulse-latest.tsv` na máquina dele.

## Apêndice (12/12/2026, 2ª passada): o padrão visual e de interação

O maestro pediu esta passada porque o código não será usado, mas a experiência chegou a um padrão que vale estudar.
Os 14 nós novos foram acrescentados ao grafo sem reescrever os da 1ª passada.

**Fontes:**
- o mesmo zip, baixado de novo para um diretório temporário (sha256 igual ao da 1ª passada), só lido e depois
  apagado;
- o texto da página pública, extraído sem executar nada.

**O que a página corrige na 1ª passada:**
- **Preço:** a página é um guia pago («7 days free, then $49 a month»). A 1ª passada dizia que não havia preço.
- **ffmpeg e Whisper:** estão na produção do autor (`finish.sh` transcreve com Whisper), não no kit.

### O que a tela responde em 5 segundos

1. **Tem algo esperando por mim?** Responde a cápsula «Your move» com a contagem, o botão «Your next step» e a
   etiqueta verde no cartão.
2. **Onde está cada coisa?** Cada estação tem número e nome grandes no chão, e o minimapa 2D mostra as cores de
   estado.
3. **Está vivo?** Responde o ponto «Live» com a hora. Ele fica âmbar e diz qual fonte atrasou.

### Tabela de padrões

Na coluna «Entra no molde», **campo** é dado do `scene.v1`, **visor** é código do core igual para todo adotante, e
**fora** não entra.

| Padrão | Evidência | Valor | Entra no molde |
|---|---|---|---|
| Uma função de estado (classe + frase) alimenta o 3D e o 2D; sem WebGL, cai no quadro | `conveyor.js:78`, `:366`, `:373-376` | 5 | campo `states[].class`, `states[].sentence` + visor (queda para 2D) |
| Linguagem corporal por estado: trabalhando, precisa de você, ocioso, bloqueado | `conveyor-3d.js:2224-2227`; `conveyor-robot.js:101`; página «walks forward and waves» | 5 | campo `states{id → visual{pose, color, badge}}` (poses em vocabulário fechado) |
| «Your move» com contagem, preset «Your next step» e etiqueta verde | `conveyor.js:132`, `:285`; página «A green tag means it needs you» | 5 | campo `states[].attention` + visor (contagem, lista, preset) |
| Ponto «Live» que fica âmbar e nomeia a fonte atrasada; alarme quando há problema | `conveyor.js:184-186`; página «names the feed that is behind» | 5 | campo `sources[].stale_after` + visor |
| Degradação: reduced-motion, pausa com aba oculta ou fora da tela, áudio suspenso, densidade ≤ 2, queda sem WebGL | `conveyor.js:10`; `conveyor-3d.js:139`, `:3471-3472`; `conveyor-sound.js:104` | 5 | visor, como requisito com bancada |
| Minimapa 2D com cores de estado, clicável, `role=img` | `conveyor-3d.js:2783-2789` | 4 | visor: é o render 2D obrigatório |
| Rótulo de duas linhas no hover; clique voa até o ator e abre o painel da estação | `conveyor-3d.js:2352`; `conveyor.js:366-369` | 4 | visor; o painel é só leitura (sem caixa de mensagem) |
| Navegação de mapa, teclas 1–9 e 0, WASD, presets nomeados | `conveyor-3d.js:152-163`, `:2771-2776`, `:2442` | 3 | visor, derivado de `stations[]` |
| Sinal na transição: cartão `moved`, a estação pisca, som de começo e sino no fim | `conveyor.js:784`; `conveyor-3d.js:702`; `conveyor-sound.js:9` | 3 | campo opcional `transitions[]`; o som fica fora do mínimo |
| Sala escura e rampa de cor por estação; verde só para ir e aprovar | página (as 9 cores e a linguagem de desenho) | 3 | campo opcional `stations[].color`; o lint barra cor de estado reutilizada como cor de estação |
| Objetos que dizem o ofício de cada estação; tour de cerca de 3 min com legendas | `tour/tour.js:25`; página | 1 | fora |

**Estados «passou» e «falhou».** A fábrica não tem pose própria para eles: «passou» aparece como o cartão mudando
de estação, e «falhou» como bloqueado ou alarme. No `scene.v1` eles viram estados declarados pelo adotante,
`pass` e `fail`, cada um com a sua pose.

### Insumo do hub

O core repassou uma medida da sessão do hub, que esta passada não re-mediu:
- o Onion do hub (f75412b, 03/12) não tem o `--snapshot`;
- nada agenda o pulso;
- não existe `pulse-latest.tsv`.

Por isso o esqueleto precisa trazer **como agendar o retrato**, e o piloto pede um **2º adaptador**:
- lê o início e o fim de cada execução do `log-exec.sh`: o início vira `running`, e o fim vira `pass` ou `fail`;
- lê a lista de problemas abertos, que acende o alarme do ponto «Live».

O `log-exec.sh` é peça do hub e não existe no core.
