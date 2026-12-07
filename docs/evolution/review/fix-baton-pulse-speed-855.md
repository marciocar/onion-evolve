---
branch: fix/baton-pulse-speed-855
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: 1f3986bc16c9a8228960917bd1fa6e016b80d04875f006c8dd33d9407decc953
reviewed_code_sha256: bde186c8c0e04b690aa115ad515e2544610e1640532c7be4eebb1d4daf65b36d
reviewed_head: d0435009f
findings_total: 19
findings_real: 19
findings_blocking: 0
tokens: 209883
duration_min: 31
findings_fixed: 15
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: code-reviewer (agente novo, só o diff, sem a conclusão do autor)
nota: "duas rodadas. 1ª: quatro passadas do refutador isolado (1ce803e79 a 6aa1deb89), 7 achados. 2ª: o fan-in dos 4 revisores do pré-PR (9 achados) curado em be82f0d5c, e três passadas do mesmo refutador isolado no delta: be82f0d5c (3 achados), 0c9fe12bc (2), d0435009f (nenhum). tokens e minutos somam as passadas do refutador; os 4 revisores do pré-PR rodaram na sessão do líder e não estão contados"
---

# Passada adversarial: `fix/baton-pulse-speed-855`

## O que muda

O pulso da batuta (`baton-pulse.sh`) cai de ~195 s para ~40 s:
- o parse dos transcripts de subagente ganha cache entre batidas, versionado pelo sha do medidor;
- a varredura da trava do ciclo roda com paralelismo limitado e um pré-filtro de idade e sujeira;
- as medidas git por worktree do `decide-census.sh` vêm em paralelo, e o censo roda junto com as seções de shell.

Bancada: casos (af2) e (m) com mutante; os mutantes (l), (m), (o), (q) e (ac) foram re-ancorados.

## Achados

1. **`index.lock` alheio.** O pré-filtro rodava `git status` sem `--no-optional-locks`, ao contrário do critério. **Curado** em 4861ae280.
2. **Teto de 90 s.** O teto não limita o tempo total do processo: um worker em voo pode somar até ~50 s depois dele (antes, ~30 s). **Limite**: a medida segue certa.
3. **Censo órfão.** O censo em segundo plano ficava órfão quando o pulso era interrompido. **Curado**: o `trap` mata o `DC_PID`, zerado depois do `wait`.
4. **Python antigo.** O `cancel_futures` exige Python 3.9 ou mais novo. **Curado**: o `TypeError` cai no `shutdown` simples.
5. **Cache disputado.** Dois pulsos de versões diferentes no mesmo `state_dir` apagam o cache um do outro. **Limite**: só perde o ganho, nunca dá resultado errado.
6. **Acerto do cache sem catraca.** A bancada não prova que o cache acerta. **Limite**: o acerto é medido no uso (2.980 agentes idênticos com e sem cache; 37–44 s quente contra 88 s frio).

7. **Python órfão.** A cura do 3 matava só o bash do censo, e o Python dele ficava órfão. Apontado na re-revisão e medido pelo autor (VIVO depois do kill). **Curado** em 3f44a3960: o `pkill -TERM -P` vem antes do `kill`; medido, bash e Python morrem.

## 2ª rodada: o fan-in dos 4 revisores do pré-PR e o refutador no delta

Os 4 revisores do pré-PR (sessão do líder) trouxeram 9 pontos, nenhum bloqueante; todos curados em be82f0d5c:
8. **Carga com o censo ao lado.** A carga e o lease se medem antes de lançar o censo em fundo. **Curado.**
9. **Ctrl-C.** Pedido: trap em INT e TERM. Medido antes de curar: o EXIT já colhia o censo e o Python dele nos dois sinais (rc 130 e 143, nada vivo). **Curado** mesmo assim, de forma explícita (ver 18).
10. **Cache corrompido.** Entrada sem as chaves que a classe lê relê o transcript; arquivo truncado também. **Curado**, caso (af3).
11. **Versão do cache.** Caso (af4): cache de outra versão do medidor relê. **Curado.**
12. **O cache acerta de fato e o desligar não é calado.** Linha «cache do parse: N/M acertos» ou «desligado (…)», caso (af5). **Curado.**
13. **Ordem estável.** Caso (n) do cycle_classify: 3+ worktrees avisadas, critério lento invertido, mutante por `as_completed`. **Curado.**
14. **rc do censo em fundo.** Caso (af6): censo falso com rc 3 sem `BATON_DECIDE_TSV`, mutante sem o `wait`. **Curado.**
15. **Docs.** `baton.md` (cache do parse na Fase 2, pré-filtro na trava do ciclo, «não lê transcript» corrigido) e o cabeçalho do medidor (grava o `agent-parse-cache.json`; 196 s). **Curado.**
16. **Limites pedidos no resíduo.** Declarados abaixo.

O refutador isolado, no delta das curas:
17. **Tipo das chaves.** A chave presente com tipo errado (`"cmd": 5`, `"mtime": "x"`) ainda derrubava. **Curado** em 0c9fe12bc (casos af3b e af3c).
18. **Ctrl-C virava exit 130 comum.** Quem chama o pulso num laço não via a morte por sinal. **Curado** em 0c9fe12bc: INT/TERM limpam, desarmam o EXIT e re-levantam o sinal (medido por Popen: returncode -2 e -15, censo e Python mortos).
19. **Mutantes faltando.** A leitura do cache truncado (af3b, mutante no `except`) e a conferência de tipo (af3c). **Curado** em 0c9fe12bc e d0435009f. Ainda nesta passada: o (n) compara o caminho real (`pwd -P`, para `/tmp` que é link) e o comentário do trap segue o código.

## Mutantes

- (af2): ignorar a chave (tamanho, mtime_ns) devolve o parse velho e reprova.
- (af3), (af3b), (af3c), (af4), (af5), (af6) e o (n) do ciclo: um mutante cada, descritos na 2ª rodada.
- (m) do ciclo: o pré-filtro com `return True` cala a worktree velha e suja, e reprova.
- `trap` sem o kill: sobra o censo órfão; só com o `kill` do bash, sobra o Python (medido à mão, matando só o pid do pulso, fora da bancada).

## Limites declarados

- O excedente depois do teto de 90 s: as threads do pool não são daemon, então um worker em voo termina depois do teto (até ~50 s, achado 2).
- A contagem «N worktree(s) NÃO medida(s)» é aproximada: conta da primeira atrasada até o fim, inclusive as que o pré-filtro pularia.
- O cache não vê uma reescrita do transcript com o mesmo tamanho e o mesmo mtime em nanossegundos.
- A migração de `cyc_gone` para `cyc_skip`: a worktree velha e limpa que antes saía «já na base» ou «por idade» agora sai «sem rodar o critério (pré-filtro)»; o total fora do aviso é o mesmo, a partição muda.
- A bancada local rodou só as duas famílias (baton_pulse 250 ✓; baton_pulse + cycle_classify 274 ✓); a bancada inteira fica com o CI hospedado.

- Achados 2, 5 e 6 (acima).
- A worktree velha e limpa cujo critério falharia não vira mais CYCLE_UNMEASURED.
- A fila de PRs e o teto do Linear seguem em série no fim do pulso: as guardas pr-queue (i) e linear-archive (f) exigem a chamada na linha final.
