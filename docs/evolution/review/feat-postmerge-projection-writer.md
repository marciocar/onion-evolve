---
branch: feat/postmerge-projection-writer
pr: 1816
date: 2026-12-01
reviewed_diff_sha256: 0d81b1da038aa66d110a176fd116cfb1bd9e8f1148df2d4071d79f30119ba6f1
reviewed_code_sha256: de94c608ac4e2a37d34ca2bf5b3cda42c7e05dc2f1b562680d1de8e863f19f8b
findings_total: 22
findings_real: 19
findings_blocking: 2
tokens: 486692
duration_min: 25
findings_fixed: 11
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "Agente refutador separado (general-purpose), sem o contexto do autor, só leitura e execução em temporário, mandato de refutar: 13 achados. Curados: (1) REGRA 100 nas citações de ops/ (marca core-only); (2) caso rules-registry (f) e os de estado real (rules-registry (a), graph em-sync) que reprovariam todo PR e todo merge no regime postmerge — pulam declarando; (3) o cron substituía o run de push pendente e o escritor não rodava — o escritor roda também no schedule; (4) o green fechava o alarme com a main defasada dentro do prazo — só com stale=0; (5) falha de encanamento saía sem outcome — outcome=erro, rc 9, e o git add tira aspas; (6) revert com range errado sob coalescência — o --before só vai quando a ponta é o próprio push; (7) culpado do lint não provado — o estado de antes é regenerado e julgado igual (_clean_at); (9) rename para fora escapava do juiz — --no-renames; (10) --publish-checks com --no-bench recusado; (11) o --fix regenerava o inventory.md no postmerge (e truncava no erro do gerador) — temporário+troca e pulo no postmerge. Declarados na KB, não curados: (8) a sentinela mora no mesmo workflow (Actions desligado = defasagem SOFT calada); (12) o caso (e) compara a lista com a tabela declarada, não com o regen_all; (13) rebase feito sobre origin/main."
nota: "três passadas isoladas: a 1ª (13 achados, 161889 tokens, 11 min) e a 2ª, de 2026-12-01 sobre o diff inteiro depois do rebase (sonnet, 8 achados, 6 reais, 1 bloqueante, 222133 tokens, 10 min). e a 3ª, do mesmo dia, só sobre o código escrito depois da 2ª (sonnet, 1 achado, 0 reais, APPROVED, 102670 tokens, 4 min). tokens = a soma das três (medidos pela ferramenta). A virada para o regime postmerge NÃO está neste PR: o conf segue inpr, e o workflow só observa (sentinela)."
---

# Passada adversarial: `feat/postmerge-projection-writer`

## O que muda

As peças P1-P3 do escritor pós-merge (SAC-626, `D_POSTMERGE_WRITER_LIGADO_2026_11`, liberado pelo maestro em
2026-11-30):
- o regime das projeções por repo, com chave dupla;
- a defasagem SOFT no regime postmerge;
- a REGRA 124 (Projeção gerada não viaja no PR quando o escritor pós-merge está ligado);
- o pre-commit, o pr-finalize e a condição (8) do pr-merge-verified cientes do regime;
- o escritor (`ops/postmerge-writer.sh`, core-only), com sentinela e alarme;
- o workflow;
- a bancada `postmerge_writer`, com 22 casos e mutantes.

O core segue `inpr`. A virada é o PR seguinte.

## O que se tentou refutar

Fail-open da defasagem, push não verificado, check-run sem prova, corrida e coalescência no workflow, vazamento do
regime para porta e adotante, juiz da REGRA 124 (merge da main, rename, deleção, lente), `set -e` e pipefail,
mutantes que morrem pelo motivo errado, REGRA 124 no CI do PR e o workflow no regime inpr (ver `reviewer`).

## O que se sustentou

- A chave dupla e o ambiente que só aperta (a porta não leva `.github/workflows`).
- O juiz nos casos sem rename.
- A REGRA 124 no CI do PR (checkout do `head.sha`, com `fetch-depth: 0`).
- A ordem do escritor (checks só depois do lint e da bancada; sem `--force`).
- O `set -uo pipefail` sem aborto silencioso.
- No inpr, o workflow não escreve.

## Depois da passada (2026-12-01, rebase sobre o #1812)

