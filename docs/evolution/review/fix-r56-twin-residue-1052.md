---
branch: fix/r56-twin-residue-1052
pr: pendente
date: 2026-12-09
reviewed_diff_sha256: bde21e026049cbea384e605a571cebfa14e83783bac11d7f838fe36d4314feb8
reviewed_code_sha256: 94f056be34043e6ad07a98249d674fc6e67e690715d1c4ba719b05e3224ad693
reviewed_head: 60910282a
findings_total: 36
findings_real: 26
findings_blocking: 3
tokens: 330000
duration_min: 81
findings_fixed: 19
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: code-reviewer isolado (subagente, só leitura, cópia exportada em mktemp), 8 passadas
nota: "Somas das 8 passadas do refutador (7+11+5+3+0+4+1+5). As 5 reais não curadas são limites declarados abaixo. O fan-out do /engineer:pre-pr (4 agentes) achou mais, curado e listado à parte. Nó Q_GT_REGRA56_TWIN_RESIDUE_1209. Catraca ops/pr-merge-verified.sh: o merge pede o «pode rodar» do maestro."
---

# Passada adversarial: `fix/r56-twin-residue-1052`

Card SAC-1052 (fases SAC-1053 e SAC-1054). Decisão O1 do maestro, selada pelo líder no nó
`Q_GT_REGRA56_TWIN_RESIDUE_1209` (branch do SAC-1006, commit 6b7cce31d). Este PR só cita o nó.

> ⚠️ **O merge pede o «pode rodar» do maestro.** O PR toca a catraca `ops/pr-merge-verified.sh`
> e a guarda da REGRA 56 (PR aberto carrega resíduo da passada adversarial).

## O que muda

- **Lib** (`.claude/validation/onion-regen-lib.sh`):
  - **Convenção do gêmeo:** `hotfix-twin/<n>` ou `hotfix/<n>-develop`, com mãe `hotfix/<n>`.
  - **Resíduo da mãe:** vem só da ref dela, e o blob que o gêmeo trouxer tem de ser o mesmo.
  - **Hashes:** o diff e o código têm de estar carimbados; o código precisa ser o do head da mãe, medido contra a base dela.
  - **Identidade do código:** com contexto e com a lista de arquivos.
  - **Base do hash:**
    - sem `.claude/.onion-version` (o core), segue `main`, como antes;
    - com o carimbo, `hotfix/*` e `release/*` vão para a produção;
    - o resto vai para o `integration_branch:` do carimbo, e na falta dele, para `main`.
- **Guarda e pr-finalize** (`review-artifact-check.sh`, `ops/pr-finalize.sh`):
  - o gêmeo aceito sai como SOFT `GEMEO-DA-MAE`, sem carimbar nada;
  - o recusado sai como HARD `GEMEO-CODIGO-DIFERENTE`, com o motivo.
- **Gates de merge** (`ops/pr-merge-verified.sh` e `ops/pr-ready.sh`), onde mora a dor do hub, que não tem `ops/` e cuja guarda é isenta pelo papel:
  - **Onde roda:** no merge alheio delegado e no merge da sessão.
  - **A mãe:** acha o PR dela pela head exata, no mesmo repo, aberto ou mergeado.
  - **A comparação:** o patch dos dois PRs pelo forge, com contexto e sem os números do `@@`.
  - **O julgamento:** o resíduo da mãe é lido no head dela e julgado pelas regras de hoje.
  - **A lib:** vem da ponta da main do core, não da árvore.
- `ops/moat-targets.tsv`: o `resolve-production-branch.sh` entra no fecho (REGRA 117, Ato de deploy tem assinatura no veto).

## Achados

**1ª passada (head d989cb632): 7 achados, 6 reais, 2 bloqueantes, todos curados.**

1. **Bloqueante:** o PR trazia o próprio «resíduo da mãe».
   - **Cura:** o índice deixou de ser fonte; a ref da mãe é obrigatória; o blob tem de ser igual.
2. **Bloqueante:** o mesmo +/− em outro lugar passava.
   - **Cura:** a identidade passou a usar o contexto.
