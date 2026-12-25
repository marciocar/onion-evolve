---
branch: fix/sac-880-agent-tmp-contract
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 34f2cabbcfe48da2b0d77173e7964925f0768381ea97e3c79474baeb7902815b
reviewed_code_sha256: db4d79ceb5e59cbfe12ade30f58109a17b907917ccd70f90b7589e81c3d6788b
reviewed_head: eed31c37b1826887c449dce6b2c3efc1a1bfc813
findings_total: 2
findings_real: 2
findings_blocking: 2
tokens: 92476
duration_min: 2
findings_fixed: 2
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em duas passadas: o texto inteiro (REPROVADO, 2 bloqueantes) e o delta da cura (APROVADO)"
nota: "as passadas foram no a29c7034 e no eed31c37"
---

# Passada adversarial: `fix/sac-880-agent-tmp-contract`

## O que muda

Um subagente apagou arquivos de outra sessão em `/tmp`. Os três contratos de agente (o trecho que se cola no brief do revisor, o passo 6 do
`/engineer:pr` e o preâmbulo do agente de execução) passam a dizer: só apaga o que criou, ou o que um agente chamado por ele relatou ter
deixado, pelo caminho literal do `mktemp -d`; na dúvida, deixa e relata. A cópia fica limitada a 200 MB. Só texto: nenhuma guarda muda.

## Achados

1. **(bloqueia, curado)** O preâmbulo passava a admitir `rm -rf` de caminho literal, que pede aprovação no modo padrão e prende o agente em segundo
   plano. Agora avisa disso e manda deixar e relatar na dúvida.
2. **(bloqueia, curado)** «Só o que você criou» contradizia «para quem o chamou apagar»: a sobra ficava sem dono. Agora há exceção para o caminho
   relatado pelo agente chamado.

## Mutantes

Nenhum: o PR só muda texto que um agente lê. O `agent-brief.sh`, que copia o preâmbulo, rodou com rc 0 e achou as âncoras.

## Limites declarados

- É instrução, não trava: um agente ainda pode desobedecer. A guarda que barraria o `rm` espera a palavra do maestro.
- O teto de 200 MB vem do que as cópias de leitores ocuparam em 25/12 (cerca de 5 GB em sete pastas), não de uma medida de necessidade.
