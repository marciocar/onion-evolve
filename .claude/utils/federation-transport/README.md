# 🚚 federation-transport — abstração SDAAL do transporte de co-evolução

> Instância concreta do padrão **SDAAL** (irmã de `task-manager/`, `forge/`, `trust/`).
> Referência canônica: `docs/knowledge-base/concepts/specification-driven-ai-abstraction-layer.md`.
> Decisão: **RFC-0004** (topologia de comunicação). F2.1 do roadmap de federação.

## Propósito

Abstrair **como um sinal de co-evolução viaja entre membros** (core ↔ adotante), para que os comandos
(`/meta:co-announce`, `/meta:co-deliver`, `/meta:co-relay`, `/meta:co-evolve`) não precisem saber o "como".
A *spec* (interface) define **o quê**; o *adapter* define **o como**; `FEDERATION_TRANSPORT` controla a via.

## Os três adapters

| Via | O quê | Estado | Adapter |
|-----|-------|--------|---------|
| **`git-async`** (default) | doc-bridge: `CHANGELOG` + `outbox/` + entrega-sem-commit; assíncrono, maestro transporta | ✅ em uso | [`adapters/git-async.md`](adapters/git-async.md) |
| **`local`** | carteiro same-machine: `co-deliver.sh`/`co-relay.sh` entregam untracked no repo vizinho | ✅ em uso | [`adapters/local.md`](adapters/local.md) |
| **`a2a-live`** | endpoint A2A sobre o `onion-bridge` — só **sinais gated**, verificados pelo `a2a-verify` | 🔒 **endpoint vivo, aceite humano** — o endpoint no `onion-bridge` está vivo desde 2026-07-09 e chama o gate de recepção (`a2a-verify`) na fronteira; todo sinal entra na fila e só vira inbox pelo `a2a-accept.sh`. Montar a conexão é o [`/meta:federation-a2a`](../../commands/meta/federation-a2a.md) (keygen, remetente e doctor abaixo) | [`adapters/a2a-live.md`](adapters/a2a-live.md) |

## Nomenclatura canônica — ATO vs VIA (fecha o sinal 2026-07-09)

O eixo SDAAL (`git-async | local | a2a-live`) é a **via** (o "como"). Nomes anteriores descrevem o **ato** ou a
**implementação** de uma via — não uma via concorrente. Mapeamento canônico:

| Via (adapter) | Implementada por (ato/canal) |
|---|---|
| `local` | **carteiro-local** — `co-deliver.sh` (downstream) / `co-relay.sh` (upstream); entrega untracked same-machine |
| `git-async` | canais do doc-bridge — `outbox/` → `inbound/` → `inbox/` (append-only; maestro transporta) |
| `a2a-live` | endpoint no `onion-bridge` + `a2a-verify` (gate) + fila `data/a2a-pending` + `a2a-accept.sh` (fila→inbox) |

**Regra:** "carteiro" nomeia o **ato de entregar** (e os scripts que o fazem), **nunca a via** — a via é sempre
uma das três do eixo. Refino didático (o vocabulário já funcionava); **sem rename em massa**.

## Resolução

`detect-transport.sh <member-id>` resolve a via por precedência (ver [`factory.md`](factory.md)): env
`FEDERATION_TRANSPORT` explícito → `auto` (local se same-machine, senão git-async) → **default `git-async`**
(sempre disponível, menor superfície de ataque — RFC-0004 §3). **`a2a-live` nunca é auto-selecionado** (gated).

## Dispensas declaradas (formato **SDAAL-papel**)

O eixo do adapter aqui é a **via** de transporte (papel interno), não um provider externo —
formato-papel na [abstraction-doctrine](../../../docs/knowledge-base/concepts/onion-abstraction-doctrine.md).
Duas dispensas da anatomia canônica, **deliberadas e registradas** (a doutrina exige que sejam
declaradas, não silenciosas — precedente: divergência `cli`-default do forge, `integrations.md` §1.0):

- **sem `adapters/none.md`** — `git-async` **já é** o Null Object deste eixo: sempre disponível, é o
  system-of-record e o fallback (§Resolução acima). "Sem transporte" não é um estado possível — se o
  repo existe, git existe. Um `none.md` seria um segundo nome para `git-async`.
- **sem `detector.md`** — a detecção é **determinística** (same-machine? env explícito?) e mora em
  [`detect-transport.sh`](detect-transport.sh). Pela régua P0-P3, determinístico → **script**; um
  `detector.md` seria spec de algo que o shell já decide sem juízo.

## Invariantes (RFC-0001/0004)