3. O hub não chega ao pr-finalize nem à guarda.
   - **Cura:** o caminho remoto nos gates de merge.
4. A base local divergia da do CI, e o hash vazio passava.
   - **Cura:** um carimbo só; a própria branch não serve de base; o hash vazio é recusado.
5. Exclusões: os nomes entram por ctx.
6. Mutantes fracos.
   - **Cura:** o caso f2, com mutantes refeitos.
7. O core com develop local mudava a base.
   - **Cura:** sem carimbo, a base é `main`.

**2ª passada (head c7febb2f6): 11 achados, 9 reais, 1 bloqueante.**

1. **Bloqueante:** a lib do merge delegado não era verificada; com uma lib editada, um código qualquer passava.
   - **Cura:** a lib vem da ponta da main num arquivo temporário, carregada fora do pipe do hash. Caso tw11, com mutante.
2. **Maior:** a mãe era medida contra a base do gêmeo; com a main à frente da develop, o cherry-pick limpo era recusado.
   - **Cura:** `onion_codehash_at` recebe a branch. Caso «main à frente», com mutante.
3. A base local diferia da do CI quando faltava o `integration_branch:`.
   - **Cura:** a base vem só do carimbo. Caso 0b, com mutante.
4. No caminho A, a mãe sem PR. Vai como limite, abaixo.
5. O `.[0]` não filtrava.
   - **Cura:** filtro por head, repo e estado. tw7 e tw10, com mutantes.
6. A cópia do resíduo da mãe ficava fora da conferência remota.
   - **Cura:** exige o mesmo blob. tw8, com mutante.
7. A lista de exclusões do core era aplicada ao repo alheio.
   - **Cura:** só os dois resíduos ficam fora.
8. Os PRs abertos do adotante na transição. Vai como limite.
9. Buracos na bancada.
   - **Cura:** tw7 a tw11, 0b, «main à frente» e o stub com a query exata.
10. O `_base` morto.
    - **Cura:** removido.
11. O `_r56_lib` do pr-ready. Vai como limite, e a lib agora vem da main.

**3ª passada (head 611fd2cd5): 5 achados, 4 reais, nenhum bloqueante.**

- **N1:** o nome injetava no filtro jq. Cura: o nome da mãe só aceita `[A-Za-z0-9._/-]`. Caso (n), com mutante.
- **N2:** o merge caía na origin/main local. Cura: só a ponta remota, e ponta ausente recusa.
- **N3:** a base de produção ainda sai de configuração e refs locais. Fica como limite, abaixo.
- **N4:** a lib era lida para qualquer nome. Cura: um `case` barato antes da lib e da rede, com o par apontado no comentário.
- **L1:** o pr-ready e o merge podem divergir com o clone defasado. Fica como limite.

**4ª passada (head 0c2c67511): 3 achados, 2 reais, nenhum bloqueante.**

- Sob `set -u`, a recusa morria sem o porquê. Cura: `_lib=""`.
- Um `_R56_OUT` herdado do ambiente era apagado. Cura: temporário local.
- As duas curas são provadas pelo tw12. O 3º achado era limite: o par entre o `case` e a lib, agora comentado.

**5ª passada (head d1138eb1d): 0 achados.** O refutador confirmou que o tw12 discrimina: com o código antigo dá rc 127 e o arquivo é apagado; com o novo, a recusa diz o porquê.

**Fan-out do /engineer:pre-pr (head d494fae1d), achados curados em 7fc90b669:**

- **code-reviewer, médio:** no caminho remoto, o resíduo da mãe não provava que o head dela era o revisado.
  - Cura: o `reviewed_head` tem de ser ancestral do head da mãe, e entre os dois só pode haver o resíduo e o carimbo do ciclo.
  - A mãe é relida depois dos arquivos, contra a corrida.
  - Casos tw13 a tw16, com mutantes.
- **code-reviewer, baixos:**
  - o core na própria main;
  - o rc engolido quando a lib não tem a função;
  - o `pr-finalize` lendo prosa: agora lê o código tsv `GEMEO-DA-MAE`.
