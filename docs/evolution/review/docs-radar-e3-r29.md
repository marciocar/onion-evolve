---
branch: docs/radar-e3-r29
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: 3740b1c35a266ab1b903c30b656c53012abb99bcf5cd76620da114b8ca127fc4
reviewed_head: 7f0320dfc5b5757e3c754006a28f128a0cfbf73c
reviewed_code_sha256: 2b057220fda1567f22fd2580dd52b7f3b4fa00bc15680f501959614a4c74ff6c
findings_total: 12
findings_real: 2
findings_blocking: 0
tokens: 176710
duration_min: 3
findings_fixed: 2
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente general-purpose sonnet isolado (não-fork, sem nome), mandato REFUTAR o diff stageado; 2ª passada: Explore sonnet isolado, só leitura e git -C, sobre a cura do corte de workers"
nota: "tokens e duração são do refutador do resíduo. O juiz da rodada (opus, effort high, 238.226 tokens, 30 min) é outra passada, registrada em data/judge-verdicts.json da rodada (8 SUSTENTA, 2 EXAGERA, 0 REPROVA, 5 omissões aplicadas). O diff é o grafo, os dados e a SYNTHESIS da rodada, o selo do eixo E3 e a correção do .claudeignore no CLAUDE.md, no agente claude-code-specialist e no checklist da KB de janela de contexto. Depois da passada, a única mudança foi mecânica e pedida pela REGRA 121 (Grafo novo ou tocado não cita repositório não conferível por terceiro): os hex do pin da action passaram a anthropics/claude-code-action@<hex> no grafo e no judge-verdicts.json."
---

# Passada adversarial: `docs/radar-e3-r29`

## O que muda

A rodada 29 do radar do Claude Code (2.1.333 e 2.1.334, sem reiniciar a sessão: a 2.1.334 foi medida pelo CHANGELOG e pelo binário, não em sessão viva). Mais o selo da baseline do eixo E3 e a cura de um defeito achado pelo juiz: o `.claudeignore` que o CLAUDE.md, o `@claude-code-specialist` e o checklist da KB davam como mecanismo não tem efeito conhecido no harness.

## Achados

O refutador conferiu as contagens (14 nós, placar 8/2/0, SAC-663, SAC-664 e SAC-432 iguais no grafo, na SYNTHESIS e no selo), as linhas citadas do CHANGELOG e dos comandos, o radar e o contrato (rc 0) e o teto do CLAUDE.md (rc 0).

- **Real, curado.** O texto dizia que o Grep lê `.ignore`, mas o binário mostra `.ignore` e `.rgignore` na lista das sugestões de arquivo, não no Grep. O agente e o checklist passaram a chamar o `.ignore` de convenção do ripgrep, com o aviso de que ele não é barreira de segurança; o nó deixou de afirmar o que o Grep lê.
- **Real, curado.** A edição do checklist da KB (l.599) estava fora do stage. Entrou no PR, e o nó a declara.
- **Cosmético, curado.** A ausência do nome no binário era chamada de medição. Agora é indício, e a prova principal é a doc oficial, que não cita o arquivo.
- **Cosmético, curado.** O template de `.ignore` do agente ganhou o aviso de que `.ignore` não protege segredo.
- **Cosmético, não curado.** A linha do CLAUDE.md ficou telegráfica. A forma mais clara passa do teto de bytes da REGRA 109 (Catraca de tamanho do CLAUDE.md), e subir o teto mexe em guarda.
- **Falso-positivo.** O único casamento do grep de vazamento é a própria expressão de checagem em `judge-verdicts.json`.

## 2ª passada: a faixa da `fixtures` sozinha rodava serial

O CI deste PR estourou o passo de 23 min na `selftest (7, fixtures, 0/2)` quatro vezes (a última no run 46866508543), sem nenhum ✗. Medido no log: a faixa só tinha a família `fixtures`, e o pai paralelo do `lint-selftest.sh` cortava os workers ao número de famílias (`_j ≤ _n`), então `_j = 1` e a fatia de ~70 linhas do manifest (139 no total, metade por faixa) rodou serial, a ~29 s por linha. Na main (run 46906065332) as mesmas faixas 7 e 8 levam a `fixtures` junto de outras famílias, `_n > 1`, os 4 workers dividem a fatia, e a `fixtures` fecha em 577 s. O plano (`selftest-shard-plan.sh`, `fx_w = fx_total/(k·W)`) já projetava a fatia dividida pelos W workers; o runtime é que discordava. O diff da r29 (CLAUDE.md, agente que viaja em plugin, KB) só muda QUAIS famílias o seletor pega, e com 182 famílias o plano deixou as faixas sem pesada só com a `fixtures`.

Cura: o corte não vale quando a `fixtures` está na lista, porque cada worker roda a sua fatia dela. O teto não subiu. O caso (m) da `selftest_lanes_hermetic` afirmava «fatiada em 2 workers» e passava serial; agora exige o cabeçalho «faixa paralela: 1 famílias em 2 workers».

O refutador levantou 6 achados: 0 reais, 0 bloqueantes (2 falsos-positivos, 4 observações). As observações: um worker sem família só roda a sua fatia e soma o trailer normalmente; a âncora do mutante é única; o plano passa a concordar com o runtime; faixas com `fixtures` e poucas famílias abrem mais workers, que é o que o plano modela.

O refutador leu a cura no working tree sobre b61e03f2a; depois do rebase o mesmo diff do `lint-selftest.sh` (conferido byte a byte) está em 7f0320dfc, o `reviewed_head`.

## Mutantes

- (m-MUT): devolver o corte antigo (`_j ≤ _n` sem exceção) faz a mesma chamada rodar serial, e o cabeçalho de 2 workers some. Medido: a família `selftest_lanes_hermetic` deu 18 ✓, 0 ✗, rc 0, com o mutante acusando.

## Limites declarados

- O que só a 2.1.334 tem não foi observado em sessão viva; a lista está em NÃO-VERIFICADOS na SYNTHESIS.
- A família `cited_directive` foi rodada pela rodada depois do juiz (a fila de carga não deixou o juiz rodá-la), e esse nó não foi julgado.
- O `.claudeignore` da raiz continua no repo. Levar o que ele lista para regras `deny` de `Read` mexe em guarda e fica fora deste PR.
