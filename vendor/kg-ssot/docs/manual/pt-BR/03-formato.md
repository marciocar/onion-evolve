<!-- translation-of: docs/manual/03-format.md sha256:7a75fcbfbc1fc79c -->
# 3. Referência do formato

[English](../03-format.md) | **Português (Brasil)**

<sub>Tradução do original em inglês; quando os dois divergirem, vale o inglês.</sub>

[← Conceitos](02-conceitos.md) · [Índice](README.md) · [O contrato →](04-contrato.md)

Esta página vem de [`spec/kg-contract-v4.schema.json`](../../../spec/kg-contract-v4.schema.json) (MUST) e
[`spec/kg-contract-v4.should.schema.json`](../../../spec/kg-contract-v4.should.schema.json) (SHOULD). Se esta
página e o schema divergirem, vale o schema.

Convenções: **obr.** = obrigatório; *data* = texto `AAAA-MM-DD` que existe no calendário.

## Arquivo

- YAML, **um documento só**, com a raiz sendo um mapa.
- Booleanos do YAML 1.2: só `true` e `false` (também em `True`, `TRUE`, `False`, `FALSE`). `yes`, `no`, `on` e
  `off` são texto.
- Chaves comparadas na forma JSON: `1` e `"1"` colidem (`parse.duplicate-key`).
- `.nan` e `.inf` reprovam em qualquer posição, porque o JSON não os representa.
- Texto entre aspas em várias linhas: indente cada linha de continuação mais que o mapa ou a lista que o contém.
- Tab só dentro de aspas (mas não no espaço inicial de uma linha de continuação), de bloco literal (`|` ou `>`) e de
  comentário. Tab usado como espaço (depois de `:`, no fim da linha, entre a data e a hora) ou dentro de um texto sem
  aspas reprova (`parse.yaml-error`). Use espaço.
- A tag `!` sem nome (também `!<!>`) reprova, e o `!!timestamp` explícito só aceita texto na forma de data
  (`AAAA-M-D`, com hora opcional `H:MM:SS`, fração com pelo menos um dígito e fuso `Z` ou `±H[:MM]`, até ±29). A
  forma é conferida, o calendário não. Sem tag, escreva a data entre aspas.
- O perfil JSON vale também no `.kg.yaml`, como aviso: inteiro fora de ±(2^53−1) (`yaml.unsafe-integer`), surrogate
  solto (`yaml.lone-surrogate`) e mais de 128 coleções aninhadas (`yaml.depth-over-128`).

### O mesmo modelo em `.kg.json`

O grafo pode vir também em JSON, num arquivo `.kg.json` (a extensão é sensível a maiúsculas), com os mesmos campos e
as mesmas regras. Um parser JSON o lê no perfil JSON do contrato, e cada ponto do perfil reprova:

- sintaxe da RFC 8259: sem comentário, vírgula sobrando, aspas simples, `NaN` ou `Infinity`. O espaço em branco é só
  espaço, tab, LF e CR, e um BOM inicial é aceito e descartado;
- I-JSON (RFC 7493): sem surrogate solto, em chave ou valor, e todo número de valor inteiro dentro de ±(2^53−1),
  escrito como inteiro ou como float (`9007199254740993` e `1e20` reprovam);
- no máximo 128 coleções aninhadas, contando a raiz;
- chave única em cada objeto, comparada depois dos escapes (`"label"` e `"\u006cabel"` colidem).

A sintaxe inválida sai como `parse.yaml-error`, porque o vocabulário de códigos não tem um código próprio do JSON.
Quando a sintaxe falha, ela decide antes de qualquer chave repetida. O gate (`kg_gate.py`) e as `external_edges`
funcionam só com `.kg.yaml`.

## Topo

| Chave | Tipo | Regra |
|---|---|---|
| `meta` | mapa | obr. |
| `nodes` | lista de nós | obr. Lista vazia é válida, mas alerta (`form.range.top.nodes`) |
| `edges` | lista de arestas | obr. Pode ser vazia |
| `external_edges` | lista de arestas externas | opcional (desde a 4.3) |
| `x_*` | qualquer | extensão livre |

No topo, no `meta`, no nó, na aresta e na aresta externa, qualquer outra chave sem `x_` reprova
(`form.unknown-key.<escopo>.<chave>`, ou `form.pattern.<escopo>.key` quando o nome não é um slug).

## `meta`

| Chave | Tipo | Regra |
|---|---|---|
| `schema_version` | texto | obr. Exatamente `"1"` |
| `id` | texto | obr. Não vazio |
| `baseline` | *data* | quando o grafo foi medido pela primeira vez |
| `date` | *data* | |
| `review_after` | *data* | quando o grafo deve ser revisto |
| `layer` | `audit` · `domain` | |
| `note` · `purpose` | texto | a narrativa do grafo |
| `title` | texto | desde o v4.11: o título humano do grafo. Não vazio |
| `slug` | texto | desde o v4.11: o nome curto. Não vazio; SHOULD: palavras em minúsculas ligadas por hífen (`meu-grafo`) |
| `x_*` | qualquer | |

## Nó

Um grafo mínimo e válido por `node_type` está em `spec/examples/<node_type>.kg.yaml`, na release completa do kg-ssot e no repositório (o perfil `gate` do vendor não os traz).

| Chave | Tipo | Regra |
|---|---|---|
| `id` | texto | obr. `^[A-Za-z][A-Za-z0-9_]*$`, único no arquivo |
| `node_type` | enum | obr. `entity` `claim` `decision` `question` `evidence` `artifact` `state` `event` `rule` `invariant` `policy` |
| `plane` | enum | obr. `DEV` · `PROD` |
| `status` | enum | obr. `open` `confirmed` `drifted` `unverifiable` `refuted` `superseded` `done` |
| `impact` | inteiro | obr. 1 a 5 |
| `confidence` | número | obr. 0 a 1 |
| `label` | texto | obr. Não vazio. SHOULD: até 280 caracteres |
| `provenance` | mapa | **obr. quando `status: confirmed` ou `plane: PROD`, exceto com `status: unverifiable`**. SHOULD desde o v4.21 (proveniência sempre): no nó `evidence` em qualquer status exceto `unverifiable`, e na `decision` `done`, alerta como `form.required.node.provenance`, o mesmo código no nível SHOULD |
| `trace` | texto | onde a afirmação aparece (arquivo, caminho) |
| `verified_at` | *data* | SHOULD em nó PROD |
| `verified_against` | texto | SHOULD em `claim` com `verified_at` |
| `verified_scope` | enum | opcional, desde o v4.5: o alcance do `verified_at`. `fato` (o que o nó afirma foi conferido), `mecanismo` (só o mecanismo, como código ou configuração, foi conferido; o fato depende de outro ambiente) ou `nenhum` (conferido contra o repositório na data, e nada ali sustenta nem refuta o fato). Fora do enum alerta; sem `verified_at` alerta |
| `reverify_every` | duração | opcional, desde o v4.8: de quanto em quanto tempo a verificação tem de ser refeita, em duração ISO 8601 só com data (`P3M`, `P1Y`, `P2W`, `P1Y6M`). Fora dessa forma, ou zerada como `P0D`, alerta. Desde o v4.9, não alerta mais sem `verified_at`: é a regra que ainda não teve a primeira verificação, e o `--due` a lista como sem carimbo. O vencimento nunca muda o veredito: `kg_validate.py --due` o lista |
| `reverify_on` | texto | opcional, desde o v4.8: o gatilho por evento ("a cada mudança de configuração", "a cada admissão") |
| `retain_for` | duração | opcional, desde o v4.8: por quanto tempo a evidência tem de ser guardada, no mesmo formato de duração |
| `valid_from` | data parcial | `AAAA`, `AAAA-MM` ou `AAAA-MM-DD` |
| `x_valid_from_status` | texto | opcional, desde o v4.28 (SHOULD): a data do fato declarada como ausente, `unknown` (o fato tem data, que ninguém sabe) ou `none` (o fato não tem data: regra, definição, política). Nunca ponha no `valid_from` a data em que você leu a fonte: escreva `unknown`. Junto com `valid_from` alerta como `integrity.valid-from-status-conflict`, que o `kg_gate.py --touched` reprova no nó tocado; `none` numa `evidence` alerta |
| `source_tier` | inteiro | 1 a 10: a força da fonte, e 10 é a mais forte; 3 ou menos é fraca. Um erro comum é ler tier 1 como «fonte primária»: a tabela oficial de um fornecedor tem tier alto (9 ou 10), nunca 1 |
| `source_kind` | texto | |
| `owner` | texto | o papel que responde pelo nó (`cto`, `engenharia`), e não o nome de uma pessoa: a pessoa muda, o papel fica |
| `drive_kind` · `evidence_class` | texto | |
| `sealed_by` · `sealed_at` | texto | quem selou a decisão, e quando |
| `narrative` | texto | a história por trás do `label` |
| `layer` | `audit` · `domain` | |
| `x_*` | qualquer | |

### `provenance`

| Chave | Tipo | Regra |
|---|---|---|
| `source` | texto | obr. Não vazio e não marcador (`unknown`, `n/a`, `tbd`, `?`...) |
| `locator` | texto | obr. Não vazio |
| `method` | texto | obr. Não vazio. SHOULD: `<classe>: <detalhe>`, com a classe entre `measurement`, `reading`, `judges`, `derived` e `testimony` (desde o v4.21, os apelidos em português, `medição`, `leitura`, `juízes`, `derivado`, `testemunho`, seguem passando e alertam como `form.deprecated.node.provenance.method`; seguem aviso no v4, porque não há v5 prevista (decisão de 2026-11-28), e o perfil opcional `strict-1` os reprova no nó tocado. O valor que já falha a forma alerta só como `form.pattern.node.provenance.method`). Desde o v4.23, a regra do subagente: o que um subagente da sessão que escreve o grafo fez é do autor, com a classe do ato (`measurement` se mediu, `reading` se leu, `judges` se julgou com juízes, `derived` se derivou), e `testimony` fica para o relato de parte externa (uma pessoa, outra sessão, um adotante); veja *Quem fez: a regra do subagente* abaixo |
| `locality` | enum | opcional. `repo` `web` `host` `pessoa` `privado`; fora do enum alerta. Descreve onde está a cópia que você leu, não a classificação do documento |
| `x_*` | qualquer | outra chave alerta, não reprova |

`provenance: null` reprova. Ou o objeto vem inteiro, ou não vem.

### Quem fez: a regra do subagente (v4.23)

A classe do `method` diz como o autor do grafo chegou ao que o nó afirma. A sessão que escreve um grafo muitas vezes
passa parte do trabalho a subagentes (um worker que lê uma fonte, um script que mede). O ato deles é o ato do autor:
o nó leva a classe do que foi feito, não `testimony`. O `testimony` fica para o relato de parte externa, alguém fora
da sessão que escreve o grafo: uma pessoa, outra sessão, um adotante. É gramática, não regra nova: nenhum veredito
muda.

```yaml
# um subagente desta sessão leu a norma e citou o artigo: o ato é leitura
provenance:
  source: "https://example.org/norma-2024.html"
  locator: "art. 12, § 3º"
  method: "reading: um subagente da sessão leu o artigo e o citou"
# o dono da política disse numa reunião: é parte externa
provenance:
  source: "dono de compliance, reunião de revisão de 2026-11-14"
  locator: "ata, item 4"
  method: "testimony: dito pelo dono de compliance"
```

## Aresta

