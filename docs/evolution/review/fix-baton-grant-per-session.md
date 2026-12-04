---
branch: fix/baton-grant-per-session
pr: pendente
date: 2026-12-04
reviewed_diff_sha256: 410aded35aed7fb1c4fed0682341b287c99053c02b3fe04ea62ca22385535527
reviewed_code_sha256: 3c5ce44339c817c04daf3cde8eba729abb7446296ab6b2edf252693d3c4e64b6
reviewed_head: 018252bc7758291c437d45e4b9c3757b7dde3ced
findings_total: 9
findings_real: 9
findings_blocking: 0
tokens: 535935
duration_min: 90
findings_fixed: 8
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: subagente refutador isolado (só leitura, mktemp -d), 3 passadas
nota: "Três passadas do mesmo refutador isolado: a 1ª sobre 906abe4a4 (5 achados, nenhum bloqueante), a 2ª sobre a45d3cbb1 (3 achados, nenhum bloqueante) e a 3ª sobre 018252bc7 (APROVA, 1 achado menor declarado como limite). tokens somam os três relatórios do subagente; duration_min é a soma aproximada das três passadas."
---

# Passada adversarial: `fix/baton-grant-per-session`

## O que muda

SAC-721. A concessão da batuta morava num arquivo único da máquina (`~/.local/state/onion/baton/grant`). Em
03/12, às 19:11 UTC, a frase digitada na sessão do hub (outro repo, outra conta do Claude, mesmo usuário Unix)
sobrescreveu a do core, e o merge do #1828 foi negado com «a batuta está com outra sessão». O motor
`.claude/utils/approval/baton_grant.py` passa a gravar uma concessão por sessão, em `grants/<session_id>.json`:

- uma sessão conceder não apaga a de outra;
- «solta a batuta» revoga só a da própria sessão, e também o legado se ele for dela;
- o veto do MOAT segue conferindo no transcript da sessão que usa (`transcript_human`, sem mudança), e o
  `session_id` de dentro do arquivo tem de bater com o do nome;
- o legado `grant` segue LIDO como a concessão da sessão que ele nomeia, sem cópia. Ele se dissolve quando a
  sessão dona concede de novo ou revoga, ou quando vence (o hook poda os vencidos).

Mercado (pesquisa leve): o sudo guarda por padrão um timestamp por sessão de terminal (`timestamp_type=tty`,
sudoers_timestamp(5)), e o Kubernetes tem um Lease por nó. A chave por sessão é o padrão consolidado.

## Achados

1ª passada (906abe4a4):
1. Importante: a poda lia o arquivo e depois apagava, e podia levar a concessão que outra sessão regravou no meio. **Curado**: a poda confere inode e mtime antes de apagar (g30).
2. Menor: o temporário abria sem `O_EXCL|O_NOFOLLOW` e seguia symlink. **Curado** (g31).
3. Menor: convivência com o motor antigo, que ainda revoga o legado de outra sessão e não apaga o `grants/<sid>.json`. **Curado em parte**: o comentário nomeia os dois casos; o hook novo derruba o `grants/<sid>.json` quando o legado da mesma sessão é mais novo (g29). O resto virou limite.
4. Menor: faltava caso para a pasta `grants/` como symlink. **Curado** (g26).
5. Menor: os casos de guarda usavam o literal `${ST}/grant`, e estreitar a linha do tsv passaria. **Curado** (g27 e g28).

2ª passada (a45d3cbb1):
6. Importante (honestidade): o comentário prometia cobrir «solta a batuta» no motor antigo, e a regra só cobre a reconcessão. **Curado**: o comentário diz que isso é resíduo conhecido.
7. Menor: a cura da poda não tinha caso. **Curado** (g30).
8. Menor: a cura do temporário não tinha caso. **Curado** (g31).

3ª passada (018252bc7): APROVA.
9. Menor: o g31 não força a corrida entre o `unlink` e o `open`, então tirar só as flags passaria. **Limite** (abaixo).

## Mutantes

Família `baton_grant` do `lint-selftest.sh`: 68 casos, cada caso novo com mutante que morde. Os novos são g20 (duas
sessões concedem sem se apagar), g21 (revogação só da própria), g22 (legado só para a sessão que ele nomeia), g23
(«solta» leva o legado da própria), g24 (o legado de outra sobrevive), g25 (a concessão nova dissolve o legado desta
e a poda leva só os vencidos), g26 a g31 (os do refutador). Com a vizinha `moat_gate`: 500/0 com
`ONION_LOAD_PRIORITY=P2`.

## Limites declarados

- «solta a batuta» digitada numa sessão que roda o motor ANTIGO não apaga o `grants/<sid>.json` que o motor novo
  gravou para ela. Sem um marcador que o motor antigo respeite, não há cura em código. Enquanto o checkout roda o
  motor antigo, o veto do MOAT fecha; o risco é voltar ao motor novo dentro do prazo. Some quando não houver motor
  antigo no checkout do core.
- O motor antigo de OUTRA sessão (adotante ainda não atualizado) ainda grava e apaga o `grant` legado. Ele pode tirar
  a concessão LEGADA de uma sessão que não reconcedeu no motor novo (falha fechada).
- O g31 não força a corrida entre o `unlink(tmp)` e o `os.open`. A cura das flags só pesa se alguém plantar o link
  nesse intervalo, e isso exige quem já escreve no estado, fora do modelo de ameaça.
- Teto herdado: mesmo uid é camada de conformidade, não fronteira de segurança (a F0 segue sendo a fronteira).
- Não incluído: a sugestão do card de só conceder em repo com `ops/pr-merge-verified.sh` (escopo por repo). A chave
  por sessão já resolve a colisão medida; o escopo por repo fica para decisão do maestro.
