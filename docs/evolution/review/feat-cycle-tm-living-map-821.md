---
branch: feat/cycle-tm-living-map-821
pr: 1847
date: 2026-12-05
reviewed_diff_sha256: a921c48db9dc26a19c70036f1f0b7380ec51c24e249c0e334c92aadbf8634130
reviewed_code_sha256: 5e02da33fdb05c73f4c2e2da01455f4869f7c7b7d1c87b4abe1521c2eb93500e
reviewed_head: e9664a22f89eb26407e390902161e621f3953416
findings_total: 21
findings_real: 16
findings_blocking: 3
tokens: 794133
duration_min: 10
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "3 refutadores isolados, um por lente (maquinaria, o artefato mente?, pelo lado do adotante); os 2 que deram bloqueio re-revisaram a cabeça 00c200d6f"
nota: "1ª passada em 52f2eaf90: 2 lentes reprovaram (2 bloqueios cada, 1 em comum), a do adotante aprovou. As curas entraram neste PR, e a re-revisão das duas lentes deu blocking=0. Depois, a lente maquinaria conferiu a cabeça aa189305a: o delta desde 00c200d6f é só carimbo do ciclo, página gerada e resíduo. Depois do rebase de rotina, o carimbo foi re-medido (o pre_pr_head velho ficou inalcançável: SAC-832), e a mesma lente conferiu a cabeça 517dc5d76: o code_id não mudou e o delta é só carimbo. Sobrou 1 limite novo, a aridade das linhas da tabela §1. São 16 achados, 15 reais: o bloqueio do recibo foi achado por duas lentes. Tokens somados das 5 rodadas de refutador; a duração é a parede da 1ª passada (a lente mais lenta, ~8,4 min) mais a re-revisão. Rebase de 2026-12-06 sobre 2476f069e: conflito real no teto do caso (a) do selector-per-file (a main subiu a 47 pela private_repo_cite, a branch pela cycle_map; somado: 48). Um refutador isolado conferiu a cabeça e9664a22f: o range-diff só muda o teto, o comentário e as projeções; o seletor mede 48; as projeções batem com os geradores; achou 5, 1 real (o carimbo do ciclo velho, curado pelo rewind e o pre-pr de novo). ESCAPE DECLARADO (2026-12-06, ordem do lead): o push saiu com ONION_FINALIZE_SKIP_PREFLIGHT=1, porque o load-lease da VPS estourou o teto 3x30 min (psi cpu 45-60%); a bancada completa roda no CI hospedado, e o rebase dos últimos commits da main fica para quando o #1847 for a cabeça da fila."
---

# Passada adversarial: `feat/cycle-tm-living-map-821`

## O que muda

O mapa vivo do ciclo e do task manager (SAC-821) chega em quatro partes:

- o `engineer-cycle.sh describe-json`;
- o gerador `cycle-map.sh`, que escreve a página `docs/onion/cycle-map.html`;
- a REGRA 126 (Mapa vivo do ciclo em sincronia com as fontes da máquina);
- a família `cycle_map` da bancada.

A página foi registrada como projeção da casa: está no `ONION_GENERATED`, no regen do core, no pre-commit, no `pr-finalize`, no escritor pós-merge e no fecho do MOAT, a guarda que barra atos de deploy (REGRA 117).

## Achados

Os três bloqueios, todos curados neste PR:

1. **(blocking, curado) A página dizia «exige recibo» num ciclo em que o recibo não é exigido.**
   - Achado por duas lentes: «o artefato mente?» e «maquinaria».
   - Cenário: escolher na página o card SAC-709, cujo ciclo é legado. A página pintava «recibo: não» e listava a recusa por falta de recibo, que o motor nunca levanta para esse ciclo.
   - Cura: a tag e a recusa passam a seguir a política do card. O valor da política vem de `required()`, extraído pela AST.
2. **(blocking, curado) Verbos do task manager e três afirmações estavam escritos à mão.**
   - Os verbos estavam num literal do `describe-json` e no JS. As afirmações eram: a etapa push isenta de recibo, a etapa que escreve o carimbo e as frases do JS.
   - Cenário: trocar o verbo em `transition` não mudava a página, e a REGRA 126 calava.
   - Cura: tudo isso agora sai da AST do motor. Na re-revisão, o mutante que troca `status.transition` por `item.update` muda a página.
3. **(blocking, curado) A extração da doutrina quebrava calada, com rc 0.**
   - Cenário: inserir uma coluna na tabela §1 da doutrina. A página passava a ensinar «dono» como critério das 10 etapas, e o lint e a bancada continuavam verdes.
   - Cura: o gerador confere o cabeçalho da tabela, as etapas, o critério e as âncoras do glossário. Quando a forma muda, ele sai 2 e a REGRA 126 acusa «o GERADOR falhou». O caso entrou na bancada.

Limites curados no mesmo movimento:

- as recusas de status apareciam em etapas que não mudam status;
- a recusa do caminho leve aparecia no caminho completo;
- a relação entre substrato e caminho estava escrita à mão (agora cita a §2 da doutrina e as chaves do critério);
- a página não avisava quando a entrega escolhida divergia do carimbo do card;
- o termo «Etapa devida» do glossário saía truncado, terminando em «;»;
- a linha de base do corpo do PR.

## Mutantes

Os mutantes da família `cycle_map` (12 casos):

| Mutante | Resultado |
|---|---|
| Comando de uma etapa trocado no motor, sem regenerar a página | morde |
| Carimbo novo, sem regenerar a página | morde |
| Coluna nova na tabela da doutrina | o gerador recusa, e a regra acusa |
| Gerador quebrado | HARD «o GERADOR falhou» |
| Página ausente | HARD |
| O mesmo `--only`, sem mutação | cala |

Na re-revisão, os refutadores rodaram fora da bancada:

- troca de `status.transition` por `item.update`;
- título `## 1 —` no lugar de `## 1.`;
- coluna nova na tabela.

## Limites declarados

- A lista «O que barra» traz só as recusas escritas no ramo da etapa em `measure`, `gate` e `transition`. As falhas levantadas por funções auxiliares (leitura do card, task manager) não aparecem.
- Uma mensagem com ramo condicional (`IfExp`) mostra só o primeiro ramo.
- Uma exceção inesperada do gerador sai com rc 1, que não está declarado. As guardas tratam qualquer rc≠0 como falha.
- O mapa e o gerador são do core e não viajam no plugin: no consumidor do plugin, a página e a REGRA 126 não existem. Isso está declarado no `cycle.md`.
- Nenhuma guarda julga uma referência `${CLAUDE_PLUGIN_ROOT}/…` para arquivo que não foi empacotado. Havia 25 no bundle de 05/12, e este PR acrescenta 1. Fica como candidata a guarda, com gatilho no próximo card de plugin.
- A aridade de cada linha da tabela §1 não é conferida contra o cabeçalho. Uma coluna inserida só no corpo da tabela, que é uma tabela malformada, ainda sai com rc 0.
- O aceite do maestro («entendi em 1 clique») é o critério (b) do card. É humano e vem depois do merge.
