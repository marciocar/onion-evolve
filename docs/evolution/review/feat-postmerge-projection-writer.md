---
branch: feat/postmerge-projection-writer
pr: pendente
date: 2026-12-01
reviewed_diff_sha256: pendente
findings_total: 13
findings_real: 13
findings_blocking: 1
tokens: 161889
duration_min: 11
findings_fixed: 10
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "Agente refutador separado (general-purpose), sem o contexto do autor, só leitura e execução em temporário, mandato de refutar: 13 achados. Curados: (1) REGRA 100 nas citações de ops/ (marca core-only); (2) caso rules-registry (f) e os de estado real (rules-registry (a), graph em-sync) que reprovariam todo PR e todo merge no regime postmerge — pulam declarando; (3) o cron substituía o run de push pendente e o escritor não rodava — o escritor roda também no schedule; (4) o green fechava o alarme com a main defasada dentro do prazo — só com stale=0; (5) falha de encanamento saía sem outcome — outcome=erro, rc 9, e o git add tira aspas; (6) revert com range errado sob coalescência — o --before só vai quando a ponta é o próprio push; (7) culpado do lint não provado — o estado de antes é regenerado e julgado igual (_clean_at); (9) rename para fora escapava do juiz — --no-renames; (10) --publish-checks com --no-bench recusado; (11) o --fix regenerava o inventory.md no postmerge (e truncava no erro do gerador) — temporário+troca e pulo no postmerge. Declarados na KB, não curados: (8) a sentinela mora no mesmo workflow (Actions desligado = defasagem SOFT calada); (12) o caso (e) compara a lista com a tabela declarada, não com o regen_all; (13) rebase feito sobre origin/main."
nota: "tokens = os do refutador isolado (medidos pela ferramenta). A virada para o regime postmerge NÃO está neste PR: o conf segue inpr, e o workflow só observa (sentinela)."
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

## Veredito

APPROVED depois das curas: a bancada `postmerge_writer` passou com 22 de 22, e `rules_registry` e `graph` também
passaram. O merge é do maestro, porque o PR é de guarda: ele toca o lint, o pre-commit e o caminho verificado.
