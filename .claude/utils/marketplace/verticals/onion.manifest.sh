# onion — o NÚCLEO do Sistema Onion como plugin: orquestrador mestre, runtime de knowledge graph
# (kg + radar soberano + freshness), sessões, diário, orquestração, condução (wizard/onboarding/retro),
# validação de meta-specs e os adapters SDAAL (task-manager, forge).
# 2026-09-04 (F2 da revisão para o diretório oficial): ABSORVEU onion-work-tools — a pesquisa R1 mostrou que o
# canal premia bundle vertical coeso, e work-tools era um saco de ferramentas que duplicava skill/motor/KB do núcleo.
# 2026-09-06: ABSORVEU a CONDUÇÃO DE PLANO-GRAFO (/meta:drive + /meta:realign + os dois motores + o predicado
# de selo). Decisão do maestro, com a fronteira medida: o drive conduz o plano-grafo DO REPO QUE O HOSPEDA
# (zero ocorrências de DEST/TARGET/INSTALL_DIR nele) — não é MOAT; o /meta:adopt é o oposto e continua fora.
# O /meta:kg-inbox NÃO entra, e a razão foi CORRIGIDA por revisor adversarial no mesmo PR: o 1º argumento
# escrito aqui ("o produtor da fila vive em ops/, logo ninguém alimenta") é FALSO — o próprio comando diz,
# desde 2026-09-05, que num repo adotado a proposta nasce à mão e que a ausência do cabeçalho nunca é
# motivo de rejeição. O bloqueador REAL é outro e é mecânico: o `allowed-tools` do comando cita
# `.claude/utils/adopt/starter-kg-inbox.sh`, caminho de meta-fábrica que a REGRA 61 barra do bundle; ele
# ficaria NU no plugin e cai na classe ALLOWED-TOOLS da REGRA 74 — permissão que não casa no consumidor,
# comando NASCIDO MORTO. Some-se a isso a pergunta de desenho que o fio já nomeia (onde o INSTALADOR
# guarda fila e grafo). Ver Q_KG_INBOX_FORA_DO_PLUGIN em docs/evolution/research/librechat-kg-runtime-2026-08/.
# REGRA 61: manifesto publicável NUNCA lista adoção nem federação (adopt/federation-*/co-*/marketplace/decouple)
# nem docs/onion/graph/*. ⚠️ 2026-10-10 (F2 das portas, D_MATRIZ_DE_PORTAS_2026_10): plugins = a superfície do
# standalone. /meta:co-evolve e /meta:co-relay SAÍRAM deste núcleo (eram "upstream permitido por desenho"; a
# matriz os nomeia entre o que o standalone não leva), junto com a capacidade co-evolution-upstream. A
# meta-fábrica (create-*/evolve/forge...) deixou de ser moat e PODE entrar; empacotá-la é da F4 (SAC-93).

PLUGIN_NAME="onion"
PLUGIN_VERSION="0.1.0"
PLUGIN_DESC="Núcleo operacional do Sistema Onion: o orquestrador mestre (skill onion), runtime de knowledge graph (kg + radar soberano + kg-freshness), sessões e diário, orquestração de subagentes, condução (wizard/onboarding/retro), validação de meta-specs e os adapters SDAAL de task-manager e forge."
KEYWORDS=(onion orchestration knowledge-graph sdaal dogfood elenxo runtime diary metaspec)

