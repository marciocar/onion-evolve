---
branch: chore/reviewer-pin-298
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: bccbae0dbbe831c0a4ffc7597f2c35df736a7dc3c93ff9df879242425860e010
reviewed_code_sha256: fd2b30763669ac73c58daa712c0cc947d243e40de0bba9fa0b9e424cc0fd6f75
reviewed_head: 3d516e918a261f476e7fcd0b96b23552d850eb4a
findings_total: 5
findings_real: 5
findings_blocking: 0
tokens: 138741
duration_min: 4
findings_fixed: 2
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "subagente general-purpose sem o contexto do autor, só leitura, mandato de refutar"
nota: "duas passadas: a primeira no 8ce29c057, a segunda só no comentário corrigido"
---

# Passada adversarial: `chore/reviewer-pin-298`

## O que muda

Os dois usos da action do revisor automático de PR sobem da v1.0.290 para a v1.0.298, com o comentário do que mudou.
Decisão do maestro em 26/12: «pode subir o revisor» (SAC-1660).

## Achados

1. O comentário creditava a parada segura só ao #2139; ela nasceu no #2132. Curado.
2. O comentário omitia o #2131, que sobe dependências com aviso de segurança. Curado.
3. O CI não roda hoje com nenhum dos pinos: a conta do GitHub Actions está travada por cobrança. Limite.
4. Um `index.lock` deixado por uma tentativa morta agora para a segunda; o passo é tolerante a falha. Limite.
5. A main da action tem correções ainda sem release. Limite: sobe na próxima.

Conferido na fonte: a tag aponta para o commit fixado, o `action.yml` da raiz é o mesmo blob nas duas versões, e as
entradas e saídas usadas aqui existem.

## Mutantes

Não se aplica: nenhum código da casa mudou.

## Limites declarados

- A execução real da action nesta versão não foi medida. A prova é o PR seguinte, com o Actions de volta.
