#!/usr/bin/env bash
# ===========================================================================
# baton-pulse.sh — o MEDIDOR da peça 3 do /meta:baton (o pulso da batuta).
#
# Responde por medição o que a sessão responderia de memória quando o maestro pergunta «como estão as sessões?»
# e, no /loop, «tem sessão parada com trabalho pronto?». Pedido do maestro em 2026-11-12: «as sessões ficam ociosas
# esperando algo mas poderiam tocar outras tarefas que são necessárias, e a batuta serviria para isso».
# É o NÍVEL 0 da escada selada (D_AUTOMATION_LEVELS_0_TO_2_SCHEDULED_1111): MEDE, LÊ e, desde a fase 2, OFERTA (informa
# o card pronto; não despacha). Não grava grafo, não manda mensagem. Grava só o cache curto do backlog, o histórico de carga
# (<state>/load-history.tsv), a faixa por dono (<state>/wip-history.tsv, só com --self) e o cache da cabeça da fila (<state>/pr-head.*.tsv) do DRENAR (SAC-1293), o cache do parse dos
# transcripts de subagente (<state>/agent-parse-cache.json), com --record o TSV de pulsos e, com --snapshot, o retrato
# (<state>/pulse-latest.tsv, pulse-latest.meta, pulse-last-fail.meta), todos fora do repo. Com --diary (SAC-1261), o
# diary-beat.sh (ao lado) grava o diário de hora em hora a partir do --tsv DESTE pulso, num grafo por mês fora do repo. Quem pergunta às sessões é a sessão que roda o /meta:baton (SendMessage), nunca este script.
#
# ── DESCOBERTA POR REFERÊNCIA, COM FONTE EM CADA LINHA ──────────────────────────────────────────
#   sessões   (1) a lista de peers do harness: `claude agents --json` (a interface suportada; a mesma que a linha de
#                 sessões da statusLine lê), ou o arquivo passado em --peers (o que a ferramenta ListAgents devolveu
#                 na sessão, salvo em JSON). Status busy|idle|waiting, state working|blocked, pid, cwd, sessionId.
#             (2) os FARÓIS (session-beacon.sh, achado AO LADO deste script): o checkout principal deste repo e, com a
#                 família ligada, o `local_path` de cada membro em docs/evolution/federation/members.yaml. O veredito
#                 de cada farol é o do próprio session-beacon.sh (`verdict`), nunca reimplementado aqui.
#   atividade a última prova de vida da sessão: o mtime do transcript (~/.claude/projects/*/<sessionId>.jsonl, só
#             `stat`, o conteúdo NÃO é lido) e o refreshed_at do farol (só sobe no prompt). Vale o mais novo.
#   fila      PRONTA de cada sessão, só de dono DECLARADO, nada inferido de prosa:
#             · nós `open` com `owner:` igual ao rótulo da sessão, em todo .kg.yaml rastreado (fora fixtures/vendor);
#             · reservas de pergunta ao maestro cuja dona é o id da sessão (registro do maestro-ask.sh);
#             · PRs abertos cuja branch é a do farol da sessão ou está na worktree onde ela roda.
#             O RÓTULO da sessão (o `owner:` que ela atende) vem de owners.tsv no diretório de estado (chave = id,
#             nome ou cwd; rótulo) ou, sem linha lá, de candidatos derivados e DITOS: o nome, a pasta do cwd, a pasta
#             sem o prefixo `onion-`, e `core` para o checkout principal do repo que roda o pulso quando ele é a fonte
#             (role: source, ou sem carimbo .claude/.onion-version, que é o core).
#             Dono declarado sem sessão casada sai em «fila sem sessão», nunca é atribuído por palpite.
#   parada    por ordem do maestro: parked.tsv no diretório de estado (sessão | motivo | até). A chave casa o id,
#             o nome ou o rótulo. «até» vazio ou `-` = até nova ordem; vencido = não vale e é dito.
#   em voo    PRs com CI e idade, worktrees com pendência, sinais sem ack, perguntas reservadas, candidatas a selo e
#             checkpoints: TUDO do decide-census.sh --tsv (achado ao lado), não remedido aqui.
#   carga     /proc/loadavg e, onde existe, o `check` do lease de carga do core (ops/load-lease.sh, core-only).
#   config    PASTAS DE CONFIG DECLARADAS (SAC-484, 2026-11-21): a sessão que roda com CLAUDE_CONFIG_DIR próprio (o hub, por
#             exemplo) não aparece no `claude agents --json` padrão nem em ~/.claude/projects. A lista vem de
#             BATON_CONFIG_DIRS (caminhos separados por `:`) ou, sem ela, de config-dirs.tsv no diretório de estado (um
#             caminho por linha, # comenta, ~ expande). De cada pasta: a lista de peers (CLAUDE_CONFIG_DIR=<pasta>
#             claude agents --json) e o `stat` de <pasta>/projects/*/<sessionId>.jsonl. NADA mais se lê lá dentro:
#             nem conteúdo de transcript (os subagentes dessas sessões ficam fora, declarado), nem credencial, nem
#             settings. Pasta declarada e ausente, ou lista de peers que falha, é lacuna nomeada.
#   reinício  o marcador «sem despacho novo» (<sid>.draining) e o bilhete de retomada (<sid>.tsv) do reinício gracioso (restart-drain.sh), em
#             ONION_RESTART_DIR (padrão: o irmão `restart/` do diretório de estado). Só avisa; entram no sha.
#
# ── CLASSES (saída de máquina, em inglês) ───────────────────────────────────────────────────────
#   PARKED           tem linha viva no parked.tsv. Vence tudo: parada por ordem NUNCA vira ociosa.
#   UNREACHABLE      a fonte diz que existiu e não há processo: pid morto, sessão de fundo sem pid, farol orphan|stale.
#                    «Viva» na lista de peers é a REGRA ÚNICA de .claude/utils/orchestration/session-liveness.sh (2026-11-24),
#                    a mesma do ops/session-open.sh (core-only): interativa listada, ou de fundo COM pid vivo; o `state` não decide.
#   ACTIVE           o harness diz busy, ou houve atividade há menos de --idle-min (padrão 20).
#   IDLE_WITH_QUEUE  ociosa e com fila pronta de dono declarado — o caso que a fase 2 ataca.
#   IDLE_NO_QUEUE    ociosa e sem fila declarada.
#   PARK_UNMEASURED  o parked.tsv EXISTE e não se lê (permissão, diretório): fail-closed, toda sessão alcançável sai
#                    aqui e nenhuma recebe oferta. Ilegível nunca vira «ninguém parado».
#   IDLE_WITH_BACKLOG (fase 2, SAC-507, 2026-11-21) ociosa, sem fila declarada no grafo, e com card ABERTO do task manager
#                    cujo título começa pelo prefixo de dono dela ([core], [messaging], [vps-ops], [kg-ssot], [slm],
#                    [company-brain]: `[<rótulo>]` casa um rótulo da sessão). «· maestro» ou «bloqueado no maestro» no
#                    título NÃO é pronto (espera o maestro). Pronto é só backlog, unstarted ou triage: em andamento
#                    (started) já tem quem toque, e concluído ou cancelado acabou. `[a/b]` vale para os dois donos.
#   BACKLOG          `tm.sh item.list --state-type backlog,unstarted,triage --with-description --limit ${BATON_BACKLOG_LIMIT:-500}` (só os abertos, numa leitura;
#                    a revisão isolada mediu que `search.query ""` traz 100 abertos e fechados misturados e esconde os
#                    abertos antigos). O tm.sh lê a chave do .env como DADO; este script não abre o .env. Hoje só o
#                    adapter do Linear tem o verbo: nos outros a leitura falha e vira lacuna. No máximo UMA leitura por
#                    batida, com cache curto em <estado>/backlog-cache-<repo>.json (padrão 300 s, BATON_BACKLOG_TTL_S),
#                    gravado só se a resposta é JSON com «issues». Leitura que falha é lacuna declarada (só o rc entra
#                    no sha; o stderr sai num aviso, com token mascarado), nunca «zero cards»; --no-backlog
#                    desliga. VAGAS DE AGENTE: AGENT_CAP_DEFAULT (5, a mesma decisão do teto de sessões) menos os
#                    AGENT_RUNNING desta sessão (--self; o STALLED sai no aviso dele, não ocupa vaga). Vaga com card pronto da própria sessão é OFERTA.
#   EM ANDAMENTO     (KG-98, 2026-12-25) os cards `started` por dono, pelo mesmo prefixo do título («[a/b]» conta para os dois;
#                    sem prefixo, «sem dono»), do provedor (uma leitura a mais, cache wip-cache-<repo>.json, mesmo TTL) e do
#                    armazém local, sem repetir o que já subiu. Diz total, quantos sem atualização (updatedAt) há mais de 7
#                    dias e o mais antigo. A contagem e a idade não entram no sha nem acordam a batida. Leitura que falha
#                    é lacuna dita (PARTIAL ou UNMEASURED no kind `wip` do --tsv); card sem data sai «não medido», nunca zero.
#   FAIXA POR DONO   (KG-vps-695, fase 1, D_WIP_RANGE_3_TO_5_1225) igual para todos: até 3 `ok`, 4 ou 5 `warn`, acima de 5 `over`
#                    (WIP_WARN_DEFAULT e WIP_CAP_DEFAULT; BATON_WIP_WARN e BATON_WIP_CAP trocam; valor inválido sai com rc 2).
#                    SÓ AVISA: oferta, DESPACHAR e escada seguem iguais. No --tsv, `band=` no fim do detail da linha `wip` do
#                    dono e, em `over`, `would_hold=N`: os cards que o teto teria segurado nesta batida (urgente e «Origem:
#                    pedido» passariam). Medida PARTIAL é piso: «pelo menos N», e o que parece `ok` sai `unmeasured`. A mudança
#                    de faixa de um dono entra no sha. A fase 2 (ligar o teto) vem depois de uma semana de medida.
#                    HISTÓRICO: <estado>/wip-history.tsv (0600, 14 dias, sob trava, regravação atômica), uma linha por dono e
#                    batida: epoch, dono, total, faixa, teria segurado, exceções, medida, sessão. «-» = não medido, nunca zero;
#                    com medida PARTIAL, o «teria segurado» e as exceções saem sempre «-».
#                    Limites: (1) sem --self as vagas de agente não se medem: o «teria segurado» sai por baixo e a batida não
#                    grava, e a saída não avisa; na batida calada, a linha torta que a regravação tira também não sai dita; (2) «sem dono» dá sempre zero, porque card sem prefixo não é ofertado; (3) o card de dois donos conta
#                    nos dois quando a sessão que o receberia tem os dois rótulos: não some os donos.
#   DATA É PREVISÃO (2026-11-21, reforço do maestro: «nem toda data é espera»): card com dueDate futura e nó open com
#                    x_due futura são trabalho PRONTO e saem como «adiantável (prevista <data>)», salvo quando a espera
#                    está DECLARADA: no título (WAIT_TITLE: «· maestro», «bloqueado no/por», «aguarda <quem>», «esperando»,
#                    «janela de observação»), numa linha do corpo do card que COMEÇA pela causa (WAIT_DECL: «Aguarda:»,
#                    «Espera:», «Bloqueado no maestro», «Pré-registro:», «Janela de observação:», «Gatilho:»), ou no campo
#                    estruturado `x_wait:` do nó. A narrativa do nó NÃO conta: a revisão isolada mediu que o selo do
#                    /meta:decide acrescenta o pedido sob o «Gatilho: …» antigo, e o nó destravado sumiria. A regra só
#                    vale para card com data futura (card sem data segue a regra do título da fase 2); no nó, o
#                    `x_wait:` vale com ou sem x_due (KG-268), e o título só com x_due futuro. «Hoje» é a data no
#                    fuso BATON_TZ (padrão America/Sao_Paulo). Doutrina: baton-doctrine.md, cláusula 11.
#   OFERTA           informação, nunca despacho: card, dono e sessão. No --quiet a batida NÃO cala enquanto houver
#                    IDLE_WITH_BACKLOG ou vaga com trabalho pronto (SAC-508).
#   DESPACHAR        (SAC-584, 2026-11-29) a oferta vira LINHA DE AÇÃO EXIGIDA quando, ao mesmo tempo, há vaga livre (a
#                    sessão ociosa dona do card, ou vaga de agente medida > 0 desta sessão), o load de 1 min está abaixo do
#                    RESUME da régua do lease de carga (ONION_LOAD_RESUME, senão o conf do lease do core, senão 12) e o card é pronto do
#                    dono. Medido na noite de 29/11: com vaga livre, carga abaixo de 3 e backlog cheio, o core ficou 5 h
#                    ocioso, porque a oferta saía no meio do relatório. A linha «DESPACHAR: <card> …» sai ANTES de tudo, em
#                    todo formato (no --tsv, `dispatch`), e a batida não cala enquanto ela existir. Carga não medida = sem
#                    DESPACHAR e lacuna dita. Segue nível 0: o pulso mede e exige; quem despacha é a sessão.
#   DRENAR           (SAC-1293, 2026-12-15) linha de ação exigida com CARGA ALTA e FILA PARADA juntas. Medido em 15/12: das
#                    ~11Z às ~14:20Z a carga ficou entre 20 e 31, a cabeça da fila de PRs ficou horas com «FALTA carga» e o
#                    /loop não emitiu ação. Carga alta: a sequência contínua de batidas ≥ BATON_DRAIN_LOAD (padrão 15) no
#                    histórico <estado>/load-history.tsv (epoch, load1, cpu_total, cpu_steal e, desde o SAC-1344, as 6 medidas da batida; 14 dias, atômico, 0600;
#                    linha torta, byte inválido ou load não finito vira uma lacuna), terminando na atual e cobrindo
#                    ≥ BATON_DRAIN_MIN_S (300 s). Cada buraco da sequência ≤ BATON_DRAIN_GAP_S (1200 s); buraco maior a
#                    quebra. LIMITE DA CORRIDA: duas sessões gravando o histórico ao mesmo tempo podem perder uma linha (a
#                    última regravação vence). Fila parada, cada sinal nomeado: PR do censo verde parado há ≥ 20 min; a
#                    cabeça da fila (ops/pr-queue.sh head + ops/pr-ready.sh (core-only), cache de BATON_PR_QUEUE_TTL) com
#                    toda linha começando por «FALTA carga »; bilhete vivo
#                    queue.<pid> no diretório do lease de carga. Fila sem medida (sem PRs e sem cabeça) = lacuna, sem
#                    DRENAR. Roubo de CPU (delta do steal ÷ delta do total do /proc/stat) acima de 50% vai na linha: drenar
#                    ajuda pouco, a alavanca é o OFFLOAD. Topo, --tsv `drain`, sha, carimbo `drain <load> <min>`.
#   OFFLOAD          só junto com o DRENAR: o card [core] PRONTO de maior estimate (sem estimate, a prioridade), fora de
#                    ciclo (.claude/sessions/_cycle/<card>), de sessão (STATE.md ou context.md que o cite) e de worktree
#                    (caminho ou branch com o id), vai INTEIRO à 1ª rota de <estado>/offload-routes.tsv (rótulo⇥endereço).
#                    Sem rota: «OFFLOAD sem rota declarada», sem ação nem carimbo. --tsv `offload`, carimbo `offload <card>
#                    <rótulo> <endereço>`. Quem cobra os dois é o stop-baton-dispatch-guard.sh, barras (4) e (5).
#   DECIDIDO E PARADO (KG-vps-517, 2026-12-24) o card que o maestro decidiu ou cobrou e ninguém começou. Medido em 24/12: dois
#                    cards decididos por ele ficaram 2 e 3 dias no Backlog sem a batida dizer. Critério, só com o que está
#                    escrito: (1) estado backlog, unstarted ou triage; (2) linha «Origem: pedido» na descrição; (3) uma linha
#                    que COMEÇA por «Decisão do maestro» ou «Cobrança do maestro» (aceita título e negrito, não item de
#                    lista), na descrição (vale a data em que o card nasceu) ou num comentário (a data dele); (4) a 1ª dessas
#                    datas tem BATON_DECIDED_HOURS (24) ou mais. Só «pedido», sem a linha, não acusa. Sai da lista em In
#                    Progress, ou com um comentário posterior que tenha a linha `ADIADO até AAAA-MM-DD: <motivo>`, enquanto a
#                    data não passa; decisão nova depois do ADIADO reabre a conta a partir dela. CUSTO: os comentários se
#                    leem por `tm.sh comment.list`, no máximo BATON_DECIDED_CALLS (8) por batida, 4 de cada vez; o card sem
#                    mudança (updatedAt) vem do cache <estado>/decided-cache-<repo>.json (só datas), o intocado desde que
#                    nasceu não se lê. O que não foi lido sai NOMEADO na lacuna. Topo da saída, --tsv `decided_stalled`
#                    (idle_min = minutos parado) e `decided_scan`, sha, e o --quiet não cala, com qualquer carga. O cache do
#                    backlog (300 s) atrasa a saída da lista em até 5 min. Comentário não lido (teto, falha, lista truncada)
#                    também não deixa o --quiet calar, e o card de marca já conhecida segue acusado, com o aviso na linha.
#                    ADIADO com data que não existe não segura o card e sai na lacuna. LIMITES: sem data de nascimento, a
#                    decisão da descrição não é datada; relógio adiantado do provider atrasa a acusação (comentário com data
#                    futura); a marca exige texto em NFC (acento composto); a marca é declaração de quem escreve.
#   RECUSA COM PRAZO (KG-vps-554, 2026-12-24) medido em 24/12: 352 de 383 linhas iguais entre duas batidas; o DESPACHAR voltava
#                    com o motivo da recusa já escrito no card. `--refuse <card> --reason "<motivo>" [--for 6h]` grava em
#                    <estado>/refusals.tsv (0600: card em maiúsculas, quem, quando, até quando, motivo) e sai sem medir. Motivo com
#                    menos de 3 palavras ou 10 letras (ou uma letra só repetida), prazo acima de 24 h, sessão desconhecida ou
#                    --self diferente do CLAUDE_CODE_SESSION_ID: negado (rc 2). A recusa vale SÓ para a sessão que recusou: até
#                    o prazo, a oferta, o DESPACHAR, a escada, o carimbo e o OFFLOAD dela pulam o card e vão ao próximo; vencido,
#                    ele volta. O topo diz «recusados com prazo: N (ids)». As outras sessões leem
#                    «recusados por outra sessão: <card> · recusado por <sessão> até <hora>: <motivo>», e a que também é dona
#                    segue recebendo o card. Na batida calada, só contagem e ids; a linha só traz card do backlog
#                    pronto. O --refuse não confere se o id existe.
#                    Linha torta ou gravada além de agora + 60 s não vale, e registro ilegível não cala nada: lacuna dita. Com
#                    byte inválido, o --refuse separa o arquivo em refusals.tsv.unreadable-<epoch>, grava um novo e diz os dois.
#                    A recusa não muda a classe da sessão nem a contagem de cards prontos, e o comentário no card segue devido.
#                    SHA: a recusa não entra nele por si. Ele muda quando ela (ou o vencimento dela) muda a oferta, o DESPACHAR,
#                    a escada, o OFFLOAD, a lista de épicos sem fatia executável ou uma lacuna; recusar card que não estava em
#                    nenhum deles, ou só trocar motivo ou prazo, não o muda.
#                    ÉPICO com fatia aberta (o campo `parent` da lista) nunca é ofertado nem vai ao OFFLOAD. Com fatia ofertável, a fatia é; sem
#                    nenhuma, uma linha diz «épico X: nenhuma fatia executável» com o motivo de cada uma (até 3).
#                    LIMITE: a lista só traz backlog, unstarted e triage; épico cuja única fatia aberta já está em
#                    andamento ainda é ofertado. Provider sem o campo `parent`: dito, e a oferta sai como antes.
#                    RESUMO só no --quiet (o --tsv e o --markdown seguem inteiros): AGENT_SILENT de mais de 24 h e
#                    SESSION_NOT_IN_TMUX contados numa linha cada; ESCALATE_WAIT numa linha por causa, com a contagem, TODO P1
#                    e os 3 primeiros ids do resto, por prioridade; o decidido e parado com recusa no prazo numa linha com os ids, sem calar a
#                    batida. DESPACHAR, ESCALATE_PEER e ESCALATE_NEW_SESSION nunca se resumem.
#   BATIDA PRÓPRIA   o relatório e o --tsv (`self_beat`) dizem há quantos minutos a sessão --self rodou a batida anterior.
#   DOIS PROCESSOS   (KG-vps-502) com dois processos no mesmo id, a linha é a do que não está suspenso; empate, a do de
#                    atividade mais recente. A nota da sessão diz os pids. A ordem da lista de peers não decide.
#   --record (SAC-509, desligado por padrão): acrescenta a <estado>/pulses.tsv uma linha por sessão medida:
#                    epoch · sha · sessão · classe · min ociosa · tamanho da fila · oferta feita · aceita. «aceita» sai `-`:
#                    o pulso não sabe se a sessão pegou o card; quem fecha é a batida seguinte, cruzando as linhas.
#   SUBAGENTES (SAC-421, 2026-11-12) de cada sessão viva e desta: <projects>/*/<sessão>/subagents/agent-<id>.jsonl e os
#   da ferramenta Workflow em subagents/workflows/<run>/agent-<id>.jsonl (o <id>.output em /tmp/claude-<uid>/…/tasks/ é
#   symlink para o primeiro). Lê o CONTEÚDO do transcript do subagente. Pendente = tool_use sem tool_result do MESMO id;
#   nem texto do usuário (a cutucada do líder) nem nova mensagem do assistente fecham pendência (pendência aberta nunca é DONE):
#   AGENT_STALLED    há pendente e o mtime passou de --stall-min (padrão 15). Mede o SINTOMA, não a causa: aprovação
#                    sem quem responda, comando pendurado, harness travado e ferramenta longa legítima saem iguais.
#   AGENT_SILENT     sem pendente, sem fim e sem escrita além do teto (nomeia o «Exit code 137» do último resultado).
#   AGENT_RUNNING    pendente mais novo que o teto, ou escrita recente sem fim.
#   AGENT_DONE       texto final do assistente, relatório entregue (SubagentHandback, ou StructuredOutput no agente de
#                    Workflow) ou interrupção pelo humano. A idade é a da última entrada user/assistant (attachment não conta).
#   AGENT_UNMEASURED transcript ilegível ou sem entrada user/assistant: NÃO medido, nunca «não parado».
#   O comando pendente sai com segredo trocado por [REDACTED] (por LISTA: o que não está nela passa) e a home por ~. Só STALLED, SILENT e UNMEASURED entram no
#   sha. Não sabe se o processo do subagente vive (o harness não expõe pid por subagente): um pendurado E morto sai STALLED.
#   PEÇAS (D_BACKBONE_OWNER_1112, 2026-11-12): todo membro `piece: true` do members.yaml tem sessão dona. Dono em ordem
#   fixa, parando na 1ª: owner_session do members.yaml → owners.tsv (linha cujo rótulo é o id da peça) → a sessão do core.
#   Casa pelo NOME da sessão viva (não UNREACHABLE), nunca pelo ref. Aviso, nunca bloqueio; cada aviso traz o card de
#   arranque (texto: o pulso nunca abre sessão):
#   PIECE_OWNED               há sessão viva com o nome do dono.
#   PIECE_UNOWNED             nenhuma sessão viva com esse nome, nem sessão viva no repo da peça.
#   PIECE_OWNER_NAME_MISMATCH há sessão viva com cwd no repo da peça, com outro nome: a retomada troca ref e nome, e o
#                             desencontro não pode sair como dono ausente (pedido de rigor da curadoria).
#   PIECE_UNMEASURED          sem a lista de peers não há nome a casar, ou o leitor de posse falhou: NÃO medido, nunca «sem dono».
#   O 1º degrau (owner_session) é lido pelo LEITOR ÚNICO de posse, .claude/utils/orchestration/ownership.sh (o mesmo do
#   ops/session-open.sh (core-only), D_SESSION_ONE_OWNERSHIP_REGISTRY_BY_NAME_1120); BATON_OWNERSHIP troca o caminho (bancada).
#   HIGIENE (D_SESSION_HYGIENE_TMUX_WORKTREE_1114, 2026-11-14): por PROCESSO interativo vivo dos peers, lendo <proc>
#   (BATON_PROC, padrão /proc): stat (estado, ppid), comm e, SÓ do processo `claude`, a chave TMUX do environ (presença;
#   o resto do ambiente nunca sai). Aviso, nunca bloqueio; cada aviso traz o comando de cura como texto:
#   SESSION_STOPPED        estado T|t (Ctrl+Z, SIGSTOP): suspensa e invisível, o harness segue listando idle.
#   SESSION_NOT_IN_TMUX    sem TMUX e sem ancestral tmux (ex.: mosh-server→bash): sem reanexar e sem sobreviver a reboot/fim do terminal.
#   SESSION_SAME_CHECKOUT  duas interativas vivas no mesmo topo git: a 2ª abre com `claude --worktree`.
#   SESSION_CAP            SESSÕES interativas distintas (dedupe por sid; a retomada em dois terminais conta uma) acima de --max-interactive.
#   SESSION_NATIVE_BG_LONG_DUTY (2026-11-24) sessão de FUNDO NATIVO viva que é dona de peça ou de batuta: owner_session do
#                          registro de posse (members.yaml e lista privada; pelo nome sem o sufixo « (N)» ou pela pasta), dona de
#                          peça, rótulo no owners.tsv, concessão no grants.tsv, ou a sessão do core. A cópia de fundo (tecla ←) nasce
#                          sem o canal da campainha e o daemon de fundo é transitório. Cura: `claude stop <id> && bash
#                          ops/session-open.sh <nome> --resume <id>` (core-only), que volta ao tmux com o canal.
#   SESSION_STALE_BG_RECORD (2026-11-24) registro de fundo MORTO pela regra única e sem sinal de vida (startedAt ou mtime do
#                          transcript) há mais de 24 h. Cura proposta: `claude rm <id>`, ATO DO MAESTRO: o pulso só oferece, nunca roda.
#                          O padrão é SESSION_CAP_DEFAULT, logo abaixo do cabeçalho: o ÚNICO lugar do número no código, ao lado do
#                          id da decisão vigente (SESSION_CAP_DECISION). O --check-cap confere que a decisão existe, não foi
#                          superada (aresta SUPERSEDES) e diz o número, e que baton.md e baton-doctrine.md citam o mesmo.
#   SESSION_CHILD          (2026-11-29, D_SESSION_AUTONOMY_GUARD_MERGE_1129) sessão FILHA declarada em children.tsv no diretório de
#                          estado (`filha<TAB>dona<TAB>permanent|temporary<TAB>até AAAA-MM-DD|-<TAB>ref`), viva: informa a dona, que
#                          responde por ela («cada sessão é Persona e é RESPONSÁVEL por cada sessão» que abre). Conta no teto.
#   SESSION_TEMP_EXPIRED   filha temporary viva com o «até» vencido: a DONA encerra (cura como texto: `claude stop <id>` e a linha
#                          sai do children.tsv). Quando o teto bate, quem decide é o CORE, a batuta do ecossistema: a dona da
#                          sessão nova pede, e o core estaciona uma ociosa (parked.tsv) ou nega; o pulso só avisa.
#   Estado ou árvore ilegível é lacuna (HYGIENE_UNMEASURED), nunca «em tmux».
#   CICLO (SAC-577, peça A = SAC-589, 2026-11-29): por worktree do repo, o veredito do critério ÚNICO
#   .claude/validation/cycle-classify.sh (achado ao lado; nunca reimplementado aqui). AVISO, nunca bloqueio:
#   CYCLE_IMPORTANT_NO_SESSION  branch com trabalho importante (diff fora de doc/projeção) e sem sessão de feature.
#                          Só avisa a worktree recente (HEAD com menos de BATON_CYCLE_AGE_DAYS dias) ou com sujeira; a
#                          antiga sai contada numa linha (branch já mergeada por squash segue com diff contra o merge-base), e a
#                          worktree sem sujeira cujo conteúdo já está na base (in-base) ou de upstream apagado ([gone]) é resíduo, não frente.
#   CYCLE_UNMEASURED       o critério falhou ou não achou merge-base: lacuna, nunca «ciclo ok».
#   CPU, ÓRFÃOS E /tmp (SAC-1137, 2026-12-15): um censo de <proc> em fundo (sob `timeout`, em paralelo com o decide-census, sem
#   somar tempo de parede) tira DUAS fotos numa janela (BATON_CPU_WINDOW_S, padrão 10 s). O `ps pcpu` engana nas rajadas
#   (SAC-1131); aqui a CPU é o delta de utime+stime de cada processo, mais o cutime+cstime dos filhos colhidos na janela,
#   descontado o que esses filhos já tinham na 1ª foto (somar a vida inteira deles superestimava). Processo que nasceu na
#   janela entra com o tempo todo. Limite declarado: filho que morre na janela depois de mudar de pai desconta do pai errado
#   (o delta não fica negativo). Três medidas, nível 0 (mede e informa: nunca mata processo nem apaga arquivo; a cura é texto):
#   CPU por sessão   cada processo soma no ancestral mais próximo que é o pid de uma sessão viva; sai o total da máquina e o
#                    que fica fora das sessões.
#   ÓRFÃO            pai 1 ou pai `systemd` (o subreaper do usuário), uid ≠ 0, fora de cgroup `.service` e fora dos
#                    daemonizadores (mosh-server, servidor tmux, systemd, gpg-agent, ssh-agent, dbus-daemon); medido em 15/12:
#                    27 mosh-server e 10 servidores tmux de pai 1, todos legítimos. O passo longo que um agente lança com
#                    nohup também fica com pai 1 (medido: um `git commit` com o pre-commit e a bancada embaixo, ~600%), então
#                    o órfão pesa pela SUBÁRVORE (ele e os descendentes) e a cura pede à dona que confira antes de encerrar.
#                    PESADO = subárvore com CPU ≥ BATON_ORPHAN_CPU_PCT (50) na janela E idade ≥ BATON_ORPHAN_AGE_S (600).
#                    Dona = a sessão de cwd mais longo que contém o cwd dele; a CPU da subárvore soma nela, discriminada
#                    («em órfãos pelo cwd»). O pesado acorda o --quiet e entra no sha; quem avisa a dona pelo soquete é a
#                    sessão do /meta:baton.
#   /tmp acumulado   os DIRETÓRIOS /tmp/tmp.* (BATON_TMP_ROOT) e os com mais de BATON_TMP_OLD_DAYS (3) dias, contados depois da 2ª
#                    foto (dentro da janela a varredura comia o orçamento da CPU). A cura da origem é o SAC-1136.
#   Limites: o censo e o timeout dele saem da conta; sessão viva sem pid no censo e órfão sem idade (uptime ilegível) são
#   lacuna dita; órfão de outra conta (uid ≠ 0) também conta.
#   <proc> ilegível, censo além do teto (BATON_PROC_CENSUS_TIMEOUT_S, padrão 40) ou /tmp lido pela metade: lacuna dita, nunca 0.
#   RASCUNHOS E SOBRAS (SAC-1647, 2026-12-26): outro censo em fundo, em prioridade ociosa (nice 19, ionice -c3), mede o tamanho
#   da pasta de rascunhos de cada sessão viva (<raiz>/<projeto>/<id>/, somada entre projetos: medido, 10 sessões tinham 24
#   pastas) e das sobras de bancada (tmp.* e onion-bench.* desta conta, paradas há mais de 6 h). Só tamanho, idade e caminho:
#   nenhum arquivo é aberto. A unidade é cada subpasta de 2º nível (uma cópia de repo por revisão), com cache em
#   <estado>/scratch-size.json: cada batida mede as que faltam, e a subpasta que sozinha não cabe
#   no tempo da batida fica em «pelo menos N» (a leitura recomeça do zero). Validade de BATON_SCRATCH_TTL_S
#   (6 h); a sobra, de 7 dias se ninguém mexeu nela. O que falta medir sai «pelo menos N» ou NÃO MEDIDO, nunca 0.
#   Limites, da linha de base de 2026-12-26 (MiB). Por sessão BATON_SCRATCH_LIMIT_MB=5134, PROVISÓRIO: é a média geométrica do
#   maior vão (… 195, 1301, 2564, 2682 | 9830), com uma pasta só no topo. Sobras BATON_LEFTOVER_LIMIT_MB=5327, o que o pior dia
#   medido deixou (22/12; mediana de 14 dias 920): compara o ACÚMULO com um dia, e o acumulado medido era 25,4 GiB.
#   O aviso entra no limite e só sai abaixo de 80% dele, com medida inteira; sem ela, fica o último aviso provado
#   (<estado>/scratch-alert.json). No sha entra só quem está no aviso: tamanho e falta de medida ficam no texto.
#   Hardlink se desconta dentro da subpasta; entre subpastas conta repetido. Nunca bloqueio; a cura é da dona, o pulso não apaga.
#   PASTA SEM DONA (KG-vps-954): o harness novo põe o rascunho em <raiz>/s/<id>/scratchpad, e o id não diz a sessão. Cada s/* se
#   mede como mais uma raiz, com a dona «não identificada», viva ou não; ligar o id à sessão fica para depois.
#   ENTRADAS (KG-vps-954, 2026-12-29): a mesma varredura conta arquivos e pastas, hardlink repetido incluso, porque apagar custa por
#   entrada e não por byte: a partida da VPS ficou 23min52 presa limpando o /tmp. Soma rascunhos das sessões vivas, <raiz>/s/* e sobras. Ficam
#   fora, e o texto diz: rascunho por projeto de sessão morta, sobra com menos de 6 h, pasta de outro prefixo, outra pasta da raiz (ex.: bash-edit-diff) e arquivo solto. BATON_ENTRIES_LIMIT=250000, PROVISÓRIO e sem linha de base (o
#   /tmp daquele dia se perdeu): perto de 30 cópias do core, com 6,7 mil arquivos cada. Cache sem a contagem se mede de novo.
#   Teto do que dá para medir: atividade é escrita no transcript ou prompt; uma sessão que só espera um processo
#   longo em primeiro plano escreve no transcript ao voltar, então sai ociosa enquanto espera (o harness diz busy e
#   isso vence, quando a lista de peers foi lida). Sem lista de peers, a classe é só pela idade do farol.
#
# ── MODO SILENCIOSO (o /loop) ───────────────────────────────────────────────────────────────────
#   --quiet --last-sha <sha> [--since <iso>]: a batida sem mudança sai em UMA linha, e SÓ quando o sha do estado bate
#   com o --last-sha (classe e fila de cada sessão, CI e PARADO de cada PR, PARADO de cada worktree, os ids dos sinais
#   pendentes, perguntas, carga, e o que foi ou não medido). O --since só ACRESCENTA eventos datados (sessão nova, sessão
#   que ficou ociosa, pergunta nova, PR que se moveu); sozinho ele não cala nada: sem --last-sha não há base e a batida
#   fala. A linha única carrega o aviso do que não foi medido (PRs, sinais, perguntas, parada).
#
# Uso:  bash .claude/validation/baton-pulse.sh [<repo>] [--markdown|--tsv] [--quiet] [--since <iso|epoch>]
#                [--last-sha <sha>] [--idle-min N] [--stall-min N] [--peers <arquivo.json|->] [--no-peers] [--no-family]
#                [--skip-repo <caminho>]... [--no-gh] [--self <sessionId>] [--max-interactive N] [--no-backlog] [--record]
#                [--linear-archive-apply] [--snapshot] [--diary] [--pr-census]
#       bash .claude/validation/baton-pulse.sh --refuse <card> --reason "<motivo>" [--for <N>h|<N>m] [--self <sessionId>]
#       bash .claude/validation/baton-pulse.sh [<repo>] --check-cap   (o teto: decisão vigente × medidor × docs; rc 0|1)
# Env (bancada; todo override ativo é DECLARADO na saída):
#   BATON_NOW=<epoch>  BATON_STATE_DIR=<dir> (padrão ~/.local/state/onion/baton)  BATON_PROJECTS_DIR=<dir>
#   BATON_DECIDE_TSV=<arquivo> (saída pronta do decide-census --tsv)  BATON_CLAUDE=<binário>  ONION_ASK_DIR=<dir>
#   BATON_LIVENESS=<session-liveness.sh> (bancada: a regra de «viva» mutada)  BATON_PROC=<dir> (um /proc falso: a bancada da higiene)  BATON_TOPLEVEL_TIMEOUT_S=<seg> (teto do rev-parse por cwd, padrão 5)
#   BATON_TM=<tm.sh> (bancada: um task manager falso)  BATON_BACKLOG_TTL_S=<seg> (cache do backlog, padrão 300)
#   BATON_CYCLE=<cycle-classify.sh> (bancada: o critério mutado)  BATON_CYCLE_AGE_DAYS=<dias> (janela do aviso do ciclo, padrão 7)
#   BATON_CONFIG_DIRS=<dir[:dir]> (pastas de config extras; fonte de produção, não override: sai na linha «pastas de config»)
#   BATON_BACKLOG_BALANCE=<backlog-balance.py> (bancada: o medidor do saldo) BATON_BACKLOG_BALANCE_TTL_S=<seg> (padrão 3600)
#   BATON_LINEAR_ARCHIVE=<linear-archive.sh> (bancada: o arquivador falso)  BATON_LINEAR_ARCHIVE_TTL_S=<seg> (cache, padrão 600)
#   BATON_CARD_NODE=<card-node.py> (bancada: o medidor falso)  BATON_CARD_NODE_TTL_S=<seg> (cache da linha, padrão 3600)
#   BATON_CYCLE_JOBS=<n> (workers da varredura da trava do ciclo, padrão 4)  BATON_AGENT_CACHE=0 (desliga o cache do parse dos
#   transcripts de subagente entre batidas, em <state>/agent-parse-cache.json; SAC-855: o pulso caiu de 196 s para ~40 s, medido em 06/12)
#   BATON_ALARM_DIR=<dir> (padrão ~/.local/state/onion/alarms, contrato do onion-vps-vaultwarden, SAC-894)
#   BATON_ALARM_SOURCES=<a,b> (fontes esperadas; padrão: ops/alarm-sources.txt do checkout (core-only); sem ele, nenhuma)
#   BATON_PROC_B=<dir> (bancada: a 2ª foto do censo de CPU, lida sem dormir; a janela vale BATON_CPU_WINDOW_S)
#   BATON_CPU_WINDOW_S  BATON_ORPHAN_CPU_PCT  BATON_ORPHAN_AGE_S  BATON_TMP_ROOT  BATON_TMP_OLD_DAYS  BATON_PROC_CENSUS_TIMEOUT_S (SAC-1137)
#   BATON_SCRATCH_ROOT=<dir> (padrão /tmp/claude-<uid>)  BATON_SCRATCH_BUDGET_S (25)  BATON_SCRATCH_TTL_S  BATON_SCRATCH_LIMIT_MB
#   BATON_LEFTOVER_LIMIT_MB (SAC-1647; as sobras saem de BATON_TMP_ROOT)  BATON_SCRATCH_WAIT=1 (bancada: espera o censo, sem o corte da colheita)
#   BATON_ENTRIES_LIMIT (KG-vps-954)
#   BATON_PROCSTAT=<arquivo> (bancada: o /proc/stat do roubo de CPU)  BATON_PRQ_HEAD_FILE=<arquivo> (bancada: a cabeça da fila
#   pronta, `<PR>⇥<rc do pr-ready>⇥<FALTAs separadas por |>`)  BATON_DRAIN_LOAD=<n> (limiar do DRENAR, padrão 15; config, não override)
#   BATON_DRAIN_GAP_S=<s> (buraco máximo da sequência do DRENAR, padrão 1200)  BATON_DRAIN_MIN_S=<s> (duração mínima, padrão 300; config, não override)
#   BATON_DECIDED_HOURS=<h> (padrão 24)  BATON_DECIDED_CALLS=<n> (padrão 8)  (DECIDIDO E PARADO, KG-vps-517; config, não override)
# RETRATO E ALARMES (SAC-615): --snapshot roda o --tsv e grava <estado>/pulse-latest.tsv + pulse-latest.meta (0600, temporário
#   + rename) para o painel da vps-ops; falha, saída parcial ou cabeçalho diferente não substitui o anterior. Os alarmes
#   locais saem em «Com o maestro», no --tsv (kind alarm) e no --quiet, onde não deixam a batida calar. Detalhe no bloco
#   do --snapshot abaixo e no leitor de alarmes do Python.
# CENSO DE PRs PARA A MESA DO MAESTRO (KG-vps-572): --pr-census grava em ${ONION_CALLS_DIR:-$XDG_STATE_HOME/onion/calls}/
#   decide-latest.tsv o censo DESTA batida (o mesmo decide-census, com --measure; sem 2ª rodada), que a fonte `merge` do
#   scene_calls.py lê. Os repos de fora vêm de foreign-repos.txt na mesma pasta (um dono/nome por linha, # comenta): estado
#   local, nunca nome no repo. Com --snapshot (o caminho recomendado: o relógio de 10 min) a mesma rodada grava o retrato e
#   o censo, cada um por si; o resultado do censo sai no stderr e na chave pr_census (ok|partial|failed) do pulse-latest.meta,
#   sem mudar o rc. Não combina com --no-gh.
#   BATON_GH_BUDGET_S=<s> (padrão 60: teto somado do gh; estourou, o censo anterior fica e o resto do pulso segue)
#   BATON_CENSUS_TIMEOUT_S=<s> (padrão 180: teto do decide-census inteiro, a rede de segurança)
# TETO DO LINEAR (SAC-727, 2026-12-03): no --markdown, a seção «Teto de ativos do Linear» chama o ops/linear-archive.sh (core-only;
#   fora do core a seção não aparece). Sem --linear-archive-apply é DRY-RUN (diz quantos ativos e o que arquivaria); com
#   ele, acima do limiar (230) faz backup integral e arquiva os concluídos e cancelados, nunca card aberto nem épico com fatia
#   aberta. --no-backlog desliga (não lê o task manager). Cache de 10 min no estado da batuta; no --quiet só fala quando o
#   resultado não é «nada a fazer». A regra e o fail-closed do backup estão no cabeçalho do próprio ops/linear-archive.sh.
# Exit: 0 = medido (inclusive com lacunas DECLARADAS) · 2 = entrada quebrada (opção, data, python3/PyYAML ausente, ou a
#       regra de «viva» ilegível com a lista de peers lida: não se classifica sessão às cegas).
#       --check-cap: 0 = decisão, medidor e docs dizem o mesmo teto · 1 = desencontro (cada um nomeado) · 2 = entrada quebrada.
#       --snapshot: 0 = retrato gravado (no meta, rc=0 medido ou rc=3 degradado) · 1 = falha ao gravar ou saída parcial (o
#       anterior fica) · 2 = uso errado ou conflito de opção · 4 = checkout fora da branch exigida ou com mudança
#       (BATON_SNAPSHOT_REQUIRE_BRANCH) · 75 = trava ocupada (outra rodada) · outro = o rc do --tsv que falhou (o anterior fica).
# Determinístico, sem LLM, 0 tokens. Exercitado por lint-selftest.sh (run_baton_pulse_selftests).
# ===========================================================================
set -uo pipefail
# O TETO DE SESSÕES: o único lugar do número no código. Vem da decisão vigente no grafo
# (docs/onion/graph/coordenacao-selos-arquivo-2026-11.kg.yaml; D_SESSION_CAP_10_PLUS_5_AGENTS_1119 supera
# D_SESSION_CAP_8_AND_TMUX_MIGRATION_1116). Mudou a decisão: troque os dois aqui e rode --check-cap.
SESSION_CAP_DEFAULT="10"
SESSION_CAP_DECISION="D_SESSION_CAP_10_PLUS_5_AGENTS_1119"
# As vagas de agente de execução vêm da MESMA decisão («10 sessões + 5 agentes»); o --check-cap confere as duas.
AGENT_CAP_DEFAULT="5"
# A FAIXA de cards em andamento por dono (D_WIP_RANGE_3_TO_5_1225, KG-vps-695): até WARN livre, até CAP aviso, acima «over».
# O único lugar dos dois números. Fase 1: só aviso.
WIP_WARN_DEFAULT="3"
WIP_CAP_DEFAULT="5"
BACKLOG="1"; RECORD="0"; LARCH_APPLY="0"; DIARY="0"; PRC="0"
SNAPSHOT="0"; SNAP_CONFLICT=""; SNAP_ARGS=()
# o cabeçalho de colunas do --tsv é CONTRATO do retrato (--snapshot): o painel da vps-ops lê o pulse-latest.tsv por coluna.
# Mudou o cabeçalho no Python, o --snapshot recusa gravar até este valor mudar junto (e o consumidor ser avisado).
SNAPSHOT_HEADER=$'kind\tref\tclass\trepo\tidle_min\tqueue\tsource\tdetail\thost'
for _a in "$@"; do case "${_a}" in --snapshot|--tsv) ;; *) SNAP_ARGS+=("${_a}") ;; esac; done
CHECKCAP="0"; REFUSE=""; REASON=""; REFUSE_FOR=""; REFUSE_OPT=""
REPO=""; MAXI="${SESSION_CAP_DEFAULT}"; FMT="--markdown"; QUIET="0"; SINCE=""; LAST=""; IDLE="20"; STALL="15"; PEERS=""; NOPEERS="0"; FAMILY="1"; SKIP=""; NOGH="0"; SELF=""
_need() { [ $# -ge 2 ] && [ -n "$2" ] || { echo "baton-pulse: $1 exige um valor" >&2; exit 2; }; }
while [ $# -gt 0 ]; do
  case "$1" in
    --markdown|--tsv) FMT="$1"; [ "$1" = --markdown ] && SNAP_CONFLICT="${SNAP_CONFLICT} --markdown" ;;
    --quiet) QUIET="1"; SNAP_CONFLICT="${SNAP_CONFLICT} --quiet" ;;
    --snapshot) SNAPSHOT="1" ;;
    --since) _need "$@"; shift; SINCE="$1" ;;
    --last-sha) _need "$@"; shift; LAST="$1" ;;
    --idle-min) _need "$@"; shift; IDLE="$1" ;;
    --stall-min) _need "$@"; shift; STALL="$1" ;;
    --peers) _need "$@"; shift; PEERS="$1" ;;
    --no-peers) NOPEERS="1" ;;
    --no-family) FAMILY="0" ;;
    --skip-repo) _need "$@"; shift; SKIP="${SKIP}${SKIP:+
}$1" ;;
    --no-gh) NOGH="1" ;;
    --max-interactive) _need "$@"; shift; MAXI="$1" ;;
    --self) _need "$@"; shift; SELF="$1" ;;
    --check-cap) CHECKCAP="1"; SNAP_CONFLICT="${SNAP_CONFLICT} --check-cap" ;;
    --refuse) _need "$@"; shift; REFUSE="$1"; SNAP_CONFLICT="${SNAP_CONFLICT} --refuse" ;;
    --reason) [ $# -ge 2 ] || _need "$@"; shift; REASON="$1"; REFUSE_OPT="--reason" ;;
    --for) _need "$@"; shift; REFUSE_FOR="$1"; REFUSE_OPT="--for" ;;
    --no-backlog) BACKLOG="0" ;;
    --record) RECORD="1" ;;
    --linear-archive-apply) LARCH_APPLY="1" ;;
    --diary) DIARY="1"; SNAP_CONFLICT="${SNAP_CONFLICT} --diary" ;;
    --pr-census) PRC="1" ;;
    --*) echo "baton-pulse: opção desconhecida: $1" >&2; exit 2 ;;
    *) REPO="$1" ;;
  esac
  shift
done
[ "${DIARY}" = 1 ] && [ "${FMT}" = "--tsv" ] && { echo "baton-pulse: --diary não combina com --tsv (o diário grava a partir do pulso do relatório)" >&2; exit 2; }
[ "${PRC}" = 1 ] && [ "${NOGH}" = 1 ] && { echo "baton-pulse: --pr-census não combina com --no-gh (sem o gh não há PR medido)" >&2; exit 2; }
case "${STALL}" in ''|*[!0-9]*|0) echo "baton-pulse: --stall-min inválido (${STALL}) — inteiro >= 1" >&2; exit 2 ;; esac
case "${IDLE}" in ''|*[!0-9]*|0) echo "baton-pulse: --idle-min inválido (${IDLE}) — inteiro >= 1" >&2; exit 2 ;; esac
case "${MAXI}" in ''|*[!0-9]*|0) echo "baton-pulse: --max-interactive inválido (${MAXI}) — inteiro >= 1" >&2; exit 2 ;; esac
WIP_WARN="${BATON_WIP_WARN:-${WIP_WARN_DEFAULT}}"; WIP_CAP="${BATON_WIP_CAP:-${WIP_CAP_DEFAULT}}"
[[ "${WIP_WARN}" =~ ^[1-9][0-9]{0,3}$ ]] || { echo "baton-pulse: BATON_WIP_WARN inválido (${WIP_WARN}) — inteiro de 1 a 9999" >&2; exit 2; }
[[ "${WIP_CAP}" =~ ^[1-9][0-9]{0,3}$ ]] || { echo "baton-pulse: BATON_WIP_CAP inválido (${WIP_CAP}) — inteiro de 1 a 9999" >&2; exit 2; }
[ "${WIP_CAP}" -ge "${WIP_WARN}" ] || { echo "baton-pulse: BATON_WIP_CAP inválido (${WIP_CAP}) — menor que BATON_WIP_WARN (${WIP_WARN})" >&2; exit 2; }
case "${BATON_NOW:-0}" in *[!0-9]*) echo "baton-pulse: BATON_NOW inválido (${BATON_NOW}) — epoch em segundos" >&2; exit 2 ;; esac
for _v in BATON_SCRATCH_LIMIT_MB BATON_LEFTOVER_LIMIT_MB; do
  [[ "${!_v:-1}" =~ ^[0-9]{1,9}(\.[0-9]{1,3})?$ && "${!_v:-1}" =~ [1-9] ]] || { echo "baton-pulse: ${_v} inválido (${!_v}) — MiB, número maior que 0" >&2; exit 2; }
done
[[ "${BATON_ENTRIES_LIMIT:-1}" =~ ^[0-9]{1,9}$ && "${BATON_ENTRIES_LIMIT:-1}" =~ [1-9] ]] || { echo "baton-pulse: BATON_ENTRIES_LIMIT inválido (${BATON_ENTRIES_LIMIT}) — inteiro maior que 0, só dígitos" >&2; exit 2; }
case "${LAST}" in ''|*[!0-9a-f]*) [ -z "${LAST}" ] || { echo "baton-pulse: --last-sha inválido (${LAST}) — hexadecimal" >&2; exit 2; } ;; esac
# --since se valida ANTES de medir (o decide-census custa ~20 s com 79 worktrees, medido em 06/12): a forma completa o Python confere de novo
[ -z "${SINCE}" ] || LC_ALL=C grep -qE '^([0-9]+|[0-9]{4}-[0-9]{2}-[0-9]{2}([T ][0-9]{2}:[0-9]{2}(:[0-9]{2})?)?Z?)$' <<< "${SINCE}" \
  || { echo "baton-pulse: --since inválido (${SINCE}) — AAAA-MM-DD[THH:MM[:SS]][Z] (UTC) ou epoch" >&2; exit 2; }
# ── --refuse (KG-vps-554): grava a recusa com prazo e sai, sem medir. Regrava o registro inteiro sob trava (temporário +
#    rename): a recusa nova do mesmo card vence, a vencida sai, e linha torta vai para refusals.tsv.bad, dita.
[ -n "${REFUSE}" ] || [ -z "${REFUSE_OPT}" ] || { echo "baton-pulse: ${REFUSE_OPT} só vale com --refuse <card>" >&2; exit 2; }
if [ -n "${REFUSE}" ]; then
  [ "${SNAPSHOT}" = 0 ] || { echo "baton-pulse: --snapshot não combina com --refuse" >&2; exit 2; }
  # a recusa vale só para quem recusou: ninguém grava em nome de outra sessão
  [ -z "${SELF}" ] || [ -z "${CLAUDE_CODE_SESSION_ID:-}" ] || [ "${SELF}" = "${CLAUDE_CODE_SESSION_ID}" ] \
    || { echo "baton-pulse --refuse: --self é de outra sessão (CLAUDE_CODE_SESSION_ID diz quem é esta); nada gravado" >&2; exit 2; }
  command -v python3 >/dev/null 2>&1 || { echo "baton-pulse --refuse: python3 ausente, nada gravado" >&2; exit 2; }
  PYTHONDONTWRITEBYTECODE=1 python3 -I -B - "${BATON_STATE_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/onion/baton}" "${REFUSE}" "${REASON}" \
    "${REFUSE_FOR:-6h}" "${SELF:-${CLAUDE_CODE_SESSION_ID:-}}" "${BATON_NOW:-}" <<'PYREF'
import datetime, fcntl, os, re, sys, time
state, card, reason, dur, by, now = sys.argv[1:7]
now = int(now or time.time())
def reason_ok(r):   # 3 palavras e 10 letras, e não uma letra só repetida; a mesma régua no --refuse, no medidor e no hook
    L = [c.lower() for c in r if c.isalpha()]
    return len(L) >= 10 and len(set(L)) > 1 and sum(any(c.isalpha() for c in w) for w in r.split()) >= 3
def deny(m): print(f'baton-pulse --refuse: {m}; nada gravado', file=sys.stderr); sys.exit(2)
if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.#:-]{0,127}', card): deny('card fora do formato')
if not re.fullmatch(r'[A-Za-z0-9_-]{1,128}', by): deny('sem saber quem recusa (--self ou CLAUDE_CODE_SESSION_ID)')
reason = ' '.join(''.join(c if c.isprintable() else ' ' for c in reason).split())[:500]
if not reason_ok(reason): deny('a recusa pede um motivo de verdade: 3 palavras e 10 letras ou mais (--reason)')
key = card.upper()   # gravado e lido em maiúsculas; o comando do comentário sai com o id como veio
m = re.fullmatch(r'([0-9]{1,4})([hm])', dur)
secs = int(m.group(1)) * (3600 if m.group(2) == 'h' else 60) if m else 0
if not 0 < secs <= 86400: deny(f'prazo inválido ({dur}): <N>h ou <N>m, até 24h')
p = os.path.join(state, 'refusals.tsv')
try:
    os.makedirs(state, exist_ok=True)
    lk = os.open(p + '.lock', os.O_WRONLY | os.O_CREAT, 0o600); fcntl.flock(lk, fcntl.LOCK_EX)
    try: raw = open(p, 'rb').read()
    except FileNotFoundError: raw = b''
    keep, bad, aside = [], [], ''
    try: raw.decode('utf-8')
    except UnicodeDecodeError:   # o medidor e o hook não leem este arquivo: ele sai inteiro do caminho, com outro nome
        aside, n = f'{p}.unreadable-{now}', 1
        while os.path.lexists(aside): n += 1; aside = f'{p}.unreadable-{now}-{n}'
    for ln in raw.split(b'\n'):
        if not ln: continue
        try: f = ln.decode('utf-8').split('\t')
        except UnicodeDecodeError: continue   # fica no arquivo separado
        if len(f) != 5 or not all(re.fullmatch('[0-9]{1,12}', x) for x in f[2:4]) or int(f[2]) > now + 60: bad.append(ln)
        elif (f[0].upper(), f[1]) != (key, by) and int(f[3]) > now: keep.append(ln)   # a de outra sessão para o mesmo card fica
    mine = '\t'.join((key, by, str(now), str(now + secs), reason)).encode(); keep.append(mine)
    def put(path, lines, flags):
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | flags, 0o600); os.fchmod(fd, 0o600)
        with os.fdopen(fd, 'wb') as fh: fh.write(b'\n'.join(lines) + b'\n')
    if bad: put(p + '.bad', bad, os.O_APPEND)
    put(p + '.tmp', keep, os.O_TRUNC)
    if aside: os.rename(p, aside)
    os.replace(p + '.tmp', p)
    if mine not in open(p, encoding='utf-8').read().encode().split(b'\n'): raise OSError('a releitura não achou a recusa')
except (OSError, UnicodeDecodeError) as e:
    print(f'baton-pulse --refuse: NÃO gravei ({e})', file=sys.stderr); sys.exit(1)
if aside: print(f'baton-pulse --refuse: refusals.tsv tinha byte inválido e foi separado em {os.path.basename(aside)}; gravei um refusals.tsv novo com {len(keep)} recusa(s) legível(is)', file=sys.stderr)
if bad: print(f'baton-pulse --refuse: {len(bad)} linha(s) torta(s) saíram do registro para refusals.tsv.bad', file=sys.stderr)
until = datetime.datetime.fromtimestamp(now + secs, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
print(f'recusado com prazo: {card} até {until}. Falta o comentário no card: tm.sh comment.add {card} "não despacho porque …"')
PYREF
  exit $?
fi
REPO="${REPO:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
[ -d "${REPO}" ] || { echo "baton-pulse: alvo inexistente: ${REPO}" >&2; exit 2; }
# ── --snapshot (SAC-615): o RETRATO do pulso para o painel da vps-ops (tools/panel/gen-panel.py, que lê e nunca roda o
#    pulso: 36,7 s e 139 MB por rodada, medido em 07/12). Roda o próprio --tsv uma vez e grava, na pasta de estado:
#      pulse-latest.tsv   a saída do --tsv, 1ª linha = SNAPSHOT_HEADER (cabeçalho fixo), última = `sha\t<estado>…`
#      pulse-latest.meta  chave=valor por linha: at (ISO UTC, AAAA-MM-DDTHH:MM:SSZ), rc, sha (do medidor), duration_s,
#                         state_sha (o sha do estado medido), lines, gaps e, se degradado, degraded (rc=3: sem a
#                         lista de peers o retrato é gravado mas não viu as sessões; o painel o pinta de vermelho)
#    Atômico: temporário com ponto na MESMA pasta e rename; modo 0600 (umask 077). Rodada que falha (rc ≠ 0), sai
#    parcial (sem a linha final `sha`) ou com cabeçalho diferente NÃO substitui o retrato anterior: grava só
#    pulse-last-fail.meta (at, rc, reason, duration_s) e sai com o rc da falha (1 se o --tsv saiu 0 e veio incompleto).
#    Duas rodadas ao mesmo tempo: a 2ª sai 75 (trava ocupada) com reason=lock no pulse-last-fail.meta, nunca 0 calado.
#    BATON_SNAPSHOT_REQUIRE_BRANCH=<b>: o medidor só roda do checkout na branch <b>, sem mudança em .claude/validation,
#    .claude/utils e ops/load-lease.sh, que a rodada executa (rc 4). tsv e meta trocam em dois rename, não num só: o painel confere o state_sha do meta contra a
#    última linha do tsv. Quem agenda é o ato ops/baton-pulse-timer.sh (core-only, do maestro).
if [ "${SNAPSHOT}" = 1 ]; then
  [ -z "${SNAP_CONFLICT}" ] || { echo "baton-pulse: --snapshot não combina com${SNAP_CONFLICT} (o retrato é sempre o --tsv completo)" >&2; exit 2; }
  umask 077
  _sd="${BATON_STATE_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/onion/baton}"
  mkdir -p "${_sd}" || { echo "baton-pulse --snapshot: não criei ${_sd}" >&2; exit 2; }
  _snap_fail() {  # $1=rc $2=motivo: grava pulse-last-fail.meta (atômico, 0600) e sai com o rc; o retrato anterior fica
    local _f; _f="$(mktemp "${_sd}/.pulse-last-fail.meta.XXXXXX")" || exit "$1"
    printf 'at=%s\nrc=%s\nreason=%s\nduration_s=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2" "${3:-0}" > "${_f}" \
      && mv -f "${_f}" "${_sd}/pulse-last-fail.meta" || rm -f "${_f}"
    echo "baton-pulse --snapshot: retrato NÃO substituído ($2); o anterior fica" >&2; exit "$1"; }
  # CÓDIGO REVISADO (refutador externo do #1860): a unit roda o medidor do checkout principal, que pode estar numa
  # feature branch. Com BATON_SNAPSHOT_REQUIRE_BRANCH=<b> (a unit passa main), o medidor só roda se o checkout DELE
  # está na branch <b> sem mudança rastreada em .claude/validation, .claude/utils e ops/load-lease.sh; senão rc 4, sem medir.
  if [ -n "${BATON_SNAPSHOT_REQUIRE_BRANCH:-}" ]; then
    _here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    _br="$(git -C "${_here}" symbolic-ref -q --short HEAD 2>/dev/null)" || _br="(HEAD destacado)"
    [ "${_br}" = "${BATON_SNAPSHOT_REQUIRE_BRANCH}" ] \
      || _snap_fail 4 "o checkout do medidor está em ${_br}, não em ${BATON_SNAPSHOT_REQUIRE_BRANCH}: código não revisado não roda pelo relógio"
    _top="$(git -C "${_here}" rev-parse --show-toplevel 2>/dev/null)"
    git -C "${_top:-${_here}}" diff --quiet HEAD -- .claude/validation .claude/utils ops/load-lease.sh 2>/dev/null \
      || _snap_fail 4 "o checkout do medidor tem mudança não commitada em .claude/validation, .claude/utils ou ops/load-lease.sh"
  fi
  exec 9>>"${_sd}/.pulse-snapshot.lock"
  if ! command -v flock >/dev/null 2>&1; then echo "baton-pulse --snapshot: flock ausente: rodadas simultâneas NÃO são barradas (lacuna declarada)" >&2
  elif ! flock -n 9; then _snap_fail 75 "lock: outra rodada em curso segura a trava"; fi
  _t0="$(date +%s)"
  _st=""; _sm=""; _se=""; trap 'rm -f ${_st:+"${_st}"} ${_sm:+"${_sm}"} ${_se:+"${_se}"}' EXIT   # antes do mktemp: o 2º que falha não deixa o 1º
  _st="$(mktemp "${_sd}/.pulse-latest.tsv.XXXXXX")" && _sm="$(mktemp "${_sd}/.pulse-latest.meta.XXXXXX")" && _se="$(mktemp "${_sd}/.pulse-snapshot.err.XXXXXX")" \
    || { echo "baton-pulse --snapshot: mktemp falhou em ${_sd}" >&2; exit 2; }
  # o descritor 9 (a trava) NÃO vai ao filho: um neto que sobrevivesse seguraria a trava e calaria as rodadas seguintes
  bash "${BASH_SOURCE[0]}" "${SNAP_ARGS[@]}" --tsv 9>&- > "${_st}" 2> "${_se}"; _src=$?
  # o censo de PRs (--pr-census) já foi gravado, ou não, pela rodada: o resultado sai aqui mesmo que o retrato falhe
  _pcl=""; _pcs=""
  if [ "${PRC}" = 1 ]; then
    _pcl="$(LC_ALL=C grep -m1 '^baton-pulse --pr-census: ' "${_se}")" || _pcl="baton-pulse --pr-census: failed · a rodada não chegou ao censo"
    _pcs="${_pcl#*: }"; _pcs="${_pcs%% *}"; printf '%s\n' "${_pcl}" >&2
  fi
  _dur=$(( $(date +%s) - _t0 )); _at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  _why=""
  if [ "${_src}" != 0 ]; then _why="o --tsv saiu ${_src}"
  elif [ "$(head -n1 "${_st}")" != "${SNAPSHOT_HEADER}" ]; then _why="cabeçalho do --tsv diferente do SNAPSHOT_HEADER"; _src=1
  elif ! LC_ALL=C grep -qE $'^sha\t[0-9a-f]{16}\t' <<< "$(tail -n1 "${_st}")"; then _why="saída parcial (sem a linha final sha)"; _src=1; fi
  if [ -n "${_why}" ]; then
    printf 'at=%s\nrc=%s\nreason=%s\nduration_s=%s\n' "${_at}" "${_src}" "${_why}" "${_dur}" > "${_sm}" && chmod 600 "${_sm}" && mv -f "${_sm}" "${_sd}/pulse-last-fail.meta"
    echo "baton-pulse --snapshot: retrato NÃO substituído (${_why}); o anterior fica" >&2; tail -n 3 "${_se}" >&2
    exit "${_src}"
  fi
  _ssha="$(tail -n1 "${_st}" | cut -f2)"; _lines="$(wc -l < "${_st}")"
  _msha="$(sha256sum "${BASH_SOURCE[0]}" 2>/dev/null | cut -c1-16)"
  # MEDIDA DEGRADADA (refutador do SAC-615): sem a lista de peers (ex.: o `claude` fora do PATH da unit), o retrato
  # sai completo mas cego para as sessões. O critério é a linha de máquina `measure\tsessions\t<MEASURED|DEGRADED>` do
  # --tsv, nunca a prosa das lacunas; sem a linha, degradado também (fail-closed). Ele é gravado, com rc=3 e o motivo em `degraded`, para o painel
  # (vermelho com rc ≠ 0) não mostrar «ok» sobre um pulso que não viu as sessões. `gaps` conta as lacunas declaradas.
  _gaps="$(LC_ALL=C grep -c $'^gap\t' "${_st}")"; _mrc=0; _deg=""
  _meas="$(LC_ALL=C awk -F'\t' '$1 == "measure" && $2 == "sessions" { print $3 "\t" $8; exit }' "${_st}")"
  case "${_meas%%$'\t'*}" in
    MEASURED) ;;
    DEGRADED) _mrc=3; _deg="sessões não medidas: ${_meas#*$'\t'}" ;;
    *) _mrc=3; _deg="sessões não medidas: sem a linha measure/sessions no --tsv" ;;
  esac
  printf 'at=%s\nrc=%s\nsha=%s\nduration_s=%s\nstate_sha=%s\nlines=%s\ngaps=%s\n' "${_at}" "${_mrc}" "${_msha:-?}" "${_dur}" "${_ssha}" "${_lines}" "${_gaps}" > "${_sm}" \
    && { [ -z "${_deg}" ] || printf 'degraded=%s\n' "${_deg}" >> "${_sm}"; } \
    && { [ -z "${_pcs}" ] || printf 'pr_census=%s\n' "${_pcs}" >> "${_sm}"; } \
    && chmod 600 "${_st}" "${_sm}" && mv -f "${_st}" "${_sd}/pulse-latest.tsv" && mv -f "${_sm}" "${_sd}/pulse-latest.meta" \
    || { echo "baton-pulse --snapshot: a gravação falhou em ${_sd}" >&2; exit 1; }
  echo "baton-pulse --snapshot: ${_lines} linha(s) em ${_sd}/pulse-latest.tsv · ${_dur} s · estado ${_ssha}"
  exit 0
fi
# ── --check-cap: o teto dito em um só lugar (SAC-484). O número do código é SESSION_CAP_DEFAULT; a autoridade é a
#    decisão no grafo; a prosa (baton.md e baton-doctrine.md) é cópia conferida. Desencontro = rc 1, cada um nomeado.
if [ "${CHECKCAP}" = 1 ]; then
  command -v python3 >/dev/null 2>&1 || { echo "baton-pulse --check-cap: python3 ausente" >&2; exit 2; }
  PYTHONDONTWRITEBYTECODE=1 python3 -I -B - "${REPO}" "${SESSION_CAP_DEFAULT}" "${SESSION_CAP_DECISION}" "${AGENT_CAP_DEFAULT}" <<'PYCAP'
import sys, os, re, glob
repo, cap, dec, acap = sys.argv[1:5]
try:
    import yaml
except ImportError:
    print('baton-pulse --check-cap: PyYAML ausente', file=sys.stderr); sys.exit(2)
bad, found = [], None
for g in sorted(glob.glob(os.path.join(glob.escape(repo), 'docs/onion/graph/*.kg.yaml'))):
    try: d = yaml.safe_load(open(g, encoding='utf-8')) or {}
    except Exception as e: print(f'baton-pulse --check-cap: grafo ilegível {g}: {e}', file=sys.stderr); sys.exit(2)
    for n in d.get('nodes') or []:
        if isinstance(n, dict) and n.get('id') == dec: found = (g, n)
    for e in d.get('edges') or []:
        if isinstance(e, dict) and e.get('to') == dec and e.get('edge_type') == 'SUPERSEDES':
            bad.append(f'a decisão citada {dec} foi SUPERADA por {e.get("from")} ({os.path.relpath(g, repo)}): o teto do medidor está velho')
if not found: bad.append(f'a decisão citada {dec} não existe em docs/onion/graph/*.kg.yaml')
else:
    g, n = found
    if n.get('status') != 'done': bad.append(f'{dec} não está selada (status {n.get("status")!r}, esperado done)')
    # o número ancorado ao substantivo: o rótulo vigente também diz «5 agentes», «15» e «12» (carga), e um teto 5 ou
    # 15 não pode passar por eles (achado da revisão isolada, 2026-11-21)
    if not re.search(rf'(?<!\d){re.escape(cap)}\s+sess', str(n.get('label') or '')):
        bad.append(f'o rótulo de {dec} não diz o teto «{cap} sessões»: «{str(n.get("label") or "")[:120]}»')
    if not re.search(rf'(?<!\d){re.escape(acap)}\s+agentes', str(n.get('label') or '')):
        bad.append(f'o rótulo de {dec} não diz as vagas «{acap} agentes» (AGENT_CAP_DEFAULT): «{str(n.get("label") or "")[:120]}»')
for rel in ('.claude/commands/meta/baton.md', '.claude/commands/common/prompts/baton-doctrine.md'):
    p = os.path.join(repo, rel)
    try: txt = open(p, encoding='utf-8').read()
    except OSError: bad.append(f'{rel} ausente: não há como conferir o teto citado'); continue
    flat = re.sub(r'\s+', ' ', txt)
    # toda menção à flag, com ou sem crase, seguida do 1º número em até 30 caracteres sem dígito: «(padrão 4)»,
    # «`--max-interactive 4`», «: padrão 4» e «é 4» reprovam (achado da revisão isolada: a 1ª forma deixava passar)
    nums = re.findall(r'--max-interactive`?[^\d]{0,30}?(\d+)', flat)
    if not nums: bad.append(f'{rel}: não cita o padrão de `--max-interactive` (esperado «padrão {cap}» ou «({cap})»)')
    for x in nums:
        if x != cap: bad.append(f'{rel}: diz `--max-interactive` padrão {x}, o medidor usa {cap} ({dec})')
    if dec not in txt: bad.append(f'{rel}: não cita a decisão vigente {dec}')
if bad:
    for b in bad: print(f'CAP_MISMATCH\t{b}')
    sys.exit(1)
print(f'CAP_OK\t{cap}\t{dec}\tdecisão vigente, medidor, baton.md e baton-doctrine.md dizem o mesmo (vagas de agente: {acap})')
PYCAP
  exit $?
fi
git -C "${REPO}" rev-parse --git-dir >/dev/null 2>&1 || { echo "baton-pulse: sem índice git em ${REPO}" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "baton-pulse: python3 ausente — não meço sem ele (nunca 0 em silêncio)" >&2; exit 2; }

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMPD="$(mktemp -d)"; DC_PID=""; PC_PID=""; SZ_PID=""
# o censo roda em segundo plano (SAC-855): interrompido o pulso, ele não fica órfão escrevendo num TMPD apagado
# o kill vai ao `timeout` do censo, que repassa o TERM ao grupo inteiro (bash, Python e gh). Matar só o bash dele deixaria
# o Python órfão (medido no desenho anterior, sem o timeout)
# INT/TERM limpam, desarmam o EXIT e re-levantam o sinal: Ctrl-C também colhe o censo (revisor do pré-PR), uma vez só
# o censo de CPU (SAC-1137) roda sob `timeout`, que repassa o TERM ao Python: matar o timeout basta
_bp_cleanup() { [ -n "${DC_PID:-}" ] && kill "${DC_PID}" 2>/dev/null; [ -n "${PC_PID:-}" ] && kill "${PC_PID}" 2>/dev/null; [ -n "${SZ_PID:-}" ] && kill "${SZ_PID}" 2>/dev/null; rm -rf "${TMPD}"; }
# o sinal limpa e se re-levanta (idioma padrão): quem chamou o pulso num laço vê a morte por SIGINT/SIGTERM, não um exit 130
trap _bp_cleanup EXIT; trap '_bp_cleanup; trap - EXIT INT; kill -INT $$' INT; trap '_bp_cleanup; trap - EXIT TERM; kill -TERM $$' TERM
if [ "${PEERS}" = "-" ]; then cat > "${TMPD}/peers.json"; PEERS="${TMPD}/peers.json"; fi
[ -z "${PEERS}" ] || [ -r "${PEERS}" ] || { echo "baton-pulse: --peers ilegível: ${PEERS}" >&2; exit 2; }

# ── carga ── medida ANTES de lançar o censo em fundo (SAC-855, revisor do pré-PR): o censo ao lado inflava a
# carga que o pulso reporta e que o DESPACHAR compara com a régua.
LOAD_LINE=""
if [ -r /proc/loadavg ]; then LOAD_LINE="load1 $(cut -d' ' -f1 /proc/loadavg)"; else LOAD_LINE="não medida (/proc/loadavg ilegível)"; fi
_ll="$(git -C "${REPO}" rev-parse --show-toplevel 2>/dev/null)/ops/load-lease.sh"
if [ -f "${_ll}" ]; then
  bash "${_ll}" check >/dev/null 2>&1; case "$?" in 0) LOAD_LINE="${LOAD_LINE} · lease livre" ;; 3) LOAD_LINE="${LOAD_LINE} · lease OCUPADO (load ≥ HIGH)" ;; *) LOAD_LINE="${LOAD_LINE} · lease não mediu" ;; esac
else LOAD_LINE="${LOAD_LINE} · lease ausente neste papel"; fi
# o número da carga e o RESUME da régua, para o DESPACHAR (SAC-584). BATON_LOADAVG troca a fonte (bancada).
LOAD1="$(LC_ALL=C awk 'NR==1 { print $1 }' "${BATON_LOADAVG:-/proc/loadavg}" 2>/dev/null)"
case "${LOAD1}" in ''|*[!0-9.]*) LOAD1="" ;; esac
RESUME_RULE="${ONION_LOAD_RESUME:-}"
if [ -z "${RESUME_RULE}" ] && [ -r "${_ll%.sh}.conf" ]; then
  RESUME_RULE="$(LC_ALL=C awk -F= '$0 !~ /^[[:space:]]*#/ && $1 == "ONION_LOAD_RESUME" { sub(/^[^=]*=/, ""); gsub(/[[:space:]]/, ""); print; exit }' "${_ll%.sh}.conf")"
fi
case "${RESUME_RULE}" in ''|*[!0-9.]*) RESUME_RULE="12" ;; esac
# o roubo de CPU para o DRENAR (SAC-1293): a 1ª linha `cpu` do /proc/stat dá o total (soma dos campos) e o steal (o 8º
# campo numérico). BATON_PROCSTAT troca a fonte (bancada). Ilegível = os dois vazios, e o Python não diz nada do roubo.
CPU_TOTAL=""; CPU_STEAL=""
read -r CPU_TOTAL CPU_STEAL < <(LC_ALL=C awk '$1 == "cpu" { t = 0; for (i = 2; i <= NF; i++) t += $i; printf "%.0f %s\n", t, $9; exit }' "${BATON_PROCSTAT:-/proc/stat}" 2>/dev/null)
case "${CPU_TOTAL}:${CPU_STEAL}" in *[!0-9:]*|:*|*:) CPU_TOTAL=""; CPU_STEAL="" ;; esac

# ── CPU por processo, órfãos e /tmp (SAC-1137): o censo de <proc> em FUNDO, depois da carga (não a infla) e antes do
# decide-census, para a janela correr junto das seções longas. Duas fotos; o /tmp é contado depois delas. Teto
# externo (`timeout`) e interno (o orçamento, 5 s abaixo): estourou, sai lacuna. Colhido com `wait` antes do Python.
PC_FILE="${TMPD}/proc-census.tsv"; PC_RC=""
_pcw="${BATON_CPU_WINDOW_S:-10}"; case "${_pcw}" in ''|*[!0-9.]*) _pcw="10" ;; esac
_pct="${BATON_PROC_CENSUS_TIMEOUT_S:-40}"; case "${_pct}" in ''|*[!0-9]*|0*) _pct="40" ;; esac   # ≥ 1, sem zero à esquerda (08 é octal no $(( )), 0 desliga o timeout)
_pcd="${BATON_TMP_OLD_DAYS:-3}"; case "${_pcd}" in ''|*[!0-9.]*) _pcd="3" ;; esac
timeout "${_pct}" python3 -I -B - "${BATON_PROC:-/proc}" "${BATON_PROC_B:-}" "${_pcw}" "${BATON_TMP_ROOT:-/tmp}" "${_pcd}" \
  "$(( _pct > 10 ? _pct - 5 : _pct / 2 + 1 ))" "${BATON_NOW:-}" > "${PC_FILE}" 2> "${TMPD}/proc-census.err" <<'PCENSUS' &
import os, sys, time
proc_a, proc_b, win, tmp_root, old_days, budget, now_env = sys.argv[1:8]
win, old_days, budget = float(win), float(old_days), float(budget)
deadline = time.monotonic() + budget
HZ = os.sysconf('SC_CLK_TCK')
SELF = {os.getpid(), os.getppid()}   # o próprio censo e o `timeout` dele não entram na conta de ninguém
def out(*f): print('\t'.join(str(x).replace('\t', ' ').replace('\n', ' ') for x in f))
def snap(root, full):
    # pid → [comm, ppid, próprio (utime+stime), filhos colhidos (cutime+cstime), início, uid, cgroup, cwd]
    try: names = os.listdir(root)
    except OSError as e: return None, f'{root} ilegível: {e}'
    d = {}
    for p in names:
        if not p.isdigit(): continue
        if time.monotonic() > deadline: return None, f'{root}: o teto de {budget:g} s estourou no meio da leitura'
        b = os.path.join(root, p)
        try: s = open(os.path.join(b, 'stat'), encoding='utf-8', errors='replace').read()
        except OSError: continue   # o processo saiu entre o listdir e o open
        r = s.rfind(')'); f = s[r + 2:].split()
        try: v = [s[s.find('(') + 1:r], int(f[1]), int(f[11]) + int(f[12]), int(f[13]) + int(f[14]), int(f[19]), -1, '?', '?']
        except (IndexError, ValueError): continue
        if full:
            try:   # o uid real da linha Uid: do status; sem ela, o dono do diretório
                v[5] = next(int(x.split()[1]) for x in open(os.path.join(b, 'status'), encoding='utf-8', errors='replace') if x.startswith('Uid:'))
            except (OSError, StopIteration, ValueError, IndexError):
                try: v[5] = os.stat(b).st_uid
                except OSError: pass
            try: v[6] = open(os.path.join(b, 'cgroup'), encoding='utf-8', errors='replace').read().strip().split('\n')[-1].split(':')[-1].rsplit('/', 1)[-1] or '/'
            except OSError: pass
            try:
                v[7] = os.readlink(os.path.join(b, 'cwd'))
                if v[7].endswith(' (deleted)'): v[7] = v[7][:-len(' (deleted)')]   # worktree removida: a dona ainda casa pelo caminho
            except OSError: pass
        d[int(p)] = v
    if not d: return None, f'{root}: nenhum processo lido'
    return d, ''
def uptime(root):
    try: return float(open(os.path.join(root, 'uptime')).read().split()[0])
    except (OSError, ValueError, IndexError): return None
def cpu():
    t0 = time.monotonic(); A, why = snap(proc_a, False); ta = (t0 + time.monotonic()) / 2   # o meio da foto
    if A is None: return out('gap', 'cpu', why)
    if win <= 0: return out('gap', 'cpu', f'janela de {win:g} s: sem delta não há CPU')
    if proc_b:
        B, why = snap(proc_b, True); dt = win; root_b = proc_b
    else:
        time.sleep(max(0.0, min(win - (time.monotonic() - ta), deadline - time.monotonic())))
        t1 = time.monotonic(); B, why = snap(proc_a, True); dt = (t1 + time.monotonic()) / 2 - ta; root_b = proc_a
    if B is None: return out('gap', 'cpu', why)
    up = uptime(root_b)
    if up is None: out('gap', 'age', f'{root_b}/uptime ilegível: a idade dos processos não se mede')
    kids = {}
    for p, v in A.items(): kids.setdefault(v[1], []).append(p)
    def gone(p): return p not in B or B[p][4] != A[p][4]
    def gone_tree(c, depth=0):
        # o que o filho morto c leva ao cutime do pai: o tempo dele na 1ª foto e, de cada descendente também morto (que ele
        # colheu antes de morrer), o tempo dele na 1ª foto. Sem a recursão, o neto colhido inflava o avô (medido em 15/12:
        # 3.560% numa máquina de 800%). Neto colhido pelo subreaper é descontado a mais: o delta fica em 0, nunca negativo.
        if depth > 64: return 0
        return A[c][2] + A[c][3] + sum(gone_tree(g, depth + 1) for g in kids.get(c, []) if gone(g))
    out('meta', f'{dt:.2f}', len(A), len(B), HZ, os.cpu_count() or 0)
    for p, v in B.items():
        if p in SELF: continue
        a = A.get(p)
        if a and a[4] == v[4]:
            delta = (v[2] - a[2]) + (v[3] - a[3]) - sum(gone_tree(c) for c in kids.get(p, []) if gone(c))
        else: delta = v[2] + v[3]   # nasceu na janela (ou o pid foi reusado: outro início)
        pct = max(0, delta) / HZ / dt * 100
        age = '' if up is None else f'{max(0.0, up - v[4] / HZ):.0f}'
        out('proc', p, v[1], f'{pct:.1f}', age, v[5], v[0], v[6], v[7])
cpu()
# o /tmp é contado DEPOIS da 2ª foto: dentro da janela, a varredura (14 mil entradas, cache frio) comia o orçamento da CPU
# e o teto estourado escondia a causa. Estourou aqui, sai parcial e dito.
now = float(now_env) if now_env else time.time()
try:
    n = old = 0; complete = 1
    for e in os.scandir(tmp_root):
        if time.monotonic() > deadline: complete = 0; break
        if not e.name.startswith('tmp.'): continue
        try: st = e.stat(follow_symlinks=False)
        except OSError: continue
        if (st.st_mode & 0o170000) != 0o040000: continue   # só diretório: é o que a bancada e o mktemp -d deixam
        n += 1
        if st.st_mtime < now - old_days * 86400: old += 1
    out('tmp', n, old, complete, tmp_root, f'{old_days:g}')
except OSError as e:
    out('gap', 'tmp', f'{tmp_root} ilegível: {e}')
PCENSUS
PC_PID=$!

# ── --pr-census (KG-vps-572): a lista dos repos de fora, lida ANTES do censo. Lista ilegível ou com linha torta não grava
# nada: um censo que se diz completo sem um dos repos pedidos mentiria para a mesa. Sem o arquivo, só este repo.
# O próprio repo na lista viraria pedido falso ao maestro (o PR daqui, a sessão mergeia): a linha é pulada, e isso é dito.
PRC_REPOS=(); PRC_WHY=""; PRC_MSG=""; PRC_OK=0; PRC_NOTE=""
_prc_own="$(git -C "${REPO}" remote get-url origin 2>/dev/null)"; _prc_own="${_prc_own%/}"; _prc_own="${_prc_own%.git}"
[[ "${_prc_own}" =~ [:/]([^:/]+/[^:/]+)$ ]] && _prc_own="${BASH_REMATCH[1],,}" || _prc_own=""
_prcd="${ONION_CALLS_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/onion/calls}"; _prcl="${_prcd}/foreign-repos.txt"
if [ "${PRC}" = 1 ] && [ -e "${_prcl}" ]; then
  if [ ! -f "${_prcl}" ] || [ ! -r "${_prcl}" ]; then PRC_WHY="lista ilegível: ${_prcl}"
  else
    _n=0
    while IFS= read -r _l || [ -n "${_l}" ]; do
      _n=$((_n + 1)); _l="${_l%%#*}"; _l="${_l//[[:space:]]/}"; [ -n "${_l}" ] || continue
      # a mesma régua do --foreign-repo: valor recusado lá sairia com rc 2 e cegaria a batida inteira
      if LC_ALL=C grep -qE '^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9._-]+$' <<< "${_l}" && [[ "${_l}" != *..* ]]; then
        if [ "${_l,,}" = "${_prc_own}" ]; then PRC_NOTE=" · linha ${_n} de ${_prcl} pulada: é o próprio repo"; else PRC_REPOS+=(--foreign-repo "${_l}"); fi
      else PRC_WHY="linha ${_n} de ${_prcl} não é dono/nome"; PRC_REPOS=(); break; fi
    done < "${_prcl}"
  fi
fi

# ── o que está em voo: o decide-census.sh, achado AO LADO (por referência, nunca reimplementado) ──
DC_RC=""; DC_PID=""; DC_FILE="${TMPD}/decide.tsv"
if [ -n "${BATON_DECIDE_TSV:-}" ]; then
  cp "${BATON_DECIDE_TSV}" "${DC_FILE}" 2>/dev/null && DC_RC="override" || DC_RC="ilegível: ${BATON_DECIDE_TSV}"
elif [ -f "${HERE}/decide-census.sh" ]; then
  _dca=("${REPO}" --tsv); [ "${NOGH}" = 1 ] && _dca+=(--no-gh); [ -n "${SELF}" ] && _dca+=(--self "${SELF}")
  [ "${PRC}" = 1 ] && _dca+=(--measure ${PRC_REPOS[@]+"${PRC_REPOS[@]}"})
  # EM PARALELO com as seções de shell abaixo (SAC-855): o censo é a seção mais longa do shell (~22 s) e nada até o
  # Python depende dele; o `wait` antes do Python recolhe o rc, e o rc do censo segue decidindo a lacuna como antes.
  _dct="${BATON_CENSUS_TIMEOUT_S:-180}"; [[ "${_dct}" =~ ^[1-9][0-9]{0,4}$ ]] || _dct=180
  _dcb="${BATON_GH_BUDGET_S:-60}"; [[ "${_dcb}" =~ ^[1-9][0-9]{0,4}$ ]] || _dcb=60
  DECIDE_GH_BUDGET_S="${_dcb}" timeout -k 5 "${_dct}" bash "${HERE}/decide-census.sh" "${_dca[@]}" > "${DC_FILE}" 2> "${TMPD}/decide.err" & DC_PID=$!
else DC_RC="ausente: ${HERE}/decide-census.sh"; fi

# ── a lista de peers do harness ──
PEERS_SRC=""
if [ "${NOPEERS}" = 1 ]; then PEERS_SRC="desligada (--no-peers)"
elif [ -n "${PEERS}" ]; then PEERS_SRC="file:${PEERS}"
else
  _cl="${BATON_CLAUDE:-claude}"
  if command -v "${_cl}" >/dev/null 2>&1; then
    if timeout 20 "${_cl}" agents --json > "${TMPD}/agents.json" 2> "${TMPD}/agents.err"; then
      PEERS="${TMPD}/agents.json"; PEERS_SRC="cmd:${_cl} agents --json"
    else PEERS_SRC="falhou: ${_cl} agents --json (rc $?)"; fi
  else PEERS_SRC="ausente: ${_cl} (sem binário do harness nesta máquina)"; fi
fi

# ── pastas de config declaradas (SAC-484): a sessão com CLAUDE_CONFIG_DIR próprio fica fora da lista padrão ──
# Da pasta só sai a lista de peers (pelo próprio harness) e, no Python, o stat dos transcripts. Uma linha por pasta em
# ${TMPD}/cfg.tsv: <pasta>\t<arquivo de peers ou vazio>\t<fonte ou motivo da lacuna>.
CFG_SRC=""; : > "${TMPD}/cfg.tsv"
_bsd="${BATON_STATE_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/onion/baton}"
if [ -n "${BATON_CONFIG_DIRS:-}" ]; then CFG_SRC="env BATON_CONFIG_DIRS"; tr ':' '\n' <<< "${BATON_CONFIG_DIRS}" > "${TMPD}/cfg.list"
elif [ -f "${_bsd}/config-dirs.tsv" ]; then
  if [ -r "${_bsd}/config-dirs.tsv" ]; then CFG_SRC="${_bsd}/config-dirs.tsv"; cut -f1 "${_bsd}/config-dirs.tsv" > "${TMPD}/cfg.list"
  else CFG_SRC="ilegível: ${_bsd}/config-dirs.tsv"; : > "${TMPD}/cfg.list"; fi
else CFG_SRC="nenhuma declarada (${_bsd}/config-dirs.tsv ausente)"; : > "${TMPD}/cfg.list"; fi
_cfgn=0
while IFS= read -r _cd || [ -n "${_cd}" ]; do
  # «#» comenta só no começo da linha ou depois de espaço: «/x/a#b» é caminho (achado da revisão isolada)
  _cd="$(sed -E 's/(^|[[:space:]])#.*$//; s/^[[:space:]]*//; s/[[:space:]]*$//' <<< "${_cd}")"; [ -n "${_cd}" ] || continue
  case "${_cd}" in "~") _cd="${HOME}" ;; "~/"*) _cd="${HOME}/${_cd#\~/}" ;; esac
  _cfgn=$((_cfgn + 1)); _cf=""
  if [ -d "${_cd}" ] && [ "$(realpath "${_cd}")" = "$(realpath -m "${CLAUDE_CONFIG_DIR:-${HOME}/.claude}")" ]; then _cs="padrão"
  elif [ ! -d "${_cd}" ]; then _cs="ausente: a pasta declarada não existe"
  elif [ "${NOPEERS}" = 1 ]; then _cs="desligada (--no-peers)"
  else
    _cl="${BATON_CLAUDE:-claude}"
    if ! command -v "${_cl}" >/dev/null 2>&1; then _cs="ausente: ${_cl}"
    elif CLAUDE_CONFIG_DIR="${_cd}" timeout 20 "${_cl}" agents --json > "${TMPD}/cfg-${_cfgn}.json" 2>/dev/null; then
      _cf="${TMPD}/cfg-${_cfgn}.json"; _cs="cmd:CLAUDE_CONFIG_DIR=<pasta> ${_cl} agents --json"
    else _cs="falhou: CLAUDE_CONFIG_DIR=<pasta> ${_cl} agents --json (rc $?)"; fi
  fi
  printf '%s\t%s\t%s\n' "${_cd}" "${_cf}" "${_cs}" >> "${TMPD}/cfg.tsv"
done < "${TMPD}/cfg.list"

# ── tamanho dos rascunhos por sessão e das sobras de bancada (SAC-1647) ── em FUNDO, depois da lista de peers (é ela que diz
# de quem é cada pasta), com orçamento interno e o `timeout` 5 s acima dele. A batida não o espera: na
# colheita ele recebe TERM, grava o que já mediu e sai; a próxima batida mede as subpastas que faltaram.
SZ_FILE="${TMPD}/scratch.tsv"; SZ_RC=""
_szb="${BATON_SCRATCH_BUDGET_S:-25}"; case "${_szb}" in ''|*[!0-9]*|0?*) _szb=25 ;; esac
_szt="${BATON_SCRATCH_TTL_S:-21600}"; case "${_szt}" in ''|*[!0-9]*) _szt=21600 ;; esac
_szn=(nice -n 19); command -v ionice >/dev/null 2>&1 && _szn+=(ionice -c3)
_szp=(); [ -n "${PEERS}" ] && _szp+=("${PEERS}")
while IFS=$'\t' read -r _ _cf _; do [ -f "${_cf}" ] && _szp+=("${_cf}"); done < <(sed 's/\t\t/\t-\t/' "${TMPD}/cfg.tsv")
timeout -k 5 "$(( _szb + 5 ))" "${_szn[@]}" python3 -I -B - "${BATON_SCRATCH_ROOT:-/tmp/claude-$(id -u)}" "${BATON_TMP_ROOT:-/tmp}" \
  "${_bsd}/scratch-size.json" "${_szb}" "${_szt}" "${BATON_NOW:-}" "${_szp[@]}" > "${SZ_FILE}" 2> "${TMPD}/scratch.err" <<'SZCENSUS' &
import json, os, re, signal, stat, sys, time
root, tmp_root, cache_p, budget, ttl, now_env = sys.argv[1:7]
budget, ttl = float(budget), float(ttl); now = float(now_env) if now_env else time.time()
t0 = time.monotonic(); deadline = t0 + budget
def stop(*_):   # a batida chegou à colheita: para de medir, grava e diz o que tem
    global deadline
    deadline = 0
signal.signal(signal.SIGTERM, stop)
LEFT_AGE, LEFT_TTL, RETRY, KEEP = 6 * 3600, 7 * 86400, 3600, 86400
def out(*f): print('\t'.join(re.sub(r'[\t\r\n]', ' ', str(x)) for x in f))
def du(path):
    # bytes em disco (blocos), hardlink contado uma vez, sem sair do sistema de arquivos. Só lstat: nada é aberto
    # c = entradas (arquivos, links e pastas, a própria inclusa): o hardlink repetido também se apaga, então conta
    n, c, ok, seen, todo = 0, 1, True, set(), [path]
    try: dev = os.lstat(path).st_dev
    except FileNotFoundError: return 0, 0, True   # sumiu desde a listagem
    except OSError: return 0, 0, False
    while todo:
        if time.monotonic() >= deadline: return n, c, False
        try: it = os.scandir(todo.pop())
        except FileNotFoundError: continue
        except OSError: ok = False; continue
        with it:
            for i, e in enumerate(it):
                if i % 512 == 511 and time.monotonic() >= deadline: return n, c, False
                c += 1
                try: st = e.stat(follow_symlinks=False)
                except OSError: continue
                if stat.S_ISDIR(st.st_mode):
                    if st.st_dev != dev: continue
                    todo.append(e.path)
                elif st.st_nlink > 1:
                    if st.st_ino in seen: continue
                    seen.add(st.st_ino)
                n += st.st_blocks * 512
    return n, c, ok
def valid(v):   # NaN, negativo e hora futura (folga de 5 min: outra batida grava ao mesmo tempo) não são medida
    return isinstance(v, list) and len(v) == 5 and type(v[0]) is int and type(v[4]) is int and all(isinstance(x, (int, float)) and 0 <= x < 1e18 for x in v) and max(v[1], v[3]) <= now + 300
def load():
    try: d = json.load(open(cache_p, encoding='utf-8'))
    except (OSError, ValueError, RecursionError): return {}
    return {k: v for k, v in d.items() if valid(v)} if isinstance(d, dict) else {}
C = load()   # caminho → [bytes, hora da medida, inteira (1|0), hora da última tentativa, entradas]
sids = set()
for f in sys.argv[7:]:
    try: d = json.load(open(f, encoding='utf-8'))
    except (OSError, ValueError): continue
    for x in (d if isinstance(d, list) else []):
        sid = str(x.get('sessionId') or '') if isinstance(x, dict) else ''
        if re.fullmatch(r'[A-Za-z0-9_-]{6,128}', sid): sids.add(sid)   # vira caminho: nada de barra nem de ponto
SESS, LEFT, due = {}, {}, []
def want(p, rank, life, mtime=0):
    v = C.get(p)
    # a incompleta volta em toda batida, mas na 1ª hora vai para o fim da fila: uma que nunca cabe não segura as outras
    if v and not v[2] and now - v[3] < RETRY: rank = 3
    if v is None or now - v[3] >= (life if v[2] else 0) or mtime > v[1]: due.append((rank, v[3] if v else 0, p))
try: projects = [(e.path, e.is_symlink()) for e in os.scandir(root) if e.is_symlink() or e.is_dir(follow_symlinks=False)]
except FileNotFoundError: projects = None; out('gap', 'scratch', f'{root} não existe'); out('gap', 'noroot', '-')
except OSError as e: projects = None; out('gap', 'scratch', f'{root} ilegível: {e.strerror}')
def walk(r, dirs):
    for d, linked in dirs:
        try: st = os.lstat(d)
        except (FileNotFoundError, NotADirectoryError): continue
        except OSError: r['ok'] = False; continue   # projeto ilegível: pode haver pasta da sessão ali
        if linked or not stat.S_ISDIR(st.st_mode): r['ok'] = False; continue   # link não se segue, e se diz
        r['dirs'].append(d); level = [d]
        for depth in (0, 1):
            nxt = []
            for q in level:
                try: ents = list(os.scandir(q))
                except FileNotFoundError: continue
                except OSError: r['ok'] = False; continue
                for e in ents:
                    try: st = e.stat(follow_symlinks=False)
                    except OSError: continue
                    if depth == 0 or not stat.S_ISDIR(st.st_mode): r['ents'] += 1   # a subpasta de 2º nível se conta na medida dela
                    if not stat.S_ISDIR(st.st_mode): r['loose'] += st.st_blocks * 512
                    elif depth == 0: nxt.append(e.path)
                    else: r['units'].append((e.path, d)); want(e.path, 0, ttl)
            level = nxt
def fresh(): return {'loose': 0, 'ents': 0, 'units': [], 'dirs': [], 'ok': True}
for sid in sorted(sids) if projects is not None else (): walk(SESS.setdefault(sid, fresh()), [(os.path.join(p, sid), k) for p, k in projects])
# <raiz>/s/<id>: a barra na chave não colide com id de sessão
anon = os.path.join(root, 's')
if os.path.islink(anon): out('gap', 'anon', f'{anon} é link: não se segue')
# s/<id inteiro da sessão> já entrou na conta dela, com «s» como projeto
try: ANON = [(e.name, e.is_symlink()) for e in os.scandir(anon) if (e.is_symlink() or e.is_dir(follow_symlinks=False)) and e.name not in sids] if projects is not None and not os.path.islink(anon) else []
except FileNotFoundError: ANON = []
except OSError as e: ANON = []; out('gap', 'anon', f'{anon} ilegível: {e.strerror}')
for name, linked in sorted(ANON): walk(SESS.setdefault('s/' + name, fresh()), [(os.path.join(anon, name), linked)])
for kind, rank in (('onion-bench.', 1), ('tmp.', 2)):
    try: ents = [e for e in os.scandir(tmp_root) if e.name.startswith(kind)]
    except OSError as e: out('gap', 'left', f'{tmp_root} ilegível: {e.strerror}'); break
    u = LEFT[kind] = []
    for e in ents:
        try: st = e.stat(follow_symlinks=False)
        except OSError: continue
        if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.getuid() or now - st.st_mtime < LEFT_AGE: continue
        u.append((e.path, st.st_mtime)); want(e.path, rank, LEFT_TTL, st.st_mtime)
done = {}
for _, _, p in sorted(due):
    if time.monotonic() >= deadline: break
    n, c, ok = du(p); done[p] = [n, now, int(ok), now, c]   # a leitura cortada é piso e se diz incompleta
C.update(done)
if done:
    mine = {p for r in SESS.values() for p, _ in r['units']} | {p for u in LEFT.values() for p, _ in u}
    tmp = f'{cache_p}.tmp.{os.getpid()}'
    try:
        # outra batida pode ter gravado enquanto esta media: junta, e vence a tentativa mais nova
        M = load()
        for k, v in C.items():
            if k not in M or v[3] >= M[k][3]: M[k] = v
        M = {k: v for k, v in M.items() if k in mine or now - v[3] < KEEP}
        os.makedirs(os.path.dirname(cache_p), exist_ok=True)
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600); os.fchmod(fd, 0o600)
        with os.fdopen(fd, 'w', encoding='utf-8') as fh: json.dump(M, fh)
        os.replace(tmp, cache_p)
    except OSError as e:
        out('gap', 'cache', f'cache não gravado: {e.strerror}')
        try: os.unlink(tmp)
        except OSError: pass
def total(units):
    got = [C[p] for p, _ in units if p in C]
    return sum(v[0] for v in got), sum(1 for v in got if v[2]), int(len(got) == len(units) and all(v[2] for v in got)), int(min((v[1] for v in got), default=now)), sum(v[4] for v in got)
for sid, r in SESS.items():
    n, got, ok, at, c = total(r['units']); by = {d: 0 for d in r['dirs']}
    for p, d in r['units']: by[d] += C[p][0] if p in C else 0
    out('sess', sid, n + r['loose'], int(ok and r['ok']), at, got, len(r['units']), max(by, key=by.get) if by else '-', len(by), c + r['ents'])
for kind, u in LEFT.items():
    n, got, ok, at, c = total(u)
    out('left', kind, n, ok, at, got, len(u), int(min((m for _, m in u), default=now)), c)
out('end', f'{time.monotonic() - t0:.1f}')
SZCENSUS
SZ_PID=$!

# ── a cabeça da fila de merge, para a FILA PARADA do DRENAR (SAC-1293) ──
# O ops/pr-queue.sh head diz a cabeça e o ops/pr-ready.sh <PR> (core-only) diz o que falta a ela (os dois: fora do core,
# nada se mede aqui, em silêncio). Só roda com a carga atual no limiar do DRENAR (abaixo dele não há DRENAR a sair) e sem
# --no-gh. Cache de BATON_PR_QUEUE_TTL (600 s) no estado da batuta, o mesmo da fila de PRs. Saída para o Python, uma
# linha: <PR|->\t<rc do pr-ready>\t<linhas FALTA separadas por |>. Na bancada, BATON_PRQ_HEAD_FILE traz a linha pronta.
PRQ_HEAD=""; PRQ_SRC="não medida"
_drain_thr="${BATON_DRAIN_LOAD:-15}"; case "${_drain_thr}" in ''|*[!0-9.]*) _drain_thr=15 ;; esac
if [ -n "${BATON_PRQ_HEAD_FILE:-}" ]; then
  if [ -r "${BATON_PRQ_HEAD_FILE}" ]; then PRQ_HEAD="${BATON_PRQ_HEAD_FILE}"; PRQ_SRC="override"; else PRQ_SRC="ilegível: ${BATON_PRQ_HEAD_FILE}"; fi
elif [ -n "${LOAD1}" ] && [ "${NOGH}" != 1 ] && LC_ALL=C awk -v l="${LOAD1}" -v t="${_drain_thr}" 'BEGIN { exit !(l + 0 >= t + 0) }'; then
  _ptop="$(git -C "${REPO}" rev-parse --show-toplevel 2>/dev/null)"
  if [ -n "${_ptop}" ] && [ -f "${_ptop}/ops/pr-queue.sh" ] && [ -f "${_ptop}/ops/pr-ready.sh" ]; then
    _phc="${_bsd}/pr-head.$(printf '%s' "${REPO}" | cksum | cut -d' ' -f1).tsv"
    if [ -s "${_phc}" ] && [ $(( $(date +%s) - $(stat -c %Y "${_phc}" 2>/dev/null || echo 0) )) -lt "${BATON_PR_QUEUE_TTL:-600}" ]; then
      PRQ_HEAD="${_phc}"; PRQ_SRC="cache (${_phc})"
    else
      _ho="$(cd "${REPO}" && timeout 60 bash "${_ptop}/ops/pr-queue.sh" head 2>/dev/null)"; _hrc=$?
      if [ "${_hrc}" = 0 ]; then
        _hn="$(sed -n 's/.*cabeça da fila: #\([0-9][0-9]*\).*/\1/p' <<< "${_ho}" | head -1)"; _rrc=0
        if [ -z "${_hn}" ]; then printf -- '-\t0\t\n' > "${TMPD}/prq-head.tsv"
        else
          _ro="$(cd "${REPO}" && timeout 120 bash "${_ptop}/ops/pr-ready.sh" "${_hn}" 2>/dev/null)"; _rrc=$?   # (core-only)
          printf '%s\t%s\t%s\n' "${_hn}" "${_rrc}" "$(sed -n 's/\t/ /g; /^FALTA/p' <<< "${_ro}" | paste -sd'|' -)" > "${TMPD}/prq-head.tsv"
        fi
        PRQ_HEAD="${TMPD}/prq-head.tsv"
        # só o que foi medido (pr-ready rc 0 ou 1) se declara medido e vai ao cache; rc 2 (não medi) ou 124 (teto) é NÃO MEDIDA.
        # chmod explícito: a ACL padrão do diretório vence o umask (o mesmo do cache do backlog)
        case "${_rrc}" in
          0|1) PRQ_SRC="ops/pr-queue.sh head + ops/pr-ready.sh"   # (core-only)
               mkdir -p "${_bsd}" 2>/dev/null && (umask 077; cp "${PRQ_HEAD}" "${_phc}.tmp.$$") 2>/dev/null \
                 && chmod 600 "${_phc}.tmp.$$" 2>/dev/null && mv -f "${_phc}.tmp.$$" "${_phc}" 2>/dev/null ;;
          *) PRQ_SRC="NÃO MEDIDA: ops/pr-ready.sh rc ${_rrc}" ;;   # (core-only)
        esac
      else PRQ_SRC="falhou: ops/pr-queue.sh head (rc ${_hrc})"; fi
    fi
  fi
fi

# ── backlog do task manager (fase 2, SAC-507): no máximo UMA leitura por batida, com cache curto ──
# O tm.sh resolve o provider e lê a chave do .env como DADO (tm.sh, «Segredo»): este script nunca abre o .env.
# Saída: BL_FILE (a lista de cards em JSON) e BL_SRC (de onde veio, ou o motivo da lacuna).
_tm_cache_put() {  # <resposta> <cache>: as duas leituras do task manager (backlog e em andamento) gravam por aqui
  if python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if isinstance(d, dict) and isinstance(d.get("issues"), list) else 1)' "$1" 2>/dev/null \
     && mkdir -p "${_bsd}" 2>/dev/null && (umask 077; cp "$1" "$2.tmp.$$") 2>/dev/null; then
    # chmod explícito: a ACL padrão do diretório vence o umask (medido 2026-11-21: o cache nasceu 644 numa pasta com ACL)
    chmod 600 "$2.tmp.$$" 2>/dev/null
    [ -z "${BATON_NOW:-}" ] || touch -d "@${BATON_NOW}" "$2.tmp.$$" 2>/dev/null
    mv -f "$2.tmp.$$" "$2" 2>/dev/null || rm -f "$2.tmp.$$"
  fi
}
BL_FILE=""; BL_SRC=""; BL_ERR=""
_tm="${BATON_TM:-$(git -C "${REPO}" rev-parse --show-toplevel 2>/dev/null)/.claude/utils/task-manager/tm.sh}"
export BATON_TM_RUN="${_tm}" BATON_DECIDED_CACHE="${_bsd}/decided-cache-$(printf '%s' "$(git -C "${REPO}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" | sha256sum | cut -c1-12).json"   # KG-vps-517
_bttl="${BATON_BACKLOG_TTL_S:-300}"; case "${_bttl}" in ''|*[!0-9]*) _bttl=300 ;; esac
# o cache tem chave do repo: outro <repo> (outro .env, outro provider) não reusa os cards deste
_bcache="${_bsd}/backlog-cache-$(printf '%s' "$(git -C "${REPO}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" | sha256sum | cut -c1-12).json"
if [ "${BACKLOG}" = 0 ]; then BL_SRC="desligado (--no-backlog)"
else
  _now="${BATON_NOW:-$(date +%s)}"
  _bm="$(stat -c %Y "${_bcache}" 2>/dev/null || echo 0)"
  if [ -r "${_bcache}" ] && [ $((_now - _bm)) -ge 0 ] && [ $((_now - _bm)) -lt "${_bttl}" ]; then
    BL_FILE="${_bcache}"; BL_SRC="cache de $((_now - _bm))s (teto ${_bttl}s)"
  else
    if [ ! -f "${_tm}" ]; then BL_SRC="falhou: ${_tm} ausente"
    elif (cd "${REPO}" && timeout 30 bash "${_tm}" item.list --state-type backlog,unstarted,triage --with-description --limit "${BATON_BACKLOG_LIMIT:-500}") > "${TMPD}/backlog.json" 2> "${TMPD}/backlog.err"; then
      BL_FILE="${TMPD}/backlog.json"; BL_SRC="tm.sh item.list (leitura desta batida)"
      # o cache só grava leitura que terminou E é JSON com «issues» (resposta torta não fica 300 s no cache):
      # escrita atômica, só do usuário: títulos E corpos de card (podem trazer dado pessoal) ficam fora do repo, em 0600
      _tm_cache_put "${BL_FILE}" "${_bcache}"
    else
      # só o rc entra na fonte (e por ela no sha): stderr com request-id ou hora mudaria o sha a cada batida da queda
      BL_SRC="falhou: tm.sh item.list (rc $?)"
      BL_ERR="$(head -c 200 "${TMPD}/backlog.err" | tr '\n\t' '  ')"
    fi
  fi
fi
# ── os cards EM ANDAMENTO (KG-98): uma leitura a mais por batida, com o mesmo TTL e cache próprio ──
# Leitura à parte, e não `started` somado à de cima: a oferta, os épicos e o sha seguem lendo só o que está pronto. Se a
# leitura do backlog acabou de falhar, esta não se tenta (outro teto de 30 s contra um provedor fora do ar).
WIP_FILE=""; WIP_SRC=""; _wcache="${_bcache/backlog-cache-/wip-cache-}"
if [ "${BACKLOG}" = 0 ]; then WIP_SRC="desligado (--no-backlog)"
else
  _wm="$(stat -c %Y "${_wcache}" 2>/dev/null || echo 0)"
  if [ -r "${_wcache}" ] && [ $((_now - _wm)) -ge 0 ] && [ $((_now - _wm)) -lt "${_bttl}" ]; then
    WIP_FILE="${_wcache}"; WIP_SRC="cache de $((_now - _wm))s (teto ${_bttl}s)"
  elif [ -z "${BL_FILE}" ]; then WIP_SRC="não tentado: a leitura do backlog falhou nesta batida"
  elif (cd "${REPO}" && timeout 30 bash "${_tm}" item.list --state-type started --limit "${BATON_BACKLOG_LIMIT:-500}") > "${TMPD}/wip.json" 2>/dev/null; then
    WIP_FILE="${TMPD}/wip.json"; WIP_SRC="tm.sh item.list (leitura desta batida)"; _tm_cache_put "${WIP_FILE}" "${_wcache}"
  else WIP_SRC="falhou: tm.sh item.list --state-type started (rc $?)"
  fi
fi
# ── a outra metade do backlog (SAC-1510, 2026-12-20): o armazém LOCAL da queda por cota ───────────────────────────────
# Medido em 20/12: o KG-173 «[factory] …» P1 nasceu no armazém local (o Linear recusou por cota) e a sessão factory saiu
# com «backlog: —», porque o pulso só lia o provider. A leitura é a do próprio quota-fallback.py (`local.pending`: a mesma
# pasta do root_dir(), os cards ainda não enviados; o que já subiu tem id remoto e sai, então não conta duas vezes). Sem
# cache: a leitura é local (~0,4 s com 173 cards, medido em 20/12). Leitura que falha é LACUNA declarada, nunca zero.
# BL_PROV nomeia a fonte dos cards do tm.sh (o provider ativo, lido como dado pelo env-check.sh; ilegível = «tm»).
BL_LOCAL_FILE=""; BL_LOCAL_SRC=""; BL_PROV="${BATON_TM_PROVIDER:-}"
if [ "${BACKLOG}" != 0 ]; then
  _top="$(git -C "${REPO}" rev-parse --show-toplevel 2>/dev/null)"
  if [ -z "${BL_PROV}" ] && [ -z "${BATON_TM:-}" ] && [ -f "${_top}/.claude/utils/task-manager/env-check.sh" ]; then
    BL_PROV="$(cd "${REPO}" && timeout 5 bash "${_top}/.claude/utils/task-manager/env-check.sh" --provider 2>/dev/null | head -1)"
    # worktree sem .env (`worktree-sem-env`): o provider é o do checkout principal, o mesmo que o tm.sh usa
    if [ "${BL_PROV}" = "worktree-sem-env" ]; then
      _main="$(dirname "$(git -C "${REPO}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")"
      BL_PROV="$(cd "${REPO}" && timeout 5 bash "${_top}/.claude/utils/task-manager/env-check.sh" --env "${_main}/.env" --provider 2>/dev/null | head -1)"
    fi
  fi
  case "${BL_PROV}" in jira|clickup|asana|linear|zoho|kg) ;; *) BL_PROV="tm" ;; esac
  _qf="${BATON_TM_LOCAL:-${_top}/.claude/utils/task-manager/quota-fallback.py}"
  if [ ! -f "${_qf}" ]; then BL_LOCAL_SRC="falhou: ${_qf} ausente"
  elif (cd "${REPO}" && timeout 30 python3 -I -B "${_qf}" none py /dev/null local.pending) > "${TMPD}/backlog-local.json" 2> "${TMPD}/backlog-local.err"; then
    BL_LOCAL_FILE="${TMPD}/backlog-local.json"; BL_LOCAL_SRC="quota-fallback.py local.pending"
  else
    BL_LOCAL_SRC="falhou: quota-fallback.py local.pending (rc $?)"
  fi
fi

OVR="$(env | LC_ALL=C grep -oE '^(BATON_(NOW|STATE_DIR|PROJECTS_DIR|DECIDE_TSV|CLAUDE|PROC|TOPLEVEL_TIMEOUT_S|TM|BACKLOG_TTL_S|LIVENESS|CYCLE|CYCLE_AGE_DAYS|LOADAVG|LINEAR_ARCHIVE|LINEAR_ARCHIVE_TTL_S|CARD_NODE|CARD_NODE_TTL_S|ALARM_DIR|ALARM_SOURCES|PROC_B|CPU_WINDOW_S|ORPHAN_CPU_PCT|ORPHAN_AGE_S|TMP_ROOT|TMP_OLD_DAYS|PROC_CENSUS_TIMEOUT_S|SCRATCH_ROOT|SCRATCH_BUDGET_S|SCRATCH_WAIT|SCRATCH_TTL_S|SCRATCH_LIMIT_MB|LEFTOVER_LIMIT_MB|ENTRIES_LIMIT|PROCSTAT|CENSUS_TIMEOUT_S|GH_BUDGET_S|PRQ_HEAD_FILE|BACKLOG_BALANCE|BACKLOG_BALANCE_TTL_S|TM_LOCAL|TM_PROVIDER)|ONION_(ASK|CALLS)_DIR)=.*' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"

# O TETO DE ATIVOS DO LINEAR (SAC-727): o ops/linear-archive.sh (core-only) mede e, só com --linear-archive-apply, faz
# backup integral e arquiva os concluídos e cancelados acima do limiar. Dry-run por padrão. Leitura falha = NÃO MEDIDO,
# nunca «nada a fazer»; backup falho = nada arquivado (o rc 1 do arquivador sai aqui). Cache de 10 min por repo e modo.
_linear_archive_section() {
  _la="${BATON_LINEAR_ARCHIVE:-$(git -C "${REPO}" rev-parse --show-toplevel 2>/dev/null)/ops/linear-archive.sh}"
  { [ "${FMT}" = "--markdown" ] && [ -f "${_la}" ] && [ "${BACKLOG}" != 0 ]; } || return 0
  _lac="${_bsd}/linear-archive.$(printf '%s' "${REPO}" | cksum | cut -d' ' -f1).${LARCH_APPLY}"; _lao=""; _larc=""; _lanote=""
  _lattl="${BATON_LINEAR_ARCHIVE_TTL_S:-600}"; case "${_lattl}" in ''|*[!0-9]*) _lattl=600 ;; esac
  if [ -s "${_lac}.rc" ] && [ $(( $(date +%s) - $(stat -c %Y "${_lac}.rc" 2>/dev/null || echo 0) )) -lt "${_lattl}" ]; then
    _lao="$(cat "${_lac}.out" 2>/dev/null)"; _larc="$(cat "${_lac}.rc")"
    _lanote=" [cache de $(( ($(date +%s) - $(stat -c %Y "${_lac}.rc" 2>/dev/null || echo 0)) / 60 )) min: não é rodada nova]"; _lao="${_lao}${_lanote}"
  else
    _laa=(); [ "${LARCH_APPLY}" = 1 ] && _laa=(--apply)
    _lao="$(cd "${REPO}" && timeout 900 bash "${_la}" ${_laa[@]+"${_laa[@]}"} 2>&1)"; _larc=$?
    mkdir -p "${_bsd}" 2>/dev/null && printf '%s\n' "${_lao}" > "${_lac}.out" 2>/dev/null && printf '%s\n' "${_larc}" > "${_lac}.rc" 2>/dev/null
  fi
  # no --quiet do /loop, «nada a fazer» cala; acima do limiar, erro ou arquivamento falam
  if [ "${QUIET}" = 1 ] && [ "${_larc}" = 0 ] && grep -q 'nada a fazer' <<< "${_lao}"; then return 0; fi
  _lam="dry-run"; [ "${LARCH_APPLY}" = 1 ] && _lam="--linear-archive-apply"
  printf '\n## Teto de ativos do Linear (ops/linear-archive.sh, %s)\n' "${_lam}"
  case "${_larc}" in
    0) sed 's/^\([^-]\)/- \1/' <<< "${_lao}" ;;
    1) printf -- '- LINEAR_ARCHIVE_FAILED (rc 1): %s\n' "$(tr '\n' ' ' <<< "${_lao}" | head -c 600)" ;;
    124) printf -- '- LINEAR_ARCHIVE_INTERRUPTED (rc 124, teto de 900 s): pode ter arquivado parte; confira o archive-log.tsv do backup do dia%s\n' "${_lanote}" ;;
    *) printf -- '- NÃO MEDIDO (rc %s): %s\n' "${_larc}" "$(tail -1 <<< "${_lao}")" ;;
  esac
}

# TODO CARD TEM NÓ (SAC-1244): uma linha do card-node.py measure (quantos abertos têm nó, e a catraca: o número sem nó só
# pode cair). Só informa: o rc do pulso não muda. Com BATON_TM (bancada), a seção só roda se o medidor também vier dela.
_card_node_section() {
  _cn="${BATON_CARD_NODE:-$(git -C "${REPO}" rev-parse --show-toplevel 2>/dev/null)/.claude/utils/task-manager/card-node.py}"
  { [ "${FMT}" = "--markdown" ] && [ -f "${_cn}" ] && [ "${BACKLOG}" != 0 ]; } || return 0
  [ -z "${BATON_TM:-}" ] || [ -n "${BATON_CARD_NODE:-}" ] || return 0
  _cnc="${_bsd}/card-node.$(printf '%s' "${REPO}" | cksum | cut -d' ' -f1)"; _cno=""; _cnrc=""; _cnnote=""
  _cnttl="${BATON_CARD_NODE_TTL_S:-3600}"; case "${_cnttl}" in ''|*[!0-9]*) _cnttl=3600 ;; esac
  _cnage=$(( $(date +%s) - $(stat -c %Y "${_cnc}" 2>/dev/null || echo 0) ))
  if [ -s "${_cnc}" ] && [ "${_cnage}" -lt "${_cnttl}" ]; then
    [ "${QUIET}" = 1 ] && return 0      # no /loop, a mesma medição não fala duas vezes
    _cno="$(cat "${_cnc}")"; _cnrc=0; _cnnote=" [cache de $((_cnage / 60)) min]"
  else
    _cno="$(cd "${REPO}" && timeout 180 python3 -I -B "${_cn}" measure --record 2>&1)"; _cnrc=$?
    [ "${_cnrc}" = 0 ] && mkdir -p "${_bsd}" 2>/dev/null && printf '%s\n' "${_cno}" > "${_cnc}" 2>/dev/null   # falha nunca vai ao cache
  fi
  if [ "${QUIET}" = 1 ] && [ "${_cnrc}" = 0 ] && ! grep -q 'CATRACA SUBIU' <<< "${_cno}"; then return 0; fi
  printf '\n## Cards com nó no grafo (card-node.py, informativo)\n'
  if [ "${_cnrc}" = 0 ]; then printf -- '- %s%s\n' "$(tail -1 <<< "${_cno}")" "${_cnnote}"
  else printf -- '- NÃO MEDIDO (rc %s): %s\n' "${_cnrc}" "$(tail -1 <<< "${_cno}" | head -c 400)"; fi
}

# O SALDO DO BACKLOG (SAC-1295): uma linha do backlog-balance.py measure — abertos REAIS (visíveis + arquivados ainda
# abertos, que o contador visível não vê) e criados/fechados por semana. Só informa: o rc do pulso não muda. A leitura
# fica em cache de 1 h (o mesmo que o freio do item.create lê). No --quiet do /loop, só fala com saldo de 7 d positivo.
# Com BATON_TM (bancada), a seção só roda se o medidor também vier dela (BATON_BACKLOG_BALANCE).
_backlog_balance_section() {
  _bb="${BATON_BACKLOG_BALANCE:-$(git -C "${REPO}" rev-parse --show-toplevel 2>/dev/null)/.claude/utils/task-manager/backlog-balance.py}"
  { [ "${FMT}" = "--markdown" ] && [ -f "${_bb}" ] && [ "${BACKLOG}" != 0 ]; } || return 0
  [ -z "${BATON_TM:-}" ] || [ -n "${BATON_BACKLOG_BALANCE:-}" ] || return 0
  _bbo="$(cd "${REPO}" && timeout 180 python3 -I -B "${_bb}" measure --pulse --max-age "${BATON_BACKLOG_BALANCE_TTL_S:-3600}" 2>&1)"; _bbrc=$?
  _bbh='## Saldo do backlog (backlog-balance.py, informativo)'
  if [ "${_bbrc}" != 0 ]; then
    printf '\n%s\n' "${_bbh}"; printf -- '- NÃO MEDIDO (rc %s): %s\n' "${_bbrc}" "$(tail -1 <<< "${_bbo}" | head -c 400)"
    return 0
  fi
  # no --quiet do /loop, só o saldo positivo fala
  if [ "${QUIET}" = 1 ] && ! grep -q 'SALDO POSITIVO' <<< "${_bbo}"; then return 0; fi
  printf '\n%s\n' "${_bbh}"; printf -- '- %s\n' "$(tail -1 <<< "${_bbo}")"
}

# O DIÁRIO DE HORA EM HORA (SAC-1261): com --diary, o Python grava as linhas do --tsv DESTE pulso em BATON_TSV_OUT e o
# diary-beat.sh (ao lado) grava no máximo 1 nó por hora, só com mudança medida, no grafo do mês fora do repo, depois da
# varredura de vazamento das portas, do contrato e do radar. O rc do pulso NÃO muda por falha do diário, mas a falha sai
# numa linha. No --quiet, «sem mudança» e «hora já gravada» calam; gravou, recusou ou não julgou fala.
_diary_section() {
  [ "${DIARY}" = 1 ] && [ "${_rc}" = 0 ] || return 0   # pulso que falhou não alimenta o diário
  _dbs="${HERE}/diary-beat.sh"
  [ -f "${_dbs}" ] || { printf '\n## Diário de hora em hora\n- NÃO GRAVADO: %s ausente\n' "diary-beat.sh"; return 0; }
  [ -s "${BATON_TSV_OUT}" ] || { printf '\n## Diário de hora em hora\n- NÃO GRAVADO: o pulso não gravou o TSV (%s)\n' "${BATON_TSV_OUT}"; return 0; }
  _dbo="$(timeout 120 bash "${_dbs}" --pulse-tsv "${BATON_TSV_OUT}" --repo "${REPO}" 2>&1)"; _dbrc=$?
  if [ "${QUIET}" = 1 ] && [ "${_dbrc}" = 0 ] && grep -qE 'sem mudança|hora já gravada' <<< "${_dbo}"; then return 0; fi
  printf '\n## Diário de hora em hora (diary-beat.sh, rc %s)\n%s\n' "${_dbrc}" "$(sed 's/^/- /' <<< "${_dbo}")"
}

# O CENSO DE PRs PARA A MESA (KG-vps-572): grava o censo desta batida para o scene_calls.py. A hora da medida é o mtime (o
# que o leitor usa), copiado da saída do censo. Censo que falhou, vazio, fora do cabeçalho, sem a linha `measure` ou que
# não mediu PR nenhum NÃO substitui o anterior, nem o mais velho troca o mais novo (batida e relógio gravam os dois). O
# PARTIAL entra (o leitor o mostra como degradado) e é dito, com o repo que falhou; sem repo de fora também é parcial.
# _pr_census_swap: rc 0 trocou · 3 o destino já tem medida mais nova · outro = falha. A trava é na própria pasta (sem arquivo
# a mais), para a comparação e o rename valerem juntos; destino com hora no futuro não segura a troca.
_pr_census_swap() {
  ( if command -v flock >/dev/null 2>&1; then flock -w 10 8 || exit 1; fi
    if [ "$2" -nt "$1" ] && [ "$(stat -c %Y "$2")" -le "$(date +%s)" ]; then rm -f "$1"; exit 3; fi
    mv -f "$1" "$2" ) 8< "${2%/*}"
}
PR_CENSUS_HEADER=$'kind\tref\torigin\tlabel\tstate\tvia\toptions\tincoming\tactor\taction\thint\task\tsince'   # = CENSUS_HEADER do scene_calls.py
_pr_census_write() {
  [ "${PRC}" = 1 ] || return 0
  _prct=""; _prcm="$(tail -n 1 "${DC_FILE}" 2>/dev/null)"
  # quem falhou, pelo nome: a saída é local (relatório ou journal), nunca o repo
  _prcf="$(LC_ALL=C awk -F'\t' '$1 != "warn" { next }
    $4 ~ /^repo alheio [^ ]+: PRs NÃO medidos/ { sub(/^repo alheio /, "", $4); sub(/: PRs NÃO medidos/, "", $4) ; o = o ", " $4; next }
    $4 ~ /^gh indisponível/ { o = o ", este repo" } $4 ~ /^100 PRs abertos/ { o = o ", este repo (100 PRs ou mais)" }
    END { print substr(o, 3) }' "${DC_FILE}" 2>/dev/null)"; [ -z "${_prcf}" ] || _prcf=" · falhou: ${_prcf}"
  if [ -n "${PRC_WHY}" ]; then :
  elif [ "${DC_RC}" = override ]; then PRC_WHY="BATON_DECIDE_TSV não é medida desta batida"
  elif [ "${DC_RC}" != 0 ]; then PRC_WHY="decide-census.sh rc ${DC_RC}$([ "${DC_RC}" = 124 ] && echo " (teto de ${_dct} s)"): $(tail -n 1 "${TMPD}/decide.err" 2>/dev/null | head -c 200)"
  elif [ "$(head -n 1 "${DC_FILE}")" != "${PR_CENSUS_HEADER}" ]; then PRC_WHY="censo vazio ou com cabeçalho inesperado"
  elif [[ "${_prcm}" != $'measure\tmerge\t'* ]]; then PRC_WHY="censo cortado (sem a linha measure)"
  elif [ "$(cut -f5 <<< "${_prcm}")" = UNMEASURED ]; then PRC_WHY="o gh não mediu PR nenhum, ou passou do teto de ${_dcb} s${_prcf}"
  elif [ -d "${_prcd}/decide-latest.tsv" ]; then PRC_WHY="${_prcd}/decide-latest.tsv é um diretório"
  elif (umask 077; mkdir -p "${_prcd}") 2>/dev/null && _prct="$(mktemp "${_prcd}/.decide-latest.tsv.XXXXXX" 2>/dev/null)" \
    && cat "${DC_FILE}" > "${_prct}" && chmod 600 "${_prct}" && touch -r "${DC_FILE}" "${_prct}" && { _pr_census_swap "${_prct}" "${_prcd}/decide-latest.tsv"; _prcr=$?; [ "${_prcr}" = 0 ] || [ "${_prcr}" = 3 ]; }; then
    if [ "${_prcr}" = 3 ]; then PRC_OK=1; PRC_MSG="mantido: o arquivo já tem um censo mais novo que o desta batida"
    else
      PRC_OK=1; PRC_MSG="gravado: repos medidos $(cut -f4 <<< "${_prcm}")"
      if [ "$(cut -f5 <<< "${_prcm}")" != MEASURED ] || [ "${#PRC_REPOS[@]}" = 0 ]; then PRC_OK=2; PRC_MSG="${PRC_MSG} (PARCIAL: a mesa mostra a fonte degradada)${_prcf}"; fi
      [ "${#PRC_REPOS[@]}" -gt 0 ] || PRC_MSG="${PRC_MSG} · só este repo: sem repo de fora em ${_prcl}"
    fi
  else PRC_WHY="a gravação falhou em ${_prcd}"; [ -z "${_prct}" ] || rm -f "${_prct}"; fi
  # o pulso segue igual com ou sem a flag: a linha measure e o que é de repo de fora saem da cópia que o Python lê
  if [ "${DC_RC}" = 0 ]; then
    LC_ALL=C awk -F'\t' '$1 == "measure" || ($1 == "merge" && $6 == "gh -R") || ($1 == "warn" && $4 ~ /^repo alheio /) { next } { print }' "${DC_FILE}" > "${DC_FILE}.own" \
      && mv -f "${DC_FILE}.own" "${DC_FILE}"
  fi
}
_pr_census_section() {
  [ "${PRC}" = 1 ] || return 0
  PRC_MSG="${PRC_MSG}${PRC_NOTE}"
  if [ "${FMT}" = "--tsv" ]; then   # o stdout é o contrato do retrato: o resultado vai ao stderr, com o estado na frente
    case "${PRC_OK}" in 1) _prcs=ok ;; 2) _prcs=partial ;; *) _prcs=failed; PRC_MSG="NÃO GRAVADO, o anterior fica: ${PRC_WHY}" ;; esac
    printf 'baton-pulse --pr-census: %s · %s\n' "${_prcs}" "${PRC_MSG}" >&2; return 0
  fi
  [ "${QUIET}" = 1 ] && [ "${PRC_OK}" = 1 ] && [ -z "${PRC_NOTE}" ] && return 0
  [ "${PRC_OK}" != 0 ] || PRC_MSG="NÃO GRAVADO, o anterior fica: ${PRC_WHY}"
  printf '\n## Censo de PRs para a mesa do maestro (--pr-census)\n- %s\n' "${PRC_MSG}"
}

# A FILA DE PRs (SAC-626): o pulso lista TODOS os PRs abertos do core pelo ops/pr-queue.sh (core-only) — teto,
# PR_QUEUE_OVER_CAP, PR_STALE, PR_EXTERNAL_UNTRIAGED e a ordem de drenagem. Antes, a lista vinha só do decide-census, e
# 2 PRs ficaram esquecidos. Fora do core (sem o script) a seção não aparece; fila ilegível diz NÃO MEDIDA, nunca zero.
_pr_queue_section() {
  _pq="$(git -C "${REPO}" rev-parse --show-toplevel 2>/dev/null)/ops/pr-queue.sh"
  if [ "${FMT}" = "--markdown" ] && [ -f "${_pq}" ] && [ "${NOGH}" != 1 ]; then
    # cache de 10 min no estado da batuta: o /loop bate a cada poucos minutos, e a medição custa 2N chamadas de API
    _pqc="${_bsd}/pr-queue.$(printf '%s' "${REPO}" | cksum | cut -d' ' -f1).summary"; _pqo=""   # chave por repo: o cache de um não serve ao outro
    if [ -s "${_pqc}" ] && [ $(( $(date +%s) - $(stat -c %Y "${_pqc}" 2>/dev/null || echo 0) )) -lt "${BATON_PR_QUEUE_TTL:-600}" ]; then
      _pqo="$(cat "${_pqc}")"; _pqrc=0
    else _pqo="$(cd "${REPO}" && timeout 120 bash "${_pq}" --summary 2>&1)"; _pqrc=$?
      [ "${_pqrc}" = 0 ] && { mkdir -p "${_bsd}" 2>/dev/null; printf '%s\n' "${_pqo}" > "${_pqc}.tmp" 2>/dev/null && mv -f "${_pqc}.tmp" "${_pqc}" 2>/dev/null; }
    fi
    if [ "${_pqrc}" = 0 ]; then printf '\n## Fila de PRs do core (ops/pr-queue.sh)\n%s\n' "$(sed 's/^/- /' <<< "${_pqo}")"
    else printf '\n## Fila de PRs do core (ops/pr-queue.sh)\n- NÃO MEDIDA: %s\n' "$(tail -1 <<< "${_pqo}")"; fi
  fi
}

if [ "${DIARY}" = 1 ]; then export BATON_TSV_OUT="${TMPD}/diary.tsv"; else unset BATON_TSV_OUT; fi   # só o --diary liga a gravação
if [ -n "${DC_PID:-}" ]; then wait "${DC_PID}"; DC_RC="$?"; DC_PID=""; fi   # colhido: o trap não mata pid reusado
_pr_census_write
if [ -n "${PC_PID:-}" ]; then wait "${PC_PID}"; PC_RC="$?"; PC_PID=""; fi   # o censo de CPU (SAC-1137); 124 = o timeout venceu
if [ -n "${SZ_PID:-}" ]; then
  [ "${BATON_SCRATCH_WAIT:-}" = 1 ] || kill -TERM "${SZ_PID}" 2>/dev/null
  wait "${SZ_PID}"; SZ_RC="$?"; SZ_PID=""   # o censo dos rascunhos (SAC-1647), que não alonga a batida
fi
export BATON_SZ_FILE="${SZ_FILE}" BATON_SZ_RC="${SZ_RC}" BATON_SZ_ROOT="${BATON_TMP_ROOT:-/tmp}"
export BATON_PC_FILE="${PC_FILE}" BATON_PC_RC="${PC_RC}" BATON_PC_ERR="${TMPD}/proc-census.err"
# a versão do medidor carimba o cache do parse dos transcripts: mudou o código, o cache velho não vale (SAC-855)
export BATON_SELF_SHA="$(sha256sum "${BASH_SOURCE[0]}" 2>/dev/null | cut -c1-16)"
PYTHONDONTWRITEBYTECODE=1 python3 -I -B - "${REPO}" "${FMT}" "${QUIET}" "${SINCE}" "${LAST}" "${IDLE}" "${PEERS}" "${PEERS_SRC}" \
  "${FAMILY}" "${SKIP}" "${SELF}" "${HERE}" "${DC_FILE}" "${DC_RC}" "${LOAD_LINE}" "${OVR}" "${STALL}" "${MAXI}" \
  "${TMPD}/cfg.tsv" "${CFG_SRC}" "${SESSION_CAP_DECISION}" "${BL_FILE}" "${BL_SRC}" "${AGENT_CAP_DEFAULT}" "${RECORD}" "${BL_ERR}" "${LOAD1}" "${RESUME_RULE}" \
  "${CPU_TOTAL}" "${CPU_STEAL}" "${PRQ_HEAD}" "${PRQ_SRC}" "${_drain_thr}" "${BL_LOCAL_FILE}" "${BL_LOCAL_SRC}" "${BL_PROV}" "${WIP_FILE}" "${WIP_SRC}" "${WIP_WARN}" "${WIP_CAP}" <<'PY'
import sys, os, re, json, glob, time, hashlib, subprocess, datetime, math, socket, unicodedata
(repo, fmt, quiet, since, last_sha, idle_min, peers_file, peers_src, family, skip, self_sid, here, dc_file, dc_rc,
 load_line, ovr, stall_min, max_inter, cfg_file, cfg_src, cap_decision, bl_file, bl_src, agent_cap, record, bl_err, load1, resume_rule,
 cpu_total, cpu_steal, prq_head, prq_src, drain_thr_s, bl_local_file, bl_local_src, bl_prov, wip_file, wip_src, wip_warn, wip_cap) = sys.argv[1:41]
stall_s = int(stall_min) * 60
quiet = quiet == '1'; idle_s = int(idle_min) * 60
self_sid = self_sid or os.environ.get('CLAUDE_CODE_SESSION_ID', '')
now = int(os.environ.get('BATON_NOW') or time.time())
home = os.path.expanduser('~')
state_dir = os.environ.get('BATON_STATE_DIR') or os.path.join(os.environ.get('XDG_STATE_HOME') or os.path.join(home, '.local/state'), 'onion/baton')
# a pasta padrão é a do harness desta execução: o `claude agents --json` sem prefixo herda o CLAUDE_CONFIG_DIR do
# ambiente, então o transcript padrão mora na mesma pasta (achado da revisão isolada, 2026-11-21)
default_cfg = os.environ.get('CLAUDE_CONFIG_DIR') or os.path.join(home, '.claude')
proj_dir = os.environ.get('BATON_PROJECTS_DIR') or os.path.join(default_cfg, 'projects')
ask_dir = os.environ.get('ONION_ASK_DIR') or os.path.join(os.environ.get('XDG_STATE_HOME') or os.path.join(home, '.local/state'), 'onion/maestro-asks')
try:
    import yaml
except ImportError:
    print('baton-pulse: PyYAML ausente — os grafos (fila de dono declarado) não podem ser lidos', file=sys.stderr); sys.exit(2)

def one_line(x): return re.sub(r'\s+', ' ', str(x))[:200]
def iso(ts): return datetime.datetime.fromtimestamp(int(ts), datetime.timezone.utc).strftime('%Y-%m-%dT%H:%MZ')
def parse_since(s):
    if not s: return None
    if s.isdigit(): return int(s)
    m = re.fullmatch(r'(\d{4}-\d{2}-\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2}))?)?Z?', s)
    if not m: print(f'baton-pulse: --since inválido ({s}) — AAAA-MM-DD[THH:MM[:SS]][Z] (UTC) ou epoch', file=sys.stderr); sys.exit(2)
    d = datetime.datetime.fromisoformat(m.group(1)).replace(tzinfo=datetime.timezone.utc)
    d = d.replace(hour=int(m.group(2) or 0), minute=int(m.group(3) or 0), second=int(m.group(4) or 0))
    return int(d.timestamp())
since_ts = parse_since(since)

# ── backlog do task manager (fase 2, SAC-507): cards ABERTOS com prefixo de dono no título ───────────────
# O título manda: `[<rótulo>] ...` casa um rótulo da sessão. «· maestro» ou «bloqueado no maestro» é espera do maestro,
# não trabalho pronto. Estado concluído/cancelado sai. Leitura que falhou é LACUNA (backlog_ok False), nunca lista vazia.
BL_PREFIX = re.compile(r'^\s*\[([A-Za-z0-9_./, -]+)\]')
BL_READY_TYPES = ('backlog', 'unstarted', 'triage')
def mask_secret(x):   # defesa em profundidade: o stderr do tm.sh vai ao chat e ao /loop
    return re.sub(r'(?i)(bearer\s+|token[=:]\s*|key[=:]\s*|authorization:\s*)\S+|\b(ghp|gho|ghs|lin_api|sk-ant|xox[bp])[_-]?[A-Za-z0-9_-]{6,}', '[REDACTED]', x or '')
# espera DECLARADA: a causa que trava escrita no card ou no nó. Sem ela, data é previsão e o item é adiantável.
# Título: a espera dita no nome do card (vale para todo card, como na fase 2). Corpo: só a linha que COMEÇA pela causa,
# na forma «Causa: …» (prosa técnica como «o hook aguarda o lock» ou «Etapa 0 pré-registrada» não é espera declarada).
WAIT_TITLE = re.compile(r'·\s*maestro\b|bloqueado (?:no|por)\b|\baguard(?:a|am|amos|ando|ar)\b|\besperando\b|janela\s+de\s+observa[cç][aã]o', re.I)
WAIT_DECL = re.compile(r'^\s*(?:[-*]\s*)?(?:aguarda|espera|bloqueado (?:no|por)[^:\n]*|pr[ée]-?registro|janela\s+de\s+observa[cç][aã]o|gatilho)\s*:', re.I | re.M)
BL_NOT_READY = WAIT_TITLE
try:
    import zoneinfo; _tz = zoneinfo.ZoneInfo(os.environ.get('BATON_TZ') or 'America/Sao_Paulo')
except Exception:
    _tz = datetime.timezone.utc
today_iso = datetime.datetime.fromtimestamp(now, _tz).strftime('%Y-%m-%d')
def future_date(v):
    """A data (AAAA-MM-DD, válida) se for futura em relação a hoje no fuso BATON_TZ, senão ''."""
    m = re.match(r'(\d{4}-\d{2}-\d{2})', str(v or ''))
    if not m: return ''
    try: datetime.date.fromisoformat(m.group(1))
    except ValueError: return ''   # «2026-13-45» não é data: não vira adiantável
    return m.group(1) if m.group(1) > today_iso else ''
ADV = {}   # card ou nó adiantável → data prevista
CARD_EST = {}    # card → estimate do task manager (o item.list do Linear traz; sem ele, o OFFLOAD vai pela prioridade)
CARD_PRIO = {}   # card → prioridade do task manager (1 urgente, 2 alta, 3 normal, 4 baixa, 0 sem); a escada de escalada lê
BACKLOG, backlog_ok, backlog_skipped, bl_warns, backlog_wait = {}, False, 0, [], 0   # rótulo → [(id, título)]; avisos vão a warns adiante
CARD_SRC = {}    # card → fonte declarada (SAC-1510): o provider do tm.sh (bl_prov) ou «kg-local» (armazém da queda por cota)
NOT_READY = {}   # card lido e não pronto → por quê (KG-vps-554: o épico sem fatia executável diz o motivo)
BL_ISSUES = []   # (card cru, fonte): o DECIDIDO E PARADO vê também o card sem prefixo de dono (o KG-291 não tem)
_seen_titles = set()   # dedupe: card local com o MESMO título de um card do provider já subiu (envio sem marca) e não conta duas vezes
def _ingest(_iss, src):
    global backlog_skipped, backlog_wait
    for it in _iss:
        if not isinstance(it, dict): continue
        cid = str(it.get('identifier') or it.get('id') or '?')
        if cid in CARD_SRC: continue   # o mesmo id em duas fontes conta uma vez (a primeira, o provider)
        title = str(it.get('title') or ''); st = it.get('state') or {}
        if src == 'kg-local' and title in _seen_titles: continue
        stype = str((st.get('type') if isinstance(st, dict) else '') or '').lower()
        m = BL_PREFIX.match(title)
        if not m: NOT_READY[cid] = 'sem dono'; continue
        if stype not in BL_READY_TYPES: backlog_skipped += 1; NOT_READY[cid] = 'em andamento' if stype == 'started' else f'estado {stype or "não declarado"}'; continue
        _due = future_date(it.get('dueDate'))
        # o corpo só conta para card COM data futura (card sem data segue a regra do título; achado da revisão isolada)
        if WAIT_TITLE.search(title) or (_due and WAIT_DECL.search(str(it.get('description') or ''))):
            backlog_wait += 1; NOT_READY[cid] = 'aguarda'; continue
        if _due: ADV[cid] = _due
        try: CARD_PRIO[cid] = int(it.get('priority') or 0)
        except (TypeError, ValueError): pass
        _est = it.get('estimate')   # o OFFLOAD (SAC-1293) escolhe o card [core] de maior estimate
        if isinstance(_est, (int, float)) and not isinstance(_est, bool): CARD_EST[cid] = _est
        CARD_SRC[cid] = src
        if src != 'kg-local': _seen_titles.add(title)
        for own in {o.strip().lower() for o in re.split(r'[/,]', m.group(1)) if o.strip()}:
            BACKLOG.setdefault(own, []).append((cid, title))
if bl_file:
    try:
        _bd = json.load(open(bl_file, encoding='utf-8'))
        _iss = _bd.get('issues') if isinstance(_bd, dict) else None
        if not isinstance(_iss, list): raise ValueError('sem a lista «issues»')
        backlog_ok = True
        try: _lim = max(1, int(os.environ.get('BATON_BACKLOG_LIMIT') or 500))
        except ValueError: _lim = 500   # valor inválido: o tm.sh já recusou a leitura nova; o cache antigo segue com o padrão
        if _bd.get('truncated') or len(_iss) >= _lim: bl_warns.append(f'backlog: a leitura bateu no teto de {_lim} cards abertos ({len(_iss)}): card além dele não é visto')
        _ingest(_iss, bl_prov or 'tm'); BL_ISSUES += [(i, bl_prov or 'tm') for i in _iss]
    except Exception as e:
        bl_src = f'ilegível: {e}'
# o armazém local (SAC-1510): soma ao backlog; ilegível é lacuna dita, e a fonte entra no texto do backlog
bl_local_n, bl_gaps = None, []
if bl_local_file:
    try:
        _ld = json.load(open(bl_local_file, encoding='utf-8'))
        _liss = _ld.get('issues') if isinstance(_ld, dict) else None
        if not isinstance(_liss, list): raise ValueError('sem a lista «issues»')
        _before = len(CARD_SRC); _ingest(_liss, 'kg-local'); bl_local_n = len(CARD_SRC) - _before; BL_ISSUES += [(i, 'kg-local') for i in _liss]
    except Exception as e:
        bl_local_src = f'ilegível: {e}'
if bl_local_n is None and bl_local_src:
    bl_gaps.append(f'backlog kg-local NÃO MEDIDO ({bl_local_src}): card do armazém local da queda por cota não é visto; o backlog é só o do {bl_prov or "tm"}')
bl_local_desc = ('' if not bl_local_src else f' · fonte {bl_prov or "tm"} + kg-local: ' +
                 (f'{bl_local_n} pronto(s) com dono no armazém local ({bl_local_src})' if bl_local_n is not None else f'kg-local NÃO MEDIDO ({bl_local_src})'))
def fonte(c): return (f' · fonte {CARD_SRC[c]}' if c in CARD_SRC else '') + refby(c)   # refby: a recusa de OUTRA sessão, dita na linha do card
# ── DECIDIDO E PARADO (KG-vps-517): o card que o maestro decidiu ou cobrou e que ninguém começou ──────────
# O critério está no cabeçalho. A marca só vale no COMEÇO da linha: item de lista («- decisão do maestro registrada», um
# critério de aceite) e citação no meio da frase não contam.
DECIDED_MARK = re.compile(r'^[ \t]*(?:#+[ \t]*)?(?:\*\*)?(?:decis[ãa]o|cobran[çc]a) do maestro\b', re.I | re.M)
DEFERRED = re.compile(r'^ADIADO até (\d{4}-\d{2}-\d{2}): *\S', re.M)
ORIGIN_ASKED = re.compile(r'^[ \t]*origem:[ \t]*pedido[ \t]*$', re.I | re.M)
def _envint(k, d, lo):
    try: return max(lo, int(os.environ.get(k) or d))
    except ValueError: return d
decided_h, decided_cap = _envint('BATON_DECIDED_HOURS', 24, 1), _envint('BATON_DECIDED_CALLS', 8, 0)
def _epoch(v):
    try: return int(datetime.datetime.fromisoformat(str(v).replace('Z', '+00:00')).timestamp())
    except ValueError: return None
# ── TRABALHO EM ANDAMENTO POR DONO (KG-98): só mede; a faixa por dono (KG-vps-695) só avisa ──
WIP_STALE_DAYS = 7
WIP_FUTURE_S = 600   # folga: o card pode mudar entre o início da batida e a leitura
WIP_NO_OWNER = 'sem dono'
def _wip_state(it):
    st = it.get('state')
    return str(st.get('type') or '').lower() if isinstance(st, dict) else ''
wip_ok, wip_trunc, _wip_prov = False, False, []
if wip_file:
    try:
        _wd = json.load(open(wip_file, encoding='utf-8'))
        _wiss = _wd.get('issues') if isinstance(_wd, dict) else None
        if not isinstance(_wiss, list): raise ValueError('sem a lista «issues»')
        _wip_prov = [i for i in _wiss if isinstance(i, dict)]; wip_ok = True; wip_trunc = bool(_wd.get('truncated'))
    except Exception as e:
        wip_src = f'ilegível: {e}'
_prov_all = _wip_prov + [i for i, src in BL_ISSUES if src != 'kg-local' and isinstance(i, dict)]
_prov_ids = {str(i.get('identifier') or i.get('id') or '?') for i in _prov_all}
_prov_titles = {str(i.get('title') or '') for i in _prov_all}
_wip_local = [i for i, src in BL_ISSUES if src == 'kg-local' and isinstance(i, dict)
              and str(i.get('identifier') or i.get('id') or '?') not in _prov_ids and str(i.get('title') or '') not in _prov_titles]
WIP_CARDS = {}   # id → (donos, idade em segundos ou None quando o card não traz a data)
for _it in _wip_prov + _wip_local:
    if _wip_state(_it) != 'started': continue
    _m = BL_PREFIX.match(str(_it.get('title') or ''))
    _own = {o.strip().lower() for o in re.split(r'[/,]', _m.group(1)) if o.strip()} if _m else set()
    _upd = _epoch(_it.get('updatedAt'))
    if _upd is not None and _upd > now + WIP_FUTURE_S: _upd = None   # data à frente do relógio não é «0 d»: é data que não se mede
    WIP_CARDS[str(_it.get('identifier') or _it.get('id') or '?')] = (_own or {WIP_NO_OWNER}, None if _upd is None else max(0, now - _upd))
def _wip_stale(ages): return sum(1 for a in ages if a is not None and a > WIP_STALE_DAYS * 86400)
WIP = []   # (dono, total, parados ou None, sem data, id do mais antigo, idade do mais antigo)
for _o in {o for owners, _ in WIP_CARDS.values() for o in owners}:
    _cs = [(c, age) for c, (owners, age) in WIP_CARDS.items() if _o in owners]
    _dated = [(age, c) for c, age in _cs if age is not None]
    _old_age, _old_id = max(_dated) if _dated else (None, '')
    WIP.append((_o, len(_cs), _wip_stale(a for _, a in _cs) if _dated else None, len(_cs) - len(_dated), _old_id, _old_age))
WIP.sort(key=lambda w: (-w[1], w[0]))
wip_miss = ([] if wip_ok else [f'{bl_prov or "tm"} NÃO MEDIDO ({wip_src})']) + ([] if bl_local_n is not None else [f'kg-local NÃO MEDIDO ({bl_local_src or "sem leitura"})'])
if wip_trunc: wip_miss.append(f'{bl_prov or "tm"}: a lista bateu no teto, card além dele não é visto')
wip_off = wip_src.startswith('desligado')
# zero card com lacuna não é zero medido: a fonte que faltou pode ter os cards (o repo que nunca caiu na cota tem o local vazio)
wip_cls = 'UNMEASURED' if wip_miss and not WIP_CARDS else ('PARTIAL' if wip_miss else 'MEASURED')
def wip_stale_txt(w): return 'não medido' if w[2] is None else f'{w[2]}' + (f' ({w[3]} sem data válida, não medido)' if w[3] else '')
def wip_old_txt(w): return 'não medido' if w[5] is None else f'{w[4]} ({w[5] // 86400} d)'
_wip_nodate = sum(1 for _, a in WIP_CARDS.values() if a is None)
_wip_n = f'{len(WIP_CARDS)} card(s)' + (f' · sem atualização há mais de {WIP_STALE_DAYS} d: '
          + ('não medido' if _wip_nodate == len(WIP_CARDS) else f'{_wip_stale(a for _, a in WIP_CARDS.values())}' + (f' ({_wip_nodate} sem data válida, não medido)' if _wip_nodate else '')) if WIP_CARDS else '')
wip_line = ('em andamento: ' + ('NÃO MEDIDO' if wip_cls == 'UNMEASURED' else _wip_n + (' · ' + ', '.join(f'{w[0]} {w[1]}' for w in WIP[:3]) + (f' e mais {len(WIP) - 3} dono(s)' if len(WIP) > 3 else '') if WIP else ''))
            + (f' · lacuna: {"; ".join(wip_miss)}' if wip_miss else ''))
# a faixa (KG-vps-695). Medida PARTIAL é piso: o que já passou do limite passou, e o que parece dentro da faixa não foi medido
wip_warn, wip_cap = int(wip_warn), int(wip_cap)
def wip_band(n):
    if n > wip_cap: return 'over'
    if n > wip_warn: return 'warn'
    return 'ok' if wip_cls == 'MEASURED' else 'unmeasured'
def wip_n_txt(n): return f'{n}' if wip_cls == 'MEASURED' else f'pelo menos {n}'
WIP_ALERT = [w for w in WIP if wip_band(w[1]) in ('warn', 'over')]
wip_band_short = f'faixa de {wip_warn} a {wip_cap}: ' + ', '.join(f'{w[0]} {wip_band(w[1])} ({wip_n_txt(w[1])})' for w in WIP_ALERT) if WIP_ALERT else ''
def _is_date(v):
    try: datetime.date.fromisoformat(v); return True
    except (TypeError, ValueError): return False
def clean_title(x):
    """O título é texto de fora: sai sem sequência de terminal, sem caractere de controle ou invisível, e sem crase."""
    x = re.sub(r'\x1b(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\)?)', '', str(x))
    return one_line(''.join(c for c in x if c.isspace() or unicodedata.category(c) not in ('Cc', 'Cf', 'Cs')).replace('`', "'"))
def _cache_ok(e):
    """A entrada do cache tem a forma que esta versão grava? A torta se descarta e o card se relê."""
    def ts(t): return type(t) is int and 0 <= t < 4102444800
    def pairs(v): return isinstance(v, list) and all(isinstance(x, list) and len(x) == 2 and ts(x[0]) and isinstance(x[1], str) for x in v)
    return (isinstance(e, dict) and isinstance(e.get('marks'), list) and all(ts(t) for t in e['marks'])
            and pairs(e.get('deferred')) and all(_is_date(x[1]) for x in e['deferred']) and pairs(e.get('bad')))
STALLED, decided_scanned, decided_calls, decided_unread = [], 0, 0, {}   # STALLED: (id, título, epoch da decisão, horas, dono, comentários não lidos)
def _read_marks(cid):
    """→ {'marks': [epoch], 'deferred': [[epoch, data]]} dos comentários do card, ou o motivo (str) de não ter lido."""
    try: r = subprocess.run(['bash', os.environ.get('BATON_TM_RUN') or '', 'comment.list', cid], cwd=repo, capture_output=True, timeout=15)
    except subprocess.TimeoutExpired: return 'teto de 15 s'
    except OSError as e: return type(e).__name__
    if r.returncode != 0: return f'rc {r.returncode}'
    try: d = json.loads(r.stdout.decode('utf-8')); cs = d['comments']   # bytes: o decode do subprocess derrubava o pulso
    except UnicodeDecodeError: return 'resposta fora de UTF-8'
    except (ValueError, KeyError, TypeError): return 'resposta sem «comments»'
    if not isinstance(cs, list) or d.get('truncated'): return 'lista de comentários incompleta'
    out = {'marks': [], 'deferred': [], 'bad': []}   # bad: ADIADO com data que não existe
    for c in cs:
        t, body = (_epoch(c.get('createdAt')), str(c.get('body') or '')) if isinstance(c, dict) else (None, '')
        if t is None: return 'comentário sem data legível'
        if DECIDED_MARK.search(body): out['marks'].append(t)
        for d_ in DEFERRED.findall(body): out['deferred' if _is_date(d_) else 'bad'].append([t, d_])
    return out
def _scan_decided(issues):
    global decided_scanned, decided_calls
    import concurrent.futures
    cache_p = os.environ.get('BATON_DECIDED_CACHE') or ''
    rule = hashlib.sha256(('2' + DECIDED_MARK.pattern + DEFERRED.pattern).encode()).hexdigest()[:12]   # mudou a regra, o cache velho não vale
    try: old = json.load(open(cache_p, encoding='utf-8')); old = old['cards'] if old['rule'] == rule and isinstance(old['cards'], dict) else {}
    except (OSError, ValueError, KeyError, TypeError): old = {}
    old = {c: e for c, e in old.items() if _cache_ok(e)}
    cards, ids, titles = {}, set(), set()
    for it, src in issues:
        if not isinstance(it, dict): continue
        cid = str(it.get('identifier') or it.get('id') or '?'); title = str(it.get('title') or ''); st = it.get('state')
        if cid in ids or (src == 'kg-local' and title in titles): continue   # o mesmo dedupe do _ingest
        ids.add(cid)
        if src != 'kg-local': titles.add(title)
        if str((st.get('type') if isinstance(st, dict) else '') or '').lower() not in BL_READY_TYPES: continue
        desc = str(it.get('description') or ''); born = _epoch(it.get('createdAt'))
        if not ORIGIN_ASKED.search(desc): continue
        decided_scanned += 1
        if born is not None and now - born < decided_h * 3600: continue   # nenhuma decisão é mais velha que o card
        cards[cid] = (it, title, born, bool(DECIDED_MARK.search(desc)))
    # card intocado desde que nasceu não tem comentário (comentar move o updatedAt no Linear e no kg, medido em 24/12)
    fresh = {c: old[c] for c, v in cards.items() if c in old and not old[c].get('failed') and old[c].get('updatedAt') == v[0].get('updatedAt')}
    todo = [c for c, v in cards.items() if c not in fresh and not (v[0].get('updatedAt') and v[0].get('updatedAt') == v[0].get('createdAt'))]
    # a que falhou na batida anterior vai por último (não prende o teto); antes, a que já tem marca; depois a prioridade
    todo.sort(key=lambda c: (bool(old.get(c, {}).get('failed')), not (cards[c][3] or old.get(c, {}).get('marks')),
                             cards[c][0].get('priority') or 9, str(cards[c][0].get('createdAt')), c))
    now_read, late = todo[:decided_cap], todo[decided_cap:]
    decided_calls = len(now_read)
    for c in late: decided_unread[c] = 'teto'
    keep = {**{c: old[c] for c in late if c in old}, **fresh}
    if now_read:
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
            for c, got in zip(now_read, pool.map(_read_marks, now_read)):
                if isinstance(got, str): decided_unread[c] = got; keep[c] = {'marks': [], 'deferred': [], 'bad': [], **old.get(c, {}), 'failed': True}
                else: fresh[c] = keep[c] = {**got, 'updatedAt': cards[c][0].get('updatedAt')}
    if cache_p and keep != old:   # só datas e ids, nunca o texto do comentário
        tmp = f'{cache_p}.tmp.{os.getpid()}'
        try:
            os.makedirs(os.path.dirname(cache_p), exist_ok=True)
            fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600); os.fchmod(fd, 0o600)
            with os.fdopen(fd, 'w', encoding='utf-8') as fh: json.dump({'rule': rule, 'cards': keep}, fh)
            os.replace(tmp, cache_p)
        except OSError as e: bl_warns.append(f'cache do DECIDIDO E PARADO NÃO gravado: {e}')
    for cid, (it, title, born, in_desc) in cards.items():
        # comentário não lido: vale o que já se sabia (cache ou descrição) e a linha diz que falta ler; sem marca conhecida, só a lacuna
        e = fresh.get(cid) or (old.get(cid) if cid in decided_unread else None) or {'marks': [], 'deferred': [], 'bad': []}
        marks = sorted(e['marks'] + ([born] if in_desc and born is not None else []))
        if not marks: continue
        off = max(e['deferred'], default=None)   # o último ADIADO; a decisão POSTERIOR a ele reabre a cobrança
        wrong = max(e['bad'], default=None)   # o ADIADO de data inválida não segura; dito enquanto não vier um válido depois
        if wrong and not (off and off[0] > wrong[0]): bl_gaps.append(f'DECIDIDO E PARADO: {cid} tem ADIADO com data inválida ({wrong[1]}): não segura o card; use AAAA-MM-DD')
        after = [m for m in marks if off and m > off[0]]
        if off and not after and off[1] >= today_iso: continue
        since_d = after[0] if after else marks[0]
        if now - since_d < decided_h * 3600: continue
        m = BL_PREFIX.match(title)
        STALLED.append((cid, clean_title(title), since_d, (now - since_d) // 3600, m.group(1).strip().lower() if m else 'NÃO DECLARADO', cid in decided_unread))
    STALLED.sort(key=lambda x: (x[2], x[0]))
_scan_decided(BL_ISSUES)
if decided_unread:
    _cap_n = sum(1 for v in decided_unread.values() if v == 'teto')
    bl_gaps.append('DECIDIDO E PARADO: comentários NÃO LIDOS de ' + ', '.join(sorted(c + ('' if v == 'teto' else f' ({v})') for c, v in decided_unread.items()))
                   + (f' · {_cap_n} pelo teto de {decided_cap} chamada(s) por batida, a próxima continua' if _cap_n else '') + ': não é «não decidido»')
def sline(x): return f'DECIDIDO E PARADO: {x[0]} «{x[1]}» · decidido em {iso(x[2])} · parado há {x[3]} h · dono {x[4]}' + (' · comentários NÃO LIDOS nesta batida' if x[5] else '') + refby(x[0])
decided_line = (f'decidido e parado: {len(STALLED)} card(s) há {decided_h} h ou mais · {decided_scanned} não começado(s) de origem «pedido» vistos · '
                f'{decided_calls} chamada(s) de comentário (teto {decided_cap}) · {len(decided_unread)} não lido(s)' + ('' if backlog_ok else ' · provider NÃO MEDIDO: só o armazém local, quando lido'))
backlog_measured = backlog_ok
if bl_err: bl_warns.append(f'backlog: stderr do tm.sh: {mask_secret(bl_err)}')
def git(*a, cwd=None, timeout=None):
    # timeout=None (o default de toda chamada) = sem teto, comportamento inalterado; só a varredura de cwd dos peers
    # passa um teto curto (cwd em mount travado pendura o pulso inteiro). Estouro → (None, '') e quem chamou nomeia a LACUNA.
    try:
        r = subprocess.run(['git', '-C', cwd or repo, *a], capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return None, ''
    return r.returncode, r.stdout.strip()
def real(p):
    try: return os.path.realpath(p)
    except Exception: return p
def tilde(x): return re.sub(r'^/home/[^/]+|^/root(?=/|$)', '~', x or '')
def mins(sec): return None if sec is None else max(0, sec) // 60

gaps, warns = [], []
gaps.extend(bl_gaps); warns.extend(bl_warns)   # o backlog é lido antes desta linha (warns ainda não existia: medido no pré-voo)
if ovr: warns.append(f'override ativo, esta NÃO é a medição de produção: {ovr}')
_, common = git('rev-parse', '--path-format=absolute', '--git-common-dir')
main_checkout = real(os.path.dirname(common)) if common else real(repo)
role = ''
try:
    for ln in open(os.path.join(main_checkout, '.claude/.onion-version'), encoding='utf-8'):
        m = re.match(r'\s*role:\s*"?([a-z-]+)', ln)
        if m: role = m.group(1); break
except OSError: role = 'source'   # sem carimbo .onion-version = o core (a convenção da casa, como no dissect-census)

# ── sessões: peers do harness ───────────────────────────────────────────────────────────
S = {}   # sid → dict
def sess(sid):
    return S.setdefault(sid, {'sid': sid, 'name': '', 'cwd': '', 'pid': None, 'status': '', 'state': '', 'kind': '', 'wfor': '',
                              'beacon': '', 'branch': '', 'host': '', 'started': None, 'act': None, 'act_src': '', 'src': []})
# SAC-1521: o host de cada sessão é MEDIDO, nunca inventado. A lista de peers vem do `claude agents` DESTA máquina, e a
# prova de que o processo é daqui é o pid vivo em /proc; o peer que traz o próprio `host` vale o que ele declara; o
# farol traz o `host:` de quem o escreveu (`unknown` não é medida). Sem nenhuma das três provas, o campo fica vazio.
LOCAL_HOST = socket.gethostname()
def peer_host(x):
    h = str(x.get('host') or '').strip()
    if h: return h
    pid = x.get('pid')
    return LOCAL_HOST if str(pid).isdigit() and int(pid) > 0 and os.path.isdir(f'/proc/{int(pid)}') else ''
peers_ok = False; PROCS = []
def in_peers(s):   # a lista padrão ('peers') ou a de uma pasta de config declarada ('peers@<pasta>')
    return any(x == 'peers' or x.startswith('peers@') for x in s['src'])
if peers_file and not peers_src.startswith(('falhou', 'ausente', 'desligada')):
    try:
        data = json.load(open(peers_file, encoding='utf-8'))
        if not isinstance(data, list): raise ValueError('não é lista')
        peers_ok = True
        PROCS = [x for x in data if isinstance(x, dict)]
        for x in data:
            sid = str(x.get('sessionId') or x.get('id') or '')
            if not sid: continue
            s = sess(sid); s['src'].append('peers')
            s['name'] = str(x.get('name') or ''); s['cwd'] = real(str(x['cwd'])) if x.get('cwd') else ''
            s['pid'] = x.get('pid'); s['status'] = str(x.get('status') or ''); s['state'] = str(x.get('state') or ''); s['wfor'] = str(x.get('waitingFor') or '')
            s['kind'] = str(x.get('kind') or ''); s['host'] = peer_host(x)
            if x.get('startedAt'): s['started'] = int(x['startedAt']) // (1000 if int(x['startedAt']) > 10**11 else 1)
    except Exception as e:
        gaps.append(f'lista de peers ilegível ({peers_file}): {e}'); peers_src = f'ilegível: {e}'
else:
    gaps.append(f'lista de peers NÃO MEDIDA ({peers_src}): na sessão, a ferramenta ListAgents a dá; salve-a em JSON e passe --peers <arquivo>')

# ── pastas de config declaradas (SAC-484): peers de cada uma e o diretório de transcripts dela (só stat) ──────
CFG = []   # (pasta, rótulo, projects ou None)
if cfg_src.startswith('ilegível'): gaps.append(f'pastas de config declaradas NÃO MEDIDAS: {cfg_src}')
for ln in open(cfg_file, encoding='utf-8', errors='replace').read().splitlines():
    cd, cf, cs = (ln.split('\t') + ['', ''])[:3]
    cdr = real(cd); lab = tilde(cdr)   # o caminho, não o basename: /a/.claude e /b/.claude não se confundem
    if cdr in (real(default_cfg), real(os.path.dirname(proj_dir))): continue   # a pasta padrão já é medida
    if not os.path.isdir(cdr): gaps.append(f'pasta de config declarada {tilde(cd)} {cs}: as sessões dela ficam invisíveis, não «zero»'); continue
    pj = os.path.join(cdr, 'projects')
    CFG.append((cdr, lab, pj if os.path.isdir(pj) else None))
    if not os.path.isdir(pj): gaps.append(f'transcripts de {tilde(cd)} não medidos: {tilde(pj)} ausente (a atividade cai na lista de peers)')
    if not cf:
        gaps.append(f'lista de peers de {tilde(cd)} NÃO MEDIDA ({cs}): as sessões dessa pasta ficam invisíveis, não «zero»'); continue
    try:
        data = json.load(open(cf, encoding='utf-8'))
        if not isinstance(data, list): raise ValueError('não é lista')
    except Exception as e:
        gaps.append(f'lista de peers de {tilde(cd)} ilegível: {e}'); continue
    seen_proc = {(str(p.get('pid')), str(p.get('sessionId') or p.get('id') or '')) for p in PROCS}
    for x in data:
        if not isinstance(x, dict): continue
        # o mesmo processo visto por duas listas (pulso rodando com CLAUDE_CONFIG_DIR igual a uma pasta declarada) entra
        # UMA vez: senão a higiene acusa «mesmo checkout» e «dois terminais» para um processo só (achado da revisão)
        k = (str(x.get('pid')), str(x.get('sessionId') or x.get('id') or ''))
        if k not in seen_proc: PROCS.append(x); seen_proc.add(k)
        sid = str(x.get('sessionId') or x.get('id') or '')
        if not sid: continue
        fresh = sid not in S
        s = sess(sid); s['src'].append(f'peers@{lab}')
        if fresh or not s['name']:
            s['name'] = str(x.get('name') or ''); s['cwd'] = real(str(x['cwd'])) if x.get('cwd') else ''
            s['pid'] = x.get('pid'); s['status'] = str(x.get('status') or ''); s['state'] = str(x.get('state') or ''); s['wfor'] = str(x.get('waitingFor') or '')
            s['kind'] = str(x.get('kind') or ''); s['host'] = peer_host(x)
            if x.get('startedAt'): s['started'] = int(x['startedAt']) // (1000 if int(x['startedAt']) > 10**11 else 1)

# ── faróis: este repo e a família ───────────────────────────────────────────────────────
beacon_tool = os.path.join(here, 'session-beacon.sh')
repos = [main_checkout]
skips = {real(p) for p in skip.split('\n') if p}
if family == '1':
    mp = os.path.join(repo, 'docs/evolution/federation/members.yaml')
    try:
        for m in (yaml.safe_load(open(mp, encoding='utf-8')) or {}).get('members') or []:
            lp = (m or {}).get('local_path')
            if lp and os.path.isdir(lp) and real(lp) not in repos: repos.append(real(lp))
    except OSError:
        gaps.append('família não medida: sem docs/evolution/federation/members.yaml neste papel')
    except Exception as e:
        gaps.append(f'família não medida: members.yaml ilegível ({e})')
repos = [r for r in repos if r not in skips]
beacons_n, beacon_desc = 0, ''
if not os.path.isfile(beacon_tool):
    gaps.append(f'farol NÃO MEDIDO: {beacon_tool} ausente — sessão sem lista de peers fica invisível, não «zero»')
    beacon_desc = 'NÃO MEDIDO (session-beacon.sh ausente)'
else:
    nodir = []
    for rp in repos:
        bd = os.path.join(rp, '.claude/beacons')
        if not os.path.isdir(bd): nodir.append(rp); continue
        for bf in sorted(glob.glob(os.path.join(bd, '*.beacon'))):
            kv = {}
            for ln in open(bf, encoding='utf-8', errors='replace'):
                if ': ' in ln: k, v = ln.rstrip('\n').split(': ', 1); kv[k] = v
            sid = kv.get('session_id') or os.path.basename(bf)[:-7]
            r = subprocess.run(['bash', beacon_tool, 'verdict', bf], capture_output=True, text=True)
            ver = (r.stdout.strip() or 'ilegível') if r.returncode == 0 else f'erro rc {r.returncode}'
            s = sess(sid); s['src'].append('farol'); beacons_n += 1
            s['beacon'] = ver; s['branch'] = kv.get('branch', '')
            if not s['host'] and kv.get('host', '').strip() not in ('', 'unknown'): s['host'] = kv['host'].strip()
            if not s['cwd']: s['cwd'] = real(kv.get('worktree') or rp)
            if kv.get('started_at', '').isdigit() and not s['started']: s['started'] = int(kv['started_at'])
            if kv.get('refreshed_at', '').isdigit():
                t = int(kv['refreshed_at'])
                if s['act'] is None or t > s['act']: s['act'], s['act_src'] = t, 'farol.refreshed_at'
    beacon_desc = f'{beacons_n} farol(óis) em {len(repos)} repo(s)' + (f' · {len(nodir)} sem diretório de faróis' if nodir else '')
    if len(nodir) == len(repos):
        gaps.append('farol NÃO MEDIDO: nenhum repo tem .claude/beacons/ (o hook do farol nunca rodou aqui)'); beacon_desc = 'NÃO MEDIDO (nenhum diretório de faróis)'

# ── atividade pelo transcript (só stat) ─────────────────────────────────────────────────
proj_ok = os.path.isdir(proj_dir)
if not proj_ok: gaps.append(f'transcripts não medidos: {proj_dir} ausente (a atividade cai só no farol)')
# as pastas de config declaradas entram SÓ aqui (stat do transcript), nunca na leitura de subagentes adiante
stat_dirs = ([proj_dir] if proj_ok else []) + [pj for _, _, pj in CFG if pj]
for s in S.values():
    if stat_dirs:
        fs = [f for d in stat_dirs for f in glob.glob(os.path.join(glob.escape(d), '*', glob.escape(s['sid']) + '.jsonl'))]
        if fs:
            t = int(max(os.path.getmtime(f) for f in fs))
            if s['act'] is None or t > s['act']: s['act'], s['act_src'] = t, 'transcript.mtime'

# ── decide-census: PRs, worktrees, sinais, perguntas, selo, checkpoints ─────────────────
dc = []
if dc_rc in ('0', 'override'):
    lines = open(dc_file, encoding='utf-8', errors='replace').read().splitlines()
    cols = lines[0].split('\t') if lines else []
    for ln in lines[1:]:
        v = ln.split('\t'); dc.append(dict(zip(cols, v + [''] * (len(cols) - len(v)))))
else:
    gaps.append(f'o que está em voo NÃO MEDIDO: decide-census.sh rc {dc_rc} — PRs, worktrees, sinais e perguntas ficam sem linha (não é zero)')
def age_sec(txt):
    m = re.search(r'há (\d+)(min|h)\b', txt or '')
    return None if not m else int(m.group(1)) * (60 if m.group(2) == 'min' else 3600)
prs, threads, signals, seals, checkpoints = [], [], [], [], []
for r in dc:
    k = r.get('kind')
    if k == 'merge':
        st = r.get('state', ''); m = re.search(r'checks (\d+) ok · (\d+) falha · (\d+) em curso', st)
        ci = 'não medido' if not m else ('RED' if int(m.group(2)) > 0 else ('pending' if int(m.group(3)) > 0 else ('green' if int(m.group(1)) > 0 else 'none')))
        prs.append({'ref': r['ref'], 'branch': r.get('origin', ''), 'title': r.get('label', ''), 'ci': ci, 'stopped': st.startswith('PARADO'),
                    'age': age_sec(st.split('sem movimento')[-1]) if 'sem movimento' in st else None, 'state': st, 'actor': r.get('actor', '')})
    elif k == 'thread':
        threads.append({'ref': r['ref'], 'path': r.get('origin', ''), 'label': r.get('label', ''), 'stopped': r.get('state', '').startswith('PARADO'),
                        'state': r.get('state', ''), 'actor': r.get('actor', '')})
    elif k == 'signal': signals.append(r)
    elif k == 'seal': seals.append(r)
    elif k == 'checkpoint': checkpoints.append(r)
    elif k == 'warn': warns.append('decide-census: ' + r.get('label', ''))
prs_measured = dc_rc in ('0', 'override') and not any(r.get('kind') == 'warn' and 'NÃO medidos' in r.get('label', '') and 'PRs' in r.get('label', '')
                                                      and not r.get('label', '').startswith('repo alheio') for r in dc)
signals_measured = dc_rc in ('0', 'override') and not any(r.get('kind') == 'warn' and 'sinais sem ack NÃO medidos' in r.get('label', '') for r in dc)

# ── perguntas reservadas (o registro do maestro-ask.sh: chave, dona, sessão, desde, prazo, pergunta) ──
asks = []; asks_measured = True
if os.path.isdir(ask_dir) and not os.access(ask_dir, os.R_OK | os.X_OK):
    asks_measured = False; gaps.append(f'perguntas reservadas NÃO MEDIDAS: {ask_dir} ilegível (não é «0»)')
elif os.path.isdir(ask_dir):
    for f in sorted(glob.glob(os.path.join(ask_dir, '*.ask'))):
        try: v = open(f, encoding='utf-8').read().rstrip('\n').split('\t')
        except OSError: warns.append(f'pergunta reservada ilegível (não contada): {f}'); continue
        if len(v) >= 5 and v[3].isdigit() and v[4].isdigit():
            asks.append({'key': v[0], 'owner': v[1], 'sid': v[2], 'since': int(v[3]), 'deadline': int(v[4]), 'live': int(v[4]) > now})
elif os.path.lexists(ask_dir):
    asks_measured = False; gaps.append(f'perguntas reservadas NÃO MEDIDAS: {ask_dir} não é diretório')
# o diretório que não existe é «ninguém reservou ainda»: o maestro-ask.sh o cria na 1ª reserva

# ── alarmes locais (SAC-615): a pasta ~/.local/state/onion/alarms/ pelo contrato do onion-vps-vaultwarden
# (docs/alarms/README.md, SAC-894). Só lê: nunca apaga nem edita (quem limpa é a rodada que passa). Nome com ponto é
# temporário e se ignora. Por fonte ESPERADA: <fonte>.json presente = falha aberta (vale qualquer que seja o .last-ok);
# .json ilegível ou fora do contrato = falha aberta também (nunca se ignora); .last-ok com mais de ALARM_DEADMAN_H = homem-morto;
# nenhum dos dois = «sem sucesso registrado». Fonte que não está na lista = «não declarada». Espelha o b_alarmes() do
# gerador do painel da vps-ops (tools/panel/gen-panel.py), leitor irmão do mesmo contrato.
# As FONTES ESPERADAS são da máquina, não do framework: vêm de ops/alarm-sources.txt do checkout medido (core-only)
# — ops/ não viaja. No adotante e na porta não há o arquivo, e a lista é vazia: o pulso só acusa o que estiver na pasta
# (fonte não declarada), nunca um «sem sucesso» de uma fonte que aquela máquina não tem (achado do revisor do SAC-615).
def alarm_sources_file(rp):
    f = os.path.join(rp, 'ops', 'alarm-sources.txt')
    try:
        with open(f, encoding='utf-8') as fh: return [l.strip() for l in fh if l.strip() and not l.lstrip().startswith('#')], f
    except FileNotFoundError: return [], ''
    except OSError as e: gaps.append(f'fontes de alarme esperadas NÃO LIDAS ({f}): {e}'); return [], ''
_rtop = git('rev-parse', '--show-toplevel')[1].strip() or repo
ALARM_SOURCES, alarm_src_file = alarm_sources_file(_rtop)
ALARM_DEADMAN_H = 26
ALARM_NAME = re.compile(r'^([a-z0-9-]+)\.(json|last-ok)$')
ALARM_ISO = re.compile(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$')
alarm_dir = os.environ.get('BATON_ALARM_DIR') or os.path.join(os.environ.get('XDG_STATE_HOME') or os.path.join(home, '.local/state'), 'onion/alarms')
if os.environ.get('BATON_ALARM_SOURCES') is not None:
    ALARM_SOURCES = [x for x in os.environ['BATON_ALARM_SOURCES'].split(',') if x]
ALARMS = []   # (fonte, classe, detalhe); classe OK não acorda a batida
def alarm_iso_epoch(t): return int(datetime.datetime.strptime(t, '%Y-%m-%dT%H:%M:%SZ').replace(tzinfo=datetime.timezone.utc).timestamp())
alarms_measured = True
if os.path.isdir(alarm_dir) and not os.access(alarm_dir, os.R_OK | os.X_OK):
    alarms_measured = False; gaps.append(f'alarmes locais NÃO MEDIDOS: {alarm_dir} ilegível (não é «nenhum»)')
elif os.path.lexists(alarm_dir) and not os.path.isdir(alarm_dir):
    alarms_measured = False; gaps.append(f'alarmes locais NÃO MEDIDOS: {alarm_dir} não é diretório')
if alarms_measured:
    _seen, _odd = {}, []
    try: _ls = sorted(os.listdir(alarm_dir)) if os.path.isdir(alarm_dir) else []
    except OSError as e: _ls = []; alarms_measured = False; gaps.append(f'alarmes locais NÃO MEDIDOS: {alarm_dir}: {e}')
    for f in _ls:
        if f.startswith('.'): continue   # temporário do contrato (mktemp com ponto)
        m = ALARM_NAME.match(f)
        if m: _seen.setdefault(m.group(1), set()).add(m.group(2))
        elif f.endswith(('.json', '.last-ok')): _odd.append(f)
    for src in ALARM_SOURCES:
        kinds = _seen.get(src, set())
        if 'json' in kinds:
            try:
                _jp = os.path.join(alarm_dir, f'{src}.json')
                if not os.path.isfile(_jp): raise ValueError('não é arquivo regular')   # FIFO ou diretório travariam/derrubariam o open
                with open(_jp, encoding='utf-8') as fh: a = json.load(fh)
                ok = (isinstance(a, dict) and sorted(a) == ['cure', 'rc', 'source', 'stage', 'ts'] and a['source'] == src
                      and type(a['rc']) is int and isinstance(a['ts'], str) and bool(ALARM_ISO.match(a['ts']))
                      and isinstance(a['stage'], str) and isinstance(a['cure'], str))
                if ok: ALARMS.append((src, 'OPEN_FAILURE', f'falha aberta: etapa {one_line(a["stage"])}, rc {a["rc"]}, em {a["ts"]} · cura: {one_line(a["cure"])}'))
                else: ALARMS.append((src, 'UNREADABLE', 'falha aberta: alarme fora do contrato (chaves ou tipos)'))
            except (OSError, ValueError):
                ALARMS.append((src, 'UNREADABLE', 'falha aberta: alarme ilegível'))
            continue
        if 'last-ok' in kinds:
            try:
                _lp = os.path.join(alarm_dir, f'{src}.last-ok')
                if not os.path.isfile(_lp): raise ValueError('não é arquivo regular')
                with open(_lp, encoding='utf-8') as fh: t = fh.read(200).strip()
                if not ALARM_ISO.match(t): raise ValueError(t)
                age_h = (now - alarm_iso_epoch(t)) / 3600
            except (OSError, ValueError):
                ALARMS.append((src, 'UNREADABLE', 'last-ok ilegível')); continue
            if age_h < -5 / 60: ALARMS.append((src, 'FUTURE', f'last-ok no futuro ({t}): relógio ou gravação errada'))
            elif age_h > ALARM_DEADMAN_H: ALARMS.append((src, 'DEADMAN', f'homem-morto: último sucesso há {age_h:.0f} h ({t}), limite {ALARM_DEADMAN_H} h'))
            else: ALARMS.append((src, 'OK', f'último sucesso há {age_h:.1f} h ({t})'))
            continue
        ALARMS.append((src, 'NO_SUCCESS', 'sem sucesso registrado (nem alarme nem last-ok), acusado como homem-morto'
                       + ('' if os.path.isdir(alarm_dir) else f' · a pasta {tilde(alarm_dir)} não existe (nenhuma fonte gravou ainda)')))
    for src in sorted(set(_seen) - set(ALARM_SOURCES)): ALARMS.append((src, 'UNDECLARED', 'fonte não declarada na lista de esperadas (entra por PR)'))
    for f in _odd: ALARMS.append((f, 'UNDECLARED', 'arquivo fora do contrato de nome'))
ALARM_ACT = [x for x in ALARMS if x[1] != 'OK']
def aline(x): return f'ALARME: {x[0]} · {x[1]} · {x[2]}'

# ── fila de dono declarado: nós open com owner: em todo grafo rastreado ─────────────────
_, ls = git('-c', 'core.quotePath=false', 'ls-files', '--', '*.kg.yaml')
owned = {}   # owner → [(grafo, id, impact)]
node_wait = 0; NODE_LABEL = {}
for g in ls.splitlines():
    if not g or 'fixtures' in g.split('/') or 'vendor' in g.split('/'): continue
    p = os.path.join(repo, g)
    try: txt = open(p, encoding='utf-8').read()
    except OSError: continue
    if 'owner:' not in txt: continue
    # CSafeLoader (libyaml) quando existe: mesmo construtor seguro, parser em C (SAC-827, a mesma troca do decide-census)
    try: d = yaml.load(txt, Loader=getattr(yaml, 'CSafeLoader', yaml.SafeLoader)) or {}
    except Exception: warns.append(f'grafo que não parseia (fila dele não lida): {g}'); continue
    for n in (d.get('nodes') or []):
        if isinstance(n, dict) and n.get('status') == 'open' and n.get('owner'):
            # o x_wait vale com ou sem x_due (KG-268): o nó parado por ordem não volta como fila
            if n.get('x_wait'): node_wait += 1; continue
            _due = future_date(n.get('x_due'))
            if _due:
                # o título só conta com data futura: sem data, prosa como «esperando» é descrição, não espera
                if WAIT_TITLE.search(str(n.get('label') or '')): node_wait += 1; continue
                ADV[str(n.get('id'))] = _due
            NODE_LABEL[str(n.get('id'))] = str(n.get('label') or '')
            owned.setdefault(str(n['owner']), []).append((g, str(n.get('id')), n.get('impact') or 0))

# ── rótulo e parada por ordem (estado declarado pelo maestro, lido) ─────────────────────
def read_tsv(name):
    """→ (linhas, caminho, estado): estado 'ok' | 'absent' (não existe: ninguém declarou) | 'unreadable' (existe e não se lê).
    ILEGÍVEL NÃO É AUSENTE (achado do refutador, 2026-11-12): um parked.tsv com chmod 000, ou um diretório no lugar
    dele, virava «ninguém parado» e a sessão parada saía IDLE_WITH_QUEUE — exatamente o que a cláusula 7 proíbe."""
    p = os.path.join(state_dir, name); rows = []
    if not os.path.lexists(p): return None, p, 'absent'
    try:
        for ln in open(p, encoding='utf-8'):
            if ln.strip() and not ln.startswith('#'): rows.append(ln.rstrip('\n').split('\t'))
        return rows, p, 'ok'
    except (OSError, UnicodeDecodeError) as e: return None, p, f'unreadable ({type(e).__name__})'
own_rows, own_p, own_st = read_tsv('owners.tsv')
park_rows, park_p, park_st = read_tsv('parked.tsv')
grant_rows, grant_p, grant_st = read_tsv('grants.tsv')
child_rows, child_p, child_st = read_tsv('children.tsv')
if child_st.startswith('unreadable'):
    gaps.append(f'sessões filhas NÃO LIDAS: {child_p} {child_st} — a posse das filhas e o vencimento das temporárias ficam sem medida')
park_unknown = park_st.startswith('unreadable')
if park_unknown:
    gaps.append(f'parada por ordem NÃO MEDIDA: {park_p} {park_st} — fail-closed: nenhuma sessão alcançável é classificada '
                'ociosa nem recebe oferta (classe PARK_UNMEASURED) até o arquivo voltar a ser legível')
if own_st.startswith('unreadable'):
    gaps.append(f'rótulos declarados NÃO lidos: {own_p} {own_st} — os rótulos caem nos derivados (nome, pasta)')
if grant_st.startswith('unreadable'):
    gaps.append(f'concessões de batuta-de-projeto NÃO LIDAS: {grant_p} {grant_st} — a batuta-de-projeto de cada sessão fica '
                'DESCONHECIDA (não «nenhuma»); o nível 0 segue, mas a concessão não é medida até o arquivo voltar a ser legível')
owners_map = {r[0]: r[1] for r in (own_rows or []) if len(r) >= 2}
def labels_of(s):
    for k in (s['sid'], s['name'], s['cwd']):
        if k and k in owners_map: return [owners_map[k]], 'owners.tsv'
    c = []
    for x in (s['name'], os.path.basename(s['cwd'] or '')):
        if x and x not in c: c.append(x)
        if x.startswith('onion-') and x[6:] not in c: c.append(x[6:])
    if role == 'source' and s['cwd'] and real(s['cwd']) == main_checkout: c.append('core')
    return c, 'derivado (nome, pasta, pasta sem onion-' + (', core=checkout da fonte' if role == 'source' else '') + ')'
def parked_of(s, labels):
    for r in (park_rows or []):
        key = r[0]; why = r[1] if len(r) > 1 else ''; until = (r[2] if len(r) > 2 else '').strip()
        if key not in (s['sid'], s['name'], *labels): continue
        if until in ('', '-'): return True, f'{why} (até nova ordem)', None
        try: ut = parse_since(until)
        except SystemExit: return True, f'{why} (prazo ilegível «{until}»: vale como parada)', None
        if ut > now: return True, f'{why} (até {iso(ut)})', None
        return False, '', f'parada de {key} venceu em {iso(ut)} ({why}): não vale mais'
    return False, '', None
def grant_of(s, labels):
    """A batuta-de-projeto DECLARADA da sessão (grants.tsv, escrita pelo core por delegação do maestro — NUNCA por este
    pulso: o nível 0 LÊ e reporta a concessão, não concede nem despacha). Casa a chave da linha contra o id, o nome, a
    pasta e os rótulos da sessão. → (camada, tem_batuta, por) | None (sessão sem concessão declarada)."""
    for r in (grant_rows or []):
        key = r[0].strip()
        if not key: continue   # linha sem chave não casa ninguém (uma chave vazia casaria a pasta de um cwd com barra final)
        if key not in (s['sid'], s['name'], os.path.basename(s['cwd'] or ''), *labels): continue
        camada = r[1] if len(r) > 1 else '?'
        # fail-closed: a coluna da concessão AUSENTE (linha truncada) não concede — só «sim» escrito concede
        tem = (r[2].strip().lower() if len(r) > 2 else '') in ('sim', 'yes', 'true', '1')
        por = r[3] if len(r) > 3 else '?'
        return (camada, tem, por)
    return None

# PR ↔ sessão: branch do farol, ou a worktree da branch é o cwd da sessão
_, wtl = git('worktree', 'list', '--porcelain')
wt_branch, cur = {}, None
for ln in wtl.splitlines():
    if ln.startswith('worktree '): cur = real(ln[9:])
    elif ln.startswith('branch refs/heads/') and cur: wt_branch[ln[18:]] = cur

# ── «viva» tem UMA regra (2026-11-24): .claude/utils/orchestration/session-liveness.sh, a mesma do ops/session-open.sh (core-only).
# Viva = interativa listada, ou de fundo COM pid vivo (kill -0); pid listado e morto = morta. O `state` do registro não
# decide. Antes daqui o pulso tinha a regra dele e o abridor outra: o mesmo registro de fundo (blocked, sem pid) era
# UNREACHABLE aqui e «viva neste checkout» lá. Regra ilegível com a lista de peers lida = entrada quebrada (rc 2): não
# se classifica sessão às cegas. BATON_LIVENESS troca o caminho (bancada).
liv_tool = os.environ.get('BATON_LIVENESS') or os.path.normpath(os.path.join(here, '..', 'utils', 'orchestration', 'session-liveness.sh'))
proc_root = os.environ.get('BATON_PROC') or '/proc'
def proc_stat(pid):
    """→ (estado, ppid) ou None. O comm entre parênteses pode ter espaço e ')': corta no ÚLTIMO ')'."""
    try: raw = open(os.path.join(proc_root, str(pid), 'stat'), encoding='utf-8', errors='replace').read()
    except OSError: return None
    i = raw.rfind(')'); f = raw[i + 2:].split() if i >= 0 else []
    return (f[0], int(f[1])) if len(f) >= 2 and f[1].isdigit() else None
# DOIS PROCESSOS NO MESMO ID (KG-vps-502): a sessão retomada em dois terminais traz duas entradas. Vence, nesta ordem, a
# viva, a não suspensa (estado T|t perde; não medido fica no meio), a de atividade mais recente (busy, ou o transcript
# na pasta DELA) e a iniciada por último; o resto só desempata pelo conteúdo. A ordem da lista nunca decide.
def peer_susp(x):
    st = proc_stat(x['pid']) if str(x.get('pid') or '').isdigit() else None
    return None if st is None else st[0] in ('T', 't')
def peer_rank(x, live):
    sid = str(x.get('sessionId') or x.get('id') or ''); started = x.get('startedAt') if isinstance(x.get('startedAt'), (int, float)) else 0
    act = now if x.get('status') == 'busy' else 0
    slug = re.sub(r'[^A-Za-z0-9]', '-', str(x.get('cwd') or ''))
    for d in stat_dirs:
        try: act = max(act, int(os.path.getmtime(os.path.join(d, slug, sid + '.jsonl'))))
        except OSError: pass
    return (live, {True: 0, None: 1, False: 2}[peer_susp(x)], act, started, json.dumps(x, sort_keys=True))
LIVE, WIN = {}, {}   # sid → (viva, motivo, id curto) · sid → (posto, entrada que venceu)
if PROCS:
    try:
        _r = subprocess.run(['bash', liv_tool, 'classify', '-'], input=json.dumps(PROCS).encode(), capture_output=True, timeout=30)
        if _r.returncode != 0: raise RuntimeError(f'rc {_r.returncode}: {_r.stderr.decode("utf-8", "replace").strip()[:160]}')
        _ent = [x for x in PROCS if str(x.get('sessionId') or x.get('id') or '')]
        # só o «\n» separa linha: CR (o text=True o traduz) e U+2028 num nome de sessão não quebram a contagem
        _rows = _r.stdout.decode('utf-8', 'replace').split('\n')[:-1]
        if len(_ent) != len(_rows): raise RuntimeError(f'{len(_rows)} veredito(s) para {len(_ent)} entrada(s)')
        for x, ln in zip(_ent, _rows):   # o classify devolve uma linha por entrada, na ordem dela
            f = ln.split('\t')
            if len(f) < 9: continue
            if f[6] == 'live' and str(x.get('pid') or '').isdigit() and f[0] in S: S[f[0]].setdefault('procs', {})[int(x['pid'])] = peer_susp(x)
            rank = peer_rank(x, f[6] == 'live')
            if f[0] in WIN and WIN[f[0]][0] >= rank: continue
            WIN[f[0]] = (rank, x)
            LIVE[f[0]] = (f[6] == 'live', f[8], f[7], f[1], None if f[3] == '-' else f[3], '' if f[4] == '-' else f[4], '' if f[5] == '-' else f[5])
    except Exception as e:
        print(f'baton-pulse: a regra de «viva» não se leu ({liv_tool}: {type(e).__name__}: {e}): não classifico sessão às cegas', file=sys.stderr)
        sys.exit(2)
# o mesmo sessionId em DUAS linhas (o registro de fundo morto e a interativa viva que o retomou no tmux): os campos da
# sessão saem da linha do VEREDITO (a viva, quando há), nunca da última lida, senão a viva herdava o kind do morto.
for _sid, _v in LIVE.items():
    if _sid in S and _v[0]:
        S[_sid]['kind'] = _v[3]
        S[_sid]['pid'] = int(_v[4]) if str(_v[4] or '').isdigit() else _v[4]
        S[_sid]['name'] = _v[5]   # o rótulo (derivado do nome e da pasta) também sai da linha viva
        S[_sid]['cwd'] = real(_v[6]) if _v[6] else ''
        if _sid in WIN:   # o estado também é o da linha que venceu, senão o registro morto cala a viva ou espera por ela (SAC-1685)
            _x = WIN[_sid][1]
            for _k, _f in (('status', 'status'), ('state', 'state'), ('wfor', 'waitingFor')): S[_sid][_k] = str(_x.get(_f) or '')
        if len(S[_sid].get('procs', {})) > 1:
            S[_sid]['host'] = peer_host(_x) or S[_sid]['host']
            if isinstance(_x.get('startedAt'), int): S[_sid]['started'] = _x['startedAt'] // (1000 if _x['startedAt'] > 10**11 else 1)
def peer_dead(s): return in_peers(s) and s['sid'] in LIVE and not LIVE[s['sid']][0]

claimed_owner = set(); claimed_pr = set()
def l_ok_labels(labels): return bool(labels) and backlog_ok
for s in S.values():
    labels, lab_src = labels_of(s); s['labels'], s['lab_src'] = labels, lab_src
    s['grant'] = grant_of(s, labels)
    q = []
    for l in labels:
        if l == 'maestro': continue
        for (g, nid, imp) in owned.get(l, []):
            q.append(f'nó {nid} ({os.path.basename(g)}, owner {l})' + (f' · adiantável, prevista {ADV[nid]}' if nid in ADV else '')); claimed_owner.add(l)
            if nid in ADV: s.setdefault('adv_nodes', []).append(nid)
    for a in asks:
        if a['sid'] == s['sid'] and a['live']: q.append(f'pergunta reservada {a["key"]}')
    for pr in prs:
        if (s['branch'] and pr['branch'] == s['branch'] and s['branch'] not in ('main', 'master', 'develop')) or \
           (pr['branch'] in wt_branch and s['cwd'] and wt_branch[pr['branch']] == s['cwd'] and s['cwd'] != main_checkout):
            q.append(f'{pr["ref"]} (CI {pr["ci"]})'); claimed_pr.add(pr['ref'])
    s['queue'] = q
    s['backlog'] = [c for l in labels for c in BACKLOG.get(str(l).lower(), [])] if l_ok_labels(labels) else []
    pk, why, warn = parked_of(s, labels)
    if warn: warns.append(warn)
    dead = peer_dead(s)
    idle_for = None if s['act'] is None else now - s['act']
    s['idle_for'] = idle_for
    if pk: cls, note = 'PARKED', why
    elif park_unknown and not dead and not (not in_peers(s) and s['beacon'] in ('orphan', 'stale')):
        cls, note = 'PARK_UNMEASURED', f'estado de parada não medido ({park_st}): sem oferta'
    elif dead: cls, note = 'UNREACHABLE', LIVE[s['sid']][1]
    elif not in_peers(s) and s['beacon'] in ('orphan', 'stale'): cls, note = 'UNREACHABLE', f'farol {s["beacon"]}'
    elif not in_peers(s) and peers_ok: cls, note = 'UNREACHABLE', f'farol {s["beacon"]}, mas fora da lista de peers do harness (que foi lida)'
    elif s['status'] == 'busy': cls, note = 'ACTIVE', 'harness: busy'
    elif idle_for is not None and idle_for < idle_s: cls, note = 'ACTIVE', f'atividade há {mins(idle_for)}min ({s["act_src"]})'
    else:
        cls = 'IDLE_WITH_QUEUE' if q else ('IDLE_WITH_BACKLOG' if s['backlog'] else 'IDLE_NO_QUEUE')
        note = (f'sem atividade há {mins(idle_for)}min ({s["act_src"]})' if idle_for is not None else 'ociosa pelo harness; duração NÃO medida')
    if len(s.get('procs', {})) > 1:
        _st = {True: 'suspenso', False: 'não suspenso', None: 'estado não medido'}
        note += (f' · {len(s["procs"])} processos neste id: vale o pid {s["pid"]} ({_st[s["procs"].get(s["pid"])]}); fora: '
                 + ', '.join(f'{p} ({_st[v]})' for p, v in sorted(s['procs'].items()) if p != s['pid']))
    s['cls'], s['note'] = cls, note

# ── SESSÃO PRESA À ESPERA DO MAESTRO (SAC-1685): o harness diz `waiting` (ou `blocked`), mas não desde quando; e a
# mensagem que chega durante a espera renova o transcript e a faz sair ACTIVE (medido em 2026-12-27: a fábrica ficou 6 h
# assim e o --quiet calou). Vale a hora da 1ª batida que a viu, gravada em <estado>/waiting-since.json: é um PISO («há pelo
# menos»). Guarda-se [1ª vez, última vez vista]. A hora sai quando a sessão foi VISTA sem esperar, ou depois de WAIT_KEEP_S
# sem ninguém a ver: a ausência numa batida nunca a apaga, porque a lista pode ter falhado ou ser a de outra pasta de config
# (o estado é um só para todas). A PARADA por ordem não sai na lista, mas a hora dela corre. TETOS: em menos de WAIT_KEEP_S,
# duas esperas seguidas sem batida no meio contam como uma, e também a da sessão que saiu e voltou esperando; o aviso pede
# batidas a menos de WAIT_KEEP_S uma da outra (o relógio bate de 10 em 10 min), senão a conta recomeça em cada uma; com o
# relógio que voltou até 1 h, a hora gravada fica e o aviso cala até o relógio passar dela; mais que isso, a conta recomeça na
# hora atrasada, e o tempo dito passa do real até a resposta. Duas batidas ao mesmo tempo: a última gravação vence.
WAIT_ALERT_S = 600; WAIT_KEEP_S = 7200
_wait_p = os.path.join(state_dir, 'waiting-since.json')
try:
    with open(_wait_p, encoding='utf-8') as fh: _wraw = json.load(fh)
    if not isinstance(_wraw, dict): raise ValueError('não é objeto')
    _wold = {k: v for k, v in _wraw.items() if isinstance(v, list) and len(v) == 2 and all(type(t) is int and 0 < t <= now + 3600 for t in v) and now - v[1] < WAIT_KEEP_S}
except FileNotFoundError: _wraw = _wold = {}
except (OSError, ValueError, RecursionError) as e: _wraw = None; _wold = {}; gaps.append(f'espera pelo maestro: {tilde(_wait_p)} ilegível ({one_line(e)}); a conta recomeça nesta batida')
_seen_now = [s for s in S.values() if in_peers(s) and s['cls'] != 'UNREACHABLE']
_wait_all = [(s, _wold.get(s['sid'], [now])[0]) for s in _seen_now if s['status'] == 'waiting' or s['state'] == 'blocked']
WAITING = sorted((x for x in _wait_all if x[0]['cls'] != 'PARKED'), key=lambda x: (x[1], x[0]['sid']))
_sids_now = {s['sid'] for s in _seen_now}
_wnew = {k: v for k, v in _wold.items() if k not in _sids_now}
_wnew.update({s['sid']: [t, now] for s, t in _wait_all})
if _wnew != _wraw:
    _t = f'{_wait_p}.tmp.{os.getpid()}'
    try:
        os.makedirs(state_dir, exist_ok=True)
        _fd = os.open(_t, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600); os.fchmod(_fd, 0o600)
        with os.fdopen(_fd, 'w', encoding='utf-8') as fh: json.dump(_wnew, fh)
        os.replace(_t, _wait_p)
    except OSError as e:
        gaps.append(f'espera pelo maestro NÃO gravada ({tilde(_wait_p)}: {e.strerror}): o tempo dito é só o desta batida')
        try: os.unlink(_t)
        except OSError: pass
# no --tsv vai na linha `session`, com o texto EXATO que o adapter_baton_pulse.py sabe tirar, e sem kind novo: a cena 3D já
# no ar recusa o retrato com kind que não conhece. O tempo de espera fica só na linha do topo.
for _s, _ in WAITING: _s['note'] += ' · espera o maestro'
WAIT_ACT = [x for x in WAITING if now - x[1] >= WAIT_ALERT_S and x[0]['sid'] != self_sid]   # quem roda a batida não está presa
def wline(x):
    s, t = x; d = mins(now - t); nm = re.sub(r'[\x00-\x1f\x7f]', '', one_line(s['name'])) or '—'
    # «dialog open» pode ser um menu que a própria pessoa abriu (o mesmo juízo do scene_calls.py)
    how = 'com um diálogo aberto (pode ser um menu dele)' if s['wfor'] == 'dialog open' else 'presa à espera de uma resposta dele'
    return (f'ESPERA O MAESTRO: {nm}·{s["sid"][:8]} · {how} há pelo menos {d // 60} h {d % 60:02d} min'
            ' · até ele responder NELA, a sessão não lê mensagem nenhuma')

# farol STALE sem peer é rastro velho (fora do TTL do farol), não sessão: sai da tabela e da contagem, e vira uma linha
stale_traces = sorted(s['sid'] for s in S.values() if not in_peers(s) and s['beacon'] == 'stale' and s['cls'] == 'UNREACHABLE')
for sid in stale_traces: del S[sid]
# ── subagentes das sessões vivas: o SINTOMA do agente parado num tool_use sem resultado (SAC-421) ──
# Medido em 2026-11-12: o transcript do subagente mora em <projects>/<projeto>/<sessionId>/subagents/agent-<id>.jsonl
# (com <id>.meta.json ao lado: agentType, description); o <id>.output em /tmp/claude-<uid>/<projeto>/<sessão>/tasks/ é
# symlink para ele, então não é segunda fonte. Lê-se o conteúdo SÓ do subagente (as entradas user/assistant), nunca o da sessão.
# redação por LISTA (limite declarado): o que não está aqui passa. Cobre chave de API, Bearer, x-api-key, var=valor de
# nome com token/secret/password/_key, --password <x>, -p<x> (mysql) e -u <u>:<x> (curl).
SECRET_RE = re.compile(r'(sk-[A-Za-z0-9_\-]{6,}|gh[pousr]_[A-Za-z0-9]{6,}|github_pat_[A-Za-z0-9_]{6,}|(?i:bearer)\s+[^\s"\']+'
                       r'|(?i:x-api-key):\s*[^\s"\']+|(?i:[a-z0-9_]*(?:token|secret|passw(?:or)?d|api_?key|_key)[a-z0-9_]*)=[^\s&"\']+'
                       r'|--password[=\s]+[^\s"\']+|(?<=\s)-p[^\s\-"\']{3,}|(?<=\s)-u\s+[^\s:"\']+:[^\s"\']+)')
def redact(s):
    """Antes de exibir: segredo vira [REDACTED] e a home de qualquer usuário vira ~ (a saída é colada em chat e PR)."""
    s = SECRET_RE.sub('[REDACTED]', s)
    return re.sub(r'/home/[^/\s"\']+|/root(?=/|\b)', '~', s)
def agent_cmd(tu):
    inp = tu.get('input') if isinstance(tu.get('input'), dict) else {}
    arg = inp.get('command') or inp.get('file_path') or inp.get('pattern') or inp.get('url') or inp.get('prompt') or \
          next((v for v in inp.values() if isinstance(v, str)), '')
    return redact(re.sub(r'\s+', ' ', f'{tu.get("name") or "?"}: {arg}').strip())[:120]
def md_code(s):
    """Crase no comando quebra o `…` do markdown: a cerca cresce (CommonMark) em vez de escapar com barra."""
    if not s: return ''
    f = '`' * (max((len(m) for m in re.findall(r'`+', s)), default=0) + 1)
    return f'{f} {s} {f}' if len(f) > 1 else f'`{s}`'
# ferramentas cujo resultado ENCERRA o agente: o subagente entrega por SubagentHandback; o agente da ferramenta Workflow
# entrega por StructuredOutput (medido em 2026-11-12: 4744 dos 4851 transcripts de workflow da máquina terminam assim)
FINAL_TOOLS = ('SubagentHandback', 'StructuredOutput')
def _agent_parse(path):
    """O que do transcript depende SÓ do arquivo (o parse inteiro, a parte cara): a classe, que depende de «agora», sai
    de agent_state. → dict serializável em JSON, ou {'err': nota} (SAC-855: o parse cabe no cache entre batidas)."""
    pend, last, n, handback, last_res, last_ts = {}, None, 0, '', '', None
    try:
        with open(path, encoding='utf-8') as fh:
            for ln in fh:
                if not ln.strip(): continue
                try: d = json.loads(ln)
                except ValueError: continue   # linha cortada (escrita em curso): não decide a classe
                if not isinstance(d, dict) or d.get('type') not in ('user', 'assistant'): continue
                msg = d.get('message') or {}; c = msg.get('content'); n += 1; last = d; last_ts = d.get('timestamp') or last_ts
                blocks = c if isinstance(c, list) else [{'type': 'text', 'text': c}]
                if d['type'] == 'assistant':
                    mid = msg.get('id')
                    for b in blocks:
                        if isinstance(b, dict) and b.get('type') == 'tool_use' and b.get('id'): pend[b['id']] = (mid, b)
                    handback = ''   # nova mensagem do assistente depois da entrega: o fim deixou de ser o fim
                else:
                    for b in blocks:
                        if not (isinstance(b, dict) and b.get('type') == 'tool_result'): continue
                        hit = pend.pop(b.get('tool_use_id'), None)
                        rc = b.get('content'); last_res = rc if isinstance(rc, str) else json.dumps(rc, ensure_ascii=False)
                        # entrega com is_error não é fim: o agente tenta de novo (65 casos reais, refutador 2026-11-12)
                        if hit and hit[1].get('name') in FINAL_TOOLS and not b.get('is_error'): handback = hit[1]['name']
        mtime = int(os.path.getmtime(path))
    except (OSError, UnicodeDecodeError) as e:
        return {'err': f'transcript ilegível ({type(e).__name__}): NÃO medido'}
    if not n: return {'err': 'transcript sem entrada user/assistant legível: NÃO medido'}
    pl = [b for _, b in pend.values()]
    # o 1º da leva é o que segura os outros
    cmd = (agent_cmd(pl[0]) + (f' (+{len(pl) - 1} pendente(s))' if len(pl) > 1 else '')) if pl else ''
    c = (last.get('message') or {}).get('content')
    blocks = c if isinstance(c, list) else [{'type': 'text', 'text': c}]
    txt = ' '.join(str(b.get('text') or '') for b in blocks if isinstance(b, dict) and b.get('type') == 'text')
    return {'pend': bool(pl), 'cmd': cmd, 'handback': handback, 'last_ts': last_ts, 'mtime': mtime, 'last_type': last['type'],
            'txt_final': bool(txt.strip()) and (last.get('message') or {}).get('stop_reason') != 'tool_use',
            'interrupted': txt.startswith('[Request interrupted'), 'k137': 'Exit code 137' in last_res}

# CACHE DO PARSE ENTRE BATIDAS (SAC-855): medido em 06/12, o parse integral de 2.979 transcripts custava 64 s de 196 s
# por batida, e quase todos são de agente que já terminou (o arquivo não muda). A chave é (st_size, st_mtime_ns): o
# transcript só cresce por append, que muda os dois. O cache leva o sha do próprio medidor (BATON_SELF_SHA): mudou o
# código do parse, o cache inteiro se descarta (sem o sha, não há cache). Fica só o que a batida viu; BATON_AGENT_CACHE=0 desliga.
agent_cache_ver = os.environ.get('BATON_SELF_SHA') or ''
AGENT_CACHE_ON = os.environ.get('BATON_AGENT_CACHE', '1') != '0' and bool(agent_cache_ver)
agent_cache_path = os.path.join(state_dir, 'agent-parse-cache.json')
AGENT_CACHE, AGENT_CACHE_SEEN, agent_cache_hits, agent_cache_calls = {}, {}, 0, 0
# a entrada só vale com TODAS as chaves que o agent_state lê, cada uma do tipo dela: cache truncado ou adulterado relê,
# nunca derruba o pulso (refutador isolado: a chave presente com tipo errado quebrava em md_code e no now - mtime)
AGENT_P_TYPES = {'pend': bool, 'cmd': str, 'handback': str, 'last_ts': (str, type(None)), 'mtime': (int, float),
                 'last_type': str, 'txt_final': bool, 'interrupted': bool, 'k137': bool}
def agent_p_ok(p): return isinstance(p, dict) and (isinstance(p.get('err'), str) or all(k in p and isinstance(p[k], t) for k, t in AGENT_P_TYPES.items()))
if AGENT_CACHE_ON:
    try:
        with open(agent_cache_path, encoding='utf-8') as _fh: _c = json.load(_fh)
        if isinstance(_c, dict) and _c.get('v') == agent_cache_ver and isinstance(_c.get('e'), dict): AGENT_CACHE = _c['e']
    except (OSError, ValueError): AGENT_CACHE = {}
def agent_parse_cached(path):
    global agent_cache_hits, agent_cache_calls
    agent_cache_calls += 1
    try: st = os.stat(path); key = [st.st_size, st.st_mtime_ns]
    except OSError: return _agent_parse(path)   # sumiu: o parse diz «ilegível», sem cache
    hit = AGENT_CACHE.get(path) if AGENT_CACHE_ON else None
    if isinstance(hit, dict) and hit.get('key') == key and agent_p_ok(hit.get('p')):
        agent_cache_hits += 1; AGENT_CACHE_SEEN[path] = hit; return hit['p']
    p = _agent_parse(path)
    if AGENT_CACHE_ON: AGENT_CACHE_SEEN[path] = {'key': key, 'p': p}
    return p
def agent_cache_save():
    if not AGENT_CACHE_ON: return
    tmp = f'{agent_cache_path}.tmp.{os.getpid()}'
    try:
        os.makedirs(state_dir, exist_ok=True)
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600); os.fchmod(fd, 0o600)
        with os.fdopen(fd, 'w', encoding='utf-8') as fh: json.dump({'v': agent_cache_ver, 'e': AGENT_CACHE_SEEN}, fh, ensure_ascii=False)
        os.replace(tmp, agent_cache_path)
    except OSError:
        try: os.unlink(tmp)
        except OSError: pass

def agent_state(path):
    """→ (classe, nota, comando pendente). Classe pelo FIM do transcript, nunca pela prosa.
    Pendente = tool_use cujo id não teve tool_result. Só o tool_result do MESMO id fecha, nunca uma linha user de texto:
    a cutucada do líder («The coordinator sent a message while you were working») chega no meio da ferramenta e não a
    resolve (achado do refutador, 2026-11-12). Nada ABANDONA uma pendência: depois da cutucada o harness roda dois fluxos
    do assistente ao mesmo tempo, e em 12 de 14 «abandonos» medidos o resultado chegou depois (re-revisão, 2026-11-12).
    Pendência aberta nunca é DONE, nem com texto final; o abandono legítimo fica STALLED, falha ruidosa."""
    p = agent_parse_cached(path)
    if 'err' in p: return 'AGENT_UNMEASURED', p['err'], ''
    # a idade é a da última entrada user/assistant (o carimbo dela), não o mtime: a linha `attachment` que o harness grava
    # depois do fim não é atividade (medido: 66 agentes de Workflow terminam em StructuredOutput + attachment). Sem carimbo, mtime.
    age = None
    if p['last_ts']:
        try: age = now - int(datetime.datetime.fromisoformat(str(p['last_ts']).replace('Z', '+00:00')).timestamp())
        except ValueError: age = None
    if age is None or age < 0: age = now - p['mtime']   # carimbo no futuro não é idade: cai no mtime
    if p['pend']:
        if age > stall_s: return 'AGENT_STALLED', f'tool_use sem tool_result há {mins(age)}min', p['cmd']
        return 'AGENT_RUNNING', f'tool_use em curso há {mins(age)}min', p['cmd']
    if p['handback']: return 'AGENT_DONE', f'relatório entregue ({p["handback"]}) há {mins(age)}min', ''
    # o bloco de texto do meio de um turno tem stop_reason tool_use (blocos gravados um por linha): não é o fim
    if p['last_type'] == 'assistant' and p['txt_final']: return 'AGENT_DONE', f'texto final do assistente há {mins(age)}min', ''
    if p['last_type'] == 'user' and p['interrupted']: return 'AGENT_DONE', f'interrompido pelo humano há {mins(age)}min', ''
    if age > stall_s:   # sem pendência, sem fim e sem escrita: não é «rodando» (achado do refutador: RUNNING eterno)
        k137 = ' · último tool_result: Exit code 137 (processo morto)' if p['k137'] else ''
        return 'AGENT_SILENT', f'sem pendência, sem texto final e sem escrita há {mins(age)}min{k137}', ''
    return 'AGENT_RUNNING', f'última escrita há {mins(age)}min, sem tool_use pendente', ''
AG = []   # subagentes das sessões vivas (não UNREACHABLE) e desta sessão
agents_measured = proj_ok and os.access(proj_dir, os.R_OK | os.X_OK)
live_sids = [s['sid'] for s in S.values() if s['cls'] != 'UNREACHABLE']
if self_sid and self_sid not in live_sids: live_sids.append(self_sid)
if agents_measured:
    for sid in live_sids:
        base = os.path.join(glob.escape(proj_dir), '*', glob.escape(sid), 'subagents')
        # os agentes da ferramenta Workflow moram um nível abaixo: subagents/workflows/<run>/agent-<id>.jsonl
        for f in sorted(glob.glob(os.path.join(base, 'agent-*.jsonl')) + glob.glob(os.path.join(base, 'workflows', '*', 'agent-*.jsonl'))):
            aid = os.path.basename(f)[len('agent-'):-len('.jsonl')]; desc = ''
            if os.path.basename(os.path.dirname(os.path.dirname(f))) == 'workflows': aid = os.path.basename(os.path.dirname(f)) + '/' + aid
            try: desc = str(json.load(open(f[:-len('.jsonl')] + '.meta.json', encoding='utf-8')).get('description') or '')
            except (OSError, ValueError, AttributeError): pass
            cls_a, note_a, cmd_a = agent_state(f); _age = re.search(r'sem escrita há ([0-9]+)min', note_a)
            AG.append({'sid': sid, 'aid': aid, 'cls': cls_a, 'note': note_a, 'cmd': cmd_a, 'desc': redact(desc),
                       'old': cls_a == 'AGENT_SILENT' and bool(_age) and int(_age.group(1)) > 1440,
                       'rel': f[f.rindex('/subagents/') + 1:]})
    agent_cache_save()
else: gaps.append(f'subagentes NÃO MEDIDOS: {proj_dir} ' + ('ilegível' if proj_ok else 'ausente') + ' (não é «nenhum parado»)')
AORD = {c: i for i, c in enumerate(('AGENT_STALLED', 'AGENT_UNMEASURED', 'AGENT_SILENT', 'AGENT_RUNNING', 'AGENT_DONE'))}
AG.sort(key=lambda a: (AORD[a['cls']], a['sid'], a['aid']))
acnt = {c: sum(1 for a in AG if a['cls'] == c) for c in AORD}
AG_ALERT = ('AGENT_STALLED', 'AGENT_SILENT', 'AGENT_UNMEASURED')   # só estes entram no sha: RUNNING e DONE mudam toda batida

# ── peças: a sessão dona de cada peça estratégica (D_BACKBONE_OWNER_1112, cláusula 8 da doutrina) ──────────
# A peça é o membro com `piece: true` no members.yaml (o `kind:` segue sendo a NATUREZA, validada por enum). O dono se
# resolve em ORDEM FIXA, parando na 1ª que responde (a forma do Spotify Portal AI Explorer): (1) `owner_session` do
# members.yaml; (2) owners.tsv, a linha cujo rótulo é o id da peça (a chave é o NOME da sessão); (3) a sessão do core,
# último recurso. Casa pelo NOME da sessão, nunca pelo ref/sessionId: a retomada troca o ref e mantém o nome.
# Peça sem dono é AVISO, nunca bloqueio, e cada aviso traz o card de arranque como TEXTO: o pulso nunca abre sessão.
def card_of(lp, name):
    import shlex
    where = re.sub(r'^/home/[^/]+|^/root(?=/|$)', '~', lp) if isinstance(lp, str) and lp.startswith('/') else '<local_path>'
    return f'cd {where} && claude --name {shlex.quote(name)}'
PIECES = []; pieces_src = ''
try:
    _members = (yaml.safe_load(open(os.path.join(repo, 'docs/evolution/federation/members.yaml'), encoding='utf-8')) or {}).get('members') or []
    pieces_src = 'members.yaml'
except OSError: _members, pieces_src = [], 'sem members.yaml neste papel'
except Exception as e:
    _members, pieces_src = [], 'NÃO MEDIDAS'; gaps.append(f'peças NÃO MEDIDAS: members.yaml ilegível ({e})')
_live = [s for s in S.values() if s['cls'] != 'UNREACHABLE']
# O 1º degrau é o LEITOR ÚNICO de posse (D_SESSION_ONE_OWNERSHIP_REGISTRY_BY_NAME_1120, 2026-11-20):
# .claude/utils/orchestration/ownership.sh, o mesmo que o ops/session-open.sh (core-only) lê, sobre o members.yaml deste papel (e a
# lista privada de sessões donas). O pulso não relê a owner_session por conta própria: leitor ausente ou falho deixa o
# 1º degrau NÃO MEDIDO (a peça sai PIECE_UNMEASURED), nunca cai calado no owners.tsv ou no core.
own_reader = os.environ.get('BATON_OWNERSHIP') or os.path.normpath(os.path.join(here, '..', 'utils', 'orchestration', 'ownership.sh'))
own_map, own_err = None, ''
own_dirs = set()   # a pasta de cada sessão dona (o 3º campo do `ownership.sh list`)
if _members:
    try:
        _r = subprocess.run(['bash', own_reader, 'list', '--members', os.path.join(repo, 'docs/evolution/federation/members.yaml')],
                            capture_output=True, text=True, timeout=30)
        if _r.returncode != 0: raise RuntimeError(f'rc {_r.returncode}: {_r.stderr.strip()[:160]}')
        own_map = {}
        for ln in _r.stdout.splitlines():
            f = ln.split('\t')
            if len(f) >= 4 and f[0]:
                own_map[f[0]] = (f[1], 'lista privada' if f[3] == 'privada' else f[3])
                if f[1] not in ('', '-') and f[2].startswith('/'): own_dirs.add(real(f[2]))
    except Exception as e:
        own_err = f'{type(e).__name__}: {e}'
        gaps.append(f'leitor de posse NÃO lido ({own_reader}: {own_err}): o dono pela owner_session fica NÃO MEDIDO')
for m in _members:
    if not isinstance(m, dict) or m.get('piece') is not True: continue
    pc = {'id': str(m.get('id')), 'lp': m.get('local_path'), 'sponsor': str(m.get('sponsor') or '')}
    lp_r = real(pc['lp']) if isinstance(pc['lp'], str) and pc['lp'].startswith('/') else ''
    hit = next((r[0] for r in (own_rows or []) if len(r) >= 2 and r[1] == pc['id']), None)
    if own_map is None:
        pc['owner'], pc['osrc'] = '?', 'leitor de posse falhou'
    elif pc['id'] in own_map: pc['owner'], pc['osrc'] = own_map[pc['id']]
    elif hit: pc['owner'], pc['osrc'] = hit, 'owners.tsv'
    else: pc['owner'], pc['osrc'] = 'core', 'core (último recurso)'
    if pc['osrc'].startswith('core'):   # o core se reconhece pelo checkout da fonte, como no rótulo derivado
        match = [s for s in _live if 'core' in s['labels']]
    else: match = [s for s in _live if s['name'] == pc['owner']]
    in_repo = [s for s in _live if lp_r and s['cwd'] and (real(s['cwd']) == lp_r or real(s['cwd']).startswith(lp_r + '/'))]
    pc['card'] = ''
    if not peers_ok:
        pc['cls'], pc['note'] = 'PIECE_UNMEASURED', 'sem a lista de peers não há nome de sessão a casar: NÃO medido, nunca «sem dono»'
    elif own_map is None:   # o 1º degrau não se leu: cair no owners.tsv ou no core seria palpite
        pc['cls'], pc['note'] = 'PIECE_UNMEASURED', f'o leitor de posse falhou ({own_err[:120]}): o 1º degrau NÃO medido, nunca «sem dono»'
    elif pc['osrc'].startswith('core') and own_st.startswith('unreadable'):   # o 2º degrau não se leu: cair no core seria palpite
        pc['cls'], pc['note'] = 'PIECE_UNMEASURED', f'sem owner_session e o owners.tsv {own_st}: a ordem parou no 2º degrau, NÃO medido'
    elif match:
        pc['cls'], pc['note'] = 'PIECE_OWNED', 'dono vivo: ' + ', '.join(f'{s["name"] or "core"} ({s["cls"]})' for s in match)
    elif in_repo:
        pc['cls'] = 'PIECE_OWNER_NAME_MISMATCH'
        pc['note'] = 'há sessão viva no repo da peça com outro nome: ' + ', '.join(f'«{s["name"] or "sem nome"}» ({s["cls"]})' for s in in_repo) + \
                     f'; o dono declarado é «{pc["owner"]}» (retomada troca ref e nome: não é dono ausente)'
        pc['card'] = f'na sessão viva, /rename {pc["owner"]}; ou abra: {card_of(pc["lp"], pc["owner"])}'
    else:
        pc['cls'], pc['note'] = 'PIECE_UNOWNED', f'nenhuma sessão viva com o nome «{pc["owner"]}»'
        pc['card'] = card_of(pc['lp'], pc['owner'] if not pc['osrc'].startswith('core') else pc['id'])
    if pc['osrc'].startswith('core') and pc['cls'] != 'PIECE_UNMEASURED': warns.append(f'peça {pc["id"]} sem owner_session nem linha no owners.tsv: o dono caiu no core (último recurso)')
    PIECES.append(pc)
PORD = {c: i for i, c in enumerate(('PIECE_UNOWNED', 'PIECE_OWNER_NAME_MISMATCH', 'PIECE_UNMEASURED', 'PIECE_OWNED'))}
PIECES.sort(key=lambda p: (PORD[p['cls']], p['id']))
PIECE_ALERT = ('PIECE_UNOWNED', 'PIECE_OWNER_NAME_MISMATCH', 'PIECE_UNMEASURED')
pc_line = ('peças: ' + ' · '.join(f'{c} {sum(1 for p in PIECES if p["cls"] == c)}' for c in PORD)) if PIECES else f'peças: nenhuma declarada ({pieces_src})'

# ── higiene das sessões (D_SESSION_HYGIENE_TMUX_WORKTREE_1114, cláusula 9 da doutrina) ──────────────────
# Por PROCESSO dos peers (o mesmo sessionId aparece em dois pids quando a sessão foi retomada em dois terminais: S funde
# por sid, aqui não). Só processo interativo e vivo. Aviso, nunca bloqueio. Lê de <proc> (BATON_PROC, padrão /proc):
#   stat    o estado (3º campo DEPOIS do último ')': o comm pode ter espaço e parêntese, «tmux: server» quebra o awk) e o ppid;
#   comm    o nome, para subir a árvore e para conferir que o pid é `claude` ANTES de abrir o environ;
#   environ SÓ do processo claude, e dele SÓ a chave TMUX (presença; o valor e o resto nunca saem: pode haver segredo).
#   SESSION_STOPPED       estado T|t: a sessão suspensa (Ctrl+Z, SIGSTOP) é invisível ao harness, que a lista como idle.
#   SESSION_NOT_IN_TMUX   sem TMUX no environ e sem ancestral tmux: fora do tmux não há como reanexar nem sobreviver a
#                         reboot ou ao fim do processo do terminal (ssh puro cai com a conexão; mosh sobrevive à queda de rede, não a isto).
#   SESSION_SAME_CHECKOUT duas interativas vivas no mesmo checkout git (topo git do cwd, não a worktree): a 2ª vai de --worktree.
#                         SÓ dentro de repo git: fora dele o remédio --worktree não existe, então não se classifica. O rev-parse por
#                         cwd tem teto curto (BATON_TOPLEVEL_TIMEOUT_S, padrão 5s); estouro vira HYGIENE_UNMEASURED, nunca «mesmo checkout» por palpite.
#   SESSION_CAP           SESSÕES interativas distintas (dedupe por sid) acima de --max-interactive (padrão SESSION_CAP_DEFAULT, da decisão SESSION_CAP_DECISION).
#   Ilegível nunca é limpo: estado ou árvore que não se leem saem como lacuna nomeada (HYGIENE_UNMEASURED), não «em tmux».
try: toplevel_timeout = float(os.environ.get('BATON_TOPLEVEL_TIMEOUT_S') or 5)
except ValueError: toplevel_timeout = 5.0
def proc_comm(pid):
    try: return open(os.path.join(proc_root, str(pid), 'comm'), encoding='utf-8', errors='replace').read().strip()
    except OSError: return None
def has_tmux_key(pid):
    """True|False|None (não lido). SÓ a chave: o valor e as outras variáveis nunca entram em memória além do split."""
    try: raw = open(os.path.join(proc_root, str(pid), 'environ'), 'rb').read()
    except OSError: return None
    return any(e.startswith(b'TMUX=') for e in raw.split(b'\0'))
def tmux_name(x): return re.sub(r'[^A-Za-z0-9_-]+', '-', x or 'sessao').strip('-') or 'sessao'
home_dir = real(os.environ.get('HOME') or os.path.expanduser('~'))
def opener_name(cwd):
    """O abridor ops/session-open.sh (core-only) resolve ~/<nome> e EXIGE repo: a cura por ele só vale quando o cwd é a
    RAIZ de um repo em ~/<basename> — então o nome a imprimir é esse basename, nunca o `name` do harness (que pode ser
    vazio → «sessao» rc 2) nem o de uma worktree (cujo cwd não fica em ~/<nome>, abriria o checkout principal). Fora
    disso → None, e o pulso imprime só a forma `tmux new -s`. Retorna o basename do repo, ou None."""
    if not cwd or os.path.dirname(cwd) != home_dir: return None
    rc_t, top = git('rev-parse', '--show-toplevel', cwd=cwd, timeout=toplevel_timeout)
    return os.path.basename(cwd) if rc_t == 0 and top and real(top) == cwd else None
HY, hy_gaps = [], []
inter = []
for x in PROCS:
    pid = x.get('pid')
    # vivo = existe <proc>/<pid>/stat (a mesma fonte que se lê a seguir; com o /proc real é o kill -0 sem sinal)
    if x.get('kind') != 'interactive' or not str(pid or '').isdigit() or not os.path.exists(os.path.join(proc_root, str(pid), 'stat')): continue
    inter.append({'pid': int(pid), 'sid': str(x.get('sessionId') or ''), 'name': str(x.get('name') or ''), 'cwd': real(str(x.get('cwd') or ''))})
if peers_ok:
    for p in inter:
        tag = f'{p["name"] or p["sid"][:8]} (pid {p["pid"]})'
        st = proc_stat(p['pid'])
        if st is None: hy_gaps.append(f'{tag}: {proc_root}/{p["pid"]}/stat ilegível, estado e árvore NÃO medidos'); continue
        if st[0] in ('T', 't'):
            HY.append(('SESSION_STOPPED', p, f'{tag} está suspensa (estado {st[0]}): o harness a lista, mas ela não anda',
                       f'kill -CONT {p["pid"]}  (ou `fg` no shell que a suspendeu)'))
        comm = proc_comm(p['pid'])
        key = has_tmux_key(p['pid']) if comm == 'claude' else None   # environ só de processo claude conferido
        chain, q, seen_tmux, broken = [], st[1], False, False
        for _ in range(32):
            if q in (0, 1): break
            c = proc_comm(q); nx = proc_stat(q)
            if c is None or nx is None: broken = True; break
            chain.append(c)
            if c.startswith('tmux'): seen_tmux = True; break
            q = nx[1]
        if key or seen_tmux: continue
        if key is None and broken:
            hy_gaps.append(f'{tag}: sem chave TMUX legível e árvore cortada em {"→".join(chain) or "?"}: tmux NÃO medido'); continue
        _repo = opener_name(p['cwd'])
        _tmux_form = f'tmux new -s {tmux_name(p["name"])} -c {tilde(p["cwd"])} \'claude --resume {p["sid"]}\''
        if _repo:
            _cura = f'na sessão, /exit; depois: bash ops/session-open.sh {_repo} --resume {p["sid"]} (ou, sem o abridor: {_tmux_form})'  # (core-only): cita ops/session-open.sh (REGRA 100); só quando o cwd é raiz de repo em ~/<nome>, com a forma tmux como alternativa
        else:
            _cura = f'na sessão, /exit; depois: {_tmux_form}'
        HY.append(('SESSION_NOT_IN_TMUX', p, f'{tag} roda fora do tmux (sem TMUX no ambiente; árvore {"→".join(chain) or "—"}): sem reanexar e sem sobreviver a reboot ou ao fim do processo do terminal (ssh puro cai com a conexão; mosh não)',
                   _cura))
    tops = {}
    for p in inter:
        git_top = None
        if p['cwd'] and os.path.isdir(p['cwd']):
            rc_t, top = git('rev-parse', '--show-toplevel', cwd=p['cwd'], timeout=toplevel_timeout)
            if rc_t is None:   # o rev-parse pendurou (cwd em mount travado): LACUNA nomeada, nunca «mesmo checkout» por palpite
                hy_gaps.append(f'{p["name"] or p["sid"][:8]} (pid {p["pid"]}): git rev-parse --show-toplevel em {tilde(p["cwd"])} '
                               f'pendurou (>{toplevel_timeout:g}s, mount travado?): checkout NÃO medido'); continue
            if rc_t == 0 and top: git_top = real(top)
        if git_top is None: continue   # fora de repo git (ou sem cwd): o remédio --worktree não se aplica, não é «mesmo checkout»
        tops.setdefault(git_top, []).append(p)
    for top, ps in sorted(tops.items()):
        if len(ps) < 2 or not top: continue
        same_sid = len({p['sid'] for p in ps}) < len(ps)
        who = ', '.join(f'{p["name"] or p["sid"][:8]} (pid {p["pid"]})' for p in ps)
        for p in ps[1:]:
            HY.append(('SESSION_SAME_CHECKOUT', p, f'{len(ps)} sessões interativas no mesmo checkout {os.path.basename(top)}: {who}'
                       + (' · o mesmo sessionId em dois processos (retomada em dois terminais)' if same_sid else ''),
                       (f'a mesma sessão em dois processos: feche o terminal de um deles (pids {", ".join(str(q["pid"]) for q in ps)}); '
                        f'trabalho paralelo abre com: cd {tilde(top)} && claude --worktree {tmux_name(p["name"])}-2') if same_sid else
                       f'feche a 2ª e reabra isolada: cd {tilde(top)} && claude --worktree {tmux_name(p["name"])}-2'))
    # o TETO conta SESSÕES distintas, não processos: a sessão retomada em dois terminais (mesmo sid, dois pids) conta uma
    # vez (a contagem por processo fica onde é intencional: SESSION_SAME_CHECKOUT). Sid vazio não deduplica (conta por processo).
    inter_sessions = len({p['sid'] for p in inter if p['sid']}) + sum(1 for p in inter if not p['sid'])
    if inter_sessions > int(max_inter):
        proc_note = f' ({len(inter)} processo(s))' if len(inter) != inter_sessions else ''
        HY.append(('SESSION_CAP', None, f'{inter_sessions} sessão(ões) interativa(s) distinta(s){proc_note} acima do teto de {max_inter} ({cap_decision})',
                   'feche ou estacione (parked.tsv) a ociosa sem fila; agente em vez de sessão para trabalho curto'))
    # ── fundo nativo (2026-11-24, Claude Code 2.1.331): a tecla ← manda a sessão ao fundo como CÓPIA de id novo, nascida de
    # um `claude bg-spare` genérico SEM a flag do canal da campainha; o daemon de fundo é transitório (sai sem clientes) e
    # aposenta sessão ociosa («retire … idle 8h» no ~/.claude/daemon.log). Para serviço longo a durabilidade é do tmux.
    #   SESSION_NATIVE_BG_LONG_DUTY  sessão de fundo VIVA que é dona de peça ou de batuta: owner_session do registro de posse
    #                                (members.yaml/lista privada, pelo nome sem o sufixo « (N)» do harness ou pela pasta), dona
    #                                de peça, rótulo no owners.tsv, concessão no grants.tsv, ou a sessão do core (o checkout da
    #                                fonte, que segura a batuta). Cura: o par de comandos do abridor, como texto.
    #   SESSION_STALE_BG_RECORD      registro de fundo MORTO (a regra única) cuja última prova de vida (o mais novo entre
    #                                startedAt e o mtime do transcript) passou de 24 h. Cura proposta: `claude rm <id>`, ATO
    #                                DO MAESTRO: o pulso só oferece, nunca roda.
    _owner_sessions = {v[0] for v in (own_map or {}).values() if v[0] not in ('', '-')}
    _piece_owners = {pc['owner'] for pc in PIECES if pc.get('owner') not in (None, '', '?')}
    for s in sorted(S.values(), key=lambda x: x['sid']):
        if not in_peers(s) or s['kind'] != 'background' or s['sid'] not in LIVE: continue
        _live, _why, _short = LIVE[s['sid']][:3]
        _base = re.sub(r' \(\d+\)$', '', s['name'] or '')
        p = {'pid': int(s['pid']) if str(s['pid'] or '').isdigit() else 0, 'sid': s['sid'], 'name': s['name'], 'cwd': s['cwd']}
        tag = f'{s["name"] or s["sid"][:8]} ({_short})'
        if _live:
            duty = []
            if _base and _base in _owner_sessions: duty.append(f'owner_session «{_base}» no registro de posse')
            # own_dirs só tem caminho absoluto: a sessão sem pasta ('') nunca casa
            elif s['cwd'] in own_dirs: duty.append('roda na pasta de uma sessão dona do registro de posse')
            if _base and _base in _piece_owners: duty.append('dona de peça')
            if s.get('lab_src') == 'owners.tsv': duty.append(f'rótulo {",".join(s["labels"])} no owners.tsv')
            if s.get('grant') and s['grant'][1]: duty.append(f'batuta-de-projeto no grants.tsv ({s["grant"][0]})')
            if 'core' in (s.get('labels') or []) and role == 'source': duty.append('a sessão do core (segura a batuta)')
            if not duty: continue
            _nm = _base if re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_-]{0,63}', _base or '') else '<nome>'
            HY.append(('SESSION_NATIVE_BG_LONG_DUTY', p, f'{tag} roda no fundo nativo com dever longo ({"; ".join(duty)}): '
                       'a cópia de fundo nasce sem o canal da campainha e o daemon de fundo é transitório (aposenta sessão ociosa)',
                       f'claude stop {_short} && bash ops/session-open.sh {_nm} --resume {s["sid"]}  (volta ao tmux com o canal; só entrar: claude attach {_short})'))  # (core-only): cita ops/session-open.sh (REGRA 100)
        else:
            _last = max([t for t in (s.get('started'), s.get('act')) if t is not None], default=None)
            if _last is None or now - _last <= 24 * 3600: continue
            HY.append(('SESSION_STALE_BG_RECORD', p, f'{tag}: registro de fundo sem processo ({_why}), sem sinal de vida há {(now - _last) // 3600} h',
                       f'claude rm {_short}  (ato do maestro: a conversa fica, e o pulso só oferece, nunca roda)'))
else: hy_gaps.append('lista de peers não lida: sem pid não há processo a medir')
# ── sessões filhas (2026-11-29): a dona declara a filha no children.tsv e responde por ela; a temporária vencida e viva
# sai aviso para a DONA encerrar. Casa pelo NOME ou pelo id da sessão viva (interativa medida ou de fundo viva).
if peers_ok and child_rows:
    _alive = {}
    for p in inter:
        for k in (p['name'], p['sid']):
            if k: _alive.setdefault(k, p)
    for s in S.values():
        if s['sid'] in LIVE and LIVE[s['sid']][0]:
            p = {'pid': int(s['pid']) if str(s['pid'] or '').isdigit() else 0, 'sid': s['sid'], 'name': s['name'], 'cwd': s['cwd']}
            for k in (s['name'], s['sid']):
                if k: _alive.setdefault(k, p)
    for row in child_rows:
        row = [c.strip() for c in row] + [''] * 5
        child, owner, kind, until, ref = row[:5]
        if not child or not owner or kind not in ('permanent', 'temporary'): continue
        p = _alive.get(child)
        if not p: continue
        if kind == 'temporary' and re.fullmatch(r'\d{4}-\d{2}-\d{2}', until or '') and until < today_iso:
            HY.append(('SESSION_TEMP_EXPIRED', p, f'{child}: sessão filha TEMPORÁRIA da dona {owner}, viva, com o prazo {until} vencido{(" (" + ref + ")") if ref else ""}',
                       f'a dona {owner} encerra: claude stop {p["sid"][:8] or child}, e tira a linha de {tilde(child_p)}'))
        else:
            HY.append(('SESSION_CHILD', p, f'{child}: sessão filha {"permanente" if kind == "permanent" else "temporária até " + until} da dona {owner}{(" (" + ref + ")") if ref else ""}, conta no teto',
                       f'a dona {owner} responde por ela' + ('' if kind == 'permanent' else ' e a encerra no prazo')))
HORD = {c: i for i, c in enumerate(('SESSION_STOPPED', 'SESSION_NOT_IN_TMUX', 'SESSION_SAME_CHECKOUT', 'SESSION_CAP', 'SESSION_NATIVE_BG_LONG_DUTY', 'SESSION_STALE_BG_RECORD', 'SESSION_TEMP_EXPIRED', 'SESSION_CHILD'))}
HY.sort(key=lambda h: (HORD[h[0]], h[1]['pid'] if h[1] else 0))
for g in hy_gaps: gaps.append(f'higiene das sessões NÃO MEDIDA (HYGIENE_UNMEASURED): {g}')
hy_line = f'higiene: {len(inter)} interativa(s) viva(s) · ' + (' · '.join(f'{c} {sum(1 for h in HY if h[0] == c)}' for c in HORD) if peers_ok else 'NÃO MEDIDA')

orphan_queue = {o: v for o, v in owned.items() if o != 'maestro' and o not in claimed_owner}
CLASSES = ('ACTIVE', 'IDLE_WITH_QUEUE', 'IDLE_WITH_BACKLOG', 'IDLE_NO_QUEUE', 'PARKED', 'UNREACHABLE', 'PARK_UNMEASURED')
cnt = {c: sum(1 for s in S.values() if s['cls'] == c) for c in CLASSES}
sessions_measured = peers_ok or beacons_n > 0 or (os.path.isfile(beacon_tool) and 'NÃO MEDIDO' not in beacon_desc)
ORD = {c: i for i, c in enumerate(('IDLE_WITH_QUEUE', 'IDLE_WITH_BACKLOG', 'IDLE_NO_QUEUE', 'ACTIVE', 'PARK_UNMEASURED', 'PARKED', 'UNREACHABLE'))}
sess_sorted = sorted(S.values(), key=lambda s: (ORD[s['cls']], s['cwd'], s['name'], s['sid']))

# ── reinício gracioso (restart-drain.sh, 2026-11-21): o marcador «sem despacho novo» e o bilhete de retomada ──────────
# Escritos pelo .claude/utils/orchestration/restart-drain.sh em ONION_RESTART_DIR (padrão: o irmão `restart/` do diretório
# de estado da batuta). Só LÊ e avisa (nível 0): quem apaga o marcador e arquiva o bilhete é o `--resume-check`.
restart_dir = os.environ.get('ONION_RESTART_DIR') or os.path.join(os.path.dirname(state_dir.rstrip('/')), 'restart')
RS = []
for f in sorted(glob.glob(os.path.join(glob.escape(restart_dir), '*.draining'))):
    k = os.path.basename(f)[:-len('.draining')]
    try: since_m, nm = (open(f, encoding='utf-8').readline().rstrip('\n').split('\t') + ['?', '?'])[:2]
    except OSError: since_m, nm = '?', '?'
    RS.append(('draining', k)); warns.append(f'sessão {nm} ({k[:8]}) em drenagem para reinício desde {since_m}: SEM DESPACHO NOVO para ela')
for f in sorted(glob.glob(os.path.join(glob.escape(restart_dir), '*.tsv'))):
    if '.resumed.' in os.path.basename(f): continue
    k = os.path.basename(f)[:-len('.tsv')]
    try: n_ag = sum(1 for l in open(f, encoding='utf-8') if l.startswith('agent\t'))
    except OSError: n_ag = '?'
    RS.append(('ticket', k)); warns.append(f'bilhete de retomada pendente de {k[:8]} ({n_ag} agente(s) a retomar): '
                                           f'bash .claude/utils/orchestration/restart-drain.sh --resume-check --session {k}')

# ── ofertas (fase 2, SAC-507/508): informação, nunca despacho ───────────────────────────────────────────
# (1) sessão IDLE_WITH_BACKLOG: os cards prontos dela. (2) vagas de agente desta sessão (--self): teto AGENT_CAP_DEFAULT
# menos os AGENT_RUNNING desta sessão. O STALLED NÃO conta: medido em 2026-11-21, a sessão do core tinha parados de dias
# atrás, que zerariam as vagas para sempre; o parado sai no aviso dele, não na conta da vaga.
# Vaga com card pronto da própria sessão é oferta; sem --self ou sem transcripts, as vagas são LACUNA, nunca «5 livres».
if not backlog_ok: gaps.append(f'backlog do task manager NÃO MEDIDO ({bl_src}): nenhuma sessão sai IDLE_WITH_BACKLOG por isso, não por falta de card')
# ── recusa com prazo e épico com fatia aberta (KG-vps-554) ── a recusa vale SÓ para a sessão que recusou: a oferta, a escada, o
# DESPACHAR, o carimbo e o OFFLOAD dela pulam o card; as outras seguem com ele e leem quem recusou. Classe e contagem não mudam.
# Na dúvida se oferece: linha torta, do futuro ou com prazo acima de 24 h não vale, e o registro ilegível não cala nada.
REF, _ref_bad, refusals_p = {}, 0, os.path.join(state_dir, 'refusals.tsv')   # (CARD em maiúsculas, sessão) → (até quando, motivo)
def reason_ok(r):   # 3 palavras e 10 letras, e não uma letra só repetida; a mesma régua no --refuse, no medidor e no hook
    L = [c.lower() for c in r if c.isalpha()]
    return len(L) >= 10 and len(set(L)) > 1 and sum(any(c.isalpha() for c in w) for w in r.split()) >= 3
try:
    with open(refusals_p, encoding='utf-8') as _fh: _ref_lines = _fh.read().split('\n')
except FileNotFoundError: _ref_lines = []
except (OSError, UnicodeDecodeError) as e:
    _ref_lines = []; gaps.append(f'recusas com prazo NÃO LIDAS ({tilde(refusals_p)}: {type(e).__name__}): a oferta sai sem elas')
for _ln in _ref_lines:
    if not _ln: continue
    _f = _ln.split('\t')
    if not (len(_f) == 5 and _f[0] and _f[1] and all(re.fullmatch('[0-9]{1,12}', x) for x in _f[2:4]) and int(_f[2]) <= now + 60
            and 0 < int(_f[3]) - int(_f[2]) <= 86400 and reason_ok(_f[4])): _ref_bad += 1; continue
    if int(_f[3]) > now: REF[(_f[0].upper(), _f[1])] = (int(_f[3]), mask_secret(' '.join(''.join(c if c.isprintable() else ' ' for c in _f[4]).split()))[:200])
if _ref_bad: gaps.append(f'recusas com prazo: {_ref_bad} linha(s) torta(s) em {tilde(refusals_p)}: não valem, o card delas é ofertado')
def refused_by(cid, sid): return bool(sid) and (str(cid).upper(), sid) in REF
def refby(cid):
    """« · recusado por <sessão> até <hora>: <motivo>» para cada OUTRA sessão que recusou o card, ou ''."""
    return ''.join(f' · recusado por {(S.get(b) or {}).get("name") or b[:8]} até {iso(u)}: {w}' for (c, b), (u, w) in sorted(REF.items())
                   if c == str(cid).upper() and b != self_sid)
_real_id = {c.upper(): c for c in CARD_SRC}
REFUSED = {_real_id.get(c, c): u for (c, b), (u, _) in REF.items() if self_sid and b == self_sid}   # as DESTA sessão
refused_line = (f'recusados com prazo: {len(REFUSED)} ({", ".join(sorted(REFUSED))})' if REFUSED else '')
_others = sorted({c for (c, b) in REF if b != self_sid and c in _real_id})   # o card de dona única não tem outra linha na saída: sem esta, ele some das outras
others_line = ('recusados por outra sessão: ' + ' | '.join(f'{_real_id[c]} (P{CARD_PRIO.get(_real_id[c], 0) or "-"}){refby(c)}' for c in _others) if _others else '')
others_short = f'recusados por outra sessão: {len(_others)} ({", ".join(_real_id[c] for c in _others)})' if _others else ''   # a batida calada não repete os motivos
KIDS, _no_parent = {}, 0   # épico → fatias abertas
for _it, _src in BL_ISSUES:
    if not isinstance(_it, dict): continue
    if 'parent' not in _it: _no_parent += 1; continue
    _st, _par = _it.get('state'), _it.get('parent')
    if str((_st.get('type') if isinstance(_st, dict) else '') or '').lower() in ('completed', 'canceled'): continue
    for _k in ({str(_par[k]) for k in ('identifier', 'id') if _par.get(k)} if isinstance(_par, dict) else {str(_par)} if _par else ()):
        KIDS.setdefault(_k, set()).add(str(_it.get('identifier') or _it.get('id') or '?'))
_card_owners = {}
for _o, _v in BACKLOG.items():
    for _c, _t in _v: _card_owners.setdefault(_c, set()).add(_o)
def slice_block(c, seen=()):
    """'' se a fatia (ou uma fatia dela) pode ser ofertada; senão, por que não."""
    if c in KIDS: return '' if any(not slice_block(k, (*seen, c)) for k in KIDS[c] if k != c and k not in seen) else 'sem fatia executável'
    if c not in CARD_SRC: return NOT_READY.get(c, 'fora do backlog pronto')
    # quem PODE receber a fatia: dona viva, não parada e que não a recusou. Dona ocupada ou com fila conta: a batida dela é que a oferta
    own = [s for s in S.values() if s['cls'] != 'UNREACHABLE' and _card_owners.get(c, set()) & {str(x).lower() for x in s.get('labels', [])}]
    if not own: return 'dono sem sessão viva'
    up = [s for s in own if s['cls'] not in ('PARKED', 'PARK_UNMEASURED')]
    if not up: return 'dono parado por ordem' if any(s['cls'] == 'PARKED' for s in own) else 'parada do dono não medida'
    if any(not refused_by(c, s['sid']) for s in up): return ''
    return 'recusada por esta sessão' if refused_by(c, self_sid) else 'recusada pela dona'
_epics = sorted(c for c in CARD_SRC if c in KIDS)
EPICS = [c for c in _epics if not slice_block(c)]
STUCK = sorted((c for c in _epics if slice_block(c)), key=lambda c: (CARD_PRIO.get(c, 0) or 9, c))   # não ofertado E sem fatia a ofertar: dito
def stuck_line(c):
    _k = sorted(KIDS[c])
    return (f'épico {c} (P{CARD_PRIO.get(c, 0) or "-"}): nenhuma fatia executável (' + ', '.join(f'{k} {slice_block(k, (c,))}' for k in _k[:3])
            + (f' e mais {len(_k) - 3}' if len(_k) > 3 else '') + ')')
epic_line = ' · '.join(x for x in ((f'épicos com fatia aberta, não ofertados (a fatia é): {len(EPICS)} ({", ".join(EPICS)})' if EPICS else ''),
                                  (f'hierarquia NÃO MEDIDA em {_no_parent} card(s) (sem o campo parent): épico entre eles é ofertado' if _no_parent else '')) if x)
OFFERS = []   # (sessão, dono, card, título, via, sid). Um card sai UMA vez: a sessão ociosa vem antes da vaga de agente
offered_cards = set(_epics)   # o épico conta como já ofertado; o recusado se julga por sessão, abaixo: o próximo entra no lugar
def stag(s): return f'{s["name"] or "—"}·{s["sid"][:8]}'   # nome E sid: duas sessões com o mesmo nome não se confundem
for s in sess_sorted:
    if s['cls'] == 'IDLE_WITH_BACKLOG':
        for cid, title in s['backlog']:
            if cid in offered_cards or refused_by(cid, s['sid']): continue
            offered_cards.add(cid); OFFERS.append((stag(s), '/'.join(s['labels']), cid, title, 'IDLE_WITH_BACKLOG', s['sid'], ADV.get(cid, '')))
    if s['cls'] == 'IDLE_WITH_QUEUE':   # nó com data futura e sem espera declarada: adiantável, então é oferta (o pulso não cala)
        for nid in s.get('adv_nodes', []):
            if nid in offered_cards or refused_by(nid, s['sid']): continue
            offered_cards.add(nid); OFFERS.append((stag(s), '/'.join(s['labels']), nid, NODE_LABEL.get(nid, ''), 'IDLE_WITH_QUEUE', s['sid'], ADV[nid]))
slots, slots_note = None, ''
_pulse_busy_ag, _pulse_mates = None, None   # SAC-1344: as medidas vão ao histórico e ao carimbo («-» = não medido)
self_s = S.get(self_sid) if self_sid else None
if not self_sid: slots_note = 'vagas de agente NÃO MEDIDAS: sem --self (nem CLAUDE_CODE_SESSION_ID), não sei de que sessão contar'
elif not agents_measured: slots_note = 'vagas de agente NÃO MEDIDAS: transcripts de subagente ilegíveis'
else:
    busy_ag = sum(1 for a in AG if a['sid'] == self_sid and a['cls'] in ('AGENT_RUNNING',))
    _pulse_busy_ag = busy_ag
    # COLEGAS DE TIME (SAC-584, medido em 29/11): o Agent com nome roda como PROCESSO próprio, num painel, e não deixa
    # transcript em subagents/. O pulso dizia «5 de 5 livres» com 3 colegas rodando, e o DESPACHAR mandaria abrir acima
    # do teto. Conta cada processo vivo com `--agent-id <nome>@session-<prefixo do sid>` em <proc> (BATON_PROC), por nome
    # distinto. <proc> ilegível = colegas NÃO MEDIDOS: as vagas viram lacuna (nunca «5 livres» por falta de leitura).
    mates, mates_ok = set(), os.path.isdir(proc_root)
    if mates_ok:
        for _pd in glob.glob(os.path.join(glob.escape(proc_root), '[0-9]*')):
            try: _argv = open(os.path.join(_pd, 'cmdline'), 'rb').read().split(b'\0')
            except OSError: continue
            for _i, _a in enumerate(_argv[:-1]):
                if _a == b'--agent-id':
                    _m = re.fullmatch(r'([A-Za-z0-9][A-Za-z0-9_-]{0,63})@session-([A-Za-z0-9_-]{4,128})', _argv[_i + 1].decode('utf-8', 'replace'))
                    if _m and self_sid.startswith(_m.group(2)): mates.add(_m.group(1))
    if not mates_ok:
        slots_note = f'vagas de agente NÃO MEDIDAS: colegas de time não lidos ({proc_root} ilegível)'
    else:
        slots = max(0, int(agent_cap) - busy_ag - len(mates)); _pulse_mates = len(mates)
        slots_note = (f'vagas de agente desta sessão: {slots} de {agent_cap} ({busy_ag} ocupada(s) por AGENT_RUNNING, {len(mates)} por colega(s) de time vivo(s)'
                      + (f': {", ".join(sorted(mates))}' if mates else '') + '; teto AGENT_CAP_DEFAULT)')
    if slots is not None and slots > 0 and self_s is not None and self_s['cls'] not in ('IDLE_WITH_BACKLOG', 'PARKED', 'PARK_UNMEASURED', 'UNREACHABLE'):
        # a vaga própria vai ao card de MAIOR prioridade (o backlog vem na ordem do task manager, não da prioridade): sem
        # isto um P4 tomava a vaga e o P1 subia à escada (2ª passada do refutador isolado do SAC-599, 30/11)
        for cid, title in sorted([c for c in self_s.get('backlog', []) if c[0] not in offered_cards and not refused_by(c[0], self_sid)],
                                 key=lambda c: (CARD_PRIO.get(c[0], 0) or 9))[:slots]:
            offered_cards.add(cid); OFFERS.append((stag(self_s), '/'.join(self_s['labels']), cid, title, 'vaga de agente', self_sid, ADV.get(cid, '')))
if slots_note.startswith('vagas de agente NÃO'): gaps.append(slots_note)
# ── DESPACHAR (SAC-584): oferta + vaga livre + carga abaixo do RESUME = linha de ação exigida ──────────────
# SÓ da sessão que roda o pulso (--self): é ela quem despacha, e o hook de fim de turno cobra dela. A oferta para uma
# sessão vizinha ociosa segue oferta (repassar à dona é a escada de escalada, card filho); exigir que ESTA sessão abra
# agente para o card de outra duplicaria o despacho em toda sessão que roda o pulso (achado do refutador isolado, 29/11).
# A vaga livre é a da via da oferta: IDLE_WITH_BACKLOG/IDLE_WITH_QUEUE = a própria sessão ociosa é a vaga; «vaga de
# agente» = slots > 0. Sessão em DRENAGEM para reinício (marcador .draining) não recebe despacho novo. Carga não medida
# não despacha e vira lacuna.
DISPATCH = []
try: _l1 = float(load1) if load1 else None
except ValueError: _l1 = None
_res = float(resume_rule)
_mine = [o for o in OFFERS if self_sid and o[5] == self_sid]
_draining = bool(self_sid) and ('draining', self_sid) in RS
if _mine and _draining:
    warns.append('DESPACHAR suspenso: esta sessão está em drenagem para reinício (sem despacho novo); as ofertas seguem só como oferta')
elif _l1 is None:
    if _mine: gaps.append('DESPACHAR NÃO MEDIDO: load de 1 min ilegível; as ofertas seguem só como oferta')
elif _l1 < _res:
    for o in _mine:
        if o[4] in ('IDLE_WITH_BACKLOG', 'IDLE_WITH_QUEUE') or (o[4] == 'vaga de agente' and (slots or 0) > 0):
            DISPATCH.append(o)
dispatch_note = (f'carga {load1} < RESUME {resume_rule}' if _l1 is not None and _l1 < _res else
                 (f'carga {load1} ≥ RESUME {resume_rule}: sem despacho' if _l1 is not None else 'carga não medida'))
# ── ESCADA DE ESCALADA (SAC-599, 2026-11-29; palavra do maestro: «faça isso ser maquinaria também e não sorte») ─────────
# Cada card pronto da sessão que roda o pulso (--self), em ordem de prioridade, desce os degraus. A CARGA decide primeiro
# (a medida da vaga de carga); a contagem de agentes sozinha nunca decide:
#   1. vaga de agente própria livre        → DESPACHAR (a linha de sempre, via «vaga de agente»);
#   2. vagas cheias, e há sessão PAR ociosa que é dona do card (o rótulo dela casa o prefixo do título) → ESCALATE_PEER,
#      com a mensagem pronta e o pedido de retorno; uma par recebe no máximo um card por batida;
#   3. nenhuma par dona ociosa, card P1 ou P2 e as interativas abaixo do teto de sessões → ESCALATE_NEW_SESSION, com o
#      comando exato. O abridor não tem --temp, e o `--dir` só vale com --resume: o equivalente medido em 2026-11-30 é a
#      worktree em ~/<card> e `session-open.sh <card> --new`, que abre ali (nome fora do registro abre em ~/<nome>);
#   4. carga ≥ RESUME, teto de sessões, card abaixo de P2 sem par, ou sessões não medidas → ESCALATE_WAIT com a causa.
# Card já OFERTADO a uma par ociosa (IDLE_WITH_BACKLOG) é dela: vai ao degrau 2 com ESSA par, nunca ao 1 desta sessão
# (despacho duplicado, achado do refutador isolado em 30/11). A sessão PARKED, PARK_UNMEASURED ou UNREACHABLE não sobe
# escada, e vaga de agente NÃO MEDIDA vira espera dita, nunca «cheia».
# Os degraus 2 e 3 são linha de ação exigida (como o DESPACHAR): saem no topo, não deixam o --quiet calar e vão ao
# carimbo, que o hook de fim de turno cobra. O 4 é dito e entra no sha, sem acordar a batida sozinho.
LADDER = []   # (classe, card, título, prioridade, alvo, detalhe)
_IDLE = ('IDLE_WITH_BACKLOG', 'IDLE_NO_QUEUE', 'IDLE_WITH_QUEUE')
def _owners_of(title):
    m = BL_PREFIX.match(title or '')
    return {o.strip().lower() for o in re.split(r'[/,]', m.group(1)) if o.strip()} if m else set()
_offered_to = {o[2]: o[5] for o in OFFERS if o[4] == 'IDLE_WITH_BACKLOG' and o[5] != self_sid}   # card → sid da par que o tem
ladder_note = ('NÃO MEDIDA (sem --self)' if not self_sid else 'NÃO MEDIDA (backlog ilegível)' if not backlog_ok else
               'NÃO MEDIDA (esta sessão não está nas fontes)' if self_s is None else 'suspensa (sessão em drenagem)' if _draining else
               f'suspensa (sessão {self_s["cls"]})' if self_s['cls'] in ('PARKED', 'PARK_UNMEASURED', 'UNREACHABLE') else '')
if not ladder_note:
    _load_ok = _l1 is not None and _l1 < _res
    _disp = {o[2] for o in DISPATCH}
    _cap_left = (slots or 0) - sum(1 for o in DISPATCH if o[4] == 'vaga de agente') if slots is not None else 0
    try: _inter_n = inter_sessions
    except NameError: _inter_n = None
    _used_peers, _n_new = set(), 0
    _pr = lambda c: (CARD_PRIO.get(c[0], 0) or 9)   # sem prioridade vai por último
    for cid, title in sorted(self_s.get('backlog', []), key=lambda c: (_pr(c), c[0])):
        if cid in _epics or refused_by(cid, self_sid): continue   # épico ou recusado por esta sessão: a escada também vai ao próximo
        prio = CARD_PRIO.get(cid, 0); own = _owners_of(title)
        _ok_peer = lambda p: (p['sid'] != self_sid and p['cls'] in _IDLE and p['sid'] not in _used_peers and p['name'] and not refused_by(cid, p['sid'])
                              and ('draining', p['sid']) not in RS)
        if cid in _offered_to:
            peer = next((p for p in sess_sorted if p['sid'] == _offered_to[cid] and _ok_peer(p)), None)
        else:
            peer = next((p for p in sess_sorted if _ok_peer(p) and own & {str(x).lower() for x in p.get('labels', [])}), None)
        can_new = prio in (1, 2) and _inter_n is not None and _inter_n + _n_new < int(max_inter)
        free = cid not in _offered_to and _cap_left > 0
        step = (1 if (cid in _disp or (_load_ok and free)) else 2 if _load_ok and peer and (cid in _offered_to or slots is not None) else
                4 if slots is None or cid in _offered_to else 3 if _load_ok and can_new else 4)
        if step == 1:
            if cid in _disp: continue   # já despachado pela oferta de vaga (o degrau 1 de sempre)
            _cap_left -= 1
            DISPATCH.append((stag(self_s), '/'.join(self_s['labels']), cid, title, 'vaga de agente', self_sid, ADV.get(cid, '')))
        elif step == 2:
            _used_peers.add(peer['sid']); pn = peer['name'] or peer['sid'][:8]
            LADDER.append(('ESCALATE_PEER', cid, title, prio, pn,
                           f'SendMessage para «{pn}»: «Assuma o card {cid} «{title}» (repasse da sessão {stag(self_s)}: o card é '
                           f'da sua fila e você está ociosa). Responda com o estado em 3 linhas quando pegar e quando terminar.»'))
        elif step == 3:
            _n_new += 1; slug = 'card-' + re.sub(r'[^a-z0-9-]', '-', cid.lower())
            LADDER.append(('ESCALATE_NEW_SESSION', cid, title, prio, slug,
                           f'git fetch -q origin && {{ [ -d ~/{slug} ] || git worktree add ~/{slug} origin/main; }} && '
                           f'bash ops/session-open.sh {slug} --new --no-attach'  # (core-only): cita ops/session-open.sh (REGRA 100)
                           f'  (sessão temporária para o card; feche ao terminar e remova a worktree)'))
        else:
            why = ('carga ' + (f'{load1} ≥ RESUME {resume_rule}' if _l1 is not None else 'não medida') if not _load_ok else
                   'vagas de agente NÃO MEDIDAS' if slots is None else
                   (lambda o: f'o card é da par {(o["name"] if o else "") or _offered_to[cid][:8]}, que ' +
                    ('está em drenagem para reinício' if ('draining', _offered_to[cid]) in RS else
                     'já recebeu um card nesta batida' if _offered_to[cid] in _used_peers else 'não pode receber repasse agora'))
                   (next((p for p in sess_sorted if p['sid'] == _offered_to[cid]), None)) if cid in _offered_to else
                   'sessões interativas não medidas' if _inter_n is None and prio in (1, 2) else
                   f'teto de {max_inter} sessões interativas' if prio in (1, 2) else
                   f'sem sessão par dona ociosa, e o card é P{prio or "-"} (sessão nova só para P1 ou P2)')
            LADDER.append(('ESCALATE_WAIT', cid, title, prio, '-', f'espera declarada: {why}'))
LADDER_ACT = [x for x in LADDER if x[0] != 'ESCALATE_WAIT']
# ── O QUE O TETO TERIA SEGURADO (KG-vps-695, fase 1) ── só conta, depois de tudo decidido: nada acima lê isto. O card é do dono
# que o RECEBERIA: rótulo da sessão de destino que também está no prefixo do card. Nó do grafo não é card e fica fora.
_asked = {str(i.get('identifier') or i.get('id') or '?') for i, _ in BL_ISSUES if isinstance(i, dict) and ORIGIN_ASKED.search(str(i.get('description') or ''))}
def _wip_dest(x): return self_s if x[0] != 'ESCALATE_PEER' else next((p for p in sess_sorted if p['name'] == x[4]), None)
_moves = ([('of', o[2], o[3], S.get(o[5])) for o in OFFERS] + [('dp', o[2], o[3], S.get(o[5])) for o in DISPATCH]
          + [('esc', x[1], x[2], _wip_dest(x)) for x in LADDER_ACT])
def wip_hold(owner):
    """(segurados, {via: segurados}, passariam por exceção), em cards distintos."""
    held, free = {}, set()
    for via, cid, title, dest in _moves:
        if cid not in CARD_SRC or owner not in _owners_of(title) & {str(x).lower() for x in (dest or {}).get('labels', [])}: continue
        if CARD_PRIO.get(cid, 0) == 1 or cid in _asked: free.add(cid)   # as duas exceções da decisão
        else: held.setdefault(cid, set()).add(via)
    return len(held), {v: sum(1 for vias in held.values() if v in vias) for v in ('of', 'dp', 'esc')}, len(free)
def wip_hold_txt(owner):
    if not backlog_ok: return 'não medido (backlog ilegível)'
    n, by, free = wip_hold(owner)
    dp = 'não medido' if not self_sid or _l1 is None else by['dp']
    esc = 'não medida' if ladder_note.startswith('NÃO MEDIDA') else by['esc']
    return f'{n} (oferta {by["of"]}, DESPACHAR {dp}, escada {esc}; passariam por exceção: {free})'
def wip_band_tsv(w):
    b = wip_band(w[1])
    return (f' · {wip_n_txt(w[1])}' if wip_cls != 'MEASURED' else '') + f' · band={b}' + (f' · would_hold={wip_hold_txt(w[0])}' if b == 'over' else '')
def wip_band_line(w):
    ids = [c for c, _ in sorted(((c, a) for c, (owners, a) in WIP_CARDS.items() if w[0] in owners), key=lambda t: (-(t[1] or 0), t[0]))]
    over = wip_band(w[1]) == 'over'
    cure = 'dê dono a eles' if w[0] == WIP_NO_OWNER else 'feche algum antes de abrir outro' if over else 'termine um antes de abrir outro'
    return (f'{"WIP_OVER" if over else "WIP_WARN"}: {w[0]} com {wip_n_txt(w[1])} em andamento (faixa de {wip_warn} a {wip_cap}) · {cure}'
            + (f' · o teto teria segurado nesta batida: {wip_hold_txt(w[0])}; nada foi segurado, a fase 1 só avisa' if over else '')
            + f' · {", ".join(ids[:5])}' + (f' e mais {len(ids) - 5}' if len(ids) > 5 else ''))
def lline(x): return f'{x[0]}: {x[1]} «{x[2]}» · P{x[3] or "-"} · {x[5]}' + fonte(x[1])
def dline(o): return (f'DESPACHAR: {o[2]} «{o[3]}» · dono {o[1]} · sessão {o[0]} · via {o[4]} · {dispatch_note}'
                      + (f' · adiantável (prevista {o[6]})' if o[6] else '') + fonte(o[2]))
# ── DRENAR e OFFLOAD (SAC-1293, 2026-12-15) ───────────────────────────────────────────────────────────────
# Medido em 15/12: das ~11Z às ~14:20Z a carga ficou entre 20 e 31, a fila de PRs do core parou (a cabeça ficou horas com
# «FALTA carga») e o /loop rodou o pulso sem sair linha de ação. Molde: o DESPACHAR. Três medidas, todas daqui:
#   HISTÓRICO  <estado>/load-history.tsv, uma linha por batida (epoch, load1, cpu_total, cpu_steal), escrita atômica em 0600.
#              Linha torta é ignorada e vira UMA lacuna; arquivo ilegível vira lacuna e não é regravado.
#              O PULSO INTEIRO (SAC-1344, 17/12): a linha ganha seis colunas, as medidas da batida (sessão, vagas livres, teto,
#              cards prontos, agentes rodando, colegas vivos; «-» = não medido), e a retenção passa de 200 linhas a 14 dias
#              (BATON_HISTORY_DAYS). Medido em 16/12: só 11 de 41 batidas deixaram a linha de vagas no transcrito, e o medidor
#              de paradas (idle-meter.sh) não tinha de onde ler. A linha antiga, de 4 colunas, segue legível.
#   CARGA ALTA a sequência contínua ≥ BATON_DRAIN_LOAD (15) terminando na atual (buraco ≤ BATON_DRAIN_GAP_S) cobre
#              ≥ BATON_DRAIN_MIN_S (300 s). A duração da sequência é o «há M min» da linha.
#   FILA PARADA (a) PR aberto do censo com CI verde parado há ≥ 20 min; (b) a cabeça da fila de merge com pr-ready rc 1 e
#              TODA linha FALTA falando de carga; (c) bilhete vivo `queue.<pid>` no diretório do lease de carga.
# DRENAR = carga alta E fila parada. OFFLOAD (só junto com o DRENAR) = o card [core] pronto de maior estimate, fora de
# ciclo, de sessão e de worktree, para a 1ª rota de <estado>/offload-routes.tsv. Os dois são linha de ação exigida: topo,
# não deixam o --quiet calar, vão ao sha e ao carimbo, e o hook de fim de turno cobra.
try: drain_thr = float(drain_thr_s)
except ValueError: drain_thr = 15.0
# JANELA DA SEQUÊNCIA: a batida anterior só a continua se veio há no máximo BATON_DRAIN_GAP_S (1200 s); um buraco maior a
# quebra (duas batidas altas com 2 h entre elas não são carga alta contínua)
try: drain_gap = max(0, int(os.environ.get('BATON_DRAIN_GAP_S') or 1200))
except ValueError: drain_gap = 1200
# DURAÇÃO MÍNIMA (1ª passada do refutador): «duas batidas seguidas» aceitava batidas a 30 s uma da outra (o timer do
# --snapshot e o /loop gravam no mesmo histórico), e um pico de 1 min dava DRENAR «há 0 min». Carga alta = a sequência
# contínua ≥ limiar (cada buraco ≤ drain_gap) cobre ≥ BATON_DRAIN_MIN_S (300 s).
try: drain_min_s = max(0, int(os.environ.get('BATON_DRAIN_MIN_S') or 300))
except ValueError: drain_min_s = 300
_HIST_MODE = 0o600
def _pulse_measure():
    """SAC-1344: (vagas livres, teto, cards prontos, agentes rodando, colegas vivos) desta batida, «-» = não medido."""
    def _m(v): return '-' if v is None else str(int(v))
    return (_m(slots), _m(agent_cap) if slots is not None else '-',
            _m(sum(len(v) for v in BACKLOG.values()) if backlog_ok else None), _m(_pulse_busy_ag), _m(_pulse_mates))
hist_p = os.path.join(state_dir, 'load-history.tsv')
HIST, hist_bad, hist_ok = [], 0, True   # (epoch, load1, cpu_total|None, cpu_steal|None, extra) · extra = as 6 colunas do pulso
_HIST_EXTRA_NONE = ('-',) * 6
try:
    # errors='replace': um byte torto vira linha ilegível (lacuna), nunca o arquivo inteiro (que não seria regravado)
    with open(hist_p, encoding='utf-8', errors='replace') as _fh: _hl = _fh.read().splitlines()
except FileNotFoundError: _hl = []
except (OSError, UnicodeDecodeError) as e:
    _hl = []; hist_ok = False; gaps.append(f'histórico de carga ilegível ({tilde(hist_p)}): {e}; a carga alta só vê a batida atual')
for _ln in _hl:
    if not _ln.strip(): continue
    _f = _ln.split('\t')
    try:
        if len(_f) not in (4, 10) or not _f[0].isdigit() or not all(x == '-' or x.isdigit() for x in _f[2:4]): raise ValueError
        if len(_f) == 10 and (not re.fullmatch(r'[A-Za-z0-9_-]{1,128}|-', _f[4]) or not all(x == '-' or x.isdigit() for x in _f[5:])): raise ValueError
        if not math.isfinite(float(_f[1])): raise ValueError   # inf/nan não é carga medida
        HIST.append((int(_f[0]), float(_f[1]), None if _f[2] == '-' else int(_f[2]), None if _f[3] == '-' else int(_f[3]),
                     tuple(_f[4:]) if len(_f) == 10 else _HIST_EXTRA_NONE))
    except ValueError:
        hist_bad += 1
if hist_bad: gaps.append(f'histórico de carga: {hist_bad} linha(s) ilegível(is) em {tilde(hist_p)} (ignoradas; a regravação as tira)')
if _l1 is not None:   # load não medido: nenhuma linha nova
    _extra = (self_sid if self_sid and re.fullmatch(r'[A-Za-z0-9_-]{1,128}', self_sid) else '-',) + _pulse_measure()
    HIST.append((now, _l1, int(cpu_total) if cpu_total else None, int(cpu_steal) if cpu_steal else None, _extra))
    # retenção por TEMPO (SAC-1344): 14 dias; o teto de linhas só protege de um relógio torto ou de um laço
    try: _hist_days = max(1, int(os.environ.get('BATON_HISTORY_DAYS') or 14))
    except ValueError: _hist_days = 14
    HIST = [h for h in HIST if h[0] >= now - _hist_days * 86400][-50000:]
    if hist_ok:
        _tmp = f'{hist_p}.tmp.{os.getpid()}'
        try:
            os.makedirs(state_dir, exist_ok=True)
            _fd = os.open(_tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, _HIST_MODE); os.fchmod(_fd, _HIST_MODE)
            with os.fdopen(_fd, 'w', encoding='utf-8') as _fh:
                for _e, _l, _t, _s, _x in HIST:
                    _fh.write(f'{_e}\t{_l:g}\t{"-" if _t is None else _t}\t{"-" if _s is None else _s}'
                              + ('' if _x is _HIST_EXTRA_NONE else '\t' + '\t'.join(_x)) + '\n')
            os.replace(_tmp, hist_p)
        except OSError as e:
            gaps.append(f'histórico de carga NÃO gravado ({tilde(hist_p)}): {e}')
            try: os.unlink(_tmp)
            except OSError: pass
# PODA DAS LINHAS DE FIM DE TURNO (SAC-1344): o hook Stop da batuta só acrescenta (append sob flock) em
# <estado>/turn-lines.tsv; quem poda para 14 dias é a batida, para o hook seguir O(1). Poda NO LUGAR (truncate sob o mesmo
# flock), nunca por rename: um hook que esperava a trava escreveria no arquivo velho, já desligado, e a linha sumiria.
# Linha cuja 3ª coluna (fim do turno) não é número fica (a poda não apaga o que não entende); falha vira lacuna dita.
def _prune_turn_lines():
    import fcntl
    tl_p = os.path.join(state_dir, 'turn-lines.tsv')
    try: days = max(1, int(os.environ.get('BATON_HISTORY_DAYS') or 14))
    except ValueError: days = 14
    cut = now - days * 86400
    try: fd = os.open(tl_p, os.O_RDWR)
    except FileNotFoundError: return
    except OSError as e: gaps.append(f'linhas de fim de turno NÃO podadas ({tilde(tl_p)}): {e}'); return
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        with os.fdopen(os.dup(fd), 'rb') as fh: raw = fh.read()
        keep, dropped = [], 0
        for ln in raw.splitlines(keepends=True):
            f = ln.split(b'\t')
            if len(f) > 2 and f[2].isdigit() and int(f[2]) < cut: dropped += 1
            else: keep.append(ln)
        if dropped:
            os.lseek(fd, 0, os.SEEK_SET); data = b''.join(keep)
            while data: data = data[os.write(fd, data):]
            os.ftruncate(fd, os.lseek(fd, 0, os.SEEK_CUR))
    except OSError as e:
        gaps.append(f'linhas de fim de turno NÃO podadas ({tilde(tl_p)}): {e}')
    finally:
        os.close(fd)
_prune_turn_lines()
drain_high, drain_min = False, 0
if _l1 is not None and _l1 >= drain_thr:
    def _near(j): return HIST[j][0] - HIST[j - 1][0] <= drain_gap   # a batida j-1 é recente o bastante para j
    _i = len(HIST) - 1
    while _i > 0 and HIST[_i - 1][1] >= drain_thr and _near(_i): _i -= 1
    _span = HIST[-1][0] - HIST[_i][0]
    drain_min = max(0, _span) // 60
    drain_high = _span >= drain_min_s
steal_pct = None   # o roubo entre a batida anterior e a atual; sem anterior, nada se diz
if _l1 is not None and len(HIST) >= 2 and None not in (HIST[-2][2], HIST[-2][3], HIST[-1][2], HIST[-1][3]):
    _dt, _ds = HIST[-1][2] - HIST[-2][2], HIST[-1][3] - HIST[-2][3]
    if _dt > 0 and _ds >= 0: steal_pct = 100.0 * _ds / _dt
# a fila parada: cada sinal entra nomeado
q_sig = []
_gpr = [p for p in prs if p['ci'] == 'green' and p['age'] is not None and p['age'] >= 1200]
if _gpr: q_sig.append('PR ' + ', '.join('#' + (re.search(r'\d+', p['ref']) or re.search('.+', p['ref'])).group(0) for p in _gpr))
head_measured = False
if prq_head:
    try:
        _hf = (open(prq_head, encoding='utf-8', errors='replace').readline().rstrip('\n').split('\t') + ['', '', ''])[:3]
        if _hf[1] in ('0', '1') and (_hf[0] == '-' or _hf[0].isdigit()):
            head_measured = True
            _falta = [x for x in _hf[2].split('|') if x.strip()]
            if _hf[0].isdigit() and _hf[1] == '1' and _falta and all(x.startswith('FALTA carga ') for x in _falta):
                q_sig.append(f'cabeça #{_hf[0]} FALTA carga')
    except OSError: pass
def _lease_dir():
    if os.environ.get('ONION_LOAD_LEASE_DIR'): return os.environ['ONION_LOAD_LEASE_DIR']
    _u = os.getuid(); _r = f'/run/user/{_u}'
    try:
        if os.path.isdir(_r) and os.stat(_r).st_uid == _u and os.access(_r, os.W_OK): return f'{_r}/onion-load-lease'
    except OSError: pass
    return f'/tmp/onion-load-lease-{_u}'
def _pid_alive(pid):
    try: os.kill(pid, 0); return True
    except ProcessLookupError: return False
    except PermissionError: return True   # existe, de outro usuário
    except (OSError, OverflowError): return False
lease_dir = _lease_dir(); lease_tickets = 0
try:
    for _n in os.listdir(lease_dir):
        if _n.startswith('queue.') and _n[6:].isdigit() and _pid_alive(int(_n[6:])): lease_tickets += 1
except OSError: pass
if lease_tickets: q_sig.append(f'{lease_tickets} bilhete(s) do lease')
DRAIN = None   # (load1, minutos, sinais, roubo %)
if drain_high and prq_head and not head_measured:
    gaps.append('cabeça da fila NÃO MEDIDA (pr-ready sem rc 0 ou 1): ela não conta como fila parada')
if drain_high:
    if not (prs_measured or head_measured):
        gaps.append('DRENAR NÃO MEDIDO: carga alta, mas a fila parada não foi medida (sem PRs do censo e sem a cabeça da fila); sem linha de ação')
    elif q_sig:
        DRAIN = (load1, drain_min, q_sig, steal_pct)
def drline(x):
    return (f'DRENAR: carga {x[0]} há {x[1]} min · fila parada ({" · ".join(x[2])})'
            + (f' · roubo de CPU {x[3]:.0f}% do provedor: drenar ajuda pouco, a alavanca é o OFFLOAD' if x[3] is not None and x[3] > 50 else ''))
OFFLOAD = None   # (card, título, rótulo, endereço)
routes_p = os.path.join(state_dir, 'offload-routes.tsv')
if DRAIN:
    _route = None
    try:
        for _ln in open(routes_p, encoding='utf-8', errors='replace'):
            if re.match(r'^\s*#', _ln): continue   # comentário só em linha inteira: «#ops» depois do TAB é endereço
            _rf = [x.strip() for x in _ln.rstrip('\n').split('\t')]
            if len(_rf) >= 2 and _rf[0] and _rf[1]: _route = (_rf[0], _rf[1]); break
    except FileNotFoundError: pass
    except OSError as e: gaps.append(f'rotas do OFFLOAD ilegíveis ({tilde(routes_p)}): {e}')
    if _route is None:
        warns.append(f'OFFLOAD sem rota declarada ({tilde(routes_p)})')
    elif not backlog_ok:
        gaps.append(f'OFFLOAD NÃO MEDIDO: backlog não medido ({bl_src}); sem card [core] pronto a escolher')
    else:
        _, _top = git('rev-parse', '--show-toplevel')
        _tops = {t for t in (real(_top) if _top else '', main_checkout) if t}
        _wt_txt = '\n'.join(l[len('worktree '):] if l.startswith('worktree ') else l[len('branch '):] for l in wtl.splitlines()
                            if l.startswith(('worktree ', 'branch '))).lower()
        def _off_busy(cid):
            """Por que o card não vai ao OFFLOAD (ciclo, sessão ou worktree), ou ''."""
            for _t in _tops:
                if os.path.isdir(os.path.join(_t, '.claude/sessions/_cycle', cid)): return '_cycle'
            _pat = re.compile(r'(?<![A-Za-z0-9-])' + re.escape(cid) + r'(?![0-9])', re.I)
            for _t in _tops:
                for _sf in glob.glob(os.path.join(glob.escape(_t), '.claude/sessions/*/STATE.md')) + glob.glob(os.path.join(glob.escape(_t), '.claude/sessions/*/context.md')):
                    try:
                        if _pat.search(open(_sf, encoding='utf-8', errors='replace').read()): return 'sessão'
                    except OSError: continue
            _pre, _, _num = cid.lower().partition('-')
            if _num and re.search(r'(?<![a-z0-9])' + re.escape(_pre) + r'-?' + re.escape(_num) + r'(?![0-9])', _wt_txt): return 'worktree'
            return ''
        _cands, _out = [], []
        _acted = {o[2] for o in DISPATCH} | {x[1] for x in LADDER_ACT}   # o que esta batida já despachou ou escalou
        for cid, title in BACKLOG.get('core', []):
            _why = 'despachado ou escalado nesta batida' if cid in _acted else 'épico com fatia aberta' if cid in _epics else 'recusado por esta sessão' if refused_by(cid, self_sid) else _off_busy(cid)
            if _why: _out.append(f'{cid} ({_why})')
            else: _cands.append((cid, title))
        _cands.sort(key=lambda c: (-CARD_EST.get(c[0], -1), CARD_PRIO.get(c[0], 0) or 9, c[0]))
        if _cands: OFFLOAD = (_cands[0][0], _cands[0][1], _route[0], _route[1])
        else: warns.append(f'OFFLOAD: rota «{_route[0]}» declarada, e nenhum card [core] pronto elegível'
                           + (f' (fora: {", ".join(_out)})' if _out else ''))
def ofline(x): return f'OFFLOAD: {x[0]} «{x[1]}» → {x[2]} ({x[3]}) · card inteiro, recibo do ciclo é local' + refby(x[0])
# ── CARIMBO DO ÚLTIMO PULSO (SAC-584 (c), 2026-11-29): o hook de fim de turno (.claude/hooks/stop-baton-dispatch-guard.sh)
# lê o que o pulso desta sessão exigiu. Medido na noite de 29/11: o /loop rodava e a sessão não fazia nada. Uma linha
# `pulse <epoch real> <sha>` e uma `dispatch <card>` por DESPACHAR, em <estado>/last-pulse-<sessão>.tsv (0600, escrita
# atômica). Sem sessão (--self nem CLAUDE_CODE_SESSION_ID) não há de quem carimbar: lacuna dita. O carimbo sem
# DESPACHAR também se grava: a batida nova apaga a exigência da velha.
# HÁ QUANTO TEMPO a sessão --self não roda a própria batida (KG-vps-517): o carimbo ANTERIOR, lido antes de regravar. Relógio
# real, como o do carimbo. Fora do sha: o número muda a cada batida.
beat_min, beat_line = None, 'batida desta sessão: NÃO MEDIDA (sem --self)'
if self_sid:
    try:
        with open(os.path.join(state_dir, f'last-pulse-{self_sid}.tsv'), encoding='utf-8') as _fh: _bf = _fh.readline().split('\t')
        beat_min = max(0, int(time.time()) - int(_bf[1])) // 60
        beat_line = f'batida anterior desta sessão: há {beat_min} min ({iso(_bf[1])})'
    except FileNotFoundError: beat_line = 'batida anterior desta sessão: nenhuma (sem carimbo)'
    except (OSError, ValueError, IndexError) as e: beat_line = f'batida anterior desta sessão: NÃO MEDIDA (carimbo ilegível: {type(e).__name__})'
def stamp_pulse(sha_v):
    if not self_sid:   # sem DESPACHAR não há exigência a carimbar; com ele, a falta é dita
        if DISPATCH or LADDER_ACT or DRAIN: gaps.append('carimbo do pulso NÃO gravado: sem --self (nem CLAUDE_CODE_SESSION_ID), o hook de fim de turno não lê o DESPACHAR, o DRENAR nem a escada')
        return
    if not re.fullmatch(r'[A-Za-z0-9_-]{1,128}', self_sid): gaps.append('carimbo do pulso NÃO gravado: id de sessão fora do formato'); return
    sp = os.path.join(state_dir, f'last-pulse-{self_sid}.tsv'); tmp = f'{sp}.tmp.{os.getpid()}'
    try:
        os.makedirs(state_dir, exist_ok=True)
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600); os.fchmod(fd, 0o600)
        with os.fdopen(fd, 'w', encoding='utf-8') as fh:
            fh.write(f'pulse\t{int(time.time())}\t{sha_v}\n')
            # SAC-1344: as medidas da batida, para a linha de fim de turno do hook (vagas, teto, cards prontos, agentes, colegas)
            fh.write('measure\t' + '\t'.join(_pulse_measure()) + '\n')
            for o in DISPATCH: fh.write(f'dispatch\t{o[2]}\t{str(o[3]).replace(chr(9), " ").replace(chr(10), " ")}\n')
            for x in LADDER_ACT: fh.write(f'escalate\t{x[0]}\t{x[1]}\t{x[4]}\n')
            if DRAIN: fh.write(f'drain\t{DRAIN[0]}\t{DRAIN[1]}\n')   # SAC-1293: o hook cobra o DRENAR e o OFFLOAD
            if OFFLOAD: fh.write('offload\t' + '\t'.join(str(v).replace(chr(9), ' ').replace(chr(10), ' ') for v in (OFFLOAD[0], OFFLOAD[2], OFFLOAD[3])) + '\n')
        os.replace(tmp, sp)
    except OSError as e:
        gaps.append(f'carimbo do pulso NÃO gravado ({tilde(sp)}): {e}')
        try: os.unlink(tmp)
        except OSError: pass
backlog_orphan = sorted(l for l in BACKLOG if not any(l in [str(x).lower() for x in s.get('labels', [])] for s in S.values()))

# ── trava do ciclo (SAC-577, peça A = SAC-589): o veredito do cycle-classify.sh por worktree; aviso, nunca bloqueio ──
cyc_tool = os.environ.get('BATON_CYCLE') or os.path.join(here, 'cycle-classify.sh')
try: cyc_age = int(os.environ.get('BATON_CYCLE_AGE_DAYS') or 7)
except ValueError: cyc_age = 7
# teto TOTAL da varredura (o refutador mediu 24,8 s nas 69 worktrees com carga ~10): passou dele, o resto é lacuna nomeada
cyc_deadline = time.monotonic() + 90
CYC, cyc_old, cyc_gone, cyc_n, cyc_measured, cyc_skip = [], 0, 0, 0, True, 0
if not os.path.isfile(cyc_tool):
    cyc_measured = False; gaps.append(f'trava do ciclo NÃO MEDIDA: {tilde(cyc_tool)} ausente — não é «ciclo ok»')
else:
    _wts = [real(ln[9:]) for ln in wtl.splitlines() if ln.startswith('worktree ')]
    # PARALELISMO LIMITADO (SAC-855): em série, 79 worktrees custavam 87-92 s (06/12) e o teto estourava. BATON_CYCLE_JOBS
    # workers (padrão 4: a máquina é compartilhada); o veredito se lê na ORDEM das worktrees, e o teto de 90 s vale para a
    # varredura inteira: a que não ficou pronta no prazo é lacuna nomeada, como antes.
    import concurrent.futures
    try: cyc_jobs = max(1, int(os.environ.get('BATON_CYCLE_JOBS') or 4))
    except ValueError: cyc_jobs = 4
    # PRÉ-FILTRO DE IDADE (SAC-855): a worktree sem sujeira com HEAD ≥ BATON_CYCLE_AGE_DAYS sairia do aviso de qualquer
    # jeito («por idade», abaixo). Medido em 06/12: 57 de 79. Duas leituras baratas (o %ct do HEAD, o mesmo carimbo do
    # critério, e o status com untracked=all, a mesma sujeira dele) poupam o critério inteiro; nada se descarta às cegas:
    # leitura falha = roda o critério. O preço declarado: a velha limpa cujo critério falharia não vira CYCLE_UNMEASURED.
    def _cyc_old_clean(_w):
        try:
            _ct = subprocess.run(['git', '-C', _w, 'log', '-1', '--format=%ct', 'HEAD'], capture_output=True, text=True, timeout=10)
            if _ct.returncode != 0 or not _ct.stdout.strip().isdigit() or (now - int(_ct.stdout.strip())) // 86400 < cyc_age: return False
            _st = subprocess.run(['git', '--no-optional-locks', '-C', _w, 'status', '--porcelain', '-z', '--untracked-files=all'], capture_output=True, timeout=10)
            return _st.returncode == 0 and not _st.stdout
        except (OSError, subprocess.TimeoutExpired): return False
    def _cyc_one(_w):
        if time.monotonic() > cyc_deadline: return 'late'
        if _cyc_old_clean(_w): return 'old-clean'
        try: return subprocess.run(['bash', cyc_tool, 'worktree', _w], capture_output=True, text=True, timeout=30)
        except subprocess.TimeoutExpired: return None
    _pool = concurrent.futures.ThreadPoolExecutor(max_workers=cyc_jobs)
    _futs = [_pool.submit(_cyc_one, _w) for _w in _wts]
    for _i, (_w, _fu) in enumerate(zip(_wts, _futs)):
        try: _r = _fu.result(timeout=max(0.0, cyc_deadline - time.monotonic()))
        except concurrent.futures.TimeoutError: _r = 'late'
        if _r == 'old-clean': cyc_skip += 1; continue
        if isinstance(_r, str):
            cyc_measured = False; gaps.append(f'trava do ciclo: teto de 90 s da varredura estourado, {len(_wts) - _i} worktree(s) NÃO medida(s) — não é «ciclo ok»')
            for _f2 in _futs[_i:]: _f2.cancel()
            break
        _f = _r.stdout.rstrip('\n').split('\t') if _r is not None and _r.returncode == 0 else []
        if len(_f) < 10:
            CYC.append(('CYCLE_UNMEASURED', _w, '-', f'critério rc {"timeout" if _r is None else _r.returncode}: não medido, não é «ciclo ok»')); continue
        cyc_n += 1
        v, _top, _br, _cls, _card, _sess, _he, _dirty, _ups, _why = _f[:10]
        if v == 'CYCLE_UNMEASURED': CYC.append((v, _w, _br, _why)); continue
        if v != 'CYCLE_IMPORTANT_NO_SESSION': continue
        try: _age_d = (now - int(_he)) // 86400
        except ValueError: _age_d = None
        if _dirty != 'yes' and _ups in ('gone', 'in-base'): cyc_gone += 1; continue   # já na base ou branch remota apagada: resíduo de worktree (decide-census), não frente
        if _dirty != 'yes' and _age_d is not None and _age_d >= cyc_age: cyc_old += 1; continue
        CYC.append((v, _w, _br, f'{_why} · card {_card} · HEAD há {"?" if _age_d is None else _age_d} d{" · com sujeira" if _dirty == "yes" else ""}'
                    f' · cura: /engineer:start <card> nesta worktree (ou `Trivial: <motivo>` no PR, se for leve)'))
    try: _pool.shutdown(wait=False, cancel_futures=True)
    except TypeError: _pool.shutdown(wait=False)   # Python < 3.9 não tem cancel_futures

# ── o que mudou: eventos datados depois de --since, e o sha do estado ───────────────────
events = []
if since_ts is not None:
    for s in sess_sorted:
        tag = s['name'] or s['sid'][:8]
        if s['started'] and s['started'] > since_ts: events.append(f'sessão nova: {tag} ({iso(s["started"])})')
        if s['cls'].startswith('IDLE') and s['act'] is not None and since_ts < s['act'] + idle_s <= now:
            events.append(f'ficou ociosa: {tag} → {s["cls"]} (desde {iso(s["act"] + idle_s)})')
    for a in asks:
        if a['since'] > since_ts: events.append(f'pergunta nova: {a["key"]} ({a["owner"]})')
    for pr in prs:
        if pr['age'] is not None and now - pr['age'] > since_ts: events.append(f'{pr["ref"]} se moveu (CI {pr["ci"]})')
# ── CPU por sessão dona, órfãos e /tmp (SAC-1137): lê o censo de <proc> que rodou em fundo. Nível 0: mede e informa,
# a cura sai como texto. Censo que falhou ou não rodou é lacuna dita, nunca «0%» nem «nenhum órfão».
def _envnum(k, d):
    try: return float(os.environ.get(k) or d)
    except ValueError: return float(d)
orphan_cpu, orphan_age = _envnum('BATON_ORPHAN_CPU_PCT', 50), _envnum('BATON_ORPHAN_AGE_S', 600)
PC = {}; pc_meta = None; tmp_acc = None; cpu_why = ''; tmp_why = ''; age_why = ''
_pc_rc = os.environ.get('BATON_PC_RC', '')
try: _pcl = open(os.environ.get('BATON_PC_FILE') or '', encoding='utf-8', errors='replace').read().splitlines()
except OSError as e: _pcl = []; cpu_why = tmp_why = f'saída do censo ilegível: {e}'
for ln in _pcl:
    f = ln.split('\t')
    if f[0] == 'meta' and len(f) >= 6: pc_meta = f
    elif f[0] == 'proc' and len(f) >= 9:
        try: PC[int(f[1])] = (int(f[2]), float(f[3]), float(f[4]) if f[4] else None, int(f[5]), f[6], f[7], f[8])
        except ValueError: pass
    elif f[0] == 'tmp' and len(f) >= 6: tmp_acc = f
    elif f[0] == 'gap' and len(f) >= 3:
        if f[1] == 'tmp': tmp_why = f[2]
        elif f[1] == 'age': age_why = f[2]
        else: cpu_why = f[2]
if _pc_rc != '0':
    _w = 'o teto de tempo venceu (timeout, rc 124)' if _pc_rc == '124' else f'o censo saiu rc {_pc_rc or "?"}'
    try: _w += ': ' + open(os.environ.get('BATON_PC_ERR') or '', encoding='utf-8', errors='replace').read().strip().splitlines()[-1][:160]
    except (OSError, IndexError): pass
    cpu_why = cpu_why or _w
    if tmp_acc is None: tmp_why = tmp_why or _w
cpu_measured = _pc_rc == '0' and pc_meta is not None and bool(PC) and not cpu_why
if not cpu_measured:
    cpu_why = cpu_why or 'o censo não trouxe a foto da janela'
    gaps.append(f'CPU por sessão e órfãos NÃO MEDIDOS ({cpu_why}): não é «0%» nem «nenhum órfão»')
if tmp_acc is None:
    gaps.append(f'/tmp acumulado NÃO MEDIDO ({tmp_why or "sem a linha do censo"}): não é «0»')
elif tmp_acc[3] != '1':
    # sem o número no texto: a lacuna entra no sha, e a contagem parcial muda a cada batida (o número vai na linha tmp_acc)
    gaps.append(f'/tmp acumulado lido PELA METADE ({tmp_acc[4]}: o teto de tempo venceu): a contagem é um piso, não o total')
CPU_S, cpu_total, cpu_out, ORPH, HEAVY = {}, 0.0, 0.0, [], []
if cpu_measured:
    sess_pid = {}
    for s in S.values():
        if s['cls'] != 'UNREACHABLE' and str(s.get('pid') or '').isdigit() and int(s['pid']) in PC: sess_pid[int(s['pid'])] = s['sid']
    all_sess_pids = {int(s['pid']) for s in S.values() if str(s.get('pid') or '').isdigit()}
    # órfão: pai 1 ou pai systemd (o subreaper do usuário), uid ≠ 0, fora de .service e dos daemonizadores. Medido em
    # 15/12: o passo longo que um agente lança com nohup (um `git commit` com o pre-commit e a bancada embaixo) também
    # fica com pai 1. Por isso o órfão pesa pela SUBÁRVORE (ele e os descendentes) e a cura pede à dona que confira antes.
    DAEMONS = {'mosh-server', 'tmux: server', 'systemd', '(sd-pam)', 'gpg-agent', 'ssh-agent', 'dbus-daemon'}
    _sysd = {p for p, v in PC.items() if v[4] == 'systemd'}
    _scwd = sorted(((s['cwd'], s) for s in S.values() if s['cwd'] and s['cls'] != 'UNREACHABLE'), key=lambda x: -len(x[0]))
    OMAP = {}
    for _pid, (ppid, cpu, age, uid, comm, cg, cwd) in sorted(PC.items()):
        if _pid == 1 or not (ppid == 1 or ppid in _sysd) or _pid in all_sess_pids: continue
        if uid == 0 or cg.endswith('.service') or comm in DAEMONS: continue
        rc_ = real(cwd) if cwd not in ('', '?') else ''
        own = next((s for c, s in _scwd if rc_ and (rc_ == c or rc_.startswith(c.rstrip('/') + '/'))), None)
        OMAP[_pid] = {'pid': _pid, 'cpu': 0.0, 'n': 0, 'age': age, 'comm': comm, 'cwd': cwd, 'own': own}
    for _pid, v in PC.items():
        cpu_total += v[1]; q, hops, own, orph = _pid, 0, None, None
        while q in PC and hops < 128:   # o ancestral mais próximo que é pid de sessão viva, ou um órfão
            if q in sess_pid: own = sess_pid[q]; break
            if q in OMAP: orph = OMAP[q]; break
            q = PC[q][0]; hops += 1
        if own:
            c = CPU_S.setdefault(own, [0.0, 0, 0.0]); c[0] += v[1]; c[1] += 1
        elif orph:
            orph['cpu'] += v[1]; orph['n'] += 1
            if orph['own']: CPU_S.setdefault(orph['own']['sid'], [0.0, 0, 0.0])[2] += v[1]
            else: cpu_out += v[1]
        else: cpu_out += v[1]
    for sid in sess_pid.values(): CPU_S.setdefault(sid, [0.0, 0, 0.0])
    # sessão viva sem pid no censo (sem pid na lista de peers, ou pid fora do <proc>): a árvore dela cai em «fora das
    # sessões». Dito, nunca omitido (revisor do pré-PR).
    _nopid = sorted(stag(s) for s in S.values() if s['cls'] != 'UNREACHABLE' and s['sid'] not in sess_pid.values())
    if _nopid: gaps.append(f'CPU NÃO MEDIDA por sessão para {len(_nopid)} sessão(ões) viva(s) sem pid no censo ({", ".join(_nopid)}): a CPU delas está em «fora das sessões»')
    if age_why: gaps.append(f'órfãos pesados NÃO JULGADOS ({age_why}): sem idade não há «pesado», e isso não é «0 pesados»')
    for o in OMAP.values():
        o['heavy'] = o['cpu'] >= orphan_cpu and o['age'] is not None and o['age'] >= orphan_age
        ORPH.append(o)
        if o['heavy']: HEAVY.append(o)
def oline(o):
    own = o['own']
    who = f'dona {own["name"] or own["sid"][:8]} ({os.path.basename(own["cwd"])})' if own else ('dona NÃO MEDIDA (cwd ilegível)' if o['cwd'] in ('', '?') else 'nenhuma sessão viva tem esse cwd')
    cure = (('a sessão dona confere se é passo dela (nohup legítimo); se não for, encerra: kill ' if own else
             'quem o lançou confere se é passo dele; se não for, encerra: kill ') + f'{o["pid"]} (o pulso não mata)')
    return (f'ORPHAN_HEAVY pid {o["pid"]} «{o["comm"]}» · CPU {o["cpu"]:.0f}% em {o["n"]} processo(s) da subárvore · '
            f'idade {int(mins(o["age"] or 0))}min · cwd {tilde(o["cwd"])} · {who}', cure)
pc_dt = pc_meta[1] if pc_meta else '?'; pc_ncpu = int(pc_meta[5]) if pc_meta and pc_meta[5].isdigit() else 0
# a soma não pode passar da capacidade: passou (mais de 15%), a aproximação do desconto falhou e isso se diz
if cpu_measured and pc_ncpu and cpu_total > pc_ncpu * 100 * 1.15:
    warns.append(f'CPU medida ({cpu_total:.0f}%) acima da capacidade ({pc_ncpu * 100}%): o desconto dos filhos colhidos falhou nesta janela; leia as % como aproximação')
# ── rascunhos por sessão e sobras de bancada (SAC-1647): lê o censo que rodou em fundo. Acima do limite, a leitura incompleta
# já basta para avisar («pelo menos»); abaixo dele, incompleta é lacuna, nunca «dentro do limite».
scr_lim, left_lim = _envnum('BATON_SCRATCH_LIMIT_MB', 5134), _envnum('BATON_LEFTOVER_LIMIT_MB', 5327)
ent_lim = _envnum('BATON_ENTRIES_LIMIT', 250000)   # KG-vps-954
MIB = 2 ** 20; SCR, LEFTO, sz_gaps, sz_end = {}, {}, {}, False
try: _szl = open(os.environ.get('BATON_SZ_FILE') or '', encoding='utf-8', errors='replace').read().splitlines()
except OSError: _szl = []
for ln in _szl:
    f = ln.split('\t')
    if f[0] == 'sess' and len(f) == 10: SCR[f[1]] = {'n': int(f[2]) / MIB, 'ok': f[3] == '1', 'at': int(f[4]), 'got': int(f[5]), 'all': int(f[6]), 'path': f[7], 'dirs': int(f[8]), 'c': int(f[9])}
    elif f[0] == 'left' and len(f) == 9: LEFTO[f[1]] = {'n': int(f[2]) / MIB, 'ok': f[3] == '1', 'at': int(f[4]), 'got': int(f[5]), 'all': int(f[6]), 'old': int(f[7]), 'c': int(f[8])}
    elif f[0] == 'gap' and len(f) >= 3: sz_gaps[f[1]] = f[2]
    elif f[0] == 'end': sz_end = True
_szrc = os.environ.get('BATON_SZ_RC', '')
if not sz_end or _szrc != '0':
    SCR, LEFTO = {}, {}; sz_gaps['scratch'] = sz_gaps['left'] = 'o teto de tempo venceu (timeout, rc 124)' if _szrc == '124' else f'o censo saiu rc {_szrc or "?"} sem terminar'
scr_measured, left_measured = 'scratch' not in sz_gaps, 'left' not in sz_gaps
def szn(x): return ('' if x['ok'] else 'pelo menos ') + (f'{x["n"] / 1024:.1f} GiB' if x['n'] >= 1024 else f'{x["n"]:.0f} MiB')
def szage(x): return f'medida há {int(mins(max(0, now - x["at"])))} min' + ('' if x['ok'] else f' (inteiras {x["got"]} de {x["all"]} subpastas)')
alert_p = os.path.join(state_dir, 'scratch-alert.json')
try: _al = json.load(open(alert_p, encoding='utf-8'))
except (OSError, ValueError, RecursionError): _al = {}
ALERT = {k: v for k, v in _al.items() if isinstance(v, list) and len(v) == 2 and type(v[0]) is int and 0 <= v[0] <= now + 300 and type(v[1]) is str} if isinstance(_al, dict) else {}
SCR_LIVE = [(s, SCR.get(s['sid'])) for s in sorted(S.values(), key=lambda s: s['sid']) if s['cls'] != 'UNREACHABLE' and s['host'] in ('', LOCAL_HOST)]
# rascunho em <raiz>/s/<id> (KG-vps-954): sem censo, a pasta só se conhece pelo último aviso provado, que fica
anon_measured = scr_measured and 'anon' not in sz_gaps
SCR_LIVE += [({'sid': k, 'name': 'não identificada', 'cwd': '-'}, SCR.get(k)) for k in sorted({k for k in SCR if k.startswith('s/')} | {k for k in ALERT if k.startswith('s/') and not anon_measured and 'noroot' not in sz_gaps})]
SCR_MISS = [s for s, x in SCR_LIVE if x is None or (not x['ok'] and x['n'] < scr_lim)]
left_n = sum(x['n'] for x in LEFTO.values()); left_ok = all(x['ok'] for x in LEFTO.values())
left_root = os.environ.get('BATON_SZ_ROOT') or '/tmp'
# entradas (KG-vps-954): rascunhos das sessões vivas mais sobras. Raiz de rascunho que não existe é zero; ilegível é falta de medida
ENT = [x for _, x in SCR_LIVE if x] + list(LEFTO.values()); ent_n = sum(x['c'] for x in ENT)
ent_measured = left_measured and (scr_measured or 'noroot' in sz_gaps)
ent_ok = ent_measured and 'anon' not in sz_gaps and all(x['ok'] for x in ENT) and ('noroot' in sz_gaps or all(x for _, x in SCR_LIVE))
def enttxt(): return ('' if ent_ok else 'pelo menos ') + f'{ent_n} entradas (arquivos e pastas) em rascunhos e sobras (limite {ent_lim:.0f}, provisório)'
def entline(): return (f'ENTRIES_OVER {left_root}: {enttxt()} · fora da conta: rascunho por projeto de sessão morta, sobra com menos de 6 h, pasta de outro prefixo, outra pasta da raiz de rascunhos e arquivo solto'
                       ' · efeito: a limpeza do /tmp na partida custa por entrada e segura os serviços · cura: cada sessão apaga o que criou; ninguém apaga pasta alheia (o pulso não apaga)')
def scrline(s, x): return (f'SCRATCH_OVER sessão dona {stag(s)} · {szn(x)} (limite {scr_lim / 1024:.1f} GiB) · {x["path"]}' + (f' (a maior de {x["dirs"]} pastas dela)' if x['dirs'] > 1 else '')
                           + f' · {szage(x)} · cura: ' + ('dona não identificada: confira de quem é o id antes de apagar' if s['sid'].startswith('s/') else 'a dona apaga as cópias que criou e não usa mais') + '; ninguém apaga pasta alheia (o pulso não apaga)')
def leftparts(): return ' · '.join(f'{k}*: {x["all"]} pasta(s), ' + (szn(x) if x['ok'] or x['n'] else 'tamanho NÃO MEDIDO') + (f', a mais velha com {(now - x["old"]) / 86400:.1f} d, {szage(x)}' if x['all'] else '') for k, x in LEFTO.items())
def leftline(): return (f'LEFTOVER_OVER sobras de bancada em {left_root}: {"" if left_ok else "pelo menos "}{left_n / 1024:.1f} GiB (limite {left_lim / 1024:.1f} GiB) · {leftparts()}'
                        ' · dona: o nome da pasta não diz · cura: cada sessão apaga as que a bancada dela deixou; ninguém apaga pasta alheia (o pulso não apaga)')
# o aviso só troca com medida que prove a troca: entra com o tamanho (inteiro ou «pelo menos») no limite, sai com medida inteira
# abaixo de 80% dele. Sem isso vale o último provado, com a hora dele. Assim censo morto e leitura cortada não mudam o sha.
def alert(key, x, lim, line):
    prev = ALERT.get(key)
    if x and (x['n'] >= lim or (prev and x['ok'] and x['n'] >= 0.8 * lim)): ALERT[key] = [now, line()]
    elif x and x['ok']: ALERT.pop(key, None)
    elif prev: return f'{prev[1]} · aviso mantido de {iso(prev[0])}: falta medida inteira que prove a saída'
    return ALERT[key][1] if key in ALERT else ''
_gone = {'n': 0, 'ok': True} if 'noroot' in sz_gaps else None   # sem a raiz não há rascunho a avisar
SCR_OVER = [(s['sid'], ln) for s, x in SCR_LIVE for ln in [alert(s['sid'], x or _gone, scr_lim, lambda: scrline(s, x))] if ln]
left_over = alert('/left', {'n': left_n, 'ok': left_ok} if left_measured else None, left_lim, leftline)
ent_over = alert('/entries', {'n': ent_n, 'ok': ent_ok} if ent_measured else None, ent_lim, entline)
_keep = {s['sid'] for s, _ in SCR_LIVE} | {'/left', '/entries'}
ALERT = {k: v for k, v in ALERT.items() if k in _keep or (v[0] > now - 14 * 86400 and not k.startswith('s/'))}   # a pasta s/* apagada leva o aviso dela
if ALERT != _al:
    _t = f'{alert_p}.tmp.{os.getpid()}'
    try:
        os.makedirs(state_dir, exist_ok=True)
        _fd = os.open(_t, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600); os.fchmod(_fd, 0o600)
        with os.fdopen(_fd, 'w', encoding='utf-8') as fh: json.dump(ALERT, fh)
        os.replace(_t, alert_p)
    except OSError as e: sz_gaps['alert'] = str(e.strerror)
state = {'s': sorted((s['sid'], s['cls'], len(s['queue'])) for s in S.values()),
         'pr': sorted((p['ref'], p['ci'], p['stopped']) for p in prs), 'wt': sorted((t['ref'], t['path'], t['stopped']) for t in threads),
         'sig': sorted(f"{r.get('ref')}|{r.get('label')}" for r in signals), 'ask': sorted(a['key'] for a in asks if a['live']), 'busy': 'OCUPADO' in load_line,
         'measured': [prs_measured, signals_measured, asks_measured, park_st],
         'cp': len(checkpoints), 'gaps': sorted(gaps), 'cfg': sorted(c for c, _, _ in CFG),
         'ag': sorted((a['sid'], a['aid'], a['cls']) for a in AG if a['cls'] in AG_ALERT), 'ag_n': [acnt[c] for c in AG_ALERT],
         'pc': sorted((p['id'], p['cls'], p['owner']) for p in PIECES), 'rs': sorted(RS),
         'hy': sorted((h[0], h[1]['sid'] if h[1] else '', h[1]['name'] if h[1] else '') for h in HY),
         'of': sorted((o[0], o[2], o[4], o[6]) for o in OFFERS), 'dp': sorted((o[0], o[2]) for o in DISPATCH),
         'esc': sorted((x[0], x[1], x[4]) for x in LADDER), 'dec': sorted(x[0] for x in STALLED), 'ep': sorted(STUCK),
         'dr': sorted(DRAIN[2]) if DRAIN else None, 'off': [OFFLOAD[0], OFFLOAD[2]] if OFFLOAD else None,
         'cyc': sorted((c[0], c[1], c[2]) for c in CYC), 'cyc_m': cyc_measured,
         'al': sorted((x[0], x[1]) for x in ALARM_ACT), 'al_m': alarms_measured,
         'wm': sorted(s['sid'] for s, _ in WAIT_ACT),   # SAC-1685: quem espera; o tempo de espera não entra, que muda toda batida
         # KG-vps-695: a FAIXA do dono entra (a batida fala quando ele muda de faixa); a contagem e a idade não, que mudam a toda
         # hora. Só warn e over: a leitura que falha não acorda a batida por quem estava dentro da faixa.
         'wb': sorted((w[0], wip_band(w[1])) for w in WIP_ALERT),
         'po': sorted(o['pid'] for o in HEAVY), 'po_m': cpu_measured,
         'sz': [sorted(sid for sid, _ in SCR_OVER), bool(left_over), bool(ent_over)],   # SAC-1647: quem está no aviso, nunca o tamanho nem a falta de medida
         }   # SAC-1137: o órfão pesado muda o sha; a % de CPU não (ruído)
sha = hashlib.sha256(json.dumps(state, sort_keys=True, ensure_ascii=False).encode()).hexdigest()[:16]
# ── HISTÓRICO DA FAIXA (KG-vps-695): a fase 2 se decide por uma semana desta medida, então ela fica gravada. Depois do sha: a
# falha de gravação sai como lacuna, sem mudar o sha nem o rc. A trava é própria (.lock): duas sessões batem ao mesmo tempo.
wip_hist_p, wip_hist_fail = os.path.join(state_dir, 'wip-history.tsv'), False
def _wip_rows():
    clean = lambda v: ' '.join(str(v).split())
    if wip_cls == 'UNMEASURED': rows = [('-', '-', 'unmeasured', '-', '-')]
    elif not WIP: rows = [('-', 0, 'ok', 0, 0)]   # as duas fontes lidas e nada em andamento: zero medido
    else:
        rows, seen_all = [], backlog_ok and slots is not None and _l1 is not None and not ladder_note.startswith('NÃO MEDIDA')
        for w in WIP:
            b = wip_band(w[1])   # leitura parcial é piso: quem parece em warn pode estar em over, e zero ali seria falso
            held, _, free = wip_hold(w[0]) if b == 'over' else (0, None, 0)   # dentro da faixa o teto não segura nada
            rows.append((clean(w[0]), w[1], b) + ((held, free) if wip_cls == 'MEASURED' and (b != 'over' or seen_all) else ('-', '-')))
    return ['\t'.join(str(v) for v in (now, *x, wip_cls, self_sid)) for x in rows]
def record_wip():
    global wip_hist_fail
    import fcntl
    if wip_off or not self_sid: return
    tmp, lk = f'{wip_hist_p}.tmp.{os.getpid()}', None
    try:
        if not re.fullmatch(r'[A-Za-z0-9_-]{1,128}', self_sid): raise OSError('id de sessão fora do formato')
        os.makedirs(state_dir, exist_ok=True)
        lk = os.open(wip_hist_p + '.lock', os.O_WRONLY | os.O_CREAT, 0o600)
        for _try in range(30):   # até 3 s; o trecho sob a trava leva milissegundos
            try: fcntl.flock(lk, fcntl.LOCK_EX | fcntl.LOCK_NB); break
            except BlockingIOError: time.sleep(0.1)
        else: raise OSError('trava ocupada por mais de 3 s')
        try:
            with open(wip_hist_p, encoding='utf-8', errors='replace') as fh: old = [x for x in fh.read().split('\n') if x]
        except FileNotFoundError: old = []
        good = [x for x in old if re.fullmatch(r'[0-9]{1,12}(\t[^\t]+){7}', x)]
        if len(good) != len(old): gaps.append(f'histórico da faixa: {len(old) - len(good)} linha(s) torta(s) em {tilde(wip_hist_p)} (a regravação as tira)')
        try: days = max(1, int(os.environ.get('BATON_HISTORY_DAYS') or 14))
        except ValueError: days = 14
        keep = [x for x in good if int(x.split('\t', 1)[0]) >= now - days * 86400] + _wip_rows()
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600); os.fchmod(fd, 0o600)
        with os.fdopen(fd, 'w', encoding='utf-8') as fh: fh.write('\n'.join(keep) + '\n')
        os.replace(tmp, wip_hist_p)
    except OSError as e:
        wip_hist_fail = True; gaps.append(f'histórico da faixa NÃO gravado ({tilde(wip_hist_p)}): {e}')
        try: os.unlink(tmp)
        except OSError: pass
    finally:
        if lk is not None: os.close(lk)
# SAC-1647: depois do sha, porque a leitura incompleta vai e vem conforme a carga e não pode acordar a batida sozinha
if not scr_measured: gaps.append(f'tamanho dos rascunhos por sessão NÃO MEDIDO ({sz_gaps["scratch"]}): não é «dentro do limite»')
elif SCR_MISS: gaps.append(f'rascunhos NÃO MEDIDOS por inteiro em {len(SCR_MISS)} sessão(ões) viva(s) ou pasta(s) sem dona ({", ".join(stag(s) for s in SCR_MISS)}): não é «dentro do limite»; a próxima batida tenta de novo, e a subpasta que não cabe no tempo da batida fica em «pelo menos N»')
if 'anon' in sz_gaps: gaps.append(f'rascunhos sem dona identificada NÃO MEDIDOS ({sz_gaps["anon"]}): não é «dentro do limite»')
if not left_measured: gaps.append(f'tamanho das sobras de bancada NÃO MEDIDO ({sz_gaps["left"]}): não é «0»')
elif not left_ok: gaps.append('sobras de bancada medidas PELA METADE: o tamanho é um piso; a próxima batida tenta de novo, e a pasta que não cabe no tempo da batida fica em «pelo menos N»')
if 'cache' in sz_gaps: gaps.append(f'tamanho dos rascunhos: {sz_gaps["cache"]}; a próxima batida mede tudo de novo')
if 'alert' in sz_gaps: gaps.append(f'aviso dos rascunhos NÃO gravado ({tilde(alert_p)}: {sz_gaps["alert"]}): sem medida nova, ele some na próxima batida')
record_wip()
stamp_pulse(sha)   # depois do sha: a lacuna do carimbo sai na saída, mas não muda o sha (não cala nem acorda a batida sozinha)
# «sem mudança» só quando o sha BATE (achado do refutador, 2026-11-12): com só --since, uma sessão que caiu ou um PR que
# ficou vermelho sem evento datado passava calado. Sem --last-sha não há base, e a batida fala.
# oferta pendente NÃO deixa a batida calar (SAC-508): sessão ociosa com card pronto é exatamente o que o /loop quer ver
changed = (not last_sha) or last_sha != sha or bool(events) or bool(OFFERS) or bool(LADDER_ACT)   # a escada exigida acorda a batida como a oferta
# alarme local aberto também não deixa a batida calar (SAC-615): enquanto ele existir, a batida fala, também no --quiet
changed = changed or bool(ALARM_ACT)
# sessão presa à espera do maestro também não deixa a batida calar (SAC-1685)
changed = changed or bool(WAIT_ACT)
# órfão pesado também não deixa a batida calar (SAC-1137): enquanto ele comer CPU, a batida fala
changed = changed or bool(HEAVY)
# o DRENAR (e o OFFLOAD, que só sai com ele) também não deixa a batida calar (SAC-1293)
changed = changed or bool(DRAIN)
# o card decidido e parado também não deixa a batida calar, com qualquer carga (KG-vps-517)
changed = changed or bool(STALLED)
# comentário não lido também não: calar seria dizer «nada decidido» sem ter lido
changed = changed or bool(decided_unread)

# ── --record (SAC-509, desligado por padrão): uma linha por sessão medida em <estado>/pulses.tsv ─────────
if record == '1':
    rec_p = os.path.join(state_dir, 'pulses.tsv'); offered = {o[5] for o in OFFERS}
    try:
        os.makedirs(state_dir, exist_ok=True)
        new = not os.path.exists(rec_p)
        fd = os.open(rec_p, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
        os.fchmod(fd, 0o600)   # a ACL padrão do diretório vence o modo do open (medido no cache do backlog)
        with os.fdopen(fd, 'a', encoding='utf-8') as fh:
            # fila (grafo/perguntas/PRs) e backlog (cards) em colunas separadas: a grandeza «horas ociosas com trabalho
            # pronto» não pode somar o backlog de quem não pode pegá-lo (PARKED, UNREACHABLE saem com backlog 0)
            if new: fh.write('epoch\tsha\tsession\tclass\tidle_min\tqueue\tbacklog\toffer\taccepted\n')
            for s in sess_sorted:
                reach = s['cls'] not in ('PARKED', 'UNREACHABLE', 'PARK_UNMEASURED')
                fh.write('\t'.join(str(x).replace('\t', ' ') for x in (now, sha, stag(s), s['cls'], '' if s['idle_for'] is None else mins(s['idle_for']),
                         len(s['queue']), len(s.get('backlog', [])) if reach else 0, 'yes' if s['sid'] in offered else 'no', '-')) + '\n')
        warns.append(f'--record: {len(sess_sorted)} linha(s) em {tilde(rec_p)} («accepted» sai «-»: o pulso não vê a aceitação)')
    except OSError as e:
        gaps.append(f'--record NÃO gravou ({tilde(rec_p)}): {e}')

def tsvc(x): return str(x).replace('\t', ' ').replace('\n', ' ')
# o --diary (SAC-1261) grava as MESMAS linhas do --tsv num arquivo para o diary-beat.sh, no MESMO pulso, sem uma 2ª
# rodada de ~37 s: o stdout é desviado para o arquivo só durante o bloco. O bloco do --tsv segue intacto, byte a byte.
_tsv_out = '' if fmt == '--tsv' else os.environ.get('BATON_TSV_OUT', '')
_real_stdout = sys.stdout
if _tsv_out:
    try:
        sys.stdout = open(_tsv_out, 'w', encoding='utf-8')
    except OSError as e:
        print(f'baton-pulse --diary: o TSV para o diário NÃO foi gravado: {e}', file=sys.stderr); _tsv_out = ''
if fmt == '--tsv' or _tsv_out:
    # SAC-1521: a 9ª coluna (host) é opcional e só o cabeçalho e a linha `session` a trazem; toda outra linha segue com as 8
    # colunas de sempre (o leitor por coluna lê a ausente como vazia: o adaptador da cena, o awk e o diary-beat).
    print('kind\tref\tclass\trepo\tidle_min\tqueue\tsource\tdetail\thost')
    for x in STALLED: print('\t'.join(tsvc(v) for v in ('decided_stalled', x[0], 'DECIDED_STALLED', x[4], x[3] * 60, '', 'task-manager', sline(x))))
    for o in DISPATCH: print('\t'.join(tsvc(x) for x in ('dispatch', o[2], o[4], o[0], '', '', o[1], dline(o))))
    if DRAIN: print('\t'.join(tsvc(x) for x in ('drain', '-', 'DRAIN', '-', DRAIN[1], '', 'load-history', drline(DRAIN))))
    if OFFLOAD: print('\t'.join(tsvc(x) for x in ('offload', OFFLOAD[0], OFFLOAD[2], OFFLOAD[3], '', '', 'offload-routes', ofline(OFFLOAD))))
    for x in LADDER: print('\t'.join(tsvc(v) for v in ('escalate', x[1], x[0], x[4], '', '', f'P{x[3] or "-"}', lline(x))))
    for s in sess_sorted:
        print('\t'.join(tsvc(x) for x in ('session', s['sid'], s['cls'], os.path.basename(s['cwd']), '' if s['idle_for'] is None else mins(s['idle_for']),
              len(s['queue']), '+'.join(s['src']), f'{s["name"]} · {s["note"]} · rótulo {"/".join(s["labels"]) or "—"}' + (f' · batuta-de-projeto: {"sim" if s["grant"][1] else "não"} ({s["grant"][0]}, por {s["grant"][2]})' if s.get('grant') else '') + f' · fila: {"; ".join(s["queue"]) or "—"}' + f' · backlog: {"; ".join(c for c, _ in s.get("backlog", [])) or "—"}', s['host'])))
    for o, v in sorted(orphan_queue.items()): print(f'orphan_queue\t{tsvc(o)}\t-\t-\t\t{len(v)}\tgrafo\t' + tsvc('; '.join(n for _, n, _ in v)))
    for p in prs: print('\t'.join(tsvc(x) for x in ('pr', p['ref'], 'CI_' + p['ci'].upper().replace(' ', '_'), p['branch'], '' if p['age'] is None else mins(p['age']), '', 'decide-census', p['state'])))
    for t in threads: print('\t'.join(tsvc(x) for x in ('thread', t['ref'], 'STOPPED' if t['stopped'] else 'MOVING', t['path'], '', '', 'decide-census', f'{t["label"]} · {t["state"]} · {t["actor"]}')))
    for a in AG: print('\t'.join(tsvc(x) for x in ('agent', a['aid'], a['cls'], a['sid'], '', '', a['rel'], f'{a["desc"] or "—"} · {a["note"]} · pendente: {a["cmd"] or "—"}')))
    for p in PIECES: print('\t'.join(tsvc(x) for x in ('piece', p['id'], p['cls'], os.path.basename(str(p['lp'] or '')), '', '', p['osrc'],
              f'dono {p["owner"]} · sponsor {p["sponsor"] or "—"} · {p["note"]}' + (f' · arranque: {p["card"]}' if p['card'] else ''))))
    for c, p, note, cure in HY: print('\t'.join(tsvc(x) for x in ('hygiene', p['sid'] if p else '-', c, os.path.basename(p['cwd']) if p else '-', '', '', '/proc',
              f'{note} · cura: {cure}')))
    for c, w, b, note in CYC: print('\t'.join(tsvc(x) for x in ('cycle', b, c, w, '', '', 'cycle-classify', note)))
    for r in signals: print(f'signal\t{tsvc(r.get("ref"))}\t-\t-\t\t\tdecide-census\t{tsvc(r.get("label"))}')
    for x in ALARMS: print('\t'.join(tsvc(v) for v in ('alarm', x[0], x[1], '-', '', '', 'alarms', x[2])))
    if not alarms_measured: print('alarm\t-\tUNMEASURED\t-\t\t\talarms\t' + tsvc(alarm_dir))
    print(f'maestro\tasks\t-\t-\t\t{sum(1 for a in asks if a["live"])}\tmaestro-ask\tvencidas {sum(1 for a in asks if not a["live"])}')
    print(f'maestro\tseal_candidates\t-\t-\t\t{len(seals)}\tdecide-census\tcheckpoints {len(checkpoints)} · nós open owner:maestro {len(owned.get("maestro", []))}')
    print(f'load\t-\t-\t-\t\t\t/proc/loadavg+lease\t{tsvc(load_line)}')
    # SAC-1137: CPU por sessão (queue = % inteira da janela), órfãos (pesados um a um) e o /tmp acumulado
    if cpu_measured:
        print(f'cpu\tmachine\tMEASURED\t-\t\t{cpu_total:.0f}\t/proc Δ{pc_dt}s\t' + tsvc(f'total {cpu_total:.0f}% de {pc_ncpu * 100}% · fora das sessões {cpu_out:.0f}%'))
        for sid, (c, n, oc) in sorted(CPU_S.items(), key=lambda kv: -(kv[1][0] + kv[1][2])):
            s = S[sid]; print('\t'.join(tsvc(x) for x in ('cpu', sid, 'MEASURED', os.path.basename(s['cwd']), '', f'{c + oc:.0f}', f'/proc Δ{pc_dt}s',
                  f'{c:.1f}% em {n} processo(s) da árvore + {oc:.1f}% em órfãos pelo cwd · {s["name"] or "—"}')))
        print(f'proc_orphan\t-\t{"MEASURED" if not age_why else "AGE_UNMEASURED"}\t-\t\t{len(ORPH)}\t/proc\t' + tsvc(f'pesados {len(HEAVY) if not age_why else "NÃO JULGADOS (sem idade)"} (CPU ≥ {orphan_cpu:g}% e idade ≥ {orphan_age:g}s)'))
        for o in HEAVY:
            ln, cure = oline(o)
            print('\t'.join(tsvc(x) for x in ('proc_orphan', o['pid'], 'ORPHAN_HEAVY', os.path.basename(o['own']['cwd']) if o['own'] else '-', int(mins(o['age'] or 0)), f'{o["cpu"]:.0f}', '/proc', f'{ln} · cura: {cure}')))
    else:
        print('cpu\t-\tUNMEASURED\t-\t\t\t/proc\t' + tsvc(cpu_why))
        print('proc_orphan\t-\tUNMEASURED\t-\t\t\t/proc\t' + tsvc(cpu_why))
    if tmp_acc is None: print('tmp_acc\t-\tUNMEASURED\t-\t\t\t-\t' + tsvc(tmp_why or 'sem a linha do censo'))
    else: print('\t'.join(tsvc(x) for x in ('tmp_acc', tmp_acc[4], 'MEASURED' if tmp_acc[3] == '1' else 'PARTIAL', '-', '', tmp_acc[1], 'diretórios ' + tmp_acc[4] + '/tmp.*', f'com mais de {tmp_acc[5]} d: {tmp_acc[2]} · cura da origem: SAC-1136')))
    # SAC-1647: queue = MiB; age_min = idade da medida
    if not scr_measured: print('scratch\t-\tUNMEASURED\t-\t\t\t-\t' + tsvc(sz_gaps['scratch']))
    _ov = dict(SCR_OVER)
    for s, x in SCR_LIVE:
        if not scr_measured and s['sid'] not in _ov: continue
        c = 'OVER' if s['sid'] in _ov else 'UNMEASURED' if x is None or not (x['ok'] or x['n']) else 'OK' if x['ok'] else 'PARTIAL'
        has = x is not None and (x['ok'] or x['n'] > 0)
        print('\t'.join(tsvc(v) for v in ('scratch', s['sid'], c, os.path.basename(s['cwd']), int(mins(max(0, now - x['at']))) if has else '', f'{x["n"]:.0f}' if has else '',
              x['path'] if x else '-', _ov[s['sid']] if c == 'OVER' else 'NÃO MEDIDO: fora da lista de peers, ilegível ou fora do tempo desta batida' if c == 'UNMEASURED' else f'{szn(x)} · {szage(x)}')))
    if left_measured or left_over: print('\t'.join(tsvc(v) for v in ('leftover', left_root, 'OVER' if left_over else 'OK' if left_ok else 'PARTIAL', '-', '', f'{left_n:.0f}' if left_measured else '', 'tmp.*+onion-bench.*', left_over or leftparts())))
    else: print('leftover\t-\tUNMEASURED\t-\t\t\t-\t' + tsvc(sz_gaps['left']))
    # KG-vps-954: queue = entradas
    if ent_measured or ent_over: print('\t'.join(tsvc(v) for v in ('tmp_entries', left_root, 'OVER' if ent_over else 'OK' if ent_ok else 'PARTIAL', '-', '', ent_n if ent_measured else '', 'rascunhos+tmp.*+onion-bench.*', ent_over or enttxt())))
    else: print('tmp_entries\t-\tUNMEASURED\t-\t\t\t-\t' + tsvc(sz_gaps.get('left') or sz_gaps.get('scratch')))
    print(f'config_dirs\t-\t-\t-\t\t{len(CFG)}\t{tsvc(cfg_src)}\t' + tsvc(', '.join(tilde(c) for c, _, _ in CFG) or '—'))
    print(f'backlog\t-\t{"MEASURED" if backlog_ok else "UNMEASURED"}\t-\t\t{sum(len(v) for v in BACKLOG.values())}\t{tsvc(bl_src + bl_local_desc)}\t'
          + tsvc(f'prontos por dono: {", ".join(f"{k} {len(v)}" for k, v in sorted(BACKLOG.items())) or "—"} · fora de estado pronto: {backlog_skipped} · espera declarada: cards {backlog_wait}, nós {node_wait} · adiantáveis: {len(ADV)} · dono sem sessão: {", ".join(backlog_orphan) or "—"}'))
    # KG-98: a linha «-» é o total de cards distintos (o de dois donos conta uma vez); as outras são por dono. idle_min = idade do mais antigo
    print(f'wip\t-\t{wip_cls}\t-\t\t{"" if wip_cls == "UNMEASURED" else len(WIP_CARDS)}\ttask-manager\t{tsvc(wip_line)}')
    for w in WIP: print('\t'.join(tsvc(v) for v in ('wip', w[0], wip_cls, '-', '' if w[5] is None else w[5] // 60, w[1], 'task-manager',
                        f'sem atualização há mais de {WIP_STALE_DAYS} d: {wip_stale_txt(w)} · mais antigo: {wip_old_txt(w)}{wip_band_tsv(w)}')))
    print(f'agent_slots\t{tsvc(self_sid[:8] if self_sid else "-")}\t{"MEASURED" if slots is not None else "UNMEASURED"}\t-\t\t{"" if slots is None else slots}\tAGENT_CAP_DEFAULT\t{tsvc(slots_note)}')
    print(f'decided_scan\t-\t{"MEASURED" if backlog_ok and not decided_unread else "PARTIAL"}\t-\t\t{len(STALLED)}\ttask-manager\t{tsvc(decided_line)}')
    print(f'self_beat\t{tsvc(self_sid or "-")}\t{"UNMEASURED" if beat_min is None else "MEASURED"}\t-\t{"" if beat_min is None else beat_min}\t\tlast-pulse\t{tsvc(beat_line)}')
    for o in OFFERS: print('\t'.join(tsvc(x) for x in ('offer', o[2], o[4], o[0], '', '', o[1], o[3] + (f' · adiantável (prevista {o[6]})' if o[6] else '') + fonte(o[2]))))
    for c in sorted(REFUSED): print(f'refused\t{tsvc(c)}\tREFUSED_UNTIL\t-\t\t\trefusals\taté {iso(REFUSED[c])}')
    for (c, b), (u, w) in sorted(REF.items()):
        if b != self_sid: print(f'refused\t{tsvc(_real_id.get(c, c))}\tREFUSED_BY_OTHER\t{tsvc(b)}\t\t\trefusals\t{tsvc(refby(c).removeprefix(" · "))}')
    for c in STUCK: print(f'epic\t{tsvc(c)}\tNO_EXECUTABLE_SLICE\t-\t\t\ttask-manager\t{tsvc(stuck_line(c))}')
    for c in EPICS: print(f'epic\t{tsvc(c)}\tOPEN_SLICE\t-\t\t\ttask-manager\tépico com fatia aberta: a oferta vai à fatia')
    print(f'stale_beacons\t-\t-\t-\t\t{len(stale_traces)}\tfarol\trastro fora do TTL, sem peer')
    for e in events: print(f'change\t-\t-\t-\t\t\tsince\t{tsvc(e)}')
    for g in gaps: print(f'gap\t-\t-\t-\t\t\t-\t{tsvc(g)}')
    for w in warns: print(f'warn\t-\t-\t-\t\t\t-\t{tsvc(w)}')
    # a medida das sessões como DADO de máquina (SAC-615): o --snapshot lê esta linha (nunca a prosa das lacunas) para
    # gravar o retrato degradado (rc=3). DEGRADED = sem a lista de peers do harness ou com a parada por ordem ilegível.
    _sm_why = [w for w, bad in (('lista de peers não lida', not peers_ok), ('parada por ordem ilegível', park_unknown)) if bad]
    print(f'measure\tsessions\t{"DEGRADED" if _sm_why else "MEASURED"}\t-\t\t\t-\t' + tsvc('; '.join(_sm_why) or '—'))
    print(f'sha\t{sha}\t-\t-\t\t\t-\t{"changed" if changed else "unchanged"}')
    if not _tsv_out:
        sys.exit(0)
    sys.stdout.close(); sys.stdout = _real_stdout

head = f'baton-pulse · {iso(now)} · sha {sha}'
cls_line = (' · '.join(f'{c} {cnt[c]}' for c in CLASSES)) if sessions_measured else 'sessões NÃO MEDIDAS (nenhuma fonte legível): não é zero'
# DESPACHAR vem no topo, em todo formato; só o DECIDIDO E PARADO sai antes dele (SAC-584, KG-vps-517)
if fmt != '--tsv':
    for x in WAIT_ACT: print(wline(x))   # SAC-1685: antes de tudo, porque só ele destrava
    _held = [x for x in STALLED if quiet and refused_by(x[0], self_sid)]   # KG-vps-554: já tem dono e prazo no registro; resume, não cala
    if _held: print(f'DECIDIDO E PARADO, com prazo no registro: {len(_held)} ({", ".join(x[0] for x in _held)}) · o primeiro volta em {iso(min(REF[(x[0].upper(), self_sid)][0] for x in _held))}')
    for x in STALLED:
        if x not in _held: print(sline(x))   # KG-vps-517: a decisão do maestro vem antes da oferta
    for o in DISPATCH: print(dline(o))
    if DRAIN: print(drline(DRAIN))   # SAC-1293: junto com o DESPACHAR, antes de tudo
    if OFFLOAD: print(ofline(OFFLOAD))
    for x in LADDER_ACT: print(lline(x))
    if refused_line and not (quiet and not changed): print(refused_line)   # KG-vps-554: na batida calada, vai na linha única
    if others_line and not (quiet and not changed): print(others_line)
ag_line = ('subagentes: ' + ' · '.join(f'{c} {acnt[c]}' for c in AORD)) if agents_measured else 'subagentes NÃO MEDIDOS'
if quiet and not changed:
    unm = ' · '.join(x for x, ok in (('⚠️ PRs NÃO medidos', prs_measured), ('⚠️ sinais NÃO medidos', signals_measured),
                                       ('⚠️ perguntas NÃO medidas', asks_measured), ('⚠️ parada NÃO medida', not park_unknown)) if not ok)
    if not backlog_ok: unm = (unm + ' · ' if unm else '') + '⚠️ backlog NÃO medido'
    if not ((scr_measured or 'noroot' in sz_gaps) and left_measured): unm = (unm + ' · ' if unm else '') + '⚠️ tamanho dos rascunhos NÃO medido'
    if wip_hist_fail: unm = (unm + ' · ' if unm else '') + '⚠️ histórico da faixa NÃO gravado'
    print(f'{head} · sem mudança (sha igual ao --last-sha' + (f', nenhum evento desde {iso(since_ts)}' if since_ts is not None else '') + f') · {cls_line} · {ag_line} · {pc_line} · {hy_line} · {beat_line}' + ('' if wip_off else f' · {wip_line}') + (f' · {wip_band_short}' if wip_band_short else '') + (f' · {refused_line}' if refused_line else '') + (f' · {others_short}' if others_short else '') + (f' · {unm}' if unm else ''))
    sys.exit(0)
print(f'# {head}')
print(f'fontes: peers={peers_src} · farol={beacon_desc} · repos={len(repos)} · transcript={"stat de " + proj_dir if proj_ok else "não medido"} · '
      f'em voo=decide-census rc {dc_rc} · perguntas={ask_dir} · parked={park_p}{" (" + str(len(park_rows)) + " linha(s))" if park_rows is not None else (" (ausente: ninguém parado por ordem)" if park_st == "absent" else " (" + park_st + ": NÃO MEDIDO)")} · '
      f'rótulos={own_p if own_rows is not None else ("derivados" if own_st == "absent" else "derivados (" + own_st + ")")} · ociosa após {idle_min}min · papel={role or "?"}')
print(f'backlog: {sum(len(v) for v in BACKLOG.values())} card(s) pronto(s) com dono ({bl_src}{bl_local_desc}) · espera declarada: cards {backlog_wait}, nós {node_wait} · adiantáveis: {len(ADV)}' if backlog_ok else f'backlog: NÃO MEDIDO ({bl_src}) · espera declarada nos nós: {node_wait} · nós adiantáveis: {len(ADV)}')
print(decided_line)
if epic_line: print(epic_line)
for c in STUCK: print(stuck_line(c))
print(beat_line)
print(slots_note)
print(f'pastas de config extras: {len(CFG)} ({cfg_src})' + (': ' + ', '.join(tilde(c) for c, _, _ in CFG) + ' · delas só a lista de peers e o stat dos transcripts; subagentes delas NÃO lidos (conteúdo)' if CFG else ''))
print(f'classes: {cls_line}')
print(ag_line)
print(pc_line)
_gr = [s for s in S.values() if s.get('grant') and s['grant'][1]]
grant_src = grant_p if grant_rows is not None else ('ausente' if grant_st == 'absent' else grant_st + ': NÃO MEDIDO')
print(f'batutas-de-projeto: {len(_gr)} concedida(s)' + (f' · {sum(1 for s in _gr if s["cls"] == "ACTIVE")} ACTIVE (tocando o próprio fio)' if _gr else '') + f' · fonte={grant_src}')
print(hy_line)
for w in warns: print(f'⚠️ {w}')
for g in gaps: print(f'🕳️ lacuna: {g}')
if quiet:
    print('\n## O que mudou' + (f' desde {iso(since_ts)}' if since_ts is not None else ''))
    for e in events: print(f'- {e}')
    for x in ALARM_ACT: print(f'- {aline(x)}')
    for o in HEAVY: print('- {} · cura: {}'.format(*oline(o)))
    for _, ln in SCR_OVER: print(f'- {ln}')
    if left_over: print(f'- {left_over}')
    if ent_over: print(f'- {ent_over}')
    if not last_sha: print('- sem --last-sha: não há base de comparação, a batida fala (guarde o sha abaixo)')
    elif last_sha != sha: print(f'- o estado mudou (sha {last_sha} → {sha})')
    print(f'- sha do estado: {sha}')
    if not wip_off: print(f'- {wip_line}')
    for w in WIP_ALERT: print(f'- {wip_band_line(w)}')
    for s in sess_sorted:
        if s['cls'] == 'IDLE_WITH_QUEUE': print(f'- IDLE_WITH_QUEUE: {s["name"] or s["sid"][:8]} ({os.path.basename(s["cwd"])}) · {len(s["queue"])} item(ns) de fila')
    _waits = {}   # KG-vps-554: a espera sai numa linha por CAUSA (medido em 24/12: 330 das 394 linhas); a LADDER já vem por prioridade
    for x in LADDER:
        if x[0] == 'ESCALATE_WAIT':
            _why = x[5].removeprefix('espera declarada: ')
            _waits.setdefault('card abaixo de P2, sem sessão par dona ociosa' if _why.startswith('sem sessão par dona ociosa') else _why, []).append(x)
    for _why, _g in _waits.items():   # todo P1 sai escrito; só o resto corta em 3
        _p1, _rest = [f'{x[1]} (P1)' for x in _g if x[3] == 1], [x[1] for x in _g if x[3] != 1]
        print(f'- ESCALATE_WAIT: {len(_g)} card(s) · {_why} · {", ".join(_p1 + _rest[:3])}' + (f' e mais {len(_rest) - 3}' if len(_rest) > 3 else '') + ' · conjunto inteiro no --tsv')
    if OFFERS: print(f'- oferta pendente: {len(OFFERS)} (a batida não cala enquanto houver; oferta é informação, não despacho)')
    for o in OFFERS: print(f'- OFERTA ({o[4]}): {o[2]} «{o[3]}» · dono {o[1]} · sessão {o[0]}' + (f' · adiantável (prevista {o[6]})' if o[6] else '') + fonte(o[2]))
    for p in prs:
        if p['ci'] == 'RED': print(f'- {p["ref"]} com CI vermelho ({p["branch"]})')
    _old = [a for a in AG if a['old']]   # KG-vps-554: o calado há dias não repete uma linha por agente a cada batida
    if _old: print(f'- AGENT_SILENT há mais de 24 h: {len(_old)} (um a um no --tsv e no --markdown)')
    for a in [x for x in AG if not x['old']]:
        if a['cls'] in AG_ALERT: print(f'- {a["cls"]}: {a["aid"]} da sessão {a["sid"][:8]} ({a["desc"] or "—"}) · {a["note"]}' + (f' · pendente: {md_code(a["cmd"])}' if a['cmd'] else ''))
    _notmux = [stag(p) for c, p, _, _ in HY if c == 'SESSION_NOT_IN_TMUX']
    if _notmux: print(f'- SESSION_NOT_IN_TMUX: {len(_notmux)} sessão(ões) fora do tmux ({", ".join(_notmux)}) · a cura de cada uma no --tsv e no --markdown')
    for c, p, note, cure in HY:
        if c != 'SESSION_NOT_IN_TMUX': print(f'- {c}: {note} · cura: {md_code(cure)}')
    for p in PIECES:
        if p['cls'] in PIECE_ALERT: print(f'- {p["cls"]}: {p["id"]} · dono {p["owner"]} ({p["osrc"]}) · {p["note"]}' + (f' · arranque: {md_code(p["card"])}' if p['card'] else ''))
    sys.exit(0)
print('\n## Sessões')
print('| classe | sessão | repo | estado medido | fila pronta (dono declarado) | fonte |')
print('|---|---|---|---|---|---|')
for s in sess_sorted:
    me = ' (esta sessão)' if self_sid and s['sid'] == self_sid else ''
    qd = (f'{len(s["queue"])}: ' + '; '.join(s['queue'][:4]) + (f'; +{len(s["queue"]) - 4}' if len(s['queue']) > 4 else '')) if s['queue'] else '—'
    gr = f' · batuta-de-projeto: {"sim" if s["grant"][1] else "não"} ({s["grant"][0]}, por {s["grant"][2]})' if s.get('grant') else ''
    print(f'| {s["cls"]} | {s["name"] or "—"} `{s["sid"][:8]}`{me} | {os.path.basename(s["cwd"]) or "—"} | {s["note"]} | {qd} | {"+".join(s["src"])} · rótulo {"/".join(s["labels"]) or "—"}{gr} |')
if not S: print('| — | nenhuma sessão nas fontes medidas | | | | |')
print('\n## Ofertas (fase 2: card pronto de dono declarado no título; informação, nunca despacho)')
for o in OFFERS: print(f'- {o[4]} · sessão {o[0]} · dono {o[1]} · {o[2]} «{o[3]}»' + (f' · adiantável (prevista {o[6]})' if o[6] else '') + fonte(o[2]))
if not OFFERS: print('- nenhuma' if backlog_ok else '- NÃO MEDIDO (backlog ilegível): não é «nenhuma»')
print('\n## Escada de escalada (cards desta sessão: vaga própria → par dona ociosa → sessão nova P1/P2 → espera dita)')
for x in LADDER: print(f'- {lline(x)}')
if not LADDER: print(f'- {ladder_note}' if ladder_note else '- nenhum degrau além do DESPACHAR')
if backlog_orphan: print(f'- dono com card pronto e sem sessão medida: {", ".join(backlog_orphan)}')
print('\n## Em andamento por dono (faixa: só aviso, nada é segurado)')
if wip_off: print(f'- {wip_src}')
else:
    print(f'- {wip_line}')
    if WIP:
        print(f'\n| dono | em andamento | sem atualização há mais de {WIP_STALE_DAYS} d | mais antigo | faixa ({wip_warn} a {wip_cap}) |\n|---|---|---|---|---|')
        for w in WIP: print(f'| {w[0]} | {wip_n_txt(w[1])} | {wip_stale_txt(w)} | {wip_old_txt(w)} | {"não medida" if wip_band(w[1]) == "unmeasured" else wip_band(w[1])} |')
        if WIP_ALERT: print()
        for w in WIP_ALERT: print(f'- {wip_band_line(w)}')
        print('\n- o card de dois donos conta para os dois; o total conta cada card uma vez')
# cláusula 11: ao terminar uma tarefa, a sessão revisa item a item o que tem data futura e pode ser adiantado
print('\n## Adiantáveis (data é previsão: ao terminar uma tarefa, revise item a item se faz sentido adiantar)')
for k, v in sorted(ADV.items(), key=lambda kv: (kv[1], kv[0])): print(f'- {k} · prevista {v}' + (f' · «{NODE_LABEL[k]}»' if k in NODE_LABEL else ''))
if not ADV: print('- nenhum item com data futura sem espera declarada')
print('\n## Subagentes das sessões vivas (transcript em <projects>/*/<sessão>/subagents/ e subagents/workflows/<run>/)')
if not agents_measured: print('- NÃO MEDIDO (sem diretório de transcripts): não é «nenhum parado»')
for a in AG:
    if a['cls'] != 'AGENT_DONE': print(f'- {a["cls"]} `{a["aid"]}` · sessão `{a["sid"][:8]}` · {a["desc"] or "—"} · {a["note"]}' + (f' · pendente: {md_code(a["cmd"])}' if a['cmd'] else ''))
if agents_measured:
    if AGENT_CACHE_ON: print(f'- cache do parse: {agent_cache_hits}/{agent_cache_calls} acertos ({tilde(agent_cache_path)})')
    else: print('- cache do parse: desligado (' + ('BATON_AGENT_CACHE=0' if os.environ.get('BATON_AGENT_CACHE', '1') == '0' else 'sem BATON_SELF_SHA') + '): relê todos os transcripts')
if agents_measured: print(f'- AGENT_DONE: {acnt["AGENT_DONE"]} (terminados, não listados; --tsv lista todos)' + ('' if AG else ' · nenhum transcript de subagente nas sessões vivas'))
print('\n## Peças (sessão dona por peça: owner_session → owners.tsv → core; aviso, nunca bloqueio)')
for p in PIECES:
    print(f'- {p["cls"]} `{p["id"]}` · dono «{p["owner"]}» ({p["osrc"]}) · sponsor {p["sponsor"] or "—"} · {p["note"]}' + (f' · arranque: {md_code(p["card"])}' if p['card'] else ''))
if not PIECES: print(f'- nenhuma peça declarada ({pieces_src})')
print('\n## Higiene das sessões (tmux nomeado, --worktree, teto; aviso, nunca bloqueio)')
for c, p, note, cure in HY: print(f'- {c} · {note} · cura: {md_code(cure)}')
if not HY: print('- nenhum aviso' if peers_ok else '- NÃO MEDIDA (sem lista de peers)')
print('\n## Trava do ciclo (worktree com trabalho importante e sem sessão de feature; aviso, nunca bloqueio)')
for c, w, b, note in CYC[:8]: print(f'- {c} `{b}` {tilde(w)} · {note}')
if len(CYC) > 8: print(f'- … +{len(CYC) - 8} aviso(s) (--tsv lista todos, kind `cycle`)')
if not CYC: print('- nenhum aviso' if cyc_measured else '- NÃO MEDIDA por inteiro (ver as lacunas): não é «nenhum aviso»')
if cyc_measured: print(f'- medidas {cyc_n} worktree(s); fora do aviso: {cyc_gone} já na base ou com a branch remota apagada (resíduo, sem sujeira), {cyc_old} por idade (HEAD ≥ {cyc_age} d, sem sujeira); {cyc_skip} sem rodar o critério (HEAD ≥ {cyc_age} d e sem sujeira, pré-filtro)')
print('\n## Fila declarada sem sessão casada')
if orphan_queue:
    for o, v in sorted(orphan_queue.items()):
        print(f'- `owner: {o}` · {len(v)} nó(s) open: ' + ', '.join(n for _, n, _ in v[:6]) + (' …' if len(v) > 6 else '') +
              f' — nenhuma sessão medida tem esse rótulo (declare em {own_p}: `<id|nome|cwd>\\t{o}`)')
else: print('- nenhuma')
print('\n## PRs abertos (decide-census)')
for p in prs:
    print(f'- {p["ref"]} `{p["branch"]}` · CI {p["ci"]} · {"PARADO" if p["stopped"] else "em voo"} · {p["state"]}' + ('' if p['ref'] in claimed_pr else ' · sem sessão casada'))
if not prs: print('- nenhum' if prs_measured else '- NÃO MEDIDO (gh indisponível ou --no-gh): não é «nenhum»')
print('\n## Worktrees com pendência (decide-census)')
for t in threads: print(f'- `{t["ref"]}` {t["path"]} · {t["label"]} · {t["state"]} · {t["actor"]}')
if not threads: print('- nenhuma' if dc_rc in ('0', 'override') else '- NÃO MEDIDO')
print('\n## Com o maestro')
for x in ALARM_ACT: print(f'- {aline(x)}')
print(f'- alarmes locais ({tilde(alarm_dir)}): ' + (f'{len(ALARM_ACT)} aberto(s) · fontes esperadas: {", ".join(ALARM_SOURCES) or "—"}' + (f' ({tilde(alarm_src_file)})' if alarm_src_file else ' (nenhum ops/alarm-sources.txt neste checkout)') if alarms_measured else 'NÃO MEDIDOS'))   # (core-only) o arquivo só existe no core
la = [a for a in asks if a['live']]
print((f'- perguntas reservadas vivas: {len(la)} (vencidas: {len(asks) - len(la)})' if asks_measured else '- perguntas reservadas: NÃO MEDIDAS') + (': ' + ', '.join(a['key'].split('#')[-1] for a in la[:8]) if la else ''))
print(f'- candidatas a selo (decide-census, janela/citação): {len(seals)} · checkpoints pendentes: {len(checkpoints)} · nós open com `owner: maestro`: {len(owned.get("maestro", []))}')
print(f'- sinais sem ack: {len(signals) if signals_measured else "NÃO MEDIDOS"}' + (': ' + '; '.join(r.get('label', '') for r in signals) if signals else ''))
if stale_traces: print(f'- faróis velhos (stale, fora do TTL, sem peer): {len(stale_traces)} — rastro, não sessão; `session-beacon.sh sweep <repo>` limpa')
print(f'\n## Carga\n- {load_line}')
# SAC-1137: CPU por sessão dona (delta de /proc na janela), órfãos e /tmp acumulado; nível 0, a cura é texto
if cpu_measured:
    _top = sorted(CPU_S.items(), key=lambda kv: -(kv[1][0] + kv[1][2]))
    print(f'- CPU na janela de {pc_dt} s (/proc, delta de utime+stime; o órfão soma na dona pelo cwd): total {cpu_total:.0f}% de {pc_ncpu * 100}% · fora das sessões {cpu_out:.0f}%')
    for sid, (c, n, oc) in _top[:8]: print(f'  - {c + oc:.0f}% · {S[sid]["name"] or "—"} `{sid[:8]}` ({os.path.basename(S[sid]["cwd"]) or "—"}) · {c:.0f}% em {n} processo(s) da árvore' + (f' + {oc:.0f}% em órfãos pelo cwd' if oc >= 0.5 else ''))
    if len(_top) > 8: print(f'  - … +{len(_top) - 8} sessão(ões) (--tsv lista todas, kind `cpu`)')
    print(f'- órfãos (pai 1 ou systemd, fora de .service e dos daemonizadores; o passo com nohup também conta): {len(ORPH)} · pesados (subárvore com CPU ≥ {orphan_cpu:g}% e idade ≥ {orphan_age:g} s): {len(HEAVY) if not age_why else "NÃO JULGADOS (" + age_why + ")"}')
    for o in HEAVY: print('  - {} · cura: {}'.format(*oline(o)))
else: print(f'- CPU por sessão e órfãos: NÃO MEDIDOS ({cpu_why})')
if tmp_acc is None: print(f'- /tmp acumulado: NÃO MEDIDO ({tmp_why or "sem a linha do censo"})')
else: print(f'- /tmp acumulado (diretórios {tmp_acc[4]}/tmp.*): {"" if tmp_acc[3] == "1" else "≥ "}{tmp_acc[1]} · com mais de {tmp_acc[5]} d: {tmp_acc[2]} · cura da origem: SAC-1136 (o pulso não apaga)')
_out = {sid for sid, _ in SCR_OVER} | {s['sid'] for s in SCR_MISS}
print('- rascunhos por sessão viva e por pasta sem dona: ' + (f'NÃO MEDIDOS ({sz_gaps["scratch"]}) · ' if not scr_measured else '') + f'{len(SCR_OVER)} no aviso (limite {scr_lim / 1024:.1f} GiB)'
      + (f' · {sum(1 for s, _ in SCR_LIVE if s["sid"] not in _out)} dentro · {len(SCR_MISS)} sem medida inteira' if scr_measured else ''))
for _, ln in SCR_OVER: print(f'  - {ln}')
print('- sobras de bancada paradas há mais de 6 h: ' + (left_over or (leftparts() if left_measured else f'NÃO MEDIDAS ({sz_gaps["left"]})')))
print('- entradas a apagar em ' + left_root + ': ' + (ent_over or (enttxt() if ent_measured else 'NÃO MEDIDAS')))
print(f'- DRENAR (limiar {drain_thr:g}): carga alta ' + (f'há {drain_min} min' if drain_high else 'não') + f' · histórico {len(HIST)} batida(s) ({tilde(hist_p)})'
      + f' · fila parada: {" · ".join(q_sig) if q_sig else ("não" if (prs_measured or head_measured) else "NÃO MEDIDA")} · cabeça da fila: {prq_src}'
      + (f' · roubo de CPU {steal_pct:.0f}%' if steal_pct is not None else ''))
if since_ts is not None:
    print(f'\n## O que mudou desde {iso(since_ts)}')
    for e in events: print(f'- {e}')
    if not events: print('- nenhum evento datado')
print(f'\nsha do estado: `{sha}` (passe --last-sha {sha} na próxima batida)')
PY
_rc=$?; if [ "${FMT}" = "--markdown" ] && [ -f "${HERE}/memory-mechanism-check.sh" ]; then _mma=(--summary); [ "${QUIET}" = "1" ] && _mma+=(--if-changed "${_bsd}/memory-check.last"); _mm="$(bash "${HERE}/memory-mechanism-check.sh" "${_mma[@]}" 2>&1 | head -1)"; [ -n "${_mm}" ] && printf '\n## Memória que vira mecanismo (informativo, nunca bloqueio)\n- %s\n' "${_mm}"; fi; _pr_queue_section; _diary_section; _pr_census_section; _card_node_section; _backlog_balance_section; _linear_archive_section; exit "${_rc}"  # SAC-597: a batida testa o grafo dos princípios; no --quiet do /loop, só quando o resumo muda