# Ordem: o absorvido PRIMEIRO, o dono DEPOIS — na colisão de basename (README.md/help.md) o assembler deixa o último vencer.
COMMANDS=(
  ".claude/commands/meta/kg.md"
  ".claude/commands/meta/diary.md"
  ".claude/commands/meta/orchestrate.md"
  ".claude/commands/meta/analyze-complex-problem.md"
  ".claude/commands/meta/metaspec-validate.md"
  ".claude/commands/meta/recover.md"
  ".claude/commands/meta/all-tools.md"
  ".claude/commands/meta/kb-freshness.md"
  ".claude/commands/meta/context-freshness.md"
  ".claude/commands/meta/constellation.md"
  ".claude/commands/meta/setup-integration.md"
  ".claude/commands/meta/setup-code-review.md"
  ".claude/commands/meta/backlog.md"
  ".claude/commands/meta/drive.md"
  ".claude/commands/meta/realign.md"
  ".claude/commands/quick/analysis.md"
  ".claude/commands/warm-up.md"
  ".claude/commands/catch-up.md"
  ".claude/commands/onion.md"
  ".claude/commands/meta/kg-freshness.md"
  # ── Acrescentados em 2026-09-15, e foi a REGRA 37 (Mapa role→bundle (roles.yaml) consistente com
  #    os verticais) que os cobrou: o conjunto `work_tool_sets.full` ganhou a maquinaria do método, e
  #    a guarda reprovou na hora por eles não estarem empacotados aqui. Exatamente o trabalho que eu
  #    havia declarado que ela faz — declaração que só vale porque foi exercida.
  ".claude/commands/meta/inventory.md"
  ".claude/commands/meta/graph.md"
  ".claude/commands/meta/kg-inbox.md"
  ".claude/commands/meta/radar.md"
  ".claude/commands/meta/census.md"
  # 2026-10-14: o maestro classificou o /meta:decide em `full` (todos os papéis menos o mini); a REGRA 37
  # (Mapa role→bundle (roles.yaml) consistente com os verticais) o cobrou aqui na mesma hora.
  ".claude/commands/meta/decide.md"
)
AGENTS=(
  ".claude/agents/meta/metaspec-gate-keeper.md"
  ".claude/agents/meta/onion.md"
)
SKILLS=(
  ".claude/skills/onion-orchestration"
  ".claude/skills/onion-wizard"
  ".claude/skills/onion-onboarding"
  ".claude/skills/onion-retro"
  ".claude/skills/onion"
  ".claude/skills/language-standards"
  ".claude/skills/onion-patterns"
  ".claude/skills/onion-validation"
)
HOOKS=(
  ".claude/hooks/bash-empty-result-guard.sh"
  ".claude/hooks/aside-router-hook.sh"
  ".claude/hooks/pretooluse-env-guard.sh"
  # SAC-1246 (2026-12-14): a trava de busca sem teto sobre os transcritos viaja com o veto do .env, porque a dor (carga
  # da máquina compartilhada) é do adotante também. É autocontida: não lê lib/ nem ops/.
  ".claude/hooks/pretooluse-transcript-search-guard.sh"
)
UTILS=(
  # A classe do caminho de máquina (machine_path.py), que o kg-contract-check.sh do /meta:decide importa de
  # `validation/../utils/kg` (2026-10-14). Sem ela o checador sai 2 ("não dá para julgar") onde o vendor existe.
  ".claude/utils/kg"
  ".claude/utils/diagnose"
  ".claude/utils/task-manager"
  ".claude/utils/forge"
  # Motor do /meta:census, que entrou em work_tool_sets.full. Sem ele o comando viaja e não roda —
  # dead-ref, que é a REGRA 27 (Dependência de script de comando empacotado) na forma mais crua:
  # entregar metade do comando. UTILS aceita DIRETÓRIO (o assemble valida com `-d`).
  ".claude/utils/census"
  # Helper que a skill onion-orchestration manda rodar no passo 8 (SAC-105, 2026-10-11). Mesma classe
  # do workflow-syntax-check.sh abaixo: sem ele aqui, a skill viaja com um caminho que não existe no
  # bundle. Achado pela passada adversarial do PR, não pelo --affected (que não seleciona plugin_bundle).
  ".claude/utils/orchestration"
)
VALIDATION=(
  # ⚠️ EMPACOTAR o script que a skill CITA, senão a guarda nasce MORTA no consumidor. Medido em
  # 2026-09-22: a skill onion-orchestration passou a mandar rodar `workflow-syntax-check.sh` e o
  # assembler reescreveu o caminho para `${CLAUDE_PLUGIN_ROOT}/validation/…` — mas o arquivo não
  # estava nesta lista, então o plugin publicava uma instrução para um arquivo inexistente. Nenhum
  # gate pegava: a REGRA 74 (Caminho .claude/ NU dentro de plugin só resolve no core) cobre caminho
  # NU, e este fora reescrito; e o plugin-dead-link-check.sh exclui `${…}` por desenho.
  ".claude/validation/workflow-syntax-check.sh"
  # SAC-151 (2026-10-15): o /meta:radar manda o juiz-fixo passar pelo gate de superação; o script carrega
  # a própria cópia do bloco (o workflow não viaja), e a bancada confere que ela é idêntica à do workflow.
  ".claude/validation/judge-verdict-check.sh"
  ".claude/validation/kg-radar.sh"
  ".claude/validation/kg-backlog-project.sh"
  ".claude/validation/kg-fixture-paths.sh"
  ".claude/validation/kg-backlog-check.sh"
  ".claude/validation/kg-drive-project.sh"
  ".claude/validation/kg-realign-project.sh"
  ".claude/validation/kg-seal-exception.sh"
  # O executor do degrau AUTOMATE (2026-10-14): o /meta:drive o injeta na carga (`--status`) e o manda rodar
  # em cada passo do laço. Ele acha o radar, o censo e o tm.sh PELO PRÓPRIO ARQUIVO; ops/ é core-only, e sem
  # ops/merge-serial.sh (core-only) o merge é recusado — no consumidor do plugin o degrau para em PR verde.
  ".claude/validation/drive-automate.sh"
  ".claude/validation/lib/status-factor.awk"
  ".claude/validation/kg-console.sh"
  ".claude/validation/kg-view.sh"
  ".claude/validation/vendor/kg-console/cytoscape.min.js"
  ".claude/validation/kg-narrate-validate.sh"
  ".claude/validation/diary-index.sh"
  ".claude/validation/constellation-map.sh"
  ".claude/validation/session-beacon.sh"
  ".claude/validation/kg-provenance-coverage.sh"
  ".claude/validation/resolve-integration-branch.sh"
  ".claude/validation/aside-router.sh"
  # ── Motores dos comandos acrescentados em 2026-09-15. A REGRA 27 (Dependência de script de comando
  #    empacotado) os cobrou: comando que declara um script em allowed-tools e cujo motor não viaja
  #    no bundle é DEAD-REF — o adotante recebe o comando e ele não roda. Entregar meio comando é a
  #    mesma classe de entregar a guarda sem o comando da cura.
  ".claude/validation/inventory.sh"
  ".claude/validation/graph.sh"
  ".claude/validation/kg-census-extract.sh"
  # Motores do /meta:decide (2026-10-14): o medidor que a carga injeta e o selador que grava a resposta.
  ".claude/validation/decide-census.sh"
  # o medidor da triagem em lote (2026-11-12, D_FORGE_DECIDE_BATCH_TRIAGE_MODE_1111), que o decide-census chama com --triage
  ".claude/validation/decide-triage.sh"
  ".claude/validation/kg-decide-seal.sh"
  # o estado do modo Delphi (2026-11-12, D_FORGE_DELPHI_MODE_IN_DECIDE_1111), que a seção "Modo Delphi" do decide.md cita
  ".claude/validation/decide-delphi.sh"
  # o painel OPCIONAL do /meta:decide (2026-10-21, D_INTELLIGENT_UI_1021): a rodada em JSON, a volta das
  # respostas pelo mesmo selador e a página que a sessão publica como Artifact. A superfície cita os dois.
  ".claude/validation/decide-panel.sh"
  ".claude/validation/decide-panel.html"
  # o selador chama o checador do contrato quando o repo tem o vendor kg-ssot (sem ele, só o radar julga);
  # o assemble-plugin recusou o bundle sem ele: "o plugin nasceria morto no adotante".
  ".claude/validation/kg-contract-check.sh"
)
TEMPLATES=()
DOCS=(
  "docs/knowledge-base/concepts/knowledge-graph-sdaal.md"
  "docs/knowledge-base/concepts/onion-elenxo-doctrine.md"
  "docs/knowledge-base/concepts/onion-drive-doctrine.md"
  "docs/knowledge-base/concepts/onion-kg-ontology-hierarchy.md"
  "docs/knowledge-base/concepts/onion-dogfooding-doctrine.md"
  "docs/knowledge-base/agentic-patterns/ai-strategies/behavior-over-declaration.md"
  "docs/knowledge-base/meta/onion-framework-identity.md"
)

