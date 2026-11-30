---
branch: feat/sac-599-escalation-ladder
pr: pendente
date: 2026-11-30
reviewed_diff_sha256: 587e33fd83f8803e3e6860417a4b644fe1f8a022c6f474936980f870ac6021b3
reviewed_code_sha256: ba343a9ad0a4dd5a5ece1f9196767a42bf9e953d85b95b4e69c59cc369d52edc
findings_total: 25
findings_real: 21
findings_blocking: 4
tokens: 411203
duration_min: 12
findings_fixed: 11
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Agente refutador separado (general-purpose), só leitura, sem o contexto da conversa, com mandato de refutar; não escreveu o código. 1ª passada: REPROVA com 3 bloqueantes. 2ª passada, sobre as curas: REPROVA com 1 bloqueante (o hook aceitava o texto do comando da sessão nova). 3ª passada, sobre essas curas: APROVA, com 6 ressalvas declaradas (achados 19 a 25)."
nota: "tokens e duration_min somam as três passadas (145380 + 144317 + 121506; 4 + 5 + 3 min, relógio do harness). PR encadeado sobre o #1801 (SAC-584). Depois da 3ª passada, só uma mudança de forma: o marcador (core-only) da REGRA 100 foi para a linha que cita ops/session-open.sh (o lint do pr-finalize apontou), e a string do comando é a mesma. Rebase depois do squash do #1801 na main: o diff da escada contra a origin/main é IDÊNTICO ao revisado (o diff normalizado, sem index e @@, dá o mesmo sha256 6dfc2b9235f5 nos dois), por isso o carimbo volta a pendente sem nova passada. Toca guarda (.claude/hooks/, lint-selftest.sh): o merge é do maestro."
---

# Passada adversarial: `feat/sac-599-escalation-ladder`

## O que muda

Card SAC-599, filho do SAC-584. Palavra do maestro: «faça isso ser maquinaria também e não sorte».

O despachante ganha uma escada de escalada determinística. Cada card pronto da sessão que roda o pulso desce os
degraus por ordem de prioridade, e quem decide primeiro é a carga:

1. vaga de agente própria livre → `DESPACHAR`, já com o card de maior prioridade;
2. o card é de uma sessão par ociosa (ofertado a ela, ou com o rótulo dela) → `ESCALATE_PEER`, com a mensagem pronta;
3. nenhuma par, card P1 ou P2, sessões abaixo do teto → `ESCALATE_NEW_SESSION`, com o comando medido;
4. o resto (carga ≥ 12, teto, vaga não medida, card abaixo de P2) → `ESCALATE_WAIT`, com a causa.

Os degraus 2 e 3 saem no topo, vão ao carimbo, e o hook de fim de turno os cobra:

- o 2, pela mensagem à par;
- o 3, pela sessão medida no tmux;
- os dois, alternativamente, pelo registro no card.

## Achados do refutador

### 1ª passada: REPROVA

1. **B1: o comando do degrau 3 falhava** (`--dir` só vale com `--resume`), e o hook aceitava o texto. Real, bloqueava.
   Curado em duas etapas: o comando medido em ensaio, depois o hook medindo a sessão (achado 12).
2. **B2: despacho duplicado.** O card ofertado à par ociosa era despachado também pela vaga desta sessão. Real,
   bloqueava. Curado: card ofertado a uma par vai a ela, nunca ao degrau 1 desta sessão. Bancada: (L1b).
3. **B3: a escada ignorava a sessão PARKED e tratava vaga não medida como cheia.** Real, bloqueava. Curado.
   Bancada: (L5) e (L6).
4. **SendMessage por igualdade exata** (o `[ref]` e a par sem nome). Real. Curado: aceita `nome [ref]`, e a par sem
   nome é excluída.
5. **O abridor casava por substring.** Real. Superado pelo achado 12.
6. **A exigência se repete a cada batida enquanto o card não muda de estado.** Real, baixo. Não curado. Limite
   declarado: o registro no card cumpre, e o teto anti-laço segura.
7. **O relatório dizia «nenhum degrau» quando não mediu.** Real. Curado (`ladder_note`).
8. **Uma prioridade fora de inteiro cai em silêncio para 0.** Plausível, baixo. Não curado.
9. **O `inter_sessions` com /proc sem os pids vale 0.** É de antes do diff. Declarado.
10. **Faltavam casos: par em drenagem, sessão própria PARKED, vaga não medida e mensagem a outra sessão.** Real.
    Curado: (L5), (L6), (L7) e (e2b).

### 2ª passada: REPROVA

11. **A1: o ensaio do abridor (`--dry-run`, rc 0) e um `echo` cumpriam o degrau 3.** Real, bloqueava. Curado.
12. **O hook mede a sessão no tmux** (`tmux -L <alvo> has-session`), nunca o texto. Bancada: (e3) e (e3b).
13. **A2: o comando não tinha `--no-attach`, nem `git fetch`, nem reuso da worktree.** Real. Curado.
14. **A3: a vaga própria ia ao card na ordem do backlog,** e um P4 tomava a vaga do P1. Real. Curado. Bancada: (L8).
15. **A4: a causa da espera era falsa quando a par estava em drenagem.** Real, baixo. Curado. Bancada: (L7).
16. **A5: o degrau 1 da escada é quase código morto.** Real, baixo. Não curado: ele só confirma o DESPACHAR da oferta.
17. **A6: o repasse à par se repete a cada batida, mesmo com vaga própria.** Real, baixo. Declarado: o card é da par.
18. **A7/A8: o (L5) era vácuo,** sem card `[gamma]; o destinatário `uds:` não casa. Real, baixo. O (L5) foi curado com
    o SAC-913; o `uds:` fica declarado.

### 3ª passada: APROVA

As quatro curas fecham. Ficam estas ressalvas, nenhuma bloqueante, declaradas e não curadas:

19. **O registro no card (`_noted`) ainda se cumpre pelo texto** (`echo tm.sh comment.add <card>`) e não exclui chamada
    que falhou. Média. A classe é de antes deste diff (o DESPACHAR do #1801 usa a mesma forma). Gatilho: o próximo PR
    que tocar o hook.
20. **Card ofertado a uma par em drenagem espera enquanto ela drena:** a oferta não filtra a drenagem. Média,
    plausível. A causa agora é dita (achado 15).
21. **O hook pode estourar o teto de 15 s:** são 5 s de `has-session` por escalada, e o tmux pode pendurar. Baixa.
22. **O hook usa `-t <nome>`, e o abridor usa `-t =<nome>` e consulta também o servidor default.** Baixa.
23. **A worktree reaproveitada não é atualizada pelo `git fetch`.** Baixa.
24. **O `_i not in failed` do SendMessage não tem mutante próprio.** Baixa.
25. **(L5) e (L7) têm metade não provada pelo mutante** (o texto «suspensa»; o SAC-909 sob o mutante). Baixa.

## Bancada

Cada caso roda contra a cópia limpa e contra um mutante que tem de reprovar.

- `baton_pulse`: (L1) a (L8) e (L1b). O mutante do (L1) pula do degrau 1 para o 3.
- `baton_stop_guard`: (e1), (e2), (e2b), (e3) e (e3b).
- Últimas rodadas: 272 de 272.

## Catraca

O PR toca `.claude/hooks/` e `.claude/validation/lint-selftest.sh` (linhas de `_guard_paths`). O merge é do maestro.
