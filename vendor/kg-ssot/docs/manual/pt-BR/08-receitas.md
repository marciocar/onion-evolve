<!-- translation-of: docs/manual/08-recipes.md sha256:300410d88a38f183 -->
# 8. Receitas

[English](../08-recipes.md) | **Português (Brasil)**

<sub>Tradução do original em inglês; quando os dois divergirem, vale o inglês.</sub>

[← Conformidade e leitores](07-conformidade-e-leitores.md) · [Índice](README.md) · [Solução de problemas →](09-problemas.md)

## Escrever o primeiro grafo

Uma pergunta e a evidência que a sustenta. A evidência é `confirmed`, então leva `provenance`.

Para partir de um grafo mínimo e válido de um tipo de nó, copie o `spec/examples/<node_type>.kg.yaml`, que está na release completa do kg-ssot e no repositório (o perfil `gate` do vendor não os traz): há um por tipo de nó, e cada um passa no MUST sem
aviso SHOULD e conforma ao `strict-1`.

```yaml
meta:
  schema_version: "1"
  id: example
  baseline: "2026-10-12"
  review_after: "2027-01-12"
nodes:
  - id: Q_CACHE_TTL
    node_type: question
    plane: DEV
    status: open
    impact: 3
    confidence: 0.5
    label: Does the session cache need a TTL?
  - id: E_CACHE_GROWTH
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.9
    label: Without a TTL, cache memory grows 40 MB per hour in the load test.
    trace: bench/cache-load.md
    verified_at: "2026-10-12"
    provenance:
      source: bench/cache-load.md
      locator: table 2
      method: "measurement: 4-hour load test"
edges:
  - from: E_CACHE_GROWTH
    to: Q_CACHE_TTL
    edge_type: SUPPORTS
```

O `method` começa pela classe, `measurement`, seguida do detalhe.

Todo nó precisa de pelo menos uma aresta: um nó solto reprova como `integrity.orphan-node`. Por isso um grafo de
um nó só não passa, e o seu primeiro grafo já nasce com uma pergunta e o que a sustenta.

Com o venv da [adoção](06-adocao-e-ci.md) ativo (`. .venv/bin/activate`), ou com `.venv/bin/python3` no lugar de
`python3`:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/example.kg.yaml
```

```text
PASSA   docs/example.kg.yaml
· 1 arquivos; 1 passam no MUST; 0 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

## Consertar um nó que reprova

Este nó de produção reprovou com `form.required.node.provenance` e `form.unknown-key.node.priority`, e alertou
com `form.required.node.verified_against`:

```yaml
  - id: C_RETRY_SAFE
    node_type: claim
    plane: PROD
    status: confirmed
    impact: 4
    confidence: 0.8
    label: The payment retry is idempotent.
    verified_at: "2026-10-01"
    owner: payments-team
    priority: high
```

O conserto: a sua chave própria ganha o prefixo `x_`, o carimbo ganha alvo, e a proveniência diz de onde veio a
afirmação.

```yaml
    verified_at: "2026-10-01"
    owner: payments-team
    x_priority: high
    verified_against: tests/payment_retry_test.py
    provenance:
      source: tests/payment_retry_test.py
      locator: test_retry_is_idempotent
      method: "measurement: integration test in CI"
```

## Registrar um relato sem inventar medição

Alguém do time disse que o retry é idempotente, e ninguém rodou nada. A classe é `testimony`:

```yaml
    provenance:
      source: payments team
      locator: conversation on 2026-10-01
      method: "testimony: report from the payments team"
```

Num nó PROD, o contrato alerta (`integrity.testimony-in-prod`): produção apoiada só em relato é um risco que o
grafo deve mostrar, não esconder.

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --where testimony.kg.yaml
```

```text
PASSA   testimony.kg.yaml
  SHOULD integrity.testimony-in-prod ×1
    SHOULD integrity.testimony-in-prod  nó C_RETRY_SAFE
· 1 arquivos; 1 passam no MUST; 1 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

## Um nó sem fonte nenhuma

Não escreva `source: unknown`: isso reprova. Em vez disso, mude o `status` do nó para `unverifiable`. Ele fica
válido sem `provenance`, mesmo em PROD, e o grafo diz a verdade: aquela afirmação não tem origem recuperável.

