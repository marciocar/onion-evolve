---
branch: fix/mutant-positive-control-1002
pr: pendente
date: 2026-12-09
reviewed_diff_sha256: cffd366d7173e2280c2d467123a5aac4a0a058c52029a2d63fe456e4e44b00ae
reviewed_code_sha256: a2b16859b091b1dbda9f8c205b40f5458cb6638fbfc6f11426fed09deeb31a2c
reviewed_head: 47e2bf949
findings_total: 21
findings_real: 19
findings_blocking: 5
tokens: 700000
duration_min: 64
findings_fixed: 13
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose (refutador isolado, só leitura, mktemp, sem troca de HEAD), 6 passadas — a 1ª no head f920109c4 (REJECTED, 6 achados, 2 blocking), a 2ª no delta das curas no head d47be4525 (REJECTED, 4 achados, 2 blocking), a 3ª no delta da 2ª cura no head 8a877d8cb (APPROVED, 1 achado especulativo, não bloqueante), a 4ª no delta 4fc7333da (REJECTED, 3 achados, 1 blocking: a (i) comparava com a ponta da origin/main) a 5ª no delta da cura no head e0b73e859 (APPROVED, 2 achados não bloqueantes) e a 6ª no delta da cura do pre-pr no head 47e2bf949 (APPROVED, 1 achado não bloqueante)
nota: "catraca do controle positivo de mutante (SAC-1002): curas das vácuas medidas (private-name, vps-exposure c), controle positivo em stt-service, mcp-onion-kg, mcp-onion-kg-writer e a2a-revocation-mutants, e a família mutant_positive_control com linha de base de 84 escopos medida pela sonda; os 5 bloqueantes do refutador foram curados e medidos"
---

# Passada adversarial: `fix/mutant-positive-control-1002`

## O que muda

- `.claude/validation/lint-selftest.sh`:
  - helper `_mutant_clean_control`;
  - controle positivo em private-name (m0), vps-exposure (c0), stt-service (w0), mcp-onion-kg (m0) e mcp-onion-kg-writer (m0);
  - `grep -c … || true` no federation-projection;
  - família `mutant_positive_control`, com o leitor `_mpc_scan`.
- `.claude/validation/mutant-positive-control-baseline.txt`: 84 escopos, cada um com a evidência da sonda.
- `.claude/utils/federation-transport/a2a-revocation-mutants.sh`: a cópia limpa tem de passar a bancada antes do laço.
- `docs/onion/testing-inventory.md`: regenerado.

## Achados

### 1ª passada, head f920109c4

1. (blocking, curado) O controle w0 do stt-service rodava em outro ambiente que o dos mutantes w1: o `_st_env`, com STT_FAKE e python3 falso. Agora roda no mesmo env e passa pelo mesmo veredito dos quatro padrões.
2. (blocking, curado) O leitor não via alvo em variável, `.js`, `perl` nem alvo sem aspas, e a linha de base afirmava cobrir tudo. Agora vê alvo em variável com marca ou extensão de motor, `perl -p` e `sed -i`. O teto restante está declarado no cabeçalho. 34 escopos novos foram sondados em 2026-12-09.
3. (non-blocking, curado) Helper de topo e `}` dentro de heredoc deixavam o escopo cego. Agora o escopo é qualquer função de topo, e o corpo de heredoc é pulado.
4. (non-blocking, curado) Controle vermelho cortava casos alheios: com `return`, o `--tsv` do private-name e o (w2) em diante do stt não rodavam. Agora só os mutantes deixam de contar.
5. (non-blocking, especulativo, curado) Um byte inválido derrubaria a bancada sob `set -e`. Agora a leitura usa `errors="replace"`.
6. (non-blocking, aceito) A evidência da sonda fica no scratchpad. Cada linha da linha de base passou a trazer a contagem medida, e o cabeçalho declara a ressalva.

### 2ª passada, delta d47be4525

