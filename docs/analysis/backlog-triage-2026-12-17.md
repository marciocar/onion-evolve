# Triagem verificada dos cards abertos do Linear — 2026-12-17 (SAC-1295)

> **Só propõe.** Nada foi fechado, cancelado nem arquivado. Fechar é selo do maestro, card a card ou em lote.
> Planilha completa (fora do repo, 0600): `~/.local/state/onion/backlog-triage/triage-2026-12-17.tsv`.
> Vereditos lidos: `~/.local/state/onion/backlog-triage/verdicts-2026-12-17.tsv`.
> Gerada por `python3 ops/backlog-triage.py --verdicts <vereditos>` (core-only).

## Pedido e linha de base

O maestro, em 17/12: «estamos abrindo mais cards que fechando», e sobre a primeira proposta: «quais são os
caminhos e ações efetivas, pensadas, medidas e não só imaginadas sem critério».

Medido em 17/12 às 16:30Z com `tm.sh item.list --include-archived` (1239 cards, lista não truncada) e conferido pelo
`backlog-balance.py measure`:

| Medida | Valor |
|---|---|
| Abertos REAIS (estado fora de concluído/cancelado) | **488** |
| … visíveis | 229 |
| … ARQUIVADOS ainda abertos (193 arquivados em 03/12, no estouro do teto) | **259** |
| Saldo da semana 0 (criados − fechados, últimos 7 dias) | **+39** (275 / 236) |
| Semanas 1 a 4 | +118 (303/185) · +74 (164/90) · +43 (79/36) · +55 (56/1) |