## Entregar um nó a um agente sem perder o status

O label de um nó é uma afirmação, e o `status` diz em que pé ela está. Um label como `The supplier does not meet
item 4.2` num nó `open` é uma afirmação em julgamento. Se a ferramenta que serve o grafo a um agente entrega só o
label, o agente lê aquilo como fato. Um adotante achou esse defeito no teste de um chat: a leitura do grafo mandava o
label de uma `claim` `open`, e o modelo respondeu que o fornecedor não atendia o item.

**A afirmação nunca viaja sem o status dela.** Quando você resume um nó para outra ferramenta (uma tool de MCP, um
prompt, um relatório), leve junto ao menos o `status`. Quando a resposta depende da força da evidência, leve também a
classe do `method`. E diga nas instruções do agente o que cada status quer dizer:

```text
C_ITEM_42 [claim · open] The supplier does not meet item 4.2.
  → under review: do not assert it; say it is being analyzed.
C_ITEM_17 [claim · confirmed · leitura] The supplier meets item 1.7.
  → confirmed by reading the document.
```

A ferramenta `kg_get` do `kg_mcp.py` devolve o grafo inteiro, com o `status` de cada nó. O risco está na camada que
você escreve em cima dele, quando resume.

## Ligar uma decisão a uma pergunta de outro grafo

```yaml
meta:
  schema_version: "1"
  id: decision
nodes:
  - id: D_CACHE_TTL_15MIN
    node_type: decision
    plane: DEV
    status: open
    impact: 3
    confidence: 0.7
    label: A 15-minute TTL on the session cache.
    trace: docs/adr/0009-cache-ttl.md
edges: []
external_edges:
  - from: D_CACHE_TTL_15MIN
    to: docs/example.kg.yaml#Q_CACHE_TTL
    edge_type: TRACES_TO
```

Confira com o corpus, para o leitor checar a ponta externa. Num repositório git, o corpus são os grafos rastreados,
então o grafo alvo precisa estar no git:

```bash
git add docs/example.kg.yaml
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --corpus . docs/decision.kg.yaml
```

Com um id que não existe no outro grafo, o leitor reprova o arquivo:

```text
REPROVA docs/wrong.kg.yaml
  MUST   integrity.dangling-external ×1
· 1 arquivos; 0 passam no MUST; 0 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

## Editar um grafo com segurança, hoje

Este é o caminho seguro com a edição à mão. Desde a 4.78.0, um plano de mudança por id de nó faz o mesmo tipo de
mudança com uma conferência antes de gravar e um revert depois (veja
[Mudar um grafo por id com um plano](#mudar-um-grafo-por-id-com-um-plano)).

1. **Edite numa branch.** `git switch -c edit-payments-graph`, e então edite o `.kg.yaml` (ou o `.kg.json`).
2. **Valide o arquivo e os nós tocados.**

   ```bash
   python3 -I -B vendor/kg-ssot/tools/kg_validate.py --where graphs/payments.kg.yaml
   python3 -I -B vendor/kg-ssot/tools/kg_gate.py --touched origin/main      # some --profile strict-1 se você o usa
   ```

3. **Aposente o nó; nunca o apague.** Quando uma afirmação deixa de valer, ponha `status: superseded` e acrescente o
   nó que a substitui, com a aresta `novo SUPERSEDES velho`. Quando uma evidência a derrubou, ponha `status: refuted` e
   mantenha a aresta `REFUTES` que sai dessa evidência. Apagar o nó perde o histórico, e uma aresta ou uma aresta
   externa que apontava para ele vira `integrity.dangling-*`.
4. **Leia o diff semântico antes do commit.** O `kg_diff.py` compara por id, não por linha: os nós e as arestas
   acrescentados, removidos e alterados, campo a campo.

   ```bash
   python3 -I -B vendor/kg-ssot/tools/kg_diff.py --from origin/main
   ```

5. **Desfaça.** No git: `git restore <arquivo>` antes do commit, `git revert <commit>` depois dele. Quando o grafo
   mora num armazém com histórico (`kg_store.py`, `--backend git` ou `versioned`), liste as versões, leia a antiga e
   grave-a de volta como versão nova. A gravação é julgada de novo pelo contrato, e o `--expected-sha256` (a cabeça
   que o `history` mostra) a barra se outra pessoa gravou no meio-tempo:

   ```bash
   python3 -I -B vendor/kg-ssot/tools/kg_store.py --backend versioned --root store history case.kg.yaml
   python3 -I -B vendor/kg-ssot/tools/kg_store.py --backend versioned --root store read case.kg.yaml --ref 1
   # salve o campo "text" desse JSON como old.kg.yaml, e então:
   python3 -I -B vendor/kg-ssot/tools/kg_store.py --backend versioned --root store write case.kg.yaml old.kg.yaml \
       --message "revert to version 1" --expected-sha256 <sha256 da cabeça>
   ```

**Por id de nó.** Para uma mudança que cita os nós por id, falha alto quando um id não está lá, é validada antes
de ser aplicada e pode ser revertida, use o plano abaixo. A branch, a validação e o diff acima continuam valendo.

## Mudar um grafo por id com um plano

Desde a 4.78.0, o `kg_change.py` aplica um plano de mudança por id de nó a arquivos `.kg.yaml`. Ele confere o plano
antes de gravar, grava todos os arquivos ou nenhum, e guarda um recibo que desfaz a mudança byte a byte. A edição é
cirúrgica: só as linhas do campo mudam, e os comentários, a ordem e o formato do resto ficam byte a byte.

O plano é um arquivo JSON com uma lista de operações. Cada uma diz o seu `op` e o seu `file`, o caminho do `.kg.yaml`
relativo a `--root`. Digamos que o `graphs/payments.kg.yaml` comece assim, e passe no MUST:

```yaml
meta:
  schema_version: "1"
  id: payments
