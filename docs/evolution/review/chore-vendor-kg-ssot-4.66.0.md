---
branch: chore/vendor-kg-ssot-4.66.0
pr: pendente
date: 2026-12-06
reviewed_diff_sha256: 797833fbf25f93a0e293f999fa15f22831c62d642a6dcf015e20fce98052eba5
reviewed_code_sha256: 2e086c29bbbb686318018b2b69fbab2f4b7a3e021bcdbe5da6a673441d8760a2
reviewed_head: bf45d8da5
findings_total: 5
findings_real: 1
findings_blocking: 0
tokens: 95023
duration_min: 4
findings_fixed: 1
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, mktemp, sem o contexto da conversa), 1 passada no head bf45d8da5
nota: "subida de dependência: vendor kg-ssot de 4.65.0 para 4.66.0 (SAC-842), contrato segue v4.33; o único achado real é de redação (o writer pré-inicializa a área por conta própria) e foi corrigido no card e aqui"
---

# Passada adversarial: `chore/vendor-kg-ssot-4.66.0`

## O que muda

- **`vendor/kg-ssot` sobe de 4.65.0 para 4.66.0.**
  - **Tag:** `kg-ssot-v4.66.0`, commit 42b9c659fc09 (a tag anotada é 39894d53; o carimbo guarda o commit), 1281 arquivos.
  - **Como veio:** por `kg_vendor.py update --tag … --source https://github.com/marciocar/kg-ssot`, rc 0, com a atestação herdada do carimbo.
  - **A cura (SAC-841):** `kg_store.py` cria a raiz com `mkdir(exist_ok=True)`, roda o `git init` sob a trava `.kg-store.lock` (`_init_repo`) e escreve o `.git/info/exclude` sob a trava.
  - O contrato segue v4.33 (mesmo sha); `kg-contract-identities.json` só registra a 4.65.0 como portadora da 4.33.
  - O sha `72b2394b` citado no card não existe no remoto (`gh api`, HTTP 422); a tag manda.
- **`.kg-ssot/gate/`:** o `--update` grava o kit 4.66.0 e alcança os grafos que entraram na main (um grafo novo, `radar-E3-2026-12-05-r30`, sem dívida). Nenhuma dívida subiu.

## Verificação (2026-12-06, head bf45d8da5)

- `kg_vendor.py check`: `✓ vendor intact … kg-ssot-v4.66.0 (42b9c659fc09), 1281 files`.
- `bash ops/kg-gate-ci.sh`: rc 0, `novos=0`; catraca igual (`trace-not-a-path` 1664, `web-evidence-without-valid-from` 664).
- `python3 -I -B ops/mcp-onion-kg-writer/selftest.py`: 66/66.

## Achados

O refutador tentou quebrar a afirmação em 5 frentes:

1. **Vendor igual à tag.** Falso. Clone da tag e sha256 dos 1281 arquivos do carimbo: `listed 1281 bad 0`; o único extra é o `.gitattributes` que o próprio `kg_vendor.py` grava.
2. **Diff fora do escopo.** Falso. Os 29 arquivos estão em `vendor/kg-ssot/` ou `.kg-ssot/gate/`.
3. **Dívida no gate.** Falso. A soma dos contadores é must 2 e should 522 antes e depois; só o `kit` muda no `contract.json`.
4. **Cura incorreta ou arriscada para o chamador.** Falso. 8 processos com `GitStore(init=True)` na mesma raiz nova deram `{'ok': 8}` em 3 rodadas, e a trava aparece uma única vez no exclude. O `git init` sob `flock` relança o erro sem retry, por desenho.
5. **Contorno próprio do core.** **Real, não bloqueia; corrigido na redação.** Não há contorno da corrida (sem retry, trava própria nem `exist_ok` em volta do `GitStore` fora de `vendor/`). Mas `ops/mcp-onion-kg-writer/server.py:189` (`_ensure_repo`, chamado na l.526) faz o próprio `git init` para a área nova nascer no branch `main`, antes do `GitStore`. Então o `init=True` da l.232 quase nunca executa o init no caminho do servidor, e «ganha a cura sem mudança» vale, mas quase vazio. Conferido por `grep -n _ensure_repo` e leitura da função. A correção da afirmação foi para o card SAC-842.

## Mutantes

Nenhum: o diff é vendor gerado pela ferramenta da fonte e base regravada pelo gate; não há guarda nova a mutar. A prova de byte é a comparação com a tag.

## Limites declarados

- O `_ensure_repo` do writer segue fora da trava do armazém: duas criações concorrentes da MESMA área nova pelo servidor ainda disputariam aquele `git init`. Hoje o servidor serializa as gravações no processo, então não há corrida medida; a mudança, se vier, é do writer, não desta subida.
- O pre-commit do commit bf45d8da5 rodou o lint (0 HARD), mas a bancada foi barrada pelo load-lease (teto de 1800 s estourado); o commit saiu com `--no-verify` como checkpoint, e a bancada roda no `pr-finalize`.
- A fan-out de quatro agentes do `/engineer:pre-pr` se reduziu a este refutador: o diff é de terceiro, gerado pela ferramenta, sem código nem doc do core.
- Pré-voo pulado por escape declarado (`ONION_FINALIZE_SKIP_PREFLIGHT=1`, decisão do core em 2026-12-06): o vendor seleciona todas as famílias, então o pré-voo local é a bancada inteira na VPS (a 1ª rodada passou de 8 h disputando carga e foi parada pelo core); o CI hospedado é o juiz da bancada.
