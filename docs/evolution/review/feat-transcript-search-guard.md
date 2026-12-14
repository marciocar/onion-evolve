---
branch: feat/transcript-search-guard
pr: 1896
date: 2026-12-14
reviewed_diff_sha256: 10f8825b1be8668831244cb34bd83a5ecb3d4932f76d715512fdea97776c224b
reviewed_code_sha256: 4a3ec2d998b0391aebbd62798b0d99ac8a66b86237453ea6c169163b5473b601
reviewed_head: 147a1aea503602413a63d808d4b0d81bdda196e7
findings_total: 11
findings_real: 11
findings_blocking: 3
tokens: 617264
duration_min: 11
findings_fixed: 5
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose fresco, sem o raciocínio do autor; só leitura, mktemp, nice 19, sem bancada), em três passadas: REPROVADO em 14823f174 (2 bloqueios), REPROVADO em 685215622 (1 bloqueio novo, aberto pela cura) APROVADO em d61a56904 e APROVADO em 147a1aea5 (4ª passada: o delta pós-aprovação é só o grafo, o carimbo do ciclo, as projeções e o rebase)"
nota: "PR de GUARDA: muda o .claude/settings.json de todas as sessões. O merge é do team-lead, pela batuta. Pré-voo local e pre-push pulados por carga; o juiz da bancada inteira foi o CI do head."
---

# Passada adversarial: `feat/transcript-search-guard` (SAC-1246)

## O que muda

- **Hook novo** `.claude/hooks/pretooluse-transcript-search-guard.sh` (PreToolUse `Bash|Grep`, `onFailure: block`). Veta
  a busca em massa sem `timeout` sobre `.claude*/projects`, sobre um glob ali dentro e sobre a pasta acima dela (`~/.claude*`
  e a HOME, quando a recursão entra em pasta oculta). Passam: o transcrito único, a auto memory
  (`projects/<proj>/memory/`), a busca com teto e o texto que só cita a forma.
- **`ops/session-transcript.sh by-title`:** `timeout -k 5 ${SESSION_TRANSCRIPT_TIMEOUT:-60} nice -n 19 grep`. O estouro sai
  com rc 2 e nunca diz «nenhuma».
- **Bancada** `run_transcript_search_guard_selftests`: as duas polaridades em `LC_ALL=C`, com mutantes. Também entram
  a REGRA 101 com 15 vetos, o inventário do harness, o bundle do plugin `onion`, a cláusula 8 da `guard-doctrine`, o grafo
  `guard-transcript-search-2026-12` e o `docs/backlog.md`.

## Achados

1ª passada (head 14823f174): REPROVADO, `blocking=2 non_blocking=4`.
1. (blocking) A auto memory em `projects/<proj>/memory/` era vetada como transcrito, e a ferramenta Grep não tinha escape.
   **Curado** em 685215622 (casos p14 e p15).
2. (blocking) A pasta acima de projects (`ugrep -rn x ~/.claude`, `grep -r x ~`) atravessava os transcritos e passava, sem
   estar no teto. **Curado** em 685215622 (v11 e v12).
3. (non-blocking) Formas fora do teto: `rgrep`, `zgrep`, `cat|jq|awk` sobre o glob, `for`, `find -exec sh -c`, `timeout 0`
   e comando em variável. O `timeout 0` (v13) e o `rgrep` (v14) foram **curados**; o resto foi declarado.
4. (non-blocking) `$'…\'…'` derruba o tokenizador para o modo degradado. Declarado.
5. (non-blocking) O teto de 60 s do by-title pode dar rc 2 sob carga. Declarado (`SESSION_TRANSCRIPT_TIMEOUT`).
6. (non-blocking) O lint estava vermelho pela REGRA 56 e pela REGRA 125. Este resíduo e o carimbo do ciclo fecham.

2ª passada (head 685215622): REPROVADO, `blocking=1 non_blocking=2`.
7. (blocking) A cura do B2 vetava `rg -n TODO` com cwd na HOME, e o rg não entra em pasta oculta sem `--hidden`
   (medido). **Curado** em d61a56904: da HOME, rg/ag/ugrep vetam só com `--hidden`, `-.` ou `-uu` (p17 com mutante, v15).
