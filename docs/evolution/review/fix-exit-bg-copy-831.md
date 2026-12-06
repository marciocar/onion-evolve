---
branch: fix/exit-bg-copy-831
pr: 1852
date: 2026-12-06
reviewed_diff_sha256: 0b8f8d1535c5d9b5f46f58062ba89d3d7f91b2ecdd4c56ca171b67b3c455b78f
reviewed_code_sha256: 8e4e2e2b64eed3cf905396a3c3261f744c1b7964462b63236c14a8350f8ae094
reviewed_head: d16042d87
findings_total: 17
findings_real: 15
findings_blocking: 1
tokens: 341183
duration_min: 19
findings_fixed: 12
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: 3 refutadores isolados (general-purpose), cada um com o diff e sem a conclusão do autor
nota: >-
  Três refutadores isolados, só leitura: um no abridor (B), um no drain (A) e um na cabeça com as curas,
  que depois conferiu a cura dele em 6b58ff329 e aprovou. O achado que bloqueava foi do terceiro: o
  claude rm encadeado na receita da cópia pode apagar a worktree da sessão antes da reabertura. Ele saiu
  da cadeia. O terceiro conferiu ainda a marca core-only da REGRA 100 em d16042d87 (aprovou). Tokens e duração
  somam os três, com os retornos do terceiro.
---

# Passada adversarial: `fix/exit-bg-copy-831`

## O que muda

- `ops/session-open.sh`: com `--resume <id>`, a sessão de fundo viva no checkout que é cópia (fork-of) do id pedido
  recusa com `claude stop <cópia> && bash ops/session-open.sh <nome> --resume <id>`. O `claude rm` fica como passo
  opcional, fora da cadeia. Nada é executado.
- `.claude/utils/orchestration/restart-drain.sh`: com agente em voo, o bloco «⏹ antes do /exit» sai antes do `▶`
  e no bilhete, com um `TaskStop <id>` por agente para a sessão principal rodar.
- `.claude/commands/meta/restart.md`: passo 5 novo e `TaskStop` no `allowed-tools`.

## Achados

1. (bloqueia, curado) O `claude rm` encadeado antes da reabertura pode apagar a worktree da sessão: a ajuda diz
   «delete its worktree». Ele saiu da cadeia, porque depois do `stop` a cópia já não barra.
2. (curado) A receita reabria a origem sem avisar que os turnos escritos na cópia depois do fork ficam nela.
   Agora ela avisa e dá o `claude attach <cópia>`.
3. (curado) O texto dizia como fato que o `rm` guarda a conversa, contra o «não medido» do doc. A redação foi alinhada.
4. (curado) O rc 2 do fork-of era dito «transcript ilegível». Também pode ser cópia ainda sem mensagem herdada.
5. (curado) O id curto entrava na receita sem validação. Fora da forma de id, vale o sessionId.
6. (curado) A cura do drain no modo de fundo encadeava dois `stop`. Agora usa a receita base.
7. (curado) O id de agente de Workflow (`<run>/<id>`) ia cru para o `TaskStop`. Agora é dito à parte.
8. (curado) O bloco aparecia no fundo nativo, onde não há `/exit`. Saiu, com caso (g3).
9. (curado) O ramo «agentes NÃO MEDIDOS» não tinha caso. Ganhou o caso (g4).
10. (curado) Que o `TaskStop` aceite o id do bilhete não estava medido. **Medido em 2026-12-06**: ele reconhece o id
    do `agent-<id>.jsonl`, e só a sessão principal, o usuário ou o próprio agente o param.
11. (curado) Faltava crase no `<cópia>` do bilhete.
12. (curado) «o claude stop leva os agentes junto» era afirmado sem rótulo. Agora é dito como inferência.

## Mutantes

- (w12) `copy_of_resume "${s}"; frc=$?` → `frc=1`: cai na recusa genérica com o id da cópia e o caso cai.
- (w13) o `fork-of` de `copy_of_resume` → `true`: a origem alheia vira cópia e o caso cai.
- (w) `[ "${frc}" -eq 0 ] || continue` → `continue`: abre o ensaio e o caso cai.
- (g2) e (g3) na condição `MODE != 'bg' and agents_measured and live`; (g4) no `elif` dos não medidos. Os três mordem.
- Bancada: `session_open` 151 ✓ e `restart_drain` 55 ✓ na cabeça anterior à cura do rm. Na cabeça final, o resultado
  vai no PR.

## Limites declarados

- Que o `claude stop` tire o pid da cópia da lista é inferência. Medido: a regra única conta fundo sem pid como morta.
  Ensaio com a lista sem pid: o abridor reabre o id pedido.
- Sem `--resume` (id pelo nome), a cópia no checkout ainda cai na recusa genérica. Isso está declarado no cabeçalho.
- O recuo da regex do id curto e o ramo do agente de Workflow não têm caso.
- O modo `unknown` imprime o bloco mesmo que a sessão possa estar no fundo. É inofensivo.
- Não medido: o `TaskStop` da sessão principal parar o agente e o `/exit` seguinte fechar sem cópia.
