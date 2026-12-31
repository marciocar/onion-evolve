---
description: "Doutrina da batuta: a orquestração de sessões e agentes numa máquina compartilhada vira mecanismo (carga, parado, dona da pergunta, o pulso). Fragmento canônico; as superfícies referenciam."
---

# 🎼 Doutrina da batuta — quem rege as sessões é o mecanismo, não a memória de quem rege

**Por que existe (2026-11-10).** O maestro cobrou várias vezes: «tem gente parado e tarefa pela metade e peça
faltando, falta a batuta». Ele selou «Batuta primeiro» em 2026-11-09 (nó `D_MD_EVOLUTION_FIRST_BLOCK_BATUTA_1109`
de `docs/onion/graph/maestro-decisions-1109b.kg.yaml`). No dia seguinte, a falha se repetiu três vezes:
- sessões ociosas, porque o trabalho seguinte foi gateado sem trabalho para o meio-tempo;
- subagentes cuja espera em segundo plano nunca acordou;
- carga de 16 a 19 com três agentes rodando bancada e mutantes juntos.

O estudo e o diário das janelas vivem em `docs/evolution/research/session-orchestration-2026-11/` (core-only).

## Cláusulas

1. **Passo pesado passa pela porta de admissão.** Bancada, mutantes e fechamento de PR esperam a carga e uma das
   **N vagas de passo pesado** da máquina pelo lease de carga do core. A bancada e o harness de mutantes chamados
   direto se re-executam sob ele, e o `pr-finalize` pega uma vaga sempre. **N se deriva da carga** a cada tentativa:
   N = piso((12 − load) / 2), entre 1 e 4, com 12 sendo a retomada da régua selada. N limita os **donos**: entra
   quem chega com menos de N vagas tomadas, contadas todas sob uma trava de admissão. Com carga baixa entram vários
   juntos; perto de 12, um só; na régua, nenhum novo entra, nem quando uma vaga se solta durante a espera. A vaga
   única serializava demais: às 13:35 UTC de 2026-11-10 havia 4 na fila com load 3,5 em 8 CPUs. O modo sem execução
   da bancada (`--list`, `--map`, `--dry-run`, `--checkpoint`) não espera vaga. Pressão de CPU ilegível com o sinal
   ligado é «não medido», e a admissão cai só na carga. Espera própria (`until load < N`, `flock` num arquivo do
   scratchpad) é a regra repetida à mão que diverge. A régua (15, retoma abaixo de 12, PSI de CPU 30) é decisão
   do maestro (`D_SO_LIMITES_DERIVADOS_DO_LEASE_1106`), e a forma é a de mercado: `flock` do kernel mais admissão
   por carga, como o `parallel --load` e os slots por recurso do Temporal. A trava é de **eficiência**, não de
   correção (Kleppmann): por isso não leva fencing token.
2. **Parado se julga por prazo, nunca pela frase.** O medidor do `/meta:decide` (`decide-census.sh`) dá a cada
   worktree com pendência e a cada PR aberto a **idade da última atividade**: a data de **autor** do commit (rebase e
   amend renovam a do committer), o arquivo tocado e o `updatedAt` do PR.
   A partir de `--idle-hours` (4 h por padrão) o estado diz PARADO. É o heartbeat timeout do mercado (Temporal,
   SQS, Airflow) com a prova que já existe no git e no forge. Quem espera o maestro também envelhece: PARADO é
   idade, não culpa.
3. **Toda pergunta ao maestro tem uma sessão dona.** Antes de perguntar, a sessão reserva a chave
   `<repo>#<ID do nó>` em `.claude/utils/orchestration/maestro-ask.sh`. O `<repo>` é o nome da pasta do checkout
   principal do repo dono do nó (`onion-evolve` no core; num adotante, a pasta dele), o mesmo que o censo usa para casar a linha `seal`. Se a chave já tem dona viva, o rc é 3:
   não se pergunta de novo, leva-se o id a ela. A forma é a do `dedup_key` do PagerDuty e do `alias` do Opsgenie,
   com no máximo uma aberta. O prazo é de 24 h por padrão. A vencida não troca de dona sozinha: quem lê o censo
   assume com `--takeover`, e o assumir fica no `resolved.log`. Ack não é resolução: só o `release` fecha. A
   **dona é o id da sessão** (`--session`, ou por padrão o `CLAUDE_CODE_SESSION_ID`), e o `--owner` é só o rótulo. Com
   o nome livre, duas sessões chamadas `core` se renovavam uma à outra. Sem id, a reserva é recusada. O censo usa o
   mesmo id como «eu».
