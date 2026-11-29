---
branch: chore/kg-ssot-4.57.0
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: d1f11beb571a0f5f6a4a789933c9811b18eff42672f8991d00dfcc975aa843aa
reviewed_code_sha256: adca35796d9a623a35d7d630b2b40c3fd9b563195c98819d657877f860f4dc10
findings_total: 11
findings_real: 10
findings_blocking: 0
tokens: 422956
duration_min: 14
findings_fixed: 7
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

5. **A REGRA 121 dava 9.299 HARD no update** (achado do `pr-finalize`, não do refutador): o hash por nó que a 4.57.0
   grava em `.kg-ssot/gate/graphs/*.json` é hex misto, e a camada HEX-NAO-CONFERIDO-EM-DADO o lia como commit. Real,
   bloqueava. Curado em `.claude/validation/private-repo-cite-check.sh`: a base gerada sai do escopo de dado; o
   `accepted/` (motivo escrito por humano) e o `contract.json` seguem julgados. Bancada (s) nos dois lados; o mutante
   sem a cura reprova (medido).
6. **2ª passada isolada sobre a cura:** a exclusão só por caminho deixava escapar um JSON plantado à mão. Real, não
   bloqueava. Curado: sai só o arquivo cujas chaves são todas do gravador do `kg_gate.py`; a bancada prova o plantado.

7. **O CI reprovou o caso `profundidade-tab-inicial` do harness do kg-writer no piso 3.12** (achado do CI): com o
   PyYAML 6.0.4, a libyaml recusa o tab na linha 1 por erro de parse, antes do teto de aninhamento. Real, bloqueava.
   Curado em `ops/mcp-onion-kg-writer/selftest.py`: a recusa de parse vale nos dois caminhos; a invariante (não compõe,
   não grava, processo vivo) segue cobrada. Local sem libyaml: `TOTAL 66`, PASS.
8. **3ª passada isolada sobre a cura do caso (APPROVED):** o comentário dizia «na linha 1» sem medir na 6.0.4. Real,
   não bloqueava. Curado: «erra antes do teto», com a linha exata declarada como não medida.
9. **Cobertura perdida:** com o 6.0.4 no piso 3.12, nenhum caso exercita a libyaml seguindo onde o parser puro erra.
   Real, não bloqueia (os casos fundos seguem cobrindo o teto, e o armazém tem o próprio `_too_deep`). Declarado no
   comentário do caso como dívida.
10. **O CI reprovou o mutante `profundidade-tab-inicial` da bancada** (achado do CI, run 46249090364): com o 6.0.4 no
    runner, a libyaml também erra no texto antes do teto, e o mutante ficou equivalente COM libyaml. Real, bloqueava.
    Curado em `.claude/validation/lint-selftest.sh`: a bancada mede a divergência no próprio texto (`tab_diverges`) e
    só exige a mordida quando ela existe; erro da sonda falha fechado. 4ª passada isolada: APPROVED (sonda = 1 no
    3.12 com 6.0.1 + libyaml, 0 no 3.15 sem libyaml).
11. **A equivalência com libyaml presente é a mesma cobertura perdida do 9.** A linha de PASS imprime `libyaml=` para
    ela aparecer. Dívida: achar um texto que ainda divirja na 6.0.4.

## Catraca
O PR não toca nenhum caminho de `_guard_paths` do `ops/pr-merge-verified.sh` (derivado do `ops/moat-targets.tsv`):
`vendor/kg-ssot/`, `.kg-ssot/gate/` e `.claude/validation/private-repo-cite-check.sh` não estão na lista. A base do gate é catraca de dívida do contrato, mas não
catraca do merge.
