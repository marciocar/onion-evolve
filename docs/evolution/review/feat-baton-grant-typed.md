---
branch: feat/baton-grant-typed
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: 5c57fdc25939f90780bae28d6273f1bde952360b2fb734b2209eb4ef6733cbfd
reviewed_code_sha256: ae8f40bcd686aca8f8744fc94de0d6e354a791f7dd1bd753920673a0759bb3a3
reviewed_head: 60dc7ed0f
findings_total: 22
findings_real: 20
findings_blocking: 11
findings_fixed: 16
tokens: 214953
duration_min: 34
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose opus (refutador isolado, só leitura e git -C, sem o contexto da conversa), quatro passadas, a última sobre o diff combinado com o SAC-670
nota: "PR de GUARDA e de CATRACA (toca o juiz do MOAT, o hook, o moat-targets.tsv, o settings.json e o pr-merge-verified.sh): o merge é do maestro. Limite declarado: mesmo uid, camada de conformidade, não fronteira; a fronteira é a F0 de D_DELEGATION_CHAIN_AUTONOMY_1202."
---

# Passada: `feat/baton-grant-typed` (SAC-671)

## O que muda
A batuta digitada pelo maestro. «batuta dourada até 18h», «batuta até amanhã 9h» ou «batuta dourada por 4h», como
mensagem inteira (teto de 24 h; sem prazo não concede), fazem o hook UserPromptSubmit (o `userprompt-one-touch-approval.sh`,
estendido em vez de duplicado; motor `.claude/utils/approval/baton_grant.py`) gravar a concessão em
`~/.local/state/onion/baton/grant`, presa à sessão. Enquanto ela vale, o juiz do MOAT deixa passar
`bash ops/pr-merge-verified.sh <N> --maestro --baton` (mais `--keep-branch`, `--sync` e as esperas de CI), com o transcript
provando a frase digitada por humano perto da concessão e o script, a cerca e o motor iguais aos da ponta da main do
remoto. Cada invocação liberada vai ao diário `acts.tsv` antes de passar; sem gravar, fecha. «solta a batuta» ou o prazo
revogam. Com `--baton`, o merge verificado recusa o PR que toca a catraca ou a batuta. A sessão não escreve no estado:
Bash pela linha `deploy path` do tsv (inclusive as pastas-mãe, `$HOME` resolvido e hardlink pela origem) e Write/Edit pelo
`pretooluse-baton-grant-guard.sh` novo. Nó `C_BATON_GRANT_TYPED_MVP_1202` no grafo da cadeia de delegação.

## Achados do refutador
1ª passada (REJECTED):
1. **A sessão digita a frase no próprio painel do tmux** (`tmux send-keys`). Bloqueia. Curado (ver 3ª passada).
2. **Mexer na pasta-mãe do estado escapava** (`mv`/`rm -r`/`ln -s` de `~/.local/state/onion`). Bloqueia. Curado: o juiz
   trata escrita destrutiva num ancestral do estado como escrita nele, e o sinal do hook traz as pastas-mãe (g12).
3. **Hardlink do estado** (`ln grant ~/g`). Real. Curado: o juiz julga a origem do `ln` sem `-s`, e o motor recusa arquivo
   com mais de um link (g14a, g14b).
4. **Uma frase antiga sustentava concessão nova.** Bloqueia combinado. Curado: a entrada de topo tem de nascer a até 120 s
   da concessão (g13).
5. **Com `--maestro`, a batuta mergearia o PR que afrouxa a catraca**, virando escape permanente. Bloqueia. Decisão minha,
   a conservadora: a forma da batuta exige `--baton`, e com ela o script recusa o PR que toca `_ratchet_hits` ou a
   maquinaria da batuta (g15, bt1 a bt3). O resto do gate de guarda o `--maestro` segue pulando: na janela, o diário é o
   registro (sem o rótulo maestro-review no PR).
6. **O diário perdia o merge atrás de um prefixo longo.** Real. Curado: uma linha por invocação liberada, com o que o juiz leu.
7. **Subagentes herdam a batuta** (mesmo `session_id`). Real, não curado: declarado.
8. **O tsv fixa o caminho; o motor segue `XDG_STATE_HOME`.** Real, não curado: declarado (a casa não define a variável).

