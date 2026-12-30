<!-- translation-of: docs/manual/04-contract.md sha256:cea1cdead4584f42 -->
# 4. O contrato

[English](../04-contract.md) | **Português (Brasil)**

<sub>Tradução do original em inglês; quando os dois divergirem, vale o inglês.</sub>

[← Referência do formato](03-formato.md) · [Índice](README.md) · [Ferramentas →](05-ferramentas.md)

## Dois níveis: MUST e SHOULD

| Nível | Arquivo | Efeito |
|---|---|---|
| **MUST** | `spec/kg-contract-v4.schema.json` | Reprova o arquivo. O leitor sai com rc 1 |
| **SHOULD** | `spec/kg-contract-v4.should.schema.json` | Só alerta. O arquivo segue válido |

Os dois são JSON Schema 2020-12 escritos à mão. Além deles, o contrato tem as regras de **perfil YAML** (um
documento só, chave duplicada, chave `on`) e as de **integridade** (ids, pontas, órfãos), que o JSON Schema não
vê. Por isso, um validador de JSON Schema sozinho não é um leitor completo: o leitor de referência aplica as três
camadas, e a suíte cobra as três de todo leitor.

O `format: date` do schema é **asserção**: a data tem de existir no calendário (`2026-02-30` reprova). Muitos
validadores tratam `format` como anotação por padrão, e por isso a suíte tem casos para isso.

## Códigos

Toda violação tem um código estável, com a forma da camada:

| Camada | Forma | Exemplos |
|---|---|---|
| parse | `parse.<motivo>` | `parse.yaml-error`, `parse.duplicate-key`, `parse.not-single-document` |
| form | `form.<tipo>.<escopo>.<campo>` | `form.required.node.label`, `form.enum.node.status`, `form.unknown-key.node.prioridade` |
| integrity | `integrity.<regra>` | `integrity.orphan-node`, `integrity.dangling-to` |
| yaml | `yaml.<regra>` | `yaml.forbidden-key-on` (MUST), `yaml.unquoted-date` (SHOULD) |

`<tipo>` é um de `required`, `enum`, `type`, `pattern`, `range`, `const`, `unknown-key`, `exclusive` (dois campos que se excluem, v4.12), `misplaced` (a chave fora do lugar, v4.20) ou `deprecated` (a forma aceita e em retirada, v4.21). `<escopo>` é um de
`top`, `meta`, `node` ou `edge`. Num campo aninhado, o caminho leva ponto: `form.required.node.provenance.locator`.
Nas `external_edges`, o escopo é `top` e o campo leva o nome da lista
(`form.enum.top.external_edges.edge_type`). Uma data fora do calendário (`format: date`) reprova como `form.pattern.<escopo>.<campo>`.

