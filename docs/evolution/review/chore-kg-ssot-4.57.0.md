---
branch: chore/kg-ssot-4.57.0
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 7896f2e81b8c12f966358832d3360949fef41f222da1a68a654170897c0fa77d
reviewed_code_sha256: 6b7e813b1de8081f08bb4b1a1967348dfcec3858c372646a328601eed68e2a9f
findings_total: 4
findings_real: 3
findings_blocking: 0
tokens: 136976
duration_min: 6
findings_fixed: 2
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose (refutador isolado, só leitura, sem o contexto da conversa)
nota: "atualização de dependência em caminho leve declarado: vendor kg-ssot 4.56.1 → 4.57.0 pelo kg_vendor.py (atestação herdada do carimbo conferida); o PR não toca guarda nem catraca do merge"
---

# Passada: `chore/kg-ssot-4.57.0`

## O que muda
`vendor/kg-ssot` 4.56.1 → 4.57.0 (tag `kg-ssot-v4.57.0`, 1062 arquivos, pelo `kg_vendor.py update`), contratos v4.27
e v4.28 (só SHOULD), e a linha de base do gate em `.kg-ssot/gate` com a versão do contrato e o hash por nó. O código
novo `integrity.web-evidence-without-valid-from` dá 674 nós no corpus: 664 sem mudança desde a base entram como dívida
trazida pelo contrato, sem `--accept-regression`; os 10 nós novos ganham a data do fato. Nenhum nó usa
`x_valid_from_status: unknown`, então a catraca `ratchet.valid-from-status-unknown` fica em 0. A `kg-grammar.md`
ganha a regra nova para o escritor de grafo.

## Achados do refutador
1. **A Lei 9.609 vale da publicação, não da assinatura** (19/02 → 20/02/1998, art. 15). Real, não bloqueia. Curado.
2. **O vendor sobe o PyYAML de 6.0.3 para 6.0.4 sem o CHANGELOG dizer.** Real, não bloqueia. Nomeado nos commits e na
   pergunta `Q_PYYAML_604_CP315_GATILHO_1027` (passo 1 chegou; segue aberta). Os dois comentários que ficaram falsos
   (`.github/workflows/onion-validate.yml` e `ops/migrate-python-service.sh`) são guarda: vão num PR de guarda próprio.
   O PyYAML local segue 6.0.3; instalar o 6.0.4 aqui e remontar os venvs dos serviços pede a autorização do maestro.
3. **664 nós seguem sem a data do fato.** Real, aviso: é a dívida trazida pelo contrato, que só pode cair.
4. **Quatro `valid_from` antigos no grafo da persona com cara de data de acesso** (fora do diff, impact 3). Candidato ao
   `/meta:kg-freshness`; não é deste PR.

## Catraca
O PR não toca nenhum caminho de `_guard_paths` do `ops/pr-merge-verified.sh` (derivado do `ops/moat-targets.tsv`):
`vendor/kg-ssot/` e `.kg-ssot/gate/` não estão na lista. A base do gate é catraca de dívida do contrato, mas não
catraca do merge.
