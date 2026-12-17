---
branch: fix/sac-1434-early-close-scripts
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: PREENCHA
findings_real: PREENCHA
findings_blocking: PREENCHA
tokens: PREENCHA
duration_min: PREENCHA
findings_fixed: PREENCHA
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: ""
---

# Passada adversarial: `fix/sac-1434-early-close-scripts`

> Os campos `PREENCHA` do frontmatter e a seção «Achados» são da passada isolada, que o core conduz.
> `reviewed_diff_sha256: pendente` fica: o pr-finalize carimba.

## O que muda

A guarda do leitor que fecha cedo sob pipefail (SAC-1128: `_early_close_scan`, família `shell_pipefail_robustness`)
só olhava a bancada. A MESMA varredura (agora com `--tree`, N arquivos num processo python só: 0,85 s sobre 365
scripts) passa a julgar os scripts rastreados de `.claude/` e `ops/`, fora a bancada, com linha de base por arquivo e
forma que só encolhe (`_early_close_tree_baseline`), juiz `_early_close_tree_judge` (NOVO e FROUXA, rc 0/1/2).

Medido em 17/12 com o detector da casa: 64 sítios armados em 38 arquivos. A lista de 9 arquivos do sinal da
onion-messaging vinha de um grep cru que casava comentários: 6 dos 9 não têm sítio armado.

- **41 curados** por here-string (`leitor … <<< "$var"`); o produtor externo (`git worktree list`, `peers_tsv`,
  `_own_members_tsv`, `_onion_member_paths_list`, `gh api | base64`) vai antes para uma variável. A lista de
  worktrees desta máquina tem 6,6 KB: passa do buffer de escrita do git, então aquele pipe também corria.
- **23 na linha de base**, com o motivo: 10 no `ops/pr-merge-verified.sh` (catraca: PR separado); 6 de valor de uma
  linha (`a2a-accept.sh`, `maestro-ask.sh`, `onion-regen-lib.sh`: uma escrita só, lida inteira antes do veredito);
  2 falsos positivos no `pipe-verdict-check.sh` (o pipe é texto da fixture); 2 em que `role:` é a última linha do
  `onion-version.sh`; e `gpg`, `git ls-remote --symref HEAD` e `iptables` (saída curta escrita em bloco).
- `.claude/hooks/lib/invocation-lines.sh` não tem sítio armado; não foi tocado.
- O mutante da família `member_path` ancorava na forma antiga (`_onion_member_paths_list | awk`); a âncora passou à
  forma nova (`_l="$(_onion_member_paths_list)"` → `_l=""`, o resolvedor que ignora o mapa).

## Prova por sítio curado

Texto de ~200 KB com o acerto na 1ª linha, sob `set -o pipefail`, 30 rodadas por sítio, comparando rc e saída com a
leitura do arquivo: **antes (pipe) 30/30 errados em cada um dos 41 sítios; depois (here-string) 0/30**. Os dois
`grep -m5 '✗'` (kg-decide-seal l.891, kg-drive-project l.97) só fecham cedo com 5 acertos: medidos com 5 linhas ✗.

## Achados

## Mutantes

Na família `shell_pipefail_robustness` (13 casos, 0 falhas na fila):
- caso: um sítio novo num script fora da bancada reprova (`NOVO grep-m em ops/novo.sh`), e a cura com here-string passa;
- (MUT) a varredura da árvore que esquece uma forma (`grep-m`) deixa o caso passar: morta;
- (MUT) a lista de arquivos que perde `ops/` é acusada sobre a árvore real (o passivo de lá sai FROUXA);
- (MUT) sítio do passivo curado sem baixar a linha de base é acusado (FROUXA).
Conferido à mão: reverter a cura do `env-check.sh` sai `NOVO grep-q … l.245`, rc 1.

## Limites declarados

- A varredura é a do SAC-1128, com os mesmos limites: para `head` e `grep` só acusa produtor embutido (printf, echo,
  _emit); produtor externo acima do buffer dele corre e esta guarda não vê.
- O mutante da lista sem `ops/` depende de haver passivo em `ops/` (hoje o do `pr-merge-verified.sh`); quando ele
  zerar, o mutante tem de mudar de âncora.
- As curas não foram exercidas ponta a ponta em todos os consumidores; as famílias da bancada que citam cada
  arquivo tocado rodaram pela fila (lista no PR).
