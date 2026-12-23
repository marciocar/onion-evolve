---
branch: feat/kg-366-peer-impasse-via-core
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 13130d157947fbb3469ae6dac46ae0695bf3bc9de2091a52fcee7886d18463fe
reviewed_code_sha256: c7289d5c9af3c2be8e192009f5998af3b61536b66a3a211a61c78e016bee61b1
reviewed_head: 9982a6128
findings_total: 15
findings_real: 14
findings_blocking: 2
tokens: 60000
duration_min: 17
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: refutador isolado (opus, agente kg366-refuter), duas passadas: o branch inteiro em aa1baac7f e o delta aa1baac7f..916dde4de; depois do rebase, delta-refuter-1223 nos deltas 735f6ac27 e 4a35f2abb; kg366-delta-refuter no delta 4a35f2abb..9982a6128, APROVADO
nota: "tokens e minutos aproximados, declarados pelo refutador (45k e 12 min na 1ª passada; 15k e 5 min no delta); o custo das duas passadas do delta-refuter-1223 e da passada do kg366-delta-refuter não foi medido e não está somado"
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

3ª passada (735f6ac27, os rótulos do grafo encurtados para o teto de 280 do contrato), veredito REPROVADO:
- A1 (blocking, CURADO em 4a35f2abb): a regra 13 perdeu «quem pede confere o papel do outro», a obrigação do caso que
  gerou o card.
- A2 (non-blocking, CURADO em 4a35f2abb): a palavra «escalada» tinha sumido.
- A3 (non-blocking): `docs/backlog.md` defasado; o pr-finalize o regenera.
- A4 (non-blocking): limite, abaixo.

4ª passada (4a35f2abb), veredito APROVADO, 0 blocking, com 1 limite (abaixo). O texto da cura é o proposto pelo próprio
refutador, então a conferência não é independente quanto à redação.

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

Dos deltas do grafo, sem card próprio:
- A4: o `method` do nó do hook cita a bancada rodada em 916dde4de, antes do rebase; o hook é byte a byte o mesmo.
- A linha 13 é o resumo: a regra completa, com os exemplos de impasse e o card único do core, está em
  `P_PEER_IMPASSE_VIA_CORE`.

## Passada do delta 4a35f2abb..9982a6128 (separador sem travessão no conjunto)

O pré-voo reprovou o conjunto com caractere multibyte no hook. A troca pela alternância foi APROVADA: 0 divergências
em 337.561 entradas, igual nos locales C e UTF-8, e o mutante (n2) morre pelo motivo certo. Dois achados, nenhum bloqueante:

- (non-blocking) a causa do ✗ é falso positivo do leitor `shell-locale`: a isenção para regex de Python esquece o
  `split`. A forma antiga já funcionava em `LC_ALL=C`. A cura do leitor sai em card próprio.
- (non-blocking, LIMITE) nenhum caso da família cobre o travessão como separador do sujeito; tirar a alternância não
  reprovaria a bancada. A lacuna já existia antes do delta.