8. (non-blocking) Na pasta-pai, a exclusão explícita (`--exclude-dir=projects`) não é lida. Declarado.
9. (non-blocking) A ferramenta Grep sem `path` numa sessão na HOME veta (NÃO MEDIDO se ela usa `--hidden`). Declarado.

3ª passada (head d61a56904): APROVADO, `blocking=0 non_blocking=1`.
10. (non-blocking) Da HOME, um padrão iniciado por `-` com `.` ou `uu` (`rg -e '-a.b' ~`) é lido como `--hidden`. Declarado.

4ª passada (head 147a1aea5, depois do rebase e da cura do contrato KG-SSOT): APROVADO, `blocking=0 non_blocking=1`.
Nenhum arquivo de código da branch mudou: os blobs do hook, do script, do settings, do manifesto e da doutrina são iguais, e a
família da bancada tem o mesmo sha1 (o `lint-selftest.sh` só mudou pelo rebase, no `_crm` do SAC-1234).
11. (non-blocking) O label do `C_TETO` diz «alvo em variável», mais largo que o cabeçalho: o alvo por atribuição literal
    no próprio comando é vetado (v7). O label diz menos do que a trava faz. Declarado.

## Mutantes

Cada cura tem mutante na bancada: a trava inteira (v1), a ferramenta Grep (g1), o modo degradado sem python3 (n1), o
reconhecimento do `timeout` (p1), o arquivo único (p4), o filtro do padrão (p7), o heredoc (p9), a pasta-pai (v11), o
`timeout 0` (v13), a memória (p14) e o rg da HOME (p17). Os quatro novos de v11, v13, p14 e g1 e o de p17 foram provados à mão
no head (o intacto dá o rc esperado e o mutante dá o oposto). A família rodou inteira pelo team-lead sobre f84a484d1
(34 passaram, 0 falharam, rc 0) e pelo CI em cada head.

## Limites declarados

- **Teto da trava** (cabeçalho do hook e nó `C_TETO_DA_TRAVA_DE_TRANSCRITOS_1214`): script em arquivo, outra linguagem,
  variável de fora da string, `find | xargs grep`, `zgrep`, `git grep`, leitor que não é busca sobre o glob, laço `for`,
  `find -exec sh -c`, `timeout` por arquivo no `-exec`, comando em variável, pasta acima da HOME, aspas ANSI-C com aspa
  escapada, exclusão explícita na pasta-pai, a Grep sem `path` na HOME, `ag` e `ugrep` não medidos, e padrão iniciado
  por `-` com `.` na HOME.
- **O órfão da tarefa de fundo do Claude Code** é do harness: declarado e não consertado (`C_ORFAO_DA_TAREFA_DE_FUNDO_E_DO_HARNESS_1214`).
- **`setsid` DENTRO do `timeout` deixa o neto vivo** (medido: 1 de 2). Por isso o script usa `timeout -k` sem `setsid`,
  ao contrário da proposta do card.
- **O teto da ferramenta é menor que a espera do lease.** O Bash do agente morre aos 600 s e o `load-lease.sh` espera até
  1800 s. Três disparos da família em primeiro plano morreram na fila sem rodar um caso, um deles com load 8.62 e PSI de CPU
  em 68.44%. A bancada rodou pelo team-lead, em fundo.
- **Vagas mortas no registro do lease:** pid 99332 (lint-selftest do autor, encerrado) e pid 235541 (pr-finalize de 01/12),
  os dois marcados «fora da conta».
- **O grafo mudou depois do APROVADO** (contrato KG-SSOT no pr-finalize: testemunho PROD→DEV, locality `pessoa`, label
  curto). Recarimbado pela 4ª passada sobre 147a1aea5, com o hash que a guarda mede no contexto de PR.
- **Pré-voo e pre-push pulados por carga.** O pre-push (lint completo) durou ~25 min com a carga indo de 7.9 a 15.5 e foi
  encerrado. Os pushes seguintes foram `--no-verify`, como checkpoint autorizado pelo team-lead. O juiz foi o CI do head.
- **Erro do autor:** `SELFTEST_FAMILIES` exportada é sobrescrita pelo script, e disparou o lint-selftest inteiro por ~3 min.
  A forma certa é `--families`.