nodes:
  - id: C_REFUND_WINDOW_14D
    node_type: claim
    plane: PROD
    status: open
    impact: 3
    confidence: 0.7
    label: "Refunds are accepted for 14 days."
    provenance:
      source: "docs/policy/refunds.md"
      locator: "section 2"
      method: "measurement: read the published policy"
  - id: D_REFUND_FLOW
    node_type: decision
    plane: PROD
    status: open
    impact: 3
    confidence: 0.6
    label: "Refund flow follows the window."
    provenance:
      source: "docs/policy/refunds.md"
      locator: "section 3"
      method: "measurement: read the published policy"
edges:
  - from: D_REFUND_FLOW
    to: C_REFUND_WINDOW_14D
    edge_type: TRACES_TO
```

Este plano troca a afirmação dos 14 dias por uma nova, sem apagar a antiga:

```json
{"operations": [
  {"op": "add-node", "file": "graphs/payments.kg.yaml",
   "node": {"id": "C_REFUND_WINDOW_30D", "node_type": "claim", "plane": "PROD", "status": "open", "impact": 3,
            "confidence": 0.8, "label": "Refunds are accepted for 30 days.",
            "provenance": {"source": "docs/policy/refunds.md", "locator": "section 2",
                           "method": "measurement: read the published policy"}}},
  {"op": "invalidate", "file": "graphs/payments.kg.yaml", "id": "C_REFUND_WINDOW_14D", "status": "superseded",
   "successor": "C_REFUND_WINDOW_30D", "reason": "the policy changed to 30 days"},
  {"op": "set", "file": "graphs/payments.kg.yaml", "id": "D_REFUND_FLOW", "field": "confidence", "value": 0.9}
]}
```

As operações:

- `set` troca um campo escalar no topo de um nó (texto, número, booleano ou null). O campo que não existe entra no
  fim do nó, ou logo depois do campo que o `"after"` cita. O `"value_file"`, no lugar do `"value"`, lê o valor
  verbatim de um arquivo UTF-8 ao lado do plano. Recusa `id`, `node_type` e o campo cujo valor é mapa ou lista.
- `append` soma texto ao fim de um campo de texto, separado por um espaço. Nunca cria o campo.
- `add-node` acrescenta o nó no fim de `nodes:`. O id que já existe é recusado, com o id na mensagem.
- `add-edge` acrescenta uma aresta entre dois nós do mesmo grafo (`from`, `to`, `edge_type` e qualquer outro campo de
  aresta). Recusa a ponta que não é nó do grafo, a aresta que já existe com o mesmo `from`, `to` e `edge_type`, e o
  `edge_type` que o esquema MUST vigente não lista.
- `invalidate` nunca apaga. Põe o `status` em `superseded` ou `refuted`, acrescenta a aresta que o contrato lê
  (`sucessor SUPERSEDES nó`, ou `sucessor REFUTES nó`) e grava o motivo em `x_invalidated` (`reason`, `at`, e
  `successor` ou `no_successor: true`). Sem sucessor, recusa, a não ser que o plano diga `"no_successor": true`; aí o
  `integrity.superseded-without-successor` continua avisando.

Depois, três comandos:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_change.py check plan.json --root . --out check.json
python3 -I -B vendor/kg-ssot/tools/kg_change.py apply plan.json --root . --expect check.json
python3 -I -B vendor/kg-ssot/tools/kg_change.py revert .kg-change/<receipt>.json --root .
```

