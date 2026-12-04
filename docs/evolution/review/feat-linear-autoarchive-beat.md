---
branch: feat/linear-autoarchive-beat
pr: pendente
date: 2026-12-03
reviewed_diff_sha256: bde7f243f8f50945f18b2603eda28e2db4fb2c5d827bef3dbdaf5aec64342e45
reviewed_code_sha256: a3b613437dbbf6e4e83ba40bfa2124fac568c1e1bda54b317f388d7dd7faa824
reviewed_head: 2baa450c6
findings_total: 23
findings_real: 16
findings_blocking: 0
tokens: 249271
duration_min: 15
findings_fixed: 16
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: code-reviewer (subagente isolado, só leitura), três passadas
nota: >-
  Card SAC-727 (urgente): o teto de 250 ativos do plano grátis do Linear barrou criação de card duas vezes em 02/12.
  Peça (1) do SAC-605 (a batida da batuta limpa o Linear). Tokens e duração (min de revisão) somam as três passadas do refutador (86582 + 99915 + 62774 tokens; 3 + 10 + 1,5 min).
---

# Passada adversarial: `feat/linear-autoarchive-beat`

## O que muda

1. **`ops/linear-archive.sh`** (novo, core-only) mede os ativos do Linear por `tm.sh item.list` e age só acima do
   limiar (230; o teto do plano é 250).
   - Sem `--apply`, é dry-run: diz quantos ativos há e o que arquivaria.
   - Com `--apply`:
     1. relê pelo `tm.sh item.read` todos os candidatos;
     2. grava o backup integral de cada um em `~/.local/share/onion/linear-backup-<data>/<ID>.json`, em 0600;
     3. só depois arquiva;
     4. antes de cada `item.archive`, faz a leitura curta da última milha.
   - Nunca arquiva:
     - card aberto;
     - épico com fatia aberta, conferido na lista e de novo na releitura integral, em toda a profundidade;
     - fatia de card aberto;
     - card fechado há menos de 24 h.
   - Um backup falho, não integral ou truncado faz a rodada não arquivar nada (rc 1).
   - Lista que falha, vem truncada, sem a chave de truncagem, com arquivados, não-JSON ou sem `issues` sai com rc 2
     («NÃO MEDI»).
   - No máximo 15 arquivamentos por rodada (medido no Linear real: releitura integral 1,6–2,8 s por card, leitura curta
     0,36 s; 15 cards ≈ 55 s). Cada resultado vai para `archive-log.tsv`.
2. **`baton-pulse.sh`** ganha a seção «Teto de ativos do Linear» e a flag `--linear-archive-apply`.
   - É dry-run por padrão e desliga no `--no-backlog`.
   - Os códigos de saída viram nomes na seção: rc 1 é `LINEAR_ARCHIVE_FAILED`, rc 2 é NÃO MEDIDO e rc 124 é
     `LINEAR_ARCHIVE_INTERRUPTED`.
   - No `--quiet`, cala só o «nada a fazer».
   - Usa um cache de 10 min, que se declara como cache.
3. **`/meta:baton`** (item 5 do modo `/loop`): no core, a batida acrescenta `--linear-archive-apply`.
4. **Grafo** `linear-parked-2026-12.kg.yaml`: o nó do SAC-605 registra que a peça (1) foi construída e que a (2)
   segue aberta. O grafo está no teto declarado de 194 nós, então não ganhou nó novo.
5. **Bancada** `linear_archive` (8 casos, a–h), com um `tm.sh` falso e a função REAL do pulso extraída do arquivo.

Dogfood só-leitura contra o Linear real (dry-run, sem `--apply`):
- 84 ativos, limiar 230 ⇒ «nada a fazer»;
- com o limiar forçado em 10, o SAC-708 ficou como «subtarefa de SAC-707, que segue aberto». SAC-707 é exatamente o
  épico arquivado por engano em 03/12.

## Achados

1ª passada (código antes das curas): APROVA COM RESSALVAS.

