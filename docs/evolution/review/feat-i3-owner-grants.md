---
branch: feat/i3-owner-grants
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 7307fb951e9956ebb981b3337fd9e5d4b8a4482ee30ce4eedaed64e33d1b865e
reviewed_code_sha256: 187f7c5efe1f278c5b58c82a2bc4c0a99eb6e1f06977062eab5f7388dc31dff9
findings_total: 44
findings_real: 44
findings_blocking: 21
findings_fixed: 40
tokens: 1100000
duration_min: 60
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (agente general-purpose novo, opus, só leitura, sem o contexto da conversa), 8 passadas sobre o diff contra a branch da doutrina, cada uma com reprodução em sandbox e efeito real medido (a main do dono movida e desfeita)"
nota: "8 passadas, cada uma com bloqueante real curado (lista fechada de formas do git, concessão amarrada à branch e ao gitdir, sem opção global além de -C e do par que desliga hooks e fsmonitor, ambiente em lista fechada, config global e perfil do shell vetados com concessão viva). A 8ª passada foi a última por ordem do líder: os dois bloqueantes dela (eval escondendo export; atribuição solta a variável já exportada) foram curados e conferidos no sandbox dele, sem 9ª passada. Lacunas declaradas na KB e no PR: script em arquivo (teto antigo), driver relativo do dono, e os vetos globais anteriores à concessão (card SAC-580)."
---

# Passada adversarial: `feat/i3-owner-grants`

## O que muda

A concessão do dono no veto de repo alheio do adotante (superação do I3, card SAC-575, subtask SAC-579). O dono
escreve, no checkout principal dele, `.claude/owner-grants.tsv` (escritor, worktree, branch, prazo ≤ 30 dias,
ref). A worktree concedida vira `allow` de caminho, e no git vale só uma lista fechada de formas, com os hooks e
o fsmonitor desligados no próprio comando.

## As 8 passadas

| # | Bloqueante achado | Cura |
|---|---|---|
| 1 | a worktree divide refs e config com o dono: `update-ref`, `config core.hooksPath` passavam; custo no caminho quente | restrição do git na worktree concedida; caminho quente sem processo |
| 2 | `rebase --exec`, troca do `.git` da worktree, commit em outra branch | lista fechada; concessão amarrada à branch e ao gitdir próprio; `.git` vetado |
| 3 | `-c core.hooksPath`, `GIT_CONFIG_*`, `GIT_EXEC_PATH` | só `-C` como opção global; sem `GIT_*` |
| 4 | `export`, `HOME=`, `XDG_CONFIG_HOME=`, config global e perfil do shell | ambiente e perfil vetados com concessão viva |
| 5 | `core.hooksPath` relativo do dono | (superada pela 6ª) |
| 6 | o trampolim de hooks do Onion faz `exec` do hook da worktree | todo git exige `-c core.hooksPath=/dev/null -c core.fsmonitor=false` |
| 7 | `EDITOR`, `PATH`, `LD_PRELOAD`, `SSH_ASKPASS` no prefixo | ambiente em lista fechada (`LC_ALL`, `LANG`, `TZ`) |
| 8 | `eval` escondendo `export`; atribuição solta a variável já exportada | `eval` e qualquer `NOME=` fora de aspas recusam; conferido no sandbox |

## Lacunas declaradas (sem 9ª passada, por ordem do líder)

- O script em **arquivo** que o escritor roda segue fora do veto, como já era antes (teto do hook).
- O driver do dono (filter, diff, merge) com caminho relativo rodaria da raiz da worktree; nenhum existe hoje.
- Os vetos globais **anteriores** à concessão (`~/.ssh`, `~/.local/bin`, `~/.gitconfig` sem concessão): card SAC-580.

## Depois da 8ª passada: o pre-pr (dois revisores isolados, em série)

- **code review:** 2 bloqueantes curados. (1) o pré-filtro só mandava ao juiz o comando que citava o nome do repo do
  dono, e a lista fechada valia por coincidência (o par `-c core.…` batia no nome da bancada): o caminho e o nome da
  worktree concedida entram no sinal (casos gr13a a gr13c e o mutante do hook). (2) âncoras e ordem de casos da bancada.
  Menores curados: palavras de ambiente só em posição de comando (`git add .` passa), `stash push -m`, concessões
  calculadas uma vez.
- **metaspec (guard-doctrine):** 5 mutantes que não mordiam (g2, g3, g5b, g8 e a falta do g13) curados; rótulos
  renomeados para `grN`; a KB e o cabeçalho do hook com os tetos.

Declarado: as curas do pre-pr não tiveram uma 9ª passada do refutador (ordem do líder); quem as cobre é a bancada,
com mutante por condição.

## Cura do gr5b-MUT depois da revisão (2026-12-01)

O pré-voo do `ops/pr-finalize.sh` acusou `(gr5b-MUT) … o mutante também vetou (rc=2)`. **Causa medida:** o teto de
30 dias é comparação lexical; em 2026-12-01 o maxd é 2026-12-31 e "2026-12-32" > maxd, então o teto vetava sozinho
e o mutante sem calendário não morria. No dia 1º de mês de 31 dias nenhuma data impossível AAAA-MM-DD cabe na
janela; nos outros dias o caso passava. Defeito do caso (dependente do calendário), não da guarda.

**Cura (só na bancada, `lint-selftest.sh`; a guarda segue com teto 30):** um controle `gr5b-CTL` (cópia do hook com
teto 400 dias e calendário mantido → VETO rc 2) e o mutante `gr5b-MUT` passa a alargar o teto para 400 também, além
de tirar o calendário (→ rc 0). O par difere só no calendário, em qualquer dia do ano. Família `adopter_guard`: 0 falhas.

**Refutador isolado (sonnet, sem o contexto do autor), só sobre o delta:** CONFIRMED, sem defeito bloqueante. Mediu
`date` em dez datas (virada de ano, 1º/02, fim de mês, bissexto): AAAA-MM-32 sempre dentro da janela de 400 dias e
nunca antes de hoje; produção intacta (`git diff HEAD -- .claude/hooks` vazio); sem vazamento de estado. Resíduos
menores declarados: (a) se a bancada atravessar a virada de mês, `_impossivel` vira passado e o caso se mascara uma
vez (janela de segundos); (b) a âncora do teto no mutante não tem grep próprio — o grep do controle cobre a mesma
linha de texto, e o buraco só abre se as duas cópias divergirem.
