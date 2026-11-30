---
branch: fix/kg-tier-inverted-vendor-doc
pr: pendente
date: 2026-11-30
reviewed_diff_sha256: 5107ab138417b734c8b8c00bc10a00f690d59fd841d3ae4594f7506d91cfe754
reviewed_code_sha256: 1cc656a172720c903e82a49fd89387c2e67db477f296143ce2b5a7493e414604
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 82689
duration_min: 1
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "Agente refutador separado (general-purpose, sonnet), só leitura, sem o contexto da conversa, com mandato de REFUTAR; não escreveu a mudança. Uma passada: APROVA, com 2 ressalvas não bloqueantes."
nota: "tokens e duração vêm do relógio do harness (82689 tokens, 40 s, arredondado para 1 min)."
---

# Passada adversarial: `fix/kg-tier-inverted-vendor-doc`

## O que muda

O nó `E_TABELA_OFICIAL_LIDA` do grafo `guard-agent-frontmatter-keys-2026-10` passa de `source_tier: 1` para `9`, e a narrativa ganha a nota da correção. A fonte do nó é a página oficial de subagentes e o CHANGELOG do próprio fornecedor. A escala DREAM é crescente, com 10 como a fonte mais forte, e o tier 1 a carimbava como fraca. O caso foi achado pela medida do candidato 11 da kg-ssot, e o maestro selou o destino do 11 em 30/11.

## Achados

1. **Direção da escala confirmada (não é defeito).** `research-doctrine.md:22` diz «9–10 definitiva · 1–3 baixa»; o `contract.md:25` da kg-ssot diz «how strong the source is».
2. **Coerência do 9 confirmada (não é defeito).** Em todo o corpus, `vendor-on-self` tem moda 9 (172 nós), e `primary` tem 9 e 10.
3. **Ressalva (limite):** a frase «achado pela medida do candidato 11 da kg-ssot» cita uma medida que não está em arquivo rastreado do core. A origem é a sessão da kg-ssot, que publica o lote no grafo da v5 dela.
4. **Ressalva (limite):** a narrativa não aponta outros nós que possam ter a mesma inversão. A medida da kg-ssot sobre 3.366 nós achou só este caso claro no core e 3 casos com tier baixo que se sustentam.

Radar `--integrity --schema` e `kg-contract-check` com rc 0. O `source_tier` aparece só neste nó, e a única aresta dele (SUPPORTS) não depende do tier.

## Mutantes

Não se aplica: a mudança é de dado num grafo, sem código nem guarda.

## Limites declarados

- Os achados 3 e 4 acima.
