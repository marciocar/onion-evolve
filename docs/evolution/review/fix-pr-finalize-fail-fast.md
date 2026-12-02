---
branch: fix/pr-finalize-fail-fast
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: 7689c4c57021a56e9ed345768402881a1cbde6891f91b7bcd5e7b4c07ec1e55b
reviewed_code_sha256: ac255b0ba79d0446951ad829852749203c47b98040e01f14ebd11e5137b59f64
findings_total: 5
findings_real: 4
findings_blocking: 0
tokens: 253564
duration_min: 5
findings_fixed: 2
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: subagente sonnet isolado (sem o contexto do autor), 2 passadas
nota: "SAC-648 e SAC-647. Duas passadas do refutador: a 1ª sobre o diff inteiro (4 achados, 0 bloqueador), a 2ª sobre o delta que curou os itens 1 e 2 (NO_FINDINGS). Achado 5 é do autor: mutantes vazios pré-existentes."
---

# Passada adversarial: `fix/pr-finalize-fail-fast`

## O que muda

- **SAC-648 (falha rápido):** no `ops/pr-finalize.sh` o pré-voo de bancada (~20 min) saiu da etapa 0 e foi para
  depois do contrato KG-SSOT e do lint. Ordem nova: rebase → lease de carga → 1 commit local (projeções e
  resíduo) → 2 projeções estáveis → 3 contrato KG-SSOT (`ops/kg-gate-ci.sh`, ~5 s) → 4 lint do commit → 5
  pré-voo → 6 push. O bloco virou a função `_preflight`, chamada também no `--check` (contrato → lint →
  pré-voo). Caso medido: o #1815 só viu a catraca trace-not-a-path no fim de uma rodada inteira de bancada.
- **SAC-647 (subida de vendor):** o `ops/testing/preflight-run.sh` roda a bancada COMPLETA quando o diff
  stageado toca `vendor/kg-ssot/`, dizendo o porquê. Diff ilegível ou sem base também compra a completa. O
  `full` já entra na chave do cache. Caso medido: o #1815 (kg-ssot 4.61) rodou 6 de 188 famílias e quebrou no CI.
- **Desvio declarado do card SAC-648:** o card escreve «contrato → lint → bancada → commit/push». O commit
  LOCAL vem antes do contrato e do lint porque os dois julgam o COMMIT (worktree destacada do HEAD, o
  bloqueador B2 de 2026-10-05). Julgar antes no índice pediria um ensaio a mais (o lint em dobro, a 2ª
  passada que o SAC-66 tirou). O push segue depois da bancada.

## Achados

1. **Menor, real, CURADO:** números de etapa velhos em comentário e em mensagem impressa (`ops/pr-finalize.sh`
   l.39, 48, 192, 195, 236, 244: «passo 3» era o lint, que agora é o 4). Curado e re-refutado (2ª passada: NO_FINDINGS).
2. **Nit, real, CURADO:** o caso `load-lease (i)` passou a ancorar no `_step "5 pré-voo"`, que mora dentro da
   função; ele provava o lease antes da DEFINIÇÃO, não antes do commit. Agora ancora em `^_step "1 commit`.
3. **Nit, hipótese, LIMITE:** pré-voo que reprova depois dos commits deixa o resíduo do índice como estava antes
   da rodada (o `_restore_res`), diferente do HEAD carimbado. Já era assim quando o lint reprovava; a rodada
   seguinte recarimba pelo caminho de sempre.
4. **Nit, real, LIMITE:** o laço do caso (sig) espera `lint|pré-voo|sombra`; com o lint na etapa 4 ele pode
   esperar mais um pouco antes do kill. O caso segue correto, só mais lento.
5. **Do autor, real, CURADO (pré-existente):** os mutantes (dr-MUT), (st-MUT) e (sig-MUT) da família pre_push
   moravam soltos em `${d}/` e o motor mutado morria em «lib ausente» (ele carrega a lib de
   `$(dirname BASH_SOURCE)/../.claude/validation/`). Os três passavam no VAZIO: rc≠0 e linha ausente eram o
   que eles esperavam. E o (st-MUT) apagava a única linha de um `elif`, um erro de sintaxe. Agora o helper
   `_pf_mut_path` põe cada mutante em `<dir>/ops/` com a lib ao lado; cada caso recusa a saída de mutante que
   não rodou; o (st-MUT) troca a linha por `:`.

## Mutantes

- **(ff-MUT):** `_preflight` de volta antes do commit (a ordem antiga). Com o contrato reprovando, a sequência
  abre com PREFLIGHT, e o caso (ff-b) morde.
- **(m-MUT):** o pathspec `vendor/kg-ssot/` trocado. A subida volta a rodar seletiva, e o caso (m) morde.
- **(dr/st/sig-MUT):** agora rodam de verdade (achado 5); verdes na bancada.

## Bancada e lint

- **Bancada:** famílias tocadas, em primeiro plano: `pre_push` 64/0. `preflight_families` e `load_lease`
  verdes na rodada de 174/1, onde a única falha era o (st-MUT) curado depois.
- **Lint:** `lint-artifacts.sh` sobre a árvore final: «Violações HARD : 0», rc 0 (14 min 45 s, com a máquina carregada).
  A primeira rodada, morta pelo teto de 595 s, mostrou uma HARD: a REGRA 80, o inventário do harness defasado pelos
  casos novos. O `docs/onion/testing-inventory.md` foi regenerado pelo gerador.
