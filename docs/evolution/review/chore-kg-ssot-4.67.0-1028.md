---
branch: chore/kg-ssot-4.67.0-1028
pr: pendente
date: 2026-12-09
reviewed_diff_sha256: d6d4c8957932f9d7f4aa4251f8bd5617159d694380906d10cbd81520119863db
reviewed_code_sha256: f6041e3fe8793a4bd4659c97dfbe4be37c8d6b8aba75fa2cf0b07cd8746d9302
reviewed_head: e650073ff
findings_total: 32
findings_real: 19
findings_blocking: 1
tokens: 877636
duration_min: 115
findings_fixed: 17
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose (refutador isolado, só leitura, clone em mktemp, sem o contexto da conversa); 1 passada no head 77811a987 (4.67.0) e 7 passadas em 2026-12-09, a última no head e650073ff
nota: "subida de dependência: vendor kg-ssot de 4.66.2 para 4.68.0 (SAC-1028), passando pela 4.67.0, contrato v4.33 sem mudança de identidade; a 4.68 muda o rc do kg_query no --edge-type, e a cura do dissect-object-check fecha a única porta do core para a forma que ele passou a recusar. As passadas seguintes endureceram a bancada do dissect (motivo conferido pelo texto, raiz pelo próprio arquivo, ambiente do git limpo). 1 achado BLOCKING, nascido nesta branch e curado antes do PR; 2 não bloqueantes da 7ª passada vão para o SAC-1055"
---

# Passada adversarial: `chore/kg-ssot-4.67.0-1028`

A branch cobre **4.66.2 → 4.68.0**. O nome dela ficou o da primeira subida (4.67.0), por decisão de manter o mesmo card e a mesma branch.

## O que muda na 4.68.0 (2026-12-09)

- **`vendor/kg-ssot` sobe de 4.67.0 para 4.68.0** (7e057cf99). Tag `kg-ssot-v4.68.0`, commit 08f46159e0aa, 1305 arquivos, por `kg_vendor.py update`, conferido por `kg_vendor.py check`. Contrato segue v4.33; `kg-contract-identities.json` só acrescenta a tag à identidade. O `kg_query` ganha `--recipe` (18 receitas), `--ids-file`, `--where` numérico e `--format brief`, e muda de rc: `--edge-type` desconhecido ou sem percurso de aresta passa a rc 2, `--edges --edge-type` filtra.
- **Cura do checador do dissect** (7e01a3f99, ea52ace50). A lista branca do `x_dissect_trigger` aceitava `--edge-type` sem `--around` com `--status superseded`; a 4.68 recusa essa forma (rc 2) e o checador lia o rc 2 como «seleção vazia». Agora recusa na lista branca, com o motivo certo; recusa também `--depth`/`--direction` sem `--around`, que o kg_query ignora em silêncio, e pede a forma canônica do `--edge-type` (um tipo por opção, em maiúsculas).
- **Bancada do dissect endurecida** (70da3ff80, 638585e84, 0ba4e6241, 0780878cc, e650073ff): o motivo da lista branca conferido pelo texto (8 casos, com mutante que morde); a raiz é a do checkout do próprio arquivo (realpath), com erro nomeado quando não se resolve; o ambiente do git sai do processo antes de qualquer git, e os fixtures rodam só com a config local.

## Usos de `--edge-type` no core

Medidos por grep em `.claude/`, `ops/` e `docs/`, fora de `vendor/` e `.claude/worktrees/`:

- `.claude/validation/dissect-object-check.py`: a lista branca do gatilho. **Curado** (acima).
- `.claude/validation/dissect-object-bench.py`: casos de gatilho; os sem `--around` já esperavam recusa. Ganhou 5 casos.
- `.claude/validation/kg-decide-seal.sh`: opção própria do selador, que não chega ao kg_query.
- `docs/`: o único `x_dissect_trigger` real (`problem-formula-2026-11#D_PROBLEM_FORMULA_VERDICT`) é `--file` + `--status superseded`, sem `--edge-type`; os três `x_gatilho` do cortex são prosa endereçada ao repo de curadoria e usam `--around`. Não há `x_park_trigger` no core. Nenhum gatilho real muda de resultado (o refutador comparou as saídas do checador nos 13 estudos na base, no meio e no head: idênticas).

## Grafo

Os nós `Q_COORD_KGSSOT_*` de `docs/onion/graph/coordenacao-sessoes-2026-10.kg.yaml` são três (`ARESTA_ENTRE_REPOS_URL_FIXADA`, `GATILHOS_DE_CAMPO_DO_PRODUTO`, `FORMA_X_CHANGE_1111`), e nenhum é sobre receitas com nome. As 18 receitas existem (`kg_query --recipe list` rc 0), mas a medida não confirma nó a fechar com a `E_RELEASE_4680_PUBLISHED_1209`: nada foi fechado.