4. **Sinal sem ack é pendência.** O censo lê o estado da campainha (`doorbell-state.py`) e põe os sinais sem ack
   na mesma lista dos fios em voo.
5. **Espera de agente é em primeiro plano e com teto.** O aviso de fim de tarefa de fundo não acorda um subagente
   que encerrou o turno (memória da casa, quatro casos em 2026-11-05). O brief pede `timeout` em primeiro plano. A
   sessão principal confere o PID antes de acreditar em «estou esperando».
   O ajudante `bash .claude/utils/orchestration/agent-brief.sh <brief>` monta o brief final com o cabeçalho do preâmbulo e essa linha copiada dele.
6. **A batuta tem dono do resultado.** Mecanismo sem quem responda pelo todo deixa gente parada e tarefa pela metade:
   em 2026-11-10, perguntado como estava a batuta, o core respondeu carga de CPU, e ninguém a segurava. Quem assume
   declara em uma frase o resultado e o critério de pronto, decide o que é reversível e registra, identifica o próximo
   passo sem esperar ser chamado, e entrega verificado, com cada pendência com dono. Escalar é trazer diagnóstico e
   recomendação, nunca só a pergunta. **Firmeza nunca é contornar veto:** bloqueio de guarda, deploy, merge em repo
   alheio, gasto e o que muda o objetivo seguem indo ao maestro, e um caminho alternativo que passa por fora da guarda
   é o defeito, não a persistência. **A exceção é o ato delegado por selo, e só na forma dele** (2026-11-13,
   `D_DELEGATE_*_1113`): o merge em repo da família por `ops/pr-merge-verified.sh --foreign-repo`, o deploy do site (core-only)
   por `ops/deploy-site.sh deploy --verified-pr <N>` e o update do bridge e a persona do Slack (install, start, (core-only)
   verify) pela cópia de root do sudoers em `/usr/local/lib/onion-ops`. Esses a batuta toca sem esperar, porque o
   script confere as condições do selo e recusa sozinho. Recusou, a batuta não procura outra forma: leva ao maestro
   o motivo que o script imprimiu. O push de porta segue com ele (`D_DOOR_PUBLISH_STAYS_WITH_MAESTRO_1113`).
   **Desde 2026-11-18 (`D_SESSIONS_MERGE_OWN_PRS_INCL_GUARD_1118`) cada sessão merja o PRÓPRIO PR, inclusive o de
   guarda,** pelo merge verificado do core sem `--maestro` quando o resíduo da branch declara `elenxo_isolado: true`
   e verdict aceito, só no repo dela e só se ele está na lista fechada (o core e os membros com `owner_session:`, dono
   da família); repo de cliente ou de empresa segue só do maestro, e deploy, produção, firewall, segredo e publicação
   externa também. **Desde 2026-11-29 (`D_SESSION_AUTONOMY_GUARD_MERGE_1129`, «Livres, com refutador isolado») isso
   vale também para o PR que toca a própria catraca** (members.yaml, o merge verificado, o `moat-targets.tsv`, o hook
   do MOAT e o settings): julgado pelo script de origin/main, com o refutador isolado aprovando ou curando, e com o
   registro no PR (marca `onion-autonomous-guard-merge` e rótulo `maestro-review`) para o maestro revisar depois. A
   batuta não espera a palavra para esses merges, salvo na lista que a pede sempre, no mapa abaixo; `--dispensa`, `--ci-inoperante` e `--maestro` seguem dele. O mapa
   por sessão está em `docs/onion/session-merge-autonomy.md` (core-only).

