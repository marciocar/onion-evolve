---
paths:
  - "**/*.kg.yaml"
---

# Gramática do `.kg.yaml` — leia antes de escrever ou grepar um grafo

> **Por que esta regra existe (dano medido, 2026-08-02):** um estudo ia propor uma guarda que grepava
> `type: REFUTES`. O campo é **`edge_type:`** — o grep devolve **zero nos 14 grafos de pesquisa**, e a
> guarda teria nascido **verde-vazia**: passa sempre, guarda nada. Não foi descuido de quem escreveu;
> foi ausência de fonte única no momento de escrever. Esta regra carrega **só quando você toca um
> `.kg.yaml`** — que é exatamente quando ela importa.

## Os campos que se erram

| Campo | Valor | Erro comum |
|---|---|---|
| **`node_type:`** | `entity` `claim` `decision` `question` `evidence` `artifact` (audit) · `entity` `state` `event` `rule` `invariant` `policy` (domain) | escrever **`type:`** — o radar não lê |
| **`edge_type:`** | `SUPPORTS` `REFUTES` `SUPERSEDES` `CAUSES` `DEPENDS_ON` `TRACES_TO` `CONSTRAINS` (audit: limita sem derrubar) · `HAS_STATE` `TRANSITIONS` `EMITS` `CONSTRAINS` `READS` `WRITES` (domain) | escrever **`type:`** |
| `layer:` | `audit` (default) · `domain` | — |
| `plane:` | `DEV` (código/branch) · `PROD` (artefato vivo) | `decision` só vira `done` verificada em **PROD** — exceto a decisão **selada pelo maestro** (método `testimony: decisão do maestro…`, o do `kg-decide-seal.sh`; selos antigos no alias `testemunho:` valem igual), que fica `done` em **DEV** |
| `status:` | `open` `confirmed` `drifted` `unverifiable` `refuted` `superseded` `done` | ~~valores fora do enum passam sem gate — 11 circulando hoje~~ **FALSO, e medido: o motor REPROVA (fator −1 em `lib/status-factor.awk`), e o corpus vivo tem 4.021 `status:` com ZERO fora do enum** (2026-09-22; achado #8 do sinal de campo de 2026-09-10, que foi ler a doutrina para construir em cima dela). A linha velha fica riscada em vez de apagada: doutrina que afirmava o oposto do código é o defeito que esta casa persegue, e apagá-la transformaria a correção em propaganda. `drifted`/`unverifiable` são a SAÍDA de `/meta:kg-freshness` e existem desde 2026-08-06: sem elas, selar um drift só dava para **recusar** (exit 1) ou **mentir de `refuted`**, que zera a atenção do nó que acabou de provar que a realidade andou |
| `impact:` / `confidence:` | 1–5 / 0–1 | — |
| `verified_at:` / `verified_against:` | data + o que foi medido | ausente em nó `PROD` → `STALE-MISSING` |
| `valid_from:` · `source_tier:` (1–10) · `source_kind:` | opcionais em `evidence` — bi-temporal (o fato ≠ a verificação) e autoridade da fonte. `valid_from` **sempre entre aspas** (`"2026"`, `"2026-10-01"`) | confundir `valid_from` com `verified_at`; tier alto em blog de concorrente (`vendor-on-competitor`); **`valid_from: 2026` sem aspas** é INTEIRO para todo leitor YAML tipado (o radar avisa `VALID-FROM-INTEIRO`, SOFT) · **desde o contrato v4.28 (kg-ssot 4.57.0)** a `evidence` com `impact` ≥ 4 e `provenance.locality: web` sem `valid_from` dá `integrity.web-evidence-without-valid-from` (SHOULD): escreva a data do fato, ou `x_valid_from_status: unknown` quando a fonte não dá nenhuma (a catraca `ratchet.valid-from-status-unknown` não deixa a contagem crescer); `none` é para fato sem data (regra, definição) e nunca vai em `evidence`; a marca junto com `valid_from` é conflito; a data de acesso nunca vai no `valid_from` |
| **`trace:`** é âncora | caminho, URL, `kg-node://` ou lista deles (o `private-cite:` e o caminho de máquina seguem as linhas próprias abaixo). Como se mediu vai em `provenance.method`, e o lugar dentro da fonte em `provenance.locator` · **desde o contrato v4.29 (kg-ssot 4.58.0)** o resto dá `integrity.trace-not-a-path` (SHOULD); no nó tocado a dívida herdada deixa de valer | comando (`grep …`, um pipe) ou prosa no `trace:` |
| **pergunta já respondida** | feche (`status: done`) a `question` que uma `decision` `done` do grafo apoia (`SUPPORTS`) ou traça (`TRACES_TO`), ou que um nó assentado supera (conta só a lista `edges` do próprio grafo). Se ela segue aberta, a aresta diz o que é: a pergunta `TRACES_TO` a decisão de onde nasceu, ou a decisão `CONSTRAINS` a pergunta quando só refina. **Desde o contrato v4.29** o resto dá `integrity.answered-question-open` (SHOULD) | `decision --TRACES_TO--> question` para a pergunta que **nasceu** da decisão |
| **direção do `SUPPORTS`** | a `evidence` apoia a afirmação: `evidence --SUPPORTS--> claim` (ou `decision`, `rule`, `policy`). Quando a afirmação só levou à medição, diga isso com `TRACES_TO` saindo da evidência. **Desde o contrato v4.30 (kg-ssot 4.61.0)** a seta invertida na lista `edges` do próprio grafo dá `integrity.inverted-supports` (SHOULD, heurística; a aresta entre grafos não é julgada) | `claim --SUPPORTS--> evidence` |
| **`reverify_every:`** · **`reverify_on:`** · **`retain_for:`** · `owner:` (campos **do contrato** kg-ssot v4.8, vendor 4.15.0: **sem** `x_`) | `reverify_every`: de quanto em quanto tempo a verificação tem de ser refeita, contada do `verified_at`, em duração ISO 8601 **só com data** (`"P30D"`, `"P3M"`, `"P1Y6M"`, `"P2W"`). `reverify_on`: o gatilho por evento, em texto (`"nova versão da norma"`). `retain_for`: por quanto tempo a evidência tem de ser guardada, na mesma duração. `owner`: o **papel** que responde pelo nó (`cto`, `compliance`), nunca o nome de uma pessoa. A cadência é **declarada por nó, pelo dono**: nenhuma tabela de norma entra (os 7 dias do FedRAMP valem para o pacote inicial, não são cadência). O vencimento vem do `kg_validate.py --due` e o radar o mostra como `STALE-EXPIRED` no FRESCOR, **fora do veredito** | cadência sem `verified_at` (o radar avisa `CADENCE-UNSTAMPED`, o contrato alerta); `"30 dias"`, `P30`, `P1DT2H` (com hora), `P0D` ou minúscula (o SHOULD alerta e o radar avisa `CADENCE-MALFORMED`: o vencimento desse nó não é medido); escrever `x_reverify_every` (o campo é do contrato); recalcular a data fora do kg-ssot. Origem: `D_AUDIT_VOCAB_CONTRACT_VS_CORE_SPLIT_1021` (opção A, maestro, 2026-10-21) |
| **vocabulário de auditoria do core** (`x_`, opcional, em `evidence`/`claim`) | **`x_evidence_type:`** — a natureza do artefato de evidência, em texto curto (`"config"`, `"log"`, `"relatório de scan"`, `"entrevista"`). **`x_oscal_method:`** — **lista** de métodos de avaliação: os do OSCAL v1.2.3 `observation.methods` (`EXAMINE`, `INTERVIEW`, `TEST`) e valores locais, que o OSCAL aceita (`allow-other`); `UNKNOWN` só para conversão de conteúdo histórico. **`x_source_norm:`** — **ponteiro opaco** para a norma do adotante, bloco `{id, url}` (`id: "ISO27001:2022 A.8.15"`, `url: "https://…"`): o core **não** carrega catálogo de norma. **`x_claim_class:`** — a classe da afirmação de auditoria, em texto curto, sem enum fechado no core | **Declarado:** a leitura de `methods` (1..N, `allow-other`) vem do metaschema OSCAL v1.2.3, **sem âncora independente** ainda (`C_SUPERACAO_20261021_OSCAL_OBSERVATION_METHODS_1_N_ALLOW_OTHER`). **`acceptance` NÃO existe no OSCAL** (zero ocorrências nos cinco metaschemas do v1.2.3): um campo de aceitação, se entrar, é **cunhagem do Onion**, declarada como tal. Não há guarda de forma para estes `x_` (o contrato aceita `x_`); exportação OSCAL e validador estão **adiados** (`D_AUDIT_TRESTLE_EXPORT_VALIDATOR_CANDIDATE_1021`). Origem: `D_AUDIT_VOCAB_CONTRACT_VS_CORE_SPLIT_1021` e `D_AUDIT_SOURCE_NORM_EXCLUDE_SCF_ERL_1021` (norma como ponteiro, sem catálogo), em `docs/evolution/research/audit-evidence-machinery-2026-10/`; armazenamento: o grafo guarda o estado declarativo e o julgamento, e a evidência bruta fica **fora**, por hash (`D_AUDIT_STORAGE_SEAL_AFTER_VENDOR_SWEEP_1021`, opção B, em `docs/evolution/research/audit-evidence-storage-2026-10/`) |
| `id:` (nó) | só `[A-Za-z0-9_]` — o radar **reprova** (`--integrity`) id fora do alfabeto | prefixar com nome de arquivo **com a extensão** (`SYNTHESIS.md_X`): o ponto quebra quem endereça nó por caminho |
| **`trigger:`** (aresta `TRANSITIONS`, camada domain) | id do nó `event` que dispara a transição: `- from: ST_A` / `to: ST_B` / `edge_type: TRANSITIONS` / `trigger: EV_X` | apontar evento que não existe no arquivo — o radar **reprova** (`trigger aponta evento inexistente`) e conta a aresta como ligação do evento |
| ~~`on:`~~ (**PROIBIDO**, legado de `trigger:`) | — | escrever `on:` — o radar ainda lê, mas acusa `ON-LEGADO` (SOFT na REGRA 52) |
| `meta.review_after:` | data de revisita (grafos de pesquisa) | ausente em grafo novo de pesquisa → SOFT; vencido → SOFT |
| **datas** (`baseline`, `review_after`, `verified_at`, `valid_from`) | **sempre entre aspas**: `verified_at: "2026-10-08"` | sem aspas é DATA para leitor YAML 1.1 e STRING em 1.2 — o contrato acusa `yaml.unquoted-date` |
| **`provenance:`** (nó `confirmed` ou `plane: PROD`) | bloco com as três chaves, um nível a mais de indentação: `source:` (o que foi lido: URL, caminho@commit, comando) · `locator:` (onde: seção, linha, citação) · `method:` (como, `<classe>: <detalhe>`; desde o contrato v4.16 escreva a classe em inglês: `measurement` `reading` `judges` `derived` `testimony`, e as cinco em português seguem como alias aceito) · e, opcional desde o contrato v4.2, `locality:` (onde a fonte MORA: `repo` · `web` · `host` · `pessoa`; `kg-migrate-v3.py --locality` (core-only) a deriva do `source`) | **inventar a fonte para passar no contrato.** Sem fonte verificável o nó **não é** `confirmed` — deixe `open`. **E citar `caminho@<sha>` de commit da própria branch e mergear por rebase:** o rebase reescreve o sha e a fonte fica fora da main. Mergeie com **merge commit** quando o grafo cita sha da própria branch (no core, o `ops/pr-merge-verified.sh` (core-only) recusa o rebase e pede `--merge-commit`, SAC-80) |
| **`external_edges:`** (topo, desde o contrato v4.3) | aresta para nó de **OUTRO grafo**, um item por aresta, exatamente uma ponta externa `<caminho relativo à raiz>#<id>` e a outra um id deste arquivo; `from` ausente = o grafo inteiro: `- to: "docs/x/y.kg.yaml#C_VELHA"` / `edge_type: SUPERSEDES`. Tipos: `SUPERSEDES` `CONSTRAINS` `SUPPORTS` `REFUTES` `TRACES_TO` `DEPENDS_ON`. A ponta local conta como ligação (o nó não é órfão) | inventar o alvo: o gate e a REGRA 52 (Todo .kg.yaml do repo passa no radar de INTEGRIDADE, com `--corpus` desde 2026-12-11; no pre-commit pelo `kg_gate --staged`) conferem arquivo e id contra **todos** os `.kg.yaml` rastreados (`integrity.dangling-external`, HARD), e o radar confere a ponta local; usar a chave própria antiga (`x_supersedes_external`, `x_constrained_by`): migre com `kg-migrate-v3.py --external-edges` (core-only; no adotante, à mão) (SAC-98) |
| **caminho de máquina** (qualquer campo de nó: `provenance.*`, `verified_against`, `trace`, `label`, `narrative`…) | **proibido** pela REGRA 99 (Nó de .kg.yaml sem caminho de máquina, julgado pela classe): absoluto de raiz de sistema no início de token (`/home/…`, `/tmp`, `/proc`, `/opt/…`), qualquer absoluto como argumento de shell (`cd /outro/repo`), a barra dupla (`//home/…`), `~/`, `~<conta>/` e o hostname da máquina. **Isentos:** `/meta:*`, endpoints e URLs, `/dev/{null,stdin,stdout,stderr}`, caminho relativo do repo. Escreva pela forma: relativo do repo, `remoto@sha:caminho` ou `⟨descrição⟩`. Se o caminho **é** o conteúdo, marque o nó com `x_path_is_content: "citação"\|"vetor"\|"receita"` (string) — e home de conta ou hostname **só** a `citação` isenta | escrever o caminho do host onde mediu: não é reverificável por terceiros e vaza nas portas. A classe mora em `.claude/utils/kg/machine_path.py`; o `kg-contract-check.sh` a cobra no grafo novo e a catraca `kg-machine-path-check.sh`, no corpus (SAC-103, 2026-10-10) |
| **citação de repositório privado ou inalcançável** (repo público, qualquer campo de nó) | **o marcador `private-cite:<id>`** (contrato v4.22 da kg-ssot, desde 2026-11-13): gere um por citação com `python3 -I -B vendor/kg-ssot/tools/kg_trace.py private-cite-id`; no `source:` e no `locator:` ele substitui o valor inteiro (o `method:` segue como sempre, o contrato exige as três), no `trace:` vira `private-cite:<id>#<id de nó>` (só o id do nó, nunca caminho nem commit), na prosa troca só o nome do repo, e `provenance.node_sha256` fica fora. A resolução do id para repo, commit e caminho mora numa tabela privada do dono, nunca no grafo. O `kg_trace.py` conta o marcador e nunca o lê; o `--private-repos` da REGRA 121 e do `kg-trace.sh` acusa o repo privado citado sem ele. O nome do repo pode ficar; o caminho em URL, o `<repo>@<sha>` e a coordenada `<dono>/<repo>` (nua, com `#N` ou no `-R`) não. Isto vale no lugar do `remoto@sha:caminho` da linha acima quando o remoto é privado. O nó segue com o status que a medida dá: «não conferível por terceiro» descreve a fonte, não rebaixa o fato | publicar `https://github.com/<dono>/<repo-privado>/…` ou `<repo-privado>@<sha>` num repo público: o terceiro não confere, e nome e caminho vazam para sempre no histórico (o hash curto de um nome se enumera em menos de 1 s, medido pelo kg-ssot em 2026-11-10). Na fonte, a REGRA 121 (Grafo novo ou tocado não cita repositório não conferível por terceiro) **avisa** no grafo novo ou tocado; a visibilidade vem de `docs/evolution/federation/public-repos.tsv`. Origem: decisão do maestro de 2026-11-10, «Guarda + omitir no futuro»; o histórico fica como está |
| **`label:`** + **`narrative:`** | `label` ≤ **280 caracteres**, só a afirmação curta; o porquê e o contexto vão em `narrative:` no mesmo nó. No `meta`, `note:` e `purpose:` são chaves conhecidas | label-parágrafo (o contrato acusa `form.range.node.label`); chave inventada no topo ou no `meta` (o contrato acusa `form.unknown-key.*` — extensão própria leva prefixo `x_`) |

> ⚠️ **Por que `on:` virou `trigger:` (2026-10-07):** um leitor **YAML 1.1** (o default do PyYAML,
> por exemplo) lê a chave `on` como o **booleano `True`**, não como a string `"on"`. O evento
> referenciado parecia órfão para esse leitor enquanto o radar (que lê texto) o aprovava: **dois
> leitores discordando do mesmo byte**. O contrato formal do `.kg.yaml` em curso fixa perfil
> **YAML 1.2 restrito** com a chave `on` proibida e o gatilho renomeado para `trigger`; esta gramática
> se alinha a ele. O corpus do core foi migrado (zero `on:` fora da bancada que prova o aviso). O
> radar segue **lendo** `on:` para não quebrar grafo antigo fora do corpus — lê, conta a ligação e
> avisa; quem lê o corpus com leitor tipado trata uma chave `True` numa aresta como `trigger` legado.

**Formato estrito:** o radar é `awk`, não parser YAML. Uma chave por linha; listas com `- id:` /
`- from:`. `id` em **inglês**, `label` em **pt-BR**.

## A regra que mais custa esquecer

**Nó que recebe `REFUTES` e continua `confirmed` é contradição estrutural — o radar reprova (exit 1).**
Ao adicionar a aresta, **reconcilie o status** para `refuted`/`superseded`.

E a distinção que o próprio radar ensinou: **dissent que MATA é `REFUTES`; dissent que LIMITA é
`CONSTRAINS`.** Modelar objeção sobrevivente como `REFUTES` cria contradição — a decisão sobrevive
ao dissent, por isso ele a *restringe*, não a derruba.

**E o descartado também é nó (daqui em diante, sem migrar o passado).** Quando uma decisão é selada com
opções de **desenho** rejeitadas que têm conteúdo próprio, cada uma vira nó (`claim`/`decision`) ligado à
decisão: a opção que a decisão **mata** fica `refuted`, com `REFUTES` da decisão para ela; a que foi
**trocada** fica `superseded`, com `SUPERSEDES` da decisão para ela; a que **sobrevive como limite** fica
`open`/`confirmed` (`confirmed` só com `provenance`), com `CONSTRAINS` dela para a decisão (pela regra acima: limite não é derrota). Opção
que mora só no «descartadas:» da narrative some do `kg_query` e do próximo leitor. A rejeição
**procedimental** do `/meta:decide` («Confirmo com ajuste», «Não selar», «Ainda não») **não** vira nó. Em
grafo com `# kg-backlog-guard: on`, o nó novo respeita o TETO: colha antes, ou suba o teto no mesmo PR
com o porquê no `meta:`. Padrão de mercado: o MADR 4.0.0 (adr.github.io/madr) guarda «Considered Options»
e «Pros and Cons of the Options» no próprio registro, e o grafo leva isso a nó consultável. **Sem lint por
ora:** o aviso «rejeitadas só em texto» é gatilho nomeado, decidido só depois de 30 dias de uso medido da
prática (o nó de origem carrega `reverify_every: "P30D"`). Origem: `D_DISCARDED_OPTION_AS_NODE_1121`, em
`docs/onion/graph/coordenacao-selos-arquivo-2026-11.kg.yaml`.

## Antes de fechar

```bash
bash .claude/validation/kg-radar.sh <arquivo>.kg.yaml    # exit 0 obrigatório
bash .claude/validation/kg-contract-check.sh <arquivo>.kg.yaml   # rc 0 obrigatório onde o contrato está vendorizado
```

> **Por que as três linhas do contrato v3 (2026-10-08):** o contrato formal do `.kg.yaml` (vendorizado por
> pin em `vendor/kg-ssot`, onde existe) tem um gate por grafo no CI que **reprova grafo novo** que suba a
> dívida SHOULD. O `kg-contract-check.sh` é o mesmo leitor, por arquivo, **antes** do commit — o gate do CI
> só enxerga arquivo rastreado. Grafo antigo não é cobrado pela dívida que já tinha: só por piorá-la.

Descoberta de grafos (o glob hardcoded era **36% cego**):

```bash
git ls-files '*.kg.yaml' | grep -v '/fixtures/'
```

Doutrina completa: [`knowledge-graph-sdaal.md`](../../docs/knowledge-base/concepts/knowledge-graph-sdaal.md)
