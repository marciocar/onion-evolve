<!-- translation-of: ADOPTING.md sha256:d047eb463bb4bf24 -->

# Adotar o contrato KG-SSOT

[English](ADOPTING.md) | **Português (Brasil)**

<sub>Tradução do original em inglês; quando os dois divergirem, vale o inglês.</sub>

Este guia é para um repo que guarda grafos `.kg.yaml` e quer validá-los contra o contrato formal: o JSON Schema
2020-12 em dois níveis (MUST e SHOULD), a suíte de conformidade e o leitor de referência. O adotante fixa uma
**tag** deste repo e traz a superfície da release por script. O contrato nunca é copiado à mão nem é código
compartilhado.

## O que vem na release

A lista está em [`spec/release.json`](spec/release.json):
- o contrato v4, o vigente (`spec/kg-contract-v4.schema.json` e `spec/kg-contract-v4.should.schema.json`);
- a suíte (`spec/conformance/`);
- o leitor de referência (`tools/kg_validate.py`, `tools/kg_conformance.py`);
- o gate (`tools/kg_gate.py`) e o vendor (`tools/kg_vendor.py`);
- a língua da saída humana (`tools/kg_i18n.py` e o catálogo pt-BR em `locale/`): inglês por padrão, português do
  Brasil com `KG_SSOT_LANG=pt-BR` ou um locale `pt_BR`;
- o armazém com gate (`tools/kg_store.py`), para quem grava grafo por programa: só escreve o que o contrato aprova
  ([cap. 5 do manual](docs/manual/pt-BR/05-ferramentas.md));
- o servidor MCP de referência (`tools/kg_mcp.py`), para um modelo julgar e gravar grafos pelo contrato, por stdio ou
  HTTP local;
- o exportador de proveniência para PROV-O em JSON-LD (`tools/kg_prov_export.py`);
- as dependências fixadas (`tools/requirements.txt`: Python 3.12 ou mais com PyYAML e jsonschema). Cada arquivo traz o
  sha256, que o pip confere ao instalar; o `--require-hashes` faz a instalação falhar se um dia o arquivo perder os
  hashes;
- a receita do pacote PyPI (`packaging/python/`): o script de build, o README do cadastro e as ferramentas de build
  fixadas por hash. O mesmo kit sai no PyPI como `kg-ssot`, para usar como biblioteca, comando ou servidor MCP. Para o
  gate no CI, o vendor por tag continua o canal recomendado;
- o leitor JS (`tools/runners/ajv/`) e a receita do pacote npm (`packaging/npm/`): o mesmo leitor sai no npm como
  `kg-ssot`, com o validador do contrato pré-compilado, para Node e React Native/Expo. No vendor, eles viajam como
  receita: para usar o leitor JS, instale o pacote (`npm install kg-ssot`). Um `npm install` ou um build dentro do
  vendor deixa arquivos sobrando, e o `kg_vendor.py check` os acusa;
- a receita do MCP Bundle (`packaging/mcpb/`): o servidor MCP de referência empacotado para clientes como o Claude
  Desktop, que instalam o pacote `kg-ssot` pelo `uv`, e o modelo do `server.json` do MCP Registry
  (`packaging/mcp-registry/`). Também são receitas no vendor;
- este guia, o `README.md` e o manual do produto (`docs/manual/`), que explica o formato, o contrato e as ferramentas;
- o `llms.txt` (índice para agentes de IA) e o `llms-full.txt` (a documentação inteira num texto só, gerada dos
  arquivos da release);
- a licença (`LICENSE`, Apache-2.0) e o `NOTICE`, que diz o escopo dela.