7. **O pulso da batuta (baton) mede quem está parado com trabalho pronto, e fala só quando muda.** Pedido do maestro
   em 2026-11-12: as sessões ficavam ociosas esperando algo, com trabalho necessário em outra fila. O
   [`/meta:baton`](../../meta/baton.md) roda o medidor `.claude/validation/baton-pulse.sh`, que lista as sessões vivas do
   repo e da família (a lista de peers do harness e os faróis) e dá a cada uma uma classe de máquina: `ACTIVE`,
   `IDLE_WITH_QUEUE`, `IDLE_NO_QUEUE`, `PARKED` ou `UNREACHABLE`. Ociosa é idade (20 min sem prova de atividade no
   transcript ou no farol), como na cláusula 2. **A fila vem só de dono declarado:** nó `open` com `owner:`, pergunta
   reservada pela sessão, PR da branch dela. O que não tem dono declarado sai como «fila sem sessão casada», nunca
   atribuído por palpite. **Quem responde é a sessão:** o medidor mede, e a sessão que segura a batuta pergunta a cada
   sessão viva o estado em 3 linhas, como na memória da casa («como estão as sessões» se pergunta, não se lembra).
   **Quando fala:** o gatilho principal é evento (fim de tarefa, campainha, PR mergeado ou vermelho, resposta de
   sessão), com batimento de reserva de 20 a 30 min no `/loop`; a batida sem mudança (o sha do estado igual ao da batida anterior)
   sai em uma linha e se recolhe, para não virar fadiga de alerta. **É nível 0** da escada selada (`D_AUTOMATION_LEVELS_0_TO_2_SCHEDULED_1111`): só mede e
   lê. **Parada por ordem não se acorda:** `PARKED` vence qualquer outra classe e não recebe mensagem; um `parked.tsv`
   ilegível é lacuna e fail-closed (`PARK_UNMEASURED`, sem oferta), nunca «ninguém parado». **Puxar, não
   empurrar:** a sessão ociosa com fila recebe, no máximo, a oferta do que já é dela (a fase 2, construída em 2026-11-21:
   `IDLE_WITH_BACKLOG` e vagas de agente); quem pega é ela ou o maestro. **Subagente parado (SAC-421):** o pulso lê o fim do transcript de cada
   subagente das sessões vivas (inclusive os de Workflow) e acusa `AGENT_STALLED` quando há `tool_use` sem `tool_result`
   do mesmo id há mais de 15 min, e `AGENT_SILENT` quando o agente se calou sem pendência e sem fim; mede o SINTOMA, não a
   causa (aprovação sem quem responda, comando pendurado, harness travado e ferramenta longa legítima saem iguais), e não
   sabe se o processo do subagente ainda vive.
   **Recusa tem prazo (KG-vps-554, 2026-12-24):** o card recusado com motivo (`baton-pulse.sh --refuse`, 6 h por padrão, 24 h no
   máximo) sai da oferta, da escada e do OFFLOAD **da sessão que recusou** até o prazo vencer, e o próximo executável entra. As outras
   sessões leem quem recusou, até quando e por quê, e a que também é dona segue recebendo o card. Recusar não é esquecer: o topo conta os
   recusados, o card volta sozinho, e na dúvida (registro ilegível) se oferece. **Toda recusa
   gravada no turno pede o motivo em comentário no próprio card (SAC-1732)**, ou num card relacionado, com o id do nó, se o
   recusado é nó do grafo (KG-vps-967); sem ele, o fim de turno é barrado.
   **Decidido e parado (KG-vps-517, 2026-12-24):** o card que o maestro decidiu ou cobrou e que segue sem começar há 24 h
   sai no topo, com as horas, e a batida não cala enquanto houver um, com qualquer carga. A sessão dona começa o card ou
   registra nele `ADIADO até AAAA-MM-DD: <motivo>`. O critério exato e o teto de leitura estão no `/meta:baton`.