2ª passada (REJECTED): o tmux por texto não fecha (frase partida, `-H` em hex, buffer); `$HOME` no caminho passava por ser
palavra dinâmica; `local_path: n/a` punha «a» no sinal do hook (defeito antigo, nosso). Curados: o veto passa a ser pelo
ALVO (o próprio painel), o juiz resolve `$HOME` e `$XDG_STATE_HOME` pelo ambiente do hook (g16), e o «n/a» sai do sinal.

3ª passada (REJECTED_AND_FIXED, com as curas que ela pediu): o prefixo do tmux (`send-k`), a cadeia (`set-buffer \; paste-buffer`),
`run-shell`/`source-file` e a resolução vazia do `display-message` passavam. Curados: todos os subcomandos da cadeia, por
prefixo e alias; com a sessão no tmux, `run-shell`, `source-file`, `if-shell`, `command-prompt` e `confirm-before` fecham;
resolução vazia fecha; `tmux` no sinal (g17, g18); e o envio ao painel de outra sessão segue passando (g19).

Passada final (diff combinado com o SAC-670; REJECTED, vira REJECTED_AND_FIXED com o teto declarado, palavra do
refutador): as curas da 3ª fecham as quatro formas; outros subcomandos do tmux (new-window/split-window/display-popup com
comando, set-hook, set com #(…), bind-key, -C) ainda digitam no próprio painel. Decisão: TETO DECLARADO no motor, no juiz,
neste resíduo e no nó do grafo, em vez da lista de permitidos (que arriscaria a operação tmux da casa). O falso positivo
`tmux new-session -s batuta-pulse` foi curado: o texto da frase só pesa quando o tmux digita ou guarda texto. Interação
com o 670: sem conflito (o Stop lê só o texto do assistente; estados irmãos; settings.json sem colisão; `_mpcase` definida
duas vezes, cada família a descarta).

## Limites declarados
- Mesmo uid: camada de CONFORMIDADE, não fronteira de segurança. Um python ou um script em arquivo escreve a concessão e
  forja a entrada do transcript. A fronteira é a F0 de `D_DELEGATION_CHAIN_AUTONOMY_1202` (a sessão na conta onion-agent).
- Injeção por OUTRA sessão no painel desta (tmux de par) é teto: o veto vê só o próprio painel.
- A família TMUX inteira é teto (passada final): new-window/split-window/display-popup com comando, set-hook, set de
  status com #(…), bind-key e o modo de controle -C também digitam no próprio painel. O veto pega as formas óbvias
  (send-keys, paste-buffer, run-shell e afins, em cadeia e por prefixo) e é PEGA-ACIDENTE; a lista de permitidos foi
  descartada por arriscar a operação tmux da casa (o ciclo de reinício abre janela com comando). A fronteira é o fator
  fora de banda do SAC-630 (código de uso único) e a F0.
- O `ops/merge-serial.sh` não entra (não aceita `--maestro` na main; o #1821 traz a palavra por lote).
- O celular pelo Controle Remoto: o `promptSource` dessa entrada não foi medido; se não vier `typed` ou `queued`, o uso é
  negado e diz por quê.

## Bancada
Família `baton_grant` (g1 a g19, cada caso com mutante que morde, salvo g5a, coberto por g5b, e g19, controle) e os casos
bt1 a bt3 na `pr_merge_verified`. O mutante cuja âncora some reprova (o mundo mutante difere do intacto pelas costuras).

## Seção do SAC-670 (agrupado neste PR)
A branch `feat/stop-merge-command-precheck` entra por merge, a pedido do core: um PR só para os dois cards. O hook de Stop
`.claude/hooks/stop-merge-command-precheck.sh` faz o comando de merge que a sessão entrega ao maestro
(`pr-merge-verified.sh N --maestro`) só fechar o turno com o `ops/pr-ready.sh N` PRONTO medido no mesmo turno. A passada
adversarial dele, com refutador isolado próprio em duas passadas, está em
`docs/evolution/review/feat-stop-merge-command-precheck.md` (REPROVADO_E_CURADO, 13 achados, 11 curados). A passada final
deste PR julgou o diff COMBINADO (ver abaixo). Encaixe entre os dois: com a batuta, a sessão roda ela mesma o
`--maestro --baton`; sem ela, o comando vai ao maestro e a guarda do 670 exige o pr-ready antes.