| Chave | Tipo | Regra |
|---|---|---|
| `from` | id | obr. Tem de existir no arquivo |
| `to` | id | obr. Tem de existir no arquivo |
| `edge_type` | enum | obr. `SUPPORTS` `REFUTES` `SUPERSEDES` `CAUSES` `DEPENDS_ON` `TRACES_TO` `CONSTRAINS` `HAS_STATE` `TRANSITIONS` `EMITS` `READS` `WRITES` |
| `label` | texto | |
| `trigger` | id | o evento de uma aresta `TRANSITIONS`. Tem de existir no arquivo |
| `on` | — | **proibida** (`yaml.forbidden-key-on`): use `trigger` |
| `x_*` | qualquer | |

## Aresta externa

| Chave | Tipo | Regra |
|---|---|---|
| `from` | id ou referência | id deste arquivo, ou ausente (o grafo inteiro), ou a ponta externa |
| `to` | id ou referência | obr. Exatamente uma das duas pontas é externa |
| `edge_type` | enum | obr. `SUPERSEDES` `CONSTRAINS` `SUPPORTS` `REFUTES` `TRACES_TO` `DEPENDS_ON` |
| `label` | texto | |
| `x_*` | qualquer | |

Uma referência externa é `<caminho>.kg.yaml#<id>`, ou `<caminho>.kg.json#<id>` desde o v4.7, com o caminho relativo
à raiz do repositório e escrito com `/`. Cada segmento começa por letra, dígito ou `_`, ou, desde o v4.15, por um
ponto seguido de um deles (`.github/`, `.config/`). Caminho absoluto, os segmentos `.` e `..`, `\` e `:`
reprovam.

## Perfis canônicos de `x_` (v4.11 e v4.12)

A chave `x_` segue livre no MUST: nunca reprova. Algumas chaves `x_` se repetem nos adotantes com o mesmo sentido, e
desde o v4.11 o SHOULD dá uma forma a cada uma. O perfil só é julgado quando a chave está presente, e só alerta. Um
valor fora do perfil alerta com o caminho dentro dele (`form.enum.node.x_term.labels.kind`), e um item de lista dentro
do nó também leva o caminho (`form.type.node.x_term.labels.item`). Dentro do objeto de um perfil, outra chave `x_` é
livre, e qualquer outra chave alerta. Os valores de enum são códigos, em inglês, em qualquer língua da saída.

| Chave | Onde | O que é |
|---|---|---|
| `x_term` | nó | um termo de um vocabulário de domínio, com os sinônimos e a fonte de cada um |
| `x_mirror` | nó | a cópia de um registro guardado em outro sistema (um chamado, uma tarefa, um card) |
| `x_doc_cycle` | nó | o ciclo de vida de um documento externo de que o nó depende (uma norma, uma política, um contrato) |
| `x_questionnaire` | nó | o elo entre o nó e as perguntas de um questionário externo |
| `x_severity` | nó | `critical` · `high` · `medium` · `low` · `info` |
| `x_criterion` | nó | uma versão de um critério pré-registrado (v4.12) |
| `x_measured_under` | nó | as versões de critério sob as quais um resultado foi medido (v4.12) |
| `x_measurement` | nó | uma medida como fato datado que um refutador refaz: métrica, janela, fonte, amostra de falsos positivos e quem pode contestá-la (v4.31) |
| `x_decision` | nó | uma decisão do ledger, num nó `decision`: quem decidiu, o fio de onde veio, as opções descartadas e o tema (v4.32) |
| `x_verification` | nó | a conferência de uma entrega por um caminho independente, num nó `evidence`: o método, o outro caminho, a verdade externa e de quem ela é, a diferença achada, o verdict e por que ficou unverifiable (v4.33, v4.34) |
| `x_confidence` | aresta | a certeza da ligação, de 0 a 1 |
| `x_provisional` | aresta | `true` quando a ligação ainda espera conferência |
| `x_classification` | meta | o nível de sensibilidade do grafo inteiro, um nível do esquema próprio da organização (v4.20) |
| `x_dispose_by` · `x_dispose_basis` · `x_hold` | meta | o prazo de expurgo do grafo inteiro, a base dele e a suspensão (v4.23) |
| `x_downgrade` | meta | a trilha dos rebaixamentos de nível do grafo inteiro: de, para, motivo, aprovador, referência e data (v4.24) |
| `x_ritual` | nó (`rule`, `policy`) | um ritual do agente: uma obrigação recorrente que um executor cumpre e confere, com o calendário (v4.25) |
| `x_processing_purpose` | meta | a finalidade do tratamento do dado que o grafo guarda, como ponteiro para um vocabulário com versão fixada (v4.26) |

### `x_term`

O termo é um nó (um `entity`) com `x_term`. Os nomes seguem o SKOS: `pref` é o rótulo preferido, e cada sinônimo é
`alt` (um rótulo alternativo) ou `hidden` (uma forma que se busca mas não se mostra, como um erro de digitação ou o
nome antigo de uma coluna). O que o KG-SSOT acrescenta é a verificação por sinônimo: a fonte, a versão do documento, a
data em que foi conferido e quando conferir de novo.

| Chave | Tipo | Regra |
|---|---|---|
| `pref` | texto | obr. O termo preferido |
| `lang` | texto | uma etiqueta BCP 47 (`pt-BR`, `en`) |
| `definition` | texto | |
| `notation` | texto | um código que identifica o termo (`GTIN`, um número de catálogo, `O1`) |
| `scheme` | slug | o vocabulário a que o termo pertence (v4.14): minúsculas, dígitos e hífen. Sem ele, o esquema é o grafo |
| `labels` | lista | os sinônimos, cada um um objeto com as chaves abaixo |

| Chave do sinônimo | Tipo | Regra |
|---|---|---|
| `literal` | texto | obr. O sinônimo como se escreve |
| `kind` | enum | obr. `alt` · `hidden` |
| `source` | texto | obr. De onde vem o sinônimo: uma URL, um documento, um caminho |
| `locator` | texto | onde, dentro da fonte |
| `version` | texto | a versão do documento (ou o hash dele, quando o documento não tem versão) |
| `verified_at` | *data* | quando o sinônimo foi conferido contra a fonte |
| `reverify_every` | duração | a cadência; pede `verified_at`, e o `--due` lista o sinônimo quando vence |
| `scope` | mapa | `level`: `domain` (vale no domínio inteiro), `case` (vale só num caso, nomeado em `case`) ou `condition` (vale só onde todas as condições de `when` valem, v4.27); `jurisdiction`, opcional (`BR`, `BR-SP`) |
| `retired` | booleano | `true` para o nome antigo: o sinônimo aposentado ainda resolve, marcado como aposentado. O `kg_vocab.py` lê um valor que não é booleano como aposentado, e um `status` diferente de `current` também |
| `lang` | texto | quando difere da do termo |

O termo aposentado é o nó com `status: superseded` e uma aresta `SUPERSEDES` do termo que o substitui. O
`kg_vocab.py` lista os termos, resolve um texto para o termo dele e exporta para o SKOS-XL e o Apache Ossie
(capítulo 5).

**Um código curto com nome legível (v4.14).** Um código como `O1`, `V3` ou `r16` vale desde que tenha nome. Dê a ele um
termo: o código é a `notation`, o nome é o `pref`, e o `scheme` diz a que vocabulário ele pertence, como o
`skos:notation`, o `skos:prefLabel` e o `skos:inScheme` no SKOS. O id do nó continua curto e estável. O mesmo código
pode querer dizer duas coisas em dois esquemas (a opção `O1` de uma decisão e a onda `O1` de uma recuperação): fora do
grafo dele, cite como `esquema:código`. Dentro de um esquema, um código nomeia um conceito só, então dois termos vivos
com a mesma notation no mesmo esquema alertam como `integrity.term-notation-duplicate`; o esquema do grafo tem o
nome do `meta.id`, então um esquema declarado com esse nome é o mesmo esquema. O `kg_vocab.py lint` confere os
códigos escritos nos labels e nas narrativas contra o vocabulário (capítulo 5).

```yaml
  - id: T_EAN
    node_type: entity
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.9
    verified_at: "2026-10-22"
    verified_against: "o PDF do dicionário de dados baixado em 2026-10-22"
    provenance:
      source: "https://dados.anvisa.gov.br/dados/TA_PRECO_MEDICAMENTO%20-%20Dicionario%20de%20Dados.pdf"
      locator: "itens 9, 10 e 11"
      method: "reading: o PDF baixado, verbete a verbete"
      locality: web
    label: "Código EAN: o código de 13 dígitos que identifica o país, o fabricante e o produto."
    x_term:
      pref: "Código EAN"
      lang: pt-BR
      labels:
        - literal: "GTIN"
          kind: alt
          source: "https://dados.anvisa.gov.br/dados/TA_PRECO_MEDICAMENTO%20-%20Dicionario%20de%20Dados.pdf"
          locator: "itens 9, 10 e 11"
          version: "sha256:44e8af589f6a0860"
          verified_at: "2026-10-22"
          reverify_every: P6M
          scope: {level: domain, jurisdiction: BR}
        - literal: "CO_EAN"
          kind: hidden
          source: "https://dados.anvisa.gov.br/dados/TA_PRECO_MEDICAMENTO%20-%20Dicionario%20de%20Dados.pdf"
          locator: "tabela De/Para: CO_EAN (anterior) para EAN 1 (atual)"
          retired: true
```

O exemplo inteiro, tirado do dicionário de dados aberto da CMED/ANVISA, está em
[`spec/vocab-examples/cmed-dictionary.kg.yaml`](../../../spec/vocab-examples/cmed-dictionary.kg.yaml).

Um termo em vigor é `confirmed`, com a `provenance` da fonte de onde foi adotado, como qualquer outro fato. Deixe-o
`open` só enquanto a definição ainda está em negociação: o `kg_vocab.py` resolve um termo aberto do mesmo jeito, mas a
fila de nós abertos (`kg_query --open`) listaria uma definição assentada como trabalho pendente.

**O sinônimo que só vale sob uma condição (v4.27, SHOULD).** Alguns sinônimos só estão certos quando outro campo do
dado diz algo: `desp.` quer dizer `Despacho` num documento cujo tipo é despacho, e em nenhum outro. Dê ao sinônimo
`scope.level: condition` e um `when`, uma lista não vazia de condições `{field, equals}`, que têm de valer todas (E).
`field` é o nome de um campo do seu dado, na forma das chaves do contrato (`tipo_doc`, `CO_EAN`); `equals` é texto não
vazio, comparado exato, sem a normalização dos literais; por isso, ponha aspas num número (`equals: "26"`; sem aspas,
ele é número no YAML e alerta como `form.type`). Para o OU, escreva dois sinônimos com o mesmo literal, um por
condição. Nenhum padrão lido para este perfil põe condição estruturada num rótulo: é extensão do KG-SSOT, na forma do
conjunto `dependsOn` de um ConceptMap do FHIR.

O **órgão emissor** é uma condição de nome convencionado, `{field: issuer, equals: <órgão>}`, e não uma chave própria:
o jargão de um órgão só resolve nos documentos que ele emitiu. O nível hierárquico do órgão fica no seu próprio
vocabulário de órgãos (o `equals` pode ser o `pref` de um nó `x_term` de outro esquema).

```yaml
    x_term:
      pref: "Despacho"
      labels:
        - literal: "desp."
          kind: alt
          source: "a tabela de sinônimos do caso"
          scope:
            level: condition
            when:
              - {field: tipo_doc, equals: despacho}
        - literal: "ato"
          kind: alt
          source: "a tabela de sinônimos do caso"
          scope:
            level: condition
            when:
              - {field: issuer, equals: "Secretaria Municipal de Saúde"}
              - {field: tipo_doc, equals: portaria}
