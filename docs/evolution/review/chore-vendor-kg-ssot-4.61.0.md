---
branch: chore/vendor-kg-ssot-4.61.0
pr: pendente
date: 2026-12-01
reviewed_diff_sha256: 23d82f91aac77f03e0432afe9402bfde120f13129ef1f8063d964b4dc725686c
reviewed_code_sha256: 34963b2b3f30b4ac1787f48a3fbe7f6de754e30bee240523ad1c7feed9f39106
findings_total: 2
findings_real: 0
findings_blocking: 0
tokens: 131108
duration_min: 4
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, sem o contexto da conversa)
nota: "atualização de dependência (vendor kg-ssot 4.57.0 → 4.61.0, contratos v4.29 e v4.30, só SHOULD) com a atestação conferida; porta do #1797 (fechado) a cura do selador do /meta:decide e o filtro da REGRA 100; o PR toca guarda (kg-decide-seal.sh, lint-selftest.sh, ops-citation-travel-check.sh): o merge é do maestro"
---

# Passada: `chore/vendor-kg-ssot-4.61.0`

## O que muda
- `vendor/kg-ssot` 4.57.0 → 4.61.0, pela tag `kg-ssot-v4.61.0` (de8ef9500bfa, 1115 arquivos), com
  `kg_vendor.py update --verify-attestation`. O carimbo grava o `manifest_sha256` atestado e o `kg_vendor.py check`
  do `ops/kg-gate-ci.sh` confere o vendor intacto. Ordem do maestro (2026-12-01, digitada): «pode rodar a subida
  para a 4.61.0». Substitui o #1797, que subia só para 4.58.0 e foi fechado sem merge. Por isso a base da catraca
  ainda estava no contrato v4.28, e este PR leva os contratos v4.29 e v4.30 juntos.
- **Catraca do gate (`.kg-ssot/gate/`)**, medida em 2026-12-01 com `bash ops/kg-gate-ci.sh`:
  - `integrity.answered-question-open`: 0 → 46 (contrato v4.29). Fica fora da herança por contrato, porque depende
    do status de outro nó.
  - `integrity.inverted-supports`: 0 → 47 (contrato v4.30). É a dívida que a kg-ssot mediu no core e aceitou no
    v4.30. Também fica fora da herança.
  - Os dois códigos foram aceitos num registro só, `accepted/ff25ef5206d4dc2d.json`, com os números e o motivo do
    contrato, sem folga além do medido.
  - `integrity.trace-not-a-path`: 1664 entram como dívida trazida pelo contrato, em nó intacto, e só podem cair.
    Os 3 que não eram herdados estavam no grafo novo `merge-accel-2026-11`: o `trace: "SAC-62x"` virou a URL do card
    no Linear. Foram **curados**, não aceitos.
  - `contract.json` vai a `contract_version 4.30` e `kit 4.61.0`. `bash ops/kg-gate-ci.sh` volta ao rc 0.
- **Porta do #1797**, já revisada lá em cinco passadas:
  - **O selador do `/meta:decide` (`kg-decide-seal.sh`).** Com o v4.29, o selo ligado a uma pergunta pendente saía
    com rc 3. Isso foi reproduzido aqui: a bancada `decide` (s17) dava `selo-rc3` antes da porta. A cura é a escolha
    explícita: `--answers Q_A[,Q_B]` fecha só essas, e `--partial` não fecha nenhuma. Sem uma das duas, o selador
    sai com rc 2 antes de escrever. Vieram juntos a doutrina, o `decide.md`, a semente de adoção com `trace:` como
    âncora e a fixture do `mcp-onion-kg-writer`.
  - **REGRA 100 (`ops-citation-travel-check.sh`).** O `ops/x.sh` de exemplo no CHANGELOG do vendor dava 2 HARD no
    lint. Dentro de `vendor/kg-ssot/`, um `ops/<arquivo>` que não existe no core não é acusado. O que existe no core
    segue acusado, e fora do vendor nada muda. O baseline não cresceu. O caso (xxvi) dá 26/26. O mutante sem o
    filtro (o `_drop_upstream_ops` tirado do cano) deu 25/26, com só o (xxvi) falhando.
- `.claude/rules/kg-grammar.md` ganhou as linhas do `trace:` como âncora (v4.29), da pergunta já respondida (v4.29) e
  da direção do `SUPPORTS` (v4.30).
- `docs/onion/testing-inventory.md` foi regenerado por `harness-inventory.sh --markdown`, porque a bancada cresceu.