8. **Toda peça estratégica tem sessão dona e patrocinador humano; peça sem dono é aviso, nunca bloqueio.** Selado pelo
   maestro em 2026-11-12 (`D_BACKBONE_OWNER_1112`), no molde do kg-ssot: a peça é o membro com `piece: true` no
   `docs/evolution/federation/members.yaml`, com `owner_session` (o NOME da sessão Onion que a defende) e
   `sponsor: maestro`. O `kind:` segue sendo a natureza do membro (a peça continua adotante). O dono se resolve em
   **ordem fixa, parando na primeira que responde:** `owner_session` do members.yaml, depois o `owners.tsv` do estado
   da batuta (a linha cujo rótulo é o id da peça), depois a sessão do core, como último recurso e com aviso. O pulso
   casa pelo **nome** da sessão, nunca pelo ref `[xxxx]`, porque a retomada troca o ref. Ele dá a cada peça uma
   classe: `PIECE_OWNED`, `PIECE_UNOWNED` (nenhuma sessão viva com aquele nome), `PIECE_OWNER_NAME_MISMATCH` (há sessão
   viva no repo da peça com outro nome: um desencontro de nome não é dono ausente) e `PIECE_UNMEASURED` (sem a lista
   de peers não há nome a casar). Cada aviso traz o **card de arranque**, o comando que abre a sessão nomeada no repo
   da peça, como texto: o pulso nunca abre sessão. Abrir é ato do maestro. As três formas vêm do mercado
   (dono obrigatório que aponta entidade registrada, do `spec.owner` do Backstage; ordem fixa de resolução, do Spotify
   Portal AI Explorer; patrocinador humano ao lado do dono, do Entra Agent ID). O mercado não tem nome para «agente
   dono de repo», e esse desenho é do Onion (`docs/evolution/research/agent-repo-ownership-2026-11/`).

9. **Sessão longa roda em tmux nomeado, a 2ª no mesmo checkout vai de `--worktree`, e o teto é de 10 sessões
   interativas mais 5 agentes. O pulso avisa, nunca bloqueia.** O teto subiu de 4 para 8 em 2026-11-16
   (`D_SESSION_CAP_8_AND_TMUX_MIGRATION_1116`) e de 8 para 10 em 2026-11-19 (`D_SESSION_CAP_10_PLUS_5_AGENTS_1119`, que
   o supera; horizonte: teto dinâmico, aprendido da carga medida), ambos em `docs/onion/graph/coordenacao-selos-arquivo-2026-11.kg.yaml`.
   Decidida pela sessão do core por delegação do maestro
   em 2026-11-14 (`D_SESSION_HYGIENE_TMUX_WORKTREE_1114`, em
   `docs/evolution/research/forge-baton-2026-11/forge-baton-2026-11.kg.yaml`). O incidente: a sessão do core rodava
   num mosh fora do tmux e ficou suspensa por Ctrl+Z (estado T) sem ninguém ver, e o pulso mostrou duas sessões da
   curadoria e duas do brain ao mesmo tempo. A forma é a do mercado: a doc do Remote Control manda rodar em tmux ou
   screen na máquina remota, e o paralelismo no mesmo repo é por `claude --worktree`. O Agent View (`claude agents`,
   em preview) fica para piloto, não migração. O `baton-pulse.sh` lê, por **processo** interativo vivo da lista de
   peers, o `/proc/<pid>/stat` (estado e pai), o `comm` e, **só do processo `claude`, só a chave `TMUX` do
   ambiente** (o resto do ambiente nunca sai, porque pode ter segredo). Ele dá quatro avisos, cada um com o comando
   de cura como texto:
   - `SESSION_STOPPED`: estado T, cura `kill -CONT <pid>` ou `fg`;
   - `SESSION_NOT_IN_TMUX`: sem `TMUX` e sem tmux na árvore, cura `bash ops/session-open.sh <nome do repo> --resume <id>` (core-only; onde não há o abridor, `tmux new -s <nome> -c <pasta> 'claude --resume <id>'`);
   - `SESSION_SAME_CHECKOUT`: duas interativas no mesmo topo git, cura `claude --worktree <nome>`;
   - `SESSION_CAP`: interativas acima de `--max-interactive` (10).

   Estado ou árvore ilegível é lacuna (`HYGIENE_UNMEASURED`), nunca «em tmux». A decisão é reversível, e por isso o
   mecanismo é aviso: fechar, retomar ou abrir sessão continua sendo ato da sessão dona ou do maestro.