```

O `kg_vocab.py lookup` resolve um sinônimo condicional só com o contexto que torna todas as condições verdadeiras,
dado por `--when campo=valor` (repetível); sem ele, o sinônimo não resolve. Um `when` com `level` `domain` ou `case`
alerta como `form.misplaced.node.x_term.labels.scope.when`, e o leitor trata o sinônimo como condicional: um `when`
acrescentado sem trocar o `level` nunca vale no domínio inteiro. Um `case` ao lado do `when` também restringe: o
sinônimo pede aquele `--case` e todas as condições. O mesmo `field` duas vezes num `when` alerta como
`integrity.term-condition-field-duplicate`. Um leitor anterior ao v4.27 lê `condition` como level desconhecido, que
nunca resolve, e assim falha fechado; ele ainda aplica em todo lugar um `when` escrito sob `level: domain`, e por isso
essa forma alerta. A recusa (o termo que se sabe fora do vocabulário) ainda não faz parte do perfil.

### `x_mirror`, `x_doc_cycle` e `x_questionnaire`

| Perfil | Obrigatório | Opcional |
|---|---|---|
| `x_mirror` | `system`, `ref`, `state` (o estado como foi copiado), `synced_at` (*data*) | `url`, `resync_every` (duração) |
| `x_doc_cycle` | `issuer`, `state`: `draft` `enacted` (publicado, em vigor a partir de um `effective_from` futuro) `in_force` `suspended` `revoked` `expired` `superseded` | `ref`, `version`, `effective_from`, `effective_to`, `updated_at`, `checked_at` (*datas*), `recheck_every` (duração, pede `checked_at`) |
| `x_questionnaire` | `name`, `questions` (uma lista não vazia) | `answer_draft`, `verdict`: `meets` `partial` `does_not_meet` `not_applicable` `unknown`, `answered_at` (*data*), `role`: `item` `evidence_request` `evidence_requirement` (v4.13) |

Uma cópia envelhece sem aviso: `synced_at` mais `resync_every` a põe no relatório de vencimento, e o mesmo vale para
`checked_at` mais `recheck_every` num documento.

O `x_questionnaire.role` separa o item do questionário da evidência em volta dele. `item`, o padrão, é o nó da pergunta
ou a resposta a ela; `evidence_request` é o pedido de evidência a uma pessoa, e `evidence_requirement` diz que evidência
um item exige. As `questions` dos dois são os itens a que servem. Sem o campo, só o prefixo do id os separa, e um prefixo
é convenção de um adotante, não do contrato. O pacote de auditoria (`kg_audit.py`, capítulo 5) o lê.

### `x_criterion` e `x_measured_under` (v4.12)

Um critério fixado antes do dado é um pré-registro, como no
[OSF Preregistration](https://www.cos.io/initiatives/prereg) e nas emendas versionadas de um registro de ensaio
clínico. Mudá-lo depois de ver o dado é uma emenda com data e motivo, nunca uma reescrita. Cada versão é um nó, e o
resultado cita o nó da versão sob a qual foi medido, com o `sha256` dessa versão. O resultado antigo fica preso à versão
antiga, e o veredito antigo nunca muda em silêncio.

| Perfil | Obrigatório | Opcional |
|---|---|---|
| `x_criterion` | `id` (estável entre as versões), `version` (texto ou inteiro), `registered_at` (uma data, ou uma data-hora RFC 3339 com fuso), `sha256` (64 hex minúsculos) e `ref` ou `text` | `amends` (o id do nó da versão anterior; pede `reason`), `reason`, `round` (texto: a rodada que motivou a emenda) |
| `x_measured_under` | `measured_at` (uma data ou uma data-hora), `criteria` (uma lista não vazia de `{criterion, sha256}`) | `subject` (um mapa livre: cenário, réplica, alvo), `verdict`, `round` (texto) |

O `criterion` é o id de um nó do mesmo grafo com `x_criterion`, ou `<caminho>#<id>` para um critério de outro grafo.
O `ref` é um caminho a partir da raiz do repositório, com fragmento opcional (`#/criteria/0` ou o `id` de um item de
lista); o `text` é o próprio critério. A emenda leva também uma aresta `SUPERSEDES` para a versão anterior.

```yaml
  - id: C_A7_V2
    node_type: claim
    plane: DEV
    status: open
    impact: 3
    confidence: 0.8
    label: "Criterion A7, version 2: passes with 8 of 10 replicas."
    x_criterion:
      id: A7
      version: 2
      registered_at: "2026-10-22T10:00:00-03:00"
      sha256: "7fb806ea1c06b6816ad43681d179143472b3c2a48b69f422c05b08339b48305a"
      text: "Passes with 8 of 10 replicas."
      amends: C_A7_V1
      reason: "Replica 3 showed that the limit was wrong."
      round: r3
  - id: E_A7_R4
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.8
    label: "Round r4 passes criterion A7 with 9 of 10 replicas."
    x_measured_under:
      measured_at: "2026-10-23T09:00:00Z"
      round: r4
      criteria:
        - criterion: C_A7_V2
          sha256: "7fb806ea1c06b6816ad43681d179143472b3c2a48b69f422c05b08339b48305a"
      verdict: passes
```

O leitor compara datas e rodadas sem calcular hash. As duas com hora comparam o instante em UTC; as duas só data
comparam o dia escrito, o que supõe as duas escritas no mesmo fuso, e o mesmo dia não diz a ordem; com uma só data, cujo fuso é desconhecido, a outra vale pelo
dia em UTC, e a distância de até um dia também não diz a ordem. Só o mesmo `round` decide (a rodada que motivou a
emenda): rodadas são rótulos, não uma ordem. A data num dia que não existe (30 de fevereiro) não é comparada. O `sha256` contra o texto ou o arquivo, e a citação de outro
grafo, são conferidos pelo `kg_criterion.py` (capítulo 5).

### `x_measurement` (v4.31)

A medida que só um agente relata é uma afirmação sobre uma rodada que ninguém mais vê. O `x_measurement` a torna um
fato datado que um refutador refaz: o que foi medido, em que janela, rodando o quê, quantos falsos positivos uma
amostra achou e que papel pode contestá-la. A regra sob a qual se mediu não muda: é o `x_measured_under` do mesmo nó,
que cita a versão do `x_criterion` (v4.12).

| Chave | Regra |
|---|---|
| `metric` | obr. Um mapa: `name` (obr., texto não vazio), `unit` (texto não vazio) |
| `window` | obr. Um mapa: `from` e `to` (os dois obr.), cada um uma data ou uma data-hora RFC 3339 com fuso, a forma do `x_criterion.registered_at` |
| `source` | obr. Texto não vazio: o comando ou o arquivo que o refutador roda de novo |
| `fp_sample` | Um mapa: `n` (inteiro de 1 em diante), `false_positives` (inteiro de 0 em diante) e `method` (texto não vazio), os três obrigatórios quando a amostra está lá |
| `contestable_by` | obr. Texto não vazio: o papel que pode contestar a medida, nunca uma pessoa |

```yaml
  - id: E_GATE_ADHERENCE_1130
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.8
    label: "92% das PRs de novembro rodaram o gate antes do merge."
    provenance:
      source: "ops/measure-adherence.sh"
      locator: "receipt:core/session-1204/adherence.json"
      method: "measurement: o script de aderência sobre as PRs de novembro"
      scheme: receipt
    x_measured_under:
      measured_at: "2026-12-01"
      criteria:
        - criterion: C_ADHERENCE_V1
          sha256: "7fb806ea1c06b6816ad43681d179143472b3c2a48b69f422c05b08339b48305a"
    x_measurement:
      metric: {name: "PRs que rodaram o gate antes do merge", unit: "fração das PRs"}
      window: {from: "2026-11-01", to: "2026-11-30"}
      source: "bash ops/measure-adherence.sh --from 2026-11-01 --to 2026-11-30"
      fp_sample: {n: 20, false_positives: 1, method: "leitura cega de 20 PRs sorteadas"}
      contestable_by: "refutador da esteira"
```

Fora da forma, uma chave alerta como `form.<tipo>.node.x_measurement.<campo>`, como nos outros perfis do nó; no
`meta`, o `x_measurement` não é julgado, como o `x_criterion` e o `x_measured_under`. O leitor traz três avisos:
`integrity.measurement-without-rule` (sem `x_measured_under` com ao menos um critério: a medida sem regra citada),
`integrity.measurement-window-inverted` (`window.from` depois de `window.to`) e
`integrity.measurement-fp-exceeds-sample` (mais falsos positivos que itens na amostra). A janela se compara como as
datas do critério acima: duas data-horas como instantes em UTC, duas datas pelo dia escrito (o mesmo dia é uma janela
de um dia, não uma invertida), e com uma só data, de fuso desconhecido, a distância de até um dia é dúvida, e a dúvida
não é acusada. O dia que não existe não é comparado. A regra para a qual a citação aponta é conferida pelos avisos do
critério; este só pede que a citação exista.

### `x_decision` (v4.32)

Um ledger de decisões registra cada decisão do dia como nó datado, num grafo por mês por repositório. O que quebra um
ledger é a regra que muda três vezes em três dias sem nada no grafo dizer que decisão substituiu qual. O `x_decision`
dá a cada decisão um `theme` estável, para o leitor ver duas decisões fechadas sobre a mesma regra, e diz quem decidiu,
de onde veio e o que ficou de fora. Mora num nó `decision`.

| Chave | Regra |
|---|---|
| `decided_by` | obr. Texto não vazio: o papel ou a pessoa com autoridade para decidir |
| `source_url` | obr. Texto não vazio: o fio de onde a decisão veio (o link da conversa, o PR, a ata). A forma de URL não é julgada |
| `rejected` | obr. Lista de textos não vazios, uma opção descartada por item. Pode ser vazia |
| `theme` | obr. Um slug (letras minúsculas, dígitos e hífen, como o `meta.slug`): o nome estável da regra que as decisões do ledger mudam com o tempo |

No texto que não pode ser vazio, só espaço, inclusive o Unicode, conta como vazio, como no v4.23.

```yaml
  - id: D_AUTH_TOKEN_TTL_1202
    node_type: decision
    plane: DEV
    status: done
    impact: 3
    confidence: 0.8
    verified_at: "2026-12-02"
    label: "O token de acesso da acme-pipeline expira em 15 minutos."
    narrative: "Decidida na conversa do dia, depois da revisão do vazamento de token."
    provenance:
      source: "https://chat.example.com/acme-pipeline/threads/1202"
      locator: "a mensagem que fechou a decisão"
      method: "testimony: o tech lead decidiu na conversa"
    x_decision:
      decided_by: "tech lead da acme-pipeline"
      source_url: "https://chat.example.com/acme-pipeline/threads/1202"
      rejected:
        - "manter o token de 1 hora"
        - "token sem expiração"
      theme: auth-token-ttl
```

Não há campo para o que a decisão substitui: a substituição é a aresta `nova SUPERSEDES antiga`, e a decisão antiga
vai a `superseded`. Fora da forma, uma chave alerta como `form.<tipo>.node.x_decision.<campo>` (o item da lista como
`form.<tipo>.node.x_decision.rejected.item`), e outra chave sem `x_` dentro do perfil como `form.unknown-key`. Num nó
que não é `decision`, o `x_decision` alerta como `form.misplaced.node.x_decision`, como o `x_ritual` (v4.25); no
`meta`, não é julgado, como os outros perfis do nó.