Se um coletor seu registra eventos externos (um e-mail, um webhook, uma mensagem de chat) como nós, escreva-os na
forma recomendada do `x_event` ([manual, capítulo 3](docs/manual/pt-BR/03-formato.md#registrar-um-evento-externo-forma-recomendada-não-normativa)).
Ela não é normativa: o gate não a julga, e os seus vereditos não mudam.

Se você registra mudanças planejadas num sistema, numa política ou num processo (planejada, comunicada, aplicada,
conferida, revertida), escreva-as na forma recomendada do `x_change` ([manual, capítulo 3](docs/manual/pt-BR/03-formato.md#registrar-uma-mudança-planejada-forma-recomendada-não-normativa)),
irmã do `x_event`. Ela também não é normativa.

Tudo isso é **Apache-2.0**, inclusive os casos `.kg.yaml` da suíte. A Apache-2.0 dá, além do direito autoral,
uma licença das patentes do autor e dos contribuidores sobre o que eles contribuíram. Essa licença termina para
quem processar alegando que o contrato infringe patente. Quem escreve um leitor próprio pode usar o contrato e a
suíte, inclusive comercialmente, mantendo o `LICENSE` e o `NOTICE`.

Do lado do mantenedor, uma conferência de higiene que não viaja confere essa lista no CI:
- toda entrada é coberta por arquivo rastreado;
- a tag é `kg-ssot-v<version>` (até a 4.3.0, `contract-v<version>`; as tags antigas continuam valendo);
- o contrato citado é o vigente;
- nenhum arquivo da release tem referência privada.

O adotante usa só `update` e `check`.

## 1. Trazer a release

> **O nome da tag mudou na 4.3.1:** de `contract-vX.Y.Z` para `kg-ssot-vX.Y.Z`, para a tag dizer o produto também
> no carimbo do adotante. Nada mais muda: as tags antigas seguem existindo, e o próximo update só troca a string do
> `--tag`.

O repositório público é `https://github.com/marciocar/kg-ssot`: cada commit dele é uma release, com a tag. Ele tem
história própria, então uma tag aponta lá para um commit diferente do repositório de desenvolvimento, com os arquivos
iguais byte a byte; o commit do carimbo do vendor é o do repositório público. A
primeira vez, clone-o fora do seu repo e rode o vendor a partir da raiz do seu repo (o adotante):

```bash
git clone https://github.com/marciocar/kg-ssot ../kg-ssot
python3 -I -B ../kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.19.1 --dest vendor/kg-ssot
```

Para atualizar, rode a partir do vendor, com `--source` obrigatório. Ele aceita caminho ou URL, e uma URL
vira um clone nu descartável. Dentro do vendor, o repo git é o do adotante, que não tem a tag:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.19.1 --source https://github.com/marciocar/kg-ssot
```

As tags publicadas estão em `git ls-remote --tags https://github.com/marciocar/kg-ssot`.

- **Leitura:** o vendor lê a tag com `git archive`, nunca a árvore de trabalho. Os nomes são literais: um `*`
  num nome de arquivo não vira glob.
- **O que a release aceita:** só arquivos regulares. Um symlink na tag é entrada quebrada.
- **Troca:** o `--dest` padrão é `vendor/kg-ssot`. O diretório é trocado por rename e nunca fica pela metade.
  Um arquivo que saiu da release some.
- **O que o vendor recusa substituir:**
  - um diretório sem carimbo, porque nunca apaga um diretório alheio;
  - um vendor que diverge do carimbo, a menos que venha `--force`. Isso evita que uma edição local suma em
    silêncio.
- **Perfil mínimo:** quem só roda o gate e o check pode trazer o perfil `gate` com `--profile gate`. São 21 arquivos:
  o contrato (MUST e SHOULD), o `release.json`, o leitor, o gate, o leitor da política de áreas do kg-mcp que o
  `--classification-floor` do gate usa (`tools/kg_policy.py`, desde a 4.52.0), o lint de vocabulário que a conferência
  de códigos da casa de um repositório que adota o Onion importa (`tools/kg_vocab.py`, desde a
  4.53.0), o vendor, o check do trace com o módulo de consulta
  que ele importa e o schema da saída dele (`tools/kg_trace.py`, `tools/kg_query.py` e `spec/trace.schema.json`, desde
  a 4.25.1), o módulo vetorial que a consulta importa só para o `--semantic` e os requirements fixados dele (`tools/kg_vector.py` e
  `tools/requirements-vector.txt`, desde a 4.26.0), o relatório do ritmo que o `--rituals` do leitor e o `--rituals-overdue` do gate importam, com o extra fixado que expande os calendários dele (`tools/kg_rituals.py` e `tools/requirements-rituals.txt`, desde a 4.55.0), o módulo de língua e o catálogo dele
  (`tools/kg_i18n.py` e `locale/pt_BR/LC_MESSAGES/kg-ssot.po`), o `requirements.txt`, o guia de adoção em inglês
  (`ADOPTING.md`), a `LICENSE` e o `NOTICE`. A suíte de conformidade fica de fora, e por isso o `kg_conformance.py` e o
  `spec/conformance/README.md` que este guia cita não vêm. O carimbo registra o perfil, o `check` confere só o que ele
  trouxe, e o update seguinte **herda** o perfil do carimbo (`--profile full` volta à release inteira).
  Quem está numa tag anterior à `contract-v4.1.1` migra em dois passos, porque o vendor antigo não conhece
  `--profile`: primeiro o update normal para a 4.1.1, depois o update com `--profile gate`.
- **Carimbo:** `vendor/kg-ssot/.kg-ssot-version` guarda a tag, o commit e o sha256 de cada arquivo.
- **O carimbo marca o vendor (regra pública desde a 4.20.0):** uma pasta com `.kg-ssot-version` é o vendor do
  KG-SSOT, onde quer que ela esteja, e nenhum arquivo dentro dela é grafo seu. As ferramentas que leem um repositório
  (`kg_gate.py`, `kg_query.py`, `kg_vocab.py`, `kg_migrate.py` e `kg_diff.py --from`) a deixam de fora por padrão, e o
  `--no-default-excludes` a traz de volta; o carimbo na raiz do que se lê não conta, e ler a própria pasta do vendor
  lê os grafos dela. O
  armazém (`kg_store.py`) lê a área dele e não aplica a regra; o servidor MCP por cima dele (`kg_mcp.py`) aplica,
  desde a 4.79.0, com os mesmos padrões e o mesmo `--exclude` / `--no-default-excludes` do `kg_query.py`. Uma ferramenta sua que percorre os seus grafos pode seguir a mesma regra com
  `kg_validate.find_vendor_dirs(raiz)` e `kg_validate.in_vendor(caminho, pastas)`, no lugar de um caminho fixo
  `vendor/`.
- **Commit:** o vendor não commita. Num PR próprio, o adotante commita o diretório inteiro com o carimbo.

## 2. Gravar a linha de base

Na raiz do adotante, **nesta ordem**:

```bash
pip install --require-hashes -r vendor/kg-ssot/tools/requirements.txt         # ou o venv da nota de ambiente, abaixo
git add vendor/kg-ssot                                       # antes do gate: ele só mede arquivo rastreado
python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update      # grava a pasta .kg-ssot/gate/
```

O gate mede os `.kg.yaml` rastreados por git (`git ls-files`, lidos da árvore de trabalho). Um arquivo que
ainda não está no git não entra. Por padrão, `*/fixtures/*` e `docs/materials/*` ficam de fora, e o próprio vendor do
KG-SSOT também, qualquer pasta com o carimbo `.kg-ssot-version` (desde a 4.19.1; o vendor da 4.19.0 traz um grafo de
exemplo fora de `fixtures/`). Por isso o
`git add vendor/kg-ssot` vem antes do `--update`: com o vendor rastreado, a base gravada é a mesma que o CI vai
medir depois do commit. Um grafo seu ainda não adicionado também precisa de `git add` antes.

`--exclude GLOB` é repetível e se soma a esses padrões. O glob é `fnmatch` sobre o caminho relativo, e `*`
atravessa `/`. `--no-default-excludes` desliga os padrões, e aí as fixtures do vendor, quebradas de propósito,
entram no corpus.

A linha de base é a pasta `.kg-ssot/gate/`:
- `contract.json`: a identidade do contrato (o nome do schema MUST e o sha256 dos dois schemas).
- `graphs/<meta.id>.json`: um registro por grafo, com os códigos MUST que ele carrega (a dívida herdada) e a contagem
  de cada aviso SHOULD. O nome é o `meta.id`, e por isso um `git mv` não troca o registro. Um `meta.id` repetido
  (inclusive só na caixa, como `Foo` e `foo`, que o macOS e o Windows não distinguem), que não cabe num nome de
  arquivo ou que é dispositivo do Windows (`con`, `com1`) vai pelo hash do caminho.
- `accepted/`: uma regressão aceita por arquivo, com o motivo.

Nada agregado é gravado: a contagem de grafos e a dívida por código saem dos registros. Duas branches que mexem em
grafos diferentes mexem em arquivos diferentes, e o merge do git não conflita. Commite a pasta inteira.

**Nota de ambiente.** Num sistema com PEP 668 (Ubuntu 24.04 em diante, entre outros), o `pip install` fora de um
venv é recusado (`externally-managed-environment`). Instale as dependências num venv e rode o kit com o Python
dele:

```bash
python3 -m venv .venv && .venv/bin/pip install --require-hashes -r vendor/kg-ssot/tools/requirements.txt
echo .venv/ >> .gitignore                                    # o venv não entra no git
.venv/bin/python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
```

No GitHub Actions com `actions/setup-python`, o `pip install` do passo de CI funciona sem venv.

### Ler o que reprova

O gate lista, depois da comparação, cada grafo que reprova no MUST com os códigos dele (`novo`, `regredido` ou
`herdado`; em inglês, `new`, `regressed` ou `inherited`) e a dívida SHOULD por código. Para ver as ocorrências de um
grafo, rode o leitor de referência sem `--schema`: ele usa o mesmo contrato e o mesmo vocabulário do gate (`parse.*`,
`form.*`, `integrity.*`, `yaml.*`), com a contagem de cada código. Os exemplos abaixo rodam com `KG_SSOT_LANG=pt-BR`:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/my-graph.kg.yaml
# REPROVA docs/my-graph.kg.yaml
#   MUST   form.required.node.provenance ×1 · yaml.forbidden-key-on ×1
#   SHOULD form.required.node.verified_at ×1 · integrity.testimony-in-prod ×1
# · 1 arquivos; 0 passam no MUST; 1 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

Para saber **em qual nó ou aresta** cada código sai, acrescente `--where`. A saída padrão não muda; cada ocorrência
ganha uma linha com o lugar, e cada ocorrência MUST ganha a correção logo abaixo:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --where docs/my-graph.kg.yaml
# REPROVA docs/my-graph.kg.yaml
#   MUST   form.required.node.provenance ×1 · yaml.forbidden-key-on ×1
#   SHOULD form.required.node.verified_at ×1 · integrity.testimony-in-prod ×1
#     MUST   form.required.node.provenance  nó C_RETRY_SAFE
#            → Acrescente provenance com source, locator e method; sem fonte recuperável, mude o status para unverifiable.
#     MUST   yaml.forbidden-key-on  aresta #2 (C_X -> Q_A)
#            → Troque on: por trigger:.
#     SHOULD form.required.node.verified_at  nó C_RETRY_SAFE
#     SHOULD integrity.testimony-in-prod  nó C_SLA_99
# · 1 arquivos; 0 passam no MUST; 1 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

O lugar é dado e por isso não muda com a língua da saída: `nó <id>`, `aresta #<n> (<from> -> <to>)`, `meta`, `topo`
(o nível de cima) ou `arquivo` para o que não tem lugar mais fino (o erro de parse, o `.nan`/`.inf` e a data sem
aspas).

rc 0 todo arquivo passa no MUST, 1 algum reprova, 2 entrada quebrada.

### A chave `on:` em aresta vira `trigger:`

`yaml.forbidden-key-on` é uma aresta com a chave `on:`. Ela é proibida desde o v1 porque um leitor YAML 1.1 (o
PyYAML padrão, entre outros) lê `on` como o booleano `true`, e o evento referenciado parece órfão para esse leitor
enquanto outro o aprova. O gatilho de uma `TRANSITIONS` se escreve `trigger:`, e a integridade aceita `trigger`
como referência ao evento:

```yaml
- from: ST_IDLE
  to: ST_BUSY
  edge_type: TRANSITIONS
  trigger: EV_START      # era: on: EV_START
```

A troca é mecânica (só o nome da chave) e tira o código do grafo. Se ela vier depois da base, o gate mostra o
ganho e pede para travar com `--update`.

## 3. O passo de CI

No GitHub Actions, o workflow inteiro, em `.github/workflows/kg-ssot.yml`:

```yaml
name: KG-SSOT
on:
  pull_request:
  push:
    branches: [main]
permissions:
  contents: read
jobs:
  kg-ssot:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
        with:
          fetch-depth: 0  # o gate lê o commit que gravou uma base antiga (dívida trazida pelo contrato)
      - uses: actions/setup-python@v6
        with:
          python-version: '3.12'
      - name: Contrato KG-SSOT (vendor íntegro + gate por grafo)
        run: |
          pip install --require-hashes -r vendor/kg-ssot/tools/requirements.txt
          python3 -I -B vendor/kg-ssot/tools/kg_vendor.py check --dest vendor/kg-ssot
          python3 -I -B vendor/kg-ssot/tools/kg_gate.py
```

Em outro CI, o passo é o mesmo: Python 3.12 ou mais, as dependências fixadas com `--require-hashes` e os dois comandos.

**`check`** reprova (rc 1) quando um arquivo do vendor foi editado, apagado ou acrescentado. Isso inclui
bytecode num `__pycache__`, que trocaria o leitor sem mudar a fonte, e symlink. Os scripts do kit não gravam
bytecode quando rodam como script. Mas uma ferramenta sua que **importa** um módulo do kit grava o `.pyc` dele
no `__pycache__` do vendor, porque o Python compila antes de executar o módulo, e o próximo `check` reprova.
Por isso todo comando deste guia usa `python3 -I -B`, e quem importa o kit roda com `-B` ou
`PYTHONDONTWRITEBYTECODE=1`.

O contrato não se customiza no adotante: uma mudança necessária volta ao produto como issue no repositório público
e vira caso ou decisão de contrato.

Limite: o carimbo atesta a si mesmo. O `check` pega uma edição acidental, mas não quem edita um arquivo e
recalcula o carimbo. Isso o review do PR do adotante pega, porque o diff do carimbo fica à vista.

**O gate** reprova (rc 1) quando:
- um grafo fora de `failing` falha no MUST, inclusive um grafo novo;
- um grafo de `failing` ganha um código MUST que não tinha;
- a dívida de um código SHOULD sobe, ou aparece um código novo;
- o contrato mudou: o nome do schema MUST, ou o sha256 dos schemas por uma tag nova. A comparação continua
  sendo feita contra a base antiga, e a base nova se grava com `--update` no mesmo PR.

No MUST, a comparação é por grafo: consertar um grafo não compensa quebrar outro. A dívida SHOULD é por código,
um total de grafos. Tirar um aviso de um grafo e pôr o mesmo em outro empata.

**Nós tocados.** `kg_gate.py --touched <base>` é um modo separado para o CI, ao lado da catraca: não usa linha de base
e reprova (rc 1) só quando um nó tocado desde o ancestral comum de `<base>` e `HEAD` carrega `integrity.bare-decision`
ou `integrity.superseded-without-successor`. Tocado é o nó novo, o nó com qualquer campo diferente (`verified_at`
e `verified_against` sozinhos não contam, então uma rodada de frescor não paga dívida, e desde a 4.50 a classe de `provenance.method` trocada entre o apelido em português e a classe canônica em inglês, nos dois sentidos, com o detalhe idêntico também não, então um lote do `kg_migrate.py methods apply` não reprova por dívida antiga) e o nó que ganhou a dívida no diff, ao perder a aresta que chegava a ele. Assim a dívida antiga segue aceita
até alguém mexer naquele nó. Ele lê a árvore de trabalho e precisa do histórico: no GitHub Actions, `fetch-depth: 0`;
sem isso, rc 2. O grafo renomeado com o mesmo `meta.id` não é tocado; o nó movido para outro grafo conta como novo lá.
Num pull request, passe a branch de destino (`origin/main`); num push na branch padrão, `HEAD^1`, porque ali
`origin/main` é o `HEAD` e nada é medido. Ele lê só os `.kg.yaml` rastreados e não substitui a catraca: um grafo que já
reprova no MUST pode esconder um nó (id repetido, nó sem id). Se o grafo não parseava na base, todos os nós dele contam
como novos. Em merge cruzado, o git escolhe um dos ancestrais.

**Fontes citadas.** `kg_gate.py --sources` roda também a conferência de fonte do `kg_trace.py check --strict-sources`
sobre os grafos `.kg.yaml` que o gate mede, com os excludes do gate (não os do `kg_trace`: o gate não deixa de fora
`testdata/` nem `__snapshots__/`, por exemplo) e sem o vendor. O `.kg.json` não é conferido aqui; para ele, rode o
`kg_trace.py check --strict-sources`. Reprova (rc 1) quando um `provenance.sha256` não confere com os bytes do arquivo
citado, quando um `node_sha256` não confere com o nó citado, quando um locator lido pelo `scheme` não acha o trecho, ou
quando o arquivo citado sumiu do git. No modo da catraca, confere o corpus inteiro; com `--touched`, só os grafos
alterados e os nós, de qualquer grafo, cuja fonte citada mudou desde o ancestral, então um hash velho num grafo que
ninguém tocou, com uma fonte que ninguém tocou, não reprova o pull request.

Só o arquivo que o git rastreia é lido, e o que se lê é o blob dele no índice, nunca o disco, então o `sha256` que você
cita é o do blob (`git show :<caminho> | sha256sum`), como na 4.48.0, e não o de um checkout com `autocrlf`: o arquivo rastreado que o
CI reescreve antes dos testes é julgado pelo conteúdo versionado, e a edição local não é julgada até o `git add`. A
fonte que não está no índice é ausente, exista ou não o arquivo no disco, então o rc nunca diz se um caminho existe: o
arquivo citado que você esqueceu de dar `git add` reprova, e também o arquivo que o CI gera e o arquivo ignorado (deixe
esses grafos de fora com `--exclude`). O arquivo de um submódulo não baixado, o link rastreado que sai da raiz ou aponta
para dentro do `.git` e o caminho com segmento `.git` em qualquer caixa ou com segmento `.` ou `..` contam como não
conferidos. Nenhum deles é lido, para que um nó não transforme um arquivo criado no CI, ou o `.git/config`, num sim ou
não no log. A fonte que o pull request apaga ou renomeia também é ausente. Se uma fonte que você cita mora num submódulo ou numa pasta ignorada, deixe
esses grafos de fora com `--exclude`. O gate não vai à rede: a fonte que é URL não é lida (o `kg_trace.py check --with` lê
uma num commit fixado). A linha `· --sources` conta cada tipo à parte: URL, caminho absoluto, não legível pelo git (submódulo, link),
esquema só de forma, fora da forma (esquema, locator ou hash) e outras. O nó sem `scheme`, `sha256` e `node_sha256` não é
julgado.

Vem desligado, então o adotante que não liga não paga nada; quem liga paga uma leitura de cada arquivo citado. Não há
linha de base para ele, e ele não combina com `--update`: um hash que já está velho reprova o modo da catraca na primeira
rodada, então rode uma vez na máquina antes de ligar. No passo de CI acima, a última linha vira
`python3 -I -B vendor/kg-ssot/tools/kg_gate.py --sources`.

**Dívida por nó.** Por grafo, uma melhora espalhada aparece como piora: consertar 3 ocorrências num grafo e criar 1
em outro conta como +1 grafo. Desde a `contract-v4.2.0`, `kg_gate.py --update --granularity node` passa a contar e
travar a dívida SHOULD por ocorrência, somada em todos os grafos. A base guarda a granularidade, e o gate a usa sem
precisar da opção outra vez; `--granularity graph` volta ao padrão. Trocar não é piora: na passada que troca, a
dívida é comparada na granularidade da base, e o `--update` só pede motivo se ela piorou de verdade. O MUST segue por
grafo nas duas granularidades. Ocorrência é por nó ou aresta na maioria dos códigos; os que valem para o arquivo
inteiro (`yaml.unquoted-date`, `form.range.top.nodes`) contam 1 por grafo.

Um ganho passa e pede para travar: o grafo saiu de `failing` porque foi consertado, ou a dívida caiu. Um grafo
apagado não conta como conserto: o gate diz que ele saiu do corpus, e diz quando o corpus encolhe, para o PR
mostrar a remoção. Para travar, rode `kg_gate.py --update` no mesmo PR.

Sobre `--update`:
- sem base ainda, ele grava a primeira (rc 0);
- com uma piora e sem `--accept-regression "<motivo>"`, ele recusa (rc 1) e não grava nada;
- com o motivo, ele grava, e o motivo fica na base (um arquivo em `accepted/`; as regressões aceitas se
  acumulam).

**rc 0:** nada piorou, ou o vendor está íntegro. **rc 1:** algo piorou, ou o vendor diverge do carimbo.
**rc 2:** entrada quebrada, que nunca passa como verde:
- no `kg_gate.py`:
  - `--repo` não é um repo git;
  - a base está ausente (sem `--update`), ilegível ou fora do formato. Na pasta: `contract.json` com `contract` e
    `contract_sha256` como texto e, opcional, `granularity` como `graph` ou `node`; cada registro de `graphs/` com
    `graph` (o caminho), `id` (texto ou null), `must` como [códigos] e `should` como código → inteiro > 0. No arquivo
    de antes da 4.16.0: `contract` como texto, `failing` como caminho → [códigos], `debt` como código → inteiro ≥ 0,
    `accepted_regressions` como lista e, opcional, `granularity`;
  - um `.kg.yaml` não pôde ser lido.
- no `kg_vendor.py`:
  - o `--source` não é repo git, a tag não existe, ou o `spec/release.json` dela está ausente, ilegível ou
    declara outra tag;
  - uma entrada da release não cobre nenhum arquivo, ou um membro da tag não é arquivo regular;
  - o carimbo está ausente, ilegível ou fora do formato;
  - no `update`: o destino não é um vendor, ou é um vendor editado sem `--force`, ou faltou `--source` dentro
    de um vendor, ou o `--ref` não nomeia um commit do `--source`.

Desde a 4.24, o vendor trazido pelo `update --ref` (a bancada antes da tag) não é uma release: o `check` e o
`kg_gate.py` dão **rc 1** nele sem o `--allow-unreleased`, e o gate nunca grava a base a partir de um. Deixe essa
opção no comando da bancada, nunca no CI que guarda as suas releases.

Antes do commit (desde a 4.70): o `kg_gate.py --staged` julga o que o índice do git leva, os grafos staged e os grafos
que os citam por `external_edges`, num hook de pre-commit; o espelho traz o `.pre-commit-hooks.yaml` para o framework
pre-commit (manual, capítulo 5, «Conferir o que o commit leva»). Ele não substitui o passo de CI.

## 4. Atualizar a tag

O PR que muda a tag faz três coisas:
1. roda `kg_vendor.py update` com a tag nova, `git add vendor/kg-ssot` (o gate mede só arquivo rastreado) e
   `kg_vendor.py check --dest vendor/kg-ssot --index`, que confere o que o commit vai levar. Desde a 4.8.1, o vendor
   traz o próprio `.gitattributes` (`* -text`), para a regra de fim de linha do repositório não reescrever os bytes
   da release no índice. Quem sai de uma tag anterior à 4.8.1 roda o `update` duas vezes (a nota abaixo explica);
2. roda `kg_gate.py` e explica no PR a diferença que aparecer;
3. grava a base com `--update` quando o contrato muda a identidade. Desde a 4.16.0, isso não é obrigatório: sem
   veredito trocado, o gate passa com um aviso `· identidade` (em inglês, `· identity`), e o `--update` pode vir
   depois.

A partir da 4.47.0, acrescente `--verify-attestation` ao update para recusar a árvore que não bate com o manifesto que a
release atestou; pede o `gh` e a rede ([manual, capítulo 6](docs/manual/pt-BR/06-adocao-e-ci.md)). Num sandbox com o
cache do usuário (o `.cache` na pasta pessoal) só de leitura, rode com o `XDG_CACHE_HOME` apontando para um diretório gravável, porque o `gh` grava ali o
trust root do Sigstore; se a pasta de dados (`.local/share`) também for só de leitura, aponte também o `XDG_DATA_HOME` para um diretório gravável (visto num adotante em 2026-11). A verificação continua inteira. Desde a 4.82.0, o update que traz uma tag dessas sem conferir avisa no stderr, a menos que você passe `--no-verify-attestation`; o carimbo e o `check` mostram. Quando o verificador do Sigstore do `gh` não sobe, o update diz isso em vez de dar a release como reprovada.

A 4.82.0 e a 4.83.0 não têm atestação: o dono assinou o manifesto com uma chave SSH. Se o seu carimbo registra uma atestação, o update simples
para uma delas é recusado, e isso está certo: siga «Uma release assinada com chave SSH» no
[manual, capítulo 6](docs/manual/pt-BR/06-adocao-e-ci.md), e nunca use `--no-verify-attestation` como atalho.

Aviso novo no SHOULD sobe a dívida por desenho. As rampas do contrato (SHOULD hoje, MUST depois) chegam assim,
como compromisso medido.

Do contrato v4.28 em diante, a base grava a versão do contrato e um hash por nó. Com essa base, um código SHOULD que
um contrato posterior passa a emitir, num nó que não mudou (o conteúdo e as arestas que tocam nele), é dívida trazida
pelo contrato: o gate a mostra numa linha própria, ela não é piora, e o `--update` a grava sem `--accept-regression`;
ela só pode cair. O nó mudado ou novo é cobrado como antes. O update para a v4.28 encontra uma base gravada antes: na
pasta `.kg-ssot/gate/`, com o histórico do git (`fetch-depth: 0` no CI), o gate lê os grafos do commit que gravou a base
por último e a versão do contrato da tabela das identidades publicadas do kit (`spec/kg-contract-identities.json`),
então os avisos da v4.28 em nós que não mudaram desde aquele commit não pedem `--accept-regression`, com o kit no
vendor ou pelo pacote. Só estes casos vão com `--accept-regression "<motivo>"` uma vez, como antes, e o gate diz o
motivo: o arquivo único `--baseline X.json`, o clone raso, a base mudada desde o commit dela ou em commit nenhum e a
identidade fora da tabela. Nos dois casos, o `--update` desse PR grava a base nova.

Da `contract-v4.0.x` para a `contract-v4.1.x`, nenhum veredito muda: entram quatro avisos SHOULD (carimbo sem alvo,
testemunho em PROD, verificação antes do fato e decisão sem origem; a tabela está em
[`spec/conformance/README.pt-BR.md`](spec/conformance/README.pt-BR.md)). Se a dívida SHOULD subir (por desenho, quando o
corpus tem o que os avisos novos acusam), o `--update` desse PR vai com `--accept-regression "<motivo>"`; se não subir,
o `--update` grava a identidade nova sem motivo.

Da `kg-ssot-v4.7.x` para a `kg-ssot-v4.8.0`, o sha256 dos schemas não muda, e nenhum veredito MUST de `.kg.yaml` muda.
Entram três avisos SHOULD no `.kg.yaml`, os pontos do perfil JSON em rampa: `yaml.unsafe-integer` (inteiro fora de
±(2^53−1)), `yaml.lone-surrogate` (surrogate solto) e `yaml.depth-over-128` (mais de 128 coleções aninhadas). Um
grafo que tenha um desses ganha um código de dívida novo, e o `kg_gate.py` reprova até o `--update` com
`--accept-regression "<motivo>"`, ou até o grafo ser corrigido. A 4.8.0 foi medida nos 454 `.kg.yaml` de um repositório
adotante e nos deste repositório, e nenhum dispara os avisos novos.

Da `kg-ssot-v4.8.0` para a `kg-ssot-v4.8.1`, nem o contrato nem o leitor mudam. Muda o vendor: o `update` grava
`vendor/kg-ssot/.gitattributes` com `* -text`, e o carimbo passa a conferi-lo. Na 4.8.0, um repositório com regra de
fim de linha para `*.json` (`*.json text eol=lf`, por exemplo) normalizava no índice as duas fixtures da suíte que
têm CRLF de propósito, e o `kg_vendor.py check` reprovava num checkout novo, como o do CI, embora passasse na árvore
de trabalho.

**De qualquer tag anterior à 4.8.1, rode o update duas vezes.** O `update` roda pelo `kg_vendor.py` que já está no
vendor, e o de uma tag anterior traz a 4.8.1 sem gravar o `.gitattributes`. O `check` da 4.8.1 acusa isso ("rode o
update de novo"). O segundo `update`, já com o kit novo, grava o arquivo sem precisar de `--force`. Depois do
`git add`, o `check --index` confirma que o índice guarda os bytes da release. Outra saída é rodar o update uma vez
só, pelo clone da tag (`../kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.8.1 --dest vendor/kg-ssot`). Uma regra
própria para o vendor no `.gitattributes` da raiz (`vendor/kg-ssot/** -text`) continua valendo e pode ficar.

Da `kg-ssot-v4.53.0` para a `kg-ssot-v4.54.0`, entra o contrato v4.24, só SHOULD: nenhum grafo que passava reprova, e nenhum
veredito MUST muda. **Uma mudança de comportamento vem antes:** a política de áreas com `levels` tem de dar teto a toda
área compartilhada (a canônica e cada grupo, e com isso toda área que um papel lê). A política que deixa uma de fora, que
carregava na 4.53.0, agora é inválida (`ceilings: with levels, every shared area has a ceiling; without one: AREAS`):
o `kg-mcp` não sobe com ela (rc 2), o que já está rodando fecha no próximo recarregamento, e o `kg_gate.py
--classification-floor` para com `GATE BROKEN` (rc 2), mesmo que você use a política só para o piso. Antes do update,
dê teto a toda área compartilhada; para a área que deve servir todo nível conhecido, use o último de `levels`. A
política sem `levels` não muda. Para fixar a política, imprima o digest dela com `python3 -I -B
vendor/kg-ssot/tools/kg_policy.py digest ARQ` (com o pacote, `python3 -m kg_ssot.kg_policy digest ARQ`), commite-o num
arquivo e passe o mesmo `--area-policy-digest @ARQ` (ou `sha256:HEX`) ao `kg_gate.py` e ao `kg_mcp.py`, os dois nesta
release: a política com outro digest para o gate (rc 2) e impede o servidor de subir. Duas opções do gate são novas e
desligadas por padrão, as duas com `--area-policy`: `--classification-cites` reprova o grafo que cita, num campo
estruturado, um grafo rastreado de nível maior, e `--classification-downgrade` reprova a queda do nível de um grafo
frente à base (`--touched`, ou `--base REF` no modo da catraca) sem o registro dela em `meta.x_downgrade`, o perfil
canônico novo da trilha (`from`, `to`, `reason`, `approved_by`, `ref`, `date`), aprovado por alguém que não mudou o
nível. O schema SHOULD muda, então o gate imprime o aviso `· identity` na primeira rodada e passa (a não ser com
`--strict-identity`), e o `kg_gate.py --update` grava a identidade nova. O grafo que já traz um `x_downgrade` fora da
forma, ou num nó, ganha um aviso SHOULD que a linha de base por grafo ou por nó vê como dívida nova: conserte a forma
(manual, capítulo 3) ou registre-a com o motivo, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
--accept-regression "contract v4.24: the downgrade trail, debt that already existed"`. O grafo sem a chave não vê nada
novo. Uma conferência fica mais estrita: o `kg_trace.py` (e com ele o `kg_gate.py --sources`) agora lê um trace ou um
`provenance.source` sem os `<>` em volta e sem o prefixo `kg-node://`, e para num `?`, então esse valor que nomeia um
arquivo ausente agora é `missing` (rc 1), onde antes ficava sem julgamento. O vendor não traz ferramenta nova: a
release inteira acrescenta os 25 casos de conformidade de `spec/conformance/fixtures/latest/form/downgrade/`, e o perfil `gate` segue com 19 arquivos. Se você classifica por sensibilidade, leia a regra que o capítulo 6 agora declara ("Quem
lê por onde"): quem não é dev lê só pelo `kg-mcp` por HTTP atrás de um proxy que autentica, e as ferramentas de linha
de comando, o `kg_audit.py` e o `kg-mcp` por stdio ou com um armazém único leem todo nível, então entregue-os só a
dev.

Da `kg-ssot-v4.55.0` para a `kg-ssot-v4.56.0`, entra o contrato v4.26, só SHOULD: nenhum grafo que passava reprova, e
nenhum veredito MUST muda. O perfil canônico novo é o `x_processing_purpose`, no `meta`: a finalidade do tratamento do
dado que o grafo guarda, como uma lista de ponteiros para um vocabulário com versão fixada (`ref`, `scheme`, `release`,
`label`), julgada só pela forma, sem catálogo de finalidades no contrato (manual, capítulo 3). O schema SHOULD muda,
então o gate imprime o aviso `· identidade` na primeira rodada e passa (salvo com `--strict-identity`), e o
`kg_gate.py --update` grava a identidade nova. Um grafo que já traz um `x_processing_purpose` fora da forma, ou num nó,
ganha um aviso SHOULD que a base por grafo ou por nó vê como dívida nova: conserte a forma, ou registre com o motivo,
`python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contrato v4.26: a finalidade do
tratamento, dívida que já existia"`. Um grafo sem a chave não vê nada novo. Uma ferramenta ganha um subcomando e não
muda veredito: o `kg_migrate.py format --to json` passa o grafo de `.kg.yaml` a `.kg.json` e reescreve os ponteiros dos
grafos que o citam, com o gate antes e depois em todo arquivo tocado (manual, capítulo 5). O vendor não traz arquivo
novo, e o perfil `gate` segue com 21 arquivos. A release inteira acrescenta os 42 casos de conformidade de
`spec/conformance/fixtures/latest/form/purpose/` (a suíte passa de 745 para 787), e os links do README e do manual em
português do Brasil que a cópia vendorizada não resolvia estão corrigidos.

Da `kg-ssot-v4.56.0` para a `kg-ssot-v4.56.1`, o contrato não muda. O gate passa a medir os grafos `.kg.json` rastreados
como mede os `.kg.yaml`, em todos os modos. Um repositório sem `.kg.json` não vê nada novo. Um que rastreia `.kg.json`
fora de fixtures, do vendor e de `docs/materials` vê grafos novos na primeira rodada: os que passam no MUST sem dívida
SHOULD entram com `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update`; um que sobe a dívida ou reprova no MUST,
conserte ou registre,
`python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "os grafos .kg.json entraram no gate: dívida
que já existia"`. Para deixar um arquivo de fora de propósito, use `--exclude GLOB`.

Da `kg-ssot-v4.82.0` para a `kg-ssot-v4.83.0`, nada é obrigatório para o gate: o contrato (v4.37), a identidade dele e
os vereditos são os mesmos, e não há dívida de catraca a aceitar. O `kg_gate.py`, o `kg_validate.py --corpus` e o `kg_ask.py --root` têm um aviso novo, no stderr e com o mesmo código de
saída: quando o git não rastreia nenhum grafo na pasta, embora ela tenha arquivos de grafo. Com a release completa vendorizada e rastreada, os grafos dela contam, e o aviso não aparece. O `spec/release.json` declara `verdicts_changed: true` porque o código do gate e do validador mudou; só esse aviso mudou. O que você ganha, na release completa: o `tools/kg_texts.py`, um índice
por palavra dos textos privados que os seus nós citam, guardado fora do git, e o campo `unreadable` do `kg_ask.py`, que nomeia o
que ele não conseguiu ler (manual, capítulo 5). Se um script lê o código de saída do `kg_ask.py`: quando nenhum nó pôde ser lido por
isso, ele agora é `2`, e não `1` (com `--index-vectors`, e não `0`). O vendor completo traz um arquivo novo, o `tools/kg_texts.py`. No perfil `gate` não há arquivo novo, e mudam
o `ADOPTING.md`, o `spec/release.json`, o `tools/kg_gate.py`, o `tools/kg_validate.py`, o `locale/` e a tabela
`spec/kg-contract-identities.json` (que ganha a tag 4.83.0 na identidade 4.37). Esta release é assinada com uma chave SSH e não
tem atestação do GitHub: traga-a com os passos do manual, capítulo 6, «Uma release assinada com chave SSH». Ela não tem pacote: o PyPI, o npm, o GHCR, o MCP Registry e o arquivo MCPB seguem na 4.80.0, e o `rev` do hook do pre-commit também.

Da `kg-ssot-v4.81.0` para a `kg-ssot-v4.82.0`, nada é obrigatório para o gate: o contrato (v4.37), a identidade dele e
os vereditos são os mesmos, o gate não imprime aviso novo e não há dívida de catraca a aceitar. O que você ganha: com este kit no
seu repositório, um update que traz uma tag da 4.47.0 em diante sem conferir a atestação avisa no stderr, com o comando que
confere (o `--no-verify-attestation` o cala), e o carimbo guarda o motivo em `attestation_status` (manual, capítulo 6). Um update simples
para a 4.82.0, rodado pelo kit do seu repositório, ainda usa o antigo: não confere nada e não diz. Na release completa, o `kg_ask.py` lista em `unmatched_terms` as palavras da pergunta que nenhum nó
tem no label, no id ou na narrative (manual, capítulo 5). O vendor traz um arquivo novo, o `tools/kg_release_verify.py`. No perfil `gate` ele também é novo, e mudam o `ADOPTING.md`,
o `spec/release.json`, o `tools/kg_vendor.py`, o `locale/` e a tabela `spec/kg-contract-identities.json` (que ganha a tag 4.82.0
na identidade 4.37). Esta release é assinada com uma chave SSH e não tem atestação do GitHub: traga-a com os passos do
manual, capítulo 6, «Uma release assinada com chave SSH».

Da `kg-ssot-v4.80.0` para a `kg-ssot-v4.81.0`, nada é obrigatório para o gate: o contrato (v4.37), a identidade dele e
os vereditos são os mesmos, o gate não imprime aviso novo e não há dívida de catraca a aceitar. O que você ganha é uma
ferramenta nova na release completa, o `tools/kg_ask.py`: uma resposta curta a uma pergunta sobre os seus grafos,
citando o nó, ou uma abstenção com código de saída 1 quando nada casa bem o bastante (manual, capítulo 5). As opções
híbridas dele (`--vectors`, `--local-rerank`) ficam desligadas por padrão e ainda não foram medidas contra o critério
delas (nas perguntas de ajuste que ele respondeu, p95 de 6,03 s com o `--vectors` e de 9,09 s com o
`--vectors --local-rerank`, um processo novo por pergunta); elas pedem o extra
`vector`, e o `kg_ask.py --fetch-cross-encoder` traz o cross-encoder fixado. O cache dele vai para
`$XDG_CACHE_HOME/kg-ssot/ask/`, nunca para o seu repositório. O macOS não é testado. Ele não está no perfil `gate`, e
então um vendor com `--profile gate` não o traz. No perfil `gate` mudam o `ADOPTING.md`, o `spec/release.json` e a
tabela `spec/kg-contract-identities.json` (que ganha a tag 4.81.0 na identidade 4.37), e o vendor não traz arquivo novo; a release completa ganha o `tools/kg_ask.py`. Traga a
release com
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.81.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.79.0` para a `kg-ssot-v4.80.0`, nada é obrigatório para o gate: o contrato (v4.37), a identidade dele e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida de catraca para aceitar. O que você ganha é
uma ferramenta nova na release completa, o `tools/kg_index.py`: um índice SQLite derivado e só de leitura dos seus
grafos, com `build`, `export`, `delta`, `apply` e `recipe` (manual, capítulo 5). Ele nunca grava nos seus grafos, e o
`kg_query.py` e o servidor MCP não o leem; usá-lo é opcional, e o retrato vai aonde o `--out` mandar, então deixe-o
fora do git. O macOS não é testado. Ele não está no perfil `gate`, então um vendor com `--profile gate` não o traz. No
perfil `gate`, mudam o `ADOPTING.md`, o `spec/release.json`, o `locale/` (as mensagens em português da ferramenta
nova) e a tabela `spec/kg-contract-identities.json` (que ganha a tag 4.80.0 na identidade 4.37), e o vendor não traz
arquivo novo; a release completa ganha o `tools/kg_index.py`, o `spec/index-snapshot.schema.json` e o
`spec/index-delta.schema.json`. Traga a release com
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.80.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.78.0` para a `kg-ssot-v4.79.0`, nada muda para o gate, e **entra uma mudança de comportamento no
servidor MCP de referência** (`kg_mcp.py`): ele deixa de fora os mesmos caminhos que o `kg_query.py --root`. Por
padrão, `vendor/*`, `fixtures/*`, `*/fixtures/*`, `docs/materials/*` e toda pasta com o carimbo do vendor ficam
invisíveis para `kg_list`, `kg_get`, `kg_query`, `kg_terms` e `kg_history` (o `kg_get` de um caminho excluído
responde "não encontrado" e diz que o caminho está excluído), e `kg_write` / `kg_delete` ali são recusados. O
`--exclude GLOB` (repetível) soma padrões, e o `--no-default-excludes` tira os padrões e a regra do carimbo. **Se você
guarda grafos seus sob `vendor/`, `fixtures/` ou `docs/materials/` e os serve pelo servidor MCP, acrescente
`--no-default-excludes`** à linha de comando do servidor (ou à configuração do cliente que o sobe). No MCP Bundle (Claude Desktop), ligue
a opção da extensão **Include vendor and fixtures**: o bundle não recebe opções de linha de comando. O `kg_validate` e
o julgamento de cada gravação seguem com o armazém inteiro como corpus, e o `--max-graphs` segue contando os grafos
excluídos. Uma segunda correção: o `--read-only` deixa de
gravar qualquer coisa (com `--backend git`, ele acrescentava `.kg-store.lock` ao `.git/info/exclude` e criava esse
arquivo na raiz), e o `--init` com `--read-only` fica sem efeito. O contrato (v4.37), a identidade dele e os vereditos
são os mesmos, o gate não imprime aviso novo, e não há dívida de catraca para aceitar. No perfil `gate`, mudam o
`ADOPTING.md`, o `spec/release.json`, o `locale/` (as mensagens em português do servidor) e a tabela
`spec/kg-contract-identities.json` (que ganha a tag 4.79.0 na identidade 4.37), e o vendor não traz arquivo novo; na
release completa, mudam o `tools/kg_mcp.py`, o `tools/kg_store.py` e o `packaging/mcpb/`. Traga a release com
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.79.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.77.0` para a `kg-ssot-v4.78.0`, nada é obrigatório para o gate: o contrato (v4.37), a identidade dele e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida de catraca para aceitar. O que você ganha é
uma ferramenta nova na release completa, o `tools/kg_change.py`: um plano de mudança por id de nó para arquivos
`.kg.yaml`, com `check` (o diff e o veredito MUST, sem gravar), `apply` (todos os arquivos ou nenhum, com um recibo) e
`revert` (de volta aos bytes de antes, com o mesmo sha256). A receita, as operações e os limites estão no manual,
capítulo 8. Usá-lo é opcional; se usar, ponha `.kg-change/` (onde ficam os recibos) no seu `.gitignore`, a não ser que
queira guardá-los. Ele não está no perfil `gate`, então um vendor com `--profile gate` não o traz. No perfil `gate`,
mudam o `ADOPTING.md`, o `spec/release.json`, o `locale/` (as mensagens em português da ferramenta nova) e a tabela
`spec/kg-contract-identities.json` (que ganha a tag 4.78.0 na identidade 4.37), e o vendor não traz arquivo novo; a
release completa ganha o `tools/kg_change.py`. Traga a release com
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.78.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.76.0` para a `kg-ssot-v4.77.0`, entra o contrato v4.37, só SHOULD: nenhum grafo que passava
reprova, e nenhum veredito MUST muda. O evento externo gravado num nó ganha um perfil de nó canônico, o `x_event`, com
os nomes do núcleo do CloudEvents 1.0, julgado só quando presente (manual, capítulo 4): `id`, `source`, `specversion` e
`type` são obrigatórios, em texto não vazio, e o ausente alerta como `form.required.node.x_event.<atributo>`, o vazio
como `form.range.node.x_event.<atributo>`; `time`, `subject`, `datacontenttype` e `dataschema` são opcionais, em texto
não vazio; o `time` é data e hora RFC 3339 entre aspas (fora disso, `form.pattern.node.x_event.time`, e sem aspas,
`yaml.unquoted-date`); o atributo com `null`, que no JSON do CloudEvents quer dizer ausente, alerta como
`form.type.node.x_event.<atributo>`. O perfil é aberto e não confere duplicata: o mesmo `source` e `id` com `x_jti`
diferente na `provenance` é o reenvio legítimo. Quando um adaptador grava o evento, guarde três cuidados: o payload
(`data`, `data_base64`) fica fora do nó, com um ponteiro (`provenance.locator` ou uma chave `x_`; o `dataschema` fica para o
esquema) e um `sha256`, se precisar; o `source` nunca é caminho de máquina; e o `time` é texto entre aspas. O contrato
SHOULD muda, então o gate imprime o aviso `· identidade` uma vez, e o `python3 -I -B vendor/kg-ssot/tools/kg_gate.py
--update` grava a identidade nova. Os códigos novos olham só o próprio nó, então são dívida herdada num nó intacto
(`INHERIT_SINCE` 4.37), não piora. Onde o gate não consegue herdar (um nó que você muda, um clone raso, um
`--baseline X.json` único), a linha de base por grafo ou por nó vê o `x_event` fora de forma como dívida nova: conserte
o perfil, ou registre com o motivo, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression
"contrato v4.37: o perfil do evento externo, dívida que já existia"`. Um grafo sem a chave não vê nada novo. Medido em
2026-12-14, nenhum grafo rastreado deste repositório fora da suíte, nem do core no head daquele dia, usa `x_event` como
chave. O vendor não traz arquivo novo; a release completa ganha 13 casos de conformidade (a suíte vai de 1087 a 1100).
O `strict-1` não muda. **Esta é uma release de segurança.** Com o PyYAML até a 6.0.4, três caminhos da
release constroem inteiros em base 60: a saída humana do `kg_validate.py` na linha de comando (o `check()` dele, também com `--spike`), a
conferência de projeção do `kg_trace.py` (o frontmatter de uma página) e o `kg_migrate.py` (o arquivo de perfil). Um
YAML hostil com números sexagesimais longos custa então CPU quadrática: medido num grafo de 480 KB, 25,0 s contra 1,7 s
de um controle do mesmo tamanho. O gate, a saída `--format json` e o servidor MCP leem pelo perfil núcleo do YAML 1.2 e
não os constroem. A imagem OCI da 4.76.0 trazia a 6.0.4. As dependências fixadas sobem para o PyYAML 6.0.5
(`tools/requirements.txt`), que corrige a CVE-2026-142207. O que fazer, por canal: no pip, o `pip install -U kg-ssot` traz o PyYAML 6.0.5, porque o pacote passa a exigir
`PyYAML>=6.0.5` (se você fixa o PyYAML por conta própria, suba o pino para a 6.0.5); no vendor, reinstale o venv com
`--require-hashes -r vendor/kg-ssot/tools/requirements.txt`; na imagem, baixe a da 4.77.0 (a da 4.76.0 trazia a
6.0.4); a extensão do Claude Desktop e o hook do pre-commit (`kg-ssot-pre-commit`) instalam o `kg-ssot==4.77.0` e
recebem o mesmo piso; o pacote npm não usa o
PyYAML (o leitor dele é JavaScript, sobre o `ajv` e o `yaml`), então ali nada muda. O
`spec/release.json` declara `class: security`, com `contract_changed` e `verdicts_changed` true e a CVE em
`advisories`. No perfil `gate`, mudam o schema SHOULD, o
`tools/kg_validate.py`, o `tools/kg_gate.py`, o `locale/`, o `tools/requirements.txt`, o `ADOPTING.md`, o
`spec/release.json` e a tabela `spec/kg-contract-identities.json` (que ganha a identidade 4.37 com a tag 4.77.0), e o
vendor não traz arquivo novo. Traga a release com
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.77.0 --source
https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.75.0` para a `kg-ssot-v4.76.0`, nada é obrigatório para o gate: o contrato (v4.36), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida de catraca para aceitar. O que muda é o
vocabulário do `change.scope` do `spec/release.json`: o primeiro token dele também aceita `release`, para uma mudança no
metadado da própria release, e esta release o usa (`feature`, escopo `release change.scope`). Se a sua ferramenta de
atualização confere esse primeiro token contra uma lista fechada, acrescente `release` (veja
[Ler a classe da mudança](#ler-a-classe-da-mudança-desde-a-4750)). As ferramentas e a saída delas não mudam. No perfil
`gate`, mudam o `ADOPTING.md`, o `spec/release.json` e a tabela `spec/kg-contract-identities.json` (que ganha a tag
4.76.0 na identidade 4.36), e o vendor não traz arquivo novo. Traga a release com
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.76.0 --source
https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.74.0` para a `kg-ssot-v4.75.0`, nada é obrigatório para o gate: o contrato (v4.36), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida de catraca para aceitar. O que muda é
metadado para a ferramenta que automatiza a atualização: o `spec/release.json` ganha um objeto `change` com a classe da
release (esta declara `feature`, com `contract_changed` e `verdicts_changed` falsos), descrito em
[Ler a classe da mudança](#ler-a-classe-da-mudança-desde-a-4750) e no manual, capítulo 6. As ferramentas e a saída
delas não mudam. No perfil `gate`, mudam o `ADOPTING.md`, o `spec/release.json` e a tabela
`spec/kg-contract-identities.json` (que ganha a tag 4.75.0 na identidade 4.36), e o vendor não traz arquivo novo. Traga
a release com `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.75.0 --source
https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.73.0` para a `kg-ssot-v4.74.0`, nada é obrigatório para o gate: o contrato (v4.36), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida de catraca para aceitar. O que muda está na
release completa, fora do gate: no `xlsx`, o `kg_audit --view profile` grava como célula numérica o valor que é texto
e casa com o decimal do contrato (`"340.00"`), com as casas do próprio texto no formato, e a tabela de preço soma na
planilha (manual, capítulo 5). O número YAML, o texto que não é decimal, o texto com zero à esquerda na parte inteira (`"007"`, um código que perderia os zeros) e o decimal além do que o Excel guarda (mais de
15 dígitos significativos ou mais de 30 casas) seguem texto; o `csv` e o `json` não mudam. No perfil `gate`, mudam o
`ADOPTING.md`, o `spec/release.json` e a tabela `spec/kg-contract-identities.json` (que ganha a tag 4.74.0 na
identidade 4.36), e o vendor não traz arquivo novo. Traga a release com `python3 -I -B
vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.74.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.72.0` para a `kg-ssot-v4.73.0`, entra o contrato v4.35, só SHOULD: nenhum grafo que
passava reprova, e nenhum veredito MUST muda. O item de tabela de preço ganha um perfil de nó canônico, o
`x_price_item`, só com o núcleo que uma decisão selada em 2026-12-11 assentou (manual, capítulo 4): `price`,
`unit_amount` e `flat_amount`, no perfil e em cada item de `tiers`, vão como texto decimal entre aspas, na unidade
maior da moeda, e o número sem aspas alerta como `form.type.node.x_price_item.<campo>`, o texto que não é decimal como
`form.pattern.node.x_price_item.<campo>`; `price_currency` é o código da ISO 4217 em maiúsculas, e fora disso alerta
como `form.type|pattern.node.x_price_item.price_currency`. O perfil é aberto: as outras chaves são livres, e a fonte
vai no `provenance`. O contrato SHOULD muda, então o gate imprime o aviso `· identidade` uma vez, e o
`python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` grava a identidade nova. Os códigos novos olham só o próprio
nó, então são dívida herdada num nó intacto (`INHERIT_SINCE` 4.35), não piora; o gate agora conta cada ocorrência de um
código no nó ao decidir a herança, então o nó cujas faixas levam todas número sem aspas é herdado inteiro.
**Correção:** isso também conserta o falso `PIOROU` 0 → 1 num nó intacto para códigos herdados que se repetem no nó,
como o `form.type.node.x_decision.rejected.item` (desde o v4.32). Se você já
usa a chave `x_price_item` com números, ponha as aspas quando tocar o nó. Medido em 2026-12-11, nenhum grafo rastreado
deste repositório fora da suíte e das fixtures de teste, nem do core no head daquele dia, usa `x_price_item` como chave.
O vendor não traz arquivo novo; a release completa ganha 15 casos de conformidade (a suíte vai de 1068 a 1083). O
`strict-1` não muda.
Na mesma release entra o contrato v4.36, também só SHOULD: um `x_verification` com `external_truth` em texto não vazio
e sem `external_relation` alerta como `form.required.node.x_verification.external_relation`, em qualquer verdict,
porque sem essa chave o `integrity.verification-diverged-without-third-party` (v4.34) não pode disparar. O mesmo
`--update` acima grava a identidade das duas versões. O código olha só o próprio nó, então é dívida herdada num nó
intacto (`INHERIT_SINCE` 4.36); quando tocar esse nó, declare o `external_relation` (`third_party`, `organization` ou
`self`). Medido em 2026-12-11, nenhum nó de grafo rastreado deste repositório fora da suíte, nem do core no head
daquele dia, traz `x_verification.external_truth`. A release completa ganha mais 4 casos (a suíte vai de 1083 a 1087).
No perfil `gate`, mudam o schema SHOULD, o `tools/kg_validate.py`, o `tools/kg_gate.py`, o `locale/`, o `ADOPTING.md`,
o `spec/release.json` e a tabela `spec/kg-contract-identities.json` (que ganha a identidade 4.36 com a tag 4.73.0), e o
vendor não traz arquivo novo. Traga a release com `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag
kg-ssot-v4.73.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.71.0` para a `kg-ssot-v4.72.0`, nada é obrigatório para o gate: o contrato (v4.34), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida de catraca para aceitar. O que muda está na
release completa, fora do gate: o `tools/kg_audit.py` ganha o `--view profile --profile <chave>`, que dispõe qualquer
perfil `x_` numa planilha derivada do grafo, uma linha por nó que tem o perfil e uma coluna por chave dele, em xlsx,
csv, json e human (manual, capítulo 5). O caso de uso é a tabela de preço: cada item cobrado é um nó com um perfil
`x_`, e a planilha nunca diverge do grafo. A saída json tem schema próprio, o `spec/audit-profile.schema.json`, novo na
release completa. No perfil `gate`, mudam o `locale/`, o `ADOPTING.md`, o `spec/release.json` e a tabela
`spec/kg-contract-identities.json` (que ganha a tag 4.72.0 na identidade 4.34), e o vendor não traz arquivo novo.
Traga a release com `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.72.0 --source
https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.70.0` para a `kg-ssot-v4.71.0`, entra o contrato v4.34, só SHOULD: nenhum grafo que
passava reprova, e nenhum veredito MUST muda. O perfil de verificação (`x_verification`, v4.33) passa a dizer de quem
é a verdade externa e por que uma conferência ficou unverifiable, por uma decisão selada em 2026-12-11 que se apoia nas normas
internacionais de auditoria de evidência de auditoria e de confirmação externa, ISA 500 e ISA 505 (manual, capítulos 3
e 4): duas chaves opcionais, `external_relation` (`third_party`, `organization` ou `self`) e `unresolved_reason` (texto
não vazio), e um aviso do leitor, `integrity.verification-diverged-without-third-party` (o verdict `diverged` com
`external_truth` não vazio e `external_relation` `self` ou `organization`: essa fonte não refuta sozinha, então a
`divergence` diz em que mais a refutação se apoia, ou a confiança baixa). Sem `external_relation`, nada alerta (até a v4.36). **Um código troca por outro:** o
`form.exclusive.node.x_verification` sai, e `external_truth` com o verdict `unverifiable` e sem `unresolved_reason`
passa a alertar como `form.required.node.x_verification.unresolved_reason`. O contrato SHOULD muda, então o gate
imprime uma vez o aviso `· identity`, e o `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` grava a identidade
nova. Os códigos novos olham só o próprio nó, que o hash do nó cobre, e por isso são dívida herdada num nó intacto
(`INHERIT_SINCE` 4.34), não piora, e o código que saiu deixa a `INHERIT_SINCE`. Se a sua linha de base guarda a dívida
por código, ela vê o `form.exclusive.node.x_verification` sumir e o
`form.required.node.x_verification.unresolved_reason` aparecer no mesmo nó. Se ainda acusar isso como piora,
acrescente o `unresolved_reason` ao perfil, ou registre com o motivo, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py
--update --accept-regression "contrato v4.34: o unresolved_reason substitui o aviso exclusivo, dívida que já
existia"`. Medido em 2026-12-11, nenhum grafo rastreado deste repositório fora da suíte e das fixtures de teste, nem do
primeiro adotante no head daquele dia, tem `external_truth` com o verdict `unverifiable` ou usa `external_relation`,
então ninguém ganha dívida nova hoje. A release também corrige o `tools/kg_gate.py --staged`, que quebrava com rc 2
num grafo excluído do índice do git que não é UTF-8: agora esse grafo não é julgado, como no modo completo, e um grafo
julgado que o cita por `external_edges` e perde a ponta ainda reprova. O vendor não traz arquivo novo. No perfil
`gate`, mudam o schema SHOULD, o `tools/kg_validate.py`, o `tools/kg_gate.py`, o `locale/`, o `ADOPTING.md`, o
`spec/release.json` e a tabela `spec/kg-contract-identities.json` (que ganha a identidade 4.34 com a tag 4.71.0); a
release completa ganha 17 casos de conformidade e perde 1 (a suíte vai de 1052 a 1068). Traga a release com `python3
-I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.71.0 --source https://github.com/marciocar/kg-ssot`.
O `strict-1` não muda.

Da `kg-ssot-v4.69.0` para a `kg-ssot-v4.70.0`, nada é obrigatório para o gate: o contrato (v4.33), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida de catraca para aceitar. Duas coisas mudam
para você. O `tools/kg_gate.py` ganha o `--staged`, o modo do pre-commit: ele julga o que o índice do git leva, os
grafos staged e os grafos que os citam por `external_edges`, e nunca lê o disco; o espelho leva um
`.pre-commit-hooks.yaml` para o framework pre-commit (manual, capítulo 5, «Conferir o que o commit leva»). E a saída
humana do `tools/kg_query.py --fields` mostra cada campo pedido numa linha recuada abaixo do nó; o JSON e a forma curta
não mudam. No perfil `gate`, mudam o `tools/kg_gate.py`, o `tools/kg_query.py`, o `locale/`, o `ADOPTING.md`, o
`spec/release.json` e a tabela `spec/kg-contract-identities.json` (que ganha a tag 4.70.0 na identidade 4.33), e o
vendor não traz arquivo novo. Traga a release com `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag
kg-ssot-v4.70.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.68.0` para a `kg-ssot-v4.69.0`, nada é obrigatório para o gate: o contrato (v4.33), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida a aceitar na catraca. O que muda para você
são dois comportamentos do `tools/kg_validate.py`. Primeiro, o `--json OUT` agora recusa o destino que termina em
`.kg.yaml` ou `.kg.json`, ou que é um dos arquivos lidos (o mesmo caminho resolvido, ou um hardlink): dá rc 2 e nada é
gravado, onde antes o grafo era trocado pelo relatório do spike sem aviso; a pasta que não existe dá rc 2 com mensagem,
no lugar de um traceback com rc 1. Um script que gravava o relatório por cima de um grafo, ou numa pasta que ele não
tinha criado, agora falha: aponte o `--json` para um arquivo de relatório numa pasta que existe. Segundo, o `message` do
`integrity.dangling-from`, `-to`, `-trigger` e `-on` muda de texto, também no veredito do `--format json`; o `code` e o
rc não mudam, então um script que decide pelo `code` não vê nada, e um que comparava o texto do `message` precisa
comparar o `code`. O leitor também ganha o `--explain CÓDIGO` (explica um código sem ler arquivo), e o
`spec/kg-query-recipes.json` ganha a receita `dissect-triggers` (19 receitas); fora do perfil `gate`, o
`tools/kg_migrate.py` ganha o `dates plan|apply` e o `kg_schema_help` do MCP aceita um `node_type` (manual, capítulos 5
e 9). No perfil `gate`, mudam o `tools/kg_validate.py`, o `locale/`, o `spec/kg-query-recipes.json`, o `ADOPTING.md`, o
`spec/release.json` e a tabela `spec/kg-contract-identities.json` (que ganha a tag 4.69.0 na identidade 4.33), e o
vendor não traz arquivo novo. Traga a release com `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag
kg-ssot-v4.69.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.67.0` para a `kg-ssot-v4.68.0`, nada é obrigatório para o gate: o contrato (v4.33), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida a aceitar na catraca. Códigos de saída do
`tools/kg_query.py` mudam: o `--edge-type` desconhecido (um tipo que não está no enum de `edge_type` do contrato nem é
usado pelo corpus) dava rc 0 com só o nó do centro e agora dá rc 2, com o valor e a lista dos válidos; a minúscula é
lida como o tipo, com aviso no stderr, e o `--edge-type` numa consulta que não percorre aresta é recusado (rc 2) em vez
de ignorado, e o `--edges --edge-type`, rc 2 até aqui, agora filtra as arestas. Um script que chamava o `kg_query` com um tipo assim e esperava rc 0 agora falha: conserte o tipo, ou tire a opção onde nenhuma aresta é percorrida. O
`kg_query` também ganha receitas com nome (`--recipe`, do `spec/kg-query-recipes.json`), o `--ids-file` e o
`--exclude-ids-file`, comparação de números no `--where` e o `--format brief` (manual, capítulo 5). No perfil `gate`,
mudam o `tools/kg_query.py`, o `locale/`, o `ADOPTING.md`, o `spec/release.json` e a tabela
`spec/kg-contract-identities.json` (que ganha a tag 4.68.0 na identidade 4.33), e o vendor traz um arquivo novo, o
`spec/kg-query-recipes.json`. Traga a release com `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag
kg-ssot-v4.68.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.66.2` para a `kg-ssot-v4.67.0`, nada é obrigatório para o gate: o contrato (v4.33), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida a aceitar na catraca. O leitor explica mais.
Todo código MUST da suíte de conformidade agora sai com `hint` (manual, capítulo 6); a dica dos cinco códigos do
`strict-1` aparece abaixo do aviso no `kg_validate.py --where`, e o `kg_gate.py --touched` imprime a dica do leitor
abaixo de cada dívida em nó tocado. Só se acrescenta texto: códigos, chaves e códigos de saída não mudam, então um CI
que decide pelo `code` não vê nada novo. A release completa ganha o `spec/examples/`, um grafo mínimo por tipo de nó,
que não está no perfil `gate`. No perfil `gate`, mudam o `tools/kg_validate.py`, o `tools/kg_gate.py`, o `locale/`, o
`ADOPTING.md`, o `spec/release.json` e a tabela `spec/kg-contract-identities.json` (que ganha a tag 4.67.0 na
identidade 4.33); o vendor não traz arquivo novo. Traga a release com `python3 -I -B
vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.67.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.66.1` para a `kg-ssot-v4.66.2`, nada é obrigatório para o gate: o contrato (v4.33), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida a aceitar na catraca. É uma correção no
`tools/kg_store.py` (manual, capítulo 5) e no registro de execuções do `tools/kg_rituals.py`: os dois agora separam os
registros do JSON Lines só por `\n`, então um U+2028, U+2029 ou U+0085 dentro de uma mensagem não corrompe mais o
armazém nem esconde uma execução, e o armazém grava esses três escapados. No perfil `gate`, mudam o
`tools/kg_rituals.py`, o `ADOPTING.md`, o `spec/release.json` e a tabela `spec/kg-contract-identities.json` (que ganha a
identidade 4.33 da 4.66.1, com as tags 4.66.1 e 4.66.2); o vendor não traz arquivo novo. Traga a release com `python3 -I
-B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.66.2 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.66.0` para a `kg-ssot-v4.66.1`, nada é obrigatório para o gate, a não ser que você o rode com
`--strict-identity`, e nenhum veredito muda: o contrato segue v4.33, e a superfície da release deixa de prometer uma v5
ou um MUST futuro. Não há v5 prevista (decisão de 2026-11-28): o contrato segue v4, com o perfil opcional `strict-1`,
que não muda. Só muda texto: as descrições do esquema SHOULD, do `spec/kg-migrate-profile.schema.json` e de dois
manifestos de fixture, a dica do `form.deprecated.node.provenance.method` no `tools/kg_validate.py` e a sua tradução em
português do Brasil (com a tradução da dica do `form.pattern`), este guia, o manual e o README da suíte de conformidade. A identidade do contrato é o sha256 dos
bytes dos dois esquemas, então ela muda enquanto a versão do contrato segue v4.33: o gate imprime o aviso `· identity`
na primeira rodada e passa (a não ser com `--strict-identity`), e o `python3 -I -B vendor/kg-ssot/tools/kg_gate.py
--update` grava a identidade nova. Não há dívida a aceitar na catraca. No perfil `gate`, mudam o esquema SHOULD, o
`tools/kg_validate.py`, o `locale/`, o `ADOPTING.md`, o `spec/release.json` e a tabela
`spec/kg-contract-identities.json` (que ganha a tag 4.66.0 na identidade 4.33); o vendor não traz arquivo novo. Traga a
release com `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.66.1 --source
https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.65.0` para a `kg-ssot-v4.66.0`, nada é obrigatório para o gate: o contrato (v4.33), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida a aceitar na catraca. É uma correção no
`tools/kg_store.py` (manual, capítulo 5), a pedido de um adotante: vários processos que abrem
`kg_store.open_store(..., init=True)` na mesma raiz nova e aninhada ao mesmo tempo não falham mais. A raiz é criada com
`exist_ok` (os ancestrais também), e a conferência de diretório e não symlink continua depois dela; no armazém git, o
`git init` roda sob a trava do armazém (`.kg-store.lock`), e quem chega depois dela acha o `.git` pronto. O vendor não
traz arquivo novo. No perfil `gate`, muda só a tabela `spec/kg-contract-identities.json`, que ganha a identidade 4.33
com a tag 4.65.0 (a identidade em si não muda); o `tools/kg_store.py` está na release completa, não no perfil `gate`.
Medido em 2026-12-06 com 4 processos abrindo a mesma raiz nova, 30 rodadas por backend: antes, 30, 29 e 28 rodadas
falharam no `disk`, no `versioned` e no `git`; depois, 0 de 30 em cada um. Traga a release com `python3 -I -B
vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.66.0 --source https://github.com/marciocar/kg-ssot`.

Da `kg-ssot-v4.64.0` para a `kg-ssot-v4.65.0`, entra o contrato v4.33, só SHOULD: nenhum grafo que passava reprova, e
nenhum veredito MUST muda. É o perfil de verificação, a pedido de um adotante que confere por um caminho independente
toda inferência sobre um conjunto de dados antes de entregá-la (manual, capítulos 3 e 4): o perfil de nó
`x_verification` (`method`, `independent_path` e `verdict` obrigatórias, um `external_truth` opcional e o `divergence`,
obrigatório quando o verdict é `diverged`) no nó `evidence`, o `form.exclusive.node.x_verification` para o
`external_truth` com o verdict `unverifiable`, o `form.misplaced.node.x_verification` em outro tipo de nó, e dois avisos
do leitor, `integrity.verification-without-delivery` e `integrity.verification-verdict-edge-mismatch`. A entrega é a
aresta que sai da verificação (`SUPPORTS`, `REFUTES` ou `TRACES_TO`), não um campo. O vendor não traz arquivo novo. No
perfil `gate`, mudam o schema SHOULD, o `tools/kg_validate.py`, o `tools/kg_gate.py`, as mensagens em português do
Brasil em `locale/` e a tabela `spec/kg-contract-identities.json` (que ganha a identidade 4.32 com a tag 4.64.0); a
release completa ganha também 46 casos de conformidade novos (a suíte vai de 995 a 1041). O contrato SHOULD muda, então
o gate imprime uma vez o aviso `· identity`, e o `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` grava a
identidade nova. Os códigos de forma do `x_verification` e os dois avisos olham só o próprio nó e as arestas que saem
dele, que o hash do nó cobre, e por isso são dívida herdada num nó intacto (`INHERIT_SINCE` 4.33), não piora, menos a
chave desconhecida dentro do perfil (`form.unknown-key.node.x_verification.<nome>`), que compara como antes. Se a linha
de base por nó ainda acusar piora, conserte o perfil ou registre com o motivo, `python3 -I -B
vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contrato v4.33: o perfil de verificação, dívida que já
existia"`. Medido em 2026-12-05, nenhum grafo rastreado deste repositório fora da suíte nem do primeiro adotante, no
commit fixado e no head daquele dia, usa `x_verification`, então ninguém ganha dívida nova hoje. Traga a release com
`python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.65.0 --source
https://github.com/marciocar/kg-ssot`. O `strict-1` não muda.

Da `kg-ssot-v4.63.0` para a `kg-ssot-v4.64.0`, entra o contrato v4.32, só SHOULD: nenhum grafo que passava reprova, e
nenhum veredito MUST muda. É o ledger de decisões, pedido pelo primeiro adotante, que registra cada decisão do dia como
nó datado, num grafo por mês por repositório (manual, capítulos 3 e 4): o perfil de nó `x_decision` (`decided_by`,
`source_url`, `rejected` e `theme`, todas obrigatórias) no nó `decision`, o `form.misplaced.node.x_decision` em outro
tipo de nó, e um aviso do leitor, `integrity.decision-theme-without-supersedes`. O que a decisão substitui é a aresta
`SUPERSEDES`, não um campo. O vendor não traz arquivo novo. No perfil `gate`, mudam o schema SHOULD, o
`tools/kg_validate.py`, o `tools/kg_gate.py`, as mensagens em português do Brasil em `locale/` e a tabela
`spec/kg-contract-identities.json` (que ganha a identidade 4.31 com a tag 4.63.0); a release completa ganha também 49
casos de conformidade novos (a suíte vai de 946 a 995). O contrato SHOULD muda, então o gate imprime uma vez o aviso
`· identity`, e o `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` grava a identidade nova. Os códigos de forma
do `x_decision` olham só o próprio nó, e por isso são dívida herdada num nó intacto (`INHERIT_SINCE` 4.32), não piora,
menos a chave desconhecida dentro do perfil (`form.unknown-key.node.x_decision.<nome>`), que compara como antes. O aviso
novo não é herdado: depende do tema, do status e das arestas de outra decisão, então a decisão intacta que passa a avisar
porque outra decisão do mesmo tema fechou compara como antes e pede `--accept-regression`, ou a aresta `SUPERSEDES` que
falta. Medido em 2026-12-05, nenhum grafo rastreado deste repositório fora da suíte nem do primeiro adotante, no commit
daquele dia, usa `x_decision` ou a chave `theme`, então ninguém ganha dívida nova hoje. Traga a release com `python3 -I
-B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.64.0 --source https://github.com/marciocar/kg-ssot`. O
`strict-1` não muda.

Da `kg-ssot-v4.62.0` para a `kg-ssot-v4.63.0`, entra o contrato v4.31, só SHOULD: nenhum grafo que passava reprova, e
nenhum veredito MUST muda. É o nó de medição, pedido pelo primeiro adotante para a aderência medida da esteira dele
(manual, capítulos 3 e 4): o perfil de nó `x_measurement` (`metric`, `window`, `source`, um `fp_sample` opcional e
`contestable_by`), três avisos do leitor, `integrity.measurement-without-rule`, `integrity.measurement-window-inverted`
e `integrity.measurement-fp-exceeds-sample`, e o `provenance.scheme: receipt`, julgado só pela forma. A regra versionada
(`x_criterion` e `x_measured_under`, v4.12) não muda. O vendor não traz arquivo novo. No perfil `gate`, mudam o schema
SHOULD, o `tools/kg_validate.py`, o `tools/kg_gate.py`, o `tools/kg_trace.py`, as mensagens em português do Brasil em
`locale/` e a tabela `spec/kg-contract-identities.json` (que ganha a tag 4.62.0 na identidade 4.30); a release completa
ganha também 65 casos de conformidade novos (a suíte vai de 881 a 946). O contrato SHOULD muda, então o gate imprime uma
vez o aviso `· identity`, e o `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` grava a identidade nova. Os três
avisos e os códigos de forma do `x_measurement` olham só o próprio nó, e por isso são dívida herdada num nó intacto, não
piora. Dois casos comparam como antes e pediriam `--accept-regression`: a chave desconhecida dentro do perfil
(`form.unknown-key.node.x_measurement.<nome>`) e o locator `receipt` fora da forma
(`form.pattern.node.provenance.locator`). Medido em 2026-12-04, nenhum grafo rastreado deste repositório fora da suíte
nem do primeiro adotante, no commit daquele dia, usa `x_measurement` ou `scheme: receipt`, então ninguém ganha dívida
nova hoje. Traga a release com `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.63.0 --source
https://github.com/marciocar/kg-ssot`. O `strict-1` não muda.

Da `kg-ssot-v4.61.0` para a `kg-ssot-v4.62.0`, nada é obrigatório para o gate: o contrato (v4.30), a sua identidade e
os vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida a aceitar na catraca. É uma correção na
saída do `kg_trace projection` da 4.60.0 (manual, capítulo 5), relatada pelo primeiro adotante ao subir o seu pin para
a 4.61.0. O vendor não traz arquivo novo. No perfil `gate`, muda o `tools/kg_trace.py`, e mudam também as mensagens
pt-BR dele em `locale/` e a tabela `spec/kg-contract-identities.json`, que ganha a tag 4.61.0 (a identidade 4.30 não
muda); a release completa ganha também o `spec/projection.schema.json` novo. Desde a 4.60.0, a página que declara a projeção só pelo `kg:`
também alimentava `uncited`, `elsewhere`, `outside` e `superseded_cited`, misturada às páginas do `projection_of`.
Essas entradas agora vão a `kg_uncited`, `kg_elsewhere`, `kg_outside` e `kg_superseded_cited`, com a mesma forma, e as
quatro chaves antigas voltam a ter só páginas do `projection_of`, como antes da 4.60.0. Todas são avisos, então o rc
não muda. Se você lia `uncited`, `elsewhere`, `outside` ou `superseded_cited` do JSON da projeção para ver as páginas
do `kg:`, leia agora as chaves `kg_*`. As quatro chaves são aditivas na `kg-ssot.projection/1`, fora do `required`; se
você valida a saída contra a sua cópia do `spec/projection.schema.json`, que tem `additionalProperties: false`,
atualize a cópia, como na 4.60.0. Medido em 2026-12-02, rc 0 antes e depois, com as mesmas páginas: no primeiro
adotante, no commit daquele dia e sem `--with`, toda entrada das quatro chaves antigas vinha de páginas do `kg:` e muda de chave (46
páginas que não citam id, 123 ids em outro grafo, 31 em outro repositório não lido e 36 superseded ou refuted); neste
repositório, mudam 3, 62, 6 e 14, e ficam 1, 8 e 14 entradas do `projection_of` em `elsewhere`, `outside` e
`superseded_cited`.

Da `kg-ssot-v4.60.0` para a `kg-ssot-v4.61.0`, nada é obrigatório: o contrato (v4.30), a sua identidade e os
vereditos são os mesmos, o gate não imprime aviso novo, e não há dívida a aceitar na catraca. O perfil `gate` não traz
arquivo novo e segue com os seus 21 arquivos. A release fecha o lote final da decisão da v5 com os candidatos 4 e 11. O
candidato 4, o rótulo factual curto, já era o aviso `form.range.node.label` (SHOULD do contrato desde o v2, até 280
caracteres contados em code points do Unicode): o limite não muda, então a contagem de rótulos acima de 280 é a mesma
antes e depois (2.160 nós no primeiro adotante, no commit de 2026-11-30; 220 nós em 9 dos 51 grafos deste
repositório). A release completa traz 2 casos de conformidade em `spec/conformance/fixtures/latest/form/narrative/` (a
suíte vai de 879 a 881): um rótulo de 140 letras, cada uma seguida de um acento combinante na forma decomposta do
Unicode (NFD), tem 280 code points e não alerta, e uma letra a mais alerta; um leitor seu que conta bytes, passa à
forma composta (NFC) ou conta o que uma pessoa vê como caractere reprova num deles. O candidato 11 é só documentação
(manual, capítulo 3): a direção da escala do `source_tier` fica escrita. Se você carimba tier, 10 é a fonte mais forte
e 3 ou menos é fraca; tier 1 não é «fonte primária». Medido em 2026-11-30, cerca de uma leitura invertida em 3.366 nós
com tier (2.040 no primeiro adotante, no commit daquele dia, e 1.326 neste repositório); o destino do candidato 11
segue aberto com o mantenedor.

Da `kg-ssot-v4.59.0` para a `kg-ssot-v4.60.0`, nada é obrigatório: o contrato (v4.30) e os vereditos são os mesmos, o
vendor não traz arquivo novo, o gate não imprime aviso novo, e não há dívida a aceitar na catraca. É mudança de
ferramenta, o candidato 15 da decisão da v5 (manual, capítulo 5). O `kg_trace projection` passa a ler a chave `kg:` de
uma migalha ou de um resumo como a declaração da sua projeção: a página com `kg:` e sem `projection_of`, que a varredura
pulava, é conferida e conta em `kg_pages`. Nada nela reprova, então o rc não muda: o id que não resolve em nenhum grafo
do `kg:` vai a `kg_missing`, o `kg:` que não nomeia um grafo que se lê vai a `kg_unresolved`, o grafo do `kg:` que o
`projection_of` não lista vai a `kg_mismatch`, e a página que só o `kg:` traz e que não se lê (o frontmatter que não se
lê ou o corpo fora de UTF-8), ou que tem o `projection_ignore` ou o `projection_faithful` malformado, vai a
`kg_broken`, todos avisos. Medido em 2026-11-30, rc 0 antes e depois: no primeiro adotante, no commit daquele dia, 1 página conferida antes
e 174 depois; neste repositório, 48 e 73. As páginas novas também alimentam `elsewhere`, `outside`, `uncited` e
`superseded_cited`. As cinco chaves são aditivas na `kg-ssot.projection/1`; se você valida a saída contra a sua cópia do
`spec/projection.schema.json`, que tem `additionalProperties: false`, atualize a cópia, como no `superseded_cited` da
4.46.0. Para a página reprovar no id que falta, declare `projection_of`.

Da `kg-ssot-v4.58.0` para a `kg-ssot-v4.59.0`, entra o contrato v4.30, só SHOULD: nenhum grafo que passava reprova, e
nenhum veredito MUST muda. É um aviso do leitor da decisão da v5 (manual, capítulo 4). `integrity.inverted-supports`
avisa na aresta `SUPPORTS` da lista `edges` que sai de uma `claim`, `decision`, `rule` ou `policy` e chega a uma
`evidence` do mesmo grafo; é raro (9 arestas em 4 grafos deste repositório fora das fixtures da suíte de conformidade, e 47 arestas no core). O conserto é trocar
`from` e `to`, ou, quando a `evidence` agrega ou reafirma a afirmação, ou a afirmação só levou à medição, usar
`TRACES_TO` saindo da `evidence` no lugar da troca. A aresta entre grafos não é julgada. O contrato SHOULD muda, então o
gate imprime uma vez o aviso `· identity`, e o `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` grava a
identidade nova. O aviso depende do `node_type` das duas pontas da aresta, que o hash do nó não vê, por isso não é
dívida herdada: onde aparecer, vire a seta, ou grave a dívida uma vez, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py
--update --accept-regression "contrato v4.30: arestas SUPPORTS invertidas"`. O `strict-1` não muda.

Da `kg-ssot-v4.57.0` para a `kg-ssot-v4.58.0`, entra o contrato v4.29, só SHOULD: nenhum grafo que passava reprova, e
nenhum veredito MUST muda. São dois avisos do leitor da decisão da v5 (manual, capítulo 4). `integrity.trace-not-a-path`
avisa no `trace` com comando ou prosa no lugar de caminho, URL ou nó; é frequente (913 dos 3324 nós deste repositório e
1673 dos 9507 nós do core, de 18% a 27%), e o conserto é deixar no `trace` só a âncora e levar o
como foi medido para `provenance.method` e o lugar dentro da fonte para `provenance.locator`. É dívida trazida pelo
contrato: com a pasta `.kg-ssot/gate/` e o histórico do git (`fetch-depth: 0` no CI), o nó intacto desde o commit que
gravou a linha de base não piora e não pede `--accept-regression`; rode `python3 -I -B vendor/kg-ssot/tools/kg_gate.py
--update` para gravar a identidade nova. `integrity.answered-question-open` avisa na `question` pendente que um nó
assentado `SUPERSEDES`, ou que uma `decision` `done` `SUPPORTS` ou `TRACES_TO`; depende do status de outro nó, por isso
não é dívida herdada. Onde aparecer, feche a pergunta (`done`), ou, se ela de fato segue aberta, vire a aresta (a pergunta
`TRACES_TO` a decisão de onde nasceu), ou grave a dívida uma vez, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
--accept-regression "contrato v4.29: perguntas respondidas que seguem abertas"`. O mesmo comando cobre o
`integrity.trace-not-a-path` nos quatro casos em que a dívida herdada não vale (o arquivo único `--baseline X.json`, o
clone raso, a linha de base mudada depois do commit ou fora de commit, e a identidade fora da tabela). O `strict-1` não
muda.

Da `kg-ssot-v4.56.1` para a `kg-ssot-v4.57.0`, entram os contratos v4.27 e v4.28, só SHOULD: nenhum grafo que passava
reprova, e nenhum veredito MUST muda (uma exceção no gate: um nó tocado que já usava uma chave `x_valid_from_status`
própria ao lado de `valid_from` passa a reprovar no `--touched`). O v4.27 traz o sinônimo condicional do `x_term` (`scope.level: condition` com
`scope.when`); o v4.28 traz o `x_valid_from_status` (`unknown` ou `none`) e quatro avisos, entre eles o
`integrity.web-evidence-without-valid-from`, para evidência web de impacto 4 ou mais sem `valid_from` (manual,
capítulo 4). O gate ganha o perfil estrito opcional `strict-1` (`--touched BASE --profile strict-1`) e o
`--profile-report`, e a dívida trazida pelo contrato (acima): com a pasta `.kg-ssot/gate/` e o histórico do git
(`fetch-depth: 0` no CI), os avisos novos da v4.28 em nós que não mudaram desde o commit que gravou a base não pedem
`--accept-regression`, com o kit vendorizado ou pelo pacote; rode `python3 -I -B vendor/kg-ssot/tools/kg_gate.py
--update` para gravar a identidade nova e os hashes por nó. Nos quatro casos que ainda pedem (o arquivo único
`--baseline X.json`, o clone raso, a base mudada desde o commit ou em commit nenhum, e a identidade fora da tabela),
conserte os grafos ou registre a dívida uma vez, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
--accept-regression "contrato v4.28: evidência web sem valid_from, dívida que já existia"`. O vendor traz o
`spec/kg-contract-identities.json` e os arquivos do perfil estrito.

Da `kg-ssot-v4.54.0` para a `kg-ssot-v4.55.0`, entra o contrato v4.25, só SHOULD: nenhum grafo que passava reprova, e
nenhum veredito MUST muda. O perfil canônico novo é o `x_ritual`, o ritual do agente, num nó `rule` ou `policy`, com o
calendário (uma RRULE da RFC 5545 num subconjunto estrito, o `dtstart` e um fuso IANA), julgado só pela forma (manual,
capítulo 3). O schema SHOULD muda, então o gate imprime o aviso `· identidade` na primeira rodada e passa (salvo com
`--strict-identity`), e o `kg_gate.py --update` grava a identidade nova. Um grafo que já traz um `x_ritual` fora da
forma, ou em outro tipo de nó, ganha um aviso SHOULD que a base por grafo ou por nó vê como dívida nova: conserte a
forma, ou registre com o motivo, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression
"contrato v4.25: o ritual do agente, dívida que já existia"`. Um grafo sem a chave não vê nada novo. Duas ferramentas
são novas e não mudam veredito: o `kg_validate.py --rituals QUANDO` lista os rituais por dono (falha aberta, nunca
executado, atrasado, por evento, em dia), lendo o grafo e, com `--runs`, o registro de execuções do executor em
CloudEvents; e o `kg_gate.py --rituals-overdue`, desligado por padrão, reprova o ritual vencido (rode num job agendado,
porque ele lê o relógio). O calendário só se expande com o extra novo `rituals` (`tools/requirements-rituals.txt`, com
hash, ou `pip install "kg-ssot[rituals]"`). Por isso o perfil `gate` passa de 19 para 21 arquivos
(`tools/kg_rituals.py` e `tools/requirements-rituals.txt`), e o `update` os traz. O `kg-mcp` ganha o `--serve-ref`
(serve exatamente a árvore de um branch ou de uma tag assinada, com `--verify-signers` e `--serve-state`) e o
`--secret-file`. A release inteira acrescenta os 124 casos de conformidade de
`spec/conformance/fixtures/latest/form/ritual/` (a suíte passa de 621 para 745).

Da `kg-ssot-v4.52.0` para a `kg-ssot-v4.53.0`, nada é obrigatório: o contrato (v4.23) e os vereditos são os mesmos, e a
release inteira não traz arquivo novo. O perfil `gate` passa a levar o `tools/kg_vocab.py`, que já estava na release
inteira, e tem 19 arquivos. Uma saída pode mudar: o `kg_audit.py` agora confere com o leitor de referência os grafos que
o pacote lê, e um deles que reprova no MUST é entrada quebrada (rc 2, nenhum pacote), no lugar de um pacote com uma
lacuna falsa; a evidência confirmada cujo `verified_at` não é data para o pacote, no lugar de sair como a lacuna
`evidence-unstamped`.

Da `kg-ssot-v4.51.0` para a `kg-ssot-v4.52.0`, entra o contrato v4.23, só SHOULD: nenhum grafo que passava reprova, e nenhum
veredito MUST muda. Entra o prazo de expurgo do grafo inteiro, no `meta`: `x_dispose_by` (uma data do calendário),
`x_dispose_basis` (a base, num texto não vazio) e `x_hold` (a suspensão com `reason` e `until`), julgados só pela forma,
nunca pelo vencimento; no nó, as três chaves alertam como `form.misplaced.node.<chave>`. O grafo que já usava um desses
nomes como chave `x_` livre com outra forma ganha um aviso SHOULD: a linha de base por grafo ou por nó o vê como código
de dívida novo, e o conserto é a forma (manual, capítulo 3) ou, para registrá-lo como dívida com o motivo,
`python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contrato v4.23: perfil de expurgo fora da
forma, dívida registrada"`. O `kg_validate.py --due` lista o expurgo vencido, o suspenso e o conflito com o
`retain_for` de um nó; as listas só saem com conteúdo, então um job agendado que lê o JSON `kg-ssot.due/1` de um grafo
sem o perfil lê os mesmos bytes; o relatório que traz as listas novas não vale no schema da 4.51, então o job que o
valida traz o `spec/due.schema.json` novo. O `days_late` 0 passa a sair como `(na data)`. O vencimento abre o procedimento de descarte, e nenhuma ferramenta apaga nada. O vendor
traz um arquivo novo, `tools/kg_policy.py`, o leitor puro da política de áreas do kg-mcp, também no perfil `gate`, que
passa a ter 18 arquivos. Opcional: `kg_gate.py --classification-floor NÍVEL --area-policy ARQ` reprova o grafo no nível
ou acima, pela ordem dos `levels` da política; ele lê todo `.kg.yaml` e `.kg.json` rastreado, o vendor inclusive, então
com a release inteira vendorizada acrescente `--exclude 'vendor/kg-ssot/*'`; no CI ele barra o merge, não a entrada do dado, e o manual dá a receita
de pre-commit com `--touched`.

Da `kg-ssot-v4.50.0` para a `kg-ssot-v4.51.0`, entra o contrato v4.22, só SHOULD: nenhum grafo que passava reprova, e nenhum
veredito MUST muda. Ele traz o marcador `private-cite:<id>` para citar, de um grafo público, um nó de repositório
privado: `private-cite:` e um id aleatório de 22 a 43 caracteres base64url, um por citação (o `kg_trace.py
private-cite-id` imprime um), com o repositório, o commit e o caminho numa tabela de resolução dentro do repositório
privado, nunca no grafo, e com o `provenance.node_sha256` fora. O `provenance.source` que começa com `private-cite:` e
está fora dessa forma alerta como `form.pattern.node.provenance.source`. Nenhum grafo usa o marcador antes desta versão,
então a atualização em si não traz dívida nova. Se o seu gate reprovar depois, enquanto você migra as citações, o
conserto é o id: escreva um marcador do `private-cite-id`. A linha de base por grafo ou por nó (`--granularity node`)
vê esse aviso como código novo de dívida SHOULD; para aceitá-lo como dívida, com o motivo, o que mantém a catraca contra
o crescimento: `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contrato v4.22: marcador
private-cite fora da forma, dívida registrada durante a migração"`, ou o equivalente do seu gate. A forma não prova
aleatoriedade nem unicidade; o id vem do `private-cite-id`. O `kg_trace.py check` nunca lê o marcador na forma nem o
conta como ausente; a saída JSON ganha `schemes.private_cite` e `skipped.private_cite` só quando acima de 0. O valor que
começa com `private-cite:` e está fora da forma é conferido como fonte comum e conta como ausente, então o
`--strict-sources` e o `kg_gate.py --sources` reprovam por ele. Opcional: o `kg_gate.py --private-repos ARQ` reprova o
repositório privado citado sem o marcador; o ARQ é privado, com um padrão por linha (o prefixo de URL, `owner/repo` ou
`repo@`; o `#` só começa um comentário no início da linha, e o padrão com espaço ou `#` no meio dá rc 2), e a saída
nomeia grafo, nó e campo, nunca o padrão, com a chave, o id de nó ou o caminho do grafo que contém um padrão mascarado.
Procura em valores e chaves, depois de decodificar o `%xx` (uma vez só: a dupla codificação não é coberta) e levar a
NFC; os sósias de caractere não são cobertos, e o padrão com caractere de formatação invisível (Cf do Unicode) dá rc 2.
O comentário YAML de grafo que parseia não é lido, e ele não lê um `.kg.json`, nem, por padrão, as fixtures,
`docs/materials/` e o vendor, nem o que o `--exclude` tira (manual, capítulo 5). No `trace`, e só ali, o marcador pode
levar o fragmento do nó, porque a regra da prosa troca só o nome do repositório: `planos#D_PLANO_1112` vira
`private-cite:Qm3x7Rk2vTz9LpWc4HnYa8#D_PLANO_1112`, contado como citação privada, nunca como ausente. Depois do `#` só vai o id do nó; o caminho, o commit e o nome de
arquivo ficam na tabela privada. Um trace cujo fragmento traz `/`, `.`, `:`, `#`, `@` ou espaço conta como ausente, de forma ruidosa. Um hash de commit sozinho ou uma palavra solta é id válido e não se distingue, então o id do nó depois do `#` é público: ele não deve nomear assunto, arquivo, caminho ou commit privado. No
`provenance.source` e no `provenance.locator`, o marcador é o valor inteiro.

Da `kg-ssot-v4.49.0` para a `kg-ssot-v4.50.0`, o contrato (v4.21) e os vereditos dele são os mesmos, e o vendor não traz
arquivo novo. Duas coisas podem mudar. Se você roda o `kg-mcp --area-policy`, a chave repetida no mesmo objeto ou o
arquivo de política acima de 1 MiB passam a invalidar a política, mesmo sem `roles`: o servidor não sobe com ela, e o
que já está de pé fecha a leitura na recarga seguinte, então confira a política antes de atualizar. O
`kg_gate.py --touched` deixa de contar como toque a classe de `provenance.method` trocada entre o apelido em português
e a canônica em inglês com o detalhe idêntico, o que deixa passar um lote do `kg_migrate.py methods apply` sem a dívida
antiga dos nós que ele só retipou. Opcional: `roles` e `members` na política de áreas, e o
`kg_migrate.py methods apply --manifest-out`.

Da `kg-ssot-v4.48.0` para a `kg-ssot-v4.49.0`, entram os contratos v4.20 e v4.21, só SHOULD: nenhum grafo que
passava reprova, e nenhum veredito MUST muda. O v4.20 traz o perfil `x_classification` no `meta`. O v4.21 traz dois
avisos: `form.deprecated.node.provenance.method`, a classe de `provenance.method` em português (`medição`, `leitura`,
`juízes`, `derivado`, `testemunho`), que segue passando e segue aviso no v4 (não há v5 prevista desde a decisão de 2026-11-28; o perfil opcional
`strict-1` o reprova no nó tocado) (escreva `measurement`,
`reading`, `judges`, `derived` ou `testimony`); e `form.required.node.provenance` no nível SHOULD, o nó `evidence` que
não é `unverifiable` ou a `decision` `done` sem `provenance`. Quando os seus grafos os têm, os dois são códigos novos de
dívida SHOULD, e o `kg_gate.py` reprova depois da atualização, com linha de base por grafo ou por nó
(`--granularity node`). Medido no primeiro adotante, na versão que
este repositório fixa: o apelido em 5318 ocorrências e a proveniência sempre em 157 nós.
Aceite-os como linha de base, com o motivo, o que mantém a catraca contra o crescimento: `python3 -I -B
vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contrato v4.21: o apelido em português do method e a
proveniência sempre, dívida que já existia"`, ou o equivalente do seu gate. Para pagar o apelido em vez disso, o `kg_migrate.py methods apply` o troca pela classe em inglês. Rebaixar um nó sem lhe dar fonte troca o MUST por um SHOULD no mesmo nó: a `evidence` `confirmed` que vai para `open`, ou a `decision` `done` que sai de PROD, segue sem `provenance`, e o gate acusa `form.required.node.provenance` como dívida SHOULD nova e pede `--accept-regression`. O caminho das dicas passa limpo: `unverifiable` para a `evidence` sem fonte recuperável, e, na decisão, a fonte é quem decidiu, com method `testimony`.

Da `kg-ssot-v4.47.0` para a `kg-ssot-v4.48.0`, nada é obrigatório: o contrato (v4.19) e os vereditos são os mesmos, e o
vendor não traz arquivo novo. Uma coisa é opcional: `kg-mcp --area-policy ARQUIVO`, sobre `--identity-header`, para uma
identidade ler áreas compartilhadas além da própria.

Da `kg-ssot-v4.46.0` para a `kg-ssot-v4.47.0`, nada é obrigatório: o contrato (v4.19) e os vereditos são os mesmos. O
vendor traz um arquivo novo, `tools/kg_screen.py`. Duas saídas podem mudar. O `kg-mcp` faz a triagem do texto que devolve do
conteúdo de usuários: o texto com ocultação e instrução juntas é retido, e o que for achado sai na chave nova `kg_screen`. A
saída padrão do `kg_prov_export.py` passa a levar o valor de `sealed_by` e `owner` nos nós que os têm, então mantenha o
`sealed_by` como papel ou referência. Três coisas são opcionais: `projection_faithful: true` numa página,
`kg_gate.py --touched <base>` no CI e `kg_vendor.py update --verify-attestation`, que funciona a partir desta tag, porque as
releases anteriores não têm manifesto atestado.

Da `kg-ssot-v4.45.0` para a `kg-ssot-v4.46.0`, entra o contrato v4.19, só SHOULD: nenhum grafo que passava reprova.
Dois avisos novos podem aparecer: `integrity.bare-decision`, a decisão `done` sem `narrative` e sem aresta `SUPPORTS`
chegando a ela, e `integrity.superseded-without-successor`, o nó `superseded` a que nenhuma aresta `SUPERSEDES` chega.
Os dois contam a aresta declarada no próprio grafo, local ou nas `external_edges` com `from` externo; quando o
substituto mora em outro grafo, declare-o ali (`from: <caminho>#<id>`, `to:` o nó). O gate informa a identidade nova
do contrato; um gate que conta a dívida SHOULD vê os avisos novos como dívida dos grafos antigos, e essa é a rampa: o
grafo antigo não é cobrado pelo que já tinha, só por piorar (renove a linha de base com `kg_gate.py --update`). O
`kg_trace projection` ganha `superseded_cited`, aditivo na `kg-ssot.projection/1`. Medido no primeiro adotante: um
gate que guarda linha de base SHOULD por nó reprova nos códigos novos (no core, `integrity.bare-decision` foi de 0 a
736 e `integrity.superseded-without-successor` de 0 a 63). Aceite-os como linha de base, com o motivo, o que mantém
a catraca contra o crescimento: `kg_gate.py --update`, ou o equivalente do seu gate.

Da `kg-ssot-v4.44.0` para a `kg-ssot-v4.45.0`, nada é obrigatório: o contrato (v4.18), os vereditos e tudo o que um
leitor, o gate ou o armazém imprime são os mesmos. O vendor traz dois arquivos novos, o `SECURITY.md` e o gerador de SBOM em
`packaging/sbom/`, e cada artefato da release passa a vir com o seu SBOM em CycloneDX 1.7, atestado ao lado da procedência. As
formas recomendadas do `x_event` e do `x_change` ([manual, capítulo 3](docs/manual/pt-BR/03-formato.md)) são novas e não
normativas: o grafo que não as usa fica como está. A seção [Dado pessoal, LGPD e GDPR](#dado-pessoal-lgpd-e-gdpr) é leitura,
para quem guarda uma pessoa num grafo.

Da `kg-ssot-v4.43.0` para a `kg-ssot-v4.44.0`, nada muda para um grafo ou um gate: o contrato (v4.18) e os vereditos são os
mesmos, o `kg_query` imprime o mesmo, e o `kg_trace check` mantém os códigos de saída e o `kg-ssot.trace/1`. O `kg_refs.py` é novo,
com uma saída nova, o `kg-ssot.refs/1`, e o `kg_trace check --strict-sources` é novo, com o `kg-ssot.trace/2` e o rc 4. O corpus que
escreve uma fonte na forma `repo#id@commit` também recebe o `kg-ssot.trace/2`, com a contagem em `schemes.repo_refs`, e uma linha a mais na
saída humana: se é o seu caso e você valida a saída contra uma cópia do `spec/trace.schema.json`, atualize a cópia.

Da `kg-ssot-v4.42.0` para a `kg-ssot-v4.43.0`, nada muda para um grafo ou um gate: o contrato (v4.18) e os vereditos
são os mesmos, e a consulta que já funcionava imprime o mesmo `kg-ssot.query/1`. O `kg_query --due` é novo e imprime o
`kg-ssot.query/2` (os campos `due_on` e `days_late`); o `--has`, o `--missing`, o grau e os operadores `^=` e `*=` no
`--where`, e o `label` e a `narrative` no `--group-by` também são novos. O `--chain` repetido é novo, com uma saída nova, o
`kg-ssot.chains/1`; um `--chain` só imprime o `kg-ssot.chain/1`, como antes. Quem repetia o `--chain` recebia só o último
id, e agora recebe todos. A chave do `--where` que ainda termina em `^ * $ ! < > ~ |` depois de lido o operador respondia 0 e
agora dá rc 2, e a ferramenta do MCP com `edges` não aceita mais `open`, `in_narrative` nem `narrative`.

Da `kg-ssot-v4.41.0` para a `kg-ssot-v4.42.0`, nada muda para um grafo ou um gate: o contrato (v4.18) e os vereditos
são os mesmos, e o `kg-ssot.query/1` não muda. O `kg_query --edges`, o `--count-distinct` e o `--min-count` são novos,
com uma saída nova, o `kg-ssot.edges/1`. A saída agrupada passa do `kg-ssot.groups/1` ao `kg-ssot.groups/2` (os campos
`subject` e `counted`); quem confere o `schema_version` deve aceitar o `/2`.

Da `kg-ssot-v4.40.2` para a `kg-ssot-v4.41.0`, nada muda para um grafo ou um gate: o contrato (v4.18) e os vereditos
são os mesmos, e o `kg-ssot.query/1` não muda. O `kg_query --group-by` e o `group_by` da ferramenta `kg_query` do MCP
são novos, com uma saída nova, o `kg-ssot.groups/1` (`spec/groups.schema.json`).

Da `kg-ssot-v4.40.1` para a `kg-ssot-v4.40.2`, nada muda para um grafo ou um gate: o contrato (v4.18), os schemas e
os vereditos são os mesmos. O manual e o exemplo de vocabulário são novos: os termos do exemplo passam a `confirmed`,
com `provenance`, e o manual mostra o `--fields owner` para a fila de cada dono.

Da `kg-ssot-v4.40.0` para a `kg-ssot-v4.40.1`, nada muda para um grafo ou um gate: o contrato (v4.18), os schemas e
os vereditos são os mesmos. O README, as descrições dos pacotes e o `--help` do `kg-query --revisit` são novos.

Da `kg-ssot-v4.39.1` para a `kg-ssot-v4.40.0`, o contrato não muda (v4.18) e nenhum veredito muda. Duas saídas JSON
sobem de versão de schema, porque um schema fechado ganhou valores: `kg-ssot.revisit/2` (o motivo `pin-changed`, com
os campos dele, e os motivos `pin_malformed`, `pin_source_missing` e `pin_unchecked` em `unresolved`) e `kg-ssot.digest/2`
(`file_missing`, `unreadable` para o arquivo não UTF-8, e o `node_sha256` amarrado ao `ok`). Quem confere o
`schema_version` deve aceitar o `/2`. No texto do `digest`, o arquivo ausente sai `ARQUIVO AUSENTE` e não para mais o
lote com rc 2.

Da `kg-ssot-v4.39.0` para a `kg-ssot-v4.39.1`, o contrato não muda (v4.18) e nenhum veredito muda. No JSON do
`kg-trace digest`, o grafo que não parseia sai `unreadable`, com um `code`, em vez de `not_found`, e a linha de texto
diz `ILEGÍVEL ARQUIVO#ID CÓDIGO` em vez de `NÃO ACHADO`. Quem valida contra o schema da 4.39.0, ou trata o `status` num
`switch` exaustivo, precisa aceitar o valor e o campo novos.

Da `kg-ssot-v4.38.0` para a `kg-ssot-v4.39.0`, o contrato não muda (v4.18) e nenhum veredito muda. O JSON da consulta
ganha `query.where`, e o do revisit ganha `where`, só quando o `--where` foi pedido.

Da `kg-ssot-v4.37.0` para a `kg-ssot-v4.38.0` (contrato v4.18), nenhum veredito muda num grafo existente:
o `provenance.node_sha256` é opcional e só alerta quando presente. A identidade do contrato muda, então o gate
passa com o aviso `· identity`. O `kg_query --revisit` passa a devolver `upstream_changed`, e cada item de
`unresolved` traz um `reason`: quem lê o JSON ganha uma chave nova e um campo novo.

Da `kg-ssot-v4.36.0` para a `kg-ssot-v4.37.0` (contrato v4.17), nenhum veredito muda num grafo existente: os campos
novos (`provenance.scheme` e `provenance.sha256`) são opcionais e só alertam quando presentes, então a
dívida SHOULD fica igual. A identidade do contrato muda, então o gate passa com o aviso `· identity`, e o `--update`
pode vir depois. O `kg_trace check` lê a fonte pelo esquema e pelo hash só nos nós que os declaram; um grafo que não
declara nenhum dos dois não vê falha nova.

Da `kg-ssot-v4.35.0` para a `kg-ssot-v4.36.0`, nada muda no contrato nem no veredito do gate: a versão acrescenta o
`kg_query --sort attention`, o `--decision` e o `--revisit`, que só rodam se você os chamar.

Da `kg-ssot-v4.34.0` para a `kg-ssot-v4.35.0`, nada muda no contrato nem no veredito do gate, mas o **piso do Python
agora é 3.12**: um CI que ainda fixa o 3.11 precisa ir para o 3.12 ou mais antes do update. O `kg_trace check` pode
agora reprovar um `provenance.locator` em JSON Pointer que não resolve; se os seus grafos têm esses locators, rode-o
antes do update. O `kg_trace.py projection` é novo e só roda se você o chamar.

Da `kg-ssot-v4.33.0` para a `kg-ssot-v4.34.0`, nada muda no contrato nem no gate: só a saída do `kg_query --chain`
muda, como descreve o changelog.

Da `kg-ssot-v4.32.0` para a `kg-ssot-v4.33.0`, nada muda no contrato nem no gate: a release acrescenta o
`kg_query --chain`, e nenhum veredito nem a identidade mudam.

Da `kg-ssot-v4.31.1` para a `kg-ssot-v4.32.0` (contrato v4.16), nenhum veredito muda num grafo existente: entram as
classes em inglês de `provenance.method`, e as em português seguem aceitas sem aviso. A identidade do contrato muda,
então o gate passa com o aviso `· identity`, e o `--update` pode vir depois. Um grafo que já escrevia `reading:` ou
outra classe em inglês perde o aviso `form.pattern.node.provenance.method`, e a dívida SHOULD cai. Exceção: um nó PROD cujo method já começa com `testimony:` troca o aviso
`form.pattern.node.provenance.method` por `integrity.testimony-in-prod`; essa dívida sobe e o gate reprova. Leve o nó
para DEV, ou registre a mudança com `kg_gate.py --update --accept-regression "<motivo>"`.

Da `kg-ssot-v4.31.0` para a `kg-ssot-v4.31.1`, nada muda para o adotante: só muda o `zensical.toml`, a configuração do
site de documentação.

Da `kg-ssot-v4.30.0` para a `kg-ssot-v4.31.0`, nada muda no gate nem nas ferramentas vendorizadas: a release
acrescenta `tools/kg_site.py`, `tools/requirements-site.txt` e `zensical.toml`, que o `kg_vendor.py` traz junto e que
nenhuma ferramenta do gate lê. A demo em `docs/demo/` sai só no repositório público e no site (a lista nova
`mirror_only` do `spec/release.json`), e o vendor não cresce com o GIF dela.

Da `kg-ssot-v4.29.1` para a `kg-ssot-v4.30.0`, nada muda no gate nem nas ferramentas vendorizadas: a release
acrescenta `skills/kg-ssot/` e `.claude-plugin/`, que o `kg_vendor.py` traz junto e que nenhuma ferramenta lê.

Da `kg-ssot-v4.29.0` para a `kg-ssot-v4.29.1`, nada muda num grafo válido: uma ponta de aresta que não é id de nó
válido nem referência externa (entrada que o contrato recusa) vai agora para o RDF como literal, e não como IRI quebrada.

Da `kg-ssot-v4.28.0` para a `kg-ssot-v4.29.0`, o contrato fica no v4.15, e o gate e o validador não mudam. O perfil
completo traz um arquivo novo, o `tools/requirements-rdf.txt` (rdflib, com hash), para quem quer ler a exportação PROV
em ferramentas RDF; o perfil `gate` não muda. O `kg_prov_export.py` ganha `--full`, que exporta o documento inteiro;
sem ele, e com `--edges`, a saída é byte a byte a mesma.

Da `kg-ssot-v4.27.0` para a `kg-ssot-v4.28.0`, o contrato fica no v4.15, e o gate e o validador não mudam. O
`kg_prov_export.py` ganha `--edges`, desligado por padrão: sem ele, a saída é byte a byte a mesma.

Da `kg-ssot-v4.26.0` para a `kg-ssot-v4.27.0`, o contrato vai ao v4.15 e só amplia: nada que passava reprova, e o
gate não pede `--update` (mostra o aviso de identidade, porque os bytes do schema mudam). Uma ponta externa
`<caminho>#<id>` pode começar por uma pasta com ponto (`.github/x.kg.yaml#ID`), nas duas pontas da aresta; `./` e
`../` seguem reprovando. Quem usa o armazém git: ele passa a ler os grafos rastreados em pasta com ponto ao conferir a
ponta externa. O `kg_trace.py check` sai com rc 3 quando não lê nenhum grafo: um script que trata como entrada
quebrada todo rc diferente de 0 e 1 precisa aceitar o 3 como "corpus vazio", e, se o seu CI embrulha o check noutra
ferramenta, atualize essa ferramenta antes.

Da `kg-ssot-v4.25.1` para a `kg-ssot-v4.26.0`, o contrato não muda (segue o v4.14), e o gate não pede `--update`.
Nada muda a menos que você queira a busca por sentido: instale o `tools/requirements-vector.txt` com
`--require-hashes` (ou `pip install "kg-ssot[vector]"`), rode o `kg_vector.py fetch` uma vez e o
`kg_vector.py index --root .` com os mesmos `--exclude` da consulta, e chame `kg_query --text <termo> --semantic
"<pergunta>"`. Sem o extra, o `--semantic` sai com rc 3, para um script cair no `--text` e dizer isso. O cache
`.kg-ssot/vector/` vem com o próprio `.gitignore`. Quem vendoriza o perfil `gate` recebe 17 arquivos no próximo
`update`. O `kg_query`, o `kg_diff` e o `kg_migrate` passam a escrever UTF-8 para arquivo ou pipe também no Windows.

Da `kg-ssot-v4.25.0` para a `kg-ssot-v4.25.1`, o contrato não muda (segue o v4.14), e o gate não pede `--update`. O
JSON do `kg_trace.py check` ganha `resolved_targets`, com o `path` onde cada trace resolveu e o `kind` (`file` ou
`dir`); o campo é aditivo, e quem lê a saída da 4.25.0 segue funcionando. Quem vendoriza o perfil `gate` recebe 15
arquivos no próximo `update`: o `tools/kg_trace.py`, o `tools/kg_query.py` e o `spec/trace.schema.json` vêm junto, e o
check do trace roda a partir do vendor mínimo.

Da `kg-ssot-v4.24.0` para a `kg-ssot-v4.25.0`, o contrato não muda (segue o v4.14), e o gate não pede `--update`. O
`kg_trace.py check --root .` confere o `trace:` de cada nó contra os arquivos do repositório e aponta
`integrity.trace-target-missing`; ele julga só o que parece caminho do repositório e conta o resto à parte. Se os seus
grafos ancoram numa pasta de fora do repositório, declare-a com `--external-root <prefixo>`. Para rodar no CI, ponha
`python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root .` ao lado do gate.

Da `kg-ssot-v4.23.0` para a `kg-ssot-v4.24.0`, o contrato não muda (segue o v4.14), e o gate não pede `--update`. O
`kg_vendor.py update --ref <commit>` traz um commit que ainda não é release, para a bancada antes da tag; o `check` e
o `kg_gate.py` dão rc 1 nesse vendor sem o `--allow-unreleased`, e o gate nunca grava a base a partir de um. Se você
roda a bancada, passe a opção só no comando dela; o seu CI, sem ela, segue recusando o vendor de bancada.

Da `kg-ssot-v4.22.0` para a `kg-ssot-v4.23.0`, o contrato vai ao v4.14, e só o nível SHOULD muda: nada que passava
reprova, e o gate registra a identidade nova do contrato sem pedir `--update` enquanto nenhum veredito muda (medido nos
185 grafos do core antes da tag). O que você pode ver e fazer:

- O `x_term` ganha o `scheme`, o vocabulário a que o termo pertence (um slug; sem ele, o grafo, de nome `meta.id`).
  Dois termos vivos com a mesma `notation` no mesmo esquema alertam como `integrity.term-notation-duplicate`.
- Para dar nome legível aos seus códigos curtos (`A7`, `O1`, `r16`), escreva um nó com `x_term` por código: o código é
  a `notation`, o nome é o `pref`, e o `scheme` é a família de códigos. O id do nó fica como está.
- O `kg_vocab.py lint` confere os códigos escritos nos labels e nas narrativas. Comece pela catraca, para os códigos
  que existem não travarem e os novos nascerem com nome:
  `python3 -I -B vendor/kg-ssot/tools/kg_vocab.py lint --root . --baseline .kg-ssot/vocab-lint.json --update`, depois o
  mesmo sem `--update` no CI. Declare um sistema de códigos de fora com `--external soc2='CC[0-9]+'`. A regex padrão
  não pega `REGRA N`, `SAC-N` nem ids de nó, que têm mecanismo próprio; o `--pattern` a troca.
- O `kg_query.py --text` agora compara sem acento e se expande pelo vocabulário; um script que contava com a busca
  sensível a maiúscula, ou com o zero de uma grafia sem acento, vê mais resultados.

Da `kg-ssot-v4.21.1` para a `kg-ssot-v4.22.0`, o contrato vai ao v4.13, e só o nível SHOULD muda: nada que passava
reprova, e o gate registra a identidade nova do contrato sem pedir `--update` enquanto nenhum veredito muda (medido nos
184 grafos do core antes da tag). O que você pode ver e fazer:

- O `x_questionnaire` ganha o `role`: `item` (o padrão), `evidence_request` (o pedido de evidência a uma pessoa) ou
  `evidence_requirement` (a evidência que um item exige). Outro valor alerta como `form.enum.node.x_questionnaire.role`.
  Se você separa pedidos ou requisitos pelo prefixo do id, dê a eles o `role` (o `kg_migrate.py nest` com um campo
  `const` faz isso).
- Se um auditor pede o pacote por pergunta, o `kg_audit.py --root .` o exporta (CSV, XLSX ou JSON). Escreva os números
  de `questions` como texto (`["7"]`, não `[7]`): o número que não é texto é pulado e relatado. Use
  `KG_SSOT_LANG=pt-BR` para os cabeçalhos em português. No CI, o `--fail-on-gap` dá rc 1 quando um item tem lacuna ou
  algo foi pulado.

Da `kg-ssot-v4.21.0` para a `kg-ssot-v4.21.1`, o contrato não muda (segue o v4.12), e o gate não pede `--update`. Só
o `kg_criterion.py check` muda: o que ele não consegue conferir agora sai como `integrity.criterion-malformed`, com rc 1,
em vez de deixar o check em silêncio. O caso típico é um `sha256` só de dígitos sem aspas, que o YAML lê como número. Se
você roda o check no CI e ele falha depois da atualização, ponha o `sha256` entre aspas e dê a cada versão exatamente um
de `ref` e `text`.

Da `kg-ssot-v4.20.0` para a `kg-ssot-v4.21.0`, o contrato vai ao v4.12, e só o nível SHOULD muda: nada que passava
reprova, e o gate registra a identidade nova do contrato sem pedir `--update` enquanto nenhum veredito muda. O que você
pode ver e fazer:

- Se os seus grafos registram uma régua e resultados medidos sob ela, use o `x_criterion` (um nó por versão, com o
  `sha256` que o `kg_criterion.py digest` dá) e o `x_measured_under` no resultado. Depois ponha
  `python3 -I -B vendor/kg-ssot/tools/kg_criterion.py check --root .` ao lado do gate no CI: o leitor não calcula hash,
  então o critério editado no lugar só é pego ali.
- Se os seus grafos têm chaves `x_` próprias que correspondem a um perfil canônico (`x_mirror`, `x_doc_cycle`,
  `x_questionnaire`), o `kg_migrate.py nest --map <mapa>` mostra o plano e, com `--apply`, as move.
- O leitor de referência passa a contar uma vez o campo obrigatório ausente; as contagens de uma base por ocorrência
  só descem.
- Desde a 4.20.0, o `kg_store` chama `kg_validate.judge(..., cache=...)`. Um dublê de teste que troca o `judge` pela
  assinatura antiga cai com `TypeError`, e o armazém responde "não julgado": aceite `cache=None` no dublê.

Da `kg-ssot-v4.19.1` para a `kg-ssot-v4.20.0`, o contrato não muda (segue o v4.11), e nada nos seus grafos precisa
de edição. Uma pasta com o carimbo `.kg-ssot-version` passa a ficar de fora também no `kg_query.py`, no `kg_vocab.py`,
no `kg_migrate.py` e no `kg_diff.py --from`, não só no gate; o carimbo na raiz do que se lê não conta mais em nenhuma
ferramenta. Se uma ferramenta sua percorre os seus grafos com um caminho fixo `vendor/`, ela pode passar a usar
`kg_validate.find_vendor_dirs(raiz)` e `kg_validate.in_vendor(caminho, pastas)`. Um processo longo que mantém um
objeto do `kg_store` aberto (o servidor MCP, um app) passa a julgar uma vez o grafo que aponta, enquanto ele não muda.
No `kg_diff --format json` sem `--to`, o `after` passa a ser `WORKTREE`.

Da `kg-ssot-v4.19.0` para a `kg-ssot-v4.19.1`, o contrato não muda (segue o v4.11). O gate deixa fora do corpus,
por padrão, todo arquivo numa pasta com o carimbo do vendor, `.kg-ssot-version`, onde quer que o vendor esteja. O
vendor da 4.19.0 traz um grafo de exemplo (`spec/vocab-examples/cmed-dictionary.kg.yaml`) fora de `fixtures/`, e o
gate o contava como um grafo seu: um `--update` na 4.19.0 o gravaria na sua base. Se você já rodou o `--update` na
4.19.0, rode de novo na 4.19.1: o exemplo sai do corpus, e o gate acusa esse grafo como saído.

Da `kg-ssot-v4.18.0` para a `kg-ssot-v4.19.0`, entra o contrato v4.11. O gate acusa a identidade nova na linha
`· identidade` e decide pelo que cada grafo ganha, como desde a 4.16.0:
- **O `meta.title` e o `meta.slug` viram chaves conhecidas.** Um grafo que reprovava no MUST só por uma delas passa;
  o gate mostra o ganho e pede para travá-lo com `--update`.
- **Os perfis canônicos de `x_` são SHOULD** e só julgam a chave presente: `x_term`, `x_mirror`, `x_doc_cycle`,
  `x_questionnaire` e `x_severity` no nó, `x_confidence` e `x_provisional` na aresta
  ([manual, capítulo 3](docs/manual/pt-BR/03-formato.md)). Se você já usa um desses nomes com outra forma, o aviso novo
  é um código de dívida novo, e o gate reprova. Ou converta os valores (um `x_severity` escrito em outra língua vira
  `critical`, `high`, `medium`, `low` ou `info`), ou aceite uma vez com
  `kg_gate.py --update --accept-regression "<motivo>"`. Medido antes da tag nos três adotantes: um usa um dos nomes
  (`x_severity` com valores em português, já convertidos); os outros grafos ficam com o mesmo veredito e os mesmos códigos.
- **O `kg_migrate.py keys`** renomeia para `x_<chave>` cada chave que o contrato não conhece, que era o que segurava
  a maior parte da dívida MUST herdada de um adotante. Rode o plano primeiro, depois o `--apply`.
- **O relatório de vencimento** (`--due`) lista também os sinônimos do `x_term`, o `x_mirror` e o `x_doc_cycle`, com
  `subject` e `detail` no JSON; a entrada do nó não muda, nem o `schema_version`.
- **A release traz** `tools/kg_vocab.py`, `spec/vocab.schema.json` e `spec/vocab-examples/`; o perfil `gate` não muda.
  O servidor MCP ganha a ferramenta de leitura `kg_terms`.

Um `update` basta. O gate só precisa de `--update` para travar um ganho, ou para aceitar um aviso de perfil.

Da `kg-ssot-v4.17.2` para a `kg-ssot-v4.18.0`, o contrato não muda (segue o v4.10, com a mesma identidade), e nenhum
veredito nem código muda. Muda a língua da saída humana:
- **As ferramentas falam inglês por padrão.** Elas escolhem a língua do jeito do gettext: `KG_SSOT_LANG`, depois
  `LANGUAGE`, `LC_ALL`, `LC_MESSAGES` e `LANG`. Um locale `pt_BR` ou `KG_SSOT_LANG=pt-BR` dá português do Brasil; `C`,
  `POSIX` e qualquer língua sem catálogo dão inglês. Um runner de CI com `LANG=C.UTF-8` recebe inglês.
- **Se o seu CI procura texto na saída humana**, fixe `KG_SSOT_LANG=pt-BR` naquele passo, ou case as duas línguas:
  `PASS` ou `PASSA`, `FAIL` ou `REPROVA`, `✗ WORSE` ou `✗ PIOROU`, `BROKEN INPUT` ou `ENTRADA QUEBRADA`. Melhor
  ainda, decida pelo código de saída.
- **Dado não muda de língua.** As chaves e a estrutura do JSON, os códigos, os códigos de saída, o `place` (`nó X`,
  `aresta #n`, `arquivo`) e o `path` do veredito e o TSV do `kg_migrate` ficam exatamente como antes. As frases de
  `message`, `hint` e `error` dentro do JSON são texto para pessoas: eram sempre em português e agora seguem a língua,
  então compare pelo código, nunca pela mensagem. O servidor MCP fala inglês em qualquer locale.
- **O vendor traz dois arquivos a mais:** `tools/kg_i18n.py` e o catálogo `locale/pt_BR/LC_MESSAGES/kg-ssot.po`. Os
  dois estão no perfil `gate`, que passa a ter 12 arquivos. As ferramentas do vendor não sobem sem o `kg_i18n.py`, e
  sem o catálogo só falam inglês.
- **O vendor parcial também leva os dois.** O `kg_store.py` importa o `kg_i18n` desde a 4.18.0, então um harness que
  copie só o `kg_store.py` (ou qualquer ferramenta avulsa) quebra com `ModuleNotFoundError`: copie junto o
  `tools/kg_i18n.py` e o `locale/`.

Um `update` basta, e o gate não precisa de `--update`.

Da `kg-ssot-v4.17.1` para a `kg-ssot-v4.17.2`, o contrato não muda (segue o v4.10), nem o gate. O servidor MCP passa a
anunciar as anotações de ferramenta: as seis de leitura saem como só leitura e idempotentes, e o `kg_write` e o
`kg_delete` como destrutivas, todas sem mundo aberto. O cliente MCP pode dispensar a confirmação do que só lê.

Da `kg-ssot-v4.17.0` para a `kg-ssot-v4.17.1`, o contrato não muda (segue o v4.10), e o gate não muda de veredito nem
de identidade. Duas correções de campo nas ferramentas de leitura, achadas pelos adotantes no primeiro uso:
- **O `kg_query --root` deixa de fora o vendor e os fixtures por padrão** (`vendor/*`, `fixtures/*`, `*/fixtures/*`,
  `docs/materials/*`). Num adotante, o `--root` lia 411 grafos para 29 reais, e 35 dos 50 primeiros abertos vinham de
  fixtures. `--no-default-excludes` volta a ler tudo. O `kg_diff --from` sem caminhos ganha o mesmo padrão, para a
  atualização do vendor não afogar o diff do grafo. O JSON da consulta passa a dizer a raiz lida (`root`).
- **O campo renomeado com o mesmo valor aparece como renomeação** no `kg_diff`, e não mais como remoção e acréscimo
  soltos: num adotante, duas renomeações de chave apareciam 21 vezes cada. No JSON as duas entradas ficam, ligadas
  por `renamed_to` e `renamed_from`, então quem já lia o formato `kg-ssot.diff/1` não perde nada; só o valor não
  trivial e único dos dois lados é pareado. Os testes da consulta e do diff passam a rodar no CI.

Da `kg-ssot-v4.16.1` para a `kg-ssot-v4.17.0`, o contrato não muda (segue o v4.10, com a mesma identidade). Entram
duas ferramentas de leitura, que não julgam nem gravam:
- **`kg_query.py`, a consulta e a projeção.** Seleciona nós num corpus inteiro (id, prefixo, tipo, status, plano,
  camada, palavras do label, a fila dos abertos, os sem carimbo ou conferidos antes de uma data, a vizinhança de um
  nó) e projeta cada aresta com o label da outra ponta, local ou externa, paginado, no formato `kg-ssot.query/1`. No
  servidor MCP, é a ferramenta `kg_query`, sobre a área do armazém; no perfil atrás de proxy, só a área da identidade.
- **`kg_diff.py`, o diff por id.** Compara dois grafos, ou tudo o que mudou entre duas revisões do git, nó a nó e campo
  a campo, no formato `kg-ssot.diff/1`; `--ignore` tira da comparação o campo que um gerador recarimba.
- **A suíte ganha 2 casos** (356), dois achados da revisão do v4.10 que só tinham teste de unidade: duas chaves
  repetidas na ordem do documento, e a quebra escapada num mapa de fluxo na raiz. Nenhum veredito da referência muda,
  e o gate não muda de identidade. Na 4.16.1, o README e o `llms-full.txt` ainda diziam 349 casos em dois lugares; a
  4.17.0 corrige.

Da `kg-ssot-v4.16.0` para a `kg-ssot-v4.16.1`, entra o contrato v4.10: três pontos do perfil YAML em que o leitor de
referência e o leitor JS divergiam, achados por fuzz e resolvidos pela especificação do YAML. Nenhum dos grafos reais
medidos tem os casos, e nenhum veredito do leitor de referência muda.
- **A ordem dos erros segue o documento.** Uma chave repetida que vem antes de uma âncora repetida ou de um alias sem
  âncora dá `parse.duplicate-key`, como no leitor JS; antes, a referência dava `parse.yaml-error`. A âncora repetida,
  o alias sem âncora e o alias seguido de `:` (`*x:`, que no YAML 1.2 é um alias de nome `x:`) seguem recusados.
- **A linha vazia depois de uma quebra escapada entre aspas duplas vira `\n`**, como pede a especificação e como a
  referência já lia; o leitor JS (o pacote npm) dobrava como espaço.
- **O BOM no começo do arquivo não conta como coluna.** O leitor JS recusava o documento indentado depois dele; a
  referência já aceitava.
- **A suíte ganha 5 casos** (354). A identidade do contrato muda, e o `kg_gate.py` mostra a linha de identidade com
  rc 0, sem pedir `--update`. A exceção é um grafo herdado que reprovava com `parse.yaml-error` e passa a reprovar
  com `parse.duplicate-key`: o veredito é o mesmo, mas o código mudou, e o gate acusa piora até o `--update` registrar
  a troca. Nenhum dos 1.633 grafos reais medidos em quatro repos tem o caso.

Da `kg-ssot-v4.15.1` para a `kg-ssot-v4.16.0`, o contrato não muda (segue o v4.9, com a mesma identidade). Muda o
gate, nas duas dores que os três adotantes mediram.
- **A base vira uma pasta, `.kg-ssot/gate/`, com um registro por grafo.** O arquivo único conflitava em quase todo
  merge entre branches que regravavam a base: num adotante, os 4 merges da semana. Refeitos com a pasta, os mesmos 4
  mergeiam sem conflito, e o gate passa na árvore mergeada. O gate da 4.16.0 ainda lê o `gate.json`, e o primeiro
  `--update` grava a pasta e apaga o arquivo, sem veredito trocado (medido nos três adotantes). Commite a pasta e a
  remoção do arquivo juntos.
- **O primeiro merge entre uma branch já migrada e outra que ainda mexe no `gate.json` conflita uma vez.** O git vê
  a remoção do arquivo como um rename para `.kg-ssot/gate/contract.json` (os dois são pequenos e parecidos), ou como
  modify/delete, e o conflito cai num deles. Medido num adotante: aconteceu no merge da branch longa depois da
  migração. A cura é a mesma nos dois casos: fique com a pasta da branch migrada (`git checkout --theirs
  .kg-ssot/gate`, ou `--ours`, conforme o lado), remova o `gate.json` (`git rm .kg-ssot/gate.json`) e rode
  `kg_gate.py --update`, que regrava os registros com o corpus mergeado. Para não ter o conflito, migre as branches
  vivas antes de mergear entre elas: com as duas na pasta, o merge não conflita.
- **Um `trace:` que aponta para `.kg-ssot/gate.json` fica sem alvo depois da migração.** Troque por
  `.kg-ssot/gate/` (ou `.kg-ssot/gate/contract.json`) no mesmo PR. Achado de um adotante, cujo lint de traces acusou
  o caminho movido: `git grep -n 'kg-ssot/gate.json' -- '*.kg.yaml' '*.kg.json'` lista os casos antes do update.
- **A troca de identidade do contrato sem veredito trocado passa com aviso.** O gate segue acusando a identidade
  numa linha `· identidade` (em inglês, `· identity`), mas o rc vem da comparação, feita com o contrato novo: a regra
  nova que piora um grafo continua reprovando. Uma tag que só muda os schemas sem mudar veredito deixa de pedir um PR
  só para o `--update`. Quem quiser o comportamento antigo passa `--strict-identity`. O que a troca de identidade
  protegia, o schema do vendor editado à mão, o gate passa a conferir sozinho: rodando de um vendor, ele compara o
  sha256 dos dois schemas com o carimbo (`.kg-ssot-version`) e reprova quando divergem ou quando o carimbo sumiu, e o
  `--update` recusa gravar a base, mesmo com `--accept-regression`. Quem edita o schema e reescreve o carimbo junto
  passa pelo gate, como antes passava editando o schema e a base: a defesa aí é o diff do PR, que mostra o carimbo
  mexido.
- **A base guarda a versão do kit** (`kit` no `contract.json`). Medir com um kit mais antigo que o da base reprova: uma
  regra que só a release nova tinha deixaria de ser medida. Uma volta consciente passa com `--update
  --accept-regression "<motivo>"`.
- **O registro segue o `meta.id` num `git mv`.** O gate acusa a tradução numa linha `· A → B: o registro da base
  seguiu pelo meta.id`. Ele não distingue um `git mv` de "apagar um grafo e criar outro com o mesmo `meta.id`", e por
  isso a linha existe: quem revisa o PR vê de onde veio a dívida herdada. Um `meta.id` repetido na base nunca é
  seguido.
- **Depois de um merge, o `contract.json` pode vir de um lado e um registro do outro**, medido com o contrato antigo.
  O veredito segue certo, porque a comparação é sempre feita com o contrato de agora. O que pode ficar velho é a
  identidade gravada; o próximo `--update` a acerta.
- **Um script que passa `--baseline <arquivo>.json`** continua lendo e gravando o arquivo único. Sem `--baseline`, o
  padrão é a pasta.

Da `kg-ssot-v4.15.0` para a `kg-ssot-v4.15.1`, entra o contrato v4.9, que corrige um defeito do desenho da 4.15.0
achado por um adotante ao gravar regras de coleta de evidência.
- **`reverify_every` sem `verified_at` deixa de alertar.** Uma regra com cadência e ainda sem coleta está no estado
  inicial dela, e não em dívida: na 4.15.0, o `kg_gate.py` acusava piora em `form.required.node.verified_at` a cada
  regra nova. Quem lista esse caso é o relatório de vencimento (`kg_validate.py --due`, na lista `unstamped`), fora
  do veredito. O nó PROD sem `verified_at` segue alertando.
- **A suíte segue com 349 casos**, e o caso da cadência sem carimbo passa a ser válido, sem aviso. A identidade do
  contrato muda (o `kg_gate.py` pede `--update`). A dívida SHOULD só pode cair, e nenhum veredito MUST muda.

Da `kg-ssot-v4.14.0` para a `kg-ssot-v4.15.0`, entra o contrato v4.8: as chaves da verificação, desenhadas com dois
adotantes a partir de um caso real de auditoria contínua. Todas são opcionais, e quem não usa não ganha dívida.
- **`reverify_every`**: de quanto em quanto tempo a verificação de um nó tem de ser refeita, em duração ISO 8601 só com
  data (`P3M`, `P1Y`). Zerada (`P0D`), alerta. Na 4.15.0, alertava também sem `verified_at`; a 4.15.1 tirou esse aviso.
- **`reverify_on`**: o gatilho por evento, em texto ("por admissão", "a cada mudança de configuração").
- **`retain_for`**: por quanto tempo a evidência tem de ser guardada, na mesma duração.
- **O `owner`** é o papel que responde pelo nó, e não uma pessoa. Não muda nada no veredito.
- **`kg_validate.py --due AAAA-MM-DD`**: o relatório de vencimento, que nunca muda o veredito do gate. Um veredito que
  mudasse com o calendário, sem commit, quebraria a base e a catraca. Rode o relatório num job agendado, se quiser
  cobrar a cadência.
- **A suíte ganha 13 casos** (349). A identidade do contrato muda (o `kg_gate.py` pede `--update`), sem veredito
  trocado.

Da `kg-ssot-v4.13.1` para a `kg-ssot-v4.14.0`, entra o contrato v4.7 e a gravação de conjunto no armazém. As duas
lacunas foram achadas por um adotante que grava parte dos grafos em `.kg.json`.
- **A ponta externa das `external_edges` pode ser um `.kg.json`** (`<caminho>.kg.json#<id>`), o formato JSON do mesmo
  modelo. O corpus que confere a ponta (o `kg_gate.py`, o `--corpus` dos dois leitores e o `kg_store.py`) passa a ler
  os dois formatos. É ampliação: nada que passava reprova. A identidade do contrato muda (o `kg_gate.py` pede
  `--update`), sem veredito trocado.
- **`kg_store.write_many`** (e `kg_store.py write-many`) grava um conjunto de grafos de uma vez, ou nada. É o caminho
  para regenerar grafos que se citam.
- **A suíte ganha 8 casos** (336), três deles para recusar a extensão fora da forma (`.kg.yml`, `.KG.JSON`) e o
  `.kg.json` que não existe quando só existe o `.kg.yaml` de mesmo nome-base.

Da `kg-ssot-v4.13.0` para a `kg-ssot-v4.13.1`, a identidade do contrato passa a acusar o v4.6. As duas regras novas da
4.13.0 moram só no leitor, e o sha256 dos schemas, que o `kg_gate.py` guarda como identidade, não mudou: uma base
gravada na 4.12.0 seguia julgando com regra nova sem que a identidade acusasse. A descrição do schema MUST passa a
declarar o v4.6, e a higiene da release cobra que toda versão do contrato apareça na descrição de um dos schemas. O
`kg_gate.py` mostra a identidade nova e pede `--update`; nenhum veredito muda.
- **O `kg_migrate.py` lê o mesmo corpus que o gate.** Sem lista de grafos, ficam de fora os padrões do `kg_gate.py`
  (`*/fixtures/*`, `docs/materials/*`) e o `vendor/*`, e o `--exclude` usa a semântica do gate (`*` atravessa `/`),
  sem perder o `**/` de antes, que casa zero pastas;
  `--no-default-excludes` tira os padrões. Antes, o plan pegava as fixtures, e `*/fixtures/*` não casava caminho
  aninhado.
- **O `kg_migrate.py` não grava bytecode no vendor**, mesmo rodado sem `-B`; antes, o `check` seguinte reprovava pelo
  `.pyc` do `kg_validate` no `__pycache__`.
- **O nó cujo `verified_scope` já é o do perfil sai como `same`** no plan, separado do que muda.

Da `kg-ssot-v4.12.0` para a `kg-ssot-v4.13.0`, entram o contrato v4.6 (um MUST raro do YAML e o `\r` normalizado no
leitor JS) e o migrador por perfil.
- **O `kg_migrate.py`** propõe a `provenance` que o v4 pede pelas regras de um perfil que você versiona
  ([cap. 5 do manual](docs/manual/pt-BR/05-ferramentas.md); exemplo em `spec/migrate-examples/`). O `plan` não grava
  nada, e o `apply` grava só o que o plano propôs. A fixture de aceitação, um corpus real anonimizado de 1.024 nós,
  fica em `tools/fixtures/migrate/adopter-hub/`.
- **A linha de continuação de texto entre aspas** tem de ser mais indentada que o mapa ou a lista que o contém; menos
  que isso reprova como `parse.yaml-error`, como a especificação pede.
- **O leitor JS trata o `\r\n` e o `\r` sozinho como quebra de linha**, como a referência, e recusa o texto entre
  aspas que não fecha (a aspa escapada no fim da linha), que ele cortava ali.
- **A suíte ganha 16 casos** (328).
- **No Windows, o update para a 4.13.0 ou posterior roda pelo kit da tag nova.** O `kg_vendor.py` das tags anteriores
  passa ao `git archive` a lista inteira de arquivos da release, e na 4.13.0 ela passa do limite da linha de comando do
  Windows (`WinError 206`). Rode o update pelo clone da tag (`../kg-ssot/tools/kg_vendor.py update --tag
  kg-ssot-v4.19.1 --dest vendor/kg-ssot`). O kit desde a 4.13.0 passa só as entradas da release. No Linux e no macOS
  o limite é bem maior, e o update de sempre funciona.

Medido em 2026-10-20, nenhum dos 1.507 `.kg.yaml` de quatro repos adotantes muda no MUST nem no SHOULD. O sha256 dos
schemas não mudou na 4.13.0, e o `kg_gate.py` não pedia `--update`: a identidade não acusava as regras novas do
leitor. A 4.13.1 corrige isso.

Da `kg-ssot-v4.11.0` para a `kg-ssot-v4.12.0`, entra o contrato v4.5: um MUST raro do YAML e três ampliações do SHOULD.
- **O tab no espaço inicial de uma linha de continuação de texto entre aspas** reprova como `parse.yaml-error`.
- **`verified_scope`**, opcional: `fato`, `mecanismo` ou `nenhum`, o alcance do `verified_at`.
- **`locality: privado`**, para documento fora do repo, não público e reverificável por quem tem acesso.
- **Com `--corpus`, a `REFUTES` que chega de outro grafo** a um nó vivo conta para `integrity.refutes-unreconciled`.
- **A suíte ganha 18 casos** (312).

Medido em 2026-10-20, nenhum dos 1.457 `.kg.yaml` de quatro repos adotantes muda no MUST nem no SHOULD. O sha256 dos
dois schemas muda, então o PR do `update` roda o `kg_gate.py --update` depois de trazer a tag; sem o caso no corpus,
sem motivo.

Da `kg-ssot-v4.10.0` para a `kg-ssot-v4.11.0`, entra o contrato v4.4: um aviso SHOULD e três vereditos MUST raros do
YAML.
- **`integrity.refutes-unreconciled`:** nó que recebe `REFUTES` e segue vivo (nem `superseded` nem `refuted`; só a
  `question` `done` não alerta). O grafo afirma e refuta a mesma coisa. O radar de um adotante já reprova o caso como
  contradição; aqui ele alerta, e não há versão maior prevista que o torne MUST.
- **O perfil YAML estrito:** a tag `!` sem nome (também `!<!>`), o `!!timestamp` cujo texto não é data e o tab fora
  de aspas, de bloco e de comentário reprovam como `parse.yaml-error`, na referência e no leitor JS. O tab já
  reprovava na referência; mudam a tag `!` e o `!!timestamp`. Medido em 2026-10-20, nenhum dos 1.391 `.kg.yaml` de
  quatro repos adotantes muda de veredito.
- **A suíte ganha 31 casos** (294): 10 em `latest/integrity/coherence/` e 21 em `latest/yaml/strict-profile/`.

O sha256 do SHOULD muda, então o PR do `update` roda o `kg_gate.py --update` depois de trazer a tag. Se o corpus não
tem o caso, ele grava a identidade nova sem motivo. Se tem, a dívida sobe por desenho, e o `--update` vai com
`--accept-regression "<motivo>"`; ou reconcilie antes o alvo (`refuted` ou `superseded`).

Da `kg-ssot-v4.9.1` para a `kg-ssot-v4.10.0`, nenhum veredito MUST muda. Muda o servidor MCP e o leitor JS:
- **O perfil "atrás de proxy" do `kg_mcp.py`** (`--identity-header`, `--secret-env`): identidade por header que
  recusa por padrão, segredo comparado por hmac, uma área e um autor por identidade, por requisição, os limites
  `--max-graphs` e `--max-concurrent`, e o envelope `untrusted_data`. Fora do perfil, nada muda.
- **As duas eras do protocolo MCP:** o `kg_mcp.py` fala a 2026-07-28, sem estado (`server/discover` e o `_meta` por
  requisição), e segue falando a 2025-11-25, com `initialize` e sem sessão. A era é escolhida por requisição.
- **O gate externo** (`--gate-cmd`, no `kg_store.py` e no `kg_mcp.py`): um comando seu, sem shell, que julga depois do
  contrato em cada gravação e remoção e devolve um `kg-ssot.verdict/1`. O armazém só grava com PASS dos dois, e um gate
  que falha nunca vira PASS. É por ele que se liga um gate próprio (um radar, uma política) ao servidor. Sem a opção,
  nada muda. Desde a 4.18.0, o gate que o `kg_mcp.py` roda recebe `KG_SSOT_LANG=en`, porque o veredito dele vai ao
  modelo; pelo `kg_store.py`, ele herda a sua língua.
- **A imagem OCI** `ghcr.io/marciocar/kg-ssot:4.10.0`: o `kg-mcp` do mesmo wheel do PyPI, sem root, com o armazém em
  `/data` e o label de posse do MCP Registry, para rodar ao lado do LibreChat (o manual, em "A imagem OCI", traz o
  compose e o `librechat.yaml`).
- **Uma mudança de comportamento:** `--allow-remote` passa a exigir `--secret-env`. Quem servia fora do loopback sem
  segredo, atrás de um proxy, precisa pôr um segredo e mandá-lo no header (`--secret-header`, padrão `X-Api-Key`).
- **O leitor JS mede os avisos SHOULD,** com os mesmos códigos da referência em todos os casos da suíte, e o pacote npm
  traz o `should.mjs` pré-compilado.
- **A suíte ganha 2 casos** (263), sobre o `trace` só com espaço.

Um `update` basta, e o gate não precisa de `--update`.

Da `kg-ssot-v4.9.0` para a `kg-ssot-v4.9.1`, nenhum veredito muda. Muda o armazém e o servidor MCP:
- **O armazém roda no Windows.** Na 4.9.0 ele recusava abrir lá, e o MCPB no Claude Desktop do Windows subia só com o
  julgamento. No Windows, que não tem `dir_fd`, cada passo do caminho é conferido por `lstat` (link simbólico, junção e
  ponto de montagem são recusados; o arquivo do OneDrive sob demanda passa), o arquivo aberto tem de ser o que o
  `lstat` viu, e o caminho é conferido de novo depois da leitura e antes da troca final na gravação. A trava entre
  processos é a do `msvcrt`. É mais fraco que no POSIX, e o manual diz onde.
- **Nomes portáveis.** O armazém recusa criar um nome com segmento reservado do Windows (`CON`, `NUL`, `COM1`...) ou que
  termina em ponto; um nome assim que já está no armazém continua lendo, gravando e sendo removido. Nenhuma operação
  (ler, gravar, remover, histórico) aceita um nome que só difere pela caixa de um que está no armazém: no Windows e no
  macOS os dois seriam o mesmo arquivo, e remover `ALVO.kg.yaml` apagaria `alvo.kg.yaml` sem julgar quem aponta para
  ele. Um par antigo com as duas caixas, num disco que as distingue, segue funcionando pela caixa exata.
- **O servidor diz por que subiu sem armazém.** Com `--store-optional`, uma raiz que não abre não derruba o
  `kg_mcp.py`: ele sobe só com `kg_validate` e `kg_schema_help` e põe o motivo nas instruções, na descrição das duas
  ferramentas e no `kg_schema_help`. Sem a opção, uma raiz sem permissão agora dá rc 2 com a mensagem, em vez de
  traceback. O MCPB usa a opção, e uma raiz que chega com `${...}` sem expandir não cria armazém.
- **Os módulos acham o `spec/` pelo próprio caminho.** O `kg_store.py`, o `kg_mcp.py` e o `kg_conformance.py` deixam de
  usar o `_ROOT` do `kg_validate` importado; um `kg_validate` falso num teste não desvia mais o spec dos vizinhos.

Um `update` basta, e o gate não precisa de `--update`.

Da `kg-ssot-v4.8.2` para a `kg-ssot-v4.9.0`, nenhum veredito muda. Num valor com `\n` no fim, a referência deixa de
emitir um código redundante: ela passou a casar os regex por inteiro, como o ECMA-262 dos patterns do contrato. O kit
passa a sair também no PyPI como `kg-ssot`, o leitor JS no npm como `kg-ssot` e o servidor MCP como MCP Bundle (as
receitas em `packaging/` viajam na release), e os módulos acham o `spec/` ao lado de si no pacote instalado ou no
diretório pai no vendor. Para quem usa o vendor, nada muda: um `update` basta, e o gate não precisa de `--update`.

Da `kg-ssot-v4.8.1` para a `kg-ssot-v4.8.2`, nenhum veredito nem código muda. Só a saída melhora: o veredito do
`.kg.json` passa a trazer a linha de cada ocorrência, a dica do `integrity.orphan-node` traz o id do nó e a aresta
que o conserta, a mensagem e a dica do `integrity.verified-before-fact` dizem as duas leituras (vigência futura ou
datas trocadas), e o `--where` mostra a correção abaixo de cada ocorrência MUST. Um `update` basta, e o gate não
precisa de `--update`.

**O `.kg.json`.** A 4.8.0 lê o mesmo modelo de dados num arquivo `.kg.json`, por um parser JSON, no perfil JSON do
contrato: RFC 8259 com um BOM inicial aceito, I-JSON (RFC 7493, sem surrogate solto e com inteiro dentro de
±(2^53−1)), no máximo 128 coleções aninhadas e chave única. No `.kg.json`, esses pontos reprovam (MUST).
`kg_validate.py`, `kg_conformance.py`, `kg_store.py` e `kg_mcp.py` leem os dois formatos pela extensão (sensível a
maiúsculas: `.kg.json`). **O gate continua só com `.kg.yaml`**: um `.kg.json` commitado no repositório não é medido
pelo `kg_gate.py`. Desde a 4.14.0 (contrato v4.7), as `external_edges` apontam também para `.kg.json`, e o gate os lê
como alvo. Quem guarda `.kg.json` no repo e quer o CI cobrando roda `kg_validate.py` neles num passo próprio. (Isso
valeu até a 4.56.0. Depois dela, o gate mede o `.kg.json` rastreado como o `.kg.yaml`, em todos os modos; o changelog
diz o que a primeira rodada depois do update mostra.)

### Ler a classe da mudança (desde a 4.75.0)

Desde a 4.75.0, o `spec/release.json` leva um objeto `change` que diz que tipo de release ela é, para a ferramenta que
automatiza a atualização decidir sem ler o changelog:

```json
"change": {
  "class": "feature",
  "contract_changed": false,
  "verdicts_changed": false,
  "scope": ["kg_audit --view profile xlsx"],
  "advisories": []
}
```

- `class`: uma por release, a mais alta que se aplica, nesta ordem: `security` (corrige uma vulnerabilidade, e
  `advisories` traz o id GHSA ou OSV, ou uma URL; inclui a vulnerabilidade que alcança um artefato publicado
  por uma dependência fixada que viaja, como o pino com hash ou a imagem), `breaking` (versão major: você tem de mudar algo), `contract` (o
  contrato mudou), `feature` (comportamento novo numa ferramenta que viaja, ou um campo ou valor novo que o consumidor lê numa superfície
  que viaja, como o objeto `change` do `spec/release.json` na 4.75.0 ou o token `release` do `change.scope` na 4.76.0; com o mesmo contrato), `fix` (correção sem
  comportamento novo) e `cosmetic` (só documentação e metadados: nenhum arquivo que viaja em `tools/` ou em `spec/`
  muda nem some, nesta release ou na anterior, menos o `spec/release.json` e a tabela das identidades publicadas; o
  conjunto de arquivos que você recebe em `tools/` e `spec/` é o mesmo, sem arquivo a mais, nem um que já existia sem
  mudar; o próprio `spec/release.json` só difere do da tag anterior em `version`, `tag` e `change`, então `files`,
  `profiles`, `mirror_only` e qualquer outra chave ficam iguais; o conjunto de arquivos que você recebe em `tools/` e
  `spec/` vale também para cada perfil; e nenhuma das duas flags abaixo é `true`). Um arquivo de `tools/` ou de `spec/` que você recebia da tag anterior (no
  `files`, que é o que o vendor traz, ou num perfil como o `gate`) e não recebe mais é quebra: a release declara
  `breaking` (ou `security`). Isso cobre o arquivo apagado, o tirado do `files` ou de um perfil, o movido para o
  `mirror_only` (o espelho publica, o vendor não traz) e o renomeado, inclusive o schema MUST ou SHOULD renomeado: o
  nome antigo não chega mais. A suíte (`spec/conformance/`) é a exceção, inteira: ela é para quem escreve leitores,
  então um arquivo a menos ali muda a cobertura e não quebra os seus grafos; ela segue contando no diff do
  `verdicts_changed` e do `cosmetic`.
- `contract_changed`: o contrato difere do da tag anterior: a versão do contrato do leitor, ou o nome ou o conteúdo
  dos schemas MUST e SHOULD que a release cita. Basta um byte num schema que viaja, mesmo com a versão igual (a 4.66.1, por
  exemplo, mudou só a descrição do schema, e declararia `true`).
- `verdicts_changed`: algum veredito do validador ou do gate pode mudar para o mesmo grafo. Quando é `false`, estes
  são, byte a byte, os da tag anterior: os schemas do contrato, o mapa dos perfis estritos, o código do validador e do
  gate com o que eles importam e, do lado conservador, a suíte de conformidade e o schema de cada perfil estrito (a
  suíte não julga o seu grafo, e o schema do perfil só pesa se você liga o perfil, mas a mudança ali conta). Fora da
  conferência, de propósito: o `tools/kg_i18n.py` (só traduz o texto da mensagem), a tabela das identidades publicadas
  (`spec/kg-contract-identities.json`, que toda release cresce com a própria linha), o `spec/release.json` (a versão e
  a tag do kit: metadado), o `spec/examples/` (só o texto de uma dica), os schemas de saída (como o
  `spec/query.schema.json`) e as receitas de consulta.
- `scope`: o que mudou, como você chama: a ferramenta (`kg_audit`, `kg_gate`, `kg_validate`, `kg_query`, ...) ou uma
  de `contract`, `conformance`, `docs`, `packaging`, `skill` e `release` (o metadado da própria release, como o
  `spec/release.json`; desde a 4.76.0), e, depois de um espaço, a flag ou a visão.
- `advisories`: os avisos de segurança que a release corrige.

O CI da release confere a declaração contra a tag anterior antes de a tag nova existir: a classe casa com o salto de
versão (`breaking` se e só se major; `contract` e `feature`, minor; `fix` e `cosmetic`, patch; `security`, qualquer),
o `contract_changed` casa com o contrato, o `verdicts_changed: false` e o `cosmetic` casam com o diff, e o arquivo
que deixa de viajar pede `breaking`. Release sem o
campo (toda tag anterior à 4.75.0) tem classe **não declarada**: leia a seção dela no changelog. O campo descreve a
release; o que você faz com cada classe (atualizar já, esperar uma janela, revisar antes) é a sua política.

## 5. Do v3 para o v4

O v4 é uma versão maior: o que alertava no v3 passa a reprovar. Quem está numa tag `contract-v3.x` (anterior à
publicação do repositório público, que começa no v4) sobe pela **rampa** do gate, sem truque de data no schema e sem
consertar o corpus inteiro de uma vez. Quem adota agora começa no v4 e pode pular para a lista do que muda, que vale
como resumo do contrato.

O que muda no v4:
- **`provenance` é MUST** em nó `confirmed` ou PROD (`form.required.node.provenance`), com `source`, `locator` e
  `method` não vazios. O nó `unverifiable` não exige, nem em PROD.
- **`provenance.source` placeholder reprova** (`form.pattern.node.provenance.source`): só espaço, `desconhecida`,
  `desconhecido`, `unknown`, `n/a`, `na`, `n.a.`, `none`, `null`, `sem fonte`, `tbd`, hífens, travessão ou `?`,
  sem distinguir maiúscula e ignorando pontuação final e espaço em volta.
- **Chave desconhecida sem o prefixo `x_` reprova** no topo, no `meta`, no nó e na aresta
  (`form.unknown-key.<escopo>.<chave>`), e o nome sem `x_` que nem é slug reprova como
  `form.pattern.<escopo>.key`. Dentro de `provenance`, a chave desconhecida segue só alertando.
- **`provenance.method` tem vocabulário** (SHOULD no v4; não há v5 prevista): `'<classe>: <detalhe>'`. A classe diz **de que
  tipo é a evidência que sustenta a afirmação**: `medição` (quem estabeleceu a afirmação executou e registrou o
  comando), `leitura` (documento primário), `juízes` (painel de agentes ou juízes), `testemunho` (uma pessoa ou sessão
  afirmou; inclui a medição de terceiro lida aqui) ou `derivado` (a afirmação é concluída de outras afirmações ou
  campos, sem evidência própria). Fora disso alerta como `form.pattern.node.provenance.method`.
  Quando uma migração preenche a `provenance` a partir do que o nó já trazia, a classe é a da evidência original, e o
  detalhe diz que a migração não re-verificou, por exemplo
  `medição: <o que foi medido>; não reverificado na migração` (decisão do mantenedor em 2026-10-09).
  A prosa interna do adotante (um `docs/*.md` escrito por alguém do time) é `testemunho`, não `leitura`: é o relato
  de quem a escreveu, e assim o radar mostra quais `confirmed` só têm prosa por trás.
  Desde o contrato v4.16 os nomes canônicos das classes são em inglês (`measurement`, `reading`, `judges`, `derived`,
  `testimony`); as cinco palavras em português acima seguem aceitas como alias, sem aviso.
  **Atenção:** se o seu CI cobra que grafo novo saia limpo também no SHOULD, este alerta já reprova lá no v4.
  Ajuste antes os geradores que escrevem `provenance`.

O caminho, num PR só:
1. `python3 -I -B vendor/kg-ssot/tools/kg_vendor.py update --tag kg-ssot-v4.19.1 --source https://github.com/marciocar/kg-ssot`
   duas vezes (o kit do v3 não grava o `.gitattributes` do vendor, e o segundo update, já com o kit novo, grava),
   `git add vendor/kg-ssot` e `kg_vendor.py check --dest vendor/kg-ssot --index`;
2. `python3 -I -B vendor/kg-ssot/tools/kg_gate.py` mostra a identidade nova do contrato e os grafos que passam a
   falhar no MUST;
3. `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "<motivo>"` grava esses grafos em
   `failing`, como **dívida herdada**. Sem o motivo, o `--update` recusa, porque grafo que passava e falha é
   piora. Daí em diante vale a catraca: grafo novo tem de passar no v4, grafo de `failing` não ganha código MUST
   novo, e a dívida só encolhe, com `--update` a cada conserto.

**Onde a fonte mora** (`provenance.locality`, opcional, desde a `contract-v4.2.0`): `repo` (arquivo versionado no
próprio repo), `web` (endereço público), `host` (só existe numa máquina: um journal local, um caminho fora do repo) ou
`pessoa` (o relato de alguém). Fora desses valores, alerta como `form.enum.node.provenance.locality`. Serve para medir
o que um terceiro consegue reverificar e para barrar `host` quando o grafo vai a público. Desde o v4.5 entra `privado`:
documento fora do repo, não público e reverificável por quem tem acesso (Google Drive, wiki interna). O valor segue
onde está a cópia lida, não a classificação do documento: um PDF que o emissor marca como público, lido de uma cópia
no Drive, é `privado` até alguém achar a URL pública, quando passa a `web` com o locator novo.

**Referência a nó de outro grafo** (`external_edges`, opcional, desde a `contract-v4.3.0`): uma lista no topo do grafo,
cada aresta com exatamente uma ponta externa `<caminho relativo à raiz do repo>#<id>` e a outra um id deste arquivo.
Sem `from`, quem aponta é o grafo inteiro.

```yaml
external_edges:
  - to: docs/research/other.kg.yaml#C_OLD          # este grafo supera um nó de outro grafo
    edge_type: SUPERSEDES
  - from: docs/graph/ports.kg.yaml#D_MATRIX        # um nó de fora limita um nó daqui
    to: D_CUT
    edge_type: CONSTRAINS
```

Os tipos são `SUPERSEDES`, `CONSTRAINS`, `SUPPORTS`, `REFUTES`, `TRACES_TO` e `DEPENDS_ON`. O gate confere o alvo contra
os `.kg.yaml` e `.kg.json` rastreados do repo, inclusive os que o `--exclude` tira do corpus, e lê só os que alguma
referência cita: alvo que não existe, ou grafo-alvo apagado, reprova quem aponta (`integrity.dangling-external`). Fora
do gate, `kg_validate.py --corpus <raiz do repo>` faz a mesma conferência: num repo git, contra os `.kg.yaml` e
`.kg.json` rastreados; fora de um repo, contra todo grafo sob o diretório. Sem `--corpus`, o leitor confere só a forma
e a ponta local, e diz quantos arquivos ficaram com a ponta externa sem conferir. Uma referência ao próprio arquivo
passa como externa; use `edges` para isso. Uma chave `x_` própria que fazia esse papel migra para cá; a que só declara
algo, sem ser aresta, segue como `x_`.

**Label corrigido.** Quando uma revisão troca o label de um nó, o label anterior vai para a `narrative`, começando
por `label anterior: …`. O git guarda o resto do histórico; o contrato não tem campo próprio para isso.

O que fazer com um nó `confirmed` ou PROD **sem fonte recuperável**:
- **o padrão é rebaixar** o `status` para `unverifiable`, que não exige `provenance`: o que não se rastreia não
  está confirmado;
- **quando a origem é uma pessoa ou sessão recuperável**, a `provenance` aponta essa origem, com `method` de
  `testimony`, e o nó segue `confirmed`;
- **nunca um placeholder** em `source`: ele reprova.

Trocar o `status` de um nó é decisão sobre a verdade do grafo, e fica com quem é dono dele. A migração pode
propor `provenance` a partir de campos que o nó já tem, mas o `method` é declarado por quem revisa, nunca
inventado. O `kg_migrate.py` faz isso por um perfil que você escreve: o `plan` mostra a proposta de cada nó sem gravar
nada, e o `apply` grava só o que o plano propôs, conferindo que nada mais mudou
([cap. 5 do manual](docs/manual/pt-BR/05-ferramentas.md)). Uma chave própria sem `x_` se resolve renomeando para
`x_<nome>`.

## Dado pessoal, LGPD e GDPR

Um grafo registra quem disse o quê e de onde veio, e por isso pode guardar dado pessoal: a pessoa que deu um
testemunho, o dono de um documento, o autor de uma decisão. A eliminação tem de entrar no desenho desde o começo,
porque o histórico do git guarda tudo o que já viu.

- **Você é o controlador.** Quem adota o contrato é o controlador do dado pessoal nos seus grafos e no histórico git
  deles, pela LGPD e pelo GDPR. As ferramentas rodam na sua máquina e não mandam o grafo a ninguém por si: o
  `kg_mcp.py` atende só os clientes para os quais você o sobe (stdio, ou HTTP no loopback por padrão, e fora do
  loopback só com `--allow-remote` e um segredo compartilhado); o `kg_store.py` e o `kg_migrate.py apply` gravam
  arquivos (o backend git do armazém faz commit local e nunca dá push); e a rede que o kit usa vai no sentido
  contrário, para baixar a release (`kg_vendor.py`) ou o modelo do extra `vector` (`kg_vector.py fetch`), nunca o
  grafo. Para onde o grafo vai depois disso (um push, um log de CI, um modelo que você liga ao servidor MCP) é decisão
  sua.
- **A pessoa entra por referência.** Escreva uma referência na forma `<esquema>:<id>`, como
  `provenance.source: "pessoa:p-0042"` com `locality: pessoa`, e não o nome da pessoa. A tabela que liga a referência
  à pessoa fica fora do git, onde um pedido de eliminação apaga uma linha: o grafo guarda a afirmação e perde a
  pessoa. Enquanto essa tabela existe, a referência é dado pseudônimo, e o dado pseudônimo segue sendo pessoal. O
  `label` e a `narrative` também não podem identificar a pessoa.
- **Um hash publicado pode ser dado pessoal.** O `provenance.node_sha256` e o `provenance.sha256` não têm sal: quem
  tem ou adivinha o conteúdo recalcula o hash e o casa, e o EDPB (Guidelines 02/2025 sobre blockchain, v2.0, §52) diz
  que o hash sem sal, em geral, não basta para guardar dado pessoal num registro público. Por isso, um `node_sha256`
  publicado sobre um nó que pode identificar uma pessoa é ele mesmo dado pessoal: não o publique num espelho público.
  Salgar o hash ainda não está no contrato.
- **Nada de espelho público com dado pessoal.** O grafo que guarda dado pessoal fica num repositório privado. Um
  espelho público, um site publicado ou um pacote o copiam para lugares que você não controla.
- **Reescrever o histórico não elimina.** Tirar um commit reescrevendo o histórico quebra toda verificação por hash
  que citava o conteúdo antigo (`provenance.sha256`, `provenance.node_sha256`, um commit fixado), e não alcança forks,
  clones nem arquivos. Desenhe a eliminação como apagar uma linha fora do git, não como reescrever o git.
- **O `owner` é um papel, não uma pessoa.** Escreva "o dono da área de crédito", não um nome: o papel sobrevive à troca
  de equipe e não guarda dado pessoal.
- **O `sealed_by` é um papel ou uma referência, não um nome.** Escreva `role:comite-de-mudancas` ou `person:p-0042`. A
  exportação PROV o leva por padrão desde a 4.47.0, como um agente só ligado a todo nó que ele selou, o que faz de um
  nome um índice do que aquela pessoa aprovou. Uma referência pseudônima segue sendo dado pessoal se você guarda a chave.
- **Handle de conta e caminho de máquina com nome de usuário também são dado pessoal.** Um handle de forja de código
  num `source`, num `label` ou numa `narrative`, e um caminho que leva um nome de usuário, como uma pasta pessoal,
  apontam para uma pessoa tanto quanto um nome. São os mais fáceis de escapar: numa amostra de 200 nós de grafos reais,
  um handle de conta apareceu em 15. Troque-os por um papel ou uma referência.

## Conformidade de outro leitor

Para provar que um leitor próprio concorda com o contrato, rode a suíte com o leitor de referência, **depois** do
`git add vendor/kg-ssot`:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_conformance.py
```

A ordem importa: os casos de corpus conferem a ponta externa contra os grafos rastreados quando a suíte mora num
repo git, e com o vendor ainda fora do git esses casos falham (`latest: 384/390`). Depois compare com os códigos que o
seu leitor emite. O formato dos casos e como rodar a suíte com um leitor em outra linguagem estão em
[`spec/conformance/README.pt-BR.md`](spec/conformance/README.pt-BR.md).