- `check` aplica o plano em memória e não grava nada. Imprime o diff unificado, o veredito MUST de cada arquivo como
  ele ficaria e o sha256 de cada arquivo antes e depois. O `--out` grava esses sha256 para o apply.
- `apply` refaz o check, e não grava nada se um arquivo reprova no MUST ou, com `--expect`, se o plano, um grafo ou
  um `value_file` mudou desde o check. Depois grava o recibo, e só então troca cada arquivo, de forma atômica. Se uma
  troca falha, desfaz as que já foram feitas.
- `revert` devolve cada arquivo aos bytes de antes do apply, com o mesmo sha256. Recusa, sem gravar nada, quando um
  arquivo mudou depois do apply (o sha256 dele não é nem o de antes nem o de depois). O arquivo que já voltou conta
  como revertido, então o revert alcança também um apply que morreu no meio. Depois de devolver, avisa, sem vetar, se
  um arquivo devolvido reprova no MUST.

O recibo vai para `<root>/.kg-change/` (o `--receipt` escolhe outro caminho `.json`). Ele guarda o texto inteiro de
cada arquivo antes da mudança, então ponha `.kg-change/` no seu `.gitignore`, a não ser que queira guardá-lo. Ele é
um `.json`, nunca `.kg.yaml` nem `.kg.json`, então o gate nunca o lê como grafo. O recibo não é assinado: quem pode
reescrevê-lo também pode reescrever o grafo. O código de saída é `0` quando deu certo; `1` quando recusou (uma
operação inválida, um veredito que reprova, um arquivo que mudou, um recibo que não confere, um plano ou recibo que
não existe ou não se lê); `2` no uso errado; e `3` quando a gravação falhou no meio: uma troca falhou no `apply` (as
já feitas são desfeitas; se o desfazer também falha, a mensagem manda rodar o `revert`), um arquivo não ficou com o
sha256 esperado depois do `apply` (rode o `revert` com o recibo), ou o `revert` não conseguiu devolver um arquivo, ou o
arquivo devolvido não tem o sha256 de antes (rode o `revert` de novo).

**Limites.** Só `.kg.yaml`, não `.kg.json`. Só campo escalar no topo de um nó: nada de caminho com ponto, e nada de
mapa ou lista no `set`. Aresta só entre nós do mesmo grafo: nada de `external_edges`. Nada de remover nó ou aresta. O
`value_file` só no `set`. O leiaute que a ferramenta não sabe editar sem perder um comentário ou mudar outra coisa é
recusado com rc 1, nunca editado em silêncio. A forma do plano e a do recibo não fazem parte do contrato: não há
esquema para elas em `spec/`, então elas não têm a garantia de versão do contrato.

## Travar o ganho depois de pagar dívida

Consertou um grafo herdado? O gate passa e pede `--update`. Rode no mesmo PR:

```bash
python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
```

Sem isso, um PR futuro pode voltar a quebrar aquele grafo sem que o gate perceba, porque o grafo continuaria na
dívida herdada.