| # | Achado | Classe | Destino |
|---|---|---|---|
| R1 | entre a releitura e o arquivamento passam minutos; card ou fatia reaberta nesse meio seria arquivada | real | curado: última milha com `item.read --lean` (estado + fatias de 1 nível) logo antes de cada `item.archive`; caso (g) |
| R2 | backup com comentários/atividade truncados aceito como «integral» | real | curado: `truncated` todo False ou BFAIL; caso (d) |
| R3 | lista sem a chave `truncated` passava como completa | real | curado: `is not False` em `truncated` e `include_archived`; caso (e) |
| R4 | `--max 100` faz a batida demorar minutos; rc 124 saía como NÃO MEDIDO | real | curado: `--max` 30 e, após medir, 15; rc 124 ⇒ `LINEAR_ARCHIVE_INTERRUPTED`; fome declarada no cabeçalho |
| R5 | o cache repetia «arquivados N» como rodada nova | real | curado: a linha do cache diz «cache de N min: não é rodada nova» |
| R6 | sem `flock` a rodada seguia sem lock, calada | real | curado: «SEM LOCK (flock ausente)» na saída |
| R7 | o adapter lê `children` sem arquivados; a cascata do Linear não foi medida | limite | declarado (abaixo) |
| R8 | lacunas da bancada (mãe aberta só na releitura, truncagem, `archived:false`, lista torta, pulso só estrutural) | real | curado: casos (c), (d), (e), (g) e (f) dinâmico |

Achado do autor, durante os mutantes: o limiar era decidido em dois lugares (Python e bash), e o mutante do limiar
sobrevivia. A decisão ficou só no bash, e o mutante passou a morrer.

2ª passada (commit 86e06a903): APROVA COM RESSALVAS, nenhuma regra dura cai. A sonda dela (17 mutantes próprios)
achou curas sem guarda e um defeito novo de custo:

| # | Achado | Classe | Destino |
|---|---|---|---|
| S1 | `--max` sem guarda na bancada (MAX=100 e o teto desligado sobreviviam) | real | curado: caso (h) com `--max 1` e o padrão conferido |
| S2 | `include_archived` sem chave sem caso | real | curado: modo `noarchkey`, caso (e) |
| S3 | lock ocupado e aviso SEM LOCK sem caso | real | curado: `ONION_LINEAR_ARCHIVE_FLOCK` injetável, caso (h) |
| S4 | rc 124 em cache não se declarava | real | curado: a nota de cache entra no braço 124; caso (f) |
| S5 | épico com NETA aberta ocupava vaga do `--max` para sempre (releitura a cada batida) | real | curado: `open_parents` sobe pelos ancestrais na lista; SAC-20/21/22, caso (c) |
| S6 | duração do `--apply` contra o timeout de quem chama | hipótese | medido: 1,6–2,8 s por releitura; `--max` 15 |
| S7 | última milha aceitava resposta sem `children`; leitura curta ilegível sem caso | real | curado: exige as fatias; casos (g) |
| S8 | truncagem aceitava chave faltando ou `None` | real | curado: as quatro chaves `is False`; caso (d) `LA_TRUNC_NOKEY` |
| S9 | `_lm` com `\n`/`\t` quebrava o TSV | real | curado: `tr -d` |
| S10 | o resíduo dos mutantes não existia | processo | este arquivo |

3ª passada (commit 85ad38c8d, só o delta): APROVA COM RESSALVAS. As oito curas fecham os achados, e não há defeito
novo bloqueante. O passeio de ancestrais termina mesmo com ciclo (sondado A↔B). A única ressalva real, o comentário
`TODO` sobre uma cura já feita, foi curada em 6226da640; o mesmo refutador confirmou que esse delta só muda
comentário. As outras ressalvas estão em «Limites declarados».

## Mutantes

Feitos com `ops/mutate-and-restore.sh`, família `linear_archive`. A linha de base é 7/0. Os mutantes M11 a M21
rodaram com `ONION_LOAD_LEASE=off` (escape declarado). Motivo: a vaga de passo pesado do lease estava ocupada pelo
`pr-finalize` de outra sessão, e cada mutante esperava 30 min sem rodar. A carga foi conferida abaixo de 12 antes de
cada um. Defeitos da própria bancada achados no caminho e curados: a checagem «dry-run não grava» era avaliada depois
do `--apply`, e o `sed` da chave ausente não casava no fixture gravado com `indent=0`.

