---
branch: feat/kg-366-peer-impasse-via-core
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 3087060833e0aab847d418f4b817c9eb52bd1b43d02bbe79cbe4d40509e3b252
reviewed_code_sha256: cd2381cc56465afa8ad40a46ccb3b92947ea1bd7d542a52bca82ac02ce63bb26
reviewed_head: 916dde4de
findings_total: 8
findings_real: 7
findings_blocking: 1
tokens: 60000
duration_min: 17
findings_fixed: 2
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: refutador isolado (opus, agente kg366-refuter), duas passadas: o branch inteiro em aa1baac7f e o delta aa1baac7f..916dde4de
nota: "tokens e minutos aproximados, declarados pelo refutador (45k e 12 min na 1ª passada; 15k e 5 min no delta)"
---

# Passada adversarial: `feat/kg-366-peer-impasse-via-core`

## O que muda

Hook de Stop `stop-peer-impasse-escalation.sh`: quando a resposta leva ao maestro um impasse entre sessões (o par
pediu, esta sessão recusou, e a mensagem pede a palavra do usuário) sem palavra do piso do princípio 6, ele AVISA
(systemMessage, rc 0) para resolver com a sessão. Nunca barra. Palavra do maestro de 22/12: «Combine você com ele,
não me meta nos seus problemas». Bancada `stop_peer_impasse` (30 casos com mutante), registro no settings.json,
princípio 14 do núcleo e nó no grafo de mecanismos.

## Achados

1ª passada (branch inteiro, aa1baac7f), veredito REPROVADO:
- F1 (blocking, CURADO em 916dde4de): o léxico FLOOR calava com «palavra-chave», «tokens» de cota, «hook» e
  «guarda», fora da lista declarada. Agora o FLOOR tem 21 termos, a mesma lista do cabeçalho, conferida termo a termo.
  Caso p5 com mutante.
- F2 (non-blocking, CURADO em 916dde4de): `transcript_path` não-string dava traceback (rc 1); agora sai 0 calado.
  Caso n10 com mutante.
- F3, F4, F5 (non-blocking): limites, abaixo.
- F6: limite já declarado no TETO (sujeito em frase nova).

2ª passada (delta aa1baac7f..916dde4de), veredito APROVADO, 0 blocking:
- D1 e D2 (non-blocking): limites, abaixo.

## Mutantes

Bancada `LC_ALL=C bash .claude/validation/lint-selftest.sh --families stop_peer_impasse` no 916dde4de: 30 passam,
0 falham. Cada caso tem mutante provado pelo `_prove_mutation`. O do p5 reverte a cláusula da chave para
`\bchaves?\b` e o p5 cala. O do n10 tira o `isinstance` e volta o TypeError.

## Limites declarados

Todos no card KG-vps-412:
- F3: o hook re-avisa sobre o texto de um turno anterior quando o turno atual fecha sem texto (o recorte da cauda
  atravessa a fronteira do turno).
- F4: «a sessão atual» e «o colega» casam como par e geram aviso indevido.
- F5: «decida» avisa mesmo quando a decisão foi devolvida ao core.
- D1: piso dito sem a palavra exata da lista («trocar a chave do Linear», «afrouxar a guarda», «baixar a catraca»)
  avisa indevidamente. É só aviso, e a resposta já saiu.
- D2: só a cláusula da chave tem mutante próprio; «hook» e «guarda» não têm caso na bancada.