## Verificação (2026-12-01)
- `bash ops/kg-gate-ci.sh`: rc 0, com vendor intacto, 286 grafos, 284 passando no MUST e 2 na dívida herdada.
- `lint-artifacts.sh`: antes da porta, 2 HARD (REGRA 100 nos dois CHANGELOG do vendor). Depois, 1 HARD (REGRA 80,
  o inventário da bancada), curado pela regeneração. Ficou 0 HARD.
- Famílias de bancada:
  - `decide`, `decide_delphi`, `mcp_onion_kg_writer` e `kg_contract_check` deram RC 0 (152 ✓).
  - `ops_citation_travel`, `kg_gate_ci` e `kgssot_tools` deram RC 0.
  - `kg_criterion_ci`, `kg_vocab_ci`, `vendor_pin`, `remeasure_contract` e `plan_contract_migration` foram verdes
    antes da porta. A única falha daquela rodada foi a contagem 25→26 do `ops_citation_travel`, que a porta corrige.

## Achados do refutador
1. **As 46 perguntas `answered-question-open` foram aceitas como dívida, e não fechadas.** O refutador julgou
   legítimo pelo CHANGELOG e não real como defeito do PR. Não bloqueia. O passo seguinte, fora deste PR, é fechar as
   46 pelo selador novo (`--answers`), como o #1797 fez com parte delas.
2. **O teto do filtro da REGRA 100**: o script do core já removido e citado pelo vendor passa, e a citação com curinga
   é lida ao pé da letra. Está declarado no comentário. Não é defeito e não pede ação.

## Fora do escopo
- O vendor em si é conferido pela atestação, não pelo refutador.
- As curas de grafo do #1797 (11 perguntas fechadas, 9 por aresta) não vieram: o estado dos grafos mudou desde
  29/11, e elas pedem a passada de cada pergunta.

## Passada sobre o delta do rebase pós-#1816 (2026-12-01, core)

O #1816 trouxe para a main um `trace: "SAC-626"` (o card da fila de PRs), que não é caminho de arquivo; a catraca `debt.integrity.trace-not-a-path` subiu de 1664 para 1665, e o contrato do commit reprovou. Cura de 1 linha em `docs/evolution/research/postmerge-projection-writer-2026-10/postmerge-projection-writer-2026-10.kg.yaml`: o `trace` passou a ser a URL do card no Linear, no padrão de `merge-accel-2026-11`.

Refutador isolado (sonnet, sem o contexto do core, só leitura): **APPROVED**. Só essa linha mudou; `ops/kg-gate-ci.sh` deu rc 0 e a catraca voltou a 1664; `kg-radar --integrity --schema` deu rc 0 (105 nós, 166 arestas); a URL aponta para o card real, com o id preservado no fim.

## Passadas sobre a adaptação do kg-projection.sh à 4.61 (2026-12-02, core)

O CI do head d5033f3d1 reprovou em «kg-projection: (a) core real». A causa: a 4.61 (candidato 15) passou a conferir as páginas que só têm `kg:` e as põe nos mesmos baldes `uncited`, `elsewhere` e `outside`. Pela docstring do produto, «ali nada reprova», mas o wrapper do core as fazia SOFT com rc 1. Foram 45 SEM-CITACAO, 123 EM-OUTRO-GRAFO e 31 FORA-DO-REPO no diário e no inbox. A kg-ssot aceitou o achado como SAC-632, com baldes kg_* separados; quando sair a tag, o contorno cai (tarefa do core).

Cura no wrapper:
1. `kg_only()` lê o frontmatter com a regex FRONTMATTER do vendor e `yaml.safe_load`, e falha fechada. Os avisos dessas páginas saem como INFO, fora do rc. ID-AUSENTE, GRAFO-NAO-LIDO e NAO-FIXADO ficam intactos.
2. A descoberta em disco aceita a chave entre aspas. Antes, uma página com `"projection_of":` nem chegava ao produto. Era um defeito anterior, achado pelo caso novo.
3. Caso (r) na família `kg_projection`, com mutante.

- **1ª passada isolada (sonnet): REJECTED.** A detecção era por texto: chave entre aspas, espaço antes dos dois-pontos e `---` dentro de bloco rebaixavam páginas com projection_of. Também faltava o caso de bancada.
- **2ª passada isolada (sonnet): APPROVED.** 15 formas de YAML sem bypass. O `---` em bloco coincide com o produto, que usa a mesma regex. O caso (r) morde nas duas direções (`return True` e `return False`). A família deu 19/0/0.

Teto declarado: a descoberta não casa a forma em fluxo, a chave indentada nem CRLF. Isso só enfraquece a checagem de vacuidade, porque o veredito vem do produto.