- git-async continua o **system-of-record e o fallback** — os outros aceleram, não substituem.
- **Aceitação gated** por humano/tipo (`members.yaml` = policy-as-data) — nenhuma via auto-aplica sinal.
- **Nunca IA-fala-IA autônoma**; a2a-live transporta só **sinais gated**, nunca conversas.
- **I3** (um escritor por repo, entrega-sem-commit) preservado em toda via.

## Reuso (não reinventa)

git-async e local **documentam/apontam** o fluxo que já existe (`co-*`), não reimplementam. O `a2a-live` é o
**único novo**, e o aceite dele segue humano. Precedente do padrão: `forge/factory.md` (abstrai `cli|api`).

## Os motores do a2a-live (desde 2026-10-15, F1 do configurador A2A)

| motor | papel |
|---|---|
| [`a2a-keygen.sh`](a2a-keygen.sh) | gera o par RS256 do membro (privada 0600 que nunca sai da máquina; `kid` `<membro>-<N>`) |
| [`a2a-send.sh`](a2a-send.sh) | o remetente canônico: envelope assinado com `body_sha256`, bearer só por arquivo |
| [`a2a-doctor.sh`](a2a-doctor.sh) | diagnóstico dos dois lados, rc 0/1/2/3; "não pude medir" nunca é saudável |
| [`a2a-invite.sh`](a2a-invite.sh) | o convite por membro (F2): cria, revoga, lista e confere o arquivo de convites do bridge pelas regras dele; token só em arquivo 0600 |
| [`a2a-verify.sh`](a2a-verify.sh) | o gate do receptor (verificação antes de agir) |
| [`a2a-accept.sh`](a2a-accept.sh) | o ato humano fila → inbox |
| [`a2a-revocation.py`](a2a-revocation.py) | a **lista de revogação** (desde 2026-11-29): leitor de referência (`check`, rc 0 permitido · 1 revogado · 3 lista que não serve) e escritor (`init`, `revoke`, `refresh`). A ponte, o gate (camada 5c) e o repassador leem a MESMA lista por este leitor; contrato em `docs/evolution/federation/a2a-revocation-list.md` (core-only: o contrato da lista mora no core, o leitor viaja). Bancada `a2a-revocation-bench.py` e mutantes `a2a-revocation-mutants.sh` |
| [`a2a-rt-mcp.py`](a2a-rt-mcp.py) | a **peça de rascunho** (desde 2026-10-27): MCP local por stdio com só `draft_message` (grava rascunho, nunca envia) e `read_inbox` (lê uma vez, como dado na moldura R15.2) |
| [`a2a-rt-send.sh`](a2a-rt-send.sh) | o envio HUMANO do rascunho: mostra, pede a confirmação digitada no terminal e só então assina e envia pelo `a2a-send.sh` |
| [`a2a-metrics.py`](a2a-metrics.py) | as medições da escada do vigia de eventos (desde 2026-11-03, PLAN-E da curadoria): o log de **sombra** do aceite (escrito pelo `a2a-accept.sh` e pelo `archive --force-unaccepted` da fila) e o **registro de rascunhos** (escrito pelo `a2a-rt-mcp.py` e pelo `a2a-rt-send.sh`), com os contadores `shadow-stats` e `draft-stats`. JSON Lines 0600 fora do repo em uso (risco residual declarado: HOME versionado por dotfiles pode levar o log a um commit pessoal); só ids e decisões, nunca o corpo; linha de sombra que falha vira lacuna em `shadow-gap.log`. A contagem diária da fila é o `count` do `ops/a2a-queue-live.sh` (core-only) |

Superfície: [`/meta:federation-a2a`](../../commands/meta/federation-a2a.md). Bancada:
`run_federation_a2a_selftests` (com a `a2a_verify`, a `a2a_accept` e a `a2a_ssrf`) e `run_a2a_rt_selftests` (a peça
de rascunho, decisão `D_A2A_PECA_RASCUNHO_CONSTRUIR_1027`).

**A peça de rascunho viaja junto com este diretório** (papéis `source` e `hub`, e o adotado com papel
`adopted`), e é cortada de standalone, plugins e mini pelo mesmo prefixo do `_role_cut`. Ela ainda não
entra no pacote de entrada da trilha 2 do `/meta:federation-a2a`: até a ida e volta viva entre a VPS e o
notebook ser medida (`Q_IDA_E_VOLTA_VPS_NOTEBOOK_MEDIDA_1027`), é peça do perfil Onion do A2A em teste, e o
membro a recebe pelo checkout do core.