O contador que todos olhavam (abertos visíveis) escondia mais da metade do backlog. O teto do plano gratuito do Linear
conta só os cards NÃO arquivados ([Linear, team issue limit](https://linear.app/docs/team-issue-limit);
[billing and plans](https://linear.app/docs/billing-and-plans)). Por isso o arquivamento de aberto aliviava o teto
sem fechar nada. Em 17/12 o teto voltou: o Linear recusou por cota as 2 subtarefas deste card (KG-66 e KG-67 caíram no
kg local, aguardando `tm.sh sync`).

## Método

1. **Classificador determinístico** (`ops/backlog-triage.py`) propõe uma classe candidata a cada aberto real, com o
   motivo medido: **entregue** (id citado em PR mergeado ou commit da origin/main, ou mãe com todas as fatias
   fechadas), **duplicado** (título divide ≥ 0,4 dos termos com card mais antigo aberto ou concluído), **obsoleto**
   (nunca começou, prioridade 0/3/4, parado ≥ 21 dias), **vivo** (o resto).
2. **Leitura**: os 253 candidatos (≠ vivo) foram LIDOS inteiros (`tm.sh item.read`, 253 de 253 lidos, nenhuma
   falha), por 4 leitores em paralelo, com descrição, todos os comentários, hierarquia e o trecho de cada PR que cita
   o id. Os leitores abriram o JSON completo onde o corte de comentário podia esconder a resposta (8 vezes) e
   conferiram PR e commit na fonte (`gh pr view`, `git log origin/main`).
3. **Refutador separado** (agente novo, só leitura, padrão REPROVADO) conferiu uma amostra estratificada de 20
   (semente 1295: 8 entregue, 3 duplicado, 5 obsoleto, 4 vivo) abrindo a fonte primária de cada uma.

## Resultado

| Classe | Candidato (classificador) | Veredito lido | Proposta |
|---|---:|---:|---|
| entregue | 139 | **48** | fechar como Done, citando a evidência |
| duplicado | 4 | **3** | fechar como duplicata do card que fica |
| obsoleto | 110 | **18** | cancelar, citando o que o tornou obsoleto |
| vivo | 235 | 184 lidos + 235 não candidatos = **419** | manter |
| **total** | 488 | 488 | **69 propostas de fechamento** |

- **65 das 69 propostas são de cards ARQUIVADOS ainda abertos.** Fechá-las baixa os abertos reais de 488 para 419 e
  quase não mexe no contador visível.
- **O classificador é ordem de leitura, não decisão**: dos 139 «entregue» candidatos, 20 se confirmaram na leitura
  (14%), e 113 viraram vivo, porque o PR só cita, abre ou adia o card. Dos 110 «obsoleto», 18 se confirmaram e 26 eram
  entregues. Triar por título ou por citação teria fechado mais de 100 cards vivos.
- **Cura pronta que nunca chegou à main**: os leitores acharam ao menos 10 cards com IMPLEMENTADA ou pre-pr aceito
  numa branch local, sem PR (SAC-939, SAC-984, SAC-987, SAC-1001, SAC-1006, SAC-1007, SAC-1201, SAC-1344, SAC-1366,
  SAC-1434). É trabalho feito e não entregue, e vale mais que card novo.

## Amostra do refutador (20)

**14 confirmam, 6 refutam (70%).** Por classe: entregue 7/8, vivo 4/4, duplicado 1/3, obsoleto 2/5.

| Card | Leitor | Refutador | Motivo |
|---|---|---|---|
| SAC-468 | entregue | vivo | a própria decisão deixa o formulário (pular, desfazer, re-teste) para depois |
| SAC-562 | duplicado | vivo | o SAC-941 e as filhas não pedem a interconexão nem o teste dos 3 lugares do grafo |
| SAC-422 | duplicado | entregue | o preâmbulo na origin/main já manda gerar o resíduo pelo `--skeleton`/`--schema` |
| SAC-343 | obsoleto | entregue | o sinal de 08/11 inclui o item e o PR #1591 o sela, como os irmãos |
| SAC-529 | obsoleto | vivo | só a abertura da emenda foi selada; a execução segue |
| SAC-306 | obsoleto | vivo | 1 de 5 ideias virou peça; as outras 4 não têm peça nem decisão contra |

As 6 correções do refutador já estão aplicadas na planilha e nas contagens acima. **Leitura do resultado:** entregue
e vivo se sustentam; **duplicado e obsoleto são as classes fracas** (3 de 8 confirmadas). Antes de cancelar os 18
obsoletos e os 3 duplicados, uma segunda leitura independente é a ação proporcional; os 48 entregues podem ir ao
selo com a evidência como está.

## Propostas de fechamento (69)

Cada linha é a evidência do leitor (ou do refutador, quando corrigiu). «Arquivado = sim»: o card está arquivado e
aberto; o selo o fecha e o mantém arquivado.

### Entregue (48)

| Card | Arquivado | Evidência lida |
|---|---|---|
| SAC-112 | sim | Commit 68c20c2af (14/10, D_AUTO_DRIVE_DEGRAU_AUTOMATE): drive-automate.sh plan expande pela hierarquia via tm.sh hierarchy.subtask_list e por DEPENDS_ON/x_drive_parent em ordem topológica e PARA em CICLO (l.16-17, 482, 524, 566); o nó Q_LINEAR_SAC_112 do linear-parked segue open por defasagem |
| SAC-114 | sim | Commit 68c20c2af (14/10): drive-automate.sh transforma as paradas duras em predicados com caso e mutante por objeção (bancada 79/79, 70 de 71 mutantes mortos), inclui allowlist da REGRA 36 e merge só pelo caminho verificado; drive.md documenta rc 1 = PARE |
| SAC-153 | sim | escopo de degrau 0 + 3 provas entregue: PR#1162 e bridge#73 registrados no comentário de 16/10, e o degrau 1, o degrau 2 e a cerca de rede foram além, em produção (#1163, #1165, #1168); os degraus restantes são da decisão-mãe [conferido pelo refutador] |
| SAC-170 | sim | O PR#1184, mergeado em 19/10, entregou serviço, wrapper e bancada. O systemd mostra onion-vps-stt.service active/running em 127.0.0.1:8765, logo a instalação pendente com o maestro também foi feita |
| SAC-182 | sim | o nó Q_REMEDIR_O_IDIOMA... (radar r14) está done: o maestro fechou em 26/10, medido em 25-26/10 que sessões no CLI 2.1.310 compactaram e seguiram em pt-BR [conferido pelo refutador] |
| SAC-237 | sim | O nó Q_FORK_VS_AGENTE_NOVO_TRES_PARES_MEDIDOS (sinais-de-campo-2026-09) está done: selado pelo /meta:decide em 26/10, com a regra pré-registrada cumprida pelo par 3 («agente novo com brief é o padrão») |
| SAC-241 | sim | O nó Q_GUARDA_DE_ISOLAMENTO_ACEITA_O_PREFIXO_LC_ALL_DA_CASA_1023 está done, fechado pela medida em 26/10: agentes isolados no CLI 2.1.310 rodaram LC_ALL=C bash lint-selftest sem recusa (PRs #1355 a #1371) [conferido pelo refutador] |
| SAC-258 | sim | comentário de 27/10: V1 a V4 prontas (site no ar, demo, medida de origem, critério pré-registrado, kg-ssot v4.31.0); o nó Q_LINEAR_SAC_258 marca candidato a fechar porque a publicação dos textos é o SAC-428 |
| SAC-299 | sim | Commit 83455ddb3 (07/11) acrescenta o bloco D_CURE-session-trailer ao vendor-branch.sh (l.713-718) e ao durable-commit.sh (l.200-206): tira a Claude-Session herdada e põe a da sessão via session-trailer.sh, com bancada run_vendor_push_trailer_selftests |
| SAC-303 | sim | a kg-ssot vendorizada cobra integrity.superseded-without-successor (o nó superseded que nenhum SUPERSEDES alcança, vendor/kg-ssot/ADOPTING.md:974, com fixtures warn/strict), que é o pedido |
| SAC-314 | sim | a condição de fechar se cumpriu: o sinal da curadoria ao core sobre forjar o coletor ou usar o Bento chegou e foi processado em 08/11 (inbox/_processed/2026-11-08-signal-event-watcher-forge-or-bento.md) [conferido pelo refutador] |
| SAC-315 | sim | A condição de fecho foi cumprida: o sinal ao core está em docs/evolution/inbox/_processed/2026-11-08-signal-adopter-signal-four-fields.md (linha #1 do quadro da onda 2, SAC-312) |
| SAC-319 | sim | A condição de fecho «veredito de não subir declarado» foi cumprida: _processed/2026-11-08-signal-wave2-seen-not-raised.md lista D_PIECE_AP_BEYOND_WATCHER como parquear confirmado, sem consumidor nomeado |
| SAC-321 | sim | A condição de fecho foi cumprida: o board-consolidated da curadoria dá «sobe: true» pelo sinal _processed/2026-11-08-signal-agent-neutral-codex-and-file-mcp.md, que está no core; é outra peça (redpanda), não duplica o SAC-319 (activepieces) |
| SAC-323 | sim | veredito «parquear» confirmado no quadro da onda 2 e declarado no sinal de 08/11 (inbox/_processed/2026-11-08-signal-wave2-seen-not-raised.md, item 20), que é a condição de fechar; o core selou os vereditos no PR#1591 |
| SAC-324 | sim | o sinal ao core sobre D_PIECE_MODS_DISTRIBUTION foi enviado e processado em 08/11 (inbox/_processed/2026-11-08-signal-mods-gate-residue-and-route.md), condição de fechar; os vereditos dos mods foram selados no PR#1591 |
| SAC-325 | sim | veredito «parquear» de D_PIECE_MODS_CATALOG confirmado no quadro da onda 2 e declarado no sinal de 08/11 (2026-11-08-signal-wave2-seen-not-raised.md, item 17), condição de fechar |
| SAC-340 | sim | o sinal de 08/11 (inbox/_processed/2026-11-08-signal-messaging-queue-and-bell-findings.md) mantém o «rejeitar» de D_PIECE_CH_OFFICIAL_IMESSAGE e sobe os achados, condição de fechar; o PR#1591 selou os canais |
| SAC-341 | sim | O fechamento pedido (veredito declarado no nó) está em D_SEAL_CH_AGENT_BRIDGE_PARK_1111, em curation-verdicts-core-seal-2026-11 (PR#1591, 11/11): parquear o agent-bridge, com o gatilho da curadoria |
| SAC-342 | sim | O veredito foi selado pelo core em 11/11: D_SEAL_CH_AGENT_MAIL_RUST_PARK_1111 em docs/onion/graph/curation-verdicts-core-seal-2026-11.kg.yaml; o nó da curadoria está done |
| SAC-343 | sim | corrigido pelo refutador: o motivo do leitor («nunca virou sinal ao core») é falso: o sinal _processed/2026-11-08-signal-channels-trigger-per-bridge.md inclui claude-peers no lote das 8 pontes, e o PR#1591 sela D_SEAL_CH_CLAUDE_PEERS_PARK_1111 (curation-verdicts-core-seal-2026-11.kg.yaml:174); mesma condição de fechar dos irmãos SAC-347/314, cumprida (leitor dizia obsoleto) |
| SAC-344 | sim | O veredito foi selado pelo core em 11/11: D_SEAL_CH_PEERBUS_NN_REJECT_1111 (rejeitar) em curation-verdicts-core-seal-2026-11.kg.yaml; o nó da curadoria está done |
| SAC-345 | sim | O fechamento pedido (veredito declarado) está em D_SEAL_CH_CLAUDE_MESH_REJECT_1111, em curation-verdicts-core-seal-2026-11 (PR#1591, 11/11): claude-mesh rejeitado. A lição dele virou o SAC-407 |
| SAC-347 | sim | o sinal de 08/11 (inbox/_processed/2026-11-08-signal-channels-trigger-per-bridge.md) leva o porquê do vitaminmoo (#16) e o gatilho do lote, condição de fechar; o PR#1591 selou os canais um a um [conferido pelo refutador] |
| SAC-348 | sim | O veredito foi selado pelo core em 11/11: D_SEAL_CH_PARLEY_PARK_1111 em curation-verdicts-core-seal-2026-11.kg.yaml; a ideia do cursor virou o SAC-403; o nó da curadoria está done |
| SAC-368 | sim | Issue de teste da forja do medidor: o PR#1554 (09/11) registra a escrita só nesta issue e o arquivamento, que já está feito. Ela cumpriu o papel |
| SAC-378 | sim | Decidido e com bancada no onion-messaging: D_OPT_BELL_DEDUPE_BY_CE_ID (3245057) marca a reentrega do mesmo corpo como lida, e D_TWO_SESSIONS_READ_MARK (aa91aa0, 7399cd2) com o caso bell_redelivery_read_by_this_session; o nó do core segue open (dúvida) [conferido pelo refutador] |
| SAC-417 | sim | O commit 38283c5a2 (em origin/main) abre a vertical company-brain-context com a persona e o contrato de voz e conduta; existem .claude/skills/onion-company-brain-context e .claude/commands/company-brain/persona.md |
| SAC-422 | sim | corrigido pelo refutador: o pedido (preâmbulo traz o esquema atual do resíduo) está feito: execution-agent-preamble.md:25-26 em origin/main manda o resíduo SÓ pelo --skeleton + --schema e cita SAC-422 no bloco do sha carimbado; agent-brief.sh existe e embute o preâmbulo; SAC-518 é outro pedido (elenxo_isolado no esqueleto + checagem do pr-finalize), não o mesmo (leitor dizia duplicado) |
| SAC-434 | sim | O PR#1729, mergeado em 22/11, põe no preâmbulo do agente de execução a regra «cada comando git roda sozinho com o rc lido à parte» (SAC-422 e SAC-434) |
| SAC-441 | sim | O PR#1714 (commit 54c93dbf8, 23/11), «o merge verificado cura três modos de falha medidos», cobre os três: rodado de ~ entra no repo do script, retry na corrida pós-push e rc 0 com a branch local presa numa worktree, nomeada no aviso |
| SAC-482 | sim | O que faltava em 20/11 entrou: retomada por id e leitor único de posse no commit bd51c711a (20/11, ops/session-open.sh, .claude/utils/orchestration/ownership.sh), e o guia em 7ac609b22 (25/11, onion-attach e tmux-operation-guide.md) |
| SAC-486 | sim | O PR #1680 (backup diário cifrado da raiz de dados do kg-writer) foi mergeado em 24/11/2026 (gh pr view 1680: MERGED); x_close_candidate no nó Q_LINEAR_SAC_486 confirma |
| SAC-501 | sim | PR#1709 (KB plain-language-by-surface e selo D_PLAIN_LANGUAGE_STITCH_1121) mergeado em 21/11 e PR#1710 (glosa de sigla no commit e nos sinais) mergeado em 22/11, as duas peças do comentário de 21/11 |
| SAC-521 | sim | PR#1830 (SAC-727, peça 1 do SAC-605) mergeado em 04/12 cria ops/linear-archive.sh: a batida arquiva concluídos e cancelados acima de 230 ativos, com backup integral antes |
| SAC-524 | sim | Os commits 6fd896413 «o selador grava a autoria do core com --decided-by core» e 16c5148f5 estão em origin/main; kg-decide-seal.sh aceita --decided-by maestro/core |
| SAC-526 | sim | O commit 87e57482b, no PR#1746 mergeado em 23/11, pôs watcher-onion-evolve no members.yaml (chave A2A pinada) e a linha hooks.caddy em ops/caddy/service-vhosts.tsv |
| SAC-532 | sim | Commit ded9cdd1f (21/11): docs/evolution/retro/2026-11-14-a-21-retro-da-semana.md e os três ADRs (guard-merge-batch, heavy-step-queue, decision-destination) com os três mecanismos escolhidos |
| SAC-535 | sim | O PR#1821 (SAC-651), mergeado em 02/12: merge-serial.sh --maestro <PR>... aplica a palavra a um lote, cada PR pelo pr-merge-verified (CI, cabeça e merge provado), e o PR de guarda ainda exige o resíduo isolado |
| SAC-537 | sim | O PR#1741 (commit d7ff66946, mergeado em 23/11): «todo selo novo declara o destino». O kg-decide-seal.sh exige --destination mechanism/design e --guard para mecanismo, gravados em x_destination/x_guard |
| SAC-541 | sim | O PR#1811 (01/12), «a selftest_lanes partida, a tabela re-medida e 8 faixas»: com a tabela verdadeira, as 7 faixas projetavam 961 s, acima do orçamento. Somou a 8ª faixa (776 s), que é uma das opções do card |
| SAC-551 | sim | O PR#1773, mergeado em 27/11, traz a guarda PreToolUse que espelha o deny e não depende dele (forjada pelo /meta:forge-guard) e segura o que o deny solta em bypass |
| SAC-553 | sim | o nó Q_CAMINHO_DE_IMAGEM... (r28) está done, com o selo do maestro de 25/11 (Gokapi como padrão, scp de reserva; PR#1770), e o caminho está escrito na KB docs/knowledge-base/concepts/send-image-to-session.md [conferido pelo refutador] |
| SAC-593 | sim | CARD_PRIO lê a prioridade do task manager e ordena oferta e despacho (baton-pulse.sh:1766, 1823, 2017, commits fe979bc77 e 8bd8e608d de 30/11, sem prioridade por último); os cards hoje têm prioridade preenchida |
| SAC-662 | sim | O PR#1805 (SAC-625, mergeado em 30/11), «o caminho rápido aceita a bancada disjunta e a worktree com o mesmo conteúdo»: --blocks-pair está em ops/pr-merge-verified.sh e a bancada merge_skip_ci tem os casos w1 e bj1 a bj3. O nó C_CURA_A ficou open por esquecimento |
| SAC-779 | não | Feito pelo SAC-1244 (card-node.py; tm.sh l.18 e 94): o item.create cria o nó do card e a troca de estado chega ao nó; o reconcile alinha o nó do card fechado por merge; o PR#1837 só o adiou |
| SAC-1185 | não | PR#1921 mergeado em 17/12: o (ot23) faz a palavra já usada recuar 10 s, uma das duas curas pedidas, com 0 falha em 10+30 rodadas e o ot23-MUT mordendo; o desempate no motor ficou como proposta à parte |
| SAC-1188 | não | Comentário de 16/12: a causa é o preparo da kg_gate_ci que sai rc 1 calado. A cura (o preparo vira ✗ nomeado) entrou pelo commit e89be169d, «o preparo da kg_gate_ci se diz», no PR#1921, mergeado em 17/12 e que cita o SAC-1188 no corpo |

### Duplicado (3)

| Card | Arquivado | Evidência lida |
|---|---|---|
| SAC-181 | sim | O nó Q_REVISOR_NO_PIN_1_0_256 está superseded, e o pin subiu para v1.0.257 no PR#1275 e depois além. O nó Q_LINEAR_SAC_181 de linear-parked-2026-12 diz «Duplicado: coberto por SAC-629» (a subida do pin) |
| SAC-463 | sim | É o espelho da vps-ops do mesmo risco R_BACKUP_EM_CLARO e «espera o ato do core»; o card que fica é o SAC-439 [conferido pelo refutador] |
| SAC-495 | sim | Nó Q_LINEAR_SAC_495 superseded: coberto pelo plano selado em 28/11 de tirar o privilégio da conta das sessões, que é o SAC-572 ([vps-ops] Plano: tirar o privilégio da conta das sessões) |

### Obsoleto (18)

| Card | Arquivado | Evidência lida |
|---|---|---|
| SAC-118 | sim | a dúvida era a 2.1.299 (o CLI já passou da 2.1.34x) e, desde a F4, o bundle do plugin nasce na publicação; o nó Q_LINEAR_SAC_118 (linear-parked-2026-12) diz que a dúvida que restar cabe na bancada do veto por versão (SAC-393) |
| SAC-132 | não | a mãe SAC-121 fechou (Done) sem o S7, e o clone do metagamify saiu da VPS por ordem do maestro em 16/12 (commit 720277515, local_path n/a); nenhum nó ou commit registra o onboarding |
| SAC-208 | sim | card do projeto KG-SSOT, filho da release 4.20 (SAC-205, Done), só com uma linha; a kg-ssot vendorizada já passou da 4.68 (SAC-1028) e não há nó nem gatilho no core |
| SAC-260 | sim | Decisão do maestro por /meta:decide em 11/11 («deixar para quando precisar»): nó Q_EXTENSAO_VSCODE_ENTRA_NO_CENSO_OU_SOBE_1026 do radar r19 está done; a extensão não entra no censo |
| SAC-304 | sim | Colheita de ideias da curadoria para a mensageria, sem pedido de construção; a mãe SAC-281 está Done, e a campainha/fila atual já tem redrive da dead-letter, marca read_before e aviso de ouvinte duplicado (ideias 1, 3 e 5 absorvidas na prática) |
| SAC-307 | sim | Colheita de ideias (Superpowers e Redpanda, 07/11) sem gatilho, arquivada em 09/11; nenhuma foi feita (review-triage.md sem localizador obrigatório; work.md e unit.md sem ver-falhar); o registro de ideias da curadoria é a fonte |
| SAC-316 | sim | Proposta parada da curadoria (sandbox na 1ª linha) superada por D_MD_SANDBOX_CURATION_WITH_LIMIT_1108 (PR#1553, 08/11: só a curadoria tem sandbox, o core não); a mãe SAC-311 (onda 1) está Done desde 07/11 |
| SAC-318 | sim | A proposta (Activepieces como runtime do vigia) foi superada por D_SEAL_WATCHER_OWN_COLLECTOR_TWO_GATES_1111 (curation-verdicts-core-seal-2026-11, PR#1591, 11/11): vigia como coletor próprio, com «Motor de terceiro agora» descartado. A mãe SAC-311 está Done |
| SAC-320 | sim | A proposta (motor/Bento/Connect como runtime do vigia) foi superada por D_SEAL_WATCHER_OWN_COLLECTOR_TWO_GATES_1111 (PR#1591, 11/11): coletor próprio com motor trocável, terceiro descartado agora. A mãe SAC-311 está Done |
| SAC-322 | sim | A tese (exit 2 só segura sem mod; hook na configuração gerenciada) foi absorvida pela pesquisa exit2-coupling-against-2026-11 e por D_EXIT2_COUPLING_WORDING_2026_11, já no CLAUDE.md; a mãe SAC-311 está Done |
| SAC-339 | sim | Proposta de parquear telegram/discord/fakechat ficou sem objeto: o canal entre sessões foi resolvido pela campainha própria (doorbell) e pela fila A2A; a mãe SAC-311 está Done; nunca virou sinal ao core |
| SAC-346 | sim | Proposta de parquear o agent-inbox ficou sem objeto: o contrato da campainha (aviso com id, pull e ack) foi construído na doorbell própria; a mãe SAC-311 está Done |
| SAC-349 | sim | Proposta de parquear o a2abridge ficou sem objeto: o core assumiu o backbone A2A próprio (fila assinada, moldura a2a-federation); a mãe SAC-311 está Done |
| SAC-384 | sim | Issue de teste da bancada de due_date.set, criada para ser arquivada («Issue de teste; será arquivada»); não pede trabalho |
| SAC-396 | sim | Pergunta de estudo (Q_DATASETS_DE_TESTE_E_HUGGING_FACE_1111, model-compare) parada sem dono nem gatilho, arquivada; nenhum consumidor nomeado desde 11/11 |
| SAC-438 | sim | O ato perdeu o objeto: as sobras (pids 3874073 e 3874063) não existem mais (ps medido em 17/12), e o abridor ops/session-open.sh com tmux já está em origin/main [conferido pelo refutador] |
| SAC-504 | sim | Plano da janela de ausência de 20/11, que já passou; os itens viraram cards próprios (SAC-502, SAC-500, SAC-496, SAC-485/493/494, SAC-498, SAC-501) |
| SAC-506 | sim | Superado pelo caminho rápido de rebase do pr-merge-verified e pela cabeça da fila (#1818); a forma «atrás em arquivos disjuntos» foi descartada pela revisão isolada de 01/12 (E1 do SAC-630, o CI faz checkout do HEAD) [conferido pelo refutador] |

## O que NÃO foi medido

- Os 235 abertos que o classificador deu como **vivo** não foram lidos um a um: entre eles pode haver entregue ou
  obsoleto que não cita id nem envelheceu (a leitura cobriu só os candidatos).
- **Duplicata semântica**: o critério é termo de título; dois cards que pedem o mesmo com palavras diferentes não
  aparecem (os 3 duplicados vieram da leitura e do grafo `linear-parked`).
- Cards de outras sessões ou adotantes (onion-slm, curadoria, adotantes) cuja entrega mora fora do core ficaram vivos
  por falta de evidência, não por evidência de vida.
- A amostra de 20 mede a concordância de dois leitores, não a verdade: 70% é o limite inferior da precisão das
  classes de fechamento só para entregue/vivo; para duplicado/obsoleto a amostra é pequena (8).

## Re-medição

O critério de sucesso e a re-medição moram no nó `D_BACKLOG_INFLOW_BRAKE_1217` do grafo
`docs/onion/graph/rito-task-manager-2026-09.kg.yaml`; a doutrina, em
`docs/knowledge-base/concepts/backlog-inflow-brake.md`.
