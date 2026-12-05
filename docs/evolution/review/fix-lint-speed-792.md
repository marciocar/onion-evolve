---
branch: fix/lint-speed-792
pr: 1842
date: 2026-12-05
reviewed_diff_sha256: 85758c846ae6f8fc23d82ba4be824adac7fdc32fbedf5a5b49598ec08c529d35
reviewed_code_sha256: d2c12a96cad445a458f08541b17cb2abf8b039cd98813798a62cbe866663026d
reviewed_head: ec48226b505c86870725fa4565e02fe8d544d65a
findings_total: 12
findings_real: 7
findings_blocking: 1
tokens: 490000
duration_min: 45
findings_fixed: 2
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: subagentes refutadores isolados (só leitura, mktemp -d): maquinaria, e o artefato mente mais o lado do adotante, em paralelo; e uma leitura mínima do rebase e da cura
elenxo_isolado: true
nota: "Duas frentes em paralelo sobre 18c04e373: a maquinaria APROVOU (3 achados, 0 bloqueantes; radar igual byte a byte em 120 + 516 execuções, 412 ms para 93 ms por chamada); o texto e o adotante REPROVARAM por 1 linha da doc (parse x expansão), curada em 543517830; adotante materializado: 1.312 comparações do radar sem diferença. Rebase sobre origin/main e carimbo novo conferidos por leitura mínima: APROVADO. tokens e duration_min aproximados. O CI do #1842 reprovou em 3 casos de bancada (teto do seletor, caso da porta com --only, prova por tempo); curados e lidos por refutador isolado: APROVADO."
---

# Passada adversarial: `main`


## O que muda

SAC-792: o lint ficou ~27x mais lento porque, em UTF-8, o bash gastava ~320 ms por chamada do kg-radar.sh na expansão da palavra que guarda o programa awk (regressão do commit e2fa04754, de 22/09, agravada pelo corpus de 58 para 296 grafos). Cura: a expansão em LC_ALL=C e o awk no locale de quem chamou. O lint ganha ONION_LINT_TIMING (tempo por regra no stderr), o teto SOFT por regra e o nome da regra em curso quando morre; a REGRA 62 honra --only. O lint completo voltou a terminar (461 s); a meta de 60 s foi para o SAC-800.

## Achados

1. (blocking, curado 543517830) a doc dizia que o custo era o parse do programa awk; a própria branch mediu que é a expansão da palavra.
2. (limite) a causa «o programa cresceu» não está demonstrada: o gatilho é um conteúdo específico, não o tamanho; a cura vale igual.
3. (limite, SAC-800) a lista do --only da REGRA 62 deixa de fora o kg-fixture-paths.sh e o resto do vendor kg-ssot.
4. (non-blocking, SAC-800) o ramo *.kg.yaml do case novo não tem caso que o prenda.
5. (non-blocking, curado 27242a724) o caso (c2) da família lint_timing dependia de tempo e reprovou no CI do #1842; virou prova estrutural (PS4 sob bash -x mostra o locale no momento da expansão).
6. (limite) o pt_BR.UTF-8 não está instalado na VPS; a vírgula decimal do EPOCHREALTIME foi tratada no código e não medida.
7. (observação) as mensagens dos commits 33623a120 e 076e516f8 ainda dizem «parse»; mensagem de commit não se reescreve.

Curas do CI do #1842 (5ce78a964, 55974f57f, 27242a724), lidas por refutador isolado: APROVADO.
8. (observação) o teto do caso (a) de selector_per_file anda sem folga (43, 45, 46): toda família nova que cubra lint-artifacts.sh o sobe.
9. (baixo, SAC-800) rodado como root, o bash não herda PS4 do ambiente e o (c2) reprova com «awk não rastreado» (falso vermelho, nunca falso verde).
10. (observação) o (f-o) novo de house_codes_gen é o único que pega a REGRA 62 ignorando o --only (mutante medido).

11. Carimbo do ciclo regravado sobre as curas (ec48226b5): leitura curta de refutador isolado, APROVADO (só o carimbo, pre_pr_head = 417f4ab7c, juiz da REGRA 125 OK).

## Mutantes

Família lint_timing: 8 de 8, com 3 mutantes provados (trap que não reconhece check_*, prefixo do LC_ALL apagado, troca para C apagada). Famílias do radar e do lint: 95 passaram.

## Limites declarados

- O lint completo ainda leva ~460 s: a meta de 60 s foi movida para o SAC-800 (um subprocesso por grafo em 6 regras).
- Achados 2, 3 e 6 acima.