## Achar todos os nós com um código

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py --where docs/*.kg.yaml
```

Cada linha indentada traz o código e o nó, e dá para filtrar com `grep`.

## Uma regra de negócio ligada ao código

Num app, a regra fica no grafo, junto com a decisão de onde veio e o código que a implementa. Aqui, a regra da
sequência de um app de hábitos: a decisão de produto, a regra de domínio com o teste que a mede, e o arquivo do
código.

```yaml
meta:
  schema_version: "1"
  id: streak
  baseline: "2026-10-13"
  review_after: "2027-01-13"
nodes:
  - id: D_STREAK_RESET
    node_type: decision
    plane: PROD
    status: done
    impact: 4
    confidence: 0.9
    label: The streak resets after one full day with no entry, in the user's time zone.
    trace: docs/decisions/2026-10-streak.md
    verified_at: "2026-10-13"
    provenance:
      source: docs/decisions/2026-10-streak.md
      locator: Decision section
      method: "reading: product decision record"
  - id: R_STREAK_RESET
    node_type: rule
    layer: domain
    plane: PROD
    status: confirmed
    impact: 4
    confidence: 0.9
    label: streak.reset() runs when the last entry is older than yesterday in the user's time zone.
    verified_at: "2026-10-13"
    provenance:
      source: tests/test_streak.py
      locator: test_resets_after_a_day_with_no_entry
      method: "measurement: pytest tests/test_streak.py, 6 cases passing"
  - id: A_STREAK_CODE
    node_type: artifact
    layer: domain
    plane: PROD
    status: confirmed
    impact: 3
    confidence: 0.9
    label: The streak implementation lives in app/streak.py.
    verified_at: "2026-10-13"
    verified_against: app/streak.py
    provenance:
      source: app/streak.py
      locator: reset function
      method: "reading: code at the release commit"
edges:
  - from: R_STREAK_RESET
    to: D_STREAK_RESET
    edge_type: TRACES_TO
  - from: R_STREAK_RESET
    to: A_STREAK_CODE
    edge_type: TRACES_TO
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/streak.kg.yaml
```

```text
PASSA   docs/streak.kg.yaml
· 1 arquivos; 1 passam no MUST; 0 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

O contrato confere a forma, as arestas e a proveniência. Ele não roda o seu teste nem lê o seu código: quem roda
`tests/test_streak.py` é o CI do app. O grafo registra o que foi medido, quando e como (`method`), e o `verified_at`
diz há quanto tempo. Quando a regra mudar, o PR que muda o código muda o nó também, e o diff mostra os dois juntos.

## Registrar um evento externo que chegou por mensagem assinada

Um e-mail, uma mensagem de chat, uma edição de wiki ou um aviso de nuvem muitas vezes chega ao Company Brain por um
inbox, depois que um envelope assinado foi conferido e aceito. Registre-o como nó `evidence`, sem tipo novo de nó: o
tipo `event` já existe, e quer dizer um evento de domínio, que muda um `state`.

- Os atributos do evento vão em `x_event`, com os nomes dos atributos de contexto do CloudEvents 1.0.2. O CloudEvents
  exige `specversion`, `id`, `source` e `type`, e deixa opcionais `subject`, `time`, `datacontenttype` e `dataschema`.
  O contrato não julga o `x_event`: essas regras vêm do CloudEvents. Um reenvio deve manter o mesmo `source` + `id`,
  para que o consumidor o reconheça como duplicata.
- A `provenance` aponta o documento que o inbox aceitou. O `sha256` dela é o hash desse arquivo, então o
  `kg_trace.py check` pega uma edição feita depois do aceite. O `method` diz que o aceite conferiu a assinatura e o
  hash do corpo.
- O identificador da entrega (o `jti` do token assinado) e o hash do corpo da mensagem vão como `x_jti` e
  `x_body_sha256` dentro da `provenance`. O contrato aceita chaves `x_` ali sem alerta. O hash do corpo não é o
  `sha256` da fonte, porque o documento aceito embrulha o corpo.

O documento aceito, `docs/inbox/2026-10-30-a2a-billing-agent-3f9c2a1b7d4e5f60.md`:

```markdown
---
from: billing-agent
---
Invoice 4512 was paid on 2026-10-29.
```

O arquivo termina com uma quebra de linha, e o `sha256` é o hash do arquivo inteiro. O corpo é a última linha, sem
a quebra de linha, e o `x_body_sha256` é o hash dele.

```yaml
meta:
  schema_version: "1"
  id: events
nodes:
  - id: Q_INVOICE_4512_PAID
    node_type: question
    plane: DEV
    status: open
    impact: 3
    confidence: 0.5
    label: Was invoice 4512 paid?
  - id: E_INVOICE_4512_PAID
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 3
    confidence: 0.9
    label: Invoice 4512 was paid on 2026-10-29, as the billing agent reported.
    verified_at: "2026-10-30"
    verified_against: the accepted inbox document, with the signature and the body hash checked again on acceptance
    x_event:
      specversion: "1.0"
      id: "pay-4512-001"
      source: "https://billing.example.com/invoices"
      type: "com.example.billing.invoice.paid"
      subject: "invoice/4512"
      time: "2026-10-29T14:03:00Z"
    provenance:
      source: docs/inbox/2026-10-30-a2a-billing-agent-3f9c2a1b7d4e5f60.md
      locator: "the last line"
      method: "measurement: the accept step checked the signed envelope and the body hash again"
      sha256: "56a7861a08417a4fc45bd86f5268f33f8e38836cff6a98678151ff71c87ed281"
      x_jti: "nb-7c1e9a04d2b3"
      x_body_sha256: "fe4fcd74067bb4a644273109f601905615c27fc964cfb41d8201840fd7f746a6"
      locality: repo
edges:
  - from: E_INVOICE_4512_PAID
    to: Q_INVOICE_4512_PAID
    edge_type: SUPPORTS
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/events.kg.yaml
python3 -I -B vendor/kg-ssot/tools/kg_trace.py check --root .
```

```text
PASSA   docs/events.kg.yaml
· 1 arquivos; 1 passam no MUST; 0 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
· 1 fonte(s) lida(s) pelo scheme ou pelo sha256: 1 ok, 0 com falha (1 sha256 conferido(s)); não julgado (contado): 0 só pela forma, 0 URL sem --with, 0 fonte não achada, 0 scheme, locator ou hash malformado, 0 outro(s)
· 0 trace(s) julgado(s): 0 resolve(m), 0 faltando; fora de julgamento (contados): 0 absoluto(s) ou URL, 0 raiz externa, 0 não caminho, 0 fora de texto
```

Se alguém editar o documento aceito depois, o `kg_trace.py check` reprova (rc 1):

```text
integrity.trace-sha256-mismatch  docs/events.kg.yaml#E_INVOICE_4512_PAID  → docs/inbox/2026-10-30-a2a-billing-agent-3f9c2a1b7d4e5f60.md [sha256] the last line  O provenance.sha256 do nó difere do hash do arquivo que ele nomeia: a fonte mudou depois de lida.
```

Um nó sozinho reprova como `integrity.orphan-node`: um evento sempre serve a uma pergunta ou a uma decisão, então
ligue-o. A forma recomendada do `x_event`, e quando ela vira perfil canônico, está no
[capítulo 3](03-formato.md#registrar-um-evento-externo-forma-recomendada-não-normativa).

## Atender um pedido pequeno de uma pessoa a um agente

Uma pessoa pede um serviço pequeno a um agente: um resumo pessoal a cada dia útil. O pedido está feito quando quem pediu
o aceita, depois de um teste real. Registre-o com o que o contrato já tem, sem tipo de nó novo e sem perfil novo. Um
pedido pequeno e novo pede **dois nós**:

- **O pedido**, uma `question` com `owner` (o papel que responde por ele). A narrativa guarda o que foi combinado com a
  pessoa: quando, o quê e de quais fontes, com o acesso a elas conferido. Faça o commit deste nó **antes** do teste: o
  com `status: open`; ele passa a `done` no commit que acrescenta o aceite. O histórico do git mostra então que o
  combinado veio primeiro. O contrato não confere essa ordem hoje.
- **O aceite**, uma `evidence` com `provenance.method` da classe `testimony`: quem pediu, com um `locator` que aponta a
  resposta. Ele vem depois de um teste real, nunca antes. O agente não atesta o próprio aceite: `testimony` vem de
  parte externa, e o agente que fez o trabalho não é uma (veja
  [quem fez](03-formato.md#quem-fez-a-regra-do-subagente-v423)). Aqui o teste é um resumo real enviado em 2026-11-18,
  antes da primeira execução agendada.

Mais dois nós aparecem só quando precisam:

- **Quando o pedido se repete**, o próprio serviço é um ritual: uma `rule` com
  [`x_ritual`](03-formato.md#x_ritual-v425) e uma aresta `TRACES_TO` para o pedido. O contrato julga o
  `x_ritual` a partir do v4.25; com um contrato anterior, a chave é livre e não é julgada.
- **Quando algo bloqueia o pedido**, o bloqueio é uma `question` com aresta `CONSTRAINS` para o pedido, e `x_essential`
  diz se ele é essencial ao mínimo combinado. Um bloqueio que não é essencial não para o serviço: o agente entrega o
  mínimo combinado, ou pergunta à pessoa, e nunca espera em silêncio. `x_essential` é uma chave `x_` livre: o contrato
  não a julga.

Um pedido maior acrescenta o que precisa: um critério pré-registrado à parte
([`x_criterion`](03-formato.md#x_criterion-e-x_measured_under-v412)), um
[`x_questionnaire`](03-formato.md#x_mirror-x_doc_cycle-e-x_questionnaire) com vários pedidos de evidência, estados de
domínio, um teste separado do aceite e mais de um aprovador.

```yaml
meta:
  schema_version: "1"
  id: requests
nodes:
  - id: Q_REQUEST_DAILY_SUMMARY
    node_type: question
    plane: DEV
    status: done
    impact: 2
    confidence: 0.8
    owner: assistant-operator
    label: "The finance lead asked for a personal summary every working day: is it agreed, tested and accepted?"
    narrative: "Agreed with the finance lead on 2026-11-17, before any test: every working day at 08:00 (America/Sao_Paulo), by direct message; content: overdue invoices, payments received the day before and open approvals; sources: the billing system and the approval queue, read with the lead's own access, checked on 2026-11-17."
  - id: R_DAILY_SUMMARY_FINANCE
    node_type: rule
    plane: DEV
    status: open
    impact: 2
    confidence: 0.8
    owner: assistant-operator
    label: "Every working day at 08:00 (America/Sao_Paulo), the finance lead gets the personal summary by direct message."
    reverify_every: P3D
    x_ritual:
      purpose: "the finance lead starts the day knowing what is overdue, paid and waiting for approval"
      kind: deterministic
      autonomy: notify
      emits: com.example.ritual.finance-summary.completed
      calendar:
        rrule: "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;BYHOUR=8;BYMINUTE=0;BYSECOND=0"
        dtstart: "20261119T080000"
        tz: America/Sao_Paulo
  - id: Q_BLOCKER_PAYMENTS_CHART
    node_type: question
    plane: DEV
    status: open
    impact: 1
    confidence: 0.5
    label: "Drawing the payments chart as an image needs a library that is not installed yet."
    narrative: "Not essential to the agreed minimum: the summary goes as text now, and the chart comes later."
    x_essential: false
  - id: E_ACCEPTED_DAILY_SUMMARY
    node_type: evidence
    plane: DEV
    status: confirmed
    impact: 2
    confidence: 0.9
    label: "The finance lead got a real test summary on 2026-11-18 and accepted it as agreed."
    verified_at: "2026-11-18"
    verified_against: "the reply of the finance lead to the test summary"
    provenance:
      source: "the finance lead, by direct message"
      locator: "reply of 2026-11-18 09:12 to the test summary, in the direct-message thread"
      method: "testimony: acceptance by the person who asked, after a real test"
      locality: pessoa
edges:
  - from: R_DAILY_SUMMARY_FINANCE
    to: Q_REQUEST_DAILY_SUMMARY
    edge_type: TRACES_TO
  - from: Q_BLOCKER_PAYMENTS_CHART
    to: Q_REQUEST_DAILY_SUMMARY
    edge_type: CONSTRAINS
  - from: E_ACCEPTED_DAILY_SUMMARY
    to: Q_REQUEST_DAILY_SUMMARY
    edge_type: SUPPORTS
```

```bash
python3 -I -B vendor/kg-ssot/tools/kg_validate.py docs/requests.kg.yaml
```

```text
PASSA   docs/requests.kg.yaml
· 1 arquivos; 1 passam no MUST; 0 com aviso SHOULD (kg-contract-v4.schema.json + kg-contract-v4.should.schema.json)
```

O contrato confere a forma, as arestas e a proveniência. Ele não confere que o teste foi real, que a resposta veio
daquela pessoa nem que o agente não esperou por um bloqueio que não era essencial. O grafo guarda esses fatos onde uma
pessoa os lê, com data. Esta receita é guia, não regra do contrato: os avisos de pedido fechado sem aceite de parte
externa só virão se o uso mostrar que fazem falta.
