---
branch: chore/cc-update-2-1-337
pr: pendente
date: 2026-12-05
reviewed_diff_sha256: 55836d05b1669c839917bc82eb004162d07a4c5a8d8cf985b7a8a0984a4d4b52
reviewed_code_sha256: 9bed6d7a8601f4be559294c538bd096e65656d4ea59fa936bf4a44a666ddca35
reviewed_head: 392efce61
findings_total: 12
findings_real: 12
findings_blocking: 1
tokens: 316952
duration_min: 6
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Três refutadores separados em paralelo (general-purpose, lentes maquinaria, o artefato mente? e pelo lado do adotante), só leitura, mktemp -d, sem o contexto da conversa, com mandato de REFUTAR; não escreveram a mudança. Re-revisão do bloqueio curado por um quarto refutador sobre 0238dfb97..555a978b3."
nota: "tokens = soma dos três refutadores pelo relógio do harness (100907 + 108863 + 107182); duração = a parede do mais lento (360 s, arredondada); a re-revisão não está somada; o reviewed_head foi movido de 555a978b3 (o head lido na re-revisão) para 392efce61 porque o delta entre os dois é só o resíduo, o carimbo do ciclo (docs/evolution/cycle/SAC-801.json) e o encurtamento de dois rótulos de nó pedido pelo contrato KG-SSOT, sem código."
---

# Passada adversarial: `chore/cc-update-2-1-337`

## O que muda

- `.claude/validation/lint-selftest.sh`: o molde do caso (f) da família `cited_directive` passa a pôr curinga em todo identificador, parâmetro inclusive, a exigir nomes distintos dentro de cada trecho e a amarrar a função da máscara e as duas regex entre os trechos. Os casos novos (g1) e (g2) provam as duas metades sem o binário, então rodam também no CI. Sem `python3`, a família reprova em vez de passar por vacuidade.
- `.claude/validation/cited-directive-check.sh`: a cópia verbatim foi re-extraída do Claude Code 2.1.337, e o TETO foi atualizado.
- Rodada r30 do radar do Claude Code (`docs/evolution/research/radar-E3-2026-12-05-r30/`), com juiz, e a baseline E3 selada em 2.1.337.
- O grafo da guarda ganha a re-extração 2.1.337, e as projeções (backlog, índice de leitura do KG) foram regeneradas.

## Achados

1. (blocking, curado) O rótulo do (g2), a SYNTHESIS e o grafo da guarda diziam «11 mutantes», e o laço roda 10. Curado em 555a978b3. O corpo do commit b6ac859c5 também diz 11: o commit seguinte registra a correção.
2. (non-blocking, curado) O comentário do (f) citava trios de locais que não batiam com a medição. Agora cita os trios medidos de 2.1.330 a 2.1.337.
3. (non-blocking, curado) A SYNTHESIS resumia a l.91 sem a condição («quando o auto mode não confere uma ação») e omitia que o modo do bridge em produção não foi medido.
4. (non-blocking, curado) Sem `python3`, o molde imprimia vazio, e (f) e (g1) passariam por vacuidade. Agora reprova.
5. (non-blocking) As fronteiras dos curingas não têm mutante próprio: um mutante de fronteira sobrevive.
6. (non-blocking) O custo do (f) no binário subiu de ~9 s para ~14 s, porque o `re.finditer` varre os 428 MB por trecho.
7. (non-blocking) A regra de nomes distintos reprovaria um sombreamento legítimo (local com o nome da própria função). Isso não ocorre de 2.1.330 a 2.1.337.
8. (non-blocking) O `⟨T⟩` (normalização `v_a`) e o comprimento do preenchimento da máscara seguem sem conferência. O TETO agora declara isso.
9. (non-blocking) O `lint-selftest.sh` viaja nos papéis adopted, source, standalone e plugins. Ele não roda no CI do adotante.
10. (non-blocking) O total de HARD do lint completo do adotante não foi medido. A REGRA 98 sobre o bundle simulado deu 0, e o fuzz diferencial dos motores antigo e novo deu 0 divergências em 20.000 textos.
11. (non-blocking) O nó da SAC-433 estava como `done` sem o card fechado. Voltou a `open` até o merge.
12. (non-blocking) A 2.1.329 não está em disco: o «desde a 2.1.329» vem das rodadas anteriores, não desta medição.

## Mutantes

- Voltar as locais `n`, `r`, `s` literais no molde: (f) e (g1) reprovam (medido).
- Tirar a condição de nomes distintos: (g2) reprova (medido; 4 mutantes passariam).
- Tirar a amarra entre trechos: (g2) reprova (medido; o mutante `Object(e)` passaria). O refutador da maquinaria confirmou que só a amarra pega esses dois.
- O (g2) aplica 10 mutantes de comportamento sobre a forma do 2.1.337, e todos reprovam.

## Limites declarados

- Sem mutante de fronteira dos curingas; o comprimento do preenchimento da máscara e o corpo da normalização não são conferidos (TETO do `cited-directive-check.sh`).
- O (f) custa ~14 s no host com o binário.
- **Decisão sobre «rodada do cc-update pendente» (SAC-801):** não curar agora, limitar com gatilho. O custo medido vinha todo da renomeação (2.1.334 e 2.1.337), e ela deixou de reprovar. O que ainda reprova é mudança real do achador de diretivas, e aí a guarda da REGRA 98 (Diretiva de injeção escrita como CITAÇÃO não pode estar VIVA) julga com motor errado: barrar é o certo. **Gatilho:** se uma deriva real voltar a barrar PR alheio antes de uma rodada do `/meta:cc-update`, o (f) passa a avisar fora da rodada e a barrar só nela.
- O `tm.sh comment.add` na SAC-433 falhou com «Entity not found» (o `item.read` do mesmo card funciona). Erro de ferramenta não investigado neste PR.
