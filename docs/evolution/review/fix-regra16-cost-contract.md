---
branch: fix/regra16-cost-contract
pr: pendente
date: 2026-12-15
reviewed_diff_sha256: c986f6a29e023c891930709f1a722332c7fa1e6632ad188b2abb2f35e977d0c1
reviewed_code_sha256: 2626499e5bd5426db0370be2d97850309cab8887b6602dd476ac68afee81af05
reviewed_head: b2a397bffe5bb2d853e2843b9c96dcf38913438b
findings_total: 10
findings_real: 10
findings_blocking: 0
tokens: 221934
duration_min: 12
findings_fixed: 3
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "code-reviewer (subagente), duas passadas isoladas, só leitura, em clone mktemp"
nota: "1ª passada no 018beb563 (diff inteiro): 6 achados, 0 bloqueantes, APROVADO. 2ª no b2a397bff (delta das curas, mesmo revisor retomado): 4 achados, 0 bloqueantes, APROVADO. tokens é a soma das duas leituras do harness (101694 e 120240); se a segunda for cumulativa, o total real é 120240. EXCEÇÃO declarada: o refutador rodou sem carimbo local de pré-voo (ver a seção Exceção)."
---

# Passada adversarial: `fix/regra16-cost-contract`

## O que muda

A REGRA 16 (Contagem de inventário-TOTAL divergente da SSOT) lia «Agentes» da tabela de custo de uma pesquisa como
inventário (SAC-1303). Dois SYNTHESIS.md reais eram acusados: o 118 (messaging-standards-2026-11, grandezas no
cabeçalho) e o 27 (outside-in-primaries-2026-11, grandezas na 1ª coluna). `_r16_without_cost_tables` tira da leitura
dos dois feeders de tabela a tabela com 2+ grandezas distintas de custo (tokens, duração, custo, run) e nenhuma menção
a comandos, skills ou KBs no cabeçalho, na 1ª coluna ou na linha Total. A prosa do arquivo segue julgada.

Desvio do card: a guarda da chave `agents:` do frontmatter não foi escrita. Nenhum feeder a lê; a fixture
good-table-cost-rows.md prova que ela cala.

## Exceção: GitHub no lugar do pré-voo local

O pré-voo local não fechou: a CPU da VPS foi limitada e o core encerrou a bancada. Por decisão do core, bancada e lint
verdes no GitHub, no mesmo head, valeram no lugar do carimbo só para liberar a passada isolada. O carimbo local não foi
tocado, e o pré-voo do pr-finalize segue devido.

- 018beb563: bancada https://github.com/marciocar/onion-evolve/actions/runs/49661292681 · lint https://github.com/marciocar/onion-evolve/actions/runs/49661298099
- b2a397bff: bancada https://github.com/marciocar/onion-evolve/actions/runs/49670365454 · lint https://github.com/marciocar/onion-evolve/actions/runs/49670372148

O 6f450cc7e, entre os dois, reprovou no lint (testing-inventory.md gerado antes do git add) e foi curado no b2a397bff.
Os três commits são checkpoints: o 018beb563 passou pelo lint do hook, sem a bancada; os outros dois usaram
--no-verify. Os quatro revisores paralelos do /engineer:pre-pr não rodaram, pela mesma limitação de CPU.

## Achados

1ª passada (018beb563):
1. O veto só olhava o começo do rótulo: «Total de comandos» no cabeçalho e «997 comandos» na célula do Total calavam.
   Real. CURADO, com as fixtures e os mutantes h e i.
2. Inventário que rotula só agentes e traz 2+ grandezas de custo sai da varredura. Real, limite (abaixo).
3. «Customizados» e «Duradouros» contavam como custo e duração. Real. CURADO, com a fixture e o mutante j.
4. Tabelas coladas sem linha em branco contam como uma só. Real, limite.
5. O comentário dizia «nenhum rótulo» onde o código olhava só o começo dele. Real. CURADO junto com o 1.
6. Arquivo que some entre o pré-filtro e o awk aborta o lint. Real, limite: falha ruidosa; `|| true` calaria o erro.

2ª passada (b2a397bff):
7. A regex de duração e custo não conta `Durações`, `Tempos`, `duration_ms`, `cost_usd`, e `DURAÇÃO` só em gawk UTF-8.
   Real, limite.
8. O mutante j desfaz as duas fronteiras de palavra juntas e não prova cada uma sozinha. Real, limite.
9. O cabeçalho sem pipe final esconde a última célula do veto. Real, limite.
10. O comentário da função não cita as tabelas coladas. Real, limite (dito aqui).

## Mutantes

Sete novos (d a j) na família r16_table_total, um por guarda do filtro: cabeçalho, 1ª coluna, veto, limiar de 2, linha
Total, posição do veto e fronteira de palavra. Todos invertem o veredito na bancada do GitHub e na função extraída, em C
e C.UTF-8. O mutante antigo (a-MUT) passou a usar good-table-total-other-quantity.md: com a fixture anterior, o filtro
novo calava a tabela antes e o mutante não provava a guarda da população.

## Limites declarados

- **Só agentes com 2+ grandezas de custo (achado 2).** Na forma é igual ao custo de um run. Nenhum caso real: o revisor
  varreu os `.md` de .claude e docs e julgou, uma a uma, as 23 tabelas apagadas, em 20 arquivos. A busca: para cada
  arquivo de `find .claude docs -name '*.md'` que `inventory_scope_excluded` não exclui (IS_DERIVED=0),
  `_r16_without_cost_tables "$f" | diff "$f" -`.
- **Podem calar uma contagem real, sem caso no corpus:** tabelas coladas (4 e 10) e cabeçalho sem pipe final (9).
- **Podem trazer de volta um falso positivo, nunca cegar inventário:** as formas do achado 7.
- **Bancada:** a regressão de uma só das duas fronteiras de palavra não seria vista (8).
- **Não medido:** repo derivado (IS_DERIVED=1) e o custo de tempo do filtro no lint inteiro.
