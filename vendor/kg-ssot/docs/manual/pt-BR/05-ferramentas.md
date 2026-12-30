<!-- translation-of: docs/manual/05-tools.md sha256:445d42983d281c03 -->
# 5. Ferramentas

[English](../05-tools.md) | **Português (Brasil)**

<sub>Tradução do original em inglês; quando os dois divergirem, vale o inglês.</sub>

[← O contrato](04-contrato.md) · [Índice](README.md) · [Adoção e CI →](06-adocao-e-ci.md)

As ferramentas que viajam na release ficam em `tools/`. Elas dependem só de Python 3.12 ou mais e das versões
fixadas, e com hash, em [`tools/requirements.txt`](../../../tools/requirements.txt) (PyYAML e jsonschema, mais as
dependências do jsonschema).

```bash
python3 -m venv .venv && .venv/bin/pip install --require-hashes -r tools/requirements.txt
```

Todo `rc` segue a mesma convenção: **0** passou, **1** algo reprovou, **2** a entrada está quebrada (arquivo
ilegível, base ausente, tag inexistente). Um rc 2 nunca passa por verde.

Os exemplos abaixo rodam num repositório de demonstração com o kit em `vendor/kg-ssot`. Num clone do produto,
troque `vendor/kg-ssot/tools/` por `tools/`.

## Língua da saída

Desde a 4.18.0, as ferramentas imprimem a saída humana em inglês por padrão, e em português do Brasil quando você
pede. Cada ferramenta escolhe a língua do jeito do gettext e para na primeira variável definida:

1. `KG_SSOT_LANG`, a escolha só para o KG-SSOT (`pt-BR`, `pt_BR` ou `en`);
2. `LANGUAGE`, uma lista separada por dois-pontos (`pt_BR:en`), em que vence a primeira língua com catálogo;
3. `LC_ALL`, depois `LC_MESSAGES`, depois `LANG` (`pt_BR.UTF-8`).

Uma variável vazia conta como não definida. `C` e `POSIX` são o inglês. Uma língua sem catálogo também: a variável
definida decide do mesmo jeito, e as ferramentas não passam para a próxima. Um `pt` sozinho casa com `pt_BR`. A frase que ainda não tem tradução sai
em inglês. O catálogo é `locale/pt_BR/LC_MESSAGES/kg-ssot.po`, e ele viaja na release e no vendor (também no
`--profile gate`).

```bash
KG_SSOT_LANG=pt-BR python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/broken.kg.yaml
KG_SSOT_LANG=en python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/broken.kg.yaml
```

