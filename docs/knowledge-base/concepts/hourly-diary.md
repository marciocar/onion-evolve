# Diário de hora em hora — a batida grava o que mediu, o grafo guarda

> **Versão**: 1.0.0 | **Última atualização**: 2026-12-14 | **Categoria**: Conceitos
> A cada hora com mudança, a batida da batuta grava um nó `evidence` com o que ela **mediu** (sha, PRs, decisões,
> sessões, carga), num grafo por mês fora do repo, depois da mesma varredura de vazamento das portas. O grafo é a fonte;
> o material de treino será uma projeção dele, por adapter.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.0.0 |
| **Data de Criação** | 2026-12-14 |
| **Categoria** | Conceitos |
| **Origem** | Pedido do maestro em 2026-12-14 (SAC-1261): «quero manter um diario atualizado de hora em hora para usar de treinamento depois» |
| **Grafo** | `docs/onion/graph/hourly-diary-2026-12.kg.yaml` (`Q_HOURLY_DIARY_1214`, critério `C_HOURLY_DIARY_CRITERION_V1`, decisão `D_HOURLY_DIARY_SLICE1_1214`) |
| **Peças** | `.claude/validation/diary-beat.sh` (escritor) · `baton-pulse.sh --diary` (a batida) · `/meta:baton` (o `/loop`) · `/meta:diary` (as migalhas de juízo) |

---

## Por que

- O `/meta:diary` à mão parou: 143 entradas, a última em 2026-11-12, zero em dezembro (medido em 2026-12-14). Entrada
  que depende de lembrar não se sustenta.
- A batida já mede o estado a cada 20 a 30 min. Gravar o que ela mediu custa quase nada.
- Para treino, o rótulo confiável é o **resultado medido** (rc, sha, número de PR), nunca a narrativa do agente sobre o
  próprio sucesso: o risco de autoconfirmação apontado pela curadoria.

## Como funciona

1. `baton-pulse.sh --diary` grava as linhas do próprio `--tsv` num temporário (o pulso roda uma vez) e chama o
   `diary-beat.sh`.
2. O escritor mede também o git: a ref local `origin/main` e, desde a entrada anterior, os PRs mergeados (só o número) e
   os nós `decision` novos.
3. **No máximo 1 por hora e só com mudança**: a hora já gravada (o `x_event.id`) ou a impressão digital igual à da última
   entrada não gravam (rc 0, dito numa linha).
4. O nó: `evidence`, plane `DEV`, `valid_from` (o dia do fato), `verified_at`, `x_event` com o núcleo do CloudEvents 1.0
   (`specversion`, `id`, `source`, `type`, `time`, `subject`), `x_diary` com os campos medidos, `provenance` com
   `method: measurement` e um rótulo de até 280 caracteres derivado dos campos. Ele apoia a pergunta-âncora do mês.
5. **Antes do rename**: `door-leak-scan.sh` (REGRA 106 (Superfície que viaja passa pela varredura de vazamento da
   publicação)), `kg-contract-check.sh` (contrato e REGRA 99 (caminho de máquina)) e `kg-radar.sh --integrity --schema`.
   Qualquer recusa deixa o grafo do mês como estava (rc 1); o termo achado não é impresso. Sem o `members.yaml`, a
   varredura é só `home`, e o nó diz `leak_scan: home-only`.

## Decisões que o desenho segue

| Decisão | De onde |
|---|---|
| Fonte = nó no grafo; JSONL e afins são projeção | resposta do kg-ssot ao core (2026-12-14) |
| Um grafo por mês, contrato estável (o replay do SAC-896 consome) | idem |
| `x_event` no núcleo do CloudEvents 1.0 | `D_KG_EVENT_PROFILE_1030`, selada em 2026-10-30: «A hoje, B no gatilho»; o gatilho (50 nós com `x_event`) está no `PREREG-AXB.md` do kg-ssot, e o B (SAC-1262) só acrescenta o alerta |
| Só estrutura, conteúdo por opt-in | convenções GenAI do OpenTelemetry (o corpus da curadoria: `E_OTEL_GENAI_CONTENT_OPTIN`) |
| Fora do repo | não suja a main a cada hora nem viaja nas portas; versionar é decisão posterior |
| Export de treino por adapter, na fatia 2 | diretriz do maestro de 14/12: «usar adapters para consumo externo»; espera a rodada dirigida da curadoria |

## Mercado (espiada de 2026-12-14)

O formato de trajetória de agente que circula é o **ATIF** (Agent Trajectory Interchange Format, Harbor RFC 0001; v1.7
na NVIDIA NeMo Relay), um JSON por trajetória com passos, chamadas de ferramenta, observações e métricas, e o conteúdo
bruto atrás de flags. Não achamos convenção JSONL de SFT padronizada. Registro:
`docs/onion/graph/peek-ledger-2026-11.kg.yaml#E_PEEK_AGENT_TRAJECTORY_TRAINING_1214`.

## Limites declarados

- Mede a ref **local** `origin/main` (sem fetch): quem busca é a sessão.
- Sem lição automática: lição narrada pelo agente é o risco de autoconfirmação. Lição entra pelo `/meta:diary`, com juízo.
- A pasta fora do repo não tem histórico git nem backup próprio.
- A gravação depende do `/loop` armado com `--diary`; sem batida, não há entrada (e isso aparece no critério).
- O rc do pulso não é gravado em campo: o diário só roda quando o pulso sai 0, então o campo seria sempre 0. Pulso que falha não alimenta o diário, e a falha aparece no próprio relatório do pulso.
- A granularidade do critério é por dia (≥ 8 entradas num dia com ≥ 12 h de batida), não por hora: uma hora sem entrada não é falha por si, porque hora sem mudança não grava.
- A entrada não liga a lição nem a decisão por aresta SUPPORTS: o vínculo é por campo (`merged_prs`, `decisions_new`), e ligar lição fica para o `/meta:diary`, com juízo.
- Duas batidas juntas se serializam por uma trava (`flock` em `.diary.lock`, na pasta do diário); quem espera, espera até o `timeout 120` da seção do pulso.