- **test-planner:**
  - o merge da sessão (`_isolated_residue_ok`) ganhou os casos gt1 a gt3, com 2 mutantes;
  - o caso (z) do hash vazio, com mutante, e o mutante do `reviewed_code_sha256`;
  - os mutantes do `@@` e do contexto;
  - o pr-ready (e3).
  - O caso do blob omitido pelo forge ficou como limite.
- **documentation-writer:** a doutrina do ciclo, o preâmbulo do agente, o `/engineer:pr` e o `gitflow-patterns` agora citam a herança do gêmeo. O `lint-rules.md` é gerado, e o texto dele não mudou.
- **metaspec-checker:** 3 menores, sem cura:
  - o carimbo pendente é o normal;
  - o par entre o `case` e a lib já está comentado;
  - as citações apontadas são de antes do PR, e o diff tem 0 linhas novas com o nome.

**6ª passada (head 7fc90b669): 4 achados, 3 reais, nenhum bloqueante.**

1. Filtrar a própria branch pelo texto pulava o fallback main no core. Cura: o filtro é por posição. Caso (0m), com mutante.
2. O `reviewed_head` virou obrigatório no remoto. Medido no hub em 09/12: dos 161 resíduos, 1 tem `reviewed_head`. Fica como limite e decisão do líder, abaixo.
3. O `compare` não via renomeação e não avisava do teto de 300 arquivos. Cura: entra o `previous_filename`, e a lista truncada é recusada. Casos tw17 e tw18, com mutantes.
4. O `reviewed_head` é autoatestado. Fica como limite.

**7ª passada (head 09b59ae54): 1 achado, nenhum real.**

O refutador disse que o caso (0m) rodaria com carimbo. Conferi com `grep -n`: o (0m) está na linha 37558, antes do (0b) na 37561, então roda no core sem carimbo.

## Mutantes

- **Local** (`r56_twin_residue`): 21 de 21 (o caso inteiro, o par e 19 mutantes), com os casos (z) e (0m). Cada condição da prova tem o seu mutante:
  - o hash;
  - a convenção;
  - o verdict;
  - o diff carimbado;
  - o core sem carimbo;
  - o gêmeo indo para a integração;
  - o carimbo sem o campo;
  - a base da mãe;
  - o blob trazido;
  - o contexto;
  - o head da mãe;
  - o PR como fonte;
  - o esquema;
  - o caminho da guarda;
  - o motivo da recusa;
  - os caracteres do nome.
- **Remoto** (`pr_merge_verified`):
  - casos tw1 a tw18 (o tw12 roda as funções sob `set -u`) e gt1 a gt3 no merge da sessão;
  - 15 mutantes no delegado e 2 no merge da sessão: comparação, chamada, estado, repo, blob trazido, patch vazio, lib da árvore, head revisado, ancestralidade, `reviewed_head`, releitura, `@@`, contexto, rename e teto do compare.
- **Vizinhos:** 627 de 627 (lint_hard_file, pre_push, review_artifact, regen_baselines, harvest_residue, hook_regen_table, residue_schema, pr_merge_verified, pr_ready). O lint dá 0 HARD.

## Limites declarados

- **Hub, medido em 09/12:**
  - 161 resíduos, 0 com `reviewed_code_sha256` e 27 com o diff carimbado;
  - as mães recentes estão em «pendente», e o gêmeo herda a recusa delas;
  - a identidade remota é calculada pelo core, PR contra PR, para não depender do carimbo do hub;
  - a dor «o hub não carimba» é outro card, aberto pelo líder.
- **No caminho local, a mãe não precisa ter PR**, porque o resíduo é autoatestado. O caminho remoto exige o PR.
- **Diferenças que recusam o cherry-pick legítimo** (o gêmeo traz resíduo próprio, como antes da O1):
  - vizinhança diferente na integração;
  - projeção regenerada de outro jeito;
  - rename.
