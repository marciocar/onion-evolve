---
branch: fix/kg-adapter-capabilities-first
pr: pendente
date: 2026-12-13
reviewed_diff_sha256: 6b9994253a762bdce5f4c3083e49675b38d18e7a5f42dd4dc82a2c49c600e368
reviewed_code_sha256: fb75034bc5bb4e94077627d2e6c13df15b2afdb1cde121887d617cc27f8d6c32
reviewed_head: 53d94a202
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 55000
duration_min: 10
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: refuter-1191 (code-reviewer, cópia mktemp só leitura)
nota: "tokens e duração estimados pelo core: o relatório do refutador não trouxe a contagem; f7a1693a9 é só o carimbo do ciclo sobre o head lido"
---

# Passada adversarial: `fix/kg-adapter-capabilities-first`


## O que muda

- `.claude/utils/task-manager/adapters/kg.py`: `kg_store` e `yaml` carregam em `load_store()`, chamada no `main()` depois do
  `--capabilities` e da recusa de verbo desconhecido (SAC-1191). Verbo real sem a kg-ssot segue rc 2 com a mesma mensagem.
- `.claude/validation/task-manager-kg-bench.py`: caso `(novendor)` numa árvore sem `vendor/kg-ssot` (`--capabilities` rc 0 com
  a lista declarada, REGRA 104 verde, `item.list` rc 2 sem traceback); o caso reprova o `kg.py` de origin/main.
- `.claude/validation/lint-selftest.sh`: piso da família `task-manager-kg` 15 casos / 35 mutantes.
- `.claude/utils/task-manager/adapters/kg.md`: a prosa diz que o `--capabilities` responde sem o vendor.

## Achados

1. (non-blocking) Fail-open não há: sem a kg-ssot, os 13 verbos saem rc 2, sem traceback e com a mensagem; verbo desconhecido e vazio também saem rc 2.
2. (non-blocking) Sem vendor, o `--capabilities` é igual ao tsv e a REGRA 104 (Executável do adapter e declaração de capacidades listam os mesmos verbos) sai rc 0. O kg.py de fb9dba139 dá HARD executavel-mudo: o caso reprova a main antiga.
3. (non-blocking) Com vendor, nada regride: bancada 15/15 e 35/35. O único consumidor externo (env-check.sh:181) chama o kg.py como processo.
4. (non-blocking, LIMITE) `c_novendor` e `c_parity` ignoram o rc do executable-check.sh.
5. (non-blocking, LIMITE) A falta do PyYAML não tem caso. Medido à mão num venv --without-pip: `--capabilities` sai rc 0 e o verbo real sai rc 2 com «faltou: yaml».
6. (non-blocking) O seletor do CI sai seletivo (146 famílias), sem failsafe; nenhum ajudante novo no lint-selftest.sh.
7. (non-blocking) O texto (kg.md, comentário, resíduo) bate com o código.

## Mutantes

Da sessão de execução (não do refutador): três mutantes novos mordem o `(novendor)` — import de volta no topo do
módulo (rc 1, traceback), `load_store()` antes do `--capabilities` (rc 2) e verbo real sem `load_store()` (rc 1,
AttributeError). Bancada: 15/15 casos, 35/35 mutantes, cópia limpa verde.

## Limites declarados

- Achados 4 e 5: a cura vai no card SAC-1202, que está pronto e espera a carga ficar abaixo de 12. Entra o rc no `c_novendor`/`c_parity` e o caso `(noyaml)`, cada um com mutante.
