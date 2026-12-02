---
branch: chore/vendor-kg-ssot-4.62.0
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: 0278f3508d856827bedb15f179c37ed288b83950c30824c85df5b4c8f2f2edef
reviewed_code_sha256: 996aace9a389e87e61a24416608741527a05ed05b3e02cc628bd381fdc5afcde
findings_total: 4
findings_real: 3
findings_blocking: 0
tokens: 231827
duration_min: 17
findings_fixed: 4
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, sem o contexto da conversa), 3 passadas
nota: "subida de dependência (vendor kg-ssot 4.61.0 → 4.62.0, SAC-632) com a atestação conferida; o kg-projection.sh perde o contorno kg_only() e lê os baldes kg_* do produto; o PR toca guarda (kg-projection.sh, lint-selftest.sh): o merge é do maestro"
---

# Passada: `chore/vendor-kg-ssot-4.62.0`

## O que muda

- **`vendor/kg-ssot` sobe de 4.61.0 para 4.62.0.**
  - Veio pela tag `kg-ssot-v4.62.0`, commit 8189f529ee49, 1115 arquivos.
  - Rodou `kg_vendor.py update --verify-attestation`, com rc 0. A atestação passou, sem contorno.
  - O sha da tag confere com o GitHub: `git ls-remote` deu `refs/tags/kg-ssot-v4.62.0^{}` = 8189f529ee49….
- **A 4.62 (SAC-632) muda os baldes da página que só tem `kg:`.**
  - Os avisos dela agora saem em `kg_uncited`, `kg_elsewhere`, `kg_outside` e `kg_superseded_cited`.
  - Os baldes sem prefixo ficam só com as páginas que têm `projection_of`.
- **`.claude/validation/kg-projection.sh`.**
  - **Sai o contorno `kg_only()`.** Ele relia o frontmatter de cada página, porque a 4.61 misturava os dois tipos de página nos mesmos baldes.
  - **A guarda lê os baldes `kg_*` do JSON do produto** e os conta como INFO, fora do rc. A tupla `KG_INFO` lista os baldes.
  - **A semântica do caso (r) fica a mesma:** a página que só tem `kg:` não reprova, e a página com `projection_of`, até com a chave entre aspas, segue reprovando.
  - **JSON da 4.61:** quando o JSON traz `kg_pages` sem os baldes `kg_*`, a guarda sai com rc 2 («não pude julgar») em vez de misturar.
- **Curas dos 3 achados do refutador.** Nenhum bloqueava, e os três foram curados no mesmo PR.
  1. **Vacuidade.** O `pages` do produto conta também a página que só tem `kg:`. Assim, uma página `kg:` rastreada mascarava uma página `projection_of` não rastreada, com rc 0. Agora o teste usa `pages - kg_pages`, e o caso sai com rc 2.
  2. **`unanchored`.** O produto 4.62 sai com rc 1 quando acha `integrity.projection-unanchored`, mas a guarda não lia esse balde e dizia que o rc e o JSON discordavam (rc 2). Agora sai `HARD NAO-ANCORADA` por parágrafo, e o balde entra no `judged_hard`. Era um defeito antigo, curado aqui.
  3. **Avisos que sumiam sem contar.** `kg_missing`, `kg_unresolved`, `kg_broken` e `kg_mismatch` agora entram no INFO.
  4. **Nota da 2ª passada.** A linha INFO passa a nomear também o `kg:` fora do `projection_of`. Mudou só a string, e a 3ª passada conferiu.
- **`.claude/validation/lint-selftest.sh`, família `kg_projection`.**
  - **(r):** agora tem dois mutantes do mecanismo novo. Um lê o `kg_uncited` como achado, e então a página só com `kg:` reprova. O outro esvazia os baldes INFO, e então o aviso some.
  - **(s), caso novo:** cobre os 3 achados, com um mutante por achado.
  - **(f):** ganhou o JSON da 4.61, que deve dar rc 2.
  - **(m):** o mutante m4 da vacuidade foi ajustado à linha nova.
  - Cada mutante exige que o arquivo mude (`cmp`) e que a saída tenha conteúdo real, para não passar de forma vácua.

## Verificação (2026-12-02)

- `bash ops/kg-gate-ci.sh`: rc 0.
  - Vendor intacto, 286 grafos, 284 passando no MUST e 2 na dívida herdada.
  - A catraca de dívida não mudou: `trace-not-a-path` segue em 1664 e `web-evidence-without-valid-from` em 664. Nada a ajustar.
- `kg-projection.sh` no core real: rc 0 e 0 achados. São 174 páginas, 1224 ids citados e 938 que resolvem. Saíram 376 avisos INFO, fora do rc.
- `lint-artifacts.sh`: rc 0, sem HARD.
- Família `kg_projection`: 20 de 20, com os mutantes mordendo.
- Bancada completa local: ver «Bancada completa» abaixo.

## Refutador

- **1ª passada, sobre o diff fora do vendor.**
  - Não achou nenhuma página `projection_of` que deixasse de reprovar, nenhuma página só com `kg:` que reprovasse, nem recusa indevida da 4.62.
  - Os mutantes de (r) e (f) mordem.
  - Os 3 achados acima foram curados.
- **2ª passada, sobre as curas.** «Sem defeito que bloqueie ou que deva corrigir.» Testou também a página com os dois campos: segue `HARD ID-AUSENTE`, e o `kg_mismatch` entra no INFO. Deixou uma nota sobre a redação da linha INFO, curada.
- **3ª passada, sobre a troca da string.** «Confere»: os `grep 'INFO 1 aviso'` de (r) e (s) seguem casando, e nenhum comportamento mudou.

## Bancada completa

- **Comando:** `ONION_SELFTEST_FULL=1 ONION_LOAD_PRIORITY=P2 lint-selftest.sh --jobs 4`, rodado sobre o HEAD 9ca94901a (código final), em 02/12.
- **Resultado:** 9189 passaram e 2 falharam (rc 1). Nenhuma das duas falhas é do diff, e as duas vêm do Claude Code do ambiente:
  - **`radar-staleness: (a)`.** A REGRA 65 dispara na fixture porque a sessão roda o Claude Code 2.1.333 e o disco já tem o 2.1.334: o aviso diz «esta sessão roda o Claude Code 2.1.333 mas o disco já tem 2.1.334». Isso depende do processo, não do repo.
  - **`cited-directive: (f) DERIVA`.** É o TETO do `cited-directive-check.sh`: «o COMPORTAMENTO do motor mudou no binario 2.1.334: re-extraia». O binário do disco andou, e a re-extração é da rodada `/meta:cc-update` do 2.1.334, já em curso na worktree `cc-update-1202`.
  - O diff não toca a REGRA 65, o `cited-directive-check.sh` nem as famílias deles. Os arquivos fora do vendor são `kg-projection.sh`, `lint-selftest.sh` (só a família `kg_projection`) e `testing-inventory.md`.
- **Repetição na origin/main limpa:** tentada, mas o load-lease não liberou a vaga com a carga em 12 a 15. Fica declarada, não feita.
- **Primeira tentativa:** foi serial (`JOBS=1`), passou de 1 hora e foi parada. A vaga da máquina estava tomada por outra bancada.
- `docs/onion/testing-inventory.md` foi regenerado: 2950 sítios de asserção (eram 2949), porque o caso (s) é novo.