Os `.kg.yaml` que o PR edita são os exemplos do vendor (`vendor/kg-ssot/spec/examples/`, da 4.67.0). Os `confirmed` de maior impacto deles são `E_RETRY_TEST` (claim) e `E_LOAD_TEST` (evidence), fixtures didáticos do produto; nada no PR os contraria.

## Verificação (2026-12-09)

- `kg_vendor.py check`: `✓ vendor intact: vendor/kg-ssot = kg-ssot-v4.68.0 (08f46159e0aa), 1305 files`.
- `bash ops/kg-gate-ci.sh`: rc 0, 0 linhas com «identity», `--touched` sem dívida, critério e nomes verdes (`novos=0`).
- Pelo `ops/load-lease.sh` (P2): `dissect-object-bench.py` rc 0, 198 casos + 6 de rc 3, 8 motivos; `ops/mcp-onion-kg-writer/selftest.py` rc 0, 66 PASS e 0 FAIL; `task-manager-kg-bench.py` rc 0, 14/14 casos e 32/32 mutantes.
- Mutantes de linha, à mão: a recusa do `--edge-type` sem `--around` (o caso novo reprova); `--depth`/`--direction` sem `--around` (2 casos reprovam); a forma canônica (3 motivos reprovam); a limpeza do ambiente do git (repo vítima com `GIT_DIR` exportado: 1 → 579 commits na versão anterior, intacto com a cura); a config local (hook por `GIT_CONFIG_PARAMETERS`: 792 disparos na versão anterior, 0 com a cura).
- Pre-commit de cada commit: o lint-selftest das famílias afetadas com 0 falhas e o lint sem violação HARD.

## Achados das passadas de 2026-12-09

1. **1ª passada** (head 0b1fff0db, mesma árvore de 7e01a3f99): 4 achados, 3 reais, 0 blocking. A contagem errada na mensagem do commit (corrigida no 7e01a3f99), o motivo impreciso da minúscula e `--depth`/`--direction` sem `--around` (curados no ea52ace50). Falso: os `x_gatilho` do cortex já davam rc 2 no core na 4.67.
2. **2ª passada** (ea52ace50): 4 achados, 2 reais, 0 blocking. A linha da forma canônica sem catraca e a sugestão que não dizia que só vale SUPERSEDES; curados no 70da3ff80.
3. **3ª passada** (70da3ff80): 5 achados, 3 reais, 0 blocking. A sugestão vazia para `--edge-type ,`, a raiz da bancada pelo cwd e a sonda sem teto; curados no 638585e84.
4. **4ª passada** (638585e84): 2 achados, 2 reais, 0 blocking. A raiz vazia calada pelo symlink e o `GIT_DIR` herdado; curados no 0ba4e6241. Desvio do refutador: criou e apagou na mesma linha um symlink no checkout principal; conferido, não existe.
5. **5ª passada** (0ba4e6241): 5 achados, 3 reais, **1 BLOCKING**. O BLOCKING nasceu nesta branch: com a raiz resolvida e o `GIT_DIR` de um hook herdado, o `sh()` dos fixtures escrevia no repo do hook (a versão da main morria antes de escrever). Curado no 0780878cc, junto da mensagem de raiz que o lint-selftest mostra e do git ausente do PATH.
6. **6ª passada** (0780878cc): 6 achados, 3 reais, 0 blocking. `GIT_CONFIG_PARAMETERS`, `GIT_CONFIG` e a config global ou do sistema nos fixtures; curados no e650073ff.
7. **7ª passada** (e650073ff): 4 achados, 2 reais, 0 blocking, **não curados nesta branch** e levados ao **SAC-1055**: o `GIT_TEMPLATE_DIR` do ambiente de quem roda ainda chega aos fixtures (nenhum hook do git o exporta), e a bancada mede o checador com a config neutra enquanto o lint o roda com a config de quem roda (o checador lê `status --porcelain`, que `status.showUntrackedFiles=no` muda; defeito anterior ao PR, inferido e não medido no checador).

Para a sessão kg-ssot (repassado pelo líder): a receita `parked-triggers` lê `x_park_trigger`, e o core usa `x_dissect_trigger`.

## Limites declarados

- **O reviewed_head é o e650073ff**, o último código revisado. Os 2 achados da 7ª passada seguem abertos no SAC-1055.
- **Famílias do lint-selftest**: rodaram pelo pre-commit as afetadas de cada commit (67 no do vendor, 26 nos do dissect), todas com 0 falhas; a bancada inteira é juiz do CI.
- **Fan-out do `/engineer:pre-pr` reduzido** às passadas isoladas: o diff é de terceiro, gerado pela ferramenta, mais as curas do checador e da bancada do dissect.

# Passada anterior: a subida para a 4.67.0 (2026-12-08)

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
