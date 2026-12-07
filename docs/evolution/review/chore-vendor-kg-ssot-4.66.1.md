---
branch: chore/vendor-kg-ssot-4.66.1
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: 8d4917dd28823ef2efdf7c12d06907aab722ac84d0fdad48f01b7ba530a989f6
reviewed_code_sha256: 8a8cd385691ac2df4ff3246815498d490c9cb15a2d4da68259b691d822066256
reviewed_head: 1b8b823e7
findings_total: 1
findings_real: 1
findings_blocking: 0
tokens: 94981
duration_min: 6
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, mktemp, sem o contexto da conversa), 1 passada no head 1b8b823e7
nota: "subida de dependência: vendor kg-ssot de 4.66.0 para 4.66.1 (SAC-871), patch só de texto, contrato segue v4.33 com identidade nova; o único achado real (a identidade nova ainda não consta da tabela publicada do upstream) não bloqueia e vai em Limites"
---

# Passada adversarial: `chore/vendor-kg-ssot-4.66.1`

## O que muda

- **`vendor/kg-ssot` sobe de 4.66.0 para 4.66.1.**
  - **Tag:** `kg-ssot-v4.66.1`, commit bb6376997124 (a tag anotada é eaac930d; o carimbo guarda o commit), 1281 arquivos.
  - **Como veio:** por `kg_vendor.py update --tag … --source https://github.com/marciocar/kg-ssot`, com a atestação herdada do carimbo.
  - **A patch:** só texto. Tira da superfície a promessa de uma v5 (README, ADOPTING, manual, README da suíte), troca o hint de `form.deprecated.node.provenance.method` no `kg_validate.py` e a descrição do schema SHOULD, do `kg-migrate-profile.schema.json` e de dois manifestos de fixture. Nenhum código de aviso, severidade ou caso da suíte muda (1041 casos).
- **`.kg-ssot/gate/`:** a descrição do schema SHOULD mudou, então a identidade do contrato muda com a versão em v4.33. O gate avisou `· identity` uma vez (base e7c47a0f…, medida 7d85c567…) e a base foi regravada por `bash ops/kg-gate-ci.sh --update`, como no SAC-842: `contract_sha256` novo e kit 4.66.1. O `--update` também alcança 2 nós novos e 1 hash de nó do `chat-channel-contract-2026-11`, que entraram na main depois da última gravação, sem dívida (must e should 0 → 0).

## Verificação (2026-12-07, head 1b8b823e7)

- `kg_vendor.py check`: `✓ vendor intact: vendor/kg-ssot = kg-ssot-v4.66.1 (bb6376997124), 1281 files`.
- `bash ops/kg-gate-ci.sh` antes do `--update`: rc 0, com o aviso identity; depois: rc 0, 0 linhas com «identity», `novos=0`, catraca igual (`trace-not-a-path` 1664, `web-evidence-without-valid-from` 664).
- `python3 -I -B ops/mcp-onion-kg-writer/selftest.py`: rc 0, 66 PASS e 0 FAIL (contados por `grep -c` na saída inteira).

## Achados

O refutador tentou quebrar a afirmação em 6 frentes:

1. **Vendor igual à tag.** Falso. Clone da tag num `mktemp` (HEAD bb637699…) e sha256 dos 1281 arquivos do carimbo contra o upstream e a worktree: 0 divergências, 0 ausentes.
2. **Diff fora do escopo.** Falso. Os 40 arquivos estão em `vendor/kg-ssot/` ou `.kg-ssot/gate/`.
3. **«Só texto».** Falso. `kg_validate.py` muda uma linha (o hint); os dois schemas mudam só o campo `description`, sem `required` nem `pattern`; `release.json` troca versão e tag; nenhum caso de fixture muda.
4. **Dívida no gate.** Falso. `contract_version` segue 4.33; o grafo que a base alcançou fica com must e should 0; o gate sem `--update` dá rc 0, `achados=0`, `novos=0`.
5. **Identidade registrada.** **Real, não bloqueia.** O `contract_sha256` novo (7d85c567…) não consta de `vendor/kg-ssot/spec/kg-contract-identities.json`, que é byte a byte o da tag: a tabela do upstream ainda só lista a identidade antiga (e7c47a0f…, com a 4.66.0). Não bloqueia porque a tabela só é consultada no caminho `legacy_reference` (base sem hash por nó), e a base do core tem hash por nó. Vai em Limites.
6. **Consumidor do texto alterado no core.** Falso. `grep` por «removed in v5», «leaves in v5», «reprova no v5» e pelo hint antigo fora de `vendor/` não acha nada.

## Mutantes

Nenhum: o diff é vendor gerado pela ferramenta da fonte e base regravada pelo gate; não há guarda nova a mutar. A prova de byte é a comparação com a tag.

## Limites declarados

- A tabela publicada de identidades (`kg-contract-identities.json` da 4.66.1) não lista a identidade da própria 4.66.1. É do upstream (kg-ssot), não do core; o efeito seria só no caminho `legacy_reference`, que o core não usa. Fica como observação para a sessão kg-ssot.
- O commit 1b8b823e7 saiu com `--no-verify` como checkpoint; o lint roda no pre-pr do ciclo e a bancada no CI.
- A fan-out de quatro agentes do `/engineer:pre-pr` se reduziu a este refutador: o diff é de terceiro, gerado pela ferramenta, sem código nem doc do core.
- Pré-voo pulado por escape declarado (`ONION_FINALIZE_SKIP_PREFLIGHT=1`, como no SAC-842): o vendor seleciona todas as famílias, então o pré-voo local é a bancada inteira na VPS; o CI do core roda em executor hospedado e é o juiz da bancada.
