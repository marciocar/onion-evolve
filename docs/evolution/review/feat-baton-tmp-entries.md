---
branch: feat/baton-tmp-entries
pr: pendente
date: 2026-12-30
reviewed_diff_sha256: dff31b0ea8f8f7620fdc54d874f5d0757fbd8c47397d86f42398975c8ca106b6
reviewed_code_sha256: 5af1f279fbc534c188e1b5660b00fcade83afbd0c430f34de1689005c56ec6bc
reviewed_head: 35d4da038731b2e81ed378a607a67a3e3a3361c8
findings_total: 17
findings_real: 17
findings_blocking: 3
tokens: 0
duration_min: 15
findings_fixed: 14
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "três passadas da mesma leitora isolada, com mandato de refutar"
nota: "tokens: 0 = não medido. duration_min é a soma aproximada das três passadas."
---

# Passada adversarial: `feat/baton-tmp-entries`

## O que muda

A batida conta também os arquivos e pastas dos rascunhos e das sobras do `/tmp`, na mesma varredura do tamanho, e mede os rascunhos em `<raiz>/s/<id>`.

## Rodada 1: REPROVADO, 10 achados

1. (blocking) O censo não via os rascunhos em `s/<id>` e dizia OK. Curado: cada `s/*` é mais uma raiz, com a dona «não identificada».
2. (blocking) `BATON_ENTRIES_LIMIT` não saía na lista de overrides ativos. Curado.
3. (blocking) Duas garantias não tinham caso: a leitura parcial não apaga aviso provado, e a chave do aviso é própria. Curado.
4. Cache com número quebrado derrubava a batida. Curado: mede de novo.
5. Batidas antiga e nova no mesmo estado descartam o cache uma da outra. Limite declarado.
6. Medida parcial que já passa do limite é descartada. Limite declarado.
7. O texto do que fica fora da conta estava incompleto. Curado.
8. «Acima de» no manual, «a partir de» no código. Curado.
9. `250.000` era lido como 250. Curado: sai com rc 2.
10. Três mutantes sem caso. Curado.

## Rodada 2: APROVADO, 6 achados não bloqueantes

1. `s/<id>` com o id inteiro da sessão contava em dobro. Curado.
2. A pasta `s/` que é link era seguida. Curado: vira lacuna dita.
3. A listagem das pastas não olha o prazo. Limite declarado.
4. O aviso mandava a dona apagar, sem dizer quem é a dona. Curado.
5. Outra pasta da raiz de rascunhos fica fora da conta e isso não era dito. Curado: está no aviso e no manual.
6. Quatro mutantes sem caso. Curado.

## Rodada 3 (35d4da038, já sobre a main com o PR 2072): APROVADO, 1 achado não bloqueante

1. O limite do prazo na listagem não estava escrito no repo. Curado aqui, na lista abaixo.

## Mutantes

As famílias `baton_pulse` e `baton_stop_guard` rodaram inteiras na 35d4da038, com rc 0. A leitora rodou 14 casos com os mutantes deles, e todos morreram.

## Limites declarados

- A listagem das pastas não olha o prazo: se a colheita chega antes de ela acabar, nenhuma subpasta se mede nessa batida.
- O limite de 250.000 entradas é provisório: a contagem do dia da partida lenta se perdeu com o `/tmp`.
- Ficam fora da conta: rascunho por projeto de sessão morta, sobra com menos de 6 h, pasta de outro prefixo, outra pasta da raiz de rascunhos, arquivo solto `tmp.*` e a própria pasta da sessão.
- A batida não liga `s/<id>` à sessão dona.
- Batidas antiga e nova na mesma máquina descartam o cache uma da outra.
- Medida parcial que já passa do limite sai como lacuna, não como aviso.
- O aviso só chega a alguém quando a batida roda.