10. **A batuta-de-projeto (concessão em camadas) — lida, nunca concedida pelo pulso.** O core (a batuta do ecossistema)
    **concede** a batuta-de-projeto a cada sessão-dona, por delegação do maestro (que é dono de tudo): a sessão rege e
    defende o seu projeto, trabalha o backlog aberto do seu repo por conta (um dono por repo: outras sessões só escrevem lá chamadas por ela,
    na própria branch e worktree, [I3 superado em 2026-11-29](../../../../docs/knowledge-base/concepts/one-owner-orchestrated-writers.md)), e reporta ao core. A
    concessão mora em `grants.tsv` do estado da batuta (`sessão<TAB>camada<TAB>batuta-de-projeto<TAB>concedida-por`),
    **estado declarado, irmão de `owners.tsv` e `parked.tsv`**: o pulso o **LÊ e reporta** (anota a batuta de cada sessão
    na linha dela e conta no cabeçalho; ilegível é lacuna fail-closed, nunca «nenhuma»), e **nunca o escreve** — conceder
    é ato do core por ordem do maestro, não do medidor. É o que **dissolve o gargalo** da orquestração hub-e-raio: em vez
    de um ponto único (o maestro ou o core) por onde todo o trabalho passa, cada sessão toca o seu fio em paralelo, o
    core roteia as dependências e escala só o MOAT em lote, e o maestro fica no MOAT e no selo estratégico. **Despachar
    segue fora do pulso** (degrau 3): a batuta-de-projeto diz *quem rege o quê*, não manda a sessão fazer. Decisão
    `D_LAYERED_BATON_GRANT_1116` (`docs/evolution/research/forge-baton-2026-11/`).

11. **Toda data é PREVISÃO por padrão; só é ESPERA quando o card ou o nó declara a causa que trava.** Reforço do
    maestro em 2026-11-21: «nem toda data é espera; isso não pode ser memória, tem de ser doutrina e maquinaria». A
    causa que trava é uma destas quatro, escrita no título, no corpo do card ou no rótulo e na narrativa do nó: um
    prazo pré-registrado de terceiros, a espera de uma pessoa nomeada («aguarda <quem>», «bloqueado no maestro»), um
    gatilho medido, ou uma janela de observação. Sem ela, a data diz quando se previu terminar, não quando se pode
    começar, e o item é **adiantável**. **Ao terminar uma tarefa**, a sessão consulta a orquestração (a própria fila e a
    do core) e pergunta, item por item, se faz sentido adiantar o que tem data futura. A maquinaria é o
    `baton-pulse.sh`: card com `dueDate` futura e nó `open` com `x_due` futura contam como trabalho pronto e saem na
    oferta como «adiantável (prevista <data>)»; com o marcador de espera (`WAIT_MARKERS`: «aguarda», «bloqueado no
    maestro», «· maestro», «pré-registro», «janela de observação», «gatilho»), saem da fila e entram na contagem de
    espera declarada. Enquanto houver sessão ociosa com item adiantável, a batida não cala. A forma da data continua a
    da [doutrina da data no compromisso](commitment-date-doctrine.md).

12. **A parada se mede, não se estima (SAC-1344, 2026-12-17).** Em 16/12 a medição achou 12 paradas indevidas do core
    em 7 dias (5,0 h) e outros 23 vazios (16,7 h) sem prova, porque nada gravava o estado no fim do turno. Agora o hook
    Stop da batuta (`stop-baton-dispatch-guard.sh`) grava, antes de julgar, uma linha só de medidas em
    `<estado>/turn-lines.tsv` (hora, carga, as vagas e os cards prontos do último pulso, agentes, colegas e tarefas de
    fundo vivos, motivo), e a batida guarda as medidas dela no `load-history.tsv` por 14 dias. O leitor é o
    `idle-meter.sh`, que diz por dia as paradas indevidas e os vazios sem prova. **Quem para declara o motivo**: a
    última linha da resposta traz `⏸ espera: <classe>` (maestro, ci, carga, agente, tarefa, revisao, cota, fim, nada), e
    só a classe vai à linha. Esperar o maestro ou o CI com vaga e card pronto segue contando como parada; o motivo diz
    qual. O alvo está pré-registrado em `D_UNDUE_IDLE_TARGET_1217` (`docs/onion/graph/memory-mechanisms-2026-11.kg.yaml`).