# Capability Contract (ADR onion-adr-capability-contract-2026-06): provides=o que entrega · requires=deps (type:value) · loads=contexto condicional · conformance=tier
CONFORMANCE="silver"
PROVIDES=(
  "master-orchestration"
  "knowledge-graph-runtime"
  "kg-freshness-reverify"
  "sdaal-task-manager"
  "sdaal-forge"
  "session-runtime"
  "dogfood-doctrine"
  "language-standards"
  "knowledge-graph-sdaal"
  "learning-diary"
  "orchestration"
  "metaspec-validation"
  "freshness-audits"
  "constellation-map"
  "plan-graph-drive"
  "plan-graph-realign"
  "guided-conduction"
  "guided-onboarding"
  "retro-feedback"
)
REQUIRES=(
  "skill:onion-orchestration"
  "agent:metaspec-gate-keeper"
)
LOADS=(
  "embed:kb/onion-dogfooding-doctrine.md"
  "embed:kb/knowledge-graph-sdaal.md"
  "embed:kb/behavior-over-declaration.md"
  "when:warm-up|catch-up -> read(KG) via validation/kg-radar.sh (motor; o adotante tem os proprios .kg.yaml)"
  "embed:kb/onion-elenxo-doctrine.md"
  "when:kg -> run:validation/kg-radar.sh (motor soberano; door gera seus proprios .kg.yaml)"
  "when:kg backfill -> run:validation/kg-provenance-coverage.sh (mede o passivo; --scope sem --baseline nao arma catraca)"
  "when:diary -> run:validation/diary-index.sh"
  "embed:kb/onion-drive-doctrine.md"
  "embed:kb/onion-kg-ontology-hierarchy.md"
  "when:drive -> run:validation/kg-drive-project.sh (censo determinístico) + validation/kg-seal-exception.sh (predicado do selo)"
  "when:realign -> run:validation/kg-realign-project.sh (verificador-por-turno; --check é o dente)"
)
