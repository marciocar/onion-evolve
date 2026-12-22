---
branch: fix/sac-1608-preflight-scene-browser
pr: 1969
date: 2026-12-22
reviewed_diff_sha256: db125e12335e0e34ab41a96e25349416d7cf1f3ff5e6f5ed9ecf5664596062a7
reviewed_code_sha256: 2d60dc8d72fba251c821a23342d596d987e48fb98aa8073b34ab12734b49b502
reviewed_head: ea40228ba15c8c9cc42546f176dad17ffcd53a65
findings_total: 6
findings_real: 4
findings_blocking: 0
tokens: 75000
duration_min: 63
findings_fixed: 0
verdict: APPROVED
elenxo: true
reviewer: refutador isolado em duas passadas (refute-1608 no 881871ae9; a 2ª só do delta sed→awk no ea40228ba), cópia mktemp, só leitura, default reprovado
nota: "Medição independente do notebook do core: preflight_families 60 ✓ / 0 ✗ / 0 ⊘ no mesmo head."
---

# Passada adversarial: `fix/sac-1608-preflight-scene-browser`

## O que muda

O pré-voo (`ops/testing/preflight-run.sh`) preenche o `ONION_SCENE_BROWSER` com o chrome-headless-shell do HOME real antes de rodar a bancada sob `env -i` com HOME temporário. Assim, as famílias scene e scene_tour acham o navegador, e o recibo da bancada completa deixa de ser recusado pelo pulo do t6. O t6 passou a rodar com `--headless`, uma melhoria que o corpo do PR não declarava.

## Achados

1. (non-blocking, lacuna no teste) O mutante mA, `HOME="${home}"` antes do preenchimento, sobrevive ao caso (b2). O `_pf_run` extrai só o trecho do `if` até `rc=$?`, então não guarda a ordem «antes do HOME». O código atual está certo: o pré-voo nunca troca o próprio HOME, e o HOME temporário só entra no `env -i` da l.252.
2. (non-blocking, lacuna no teste) O mutante mB, sem o `[ -x ]` no laço, também sobrevive. O efeito é inofensivo, porque a bancada confere o `-x` de novo.
3. (non-blocking, texto) O corpo do PR dizia que o t6 «pulava sem dizer». É falso: o código antigo já tinha o `record_skip`, e o defeito real era o recibo da completa ser recusado. O corpo foi corrigido.
4. (non-blocking, já existia antes do PR) O `-x` aceita um diretório como navegador, tanto no pré-voo quanto na bancada. Isso daria vermelho, não verde falso.

## Mutantes

Os 8 mutantes do PR reprovam. A família preflight_families saiu verde em 2 rodadas, com o (b2) ✓ e 0 ✗. Os sobreviventes mA e mB estão acima, como lacuna declarada.

## Limites declarados

- O t6 sem navegador não foi medido de ponta a ponta: a família scene_tour sob `env -i` ficou presa no load-lease, com carga 26. O `_scene3d_browser` com HOME falso dá `br=[]`, e com `br` vazio o t6 cai no `record_skip`.
- O `preflight-run.sh` real e as famílias scene e scene_tour completas não foram rodados pelo refutador. O braço A do notebook, a completa estrita, cobre isso, com recibo.
- O fechamento das lacunas mA, mB e do `-x` aceitando diretório vai para o card KG-351.

## 2ª passada: só o delta sed→awk (head `ea40228ba`)

Depois da 1ª passada, a extração da `_scene3d_browser` no `_pf_run` do `lint-selftest.sh` trocou o `sed -n '/^_scene3d_browser() {/,/^}$/p'` por `awk`: a guarda de âncora (0) da selftest-lanes acusava a âncora sed de morta (ela exclui o próprio `lint-selftest.sh` do pote, onde o símbolo vive). Um refutador novo, isolado, mediu só esse delta numa cópia `mktemp`. Veredito: APPROVED, com 2 achados e nenhum real.

- A extração do awk é byte-idêntica à do sed no arquivo real: `cmp` deu IDENTICAL, 7 linhas cada, e há uma definição só (l.80317). O resultado se repete em gawk 5.2.1 (o do sistema), mawk, nawk, busybox e `gawk --posix`.
- Com o mutante que renomeia a função, a extração sai vazia, o stub dá `command not found` e o (b2) dá FAIL, caindo no `record_fail`. O caso reprova: não há verde falso.
- A guarda (0) acusa `DEAD: _scene3d_browser` no pai e fica limpa no novo. Pelo runner real, `✓ selftest-lanes: (0) as 23 ancoras de sed ... resolvem`.
- Achado 1, não real: o `gawk --traditional` diverge. É um modo que nenhum caminho do runner usa.
- Achado 2, não real: âncora em `awk` fica invisível à guarda (0). Essa classe já existia antes, e aqui quem protege é o próprio (b2).

Limites: o (b2) foi medido pelas funções reais extraídas do commit, não pelo runner inteiro. A carga e o teto de 25 min não deixaram a família preflight_families completar.

O `ea40228ba` é um objeto de commit criado com `git commit-tree` a partir do índice sem o resíduo, com pai `881871ae9`. Ele só existe para o refutador ler o código antes do commit. Com o PR aberto, a REGRA 56 barra o commit de código sem o resíduo, e o resíduo exige um head que reproduza o código. O commit da branch carrega o MESMO código mais este resíduo. A prova é `git diff ea40228ba <commit da branch> -- . ':(exclude)docs/evolution/review'`, que sai vazio.