13. **A batuta dourada é absoluta nos vetos de execução (SAC-1515, 2026-12-20).** Com a concessão «batuta dourada»
    que o maestro digitou valendo para a sessão principal (a mesma do `baton_grant.py`: prazo de até 24 h, transcript
    humano), merge, push na main, atos de `ops/`, git destrutivo, API direta de provedor, busca em transcritos e escrita
    de plugin passam; quem confere é `.claude/utils/orchestration/golden-baton.sh`, chamado pelo trap de
    `.claude/hooks/lib/golden-baton-arm.sh` só quando a guarda já vetou. Cada ato liberado vira uma linha no ledger 0600
    fora do repo (`~/.local/state/onion/baton/golden-ledger.tsv`: hora, sessão, hook, ferramenta, comando redigido).
    Não se libera: segredo (`pretooluse-env-guard.sh`), o estado da batuta e os recibos do ciclo (seria estender o
    próprio prazo ou forjar a prova), o subagente e o `permissions.deny` do harness, que nenhum hook sobrepõe.
    **Só com papel `source`:** o papel é o que o `onion-version.sh` diz do repo da sessão, e ele lê repo sem carimbo como
    `source`. Com carimbo adopted, hub ou standalone ela fica inerte, e papel que não se lê conta como não sendo `source`.
    **Teto declarado:** é camada de conformidade, não fronteira de segurança. A sessão roda com o mesmo usuário Unix
    que guarda a concessão, e uma escrita que a guarda textual não reconhece (por exemplo, `python3 -c` sobre o
    `grants.tsv`) forja ou estende a dourada, e com ela a liberação inteira. A promessa de não liberar o estado da
    batuta depende do `pretooluse-moat-gate.sh` registrado ao lado. A redação do ledger cobre os padrões comuns
    (token, `Authorization:`, `-u usuário:senha`, `-p<senha>`, URL com credencial), não todo segredo possível.

14. **Impasse entre sessões volta ao Orquestrador, não ao maestro (KG-366, 2026-12-22).** Vale o princípio 13 do
    núcleo (a regra `core-principles.md`, que fica só no core): a batuta que recusa um ato de par devolve a recusa a quem pediu, e o
    core rege o acordo. Ao maestro sobe só o piso do princípio 6. Quem avisa a escalada fora do piso é o hook Stop
    `stop-peer-impasse-escalation.sh`, que não barra.

15. **Sem crédito no GitHub Actions, a sessão dona mescla os próprios PRs pelo gate local (SAC-1747, 2026-12-31).**
   Palavra do maestro: «Fale com o core, isso vira padrão enquanto não tem crédito». Vale no repo da própria sessão, pelo
   merge verificado do core com `--ci-inoperante`, chamado de dentro da worktree do PR, no head dele. **O script confere:** o
   CI parado, a árvore do PR (repo, head, sem mudança fora de commit, antes e depois) e o rc do gate que o repo declara e
   versiona em `ops/local-gate.sh` (core-only); cada casa escreve o seu. Repo adotado sem esse arquivo é recusado na
   hora. **É dever da sessão, e o script não confere:** a leitura isolada aprovada com resíduo, e um gate que só sai verde
   com tudo medido (diff que não se leu é recusa, nunca lista vazia). O crédito voltou, a dispensa acaba. Segue do maestro:
   afrouxar guarda, segredo, produção, assinar versão e repo de cliente. O core tem o caminho da conta travada (SAC-1719).

## O que ela NÃO promete (fronteira declarada)

- **O pulso não vê o que o harness e o git não veem.** Sem a lista de peers, a classe sai só pela idade do farol, e uma
  sessão que espera um processo longo em primeiro plano sai ociosa. O rótulo que casa `owner:` com sessão é derivado do
  nome e da pasta ou declarado em `owners.tsv`; o que não casa fica sem sessão, dito. Nada disso vale para outra máquina.
