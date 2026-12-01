# O escritor pós-merge das projeções geradas

> **Versão**: 1.0.0 | **Última atualização**: 2026-11-30 | **Categoria**: Conceitos
> Por que as projeções geradas saem do PR e passam a ser escritas na main depois do merge, como o escritor
> funciona sem bypass e o que se perde com isso. Card SAC-626. Decisão: `D_POSTMERGE_WRITER_LIGADO_2026_11`, no grafo
> `docs/evolution/research/postmerge-projection-writer-2026-10/postmerge-projection-writer-2026-10.kg.yaml`.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.0.0 |
| **Data de Criação** | 2026-11-30 |
| **Última Atualização** | 2026-11-30 |
| **Categoria** | Conceitos |
| **Peças** | `ops/postmerge-writer.sh` (core-only) · `.github/workflows/onion-postmerge-writer.yml` · `.claude/validation/projection-mode.conf` · `onion_projection_mode` e `onion_projection_carried` em `.claude/validation/onion-regen-lib.sh` · REGRA 124 |
| **Decisões anteriores** | `D_POSTMERGE_PROJECTION_WRITER_2026_10` (Fase 0: strict local), `D_B1_GATED_VARIANTE_CHECKRUN_REGISTRADA` (o B1 gated, com gatilho) |
| **Irmã** | [Acelerar o caminho do merge ao CI](merge-to-ci-acceleration.md) (SAC-625) |

---

## 🎯 O problema

Uma projeção gerada é um arquivo que sai de um gerador, como `docs/onion/inventory.md`, `docs/backlog.md` ou
`docs/onion/kg-read-index.tsv`. A lista vive em `ONION_GENERATED`, em `.claude/validation/onion-regen-lib.sh`.
Até aqui, cada PR regenerava essas projeções e as commitava. Dois PRs que tocam fontes diferentes regeneram a
mesma projeção, e o merge de um deixa o outro em conflito ou com o CI velho. Medido em 2026-11-30:

- 124 dos últimos 300 commits da main (41%) eram «docs: projeções geradas regeneradas»;
- dos 60 últimos merges, 6 de 18 esperas de CI depois de rebase vieram de projeção regenerada diferente;
- o rebase do #1795 trouxe um `docs/knowledge-base/index.md` velho.

Em 2026-10-14 o maestro tinha deixado o escritor pós-merge **gated**, com um gatilho: os commits de projeção acima
de 25% da main. O gatilho bateu, e o maestro liberou o escritor em 2026-11-30.

## 🔧 Como funciona

**Dois regimes, decididos por repo** (`onion_projection_mode`):

| Regime | Quem escreve a projeção | O lint do PR |
|---|---|---|
| `inpr` (o padrão de todo repo) | o próprio PR, pelo pre-commit e pelo pr-finalize | projeção defasada é HARD |
| `postmerge` (só o core) | o escritor, na main, depois do merge | defasagem é SOFT, com o código `[projeção/ESCRITOR-POS-MERGE]`; a REGRA 124 barra o PR que carrega projeção |

O regime `postmerge` exige **duas chaves**: o `projection-mode.conf` diz `postmerge` **e** o workflow do escritor
existe na árvore. As portas não levam `.github/workflows/` e os adotantes não recebem o workflow do core. Por isso,
mesmo que o arquivo de modo viaje, eles ficam no `inpr`, e projeção defasada não passa calada onde não há escritor.
O ambiente só aperta: `ONION_PROJECTION_MODE=inpr` força o regime estrito. Um `postmerge` vindo do ambiente é
ignorado.

**O escritor** (`ops/postmerge-writer.sh run`) (core-only), a cada push na main:

1. busca a ponta da main e regenera toda projeção com os geradores **daquela árvore**;
2. se nada mudou, a main está em dia e ele sai sem commit;
3. se mudou um arquivo fora das projeções, o gerador escreveu fonte: ele falha e não empurra nada;
4. commita só as projeções, com o autor `github-actions[bot]` e o trailer `Onion-Postmerge-Writer: <ponta>`;
5. roda o lint no regime estrito e a bancada selecionada para o range ponta..candidato, no próprio job;
6. **só depois** publica os checks que a regra da main exige (`lint-onion-artifacts` e `selftest-gate`) pela API
   de check-runs, com o `GITHUB_TOKEN`;
