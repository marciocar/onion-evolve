---
branch: fix/sac-1434-early-close-scripts
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: c1006400f8ae9e4b5563c140419b777e720b0e404d34ea784e4f1e258aa841b6
reviewed_code_sha256: 6c990957b54dbae702e7c1240fce5993ee5f4fb4f8367d9d10b613cdfc4b7269
reviewed_head: 2b5d6e16e
findings_total: 6
findings_real: 6
findings_blocking: 0
tokens: 153650
duration_min: 12
findings_fixed: 2
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose, sem o contexto do autor, mandato de reprovar, só leitura numa cópia mktemp do head 2b5d6e16e)"
nota: "Antes dele, o branch-code-reviewer achou 4 limites na bancada, curados no 2b5d6e16e. Dos 6 achados do refutador, 2 são de texto deste resíduo (curados aqui) e 4 são LIMITE declarados abaixo."
---

# Passada adversarial: `fix/sac-1434-early-close-scripts`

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

O PIPE de cada sítio, medido isolado: texto de ~200 KB com o acerto na 1ª linha, sob `set -o pipefail`, 30 rodadas,
rc e saída comparados com a leitura do arquivo: antes (pipe) 30/30 errados nos 41; depois (here-string) 0/30. Os dois
`grep -m5 '✗'` (kg-decide-seal l.891, kg-drive-project l.97) só fecham cedo com 5 acertos: medidos com 5 linhas ✗.
O que a medida NÃO diz (achado 1 do refutador): o efeito no script depende do contexto dele. Nos dois hooks
(`pretooluse-merge-gate.sh` l.118, `pretooluse-moat-gate.sh` l.223) não há pipefail e o `|| true` esconde o rc: a saída
já saía certa (falso positivo da varredura, cuja isenção do `|| true)` falha com parênteses na regex). Nas atribuições
com `awk … exit` em scripts sem `set -e` (dedicated-branch, pr-ready, merge-serial, sync-main-worktree, session-open,
ownership, member-path) a saída também saía certa e o rc ia fora. O falso negativo real estava nos vereditos
(`env-check.sh` l.245, `grep -Eq` sobre o corpo da API) e nos scripts com `set -e` ou rc lido.

## Achados

Refutador isolado: APROVADO, 6 achados reais, 0 bloqueiam.
1. Este resíduo dizia «antes 30/30 errados» como se fosse o efeito no script; vale para o pipe isolado. CURADO no texto
   acima (a seção da prova separa a medida do pipe do efeito no script).
2. `ops/pr-merge-verified.sh` na linha de base com «catraca: PR separado» é adiamento, não motivo técnico; l.1876 e
   l.2067 são falso positivo (awk dentro de `if`, só sai cedo no caminho que já falha); l.1397 e l.2578 correm mas a
   saída sai certa e o script não tem `-e`. LIMITE: o arquivo espera a palavra do maestro; vai em PR próprio.
3. O mutante 2 (`pvc.mut`) falha com diagnóstico errado numa cópia SÓ LEITURA (o `cp` preserva o modo e o 2º `cp`
   não sobrescreve); no checkout normal passa. E ele muta o script, não a guarda: é caso de polaridade; quem pega a
   remoção do ramo FROUXA é o mutante 1b. LIMITE.
4. O comentário do mutante 1b e os limites deste resíduo citavam só o `pr-merge-verified.sh` como passivo de `ops/`;
   são quatro arquivos. CURADO no texto abaixo; o comentário na bancada fica como está (LIMITE de texto).
5. `pretooluse-moat-gate.sh` l.225: o ramo `else` manteve o pipe (não armado: a varredura não o acusa); inofensivo. LIMITE.
6. A varredura não sabe se o arquivo roda sob pipefail: acusa scripts sem ele (falso positivo, nunca falso negativo).
   Limite herdado do SAC-1128. LIMITE.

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
- O mutante da lista sem `ops/` depende de haver passivo em `ops/` (hoje quatro arquivos: docker-engine-migrate,
  door-published-stamp, egress-uid-fence e pr-merge-verified); quando ele zerar, o mutante tem de mudar de âncora.
- A varredura acusa também scripts que não ligam pipefail (achado 6): o passivo e as curas incluem sítios inofensivos
  no contexto deles; a cura é a mesma e não custa.
- As curas não foram exercidas ponta a ponta em todos os consumidores; as famílias da bancada que citam cada
  arquivo tocado rodaram pela fila (lista no PR).