- **O pulso oferta, mas não despacha, e só grava com flag.** A fase 2 (2026-11-21) lista a oferta (card pronto de dono
  declarado, vaga de agente) e grava o TSV de pulsos só com `--record`; o único estado que ele grava sozinho é o cache
  curto do backlog, fora do repo. Viajar às portas é a fase 3. Desde 2026-11-29 (SAC-584), oferta com vaga livre e
  carga abaixo do RESUME sai como linha `DESPACHAR:` no topo da batida: o pulso **exige** a ação e a sessão despacha. O
  pulso não despacha por ela. Desde 2026-12-15 (SAC-1293), carga alta com a fila de PRs parada sai como linha `DRENAR:`,
  e o `OFFLOAD:` do card [core] pronto à rota declarada sai junto: o pulso exige e a sessão age.
- **Não despacha.** O censo lista e diz quem age; mandar trabalho de uma sessão a outra é o degrau 3
  (`D_SO_MECANISMO_EM_DEGRAUS`), e o rascunho da próxima fila é o degrau 2, com gatilho próprio
  (`Q_SO_GATILHO_DE_CONSTRUCAO`).
- **Não é teto do sistema operacional.** cgroup, slice e timer do systemd são postura do host, decisão do maestro.
  Quem não passa pelos chamadores (um processo pesado rodado à mão fora da bancada, do harness e do
  `pr-finalize`) segue sem admissão.
- **A vaga é por uid, e esse é o custo.** As vagas moram em `/run/user/<uid>/` (ou `/tmp/…-<uid>`) e valem para
  **toda sessão deste usuário** nesta máquina: core, peers e agentes dividem as mesmas N. Outro usuário (uma equipe
  com conta própria) não entra na conta dela, e a carga que ele gera só aparece pelo load. Outra máquina não vê nada.
- **A dona separa sessões, não agentes.** Medido: um subagente herda o `CLAUDE_CODE_SESSION_ID` da sessão-mãe. Por
  isso renovar e fechar exigem o mesmo nome e a mesma sessão. Um agente que se apresenta com outro nome na mesma
  sessão recebe «já tem dona» (rc 3), mas o id sozinho não o separa da mãe: o nome é o que separa.
- **A contagem de donos vale entre versões novas.** Um `load-lease.sh` da versão anterior, noutra worktree, não pega a
  `admit.lock` e só tenta as vagas 0 a N−1. Ele pode furar a contagem até todas as worktrees subirem para a `main`.
- **Parado só vê o que o git vê.** Um agente vivo que escreve só em arquivo ignorado ou fora da worktree sai PARADO
  falso. O `updatedAt` do PR sobe também com bot e CI, e um PR parado pode sair «em voo».
- **Não junta perguntas iguais com chaves diferentes.** A identidade é a chave escolhida por quem reserva, como no
  mercado.
- **Não mede a sessão viva sem pendência.** Uma sessão ociosa com a worktree limpa e sem PR não deixa rastro no
  git: o censo não a vê, e o farol de sessão (`session-beacon.sh`) só diz que ela existe.

## 🔗 Referências

- Medidor (peça 3): `.claude/validation/decide-census.sh`, com as linhas `ask` e `signal` e o estado PARADO
- Registro de pergunta: `.claude/utils/orchestration/maestro-ask.sh`
- Bancada (peça 7): `run_load_lease_selftests` (porta de admissão), `run_maestro_ask_selftests`, `run_batuta_census_selftests`, `run_baton_pulse_selftests` (o pulso)
- Pulso (cláusulas 7 a 9): comando [`/meta:baton`](../../meta/baton.md) e medidor `.claude/validation/baton-pulse.sh`
- Fim de turno: `.claude/hooks/stop-baton-dispatch-guard.sh`. As barras (4) DRENAR e (5) OFFLOAD (SAC-1293) cobram a
  mensagem às sessões ou à rota, ou o comentário no card. LIMITE da v1: o DRENAR se cumpre com mensagem a qualquer
  sessão; a v2 cobra as donas dos processos que mais consomem CPU
- Colheita de mercado (core-only): `docs/evolution/research/session-orchestration-2026-11/data/market-supervision-2026-11-10.md`