Dado não muda de língua. A estrutura do JSON e as chaves dele, os códigos (`form.required.node.label`), os códigos de
saída, o lugar de uma ocorrência (`nó C_RETRY_SAFE`, `aresta #3`, `arquivo`) e a planilha TSV do `kg_migrate.py` ficam
iguais em toda língua. Os campos `message` e `hint` de um veredito são texto para pessoas: seguem a língua na linha
de comando. O servidor MCP fala inglês em qualquer locale, porque as descrições, os erros e os resultados dele são
protocolo e prompt para o modelo. Como no gettext, o `LANGUAGE` só vale quando o locale efetivo não é o `C`, então
`LC_ALL=C` força o inglês. Para um passo de CI não depender da língua, decida pelo rc, como mostra o
[capítulo 6](06-adocao-e-ci.md#a-língua-da-saída-no-ci).

## `kg_validate.py`: o leitor de referência

Valida um ou mais arquivos contra o contrato vigente.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/example.kg.yaml docs/broken.kg.yaml
```

```text
PASSA   docs/example.kg.yaml
REPROVA docs/broken.kg.yaml
  MUST   form.required.node.provenance ×1 · form.unknown-key.node.priority ×1
  SHOULD form.required.node.verified_against ×1 · integrity.untraced-decision ×1 · yaml.unquoted-date ×1
· 2 arquivos; 1 passam no MUST; 1 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

rc 1. Para ver **de qual nó** sai cada código, use `--where`:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --where docs/broken.kg.yaml
```

```text
REPROVA docs/broken.kg.yaml
  MUST   form.required.node.provenance ×1 · form.unknown-key.node.priority ×1
  SHOULD form.required.node.verified_against ×1 · integrity.untraced-decision ×1 · yaml.unquoted-date ×1
    MUST   form.required.node.provenance  nó C_RETRY_SAFE
           → Acrescente provenance com source, locator e method; sem fonte recuperável, mude o status para unverifiable.
    MUST   form.unknown-key.node.priority  nó C_RETRY_SAFE
           → Renomeie a chave com o prefixo x_ (extensão que os leitores ignoram) ou remova-a.
    SHOULD form.required.node.verified_against  nó C_RETRY_SAFE
    SHOULD integrity.untraced-decision  nó D_RETRY_POLICY
    SHOULD yaml.unquoted-date  arquivo
· 1 arquivos; 0 passam no MUST; 1 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

Opções úteis:

| Opção | Efeito |
|---|---|
| `--where` | Uma linha por ocorrência, com o nó ou a aresta; numa ocorrência MUST, a correção vem logo abaixo |
| `--corpus DIR` | Confere a ponta externa de cada entrada de `external_edges` contra os `.kg.yaml` e `.kg.json` que o git rastreia sob `DIR` (fora de um repositório git, todos) |
| `--schema F` | Valida contra outro schema MUST (o schema SHOULD vizinho vem junto, se existir) |
| `--format json` | O veredito estruturado em stdout (ver abaixo), para ferramentas e servidores MCP |
| `--limit N` | Com `--format json`, quantas ocorrências por arquivo (default 50); o resumo conta todas |
| `-` no lugar do arquivo | Lê o grafo do stdin, sem arquivo temporário; `--stdin-format json` lê um grafo `.kg.json` (default `yaml`) |
| `--should-schema F` | Com `--schema`, o schema SHOULD que acompanha (no lugar do vizinho) |
| `--due AAAA-MM-DD` | No lugar do veredito, o relatório de vencimento na data (desde a 4.15.0): cada nó com `reverify_every` cujo `verified_at` somado à cadência cai na data ou antes, cada nó que tem cadência e não tem carimbo, e cada nó que só tem `reverify_on`. Desde a 4.19.0 lista também os perfis canônicos com cadência: cada sinônimo de um `x_term` que não está aposentado, o `x_mirror` (`synced_at` mais `resync_every`) e o `x_doc_cycle` (`checked_at` mais `recheck_every`), com `subject` e `detail` no JSON. O rc é 0 (ou 2 com entrada quebrada): o vencimento nunca reprova, e o relatório não julga o grafo (o gate segue sendo o `kg_gate.py`). Um arquivo que não parseia sai como `NÃO LIDO`; num job agendado, olhe essa lista, porque o rc não a acusa. A cadência fora da forma ou zerada fica fora do relatório (o aviso SHOULD a acusa), e o vencimento depois do ano 9999 também. Com `--format json`, a saída usa o formato `kg-ssot.due/1` (`spec/due.schema.json`). Desde a 4.52.0 (contrato v4.23), lista também o prazo de expurgo do grafo inteiro (`meta.x_dispose_by`, capítulo 3): o grafo cuja data cai na data pedida ou antes (`EXPURGO VENCIDO`, `dispose` no JSON), o mesmo grafo suspenso por um `x_hold` cujo `until` não passou (`EXPURGO SUSPENSO`, `dispose_held`) e, num grafo com `x_dispose_by`, todo nó com `retain_for` como conflito a decidir pelo dono (`CONFLITO`, `dispose_conflict`), sem calcular qual prevalece. O grafo cujo `x_dispose_by` não é uma data `AAAA-MM-DD` sai como `EXPURGO ILEGÍVEL` (`dispose_malformed`), em qualquer data, e o `x_hold` cujo `until` não se lê é nomeado na entrada (`hold_unreadable`) e não suspende. As listas só saem com conteúdo, e o relatório de um grafo sem o perfil sai igual ao de antes e segue válido no schema anterior: o `schema_version` não muda. O relatório que traz as listas novas não vale no schema anterior, que fecha o topo com `additionalProperties: false`: quem valida o relatório traz o `spec/due.schema.json` novo. O `days_late` 0 sai como `(na data)`, a data dada ao `--due`. O vencimento abre o procedimento de descarte; nada é apagado |

As opções `--json OUT`, `--spike`, `--git`, `--rev` e `--list` são do instrumento de medição que deu origem ao
contrato (o "spike"). Elas gravam e reproduzem um formato legado, congelado, e não fazem parte da interface estável.
Para ferramentas, use `--format json`. O `OUT` é o arquivo a gravar, não uma chave: desde a 4.69, o caminho que termina
em `.kg.yaml` ou `.kg.json`, ou que é um dos arquivos lidos, é recusado com rc 2 antes de qualquer escrita.

Com `external_edges` e sem `--corpus`, o leitor avisa que não conferiu a ponta externa:

```text
PASSA   docs/decision.kg.yaml
· 1 arquivos; 1 passam no MUST; 0 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
· 1 arquivo(s) com external_edges: a ponta externa NÃO foi conferida (rode com --corpus <raiz do repo>)
```

### Um código, sem arquivo: `--explain` (4.69)

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --explain form.required.node.provenance
```

```text
form.required.node.provenance
  severidade: MUST or SHOULD
  (a mesma forma reprova num caso e avisa noutro: a saída do --where diz qual)
  emitido por: kg_validate.py
  o que significa: Falta o campo obrigatório «provenance» no nó.
  como consertar: Acrescente provenance com source, locator e method; sem fonte recuperável, mude o status para unverifiable (na decisão, cite quem decidiu, como testemunho).
  exemplo: spec/examples/evidence.kg.yaml
  manual: docs/manual/09-troubleshooting.md#common-must-codes
```

O `--explain CÓDIGO` responde antes de ler arquivo, então serve para o código que alguém colou de um log de CI. A
severidade vem da camada que emite o código, a mesma divisão da saída: o parse, a integridade estrutural e a chave `on`
reprovam (MUST); a coerência e os pontos do perfil YAML avisam (SHOULD); o código `form.*` segue o schema que tem a regra.
O código cuja forma reprova num caso e avisa noutro diz `MUST or SHOULD`, e o que só uma ferramenta de corpus emite
(`kg_trace.py`, `kg_criterion.py`) diz `CHECK` e nomeia a ferramenta. O exemplo vem de um mapa explícito dos códigos
para `spec/examples/`; o código sem exemplo próprio aponta `spec/examples/minimal.kg.yaml`. A entrada do manual é uma
seção do [capítulo 9](09-problemas.md) (o caminho na saída é o do original em inglês). O `--format json` dá o mesmo num
objeto (`kg-ssot.explain/1`: `code`, `severity`, `emitted_by`, `message`, `hint`, `example_path`, `manual`). O código
desconhecido, ou o `--explain` misturado com arquivos ou com outro modo, é entrada quebrada (rc 2), sem traceback.

### O veredito estruturado (`--format json`)

Se você chama o leitor por programa (um job de CI, um servidor MCP, um chat), o `--format json` devolve o veredito
num formato versionado, `kg-ssot.verdict/1`, com JSON Schema em `spec/verdict.schema.json`. Saída real de um caso da
suíte:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --format json \
  vendor/kg-ssot/spec/conformance/fixtures/latest/form/minimal/bad-node-missing-label.kg.yaml
```

```text
{
 "schema_version": "kg-ssot.verdict/1",
 "contract": {
  "must": "spec/kg-contract-v4.schema.json",
  "should": "spec/kg-contract-v4.should.schema.json",
  "release": "kg-ssot-v4.39.0",
  "sha256": { "must": "6a05cb1e…", "should": "04327d29…" }
 },
 "results": [
  {
   "source": "…/bad-node-missing-label.kg.yaml",
   "verdict": "FAIL",
   "summary": { "MUST": { "form.required.node.label": 1 }, "SHOULD": {} },
   "occurrences": [
    {
     "level": "MUST",
     "code": "form.required.node.label",
     "place": "nó Q_A",
     "path": "nodes[0]",
     "line": 5,
     "message": "Falta o campo obrigatório «label» no nó.",
     "hint": "Acrescente label: a afirmação curta do nó, até 280 caracteres."
    }
   ],
   "total": 1,
   "truncated": false,
   "external_checked": true
  }
 ]
}
```

(Os dois sha256 e o caminho estão abreviados aqui, e alguns objetos ficam numa linha só.)

- **O que é estável:** `code` é o vocabulário da suíte e do gate, e é por ele que uma ferramenta decide. `message` e
  `hint` são texto para pessoas: seguem a [língua da saída](#língua-da-saída) e podem mudar.
- **O lugar da ocorrência:** `path` aponta no documento (`nodes[7].provenance.method`) e `line` é a linha no arquivo,
  no `.kg.yaml` e no `.kg.json`, para quem edita corrigir o ponto certo sem reescrever o grafo.
- **O corte:** `summary` conta todas as ocorrências. `occurrences` traz até `--limit`, e `truncated` e `total` dizem
  se a lista foi cortada. Assim um grafo grande não enche o contexto de um modelo.
- **O contrato que julgou:** `contract` traz o caminho, o sha256 de cada schema e a release, para quem precisa provar
  qual contrato julgou.
- **O rc:** 0 quando todos os arquivos passam, 1 quando algum reprova (um arquivo que não parseia reprova com
  `parse.*`, como na suíte) e 2 quando a entrada está quebrada (arquivo ilegível, opção inválida).
- **O desempenho:** com a libyaml instalada (o caso comum do PyYAML), o parse usa o parser em C, com o mesmo perfil
  YAML 1.2. Ele só cai no parser puro, mais lento, nos raros textos em que os dois podem divergir (tab, `%YAML`,
  escape de surrogate ou `\U`, BOM fora do início).

### O relatório do ritmo (`--rituals`, 4.55.0)

`--rituals QUANDO` troca o veredito pelo relatório do ritmo dos rituais, os nós com `x_ritual` (capítulo 3). Cada um
sai sob o seu `owner`, num estado:

| Estado | Quando |
|---|---|
| `FALHA ABERTA` (`failing`) | a execução mais recente que o relatório enxerga terminou em `fail` ou `error`, e nenhuma passou depois |
| `NUNCA EXECUTADO` (`never_run`) | sem `verified_at`, sem `evidence` com `TRACES_TO` para o ritual e sem evento no registro de execuções |
| `ATRASADO` (`late`) | pelo calendário, quando ele se expande (uma ocorrência da RRULE depois da última execução que passou, ou depois do `dtstart` quando nenhuma passou, e antes de `QUANDO` menos a folga); sem ele, pela cadência (o `verified_at` mais o `reverify_every` cai antes do dia de `QUANDO`) |
| `POR EVENTO` (`event_only`) | só `reverify_on`, sem cadência nem calendário: não há prazo a medir |
| `EM DIA` (`on_time`) | o resto, com a última execução e a próxima pelo calendário |

`QUANDO` é uma data `AAAA-MM-DD`, lida como o fim do dia no fuso de cada ritual, ou um instante RFC 3339 com fuso. O
ritual cuja cadência vence naquele dia ainda não está atrasado; atrasa no dia seguinte. Com o calendário expandido, é
ele que decide: a cadência conta dias corridos, e o calendário sabe do fim de semana, então o ritual de segunda a sexta
não está atrasado no domingo. Os estados se somam ao atraso: o ritual cuja primeira execução falhou, ou que nunca rodou,
também leva `late_by` quando ocorrências passaram, e é isso que o gate conta.

**Duas fontes.** O grafo, sempre: o `verified_at` do ritual, que tem precisão de dia, e as execuções promovidas, nós
`evidence` com `TRACES_TO` para o ritual, `x_outcome` e `x_event.time`. E o registro de execuções do executor, com
`--runs ARQ` (repetível): os CloudEvents que ele emite, um por execução, em JSON Lines, num objeto ou num array. O
registro dá a hora, e por isso o ritual de hora em hora só se mede com ele:

```json
{"specversion":"1.0","id":"run-2026-11-17-1400","source":"urn:example:agent:rituals","type":"com.example.ritual.watch.completed","subject":"rituals#R_WATCH","time":"2026-11-17T17:00:40Z","kgssotstarted":"2026-11-17T17:00:02Z","kgssotoutcome":"pass"}
```

`type` é o `emits` do ritual, e `subject` é `<meta.id>#<id do nó>`. `time` é quando a execução terminou. O CloudEvents
não tem atributo para o resultado, e por isso o relatório lê duas extensões do KG-SSOT: `kgssotoutcome` (`pass`,
`fail` ou `error`; sem ela, a execução passou) e `kgssotstarted` (quando a execução começou: a execução cobre a ocorrência em que começou, e a das 09:00 às 10:10 não cobre a das 10:00). O
`dataref` aponta o que a execução produziu; a execução que não produziu nada o deixa de fora, porque para o CloudEvents
`none` seria uma referência a um recurso chamado `none`. O relatório não o lê. O ritual
condicional que não teve nada a dizer grava a linha mesmo assim, com `pass`: rodar sem nada a relatar não é o mesmo que
não rodar. A linha que não se lê (não é JSON, não é CloudEvents 1.0, sem `type`, `subject` ou `time`, resultado
desconhecido) é pulada e contada com o motivo, nunca adivinhada. A execução depois de `QUANDO` não conta, nem o
carimbo de dia depois do dia de `QUANDO`. A execução promovida sem `x_outcome` conta como execução, não como uma que
passou. O dia de um `verified_at` (e de um `evidence` sem `x_event.time`) é lido no fuso do ritual, e sai como data. Quando o
registro tem uma execução que passou, com o instante, no dia do `verified_at` ou depois (no fuso do ritual ou em UTC, para o executor que carimba a data UTC), o carimbo de dia sai da conta,
para o fim do dia não esconder a execução perdida das 17h. Contra uma falha, o carimbo de dia vale o começo do dia: a
falha das 17h31 não some por um `verified_at` do mesmo dia.

**O calendário.** Ele só se expande com o extra `rituals`, o `python-dateutil` (`pip install "kg-ssot[rituals]"`, ou
`tools/requirements-rituals.txt` com `--require-hashes`; no Windows, o extra traz também o `tzdata`, a base de fusos que
o sistema não tem), e só depois de o calendário passar na forma do SHOULD: o
expansor é tolerante e não é o juiz. Sem o extra, o relatório mede o atraso só pela cadência, por dia, e diz isso. O
fuso que a máquina não conhece também não se expande, e a linha diz por quê; o JSON traz a versão da base tz da máquina
(`tzdata`). `--grace PT30M` (uma duração ISO 8601 só com hora) dá a folga do executor, para a ocorrência das 10:00 não
atrasar às 10:00:30. A contagem de ocorrências perdidas para em 1000, e a próxima execução se procura até cerca de
dois anos à frente. O calendário cujo `COUNT` ou `UNTIL` chegou diz isso: o que se perdeu antes do fim ainda conta, e nada depois dele. A regra que nunca ocorre
(`BYMONTH=2;BYMONTHDAY=30` passa na forma) custa ao expansor alguns segundos por ritual para ser descartada.

```bash
KG_SSOT_LANG=pt-BR kg-validate --rituals 2026-11-17T21:10:00Z --runs runs.jsonl --grace PT30M docs/rituals.kg.yaml
```

```text
dono hub-brain
  FALHA ABERTA    docs/rituals.kg.yaml  R_REPORT_1730: falhou em 2026-11-17T17:31:00-03:00 (evidence:E_RUN_1730_FAIL), e nenhuma execução passou depois; calendário: 1 execução(ões) perdida(s) desde 2026-11-17T17:30:00-03:00; última que passou 2026-11-16; próxima 2026-11-18T17:30:00-03:00
  ATRASADO        docs/rituals.kg.yaml  R_WATCH: calendário: 1 execução(ões) perdida(s) desde 2026-11-17T17:00:00-03:00; última que passou 2026-11-17T16:00:30-03:00; próxima 2026-11-17T19:00:00-03:00
  EM DIA          docs/rituals.kg.yaml  R_REPORT_1200: última que passou 2026-11-17; próxima 2026-11-18T12:00:00-03:00
· em 2026-11-17T21:10:00Z: 1 com falha aberta, 0 nunca executado(s), 1 atrasado(s), 0 por evento, 1 em dia; o relatório não muda o veredito
· registro de execuções: 9 evento(s) lido(s), 0 ignorado(s)
```

Nunca muda o veredito: o rc é 0, ou 2 com entrada quebrada (um registro ilegível, `QUANDO` fora da forma). Com
`--format json`, a saída sai no formato `kg-ssot.rituals/1` (`spec/rituals.schema.json`); o `kg-ssot.due/1` não muda.
Para reprovar um CI por ritual vencido, veja o `--rituals-overdue` do `kg_gate.py`, abaixo.

## `kg_conformance.py`: a suíte

Roda a suíte de conformidade contra o leitor de referência. Primeiro o metaschema se auto-testa, depois cada
manifesto é validado, depois cada caso roda.

```bash
python3 -I tools/kg_conformance.py
```

As últimas linhas:

```text
—
latest: 1100/1100 (reprova)
optional: 10/24 (só reporta)
```

rc 0. `latest/` é o contrato vigente, e um caso que falha ali reprova a rodada (rc 1). `optional/` é comportamento
que um leitor **pode** implementar (hoje, a camada semântica de frescor e domínio, que o leitor de referência não
implementa) e nunca muda o rc. rc 2 quer dizer que a própria suíte está quebrada: manifesto inválido, arquivo fora
de manifesto, pasta desconhecida.

## `kg_gate.py`: a catraca por grafo

O gate é para o CI de um repositório que guarda grafos. Ele mede todos os `.kg.yaml` e `.kg.json` **que o git
rastreia** e compara o resultado com uma linha de base (a pasta `.kg-ssot/gate/`). A regra: **nada piora**. Um grafo
que já reprovava fica registrado como dívida herdada; um grafo novo tem de passar. O `.kg.json` é lido pelo mesmo
leitor do `kg_validate.py`, no perfil JSON do contrato, e vai a todo lugar aonde o `.kg.yaml` vai: o corpus e os
excludes dele, a linha de base, o `--touched`, a saída e as conferências opcionais. Até a 4.56.0 o gate media só o
`.kg.yaml`, e um grafo novo em `.kg.json` entrava sem gate nenhum ver.

Sem base, o gate se recusa a rodar:

```text
GATE QUEBRADO  linha de base ausente (.kg-ssot/gate): grave a primeira com --update
```

rc 2. A primeira base:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
```

```text
  MUST   docs/broken.kg.yaml (herdado): form.required.node.provenance · form.unknown-key.node.priority
  SHOULD form.required.node.verified_against: 1 grafo
  SHOULD integrity.untraced-decision: 1 grafo
  SHOULD yaml.unquoted-date: 1 grafo
linha de base gravada: .kg-ssot/gate (2 grafos, 1 na dívida herdada)
```

Um grafo novo que reprova, depois de `git add`:

```text
✗ PIOROU  docs/new.kg.yaml falha no MUST: form.required.node.provenance, form.unknown-key.node.priority
✗ PIOROU  debt.form.required.node.verified_against: 1 → 2
✗ PIOROU  debt.integrity.untraced-decision: 1 → 2
✗ PIOROU  debt.yaml.unquoted-date: 1 → 2
· 3 grafos; 1 passam no MUST; 1 na dívida herdada
  MUST   docs/broken.kg.yaml (herdado): form.required.node.provenance · form.unknown-key.node.priority
  MUST   docs/new.kg.yaml (novo): form.required.node.provenance · form.unknown-key.node.priority
  SHOULD form.required.node.verified_against: 2 grafos
  SHOULD integrity.untraced-decision: 2 grafos
  SHOULD yaml.unquoted-date: 2 grafos
```

rc 1. E quando a dívida é paga (o grafo herdado consertado):

```text
↑ melhorou docs/broken.kg.yaml: passa no MUST (trave o ganho: kg_gate.py --update)
↑ melhorou debt.form.required.node.verified_against: 1 → 0 (trave o ganho: kg_gate.py --update)
↑ melhorou debt.integrity.untraced-decision: 1 → 0 (trave o ganho: kg_gate.py --update)
↑ melhorou debt.yaml.unquoted-date: 1 → 0 (trave o ganho: kg_gate.py --update)
· 2 grafos; 2 passam no MUST; 0 na dívida herdada
```

rc 0, com o pedido de travar o ganho. Rode `--update` no mesmo PR para a dívida não voltar.

| Opção | Efeito |
|---|---|
| `--update` | Grava a base. Se algo piorou, recusa, a menos que você passe `--accept-regression` |
| `--accept-regression "<motivo>"` | Aceita uma piora; o motivo fica gravado na base |
| `--exclude GLOB` | Tira caminhos do corpus (repetível). `*/fixtures/*`, `docs/materials/*` e o vendor do KG-SSOT (qualquer pasta com o carimbo `.kg-ssot-version`, desde a 4.19.1) já saem por padrão; o `--no-default-excludes` os traz de volta |
| `--granularity node` | Com `--update`: conta a dívida SHOULD por ocorrência, não por grafo |
| `--touched BASE` | Desde a 4.47, outro modo, sem linha de base: reprova só se um nó tocado desde o ancestral comum de `BASE` e `HEAD` carrega `integrity.bare-decision` ou `integrity.superseded-without-successor`. O carimbo de frescor (`verified_at`, `verified_against`) e, desde a 4.50, a classe de `provenance.method` trocada entre um apelido em português e a sua classe canônica em inglês com o detalhe depois de `: ` igual byte a byte (a troca do `kg_migrate.py methods`) não tocam o nó; qualquer outra mudança toca, inclusive no method. O `--touched` não olha o MUST; com dois nós de mesmo id, que o MUST já reprova, vale o último |
| `--sources` | Desligado por padrão. Confere também cada fonte citada dos grafos medidos, como o `kg_trace.py check --strict-sources`: o `sha256` ou `node_sha256` que não confere, o locator lido pelo `scheme` que não acha o trecho, ou o arquivo citado que sumiu do git reprova (rc 1). Com `--touched`, só os grafos alterados e os nós cuja fonte citada mudou. Só o arquivo rastreado é lido, pelo blob do índice (a edição local conta depois do `git add`); a fonte fora do índice é ausente, e o submódulo não baixado, o segmento `.git`, `.` ou `..` e a URL contam como não conferidos. As fontes de um `.kg.json` também são conferidas, desde a 4.56.1. Não combina com `--update` |
| `--private-repos ARQ` | Desde a 4.51. Desligado por padrão. Reprova (rc 1) o repositório privado citado sem o marcador `private-cite:<id>` (contrato v4.22); veja *O repositório privado citado sem o marcador* abaixo. Não combina com `--update` |
| `--classification-floor NÍVEL --area-policy ARQ` | Desde a 4.52. Desligado por padrão. Reprova (rc 1) o `.kg.yaml` ou `.kg.json` rastreado (com `--touched`, o alterado; os excludes padrão não valem, só o `--exclude`) cujo `meta.x_classification` está em `NÍVEL` ou acima, pela ordem dos `levels` da política (contrato v4.23); veja *O piso de classificação* abaixo. Não combina com `--update` |
| `--classification-cites --area-policy ARQ` | Desde a 4.54.0. Desligado por padrão, com ou sem o piso. Reprova (rc 1) o grafo que cita, num campo estruturado, um grafo rastreado de nível maior que o dele, pela ordem dos `levels` da política; veja *Citação entre níveis* abaixo. Não combina com `--update` |
| `--classification-downgrade --area-policy ARQ` | Desde a 4.54.0 (contrato v4.24). Desligado por padrão, com ou sem os outros dois. Reprova (rc 1) quando o nível de um grafo caiu frente à base (a do `--touched`, ou `--base REF` no modo da catraca) sem o registro da queda em `meta.x_downgrade`, ou com um aprovador que mudou o nível; veja *Rebaixar pede trilha* abaixo. Não com `--update` |
| `--base REF` | Desde a 4.54.0. Só com `--classification-downgrade`, no modo da catraca: a base é o ancestral comum de `REF` e `HEAD`. Não com `--touched`, que tem a base dele |
| `--area-policy-digest sha256:HEX\|@ARQ` | Só com `--area-policy`. O digest que a política tem de ter, como o `kg_policy.py digest ARQ` o imprime, dado como valor ou como `@ARQ`, um arquivo commitado que o guarda numa linha. A política com outro digest, o valor malformado e a opção sem `--area-policy` são entrada quebrada (rc 2); veja *Fixar a política* abaixo |
| `--no-default-excludes` | Desliga os excluídos padrão (e aí as fixtures do vendor entram no corpus) |
| `--repo DIR` · `--baseline ARQ` | Outro repositório, outra base |

### Conferir o que o commit leva: `--staged` (4.70.0)

O `--staged` é o modo do pre-commit. Ele lê os grafos do **índice do git**, nunca do disco, então julga o que o commit
vai levar, e reprova (rc 1) em três casos:

- um grafo staged que falha no MUST, com toda ponta externa resolvida contra o corpus **do índice**;
- um grafo que não está staged mas cita um staged por `external_edges` (um dependente reverso) e fica com
  `integrity.dangling-external`: renomear ou apagar um nó, ou apagar ou mover um grafo, quebra os grafos que apontam
  para ele, e validar só os arquivos alterados nunca vê isso. No dependente reverso só esse código é cobrado: a dívida
  antiga dele não é do commit;
- um nó tocado desde o `HEAD` que carrega a dívida do `--touched` (e do `--profile`, quando dado).

Ele julga o índice inteiro a partir da raiz do repositório git, aonde quer que o `--repo` aponte, porque a ponta externa é relativa à raiz (então os globs do `--exclude` também casam com caminhos a partir da raiz). Quando o índice não muda nenhum grafo, ele para antes de ler o corpus. As opções que ele ainda não aplica
(`--sources`, `--private-repos`, as conferências de classificação, `--rituals-overdue`) são entrada quebrada (rc 2),
nunca ignoradas.

```bash
python3 -I vendor/kg-ssot/tools/kg_gate.py --staged
```

Com o framework [pre-commit](https://pre-commit.com), o espelho leva o `.pre-commit-hooks.yaml` (ele não está no kit vendorizado); o hook roda em todo
commit (um grafo apagado não é arquivo staged, e o hook ainda tem de rodar), sem nomes de arquivo:

```yaml
- repo: https://github.com/marciocar/kg-ssot
  rev: kg-ssot-v4.80.0
  hooks:
    - id: kg-gate-staged
```

O CI segue com o gate inteiro: o `--staged` julga o commit, a catraca julga o corpus.

### O repositório privado citado sem o marcador: `--private-repos` (4.51.0)

O contrato (v4.22, capítulo 4) dá ao grafo público o marcador `private-cite:<id>` para um nó de repositório privado,
mas o grafo não tem como saber quais repositórios são privados. O dono sabe. O `--private-repos ARQ` tira esse saber de
um arquivo privado e reprova (rc 1) cada valor de texto que cita um deles sem o marcador. A regra, para qualquer
ferramenta que a porte:

1. **O arquivo.** UTF-8, um padrão por linha: um prefixo de URL (`https://git.example.com/acme/`), `owner/repo`
   (`acme/planos`) ou `repo@` (`planos@`, a forma `repo@commit`). O espaço das pontas da linha sai; a linha vazia e a
   que começa por `#` ficam de fora. O `#` só começa um comentário no início da linha: o padrão com espaço ou `#` no
   meio (um comentário no fim da linha, por exemplo) é entrada quebrada (rc 2), dita pelo número da linha e nunca pelo
   conteúdo, porque viraria parte do padrão e o gate passaria em silêncio. O arquivo que não se lê, ou que não tem
   nenhum padrão, também é entrada quebrada (rc 2): uma lista vazia não confere nada.
2. **Onde procura.** Em todo valor de texto e em toda chave de mapeamento de todo grafo medido: o `meta`, cada campo de
   cada nó (`provenance.source`, `provenance.locator`, `provenance.method`, `trace`, `verified_against`, `narrative`,
   `label` e as chaves `x_` em qualquer profundidade, itens de lista inclusive) e as arestas. O grafo que não parseia é
   lido como texto, linha a linha, e nunca escapa. O comentário YAML de grafo que parseia não é lido.
3. **Como casa.** O padrão como texto literal, sem distinguir maiúscula, depois de decodificar o `%xx` e levar o Unicode
   a NFC, no texto e no padrão (`acme%2Fplanos` e o acento decomposto casam). A ponta do padrão que é letra, dígito, `_`
   ou `-` não pode encostar em outra dessas no valor: `acme/planos` não casa `acme/planos-public` nem `xacme/planos`, e
   casa `acme/planos.git`, `github.com/acme/planos#C_X@3f2a9c1` e `ACME/Planos`. Não são cobertos: largura cheia,
   espaço de largura zero, barra invertida no lugar da barra, o nome quebrado entre as linhas de um bloco dobrado, a
   dupla codificação (o `%xx` é decodificado uma vez só: `%252F` fica `%2F`) e os sósias de caractere (o `а` cirílico no
   lugar do `a` latino). O padrão com caractere de formatação invisível (categoria Cf do Unicode, como o espaço de
   largura zero) é entrada quebrada (rc 2), pelo número da linha.
4. **O que imprime.** Uma linha por campo ou chave que cita um padrão: o grafo, o id do nó (`meta`, `edge #i`, ou `#i`
   para o nó sem id), o campo como caminho com ponto (`provenance.source`, `x_ref.deep[1]`, com ` (key)` quando o
   achado é a própria chave) e os números das linhas dos padrões no arquivo. Nunca o padrão e nunca o valor: o arquivo
   de padrões é privado, e o que casou com ele também. A chave, o id de nó ou o caminho do grafo que contém um padrão sai
   mascarado (`<key #i>`, a posição no caminho do campo; `<node #i>`, o índice do nó; `<graph #i>`), porque ao lado do
   número da linha ligaria a linha ao nome. Uma linha de resumo conta padrões, grafos e campos.
5. **O que não lê.** Lê só os grafos que o gate mede, o `.kg.yaml` e o `.kg.json` (o `.kg.json` desde a release
   4.56.1): nunca, por padrão, as fixtures, `docs/materials/` e o vendor, nem o que o `--exclude` tira.

Desligado por padrão, nada muda sem ele. Vale nos dois modos: na catraca e no `--touched` (onde lê todos os grafos
medidos, não só os tocados). Não combina com `--update`: a conferência não faz parte da linha de base.

```bash
cat > "$PRIVATE_REPOS_FILE" <<'EOF'
# os repositórios privados da casa; este arquivo mora fora de qualquer repositório público
https://git.example.com/acme/
acme/planos
planos@
EOF
python3 -I vendor/kg-ssot/tools/kg_gate.py --private-repos "$PRIVATE_REPOS_FILE"
```

```text
✗ repositório privado citado sem o marcador private-cite:: docs/a.kg.yaml#EV_A provenance.source (padrão na linha 3 do --private-repos)
· --private-repos: 3 padrão(ões) em 12 grafo(s): 1 campo(s) citam um repositório privado sem o marcador
```

O conserto é o marcador: `python3 -I tools/kg_trace.py private-cite-id` imprime um novo (`private-cite:` e 22
caracteres base64url, `secrets.token_urlsafe(16)`), um por citação. A forma não prova aleatoriedade nem unicidade; o id
vem do `private-cite-id`. Escreva-o onde estava o repositório, registre o id,
o repositório, o commit e o caminho na tabela de resolução do repositório privado, e deixe o `provenance.node_sha256`
fora. Na prosa, troque só o nome do repositório pelo marcador.

### O piso de classificação: `--classification-floor` (4.52.0)

O `x_classification` (contrato v4.20, capítulo 3) marca quão sensível é um grafo, e o `kg-mcp` o faz valer quando
serve. O `--classification-floor NÍVEL --area-policy ARQ` o faz valer onde o grafo entra num repositório: reprova
(rc 1) cada grafo cujo `meta.x_classification` está em `NÍVEL` ou acima. Um repositório público, por exemplo, o
roda com o primeiro nível que nunca pode guardar.

1. **O que lê.** Todo `.kg.yaml` e `.kg.json` que o git rastreia, onde quer que esteja. Os excludes padrão da catraca
   não valem: as fixtures (`*/fixtures/*`), `docs/materials/` e o vendor também são lidos, porque também guardam dado,
   e o `--no-default-excludes` não muda nada aqui. Só um `--exclude GLOB` explícito tira um caminho. O vendor da
   release inteira traz as fixtures da suíte, com níveis como `confidential` e níveis que a sua política não conhece:
   exclua-o de forma explícita (`--exclude 'vendor/kg-ssot/*'`) ou vendorize o perfil `gate`, que não traz fixture.
2. **A ordem vem da política.** `ARQ` é a política de áreas do `kg-mcp` (`levels`, `ceilings`, `default_level`), lida
   pelo mesmo leitor estrito. A ordem de `levels`, do menos ao mais sensível, diz o que está acima do quê: o gate nunca
   adivinha uma ordem pelos nomes.
3. **A falha fecha.** O grafo sem a chave tem o `default_level` da política. O grafo que não parseia, não é UTF-8, cujo
   `meta` não é mapa ou cujo nível não está em `levels` reprova, porque o nível dele é desconhecido. A política ausente,
   ilegível ou inválida (inclusive a que deixa uma área compartilhada fora de `ceilings`), a política sem `levels` e o
   `NÍVEL` que `levels` não tem são entrada quebrada (rc 2), como uma opção sem a outra e um valor vazio (o
   `--classification-floor ""` desligaria o piso em silêncio).
4. **O que imprime.** Uma linha por grafo que reprova, com o caminho e o nível, e uma linha de resumo.

Funciona nos dois modos: na catraca, todo grafo que ele lê; com `--touched`, só os alterados desde o ancestral comum
(o caminho novo conta como alterado, o `.kg.json` inclusive), e esses são lidos do índice do git, nunca do disco,
porque é o índice que o commit leva; os bytes são comparados antes de decodificar, então um arquivo que não é UTF-8 e
não mudou não conta, para um grafo que já estava lá não barrar uma mudança sem relação com ele. Não combina com `--update`: a
conferência não faz parte da linha de base.

```bash
python3 -I vendor/kg-ssot/tools/kg_gate.py --classification-floor confidential --area-policy "$KG_AREA_POLICY"
```

```text
✗ piso de classificação: docs/payroll.kg.yaml está em restricted, no nível confidential ou acima
· --classification-floor confidential: 12 grafo(s) conferido(s), 1 no piso ou acima, ou com nível desconhecido
```

**O limite no CI.** No CI, o gate barra o merge, não a entrada do dado: quando ele roda, o commit com o grafo já existe
na branch, no remoto que recebeu o push e em todo fork do pull request. Para barrar antes do commit, rode o mesmo gate
com `--touched` num hook de pre-commit:

```sh
#!/bin/sh
# .git/hooks/pre-commit: recusa o commit quando um grafo alterado está no piso ou acima
exec python3 -I vendor/kg-ssot/tools/kg_gate.py --touched HEAD \
  --classification-floor confidential --area-policy "$KG_AREA_POLICY"
```

O hook tem limites próprios. Ele mora em cada clone, e cada pessoa o instala; o `git commit --no-verify` o pula. O
Para o piso, o `--touched` julga o índice do git, os bytes que o commit vai levar, não a árvore de trabalho: o grafo
preparado num nível acima do piso reprova mesmo que o disco tenha agora outra versão, e o grafo adicionado e depois
apagado do disco ainda conta. O grafo que só está no disco, nunca adicionado, não é julgado (e não vai no commit). As
outras conferências do `--touched` (a dívida nos nós tocados) seguem comparando a árvore de trabalho. Num repositório ainda sem commit, o `HEAD` não resolve, e o gate para com
rc 2. Por isso o CI mantém a mesma conferência: o hook pega o erro cedo, e o CI pega o hook que não rodou.

#### Fixar a política: `--area-policy-digest`

O piso e o `kg-mcp` leem, cada um, o arquivo de política que recebem, em geral de lugares diferentes (um secret do CI,
um arquivo no servidor). Duas cópias que se afastam julgam o mesmo grafo de dois jeitos: com outro `default_level`, um
grafo sem a chave reprova no piso com uma e é servido com a outra. Para as duas pontas lerem a mesma política, fixe o
digest dela, como um lockfile fixa uma dependência:

```bash
mkdir -p .kg-ssot
python3 -I vendor/kg-ssot/tools/kg_policy.py digest "$KG_AREA_POLICY" > .kg-ssot/area-policy.digest
python3 -I vendor/kg-ssot/tools/kg_gate.py --classification-floor confidential --area-policy "$KG_AREA_POLICY" \
  --area-policy-digest @.kg-ssot/area-policy.digest
```

O `kg_policy.py digest ARQ` imprime `sha256:<hex>` (rc 0), ou diz por que a política é inválida (rc 2). O digest é o
SHA-256 do JSON canônico (chaves ordenadas, sem espaços, UTF-8) da política como o leitor estrito a vê. Ele muda
sempre que o que o gate ou o servidor fariam pode mudar, e às vezes também sem mudar: o teto de papel igual ao teto da
área e o teto de papel omitido dão o mesmo acesso e digests diferentes, como o papel que ninguém tem e a política sem
ele. Essa diferença falha fechada (o pin não bate e a política é recusada), nunca aberta.

- igual: a indentação, a ordem das chaves, a ordem e a repetição dos membros de um grupo, do `read` de um papel e dos
  papéis de um membro, a caixa de um e-mail, `write` ausente ou `["own"]`, `canonical` ausente ou `null`, e `roles` ou
  `members` ausentes ou vazios;
- diferente: a ordem de `levels` (é a ordem de sensibilidade), qualquer teto, o `default_level`, um membro, um grupo,
  um papel e `write: []`.

O digest cobre a política inteira, inclusive os papéis e tetos que o piso não usa: o ponto é as duas pontas lerem uma
política só, não só a parte de que o gate precisa. Com `--area-policy-digest`, a política lida tem de ter esse digest,
ou o gate para com `GATE QUEBRADO` (rc 2), antes de julgar qualquer grafo. A mensagem não imprime nem o digest lido nem
o fixado, porque um log de CI pode ser público: rode o `kg_policy.py digest` na sua cópia para comparar. O `@ARQ` lê o
valor de um arquivo (os espaços e quebras de linha das pontas não contam, nem a marca de ordem de bytes do UTF-8; o
arquivo em UTF-16, que o `>` do Windows PowerShell 5.1 grava, é recusado com a dica de gravá-lo em UTF-8, e o arquivo
não guarda mais nada). Sem a opção, nada é conferido, como antes. O `kg-mcp` aceita a mesma opção (abaixo). Com o
pacote (`pip install kg-ssot`) no lugar do vendor, o mesmo comando é `python3 -m kg_ssot.kg_policy digest ARQ`.

**O que um digest público entrega.** O digest não revela a política, mas deixa qualquer um testar um palpite: quem
conhece a forma da sua política (os níveis, as áreas, os papéis, quase sempre previsíveis) e tem uma lista dos seus
funcionários pode tentar combinações de membros fora da rede até uma bater, e assim confirmar quem está num grupo. Se
a filiação é ela mesma sensível, guarde o valor numa variável do CI e o arquivo no servidor, sem commitá-lo num
repositório público. No servidor, passe-o como `@ARQ`, um arquivo local fora de `--root`, e não como valor literal na
linha de comando, que qualquer usuário da máquina lê no `ps`.

**A mesma versão nas duas pontas.** O digest é calculado pelo `kg_policy.py` da release que você roda. Uma release que
muda a normalização muda o digest do mesmo arquivo: o gate e o servidor em releases diferentes passam a discordar e
falham fechado (rc 2), e a correção é levar os dois à mesma tag. Uma release que muda só o jeito de o leitor julgar uma
política mantém o mesmo digest, então o pin continua batendo enquanto o veredito sobre um grafo pode mudar: leia o
changelog antes de atualizar uma das pontas.

#### Citação entre níveis: `--classification-cites` (desde a 4.54.0)

O nível vale para o grafo inteiro, então o nó mais sensível que o grafo dele vai para um grafo próprio, com o nível no
`meta` desse grafo. A separação só vale se o grafo de nível menor não apontar para ele: o id costuma ser descritivo, e
uma aresta de um grafo `internal` para `payroll.kg.yaml#SALARY_CUT_2027` já conta o que o grafo `restricted` guarda. O
`--classification-cites --area-policy ARQ` reprova (rc 1) cada grafo que cita, num campo estruturado, um grafo
rastreado de nível maior que o dele, pela ordem dos `levels` da política.

1. **O que conta como citação.** Os campos lidos são as duas pontas de cada item de `external_edges`, o `trace`, o
   `provenance.source` e o `provenance.locator` de um nó (em texto, lista ou mapa, em qualquer profundidade, e com
   qualquer `scheme`) e o `criterion` de `x_measured_under.criteria`. O valor de qualquer deles que menciona
   `.kg.yaml`, `.kg.yml` ou `.kg.json`, em qualquer caixa, é citação, com ou sem id: o arquivo inteiro também é citado.
   Ele é resolvido pelo mesmo resolvedor do `kg_trace.py check`, com as regras dele: o `trace` como trace, os outros
   campos como fonte; as aspas, os `<>`, o prefixo `kg-node://` do esquema do contrato (também com a autoridade vazia,
   `kg-node:///`) e o que vem depois de `#`, `:` ou `?` saem; e o alvo é procurado a partir da raiz, da pasta do grafo e
   da pasta pai dela. Uma regra entra para o gate: o valor que é exatamente o caminho de um grafo do índice do git
   resolve para ele, mesmo com acento, espaço, `+` ou `@`, ou como nome solto ao lado do grafo. O índice é a verdade;
   não há casamento por sufixo, nome de arquivo ou caixa. A citação que resolve em mais de um lugar é julgada pelo
   maior nível entre eles.
2. **O sentido.** O menor citando o maior reprova. O maior citando o menor, e o mesmo nível, passam: um grafo
   `restricted` pode apontar para o `internal` em que se apoia. O grafo sem a chave tem o `default_level` da política.
3. **A falha fecha (negar por padrão).** O valor que tem a forma de caminho relativo e não resolve para um grafo
   rastreado reprova: o caminho que não existe (outra caixa inclusive, num sistema de arquivos que distingue caixa), o
   `..` que sai da raiz, o grafo de outra área ou repositório nomeado por caminho relativo. No `provenance.source`, no
   `provenance.locator`, nas pontas das `external_edges` e no `criterion`, que o índice do git resolve, todo segmento
   `.` ou `..` e a barra repetida (`docs//x`) também reprovam; o `trace` é resolvido no disco, como o
   `kg_trace.py check` o resolve, então `docs//x` e o `..` que fica dentro da raiz resolvem ali e são julgados pelo
   nível. Também reprovam o nível desconhecido do grafo que cita ou de qualquer candidato e o grafo que cita e não
   parseia ou não é UTF-8, porque as citações dele não se sabem.
4. **A varredura do valor.** Além de resolvê-lo, o gate procura em todo valor que lê, resolvido ou não, URL ou não, o
   caminho de cada grafo do índice do git, a regra de uma varredura de segredos (valores conhecidos procurados no
   texto), com o índice como a verdade. Cada grafo é procurado pelo caminho a partir da raiz e, como o resolvedor faz, a
   partir da pasta do grafo que cita e da pasta pai dela. O valor é tomado em NFC do Unicode, sem distinção de caixa
   (dobrada dos dois lados), com `\` lido como `/` e sem o prefixo `kg-node://` (com qualquer número de barras), e um
   caminho só conta com fronteira de caminho: o caractere antes dele não é letra ou dígito (ASCII), `_`, `-` ou `/` (o
   `./` do começo é aceito), e o depois não é letra ou dígito (ASCII), `/` ou `-` (o ponto final, `!`, `?`, aspas de
   qualquer tipo, `)`, `]`, `*`, `_`, `|`, `}` e o espaço de largura zero são fronteira). Assim se acham a prosa
   (`verified_against do nó X em docs/a.kg.yaml.`), o Markdown, as aspas tipográficas, o `rev:caminho` do git, o caminho
   depois de uma URL ou de um caminho absoluto e o grafo escondido depois de um caminho que resolve. Cada grafo achado é
   uma citação julgada pelo nível: reprova só quando é de nível maior. A citação a uma revisão antiga
   (`docs/a.kg.yaml@c8e0dcab`, `HEAD~1:docs/a.kg.yaml`) é julgada pelo nível que o grafo tem hoje. A varredura nunca
   substitui a falha fechada: o valor com a forma de caminho que não resolve reprova, ache a varredura o que achar nele,
   com uma exceção: o valor inteiro, sem a pontuação de fronteira das pontas (aspas de qualquer tipo, `.,;:!?)]}*_|` e
   o espaço de largura zero), é exatamente um grafo do índice (`docs/a.kg.yaml.`, com ponto final). A prosa que não
   nomeia grafo do índice é contada à parte e passa, como o `kg_trace.py check` também não a julga, e também o valor que
   nomeia só o próprio grafo que cita. Toda URL, o caminho absoluto (o do Windows, como `C:\r\docs\a.kg.yaml`,
   inclusive) e o marcador `private-cite:` (um nó de outro repositório, contrato v4.22) são contados e passam, salvo se a
   varredura acha neles um grafo do índice. O que fica de fora: o texto livre (`label`, `narrative`, `verified_against`,
   outros campos `x_`; capítulo 6, "O texto livre não é cortado") e o grafo de outro repositório, que não está neste
   índice.
5. **O que lê.** Todo `.kg.yaml` e `.kg.json` rastreado, como o piso: os excludes padrão não valem. O
   `--exclude GLOB` tira um grafo que cita, nunca um citado, porque o nível de um grafo não muda por ele não ser medido.
6. **O que imprime.** Uma linha por par de grafos que reprova, com os dois caminhos, os dois níveis, quantas citações e
   em que tipos de campo, e uma linha por grafo que cita com citações que não resolvem; nunca o id citado nem conteúdo
   nenhum, porque o log do CI pode ser público. Uma linha de resumo conta os grafos, os pares, os grafos que reprovam e
   o que não foi julgado: as citações a caminho absoluto, URL ou private-cite, as em prosa e as que nomeiam só o
   próprio grafo que cita.

Com `--touched`, só conta o par com uma ponta alterada, lido do índice do git: o grafo alterado que cita, e o grafo
parado que cita um alterado, cujo nível pode ter subido. A troca só da política (outra ordem de `levels`, outro
`default_level`) não muda grafo nenhum, então o hook de pre-commit não a rejulga; o CI sem `--touched` lê todo par e a
cobre. Combina com o `--classification-floor` e o `--area-policy-digest`, e não com o `--update`.

Como o piso, lê todo grafo rastreado, fixtures e vendor inclusive, e o grafo que não parseia o reprova. O repositório
com fixtures de teste que não parseiam de propósito (este tem dezenas), ou com o vendor inteiro, as tira
explicitamente:

```bash
python3 -I vendor/kg-ssot/tools/kg_gate.py --classification-cites --area-policy "$KG_AREA_POLICY" \
  --exclude 'vendor/kg-ssot/*' --exclude 'tests/fixtures/*'
```

```text
✗ citação entre níveis: docs/team.kg.yaml (internal) cita docs/payroll.kg.yaml (restricted), um nível maior, em 1 lugar(es) (external_edges)
· --classification-cites: 14 grafo(s) conferido(s), 3 par(es) de grafos citados, 1 reprovado(s); não julgadas: 0 citação(ões) a caminho absoluto, URL ou private-cite, 5 em prosa e 2 ao próprio grafo
```

O gate de um repositório só vê esse repositório: a citação relativa a um grafo de outra área não resolve aqui e
reprova, como o contrato já reprova a ponta externa que não está no corpus (`integrity.dangling-external`); cite outra
área por URL ou pelo marcador `private-cite:`, que são contados e não julgados. No servidor, o `kg-mcp` corta a aresta
para o grafo que o leitor não pode ver (capítulo 6, passo 5).

#### Rebaixar pede trilha: `--classification-downgrade` (desde a 4.54.0)

O piso e o servidor confiam no `x_classification`, então baixar o rótulo é o caminho mais curto para passar pelos dois:
troque `restricted` por `internal`, e o piso deixa o grafo entrar e o `kg-mcp` o entrega a uma audiência maior.
`--classification-downgrade --area-policy ARQ` faz da queda um ato com registro: compara o nível de cada grafo com a
base e reprova (rc 1) a queda sem o registro de `meta.x_downgrade` (capítulo 3) que a registra.

1. **A base.** Com `--touched BASE`, o ancestral comum que o modo já usa, comparado com o índice do git (o que o commit
   leva). No modo da catraca, `--base REF` a dá (o ancestral comum de `REF` e `HEAD`, em geral `--base origin/main` no
   CI de um pull request), comparada com a árvore do checkout; sem `--base`, a opção é entrada quebrada (rc 2). Traga o
   histórico (`fetch-depth: 0`): o clone raso não tem ancestral.
2. **O par.** Cada `.kg.yaml` e `.kg.json` rastreado que mudou (os excludes padrão não valem, só o `--exclude`) é
   pareado com os grafos da base que o git diz que podem ser ele: o do mesmo caminho; todo o de mesmo `meta.id` (para a
   renomeação não esconder a queda); e a origem do rename que o git detecta, com a quebra de reescrita (`git diff -B
   -M`), também para o caminho que já existia, então o grafo movido por cima de outro também pareia. O nível da base é o
   maior entre eles. O grafo sem par é novo e não é julgado aqui (o piso o julga). O que este pareamento não vê vem
   listado depois dos passos.
3. **A queda.** O nível de cada ponta é lido como no piso: o grafo sem a chave tem o `default_level`, então tirar a
   chave pode ser queda. O nível desconhecido agora reprova; o nível desconhecido na base conta como o mais alto de
   `levels`, e um registro a partir dele cura.
4. **O registro.** Na queda, o último registro de `meta.x_downgrade` tem de ter `from` e `to` iguais aos dois níveis,
   `reason`, `approved_by` e `ref` não vazios e `date` uma data do calendário. A trilha da base tem de ficar como era,
   prefixo da trilha de agora (apagar ou mudar um registro anterior reprova), e o último registro tem de vir depois dela
   e não ser nenhum dos registros da base: um registro velho, ou um registro velho só com a `date` trocada, não serve a
   uma queda nova. Uma segunda queda com o mesmo `from` e `to`, depois que o nível subiu de novo, pede um registro novo
   acrescentado à trilha.
5. **Quem aprova é outra pessoa.** O `approved_by` não pode nomear o autor nem o committer de um commit desde a base que
   mudou o nível, nem quem vai commitar, como autor ou committer (`git var GIT_AUTHOR_IDENT` e `GIT_COMMITTER_IDENT`),
   quando o índice ou a árvore difere de `HEAD`. A comparação é pelo e-mail e pelo nome, sem distinguir caixa; de `Nome
   <e-mail>`, vale o e-mail. Quem só escreveu o registro, num commit que não mudou o nível, não é autor da queda. Quem
   faz rebase da branch vira o committer dos commits dela: o aprovador aprova, não faz rebase.
6. **O que imprime.** Uma linha por grafo reprovado, com o caminho e os dois níveis, e uma linha de resumo. Nunca o
   motivo, o aprovador, a referência ou um id de nó.

```bash
python3 -I vendor/kg-ssot/tools/kg_gate.py --classification-downgrade --base origin/main \
  --area-policy "$KG_AREA_POLICY" --exclude 'vendor/kg-ssot/*'
```

```text
✗ rebaixamento de nível: docs/payroll.kg.yaml foi de restricted para internal sem registro de rebaixamento (o último item de meta.x_downgrade, de restricted para internal, com reason, approved_by, ref e date)
· --classification-downgrade: 3 grafo(s) alterado(s) comparado(s) com 4f2a9c1e07b3, 1 rebaixamento(s), 1 reprovado(s)
```

**O que o pareamento não vê.** O pareamento é o que o git dá (caminho, `meta.id`, rename e reescrita); quatro casos
ficam fora, declarados:

- **Apagado e recriado, diluído.** O grafo apagado e recriado com outro caminho e outro `meta.id`, com o conteúdo
  diluído abaixo da semelhança que o git pede, não tem par, e a queda passa. O pareamento por sobreposição de ids de nó
  foi tentado e retirado: no histórico de um repositório real, ele casou 125 dos 150 grafos novos só pelos ids, porque
  grafos feitos de um mesmo modelo dividem os ids de nó. Fica para o detector de conteúdo.
- **Dividido em três.** O grafo dividido em vários, cada um com caminho e `meta.id` novos, pareia no máximo o pedaço que
  o git toma pelo rename; os outros pedaços são grafos novos.
- **Fundido, ou movido por cima de um grafo parecido.** O grafo da base absorvido por outro que fica no caminho dele
  só pareia se o git quebrar a reescrita do destino (`-B`); abaixo disso, o git não dá rename, e a queda passa: apagar
  um grafo `restricted` e pôr os nós dele num `public` que muda pouco, ou o `git mv -f` por cima de um destino de
  conteúdo parecido, dá rc 0. Fica para o detector de conteúdo. Quando o par vem, o grafo é julgado pelo maior nível
  entre os pares, e só a trilha do par nesse nível é cobrada como o prefixo a manter.
- **A queda em vários passos.** Compara-se a base com o agora, não cada commit: baixar de `restricted` para
  `confidential` e depois para `internal` na mesma branch pede um registro do salto inteiro, de `restricted` para
  `internal`.

**O gate não autentica o aprovador.** Ele confere que o registro existe, tem forma e não nomeia um autor da mudança de
nível; não tem como conferir que a pessoa nomeada aprovou, porque quem escreve o grafo pode escrever outro nome. A trava
real é o review do pull request com a branch protection: exija um review aprovado e ponha uma entrada no `CODEOWNERS`
para os grafos e para a política, para quem aprova ser quem o forge autentica. O gate roda offline e nunca lê o review
pela API do forge. Não combina com `--update`. Copiar o conteúdo para um grafo novo, ou para outro repositório, não é
queda para este gate (capítulo 6, *O que ainda não está coberto*).

### Os rituais vencidos: `--rituals-overdue` (4.55.0)

`--rituals-overdue` reprova (rc 1) quando um ritual passou do prazo: toda entrada com `late_by`, pelo calendário ou (sem
ele) pela cadência, inclusive o ritual nunca executado, ou cuja última execução falhou, quando ocorrências passaram. O
ritual só por evento, e a falha sem ocorrência perdida ainda, saem no relatório do ritmo, não aqui. Ele vem desligado e fica fora do veredito e da base, porque lê o relógio: o mesmo commit passa hoje e reprova
amanhã. `--as-of QUANDO` fixa o instante (sem ela, o relógio da máquina, em UTC), e `--runs` e `--grace` são os do
`kg_validate.py --rituals`, acima. Não combina com `--update` nem com `--touched`.

```bash
python3 -I vendor/kg-ssot/tools/kg_gate.py --rituals-overdue --as-of 2026-11-17T21:10:00Z --runs "$RUN_LOG" --grace PT30M
```

```text
· rituais em 2026-11-17T21:10:00Z: 2 vencido(s) de 3
✗ ritual vencido: docs/rituals.kg.yaml R_REPORT_1730 (dono hub-brain)
✗ ritual vencido: docs/rituals.kg.yaml R_WATCH (dono hub-brain)
```

Rode num job agendado, não em todo pull request: uma mudança que não toca os rituais não deve reprovar porque um
executor parou.

## `kg_vendor.py`: trazer e conferir a release

O adotante nunca copia o contrato à mão. A ferramenta de vendor lê uma **tag** com `git archive` e grava um carimbo
com o sha256 de cada arquivo.

Rode da raiz do adotante, com um clone do repositório público em `../kg-ssot`. As saídas abaixo são de execuções
reais da ferramenta da 4.18.0 (o `update` e o `check`) com a tag `kg-ssot-v4.17.2`. As ferramentas das releases
anteriores à 4.18.0 imprimem em português. Numa release mais nova, a tag, o commit e a contagem de arquivos mudam:

```bash
git clone https://github.com/marciocar/kg-ssot ../kg-ssot
python3 -I -B ../kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.17.2 --dest vendor/kg-ssot
```

```text
vendor atualizado: vendor/kg-ssot ← kg-ssot-v4.17.2 (d5a6cab1cb09), 504 arquivos
```

O `update` grava também `vendor/kg-ssot/.gitattributes` com `* -text`. Um atributo aninhado vence o do repositório,
e assim a regra de fim de linha do adotante (`*.json text eol=lf`, `core.autocrlf`) não reescreve no índice os bytes
da release. A suíte tem fixtures com CRLF de propósito, que sem isso chegariam alteradas ao CI.

O `check` recalcula os sha256 e compara com o carimbo. Um arquivo editado, apagado ou sobrando (inclusive bytecode
num `__pycache__`) dá rc 1, e o `check` também confere o `.gitattributes` do vendor. Com `--index`, o `check` confere
os blobs do índice do git, que é o que o commit vai levar, e não a árvore de trabalho. Rode-o depois do
`git add vendor/kg-ssot`: ele pega, antes do commit, uma normalização que a árvore de trabalho esconde.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_vendor.py check --dest vendor/kg-ssot
```

```text
✓ vendor íntegro: vendor/kg-ssot = kg-ssot-v4.17.2 (d5a6cab1cb09), 504 arquivos
```

| Opção | Efeito |
|---|---|
| `--source REPO` | O repositório (caminho ou URL, como `https://github.com/marciocar/kg-ssot`) que tem a tag. Obrigatório quando você roda de dentro de um vendor |
| `--dest DIR` | Onde fica o vendor (default `vendor/kg-ssot`) |
| `--profile gate` | Traz só o mínimo para rodar o gate e o check (19 arquivos desde a 4.53.0, sem a suíte); `--profile full` volta à release inteira |
| `--force` | Substitui um vendor editado localmente |
| `--index` (no `check`) | Confere o índice do git em vez da árvore de trabalho |
| `--ref COMMIT` (no `update`) | A bancada antes da tag (4.24): traz um commit que ainda não é release, de um repositório a que você chega. O carimbo diz `unreleased` |
| `--allow-unreleased` (no `check` e no `kg_gate.py`) | Aceita um vendor de bancada. Sem ele, o check e o gate reprovam esse vendor (e o `kg_gate.py` nunca grava a base a partir de um) |

**Por que `-B`?** Os scripts do kit não gravam bytecode, mas uma ferramenta sua que **importa** um módulo do kit
grava o `.pyc` dentro do vendor, e o próximo `check` reprova. Rode tudo com `python3 -I -B`, ou com
`PYTHONDONTWRITEBYTECODE=1`.

## `kg_store.py`: o armazém que só grava o que passa

Se você grava grafo por programa (um servidor de escrita, um chat, um pipeline que gera o grafo de um caso), o
`kg_store.py` é uma biblioteca, com um CLI por cima, que só escreve depois do veredito PASS do contrato. Há três
armazéns com a mesma interface (`read`, `list`, `write`, `delete`, `history`). O formato vem do nome: `.kg.yaml` é
julgado no perfil YAML e `.kg.json` no perfil JSON do contrato
([capítulo 3](03-formato.md#o-mesmo-modelo-em-kgjson)):

- `DiskStore`: só a cabeça em disco, sem histórico;
- `GitStore`: um commit por gravação ou remoção. O git roda isolado na raiz do armazém e nunca sobe para um
  repositório de fora. O autor vem de quem grava (`author="Name <email>"`), e o committer é uma identidade fixa do
  serviço;
- `VersionedStore`: a cabeça em disco mais um registro de eventos e as versões no diretório oculto `.kg-store/`,
  sem git.

Pelo pacote PyPI, é `from kg_ssot import kg_store`. Para importar do vendor, ponha `vendor/kg-ssot/tools` no
`sys.path` e rode sem gravar bytecode, como no [capítulo 6](06-adocao-e-ci.md#num-app):

```python
import kg_store

store = kg_store.GitStore("areas/ana", init=True)
r = store.write("graphs/case.kg.yaml", text, message="first graph", author="Ana <ana@example.org>",
                expected_sha256=kg_store.NEW)
if not r["written"]:
    print(r["reason"], r["verdict"])   # "gate", "conflict", "missing", or "not_judged"
```

O gate julga mais que o candidato. A ponta externa de cada entrada de `external_edges` é conferida contra o corpus
do armazém (no `GitStore`, também os grafos rastreados em pasta com ponto, desde a 4.27.0), já com o candidato no lugar. Cada grafo que aponta para o nome gravado é julgado de novo, porque trocar ou
apagar um grafo pode deixar a aresta externa de outro sem ponta. O armazém só grava com PASS em todos.

Desde a 4.20.0, um objeto de armazém guarda, na memória, o veredito de cada grafo que já julgou, pela chave de tudo de
que o veredito depende: o texto e o formato dele, os dois schemas, o `limit`, a língua das mensagens, se há corpus e,
para cada ponta externa, se o id citado existe. Um grafo que aponta para o nome gravado e não mudou não é julgado de
novo enquanto as pontas dele seguem resolvidas, e um processo longo (o servidor MCP, um app que mantém o armazém
aberto) paga o custo uma vez. Gravar o mesmo texto de novo também não o rejulga pelo contrato; o gate externo
(`--gate-cmd`), se houver, roda em toda gravação. Um processo novo começa com o cache vazio, e a primeira gravação paga
o custo inteiro.

O corpus é o mesmo que o gate do repositório veria. No `GitStore`, isso quer dizer só o rastreado: um `.kg.yaml` que
está no disco sem commit não conta, nem na lista, nem no julgamento, nem na trava (para a trava, o nome está livre, e
a gravação substitui o arquivo). Desde a 4.27.0 (contrato v4.15), o julgamento do `GitStore` lê também os grafos
rastreados em pasta com ponto (`.github/`), como o gate: a ponta externa ali resolve, e uma mudança ali pode barrar
uma gravação que a deixe sem ponta. O armazém continua sem escrever ali, e o `list()`, o `read()` e as ferramentas
`kg_query` e `kg_terms` do servidor MCP veem só os nomes do próprio armazém. O `DiskStore` e o `VersionedStore`
julgam só os nomes do armazém (a pasta com ponto fora do git não é lida), e recusam uma raiz dentro de um repositório
git, onde o gate leria o rastreado e o armazém leria o disco. E a cabeça só fica trocada com o registro feito: se o commit
ou o evento falha, ela volta ao que era, e a exceção chega a quem chamou.

Para regenerar grafos que se citam, use `write_many` (desde a 4.14.0). Um a um, a troca do primeiro grafo deixaria a
aresta externa do segundo sem ponta, e o rejulgamento barraria. O conjunto inteiro, inclusive com remoções (texto
`None`), é julgado de uma vez, com todas as mudanças no lugar, e entra num registro só (um commit, ou um bloco de
eventos), ou nada entra:

```python
r = store.write_many([("case.kg.yaml", case), ("crossing.kg.json", crossing), ("old.kg.yaml", None)],
                     message="regenerate the case", expected={"case.kg.yaml": sha_read})
if not r["written"]:
    print(r["reason"], [x["reason"] for x in r["results"]])
```

Em `conflict` e `missing`, o nome que barrou o conjunto leva o motivo, e os outros voltam como `skipped`. Em `gate` e
`not_judged`, o julgamento é do conjunto inteiro, e todos os nomes voltam com esse motivo. O gate externo
(`--gate-cmd`), se houver, julga cada mudança isolada, como no `write`. Nomes do conjunto que só diferem pela caixa
são recusados, como no armazém.

O CLI tem um subcomando por operação, com a saída em JSON no stdout:

```text
kg_store.py --backend disk|git|versioned --root DIR [--init] [--gate-cmd CMD [--gate-timeout S]] list
kg_store.py ... read NAME [--ref REF]
kg_store.py ... write NAME [FILE|-] [--message M] [--author "Name <email>"] [--expected-sha256 S|new]
kg_store.py ... delete NAME [--message M] [--author A] [--expected-sha256 S]
kg_store.py ... write-many SET.json [--message M] [--author A]
kg_store.py ... history NAME
```

Pelo CLI, um grafo que passa e um que reprova:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_store.py --backend git --root areas/ana --init \
  write graphs/valid-minimal.kg.yaml vendor/kg-ssot/spec/conformance/fixtures/latest/form/minimal/valid-minimal.kg.yaml \
  --author "Ana <ana@example.org>" --message "first graph"
```

```text
{
 "written": true,
 "reason": null,
 "name": "graphs/valid-minimal.kg.yaml",
 "sha256": "b725f37669f2e5979ed8c02eaae3c59ba80a490177e2f28c0cb8a580cf51cfd7",
 "ref": "2c6e97cc668be073020246d673228ec11dddb9aa",
 "verdict": { … },
 "error": null,
 "unchanged": false
}
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_store.py --backend git --root areas/ana \
  write graphs/x.kg.yaml vendor/kg-ssot/spec/conformance/fixtures/latest/form/minimal/bad-node-missing-label.kg.yaml
```

```text
{
 "written": false,
 "reason": "gate",
 "name": "graphs/x.kg.yaml",
 ...
 "verdict": { "results": [ { "source": "graphs/x.kg.yaml", "verdict": "FAIL",
              "summary": { "MUST": { "form.required.node.label": 1 }, "SHOULD": {} }, ... } ] }
}
```

(O `verdict` está abreviado aqui; ele é o documento `kg-ssot.verdict/1` inteiro.)

- **`reason`:** é `null` quando gravou. `"gate"` quer dizer que o contrato reprovou o grafo, e o `verdict` diz onde.
  `"conflict"` quer dizer que o `expected_sha256` não bate com a cabeça. `"missing"` aparece quando você remove o que
  não existe. `"not_judged"` aparece quando o julgamento falhou ou saiu fora de `spec/verdict.schema.json`: nunca
  vira PASS nem `"gate"`, para quem chama distinguir "reprovou" de "não deu para julgar". Com um gate externo,
  `"gate"` com `error: "reprovado pelo gate externo"` quer dizer que o contrato aprovou e o gate de fora reprovou o
  grafo; o `verdict` é o do gate externo.
- **A trava otimista:** `expected_sha256` é o sha256 da cabeça que quem grava leu, ou `NEW` (no CLI, `new`) para
  exigir que o nome ainda não exista. Gravar o mesmo texto da cabeça devolve `written` com `unchanged` e sem commit.
- **O caminho:** o nome é relativo, termina em `.kg.yaml` ou `.kg.json` e não tem `..` nem segmento oculto. Para o
  armazém ser copiável entre sistemas, ele recusa criar um nome com segmento reservado do Windows (`CON`, `NUL`,
  `COM1`...) ou que termina em ponto (o que já existe segue funcionando), e nenhuma operação aceita um nome que só
  difere pela caixa de um que já está no armazém. A raiz, as pastas e o arquivo não podem ser link:
  - **no macOS e no Linux (POSIX),** tudo se abre por `dir_fd` com `O_NOFOLLOW`, e trocar uma pasta no meio da
    operação não desvia nada;
  - **no Windows,** que não tem `dir_fd`, cada passo do caminho é conferido por `lstat` (link simbólico, junção e
    ponto de montagem são recusados; o reparse point que não redireciona o nome, como o arquivo do OneDrive sob
    demanda, passa), o arquivo aberto tem de ser o mesmo que o `lstat` viu, e o caminho é conferido de novo depois da
    leitura e, na gravação, antes da troca final. É mais fraco: quem pode escrever dentro da raiz consegue trocar uma
    pasta entre a conferência e o uso. Num sistema de arquivos sem id de arquivo (o FAT de um pendrive), a comparação
    do arquivo aberto não prova nada, e só a recusa de link sobra. Num armazém de uma pessoa só, na pasta dela, isso
    não muda nada; para um armazém compartilhado, prefira POSIX.
- **O histórico:** `history(name)` lista as operações, da mais nova para a mais antiga, com `ref`, `op` (`write` ou
  `delete`), autor, data e mensagem. `read(name, ref=...)` lê uma versão anterior: o sha do commit no git, o `seq` do
  evento no versionado.
- **O git isolado:** o `GitStore` não lê a config do sistema nem a do usuário (sem hooks, sem gpg, sem `autocrlf`, sem
  arquivo de exclusão), então o que ele guarda é byte a byte o texto aprovado, com o sha256 do resultado.
- **O gate externo (`--gate-cmd`):** é o gancho por onde um adotante liga um segundo gate, o dele, sem o produto
  depender desse gate. O comando roda depois de o contrato aprovar, em cada gravação e cada remoção, e o armazém só
  grava com PASS dos dois. Um grafo que o contrato reprova nunca chega ao comando. O gate que o `kg_mcp.py` roda
  recebe `KG_SSOT_LANG=en`, porque o veredito dele vai ao modelo; pelo `kg_store.py`, ele herda a sua língua.
  - **A entrada:** o texto candidato vai pelo stdin em UTF-8 (vazio na remoção); leia-o como bytes e decodifique, para
    não depender da página de código do sistema. O nome e a operação vão pelo ambiente, como `KG_GATE_NAME` e
    `KG_GATE_OP` (`write` ou `delete`). O comando herda o resto do ambiente do processo, menos a variável do segredo do
    `kg_mcp` (`--secret-env`).
  - **A saída:** um documento `kg-ssot.verdict/1` válido por `spec/verdict.schema.json`, com ao menos um resultado, rc
    0 quando tudo passa e rc 1 quando algo reprova, e no máximo 16 MiB (o teto vale enquanto ele roda). O stderr do
    gate é descartado: para diagnosticar, rode o comando à mão com o mesmo stdin e o mesmo ambiente. O código de uma
    ocorrência tem de começar por uma camada do contrato (`parse.`, `form.`, `integrity.` ou `yaml.`); um gate de fora
    usa, por exemplo, `integrity.external.<nome>`.
  - **Fail-closed:** comando que não roda, que passa de `--gate-timeout` (padrão 60 s, no máximo 86.400), que sai sem
    JSON, com saída grande demais, com JSON fora do schema ou sem resultado, com rc fora de 0 e 1 ou com rc que não
    bate com o veredito dá `"not_judged"`, nunca PASS, e nada é gravado. No tempo esgotado, numa interrupção (Ctrl+C),
    num SIGTERM ao processo ou com a saída grande demais, morrem o comando e os processos que ele abriu. No Windows,
    matar o processo à força (o "Finalizar tarefa") não deixa tratador nenhum agir, e o gate que estiver rodando pode
    ficar. No macOS e no Linux, um processo que o gate deixa rodando depois de terminar bem também é morto (o grupo de
    processos dele); no Windows, não, então o gate de um adotante não deve deixar nada para trás. `--gate-cmd ""` dá
    rc 2, para uma variável vazia nunca subir um servidor sem o gate dele; `--gate-timeout` sem `--gate-cmd` e, no
    `kg_mcp.py`, `--gate-cmd` com `--read-only` (o gate nunca rodaria) também dão rc 2.
  - **A trava:** o gate roda sob a trava da gravação. Um gate lento segura as outras gravações do mesmo armazém até o
    `--gate-timeout`; no stdio, segura o servidor.
  - **O mesmo texto:** gravar de novo o texto da última versão também passa pelo gate. Se ele reprovar agora, a
    resposta é `"gate"`, mesmo sem nada a mudar.
  - **Sem shell:** o comando é uma lista de argumentos, nunca uma linha de shell. No macOS e no Linux, a linha segue
    as regras do `shlex` (a barra invertida escapa; ponha o caminho entre aspas). No Windows, as aspas duplas agrupam
    e a barra invertida fica como está, como no comando `"C:\Program Files\Python\python.exe" C:\gates\x.py`. As
    aspas valem em volta do argumento inteiro: `--opt="a b"` vira dois argumentos, e aspas simples não agrupam. O
    texto do grafo só chega pelo stdin, então `$(...)` ou `;` nele não executam nada.
  - **Pela biblioteca:** `open_store(..., gate=CommandGate(argv, timeout))`, ou qualquer chamável
    `(name, text, op) -> (verdict, error)`. Um chamável que levanta exceção também dá `"not_judged"`.

  Um gate de exemplo, só com a biblioteca padrão, que reprova todo texto com a palavra FORBIDDEN:

  ```python
  import json, os, sys
  bad = "FORBIDDEN" in sys.stdin.buffer.read().decode("utf-8")
  occ = [{"level": "MUST", "code": "integrity.external.forbidden-word", "place": "arquivo", "path": "",
          "line": None, "message": "the text has a forbidden word"}] if bad else []
  print(json.dumps({"schema_version": "kg-ssot.verdict/1",
                    "contract": {"must": None, "should": None, "release": None, "sha256": {"must": None, "should": None}},
                    "results": [{"source": os.environ["KG_GATE_NAME"], "verdict": "FAIL" if bad else "PASS",
                                 "summary": {"MUST": {occ[0]["code"]: 1} if bad else {}, "SHOULD": {}},
                                 "occurrences": occ, "total": len(occ), "truncated": False,
                                 "external_checked": False}]}))
  sys.exit(1 if bad else 0)
  ```

  ```bash
  python3 -I tools/kg_store.py --backend versioned --root areas/ana --init \
    --gate-cmd "python3 -I gates/forbidden.py" write graphs/a.kg.yaml graph.kg.yaml
  ```
- **O que fica com o adotante, de propósito:** autenticação, identidade, área por usuário (uma raiz por usuário),
  tamanho máximo, número de grafos, timeout e a trava entre processos onde não há `flock` nem `msvcrt`.
- **O rc do CLI:** 0 gravou ou leu, 1 recusado (`gate`, `conflict`, `missing`, nome inexistente) e 2 entrada
  quebrada ou `not_judged`.

## `kg_change.py`: o plano de mudança por id

Desde a 4.78.0. O `kg_change.py` aplica um plano JSON de operações por id de nó (`set`, `append`, `add-node`,
`add-edge`, `invalidate`) a arquivos `.kg.yaml`: o `check` mostra o diff e o veredito MUST sem gravar, o `apply` grava
todos os arquivos ou nenhum depois da mesma conferência e guarda um recibo, e o `revert` devolve os arquivos aos bytes
de antes, com o mesmo sha256. A receita, as operações e os limites estão no
[capítulo 8](08-receitas.md#mudar-um-grafo-por-id-com-um-plano).

```text
kg_change.py check PLAN.json --root DIR [--out CHECK.json]
kg_change.py apply PLAN.json --root DIR [--expect CHECK.json] [--receipt PATH.json]
kg_change.py revert RECEIPT.json --root DIR
```

Ele viaja na release completa, não no perfil `gate` nem no pacote PyPI.

## `kg_index.py`: o índice SQLite derivado

Desde a 4.80.0. O `kg_index.py` constrói um índice SQLite derivado e só de leitura de um corpus de grafos, o retrato
(`kg-ssot.index.snapshot/1`, em `spec/index-snapshot.schema.json`). O git segue como a fonte: o retrato se reconstrói a
partir dele e nunca grava de volta. O corpus é lido pelo `kg_query.py`, com as mesmas regras de arquivo do `--root`.

- O `build` grava o retrato da árvore de trabalho (`--root`) ou dos objetos de um commit (`--repo` e `--commit`): os
  nós, as arestas internas e externas, os grafos, um índice de texto (FTS5) sobre label e narrative, e o meta. Dois
  builds do mesmo commit, com o mesmo Python e o mesmo SQLite, dão o mesmo sha256.
- O `export` imprime a exportação canônica, uma linha JSON por linha de tabela; o sha256 dela (`--sha256`) é o mesmo
  entre plataformas e versões do SQLite.
- O `delta` grava as operações de linha (`kg-ssot.index.delta/1`, em `spec/index-delta.schema.json`) de um retrato a
  outro, e o `apply` confere que o retrato é a origem do delta, aplica numa cópia, confere a cópia contra o destino
  prometido e só então troca o `--out`.
- O `recipe` responde uma receita do `kg_query.py` (`spec/kg-query-recipes.json`) sobre o retrato, com o mesmo
  conjunto, os mesmos grupos, campos e total do `kg_query --format json`, inteiros e sem página; a opção que o índice
  ainda não responde sai com rc 2 e manda rodar o `kg_query`.

```text
kg_index.py build (--root DIR | --repo DIR --commit REV) --out FILE
kg_index.py export FILE [--sha256]
kg_index.py delta SOURCE TARGET --out DELTA
kg_index.py apply SNAPSHOT DELTA --out NEW
kg_index.py recipe SNAPSHOT NAME [PARAM=VALUE ...] [--format json|brief]
```

O rc é `0` quando deu certo e `2` na entrada quebrada (um SQLite sem FTS5 ou sem as funções JSON, um commit que não se
lê, dois ids que o índice gravaria como a mesma chave, um arquivo que não é retrato, um delta fora de forma ou de
outra origem). O `kg_query.py` e o servidor MCP não leem o retrato, e a ferramenta nunca grava no corpus. O macOS não é
testado. Ela viaja na release completa, não no perfil `gate` nem no pacote PyPI.

## `kg_texts.py`: o índice por palavra dos textos privados

Desde a 4.83.0, o `kg_texts.py` acha a linha de um texto privado, como uma conversa, pelas palavras dela. O
texto fica fora do git, e o grafo guarda só um nó que o cita: `provenance.source` (um caminho que começa por um prefixo
à sua escolha), `provenance.sha256` (o arquivo inteiro), `provenance.locality: privado`, `provenance.scheme: text` e
`provenance.locator`: `line=0,` para o arquivo inteiro, ou `line=0,10` para um trecho (conta a partir de 0, e o fim não
entra).

- O `build` lê os grafos como o `kg_query.py --root`, confere o `sha256` de cada texto citado e grava um arquivo SQLite,
  com uma entrada por linha do texto. O `--texts PREFIXO=PASTA` diz onde os textos estão nesta máquina; repita-o para
  cada prefixo.
- O `search` devolve as linhas que têm todas as palavras pedidas, com a data, o número da linha (a partir de 1), um
  trecho e os nós que a citam. A linha citada por vários nós sai uma vez, com o nó do trecho mais curto na frente.
  Antes, confere todos os textos de novo: o que mudou ou sumiu desde o build fica de fora e é avisado.
- O `verify` compara o índice com os grafos e os textos de agora: o que falta, mudou, sobrou ou ainda não entrou. Ele
  também lista os arquivos da pasta que nenhum nó cita, o que não é problema.

Quando você apaga um texto de propósito, por exemplo porque o prazo de guarda venceu, mantenha o nó, mude para
`status: unverifiable` e tire o `sha256` dele: a falta do texto passa a contar em `expired` e não é problema. Se você
editar um texto, atualize o `sha256` em todos os nós que o citam.

A data é a que abre a linha (`2026-12-23` ou `[2026-12-23`), ou a da linha de cima, ou o `valid_from` do nó.

A busca ignora acento e maiúscula, e junta plural e verbo do português cortando o fim da palavra: `comprar` acha
`comprei`. A frase entre aspas tem de aparecer igual, fora acento, maiúscula e pontuação; no terminal, ponha também
aspas simples em volta: `'"reunião das oito"'`. Em 300 mensagens inventadas e 80 buscas, escritas depois
de as regras serem congeladas, 79 saíram como se esperava, 59 de 60 em plural e verbo. O corte é aproximado: pode juntar
palavras diferentes (`país` e `pai`, `casa` e `casar`), perde alguns plurais (`pé` e `pés`, `perfil` e `perfis`) e não
conhece sinônimo. A frase entre aspas só casa dentro de uma linha. Não há regra para outras línguas.

**O índice contém o texto privado.** Ele nasce legível só pelo dono (`0600`). O `build` recusa gravá-lo dentro de um
repositório git, ou numa pasta cujo sistema de arquivos o deixaria mais aberto que os textos. No Windows a permissão é a
da pasta, e não é conferida. Quando você apaga um texto, o `search` deixa de mostrá-lo na hora, mas ele só sai do
arquivo do índice no `build` seguinte: rode o `build` depois de todo apagamento. Se o `build` falhar,
ou se você apagou a pasta inteira, apague você mesmo o arquivo do índice. O `build` grava um arquivo novo no lugar do
antigo e não sobrescreve os blocos antigos do disco. O `verify` acha o índice estragado na maioria dos casos, não em
todos: na dúvida, rode o `build` de novo.

```text
kg_texts.py build --root DIR --texts PREFIXO=PASTA [--texts ...] --out ARQUIVO [--json]
kg_texts.py search INDICE PALAVRA... [--limit N] [--json]
kg_texts.py verify INDICE [--root DIR] [--texts PREFIXO=PASTA ...] [--json]
```

O `build` e o `verify` saem com `0` sem problema e com `1` quando há algum; o `build` grava o índice mesmo assim, sem os
textos com problema. O `search` sai com `0` quando acha e `1` quando não acha. A entrada quebrada é `2`. O grafo que o git
não rastreia e o prefixo que nenhum nó usa são só avisos, que o `search` repete. O `kg_query.py` e o servidor MCP não
leem este índice. O `kg_trace.py check --strict-sources` e o `kg_gate.py --sources` só olham dentro do repositório, e por
isso dão estes textos como ausentes; aqui, use o `verify`. O macOS não é testado. A ferramenta viaja na release
completa, não no perfil `gate` nem no pacote PyPI.

## `kg_ask.py`: uma resposta curta sobre os grafos

Desde a 4.81.0. O `kg_ask.py` transforma uma pergunta em linguagem natural numa resposta curta sobre os grafos,
citando o nó de onde ela saiu. Ele lê o corpus pelo `kg_query.py`, com as mesmas regras de arquivo do `--root`; o
`--with PREFIXO=PASTA` soma todos os grafos de outra pasta, mostrados como `PREFIXO:<caminho>`. A pergunta é dobrada
(minúsculas, sem acento), cortada em palavras e limpa das palavras vazias do português e do inglês; os nós são
pontuados por BM25F sobre o label, o id e a narrative. A resposta é o label, o selo do maestro quando o nó traz um, a
data, o id e o grafo, com até `--limit` alternativas. Abaixo de um piso de confiança a ferramenta se abstém: a
resposta fica vazia, nunca inventada.

```text
kg_ask.py [--root .] [--with PREFIXO=PASTA ...] [--limit N] [--format human|json] [--no-cache]
          [--rerank-socket CAMINHO] [--rare-terms K] [--vectors] [--local-rerank] -- "<pergunta>"
kg_ask.py [--root .] [--with PREFIXO=PASTA ...] --index-vectors
kg_ask.py --fetch-cross-encoder
```

Ponha a pergunta depois de `--`, para que a mensagem que começa com hífen não vire opção. O código de saída é `0`
quando respondeu, `1` quando a pergunta não tem termo, nenhum nó casa ou o melhor fica abaixo do piso, e `2` no uso
errado, no `--fetch-cross-encoder` que falhou ou quando nenhum nó pôde ser lido (com `--format json`, também `{"error": "..."}` no stdout). Um cache do índice por arquivo fica em
`$XDG_CACHE_HOME/kg-ssot/ask/` (padrão: `.cache` na pasta pessoal; ou `$KG_ASK_CACHE_DIR`), e o `--no-cache` o desliga; a resposta é
a mesma com ou sem ele.

O grafo que não abre ou não parseia, e a pasta sem permissão de leitura, não impedem a resposta: o JSON os lista em
`unreadable` (`[{"graph", "code"}]`, só quando há algum; a pasta termina em `/`), o formato human ganha uma linha, e a
mensagem da pergunta sem resposta diz quantos são. Quando nenhum nó pôde ser lido por isso, o código de saída é `2`: a
falta de permissão não passa por falta de resposta. Num repositório git só se conhecem os grafos rastreados, então o que
o git não rastreia não é listado. A pergunta sem termo de busca não lê grafo nenhum e não avisa. No Windows isso cobre o que o sistema recusa abrir.

A palavra da pergunta que nenhum nó tem no label, no id ou na narrative baixa a confiança, mesmo quando o nó devolvido é o
certo: ela pesa no maior escore possível e nunca casa. Esses são os únicos campos em que ela busca, então a palavra
ainda pode existir em outro campo. O JSON lista essas palavras em `unmatched_terms`, na forma normalizada de `terms` e só
quando há alguma, com ou sem resposta; o formato human ganha a linha `not found in any node's label, id or narrative:`.
Com o `--rare-terms`, só entram as palavras que pontuam. A confiança e o código de saída não mudam, porque essa palavra
também é sinal de que os grafos não têm a resposta.

Três opções de busca, todas desligadas por padrão. O `--vectors` e o `--local-rerank` mudam qual nó responde, mas não o
código de saída: o piso é julgado no primeiro nó da lista léxica. O `--rare-terms` muda a própria lista léxica e, com
ela, a escala da confiança e o código de saída da pergunta com mais de K termos.

- `--rare-terms K` (ou `KG_ASK_RARE_TERMS=K`) pontua só os K termos de maior idf da pergunta.
- `--vectors` (ou `KG_ASK_VECTORS=1`) funde a lista léxica por fusão recíproca de posições (RRF, k = 60) com os
  vizinhos do embedder do extra `vector` (o modelo do `kg_vector.py`). Os vetores ficam no cache do ask, um arquivo
  por grafo; o `--index-vectors` embute todos os nós antes da primeira pergunta.
- `--local-rerank` (ou `KG_ASK_LOCAL_RERANK=1`) reordena as 20 primeiras com um cross-encoder local fixado
  (`cross-encoder/mmarco-mMiniLMv2-L12-H384-v1`, ONNX qint8). Uma pergunta nunca o baixa: o
  `kg_ask.py --fetch-cross-encoder` traz os dois arquivos fixados para `$KG_SSOT_MODEL_DIR` (padrão:
  `.cache/kg-ssot/models` na pasta pessoal), conferindo o sha256 de cada um.

Sem o extra, sem o modelo ou com qualquer falha, a opção cai no passo anterior, com uma linha no stderr; o JSON ganha
`retrieval`, `gate_confidence` e um status por opção. O `--rerank-socket CAMINHO` manda as candidatas a um serviço
local de reordenação num socket Unix, com teto de 3 s e a mesma queda; ele não combina com as outras duas. As opções
ainda não foram medidas contra o critério registrado para elas, e por isso ficam desligadas por padrão. Nas perguntas de ajuste, numa máquina Linux compartilhada e nas perguntas que ele
respondeu, um processo novo por pergunta teve p95 de 6,03 s com o `--vectors` e de 9,09 s com o `--local-rerank`
junto, que também ocupa de 1,3 a 1,5 GB de memória; o cross-encoder fixado é o feito para AVX-512 VNNI. A resposta e as
mensagens próprias da ferramenta saem só em inglês (a mensagem do `kg_query.py` ou do `kg_vector.py` segue a
língua do ambiente, o `KG_SSOT_LANG` ou o locale), e o macOS não é testado. A ferramenta viaja na release completa, não no perfil `gate` nem no pacote
PyPI.

## `kg_mcp.py`: o servidor MCP de referência

Para dar a um modelo o contrato e o armazém sem escrever um servidor, o `kg_mcp.py` fala o
[Model Context Protocol](https://modelcontextprotocol.io) por stdio (uma mensagem JSON-RPC por linha) ou por HTTP
(`POST /mcp`, resposta JSON, sem stream). Ele usa só a biblioteca padrão, o leitor e o armazém, e é um adaptador: o
produto não depende dele, e ele não depende de nenhum cliente específico.

| Ferramenta | O que faz |
|---|---|
| `kg_validate` | Julga um texto `.kg.yaml` sem gravar e devolve o `kg-ssot.verdict/1` (com o armazém como corpus, se há armazém) |
| `kg_write` | Grava pelo armazém, só com PASS; devolve o resultado do `kg_store` com o veredito |
| `kg_delete` | Remove pelo armazém, se nenhum grafo que aponta para o nome reprovar sem ele |
| `kg_get` | Lê um grafo, ou uma versão anterior com `ref` |
| `kg_list` | Lista os grafos do armazém |
| `kg_history` | As operações de um grafo, da mais nova para a mais antiga |
| `kg_query` | A consulta e a projeção do `kg_query.py` sobre o armazém: filtros, a fila dos abertos, a vizinhança e `fields`, paginada por cursor; desde a 4.43.0, também `due`, `as_of`, `has`, `missing` e `chain` |
| `kg_terms` | Desde a 4.19.0: resolve um termo de domínio pelo nome preferido ou por um sinônimo (o perfil `x_term`), com a fonte, a versão e a data de conferência de cada sinônimo e o termo que substitui um termo substituído; desde o contrato v4.27, `when` (`{campo: valor}`) é o contexto em que um sinônimo condicional casa; sem `text`, lista os termos |
| `kg_schema_help` | O contrato vigente, para um modelo: os schemas MUST e SHOULD inteiros, um exemplo mínimo que passa, as regras de integridade e a correção dos códigos mais comuns. Desde a 4.69, com `node_type` (um dos 11 tipos com exemplo em `spec/examples/`, anunciados como enum no `inputSchema`), só aquele tipo: `{node_type, example, required, required_when, hints}`, com o texto do exemplo, os campos que o nó dele exige no MUST (e o `provenance` condicional, com o próprio `if` do schema) e os consertos que valem para ele. Sem o argumento, a resposta é byte a byte a de antes; o tipo fora do enum é erro da ferramenta |

Desde a 4.17.2, cada ferramenta anuncia no `tools/list` as anotações do MCP: as de leitura (`kg_validate`, `kg_get`,
`kg_list`, `kg_query`, `kg_terms`, `kg_history`, `kg_schema_help`) com `readOnlyHint` e `idempotentHint`, e o `kg_write` e o
`kg_delete` com `destructiveHint`; todas com `openWorldHint: false`, porque o armazém é local. São dicas para o cliente
pedir ou dispensar a confirmação; o gate do armazém segue decidindo o que é gravado.

Sem `--root`, só `kg_validate` e `kg_schema_help` aparecem. Com `--read-only`, `kg_write` e `kg_delete` somem da
lista, e o armazém abre só de leitura: nada é criado, alterado ou apagado sob a raiz nem no `.git` dela (nem a trava
`.kg-store.lock`, nem a linha dela no `.git/info/exclude`), e o `--init` fica sem efeito.

O servidor deixa de fora os mesmos caminhos que o `kg_query.py --root`: por padrão, `vendor/*`, `fixtures/*`,
`*/fixtures/*`, `docs/materials/*` e toda pasta com o carimbo do vendor (`.kg-ssot-version`). O `--exclude GLOB`
(repetível) soma padrões, casados por fnmatch sobre o nome no armazém (`*` atravessa `/`), e o
`--no-default-excludes` tira os padrões e a regra do carimbo. O grafo excluído é invisível para `kg_list`, `kg_get`,
`kg_query`, `kg_terms` e `kg_history` (`kg_get` e `kg_history` respondem "não encontrado", dizendo que o caminho está
excluído), e `kg_write` e `kg_delete` nele são recusados: o servidor não grava onde não lê. O `kg_validate` e o
julgamento de cada gravação seguem com o armazém inteiro como corpus. No perfil "atrás de proxy", o filtro vale dentro
de cada área. Até a 4.78.0 o servidor listava tudo: se você guarda grafos seus sob `vendor/` ou `fixtures/`, passe
`--no-default-excludes`.

Com `--store-optional`, uma raiz que não abre (um arquivo no lugar da pasta, uma pasta sem permissão) não derruba o
servidor. Ele sobe só com `kg_validate` e `kg_schema_help` e diz o motivo ao modelo, nas instruções, na descrição das
duas ferramentas e num campo `store` do `kg_schema_help`. Assim o modelo conta ao usuário por que não há `kg_write`, em
vez de supor um modo só leitura. Sem a opção, a raiz que não abre é rc 2, com a mensagem no stderr.

Uma configuração de cliente por stdio, com um armazém versionado fora do repositório:

```json
{
  "mcpServers": {
    "kg-ssot": {
      "command": "python3",
      "args": ["-I", "-B", "vendor/kg-ssot/tools/kg_mcp.py",
               "--root", "/path/to/store", "--backend", "versioned", "--init",
               "--author", "Assistant <assistant@example.org>"]
    }
  }
}
```

| Opção | Efeito |
|---|---|
| `--root DIR` | O armazém. Sem ele, só `kg_validate` e `kg_schema_help` |
| `--backend disk\|git\|versioned` | O tipo de armazém (default `disk`) |
| `--init` | Cria a raiz se não existir |
| `--author "Name <email>"` | Quem assina as gravações |
| `--read-only` | Tira `kg_write` e `kg_delete`; o armazém abre só de leitura e nada sob a raiz nem no `.git` dela é gravado |
| `--exclude GLOB` · `--no-default-excludes` | Caminhos fora de toda ferramenta de leitura, somados aos padrões do `kg_query.py` (`vendor/*`, `fixtures/*`, `*/fixtures/*`, `docs/materials/*`, o carimbo do vendor); gravar ali é recusado. O `--no-default-excludes` tira os padrões |
| `--http PORT` · `--host H` · `--allow-remote` | HTTP no lugar do stdio; fora do loopback, só com `--allow-remote`, que exige `--secret-env` ou `--secret-file` |
| `--secret-env VAR` · `--secret-header H` | O segredo compartilhado, lido da variável `VAR`, que cada requisição HTTP traz no header `H` (padrão `X-Api-Key`), comparado por hmac |
| `--secret-file @ARQ` | No lugar de `--secret-env` (as duas se excluem): o segredo compartilhado lido de um arquivo, numa linha, e relido quando o arquivo muda; o valor nunca aparece na saída nem nos erros (veja *O segredo de arquivo* abaixo) |
| `--identity-header H` | O perfil "atrás de proxy": a identidade de cada requisição vem do header `H` (um e-mail), com área e autor próprios; exige `--secret-env` ou `--secret-file` |
| `--area-policy ARQUIVO` | Arquivo JSON, fora de `--root`, com as áreas compartilhadas que cada identidade lê; exige `--identity-header` |
| `--area-policy-digest sha256:HEX\|@ARQ` | Só com `--area-policy`: o digest que a política tem de ter (`kg_policy.py digest ARQ`), lido uma vez na partida; com outro digest o servidor não sobe (rc 2), e a política trocada por outro digest com ele de pé fecha a leitura (quando a troca muda o carimbo do arquivo: veja o filtro por área) |
| `--serve-ref REF` | Só com `--backend git` e `--read-only`: serve exatamente a árvore de uma ref do clone, `refs/heads/NOME` (ou `NOME`), `refs/tags/NOME` ou um padrão como `refs/tags/hub-v*`, nunca a árvore de trabalho (veja *A ref servida* abaixo) |
| `--verify-signers @ARQ` | Só com `--serve-ref`, e obrigatório para tag: o arquivo `allowed_signers` do git; a tag, ou o commit da ponta da branch, tem de ter assinatura SSH válida, na partida e a cada troca da ref |
| `--serve-state DIR` | Só com um padrão de tag do `--serve-ref`, e obrigatório com ele: um diretório fora do clone e fora de `--root` que guarda a maior versão já servida (o piso de versão); uma versão menor nunca é servida, também depois de reiniciar |
| `--max-bytes N` | O tamanho máximo de um grafo (default 2.000.000) |
| `--max-graphs N` | Grafos por armazém, ou por área no perfil; além disso, um nome novo é recusado. A conta inclui os grafos que o filtro de caminhos deixa de fora |
| `--max-concurrent N` | Requisições HTTP ao mesmo tempo; além disso, 503 |
| `--store-optional` | Uma raiz que não abre não derruba o servidor: ele sobe sem armazém e diz o motivo ao modelo |
| `--gate-cmd CMD` · `--gate-timeout S` | Um gate externo depois do contrato, em toda gravação e remoção, também por área no perfil (veja o `kg_store.py`) |

Uma gravação recusada, como o modelo a recebe (o `structuredContent`, abreviado):

```text
{
 "written": false,
 "reason": "gate",
 "name": "graphs/x.kg.yaml",
 "verdict": { "results": [ { "verdict": "FAIL",
   "occurrences": [ { "code": "form.required.node.label", "place": "nó Q_A", "path": "nodes[0]", "line": 5,
                      "message": "Falta o campo obrigatório «label» no nó.",
                      "hint": "Acrescente label: a afirmação curta do nó, até 280 caracteres." } ] } ] },
 ...
}
```

A resposta de `tools/call` traz o mesmo objeto em `structuredContent` e, como texto JSON, em `content`. Uma gravação
recusada ou um nome inexistente vem com `isError: true`, para o modelo corrigir e tentar de novo.

- **Quem assina:** o autor das gravações é o `--author` do servidor ou, no perfil "atrás de proxy", a identidade
  autenticada da requisição. Nunca é um argumento da ferramenta: o modelo não escolhe quem assina.
- **Os limites:** `--max-bytes` (padrão 2.000.000) limita o texto de um grafo. Os argumentos são conferidos contra o
  `inputSchema` que o `tools/list` anuncia: tipo errado, campo obrigatório ausente e campo desconhecido voltam como
  `isError`. Uma falha interna vira o erro JSON-RPC -32603, e o processo segue atendendo.
- **O leitor por trás:** um documento que abre mais de 1.000 coleções de uma vez (em flow, em bloco ou por
  indentação), ou cujos aliases expandem para mais que o dobro do tamanho do texto, reprova com `parse.yaml-error`
  antes de ser construído. Sem esse teto, uma mensagem de 60 KB derrubava o processo. Colchete dentro de texto não
  conta.
- **O protocolo:** uma mensagem por vez; lote JSON-RPC é recusado (saiu do MCP em 2025-06-18), e o id tem de ser
  texto ou inteiro. O stdio lê e escreve UTF-8 como bytes, independente do locale, e a resposta sai em JSON ASCII.
- **O HTTP:** escuta em `127.0.0.1` por padrão. Recusa `Origin` cujo host não seja de loopback (contra DNS
  rebinding), `MCP-Protocol-Version` desconhecida (400) e corpo sem `Content-Length`. Não há TLS: o servidor só sai
  do loopback com `--allow-remote`, que exige `--secret-env`, para rodar numa rede privada atrás de um proxy com TLS.
- **O perfil "atrás de proxy" (`--identity-header`):** é o modo para um cliente com muitos usuários, como o
  LibreChat, que manda o usuário logado num header.
  - **Recusa por padrão:** toda requisição traz a identidade (um e-mail) e o segredo compartilhado. Sem identidade,
    com identidade vazia (o LibreChat troca um placeholder ausente por texto vazio) ou malformada, ou com o segredo
    errado, a resposta é 401, antes de qualquer ferramenta rodar.
  - **Área e autor:** cada identidade grava na própria área sob `--root`, num diretório `u-<nome>-<hash>`, e não
    enxerga a dos outros. As gravações dela são assinadas na forma `parte-local <e-mail>`. O e-mail não distingue
    caixa: `Ana@X.org` e `ana@x.org` são a mesma identidade.
  - **Por requisição:** identidade, área e autor viajam num contexto de cada requisição, e nunca num atributo do
    servidor, que é um só entre as threads. Guardá-los no servidor deixaria uma requisição concorrente gravar na área
    de outra, a classe do CVE-2026-25536 do SDK TypeScript. Um teste determinístico confere que nenhuma requisição
    deixa ou troca estado no servidor, e outro teste, com duas identidades em paralelo, exercita o isolamento de
    ponta a ponta. Um header de identidade ou de segredo repetido é recusado, para um proxy que acrescente o header em
    vez de substituí-lo não deixar o cliente escolher a identidade.
  - **O modelo de confiança:** quem tem o segredo afirma qualquer identidade. O segredo autentica o proxy (o
    LibreChat), e é o proxy que autentica o usuário. Por isso o segredo nunca vai a um cliente final, e o servidor
    fica numa rede que só o proxy alcança.
  - **Os limites:** `--max-graphs` vale por área e é contado sob a trava da gravação, então gravações paralelas não
    passam juntas dele. `initialize`, `ping` e as notificações não abrem nem criam área, e com `--read-only` a área
    que ainda não existe não é criada. O número de áreas não tem limite: quem tem o segredo cria uma por identidade
    nova (o modelo de confiança acima), e o servidor guarda as áreas abertas em memória enquanto roda.
  - **A raiz das áreas:** é conferida ao subir. Valor vazio, raiz inexistente sem `--init`, arquivo ou link dá rc 2,
    a menos que você passe `--store-optional`, como na raiz fora do perfil.
  - **O envelope `untrusted_data`:** `kg_get`, `kg_list`, `kg_history`, `kg_query` e `kg_terms` devolvem `{"untrusted_data": ...,
    "notice": ...}`, para o modelo tratar o texto gravado por outros como dado, nunca como instrução.
  - **O que o perfil não é:** é "atrás de proxy", numa rede privada. Não é o perfil OAuth da especificação MCP, que
    espera até haver uma matriz medida de clientes.
- **O filtro por área (4.48.0, `--area-policy`):** leitura de áreas compartilhadas, sobre o perfil "atrás de proxy". Sem a
  opção, nada muda.
  - **O arquivo de política:** JSON, fora de `--root`, escrito só pelo operador:
    `{"schema_version": 1, "canonical": "c-empresa", "groups": {"g-financeiro": ["ana@x.org"]}}`. A área canônica se chama
    `c-<nome>` e os grupos `g-<nome>`, cada um numa pasta sob `--root`. Todos leem a canônica, e o grupo é lido por seus
    membros. O arquivo é relido quando muda, e a remoção de alguém vale na requisição seguinte. Depois de subir, um
    arquivo que some ou quebra fecha a leitura: cada identidade fica só com a própria área, até ele voltar a valer.
  - **A política fixada:** com `--area-policy-digest` (o valor do `kg_policy.py digest`, ou `@ARQ`), a política tem
    de ter esse digest. Com outro, o servidor não sobe (rc 2, `--area-policy não carregou`), e o arquivo trocado por
    outro digest com ele de pé conta como política inválida e fecha a leitura, com
    `the policy has the digest ..., not the pinned ...` no stderr; a mesma política com outra formatação segue
    servindo. O stderr é do operador, que tem a política e o pin, então ele nomeia os dois digests; nenhum cliente o
    vê. O servidor só relê o arquivo quando o carimbo dele (hora de modificação, tamanho, inode) muda: uma troca que
    guarda os três, como um `cp -p` sobre um arquivo do mesmo tamanho ou um `touch -r`, não é relida até a próxima
    mudança ou um reinício. O pin é lido uma vez, na partida: para trocar a política, troque o arquivo e o pin e reinicie, e a
    leitura fica fechada no meio. O gate confere o mesmo valor (*Fixar a política*, acima).
  - **O que uma identidade lê:** a união da própria área, com os nomes de sempre, e das áreas que ela pode ler, cujos
    grafos aparecem como `@<área>/<grafo>`. Só essas áreas são abertas: o filtro vem antes da leitura. Gravar continua
    sendo só na própria área, e `kg_write` ou `kg_delete` num nome com `@` é recusado.
  - **A ponta que não se alcança:** a aresta com uma ponta que nenhum nó legível resolve sai inteira de `kg_get`
    (também com `ref`), `kg_list`, `kg_history`, `kg_query` (nós, `edges` e `chain`) e `kg_terms`: sem id, sem arquivo e
    sem contar em total, grupo ou grau. O mesmo vale para um ponteiro a um grafo assim em `provenance` (o ponteiro inteiro:
    `source`, `scheme`, `locator` e os hashes), `trace`, `verified_against`, `verified_scope`, `reverify_on` ou o `trigger` de uma aresta, com ou sem
    `#`, como URL ou no meio de uma frase. Um teste compara as respostas de `kg_list`, `kg_get`, `kg_query` e `kg_terms` com
    as de um grafo que nunca teve a ponta, e elas são iguais.
  - **Sem como perceber:** a área ilegível responde igual à área que não existe. O grafo de outra área sai sempre
    normalizado, como JSON (que também é YAML) e sem comentários, tenha ou não havido corte. O grafo da própria área sai
    como foi escrito, porque só aquela identidade escreve ali e o `sha256` precisa servir para gravar de volta.
  - **Falha fechado:** um ponteiro numa forma que o filtro não resolve, como entre crases ou na URL de quem publica, é cortado
    mesmo que o grafo citado seja legível.
  - **O que ele não vê:** id ou caminho escrito em texto livre (`label`, `narrative`, a seção `meta`, campo `x_`, o que inclui os
    rótulos de `x_term` que o `kg_terms` devolve, ou mensagem de commit no `kg_history`) continua lá, assim como o
    `provenance.source` que aponta para um arquivo que não é grafo e o caminho escrito com percent-encoding. Para manter algo separado, deixe-o num grafo de uma área
    que quem lê não alcança, e não o cite em texto que outros leem.
  - **O teto por área (contrato v4.20):** três chaves que vêm juntas, `levels` (os níveis da organização em ordem, do
    menos ao mais sensível, cada um um slug e nenhum repetido), `ceilings` (cada área compartilhada, `c-<nome>` ou
    `g-<nome>`, para o nível mais alto que ela entrega) e `default_level` (o nível do grafo cujo `meta` não tem
    `x_classification`, capítulo 3). Numa área com teto, o grafo cujo nível passa dele, ou cujo `x_classification` não
    está em `levels` (nível desconhecido, valor que não é texto ou arquivo que não parseia), não é entregue: sai do
    `kg_list`, do `kg_get` (com `ref` também), do `kg_history`, do `kg_query` (nós, `edges` e `chain`) e do `kg_terms`, e
    responde igual ao grafo que não existe. Ele nunca entra no corpus, e por isso as arestas e os ponteiros para ele saem
    dos outros grafos pelo corte acima, sem id, sem arquivo e sem contar. Com `ref`, a versão atual e a pedida são
    julgadas, e a mais restritiva vence: a versão antiga com nível mais baixo não abre o grafo cuja versão atual passa do
    teto. O grafo apagado não tem versão atual, e por isso a última versão gravada decide, no `kg_history` e no `kg_get`
    com `ref`: a versão antiga `public` de um grafo cuja última versão era `restricted` segue oculta depois de apagado.
    A forma do `ref` é conferida antes de qualquer coisa sobre o nome, e por isso o `ref` malformado tem a mesma recusa
    no grafo oculto, no que não existe e no visível, em qualquer caixa do nome. Sem `ref`, o nome que difere de um grafo
    oculto só pela caixa, ou a pasta em outra caixa que só tem grafos ocultos, responde como o grafo numa pasta que não
    existe; a recusa por caixa só sai quando a outra grafia tem um grafo que quem lê alcança. A própria área da identidade não tem teto,
    e sem as três chaves nada muda. Com elas, **toda área compartilhada tem teto** (negar por padrão): a canônica e cada
    grupo têm de ser chave de `ceilings`, e a política que deixa uma de fora é inválida, com
    `ceilings: with levels, every shared area has a ceiling; without one: ÁREAS`, as áreas em ordem alfabética. Até a
    4.53.0 essa área não era julgada e servia todo nível, inclusive o desconhecido. Para a área que deve servir todo
    nível conhecido, dê a ela o último de `levels`. A política é lida de forma estrita: teto fora de `levels`, área que
    não é a canônica nem um grupo, área compartilhada sem teto ou `default_level` ausente invalidam o arquivo, e o
    arquivo inválido fecha a leitura, como acima.

    ```json
    {"schema_version": 1, "canonical": "c-empresa",
     "groups": {"g-financeiro": ["ana@x.org"], "g-diretoria": ["bia@x.org"]},
     "levels": ["public", "internal", "confidential", "restricted"],
     "ceilings": {"c-empresa": "internal", "g-financeiro": "confidential", "g-diretoria": "restricted"},
     "default_level": "internal"}
    ```

    Aqui a `c-empresa` entrega até `internal`, o `g-financeiro` até `confidential`, o `g-diretoria` até `restricted`
    (todo nível da lista, enquanto o desconhecido segue escondido), e o grafo sem nível conta como `internal`. Sem a
    entrada do `g-diretoria`, o arquivo seria inválido. O rótulo é marcação que esta política faz valer, não controle de
    acesso nó a nó: a unidade é o grafo, e o nó mais sensível que o grafo vai para um grafo próprio (capítulo 3). O
    histórico do git
    da área ainda guarda o nó que foi movido para outro arquivo, e o `ref` alcança a versão antiga onde o nível dela
    deixa: mova-o antes de compartilhar o grafo, ou deixe o histórico antigo fora da área compartilhada. O mesmo limite
    vale no outro sentido: o `kg_history` de um grafo visível lista todas as versões antigas, as acima do teto também,
    com o `ref` e a mensagem do commit, e o `kg_get` dessa versão responde como o grafo que não existe. O conteúdo fica
    de fora, mas a lista mostra que houve uma versão mais sensível.
  - **Papéis, com teto por papel (4.50.0):** duas chaves opcionais. `roles` dá nome a cada papel (um slug:
    minúsculas, dígitos, ponto, hífen ou sublinhado) e dá a ele `read` (as áreas compartilhadas que lê, ao menos uma,
    cada uma a canônica ou um grupo da política), `write` (opcional, e só `[]` ou `["own"]`: `own` é a própria área da
    identidade, a única em que o servidor grava, e por isso `write` restringe ou declara e nunca amplia; sem a chave,
    `["own"]`) e `ceilings` (opcional: uma área que o papel lê para um nível de `levels`, igual ou abaixo do teto dessa
    área, nunca na canônica). `members` dá papéis a uma identidade de e-mail ou a todos os membros de um grupo:
    `{"aud@x.org": ["auditor"], "g-auditoria": ["auditor"]}`. O acesso de uma pessoa é a união das concessões: a área
    canônica e cada grupo de que ela é membro (cada um vale como um papel que lê a área com o teto da área), e cada um
    dos seus papéis. **Quando duas concessões dão tetos diferentes à mesma área, vale o maior**, em qualquer ordem, e ele
    nunca passa do teto da área. Por isso o papel com teto menor só restringe quem lê a área apenas por esse papel: quem
    é do grupo `g-compliance` a lê com o teto da área, sejam quais forem os seus papéis. Quem tem ao menos um papel
    grava na própria área se algum dos seus
    papéis tem `write: ["own"]`; só com papéis `write: []`, o `kg_write` e o `kg_delete` saem da lista de ferramentas, a
    chamada a eles é recusada como ferramenta indisponível e a própria área não é criada (a área própria gravada antes
    segue legível, e a pasta própria que não abre, como a sem `.git` no backend git, fica como está enquanto as
    compartilhadas seguem legíveis). Quem não tem papel grava como antes. As cinco ferramentas de leitura julgam o teto de cada área com o
    teto daquela pessoa, com tudo o que vale acima (a mesma resposta do grafo que não existe, as mesmas regras de `ref` e
    de caixa). Sem `roles`, a política é a do teto por área acima, com os mesmos
    vereditos menos um: a chave repetida no mesmo objeto e o arquivo maior que 1 MiB passam a invalidar também a
    política sem papéis, que a 4.49.0 aceitava. O servidor não sobe com ela, e o que já está de pé fecha na recarga;
    por isso confira a política antes de atualizar. A política é lida de forma
    estrita, e qualquer um destes invalida o arquivo, que fecha a leitura como acima: papel sem área, área que não é a
    canônica nem um grupo, nível que não está em `levels`, teto de papel acima do teto da área ou numa área que o papel
    não lê, teto de papel sem `levels`, `write` diferente de `own`, membro que cita papel que não existe, chave de
    `members` que não é e-mail nem grupo, lista vazia, tipo errado, chave repetida no mesmo objeto (em qualquer nível) ou
    arquivo maior que 1 MiB. Enquanto o arquivo está fechado, ninguém grava se o último arquivo válido tinha `roles`, e
    assim o papel com `write: []` nunca ganha a escrita porque o arquivo quebrou (o papel apagado e ainda citado em
    `members`, ou o grupo apagado e ainda citado); se o último válido não tinha `roles`, a gravação segue como na 4.49.0.
    Na carga do arquivo, o servidor avisa no stderr cada teto de papel que outra concessão anula para um membro, com o
    membro, o papel e a área, nunca um grafo. O aviso escreve o e-mail do membro no stderr do servidor, que é dado
    pessoal no log do operador.
  - **Limites dos papéis:** o teto de um papel restringe só quem lê a área apenas por papéis com teto; um grupo da área,
    ou outro papel sem teto de papel próprio (que usa o da área), dá o teto maior, e o kg-mcp ainda não tem um teto por
    pessoa que nenhuma concessão passe (o deny do mercado). O tempo de resposta pode separar o grafo oculto do
    inexistente: para julgar o teto, o servidor lê e analisa o texto do grafo antes de recusar, e por isso o grafo
    oculto grande demora mais a ser recusado que o nome que não existe, e quem adivinha o nome pode inferir que o grafo
    existe. O kg-mcp não iguala esse tempo.

    ```json
    {"schema_version": 1, "canonical": "c-empresa",
     "groups": {"g-compliance": ["dpo@x.org"], "g-auditoria": ["aud@x.org"]},
     "levels": ["public", "internal", "confidential", "restricted"],
     "ceilings": {"c-empresa": "internal", "g-compliance": "restricted", "g-auditoria": "internal"},
     "default_level": "internal",
     "roles": {"auditor": {"read": ["g-compliance"], "write": [], "ceilings": {"g-compliance": "confidential"}},
               "officer": {"read": ["g-compliance"]}},
     "members": {"g-auditoria": ["auditor"], "off@x.org": ["officer"]}}
    ```

    Aqui o `aud@x.org` lê a `g-compliance` até `confidential`, não vê o grafo `restricted` dela e não grava; o
    `off@x.org` e o `dpo@x.org` a leem até `restricted`. Dar também o papel `officer` ao `aud@x.org` mostraria o grafo
    `restricted` e liberaria a gravação, porque vale a concessão maior.
- **A ref servida (`--serve-ref`):** um servidor só de leitura para quem não é desenvolvedor serve o que foi publicado,
  não o que está no clone. Sem a opção, o armazém git lê os arquivos rastreados (`git ls-files`) com o texto da árvore
  de trabalho, e uma mudança nunca commitada é servida. Com `--serve-ref REF`, ele lê a árvore do commit que a ref nomeia
  (`git ls-tree` e `git cat-file`): o arquivo mudado ou não rastreado na árvore de trabalho não conta, e link simbólico
  ou submódulo nunca entra. O servidor não escreve nada no clone, nem o `.git/info/exclude`, e por isso roda sem
  permissão de escrita nele. A opção pede `--backend git` e `--read-only`, e não vai com `--init`.
  - **Uma branch** (`refs/heads/NOME`, ou só `NOME`): a árvore do commit da ponta, e só enquanto o `HEAD` do clone
    descende dela (`git merge-base --is-ancestor`); a branch reescrita, ou numa linha que o clone não tem, não sobe
    (rc 2). Com `--verify-signers`, o commit da ponta tem de ter assinatura SSH válida (`git verify-commit`). A branch
    não tem piso de versão: movida para trás, por quem pode escrever no clone, para um commit mais antigo assinado e
    válido que o `HEAD` ainda contém, ela é servida. Para quem nunca pode ver uma versão retirada, sirva um padrão de tag
    com `--serve-state`.
  - **Uma tag** (`refs/tags/NOME`): a árvore exata de `NOME^{commit}`, só com `--verify-signers`. A tag tem de ser
    anotada e assinada com SSH, e `git -c gpg.format=ssh -c gpg.ssh.allowedSignersFile=ARQ verify-tag` tem de passar com
    o arquivo dado. O cabeçalho `tag` do objeto assinado tem de ser o próprio `NOME`: a tag assinada de uma versão,
    copiada com o nome de uma maior, é recusada. A tag leve, a sem assinatura e a assinada por uma chave que não está
    no arquivo não sobem (rc 2).
  - **Um padrão de tag** (`refs/tags/hub-v*`): um `*` só, onde vai uma versão semver 2.0.0 sem pré-lançamento. Vale a
    maior versão pela precedência do semver: números se comparam como números (`1.10.0` vence `1.2.0`) e os metadados
    de build (`+...`) não contam. É a ordem do semver, não a de `git tag --sort=v:refname`, que põe `1.0.0-rc1` depois
    de `1.0.0`. O pré-lançamento (`hub-v2.0.0-rc.1`) não conta, e uma tag candidata nunca chega a quem lê; a tag fora de
    semver (`hub-vlatest`, `hub-v01.2.0`, um dígito que não é ASCII) também não conta, nenhuma tag que case dá rc 2, e
    duas tags da mesma precedência são recusadas.
  - **O piso de versão (`--serve-state DIR`, obrigatório com padrão):** a maior versão já servida fica num arquivo desse
    diretório, um por área e padrão, gravado de forma atômica. Uma versão abaixo dela nunca é servida: fecha a leitura,
    com o motivo no stderr, também depois de reiniciar. Sem o piso, quem pode apagar a tag mais alta no remoto (e um
    fetch com `--prune-tags` a apaga aqui) faria o servidor servir a anterior, assinada e válida: um rollback para um
    conteúdo que foi retirado. O diretório fica fora do clone e fora de `--root`, e nem um push nem o conteúdo servido o
    baixam. O piso é gravado sob uma trava do diretório (`flock`), relendo o arquivo antes, e dois servidores no mesmo
    diretório guardam o maior dos dois. Na mesma precedência do piso, só a mesma tag é servida, pelo nome e pelo objeto:
    uma tag cortada de novo com a versão já servida, ou a mesma versão com outro build (`+...`), fecha a leitura. O
    arquivo de estado fora da forma, ou o diretório ou o arquivo que o grupo ou os outros podem gravar (`g+w`, `o+w`), é
    recusado.
  - **Confiança no primeiro uso:** o piso protege da primeira versão servida em diante. A primeira partida sem arquivo
    de estado aceita a maior tag válida que o clone tem, seja qual for, e apagar o arquivo de estado zera o piso: o
    diretório é do operador, com backup como um arquivo de configuração.
  - **Relida, e a falha fecha:** o servidor confere o carimbo (data de modificação, tamanho, inode) do `HEAD` (e do
    conteúdo dele), do `packed-refs`, do `reftable/tables.list`, do `config`, do `config.worktree`, do `commondir`, do
    `info/grafts`, do `shallow`, do `objects/info/alternates`, de cada ref solta em `refs/heads`, `refs/tags` e
    `refs/replace` e do arquivo de signatários, uma vez por requisição, e resolve a ref de novo quando um deles mudou. Um
    arquivo que a configuração inclui (`include.path`, `includeIf`) não está no carimbo; a conferência do clone
    parcial, abaixo, roda a cada requisição no lugar dele. A ref que deixa de verificar (a branch movida para fora do histórico do `HEAD`, uma tag nova
    mais alta sem assinatura válida, uma versão abaixo do piso, o arquivo de signatários trocado ou removido) fecha a
    leitura, como a política inválida: o `kg_list` fica vazio, um grafo responde como o que não existe, e o motivo vai
    uma vez ao stderr. Reabre quando a ref volta a verificar. Quando a tag mais alta de um padrão falha, o servidor não
    volta para a anterior: serve a versão que o padrão nomeia, ou nada.
  - **Um retrato por requisição:** cada requisição lê uma resolução só da ref, da primeira leitura à última: um
    `kg_query` ou um `kg_validate` nunca mistura duas tags, e a ref que fecha no meio fecha a resposta inteira.
  - **Falha de execução não é veredito:** cada git que o servidor roda neste modo (e o `ssh-keygen` que ele chama) tem
    30 segundos, num grupo de processos próprio que morre inteiro quando o tempo acaba. O git que não roda, morre por
    sinal ou passa do tempo fecha aquela resposta, mas não fica registrado contra a ref: a requisição seguinte tenta de
    novo, sem precisar de mudança na ref.
  - **O que o clone não troca:** o servidor roda o `git` e o `ssh-keygen` pelos caminhos absolutos achados na partida
    nas pastas absolutas do `PATH` (nunca a pasta atual nem uma entrada relativa), sem configuração de sistema nem
    global, e fixa na linha de comando uma lista de chaves. A chave fixada ali vence a mesma chave no `.git/config` do
    clone e no que ele inclui; a chave que ela não nomeia ainda vem do clone, e por isso cada chave que importa é
    nomeada: o que verifica (`gpg.format=ssh`, `gpg.ssh.program` com esse `ssh-keygen`, `gpg.minTrustLevel=fully`,
    programas de GPG e X.509 que nunca rodam), o que poderia rodar código (`core.fsmonitor`, `core.hooksPath`,
    `core.pager`, `diff.external`, `core.sshCommand`, `core.gitProxy`, `core.askPass`, `credential.helper`,
    `log.showSignature`) e nenhum transporte: `protocol.allow=never` e, como `protocol.<nome>.allow` é mais específica e
    venceria ela, `never` para cada protocolo pelo nome (`ext`, `fd`, `file`, `git`, `http`, `https`, `ftp`, `ftps`,
    `ssh`, `git+ssh`, `ssh+git`, `rsync`). Roda com `GIT_NO_LAZY_FETCH`, `GIT_PROTOCOL_FROM_USER=0`,
    `GIT_NO_REPLACE_OBJECTS` e um arquivo de enxertos vazio. A assinatura que o git confere é o bloco da última linha
    `-----BEGIN` da tag, e ela tem de ser a SSH: um marcador SSH na mensagem com um bloco GPG depois é recusado.
  - **O git mínimo:** o `GIT_NO_LAZY_FETCH` veio com a correção de maio de 2024: git 2.45.1, ou 2.39.4, 2.40.2, 2.41.1,
    2.42.2, 2.43.4, 2.44.1 (e os pacotes de distribuição que trazem a correção). Na partida o servidor prova que o git
    achado a respeita, num repositório temporário com um remoto promisor e um objeto que falta, e não sobe (rc 2) com
    um git que não respeita, dizendo a versão e a mínima.
  - **O que o clone não pode ser:** o servidor não sobe, com o motivo no stderr, se o clone for um destes: um clone
    parcial (`extensions.partialClone`, ou qualquer `remote.*.promisor`), em que um objeto que falta seria buscado
    rodando um comando da própria configuração do clone; um clone com `.git/info/grafts`; um clone raso
    (`.git/shallow`); um clone que toma objetos de fora dele (`objects/info/alternates`); uma worktree ligada
    (`.git/commondir`); e um clone com link simbólico em `.git` (`HEAD`, `config`, `packed-refs`, ou dentro de `objects`
    ou `refs`). Com o servidor de pé, o clone parcial é conferido a cada requisição, na configuração que o git lê
    (`config`, `config.worktree` e o que `include.path` e `includeIf` incluem), e fecha aquela resposta; os outros fecham
    a leitura quando o carimbo os vê. Três camadas impedem que um objeto que falta seja buscado, e cada uma segura
    sozinha: o `GIT_NO_LAZY_FETCH`, os protocolos fixados pelo nome e a recusa do clone parcial. O servidor não busca
    nada e não roda comando do clone.
  - **O histórico até a ref:** o `kg_history` lista os commits até o servido, e o `kg_get` com `ref` só lê um commit
    desse histórico; um commit à frente dele, como a ponta do clone depois da tag, responde como o nome que não existe
    naquele `ref`.
  - **No perfil "atrás de proxy":** vale para cada área que o servidor abre. Na partida, cada área compartilhada da
    política que existe como pasta tem de servir a ref, ou o servidor não sobe (rc 2); com ele de pé, a área cuja ref
    deixa de verificar fecha sozinha, e as outras seguem servindo. A própria área de uma identidade que não serve a ref
    fica fora, e as compartilhadas seguem sendo lidas.
  - **A data em que a validade da chave é julgada:** o git passa ao `ssh-keygen` a data escrita na tag (a do tagger)
    ou no commit (`-Overify-time`), e quem assina escreve essa data. Assim, `valid-after` e `valid-before` no arquivo
    `allowed_signers` são julgados contra uma data que o signatário escolheu, não contra o relógio: uma chave que saiu
    segue validando as tags que ela datou antes do `valid-before` dela. Para aposentar uma chave, tire a linha dela do
    arquivo; toda tag que ela assinou deixa de verificar, e a área cuja tag mais alta ela assinou fecha até que se corte
    uma tag assinada por outra chave.
  - **Fora desta versão:** a assinatura GPG ou X.509 (recusada antes de o git conferi-la), o arquivo de revogação de
    chaves SSH, o pré-lançamento num padrão, o vencimento pelo relógio e um piso para a branch. O servidor não busca
    nada (veja o que o clone não pode ser, acima): trazer commits e tags novos para o clone é do operador (capítulo 6,
    passo 5).
- **O segredo de arquivo (`--secret-file @ARQ`):** no lugar de `--secret-env`, e nunca junto dele. O arquivo segue as
  regras do `@ARQ` do `--area-policy-digest`: uma linha, com os brancos das pontas ignorados e o BOM do UTF-8 aceito,
  até 4.096 bytes; o arquivo em UTF-16 é recusado com a dica de salvá-lo em UTF-8, e o arquivo vazio, uma segunda linha
  ou um caractere de controle são recusados. O arquivo que não passa dá rc 2 na partida. O servidor o relê quando o
  carimbo muda, e a rotação vale na requisição seguinte, sem reiniciar; o arquivo que quebra ou some com o servidor de
  pé o fecha, e toda requisição recebe 401 até o arquivo voltar a valer, com o motivo uma vez no stderr. O valor nunca
  aparece na saída, num erro ou no log: as mensagens nomeiam só o caminho e o motivo. Ao contrário da variável, o
  arquivo não aparece em `/proc/<pid>/environ` e não é herdado por um processo filho.
- **A triagem do conteúdo (4.47.0):** em qualquer perfil, cada texto que `kg_get`, `kg_list`, `kg_history`, `kg_query`
  e `kg_terms` devolvem é triado antes de chegar ao modelo (`tools/kg_screen.py`, só biblioteca padrão, uma função pura
  do texto). Três vereditos: `pass` (nada achado); `quarantine` (um sinal sozinho: caractere invisível, região
  escondida como comentário HTML ou elemento escondido pelo próprio atributo, ou frase dirigida a um modelo), que passa
  sem mudança; e `block` (ocultação e instrução juntas), trocado por um marcador `[withheld ...]`. Quando algo é achado,
  o resultado ganha a chave `kg_screen`, com o caminho, o veredito e os achados de cada texto. Medido neste repositório: 2
  de 5.913 textos de nó em quarentena (comentários de modelo de documento), nenhum bloqueado. O que um `pass` não
  garante: homóglifos, conteúdo codificado (base64, hex), diretivas em outra língua além de inglês e português, e o
  esconder declarado em CSS fora do elemento.
- **A imagem OCI:** `ghcr.io/marciocar/kg-ssot:<version>` traz o `kg-mcp` pronto, para rodar como serviço ao lado de
  um cliente sem Python, como o LibreChat. Ela é construída do mesmo wheel do PyPI, com as dependências fixadas por
  hash e a base fixada por digest (`packaging/oci/Dockerfile`), roda com um usuário sem privilégio (uid 10001) e
  guarda o armazém no volume `/data`. Leva o label `io.modelcontextprotocol.server.name`, que o MCP Registry usa para
  conferir a posse. O workflow do espelho a publica atrás de aprovação, com a atestação de proveniência
  (`gh attestation verify oci://ghcr.io/marciocar/kg-ssot:<version> --repo marciocar/kg-ssot`).
  - **Por stdio:** `docker run -i --rm ghcr.io/marciocar/kg-ssot:<version>` só julga. Com `-v kg-data:/data` e
    `--root /data/graphs --init`, grava.
  - **Ao lado do LibreChat:** o perfil "atrás de proxy", na rede do compose e sem porta publicada no host:

    ```yaml
    # docker-compose.override.yml
    services:
      kg-ssot:
        image: ghcr.io/marciocar/kg-ssot:<version>
        command: ["--http", "8080", "--host", "0.0.0.0", "--allow-remote",
                  "--identity-header", "X-User-Email", "--secret-env", "KG_MCP_SECRET",
                  "--root", "/data/areas", "--init", "--backend", "versioned"]
        environment:
          KG_MCP_SECRET: ${KG_MCP_SECRET}
        volumes:
          - kg-data:/data
    volumes:
      kg-data:
    ```

    ```yaml
    # librechat.yaml
    mcpSettings:
      allowedDomains:  # a CLOSED list: only the listed domains pass, for every MCP server reached by URL
        - kg-ssot        # the service name in compose
        # - the domains of the other MCP servers this librechat.yaml already uses
    mcpServers:
      kg-ssot:
        type: streamable-http
        url: http://kg-ssot:8080/mcp
        headers:
          X-User-Email: "{{LIBRECHAT_USER_EMAIL}}"
          X-Api-Key: "${KG_MCP_SECRET}"
    ```

    Uma lista `allowedDomains` que não está vazia é fechada: só os domínios dela passam, para todos os servidores MCP
    alcançados por URL. Se o seu `librechat.yaml` já tem outros servidores, ponha os domínios deles na mesma lista,
    senão eles param de funcionar.

    O `--host 0.0.0.0` é o de dentro do container: sem porta publicada, só os containers da rede do compose alcançam
    o serviço (a rede padrão do compose não é `internal`, então o container ainda sai para a internet). Sem
    `KG_MCP_SECRET`, o container sai com rc 2 e não serve nada. O segredo fica no `.env` do compose, nunca no
    `librechat.yaml` versionado. Como toda variável de ambiente de container, ele aparece no `docker inspect`: quem
    tem acesso ao docker do host o lê, como já lê o `.env`.
  - **O volume:** com um volume nomeado, como no compose acima, o `/data` já nasce do usuário da imagem. Com uma pasta
    do host montada em `/data`, ela tem de ser do uid 10001 (`chown 10001:10001 <pasta>`); senão o container sai com
    rc 2 e `Permission denied`.
  - **A plataforma:** a imagem sai só para `linux/amd64`.
  - **O que a imagem não faz:** TLS e exposição para fora da rede do compose ficam com o proxy do adotante, como no
    perfil.
- **Num repositório:** o armazém de disco e o versionado recusam raiz dentro de um repositório git (veja o
  `kg_store.py`). Dentro do repositório, use `--backend git --root .`, que faz um commit por gravação no branch atual,
  fora de qualquer PR (rode-o num branch de trabalho), ou rode sem `--root` para só julgar.
- **O que fica com o adotante, de propósito:** o TLS, o perfil OAuth, cota por usuário e timeout por ferramenta.
- **Cliente que guarda o `tools/list`:** alguns clientes, como o LibreChat, validam os argumentos contra o
  `tools/list` que guardaram ao subir. Depois de uma atualização que muda o `inputSchema` de uma ferramenta (um
  argumento novo, um valor novo num enum), reinicie o cliente, ou ele recusa o argumento novo antes de chamar o
  servidor. Um adotante já tropeçou nisso e passou a reiniciar o cliente no deploy quando o `tools/list` muda.
- **As duas eras do protocolo:** o servidor fala as duas, e cada requisição escolhe a sua era.
  - **A era nova, `2026-07-28`, sem estado:** toda requisição traz no `params._meta` a versão
    (`io.modelcontextprotocol/protocolVersion`) e as capacidades do cliente
    (`io.modelcontextprotocol/clientCapabilities`).
    - **O que o servidor implementa:** `server/discover`.
    - **O que todo resultado traz:** `resultType` e o `serverInfo` no `_meta`.
    - **As dicas de cache:** `server/discover` e `tools/list` trazem `ttlMs` e `cacheScope`, que é `private` no
      perfil "atrás de proxy", porque a lista depende da área.
    - **Os erros, com o status HTTP da especificação:**
      - falta um campo obrigatório do `_meta`: -32602, com 400;
      - versão que o servidor não suporta: -32022, com 400 e, em `data.supported`, a mesma lista do
        `server/discover` (as duas eras), por qualquer caminho; uma versão da era antiga pedida no `_meta` também dá
        -32022, com a mensagem de que ela só vale pelo `initialize`;
      - método desconhecido: -32601, com 404;
      - header que falta ou diverge do corpo (`MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name`, com o sentinela
        base64): -32020, com 400.
  - **A era antiga (`2025-11-25`, `2025-06-18`, `2025-03-26`, `2024-11-05`):** segue com `initialize`, que responde
    com a versão pedida quando a conhece. O servidor nunca emite `Mcp-Session-Id`, e GET e DELETE dão 405.
  - **Medido com clientes oficiais:** o SDK Python `mcp` 2.3.0, que é o v2, na era nova, por stdio e por HTTP; e os
    SDKs TypeScript 1.30.0, o que o LibreChat usa, e 1.32.1 na era antiga. O CI roda os três.

## `skills/kg-ssot/`: a skill de agente (4.30.0)

A release traz uma skill no formato [Agent Skills](https://agentskills.io): um `SKILL.md` que diz a um agente de
código como escrever um grafo que passa, como corrigir pelo código, como consultar e quando ler uma das referências
(o contrato, as correções, o vocabulário de domínio, a aresta para outro grafo, o critério pré-registrado e o gate no
CI). Ela não tem código próprio: aponta para as ferramentas desta página.

- **Instale** com `npx skills add marciocar/kg-ssot -s kg-ssot`, que copia a pasta para o diretório de skills de cada
  cliente que você escolher (Claude Code, Codex e outros).
- **No Claude Code**, ela é também um plugin: `/plugin marketplace add marciocar/kg-ssot` e depois
  `/plugin install kg-ssot@kg-ssot`.
- **O que ela rende:** num teste pré-registrado de 24 execuções, os agentes com e sem a skill acertaram 12 de 12; com
  ela, gastaram 45% dos tokens de saída e 54% das chamadas de ferramenta. Sem ela, leram os schemas dentro do pacote e
  escreveram por tentativa.

## `kg_query.py`: a consulta e a projeção do corpus

Lê muitos grafos de uma vez e seleciona nós, sem julgá-los (o veredito é do `kg_validate.py`). Cada nó sai
projetado: as arestas de saída e de entrada, com a outra ponta resolvida para o label, local ou externa, e se essa
ponta existe no corpus lido. Com `--root`, o corpus são os `.kg.yaml` e `.kg.json` que o git rastreia sob a pasta
(fora do git, todos sob ela), e os caminhos saem relativos a ela, porque é a raiz contra a qual a ponta externa
`<caminho>#<id>` se resolve.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_query.py --root . --open --sort impact          # the open queue
python3 -I -B vendor/kg-ssot/tools/kg_query.py --root . --around alvo.kg.yaml#EV_A    # the neighborhood of a node
python3 -I -B vendor/kg-ssot/tools/kg_query.py --root . --text "gate base" --type decision --format json
```

Saída real, na pasta `external-corpus` da suíte (cortada):

```text
alvo.kg.yaml  EV_A  evidence/confirmed/DEV imp=3  A evidência sintética que sustenta A.
    → SUPPORTS Q_A  A pergunta sintética A.
    → REFUTES valid-corpus-external-refutes-refuted.kg.yaml#EV_A  A evidência sintética que sustenta A.
    → REFUTES warn-corpus-external-refutes-live.kg.yaml#EV_A  A evidência sintética que sustenta A.
    ← REFUTES valid-corpus-external-refutes-outgoing.kg.yaml#EV_A  A evidência sintética que sustenta A.
    ← SUPERSEDES valid-corpus-target-exists.kg.yaml (o grafo inteiro)
```

| Opção | O que faz |
|---|---|
| `--root DIR` ou arquivos | O corpus. Com `--root`, o vendor e as fixtures ficam de fora por padrão (`vendor/*`, `fixtures/*`, `*/fixtures/*`, `docs/materials/*` e, desde a 4.20.0, toda pasta com o carimbo `.kg-ssot-version`); `--exclude GLOB` (repetível) tira mais caminhos, e `--no-default-excludes` lê tudo. Um arquivo que você nomeia um a um nunca é excluído |
| `--id`, `--id-prefix`, `--type`, `--status`, `--plane`, `--layer`, `--file` | Filtros, todos combinados em E |
| `--text PALAVRAS` | Palavras que o label contém, todas, sem maiúscula nem acento (`verificacao` casa `Verificação`, desde a 4.23); `--in-narrative` procura também na narrative. Quando o texto inteiro é um termo do vocabulário (o `pref` ou um sinônimo de domínio atual, dobrados, ou a `notation`, exata), casam também o termo e todo nó que tenha qualquer forma dele como palavra inteira, e o `expanded` diz qual termo; o sinônimo de caso ou aposentado não expande. Nenhum nó dá um `hint`, que diz quando o zero vem dos outros filtros, para o zero não passar por "não há" |
| `--semantic PERGUNTA` | Desde a 4.26, com o extra `vector`: ordena os nós que passam nos outros filtros pela semelhança com a pergunta (`--model`, `--model-dir`; ver o `kg_vector.py` abaixo). Sozinho, a ordem é a do vetor; com `--text`, a lista do texto (na ordem do corpus) e a do vetor se fundem por RRF (k=60), com o empate pela posição no vetor. Dê o termo curto ao `--text` e a pergunta inteira ao `--semantic`: é o que a bancada mediu (14 de 20 acertos, contra 12 do vetor e 9 do texto). Os filtros valem para os dois, as duas listas são completas, e o `--limit` só pagina a lista fundida; por isso, no híbrido, o `total` conta todos os candidatos, e o `semantic.text_matches` diz quantos casam o `--text`. O JSON ganha `semantic` (modo, modelo com revisão e sha256, e de onde veio cada vetor: o índice, embutido na hora, a memória do processo, ou sem texto) e um `rank` por nó; sem `--semantic` a saída não muda |
| `--open` | A fila dos abertos (status `open`) |
| `--group-by CAMPO` | Desde a 4.41.0: conta os nós por campo em vez de listá-los (`kg-ssot.groups/2` desde a 4.42.0). Veja "Quantos, por campo" e, para `label`, `narrative` e o grau, "Vencidos, grau, presença e texto" abaixo |
| `--edges`, `--count-distinct CAMPO`, `--min-count N` | Desde a 4.42.0: as arestas como sujeito, a contagem de distintos e o mínimo. Veja "As arestas como sujeito" abaixo |
| `--where CHAVE=VALOR` | Desde a 4.39.0: só os nós em que `owner`, um campo `x_*` ou (desde a 4.42.0) `provenance.<chave>` (com ponto para chave aninhada) tem o valor; repetível, e todas têm de valer. Veja "A fila de um dono" abaixo; desde a 4.43.0, também o grau e os operadores `^=` e `*=`, em "Vencidos, grau, presença e texto" abaixo |
| `--due [--as-of AAAA-MM-DD]`, `--has CAMPO`, `--missing CAMPO` | Desde a 4.43.0: o que venceu, e se um campo está lá. Veja "Vencidos, grau, presença e texto" abaixo |
| `--verified-before AAAA-MM-DD` | Os nós sem `verified_at`, ou conferidos antes da data |
| `--around ID` | A vizinhança: `<caminho>#<id>`, ou um id único no corpus; `--depth`, `--edge-type` (repetível), `--direction out\|in\|both` |
| `--sort corpus\|impact\|attention` | A ordem do corpus, o impacto declarado ou a atenção (impacto × confiança × fator do status × (1 + grau), o valor do radar) |
| `--limit N` e `--cursor C` | A página (até 1000) e o cursor da próxima, que vale para a mesma consulta sobre o mesmo corpus |
| `--fields GLOB` | Chaves do nó que saem em `extra`, como estão no grafo: `--fields 'x_*'`; na saída humana, uma linha recuada `chave: valor` por campo abaixo do nó |
| `--narrative` | Inclui a narrative de cada nó |
| `--format json` | O formato estável `kg-ssot.query/1`; o `kg-ssot.query/2` com `--due`, que acrescenta `due_on` e `days_late` (`spec/query.schema.json`) |

O grafo que não parseia sai em `unreadable`, com o código `parse.*` dele, e não derruba a consulta. O label da outra
ponta de cada aresta sai cortado em 200 caracteres: um nó de label longo citado por milhares de arestas não
multiplica a resposta. rc 0 quando consultou, mesmo sem nó; 2 na entrada quebrada; 3 quando o `--semantic` não roda
aqui (falta o extra `vector` ou o modelo), para quem chama cair no `--text` e dizer isso, nunca em silêncio. No servidor MCP, a mesma consulta
é a ferramenta `kg_query`, sobre o armazém: a página para no teto de bytes do servidor (com ao menos um nó), e o
`next_cursor` continua de onde ela parou. Cada chamada relê e reparseia o armazém da área, e num armazém de dezenas
de MB a primeira chamada leva dezenas de segundos; o cache do julgamento vem na 4.19.

### A cadeia de transmissão (`--chain`, 4.33.0)

`--chain <id>` segue uma afirmação até a origem: de cada nó para aquele de onde ele veio, pelo fragmento `#<id>` do
`provenance.source`, ou, num nó sem `provenance.source`, pelas arestas `TRACES_TO` que saem dele (outro tipo com
`--edge-type`). Ela
responde quem passou a afirmação para quem, onde a corrente é mais fraca e se ela quebra.

```bash
kg-query --root . --chain E_RELAY_B
```

```text
chain: complete
    E_RELAY_B  confidence=0.7  method=measurement  session B checked it against the repo
    E_RELAY_A  confidence=0.7  method=testimony  session A relayed it
    D_ORIGIN  confidence=0.9  method=testimony  the owner decided
  weakest link: 0.7 at E_RELAY_B, E_RELAY_A
  origin: D_ORIGIN, method testimony, confidence 0.9 (a separate axis)
  grade: strict weak, lenient acceptable
```

- **Dois eixos, que nunca se somam:** o elo mais fraco é o menor `confidence` entre os repasses; a força da origem é a
  classe do método dela e o `confidence` dela.
- **O grau:** `strong` (≥ 0,85), `acceptable` (≥ 0,60), `weak` (abaixo). O grau leniente é a faixa do elo mais fraco.
  O estrito leva também a origem, e uma origem que se apoia em `testimony` (ou que não tem `method`) conta como `weak`,
  porque ninguém a mediu.
- **A corrente quebrada** (um passo para um nó fora do corpus) termina ali, marcada `found: false`, e sai `weak` nos
  dois modos. Uma corrente que bifurca sai com um caminho por ramo; um ciclo é cortado e marcado.
- `--format json` dá a mesma projeção, como `kg-ssot.chain/1`.
- **O passo pelo `provenance.source`:** um fragmento vira passo quando o que vem antes do `#` é vazio, é o caminho do
  próprio arquivo, é uma URL que termina no `meta.id` do grafo, é um arquivo do corpus ou tem a extensão de um grafo.
  Se o nó que ele nomeia não existe, a corrente sai quebrada. Qualquer outro fragmento (a seção de um README, uma URL
  externa) é a origem, e nunca cai num nó local com o mesmo id.
- **O caminho antes do `#`** é relativo à raiz do repositório, como na referência externa, e a query string sai. Um
  nó cujo `source` nomeia a si mesmo é um ciclo.
- **O `provenance` primeiro (4.34.0):** um nó com `provenance.source` segue só o fragmento dele, e um `source` que não
  nomeia nó de grafo (uma pessoa, uma URL, um README) faz do nó a origem, quaisquer que sejam as arestas que saem dele.
  A aresta diz o que o nó responde ou em que se apoia; o `source` diz de onde ele veio. Uma decisão selada pelo dono que
  `TRACES_TO` a pergunta que responde é a origem, não o primeiro elo da história da pergunta.
- **Uma origem sem `provenance.source`** sai com `declared: false`, e a saída diz que a corrente pode seguir fora do que
  o grafo registra. Uma corrente que termina nela sai `weak` nos dois modos, de qualquer comprimento, e um `source` só
  com `#` não declara nada. As arestas que o provenance de um nó deixa de fora saem nomeadas (`edges_not_followed`),
  para que um tipo pedido com `--edge-type` nunca seja pulado em silêncio.
- **Uma afirmação repassada de outro repositório** grava a ponte no `provenance.source` como a URL daquele grafo, fixada
  no commit que foi lido (`…/blob/<sha>/<caminho>.kg.yaml#<id>`), com method `testimony`. A corrente mostra esse elo
  fora do corpus, visível e `weak`, nunca como uma corrente de um nó só em silêncio.
- **`--with PREFIXO=PASTA` (4.35.0)** lê esse outro grafo de uma pasta local, e a corrente segue por ele. O prefixo é a
  URL antes do commit (`https://github.com/acme/core/blob`). Quando a pasta é um repositório git que tem o commit da
  URL, o grafo é lido naquele commit (o que foi citado, não o que está lá hoje); senão, é lido da árvore de trabalho, e o
  elo sai com `pinned: false` e um aviso. Sem `--with`, ou com um prefixo que não casa, o elo fica fora do corpus. Um
  caminho relativo dentro daquele grafo resolve naquele repositório, nunca no seu. O ref é o primeiro segmento depois
  do prefixo, então um nome de branch com barra (`feature/x`) não resolve; `pinned: true` quer dizer "lido no ref da
  URL", que só é um commit fixo quando a URL traz um sha. Quando o ref existe e o arquivo não está nele, o elo sai
  quebrado: a árvore de trabalho nunca é lida no lugar. A pasta é só lida: um ref que começa com `-` é recusado.
- **Um elo sem `confidence` numérico,** ou com um fora de [0, 1], é o mais fraco, mostrado com valor nulo, e o grau
  leniente sai `weak`. Os elos contam por arquivo e id, e `weakest_link.at` dá o arquivo de cada um.
- **Limites:** até 200 passos (além disso, `too_long`) e 1000 caminhos (além disso, `truncated`). Uma corrente
  quebrada, em ciclo ou longa demais sai `weak` nos dois modos.
- **O grau leniente deixa a origem de fora:** uma corrente de repasses fortes a partir de uma origem fraca sai
  `strong` no leniente e `weak` no estrito. Um repasse que se apoia em `testimony` não é rebaixado pela classe, porque o
  `confidence` dele já dá o preço do repasse; a origem é, porque é onde a afirmação nasce.

A corrente é declarada por quem escreve o grafo: a projeção a mede, não prova quem de fato disse o quê.

Desde a 4.43.0, o `--chain` é repetível, até 50 ids (acima disso, rc 2), e o id repetido conta uma vez. Um id só imprime o
`kg-ssot.chain/1`, e o id que não se resolve dá rc 2. Mais de um imprime o `kg-ssot.chains/1`
(`spec/chains.schema.json`), na ordem pedida: cada entrada traz o `kg-ssot.chain/1` inteiro em `chain` e, em `origins`,
cada origem com o `status` do nó. O id que não existe, ou que existe em mais de um grafo, fica na entrada dele com
`outcome: not_resolved` e o motivo em `error`, e o lote segue com rc 0. O lote para de abrir cadeias depois de 1000
caminhos, o teto de uma cadeia: as que sobram saem com `outcome: not_run`, e o `truncated` fica true. Peça esses ids num
lote menor. O `--edge-type` vale para o lote inteiro. No servidor MCP, o `chain` recebe uma lista de ids e, ao lado, só
`edge_types`, e a resposta acima do teto de bytes do servidor é recusada, com o pedido de pedir menos ids.

### A atenção e as decisões a revisitar (4.36.0)

Uma decisão é um nó como os outros, e o grafo já guarda a história dela: a decisão nova `SUPERSEDES` a antiga, a
refutação guarda o nó refutado, e nada é apagado. Três visões tornam essa história uma pergunta que se faz.

- **`--sort attention`** ordena os nós pelo peso deles no radar: `impact × confidence × fator do status × (1 + grau)`,
  em que o grau conta as arestas que tocam o nó e o fator do status é 1,0 para `open`, `confirmed` e `unverifiable`, 1,3
  para `drifted`, 0,2 para `superseded`, 0,1 para `done` e 0 para `refuted`. O empate vai para o id em ordem
  decrescente. É a mesma fórmula e o mesmo desempate do radar do framework onde o formato nasceu, então os dois dão a
  mesma fila num mesmo grafo que passa no MUST. O grau fica no escopo do arquivo do nó, como no radar: a aresta conta
  para as pontas locais do arquivo que a declara, o evento de um `trigger` também conta, e a aresta que chega de outro
  arquivo não, então a atenção não muda com o `--root`. Cada nó da página traz a sua `attention`; a ordem usa o valor sem
  arredondar.
- **`--decision <id>`** dá a história de uma decisão: o que ela substituiu e o que a substituiu, em toda a linhagem de
  `SUPERSEDES`, o que a refuta, o que a apoia e em que ela se apoia (as `SUPPORTS` que chegam nela, as `TRACES_TO` e
  `DEPENDS_ON` que saem dela, e o passo do `provenance.source`; a `SUPPORTS` que sai dela diz o que ela apoia, não em
  que ela se apoia), com o status de cada um. `--format json` dá `kg-ssot.decision/1`
  (`spec/decision.schema.json`).
- **`--revisit`** lista as decisões vivas (nem `superseded` nem `refuted`) que pedem revisão, pela atenção, cada uma com
  os motivos: `pin-changed` (desde a 4.40.0: um apoio, ou o nó que ele cita pelo `kg-node`, a um salto, não bate mais
  com a versão que fixou, pelo `provenance.node_sha256` ou pelo `provenance.sha256`; é a mesma conferência do
  `kg_trace check`, e o item traz `changed`, `pin`, `source`, `recorded` e `current`; desde a 4.49.0 ele julga pelo
  índice do git, então a edição ou a deleção local sem `git add` não aparece como `pin-changed`), `evidence-due` (algo em que ela se apoia passou do `reverify_every`), `review-due` (a própria decisão passou do
  `reverify_every`) e `contested` (ela recebe `REFUTES` e segue viva). A decisão com só `reverify_on` espera o evento e
  sai à parte; a decisão com cadência e sem `verified_at` sai em `unstamped`, e o apoio fora do corpus em `unresolved`,
  para nada sumir em silêncio. O apoio refutado ou substituído não é motivo:
  inferido das arestas, deu 1 aviso útil em 10 no corpus do framework onde o formato nasceu, e por isso a queda aparece
  no `--decision`, onde quem lê vê o status de cada apoio. `--as-of AAAA-MM-DD` muda a data; o padrão é hoje. `--format json` dá `kg-ssot.revisit/2`
  (`spec/revisit.schema.json`; `/2` desde a 4.40.0, pelo motivo novo). A fixação que não se confere vai para
  `unresolved`: `pin_malformed` (o hash não tem 64 hex minúsculos, ou um `node_sha256` não tem o esquema `kg-node`) ou
  `pin_source_missing` (a fonte fixada não existe mais) ou `pin_unchecked` (a fonte é uma URL sem `--with`, um ref que
  anda, fica fora da raiz ou não é caminho). O nó fixado que sumiu do documento também acende `pin-changed`, com o
  `current` null. As fixações só se conferem com `--root`, e o apoio lido de outro repositório pelo `--with` ainda não
  tem a fixação conferida, como no `kg_trace check`. É a aprovação de um documento controlado: a decisão é o
  testemunho, e uma evidência que a `SUPPORTS` fixa a versão aprovada.

```bash
kg-query --root . --open --sort attention --limit 10
kg-query --root . --decision D_RETRY_3
kg-query --root . --revisit
```

As opções rejeitadas não pedem campo novo: escreva cada opção como um nó, e a decisão escolhida refuta ou substitui as
outras, com o motivo na narrativa. Um detector automático de contradições foi medido para esta versão e ficou de fora:
ele achava afirmações irmãs, não contradições. A tensão é a refutação que alguém registra, e a atenção diz qual olhar
primeiro.

### Apoios em outro repositório (4.38.0)

O `--with PREFIXO=PASTA` vale também com `--revisit` e com `--decision`, como no `--chain` desde a 4.35.0: o apoio dado
por uma URL no `provenance.source` (`<prefixo>/<commit>/<caminho>#<id>`) é lido no commit fixado, de um clone local. O
prefixo acaba logo antes do commit: no GitHub ele inclui o `/blob` (`https://github.com/acme/core/blob=../core`). Sem o
`/blob`, a referência lida seria `blob`, que não fixa nada, e o apoio sai `unpinned`.

- O `--revisit` julga só as decisões do corpus local; um grafo lido de outro repositório é apoio, não decisão a
  revisitar. O apoio que não se resolve traz o motivo: `no_with`, `not_found`, `not_pinned_url` (uma fonte que não é URL
  com commit, como `dono/repo@ref:caminho`), `unpinned` (lido sem fixação real: o commit não está no clone, a pasta não
  é repositório git, ou a referência é branch ou tag) ou `outside_corpus`. O apoio sem fixação nunca é julgado pela
  árvore de trabalho.
- O `upstream_changed` lista, à parte e nunca como motivo de revisão, as decisões locais cujo apoio tem outro status, ou
  sumiu, na ponta do clone: o commit fixado ficou para trás. Inferido das arestas, o apoio caído deu 1 aviso útil em 10
  (4.36.0); esta lista diz outra coisa, que a fonte andou desde que foi lida.
- O `--decision` mostra cada apoio externo com o status no commit fixado, `pinned` e, em `head_status`, na ponta. A ponta
  é o `HEAD` local do clone: rode `git fetch` e o atualize antes, ou a lista fica vazia.

```bash
kg-query --root . --revisit --with https://github.com/acme/core/blob=../core
```

### A fila de um dono: `--where` (4.39.0)

O `--where CHAVE=VALOR` deixa só os nós em que a chave tem o valor. A chave é `owner` ou um campo `x_*`, com ponto para
uma chave aninhada (`x_raci.responsible`); um escalar casa pelo texto, uma lista quando um dos itens casa, e o nó sem a
chave não casa. Repita para somar condições, e todas têm de valer. Vale com o `--open`, com os outros filtros e com o
`--sort`, e com o `--revisit`, que então julga só as decisões que casam; a saída JSON ecoa as condições em `where`, e a
saída humana diz que a lista está filtrada. Com o `--revisit`, todas as listas (as decisões, `on_event`, `unstamped`,
`unresolved` e `upstream_changed`) ficam só com as decisões que casam. A ferramenta `kg_query` do MCP aceita o mesmo
`where`. Uma chave fora de `owner` e `x_*`, ou uma condição sem `=`, é entrada quebrada (rc 2).
Não é o `--where` do `kg_validate`, que mostra de que nó sai cada código. Um número do grafo casa pelo valor como o
Python o escreve (`owner: 1e3` casa `owner=1000.0`), o texto é comparado em NFC, então a mesma palavra acentuada casa
de qualquer jeito que foi digitada, e maiúscula e espaço contam. Uma lista de mapas não é percorrida, e um mapa nunca
casa.

É a fila com que uma sessão abre quando várias sessões dividem um grafo de coordenação, cada uma com o seu `owner`:

```bash
kg-query --root . --open --where owner=kg-ssot --sort attention
kg-query --root . --revisit --where owner=core
```

A saída JSON não traz o `owner` sem pedir: o `--fields owner` o devolve no `extra` de cada nó, e é assim que se conta a
fila de todos os donos numa consulta só. Uma página traz 50 nós por padrão e até 1000 com `--limit`; acima disso, siga
o `next_cursor`. Nó sem `owner` não está na fila de ninguém; conte-o à parte.

```bash
kg-query --root . --open --fields owner --format json --limit 1000
```

### Quantos, por campo: `--group-by` (4.41.0)

O `--group-by CAMPO` conta os nós que a consulta acha, pelo valor do campo, em vez de listá-los. O campo é `file` (o
caminho do grafo), `node_type`, `status`, `plane`, `layer`, `owner`, um campo `x_*` (com ponto para chave aninhada, como
no `--where`) ou `meta.<chave>`, um campo do `meta` do grafo do nó (`meta.id`, `meta.x_study_destination`). Repita para
agrupar pela combinação, até 5 campos. O campo que falta vale `null` e forma o próprio grupo; a data sai em ISO, e a
lista ou o mapa sai como o texto JSON dele, de modo que cada nó cai num grupo só e as contagens somam o `total`. Todos
os grupos saem, sem página, da contagem maior para a menor. Os filtros valem antes. A saída JSON é o
`kg-ssot.groups/2` (`spec/groups.schema.json`; o `/1` até a 4.41.0), e o `kg-ssot.query/1` não muda. Não combina com `--semantic` nem com
`--cursor`, nem com `--decision`, `--chain` ou `--revisit` (rc 2). A ferramenta `kg_query` do MCP aceita os mesmos
campos em `group_by`, onde `file` é o nome do grafo no armazém; os grupos não têm página, então a resposta maior que
o teto de tamanho do servidor é recusada, com o pedido de estreitar os filtros. `true` e `1` são grupos separados, como no
`--where`. Alguns valores caem num grupo só com o texto que os escreve: `1` e `1.0` são um grupo; uma data e a mesma
data escrita como texto são um; uma lista ou um mapa e o texto do JSON dele são um; e `.nan` ou `.inf` e o texto `nan`
ou `inf` são um. Na saída humana, o valor que não é texto sai em JSON (`true`, `1`, `null`), e o texto que é JSON
válido, vazio, com espaço nas pontas, com dois espaços seguidos ou com caractere de controle sai entre aspas, de modo
que dois grupos diferentes nunca saem iguais.

```bash
kg-query --root . --type decision --open --group-by file                  # decisões abertas por grafo
kg-query --root . --group-by node_type --group-by status                  # a forma do corpus
kg-query --root . --type evidence --status confirmed --group-by meta.id --format json
```

Contar é pergunta para o leitor do contrato, não para código sobre o YAML: o leitor pula o vendor e as fixtures, põe em
`unreadable` o grafo que não parseia em vez de adivinhá-lo e aplica os mesmos filtros de toda consulta. O grau de entrada
de um nó e as outras contagens de arestas estão em "As arestas como sujeito", abaixo.

### As arestas como sujeito: `--edges` (4.42.0)

O `--edges` faz a consulta contar e listar arestas em vez de nós: as internas (`edges`, escopo `internal`) e as externas
(`external_edges`, escopo `external`), na ordem do corpus. O `--where` e o `--group-by` passam a aceitar os campos de
aresta: `edge_type`, `scope`, `file` (o grafo que declara a aresta), `meta.<chave>` desse grafo, e `from.<campo>` e
`to.<campo>`, em que o campo da ponta é `id`, `file`, `found` (se a ponta existe no corpus), `node_type`, `status`,
`plane`, `layer`, `owner`, um campo `x_*` ou `provenance.<chave>`. A ponta fora do corpus guarda o `id` e o `file` e tem
os campos de nó nulos. Sem `--group-by`, a saída é a lista paginada `kg-ssot.edges/1` (`spec/edges.schema.json`); com
ele, o `kg-ssot.groups/2` com `subject: edges`. Os filtros de nó (`--type`, `--status`, `--text`, `--around`, `--chain` e
semelhantes) não combinam com `--edges` (rc 2): filtre as arestas com o `--where`. No `--where` de arestas, a chave que
falta casa `null`, como no grupo `null` (no `--where` de nós, a chave que falta nunca casa). A aresta externa sem `from`
tem o grafo inteiro como origem: o `from.id` é null, e o `from.found` diz se esse grafo está no corpus. A aresta cujas
pontas não são texto fica fora da contagem, como na leitura do grafo pelos outros comandos.

Duas opções de contagem valem com o `--group-by`, para nós e para arestas:

- O `--count-distinct CAMPO` conta, em cada grupo, os valores distintos do campo em vez das linhas; repita para contar
  combinações distintas (um nó é `to.file` mais `to.id`). O valor null não conta, como no `count(DISTINCT)` do Cypher;
  a combinação com algum null também não conta, como no `COUNT(DISTINCT a, b)` do SQL. A contagem pode então ser 0, e
  o `counted` diz `distinct:<campos>`.
- O `--min-count N` deixa só os grupos com contagem a partir de N, como o `HAVING` do SPARQL; as contagens deixam então
  de somar o `total`.

```bash
kg-query --root . --edges --group-by edge_type --group-by scope                     # a forma das arestas
kg-query --root . --edges --where scope=internal --group-by to.file --group-by to.id \
  --count-distinct from.id --min-count 9                                            # grau de entrada de 9 origens distintas
kg-query --root . --edges --where edge_type=SUPERSEDES --where from.status=confirmed \
  --where to.status=superseded --group-by scope --count-distinct to.file --count-distinct to.id
kg-query --root . --where provenance.locality=web --group-by file                  # 4.42.0: provenance também nos nós
```

Desde a 4.42.0, o `--where` e o `--group-by` de nós também aceitam `provenance.<chave>`. Perguntas de dois saltos (uma
evidência que restringe uma decisão que leva a uma pergunta) ainda não saem de uma consulta só. A de ausência (um nó que
não recebe `SUPPORTS`) sai, desde a 4.43.0, na próxima seção.

### Vencidos, grau, presença e texto (4.43.0)

O `--due` não recebe data, ao contrário do `kg_validate --due`. Ele lista os nós de qualquer tipo cujo `verified_at` mais `reverify_every` venceu até o `--as-of` (o padrão é hoje),
do mais atrasado para o menos e, na mesma data, na ordem do corpus. Cada nó ganha `due_on` e `days_late` (0 é o que vence
naquele dia). A conta é a do `kg_validate --due`, e por isso os dois concordam. O que aquele relatório traz de `x_term`,
`x_mirror` e `x_doc_cycle` segue lá, e também a lista dos nós que só têm `reverify_on`. O nó com `reverify_every` e
sem `verified_at` legível nunca vence, e o `hint` diz quantos são: isso inclui o `verified_at` com hora, que não é data no
contrato. A cadência fora da forma também nunca vence, nos dois leitores. Em grafo que já reprova no contrato, as duas
listas podem diferir: o id repetido sai uma vez aqui, o primeiro nó, e o id numérico não sai aqui, enquanto o
`kg_validate --due` lista cada linha. O `--due` é um filtro: combina com os outros e com o
`--group-by`, mas não com `--sort impact`, `--sort attention` nem `--semantic`, que pedem outra ordem (rc 2). A saída JSON é
o `kg-ssot.query/2`, o `/1` mais esses campos; toda outra consulta segue em `/1`.

O `--where` de nós tem estas formas, e todas as condições têm de valer:

| Forma | Casa |
|---|---|
| `CHAVE=VALOR` | O texto do valor: `x_n=12` casa o número 12, `x_b=true` o booleano. A lista casa quando um item dela casa. A chave que falta não casa |
| `CHAVE^=VALOR` | O texto que começa com o valor |
| `CHAVE*=VALOR` | O texto que contém o valor |
| `CHAVE>N`, `CHAVE>=N`, `CHAVE<N`, `CHAVE<=N` | Um número comparado com N (4.68.0); o texto, o booleano e o `null` não casam |
| `degree.in=N`, `degree.out=N`, `degree.total=N` | A contagem das arestas internas do nó, um número inteiro (também com `>`, `>=`, `<`, `<=`) |
| `degree.in.TIPO=N` (também `out` e `total`) | A mesma contagem, de um tipo de aresta |
| `label.length>N` (e as outras comparações) | O comprimento do label, em pontos de código (4.68.0) |

A chave é `owner`, `trace`, `impact`, `confidence`, `label.length`, um campo `x_*` (com ponto para chave aninhada), `provenance.<chave>` ou um grau; `label^=` é recusado
(rc 2), porque o `--text` e o `--id-prefix` respondem a isso. O `--where` do `--edges` aceita `^=` e `*=` nos campos de
aresta, como `from.id^=D_`, e lá o grau não existe. A chave que ainda termina em `^ * $ ! < > ~ |` depois de lido o operador
é recusada (rc 2), em nós e em arestas: `x_n!=12` não é "diferente de", e esse operador não existe.

- **Operadores de texto.** Distinguem maiúsculas, com os dois lados em NFC. Só texto casa: `null`, chave que falta, número,
  booleano e `.nan` nunca casam, como no `STARTS WITH` e no `CONTAINS` do Cypher. A data é lida como o texto que a escreve,
  como num `.kg.json`, e por isso `x_when^=2026-11` casa. Numa lista, basta um item de texto,
  que é a regra do `=` aqui (no Cypher, a lista dá null). O valor vazio casa qualquer texto e nada mais. A chave termina no
  primeiro `=`, e depois dele o valor é literal: `x_f^=a=b` procura `a=b`, e `owner=^a` procura `^a`.
- **Grau.** Conta as arestas internas do próprio grafo do nó, linha por linha: a aresta repetida conta de novo, o laço conta
  em `in` e em `out`, e por isso duas vezes em `total`, e a aresta cuja outra ponta falta conta para a ponta que existe. A
  aresta externa não conta, nem a que vem de outro grafo. Não é o grau da fórmula da atenção, que segue o radar e conta
  outras coisas. Se um grafo repete um id, as linhas se somam no primeiro nó, o único que a consulta guarda. O valor é um
  número inteiro com `=`: `degree.in=x`, `degree.in=01` e `degree.in^=1` são recusados (rc 2). O tipo de aresta que nenhuma
  aresta interna do corpus tem conta 0, e o `hint` avisa, porque o zero de um erro de grafia não pode passar por "não há".
  O mesmo vale para o `--group-by` e o `--count-distinct`. No `--revisit`, cuja saída não tem `hint`, esse tipo é recusado
  (rc 2). Toda resposta com o grau diz no `hint` que a aresta vinda de outro grafo não conta. Assim, `degree.in.SUPPORTS=0` quer dizer sem aresta interna `SUPPORTS` no próprio grafo, e nada além
  disso: o `SUPPORTS` de outro grafo não conta, e `--edges --where edge_type=SUPPORTS --where scope=external` lista esses,
  para completar a resposta.
- **Presença.** O `--has CAMPO` e o `--missing CAMPO` aceitam qualquer campo do nó, com ponto para chave aninhada, até 10
  de cada. O campo que falta e o `null` são o mesmo: faltam. O texto vazio, o `0`, o `false`, a lista vazia e o mapa vazio
  têm valor, como no `IS NOT NULL` do Cypher. O caminho não entra em lista. O mesmo campo nos dois é recusado (rc 2), e
  também todo caminho que começa com `degree`, porque o grau é derivado e não é campo do nó. O caminho que nenhum nó do
  corpus tem com valor ganha um `hint`, porque o `--has trce` responderia 0 e o `--missing trce`, o corpus inteiro.
- **Em que consultas.** O `--due`, o `--has` e o `--missing` filtram as consultas de nós: com `--edges`, `--decision`,
  `--chain` ou `--revisit`, dão rc 2. O `--where` com grau ou operador também vale no `--revisit`.
- **Agrupar por texto.** O `--group-by` aceita também `label` e `narrative`, com o texto inteiro, e `true` e `1` ficam em
  grupos separados. Com `--min-count 2`, acham os nós com o mesmo texto. O grupo une texto em NFC e em NFD numa chave NFC, e
  o nó segue como está. O nó sem o campo cai no grupo `null`, como em todo `--group-by`: o `--has narrative` o deixa de fora.
- **Campos do agrupamento, em nós.** `file`, `node_type`, `status`, `plane`, `layer`, `owner`, `label`, `narrative`, um campo
  `x_*`, `provenance.<chave>`, `meta.<chave>`, e `degree.in`, `degree.out` e `degree.total`, com o tipo de aresta opcional.

```bash
kg-query --root . --due --type evidence --where owner=ana                      # o que venceu, na mesa de um dono
kg-query --root . --due --as-of 2027-01-01 --group-by file                     # o que vai vencer, por grafo
kg-query --root . --type decision --status done --where degree.in.SUPPORTS=0   # decisões concluídas sem aresta interna SUPPORTS no próprio grafo
kg-query --root . --group-by degree.total                                      # o histograma do grau
kg-query --root . --type evidence --missing trace --has provenance.source      # evidência com fonte e sem trace
kg-query --root . --group-by label --min-count 2                               # nós com o mesmo label
kg-query --root . --edges --where from.id^=D_ --group-by edge_type             # o que sai das decisões, por um prefixo
```

A ferramenta `kg_query` do MCP aceita as mesmas formas em `where` e `group_by`, mais `due`, `as_of`, `has` e `missing`, com as
mesmas recusas nas mesmas palavras.

### Receitas, listas de ids, números e a forma curta (4.68.0)

Seis sessões responderam que perguntas fazem aos grafos. Das 30 perguntas, 17 já tinham resposta no `kg_query`, mas
atrás de um comando que ninguém achava. Esses comandos agora são **receitas com nome**, na tabela de dados
`spec/kg-query-recipes.json` (`kg-ssot.query-recipes/1`), que viaja com a release. A receita expande para opções que já
existem; ela não tem lógica de consulta própria.

```bash
kg-query --recipe list                                       # todas as receitas, com a pergunta que cada uma responde
kg-query --root . --recipe my-open-queue OWNER=core          # os cinco abertos de um dono, por atenção, uma linha cada
kg-query --root . --recipe edges-into-decision ID=D_RELEASE  # o que apoia, restringe ou refuta uma decisão
kg-query --root . --recipe long-labels                       # os labels maiores que o contrato recomenda (280)
kg-query --recipe changed-since FROM=HEAD~5                  # imprime o comando do kg_diff; não o roda
```

Cada receita tem o nome, a pergunta, a ferramenta (`kg_query` ou `kg_diff`), o argv com as vagas `{PARAM}` e os
parâmetros, cada um com descrição e, quando tem, um default. `--recipe NOME PARAM=VALOR ...` preenche as vagas e lê o
resultado como qualquer outra linha de comando, e o que vem depois também vale: a opção que se repete (`--where`,
`--edge-type`, `--id`, `--has`, `--missing`, `--fields`, `--group-by`) soma à da receita, e a opção de valor único
(`--root`, `--format`, `--limit`, `--direction`, `--sort`) a substitui. O parâmetro que falta, o que a receita não tem e a receita que não existe dão rc 2. A receita de `kg_diff`
imprime o comando do `kg_diff.py` e sai com rc 0. A ferramenta `kg_query` do MCP aceita `recipe: {name, params}`,
expandida pelo mesmo parser e pela mesma regra: a lista dada junto (`where`, `edge_types`, `ids`, `has`, `missing`)
soma à da receita, sem repetir item, e o valor único a substitui; `name: list` lista as receitas.

**Dois campos de gatilho, duas receitas (4.69).** A `parked-triggers` lê só o `x_park_trigger`, e a `dissect-triggers`
lê o `x_dissect_trigger`, o campo que um nó dissecado leva. Elas são separadas porque o `--has` repetido é E: uma receita
com os dois campos acharia só o nó que tem os dois. São 19 receitas.

**O tipo de aresta é conferido (4.68.0).** O `--edge-type` aceita um tipo do contrato (o enum de `edge_type`, interno e
externo) ou um que as arestas do corpus usam, em `--around`, `--chain` e `--edges`; o `--where edge_type=VALOR` do
`--edges` é conferido do mesmo jeito. `A,B` é o mesmo que repetir a opção. A minúscula (`supports`) é lida como o tipo,
com um aviso no stderr. O tipo que não existe dava rc 0 com só o nó do centro; agora dá rc 2, com o valor e a lista dos
tipos válidos. Onde nenhuma aresta é percorrida (a consulta de nós sem `--around`, `--decision`, `--revisit`), a opção é
recusada (rc 2), em vez de ignorada.

**Listas de ids.** `--ids-file ARQ` deixa só os ids do arquivo, e `--exclude-ids-file ARQ` os tira: um id por linha, a
linha que começa com `#` é comentário, e um `#` depois de espaço abre um comentário no fim da linha. As duas se repetem e
se somam ao `--id`. Com `--edges`, o `--ids-file` deixa as arestas com as duas pontas na lista, e o `--exclude-ids-file`
tira a aresta com qualquer ponta nela. Um `--ids-file` sem nenhum id dá rc 2: a lista vazia não pode passar por "todos".

**Números e os campos do núcleo.** O `--where` compara números com `>`, `>=`, `<` e `<=`, e só o número casa (o texto,
o booleano e o `null` não). As chaves agora incluem `trace` (texto: `=`, `^=` e `*=`), `impact`, `confidence` e
`label.length`, o comprimento do label em pontos de código, a mesma conta do `maxLength` do contrato. Assim,
`--where label.length>280` conta o que o `kg_validate` acusa como `form.range.node.label`, `--where impact>=4` os nós de
impacto alto, e `--where trace^=_material/` os nós que citam material sob uma raiz fora do repositório. `impact`,
`confidence` e `label.length` são números também no `=`: o valor tem de ser um número finito e a comparação é numérica
(`impact=4.0` casa o 4, `confidence=.9` casa o 0.9); o texto, o `^=` e o `*=` dão rc 2, e também o operador escrito ao
contrário, como `impact=>4`, com uma mensagem que diz o certo (`impact>=4`). O grau também aceita as comparações
(`degree.in>=2`).

**A forma curta.** `--format brief` imprime uma linha por resultado e nada mais: o id e os `--fields` como
`CHAVE=VALOR` nos nós, `DE -TIPO-> PARA` nas arestas, a contagem e a chave nos grupos. Ela respeita o `--limit`, e uma
última linha, `… N more` (`… N mais` em pt-BR), diz quantos ficaram de fora. O `hint` vai para o stderr. `--chain`,
`--decision` e `--revisit` não a aceitam (rc 2).

```text
$ kg-query --root . --open --fields owner --format brief --limit 2
D_RELEASE_TRAIN  owner=core
Q_RETRY_BUDGET  owner=core
… 5 more
```

## `kg_diff.py`: o diff por id entre revisões

Compara dois grafos, ou todos os grafos que mudaram entre duas revisões do git, alinhando os nós pelo id e as
arestas pelas pontas e o tipo. O que só existe de um lado foi acrescentado ou removido, e o que existe nos dois sai
com cada campo que mudou, antes e depois. A ordem dos nós no arquivo não conta; uma troca de id é remoção mais
acréscimo; uma lista dentro do nó é comparada inteira; a aresta que troca de tipo com as mesmas pontas sai como
mudança de `edge_type`. A revisão é lida pelo `git show`, sem checkout. Não é patch: o diff informa, não se aplica.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_diff.py notice.kg.yaml erratum.kg.yaml
python3 -I -B vendor/kg-ssot/tools/kg_diff.py HEAD~1:docs/x.kg.yaml HEAD:docs/x.kg.yaml
python3 -I -B vendor/kg-ssot/tools/kg_diff.py --from origin/main --ignore verified_at      # everything that changed on the branch
```

Saída real, entre dois casos da suíte:

```text
valid-node-touched-only-as-target.kg.yaml (modificado)
  ~ meta.id: valid-chain → valid-node-touched-only-as-target
  + C_ALVO  Nó sintético C_ALVO.
  - C_B  Nó sintético C_B.
  + aresta EV_A -SUPPORTS-> C_ALVO
  - aresta C_B -SUPPORTS-> EV_A
· 1 grafo(s): 1 modificado(s), 0 acrescentado(s), 0 removido(s), 0 não lido(s); nós +1 -1 ~0; arestas +1 -1 ~0
```

O campo que sai de um caminho e entra noutro com o mesmo valor, num nó, numa aresta ou no meta, aparece como
renomeação (`x_location → x_storage (renomeado)`) quando o valor não é trivial e é único dos dois lados. No JSON, as
duas entradas ficam, cada uma com o valor do seu caminho, ligadas por `renamed_to` e `renamed_from`; o texto humano e
o resumo por campo mostram uma linha só. Com `--from` e sem caminhos, o vendor e as fixtures ficam de fora (também uma
pasta `fixtures/` na raiz e, desde a 4.20.0, toda pasta com o carimbo `.kg-ssot-version` em qualquer dos lados), como
no `kg_query`: uma atualização do vendor muda as fixtures da suíte às centenas.
`--exclude` e `--no-default-excludes` valem do mesmo jeito. O meta sai junto com as outras chaves da raiz, os valores
se comparam na forma JSON do contrato, um arquivo renomeado sai como remoção mais acréscimo, e sem `--to` (ou com
`--to WORKTREE`, desde a 4.20.0) o lado de depois é a árvore de trabalho, e entram também os grafos novos ainda não
adicionados ao git. `WORKTREE:CAMINHO` lê o arquivo da árvore de trabalho, a partir da raiz do repositório como o
`REV:CAMINHO` e nunca fora dele (o `./` e o `../` do git, relativos ao diretório atual, não valem), para revisar uma
edição antes
do commit (`HEAD:docs/x.kg.yaml WORKTREE:docs/x.kg.yaml`); uma branch chamada `WORKTREE` se lê como
`refs/heads/WORKTREE`. O lado que não se lê (não é UTF-8, ou não parseia) sai em
`unreadable` e conta como diferença; a revisão que começa com `-` é entrada quebrada. Num argumento, o caminho que
existe no disco vence a leitura `REV:CAMINHO`.

`--ignore CAMPO` (repetível) tira um campo da comparação, com tudo o que fica abaixo dele (`provenance` tira os três;
no meta, `meta.date`): o `verified_at` que um gerador recarimba a cada execução esconde o sinal, e o resumo conta os
nós por campo mudado para mostrar isso. `--format json` dá o `kg-ssot.diff/1` (`spec/diff.schema.json`). rc 0 sem
diferença, 1 com diferença, 2 na entrada quebrada.

## `kg_vocab.py`: o vocabulário de domínio

Lê os termos do perfil `x_term` (capítulo 3) de um corpus, com `--root` ou com os arquivos, e faz quatro coisas: lista,
resolve um texto ou um código para o termo, exporta e confere contra eles os códigos escritos na prosa.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py terms --root . --as-of 2027-05-01      # termos, sinônimos, o que vence
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lookup "codigo de barras" --root .     # o termo por trás de um texto
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lookup "cod barras" --case "edital 12" --root .
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lookup "desp." --when tipo_doc=despacho --when issuer=conselho --root .
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py export --to skos --root . > vocab.ttl
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py export --to ossie --root . > vocab.ossie.json
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lookup rodada:O1 --root .              # um código, qualificado pelo esquema
python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lint --root . --baseline .kg-ssot/vocab-lint.json --external soc2='CC[0-9]+'
```

- **O `lookup` compara sem maiúscula, acento nem espaço repetido.** Casa o termo preferido ou um sinônimo. O sinônimo
  com escopo de caso só casa com `--case` igual ao caso dele. O sinônimo condicional (contrato v4.27) só casa quando
  todas as condições do `when` dele valem no contexto dado por `--when campo=valor` (repetível, um valor por campo,
  comparado exato); sem o contexto, ou com um `when` que não se lê, não casa, e a saída JSON traz o contexto em
  `when`. O sinônimo aposentado ainda casa, marcado como
  aposentado, e o termo substituído vem com os termos que o substituem. rc 1 quando nada casa.
- **O `terms` mostra quando cada sinônimo vence** (`verified_at` mais `reverify_every`, na data do `--as-of`, hoje por
  padrão). O sinônimo aposentado nunca vence.
- **O `export --to skos`** grava Turtle em SKOS-XL com os nomes da ISO 25964 (iso-thes). O conceito ganha
  `skos:prefLabel`, mais `skos:altLabel` e `skos:hiddenLabel` para os sinônimos atuais de domínio, para um leitor de
  SKOS simples enxergá-los. Cada rótulo vira um `skosxl:Label` com a forma literal e a proveniência (`dc:source`,
  `kg:locator`, `kg:sourceVersion`, `kg:verifiedAt`, `kg:reverifyEvery`). O sinônimo de caso é ligado por `kg:caseLabel`, com
  `kg:scope` e `kg:case`, e não por `skosxl:altLabel`, que implicaria um `skos:altLabel` válido para o conceito
  inteiro. O sinônimo condicional vai, pelo mesmo motivo, por `kg:conditionLabel`, com `kg:scope "condition"` e um
  `kg:when [ kg:field ... ; kg:equals ... ]` por condição. Um escopo que não se lê conta como um caso que nunca casa. O aposentado sai como `isothes:status "retired"` e uma
  `skos:historyNote`. O sinônimo que repete um literal já dito no conceito vai por `kg:repeatedLabel`, e o conceito nunca
  tem o mesmo rótulo duas vezes. O termo substituído ganha `dct:isReplacedBy`. O IRI do conceito é `<base><meta.id>#<id>`, o mesmo
  que o `kg_prov_export.py` dá ao nó (`--base`, `urn:kg-ssot:graph:` por padrão); sem `meta.id`, o caminho relativo
  dado, ou o nome do arquivo, nunca um caminho absoluto.
- **O `export --to ossie`** grava um item por termo vivo para o [Apache Ossie](https://github.com/open-semantic-interchange/OSI):
  `name` (o termo preferido), `description`, `ai_context.synonyms` (os sinônimos atuais de domínio; o de caso e o
  condicional ficam de fora, porque o sinônimo do Ossie não tem contexto) e uma entrada de
  `custom_extensions` do `KG_SSOT` com a proveniência de cada sinônimo, porque o Ossie não tem campo para ela. Você
  junta cada item à entidade do seu modelo semântico (dataset, field ou metric) pelo nome.
- **O esquema e o código (4.23, contrato v4.14).** O `terms` dá a cada termo o `scheme` efetivo (o `x_term.scheme`
  declarado, ou o grafo) e o `scheme_declared`. O `lookup` casa também uma `notation`, exata (código é código: `o1` não
  é `O1`), sozinha ou qualificada como `esquema:notation`. O `export --to skos` escreve o `skos:inScheme` de cada
  conceito e cada esquema uma vez como `skos:ConceptScheme`.
- **O `lint` confere os códigos da prosa contra o vocabulário.** Ele lê o label e a narrativa de todo nó, acha os
  códigos por uma regex (`--pattern`; a padrão pega de uma a três maiúsculas e de um a três dígitos, como `A7`, `O1` e
  `S14`, e `r` com dígitos, como `r16`; não pega `REGRA 87`, `SAC-234` nem ids de nó, que têm mecanismo próprio) e
  aponta:
  - `vocab.notation-duplicate`: a mesma notation em dois termos vivos do mesmo esquema, no corpus inteiro;
  - `vocab.code-unresolved`: um código que não é notation de nenhum termo vivo (um `esquema:código` procura só naquele
    esquema);
  - `vocab.code-ambiguous`: um código sem esquema que é notation em dois ou mais esquemas do próprio grafo ou, sem
    nenhum do próprio grafo, em dois ou mais esquemas do corpus. Escreva `esquema:código`.

  Um código resolve nesta ordem: um termo do próprio grafo, depois um sistema de fora, depois o corpus. O esquema de um
  `esquema:código` é um slug colado antes do código, com borda de palavra (`my_sa:T7` e `urn:kg:E5` não são
  qualificados). O esquema declarado e o esquema do grafo (o `meta.id`) dividem um espaço de nomes, aqui, no export
  SKOS e nos dois leitores. As regras da repetição são as do leitor, e o código do próprio termo resolve no label dele.

  O `--external soc2='CC[0-9]+'` (repetível) declara os códigos de um sistema de fora (SOC 2, CVE, ISO), que resolvem
  sem termo. A regex que casa o texto vazio é recusada. A catraca é a do gate: `--baseline <arquivo> --update` grava os achados de hoje, e daí em diante
  `--baseline <arquivo>` reprova só pelo achado novo ou acima da contagem da base, para os códigos que já existem não
  travarem e os novos nascerem com nome; a base gravada com outro `--pattern` é recusada. A ocorrência que a base já
  tinha no outro estado do mesmo código (sem termo ↔ ambíguo, mesmo arquivo e código) sai como `reclassified` e não
  reprova: nomear o primeiro termo de um código que colide muda o estado das menções antigas, e quem nomeia não paga
  por elas. rc 1 com achado que reprova ou com grafo que não se lê, 2 com entrada quebrada.
- Com `--format json`, o `terms`, o `lookup` e o `lint` usam o formato `kg-ssot.vocab/1` (`spec/vocab.schema.json`). A ferramenta
  não julga: o `x_term` fora do perfil é lido no que dá para ler, e o SHOULD acusa o resto.

## `kg_criterion.py`: o critério pré-registrado (4.21.0)

O leitor já avisa, entre nós do mesmo grafo, o critério que não existe, o `sha256` citado que não é o da versão e o
resultado medido depois de ver o dado (capítulo 3, `x_criterion` e `x_measured_under`). Ele não calcula hash nem lê
corpus, para que um leitor JavaScript fique sem criptografia. Esta ferramenta faz o resto, a partir da raiz do
repositório:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_criterion.py digest --text "Passes with 9 of 10 replicas."
python3 -I -B vendor/kg-ssot/tools/kg_criterion.py digest --ref criteria/a7.tsv                  # o arquivo inteiro
python3 -I -B vendor/kg-ssot/tools/kg_criterion.py digest --ref data/judge-verdicts.json#CU1      # um item de lista
python3 -I -B vendor/kg-ssot/tools/kg_criterion.py check --root .
```

- **`digest`** imprime o `sha256` a escrever no `x_criterion`. As formas:
  - `text`: UTF-8, com CRLF e CR sozinho trocados por LF, e sem o espaço (U+0020) no fim de cada linha. O TAB fica.
  - `ref` sem fragmento: os bytes do arquivo com CRLF trocado por LF, e mais nada. Um TSV guarda as colunas vazias, com
    TAB no fim da linha.
  - `ref` com fragmento: o item na forma canônica JCS ([RFC 8785](https://www.rfc-editor.org/rfc/rfc8785)), de um
    arquivo `.json`, `.yaml` ou `.yml`. O fragmento é um JSON Pointer (`#/criteria/0`) ou o `id` de um item de lista
    (`#CU1`), único no arquivo.
- **`check`** confere cada `x_criterion` com exatamente um de `ref` e `text` contra ele:
  - `integrity.criterion-digest` quando o `sha256` não bate;
  - `integrity.criterion-ref-unreadable` quando o arquivo, o fragmento ou um valor não se lê: um NaN no JSON, um
    inteiro além de ±(2^53−1), uma chave repetida, uma chave de mapa YAML que não é texto, ou um caminho que não é
    arquivo comum ou passa de 64 MiB;
  - `integrity.criterion-malformed` quando a versão não se confere: o `sha256` não é texto (um hash só de dígitos, sem
    aspas, vira número), ou não há exatamente um de `ref` e `text`, em texto. O `x_measured_under` que não é um mapa com
    uma lista de citações em mapa, e a citação de outro grafo cujo `sha256` não é texto (mesmo quando esse grafo não foi
    dado), saem do mesmo jeito. Desde a 4.21.1; antes, o check os pulava.
- **Citações de outro grafo.** O `check` segue também cada citação `<caminho>#<id>` de um `x_measured_under`, pela
  mesma regra do leitor: `integrity.criterion-unknown`, `integrity.criterion-sha-mismatch`,
  `integrity.measured-post-hoc` e `integrity.measured-order-unknown`.
- **O que ele lê.** Só com o `--root`, o `check` lê os grafos que o git rastreia sob ele, sem o vendor. Com arquivos,
  lê só eles, cada um pelo caminho relativo ao `--root` (a pasta atual, sem ele), que é também de onde parte cada `ref`,
  então `g/a.kg.yaml#C1` acha o arquivo como quer que ele tenha sido digitado; a citação de um grafo que não foi dado é
  contada como sem conferir, não como achado, e o `--exclude` dado vale para os arquivos também.
- **Caminhos.** O `ref` não pode sair da raiz. O último `#` separa o caminho do fragmento, e o fragmento vazio
  (`a.json#`) é o documento inteiro. Um `.yaml` pede um mapa na raiz. A marca de ordem de bytes no começo do
  `--text-file` não faz parte do texto.
- **Saída e rc.** `--format json` dá o `kg-ssot.criterion/1` (`spec/criterion.schema.json`). rc 0 sem achado, 1 com
  achado ou com grafo que não se lê, e 2 na entrada quebrada.
- **O que ele não confere.** O `check` confere que cada versão bate hoje com o texto dela, não o histórico: editar um
  critério no lugar e escrever o `sha256` novo passa, e só um resultado que cite o `sha256` antigo mostra a troca.
  Revise no `kg_diff` um `x_criterion.sha256` que mudou (ele aparece como campo mudado do nó): uma régua nova é uma
  emenda, um nó novo com `amends`.
- **No CI.** O leitor não calcula hash, então o critério editado no lugar sem `sha256` novo só é pego aqui: se os seus
  grafos usam `x_criterion`, ponha `python3 -I -B vendor/kg-ssot/tools/kg_criterion.py check --root .` ao lado do
  gate.

## `kg_audit.py`: o pacote de auditoria por pergunta (4.22.0)

O auditor pede o pacote por pergunta: a resposta, as afirmações, a evidência com data, a lacuna e o dono, numa planilha.
O grafo já guarda tudo isso; esta ferramenta o dispõe, uma linha por item de questionário, em CSV, XLSX ou JSON. Ela
não julga a forma (isso é do `kg_validate.py`), mas também não lê grafo fora dela, e não escreve nada no grafo.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_audit.py --root . --questionnaire "Q-2026" --as-of 2026-10-23
python3 -I -B vendor/kg-ssot/tools/kg_audit.py --root . --format xlsx --output pacote.xlsx
python3 -I -B vendor/kg-ssot/tools/kg_audit.py --root . --format csv --view evidence > evidencia.csv
```

- **O item** é o par (questionário, número) que o `x_questionnaire` nomeia (`name` e `questions`). Quem entra:
  - a pergunta: o nó `question` com o perfil;
  - a resposta: o nó (não `question`) com o perfil do item, e o nó sem perfil ligado à pergunta por `DEPENDS_ON`, numa
    direção ou na outra (as duas convivem nos grafos reais; a resposta sai uma vez). O nó com perfil já disse a que
    item responde, então uma aresta nunca o puxa para outro item;
  - a evidência: o nó com `SUPPORTS` para uma resposta, ou com `SUPPORTS` ou `TRACES_TO` para a pergunta, para um pedido
    ou para um requisito de evidência do item, local ou de outro grafo (`external_edges`); uma pergunta, um pedido ou um
    requisito nunca é evidência;
  - a contradição: o nó com `REFUTES` para a resposta ou a pergunta. Só a resposta viva traz evidência e contradição:
    a `superseded` ou a `refuted` (uma refutação já reconciliada) não fecha nem abre lacuna do item;
  - o pedido de evidência (`role: evidence_request`) e o requisito de evidência (`role: evidence_requirement`, "que
    evidência este item exige", em coluna própria): nunca são tomados por pergunta nem por resposta. Cada evidência diz
    de que pedido veio (o pedido para o qual ela aponta por `SUPPORTS` ou `TRACES_TO`). O item que só um pedido ou um
    requisito cita também sai, com as lacunas do que falta.
- **As lacunas** são calculadas, nunca escritas à mão:
  - `no-answer`: sem resposta viva (a resposta `refuted` ou `superseded` entra na lista, com o status, mas não conta);
  - `contradicted`: um `REFUTES` de um nó que não é `refuted` nem `superseded`;
  - `no-confirmed-evidence`: nenhuma evidência com `status: confirmed` (a evidência não confirmada entra na lista, mas
    não fecha lacuna);
  - `evidence-unstamped`: evidência confirmada sem `verified_at` (o `verified_at` que não é data reprova no MUST e
    por isso para o pacote antes de chegar aqui);
  - `evidence-cadence-invalid`: evidência confirmada cujo `reverify_every` não é duração, e que por isso nunca venceria;
  - `evidence-due`: evidência confirmada cujo `verified_at` mais o `reverify_every` cai no `--as-of` ou antes (hoje, por
    padrão);
  - `verdict-open`: sem veredito vivo, ou um que não é `meets` nem `not_applicable`.
- **Nada some em silêncio.** O nó cujo `x_questionnaire` não tem `name` ou uma lista `questions` não vazia, o nó com `role` fora do
  enum e o número de `questions` que não é texto (`questions: [7]` sem aspas) não entram: saem em `skipped`, no próprio
  pacote (a planilha Pulados do XLSX, o `--view skipped` no CSV, o JSON), no stderr e na listagem humana, e o
  `--fail-on-gap` dá rc 1 com eles.
- **As suas colunas.** `--column <chave>` traz uma chave do nó de resposta (uma `x_` sua, como a lista de cards de
  remediação) como mais uma coluna. Uma lista vira itens separados por `; `.
- **Os formatos.**
  - `csv`: as perguntas (uma linha por item) ou, com `--view evidence`, a evidência (uma linha por item e evidência,
    com os problemas do carimbo) ou, com `--view skipped`, o que foi pulado, em UTF-8 com a marca de ordem de bytes para o Excel ler. A célula que começa com `=`,
    `+`, `-`, `@`, tab ou retorno de carro ganha um apóstrofo na frente, para nunca rodar como fórmula (a regra da OWASP
    contra injeção em CSV).
  - `xlsx`: as três planilhas (perguntas, evidência, pulados) num arquivo, escrito só com a biblioteca padrão, todo valor como texto, o cabeçalho
    congelado e a célula cortada no teto do Excel, de 32.767 unidades UTF-16. O mesmo pacote dá os mesmos bytes.
  - `json`: `kg-ssot.audit/1` (`spec/audit.schema.json`), com tudo aninhado.
  - `human`: uma listagem curta para o terminal.
- **Falha fechada no grafo fora do contrato.** Antes de montar o pacote, confere os grafos que o pacote lê contra o
  MUST do contrato vigente com o leitor de referência (`kg_validate.py`): os grafos com nó que leva `x_questionnaire`
  (no recorte do `--questionnaire`, quando dado), os das respostas que o `DEPENDS_ON` puxa e os que declaram aresta,
  local ou em `external_edges`, que toca um desses nós. O grafo sem relação com o pacote não o bloqueia, nem com dívida
  MUST que o adotante tolera por linha de base. A ponta externa é conferida contra os grafos carregados: a que aponta para
  um nó que não existe num grafo carregado reprova, e a que aponta para fora do que foi carregado, como o vendor ou uma
  fixture que o `--root` deixa de fora, não é conferida. O grafo que parseia
  mas reprova no MUST é entrada quebrada: rc 2, nenhum pacote na saída e uma linha por grafo no stderr, com os códigos
  (`ENTRADA QUEBRADA  <arquivo> não passa no MUST do contrato (form.enum.edge.edge_type) ...`). Sem isso, a aresta com
  `edge_type` fora do enum (`ANSWERS`, ou um `SUPPORT` truncado) faria a evidência sumir e mostraria um
  `no-confirmed-evidence` falso com rc 0. Corrija o grafo com `kg_validate.py <arquivo>`, que lista cada ocorrência, e
  rode o pacote de novo.
- **Saída e rc.** rc 0 quando exportou, 1 quando um grafo não se lê (o pacote ficaria incompleto em silêncio) ou, com
  `--fail-on-gap`, quando um item tem lacuna ou algo foi pulado, e 2 com entrada quebrada, o que inclui o grafo que
  reprova no MUST. O `xlsx` pede `--output`. Dê o corpus com
  `--root`: a aresta para outro grafo se resolve pelo caminho a partir da raiz.

### Um perfil como planilha: `--view profile` (4.72.0)

Algumas tabelas vivem melhor no grafo que numa planilha, como a tabela de preço. Cada item cobrado é um nó com um
perfil `x_`, e o `--view profile --profile <chave>` dispõe o perfil numa planilha. A planilha sai do grafo, então nunca
diverge dele. Qualquer chave `x_` serve. Para a tabela de preço, o contrato tem o perfil canônico `x_price_item`
desde o v4.35 ([capítulo 4](04-contrato.md#o-item-de-tabela-de-preço-contrato-v435-release-4730)): ele julga só o preço, em texto decimal
entre aspas, e a moeda da ISO 4217, e as outras chaves são suas:

```yaml
  - id: PRECO_CONSULTA
    node_type: claim
    plane: DEV
    status: open
    impact: 2
    confidence: 0.9
    label: "Consulta, por consulta respondida."
    x_price_item:
      category: uso
      unit_text: por_consulta
      tiers: [{up_to: 1000, unit_amount: "0.10"}, {up_to: null, unit_amount: "0.05"}]
      valid: {from: "2026-01-01", to: null}
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_audit.py --root . --view profile --profile x_price_item --format csv --group-by category
python3 -I -B vendor/kg-ssot/tools/kg_audit.py --root . --view profile --profile x_price_item --format xlsx --output precos.xlsx
```

Com um segundo item (`PRECO_ASSENTO`, categoria `licenca`), o CSV em pt-BR é:

```text
Grafo,Nó,Rótulo,Status,Tipo,category,unit_text,tiers,valid.from,valid.to
precos.kg.yaml,PRECO_ASSENTO,"Assento, por usuário e mês.",open,claim,licenca,por_usuario_mes,"{""unit_amount"": ""20"", ""up_to"": null}",2026-01-01,2026-12-31
precos.kg.yaml,PRECO_CONSULTA,"Consulta, por consulta respondida.",open,claim,uso,por_consulta,"{""unit_amount"": ""0.10"", ""up_to"": 1000}; {""unit_amount"": ""0.05"", ""up_to"": null}",2026-01-01,
```

- **Uma linha por nó** que tem o perfil em mapa. O nó sem a chave, ou com ela como texto ou lista, fica de fora.
- **As colunas.** Grafo, Nó, Rótulo, Status e Tipo são fixas. Depois vem uma coluna por chave do perfil, na ordem da
  primeira aparição. O mapa aninhado é achatado por ponto (`valid.from`), e a lista vira texto, com os itens separados
  por `; `.
- **Os formatos.** O `xlsx` tem uma aba por grafo de origem e, por último, a aba comparativa. A aba do grafo leva o
  nome do arquivo sem `.kg.yaml`, com os caracteres que o Excel recusa trocados, cortado em 31 caracteres e com um
  sufixo quando dois nomes empatam. O apóstrofo na ponta sai, e `History`, nome que o Excel reserva, ganha um `_`. A
  aba comparativa é ordenada pelo `--group-by <campo>` e se chama `Por <campo>`, ou se chama `Todos` sem ele (`By
  <field>` e `All` na saída em inglês). O número é ordenado pelo valor, o texto em ordem natural, e o nó sem o campo
  vem por último. Desde a 4.74.0, no `xlsx` a célula é numérica quando o valor é um texto que casa com o decimal do
  contrato (`"340.00"`, `"-5"`), com as casas do próprio texto no formato da célula (`0.00` para `"340.00"`, `0.000`
  para `"0.105"`), e a planilha soma. O resto segue texto: o número YAML (`340.00` sem aspas, já lido como `340.0`),
  `"1,5"`, `"1e3"`, o texto com zero à esquerda na parte inteira (`"007"`, `"00123"`, um código que perderia os zeros), o decimal com mais de 15 dígitos significativos (o que o Excel guarda) ou com mais de 30 casas (o
  que o formato de número do Excel mostra) e a lista, como `tiers`, que é uma célula de texto só. O `csv` leva a aba
  comparativa, com a fórmula neutralizada por um apóstrofo, como no pacote. O `json` tem schema próprio,
  `kg-ssot.audit-profile/1` (`spec/audit-profile.schema.json`). O `human` também vale. Os mesmos grafos dão os mesmos
  bytes.
- **Falha fechada, e recusa o que não faz sentido.** O grafo que cita a chave do perfil e reprova no MUST dá rc 2, como
  no pacote, mesmo quando a falha derruba o próprio nó (um id duplicado). Duas chaves que caem na mesma coluna, como
  uma `"a.b"` literal ao lado de uma `a: {b: …}` aninhada, dão rc 2 em vez de perder uma delas. `--questionnaire`,
  `--column`, `--as-of` e `--fail-on-gap` dão rc 2 com `--view profile`. O mesmo vale para `--profile` ou `--group-by`
  sem `--view profile`, e para um `--group-by` que não é coluna do perfil. O grafo que não se lê dá uma planilha
  parcial, rc 1 e uma linha `UNREADABLE` no stderr.

## `kg_trace.py`: o trace que não resolve (4.25.0)

O `trace:` de um nó diz onde mora o "porquê" dele. O leitor confere que ele está lá, nunca que ainda aponta para algo:
o leitor não toca o disco, então roda em qualquer lugar, inclusive em JavaScript. Um `trace:` que aponta para um
arquivo movido ou renomeado passa no gate e engana quem volta a ele. Esta ferramenta confere a âncora a partir da raiz
do repositório, como o `kg_criterion.py` confere um `sha256`.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root .
python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root . --external-root memory/ --format json
```

- **O que ele lê.** Os `.kg.yaml` e `.kg.json` que o git rastreia sob a raiz, fora do vendor, de `docs/materials/` e
  das pastas de fixture (`fixture/`, `fixtures/`, `__fixtures__/`, `testdata/`, `__snapshots__/`, em qualquer nível). O
  `--exclude` soma padrões, e o `--no-default-excludes` tira os padrões. Um trace que não é texto conta como
  `not_text`; um nó com id repetido ou fora de texto, que o gate já reprova no MUST, não é lido aqui. Se os seus grafos
  ancoram numa pasta de fora do repositório (a memória de uma sessão), o check fica vermelho até que você a declare com
  `--external-root`. Sem nenhum grafo lido, ele avisa.
- **O que é julgado.** O texto do trace até o primeiro `:`, `#` ou `?` (`arquivo:linha`, `arquivo#seção`, uma
  query), sem as aspas e os `<>` em volta e sem o prefixo `kg-node://` do esquema do contrato (desde a 4.54.0), e só
  quando parece caminho do repositório. O alvo que só resolve normalizando (`docs//x`, `docs/./x`) não é lido. Fora de julgamento, e contados à parte, nunca em silêncio:
  - `absolute`: um caminho absoluto ou uma URL (outra máquina ou rede);
  - `external_root`: um prefixo que você declara com `--external-root` (uma pasta que mora fora do repositório);
  - `not_path`: um caractere fora de `[A-Za-z0-9_./-]` (um comando, prosa), um nome sem barra (palavra solta, chave de
    configuração), ou o primeiro segmento com ponto e sem começar por ponto (um hostname, `support.example.com/...`).

  Um nome sem barra só entra quando é um arquivo rastreado na raiz do repositório com o nome exato (`ARCHITECTURE.md`), e
  nenhum arquivo de mesmo nome fica ao lado do grafo nem na pasta pai dele. `./x` e `x` são o mesmo alvo.
- **Onde resolve.** Na raiz do repositório, na pasta do grafo ou na pasta pai do grafo (esta só quando o grafo não está
  na raiz). Um alvo que sai da raiz (`../irmão/x`) não resolve: o clone do CI não o tem.
- **Saída e rc.** Cada alvo que não resolve é `integrity.trace-target-missing`. `--format json` dá `kg-ssot.trace/1`
  (`spec/trace.schema.json`). Desde a 4.25.1 ele lista também `resolved_targets`: para cada trace que resolve, o
  arquivo e o id do nó, o alvo julgado, o `path` do que o check viu existir, relativo à raiz e com os links seguidos
  (para que um link seguido de `..` não aponte para outro arquivo), e o `kind`, `file` ou `dir`, que é o que um índice
  de leitura precisa. Quando o trace passa por um link, o `path` é o destino real, não o texto (no Windows o sistema resolve o `..` no
  texto antes do link, e `link/../x` é julgado como `x`); o trace que cai na
  própria raiz é o diretório `.`; o `path` nunca termina em barra, nem no diretório (o `kind` diz que é um); e o `path` guarda a caixa que o sistema de arquivos devolve. O campo é aditivo, e a saída da 4.25.0 segue válida. rc 0 quando todo trace
  julgado resolve, 1 com um alvo faltando ou um grafo que não se lê,
  2 com entrada quebrada, e 3 quando nenhum grafo foi lido (desde a 4.27: o corpus vazio não é "todo trace resolve"
  para um CI que só olha o rc). Estas regras vêm do resolvedor de um adotante medido em milhares de traces; cada corte foi
  pago por um falso positivo.

### O locator JSON (4.35.0)

Quando um nó aponta para dentro de um arquivo JSON, o `provenance.locator` dele pode ser um JSON Pointer em forma de
fragmento (`#/color/brand/primary`, RFC 6901), e o `kg_trace check` o segue dentro do arquivo. Assim, um token ou uma
chave que some do JSON é pego, e não só o arquivo.

- **O que é julgado.** Um `provenance.locator` que é `#` ou começa com `#/`, contra um arquivo `.json` do repositório: o
  caminho do `provenance.source` quando ele é caminho do repositório, senão o do `trace:`. Um caminho de fonte que não
  existe mais já é `integrity.trace-locator-missing`: o locator nunca é julgado em outro arquivo. Na fonte, um nome
  solto com extensão (`tokens.json`) é caminho, porque a fonte não é prosa; uma fonte que sai da raiz do repositório
  (`../x.json`) é contada como `outside_root`, sem julgamento. O fragmento perde o
  percent-encoding, depois `~1` vira `/` e `~0` vira `~`; objeto se segue por chave e lista por índice decimal sem zero à
  esquerda.
- **Não julgado, contado:** o locator que não é ponteiro (`not_pointer`), a fonte por URL ou caminho absoluto
  (`absolute`) e o ponteiro sem arquivo `.json` do repositório para ler (`no_json_file`).
- **Saída e rc.** O ponteiro que não resolve é `integrity.trace-locator-missing`, e o JSON que não se lê é
  `integrity.trace-locator-unreadable`; os dois dão rc 1. A saída JSON ganha `locators`, aditivo e fora do `required`,
  então a saída da 4.25 segue válida. Ponha o caminho também no `trace:`: é ele que diz que o próprio arquivo sumiu.

### O locator pelo esquema, e o hash da fonte (4.37.0)

Quando um nó declara `provenance.scheme` ou `provenance.sha256` (contrato v4.17), o `kg_trace check` abre a fonte e os
confere.

- **A fonte.** O arquivo do repositório que o `provenance.source` nomeia ou, com `--with PREFIXO=PASTA`, o arquivo que
  uma URL nomeia no commit da URL (`<prefixo>/<commit>/<caminho>`), lido de um clone local do outro repositório com
  `git show`. A pasta tem de ser a raiz de um clone git, e a referência da URL, o nome de um commit: o commit que o
  clone não tem, ou a pasta que não é a raiz de um clone, é `missing_source`, e o nome de branch ou de tag (`main`,
  `HEAD`) é `unpinned`, porque anda. Uma fonte fixada nunca é conferida contra outra versão. A URL sem `--with` que
  case é contada como `absolute`.
- **O hash.** O `provenance.sha256` contra o conteúdo da fonte como o git o guarda: o arquivo rastreado e sem mudança
  desde o índice é lido do blob, então um checkout que troca as quebras de linha (`core.autocrlf`, o padrão do git no
  Windows) dá o mesmo hash que no Linux, e o mesmo de `git show <commit>:<caminho> | sha256sum`. O arquivo com
  mudança, ou fora do git, é lido do disco. A diferença é `integrity.trace-sha256-mismatch`, a fonte mudou depois de
  lida.
- **O locator.** `text` (o intervalo de linhas ou de caracteres existe, com os caracteres em code points e cada quebra
  de linha contada como um, como pede a RFC 5147), `csv` (a linha, a coluna ou a célula existe, a coluna da célula
  contra a linha dela), `quote` (o texto exato aparece, com os espaços em sequência contados como um), `kg-node` (o nó
  existe no grafo) e `json-pointer` (ele resolve numa fonte `.json`, nas duas formas da RFC 6901). Fora do alcance é
  `integrity.trace-locator-out-of-range`; a citação que não está lá, `integrity.trace-quote-missing`. Não julgado, e
  contado, nunca como ok: `pdf`, `media`, `html` e, desde o v4.31, `receipt` (`form_only`, julgados pela forma no schema), o locator fora da
  gramática do esquema, o scheme fora da tabela ou o `sha256` fora da forma (`malformed`, que o schema já alerta), o
  JSON Pointer numa fonte que não é JSON (`not_json`) e a fonte que não é UTF-8 (`not_text`). O ponteiro julgado aqui
  não é julgado de novo em `locators`; o que não pôde ser julgado aqui (a fonte que sumiu, a âncora no `trace:`)
  segue julgado lá, como na 4.35.0.
- **Saída e rc.** Cada falha dá rc 1. A saída JSON ganha `schemes`, aditivo e fora do `required`.

```bash
kg-trace check --root . \
  --with https://github.com/acme/core/blob=../core
```

### O hash de um nó citado, e o `digest` (4.38.0)

Com `scheme: kg-node`, o `provenance.node_sha256` (contrato v4.18) é comparado com o hash canônico do nó citado, lido no
commit fixado: a diferença é `integrity.trace-node-sha256-mismatch`, e a saída JSON conta `node_sha256_checked`. Uma
mudança em outro nó do mesmo arquivo não mexe nele. O `kg_trace.py digest ARQUIVO#ID...` imprime o hash a registrar; o
leitor JavaScript exporta `nodeCanonical(doc, id)`, a mesma string canônica, para o SHA-256 da plataforma. O hash cobre o nó citado inteiro, `verified_at` incluído, então recarimbar o nó citado
derruba as pontes para ele, e é para isso que ele serve. O nó citado que se repete, ou que não tem forma JCS (um número
de valor inteiro fora de ±(2^53−1)), não tem hash a conferir e conta como `not_canonical`. Quando a ponte leva os dois
hashes, o `sha256` do arquivo é conferido antes e a mudança num vizinho ainda a derruba: numa ponte `kg-node`, deixe só
o `node_sha256`. O `digest` lê a árvore de trabalho sob a raiz; para uma fonte fixada, leia antes o arquivo no commit
(`git show <commit>:<caminho>`).

```bash
kg-trace digest docs/graph/seals.kg.yaml#D_RETRY_POLICY
```

Com `--format json` (4.39.0), o `digest` devolve `kg-ssot.digest/2` (`spec/digest.schema.json`; `/2` desde a 4.40.0):
um resultado por referência, com o `node_sha256` e o `status` `ok`, `not_found`, `file_missing`, `unreadable` ou
`no_canonical_form`, e o mesmo código de saída do texto. O `node_sha256` vem com `ok` e é null nos outros. Desde a
4.40.0, o arquivo que não existe sai `file_missing` (no texto, `ARQUIVO AUSENTE`), e o que não é UTF-8 sai
`unreadable` com o `code` `encoding.not-utf8` (ou `io.unreadable`, quando existe e não se lê): cada um é resultado
da própria referência, e o lote segue. Desde a 4.39.1, o grafo que não parseia sai `unreadable`, com o `code` do leitor, e não mais
`not_found`: o nó não foi procurado, então não está ausente. Leia o valor pelo campo, em vez de partir a linha de texto. Só a chamada quebrada para o lote antes de qualquer
resultado, nos dois formatos, com rc 2: um caminho fora da raiz, ou uma referência sem `ARQUIVO#ID`.

### O checador de projeção (`kg_trace.py projection`, 4.35.0)

Uma página de contexto em Markdown (negócio, técnico, design) pode declarar que é projeção de grafos: o
`projection_of` do frontmatter lista os grafos, e a página cita ids de nó entre crases. O checador torna essa
disciplina verificável.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_trace.py projection --root .
python3 -I -B vendor/kg-ssot/tools/kg_trace.py projection --root . --with https://github.com/acme/core/blob=../core
```

```yaml
---
projection_of:
  - docs/graph/product.kg.yaml
  - https://github.com/acme/core/blob/<sha>/docs/graph/core.kg.yaml   # outro repositório, fixado no commit
projection_ignore:   # nomes entre crases que não são id de nó
  - BUILD_TOKEN
---
```

- **O que é lido.** Todo `.md` rastreado cujo frontmatter tem `projection_of` ou `kg:`, ou as páginas que você
  nomear. A página nomeada sem nenhum dos dois conta como `no_projection`; na varredura, o frontmatter sem eles nem é
  lido.
- **O que conta como id citado.** Texto entre crases na forma de id (`D_ALGO`, `E_X_1027`), na prosa ou dentro de um
  bloco de código. Um id em texto corrido, fora de crases, não é lido; uma página que declara `projection_of` e não
  cita id entre crases sai em `uncited`, com um aviso, porque nada foi conferido. As palavras do próprio
  contrato (tipos de aresta como `TRACES_TO`, valores de enum) e os nomes do `projection_ignore` são contados à parte.
- **Quatro baldes.** `resolved` (num grafo do `projection_of`); `elsewhere` (só em outro grafo do repositório: aviso,
  não reprova); `outside` (o `projection_of` nomeia por URL um grafo de outro repositório que o `--with` não leu: não
  julgado, contado); `missing` (`integrity.projection-id-missing`).
- **A página fiel (4.47.0).** A página que declara `projection_faithful: true` no frontmatter tem cada bloco de prosa
  cobrado: o parágrafo ou o item de lista com oito palavras ou mais, fora de código, título, tabela e citação, tem de
  citar entre crases um id de nó que resolve num grafo do `projection_of` (o id do `projection_ignore` ou de outro
  grafo não conta), ou estar sob um título que cite um. O bloco que não cita entra em `unanchored`
  (`integrity.projection-unanchored`, com a linha e os 120 primeiros caracteres) e reprova (rc 1). Confere que a citação está lá, não que a frase
  se apoia no nó: isso segue sendo leitura humana. Um valor que não é `true` nem `false` é entrada quebrada (rc 2).
  Medido neste repositório antes da regra: 363 de 878 blocos das 44 páginas de projeção não citam nada, e por isso a
  regra é opcional por página.
- **O nó citado que os grafos trocaram (4.46.0).** O id que resolve só em nós `superseded` ou `refuted` dos grafos do
  `projection_of` entra também em `superseded_cited`, com aviso: a página se apoia no que o grafo trocou ou derrubou.
  Se um desses grafos tem o id vivo, não há aviso. O rc não muda, e a chave é aditiva na `kg-ssot.projection/1`.
- **`--with PREFIXO=PASTA`** lê esse outro grafo de uma pasta local, no commit da URL quando a pasta é um repositório
  git que o tem, como no `kg_query --chain`. Uma URL que o `--with` cobre e que não se lê (ausente no ref, fora de
  UTF-8, que não é grafo) é erro de grafo (rc 1), nunca `outside`. Um grafo lido da árvore de trabalho, porque o ref da
  URL não está naquela pasta, sai em `unpinned`, com um aviso.
- **A página com `kg:` também declara a projeção (4.60.0, o candidato 15 da decisão da v5).** A chave `kg:` com que uma
  migalha ou um resumo diz de que grafo nasceu é lida como `projection_of` daquele grafo: a página com `kg:` e sem
  `projection_of` é conferida, e conta em `kg_pages`. O valor é um caminho, uma lista, ou um caminho seguido de
  comentário (`kg: docs/graph/x.kg.yaml — de onde isto veio`): o texto é partido em espaço, vírgula e ponto e vírgula,
  e no `](` de um link Markdown, aspas, parênteses e pontuação final são cortados, e os pedaços que terminam em
  `.kg.yaml` ou `.kg.json`, caminho ou URL, são os grafos; o resto é comentário, inclusive outra URL. Um comentário com
  `: ` quebra o YAML: ponha o valor entre aspas. Ali nada reprova, para o que passava seguir passando: o id que não
  resolve em nenhum grafo do `kg:` vai a `kg_missing`, e o `kg:` que não nomeia grafo, ou nomeia um que não se lê, vai a
  `kg_unresolved`, os dois avisos. Desde a 4.62.0, a página do `kg:` que não cita id vai a `kg_uncited`, e o id dela que mora em outro
  grafo, ou fica sem veredito porque um grafo do `kg:` não foi lido, vai a `kg_elsewhere` e `kg_outside`, e o id dela
  que resolve só em nós `superseded` ou `refuted` vai a `kg_superseded_cited`, também avisos: `uncited`, `elsewhere`,
  `outside` e `superseded_cited` ficam só com as páginas do `projection_of`. Na varredura, a página que só o `kg:` traz, com frontmatter que não se lê, corpo fora
  de UTF-8, ou `projection_ignore` que não é lista ou `projection_faithful` que não é booleano, vai a `kg_broken`, aviso,
  e não é conferida: antes, a varredura a pulava com rc 0. Com as duas chaves,
  vale o `projection_of`, e o grafo do `kg:` que ele não lista vai a `kg_mismatch` (aviso; o `kg:` contido no
  `projection_of` não avisa). O `projection_faithful` só vale com `projection_of`. Para a página reprovar no id que
  falta, declare `projection_of`. Medido em 2026-11-30: no primeiro adotante, 173 páginas com `kg:` e sem
  `projection_of` (1 página declarava `projection_of`), 132 ids em `kg_missing` em 54 páginas e 8 `kg:` que não
  resolvem, rc 0 antes e depois; neste repositório, 25 páginas assim, 5 ids em `kg_missing` e 3 em `kg_unresolved`, rc
  0 antes e depois. É heurística: um nome entre crases que não é nó (uma variável de ambiente, um token) também cai em
  `kg_missing`; liste-o no `projection_ignore`.
- **Saída e rc.** `--format json` dá `kg-ssot.projection/1` (`spec/projection.schema.json`). rc 0 sem `missing`, sem `unanchored` e com
  todo grafo do `projection_of` lido; 1 caso contrário; 2 entrada quebrada (frontmatter que não se lê, `--root` que não
  é pasta).

### As fontes ausentes: `--strict-sources` (4.44.0)

A fonte com `provenance.scheme` ou `provenance.sha256` que não está lá, no repositório ou no commit de uma URL lida com `--with`,
é contada em `skipped.missing_source`, e o `check` segue dando rc 0: isso fica, por compatibilidade. O `--strict-sources` lista cada
uma (`FONTE AUSENTE`) e dá rc próprio, o 4, depois de qualquer achado de rc 1, e a saída JSON é o `kg-ssot.trace/2`, com
`schemes.missing_sources`. A fonte sem nenhum dos dois não se julga, com ou sem a opção, e isso inclui a URL com commit e sem hash:
para comparar essas, use o `kg_refs.py pins`.

Desde a 4.49.0, dentro de um repositório git, a fonte só é lida quando o git a rastreia, e o que se lê é o blob dela no
índice, nunca o disco: a edição local não é julgada até o `git add`, e o arquivo rastreado reescrito no disco (um segredo no
lugar do placeholder) é julgado pelo conteúdo versionado. O `sha256` a citar é o do blob (`git show :<caminho>`), como na
4.48.0, não o de um checkout com `autocrlf`. A fonte que não está no índice é `missing_source`, exista ou não
o arquivo no disco (o arquivo citado sem `git add`, o gerado ou o ignorado); o arquivo de um submódulo não baixado, ou o link
rastreado que sai da raiz ou aponta para dentro do `.git`, conta em `schemes.skipped.untracked` e nunca é lido; o caminho com
segmento `.git` em qualquer caixa, ou com segmento `.` ou `..`, conta em `outside_root`. O locator JSON alcançado pelo `trace:` segue a mesma regra. A chave `untracked` só
aparece quando passa de 0, então a saída sem nenhum segue válida no schema da 4.48. Fora de um repositório git, lê-se o disco,
como antes.

O `provenance.source` na forma `repo#id@commit` não se lê aqui, e quem o compara é o `kg_refs.py pins`. Quando a forma ocorre, com ou
sem a opção, ela é contada numa linha própria da saída humana e em `schemes.repo_refs`, e a saída JSON é o `kg-ssot.trace/2`. Um
corpus sem essa forma e sem a opção recebe o mesmo `kg-ssot.trace/1` de antes.

O `provenance.source` ou o `trace` que é o marcador na forma, `private-cite:` e 22 a 43 caracteres base64url e nada
mais (contrato v4.22, desde a 4.51.0), cita um nó de repositório privado e é declarado não conferível. Nunca é lido, nunca conta como ausente e nunca vai à rede, com ou sem
`--strict-sources` ou `--with`; o locator de um nó com a fonte privada é dessa fonte e não é julgado contra o `trace`. A
saída JSON conta as fontes em `schemes.private_cite` e os traces em `skipped.private_cite`, cada um só quando acima de 0,
para a saída sem nenhum continuar válida no schema da 4.50; a saída humana lhes dá uma linha própria. Só o marcador na
forma sai da conferência: o valor que começa com `private-cite:` e está fora da forma (um id curto, um espaço no fim, um
nome de repositório) é conferido como fonte ou trace comum e, por não nomear arquivo, conta como ausente (o
`--strict-sources` dá rc 4, e o `kg_gate.py --sources` reprova). A forma não prova aleatoriedade nem unicidade; o id
vem do `private-cite-id`. O `kg_trace.py private-cite-id` imprime um marcador novo,
`private-cite:` e 22 caracteres base64url do `secrets.token_urlsafe(16)`; rode-o uma vez por citação. O
`kg_gate.py --sources` também não reprova pelo marcador.

No `trace`, e só ali, o marcador pode levar o fragmento do nó citado: a regra selada da prosa troca só o nome do
repositório, então um trace `planos#D_PLANO_1112` vira `private-cite:Qm3x7Rk2vTz9LpWc4HnYa8#D_PLANO_1112`, contado em
`skipped.private_cite` e nunca como ausente. Depois do `#` só vai o id do nó, na forma de id do contrato (`^[A-Za-z][A-Za-z0-9_]*$`: `D_PLANO_1112`, `D_ponte_de_planos`, `REUNIAO`, `Q1`); o caminho, o commit e o nome de arquivo ficam na tabela privada. Um trace cujo fragmento traz `/`, `.`, `:`, `#`, `@` ou espaço conta como ausente, de forma ruidosa (`#docs/planos.md`, `#da53ec3:docs/x.md`, `#C_X#D_Y`). Um hash de commit sozinho ou uma palavra solta é id válido e não se distingue, então o id do nó depois do `#` é público: ele não deve nomear assunto, arquivo, caminho ou commit privado. No
`provenance.source` e no `provenance.locator`, o marcador é o valor inteiro: o caminho mora na tabela privada, e
`private-cite:<id>#...` ali está fora da forma e conta como ausente.

## `kg_refs.py`: as citações entre repositórios (4.44.0)

Quem cita este nó, antes de você apagá-lo? E o que mudou no que você cita? A citação fixada segue válida no commit dela, e por
isso nada avisa o grafo que cita. Esta ferramenta pergunta, sobre uma lista que você declara, e é consulta, não alarme: **a
mudança nunca altera o código de saída**, e nenhuma opção faz isso.

```bash
kg-refs cited-by billing:D_LIMIT --repo billing=../billing --repo platform=../platform
kg-refs cited-by billing:D_LIMIT --repo billing=../billing --repo platform=../platform --at billing=abc1234  # um estado anterior
kg-refs pins --repos repos.txt --ignore '*' --format json
kg-refs pins --repos repos.txt --drift  # também o que andou em cada nó citado desde a base dele
```

A lista é o `--repo NOME=PASTA`, repetível, ou o `--repos ARQUIVO`, com um `NOME=PASTA` por linha (`#` comenta, e a pasta relativa
parte do arquivo). Sem lista, a ferramenta recusa (rc 2): não adivinha repositórios. Um apelido é mais um nome para a mesma
pasta: quando os seus grafos escrevem um repositório de dois jeitos, repita o `--repo` (`--repo billing=../billing --repo
billing-old=../billing`), e os dois nomes dão no mesmo clone, lido uma vez. O `--known NOME`, repetível, declara a sua rede, com pasta
ou sem: o nome que também tem pasta na lista está simplesmente coberto, com o dono escrito ou não. A pasta é lida só pelos objetos do git, no `HEAD` ou no commit do `--at`, sem rede e sem a árvore de trabalho, e por isso
o que você não commitou não conta. Os grafos seguem as regras de arquivo do `kg_query` (o vendor e as fixtures ficam de fora;
`--exclude`, `--no-default-excludes`). Só os campos de nó são lidos.

**As formas lidas**, em qualquer campo de nó:

| Forma | Exemplo |
|---|---|
| URL, inclusive `raw` | `https://host/dono/repo/blob/<commit>/caminho.kg.yaml#ID` |
| Dono e repositório | `dono/repo@<sha>:caminho` |
| Repositório e commit | `repo@<sha>:caminho#ID`, ou `repo@<sha>#ID` |
| Repositório, caminho, commit | `repo:caminho@<sha>#ID` |
| Sem caminho | `repo#ID@<commit>`, com o `provenance.node_sha256`, se houver |
| Fonte e locator | `provenance.source` com o commit, e o id no `provenance.locator` |

Sem caminho, o id é procurado nos grafos daquele commit, e dois nós dão `ambiguous`, nunca um palpite. Num arquivo que não é
grafo, o `#` é uma seção, não um id. O id ou o caminho que só aparece na prosa ao lado da citação, e existe naquele commit, fica
marcado `inferred`; o id que existe também no repositório de quem cita não entra: ali ele nomeia o nó de lá. A citação sem commit (uma branch na URL, `repo:caminho`)
não se compara, e é contada em `unpinned`.

**O `cited-by REPO:ID`** lista cada campo que cita, com a forma e a `certainty`: `explicit` (uma citação do nó, ou uma aresta no
repositório dele), `same_repo` ou `by_id` (uma menção pelo id), `local_homonym` (uma menção, e o id existe também onde ela está
escrita, e pode nomear o nó de lá), e `contains_file` (uma citação do arquivo inteiro que contém o nó, no estado lido). A citação do
mesmo id em outro repositório da lista é contada em `elsewhere`; a menção ao lado da citação de outra coisa segue sendo menção. Todo
commit fixado de uma citação do nó ou do arquivo dele se confere. O `target.found_in` vazio quer dizer que o nó não está naquele estado: o `--at` lê um anterior, e quem cita continua aparecendo.

**O `pins`** compara cada citação, no commit fixado, com a ponta, e não esconde nada: o `summary.groups` só diz o que olhar
primeiro, com `gone` e `status` no alto, e o `file` aparece como o resto. O `--from REPO` lista só as citações escritas naquele
repositório, e o `--status gone,changed` lista só esses status. Os dois só recortam a lista, e dizem isso numa linha: a varredura, o
`summary` e o rc seguem os da lista inteira. As arestas do nó se comparam no repositório inteiro, nos dois commits: a aresta que outro
grafo acrescenta, como um `REFUTES`, dá `changed edges`, e o nó que mudou de lugar dá `same`, mesmo quando uma aresta passa a escrevê-lo
como `caminho#ID` ou fica no grafo de onde ele saiu.

| Status | O que quer dizer |
|---|---|
| `same` | Igual: nada mudou no nó ou no arquivo, mesmo que ele tenha mudado de lugar (`moved_to`) |
| `changed` | Mudou, com as `classes`: `status`, `text` (a mudança só de espaço fica aqui, não em `stamp_only`), `edges`, `other`, `file` (a citação de um arquivo sem nó), `stamp_only` (só o `verified_at` e os campos do eixo dele). O nó traz também o `current_status`, o status dele hoje |
| `gone` | Sumiu: não está na ponta |
| `ambiguous` | Mais de um nó tem o id, no commit ou na ponta; `candidates` os lista |
| `unchecked` | Não conferido, com o `reason`: `commit_missing`, `tip_behind_pin` (a ponta local é mais velha que o commit fixado, e comparar acusaria na direção errada), `no_access` (a forma `repo#ID@commit` de um repositório que conta e não tem pasta aqui), `no_target` (o repositório inteiro naquele commit, sem id nem caminho ao lado que exista lá), `path_absent_at_commit`, `id_absent_at_commit`, `hash_mismatch_at_commit`, `no_graphs` (um nó de um repositório sem grafo na ponta, ou um arquivo que sumiu de uma ponta sem grafo com o commit fixado fora do histórico dela, o que não prova nada sobre nenhum dos dois), um grafo que escreve o id e não se lê, no commit ou na ponta (`graph_unreadable_at_commit`, `graph_unreadable_at_tip`), ou objetos que faltam ali, como num clone parcial, e por isso ninguém sabe qual grafo escreve o id (`objects_missing_at_commit`, `objects_missing_at_tip`). Um grafo que não se lê e não escreve o id não muda nada |

O `relation` diz como o commit fixado se liga à ponta: `on_history`, ou `apart` (fora do histórico dela, como depois de um rebase,
e mesmo assim comparado). O hash é o `node_digest` do `kg_trace.py digest`.

**`pins --drift`** acrescenta o que andou em cada nó citado desde a base da citação, duas coisas que o `changed` não vê: a data de
revisão do grafo que contém o nó, que mora no `meta` dele e não no nó, e uma entrega, que chega ao nó como uma aresta nova, como um
`SUPPORTS`, sem mudar o status dele. A saída é `kg-ssot.refs/2`: o `/1` mais um bloco `drift`, e todo o resto, o rc inclusive, sai
como sem a opção (consulta, não alarme). Sem o `--drift`, a saída segue `kg-ssot.refs/1`, byte a byte.

| Campo | Significado |
|---|---|
| `base` | O commit fixado (`source: pinned`). Na citação sem commit, inclusive a forma `repo#ID`, lida só com o `--drift` e só de um nome da lista, o estado da linha principal (first-parent) do repositório citado no fim do dia `verified_at` do nó que cita, em UTC: o último commit dela com a data de committer até ali (`source: verified_at`). O caminho pelo primeiro pai deixa de fora os commits de um ramo que foi mergeado na linha principal depois. Não é o reflog: quando a linha principal recebeu por fast-forward um merge feito dentro de um ramo (como faz o `git pull` em modo merge), o primeiro pai é o ramo, e a base pode ser um commit que a linha principal nunca teve, com um `delivered` ou um `review_moved` falso. Fixar o commit na citação (`repo#ID@commit`) evita esse limite |
| `review_moved` | O `meta.review_after` do grafo do nó citado, `from` a base `to` a ponta, quando mudou; `null` quando é o mesmo. Movido inclui o grafo da base sem `review_after` (`from: null`) e o nó que agora está noutro grafo (`graph_changed: true`, com `path_at_base` e `path_at_tip`). O nó que trocou de grafo com a mesma data dá `review_moved: null`: a troca de grafo aparece só no `path_at_base` e no `path_at_tip`, que toda linha conferida traz |
| `delivered` | As arestas que chegam ao nó na ponta e não chegavam na base, com `edge_type` e `from` (arquivo e id), uma por arquivo quando o mesmo id de origem mora em dois arquivos. Um arquivo que perdeu a aresta conta como a origem que trocou de arquivo só quando o nó de origem sumiu dele na ponta; se o nó continua lá, o arquivo novo é entrega, de um homônimo. Qual arquivo novo é a troca se decide pelo `node_digest` do nó de origem, o igual ao do nó que saiu (dois candidatos com o mesmo digest: o empate também cai na ordem de caminho); sem casamento, como último recurso, os primeiros arquivos novos pelo caminho são a troca. Um grafo que não se lê na ponta conta como ainda tendo o nó, e na dúvida o arquivo novo é entrega: as do grafo dele e as externas que o escrevem como `caminho#ID`, lidas no repositório inteiro como o `changed edges` as lê |
| `status` | `checked`, ou `unchecked` com o `reason`: `no_verified_at`, `verified_at_not_a_date` (também a data impossível, como `2026-13-45`), `no_commit_by_verified_at` (o repositório não tem commit até aquele dia), `no_node_id` (a citação de um arquivo, não de um nó), `commit_missing`, `repo_unreadable`, `tip_behind_base`, `id_absent_at_base`, `id_absent_at_tip`, `many_at_base`, `many_at_tip`, ou um grafo que escreve o id e não se lê (`graph_unreadable_at_base`, `graph_unreadable_at_tip`, `objects_missing_at_base`, `objects_missing_at_tip`) |

O `drift.summary` conta toda citação, quantas se conferiram, quantas têm a revisão movida, quantas têm aresta nova chegando, e as
não conferidas por motivo. O `--from` recorta o `drift.citations` como recorta o `citations`; o `--status` não toca no bloco. A
saída humana lista só as citações com algo que andou, e depois o resumo. A citação em prosa, fora das formas acima, segue sem
leitura.

**A cobertura é a regra central, porque resposta vazia não prova ausência.** Toda saída traz `scanned` e `not_scanned`, com o
motivo, e o `rc` repete o código de saída:

| rc | Quando |
|---|---|
| 0 | A varredura da lista declarada foi completa, e todo citado foi conferido |
| 2 | Erro de uso, inclusive sem lista |
| 3 | Parcial: pasta ausente, que não é a raiz de um clone, ou sem o commit; nenhum grafo lido onde era preciso (`no_graphs`: as regras de arquivo tiraram todos, com `--exclude '*'` ou só `fixtures/`; o `--at` leu um estado sem nenhum; o repositório do alvo do `cited-by`, ou um que o `pins` cita por um nó, não tem nenhum; ou a varredura inteira não tem nenhum; o membro comum da lista, não citado ou citado só por um arquivo, sem grafo nenhum não é parcial, e fica em `scanned` com `graphs: 0`); commit ou grafo que não se lê; commit fixado ausente, em qualquer forma (num clone raso, `detail: shallow`); um repositório do `--known`, que não tem pasta; ou nome citado com commit que não está na lista |
| 4 | Só no `pins`, numa varredura completa: algo `ambiguous` ou `unchecked` |

O nome fora da lista só conta com commit. Com caminho ou id, como em `billing@<sha>:caminho`, é um repositório. O `nome@<sha>` sozinho
precisa de um dono na frente (que não seja um ponto nem um remoto, como em `origin/main`) ou de um hífen no nome, e por isso `53@<sha>` e
`tools@<sha>` são só texto. Daí há três caminhos. Sem opção nenhuma, ele entra em `not_scanned`, o caminho seguro: você fica sabendo quem
não leu. Com o `--known`, só a lista e os conhecidos contam no rc: o resto vai a `mentioned_undeclared`, com a contagem, e cada citação
com id vai a `outside_citations`, com quem cita, o campo e o id, sem mudar o rc. O `--ignore NOME` tira o nome falso, e aceita glob; o
`--ignore '*'` declara a lista completa. A cobertura vence o rc 4. Num corpus com citações do repositório inteiro (`repo@<sha>` sem
alvo), o `pins` dá rc 4 por elas.

A saída humana põe primeiro, em bloco próprio, o que a lista declarou e falhou, e os nomes de fora numa linha com a contagem; os
nomes estão no JSON.

**O limite: acha citação errada, não citação que falta.** Lê o que os grafos escreveram, nas pastas da lista. A afirmação de
ausência que não cita nada não aparece, nem a citação fora de um campo de nó, num comentário ou num arquivo que não é grafo. Não
diz nada de um repositório de que você não tem a pasta, e não foi testado por um terceiro sem acesso a elas. Não faz ninguém
rodá-lo. O servidor MCP não o tem: ele lê outras pastas.

Mais cinco limites, para você não ler na resposta mais do que ela diz:

- **Dois homônimos na outra ponta da aresta contam como um.** Essa ponta se compara só pelo id, e por isso a aresta do nó que passa a
  apontar, ou deixa de apontar, para um nó de mesmo id em outro arquivo não muda o veredito do nó.
- **Um membro comum na branch errada parece um membro sem grafo.** Ele fica em `scanned` com `graphs: 0` e rc 0: olhe o `scanned` se esperava
  grafos ali. Só o repositório do alvo e o `--at` dão rc 3 por isso.
- **A identidade é só pelo nome.** Um fork com outro dono e o mesmo nome de repositório dá na pasta daquele nome; a ferramenta
  compara commits, não confere o dono.
- **Vazio com rc 0 quer dizer entre os listados.** É uma resposta completa sobre a lista que você declarou, não sobre o mundo. O rc 0
  não diz nada de um repositório fora da lista, ou que você tirou com o `--ignore`. No `cited-by`, o `repo@<sha>` sem caminho e sem id
  também fica de fora, mesmo com o commit ausente: nada o liga ao nó.
- **Um grafo inteiro reordenado sai `changed file`, sem mudar o rc.** A citação do arquivo compara o objeto, e por isso não sabe que
  os nós são os mesmos; a citação do nó dá `same`, porque compara o nó.

## `kg_vector.py`: o modelo e o índice da busca por semelhança (4.26.0)

O `kg_query --semantic` acha o nó quando a pergunta usa outras palavras que não as do label. É opcional: precisa do
extra `vector` (`pip install "kg-ssot[vector]"`, que traz onnxruntime, tokenizers e numpy; no vendor, instale o
`tools/requirements-vector.txt` com `--require-hashes`). Sem ele, o kit roda como sempre, e só o `--semantic` e este
script recusam, com rc 3 e rc 2 e o que instalar. Nada aqui entra em veredito: o contrato, o gate e o `--text` não
dependem do vetor.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_vector.py fetch                 # o modelo, uma vez (cerca de 250 MB)
python3 -I -B vendor/kg-ssot/tools/kg_vector.py index --root .        # o cache, refeito só onde um nó mudou
python3 -I -B vendor/kg-ssot/tools/kg_query.py --root . --text "busca vetorial" --semantic "vale a pena adotar busca vetorial?"
```

- **O modelo** é um arquivo ONNX com a revisão e o sha256 fixados no script (`kg_vector.py models`): o padrão é o
  modelo multilíngue que a bancada mediu (cerca de 50 línguas, 128 tokens). O `fetch` o baixa do Hugging Face para
  `$KG_SSOT_MODEL_DIR` (ou `.cache/kg-ssot/models na pasta pessoal`) e confere o sha256 antes de pôr no lugar; cada carga confere de
  novo, e a consulta nunca vai à rede. Sem rede, ponha os arquivos lá.
- **O texto de um nó** é o label e a narrative, juntos por um espaço; o vetor é a média dos tokens, normalizada. Ele
  reproduz o embedder da bancada: nos 403 nós dela, o menor cosseno foi 0,9999999.
- **O índice** é um cache em `<raiz>/.kg-ssot/vector/<modelo>/index.npz`, com um `.gitignore` que o deixa fora do
  git: um vetor por nó e o sha256 do texto que o gerou, num arquivo só, trocado de uma vez e conferido na carga (forma,
  dimensão, valores finitos, chaves únicas); o índice que não passa na conferência é ignorado e refeito. O nó editado depois do índice não fica com o vetor velho: a consulta o
  embute na hora e o conta em `embedded_now`, e o próximo `index` refaz só o que mudou. Sem índice, a consulta embute
  todo candidato (nos 403 nós da bancada, cerca de 15 s; com o índice, cerca de 2 s). Num corpus de 6.385 nós, o
  primeiro `index` levou cerca de 10 minutos em 8 núcleos, o seguinte 7 s, e uma consulta híbrida com o índice 7 s. Dê
  ao `index` e à consulta os mesmos `--exclude`: o nó que o índice deixou de fora é embutido na hora a cada consulta.
- **No servidor MCP**, o `kg_query` aceita `semantic` quando o servidor tem o extra e o modelo; senão a ferramenta
  responde com um erro que diz o que falta, nunca só com o texto. O servidor não tem índice em disco: ele embute cada
  nó uma vez por processo e guarda o vetor na memória pelo sha256 do texto, então a primeira chamada semântica num
  armazém grande é a lenta.
- **O nó sem texto** (sem label e sem narrative) vai para o fim da ordem do vetor: o vetor de um texto vazio não diz
  nada sobre ele. O pacote MCPB, a imagem GHCR e o pacote npm não levam
  o vetor: ele vem pelo pacote PyPI com o extra, ou pelo vendor com o `tools/requirements-vector.txt`.

rc 0 feito; 2 com entrada quebrada, extra ou modelo ausente, arquivo que não confere, ou download que falhou.

## `kg_prov_export.py`: a proveniência em PROV-O

Exporta um `.kg.yaml` para [PROV-O](https://www.w3.org/TR/prov-o/) em JSON-LD, para quem já usa ferramentas do
ecossistema W3C PROV. Cada nó vira uma `prov:Entity`. Um nó com `provenance` ganha `prov:wasDerivedFrom` apontando
para a fonte e uma `prov:Derivation` cuja atividade carrega o `method`; o `locator` e a `locality` vão como
propriedades `kg:`. Uma fonte que é inteira uma URL http(s) vira a própria IRI; qualquer outra fonte (um caminho, um
comando, duas URLs juntas) vira um nó em branco rotulado, um por texto distinto, para que nós com a mesma fonte
apontem para a mesma entidade.

O contrato não tem campo de autor, e a exportação não inventa um. Dois campos dizem quem responde, e cada um vira um
`prov:Agent`. O `sealed_by` vai como `prov:wasAttributedTo` com uma `prov:Attribution` qualificada (papel
`kg:SealerRole`, com o `sealed_at` como `kg:sealedAt`). O `owner` vai como `prov:wasInfluencedBy` com uma `prov:Influence`
qualificada (papel `kg:OwnerRole`), porque atribuição em PROV implica que o agente participou da geração da entidade, e
o grafo não diz isso do papel que responde pelo nó. Um nó sem esses campos não ganha agente, e a saída dele é a mesma de
antes. Um agente em nó em branco é local a uma exportação: `_:agent0` em duas exportações não é o mesmo agente.

O valor do `sealed_by` sai na saída padrão, e um agente que sela vários nós é um recurso só, ligado a todos eles. Mantenha
um papel ou uma referência (`role:comite-de-mudancas`), não um nome, como em
[Dados pessoais](../../../ADOPTING.pt-BR.md#dado-pessoal-lgpd-e-gdpr).

```bash
python3 -I -B vendor/kg-ssot/tools/kg_prov_export.py \
  vendor/kg-ssot/spec/conformance/fixtures/latest/form/method-vocabulary/valid-method-reading.kg.yaml
```

Trecho da saída, o nó com `provenance`:

```text
   "@id": "urn:kg-ssot:graph:valid-method-reading#EV_A",
   "@type": "prov:Entity",
   ...
   "prov:wasDerivedFrom": {
    "@id": "_:source0"
   },
   "prov:qualifiedDerivation": {
    "@type": "prov:Derivation",
    "prov:entity": {
     "@id": "_:source0",
     "rdfs:label": "Fonte A"
    },
    "prov:hadActivity": {
     "@type": "prov:Activity",
     "rdfs:label": "reading: section 3 of document A"
    },
    "kg:locator": "caso de conformidade"
   }
```

O que ele **não** exporta, de propósito:

- **As arestas, por padrão.** `SUPPORTS`, `REFUTES` e as outras são relações de evidência, e derivação em PROV é
  relação de produção. Exportá-las como `wasDerivedFrom` diria algo que o grafo não diz. Com `--edges`, elas saem de
  outro jeito, descrito abaixo.
- **O carimbo como tempo de geração.** `verified_at` sai como `kg:verifiedAt` (tipado `xsd:date` quando é uma data),
  não como `prov:generatedAtTime`: em PROV, o tempo de geração marca quando a entidade passou a existir, não quando
  foi conferida.

### As arestas, com `--edges`

`--edges` exporta todas as arestas, de `edges` e de `external_edges`, sem perda e sem derivação falsa:

- **Toda aresta vira um recurso `kg:Edge`.** Ele leva `kg:edgeType`, `kg:from`, `kg:to`, o rótulo como `rdfs:label`
  e qualquer outra chave (`trigger`, `x_*`) como `kg:<chave>`, com o nome da chave em percent-encoding, para uma chave `x_` com espaço ainda dar uma IRI válida. Um valor que não é texto vai como JSON, tipado
  `kg:json`. Assim, qualquer tipo, inclusive os da camada domain, volta inteiro a partir do RDF.
- **A ponta externa** (`<caminho>#<id>`) vai como o literal `kg:fromRef` ou `kg:toRef`, porque a IRI de um nó de outro
  grafo depende do `meta.id` daquele arquivo. Uma ponta que não é id de nó válido (entrada que o contrato recusa, como
  um caminho absoluto) também vai como literal, para nunca virar uma IRI quebrada que cada leitor RDF lê de um jeito. Um `from` ausente (o grafo inteiro) vai como `kg:fromGraph true`.
- **Entre dois nós locais, três tipos ganham também uma tripla-padrão:**
  - `SUPPORTS` ganha `cito:supports`, da [CiTO](https://sparontologies.github.io/cito/current/cito.html);
  - `REFUTES` ganha `cito:refutes`;
  - `SUPERSEDES` ganha `dcterms:replaces`, dos [DCMI Terms](https://www.dublincore.org/specifications/dublin-core/dcmi-terms/).

  Os outros tipos não ganham nenhuma, porque a PROV não tem par para nenhum dos três e não se achou termo-padrão para
  o resto.
- **Nenhuma aresta gera `prov:wasDerivedFrom`.**

Sem a opção, a saída é byte a byte a de antes. Antes da release, o mapeamento foi medido em 213 grafos e 9.988 arestas,
contra critérios registrados antes da medição. Todas as arestas voltaram a partir do RDF lido pelo rdflib, e o custo
foi de 1,7 vez o da exportação simples.

### O documento inteiro, com `--full`

`--full` implica `--edges` e exporta também todo campo de cada nó e do `meta`. Assim, o YAML carregado pode ser
remontado a partir do RDF:

- **Todo campo de cada nó vai como `kg:<chave>`,** inclusive os que já saem por outro termo (`label`, `status`,
  `provenance`…). Texto vai como literal simples, e qualquer outro valor (número, booleano, nulo, lista, mapa) vai como
  JSON, tipado `kg:json`.
- **Um recurso `kg:Graph` em `<base><meta.id>`** leva cada chave do `meta` como `kg:<chave>`, e cada chave extra do
  topo (as `x_*`) como `kg:top-<chave>`.
- **Um valor que não cabe em JSON** faz o exportador sair com rc 2, nomeando o campo.

A ordem dos itens e a forma de superfície (aspas, comentários, estilo) não são guardadas. Antes da release, o `--full`
foi medido em 209 grafos, 7.778 nós e 9.906 arestas, contra critérios registrados antes da medição. O YAML carregado
voltou igual a partir do RDF em todos os grafos, e exportar o corpus inteiro do core levou 0,25 s e 19,7 MB num runner
de CI.

Para ler a saída em ferramentas RDF, instale o extra `rdf`: `pip install "kg-ssot[rdf]"` (rdflib) ou, no vendor, o
`tools/requirements-rdf.txt` com `--require-hashes`. Ele fica fora do perfil `gate`, e o exportador em si não precisa
dele. O CI lê com o rdflib a saída `--edges` da suíte inteira e dos grafos do repo, e reconstrói toda aresta só a
partir do RDF:

```python
import rdflib, subprocess
out = subprocess.run(["kg-prov-export", "--edges", "grafo.kg.yaml"], capture_output=True, text=True, check=True).stdout
g = rdflib.Graph().parse(data=out, format="json-ld")
print(len(g), "triplas")
```

O exportador não valida o grafo: rode o `kg_validate.py` antes. `--base IRI` troca o prefixo das IRIs dos nós (o
default é `urn:kg-ssot:graph:`, e cada nó fica em `<base><meta.id>#<id>`); o vocabulário `kg:` mora em
`urn:kg-ssot:vocab#`, fora desse espaço. rc 2 quando o arquivo é ilegível, não é um documento YAML único ou tem
`meta` ou `nodes` fora da forma.

## `kg_migrate.py`: o migrador por perfil

Propõe a `provenance` que o contrato v4 pede aos nós `confirmed` ou PROD que ainda não a têm, a partir de um
**perfil** que o adotante escreve e versiona: uma lista de regras em ordem (`spec/kg-migrate-profile.schema.json`),
em que a primeira que casa decide. Há um exemplo comentado em `spec/migrate-examples/company-brain.profile.yaml`,
medido sobre um corpus real de 25 grafos e 1.024 nós.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py plan  --profile kg-migrate.profile.yaml --out proposals.tsv
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py apply --profile kg-migrate.profile.yaml
```

- **O `plan` não escreve nada.** Imprime as contagens por regra e grava, com `--out`, a planilha de propostas, uma
  linha por nó, com o que vai para quem revisa e por quê. Leia a planilha antes de rodar o `apply`.
- **Cada regra faz uma de três coisas:** propor a `provenance`, rebaixar o nó para `unverifiable` (a fonte é
  irrecuperável, que é o padrão do contrato) ou só mandar o nó para revisão. O nó que nenhuma regra casa também vai
  para revisão e não recebe nada.
- **O `when` casa pelo que o nó já traz:** o trace (vazio, URL, caminho, glob, existência na árvore, expressão
  regular), o tipo, o status, o plano, o `verified_against`, o `source_kind` e as arestas `SUPPORTS` que chegam ao
  nó, com `not` e `any_of`.
- **Os templates usam os campos do nó:** `{trace}`, `{trace_path}`, `{trace_line}`, `{verified_against}`,
  `{supports}` e `{source_kind}`, e `{a|b}` pega o primeiro que não for vazio. O `note` do perfil vai no fim de todo
  detalhe do `method`, por exemplo `não reverificado na migração de 2026-10-20` (o note do perfil de exemplo).
- **O `scopes` dá `verified_scope` só por lista de ids**, nunca por padrão de texto.
- **O perfil escolhe dentro do contrato e nunca o relaxa.** Toda proposta é conferida contra o schema MUST e o schema
  SHOULD de forma antes de virar proposta. A que reprovaria vai para revisão com o motivo, e o template que resolve
  para vazio também. Um aviso de coerência que a proposta acende não a barra, porque o aviso diz a verdade sobre o
  nó. Por exemplo, um `testimony` num nó PROD acende `integrity.testimony-in-prod`: a proposta segue, e o nó vai para
  quem revisa com o aviso nomeado.
- **O `apply` grava arquivo por arquivo, por texto, e os comentários ficam.** Depois ele relê o arquivo e confere a
  invariância: cada nó fica igual ao de antes, fora as chaves que a ação autoriza, e o diff só acrescenta linhas,
  fora a linha do status rebaixado. Um arquivo que ganharia código MUST novo, ou aviso SHOULD que o plan não
  anunciou, fica como estava. A quebra de linha do arquivo é mantida (CRLF fica CRLF), e o arquivo com quebras
  misturadas é recusado. Rodar de novo não muda nada.
- **Sem lista de grafos, a ferramenta lê os `.kg.yaml` do `git ls-files`.** Ficam de fora os padrões do `kg_gate.py`
  (`*/fixtures/*` e `docs/materials/*`), o `vendor/*`, toda pasta com o carimbo `.kg-ssot-version` (desde a 4.20.0) e
  os globs de `--exclude`, com a semântica do gate: `fnmatch`
  sobre o caminho relativo, em que `*` atravessa `/`; o `**/` do dialeto do perfil, que casa zero pastas, também
  vale. `--no-default-excludes` tira os padrões. Atenção: no `trace_path_glob` do perfil, `*` não atravessa `/`. Um
  grafo da lista que não parseia vira linha de revisão e não aborta a rodada.
- **O nó cujo `verified_scope` já é o do perfil sai como `same`**, separado dos nós que mudam, e o `apply` não o toca.
- **O caminho do trace é léxico e fica dentro da raiz do repositório.** Ele é normalizado (`./`, `a/../b`), e o que
  sai da raiz com `../` deixa de ser caminho. Um caminho absoluto ou com `~` conta como inexistente, sem consultar o
  disco da máquina.

O que fica fora, de propósito, porque é julgamento: reescrever label, mudar plano, re-medir, refutar, reconciliar com
`SUPERSEDES` e promover um nó `unverifiable`. rc 0 quando o plano sai ou o `apply` termina; rc 1 quando o `apply`
recusou algum arquivo, que fica como estava e com o motivo no relatório; rc 2 com entrada quebrada (perfil fora do
schema, regra ou id repetido, expressão regular inválida, `when` que casaria todo nó, grafo dado na linha de comando
que não parseia). O migrador viaja no vendor e não no pacote do PyPI nem no do npm.

### `keys`: a chave estranha vira `x_<chave>` (4.19.0)

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py keys            # o plano: o que seria renomeado e o que vai para revisão
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py keys --apply    # grava as renomeações
```

Uma chave que o contrato não conhece reprova no MUST. O `keys` a renomeia para `x_<chave>`, o prefixo de extensão, no
topo, no `meta`, nos nós, nas arestas e nas arestas externas, pelo texto, então os comentários ficam. As chaves
conhecidas vêm do schema MUST da release, nunca de uma lista no código. A chave vai para quem revisa quando não é slug,
quando `x_<chave>` já existe no mesmo mapa, ou quando o nome novo é um perfil canônico (`severity` viraria
`x_severity`, cujo valor o perfil julga). Com `--apply`, cada arquivo só é gravado se a releitura for o documento de
antes com só as chaves renomeadas, se o diff tocar só essas linhas e se o arquivo não ganhar código MUST nem aviso
SHOULD. A quebra de linha fica como estava, o arquivo com quebras misturadas é recusado, e rodar de novo não muda nada.
Medido numa cópia dos 15 grafos do core que reprovavam no MUST por chave estranha: com o `meta.title` conhecido desde o
v4.11 e 76 chaves renomeadas em 12 arquivos, 14 passam; o que sobra também não tem proveniência. Rodado pelo core no
próprio corpus (2026-10-23), com os excludes do gate: o gate foi de 170 para 182 de 184 grafos no MUST, e a dívida
herdada de 14 grafos para 2, os dois sem proveniência.

### `nest`: as suas chaves `x_` viram um perfil canônico (4.21.0)

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py nest --map mapa-nest.yaml            # o plano
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py nest --map mapa-nest.yaml --apply    # grava os perfis
```

O `keys` dá o prefixo `x_` à chave estranha; o `nest` vai um passo além e leva as chaves `x_` que um adotante inventou
para os perfis canônicos de nó do [capítulo 3](03-formato.md), `x_mirror`, `x_doc_cycle` e `x_questionnaire`. O mapa
(`spec/kg-migrate-nest.schema.json`) tem uma regra por perfil. A regra vale para o nó que tem a chave `when`, e cada
campo do perfil vem de uma fonte: `const` (um valor fixo), `move` (uma chave `x_` que sai do nó) ou `copy` (qualquer
chave, que fica, como `verified_at`). A fonte pode passar por `match` (uma regex com um grupo, lida como o ECMA-262 a
lê: `\w` e `\d` em ASCII, `\s` com os espaços Unicode, `.` sem quebra de linha, `$` só no fim do texto; o que os dois
motores leem diferente é entrada quebrada, e o valor com caractere além de U+FFFF vai para quem revisa) e por uma tabela
de valores, `values` para o valor exato e `prefixes` para o prefixo mais longo que casa. Com `raw: true`, o valor
original de cada chave movida que tinha texto além do código (entrou por prefixo, ou a regex cortou parte dele) fica em
`<perfil>.x_raw`; o valor exato da tabela não fica. A chave movida por `match` ou `prefixes` perde o texto que o código
deixa de fora, então essa regra pede `raw: true` (sem ele, o mapa é entrada quebrada):

```yaml
nest_version: "1"
nest:
  - into: x_mirror
    when: x_board_status
    fields:
      system: {const: board}
      state: {move: x_board_status}
      ref: {copy: verified_against, match: "/t/([a-z0-9]+)$"}
      url: {copy: verified_against}
      synced_at: {copy: verified_at}
  - into: x_doc_cycle
    when: x_issuer
    raw: true
    fields:
      issuer: {move: x_issuer}
      state: {move: x_in_force, values: {vigente: in_force}, prefixes: {"vigente (": in_force}}
```

Nada é chutado. O nó vai para quem revisa, sem ser tocado, quando um valor não tem código na tabela, quando falta a
fonte de um campo obrigatório, quando o nó já tem o perfil, quando o perfil que ele ganharia não passa no schema SHOULD
do perfil (um `synced_at` que não é data, um `state` fora do enum) quando o nó está em estilo de fluxo (`{...}`), quando
a chave `when` dele é null, quando um valor é `.nan` ou `.inf`, ou quando a edição do texto daquele nó não releria igual
(um valor movido com âncora `&x` ou alias `*x`). O plano ensaia a edição do arquivo inteiro uma vez, e só a divide
quando ela falha, então o nó que ela não sabe editar vai para quem revisa ali, e o `--apply` grava os outros. O
`--apply` grava cada arquivo sob as mesmas conferências do `keys`: a releitura tem de ser o documento de antes com só as
chaves movidas e os perfis novos, e o arquivo não pode ganhar código MUST nem aviso SHOULD. A quebra de linha fica, os
comentários fora das chaves movidas ficam, e rodar de novo não muda nada. Medido numa cópia dos dois grafos de um
adotante (108 nós com 168 dessas chaves): 106 perfis montados, 2 para quem revisa (dois `x_in_force` com texto livre que
o mapa não cobria), os dois arquivos gravados com o mesmo veredito de antes.

### `methods`: o apelido em português da classe vira o canônico em inglês

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py methods plan                                  # o que mudaria, e a cauda
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py methods apply --confirmed-out confirmed.tsv --manifest-out swaps.tsv   # grava as trocas
```

Desde o v4.16, a classe de `provenance.method` tem a forma canônica em inglês (`measurement`, `reading`, `judges`,
`derived`, `testimony`), e as cinco em português (`medição`, `leitura`, `juízes`, `derivado`, `testemunho`) seguem
aceitas como apelido. Desde o contrato v4.21 o apelido alerta (`form.deprecated.node.provenance.method`); o `methods` deixa cada dono migrar
o próprio corpus, mecanicamente. Ele troca só a classe no começo do valor: o detalhe depois de `: ` fica
byte a byte, com os dois-pontos e os acentos, e os comentários e o estilo de aspas da linha também. O conjunto das dez
classes é conferido contra o pattern do schema SHOULD da release, e um contrato que mude a lista faz da rodada entrada
quebrada (rc 2), nunca uma troca adivinhada.

- **A cauda é só apontada, nunca reescrita:** o valor que começa com aspa dentro do texto (`"'medição: x'"`), a classe
  fora da lista, a falta de `: ` depois da classe, a maiúscula na classe (`Medição: x`), o detalhe vazio ou começando
  com espaço (`leitura:  x`) e a classe com o acento decomposto (NFD). O plano a conta por motivo.
- **Vão para quem revisa, sem ser tocados,** o nó em estilo flow (`{...}`), a âncora (`&p`) ou o alias (`*p`) no
  `method`, na `provenance` inteira, no nó ou na lista `nodes`, a chave de merge (`<<`) no nó ou na `provenance`, o escalar em bloco (`|`
  ou `>`) e o valor cujo texto não traz o apelido como escrito (um escape como `\u00e7`): ali uma edição no texto
  mudaria mais de um nó, e o plano tem de prever o apply.
- **O `plan` não grava nada** e imprime cada troca, as contagens por classe e por grafo, a cauda e o que vai para quem
  revisa; o `--json` dá o mesmo como dado, com o código da cauda em `reason` e a frase legível em `message`. O universo é o que os outros subcomandos leem, com os mesmos excludes.
- **O `apply` grava arquivo por arquivo, pelo texto,** sob as mesmas conferências do `keys`: a releitura tem de ser o
  documento de antes com só o `provenance.method` mudado, cada valor novo tem de ser o antigo com o prefixo trocado, só
  linhas de `method` podem mudar, e o arquivo não pode ganhar código MUST nem aviso SHOULD. O relatório conta os avisos
  SHOULD que caem (nenhum no contrato vigente, que aceita o apelido). A quebra de linha fica, e rodar de novo não muda
  nada.
- **O `--confirmed-out ARQ.tsv`** grava `graph`, `id` e `status` de cada nó `confirmed` tocado (no `plan`, as trocas
  propostas; no `apply`, as gravadas), a lista que o pull request que edita um grafo mostra.
- **O `--manifest-out ARQ.tsv`** (só no `apply`, desde a 4.50) grava `graph`, `id`, `old` e `new` de cada troca
  gravada, o recibo para o pull request. O gate não depende dele: o `kg_gate.py --touched` já não conta a troca só da
  classe como mudança, então o nó em que só a troca mudou não traz a dívida antiga para o pull request.
  As duas saídas recusam, com rc 2 e antes de gravar qualquer coisa, um caminho que é um dos grafos lidos: o mesmo caminho resolvido (um symlink, um `..`) ou o mesmo arquivo (um hardlink, ou o nome em outra caixa num sistema de arquivos que não distingue caixa).

rc 0 quando o plano sai ou o `apply` termina; rc 1 quando um arquivo foi recusado (pelo `apply`, ou por qualquer um dos
dois por quebras de linha misturadas, com o motivo em `refused` no `--json`); rc 2 com entrada quebrada.
Rodado numa cópia do corpus do próprio produto (37 grafos lidos): 1.230 apelidos trocados em 21 grafos (412
`testemunho`, 333 `leitura`, 264 `juízes`, 157 `medição`, 64 `derivado`), 1 valor na cauda, 1.138 nós `confirmed`
tocados, e a suíte de conformidade e o veredito de cada grafo iguais.

### `dates`: as datas ISO sem aspas ganham aspas (4.69)

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py dates plan     # arquivo:linha, chave e valor de cada data, e o que vai ao revisor
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py dates apply    # grava as aspas
```

O `yaml.unquoted-date` avisa uma vez por arquivo, então um grafo grande com uma data sem aspas e um com trezentas parecem
iguais. O `dates` acha cada valor ISO sem aspas (`AAAA-MM-DD`, com ou sem hora) num lugar de data do contrato e põe aspas duplas
só no valor: o comentário, a indentação, o resto da linha e o fim de linha ficam. Lugar de data é a chave onde o schema
MUST ou SHOULD da release define uma data, casada pelo **caminho**, nunca só pelo nome: `meta.baseline`,
`meta.review_after`, o `verified_at` e o `valid_from` do nó, a `window` do `x_measurement`, e os outros. O mesmo nome
dentro do seu próprio campo `x_` (`x_kpi.baseline`) ou numa aresta (`from`, `to`) não é data. `AAAA` e `AAAA-MM` só
ganham aspas onde o schema aceita data parcial (`valid_from`).

- **O revisor recebe, sem toque,** a data em estilo de fluxo (`{...}` ou `[...]`), com âncora ou alias, o escalar de
  bloco, o valor de lugar de data que não é data (ou só o ano onde o lugar pede a data inteira), a data sem aspas fora
  de um lugar de data (o seu `x_created`, um campo `x_`, uma aresta) ou usada como chave, e o ano ou ano-mês sob uma
  chave com nome de data do contrato fora do lugar dela (`x_kpi.date: 2026`).
- **O `plan` não grava nada**; o `--json` dá as linhas (`file`, `line`, `key`, `value`, `action`, `reason`) e as contagens.
- **O `apply` grava arquivo por arquivo** sob as mesmas conferências do `methods`: o documento relido tem de ser o de
  antes com só aqueles valores como texto, só as linhas deles podem mudar, e o arquivo não pode ganhar código MUST nem
  aviso SHOULD. O relatório conta os avisos SHOULD que caem e os arquivos com `yaml.unquoted-date` antes e depois.
  Rodá-lo de novo não grava nada.

rc 0 quando o plano sai ou o `apply` termina; rc 1 quando um arquivo foi recusado; rc 2 com entrada quebrada. Rodado numa
cópia dos 7 grafos do corpus deste produto que tinham o aviso: 320 datas com aspas, 4 para o revisor (o `x_created` e
o `x_updated` próprios do adotante no `meta`), o aviso caiu de 7 arquivos para 2, 5 avisos SHOULD a menos, e um segundo
`apply` que não gravou nada.

### `format`: o grafo passa de `.kg.yaml` a `.kg.json`, e quem o cita acompanha (4.56.0)

```bash
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py format --to json docs/graph/product.kg.yaml           # o plano
python3 -I -B vendor/kg-ssot/tools/kg_migrate.py format --to json --apply docs/graph/product.kg.yaml   # grava
```

O mesmo modelo de dados tem duas serializações, e cada grafo vive numa delas. Converter um grafo à mão quebra quem o
cita: a ponta de `external_edges`, o `trace` ou o `verified_against` que nomeia `docs/graph/product.kg.yaml` passa a
apontar para um arquivo que sumiu, e o `kg_validate.py --corpus` os reprova com `integrity.dangling-external`. O
`format` faz a troca e o acompanhamento juntos:

- **O grafo passa pelo parse do contrato** (o documento canônico, com chaves JSON), é gravado em JSON e relido pelo
  leitor no perfil JSON; o documento tem de voltar igual. Um valor que o JSON não guarda (NaN, infinito, surrogate
  solto) recusa o grafo, e também um `.kg.json` de destino que já existe e um grafo que o git não rastreia ou que tem
  mudança sem commit (o `.kg.yaml` sai, então o git tem de guardar exatamente o que sai). Comentários não vão para o
  JSON: o plano conta as linhas do grafo que começam por `#` (contagem aproximada, porque uma linha `#` dentro de um
  bloco também conta).
- **Cada citador do corpus rastreado é reescrito pelo texto:** toda string de um `.kg.yaml` ou `.kg.json` rastreado
  que começa pelo caminho antigo, sozinho, seguido de `#`, ou seguido de `:` e um dígito (a linha de um `trace`),
  também na forma `<repo>:<caminho>` com o nome deste repositório (o último trecho da URL do `origin`, ou
  `--repo-name`). Cada ocorrência é tentada sozinha e só fica se troca exatamente aquela string, então comentários e
  aspas ficam. Caminho no meio da prosa, ou seguido de `:` e texto, fica como está e é contado, e os arquivos fora dos
  grafos que mencionam o caminho (docs, workflows) são listados para revisar à mão. O `trace` com número de linha
  mantém o número, que apontava para o arquivo YAML: o plano os conta para revisão.
- **O gate roda em cada arquivo tocado, antes e depois,** com o corpus: nem o grafo convertido nem citador nenhum pode
  ganhar código MUST ou aviso SHOULD (os códigos `yaml.*` do perfil YAML ficam fora dos dois lados). O citador que não
  se reescreve (ponta escrita com escape ou continuação de linha, ponta compartilhada por âncora YAML, pasta
  vendorizada, mudança sem commit, para o git poder restaurá-lo) ou o arquivo que reprovaria recusa os grafos que ele
  cita,
  e o plano roda de novo sem eles, então um grafo recusado não deixa citador reescrito pela metade.
- **O `plan` (o padrão) não grava nada;** o `--apply` grava os citadores, move o grafo com `git mv` e grava o corpo
  JSON, então o corpus rastreado já vê o `.kg.json` e o git guarda o `.kg.yaml` antigo. Todo `git mv` roda antes de
  qualquer outra escrita, depois de conferir que cada citador e cada pasta de destino aceita escrita. Se um move ou uma
  gravação falha (índice travado, disco cheio), tudo é desfeito: os citadores voltam ao texto original e os grafos
  voltam de lugar. Se o próprio desfazer falha, o erro nomeia o que ficou movido e como restaurar. Vários grafos na mesma chamada podem se citar, e as pontas deles mudam juntas. O `--json` dá o
  plano como dado.

rc 0 quando o plano sai ou o `apply` termina sem recusa; rc 1 quando o `apply` recusou um grafo; rc 2 com entrada
quebrada (arquivo que não é `.kg.yaml`, fora do `--root`, ou um `git mv` que falhou). O citador que não parseia e
menciona o caminho, ou tem barra invertida, vai para quem revisa. Rodado numa cópia do corpus do próprio produto em
2026-11-19: o grafo principal sozinho mudou com 29 citadores reescritos (117 linhas, cada uma diferente só no
caminho), os 49 grafos de
trabalho de uma vez mudaram sem sobrar ponta para `.kg.yaml`, e nos dois casos cada um dos 842 grafos rastreados
manteve veredito e códigos com `--corpus`; com os citadores sem reescrita, 26 deles reprovam com
`integrity.dangling-external`.