| Mutante | Morreu em |
|---|---|
| M1 limiar ignorado | a, b |
| M2 aberto vira candidato | b, c, d, g |
| M3 idade mínima ignorada | b, g |
| M4 dry-run vira --apply | b |
| M5 épico com fatia aberta (lista) ignorado | b, c, d, g |
| M6 neta aberta na releitura ignorada | b, c, g |
| M7 fatia de card aberto (lista) ignorada | b, c, d, g |
| M8 backup falho não bloqueia | d |
| M9 lista truncada aceita | e |
| M10 pulso passa --apply sem a flag | f |
| M11 mãe aberta na releitura ignorada | b, c, g |
| M12 backup truncado aceito | d |
| M13 leitura não integral aceita | d |
| M14 última milha: card reaberto ignorado | g |
| M15 última milha: fatia reaberta ignorada | g |
| M16 lista com arquivados aceita | e |
| M17 archived:false conta como arquivado | g |
| M18 pulso: rc 1 não nomeado | f |
| M19 pulso: --quiet cala tudo | f |
| M20 pulso: --no-backlog ignorado | f |
| M21 pulso: cache não se declara | f |

| N1 lista sem a chave `include_archived` aceita | e |
| N2 `--max` padrão volta a 100 | h |
| N3 teto por rodada desligado | h |
| N4 aviso SEM LOCK calado | h |
| N5 lock ocupado ignorado | b, c, d, g |
| N6 truncagem só barra `True` (chave ausente passa) | d |
| N7 última milha ilegível não conta como falha | g |
| N8 só a mãe direta (sem ancestrais) | b, c, d, g |
| N9 última milha aceita resposta sem `children` | g |
| N10 rc 124 em cache não se declara | f |
| N11 última milha: fatia reaberta ignorada (âncora nova) | g |

32 de 32 morreram. M1–M21 rodaram sobre 86e06a903. N1–N11 rodaram sobre o código das curas, e sobre ele a bancada
deu 8/0. Os mutantes M12 e M15 tinham âncora em linhas que as curas reescreveram; N6 e N11 os substituem.

## Limites declarados

- **Janela residual da última milha.** Resta a janela de UMA chamada entre a leitura curta e o `item.archive`.
  A leitura curta vê o estado e as fatias de 1 nível. A neta reaberta nessa janela só a releitura integral a veria,
  e essa releitura acontece minutos antes.
- **Fome.** O backup é tudo ou nada. Um card cuja releitura falha sempre trava o arquivamento da rodada. A linha
  de rc 1 nomeia o card, e a cura é humana.
- **R7.** O adapter lê `children` sem arquivados, e fatias de equipe que a chave não enxerga não aparecem. Não medi se
  arquivar a mãe arquiva as fatias em cascata no Linear. Vale medir num card de teste antes do primeiro `--apply`.
- **Provider.** Só o adapter do Linear tem `item.list` e `item.archive`; outro provider dá rc 2.
- **Desarquivar.** Não é deste script: o verbo `item.unarchive` ainda não está na main.
- **Cobertura do grafo.** O nó de decisão não entrou, porque o grafo dos estacionados está no teto de 194 nós; a
  ligação foi pelo nó do SAC-605.
- **Ressalvas da 3ª passada, não curadas:**
  - Nenhum caso da bancada pega a regressão do `tr -d` no TSV da última milha.
  - A leitura curta que não é JSON cai em «fica (última milha)» com rc 0, não em FAILED. É seguro, porque não
    arquiva, mas classifica errado.
  - O avô de neta aberta aparece como «épico com fatia aberta»: a decisão está certa, o texto é impreciso.
  - O caso (h) reprova numa bancada sem `flock`, em vez de sair NÃO VERIFICADO.
- **O arquivamento real NÃO foi rodado** nesta entrega (ordem do core). O primeiro `--apply` acontece quando a batida
  do core armar a flag.

- Rebase sobre a main de 03/12 23h (conflito no grafo com o #1829): refutador isolado APROVADO no HEAD 0483a2d55; os patches de .claude/ e ops/ são idênticos ao revisado (sha256 das linhas +/- por arquivo); o hash de código mudou só pela linha `-` da narrativa do SAC-605 no grafo.
- Cura do CI (pr_queue, caso i): a regex do pulso aceita seções _*_section entre a fila e o exit; refutador isolado APROVADO no HEAD 2baa450c6 (falha sem a fila e com a fila depois do exit; sem buraco nos casos testados).