- **Mãe apagada:** não é achada localmente.
- **Adotante com carimbo e develop que atualizar o Onion:** os `reviewed_code_sha256` medidos contra `origin/main` não se reproduzem, e os PRs abertos voltam à revisão.
- **`ONION_PR_READY_PMV` apontando outro checkout:** o `_PMV_DIR` vem do pr-ready. A lib, no entanto, vem da main.
- **Base de produção (N3):** ainda vem de `resolve-production-branch.sh`, que lê configuração e refs locais. Se ela divergir entre a máquina e o CI, o gêmeo legítimo é recusado como «a mãe mudou», o que falha fechado. A cura é um campo `production_branch:` no carimbo.
- **pr-ready × merge (L1):** o pr-ready lê a lib da origin/main local, e o merge lê a da ponta remota. Com o clone defasado, os dois podem divergir. O pr-ready só aconselha.
- **Hub e `reviewed_head`, decisão do líder ou do maestro:** o caminho remoto exige que a mãe declare o `reviewed_head`, porque sem ele não se prova que o código do head dela é o revisado. No hub, 1 de 161 resíduos tem o campo, então o gêmeo do hub herda só quando a mãe traz o diff carimbado e o `reviewed_head`. O esqueleto do gerador já pede o campo. A alternativa, aceitar a falta dele no hub com teto declarado, abre o push depois da revisão.
- **`reviewed_head` autoatestado:** a amarração prova o atraso honesto, não o adversário. Uma mãe rebaseada depois da revisão cai em `diverged` e é recusada, o que falha fechado.
- **Blob omitido pelo forge** (binário ou arquivo grande): o ramo compara o blob sha e não tem caso na bancada.
- **Família `fixtures`:** 94 casos de cerca de 10 s cada. Ela rodou na VPS em fatias até o teto, com 200 ✓ e 0 ✗, e a rodada serial completa vai anotada no card.

## 8ª passada, delta 60910282a: o teto do selector-per-file (a) sobe de 48 para 50 (APPROVED)

Causa do CI vermelho no #1872: `✗ selector-per-file: (a) resíduo — n=50`. O resíduo passou a selecionar duas famílias novas, e as duas são leitoras legítimas:
- `r56_twin_residue`, a família deste PR;
- `hook_regen_table`, que exercita `.claude/validation/onion-regen-lib.sh`. Nessa lib, o `onion_r56_twin_check` agora lê `docs/evolution/review/<mãe>.md` em código, na l.227, e o consome com `git show` na l.228. Na main, a lib só citava esse caminho em comentário.

O refutador isolado mediu cada ponto, com o seletor rodando na main (por mktemp) e na branch:
- O seletor ganha exatamente essas 2 famílias: 48 → 50.
- No mapa família→arquivo, a única entrada nova de cada uma é `docs/evolution/review/ weak`.
- Nenhuma família ganhou varredora de `*.md` nem de `docs/evolution/`.
- vendor_scrub, plugin_bundle e durable_commit seguem fora.
- As famílias selector_per_file e r56_twin_residue rodaram com 33 ✓ e 0 ✗.

Achados, os dois nits:
- (nit, aceito) O resíduo do próprio PR entra como arquivo exato fraco no mapa de ~70 famílias, mas não pesa na faixa: ela continua em 50. A main tem o mesmo padrão.
- (nit, aceito) O brief citava a lib em `ops/`. O caminho certo é `.claude/validation/`.

### Pre-pr refeito depois do rewind (delta 60910282a)

Os 4 revisores (meta-spec, código, docs e testes) aprovaram. O teto é igual ao medido, sem folga; as asserções negativas seguem valendo e barram varredora.

Limites declarados:
- (baixa) O caso (a) não exige a presença de `r56_twin_residue` nem de `hook_regen_table`: uma troca de vaga, uma família no lugar de outra, passaria pelo teto. É o mesmo padrão das subidas anteriores.
- (baixa) O comentário do teto diz «fora de comentário», mas a lib não citava o diretório nem em comentário.
- (informativo) O teto sem folga quebra o CI do próximo PR que trouxer uma leitora legítima do resíduo. É de propósito: cada subida é medida e justificada.