O leitor traz um aviso, `integrity.decision-theme-without-supersedes`: dois nós `decision` com status `done` no mesmo
grafo têm o mesmo `theme` (comparado exato, e só o theme na forma de slug) e nenhum caminho de arestas `SUPERSEDES`
liga um ao outro, num sentido ou no outro. O caminho conta só a lista `edges` e é transitivo: `A SUPERSEDES B` e `B
SUPERSEDES C` cobrem o par A e C. Duas arestas que chegam ao mesmo nó (`B SUPERSEDES A` e `C SUPERSEDES A`) não cobrem
B e C: as duas trocaram A, e nenhuma trocou a outra. A decisão `superseded` ou `refuted`, e a que não está `done`, fica
de fora. Um aviso por par, no nó mais novo: o de `verified_at` posterior quando a ordem é certa (a regra de fuso das
datas do critério, acima), e, sem isso, o declarado depois em `nodes`. Três decisões fechadas do mesmo tema sem aresta
dão três pares e três avisos. Limites declarados: a aresta das `external_edges` não conta, e o leitor lê um arquivo só,
então o mesmo tema nos grafos de dois meses não é comparado.

### `x_verification` (v4.33)

Um número derivado de uma consulta sobre um conjunto de dados pode estar errado de um jeito que só outro caminho
mostra: um item que ficou de fora, uma duplicata entre tenants, o período errado. O `x_verification` registra a
conferência de uma entrega por um caminho independente, como nó, para o grafo mostrar qual conferência rodou, contra o
que se reconciliou e o que ela achou. Vai num nó `evidence`: a conferência é um fato observado por outro caminho. A
entrega que ela confere é outro nó (em geral uma `claim`), ligado por uma aresta que sai da verificação.

| Chave | Regra |
|---|---|
| `method` | obr. Texto não vazio: como a conferência foi feita |
| `independent_path` | obr. Texto não vazio: o outro caminho, como outra consulta, outra fonte ou um verificador de contexto limpo, que recebe só a pergunta e o acesso, nunca a resposta que confere |
| `verdict` | obr. `confirmed`, `diverged` ou `unverifiable` |
| `external_truth` | Texto não vazio: contra o que a entrega foi reconciliada, como a fatura, o extrato do banco, o relatório do sistema de origem (que é `organization`, não externo), um total conhecido ou uma amostra conferida à mão. Ausente quando não há |
| `external_relation` | `third_party`, `organization` ou `self`: de quem é a verdade externa (v4.34). `third_party` é um terceiro fora da organização, como a fatura do fornecedor ou o extrato do banco. `organization` é interna à organização: o relatório do sistema de origem da própria empresa é independente do caminho da consulta, mas não é externo. `self` vem do próprio autor da entrega. Obrigatória quando há `external_truth` (v4.36) |
| `unresolved_reason` | Texto não vazio: por que a conferência ficou `unverifiable`, como a diferença de corte, timing ou escopo ainda não reconciliada, a fonte inacessível ou que não conhece o assunto, ou o canal duvidoso (v4.34). Obrigatória quando há `external_truth` e o verdict é `unverifiable` |
| `divergence` | Texto não vazio: a diferença achada entre a entrega e o caminho independente, com o número e a unidade dentro do texto. Obrigatória quando o verdict é `diverged` |

Em texto que não pode ser vazio, só espaço, inclusive o Unicode, conta como vazio, como no v4.23. Desde o v4.34,
`external_truth` com o verdict `unverifiable` e sem `unresolved_reason` alerta como
`form.required.node.x_verification.unresolved_reason`. Ter a verdade externa à mão não decide o verdict: a diferença
tem de ser investigada antes de refutar, e a conferência que não fechou diz por quê. Até o v4.33, `external_truth` com
`unverifiable` alertava como `form.exclusive.node.x_verification`; esse código saiu.

**Quando a verdade externa refuta sozinha (v4.34).** A regra se apoia nas normas internacionais de auditoria sobre
evidência de auditoria e confirmação externa (ISA 500 e ISA 505). A verdade externa refuta a entrega sozinha, com o
verdict `diverged` e a aresta `REFUTES`, só quando três condições valem juntas:

1. a fonte é `third_party` e conhece o assunto;
2. nenhum caminho próprio a contradiz;
3. a diferença foi investigada e não se explica por corte, timing ou escopo, e a `divergence` registra isso.

Quando a refutação se apoia só na verdade externa e essas condições não valem, ela não refuta. A fonte
`organization`, ou o terceiro que conhece pouco o assunto, só baixa a `confidence`. A diferença ainda não reconciliada,
a fonte inacessível ou o canal duvidoso deixam o verdict `unverifiable`, com `unresolved_reason`. A refutação que se
apoia em outra coisa, como a conferência pelo caminho independente, segue podendo dar `diverged`: a `divergence` diz em
que ela se apoia, e o verdict fica.

A aresta vai da verificação para a entrega, com os tipos que o contrato já tem: `SUPPORTS` quando o verdict é
`confirmed`, `REFUTES` quando é `diverged` e `TRACES_TO` quando é `unverifiable`. Não há campo para a entrega. A
correção posterior é a entrega nova com `SUPERSEDES` para a errada, que vai a `superseded`; até lá, quando a entrega
está no mesmo grafo, a `REFUTES` mantém o `integrity.refutes-unreconciled` nela. Com a entrega em outro grafo (a
`REFUTES` nas `external_edges`), nada cobra a correção: o grafo da verificação não vê uma `SUPERSEDES` no outro grafo,
como acontece com qualquer `REFUTES` externa. O exemplo mostra a cadeia inteira, num grafo só:

```yaml
  - id: C_MESSAGING_COST_1204
    node_type: claim
    plane: DEV
    status: superseded
    impact: 3
    confidence: 0.8
    label: "O custo mensal de mensageria da acme-pipeline em novembro é 4.200 unidades."
  - id: C_MESSAGING_COST_1205
    node_type: claim
    plane: DEV
    status: open
    impact: 3
    confidence: 0.8
    label: "O custo mensal de mensageria da acme-pipeline em novembro é 7.100 unidades, com o item que faltava."
  - id: E_COST_CHECK_1204
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.8
    label: "A conferência independente do custo de mensageria de novembro."
    provenance:
      source: "relatorios/custo-2026-11.csv"
      locator: "a linha do total"
      method: "measurement: a consulta do verificador de contexto limpo"
    x_verification:
      method: "outra consulta ao mesmo banco, escrita só a partir da pergunta"
      independent_path: "um verificador de contexto limpo, que recebeu só a pergunta e o acesso de leitura"
      external_truth: "a fatura de novembro do fornecedor"
      external_relation: third_party
      divergence: "o total diverge em 2.900 unidades: o maior item de custo ficou de fora; mesmo mês e escopo"
      verdict: diverged
edges:
  - from: E_COST_CHECK_1204
    to: C_MESSAGING_COST_1204
    edge_type: REFUTES
  - from: C_MESSAGING_COST_1205
    to: C_MESSAGING_COST_1204
    edge_type: SUPERSEDES
```

Fora da forma, uma chave alerta como `form.<tipo>.node.x_verification.<campo>`, e outra chave sem `x_` dentro do perfil
como `form.unknown-key`. Num nó que não é `evidence`, o `x_verification` alerta como
`form.misplaced.node.x_verification`, como o `x_decision` (v4.32); no `meta`, não é julgado.

O leitor traz dois avisos, numa `evidence` viva (nem `superseded` nem `refuted`) com `x_verification`, contando as
arestas que saem dela em `edges` e nas `external_edges` (o alvo não é procurado: a entrega em outro grafo conta):
`integrity.verification-without-delivery`, quando nenhuma `SUPPORTS`, `REFUTES` ou `TRACES_TO` sai dela, e
`integrity.verification-verdict-edge-mismatch`, quando a aresta contradiz o verdict (`confirmed` com uma `REFUTES`,
`diverged` sem `REFUTES` ou com uma `SUPPORTS`, `unverifiable` com uma `SUPPORTS` ou uma `REFUTES`). Uma `TRACES_TO` a
mais, para a regra ou para uma medida, não contradiz. Um aviso por nó.

Desde o v4.34, um terceiro aviso olha só o nó, não as arestas dele:
`integrity.verification-diverged-without-third-party`, numa `evidence` viva cujo verdict é `diverged`, com
`external_truth` não vazio e `external_relation` `self` ou `organization`. Essa fonte não refuta sozinha. Se a
refutação se apoia em outra coisa, como o caminho independente, a `divergence` o diz e o verdict fica. Se ela se apoia
só nessa fonte, baixe a confiança ou investigue a diferença antes de refutar. Sem `external_truth` válido, o
`external_relation` não descreve nada e não é comparado. Sem `external_relation`, este aviso de integridade não
dispara; desde o v4.36, a forma pede a chave sempre que há `external_truth`, como
`form.required.node.x_verification.external_relation`. O valor fora do enum já alerta no perfil, como
`form.enum.node.x_verification.external_relation`, e não é comparado.

A verificação de uma medida (`x_measurement`, v4.31) é o mesmo nó, com a aresta para o nó da medida: o refutador nomeado
no `contestable_by` roda o `source` de novo e registra o resultado como uma `evidence` com `x_verification` que
`SUPPORTS` ou `REFUTES` a medida. A regra sob a qual a medida foi feita segue no `x_measured_under` dela.

### `x_classification` (v4.20)

`meta.x_classification` marca o quanto o grafo inteiro é sensível: um nível, escrito como slug (letras minúsculas,
dígitos e hífen), como `confidential`. O contrato fixa só a forma. Os níveis e a ordem deles são da organização e moram
na política do servidor que entrega o grafo, nunca no grafo: no `kg-mcp`, os `levels` da política de áreas (capítulo
5). O nível fora da forma alerta como `form.pattern.meta.x_classification`, e o valor que não é texto como
`form.type.meta.x_classification`.

```yaml
meta:
  id: folha-2026
  x_classification: confidential
```

A unidade é o grafo. O nó mais sensível que o resto do grafo vai para um grafo próprio, com o nível no `meta` dele. Por
isso `x_classification` no nó não é perfil, e alerta como `form.misplaced.node.x_classification`, com qualquer valor.
Na aresta, é uma chave `x_` livre.

O rótulo é marcação que a política do servidor faz valer na leitura, não controle de acesso nó a nó: um leitor que
ignora a política vê o grafo como qualquer outro. Mover um nó para outro arquivo não o tira do histórico do git, onde a
versão antiga ainda o guarda.

Como exemplo de mapeamento, não como padrão: o TLP 2.0 da FIRST nomeia audiências (`clear`, `green`, `amber`,
`amber-strict`, `red`) para a troca entre organizações, e declara que não é um esquema formal de classificação. A
organização que o usa escreve esses nomes como os seus `levels`, nessa ordem.

### `x_dispose_by`, `x_dispose_basis` e `x_hold` (v4.23)

O prazo de expurgo do grafo inteiro. `x_dispose_by` é a data do calendário, `AAAA-MM-DD` e entre aspas, até a qual o
grafo deve ser descartado: um teto máximo, com nome de ação, porque *retain* quer dizer guarda mínima (como no
`retain_for` do nó). `x_dispose_basis` é a base do prazo, num texto não vazio: a lei, o contrato ou a decisão. `x_hold`
suspende o descarte: um mapa com `reason` (um texto não vazio) e `until` (a data em que a suspensão caduca, porque uma
suspensão sem fim é um prazo que nunca chega). Outra chave dentro do `x_hold` é livre.

```yaml
meta:
  id: client-onboarding-2026
  x_classification: confidential
  x_dispose_by: "2031-12-31"
  x_dispose_basis: "contrato de serviço, cláusula 9: apagar os dados do cliente cinco anos depois do fim"
  x_hold:
    reason: "pedido de preservação no processo 123"
    until: "2032-06-30"
```

