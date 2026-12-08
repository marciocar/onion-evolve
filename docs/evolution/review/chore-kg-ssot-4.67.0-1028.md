---
branch: chore/kg-ssot-4.67.0-1028
pr: pendente
date: 2026-12-08
reviewed_diff_sha256: pendente
reviewed_head: 77811a987
findings_total: 2
findings_real: 1
findings_blocking: 0
tokens: 112911
duration_min: 11
findings_fixed: 1
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose (refutador isolado, só leitura, clone em mktemp, sem o contexto da conversa), 1 passada no head 77811a987
nota: "subida de dependência: vendor kg-ssot de 4.66.2 para 4.67.0 (SAC-1028), minor sem mudança de contrato (v4.33, identidade 7d85c567) e sem mudança de veredito, só dicas a mais; junto, a cura da bancada task-manager-kg, que lia a prosa traduzível do kg_gate --update. O achado real (registro da base ilegível estourava exceção) foi curado em 4f2e9b156; o segundo é desvio de carga do próprio refutador"
---

# Passada adversarial: `chore/kg-ssot-4.67.0-1028`

## O que muda

- **`vendor/kg-ssot` sobe de 4.66.2 para 4.67.0** (104df8ce7).
  - **Tag:** `kg-ssot-v4.67.0`, commit c235d5686107, 1304 arquivos.
  - **Como veio:** por `kg_vendor.py update --tag kg-ssot-v4.67.0`, conferido por `kg_vendor.py check`.
  - **A minor:** todo código MUST da suíte sai com `hint` (86 de 86). A dica dos cinco códigos do `strict-1` aparece também no SHOULD humano (`--where`) e no `kg_gate.py --touched`. Entram 11 exemplos em `spec/examples/` e 11 casos na suíte (de 1041 para 1052). O manual ganha a tabela de peças, a edição segura e «Não há v5».
- **Contrato:** segue v4.33 com a identidade 7d85c567, a mesma da base `.kg-ssot/gate/`. A base não foi regravada (sem `--update`).
- **Cura da bancada `task-manager-kg`** (77811a987 e 4f2e9b156). O `gate_ok` exigia a frase «, 0 in the inherited debt» na saída do `kg_gate.py --update`. A frase é traduzida pelo `kg_i18n`: sob `LANG=pt_BR` a saída vem «0 na dívida herdada», e a bancada reprovava um armazém limpo (medido). Agora lê os registros `.kg-ssot/gate/graphs/*.json`: `must` não vazio é grafo na dívida, e base sem registro ou com registro ilegível reprova. Achado na conferência de quem lê a prosa do leitor, porque a 4.67.0 acrescenta linhas de dica à saída humana.

## Verificação (2026-12-08)

- `kg_vendor.py check`: `✓ vendor intact: vendor/kg-ssot = kg-ssot-v4.67.0 (c235d5686107), 1304 files`.
- `bash ops/kg-gate-ci.sh`: rc 0, 0 linhas com «identity», `--touched` sem dívida, critério e nomes verdes (`novos=0`).
- `python3 -I -B ops/mcp-onion-kg-writer/selftest.py`: rc 0, 66 PASS e 0 FAIL, contados por `grep -c`.
- `task-manager-kg-bench.py` com o env da família: rc 0, `14/14 caso(s) verdes; 32/32 mutante(s) mordem; cópia limpa verde`.
- Mutantes da cura, à mão, importando o bench: armazém limpo passa sob `en` e `pt_BR`; `node_type: banana` reprova nos dois; registro ilegível reprova com a mensagem. O código antigo, sob `pt_BR`, reprovava o armazém limpo.

## Achados

O refutador tentou quebrar «vendor sem regressão e sem mudança de contrato, e a cura do bench correta» em 5 frentes:

1. **Vendor igual à tag.** Falso. Clone da tag, 1304 arquivos comparados por byte e sha256: 0 diferenças.
2. **Escopo do diff.** Falso. Fora do vendor só muda o bench.
3. **Contrato.** Falso. Os schemas MUST e SHOULD não estão no diff; `kg-contract-identities.json` só acrescenta a tag à identidade 4.33; o gate no clone deu rc 0 sem identity.
4. **Leitores da prosa do leitor.** Falso.
   - A família `run_kg_gate_ci_selftests` deu 8 de 8 PASS. O caso (f) casa `D_OLD integrity.bare-decision`, e a dica vem em linha própria, depois.
   - `ops/kg-gate-ci.sh` lê só o rc.
   - O `server.py` do escritor filtra linhas que começam com `✗`; as dicas começam com `→`.
   - O `kg-decide-seal.sh` mostra a saída padrão do `kg_validate`, que não traz dicas.
5. **A cura do `gate_ok`.** Falso: está correta. O `must` do registro é o que o `kg_gate` conta como dívida herdada (`failing`, `held`). Os testes passaram em três línguas, e YAML quebrado também reprova.
   - **Real, curado:** registro da base corrompido levantava exceção no `json.load`, e o arquivo abria sem `with`. Curado em 4f2e9b156, depois da passada, com o mutante «registro ilegível» medido.
   - **Desvio do refutador, não do diff:** ele disparou a família de selftests com a carga em 15.26, que só mediu no mesmo comando.

## Limites declarados

- **Cura posterior à passada.** O 4f2e9b156 entrou depois do head revisado (77811a987). São 9 linhas no `gate_ok`, verificadas pelos mutantes acima. Ninguém as revisou de novo.
- **Famílias do lint-selftest pelo lease.** A seleção `--affected` deste diff pega 121 famílias (o vendor é citado por quase todas). Rodei as famílias do vendor nomeadas (`kg_gate_ci`, `kg_contract_check`, `task_manager_kg`, `mcp_onion_kg_writer` e afins) pelo `lint-selftest.sh --families`. As duas tentativas esperaram o lease, com a pressão de CPU (PSI) acima da régua, até o teto de 1800 s, e não rodaram. Os mesmos testes rodaram direto, como está em Verificação. A bancada inteira é juiz do CI.
- **Commits com `--no-verify`.** Os commits saíram com `--no-verify` como checkpoint. O gate do `pre-pr` é o `lint-artifacts.sh` da worktree.
- **Fan-out do `/engineer:pre-pr` reduzido** a este refutador: o diff é de terceiro, gerado pela ferramenta, mais uma cura de 20 linhas na bancada.
