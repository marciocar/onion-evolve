---
branch: perf/kg-vps-442-family-map-once
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: fbc00658705cb5a5db7add99c77486111741948d964a44bf402af2bcdf62e224
reviewed_code_sha256: 448ba9defbbe7ea27d4b7df567374dee897b6c7bffd01bc103cb139513c00e0d
reviewed_head: 3fe073e5968962bbe74b4f670ec1197a4f473183
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 0
duration_min: 33
findings_fixed: 0
verdict: APPROVED
elenxo: true
reviewer: subagente isolado (family-map-refuter), só leitura sobre cópias
nota: "tokens 0 = não medido; o revisor leu f1df06e4c, e o commit acima é o equivalente depois do rebase"
---

# Passada adversarial: `perf/kg-vps-442-family-map-once`

## O que muda

A seleção da bancada montava o mapa família→arquivo duas vezes. Agora monta uma vez por processo e compila cada
padrão uma vez. A escolha das famílias não muda.

## Achados

- Seleção comparada em 23 conjuntos de arquivos, entre a árvore da main e a mesma árvore com o motor novo: saída,
  stderr e rc idênticos byte a byte.
- Falha ao montar o mapa (parcial, vazia, morta por sinal): as duas versões caem para todas as famílias.
- Mapa velho reusado: o revisor não conseguiu construir o caso.
- Tempo de uma seleção, uma medida de cada com a máquina carregada: 50,5 s antes e 27,1 s depois.
- Quatro famílias vizinhas da seleção e das faixas, na VPS, em f1df06e4c: 50 ✓, 0 ✗, nenhuma pulada.
- Guarda do commit no notebook: 2891 ✓, 0 ✗, em 810 s.

## Mutantes

- Família `selftest_map_once`: 10 ✓, 0 ✗.
- O retorno do rc trocado por 0: o mapa parcial passa a escolher uma família só, o que o caso (b) reprova.
- A segunda carga do mapa trocada por nada: sobrevive (limite 1).

## Limites declarados

1. A carga do mapa na faixa local só importa quando o failsafe vem antes do mapa (nada staged, range ilegível), e
   nenhum caso da família a cobre. O efeito é só de tempo.
2. O casamento em `_scan_body` foi conferido pelo mapa inteiro, não por mutante.