7. (blocking, curado) Um `<<EOF` dentro de aspas abria um heredoc falso e engolia baton_grant, moat_gate e a2a_invite_live. Agora a abertura precisa estar fora de aspas, e um trecho que cruze o cabeçalho de uma família é descartado. Há fixture nova. Medido no arquivo vivo: nenhum trecho cruza família.
8. (blocking, curado) A linha `kg_writer_backup` afirmava controle próprio. Agora diz «NÃO MEDIDO»: a linha de base roda o motor vivo e saiu vermelha (hup-durante-a-cifra), então nenhum mutante foi julgado.
9. (non-blocking, curado) A contagem dos helpers era a da família inteira. Agora a linha declara isso.
10. (non-blocking, aceito) O leitor acusa, por engano, escrita de dado num caminho `${mut*}`. Isso está declarado no cabeçalho, e a linha de base diz «não é mutante» nesses casos.

### 3ª passada, delta 8a877d8cb (APPROVED)

11. (non-blocking, especulativo, aceito) A regra de paridade de aspas também recusa heredoc legítimo quando um apóstrofo aparece antes na linha (`echo "it's"; cat <<EOF`). O efeito é falso positivo, nunca falso negativo. No arquivo vivo há 18 heredocs recusados assim, e nenhum tem no corpo linha que mude o veredito. Os achados 7 e 8 estão fechados e não há regressão: a linha de base é igual ao que o leitor acha hoje.

### 4ª passada, delta 4fc7333da (REJECTED)

12. (blocking, curado) A (i) comparava a linha de base com a PONTA da origin/main. O CI faz checkout do head do PR com `fetch-depth: 0`, então um PR atrasado acusava um falso «CRESCEU» toda vez que a main encolhia a linha de base. Reproduzido num clone: `✗ (i) … CRESCEU … kg_freshness`. Agora o helper `_mpc_growth` compara contra o `git merge-base HEAD origin/main`.
13. (non-blocking, curado) A (i) não tinha prova em fixture, e o mutante `if true` sobrevivia. Ganhou uma fixture em repo git temporário com três casos: cresceu no ramo → grew; só a main encolheu → ok; sem origin/main → unmeasured.
14. (non-blocking, curado) Quando o leitor falhava, a mensagem saía como «família nova … __LEITOR_FALHOU__». Agora o rc do `_mpc_scan` é lido à parte, e a mensagem diz que o leitor falhou e que a catraca não mediu nada.

### 5ª passada, delta e0b73e859 (APPROVED)

- O cenário do achado 12 sai ✓ no código novo e ✗ no velho, no mesmo clone.
- O crescimento verdadeiro segue vermelho: a entrada inventada é pega, e a re-adição pega só pela (i) também.
- Os 4 mutantes do `_mpc_growth` (rev-parse no lugar do merge-base, `comm -13`, sem o `|| unmeasured` do merge-base, `if true`) deixam a família vermelha.
- O achado 14 foi exercido com `return 1` injetado, e a falha parcial não aproveita a saída.

15. (non-blocking, aceito como limite) Tirar o `|| unmeasured` do `git show ${mb}:…` sobrevive à fixture, porque falta o caso «merge-base existe sem a linha de base». Hoje quem pega é a (i) viva; depois do merge, ninguém pega. Cura: um 4º caso na fixture. Fica como fio próprio, com gatilho no próximo PR que tocar a família.
16. (non-blocking, aceito) Com o leitor falhando, a (f) diz «o mutante não aplicou». O vermelho está certo, mas a mensagem não nomeia a causa.

### Pre-pr refeito depois do rewind da REGRA 125 (PR de maquinaria traz o carimbo do ciclo com recibos), no head e0b73e859

Revisores de meta-spec, código, docs e testes:

17. (non-blocking, curado) Na fixture da (i), o crescimento do ramo não era commitado. Por isso um mutante que trocava o merge-base pelo `HEAD` em `_mpc_growth` sobrevivia: um PR que commitasse uma linha nova sairia ok. Agora a fixture commita o crescimento antes de medir.
18. (non-blocking, curado) Os dois `checkout` da fixture rodavam sem `core.hooksPath=/dev/null`. Um `post-checkout` global derrubaria o caso (vermelho falso).
19. (non-blocking, card SAC-1065) O e0b73e859 blindou 19 commits de fixture de outras famílias com `core.hooksPath=/dev/null` e `commit.gpgsign=false`. Fica de fora do escopo declarado no assunto: o pre-commit local travava nessas fixtures. Outros 202 commits e 7 tags anotadas seguem sem a blindagem. As 8 famílias tocadas rodaram verdes em 10/12: 146 ✓, 0 ✗.
20. (non-blocking, limite) O ramo «o leitor falhou» em (a) e em (b-e) não tem caso de bancada que force o `_mpc_scan` a sair com rc≠0. A 5ª passada o exercitou à mão, com `return 1` injetado.

### 6ª passada, delta 47e2bf949 (APPROVED)

- A fixture separa o merge-base, o `HEAD` e a ponta da origin/main.
- Os três mutantes de `_mpc_growth` deixam a família vermelha, e a cópia limpa fica verde:
  - M1 `show HEAD:`;
  - M2 `rev-parse origin/main`;
  - M3 `comm -13`.
- Com a fixture antiga (e0b73e859), o M1 sobrevivia.
- O risco de `set -e` e o de herdar o ambiente do git foram refutados.

21. (non-blocking, card SAC-1065) Os dois `git update-ref` da fixture rodam sem `core.hooksPath=/dev/null` e disparam o hook `reference-transaction`. Num host com hooks globais que falham, isso dá vermelho falso, nunca verde falso. Medido: neste host não há hooksPath global.

### Revisores do pre-pr (1º pre-pr) (metaspec, código, docs e testes), no head 8112f897c

As curas aplicadas depois do head revisado pelo refutador, sem mexer no leitor:
- comparador `_mpc_ratchet` com o caso (h): extra, stale e comentário ou linha em branco, em fixtures;
- caso (i): a linha de base não pode crescer contra a origin/main. Neste PR ele é skip declarado, porque a linha de base ainda não existe na main. O modo de falha não foi exercido;
- `|| echo __LEITOR_FALHOU__` nos dois `_mpc_scan`;
- (m0) do kg-writer vermelho: os mutantes não rodam;
- `unset -f _mpc_fx`;
- `cp` do irmão com `|| true`.

Ficaram como card ou limite:
- a entrada «NÃO MEDIDO» do kg_writer_backup;
- a contagem por família nos helpers;
- a fiação do controle vermelho, sem mutante próprio por família.

## Medido no head 8a877d8cb (o delta até 47e2bf949 foi medido pela 4ª, 5ª e 6ª passadas e pela família mutant_positive_control: 6 ✓, 1 ⊘, 0 ✗)

- Famílias rodadas inteiras, rc 0, sem ✗: mutant_positive_control, private_name, vps_exposure, federation_projection, stt_service, mcp_onion_kg e mcp_onion_kg_writer.
- Lint: 0 HARD e 25 SOFT, todos de fora do diff.
- `a2a-revocation-mutants.sh`: controle positivo verde e 27/27 mortos, medido no head f920109c4; o script não mudou depois.
- Modo de falha da catraca: escopo removido da linha de base e entrada fantasma vira ✗ com a instrução de cura.

## Limites declarados

- A sonda cobre os sítios que ela soube neutralizar (`sed`/`perl` de uma linha, `sed -i`, o python do plugin-write-guard e o `_og_mutate`). Um mutante fora disso segue sem prova. A linha de base diz «nos sítios sondados».
- Na base de origin/main de 2026-12-09, dois casos já saíam vermelhos:
  - cited-directive (f), por deriva do binário do Claude Code 2.1.340;
  - kg-writer-backup «hup-durante-a-cifra», sob carga.
  Os dois não vêm deste diff e não foram curados aqui.
- O hook do recibo do ciclo perdeu dois recibos do `/engineer:work`: o hash de um transcript de 196 MB levou 10,7 s, acima do teto de 10 s. Registrado como SAC-1036.