O contrato julga só a forma, e só quando a chave está presente: a data fora de `AAAA-MM-DD` ou fora do calendário
alerta como `form.pattern.meta.x_dispose_by`, um número como `form.type.meta.x_dispose_by`, a base vazia (ou só de espaço, inclusive o espaço Unicode,
como o NBSP e o ideográfico) como `form.pattern.meta.x_dispose_basis` e a suspensão sem `until` como `form.required.meta.x_hold.until`. Cada chave é
julgada sozinha. A data já passada vale. O vencimento nunca entra no veredito, para o mesmo commit não passar num dia e
reprovar no outro: quem o lista é o `kg_validate.py --due` (capítulo 5). A unidade é o grafo: no nó, as três chaves
alertam como `form.misplaced.node.<chave>`, como o `x_classification`. O nó que tem de sair antes do resto vai para um
grafo próprio.

Com `x_dispose_by` no grafo, o `retain_for` de um nó é um conflito que o dono decide: o `retain_for` não diz de quando
conta, então o `--due` lista todo nó com ele como `dispose_conflict` e nunca calcula qual prevalece.

#### O procedimento de descarte

1. **O vencimento abre o procedimento; nenhuma ferramenta apaga.** O `kg_validate.py --due` lista o grafo como
   `EXPURGO VENCIDO` na data e depois dela. O dono do grafo decide: descartá-lo, renovar o prazo com uma base nova ou
   suspendê-lo.
2. **A suspensão vem antes.** O grafo com um `x_hold` cujo `until` não passou sai como `EXPURGO SUSPENSO` e espera.
   Passado o `until`, a suspensão caduca, e o grafo volta a vencer (`hold_expired_on` no JSON). A suspensão cujo `until`
   não se lê também não suspende, e a entrada o diz (`hold_unreadable`); o prazo que não é data sai como
   `EXPURGO ILEGÍVEL`, porque o prazo que nunca é medido é um prazo que nunca chega.
3. **O descarte é um commit.** Tire o arquivo, e toda cópia dele no repositório (um `.kg.json` exportado, uma projeção,
   um índice), numa mudança revisada.
4. **O registro é agregado.** Registre o descarte numa entrada agregada, como o termo de eliminação da prática de
   arquivo: quantos grafos, as datas do mais antigo e do mais novo, a base, quem decidiu e a data. Nunca a listagem dos
   grafos ou dos nós descartados no repositório: os ids deste formato são descritivos (`D_HIRE_ANA_SILVA`), e a lista
   guardaria o nome que foi apagado.
5. **O histórico do git guarda o que saiu da árvore.** Tirar o arquivo o tira dos próximos commits, não do histórico,
   onde as versões antigas ainda o têm. Reescrever o histórico (o `git filter-repo`, por exemplo) muda só este
   repositório: não alcança clones, forks, espelhos e caches que já têm os commits antigos. O prazo não substitui a
   primeira decisão: o dado que tem de sumir de vez fica melhor fora de um repositório compartilhado desde o começo.

### `x_downgrade` (v4.24)

A trilha dos rebaixamentos de nível do grafo inteiro. Baixar o `x_classification` é um ato com motivo, com uma segunda
pessoa e com registro, não uma edição silenciosa do rótulo (a prática de mercado: o rótulo de sensibilidade rebaixado
com justificativa, o push barrado contornado com motivo e aprovação). `x_downgrade` é uma lista, do registro mais antigo
ao mais novo, um registro por rebaixamento:

```yaml
meta:
  id: payroll-2026
  x_classification: internal
  x_downgrade:
    - from: restricted
      to: internal
      reason: "a folha de 2026 foi publicada no relatório anual"
      approved_by: "dpo@example.org"
      ref: "https://example.org/acme/kg/pull/42"
      date: "2026-11-16"
```

| Chave | Forma |
|---|---|
| `from` · `to` | o nível de antes e o de depois, na forma de slug do `x_classification` |
| `reason` | o motivo, em texto não vazio (só espaço, inclusive o Unicode, conta como vazio) |
| `approved_by` | quem aprovou, em texto não vazio; escreva o e-mail, que o gate compara com o autor do commit |
| `ref` | a referência da aprovação (o pull request, o chamado, a ata), em texto não vazio |
| `date` | a data da aprovação, `AAAA-MM-DD` no calendário, entre aspas |

Outra chave dentro de um registro é livre. Lista, e não mapa, porque o grafo pode ser rebaixado mais de uma vez, e o
registro anterior é a trilha: trocar um mapa apagaria do arquivo o rebaixamento anterior. A trilha só cresce: o
registro que já está lá não é apagado nem mudado, e o próximo vem depois dele.

O contrato julga só a forma, e só quando a chave está presente: o valor que não é lista alerta como
`form.type.meta.x_downgrade`, a lista vazia como `form.range.meta.x_downgrade`, o registro que não é mapa como
`form.type.meta.x_downgrade.item`, a chave que falta como `form.required.meta.x_downgrade.<chave>` (por exemplo
`form.required.meta.x_downgrade.approved_by`) e o valor fora da forma como `form.pattern.meta.x_downgrade.<chave>` ou
`form.type.meta.x_downgrade.<chave>`. Cada registro da trilha é julgado. No nó, `x_downgrade` não é perfil e alerta como
`form.misplaced.node.x_downgrade`; na aresta, é chave `x_` livre.

O contrato não diz quando o registro é exigido: a queda do nível só se vê entre duas versões do grafo, e pela ordem dos
níveis, que é da política da organização e não do grafo. Isso é do `kg_gate.py --classification-downgrade` (capítulo
5), que compara cada grafo com a base e pede que o último registro seja esta queda, venha depois da trilha da base, que
fica como era, e nomeie um aprovador que não mudou o nível.

### `x_processing_purpose` (v4.26)

A finalidade do tratamento do dado que o grafo guarda, como ponteiro para um vocabulário com versão fixada. O contrato
não carrega catálogo de finalidades: julga só a forma do ponteiro, e o significado fica no vocabulário, seja um
externo, como o DPV (Data Privacy Vocabulary) do grupo comunitário de privacidade do W3C, seja o do próprio adotante.
É uma lista, um item por finalidade:

```yaml
meta:
  purpose: "o propósito deste grafo"            # outra chave: o propósito do GRAFO
  x_processing_purpose:                         # a finalidade do TRATAMENTO do dado que o grafo guarda
    - ref: "https://w3id.org/dpv#ServiceProvision"
      scheme: dpv
      release: "https://w3id.org/dpv/2.0"
    - ref: "docs/vocab/purposes.kg.yaml#T_PURPOSE_CUSTOMER_SUPPORT"
      scheme: acme
      label: "atendimento de suporte"
```

| Chave | Forma |
|---|---|
| `ref` | obrigatório: um IRI absoluto `https://` numa forma simples (`https://` seguido de texto sem espaço), para um vocabulário externo, ou a forma `<caminho>.kg.yaml#<id>` do `externalRef`, para um nó `x_term` do seu próprio vocabulário no mesmo repositório |
| `scheme` | obrigatório: o slug do vocabulário (minúsculas, dígitos e hífen), como no `x_term.scheme`; não aceita ponto, e por isso não carrega versão |
| `release` | o IRI `https://` do release datado do vocabulário; obrigatório quando o `ref` é IRI, porque o namespace de um vocabulário como o DPV não muda entre versões, e é o release que fixa uma |
| `label` | opcional: o texto humano da finalidade, não vazio; nunca dado pessoal nem nome de cliente, porque vai para o git |

Um vocabulário de finalidades compartilhado por vários repositórios vai pela forma IRI: a forma local vale só no mesmo
repositório, como o `externalRef`. Outra chave sem `x_` dentro do item alerta como `form.unknown-key`. O nome longo
evita a colisão com `meta.purpose` (o propósito do grafo) e com `x_ritual.purpose` (o propósito do ritual).

O contrato julga só a forma, e só quando a chave está presente: o valor que não é lista alerta como
`form.type.meta.x_processing_purpose`, a lista vazia como `form.range.meta.x_processing_purpose`, o item que não é
mapa como `form.type.meta.x_processing_purpose.item`, a chave que falta como
`form.required.meta.x_processing_purpose.<chave>` (por exemplo `form.required.meta.x_processing_purpose.release` no
IRI sem release) e o valor fora da forma como `form.pattern.meta.x_processing_purpose.<chave>` ou
`form.type.meta.x_processing_purpose.<chave>`. Do `ref` local só a forma é julgada: se o arquivo e o nó existem, e se o
nó tem `x_term`, não é conferido. O IRI também não é validado: o host, a barra invertida e o caractere de controle passam
pela forma simples, e um `label` só com caracteres invisíveis (U+200B, U+0085) passa como texto, como nos outros
perfis. Item repetido não alerta. No nó, `x_processing_purpose` não é perfil e alerta como
`form.misplaced.node.x_processing_purpose`; na aresta, é chave `x_` livre. Grafo sem a chave não vê nada novo.

### `x_ritual` (v4.25)

Um ritual do agente é uma obrigação recorrente que um executor cumpre e confere: todo dia útil às 08:00, cada pessoa
recebe o briefing; a cada entrada de pessoa, o agente confere o acesso e o dono. O ritual é um perfil sobre um tipo de
nó que já existe, `rule` (uma regra de negócio) ou `policy` (uma política que governa regras), nunca um tipo de nó
próprio. A definição e cada execução são objetos distintos, como um CronJob e os Jobs dele: o nó com `x_ritual` é a
definição, e a execução que importa vira um nó `evidence` com uma aresta `TRACES_TO` para o ritual.

```yaml
- id: R_MORNING_BRIEFING
  node_type: rule
  plane: DEV
  status: open
  impact: 3
  confidence: 0.9
  label: "Todo dia útil às 08:00 (America/Sao_Paulo), cada pessoa recebe o briefing por mensagem direta."
  owner: ops-lead
  reverify_every: P3D
  x_ritual:
    purpose: "nenhuma pendência, card atrasado ou promessa do agente passa um dia sem ser vista pelo dono"
    kind: deterministic
    autonomy: notify
    emits: com.example.ritual.briefing.completed
    sources:
      - channel: linear
      - channel: slack
        ref: "menções e fios abertos do dia anterior"
    delivery:
      - channel: slack
        to: "mensagem direta a cada pessoa"
    promote: on_failure
    calendar:
      rrule: "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;BYHOUR=8;BYMINUTE=0;BYSECOND=0"
      dtstart: "20261116T080000"
      tz: America/Sao_Paulo
```

A cadência que o contrato julga é a que o nó já tem: `reverify_every` é o maior intervalo entre duas execuções (`P3D` para um ritual de segunda a sexta, de sexta a segunda), que o
`kg_validate.py --due` já relata, e `reverify_on` é o evento que dispara (o `type` CloudEvents). O `owner` é o papel que
aprova a mudança do ritual. O `verified_at` e o `verified_against` andam com cada execução que passa: a data da
execução e a execução que ele cita.

| Chave | Obrigatória | Forma |
|---|---|---|
| `purpose` | sim | o que o ritual protege, em texto não vazio; o `label` diz o que ele faz |
| `kind` | sim | `deterministic` (um script mede) ou `judgment` (o agente lê e avalia) |
| `autonomy` | sim | `notify` (só mede e avisa) ou `act` (age quando a ação é segura) |
| `emits` | sim | o `type` CloudEvents que cada execução emite, com prefixo DNS reverso (`com.example.ritual.briefing.completed`) |
| `sources` | não | uma lista não vazia de `{channel, ref}`: `channel` em slug, `ref` em texto |
| `delivery` | não | uma lista não vazia de `{channel, to}`: `channel` em slug, `to` em texto (o papel ou o destino) |
| `promote` | não | que execução vira nó: `on_failure` (o padrão), `on_change` ou `every_run` |
| `calendar` | não | `{rrule, dtstart, tz}`, a recorrência da RFC 5545 |

