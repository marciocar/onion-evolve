---
branch: fix/r84-says-the-cure-1049
pr: pendente
date: 2026-12-09
reviewed_diff_sha256: 005390b556bf86b8aa07c8d621b1d75bbfc85bf199ace9739ff0e9ebf1925857
reviewed_code_sha256: 2fc111dc418ab0ecdf8cb0268ce876eb53c772e51d4af3cf0d05c97dc7ef1a4c
reviewed_head: a2f74c140
findings_total: 24
findings_real: 22
findings_blocking: 5
tokens: 679651
duration_min: 13
findings_fixed: 20
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado só leitura (general-purpose, cópia por git archive em mktemp, chmod a-w), 6 passadas, lentes «o artefato mente?», quebra, bancada vácua e proporção
nota: "6 passadas, heads f9892eb7e, 406e00455, 645e04e82, d0f1b6826, c8de3f0b3, a2f74c140 (vereditos REJECTED, APPROVED, REJECTED, REJECTED, REJECTED, APPROVED). Uma 2ª passada travou antes de executar a 1ª ferramenta, foi parada e relançada: fora da soma. tokens = soma das 6 passadas medidas; duration_min = soma das durações dos agentes. real = 24 menos 2 não verificáveis."
---

# Passada adversarial: `fix/r84-says-the-cure-1049`

## O que muda

SAC-1049, sinal do hub de 09/12: a REGRA 84 (Índice de leitura do KG em sincronia com os traces) travava todo commit
por índice defasado, e o time fugia pelo `--no-verify`. A recusa agora diz a cura em cada ramo, e só onde ela cura:

- **DEFASADO real e AUSENTE (inpr):** «CURA:» com `bash .claude/validation/kg-trace.sh . --emit-index --out docs/onion/kg-read-index.tsv && git add docs/onion/kg-read-index.tsv`.
- **rc 3 com índice povoado:** regenerar NÃO cura (o gerador sai rc 3 e deixa o índice intacto): conserte o grafo ou esvazie à mão.
- **postmerge:** o DEFASADO só informa; o AUSENTE manda restaurar o blob da main com `git fetch origin main && git checkout FETCH_HEAD -- docs/onion/kg-read-index.tsv`.

## Achados

| Passada | Achado | Severidade | Destino |
|---|---|---|---|
| 1 | No ramo `_diverge` a «CURA» não cura (rc 3, índice intacto) e o (j5c) passava justamente nele | bloqueante | curado (406e00455) |
| 1 | postmerge: «só informação» seguido de «regenere e estagie» | real | curado |
| 1 | «não é defeito da sua mudança» falso quando o PR mexe no alvo de um `trace:` | real | curado: «quase sempre não vem da sua mudança», com o caso nomeado |
| 1 | o hook ainda imprime «use --no-verify» e o auto-fix só dispara com `.kg.yaml` staged | real | limite declarado |
| 1 | mutante só numa perna; AUSENTE sem caso | nit | curado: 2 mutantes, AUSENTE medido |
| 1 | «defasagem» no AUSENTE | nit | curado |
| 2 | `_diverge` no postmerge mandava estagiar (REGRA 124 barra) | real | curado (645e04e82) |
| 2 | AUSENTE no postmerge mandava estagiar | nit | curado |
| 2 | `_diverge` sem «da raiz do repo» | nit | curado |
| 2 | nenhum caso k0 com postmerge | nit | curado |
| 3 | AUSENTE no postmerge prometia o próximo merge, que o próprio HARD barra | bloqueante | curado: restaurar o blob da main (d0f1b6826) |
| 3 | «esvazie na main» esbarra no pre-commit da branch padrão | bloqueante | curado: «ato de quem opera a main» |
| 3 | tom «só informação» + instrução | nit | curado |
| 3 | predicado do postmerge só barrava a string `git add` | nit | curado |
| 4 | (j5c) deixava passar «esvazie e estagie» no AUSENTE do postmerge | bloqueante | curado (c8de3f0b3); M2 medido reprovando |
| 4 | DEFASADO do postmerge não barrava «regenere» | nit | curado |
| 4 | dois comentários defasados | nit | curado |
| 4 | `origin/main` velha geraria blob fora da base e da ponta | nit | curado: `git fetch` |
| 5 | o comando terminava em « .», e copiá-lo restaurava a árvore inteira da main | bloqueante | curado (a2f74c140) |
| 5 | o `git fetch` sem catraca | nit | curado: predicado ancorado |
| 5 | refspec estreito não atualiza `origin/main` | não verificável | curado: `FETCH_HEAD` |
| 5 | linha de 207 colunas | nit | curado |
| 6 | a mensagem da REGRA 124 ensina `git checkout origin/main --` sem `fetch` | nit | limite declarado (fora do PR) |
| 6 | o lint-selftest real não foi rodado pelo refutador | não verificável | o autor rodou: kg_trace_resolve + r84_pathspec 45/0 |

## Mutantes

- (j5c-MUT) do lint sem o comando da cura e do lint sem «CURA:»: os dois reprovam o (j5c).
- Medidos pelo refutador e pelo autor fora da bancada: «esvazie e estagie» no AUSENTE do postmerge (M2), «regenere com kg-trace.sh» no DEFASADO do postmerge, « .» no fim, ponto colado, sem `fetch`, `origin/main` no lugar de `FETCH_HEAD`: todos reprovam.

## Limites declarados

- O `.githooks/pre-commit` segue imprimindo «Corrija ou use 'git commit --no-verify' para pular» (`:270`), e o auto-fix
  da tabela só regenera o índice com `*.kg.yaml` staged (`:180`). A defasagem herdada de merge segue sem gatilho
  automático; a proposta medida (custo ~6 s por geração, idempotente) vai no card SAC-1049, sem implementação aqui.
- A mensagem da REGRA 124 (`lint-artifacts.sh`, perto da l.6961) ensina a restauração sem `git fetch`.