7. empurra por fast-forward, **sem `--force`**. Se a main andou no meio, recomeça da ponta nova, até 3 vezes.

**A sentinela** (`sentinel`) roda depois do escritor e de hora em hora. Se a main está defasada há mais de 30
minutos, ela abre o alarme. O alarme é uma issue de título fixo. Para falha de gerador ou de lint, ele prepara
também um PR de revert do push culpado, que **nunca é mergeado sozinho**: o merge passa pelo caminho verificado.

## 🧭 Por que este desenho, e não outro

- **O check publicado pelo próprio job.** No dogfood de 2026-10-14, um check criado por `workflow_dispatch` não
  satisfez a regra da main, nem para o admin. O check publicado pelo job do escritor foi aceito, com zero bypass.
- **Sem bypass.** O bypass vale por ator, não por caminho: um bot com bypass poderia empurrar qualquer coisa na
  main. Aqui o push passa pela regra como qualquer commit que carrega os checks.
- **O laço não existe.** Um push feito com o `GITHUB_TOKEN` não dispara outro workflow, salvo
  `workflow_dispatch` e `repository_dispatch` (docs.github.com, «GITHUB_TOKEN»). O escritor não se redispara.
- **O mercado faz diferente**, e isso fica dito. O comum é commitar o gerado no PR, com uma catraca de
  sincronia (OpenTitan, CPython), ou ter um bot que **abre PR** (release-please, Renovate). Aqui um PR aberto pelo
  `GITHUB_TOKEN` exige aprovação humana a cada run (medido em 2026-10-14). A justificativa vem da medição no core.

## ⚠️ O que se perde (o custo declarado no selo)

- **A garantia enfraquece.** No commit do escritor, o check diz «um job do Actions rodou o lint e a bancada
  selecionada nesta árvore e publicou sucesso com esse nome». É menos que o workflow de PR, que roda isolado.
- **Há uma janela.** Entre o merge e o escritor, a main tem projeção defasada. A estimativa é de 3 a 5 minutos,
  e o primeiro dogfood a mede.
- **Workflows da main ficam mudos no commit do escritor.** Eles não disparam no push do `GITHUB_TOKEN`. O commit
  só muda projeção, e o lint e a bancada dele rodaram no job, antes do push.
- **Branch nova não se vê no índice local.** Uma branch que cria um `.kg.yaml` não tem os nós dele no
  `kg-read-index.tsv` até o merge. A janela é aceita e medida. Um cache local fica para depois, se doer.

- **A sentinela mora no mesmo workflow.** Se o Actions estiver desligado, ou o workflow quebrado, nem o escritor
  nem a sentinela rodam, e o PR segue vendo a defasagem só como SOFT. É um limite aberto, achado pela passada
  isolada de 2026-12-01. A cura candidata é uma sentinela fora do workflow, que leia a idade da defasagem da main
  no lint do PR.
- **A cobertura da bancada compara listas.** O caso (e) confere a lista de projeções contra a tabela declarada
  do escritor, não contra o que `regen_all` de fato roda. Tirar um gerador da função sem tirá-lo da tabela não
  reprova.
- **O revert só sai com o culpado provado.** O estado de antes do push é regenerado e julgado na mesma prova.
  Com runs coalescidos, quando a ponta não é o próprio push, o alarme só avisa.

## 🛠️ Operação

- **PR que carrega projeção** (no regime `postmerge`): `bash ops/pr-finalize.sh` (core-only) devolve cada projeção à versão da
  main. À mão: `git checkout origin/main -- <arquivo>`.
- **A main defasada, com a issue do alarme aberta:** leia a classe na issue. `gerador` e `lint` vêm com um PR de
  revert pronto. `corrida` se resolve sozinha no próximo push. `recusa` quer dizer que a regra da main mudou:
  conferir antes de qualquer coisa.
- **Projeção nova:** entra na lista exata da lib e na tabela de regeneração do escritor. A bancada
  (`postmerge_writer`, caso `e`) reprova quando a primeira entra sem a segunda.
