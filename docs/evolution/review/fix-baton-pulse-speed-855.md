---
branch: fix/baton-pulse-speed-855
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: ceb9557347474eefdc18f183cba4b1e5dfa6f3cde857601267c47ef3caec6767
reviewed_code_sha256: edb4af272b615560822886bb83000e813eaac90ab9adb29b83fcd06c7ba1b412
reviewed_head: 6aa1deb89
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 100032
duration_min: 6
findings_fixed: 4
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: code-reviewer (agente novo, só o diff, sem a conclusão do autor)
nota: "quatro passadas do mesmo refutador isolado: 1ce803e79 (6 achados), 4861ae280 (1: a cura do 3 deixava o Python órfão), 3f44a3960 (nenhum; corrigir a atribuição do comentário), 6aa1deb89 (só comentário, nenhum)"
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

## Mutantes

- (af2): ignorar a chave (tamanho, mtime_ns) devolve o parse velho e reprova.
- (m) do ciclo: o pré-filtro com `return True` cala a worktree velha e suja, e reprova.
- `trap` sem o kill: sobra o censo órfão; só com o `kill` do bash, sobra o Python (medido à mão, matando só o pid do pulso, fora da bancada).

## Limites declarados

- Achados 2, 5 e 6 (acima).
- A worktree velha e limpa cujo critério falharia não vira mais CYCLE_UNMEASURED.
- A fila de PRs e o teto do Linear seguem em série no fim do pulso: as guardas pr-queue (i) e linear-archive (f) exigem a chamada na linha final.
