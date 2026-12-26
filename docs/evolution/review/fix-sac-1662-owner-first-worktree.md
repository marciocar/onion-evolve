---
branch: fix/sac-1662-owner-first-worktree
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 6e20ad5b5ce945bad4b450988a166240e8ddd9800af11f16a3b2ccc9c16cfae0
reviewed_code_sha256: ae201fd7c90812d06d554b5786cfdc978780691cade2181cd3f77856bcfddfc1
reviewed_head: b91475b93e2d107bb9ce57165fe4ba006b86f312
findings_total: 13
findings_real: 13
findings_blocking: 4
tokens: 389276
duration_min: 17
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente general-purpose sem o contexto do autor, só leitura, mandato de refutar; duas passadas"
nota: "a primeira passada reprovou, a segunda aprovou no d3d415120; o rebase sobre a main manteve os três commits iguais (git range-diff)"
---

# Passada adversarial: `fix/sac-1662-owner-first-worktree`

## O que muda

A sessão registrada como dona de um repo pode criar a primeira pasta de trabalho (worktree) dele, numa forma só,
conferida letra por letra. Antes, a guarda negava esse ato também à dona, e cada pasta virava um comando do maestro.
Todo o resto no checkout principal segue negado. Decisão do maestro em 26/12: «Pode mudar e mesclar» (SAC-1662).

## Achados

Quatro bloqueantes na primeira passada, todos resolvidos:

1. O comando passa a exigir hooks e fsmonitor do repo desligados na criação. Curado.
2. O nome da pasta de destino começa por letra ou dígito. Curado.
3. Nenhuma pasta acima do destino pode ser um repositório. Curado.
4. O subagente da dona segue liberado, como na posse que já existia. Decidido e escrito na doutrina.

Também curados: nomes de ramo que imitam outra referência, protegidos sem distinguir maiúscula, e o motivo na mensagem.

A segunda passada comparou a guarda velha com a nova: 120 concessões e 162 outros comandos, nenhuma diferença.

## Mutantes

As três famílias da guarda: 388 passaram, 0 falharam. Cada exigência nova tem caso, e a maioria tem troca de defeito.

## Limites declarados

- O `filter` do repo com comando relativo roda da árvore nova, e o par de opções não o desliga. Está na doutrina.
- O motivo da mensagem pode aparecer num veto que não é de abertura, e a barra no fim do destino recebe o motivo errado.
- «Nenhum hook roda» foi medido no git 2.43. Reconferir quando o git da VPS subir.
- Quem versiona a própria pasta pessoal é sempre negado.
- Não medido: se o harness envia o identificador do subagente ao hook.
