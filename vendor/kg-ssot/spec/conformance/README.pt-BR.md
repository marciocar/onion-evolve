<!-- translation-of: spec/conformance/README.md sha256:f4ac07e035e808e3 -->
# Suíte de conformidade do `.kg.yaml` e do `.kg.json`

[English](README.md) | **Português (Brasil)**

<sub>Tradução do original em inglês; quando os dois divergirem, vale o inglês.</sub>

> Os casos medem o contrato v4: `spec/kg-contract-v4.schema.json` (MUST) e
> `spec/kg-contract-v4.should.schema.json` (SHOULD).

Todo leitor de `.kg.yaml` tem de passar nesta suíte: o leitor de referência `tools/kg_validate.py`, um
visualizador, um extrator de grafos ou um port em outra linguagem. Os casos são **dados puros**, no molde da
[JSON-Schema-Test-Suite](https://github.com/json-schema-org/JSON-Schema-Test-Suite), e não dependem de nenhum
harness de agente.

## Formato

Um **grupo** é uma pasta com um `manifest.json` e um `.kg.yaml` (ou `.kg.json`) real por caso. Cada caso é um arquivo
real, e não texto embutido no JSON, para que qualquer CLI receba o caminho e o leia como leria um grafo de verdade.

```json
{
  "description": "enums do nó",
  "layer": "form",
  "pending_on": [],
  "cases": [
    { "file": "bad-node-type-enum.kg.yaml",
      "description": "node_type fora do enum",
      "valid": false,
      "codes": ["form.enum.node.node_type"],
      "warnings": [] }
  ]
}
```

| Campo | Regra |
|---|---|
| `description` | Grupo e caso. Texto obrigatório, não vazio. Pode trazer a marca de versão do contrato descrita abaixo. |
| `layer` | Grupo. `parse`, `form`, `integrity`, `yaml` ou `semantic`: a camada que o grupo exercita. `semantic` só existe em `optional/`. |
| `pending_on` | Grupo. Ids das decisões abertas de que o veredito depende. Vazio em `latest/`, não vazio em `proposals/`. |
| `cases` | Grupo. A lista de casos, com pelo menos um. |
| `file` | Caso. O arquivo do caso, ao lado do manifesto: um slug em minúsculas que termina em `.kg.yaml`, `.yaml` ou `.kg.json`. |
| `corpus` | Caso, opcional (v4.3). Um diretório, relativo ao manifesto, que faz de raiz do repositório quando o leitor confere a ponta externa das `external_edges`. |
| `valid` | Caso. `true` exige `codes: []`. `false` exige pelo menos um código. |
| `codes` | Caso. Violações de **MUST**: reprovam o arquivo. |
| `warnings` | Caso. Violações de **SHOULD**: só alertam, e o arquivo continua válido. Opcional; ausente, vale `[]`. |
| `profiles` | Caso, opcional. Para cada perfil estrito opcional de `spec/kg-strict-profiles.json` (`strict-1`, ...), se o arquivo conforma a ele: `true` ou `false`. Veja abaixo. |

O `manifest.schema.json` (JSON Schema 2020-12) valida todo manifesto. A suíte se valida com a mesma tecnologia do
contrato, como a JSON-Schema-Test-Suite faz no CI dela. Em `metaschema-tests/` ficam os manifestos que o metaschema
tem de aceitar (`good/`) e os que tem de recusar (`bad/`).

**Um caso, um defeito.** O leitor passa num caso quando o **conjunto** de códigos que emite é **igual** ao esperado,
tanto em `codes` quanto em `warnings`. Igualdade, não inclusão: um leitor que acusa tudo não pode passar. Ordem e
repetição não contam.

**A `description` marca a versão do contrato que um caso exige**, no grupo ou no caso, numa destas formas:
"Desde o v4.6", "(v4.6)" ou "do v4.6". A conferência do mantenedor exige que a maior marca seja a versão que o leitor
de referência declara (`CONTRACT_VERSION` em `tools/kg_validate.py`), e que a descrição de um dos schemas a declare
("No v4.6"). Assim, uma regra nova que só o leitor vê também muda os bytes dos schemas, que o `kg_gate.py` guarda como
a identidade do contrato.

## Códigos

Cada código é um slug estável por camada, e o metaschema confere a forma.

| Camada | Forma | Exemplos |
|---|---|---|
| parse | `parse.<motivo>` | `parse.yaml-error`, `parse.duplicate-key`, `parse.empty-document`, `parse.not-single-document`, `parse.root-not-mapping` |
| form | `form.<tipo>.<escopo>.<campo>` | `form.required.node.label`, `form.enum.node.node_type`, `form.range.node.impact`, `form.pattern.edge.to`, `form.type.node.item` |
| integrity | `integrity.<regra>` | `integrity.duplicate-id`, `integrity.dangling-from`, `integrity.dangling-to`, `integrity.dangling-trigger`, `integrity.orphan-node` (MUST); `integrity.testimony-in-prod`, `integrity.verified-before-fact`, `integrity.untraced-decision`, `integrity.refutes-unreconciled` os cinco códigos `integrity.criterion-*` e `integrity.measured-*` do v4.12 e o `integrity.term-notation-duplicate` do v4.14 (SHOULD), `integrity.term-condition-field-duplicate` do v4.27 (SHOULD), `integrity.web-evidence-without-valid-from`, `integrity.valid-from-status-conflict` e `integrity.valid-from-status-none-on-evidence` do v4.28 (SHOULD); `integrity.answered-question-open` e `integrity.trace-not-a-path` do v4.29 (SHOULD); `integrity.inverted-supports` do v4.30 (SHOULD) |
| yaml | `yaml.<regra>` | `yaml.forbidden-key-on` (MUST), `yaml.unquoted-date` (SHOULD) |
| semantic | `semantic.<regra>` | `semantic.contradiction` (MUST); `semantic.supersedes-unreconciled`, `semantic.answered-question-open`, `semantic.decision-done-dev`, `semantic.stale-missing`, `semantic.stale-old`, `semantic.review-overdue`, `semantic.testimony-unmarked` e os `semantic.domain-*` da camada domain (SHOULD), só em `optional/` |

`<tipo>` ∈ `required enum type pattern range const unknown-key exclusive misplaced deprecated`. `<escopo>` ∈ `top meta node edge`.
Num objeto aninhado, `<campo>` é o caminho com ponto: `form.required.node.provenance.locator`.
`range` cobre também o tamanho de texto: `label: ""` (MUST) e `label` acima de 280 caracteres (SHOULD, porque a
narrativa vai para `narrative`). O tamanho conta code points, como o `maxLength` do JSON Schema: um emoji vale 1, não
2 unidades UTF-16 (o `str.length` do JavaScript erraria), e não há normalização: uma letra seguida de acento
combinante (NFD) vale 2, e um leitor que passa a NFC ou conta grafemas erraria.
Data completa tem de existir no calendário, e o código é `form.pattern`: o `format: date` do schema é
**asserção**, e todo leitor tem de checá-lo. `.nan` e `.inf` reprovam como `form.type` em qualquer posição, também
em chave `x_` e dentro de lista, porque o JSON não os representa. Um item de lista que não é mapa usa o campo `item`
(`form.type.node.item`). Nome de chave que não é slug (`<<`, `1.0`, `a.b`) reprova como `form.pattern.<escopo>.key`;
com o prefixo `x_`, só alerta. As chaves são comparadas na forma JSON: `1` e `"1"` colidem (`parse.duplicate-key`), e
`true` vira `true`, não `True`. Uma aresta com `on` reprova por `yaml.forbidden-key-on`; se o alvo de `on` não
existir, sai também `integrity.dangling-on`. Os `pattern` têm a semântica do ECMA-262, como no JSON Schema: `$` não
casa antes de uma quebra de linha final.

O que o v4 mudou de severidade, e o que entrou:

| Código | No v3 | No v4 |
|---|---|---|
| `form.required.node.provenance` (nó `confirmed` ou PROD sem `provenance`; o `unverifiable` não exige) | SHOULD | **MUST** |
| `form.unknown-key.<escopo>.<chave>` (chave fora da gramática e sem `x_`, no topo, no meta, no nó ou na aresta) | SHOULD | **MUST** |
| `form.pattern.<escopo>.key` (nome que não é slug, sem `x_`) | SHOULD | **MUST** (com `x_`, segue SHOULD) |
| `form.pattern.node.provenance.source` (`source` placeholder: só espaço, `desconhecida`, `unknown`, `n/a`, `none`, `null`, `sem fonte`, `tbd`, hífens, travessão, `?`...) | — | **MUST** (o vazio segue dando `form.range`) |
| `form.pattern.node.provenance.source` (o marcador `private-cite:` fora da forma, v4.22) | — | SHOULD |
| `form.pattern`, `form.type` ou `form.required` em `meta.x_dispose_by`, `meta.x_dispose_basis` ou `meta.x_hold` (o prazo de expurgo fora da forma, v4.23) | — | SHOULD |
| `form.misplaced.node.x_dispose_by`, `.x_dispose_basis`, `.x_hold` (os perfis de expurgo no nó, v4.23) | — | SHOULD |
| `form.type`, `form.range`, `form.required` ou `form.pattern` em `meta.x_downgrade` ou nas chaves dele (a trilha de rebaixamento fora da forma, v4.24) | — | SHOULD |
| `form.misplaced.node.x_downgrade` (a trilha de rebaixamento no nó, v4.24) | — | SHOULD |
| `form.required`, `form.enum`, `form.pattern`, `form.type`, `form.range` ou `form.unknown-key` em `node.x_ritual` ou nas chaves dele, `form.exclusive.node.x_ritual.calendar` e, num nó com o perfil, `form.required.node.owner` e `form.required.node.x_ritual.cadence` (o ritual do agente fora da forma, v4.25) | — | SHOULD |
| `form.misplaced.node.x_ritual` (o ritual do agente num nó que não é `rule` nem `policy`, v4.25) | — | SHOULD |
| `form.type`, `form.range`, `form.required`, `form.pattern` ou `form.unknown-key` em `meta.x_processing_purpose` ou nas chaves dele (a finalidade do tratamento fora da forma, v4.26) | — | SHOULD |
| `form.misplaced.node.x_processing_purpose` (a finalidade do tratamento no nó, v4.26) | — | SHOULD |
| `form.enum`, `form.required`, `form.type`, `form.range`, `form.pattern` ou `form.unknown-key` em `node.x_term.labels.scope.level` ou `node.x_term.labels.scope.when` e nas chaves dele (o escopo condicional de um sinônimo fora da forma, v4.27) | — | SHOULD |
| `form.misplaced.node.x_term.labels.scope.when` (um `when` com `level` que não é `condition`, v4.27) | — | SHOULD |
| `form.enum.node.x_valid_from_status` (um valor que não é `unknown` nem `none`, v4.28) | — | SHOULD |
| `form.pattern.node.provenance.method` (fora da forma `'<classe>: <detalhe>'`, com a classe em `measurement`, `reading`, `judges`, `derived` ou `testimony` ou, desde o v4.16, nos alias em português `medição`, `leitura`, `juízes`, `derivado`, `testemunho`, que alertam como `form.deprecated.node.provenance.method` desde o v4.21) | — | SHOULD |
| `form.unknown-key.node.provenance.<chave>` (chave desconhecida dentro de `provenance`) | SHOULD | SHOULD |

O v4.1 acrescenta quatro avisos SHOULD (nenhum veredito muda; `latest/form/unanchored/` e
`latest/integrity/coherence/`). Os três `integrity.*` cruzam campos ou arestas, por isso o leitor os computa fora do
schema:

| Código | Quando alerta |
|---|---|
| `form.required.node.verified_against` | `claim` com `verified_at` e sem `verified_against`: carimbo sem alvo (os outros tipos de nó já se ancoram por outro campo) |
| `integrity.testimony-in-prod` | nó PROD cuja base é testemunho (`evidence_class: testimony` ou `method` da classe `testimony` ou do alias `testemunho`) |
| `integrity.verified-before-fact` | `verified_at` anterior a `valid_from`, comparados na granularidade do mais curto (`AAAA`, `AAAA-MM`, `AAAA-MM-DD`); data fora dessas formas não é comparada |
| `integrity.untraced-decision` | `decision` que não é `superseded` nem `refuted`, sem `trace`, sem `provenance` e sem aresta `TRACES_TO` saindo dela |

O v4.3 acrescenta `external_edges`, opcional, no topo: arestas entre grafos com **exatamente uma** ponta externa,
`<caminho relativo à raiz do repositório>#<id>`, e a outra ponta um id deste arquivo ou ausente (`from` ausente vale
o grafo inteiro). Os tipos são `SUPERSEDES`, `CONSTRAINS`, `SUPPORTS`, `REFUTES`, `TRACES_TO` e `DEPENDS_ON`. Os
casos estão em `latest/form/external-edges/`, `latest/integrity/external-local/` e
`latest/integrity/external-corpus/`.

| Código | Quando reprova |
|---|---|
| `form.pattern.top.external_edges.to` (ou `.from`) | as duas pontas externas, as duas locais, ou a referência fora da forma (caminho absoluto, ou sem `.kg.yaml#` nem `.kg.json#`) |
| `form.enum.top.external_edges.edge_type` | tipo fora dos seis (os tipos da camada domain não cruzam grafos) |
| `integrity.dangling-external-local` | a ponta local não existe neste arquivo |
| `integrity.dangling-external` | **com o corpus**: o arquivo ou o id da ponta externa não existe |

A aresta externa conta como ligação: o nó ligado só por ela não é órfão. Sem o corpus, o leitor não confere a ponta
externa e diz isso na saída. A referência é relativa e usa `/`: os segmentos começam por letra, dígito ou `_`, sem
segmento `.` ou `..`, sem `\` e sem `:`.

**O formato `.kg.json`.** O mesmo modelo de dados pode vir em JSON, num arquivo `.kg.json`, lido por um parser JSON no
**perfil JSON** do contrato (`latest/json/`). Nele, estes pontos são **MUST**:

| Ponto | O que reprova | Código |
|---|---|---|
| Números pelo I-JSON (RFC 7493) | número de valor inteiro com módulo acima de 2^53−1, escrito como inteiro ou como float (`9007199254740992`, `1e20`); o que estoura o double (`1e400`, um inteiro de 401 dígitos) já é não finito | `form.type.<escopo>.<campo>`, o mesmo caminho do `.nan` |
| Strings sem surrogate solto (I-JSON) | `\ud800` sem o par, em chave ou em valor; o par `😀` é um caractere só | `parse.yaml-error` |
| Profundidade | mais de 128 coleções aninhadas (a raiz conta 1) | `parse.yaml-error` |
| Espaço em branco da RFC 8259 | só espaço, tab, LF e CR; um BOM inicial é aceito e descartado, e qualquer outro reprova (NBSP e `\x1c` não são espaço) | `parse.yaml-error` |
| Sintaxe da RFC 8259 | comentário, vírgula sobrando, chave sem aspas, aspas simples, `NaN`, `Infinity` | `parse.yaml-error` |
| Chave única (ADR 002) | a mesma chave duas vezes no objeto, comparada depois de resolvidos os escapes | `parse.duplicate-key` |

O documento vazio, só com espaço da RFC ou `null` é `parse.empty-document`. A sintaxe JSON inválida usa
`parse.yaml-error`: o vocabulário não tem um `parse.json-error`. No `.kg.yaml`, os três primeiros pontos são **SHOULD**,
e o veredito MUST do YAML não muda (`latest/yaml/json-profile/`):

| Código | Quando alerta |
|---|---|
| `yaml.unsafe-integer` | número de valor inteiro fora de ±(2^53−1) |
| `yaml.lone-surrogate` | surrogate solto numa chave ou num texto |
| `yaml.depth-over-128` | mais de 128 coleções aninhadas (o teto de parse do YAML segue em 1000) |

O v4.2 acrescenta `provenance.locality`, opcional, com o enum `repo`, `web`, `host` ou `pessoa`. O valor fora do enum
alerta como `form.enum.node.provenance.locality` (`latest/form/provenance-locality/`), e nenhum veredito muda.

O v4.4 acrescenta `integrity.refutes-unreconciled` (`latest/integrity/coherence/`): nó que recebe `REFUTES` e segue
vivo, isto é, nem `superseded` nem `refuted`. A `question` `done` não alerta, porque já está respondida. O grafo afirma
e refuta a mesma coisa. Em `optional/semantic/`, o mesmo grafo reprova como `semantic.contradiction`, que é o que o
radar faz; no contrato o caso é SHOULD; não há versão maior prevista que o torne
MUST (decisão de 2026-11-28), e um perfil estrito opcional futuro pode cobrá-lo no nó tocado.

O v4.4 também fecha três construções raras do YAML em que os leitores discordavam (`latest/yaml/strict-profile/`),
com o veredito mais estrito nas três, por decisão de contrato de 2026-10-19. Todas reprovam como `parse.yaml-error`:
- a tag `!` sem nome, também na forma `!<!>`, em escalar ou coleção;
- o `!!timestamp` explícito cujo texto não é data na forma estrita: a interseção do construtor do PyYAML com o do
  pacote `yaml` do JavaScript (minuto e segundo com 2 dígitos, fração com pelo menos um dígito, fuso até ±29, e só
  espaço entre a data e a hora);
- o tab fora de aspas, de bloco literal e de comentário (como espaço ou dentro de um texto sem aspas), como no parser
  puro do PyYAML.

Medido em 2026-10-20: nenhum dos 1.391 `.kg.yaml` de quatro repositórios adotantes muda de veredito.

O v4.5 acrescenta quatro coisas:
- `verified_scope`, opcional, o alcance do `verified_at` (`latest/form/verified-scope/`). O nível MUST só aceita a
  chave; no nível SHOULD, o enum é `fato`, `mecanismo` ou `nenhum` (fora dele alerta
  `form.enum.node.verified_scope`), e `verified_scope` sem `verified_at` alerta como
  `form.required.node.verified_at`.
- `privado` no enum de `provenance.locality`: documento fora do repositório, não público e reverificável por quem tem
  acesso.
- Com o corpus, a `REFUTES` que chega de outro grafo pelas `external_edges` a um nó vivo conta para
  `integrity.refutes-unreconciled` (`latest/integrity/external-corpus/`); sem o corpus, não conta.
- O tab no espaço inicial de uma linha de continuação de texto entre aspas reprova como `parse.yaml-error`, nos dois
  leitores e pela mesma regra explícita (`latest/yaml/strict-profile/`).

Medido em 2026-10-20: nenhum dos 1.457 `.kg.yaml` de quatro repositórios adotantes muda no nível MUST nem no SHOULD.

O v4.6 fecha mais três diferenças do YAML entre os leitores (`latest/yaml/strict-profile/`):
- a linha de continuação de um texto entre aspas tem de ser mais indentada que a coleção em bloco que o contém (a
  coluna do mapa ou do `-` da lista; na raiz, ao menos um espaço), como pede a especificação; menos que isso reprova
  como `parse.yaml-error`. Linha só de espaço não conta;
- o `\r\n` e o `\r` sozinho são quebra de linha nos dois leitores, como na especificação: o leitor JavaScript deixou de
  guardar o `\r` como caractere dentro das aspas;
- o texto entre aspas tem de fechar: a aspa escapada (`''` ou `\"`) no fim de uma linha não fecha o texto, e o leitor
  JavaScript deixou de cortar o escalar ali.

Medido em 2026-10-20: nenhum dos 1.507 `.kg.yaml` de quatro repositórios adotantes muda no nível MUST nem no SHOULD.

O v4.7 deixa a ponta externa de uma aresta apontar para um arquivo `.kg.json` (`latest/form/external-edges/` e
`latest/integrity/external-corpus/`). Só `.kg.yaml` e `.kg.json` são do contrato: `.kg.yml` e a extensão em
maiúsculas reprovam como `form.pattern.top.external_edges.to`. Com o corpus, a extensão não se normaliza: a
referência a `alvo.kg.json` quando só existe `alvo.kg.yaml` reprova como `integrity.dangling-external`.

O v4.8 acrescenta três chaves opcionais de verificação no nó (`latest/form/reverify/`): `reverify_every`, a cadência;
`reverify_on`, o gatilho por evento; e `retain_for`, a retenção. O nível SHOULD julga os valores, e o vencimento
nunca entra no veredito:
- `reverify_every` e `retain_for` alertam quando não são uma duração ISO 8601 só com partes de data (em maiúsculas,
  com pelo menos um componente), ou quando são zero, como `P0D` (`form.pattern.node.reverify_every`,
  `form.pattern.node.retain_for`); um número no lugar da duração alerta como `form.type.node.reverify_every`;
- `reverify_on` vazio alerta como `form.range.node.reverify_on`.

O v4.9 deixa de alertar `reverify_every` sem `verified_at`: a cadência ainda sem nenhuma verificação é o estado
inicial de uma regra de coleta. Quem a lista é o relatório de vencimento (`kg_validate.py --due`, na lista
`unstamped`), fora do veredito. O nó PROD sem `verified_at` segue alertando.

O v4.10 alinha o leitor de referência e o leitor JavaScript em três pontos raros do YAML (`latest/yaml/profile/`):
- a ordem dos erros segue o documento: a chave repetida que vem antes de uma âncora repetida ou de um alias sem âncora
  dá `parse.duplicate-key` (depois deles, `parse.yaml-error`);
- a linha vazia depois de uma quebra escapada entre aspas duplas vira `\n`, como pede a especificação;
- o BOM no começo não conta como coluna.

O v4.12 traz o critério pré-registrado, para que trocar a régua depois de ver o dado vire uma emenda datada em vez de
uma reescrita. Dois perfis SHOULD (`latest/form/profiles/`): `x_criterion` no nó de cada versão do critério (`id`,
`version`, `registered_at`, `sha256` e `ref` ou `text`; `amends` pede `reason`; `ref` e `text` juntos alertam
`form.exclusive.node.x_criterion`), e `x_measured_under` no resultado (`measured_at` e `criteria`, uma lista de
`{criterion, sha256}`). Cinco avisos de coerência entre nós do mesmo grafo (`latest/integrity/criterion/`):
- `integrity.criterion-unknown`: o critério citado, ou o `amends`, não é um nó deste grafo com `x_criterion`;
- `integrity.criterion-amends-mismatch`: a emenda aponta a versão de outro critério, ou a cadeia de `amends` volta a
  ela mesma;
- `integrity.criterion-sha-mismatch`: o `sha256` citado não é o da versão;
- `integrity.measured-post-hoc`: medido no mesmo `round` da versão citada (a rodada que a motivou), ou antes do registro
  dela;
- `integrity.measured-order-unknown`: as datas não dizem a ordem.

Como as datas se comparam: as duas com hora, o instante em UTC; as duas só data, o dia escrito (o mesmo dia é
`measured-order-unknown`); uma só data, cujo fuso é desconhecido, o dia em UTC com um dia de folga, então a distância
de até um dia é `measured-order-unknown`, e o `measured-post-hoc` pede dois dias ou mais. O `round` diferente não diz a
ordem, porque rodadas são rótulos. A data num dia que não existe (30 de fevereiro) não é comparada.

Para estes, o leitor não calcula hash nem lê corpus: a citação `<caminho>#<id>` e o `sha256` contra o texto ou o
arquivo são do `kg_criterion.py`, que não faz parte da suíte. Nenhum veredito muda.

O v4.13 põe o `role` no perfil `x_questionnaire`, no SHOULD (`latest/form/profiles/`): `item`, o padrão,
`evidence_request` (o pedido de evidência a uma pessoa) ou `evidence_requirement` (a evidência que um item exige), que
os separam do item do questionário. Outro valor alerta como
`form.enum.node.x_questionnaire.role`, e nada que passava reprova.

O v4.14 põe o `scheme` no perfil `x_term` (um slug; sem ele, o esquema é o grafo) e o aviso
`integrity.term-notation-duplicate` (`latest/integrity/term/`): dois termos vivos (status que não é `superseded` nem
`refuted`) com a mesma `notation` no mesmo esquema, entre nós do mesmo grafo. A notation se compara exata. O corpus
inteiro e os códigos da prosa são do `kg_vocab.py lint`, que não faz parte da suíte.

O v4.20 põe o perfil `x_classification` no SHOULD (`latest/form/classification/`): o nível de sensibilidade do grafo
inteiro, no `meta`, em texto com a forma de slug (minúsculas, dígitos e hífen). Fora dessa forma alerta como
`form.pattern.meta.x_classification`, e o valor que não é texto como `form.type.meta.x_classification`. Os níveis e a
ordem deles são da organização, na política de quem entrega o grafo, não no grafo. No nó, `x_classification` não é
perfil e alerta como `form.misplaced.node.x_classification`, com qualquer valor: a unidade é o grafo. Na aresta, segue
chave `x_` livre. Nada que passava reprova.

O v4.21 põe dois avisos no SHOULD. Em `latest/form/method-vocabulary/`, a classe de `provenance.method` em português (`medição`, `leitura`, `juízes`, `derivado`, `testemunho`) segue passando e alerta como `form.deprecated.node.provenance.method` (um `not` com a palavra `deprecated`, que só anota); o valor que já falha a forma fica só com `form.pattern.node.provenance.method`, e o apelido segue aviso no v4 (não há v5 prevista desde a decisão de 2026-11-28; o perfil opcional `strict-1` o reprova no nó tocado). Em `latest/form/provenance-always/`, o nó `evidence` sem `provenance` em qualquer status exceto `unverifiable`, e a `decision` `done` sem ela, alertam como `form.required.node.provenance`, o código da regra MUST; no nó em que o MUST já o acusa, o leitor não o repete como aviso, e em outro nó do mesmo documento o aviso segue valendo (a deduplicação é por ocorrência). Nada que passava reprova.

O v4.22 põe uma regra no SHOULD. Em `latest/form/private-cite/`, o `provenance.source` que começa com `private-cite:` (sensível à caixa, sem espaço antes) e não é `private-cite:` seguido de 22 a 43 caracteres base64url (`A-Z`, `a-z`, `0-9`, `-`, `_`) alerta como `form.pattern.node.provenance.source`, o código da regra do placeholder no nível SHOULD (um `if` com o prefixo e um `then` com a forma). O marcador cita um nó de repositório privado; ele vale também em `locator`, `trace`, `verified_against` e no detalhe do `method`, onde a forma não é julgada. O texto que não começa pelo prefixo não é julgado. Um caso mantém o código MUST no placeholder de um nó e o aviso SHOULD no marcador fora da forma de outro: a deduplicação é por ocorrência.

O v4.23 põe no SHOULD os perfis do prazo de expurgo (`latest/form/disposal/`), julgados só quando presentes e só pela forma, nunca pelo vencimento: no `meta`, `x_dispose_by` (uma data do calendário `AAAA-MM-DD`, a data até a qual o grafo inteiro deve ser descartado), `x_dispose_basis` (um texto não vazio: a lei, o contrato ou a decisão; só espaço, inclusive o Unicode, como o NBSP, o ideográfico e o BOM, conta como vazio, por uma classe de caracteres explícita que os dois leitores casam igual) e `x_hold` (um mapa com `reason`, um texto não vazio, e `until`, uma data). Fora da forma alertam como `form.pattern`, `form.type` ou `form.required` no `meta` (`form.required.meta.x_hold.until`, por exemplo); a data impossível, como `2030-02-30`, alerta como `form.pattern`, como toda data do contrato. A data já passada vale: o vencimento é do relatório de vencimento (`kg_validate.py --due`), fora do veredito. O `x_hold` não é um mapa fechado. No nó, as três chaves não são perfil e alertam como `form.misplaced.node.<chave>`, com qualquer valor; na aresta, seguem chave `x_` livre. Nada que passava reprova.

O v4.24 põe no SHOULD a trilha de rebaixamento (`latest/form/downgrade/`), julgada só quando presente e só pela forma: no `meta`, `x_downgrade`, uma lista não vazia de registros, cada um um mapa com `from` e `to` (níveis, na forma de slug do `x_classification`), `reason`, `approved_by` e `ref` (texto não vazio, com a mesma classe de espaço do v4.23) e `date` (uma data do calendário). Fora da forma alerta como `form.type.meta.x_downgrade` (não é lista), `form.range.meta.x_downgrade` (a lista vazia), `form.type.meta.x_downgrade.item` (o registro que não é mapa), `form.required.meta.x_downgrade.<chave>` e `form.pattern` ou `form.type` em `meta.x_downgrade.<chave>`. Cada registro da trilha é julgado, e outra chave dentro do registro é livre. Se o nível caiu, e se o último registro casa com a queda, não cabe ao contrato julgar: pede a base e a ordem dos níveis da política, e é do `kg_gate.py --classification-downgrade`. No nó, `x_downgrade` alerta como `form.misplaced.node.x_downgrade`; na aresta, é chave `x_` livre. Nada que passava reprova.

O v4.25 põe no SHOULD o ritual do agente (`latest/form/ritual/`), julgado só quando presente e só pela forma, nunca pelo relógio: `x_ritual` num nó `rule` ou `policy`, com `purpose` (texto não vazio), `kind` (`deterministic` ou `judgment`), `autonomy` (`notify` ou `act`) e `emits` (um `type` CloudEvents com prefixo DNS reverso) obrigatórios, e `sources`, `delivery` (listas de mapas com `channel` em slug), `promote` (`on_failure`, `on_change` ou `every_run`) e `calendar` opcionais. Com o perfil, o nó sem `owner` alerta como `form.required.node.owner`, e o nó sem `reverify_every` e sem `reverify_on` como `form.required.node.x_ritual.cadence`, o `required` de um nome que não é chave. O `calendar` é `{rrule, dtstart, tz}`: `rrule` é o valor da RRULE da RFC 5545 num subconjunto estrito (maiúsculas, `FREQ` primeiro e uma vez, os 14 nomes, sem parte repetida, nunca `COUNT` com `UNTIL`, as faixas, as regras entre partes da prosa da RFC, `UNTIL` como data e hora em UTC quando o `dtstart` está em UTC ou tem `tz`), e toda regra alerta como `form.pattern.node.x_ritual.calendar.rrule`; `dtstart` é data e hora na forma básica, no calendário; o `tz` com `dtstart` em UTC alerta como `form.exclusive.node.x_ritual.calendar`, e o `dtstart` local sem `tz` como `form.required.node.x_ritual.calendar.tz`; o `tz` tem a forma de nome de fuso da IANA (partes de até 14 caracteres, nenhuma começando por `-`, nunca `.`, `..` nem `Etc/Unknown`, a regra da `theory.html` da base tz, e cada parte começando por letra ou `_`, o que exclui `+0300`), e se ele existe na base não é julgado (`UTC-3`, `GMT+3` e `EST5` passam pela forma). O ano `0000` alerta, como em toda data do contrato. Os 53 valores RRULE distintos dos exemplos da RFC 5545 são um caso válido, com o `UNTIL` que a errata 3883 corrige. Os padrões são gerados de uma tabela da gramática, sem lookahead, e o grupo roda também na bancada do leitor JavaScript. Em outro tipo de nó, `x_ritual` alerta como `form.misplaced.node.x_ritual`; na aresta, é chave `x_` livre. Nada que passava reprova.

O v4.26 põe no SHOULD a finalidade do tratamento (`latest/form/purpose/`), julgada só quando presente e só pela forma: no `meta`, `x_processing_purpose`, uma lista não vazia de ponteiros para um vocabulário com versão fixada, nunca um catálogo dentro do contrato. Cada item é um mapa com `ref` (obrigatório: um IRI absoluto `https://`, para um vocabulário externo como o DPV do grupo comunitário de privacidade do W3C, ou a forma `<caminho>.kg.yaml#<id>` do `externalRef`, para um nó `x_term` do vocabulário do próprio adotante no mesmo repo), `scheme` (obrigatório: o slug do vocabulário, na forma do `x_term.scheme`), `release` (o IRI `https://` do release datado do vocabulário, obrigatório quando o `ref` é IRI, porque é ele que fixa a versão) e `label` (texto não vazio, opcional; nunca dado pessoal nem nome de cliente, porque vai para o git). Outra chave sem `x_` dentro do item alerta como `form.unknown-key`. Fora da forma alerta como `form.type.meta.x_processing_purpose` (não é lista), `form.range.meta.x_processing_purpose` (a lista vazia), `form.type.meta.x_processing_purpose.item` (o item que não é mapa), `form.required.meta.x_processing_purpose.<chave>` e `form.pattern` ou `form.type` em `meta.x_processing_purpose.<chave>`. A forma do IRI é simples (`https://` seguido de texto sem espaço, na classe de espaço do v4.23) e não valida o IRI. Do `ref` local só a forma é julgada: se o arquivo e o nó existem, e se o nó tem `x_term`, não é deste perfil. No nó, `x_processing_purpose` alerta como `form.misplaced.node.x_processing_purpose`; na aresta, é chave `x_` livre. Nada que passava reprova.

**Perfis estritos.** Um perfil estrito é um conjunto opcional de códigos SHOULD que quem o liga trata como erro (`kg_gate.py --touched BASE --profile strict-1`, só nos nós tocados). Os grupos `latest/form/strict-1/`, `latest/yaml/strict-1/` e `latest/integrity/strict-1/` trazem o campo `profiles`: um arquivo conforma ao perfil quando os códigos que o leitor emite (`codes` e `warnings`) não têm nenhum dos códigos do perfil e o esquema do perfil (`spec/kg-contract-v4.strict-1.schema.json`, no `strict-1`) o aceita. Aviso não é não conformidade: todo caso desses grupos é `valid: true`, e o veredito do perfil nunca muda o `valid`. A suíte julga o arquivo inteiro, e o gate cobra só nós: a data sem aspas só no `meta` faz o arquivo não conformar (`fail-unquoted-date-in-meta`), enquanto o `kg_gate.py --touched --profile` e o `--profile-report` não a cobram. Perfil publicado é congelado; regra nova só num perfil novo.

O v4.27 põe no SHOULD o sinônimo condicional do perfil `x_term` (`latest/form/profiles/`): `scope.level: condition` com `scope.when`, uma lista não vazia de condições `{field, equals}` que têm de valer todas (E; o OU são dois sinônimos com o mesmo literal). `field` segue a forma das chaves do contrato (`[A-Za-z_][A-Za-z0-9_-]*`), e `equals` é texto não vazio, comparado exato (um número sem aspas alerta como `form.type`). O órgão emissor é uma condição de nome convencionado, `issuer`, e não uma chave própria. Fora da forma alerta como `form.enum.node.x_term.labels.scope.level`, `form.required.node.x_term.labels.scope.when` (um `condition` sem a lista), `form.type` ou `form.range` em `node.x_term.labels.scope.when`, `form.type.node.x_term.labels.scope.when.item`, `form.required`, `form.pattern`, `form.type` ou `form.range` em `node.x_term.labels.scope.when.<chave>` e `form.unknown-key` numa chave sem `x_` dentro de uma condição. Um `when` com `level` que não é `condition` alerta como `form.misplaced.node.x_term.labels.scope.when`. O mesmo `field` duas vezes num `when` alerta como `integrity.term-condition-field-duplicate` (`latest/integrity/term/`), em qualquer nó e em qualquer `level`, uma vez por repetição, porque o `uniqueItems` compara a condição inteira. Nada que passava reprova.

O v4.28 traz a data do fato declarada como ausente, no SHOULD (`latest/form/profiles/` e `latest/integrity/date/`): no nó, `x_valid_from_status`, com `unknown` (o fato tem data, que ninguém sabe) ou `none` (o fato não tem data: regra, definição, política), julgado só quando presente; outro valor alerta como `form.enum.node.x_valid_from_status`. Vêm com ele três avisos do leitor: `integrity.web-evidence-without-valid-from` (uma `evidence` com `impact` 4 ou mais e `provenance.locality: web`, sem `valid_from` e sem `x_valid_from_status` em `unknown` ou `none`: o aviso que a marca cala no nó), `integrity.valid-from-status-conflict` (o status junto com `valid_from`) e `integrity.valid-from-status-none-on-evidence` (`none` numa `evidence`). Nada que passava reprova.

O v4.29 traz dois avisos do leitor da decisão da v5, no SHOULD (`latest/integrity/answered/` e `latest/integrity/anchor/`): `integrity.answered-question-open`, na `question` pendente que um nó do mesmo grafo já respondeu (um nó assentado a `SUPERSEDES`, a regra do radar, ou uma `decision` `done` a `SUPPORTS` ou `TRACES_TO`, na lista `edges`), e `integrity.trace-not-a-path`, no `trace` que não é caminho, URL, nó nem lista deles. Onze casos antigos com uma `decision` `done` apontando para uma `question` aberta, e o do `trace` feito só de U+FEFF, passam a listar também o aviso novo; o veredito deles não muda.

O v4.30 traz um aviso do leitor da decisão da v5, no SHOULD (`latest/integrity/inverted/`): `integrity.inverted-supports`, na aresta `SUPPORTS` da lista `edges` de uma `claim`, `decision`, `rule` ou `policy` para uma `evidence` do mesmo grafo (a seta invertida), uma vez por aresta. A aresta entre grafos não é julgada. Um caso antigo, `latest/integrity/references/valid-chain.kg.yaml`, passa a listar também o aviso novo; o veredito dele não muda.

O v4.31 traz o nó de medição, no SHOULD (`latest/form/measurement/`, `latest/integrity/measurement/` e `latest/form/provenance-scheme/`): o perfil de nó `x_measurement` (`metric` com `name`, `window` com `from` e `to`, `source` e `contestable_by` obrigatórios; `fp_sample` opcional, com `n`, `false_positives` e `method`), fora da forma como `form.<tipo>.node.x_measurement.<campo>`; três avisos do leitor, `integrity.measurement-without-rule`, `integrity.measurement-window-inverted` (só quando a ordem é certa) e `integrity.measurement-fp-exceeds-sample`; e o valor `receipt` do `provenance.scheme`, com o locator `receipt:<repo>/<sessão>/<arquivo>`. Os casos de controle sem `x_measurement` mantêm o veredito que tinham. Nada que passava reprova.

O v4.32 traz o ledger de decisões, no SHOULD (`latest/form/decision/` e `latest/integrity/decision/`): o perfil de nó `x_decision` num nó `decision` (`decided_by`, `source_url`, `rejected` e `theme`, todas obrigatórias), fora da forma como `form.<tipo>.node.x_decision.<campo>` e em outro tipo de nó como `form.misplaced.node.x_decision`; e um aviso do leitor, `integrity.decision-theme-without-supersedes`, em duas decisões fechadas com o mesmo `theme` e sem caminho de arestas `SUPERSEDES` entre elas (transitivo, num sentido ou no outro, só em `edges`). A suíte compara o conjunto dos códigos, então os três avisos de três decisões do mesmo tema aparecem ali como um código; a contagem e o lugar são conferidos pelos testes do leitor. Os casos de controle sem `x_decision` mantêm o veredito que tinham. Nada que passava reprova.

O v4.33 traz o perfil de verificação, no SHOULD (`latest/form/verification/` e `latest/integrity/verification/`): o perfil de nó `x_verification` num nó `evidence` (`method`, `independent_path` e `verdict`, um de `confirmed`, `diverged` ou `unverifiable`, obrigatórias; `external_truth` opcional; `divergence` opcional e obrigatória quando o verdict é `diverged`), fora da forma como `form.<tipo>.node.x_verification.<campo>`, com `external_truth` e o verdict `unverifiable` juntos como `form.exclusive.node.x_verification` (até o v4.34, que o tirou), e em outro tipo de nó como `form.misplaced.node.x_verification`; e dois avisos do leitor nas arestas que saem de uma verificação viva, em `edges` e `external_edges`: `integrity.verification-without-delivery` (nenhuma `SUPPORTS`, `REFUTES` ou `TRACES_TO` sai dela) e `integrity.verification-verdict-edge-mismatch` (a aresta contradiz o verdict). A entrega errada que a `REFUTES` deixa viva avisa `integrity.refutes-unreconciled` até a correção que a `SUPERSEDES`. Os casos de controle sem `x_verification` mantêm o veredito que tinham. Nada que passava reprova.

O v4.34 traz, no SHOULD e nos mesmos dois grupos, de quem é a verdade externa e por que uma conferência ficou unverifiable: duas chaves opcionais no `x_verification`, `external_relation` (`third_party`, `organization` ou `self`, fora do enum como `form.enum.node.x_verification.external_relation`) e `unresolved_reason` (texto não vazio, fora da forma como `form.type|pattern.node.x_verification.unresolved_reason`). O `form.exclusive.node.x_verification` sai; no lugar dele, `external_truth` com o verdict `unverifiable` e sem `unresolved_reason` alerta como `form.required.node.x_verification.unresolved_reason`, então o caso `warn-verification-unverifiable-with-external-truth` virou `warn-verification-unverifiable-external-truth-without-reason`. Um aviso do leitor, só no nó: `integrity.verification-diverged-without-third-party`, uma verificação viva cujo verdict é `diverged`, com `external_truth` não vazio e `external_relation` `self` ou `organization`: essa fonte não refuta sozinha. Sem `external_truth` válido, o `external_relation` não é comparado; sem `external_relation`, nada alerta (até o v4.36, que pede a chave na forma); e a verificação superseded ou refuted não é julgada. Entram dezessete casos e sai um: a suíte vai de 1052 a 1068. Nada que passava reprova.

O v4.35 traz o núcleo do item de tabela de preço, no SHOULD (`latest/form/price-item/`): o perfil de nó `x_price_item`, aberto (sem chaves fechadas nem campo obrigatório) e em qualquer nó. `price`, `unit_amount` e `flat_amount`, no perfil e em cada item de `tiers`, são texto decimal entre aspas, na unidade maior da moeda, sem teto de casas: o número sem aspas alerta como `form.type.node.x_price_item.<campo>`, e o texto que não é decimal (vírgula, expoente, símbolo de moeda) como `form.pattern.node.x_price_item.<campo>` (`tiers.unit_amount` e `tiers.flat_amount` dentro das faixas). `price_currency` é o código da ISO 4217 em maiúsculas, três letras A-Z, e fora da forma alerta como `form.type|pattern.node.x_price_item.price_currency`. O perfil que não é mapa não é julgado. Seis dos casos vêm das três linhas sintéticas que o hub do pedido mandou (a faixa aberta, o fixo mais o valor por unidade e as duas versões sem sobreposição), escritas como devem ser e como vieram, com o número sem aspas; o mínimo mensal vai como item próprio. Entram quinze casos: a suíte vai de 1068 a 1083. Nada que passava reprova.

O v4.36 traz, no SHOULD e em `latest/form/verification/`, de quem é a verdade externa sempre que houver uma: um `x_verification` com `external_truth` em texto não vazio e sem `external_relation` alerta como `form.required.node.x_verification.external_relation`, em qualquer verdict. Sem essa chave, o `integrity.verification-diverged-without-third-party` não pode disparar, e a refutação contra uma fonte da própria organização passava calada. O `external_truth` vazio, só com espaço ou fora de texto não pede a relação. Entram quatro casos (a verdade sem a relação, com `confirmed`; a relação `self` com `confirmed`, que não avisa; o `unverifiable` com `unresolved_reason` e sem a relação; e o `unverifiable` sem os dois, que dá os dois avisos): a suíte vai de 1083 a 1087. Quatro casos antigos que traziam a verdade externa sem a relação passam a declará-la (`valid-verification-full`, `warn-verification-unverifiable-external-truth-without-reason`, `valid-superseded-verification-not-judged` e `valid-verification-of-measurement`), e `valid-diverged-without-external-relation` passa a listar o aviso novo; nenhum veredito muda. Nada que passava reprova.

O v4.37 traz o evento externo, no SHOULD (`latest/form/event/`): o perfil de nó `x_event`, julgado só quando presente e em qualquer nó, com os nomes do núcleo do CloudEvents 1.0. `id`, `source`, `specversion` e `type` são obrigatórios, em texto não vazio (o ausente como `form.required.node.x_event.<atributo>`, o vazio como `form.range.node.x_event.<atributo>`); `time`, `subject`, `datacontenttype` e `dataschema` são opcionais, em texto não vazio, e o `time` é data e hora RFC 3339 (fora disso, `form.pattern.node.x_event.time`). O atributo com `null`, que no JSON do CloudEvents quer dizer ausente, alerta como `form.type.node.x_event.<atributo>`, e o `x_event` que não é mapa como `form.type.node.x_event`. O `time` sem aspas segue com o `yaml.unquoted-date` que já tinha. O perfil é aberto e não confere duplicata: o mesmo `source` e `id` com `x_jti` diferente na `provenance` é o reenvio legítimo e não alerta. Seis casos são as fixtures pré-registradas para a decisão (`warn-x-event-null`, `warn-x-event-specversion-missing`, `warn-x-event-time-unquoted`, `warn-x-event-subject-empty`, `warn-x-event-required-missing` e `valid-x-event-resend`), e um é um evento completo. Mais seis casos fecham o que só os testes de unidade conferiam, então um leitor de terceiro sem o padrão do `time`, o tipo mapa ou o `source`, `datacontenttype` e `dataschema` não vazios reprova a suíte: o `time` sem deslocamento, o `time` com espaço no lugar do `T`, o `x_event` que não é mapa, e o `source`, o `datacontenttype` e o `dataschema` vazios. Entram treze casos: a suíte vai de 1087 a 1100. Nada que passava reprova.

O mesmo código pode ser MUST num caso e SHOULD em outro, porque a severidade é do caso, não do código.

## Pastas

Os casos moram em `fixtures/`, a convenção de diretório de teste que validadores de repositório costumam isentar. Sem
isso, os grafos quebrados de propósito reprovariam o próprio repositório. A exceção é
`latest/parse/document/bad-yaml-syntax.yaml`: há validador que varre todo `.kg.yaml` rastreado sem respeitar a
convenção, por isso o único caso não parseável usa a extensão `.yaml` (o metaschema aceita as duas). Dentro de cada
pasta, você organiza os grupos como quiser; por convenção, `latest/<camada>/<grupo>/`.

| Pasta | O que vale |
|---|---|
| `fixtures/latest/` | O contrato vigente. O leitor **tem** de passar em todos os casos. |
| `fixtures/optional/` | Comportamento que um leitor **pode** implementar; hoje, `semantic/`, a camada semântica do radar (o leitor do framework onde o formato nasceu). Roda e reporta, mas nunca reprova a rodada. |
| `fixtures/proposals/` | O veredito depende de decisão aberta (`pending_on`). Roda e reporta, mas nunca reprova a rodada. |

**Regra de promoção.** Um grupo sai de `proposals/` para `latest/` só quando **todas** as decisões em `pending_on`
estiverem seladas, isto é, mergeadas no grafo do produto, **e** o schema de `spec/` já aceitar o que o grupo exige
(por exemplo, `trigger` em `integrity-trigger`). O PR da promoção esvazia `pending_on` e cita o nó selado. Nada
antecipa decisão aberta.

**O placar de hoje.** O leitor de referência passa em 100% de `latest/`: 1100 casos contra o contrato v4, 32 deles
`.kg.json`. Os grupos do rascunho do v4 saíram de `proposals/` para `latest/form/` (`provenance-required`,
`placeholder-source`, `unknown-key`, `method-vocabulary`, `should-remains`), e os casos herdados do v3 cujo veredito o
v4 muda viraram casos `bad-*`. Todo caso usa `method` válido na classe canônica em inglês (`measurement: caso de conformidade`, desde o v4.21), para que os avisos de
vocabulário só apareçam onde o caso os pede. `proposals/` está vazia.

## Rodar

```bash
pip install --require-hashes -r tools/requirements.txt          # PyYAML e jsonschema, versões exatas
python3 -I tools/kg_conformance.py             # --suite DIR, --schema F, --should-schema F, --json OUT
# proposals/ contra um contrato candidato, quando houver um rascunho de versão futura
python3 -I tools/kg_conformance.py --proposals-schema <candidato>.schema.json \
  --proposals-should-schema <candidato>.should.schema.json
```

As duas opções `--proposals-*` vão juntas e medem só `proposals/` contra um contrato candidato; `latest/` e
`optional/` seguem no `--schema`, e o rc não muda.

A ferramenta imprime uma linha `PASS` ou `FAIL` por caso, com os códigos esperados e emitidos de cada falha, e termina
com uma linha de resumo por pasta. A saída humana sai em inglês por padrão e em pt-BR com `KG_SSOT_LANG=pt-BR` ou
locale `pt_BR`. Hoje, a rodada termina assim:

```text
—
latest: 438/438 (reprova)
optional: 10/24 (só reporta)
```

O rc é `0` se `latest/` passa inteiro, `1` se algum caso de `latest/` falha e `2` se a própria suíte está quebrada:
metaschema ou manifesto ilegível ou inválido, `pending_on` fora da regra, pasta desconhecida, arquivo de caso ausente,
repetido ou fora de todo manifesto, `corpus` que não é diretório, schema do contrato que não é JSON Schema válido ou
`latest/` vazia. Cada defeito de uma suíte quebrada sai numa linha `SUÍTE QUEBRADA`. Um leitor que cai num caso
conta como falha daquele caso. `optional/` (hoje só a camada `semantic`, que o leitor de referência não implementa)
e `proposals/` reportam e nunca mudam o rc.

## Um leitor em outra linguagem

O `kg_conformance.py` roda só o leitor de referência. Um leitor em outra linguagem roda a suíte com o próprio código:
itera os `manifest.json` de `fixtures/latest/`, julga cada caso (com a raiz do repositório em
`<pasta do manifesto>/<corpus>` quando o caso declara `corpus`) e compara os conjuntos de `codes` e de `warnings` por
igualdade. Quem não expõe códigos compara só o veredito: `valid: true` aceita, `valid: false` reprova.

Para comparar leitores lado a lado, o mantenedor usa um **contrato de runner**, e qualquer leitor que o implemente
pode ser medido da mesma forma: `runner <caso>` imprime UM objeto JSON na última linha do stdout e sai com rc 0:

```json
{"verdict": "accept" | "reject" | "error", "codes": [...] | null, "warnings": [...] | null, "detail": "..."}
```

- `verdict` é o nível 1, e todo leitor o tem: o arquivo é aceito ou reprovado? Um caso com `codes` MUST espera
  `reject`; um caso válido, mesmo com `warnings`, espera `accept`.
- `codes` é o nível 2, só para quem expõe motivo, comparado por conjunto nas camadas que o leitor implementa. `null`
  quer dizer que o leitor não diz o porquê.
- **Caso de corpus** (v4.3): o caso que declara `corpus` no manifesto é julgado com esse diretório como a raiz do
  repositório, e o runner recebe `runner <caso> --corpus <dir>`. Um leitor que não confere a ponta externa das
  `external_edges` fica `n/a` nesses casos.
- `error` quer dizer que o leitor caiu. Saída que não é JSON, `verdict` desconhecido, rc diferente de 0 ou tempo
  estourado também viram `error`. É divergência, não ausência de opinião.

## Higiene

Os casos são escritos aqui, sem copiar grafos de terceiros, e usam ids sintéticos (`Q_A`, `EV_A`...), sem caminho de
máquina e sem id de nó privado. Este arquivo viaja na release (`spec/release.json`), e a conferência de higiene do
mantenedor reprova referência privada em `spec/` e nos arquivos da release.