Os canais não têm lista de valores: são da organização, e acrescentar um não muda o contrato. Outra chave `x_` dentro
do perfil, do calendário ou de um item é livre; qualquer outra chave alerta como `form.unknown-key`. Não há `status`
aninhado: o resultado de uma execução mora no nó `evidence`.

Com `x_ritual`, o nó sem `owner` alerta como `form.required.node.owner`, e o nó sem `reverify_every` e sem
`reverify_on` alerta como `form.required.node.x_ritual.cadence` (`cadence` é o nome da regra, não uma chave): o
calendário sozinho não basta, porque ainda não é julgado. Em outro tipo de nó, o perfil alerta como
`form.misplaced.node.x_ritual`; na aresta, é chave `x_` livre. Uma chave fora da forma alerta com o caminho, como
`form.enum.node.x_ritual.kind` ou `form.pattern.node.x_ritual.sources.channel`.

**O calendário.** `rrule` é o valor de uma RRULE da RFC 5545, sem o prefixo `RRULE:`, `dtstart` é a primeira
ocorrência, e `tz` é o fuso IANA, de modo que as duas linhas vão para o iCalendar como estão:

```text
DTSTART;TZID=America/Sao_Paulo:20261116T080000
RRULE:FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;BYHOUR=8;BYMINUTE=0;BYSECOND=0
```

O perfil aceita um subconjunto estrito da RFC, nunca um superconjunto, e tudo o que passa é RFC 5545 válida:

- `rrule` em maiúsculas, `FREQ` primeiro e uma vez, cada outra parte `NOME=VALOR` com um dos 14 nomes da gramática e
  sem parte repetida, nunca `COUNT` com `UNTIL`, `COUNT` e `INTERVAL` positivos, os valores nas faixas da gramática, e
  as regras entre partes da prosa da RFC: `BYDAY` numerado só em `MONTHLY` ou `YEARLY` (e não com `BYWEEKNO`),
  `BYMONTHDAY` não em `WEEKLY`, `BYYEARDAY` não em `DAILY`, `WEEKLY` nem `MONTHLY`, `BYWEEKNO` só em `YEARLY`,
  `BYSETPOS` só com outra parte `BYxxx`. O `UNTIL` é data e hora, em UTC quando o `dtstart` está em UTC ou tem `tz`, e
  local quando o `dtstart` flutua. Toda regra alerta como `form.pattern.node.x_ritual.calendar.rrule`.
- `dtstart` é data e hora na forma básica da RFC 5545 (`20261116T080000`, no calendário, a partir do ano 0001: o ano
  0000, que a gramática da RFC admite, alerta, como em toda data do contrato), não na forma estendida do RFC 3339: local com `tz`, ou em UTC (`20261116T110000Z`) sem ele. Fora da forma, alerta como
  `form.pattern.node.x_ritual.calendar.dtstart`; o `tz` com horário em UTC, como
  `form.exclusive.node.x_ritual.calendar`; a hora local sem `tz`, que flutuaria com a máquina que a lê, como
  `form.required.node.x_ritual.calendar.tz`.
- `tz` tem a forma de um nome da base de fusos da IANA (`America/Sao_Paulo`, `Etc/UTC`): partes de 1 a 14 caracteres
  entre letras ASCII, dígitos, `.`, `-`, `_` ou `+`, separadas por `/`, cada uma começando por letra ou `_` (como todo
  nome da base, o que também exclui `-`, `.`, `..` e um deslocamento como `+0300`), e nunca `Etc/Unknown`. Fora da
  forma, alerta como `form.pattern.node.x_ritual.calendar.tz`. Se o nome existe na base não é julgado: depende da
  máquina (o Windows não tem base, e a do sistema muda de versão), e o mesmo commit passaria num lugar e reprovaria no
  outro. Por isso um nome com a forma certa que não está na base, como `UTC-3`, `GMT+3` ou `EST5`, passa.

O calendário é julgado só pela forma. O contrato não expande as ocorrências, não calcula a próxima execução, não
confere se o `dtstart` está sincronizado com a regra e não lê `RDATE`, `EXDATE` nem as extensões da RFC 7529 (`RSCALE`,
`SKIP`): a próxima execução é derivada por quem a mostra, nunca gravada no grafo. Os padrões do schema são gerados de
uma tabela da gramática, sem lookahead, e todo leitor que passa na suíte os lê do mesmo jeito.

**Uma execução.** O executor emite um CloudEvents por execução, com o `type` do `emits` e o `subject` igual ao ritual
(`<meta.id>#<id do nó>`), a forma de «Registrar um evento externo», abaixo. Nem toda execução vira nó: o `promote` diz
qual vira. A execução promovida é um nó `evidence` com `x_event`, o `x_outcome` dela (`pass`, `fail` ou `error`,
recomendado e não julgado) e uma aresta `TRACES_TO` para o ritual. Não registre a execução que falhou com `REFUTES` no
ritual: a falha de um dia diz que a obrigação não foi cumprida naquele dia, não que a regra é falsa.

**O relatório do ritmo.** O `kg_validate.py --rituals` (capítulo 5, desde a 4.55.0) lê as execuções, do grafo e do
registro de execuções do executor, e lista por dono o ritual com falha aberta, nunca executado, atrasado, só por evento
ou em dia. O registro é o mesmo CloudEvents, uma linha por execução, com o resultado na extensão `kgssotoutcome`.

## Registrar um evento externo (forma recomendada, não normativa)

Um e-mail, uma mensagem de chat, uma edição de wiki, um webhook de repositório ou um aviso de nuvem chega ao Company
Brain por um coletor. Esta é a forma que recomendamos para o nó que o registra. Ela **não** é perfil canônico: o
contrato não julga o `x_event`, e um grafo que o escreva de outro jeito mantém o veredito. A forma está aqui para que
os coletores escrevam os mesmos nomes e os leitores possam contar com eles.

**O nó é um `evidence`.** Sem tipo novo de nó: o tipo `event` quer dizer um evento de domínio, que muda um `state`,
não uma mensagem que chegou.

**O `x_event` usa os nomes dos atributos de contexto do núcleo do CloudEvents 1.0.**

| Atributo | Obrigatório | Regra (do CloudEvents) |
|---|---|---|
| `specversion` | sim | `"1.0"`, entre aspas, para o YAML o manter como texto |
| `id` | sim | texto não vazio, posto pelo produtor |
| `source` | sim | uma URI-reference não vazia: onde o evento aconteceu |
| `type` | sim | texto não vazio, com prefixo em DNS reverso (`com.example.wiki.page.updated`) |
| `subject` | não | texto não vazio: do que, dentro do `source`, o evento trata |
| `time` | não | quando o evento aconteceu, uma data-hora RFC 3339 com fuso, **entre aspas**: sem aspas, o YAML lê um timestamp, não um texto |
| `datacontenttype` | não | o tipo de mídia do corpo (`application/json`, `message/rfc822`) |
| `dataref` | não | um ponteiro para o corpo gravado, o mesmo arquivo do `provenance.source` |

**A integridade vem de fora do evento.** Nenhum atributo do CloudEvents carrega hash ou assinatura do conteúdo. O
coletor grava o corpo aceito como arquivo, e o `provenance.source` e o `provenance.sha256` apontam para ele, então o
`kg_trace.py check` (capítulo 5) reprova quando o arquivo muda depois de gravado.

**Três horas, três campos.** O `x_received_at`, no nó ao lado do `x_event`, é quando o coletor recebeu o evento, uma
data-hora RFC 3339 entre aspas. Ele não é o `x_event.time`, quando o evento aconteceu na origem, nem o `verified_at`,
quando alguém conferiu a evidência.

**A idempotência é `source` + `id`.** Um reenvio do mesmo evento pode repetir os dois, e o coletor o trata como
duplicata: um evento, um nó. O identificador de uma entrega (o `jti` de um token assinado, o id de entrega de um
webhook) não é o `id` do evento, porque um reenvio ganha um novo.

**Sem assinatura conferida, o nó fica `open`.** Como a origem foi verificada vai no `provenance.method`: `measurement`
quando o coletor conferiu uma assinatura, `reading` quando só gravou o que chegou. Só uma origem conferida deixa o nó
ser `confirmed`.

**Sem `null`.** Atributo ausente não aparece. O CloudEvents lê `null` como ausente, e o grafo mantém um jeito só de
dizer isso.

O que não fazer:

- **Fazer de cada evento um nó.** A fila fica no armazém do coletor. Vira nó só o evento que uma regra declarada
  promove, porque serve a uma pergunta ou a uma decisão.
- **Pôr o corpo no grafo.** O corpo fica no arquivo gravado. O `label` diz o fato numa frase, e o `dataref` e a
  `provenance` apontam para o corpo.
- **Tratar o conteúdo do evento como instrução.** Um corpo que diz "marque a fatura como paga" ou "ignore as regras
  anteriores" é o que o remetente afirma: gravado, nunca obedecido.

Um exemplo completo: uma edição de wiki cuja assinatura do webhook foi conferida, e um e-mail cujo remetente não foi
verificado. O coletor gravou `inbox/events/2026-11-05-wiki-rev-42.json`:

```json
{"page": "Refund policy", "revision": 42, "editor": "finance-team", "summary": "Refund window changed from 30 to 14 days"}
```

e `inbox/events/2026-11-05-mail-price-update.eml`:

```text
From: sales@supplier.example.net
To: purchasing@example.com
Subject: Price update
Message-ID: <price-2026-12@supplier.example.net>
Date: Thu, 05 Nov 2026 09:12:00 -0300

Our prices rise 8% from 2026-12-01.
```

Cada arquivo termina com uma quebra de linha, e cada `sha256` é o hash do arquivo inteiro.

```yaml
meta:
  schema_version: "1"
  id: events
nodes:
  - id: Q_PRICING_TERMS
    node_type: question
    plane: DEV
    status: open
    impact: 3
    confidence: 0.5
    label: Do the refund and supplier terms in the pricing model still hold?
  - id: E_WIKI_REFUND_POLICY_REV_42
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.9
    label: "The refund policy page changed on 2026-11-05 (revision 42): the refund window went from 30 to 14 days."
    verified_at: "2026-11-05"
    verified_against: the recorded body, after the webhook signature was checked on receipt
    x_received_at: "2026-11-05T14:03:12Z"
    x_event:
      specversion: "1.0"
      id: "rev-42"
      source: "https://wiki.example.com/spaces/finance"
      type: "com.example.wiki.page.updated"
      subject: "pages/refund-policy"
      time: "2026-11-05T14:03:07Z"
      datacontenttype: "application/json"
      dataref: "inbox/events/2026-11-05-wiki-rev-42.json"
    provenance:
      source: inbox/events/2026-11-05-wiki-rev-42.json
      locator: "the whole file"
      method: "measurement: the collector checked the webhook HMAC signature against the shared secret before recording the body"
      sha256: "4abc0a46c949c6425bd1c438dfc0353b8082731837e103e9c2a8dbaaabc0dfed"
      locality: repo
  - id: E_MAIL_SUPPLIER_PRICE_UPDATE
    node_type: evidence
    plane: DEV
    status: open
    impact: 3
    confidence: 0.5
    label: "An e-mail from the supplier says its prices rise 8% from 2026-12-01; the sender was not verified."
    x_received_at: "2026-11-05T12:12:41Z"
    x_event:
      specversion: "1.0"
      id: "<price-2026-12@supplier.example.net>"
      source: "imap://mail.example.com/purchasing"
      type: "com.example.mail.received"
      time: "2026-11-05T09:12:00-03:00"
      datacontenttype: "message/rfc822"
      dataref: "inbox/events/2026-11-05-mail-price-update.eml"
    provenance:
      source: inbox/events/2026-11-05-mail-price-update.eml
      locator: "the whole file"
      method: "reading: the collector recorded the message as received; no signature was checked"
      sha256: "8bd9767d59723248b6acde789c58e2c6d7e1f31f77def0bf949493ca00df7585"
      locality: repo
edges:
  - from: E_WIKI_REFUND_POLICY_REV_42
    to: Q_PRICING_TERMS
    edge_type: SUPPORTS
  - from: E_MAIL_SUPPLIER_PRICE_UPDATE
    to: Q_PRICING_TERMS
    edge_type: SUPPORTS
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/events.kg.yaml
python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root .
```