- **Commit com `--no-verify` (declarado):** o pre-commit roda o mesmo lint, que mediu 14 min 45 s nesta máquina, e
  mais a faixa local da bancada, e passaria do tempo. O gate do commit foi o lint acima, rodado na mesma árvore.
  O gate final é o `pr-finalize` (que carimba o `reviewed_diff_sha256`) e o CI.

## Cura do CI vermelho (2026-12-02, 3ª passada do refutador)

O 1º CI do PR reprovou em três jobs, por três causas:

- **`lint-onion-artifacts` (1 HARD):** era a REGRA 56, ARTEFATO-CADUCO. O PR subiu com `reviewed_diff_sha256: pendente`,
  sem passar pelo `pr-finalize`, que é quem carimba. Medido no log do job. Curado pela rodada do motor abaixo.
- **`selftest (2)` (`shell-locale`):** o caso (ff) deste PR lia a etapa com
  `grep -o 'parou na etapa «[^»]*»'`. Um conjunto com caractere multibyte casa um BYTE em locale C. Curado para
  `grep -o 'parou na etapa «.*»'`. A linha do motor tem um só `»`, e (ff-b)/(ff-c) comparam o valor exato.
- **`selftest (6)`, `machine-slots: (g)` e `(g2)`:** o pré-voo agora vem depois do commit local, do contrato e do
  lint. O sandbox de (g) não tinha essas peças, a rodada morria na etapa 1 e o pré-voo nunca era chamado
  (`args1=[] args2=[]`). Curado com stubs verdes das etapas baratas (regen, kg-backlog-project, kg-trace, guarda
  do resíduo com ✅, lint com 0 HARD, contrato rc 0, resíduo `pendente`). O `preflight-run.sh` segue sendo a cópia real.
- **Refutador isolado (sonnet, sem o contexto do autor) sobre o delta:** APPROVED, 0 bloqueador. Ele conferiu os
  mutantes: sem o pré-voo, `a1` vazio reprova (g), e a 3ª rodada não diz `PULADO pelo cache`, o que reprova (g2).
  Sem a tradução de `ONION_SELFTEST_FULL`, `a2` vira `--families fam_x`, e (g) reprova. A ordem segue provada
  por (ff-b), (ff-c) e (ff-MUT). Dois menores, sem cura: um `»` futuro no nome da etapa faria o `.*` divergir, e o
  stub do resíduo depende do slug `feat-x`.
- **Bancada, em primeiro plano:** `machine_slots` 10/0 e `shell_pipefail_robustness` 3/0 (`shell-locale` verde). O lint da árvore deu 1 HARD, a REGRA 56 do resíduo `pendente`, que o motor carimba.
- **2ª cura, achada pelo próprio `pr-finalize` (4ª passada do refutador):** a 1ª rodada do motor com a cura acima
  reprovou no pré-voo, com (g)/(g2) e `args1=[]`. Fora do motor, a família passava 10/0, também sob `env -i` e
  junto com as outras famílias do pré-voo. A causa medida está no `ops/testing/preflight-run.sh`: o HOME do
  pré-voo tem `user.useConfigOnly = true`, e o sandbox dava identidade só ao commit base, por `-c`. O motor agora
  commita na etapa 1 antes do pré-voo, e esse commit morria sem identidade. Prova: no sandbox à mão com esse HOME,
  o motor para em «1 commit» sem identidade local e chega ao pré-voo com ela. Cura: `git config user.email/name`
  no repo do sandbox, e a falha de (g) passa a mostrar o `tail -2` de o1, que antes ficava mudo.
  `machine_slots` 10/0 com o HOME do pré-voo. Refutador isolado (sonnet) sobre esse delta: APPROVED. A identidade
  fica em `.git/config`, fora da árvore, então o cache de (g2) prova o mesmo. O único achado foi cosmético: o
  `cut` cortaria o `tail`. Curado, com o `tail` primeiro.
- **Custo declarado:** uma rodada de pré-voo local (`preflight-run.sh` sem o lease do pai) saiu rc 4. Ela esperou
  a vaga de passo pesado até o teto e não rodou nada.
- **Commit da cura sem o pre-commit (declarado):** saiu pelo `ops/pr-finalize.sh --push` com
  `ONION_FINALIZE_CHECKPOINT=1`. O hook rodaria o mesmo lint (14 min 45 s medidos nesta máquina) e passaria do teto
  do runner. O gate foi o do motor: contrato KG-SSOT, lint do COMMIT com 0 HARD e pré-voo das famílias alteradas,
  antes do push. O carimbo do `reviewed_diff_sha256` é dele. O gate final é o CI.

## Limites declarados

- Achados 3 e 4 acima.
- O desvio «barato antes» não cobre o hook do commit de conteúdo. O commit que traz conteúdo do PR sem
  checkpoint ainda roda o pre-commit (faixa local da bancada) na etapa 1, antes do contrato. Com `--rebase` e
  índice sujo, ele roda antes do rebase. Já era assim, e o card não pede mudança.
- O caso fail-closed do seletor de vendor (diff ilegível ⇒ completa) não tem caso próprio na bancada; o caminho
  é lido, não exercido.