A lista completa, com o que cada código pega, está em
[`spec/conformance/README.pt-BR.md`](../../../spec/conformance/README.pt-BR.md#códigos).

## Onde na fonte (v4.17)

O `locator` era texto livre: "linhas 10 a 12", "a seção License". Uma pessoa lê; uma ferramenta não confere. Desde o
v4.17, o nó pode dizer como lê-lo e guardar o hash do que leu. Os dois são opcionais e só alertam: nada que passava
reprova.

```yaml
provenance:
  source: "https://github.com/acme/brain/blob/9f2c1e0/docs/payments.md"
  locator: "line=41,44"
  method: "reading: a seção de retentativa"
  scheme: text
  sha256: "3f1d…"   # 64 dígitos hex minúsculos: o SHA-256 do arquivo naquele commit
```

| `scheme` | Norma | Locator | Conta a partir de |
|---|---|---|---|
| `json-pointer` | RFC 6901 | `/a/b`, ou `#/a/b` em fragmento (com percent-encoding, sem espaço cru) | — |
| `text` | RFC 5147 | `line=10`, `line=10,20`, `char=5,9`, com um `;length=N` opcional | 0, posições entre linhas ou caracteres; `char` conta code points, e cada quebra de linha (CRLF, LF ou CR) é um caractere |
| `csv` | RFC 7111 | `row=4;6-*`, `col=2`, `cell=4,2-6,3`: um tipo de seleção por vez, `*` para a última | 1 |
| `pdf` | RFC 8118 e ISO 32000-2 | `page=3`, entre outros parâmetros | 1, a página física |
| `media` | W3C Media Fragments | `t=10,20`, `t=npt:1:02:03` | segundos; o fim fica de fora |
| `quote` | W3C TextQuoteSelector | o texto exato | — |
| `html` | um fragmento HTML | `#id` | — |
| `kg-node` | este contrato | `#ID` ou `ID`, um nó do grafo nomeado no `source` | — |
| `receipt` | este contrato (v4.31) | `receipt:<repo>/<sessão>/<arquivo>`: três segmentos não vazios, sem barra nem espaço dentro e sem `..` em lugar nenhum | — |

As URIs do `conformsTo` do modelo Web Annotation do W3C valem como alias, inclusive a da RFC 3778, que a tabela dele
ainda usa para PDF. O hash vai num campo próprio: o `md5=` da RFC 5147 não é usado, porque o MD5 não resiste a colisão
(RFC 6151). Avisos: `form.enum.node.provenance.scheme`, `form.pattern.node.provenance.locator` (o locator não cabe no
esquema) e `form.pattern.node.provenance.sha256`. O `kg_trace check` então abre a fonte e confere o locator e o hash
(capítulo 5). O que as normas deixam em aberto é decisão deste contrato, escrita como tal: o JSON Pointer que não
resolve numa fonte JSON reprova no `kg_trace`, o `char` conta code points em todo leitor, linhas e colunas do CSV
contam a partir de 1 e se escrevem sem zero à esquerda (a RFC 7111 aceita `0` e `01`), e o intervalo de mídia exclui
o fim. A forma não confere o que só a fonte diz, como o início
depois do fim ou a linha que não existe: isso é do `kg_trace`.

## O hash de um nó citado (v4.18)

Uma ponte para outro grafo (`scheme: kg-node`) aponta um nó dentro de um arquivo. O `sha256` do arquivo cai assim que
qualquer nó do arquivo muda, mesmo um que a ponte não cita. Desde o v4.18, o `provenance.node_sha256` faz o hash só do nó
citado: o SHA-256 da forma canônica dele pela RFC 8785 (JCS, JSON Canonicalization Scheme), sobre o modelo que o leitor
extrai do grafo, com as chaves em ordem UTF-16 e números e strings na forma do ECMAScript.

```yaml
provenance:
  source: "https://github.com/acme/core/blob/9f2c1e0/docs/graph/seals.kg.yaml#D_RETRY_POLICY"
  locator: "#D_RETRY_POLICY"
  method: "testimony: o selo do core"
  scheme: kg-node
  node_sha256: "d4d7…"   # kg_trace.py digest docs/graph/seals.kg.yaml#D_RETRY_POLICY
```

Ele vai só com `scheme: kg-node` e só alerta: `form.pattern.node.provenance.node_sha256` fora da forma,
`form.required.node.provenance.scheme` sem scheme, `form.const.node.provenance.scheme` com outro. O `kg_trace check` o
compara com o nó citado (capítulo 5).

## O que mudou do v3 para o v4

O v4 é uma versão **maior**: o que alertava passou a reprovar.

| Código | v3 | v4 |
|---|---|---|
| `form.required.node.provenance` (nó `confirmed` ou PROD sem `provenance`, fora o `unverifiable`) | SHOULD | **MUST** |
| `form.unknown-key.<escopo>.<chave>` (chave fora da gramática, sem `x_`) | SHOULD | **MUST** |
| `form.pattern.<escopo>.key` (nome de chave que não é slug, sem `x_`) | SHOULD | **MUST** |
| `form.pattern.node.provenance.source` (`source` marcador) | — | **MUST** |
| `form.pattern.node.provenance.source` (o marcador `private-cite:` fora da forma, v4.22) | — | SHOULD |
| `form.pattern`, `form.type`, `form.required` em `meta.x_dispose_by`, `meta.x_dispose_basis`, `meta.x_hold` (o prazo de expurgo fora da forma, v4.23) | — | SHOULD |
| `form.misplaced.node.x_dispose_by`, `.x_dispose_basis`, `.x_hold` (os perfis de expurgo no nó, v4.23) | — | SHOULD |
| `form.type`, `form.range`, `form.required`, `form.pattern` em `meta.x_downgrade` e nas chaves dele (a trilha de rebaixamento fora da forma, v4.24) | — | SHOULD |
| `form.misplaced.node.x_downgrade` (a trilha de rebaixamento no nó, v4.24) | — | SHOULD |
| `form.required`, `form.enum`, `form.pattern`, `form.type`, `form.range`, `form.unknown-key` em `node.x_ritual` e nas chaves dele, `form.exclusive.node.x_ritual.calendar`, `form.required.node.owner` e `form.required.node.x_ritual.cadence` num nó com o perfil (o ritual do agente fora da forma, v4.25) | — | SHOULD |
| `form.misplaced.node.x_ritual` (o ritual do agente num nó que não é `rule` nem `policy`, v4.25) | — | SHOULD |
| `form.type`, `form.range`, `form.required`, `form.pattern`, `form.unknown-key` em `meta.x_processing_purpose` e nas chaves dele (a finalidade do tratamento fora da forma, v4.26) | — | SHOULD |
| `form.misplaced.node.x_processing_purpose` (a finalidade do tratamento no nó, v4.26) | — | SHOULD |
| `form.enum`, `form.required`, `form.type`, `form.range`, `form.pattern`, `form.unknown-key` em `node.x_term.labels.scope.level` e `node.x_term.labels.scope.when` e nas chaves dele (o escopo condicional de um sinônimo fora da forma, v4.27) | — | SHOULD |
| `form.misplaced.node.x_term.labels.scope.when` (um `when` com `level` que não é `condition`, v4.27) e `integrity.term-condition-field-duplicate` (o mesmo `field` duas vezes num `when`, v4.27) | — | SHOULD |
| `form.enum.node.x_valid_from_status` (um valor que não é `unknown` nem `none`, v4.28), `integrity.web-evidence-without-valid-from`, `integrity.valid-from-status-conflict` e `integrity.valid-from-status-none-on-evidence` (a data do fato, v4.28) | — | SHOULD |
| `integrity.answered-question-open` (a `question` pendente que um nó do mesmo grafo já respondeu, v4.29) e `integrity.trace-not-a-path` (um `trace` que não é caminho, URL nem nó, v4.29) | — | SHOULD |
| `integrity.inverted-supports` (uma aresta `SUPPORTS` de uma `claim`, `decision`, `rule` ou `policy` para uma `evidence` do mesmo grafo, v4.30) | — | SHOULD |
| `integrity.measurement-without-rule`, `integrity.measurement-window-inverted`, `integrity.measurement-fp-exceeds-sample` (o nó de medição, v4.31) | — | SHOULD |
| `form.<tipo>.node.x_decision.<campo>`, `form.misplaced.node.x_decision` e `integrity.decision-theme-without-supersedes` (o ledger de decisões, v4.32) | — | SHOULD |
| `form.<tipo>.node.x_verification.<campo>`, `form.misplaced.node.x_verification`, `integrity.verification-without-delivery` e `integrity.verification-verdict-edge-mismatch` (o perfil de verificação, v4.33; o `form.exclusive.node.x_verification` dele saiu no v4.34) | — | SHOULD |
| `form.enum.node.x_verification.external_relation`, `form.required.node.x_verification.unresolved_reason` e `integrity.verification-diverged-without-third-party` (de quem é a verdade externa, por que a conferência ficou unverifiable, e o verdict diverged cuja verdade externa não vazia não é de terceiro, v4.34) | — | SHOULD |
| `form.type.node.x_price_item.<campo>` e `form.pattern.node.x_price_item.<campo>` (o preço que não é texto decimal, ou a moeda que não é o código da ISO 4217 em maiúsculas, no item de tabela de preço, v4.35) | — | SHOULD |
| `form.required.node.x_verification.external_relation` (um `external_truth` em texto não vazio sem `external_relation`, em qualquer verdict, v4.36) | — | SHOULD |
| `form.required.node.x_event.<atributo>`, `form.range.node.x_event.<atributo>`, `form.type.node.x_event[.<atributo>]` e `form.pattern.node.x_event.time` (o evento externo com os nomes do núcleo do CloudEvents 1.0: um atributo obrigatório ausente, um vazio, `null` ou fora de texto, ou um `time` que não é data e hora RFC 3339, v4.37) | — | SHOULD |
| `form.pattern.node.provenance.method` (fora de `<classe>: <detalhe>`) | — | SHOULD |

Desde o v4.21, há dois avisos SHOULD. `form.deprecated.node.provenance.method`: a classe de `provenance.method` em português (`medição`, `leitura`, `juízes`, `derivado`, `testemunho`) segue passando, e o leitor pede a em inglês. No JSON Schema, é um `not` com a forma do apelido e a palavra `deprecated` do vocabulário de metadados do 2020-12, que só anota; o valor que já falha a forma fica só com `form.pattern.node.provenance.method`. Não há v5 prevista (decisão de 2026-11-28): o apelido segue aviso no v4, e o perfil opcional `strict-1` o reprova no nó tocado (`kg_gate.py --touched BASE --profile strict-1`). E `form.required.node.provenance` no nível SHOULD (proveniência sempre): o nó `evidence` sem `provenance` em qualquer status exceto `unverifiable`, e a `decision` `done` sem ela. É o código da regra MUST acima, de propósito: o campo e o conserto são os mesmos. O MUST não muda, e no nó em que o MUST já acusa o código, o leitor não o repete como aviso; em outro nó do mesmo documento o aviso segue valendo, porque a deduplicação é por ocorrência. Rebaixar um nó sem lhe dar fonte troca o MUST por um SHOULD no mesmo nó: a `evidence` `confirmed` que vai para `open`, ou a `decision` `done` que sai de PROD, segue sem `provenance`, e o gate acusa `form.required.node.provenance` como dívida SHOULD nova e pede `--accept-regression`. O caminho das dicas passa limpo: `unverifiable` para a `evidence` sem fonte recuperável, e, na decisão, a fonte é quem decidiu, com method `testimony`.

Desde o v4.22, uma regra SHOULD para citar um nó de repositório privado. Um grafo público que citava um nó de um repositório privado vazava o nome e o caminho desse repositório, e às vezes um hash de conteúdo adivinhável. A citação vira o marcador `private-cite:<id>`: `private-cite:` seguido de um id aleatório de pelo menos 128 bits, um por citação, em base64url (`A-Z`, `a-z`, `0-9`, `-`, `_`) de 22 a 43 caracteres, como a saída do `kg_trace.py private-cite-id` (`secrets.token_urlsafe(16)`, 22 caracteres). A resolução do id para repositório, commit e caminho mora numa tabela no repositório privado de quem é dono da citação, nunca no grafo. O `provenance.node_sha256` fica fora (não há opt-in salgado nesta versão), e o locator real também: como o MUST pede `locator` sempre que há `provenance`, o grafo público escreve o marcador ali também. O marcador vale em `provenance.source`, `provenance.locator`, `trace`, `verified_against` e no detalhe do `provenance.method`; na prosa (`narrative`, `label`), troca-se só o nome do repositório pelo marcador, e o resto fica byte a byte. O leitor julga a forma só no `provenance.source`: o valor que começa com `private-cite:` (sensível à caixa, sem espaço antes) e não tem a forma alerta como `form.pattern.node.provenance.source`, o código da regra do placeholder, com uma dica própria; no JSON Schema, é um `if` com o prefixo e um `then` com a forma. O `kg_trace.py` nunca lê o marcador na forma, nunca o conta como ausente e nunca vai à rede por ele; o valor fora da forma é conferido como fonte comum e conta como ausente. A forma não prova aleatoriedade nem unicidade; o id vem do `private-cite-id`. Saber que um repositório é privado não é do grafo, então a conferência do repositório privado citado sem o marcador é uma opção de ferramenta, o `kg_gate.py --private-repos ARQ` (capítulo 5), fora do veredito. Nada que passava reprova.

Desde o v4.23, o prazo de expurgo do grafo inteiro, só no SHOULD: `x_dispose_by` (uma data do calendário), `x_dispose_basis` (um texto não vazio) e `x_hold` (um mapa com `reason` e `until`), no `meta`, julgados só quando presentes e só pela forma, nunca pelo vencimento, que é do `kg_validate.py --due`, fora do veredito. No nó, as três chaves alertam como `form.misplaced.node.<chave>`. O vencimento abre o procedimento de descarte, e nenhuma ferramenta apaga nada (capítulo 3). A descrição de `provenance.method` ganha a regra do subagente: o que um subagente da sessão fez é do autor, com a classe do ato, e `testimony` fica para parte externa. O gate ganha `--classification-floor NÍVEL --area-policy ARQ` (capítulo 5). O MUST não muda, e nada que passava reprova.

Desde o v4.24, a trilha dos rebaixamentos de nível do grafo inteiro, só no SHOULD: `x_downgrade` no `meta`, uma lista não vazia de registros com `from` e `to` (níveis), `reason`, `approved_by` e `ref` (texto não vazio) e `date` (uma data do calendário), julgada só quando presente e só pela forma. No nó, alerta como `form.misplaced.node.x_downgrade`. Quando o registro é exigido não cabe ao contrato dizer: a queda só se vê entre duas versões do grafo, pela ordem dos níveis da política, e quem o pede é o `kg_gate.py --classification-downgrade` (capítulos 3 e 5). Nada que passava reprova.

Desde o v4.25 (release 4.55.0), o ritual do agente, só no SHOULD: `x_ritual` num nó `rule` ou `policy`, julgado só quando presente e só pela forma, nunca pelo relógio. As chaves obrigatórias são `purpose`, `kind` (`deterministic` ou `judgment`), `autonomy` (`notify` ou `act`) e `emits` (o `type` CloudEvents de cada execução); `sources`, `delivery`, `promote` e `calendar` são opcionais. A cadência julgada é o `reverify_every` ou o `reverify_on` do próprio nó, e o nó com o perfil e sem nenhum dos dois alerta como `form.required.node.x_ritual.cadence`; sem `owner`, como `form.required.node.owner`. O `calendar` é a RRULE da RFC 5545 num subconjunto estrito, com o `dtstart` na forma básica e o `tz` na forma de nome de fuso da IANA, cuja existência na base fica fora do veredito. Em outro tipo de nó, alerta como `form.misplaced.node.x_ritual` (capítulo 3). Nada que passava reprova.

Desde o v4.26 (release 4.56.0), a finalidade do tratamento, só no SHOULD: `x_processing_purpose` no `meta`, uma lista não vazia de ponteiros para um vocabulário com versão fixada, cada um com `ref` (um IRI `https://` ou a forma `<caminho>.kg.yaml#<id>` do `externalRef`), `scheme` (um slug), `release` (um IRI `https://`, obrigatório quando o `ref` é IRI) e `label` (texto não vazio, opcional), julgada só quando presente e só pela forma; o contrato não carrega catálogo de finalidades, e o `ref` local não é resolvido. No nó, alerta como `form.misplaced.node.x_processing_purpose` ([capítulo 3](03-formato.md)). Nada que passava reprova.

Desde o v4.27 (release 4.57.0), o sinônimo condicional, só no SHOULD: um sinônimo do `x_term` com `scope.level: condition` e `scope.when`, uma lista não vazia de condições `{field, equals}` que têm de valer todas, com `field` na forma de uma chave e `equals` como texto não vazio; o órgão emissor é a condição de nome convencionado `issuer`. Um `when` com outro `level` alerta como `form.misplaced.node.x_term.labels.scope.when`, e o mesmo `field` duas vezes num `when`, como `integrity.term-condition-field-duplicate` ([capítulo 3](03-formato.md)). Um leitor anterior ao v4.27 lê `condition` como level desconhecido, que nunca resolve. Nada que passava reprova.

Desde o v4.28 (release 4.57.0), a data do fato declarada como ausente, só no SHOULD: `x_valid_from_status` no nó, `unknown` (o fato tem data, que ninguém sabe) ou `none` (o fato não tem data). Uma `evidence` com `impact` 4 ou mais e `provenance.locality: web`, sem `valid_from` e sem a marca, alerta como `integrity.web-evidence-without-valid-from`; a marca junto com `valid_from` alerta como `integrity.valid-from-status-conflict`, que o `kg_gate.py --touched` reprova no nó tocado; `none` numa `evidence` alerta como `integrity.valid-from-status-none-on-evidence`. A catraca do gate conta também os nós marcados `unknown` (`ratchet.valid-from-status-unknown`), que não podem crescer sem `--accept-regression` ([capítulo 3](03-formato.md)). Nada que passava reprova.

Desde o v4.29 (release 4.58.0), dois avisos do leitor da decisão da v5, só no SHOULD. `integrity.answered-question-open`: a `question` ainda pendente (nem `done`, nem `superseded`, nem `refuted`) que um nó do mesmo grafo já respondeu, porque um nó assentado (nem `open`, nem `refuted`, nem `superseded`) a `SUPERSEDES`, a regra do aviso «pergunta RESPONDIDA» do radar, ou porque uma `decision` `done` a `SUPPORTS` ou `TRACES_TO`; só a lista `edges` conta, e o conserto é a forma de hoje (fechar a pergunta, ou virar a aresta quando ela segue aberta de fato), porque o enum de `edge_type` segue fechado. `integrity.trace-not-a-path`: um `trace` com texto que não é caminho, URL, nó (`kg-node://`) nem lista deles, porque tem comando ou prosa; o como-foi-medido vai em `provenance.method` e `provenance.locator` ([capítulo 3](03-formato.md)). Nada que passava reprova.

Desde o v4.30 (release 4.59.0), um aviso do leitor da decisão da v5 (o candidato 7), só no SHOULD. `integrity.inverted-supports`: uma aresta `SUPPORTS` da lista `edges` que sai de uma afirmação (`claim`, `decision`, `rule` ou `policy`) e chega a uma `evidence` do mesmo grafo. A direção do contrato é a evidência apoiar a afirmação (`evidence SUPPORTS claim`): troque `from` e `to`, ou, quando a evidência agrega ou reafirma a afirmação, ou a afirmação só levou à medição, use `TRACES_TO` saindo da evidência no lugar da troca. Um aviso por aresta, no lugar da aresta. Limite declarado: a aresta entre grafos (`external_edges`, ou o alvo em outro arquivo) não é julgada, porque o leitor lê um arquivo só e não conhece o `node_type` do nó em outro grafo. Sem campo novo e sem tipo de aresta novo.

Desde o v4.31 (release 4.63.0), o nó de medição, só no SHOULD, pedido pelo primeiro adotante para a aderência medida da esteira dele: o perfil de nó `x_measurement` (`metric`, `window`, `source`, um `fp_sample` opcional e `contestable_by`; [capítulo 3](03-formato.md)) torna a medida um fato datado que um refutador refaz, e não relatório de agente. A regra versionada não muda: é o `x_measured_under`, que cita o `x_criterion` (v4.12). Três avisos do leitor vêm com ele: `integrity.measurement-without-rule`, `integrity.measurement-window-inverted` (só quando a ordem é certa, com a cautela de fuso do critério) e `integrity.measurement-fp-exceeds-sample`. O `provenance.scheme` ganha o `receipt`, o recibo de uma sessão, com o locator `receipt:<repo>/<sessão>/<arquivo>`; é julgado só pela forma, e o `kg_trace` o conta como `form_only`. Nada que passava reprova.

Desde o v4.32 (release 4.64.0), o ledger de decisões, só no SHOULD, pedido pelo primeiro adotante, que registra cada decisão do dia como nó datado, num grafo por mês por repositório: o perfil de nó `x_decision` (`decided_by`, `source_url`, `rejected` e `theme`, todas obrigatórias; [capítulo 3](03-formato.md)), só no nó `decision` (fora dele alerta como `form.misplaced.node.x_decision`). Não há campo para o que a decisão substitui: isso é a aresta `SUPERSEDES`. Um aviso do leitor vem com ele: `integrity.decision-theme-without-supersedes`, duas decisões fechadas do mesmo grafo com o mesmo `theme` e sem caminho de arestas `SUPERSEDES` entre elas, num sentido ou no outro, contado na lista `edges` e transitivo, um aviso por par no nó mais novo. O aviso depende de outros nós, então o gate não o herda: no nó intacto que passa a avisar porque outra decisão do mesmo tema fechou, ele compara como antes (piora, com aceite). Os códigos de forma do `x_decision` olham só o próprio nó e são herdados. Nada que passava reprova.

Desde o v4.33 (release 4.65.0), o perfil de verificação, só no SHOULD, a pedido de um adotante que confere por um caminho independente toda inferência sobre um conjunto de dados antes de entregá-la: o perfil de nó `x_verification` (`method`, `independent_path` e `verdict` obrigatórias, `external_truth` opcional, `divergence` obrigatória quando o verdict é `diverged`; [capítulo 3](03-formato.md)), só no nó `evidence` (fora dele alerta como `form.misplaced.node.x_verification`), com `external_truth` e o verdict `unverifiable` juntos como `form.exclusive.node.x_verification` (até o v4.34, que o tirou). Não há campo para a entrega: ela é a aresta que sai da verificação, `SUPPORTS` para `confirmed`, `REFUTES` para `diverged`, `TRACES_TO` para `unverifiable`, e a correção posterior é a entrega nova que `SUPERSEDES` a errada. Vêm com ele dois avisos do leitor: `integrity.verification-without-delivery` e `integrity.verification-verdict-edge-mismatch`, contados nas arestas que saem de uma verificação viva, em `edges` e nas `external_edges`. Os códigos de forma e os dois avisos olham só o nó e as arestas que saem dele, que o hash do nó cobre, então o gate os herda. Nada que passava reprova.

Desde o v4.34 (release 4.71.0), o perfil diz de quem é a verdade externa e por que uma conferência ficou unverifiable, só no SHOULD, por uma decisão selada em 2026-12-11 que se apoia nas normas internacionais de auditoria de evidência de auditoria e de confirmação externa (ISA 500 e ISA 505): duas chaves opcionais no `x_verification` ([capítulo 3](03-formato.md)). O `external_relation` é `third_party` (um terceiro fora da organização, como a fatura do fornecedor ou o extrato do banco), `organization` (interna à organização: o relatório do sistema de origem da própria empresa é independente do caminho da consulta, mas não é externo) ou `self` (o autor da entrega). O `unresolved_reason` é texto não vazio: por que a conferência ficou `unverifiable`, como a diferença de corte, timing ou escopo ainda não reconciliada, a fonte inacessível ou que não conhece o assunto, ou o canal duvidoso. O `form.exclusive.node.x_verification` sai: ter a verdade externa à mão não decide o verdict, e a diferença tem de ser investigada antes de refutar. No lugar dele, `external_truth` com o verdict `unverifiable` e sem `unresolved_reason` alerta como `form.required.node.x_verification.unresolved_reason`. Vem com ele um aviso do leitor, numa verificação viva e só no nó: `integrity.verification-diverged-without-third-party`, o verdict `diverged` com `external_truth` não vazio e `external_relation` `self` ou `organization`. A verdade externa só refuta sozinha quando a fonte é um terceiro que conhece o assunto, nenhum caminho próprio a contradiz e a diferença foi investigada e não se explica por corte, timing ou escopo, como a `divergence` registra; fora disso, a refutação que se apoia só nela baixa a confiança, ou a conferência fica `unverifiable` com `unresolved_reason`. A refutação que se apoia em outra coisa, como o caminho independente, o diz na `divergence` e mantém o verdict. Sem `external_truth` válido, o `external_relation` não é comparado, e sem `external_relation`, esse aviso não dispara (desde o v4.36, a forma pede a chave; veja abaixo). Os códigos novos olham só o nó, então o gate os herda; o código que saiu deixa a lista dos herdados. Nada que passava reprova, e o `strict-1` não muda.

Desde o v4.35 (release 4.73.0), o item de tabela de preço, só no SHOULD, a pedido do hub de um adotante conduzido: o perfil de nó `x_price_item`, aberto e em qualquer nó; veja [O item de tabela de preço](#o-item-de-tabela-de-preço-contrato-v435-release-4730) abaixo.

Desde o v4.36 (release 4.73.0), o perfil de verificação pede de quem é a verdade externa sempre que houver uma, só no SHOULD, por uma decisão selada em 2026-12-11 sobre a sugestão do primeiro adotante do perfil: um `x_verification` com `external_truth` em texto não vazio e sem `external_relation` alerta como `form.required.node.x_verification.external_relation`, em qualquer verdict. Sem essa chave, o `integrity.verification-diverged-without-third-party` não pode disparar, e a refutação contra uma fonte da própria organização passava calada, que é o caso que o aviso do v4.34 existe para pegar. O `external_truth` vazio, só com espaço ou fora de texto não pede a relação; ele já alerta pela própria forma. O código olha só o nó, então o gate o herda. Nada que passava reprova, e o `strict-1` não muda.

Desde o v4.37 (release 4.77.0), o evento externo, só no SHOULD, a opção B da decisão do perfil de evento (selada em 2026-10-30 como «A hoje, B no gatilho» e antecipada em 2026-12-14): o perfil de nó `x_event`, com os nomes do núcleo do CloudEvents 1.0, julgado só quando presente e em qualquer nó; veja [O evento externo](#o-evento-externo-contrato-v437) abaixo.

Um limite conhecido: o U+2028 literal dentro de um texto YAML é quebra de linha para o parser da referência em Python e texto comum para o leitor JavaScript. Logo depois de `<classe>: `, a referência alerta `form.pattern.node.provenance.method`, e o leitor JavaScript não (com um apelido, alerta `form.deprecated.node.provenance.method`). Os dois mantêm o arquivo válido, e já divergiam antes do v4.21. Escrito como o escape `\u2028`, os dois leem o mesmo valor.

As versões menores da linha 4.x acrescentaram recursos sem mudar o veredito MUST de um grafo bem escrito, com uma exceção
registrada: a 4.11.0, a 4.12.0 e a 4.13.0 passaram a reprovar construções raras do YAML (o perfil estrito). Foram
menores porque nenhum dos grafos reais medidos em quatro repositórios adotantes mudou de veredito. Mesmo assim, contam
como MUST novo para o critério de estável, e cada uma zerou o relógio de 30 dias. Desde a 4.11.0, o contrato tem
rótulo de versão próprio (v4.4 na 4.11.0, v4.5 na 4.12.0, v4.6 na 4.13.0, v4.7 na 4.14.0, v4.8 na 4.15.0, v4.9 na 4.15.1 e na
4.16.0, v4.10 da 4.16.1 à 4.18.0, v4.11 na 4.19.0 e na 4.20.0, v4.12 na 4.21.0, v4.13 na 4.22.0, v4.14 da 4.23.0 à 4.26.0, v4.15 da 4.27.0 à 4.31.1, v4.16 da 4.32.0 à 4.36.0, v4.17 na 4.37.0, v4.18 da 4.38.0 à 4.45.0, v4.19 da 4.46.0 à 4.48.0, v4.20 e v4.21 da 4.49.0 à 4.50.0, v4.22 na 4.51.0, v4.23 da 4.52.0 à 4.53.0, v4.24 na 4.54.0, v4.25 na 4.55.0, v4.26 da 4.56.0 à 4.56.1, v4.27 e v4.28 na 4.57.0, v4.29 na 4.58.0, v4.30 da 4.59.0 à 4.62.0, v4.31 na 4.63.0, v4.32 na 4.64.0, v4.33 da 4.65.0 à 4.70.0, v4.34 da 4.71.0 à 4.72.0, v4.35 e v4.36 da 4.73.0 à 4.76.0, v4.37 desde a 4.77.0), que não é o número da release.

| Release | O que entrou |
|---|---|
| 4.1 | Quatro avisos SHOULD: `verified_against` ausente em claim carimbada, `testemunho` em PROD, verificação antes do fato, decisão sem origem |
| 4.2 | `provenance.locality`, e a dívida SHOULD do gate contada por ocorrência, como opção |
| 4.3 | `external_edges`, com a ponta externa conferida contra o corpus |
| 4.4 | O exportador de proveniência para PROV-O (`kg_prov_export.py`) |
| 4.5 | O veredito estruturado `kg-ssot.verdict/1` (`kg_validate.py --format json`) |
| 4.6 | O armazém que só grava o que o contrato aprova (`kg_store.py`) |
| 4.7 | O servidor MCP de referência (`kg_mcp.py`) e os limites de aninhamento e de aliases do leitor |
| 4.8 | O `.kg.json` como formato do contrato, lido no perfil JSON; o vendor com o próprio `.gitattributes` (4.8.1) e o veredito com a linha de cada ocorrência (4.8.2) |
| 4.9 | O pacote PyPI (`kg-ssot`) e o pacote npm; na 4.9.1, o armazém no Windows |
| 4.10 | O servidor MCP pronto para produção: perfil atrás de proxy, as duas eras do protocolo, o gate externo por comando e a imagem OCI |
| 4.11 | Contrato v4.4: o aviso `integrity.refutes-unreconciled` e o perfil YAML estrito em três construções raras (MUST novo) |
| 4.12 | Contrato v4.5: `verified_scope`, `locality: privado`, as `REFUTES` externas contadas com o corpus, e o tab no começo de continuação entre aspas (MUST novo) |
| 4.13 | Contrato v4.6: a continuação entre aspas mais indentada que a coleção dona (MUST novo) e o `\r` como quebra de linha no leitor JS; na 4.13.1, a identidade do contrato acusa a versão que só o leitor muda, e o migrador lê o corpus do gate |
| 4.14 | Contrato v4.7: a ponta externa pode ser um `.kg.json`; o armazém grava um conjunto de grafos de uma vez (`write_many`) |
| 4.15 | Contrato v4.8: a cadência da verificação (`reverify_every`, `reverify_on`), a retenção (`retain_for`), o `owner` como papel e o relatório de vencimento (`kg_validate.py --due`), fora do veredito; na 4.15.1, o contrato v4.9 deixa de alertar a cadência sem `verified_at`, que é o estado inicial de uma regra de coleta |
| 4.16 | Contrato v4.9, sem mudança. O gate sem atrito: a base vira uma pasta com um registro por grafo, e a troca de identidade do contrato sem veredito trocado passa com aviso; na 4.16.1, o contrato v4.10 alinha os dois leitores em três pontos do perfil YAML, sem veredito trocado na referência |
| 4.17 | Contrato v4.10, sem mudança. A consulta e a projeção (`kg_query.py`, e a ferramenta `kg_query` no MCP) e o diff por id entre revisões (`kg_diff.py`); na 4.17.1, o código vendorizado e os fixtures fora do corpus por padrão, e os campos renomeados detectados pelo `kg_diff`; na 4.17.2, as anotações de ferramenta no servidor MCP |
| 4.18 | Contrato v4.10, sem mudança. O inglês passa a ser a língua-fonte da documentação, com a tradução pt-BR completa ao lado; as ferramentas imprimem a saída humana em inglês por padrão, e em pt-BR com `KG_SSOT_LANG=pt-BR` ou um locale `pt_BR` |
| 4.19 | Contrato v4.11: `meta.title` e `meta.slug` viram chaves conhecidas, e o SHOULD ganha os perfis canônicos de `x_` (`x_term` para o vocabulário de domínio, `x_mirror`, `x_doc_cycle`, `x_questionnaire`, `x_severity`, e `x_confidence` e `x_provisional` na aresta); a ferramenta do vocabulário (`kg_vocab.py`, com exportação para SKOS-XL e Apache Ossie, e a ferramenta `kg_terms` no servidor MCP) e o `kg_migrate.py keys`, que renomeia chave estranha para `x_` |
| 4.20 | Contrato v4.11, sem mudança. O armazém guarda o veredito de cada grafo julgado e deixa de julgar de novo o que não mudou; o carimbo `.kg-ssot-version` vira a regra pública do vendor em toda ferramenta; o `kg_diff.py` dá nome à árvore de trabalho (`WORKTREE`) |
| 4.21 | Contrato v4.12: o critério pré-registrado, com os perfis SHOULD `x_criterion` e `x_measured_under`, cinco avisos de coerência nos dois leitores, e o `kg_criterion.py`, que confere o `sha256` contra o texto ou o arquivo e segue a citação de outro grafo; o `kg_migrate.py nest`, que leva as chaves `x_` próprias de um adotante para um perfil canônico |
| 4.22 | Contrato v4.13: o `x_questionnaire.role` (`item`, `evidence_request` ou `evidence_requirement`) no SHOULD; o pacote de auditoria por pergunta, `kg_audit.py`, em CSV, XLSX ou JSON |
| 4.23 | Contrato v4.14: o `x_term.scheme` e o aviso `integrity.term-notation-duplicate`, para um código curto levar nome legível no próprio vocabulário; o `kg_vocab.py` resolve um código (`esquema:código`) e ganha o `lint`, com catraca, para os códigos da prosa; o `kg_query.py --text` sem acento, pelo vocabulário e com aviso no zero |
| 4.24 | O `kg_vendor.py update --ref` para a bancada antes da tag; o `check` e o `kg_gate.py` recusam o vendor de bancada sem `--allow-unreleased` |
| 4.25 | O `kg_trace.py`, o trace que não resolve: a âncora `trace:` de cada nó contra os arquivos do repositório |
| 4.26 | O `kg_query --semantic`, a busca opcional por semelhança (o extra `vector`, `kg_vector.py`), fundida ao `--text` por RRF |
| 4.27 | Contrato v4.15: a ponta externa pode começar por uma pasta com ponto (`.github/`, `.config/`); o `kg_trace` sai com rc 3 no corpus vazio |
| 4.28 | Contrato v4.15, sem mudança. `kg_prov_export.py --edges`: as arestas vão para o PROV-O como relações qualificadas |
| 4.29 | Contrato v4.15, sem mudança. O extra `rdf` lê a exportação PROV, e o `kg_prov_export.py --full` exporta o documento inteiro; na 4.29.1, a ponta de aresta malformada vai como literal |
| 4.30 | Contrato v4.15, sem mudança. A skill de agente (`skills/kg-ssot/`, formato Agent Skills) e o marketplace de plugin do Claude Code |
| 4.31 | Contrato v4.15, sem mudança. O site de documentação e a demo, publicados só no repositório público (`mirror_only`); na 4.31.1, o site renderiza os blocos de código |
| 4.83 | Contrato v4.37, sem mudança. O `tools/kg_texts.py` viaja: um índice por palavra dos textos privados que os nós citam, guardado fora do git, e o `kg_ask.py` nomeia em `unreadable` o que não conseguiu ler (capítulo 5); o `kg_ask.py --root`, o `kg_gate.py` e o `kg_validate.py --corpus` avisam quando o git não rastreia nenhum grafo na pasta; esta release declara `feature` com o escopo `kg_texts build search verify`, `kg_ask unreadable` e `kg_ask --root, kg_gate and kg_validate --corpus untracked graphs notice`: nenhum veredito muda (1100 casos) |
| 4.82 | Contrato v4.37, sem mudança. O `kg_vendor.py update` diz quando não conferiu a atestação e guarda o motivo no carimbo (capítulo 6), e o `kg_ask.py` lista em `unmatched_terms` as palavras da pergunta que não achou (capítulo 5); esta release declara `feature` com o escopo `kg_ask unmatched_terms` e `kg_vendor update check attestation_status`: nenhum veredito muda (1100 casos) |
| 4.81 | Contrato v4.37, sem mudança. O `tools/kg_ask.py` viaja: uma resposta curta sobre os grafos, citando o nó, com as opções `--rare-terms`, `--vectors` e `--local-rerank`, desligadas por padrão, e o `--fetch-cross-encoder` (capítulo 5); esta release declara `feature` com o escopo `kg_ask --rare-terms --vectors --local-rerank --index-vectors --fetch-cross-encoder`: nenhum veredito muda (1100 casos) |
| 4.80 | Contrato v4.37, sem mudança. O `tools/kg_index.py` viaja: um índice SQLite derivado e só de leitura, com `build`, `export`, `delta`, `apply` e `recipe`, e os formatos em `spec/index-snapshot.schema.json` e `spec/index-delta.schema.json` (capítulo 5); esta release declara `feature` com o escopo `kg_index build export delta apply recipe`: nenhum veredito muda (1100 casos) |
| 4.79 | Contrato v4.37, sem mudança. O servidor MCP (`kg_mcp.py`) deixa de fora os mesmos caminhos que o `kg_query.py --root` (`--exclude`, `--no-default-excludes`; no MCP Bundle, a opção `include_vendor_and_fixtures`), e o `--read-only` não grava nada no armazém; esta release declara `feature` com o escopo `kg_mcp --exclude --no-default-excludes`, `kg_mcp --read-only`, `kg_store open_store read_only` e `packaging mcpb include_vendor_and_fixtures`: nenhum veredito muda (1100 casos) |
| 4.78 | Contrato v4.37, sem mudança. O `tools/kg_change.py` viaja: o plano de mudança por id, com `check`, `apply` e `revert` (capítulo 8); esta release declara `feature` com o escopo `kg_change check apply revert`: nenhum veredito muda (1100 casos) |
| 4.77 | Contrato v4.37, só SHOULD: o evento externo `x_event`, um perfil de nó aberto com os nomes do núcleo do CloudEvents 1.0, julgado só quando presente (`id`, `source`, `specversion` e `type` obrigatórios, em texto não vazio; `time` data e hora RFC 3339 entre aspas; `subject`, `datacontenttype` e `dataschema` opcionais), com o aviso `form.required|range|type|pattern.node.x_event[.<atributo>]`; local ao nó, então dívida herdada no gate do adotante; uma release de segurança: o PyYAML fixado sobe para a 6.0.5 (CVE-2026-142207, CPU quadrática com inteiros em base 60 na saída humana do `kg_validate`, no `kg_trace` e no `kg_migrate`); esta release declara `security` (1100 casos) |
| 4.76 | Contrato v4.36, sem mudança. O primeiro token do `change.scope` do `spec/release.json` também aceita `release`, para uma mudança no metadado da própria release (capítulo 6); esta release declara `feature` com o escopo `release change.scope`: nenhum veredito muda (1087 casos) |
| 4.75 | Contrato v4.36, sem mudança. O `spec/release.json` declara a classe da mudança num objeto `change` (`class`, `contract_changed`, `verdicts_changed`, `scope`, `advisories`), para a ferramenta que automatiza a atualização (capítulo 6); esta release declara `feature`: nenhum veredito muda (1087 casos) |
| 4.74 | Contrato v4.36, sem mudança. No `xlsx`, o `kg_audit --view profile` grava como célula numérica o texto que casa com o decimal do contrato, com as casas do texto no formato; o número YAML, o texto não decimal, o texto com zero à esquerda na parte inteira (`"007"`) e o decimal além de 15 dígitos significativos ou 30 casas seguem texto; o `csv` e o `json` não mudam: nenhum veredito muda (1087 casos) |
| 4.73 | Contratos v4.35 e v4.36, só SHOULD: o item de tabela de preço `x_price_item`, um perfil de nó aberto cujo preço (`price`, `unit_amount`, `flat_amount`, também em `tiers`) é texto decimal e cujo `price_currency` é o código da ISO 4217 em maiúsculas, com o aviso `form.type|pattern.node.x_price_item.<campo>`; `external_truth` em texto não vazio sem `external_relation` alerta como `form.required.node.x_verification.external_relation`; local ao nó, então dívida herdada no gate do adotante, que agora conta cada ocorrência de um código no nó ao decidir a herança (1087 casos) |
| 4.72 | Contrato v4.34, sem mudança. O `kg_audit --view profile --profile <chave>` dispõe qualquer perfil `x_` numa planilha derivada do grafo (uma linha por nó, uma coluna por chave; xlsx, csv, json com schema próprio, o `spec/audit-profile.schema.json`, e human), como uma tabela de preço: nenhum veredito muda (1068 casos) |
| 4.71 | Contrato v4.34, só SHOULD: duas chaves opcionais no `x_verification`, `external_relation` (`third_party`, `organization` ou `self`) e `unresolved_reason`; o `form.exclusive.node.x_verification` sai, e `external_truth` com o verdict `unverifiable` e sem `unresolved_reason` alerta como `form.required.node.x_verification.unresolved_reason`; o `integrity.verification-diverged-without-third-party`; local ao nó, então dívida herdada no gate do adotante; o `kg_gate --staged` não quebra mais num grafo excluído que não pode ser lido (1068 casos) |
| 4.70 | Contrato v4.33, sem mudança. O gate ganha o `--staged`, o modo do pre-commit: julga o que o índice do git leva, nunca o disco, os grafos staged e os grafos que os citam por `external_edges`, com a dívida dos nós tocados; o espelho leva o `.pre-commit-hooks.yaml`; a saída humana do `kg_query --fields` mostra os campos: nenhum veredito muda (1052 casos) |
| 4.69 | Contrato v4.33, sem mudança. O leitor ensina em execução: o `kg_validate.py --explain CÓDIGO` explica um código sem ler arquivo, e o `kg_schema_help` do MCP aceita um `node_type`; o `kg_migrate.py dates plan|apply` põe aspas nas datas ISO dos lugares de data do contrato; a receita `dissect-triggers`; o `--json OUT` recusa um grafo ou um arquivo lido como destino (rc 2), e o `message` dos códigos `integrity.dangling-*` muda de texto, com o mesmo código e rc: nenhum veredito muda (1052 casos) |
| 4.68 | Contrato v4.33, sem mudança. O `kg_query` (capítulo 5): receitas com nome (`--recipe`, do `spec/kg-query-recipes.json`), o `--ids-file` e o `--exclude-ids-file`, a comparação de números e os campos do núcleo no `--where`, e o `--format brief`; o `--edge-type` desconhecido agora dá rc 2 em vez de rc 0 com só o nó do centro: nenhum veredito muda (1052 casos) |
| 4.67 | Contrato v4.33, sem mudança. O leitor explica mais: todo código MUST da suíte de conformidade sai com dica, lida do schema que julgou o texto quando não há dica escrita à mão; a dica dos cinco códigos do `strict-1` aparece no SHOULD e no `kg_gate.py --touched`; um exemplo mínimo por tipo de nó em `spec/examples/`, também casos positivos da suíte; e, no manual, qual peça cobra o quê, a receita de editar um grafo com segurança e [Não há v5](#não-há-v5): nenhum veredito muda (1052 casos) |
| 4.66 | Contrato v4.33, sem mudança. O `kg_store`: vários processos que abrem ao mesmo tempo a mesma raiz nova e aninhada com `init=True` não falham mais (a raiz é criada com `exist_ok`, e no armazém git o `git init` roda sob a trava do armazém); na 4.66.1, a superfície da release deixa de prometer uma v5 ou um MUST futuro: só texto, nenhum veredito muda, e a identidade do contrato muda porque a descrição do esquema SHOULD mudou; na 4.66.2, o `kg_store` separa os registros só no `\n` e escreve U+2028, U+2029 e U+0085 escapados, então um separador de linha numa mensagem não corrompe mais o armazém, e o registro de execuções do `kg_rituals` separa o JSON Lines só no `\n`: nenhum veredito muda |
| 4.65 | Contrato v4.33, só SHOULD: o perfil de verificação, o `x_verification` (`method`, `independent_path` e `verdict` obrigatórias, um `external_truth` opcional e o `divergence`, obrigatório quando o verdict é `diverged`) no nó `evidence`, com o `form.exclusive.node.x_verification` e o `form.misplaced.node.x_verification`, e o `integrity.verification-without-delivery` e o `integrity.verification-verdict-edge-mismatch`; a entrega é a aresta que sai da verificação; os códigos de forma e os dois avisos olham só o nó e as arestas que saem dele, então dívida herdada no gate do adotante, menos a chave desconhecida dentro do perfil (1041 casos) |
| 4.64 | Contrato v4.32, só SHOULD: o ledger de decisões, o perfil `x_decision` (`decided_by`, `source_url`, `rejected` e `theme`) no nó `decision`, com o `form.misplaced.node.x_decision` fora dele, e o `integrity.decision-theme-without-supersedes`; os códigos de forma são locais ao nó, então dívida herdada no gate do adotante, menos a chave desconhecida dentro do perfil; o aviso depende de outras decisões e não é herdado (995 casos) |
| 4.63 | Contrato v4.31, só SHOULD: o nó de medição, o perfil `x_measurement` (`metric`, `window`, `source`, um `fp_sample` opcional e `contestable_by`) com `integrity.measurement-without-rule`, `integrity.measurement-window-inverted` e `integrity.measurement-fp-exceeds-sample`, e o `provenance.scheme: receipt`, julgado só pela forma; locais ao nó, então dívida herdada no gate do adotante, menos a chave desconhecida dentro do perfil e o locator `receipt` fora da forma (946 casos) |
| 4.62 | Contrato v4.30, sem mudança. O `kg_trace projection` dá às páginas do `kg:` baldes de aviso próprios: o que a página que declara a projeção só pelo `kg:` mandava a `uncited`, `elsewhere`, `outside` e `superseded_cited` desde a 4.60 passa a ir a `kg_uncited`, `kg_elsewhere`, `kg_outside` e `kg_superseded_cited` (aditivas na `kg-ssot.projection/1`; só avisos, o rc não muda) |
| 4.61 | Contrato v4.30, sem mudança. Fecha o lote final da decisão da v5: o rótulo factual curto (o candidato 4) é o aviso que já existe, `form.range.node.label`, com 2 casos de suíte de acento combinante na forma decomposta (881 casos), e a direção da escala do `source_tier` fica escrita no capítulo 3 (o candidato 11, só documentação: 10 é a fonte mais forte) |
| 4.60 | Contrato v4.30, sem mudança. O `kg_trace projection` lê a chave `kg:` de uma migalha ou de um resumo como a declaração da sua projeção, da decisão da v5 (o candidato 15): a página é conferida e conta em `kg_pages`, e nada nela reprova (`kg_missing`, `kg_unresolved`, `kg_mismatch` e `kg_broken` são avisos) |
| 4.59 | Contrato v4.30, só SHOULD: `integrity.inverted-supports` (uma aresta `SUPPORTS` de uma `claim`, `decision`, `rule` ou `policy` para uma `evidence` do mesmo grafo), da decisão da v5; a aresta entre grafos não é julgada, e não é dívida trazida pelo contrato no gate do adotante |
| 4.58 | Contrato v4.29, só SHOULD: `integrity.answered-question-open` (a `question` pendente que um nó assentado `SUPERSEDES`, ou que uma `decision` `done` `SUPPORTS` ou `TRACES_TO`) e `integrity.trace-not-a-path` (um `trace` com comando ou prosa no lugar de caminho, URL ou nó), da decisão da v5; o segundo é dívida trazida pelo contrato no gate do adotante |
| 4.57 | Contrato v4.27, só SHOULD: o sinônimo condicional do `x_term`, `scope.level: condition` com `scope.when` (condições `{field, equals}` que valem todas), e o órgão emissor como a condição `issuer`; `form.misplaced.node.x_term.labels.scope.when` e `integrity.term-condition-field-duplicate`; o `kg_vocab.py lookup --when` e o `when` no `kg_terms` do MCP |
| 4.57 | Contrato v4.28, só SHOULD: a data do fato declarada como ausente, `x_valid_from_status` (`unknown` ou `none`), com `integrity.web-evidence-without-valid-from`, `integrity.valid-from-status-conflict` (que o `kg_gate.py --touched` reprova no nó tocado) e `integrity.valid-from-status-none-on-evidence`; a catraca conta `ratchet.valid-from-status-unknown` |
| 4.56 | Contrato v4.26, só SHOULD: a finalidade do tratamento `x_processing_purpose` no `meta`, um ponteiro para vocabulário com versão fixada (`ref`, `scheme`, `release`, `label`), julgada só pela forma; `form.misplaced.node.x_processing_purpose` no nó; e o `kg_migrate.py format --to json`, que passa o grafo a `.kg.json` e reescreve os caminhos de quem o cita; na 4.56.1, o gate mede os grafos `.kg.json` rastreados |
| 4.55 | Contrato v4.25, só SHOULD: o ritual do agente `x_ritual` num nó `rule` ou `policy`, julgado só pela forma, com a RRULE da RFC 5545 num subconjunto estrito, o `dtstart` na forma básica e a forma do nome de fuso da IANA; `form.misplaced.node.x_ritual` em outro tipo de nó |
| 4.54 | Contrato v4.24, só SHOULD: a trilha de rebaixamento `x_downgrade` no `meta`, julgada só pela forma, com `form.misplaced.node.x_downgrade` no nó; o `kg_gate.py --classification-downgrade` reprova a queda do nível frente à base (`--touched`, ou `--base REF`) sem o registro, ou aprovada por um autor da mudança de nível |
| 4.52 | Contrato v4.23, só SHOULD: o prazo de expurgo no `meta` (`x_dispose_by`, `x_dispose_basis`, `x_hold`), julgado só pela forma, com `form.misplaced.node.<chave>` no nó; o `kg_validate.py --due` lista o expurgo vencido, o suspenso e o conflito com o `retain_for`; o `kg_gate.py --classification-floor NÍVEL --area-policy ARQ` reprova o grafo no nível ou acima, pela ordem dos `levels` da política; a regra do subagente no `provenance.method` |
| 4.51 | Contrato v4.22, só SHOULD: o marcador `private-cite:<id>` para um nó de repositório privado, cujo `provenance.source` fora da forma alerta como `form.pattern.node.provenance.source`; o `kg_trace.py` o conta e nunca o lê, o `kg_trace.py private-cite-id` gera um novo, e o `kg_gate.py --private-repos ARQ` reprova o repositório privado citado sem o marcador |
| 4.49 | Contratos v4.20 e v4.21, só SHOULD: `x_classification` no `meta` (`form.misplaced.node.x_classification` no nó); a classe de `provenance.method` em português alerta como `form.deprecated.node.provenance.method`, e a `evidence` que não é `unverifiable` ou a `decision` `done` sem `provenance` alerta como `form.required.node.provenance` |
| 4.46 | Contrato v4.19, só SHOULD: `integrity.bare-decision` (a decisão `done` sem `narrative` e sem `SUPPORTS` chegando a ela) e `integrity.superseded-without-successor` (o nó `superseded` a que nenhuma `SUPERSEDES` chega); o `kg_trace projection` lista `superseded_cited`, a página que cita um nó que os grafos dela trocaram ou derrubaram |
| 4.40 | Contrato v4.18, sem mudança. O `kg_query --revisit` ganha o `pin-changed`, a decisão cuja versão fixada mudou (`kg-ssot.revisit/2`); o `kg_trace.py digest` aceita um lote em que o arquivo ausente ou não UTF-8 é resultado da própria referência (`kg-ssot.digest/2`) |
| 4.38 | Contrato v4.18, só SHOULD: `provenance.node_sha256`, o hash canônico do nó citado (RFC 8785); o `kg_query --revisit` e o `--decision` leem o apoio de outro repositório no commit fixado com `--with`, e listam as decisões cujo apoio mudou na origem; `kg_trace.py digest` |
| 4.37 | Contrato v4.17, só SHOULD: `provenance.scheme` (como ler o locator: `json-pointer`, `text`, `csv`, `pdf`, `media`, `quote`, `html`, `kg-node`) e `provenance.sha256` (o hash do que foi lido, num campo próprio); o `kg_trace check` lê a fonte pelo esquema e pelo hash, também num commit fixado de outro repositório com `--with` |
| 4.36 | Contrato v4.16, sem mudança. `kg_query --sort attention` (a fórmula do radar), `--decision` (a história de uma decisão) e `--revisit` (as decisões vivas a revisitar, com o motivo) |
| 4.35 | Contrato v4.16, sem mudança. Python 3.12 ou mais. O `kg_query --chain --with` segue a corrente para outro repositório no commit citado; o `kg_trace.py projection` confere as páginas Markdown que declaram `projection_of`; o `kg_trace check` segue um `provenance.locator` em JSON Pointer dentro do arquivo JSON |
| 4.34 | Contrato v4.16, sem mudança. O `kg_query --chain` segue primeiro o `provenance.source`, e uma origem sem `provenance.source` sai marcada e deixa a corrente `weak` |
| 4.33 | Contrato v4.16, sem mudança. `kg_query --chain`: a cadeia de transmissão de um nó até a origem, com o elo mais fraco e a força da origem em eixos separados, e um grau estrito e um leniente |
| 4.32 | Contrato v4.16: a classe de `provenance.method` ganha forma canônica em inglês (`measurement`, `reading`, `judges`, `derived`, `testimony`), e as palavras em português seguem aceitas como alias |

## O item de tabela de preço (contrato v4.35, release 4.73.0)

Este é o contrato v4.35, que sai a partir da release 4.73.0; não é a release 4.35 da tabela acima. Uma tabela de
preço vive bem no grafo: cada item cobrado é um nó com o perfil `x_price_item`, e o
`kg_audit --view profile --profile x_price_item` dispõe os itens como planilha ([capítulo 5](05-ferramentas.md)). O
contrato julga só o núcleo que uma decisão selada em 2026-12-11 assentou. O perfil é aberto: não fecha as chaves, não
exige campo e vale em qualquer nó. O perfil que não é mapa não é julgado.

```yaml
  - id: PRICE_QUERY
    node_type: claim
    plane: DEV
    status: open
    impact: 2
    confidence: 0.9
    label: "Consulta, por consulta respondida, em três faixas."
    provenance:
      source: "tabela-de-preco-a-v1.pdf"
      locator: "página 3"
      method: "reading: a tabela de preço do fornecedor"
    x_price_item:
      category: "consulta"
      unit_text: "por_consulta"
      price_currency: "BRL"
      tiers:
        - {up_to: 1000, unit_amount: "0.10"}
        - {up_to: 10000, unit_amount: "0.08"}
        - {up_to: null, unit_amount: "0.05"}
```

- **O preço é texto decimal.** `price`, `unit_amount` e `flat_amount`, no perfil e em cada item de `tiers`, vão
  como texto decimal entre aspas (um sinal de menos opcional, dígitos e, opcional, um ponto seguido de dígitos), na
  unidade maior da moeda: `"0.10"` são dez centavos de real. O número sem aspas alerta como
  `form.type.node.x_price_item.<campo>`, porque o YAML lê `0.1` como ponto flutuante binário, e `0.1 + 0.2` dá
  `0.30000000000000004`. O texto que não é decimal (vírgula, expoente, símbolo de moeda, separador de milhar) alerta
  como `form.pattern.node.x_price_item.<campo>`. Em `tiers`, o campo é `tiers.unit_amount` ou `tiers.flat_amount`.
- **O item não é arredondado.** O preço não tem teto de casas: `"0.000123456789012"` é um preço válido abaixo de um
  centavo. O contrato nunca o arredonda e nunca pede que se arredonde.
- **O arredondamento é do faturamento.** O modo, a etapa e o incremento do arredondamento são regra da fatura, das
  linhas e do total dela, fora do item. O contrato não prescreve modo, porque o mercado não tem um comum.
- **A moeda é a ISO 4217.** `price_currency` é o código de três letras em maiúsculas (`BRL`, `USD`, `EUR`). Em
  minúsculas, como algumas APIs de cobrança escrevem, alerta como `form.pattern.node.x_price_item.price_currency`, e
  um número, como o código numérico 986, como `form.type.node.x_price_item.price_currency`. Normalizar é dever do
  adaptador que lê os dados do fornecedor.
- **Texto livre, e a fonte no `provenance`.** A categoria e as outras chaves são livres, com os nomes que você
  escolher. A fonte com a página vai no `provenance` do nó (`source`, `locator`, `method`), que o contrato já tem: o
  perfil não tem campo de fonte.
- **Fora do perfil, até haver fonte.** Pacote, mínimo ou máximo com período, código de unidade (`unit_code`) e a
  precedência entre vigências não têm campo: a pesquisa por trás da decisão não achou norma que os assente, e um campo
  cunhado sem ela inventaria vocabulário. Até lá, o mínimo mensal vai como item próprio, com o preço dele e uma
  categoria como `minimo_mensal`.

- **O que o aviso confere: a forma, não o valor nem a lista.** `"10"` escrito em centavos passa, e a unidade maior é
  dever de quem escreve. A moeda é conferida só como três letras maiúsculas, então um código fora da lista da ISO 4217,
  como `"XYZ"`, passa. Zero à esquerda e `"-0"` passam, e o negativo é permitido (desconto).

Os avisos olham só o próprio nó, então no seu gate são dívida herdada num nó intacto (`INHERIT_SINCE` 4.35), não
piora.

## O evento externo (contrato v4.37)

Este é o contrato v4.37, que sai a partir da release 4.77.0; não é a release 4.37 da tabela acima. Um evento que vem de
fora, como um e-mail, uma mensagem de chat, uma edição de wiki ou um webhook que entra num Company Brain pelo inbox, é
gravado como um nó (em geral um `evidence`) com o perfil `x_event`. Os nomes são os dos atributos de contexto do núcleo
do [CloudEvents 1.0](https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md), então um adaptador mapeia um
CloudEvent no nó sem inventar vocabulário. O perfil é julgado só quando presente, em qualquer tipo de nó; no `meta` ou
numa aresta é uma chave `x_` livre.

```yaml
  - id: E_SALES_MESSAGE
    node_type: evidence
    plane: DEV
    status: open
    impact: 2
    confidence: 0.8
    label: "Uma mensagem do canal de vendas, recebida pelo adaptador de chat."
    provenance:
      source: "docs/inbox/2026-10-30-a2a-hub-6f1c2a9e0b7d4c3e.md"
      locator: "o bloco do evento no documento aceito"
      method: "measurement: o aceite reverificou a assinatura e o hash do corpo do envelope"
      x_jti: "6f1c2a9e0b7d4c3e8a5f1b2c3d4e5f60"
      x_body_sha256: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"
    x_event:
      id: "1730289600.000100"
      source: "https://chat.example.com/workspace/T0001/channel/C0001"
      specversion: "1.0"
      type: "com.example.chat.message.posted"
      time: "2026-10-30T12:00:00Z"
      subject: "C0001/1730289600.000100"
      datacontenttype: "application/json"
      dataschema: "https://chat.example.com/schemas/message-v1.json"
```

- **Obrigatórios:** `id`, `source`, `specversion` e `type`, em texto não vazio. O ausente alerta como
  `form.required.node.x_event.<atributo>`: sem `specversion` o nó deixa de ser um CloudEvent fiel, e sem `id` ou
  `source` o par que identifica o evento se quebra. O vazio alerta como `form.range.node.x_event.<atributo>`.
- **Opcionais:** `time`, `subject`, `datacontenttype` e `dataschema`, em texto não vazio quando presentes (o `subject`
  vazio, que o CloudEvents proíbe, alerta como `form.range.node.x_event.subject`). O `time` é data e hora RFC 3339, com
  a hora e o deslocamento (`Z` ou `±HH:MM`); só a data, um espaço no lugar do `T` ou a falta do deslocamento alertam
  como `form.pattern.node.x_event.time`.
- **`null` é ausente.** No formato JSON do CloudEvents, `null` quer dizer atributo não definido. O atributo com `null`
  alerta como `form.type.node.x_event.<atributo>`, como um número no lugar do texto: deixe de fora o atributo ausente.
  Um `x_event` que não é mapa alerta como `form.type.node.x_event`.
- **Aberto, e sem conferência de duplicata.** Atributos de extensão (como `traceparent` ou `partitionkey`) passam. O
  CloudEvents deixa o produtor reenviar um evento com o mesmo `id`, então dois nós com o mesmo `source` e `id` são o
  reenvio legítimo: cada entrega assinada tem o seu token, que vai na `provenance` como `x_jti`, e nada alerta.

Três cuidados quando um adaptador mapeia um evento num nó:

- **O payload não entra no nó.** `data` e `data_base64` ficam fora do `x_event`: o nó guarda um ponteiro para o
  payload (`provenance.locator` no documento aceito, ou uma chave `x_`) e, se os bytes importam, um `sha256` (no
  `provenance.sha256` quando é o hash da fonte citada, ou numa chave `x_` como `x_body_sha256` quando é o hash do corpo
  dentro de um documento que o embrulha). O contrato não confere o payload; é regra do adaptador. O `dataschema` não é
  esse ponteiro: no CloudEvents ele identifica o esquema a que o `data` obedece, então fica para o esquema.
- **O `source` nunca é caminho de máquina.** O CloudEvents aceita qualquer URI-reference (`urn:…`, `https://…`, ou uma
  relativa como `/sensors/tn-1234567/alerts`), e o perfil também. O que o adaptador não deve gravar (regra que o contrato não confere) é um caminho da máquina que
  recebeu o evento (uma pasta de usuário, uma pasta temporária): ele não é a identidade do produtor, e vaza o host.
  Guarde o `source` que o produtor dá.
- **O `time` é texto entre aspas.** Sem aspas, um leitor YAML 1.1 lê `2026-10-30T12:00:00Z` como data e não como
  texto, e o contrato alerta `yaml.unquoted-date`, o código que já tinha, no arquivo inteiro. Entre aspas, o valor é o
  mesmo em todo leitor.

Os avisos olham só o próprio nó, então no seu gate são dívida herdada num nó intacto (`INHERIT_SINCE` 4.37), não
piora. O leitor JavaScript dá os mesmos avisos, porque o perfil é só schema.

## Versões e tags

A release é uma tag `kg-ssot-vX.Y.Z` (até a 4.3.0, o nome era `contract-vX.Y.Z`; as tags antigas seguem
existindo). Pelo histórico das releases:

| Parte | Quando sobe |
|---|---|
| **X**, maior | Um veredito MUST muda: algo que passava reprova |
| **Y**, menor | O kit ganha um aviso SHOULD, um campo opcional ou uma ferramenta ou formato novo, e nenhum veredito MUST de grafo bem escrito muda |
| **Z**, patch | Correção ou melhoria do kit, do guia ou dos casos, com o mesmo contrato |

O gate guarda o sha256 dos dois schemas como a identidade do contrato. Uma tag que muda os bytes dos schemas,
mesmo que só no texto das descrições (a 4.7.2) ou no `$id` (a 4.7.3), muda a identidade. Desde a 4.16.0, a
identidade é composta: o gate acusa a troca numa linha `· identidade`, mas quem decide o rc é a comparação, feita
com o contrato novo. A troca que não muda veredito nenhum passa com rc 0, e o `--update` grava a identidade nova quando
você escolher. A regra nova que piora um grafo reprova pela comparação. `--strict-identity` volta ao rc 1 em
toda troca, como antes da 4.16.0. Rodando de um vendor, o gate confere o sha256 dos dois schemas contra o carimbo e
reprova o schema editado à mão. Uma regra que só o leitor vê (o perfil YAML, a quebra de linha) também entra na descrição
do schema MUST, numa linha que começa com "No v4.6 ..." (as descrições do schema estão em português): desde a 4.13.1, a higiene da release cobra essa linha para a versão que o leitor
declara, e assim toda versão do contrato move a identidade.

Um aviso SHOULD novo pode subir a dívida medida pelo gate. Isso é intencional: você vê a dívida antes de ela
crescer, e no v4 um aviso não vira reprovação no MUST (veja [Não há v5](#não-há-v5)).

A superfície que viaja em cada tag está listada em [`spec/release.json`](../../../spec/release.json). Você não customiza o
contrato no seu repositório: o vendor reprova edição local, e uma mudança necessária volta ao produto como issue no
repositório público.

## Não há v5

Não há v5 do contrato prevista, nem data para ela: a decisão de 2026-11-28 mantém o v4. Uma regra nova entra no v4 de
um destes dois jeitos, e nenhum deles reprova um grafo que passa no MUST hoje:

- **como aviso SHOULD.** Ele nunca reprova um arquivo. A catraca do gate impede que a dívida suba, e assim você a vê
  antes de ela crescer;
- **num perfil estrito opcional**, `strict-N`. O `strict-1` está publicado e congelado, com cinco códigos (capítulo 6,
  a tabela «Qual peça cobra o quê»); uma regra nova entra num perfil novo, nunca no `strict-1`. Um perfil reprova só
  os nós tocados numa mudança, e só para quem o liga.

Por isso não há diff do v4 para o v5 a ler, nem nada a migrar.

**O que reabriria uma v5.** Uma regra candidata teria de cumprir todas estas condições juntas: a maioria das equipes e
dos agentes que a avaliaram lhe dá valor alto; pelo menos dois casos de dano distintos e datados em que a regra teria
reprovado o grafo antes do dano; uma migração que o `kg_migrate.py` mede como automática ou guiada; nenhuma objeção da
revisão adversarial de pé; e uma medição contra um esquema rascunho da v5, que não existe. Cortar uma v5 exigiria
também dado de pelo menos um adotante de fora do projeto. Nenhuma candidata cumpriu essas condições na rodada de
2026-11. O caminho para pedir uma regra é uma issue no repositório público.

## Os contratos antigos

O repositório do produto guarda o v1, o v2 e o v3 em `spec/` como histórico; a release leva só o v4, o vigente, que
é o que o leitor usa sem `--schema`.