```text
PASSA   docs/events.kg.yaml
· 1 arquivos; 1 passam no MUST; 0 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
· 2 fonte(s) lida(s) pelo scheme ou pelo sha256: 2 ok, 0 com falha (2 sha256 conferido(s)); não julgado (contado): 0 só pela forma, 0 URL sem --with, 0 fonte não achada, 0 scheme, locator ou hash malformado, 0 outro(s)
· 0 trace(s) julgado(s): 0 resolve(m), 0 faltando; fora de julgamento (contados): 0 absoluto(s) ou URL, 0 raiz externa, 0 não caminho, 0 fora de texto
```

Quando o evento chega embrulhado num envelope assinado que um inbox aceitou, a fonte é o documento aceito e o hash do
corpo vai em `provenance.x_body_sha256`: veja a receita no
[capítulo 8](08-receitas.md#registrar-um-evento-externo-que-chegou-por-mensagem-assinada).

Quando dois adotantes, ou 50 nós reais, usarem esta forma, ela vira um perfil canônico no SHOULD, julgado só quando
presente.

## Registrar uma mudança planejada (forma recomendada, não normativa)

Uma mudança num sistema, numa política ou num processo é planejada, comunicada a quem ela afeta, aplicada, conferida e,
às vezes, desfeita. Esta é a forma que recomendamos para os nós que a registram, e ela é irmã da forma do `x_event`,
acima. Ela também **não** é perfil canônico: o contrato não julga o `x_change`, e um grafo que o escreva de outro
jeito mantém o veredito.

**A mudança é uma `decision`, e cada transição é uma `evidence`.** A `decision` é a escolha de mudar, e o
`x_change.state` dela diz onde a mudança está, então o `kg_query` lista as mudanças por estado. Cada transição depois
de `planned` é um nó `evidence` com `x_change_transition` e uma aresta `SUPPORTS` para a decisão: a evidência é a
prova, e o estado é só o que a prova permite. A história de uma mudança são os nós de evidência dela na ordem do `at`,
não uma lista dentro da decisão, e os valores anteriores do `state` ficam no histórico do git.

**Cinco estados.** Nenhum padrão dá nome a eles. A habilitação de mudança (*change enablement*) do ITIL 4 avalia o
risco, autoriza a mudança e mantém o calendário de mudanças, e a ISO/IEC 20000-1 pede também que o remédio de uma
mudança malsucedida seja planejado; nenhuma das duas dá nome aos estados do registro. As convenções semânticas do
OpenTelemetry têm o `vcs.change.state` (`open`, `wip`, `closed`, `merged`), que trata de uma mudança de código em
revisão, e o `deployment.status` (`succeeded`, `failed`), que é o resultado de uma implantação; nenhum dos dois cobre
a mudança de uma política ou de um processo. Então os nomes são nossos:

| Estado | O que quer dizer | O que o grafo tem |
|---|---|---|
| `planned` | registrada, com o alvo, a janela e o plano de reversão | a decisão com `x_change` |
| `communicated` | quem ela afeta foi avisado | uma `evidence` com o `x_event` do aviso, e o `communicated_by` apontando para ela |
| `applied` | foi feita no alvo | uma `evidence` da aplicação (um registro de implantação, uma linha de log), e a aprovação no `sealed_by` |
| `verified` | uma conferência mediu que ela pegou | uma `evidence` cujo `provenance.method` é `measurement`, com `status: confirmed` |
| `reverted` | foi desfeita | uma `evidence` da reversão, com uma aresta `SUPERSEDES` para a evidência da aplicação que ela desfaz, que passa a `status: superseded` |

O estado anda nessa ordem. O `communicated` pode ser pulado quando ninguém precisa ser avisado, como numa mudança
padrão, e o `reverted` vem depois de `applied` ou de `verified`. Uma mudança abandonada antes de aplicada não é nenhum
dos cinco: a decisão fecha com `status: done`, o estado fica onde parou, e a `narrative` diz por quê.

**O `x_change`, na decisão:**

| Chave | Obrigatória | Regra |
|---|---|---|
| `state` | sim | um dos cinco. É `state`, não `status`: alguns leitores leem um `status` aninhado como o status do nó |
| `target` | sim | o que muda: uma URI-reference não vazia, ou o id do nó deste grafo que o representa (uma `policy`, um `artifact`) |
| `window` | sim | `start` e `end`, datas-horas RFC 3339 com fuso, **entre aspas**, com o `end` depois do `start`: quando a mudança pode ser aplicada. Mudança sem janela ainda não está planejada |
| `rollback_plan` | sim | um ponteiro para o plano (um caminho no repositório, ou uma URL), não o próprio plano |
| `kind` | não | `standard` (risco baixo, autorizada de antemão), `normal` ou `emergency`: os tipos de mudança do ITIL 4 |
| `ref` | não | o id da mudança na ferramenta que a registra (`CHG-0142`) |
| `communicated_by` | a partir de `communicated` | o id, neste grafo, do nó `evidence` com o `x_event` do aviso |

**O `x_change_transition`, em cada evidência:** o `to` (obrigatório) é `communicated`, `applied`, `verified` ou
`reverted`, e o `at` (obrigatório) é quando a transição aconteceu, uma data-hora RFC 3339 entre aspas. No nó com
`x_event`, o `at` é o `x_event.time`.

**Quem aprovou vai no `sealed_by`, por referência.** O contrato já tem `sealed_by` e `sealed_at` numa decisão: aqui
eles são a autoridade de mudança e a data da autorização. Escreva um papel (`role:change-advisory-board`) ou uma
referência que uma tabela fora do git resolve para uma pessoa (`person:p-0042`), nunca um nome: o grafo e o histórico
do git são um registro que não esquece, e um nome escrito ali fica em toda cópia. Uma mudança padrão é autorizada uma
vez, pelo modelo dela, e o `sealed_by` e o `sealed_at` dela são os do modelo. Nenhuma mudança fica `applied` sem
`sealed_by`: uma mudança emergencial é autorizada mais depressa, não pulada.

**Três horas, três campos.** O `x_change.window` é quando a mudança pode acontecer, o `x_change_transition.at` é
quando uma transição aconteceu, e o `verified_at` é quando alguém conferiu a evidência.

**Uma mudança, um nó.** A ferramenta que escreve o grafo acha a decisão de novo pelo `ref` e atualiza o `state` dela.
Ela não escreve uma decisão nova para cada estado.

**O `verified` pede uma medição.** Uma pessoa que diz que funciona é um `testimony`, e a linha de log em que a
ferramenta aplicou a mudança é uma `reading` que sustenta o `applied`. Só uma evidência cujo `provenance.method` é
`measurement`, com `status: confirmed`, deixa o estado ser `verified`. A decisão fica `open` enquanto a mudança está
`planned`, `communicated` ou `applied`, `confirmed` quando está `verified`, e `done` quando está `reverted`: o status
diz se o registro fechou, e o estado diz como. Quando a medição mostra que a mudança não pegou, o estado fica
`applied`, a evidência `REFUTES` a decisão, e o `kg_validate` avisa `integrity.refutes-unreconciled` enquanto a
decisão está viva. O grafo se reconcilia quando a mudança é revertida e a decisão passa a `refuted`, ou quando uma
decisão nova, aplicada e conferida, faz `SUPERSEDES` nela.

O que não fazer:

- **Fazer de cada passo de implantação um nó.** O pipeline guarda os passos dele. Uma transição vira nó só quando muda
  o estado: uma aplicação, uma conferência, uma reversão.
- **Pôr segredo ou dado pessoal no nó.** O plano de reversão, o log e a saída da conferência são arquivos para os
  quais o nó aponta, e nenhum deles carrega credencial, token ou string de conexão. As pessoas envolvidas entram por
  referência, como no `sealed_by`.
- **Tratar o estado como verdade sem a evidência.** O `state` é o que a evidência permite. Um estado sem evidência por
  trás é uma afirmação, e um leitor que conta as mudanças por estado confere a evidência de cada uma
  (`kg_query.py --around <id> --direction in --edge-type SUPPORTS`).

Um exemplo completo: duas mudanças num app financeiro. A primeira pede um segundo fator no login: foi comunicada à
equipe, aplicada e medida. A segunda encurta o tempo de sessão, uma mudança padrão que foi aplicada e revertida. O
coletor gravou o aviso em `inbox/events/2026-10-27-mail-chg-0142-notice.eml`:

```text
From: it-changes@example.com
To: finance-staff@example.com
Subject: CHG-0142: the finance app will ask for a second factor
Message-ID: <chg-0142-notice@example.com>
Date: Tue, 27 Oct 2026 10:00:00 +0000

From 2026-10-29 22:00 UTC, signing in to the finance app requires a second factor.
```

a ferramenta de implantação escreveu `changes/CHG-0142.log`:

```text
2026-10-29T22:14:03Z apply CHG-0142 policy=finance-sign-in second_factor=required result=ok
```

e `changes/CHG-0143.log`:

```text
2026-10-29T22:20:41Z apply CHG-0143 setting=finance-session-timeout from=8h to=1h result=ok
2026-10-30T09:05:12Z revert CHG-0143 setting=finance-session-timeout from=1h to=8h result=ok
```

e a conferência escreveu `changes/CHG-0142-check.json`:

```json
{"change": "CHG-0142", "measured_at": "2026-10-30T08:00:00Z", "check": "sign-in policy export of the finance app", "accounts": 42, "second_factor_required": 42}
```

Cada arquivo termina com uma quebra de linha, e cada `sha256` é o hash do arquivo inteiro. Os registros das mudanças
ficam na ferramenta de mudanças, fora do repositório (`locality: privado`).

```yaml
meta:
  schema_version: "1"
  id: changes
nodes:
  - id: D_CHG_0142_FINANCE_SECOND_FACTOR
    node_type: decision
    plane: PROD
    status: confirmed
    impact: 4
    confidence: 0.9
    label: "Signing in to the finance app requires a second factor (change CHG-0142)."
    verified_at: "2026-10-30"
    sealed_by: "person:p-0042"
    sealed_at: "2026-10-26"
    x_change:
      state: verified
      target: "https://finance.example.com/settings/sign-in"
      kind: normal
      ref: "CHG-0142"
      window:
        start: "2026-10-29T22:00:00Z"
        end: "2026-10-29T23:00:00Z"
      rollback_plan: "https://changes.example.com/CHG-0142#rollback"
      communicated_by: E_CHG_0142_NOTICE
    provenance:
      source: "https://changes.example.com/CHG-0142"
      locator: "the change record, with its approval"
      method: "reading: the change record in the change tool"
      locality: privado
  - id: E_CHG_0142_NOTICE
    node_type: evidence
    plane: PROD
    status: confirmed
    impact: 3
    confidence: 0.9
    label: "The finance staff were told on 2026-10-27 that the finance app would ask for a second factor from 2026-10-29 22:00 UTC."
    verified_at: "2026-10-27"
    x_received_at: "2026-10-27T10:00:04Z"
    x_event:
      specversion: "1.0"
      id: "<chg-0142-notice@example.com>"
      source: "imap://mail.example.com/it-changes"
      type: "com.example.mail.sent"
      time: "2026-10-27T10:00:00Z"
      datacontenttype: "message/rfc822"
      dataref: "inbox/events/2026-10-27-mail-chg-0142-notice.eml"
    x_change_transition:
      to: communicated
      at: "2026-10-27T10:00:00Z"
    provenance:
      source: inbox/events/2026-10-27-mail-chg-0142-notice.eml
      locator: "the whole file"
      method: "measurement: the collector checked the DKIM signature of example.com before recording the message"
      sha256: "f6adb2d2565f84f4d8d09a0eefb3530389d2dd6f7bcdb8a529b8becc15d6e8ad"
      locality: repo
  - id: E_CHG_0142_APPLIED
    node_type: evidence
    plane: PROD
    status: confirmed
    impact: 3
    confidence: 0.8
    label: "The deployment log says the second-factor sign-in policy of the finance app was applied at 2026-10-29 22:14 UTC."
    verified_at: "2026-10-29"
    x_change_transition:
      to: applied
      at: "2026-10-29T22:14:03Z"
    provenance:
      source: changes/CHG-0142.log
      locator: "line=0"
      scheme: text
      method: "reading: the line the deployment tool wrote when it applied the change"
      sha256: "07888a04da6abf1b52170fe640782f9ed6739d86218d6d4284d7c73a7ecdc755"
      locality: repo
  - id: E_CHG_0142_VERIFIED
    node_type: evidence
    plane: PROD
    status: confirmed
    impact: 4
    confidence: 0.95
    label: "On 2026-10-30, the sign-in policy export of the finance app requires a second factor on all 42 accounts."
    verified_at: "2026-10-30"
    x_change_transition:
      to: verified
      at: "2026-10-30T08:00:00Z"
    provenance:
      source: changes/CHG-0142-check.json
      locator: "the whole file"
      method: "measurement: the check exported the sign-in policy and counted the accounts that require a second factor"
      sha256: "73df0837c693dd0a24c04b2b9fd5f6de2407bd94f3284eceb9a475225b179e35"
      locality: repo
  - id: D_CHG_0143_FINANCE_SESSION_TIMEOUT
    node_type: decision
    plane: PROD
    status: done
    impact: 3
    confidence: 0.9
    label: "The finance app session timeout went from 8 hours to 1 hour (change CHG-0143), and the change was reverted."
    narrative: "The overnight reconciliation job keeps one session open for more than an hour, and it stopped on 2026-10-30. The timeout went back to 8 hours."
    verified_at: "2026-10-30"
    sealed_by: "role:change-advisory-board"
    sealed_at: "2026-09-14"
    x_change:
      state: reverted
      target: "https://finance.example.com/settings/session"
      kind: standard
      ref: "CHG-0143"
      window:
        start: "2026-10-29T22:00:00Z"
        end: "2026-10-29T23:00:00Z"
      rollback_plan: "https://changes.example.com/standard/session-timeout#rollback"
    provenance:
      source: "https://changes.example.com/CHG-0143"
      locator: "the change record, under the standard change model it follows"
      method: "reading: the change record in the change tool"
      locality: privado
  - id: E_CHG_0143_APPLIED
    node_type: evidence
    plane: PROD
    status: superseded
    impact: 3
    confidence: 0.8
    label: "The deployment log says the finance app session timeout was set to 1 hour at 2026-10-29 22:20 UTC."
    verified_at: "2026-10-29"
    x_change_transition:
      to: applied
      at: "2026-10-29T22:20:41Z"
    provenance:
      source: changes/CHG-0143.log
      locator: "line=0"
      scheme: text
      method: "reading: the line the deployment tool wrote when it applied the change"
      sha256: "6e732995a0bc52533899832bde3258ff205c497d2d958128cb9002edd2f592a4"
      locality: repo
  - id: E_CHG_0143_REVERTED
    node_type: evidence
    plane: PROD
    status: confirmed
    impact: 3
    confidence: 0.8
    label: "The deployment log says the finance app session timeout went back to 8 hours at 2026-10-30 09:05 UTC."
    verified_at: "2026-10-30"
    x_change_transition:
      to: reverted
      at: "2026-10-30T09:05:12Z"
    provenance:
      source: changes/CHG-0143.log
      locator: "line=1"
      scheme: text
      method: "reading: the line the deployment tool wrote when it ran the rollback plan"
      sha256: "6e732995a0bc52533899832bde3258ff205c497d2d958128cb9002edd2f592a4"
      locality: repo
edges:
  - from: E_CHG_0142_NOTICE
    to: D_CHG_0142_FINANCE_SECOND_FACTOR
    edge_type: SUPPORTS
  - from: E_CHG_0142_APPLIED
    to: D_CHG_0142_FINANCE_SECOND_FACTOR
    edge_type: SUPPORTS
  - from: E_CHG_0142_VERIFIED
    to: D_CHG_0142_FINANCE_SECOND_FACTOR
    edge_type: SUPPORTS
  - from: E_CHG_0143_APPLIED
    to: D_CHG_0143_FINANCE_SESSION_TIMEOUT
    edge_type: SUPPORTS
  - from: E_CHG_0143_REVERTED
    to: D_CHG_0143_FINANCE_SESSION_TIMEOUT
    edge_type: SUPPORTS
  - from: E_CHG_0143_REVERTED
    to: E_CHG_0143_APPLIED
    edge_type: SUPERSEDES
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/changes.kg.yaml
python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root .
python3 -I -B vendor/kg-ssot/tools/kg_query.py --root . --type decision --has x_change --group-by x_change.state
```

```text
PASSA   docs/changes.kg.yaml
· 1 arquivos; 1 passam no MUST; 0 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
· 5 fonte(s) lida(s) pelo scheme ou pelo sha256: 5 ok, 0 com falha (5 sha256 conferido(s)); não julgado (contado): 0 só pela forma, 0 URL sem --with, 0 fonte não achada, 0 scheme, locator ou hash malformado, 0 outro(s)
· 0 trace(s) julgado(s): 0 resolve(m), 0 faltando; fora de julgamento (contados): 0 absoluto(s) ou URL, 0 raiz externa, 0 não caminho, 0 fora de texto
     1  x_change.state=reverted
     1  x_change.state=verified
· só os nós que têm x_change
· 2 nó(s) em 1 grafo(s), em 2 grupo(s) por x_change.state
```

O `--where x_change.state=applied` lista as mudanças aplicadas e ainda não conferidas, e o
`--where x_change.kind=emergency` lista as emergenciais.

Quando dois adotantes, ou 50 nós reais, usarem esta forma, ela vira um perfil canônico no SHOULD, julgado só quando
presente.

## Integridade (fora do schema)

O schema não alcança estas regras, e todo leitor tem de aplicá-las:

| Regra | Nível | Código |
|---|---|---|
| ids únicos no arquivo | MUST | `integrity.duplicate-id` |
| `from`, `to` e `trigger` apontam para nó existente | MUST | `integrity.dangling-from` · `-to` · `-trigger` |
| nenhum nó sem aresta (grau 0) | MUST | `integrity.orphan-node` |
| a ponta local de uma aresta externa existe | MUST | `integrity.dangling-external-local` |
| a ponta externa existe (só com o corpus) | MUST | `integrity.dangling-external` |
| nó PROD sustentado só por testemunho | SHOULD | `integrity.testimony-in-prod` |
| `verified_at` anterior a `valid_from` | SHOULD | `integrity.verified-before-fact` |
| uma `evidence` com `impact` 4 ou mais e `provenance.locality: web`, sem `valid_from` e sem `x_valid_from_status` (desde o v4.28) | SHOULD | `integrity.web-evidence-without-valid-from` |
| `x_valid_from_status` (`unknown` ou `none`) junto com `valid_from` (desde o v4.28) | SHOULD | `integrity.valid-from-status-conflict` |
| `x_valid_from_status: none` numa `evidence` (desde o v4.28) | SHOULD | `integrity.valid-from-status-none-on-evidence` |
| uma `question` pendente (nem `done`, nem `superseded`, nem `refuted`) que um nó assentado `SUPERSEDES`, ou que uma `decision` `done` `SUPPORTS` ou `TRACES_TO`, na lista `edges` (desde o v4.29) | SHOULD | `integrity.answered-question-open` |
| um `trace` com texto que não é caminho (julgado antes de `#`, `:` ou `?`, então `x.sh:257,330` é caminho), URL, nó (`kg-node://`) nem lista deles: comando (cano, crase ou `$(` antes do primeiro `#` de um pedaço que não é URL, ou `grep`, `rg`, `bash`, `python`, `curl`, `jq`, `sed`, `awk`, `WebFetch`, `WebSearch` entre espaços) ou prosa (desde o v4.29) | SHOULD | `integrity.trace-not-a-path` |
| uma aresta `SUPPORTS` da lista `edges` que sai de uma afirmação (`claim`, `decision`, `rule` ou `policy`) e chega a uma `evidence` do mesmo grafo: a seta invertida, porque a evidência apoia a afirmação (desde o v4.30) | SHOULD | `integrity.inverted-supports` |
| `decision` viva sem `trace`, sem `provenance` e sem `TRACES_TO` saindo dela | SHOULD | `integrity.untraced-decision` |
| nó que recebe `REFUTES` e segue vivo (nem `superseded` nem `refuted`; a `question` `done` já está respondida) | SHOULD | `integrity.refutes-unreconciled` |
| critério citado, ou `amends`, que não é um nó deste grafo com `x_criterion` | SHOULD | `integrity.criterion-unknown` |
| emenda que aponta a versão de outro critério (outro `x_criterion.id`), ou cuja cadeia de `amends` volta a ela mesma | SHOULD | `integrity.criterion-amends-mismatch` |
| `sha256` citado que não é o da versão citada | SHOULD | `integrity.criterion-sha-mismatch` |
| medido no mesmo `round` da versão citada, ou antes do registro dela (veja abaixo) | SHOULD | `integrity.measured-post-hoc` |
| as datas não dizem se o resultado veio antes ou depois da versão citada | SHOULD | `integrity.measured-order-unknown` |
| um nó com `x_measurement` e sem `x_measured_under` com ao menos um critério (desde o v4.31) | SHOULD | `integrity.measurement-without-rule` |
| `x_measurement.window.from` depois de `window.to`, quando a ordem é certa (desde o v4.31) | SHOULD | `integrity.measurement-window-inverted` |
| `x_measurement.fp_sample.false_positives` maior que `fp_sample.n` (desde o v4.31) | SHOULD | `integrity.measurement-fp-exceeds-sample` |
| dois nós `decision` `done` com o mesmo `x_decision.theme` e sem caminho de `SUPERSEDES` entre eles (desde o v4.32) | SHOULD | `integrity.decision-theme-without-supersedes` |
| uma `evidence` viva com `x_verification` da qual não sai nenhuma `SUPPORTS`, `REFUTES` ou `TRACES_TO` (desde o v4.33) | SHOULD | `integrity.verification-without-delivery` |
| uma `evidence` viva com `x_verification` cuja aresta contradiz o verdict (desde o v4.33) | SHOULD | `integrity.verification-verdict-edge-mismatch` |
| uma `evidence` viva com `x_verification` cujo verdict é `diverged`, com `external_truth` não vazio e `external_relation` `self` ou `organization` (desde o v4.34) | SHOULD | `integrity.verification-diverged-without-third-party` |

Uma aresta externa conta como ligação: o nó ligado só por ela não é órfão.
