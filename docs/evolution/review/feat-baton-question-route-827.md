---
branch: feat/baton-question-route-827
pr: 1849
date: 2026-12-05
reviewed_diff_sha256: 41e1ce75119578fefdd857c37d261398725793d0d99c6bfd10df9f176e8ad2ab
reviewed_code_sha256: 13c33199d07f11b5e5ab52abec3182f38ca0a52a3f2452df4d533bb731377cc7
reviewed_head: 5d9b28b0e
findings_total: 17
findings_real: 15
findings_blocking: 1
tokens: 323540
duration_min: 10
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: 3 refutadores isolados (general-purpose), um por lente — roteamento no uso real, validade da catraca, afirmação de desempenho — mais a re-revisão das curas pelo refutador da catraca
nota: "tokens = soma dos três refutadores da 1ª passada (a re-revisão das curas não entra: não medida); duration_min = o mais lento (9,4 min), em paralelo; a re-revisão APROVOU o HEAD 5d9b28b0e"
---

# Passada adversarial: `feat/baton-question-route-827`

## O que muda

A pergunta «como está a batuta?» (e «próximos passos e tempos») passa a rotear sozinha ao Skill `meta:baton`
pelo `aside-router.sh`, sem marcador e em qualquer lugar de mensagem curta; o pulso da batuta cabe em 120 s com o
parser YAML em C no `decide-census.sh` e na fila do `baton-pulse.sh`. Catraca: família `aside_router_baton`.

## Achados

Lente 1, roteamento no uso real:
1. (real, curado) Falar SOBRE a rota disparava a rota: «se eu digitar como está a batuta…», «quando eu falo…»,
   a frase entre aspas ou «». Cura: menção = condicional + verbo de dizer, ou frase entre aspas; fixtures
   `neg-baton-se-digitar`, `neg-baton-entre-aspas`; mutante M10.
2. (real, curado) «te pergunto como está a batuta» ficava mudo (o filtro de menção engolia a pergunta direta).
   Cura: o filtro exige o condicional; fixture `pos-baton-te-pergunto`.
3. (real, limite) O fallback sem `jq` do hook deixa `\n` literal: «próximos passos e tempos\n» fica muda e a
   pergunta na 2ª linha depois de marcador some. Defeito antigo do fallback, alcançado pela rota nova.
4. (opinião) Negação e sentido literal disparam; formas como «como anda a batuta?» não casam. Por desenho: só as
   duas frases medidas entram.

Lente 2, validade da catraca:
5. (real, BLOQUEIA, curado) `run_aside_router_selftests` varria todo `pos-*.txt`; numa porta sem o `/meta:baton`
   (standalone, plugins) as `pos-baton*` ficam mudas por desenho e a família antiga reprovaria. Cura: ela pula as
   `*-baton*` quando falta o `baton.md`.
6. (real, curado) O rótulo do M4 prometia `reforço:`, mas a fixture do reforço morria pelo filtro de menção.
   Cura: `mix-baton-apos-reforco` («reforço: como está a batuta?»).
7. (real, curado em parte) Fronteira de palavra sem caso: `neg-baton-batutada` cobre o fim; «decomo» segue sem caso.
8. (real, limite) O teto exato de 280 bytes (`-le` → `-lt`) não tem caso.
9. (real, curado) A soma depois de `paralelo:` não tinha caso: `pos-baton-apos-paralelo`.
10. (real, limite) Menção em maiúscula (`-qiE` → `-qE`) sem caso.
11. (real, limite) O caminho sem `jq` do hook não é exercitado na bancada (aqui o `jq` existe).

Lente 3, afirmação de desempenho:
12. (real, limite) O CSafeLoader não é equivalente em toda entrada: aceita tab depois de `:` (o puro recusa) e
    recusa BOM no meio e surrogate solto (o puro aceita). Nos 297 grafos que os scripts leem: zero diferença.
    O census fica mais leniente que o kg-radar e o lint nesse caso, que seguem com o parser puro.
13. (real, curado) «pulso ~54 s» não se reproduz: o refutador mediu 84,9 s com carga 9–14 e estado frio. O PR e o
    card passam a dizer 54–85 s conforme a carga e o cache; o ganho atribuível ao YAML é ~15 s (census ~19–26 s → ~9 s).
14. (info) Outros `yaml.safe_load` do pulso somam ~0,25 s por batida; não valem a troca.

Re-revisão das curas (refutador da catraca, HEAD 5d9b28b0e, carga 4,9): **APROVA**. M2 e M10 casam uma linha só e
morrem pelo motivo certo; os mutantes que sobreviviam na 1ª passada (sem DIRECTIVE, NOTE, TASK, fronteira do fim,
PARALLEL na exclusão, sem o condicional, sem a aspa «) agora morrem; o pulo das portas não esconde regressão no core.
15. (real, limite) Pergunta educada com condicional e imperativo fica muda: «se puder, me diga como está a batuta?»
    (o `se` casa o condicional e `dig` casa «diga»). Falso-negativo é inócuo por desenho do motor; a cura (verbo em 1ª
    pessoa ou infinitivo) fica para o uso medir se a forma aparece.
16. (real, limite) Tirar o grupo do verbo de dizer do filtro sobrevive: nenhuma fixture tem condicional sem verbo de
    dizer («se der, como está a batuta?»).
17. (real, limite) Trocar `-qiE` por `-qE` no filtro de menção sobrevive: nenhuma fixture de menção em maiúscula.

## Mutantes

M1 a M10 na família `aside_router_baton`, cada um provado numa cópia limpa que passa antes: rota desligada, filtro
de menção, teto, exclusão depois de marcador, Á e Ó em LC_ALL=C, 1ª linha vazia, junção das linhas, fim da mensagem
em «próximos passos e tempos», frase entre aspas. O refutador da catraca reproduziu M1–M9: cada um muda uma linha
e derruba a fixture do seu contrato.

## Limites declarados

- Fallback sem `jq` do hook (achados 3 e 11): `\n` literal na mensagem; a rota nova herda o limite antigo.
- Teto exato de 280 bytes, menção em maiúscula e «decomo» sem caso de bancada (achados 7, 8 e 10).
- CSafeLoader mais leniente com tab depois de `:` no census (achado 12); o lint e o kg-radar seguem estritos.
- O pulso cabe em 120 s com folga até carga ~14; perto da carga de corte (15) a folga encolhe (achado 13).
- Condicional + imperativo («se puder, me diga como está a batuta?») fica mudo; filtro de menção sem caso para
  condicional sem verbo de dizer e para maiúscula (achados 15 a 17).
- A pergunta inteira entre aspas («"como está a batuta?"») fica muda por desenho do filtro das aspas.
- Critério (b) do card, 100% das perguntas seguintes, só se mede no uso, depois do merge.