O #1812 (merge-accel) tirou o `docs/knowledge-base/index.md` da lista exata e criou o `kb-index-check.sh
--write-counts`, que regrava só as contagens. Aqui ele vira projeção PARCIAL (as entradas são da mão). O
pr-finalize segue regravando as contagens também no regime postmerge (função `_kb_counts`, a mesma dos dois
regimes), e o escritor as regrava na main. A bancada também passou a ler o veredito por here-string, uma cura
apontada pelo pré-voo do pr-finalize (classe EPIPE). O delta é pequeno e posterior ao refutador; quem o cobre é a
bancada, re-rodada.

## 2ª passada isolada (2026-12-01, diff inteiro, subagente sonnet sem o contexto do autor)

8 achados, 6 reais, 1 bloqueante. Verificados por execução antes de curar.

- **(1) BLOQUEANTE, curado.** O helper `_live_projection_owner_is_writer` tinha caído dentro do heredoc `PYBLOCK`
  (o leitor de blocos em Python). No bash a função não existia (rc 127), então o pulo de `rules-registry (a)` e
  `graph em-sync` no regime postmerge nunca acontecia; no Python era SyntaxError, e a seleção por blocos virava `ALL`
  em todo PR que tocasse a bancada. Reproduzido (`ast.parse` falhou; `--blocks-pair` deu `ALL` com o failsafe do
  python). Cura: o helper foi para a região bash, e o caso `(a2)` cobra que é função bash, rc 0 no postmerge e 1 no
  inpr, e que o PYBLOCK compila. «rules_registry e graph passaram» antes valia só no inpr, onde o pulo nem era lido.
- **Não curados aqui, a fechar antes da virada para postmerge (P4), não antes deste PR** (o core segue `inpr`):
  (2) a REGRA 124 não tem caso comportamental (pulo na main, `IS_DERIVED`, `ONLY_PATH`, SOFT quando não julga,
  severidade HARD); (3) o mutante conta como morto quando o desfecho só difere, sem exigir o desfecho esperado;
  (4) o escritor regenera numa passada, o pr-finalize em até três — dogfood do `run` contra o core real antes da
  virada; (5) a sentinela lê «gerador falhou e nada mudou» como em dia; (6) a bancada do escritor roda com o regime
  do conf, não forçada a `inpr` como o lint.
- **Baixo, declarados:** (7) a issue de alarme é achada entre 100 abertas (`--limit 100`), podendo duplicar;
  (8) o `workflow_dispatch` roda o arquivo da branch despachada com `checks: write` e `contents: write` — a garantia
  depende do ruleset restringir quem faz push na main (não é regressão do diff).
- **Sustentou:** o juiz `onion_projection_carried` (rename, deleção, merge da main, branch atrás da main, staged), a
  REGRA 124 no CI, a chave dupla contra vazamento, a ordem do escritor, alarme e revert, e o regime `inpr` atual.

## 3ª passada isolada (2026-12-01, só o delta escrito depois da 2ª, `5b45d68ce..HEAD`, sonnet sem o contexto do autor)

O selo não pode cobrir código que ninguém revisou (o `pr-finalize` já tinha carimbado por cima da cura `_bot_git`).
Esta passada cobre tudo o que entrou depois da 2ª:
- o helper fora do `PYBLOCK` e o caso `(a2)`;
- o `_bot_git` (o escritor assina como bot pelo ambiente; achado do pre-commit, casos d2 e d6);
- a entrada da KB reposta à mão no `docs/knowledge-base/index.md` depois do conflito de rebase;
- a marca `(core-only)` da REGRA 100 (Superfície que viaja não cita ops/ como se o destinatário o tivesse);
- as projeções regeneradas;
- a cura do vermelho da faixa 4 do CI no `8aab0766e`: os três harnesses da REGRA 84 (Índice de leitura do KG em
  sincronia com os traces) extraíam só `check_kg_read_index_sync` por `sed` e davam `_drift_sev: command not
  found`; agora extraem também `_drift_sev` e `_drift_tag`, com `PROJECTION_MODE=inpr`.

**Veredito: APPROVED, 1 achado, 0 reais, 0 bloqueantes.** O achado foi uma observação de robustez: o
`_bot_git` não limpa `GIT_INDEX_FILE` ou `GIT_DIR` herdados de um hook. O escritor não roda em hook, e o comentário
limita a causa à identidade. Se um dia rodar, a cura é `unset GIT_INDEX_FILE GIT_DIR GIT_WORK_TREE` no topo do `run`.

**Sustentou:**
- a extração por `sed` (uma definição de cada helper, `}` na coluna 0);
- o quoting dos `bash -c`;
- nenhum outro harness extrai uma função que chame `_drift_sev` ou `_drift_tag`;
- o `(a2)` não passa pelo motivo errado (`declare -F` e `ast.parse` mordem se o helper voltar ao heredoc);
- um só ponto de commit e um só de revert no escritor;
- o índice da KB (`kb-index-check` rc 0, entrada única, nenhuma entrada da main apagada);
- `postmerge_writer` 23/0/0.

## Veredito

APPROVED depois das curas: a bancada `postmerge_writer` passou com o caso (a2) novo, e `rules_registry` e `graph` também
passaram. O merge é do maestro, porque o PR é de guarda: ele toca o lint, o pre-commit e o caminho verificado.
