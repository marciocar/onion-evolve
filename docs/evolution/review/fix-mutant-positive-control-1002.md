---
branch: fix/mutant-positive-control-1002
pr: 1873
date: 2026-12-09
reviewed_diff_sha256: 9bd5a65fb2dba4d6032bf7358c4dd50d301687ea5eee3efe0b9fcc08704e5a75
reviewed_code_sha256: 2bd08a0352e6cbc472f8e3b6542005ef79fd1dcb70b0d9370755acd51011e196
reviewed_head: 72e834e6b
findings_total: 48
findings_real: 46
findings_blocking: 14
tokens: 700000
duration_min: 64
findings_fixed: 31
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose (refutador isolado, só leitura, mktemp, sem troca de HEAD), 13 passadas — a 1ª no head f920109c4 (REJECTED, 6 achados, 2 blocking), a 2ª no delta das curas no head d47be4525 (REJECTED, 4 achados, 2 blocking), a 3ª no delta da 2ª cura no head 8a877d8cb (APPROVED, 1 achado especulativo, não bloqueante), a 4ª no delta 4fc7333da (REJECTED, 3 achados, 1 blocking: a (i) comparava com a ponta da origin/main) a 5ª no delta da cura no head e0b73e859 (APPROVED, 2 achados não bloqueantes), a 6ª no delta da cura do pre-pr no head 47e2bf949 (APPROVED, 1 achado não bloqueante) e as passadas 7 a 13 no delta 46e5d1b56..69a581358 (todas REJECTED, 14 achados, 8 blocking, todos curados; a cura da 13ª foi verificada pelo core com mutante, sem passada isolada)
nota: "catraca do controle positivo de mutante (SAC-1002): curas das vácuas medidas (private-name, vps-exposure c), controle positivo em stt-service, mcp-onion-kg, mcp-onion-kg-writer e a2a-revocation-mutants, e a família mutant_positive_control com linha de base de 84 escopos medida pela sonda; os 5 bloqueantes do refutador foram curados e medidos"
---

# Passada adversarial: `fix/mutant-positive-control-1002`

## O que muda

- `.claude/validation/lint-selftest.sh`:
  - helper `_mutant_clean_control`;
  - controle positivo em private-name (m0), vps-exposure (c0), stt-service (w0), mcp-onion-kg (m0) e mcp-onion-kg-writer (m0);
  - `grep -c … || true` no federation-projection;
  - família `mutant_positive_control`, com o leitor `_mpc_scan`.
- `.claude/validation/mutant-positive-control-ledger.txt` (nasceu como `mutant-positive-control-baseline.txt`, renomeado em a1c875ce8; assinatura na 1ª linha desde 9874dc2ac): 84 escopos, cada um com a evidência da sonda.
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

### 7ª a 13ª passada, delta 46e5d1b56..69a581358 (REJECTED em todas)

O delta é o do ramo depois do rebase: 46e5d1b56 é o carimbo do ciclo que seguiu o 47e2bf949 (o efaff973e é o 47e2bf949 rebaseado, conferido com `git range-diff`). As contagens saem dos commits de cura.

#### 7ª passada, cura 50685a9d8

22. (blocking, curado) A linha 3 do ledger citava `ops/mutate-and-restore.sh`, o que viola a REGRA 100 (Superfície que viaja não cita ops/ como se o destinatário o tivesse). Agora cita só o nome do script. O parse pula comentário, então o veredito não muda.
23. (blocking, curado) O merge-base sem o ledger dava «unmeasured» (⊘). Em STRICT, isso reprovava o próprio PR que cria a linha de base. Agora dá «born», e o conteúdo é julgado pelo (a). A fixture ganhou o caso «merge-base sem o arquivo → born».
24. (non-blocking, curado) A mensagem do `_mutant_clean_control` chamava de rc o status do chamador (no trust_topology é a flag `tt_ctl`). Agora a mensagem traz a divergência com os rc reais.

#### 8ª passada, cura c8f61031f

25. (blocking, curado) Um ramo que renomeava o ledger e acrescentava uma entrada saía «born», e o (i) dava ✓. A cura foi a detecção de rename do git (`-M`). A fixture ganhou «rename + cresce → grew». O mutante sem o mapeamento sai «born».

#### 9ª passada, cura e10d5ae5c

26. (blocking, curado) Copiar o ledger para outro nome, aumentar a cópia e apontar o `base=` para ela dava «born»: o `-M` só enxerga rename. A cura passou a decidir pela família do merge-base, não pelo nome do ledger. A fixture ganhou o caso da cópia.

#### 10ª passada, cura 9874dc2ac

27. (blocking, curado) Renomear a família com um `sed` dava «born». Era a mesma classe das passadas 8 e 9: identidade por nome. A cura fecha a classe pela assinatura `# onion-mutant-positive-control-ledger v1` na 1ª linha. O merge-base lê, por `git grep`, todo arquivo assinado e compara a HEAD com a união das entradas. Ledger da HEAD sem assinatura → «unsigned» (✗).
28. e 29. (non-blocking, curados) F2 e F3 da 10ª passada, os dois na extração do `base=` da família do merge-base. Saíram junto com a extração.

A fixture cobre sem origin/main, família ausente, assinatura ausente, main encolhe, cresce, rename do ledger, cópia, rename da família, HEAD sem assinatura, blob ilegível e assinatura citada fora da linha 1. Morrem sete mutantes, em seis grupos (é a lista do commit 9874dc2ac):
- busca por nome;
- união → ok;
- cada ramo de unmeasured → ok;
- checagem na HEAD removida;
- stderr ignorado;
- linha 1 qualquer.

#### 11ª passada, cura 3179c4a35

30. (blocking, curado) A versão da assinatura era o último nome que restava. O merge-base buscava a assinatura exata da HEAD, então subir v1 → v2 no mesmo PR que registra um escopo dava «born». Agora o merge-base casa o prefixo com qualquer versão (`_mpc_sig_re`). A fixture ganhou «bump v1→v2 + cresce → grew».
31. (non-blocking, curado) Uma cópia assinada do ledger em `docs/` entrava na união. Agora o `git grep` do merge-base se restringe a `.claude/validation/`. A fixture ganhou «cópia assinada em docs/ com uma entrada a mais → ignorada».
32. (non-blocking, curado) A assinatura repetida no meio do ledger zerava o contexto do awk. Agora só vale a 1ª ocorrência de cada arquivo.

#### 12ª passada, cura 5f6505d28

33. (blocking, curado) Este achado foi aberto pela cura do 31. Um PR de boa-fé que move o ledger para `.claude/data/` era pego no próprio PR. Depois dele, todo PR sairia «born» e a catraca pararia de medir em silêncio. Agora o ledger da HEAD fora de `.claude/validation/` sai «misplaced <caminho>» (✗), com a cura no texto. A fixture ganhou o caso «ledger da HEAD em .claude/data/ → misplaced».
34. (non-blocking, curado) O regex não casava v2.0. A cura foi o sed tirar « v[^ ]*$» e o regex aceitar `v[0-9][0-9.]*`. A fixture ganhou «bump v1→v2.0 + cresce → grew».

#### 13ª passada, cura 69a581358, sem passada isolada

35. (blocking, curado) Este achado foi aberto pela cura do 34. O sed tirava « v[^ ]*», mas o regex só casava `v[0-9][0-9.]*`. Depois de um bump para v2-rc1 ou v2.0.0-rc.1, todo PR seguinte sairia «born». Agora o regex é `v[^ ]+$`, simétrico ao sed. A fixture ganhou «main já em v2.0-rc.1, PR seguinte cresce → grew».

Esta cura não teve passada isolada. O core a verificou: STRICT com 7 ✓, 0 ⊘ e 0 ✗, e o mutante que volta o regex antigo morre (`rc='born'`).

#### Vermelhos do CI no mesmo delta (não são achados do refutador)

- a1c875ce8:
  - controle positivo no trust_topology, família que entrou na main pelo #1869;
  - a linha de base virou `mutant-positive-control-ledger.txt`, fora do glob `*-baseline.txt` da regen-ensure-from (g).
- 496c99be3: o fecho do mapa para na bancada declarada. O resíduo volta a 49 famílias, abaixo do teto 50 do selector-per-file.
- 1fce25930: as 19 famílias sem tempo entram na tabela de tempos das faixas, como pede o shard-plan (m).

### Pre-pr no delta 46e5d1b56..69a581358 (metaspec, código, docs e testes)

Metaspec APPROVED, docs sem bloqueante, testes sem bloqueante, código REJECTED por um achado:

36. (blocking, curado em 72e834e6b) O `git grep` do merge-base usava `-I`, e o git decide binário pelo atributo da árvore de trabalho e do índice, não do `${mb}`. Um ledger marcado `-diff`/`binary` no `.gitattributes` (ou em `.git/info/attributes`, ou no `core.attributesFile` do usuário) era pulado sem erro (rc 1, stderr vazio), e o (i) saía «born» com o ledger crescido. Reproduzido pelo core num repo descartável (`-I` rc 1 sem saída; `-a` acha a assinatura). Cura: `-a`; a fixture do (i) ganha «ledger marcado -diff no .gitattributes + cresce → grew». STRICT 7 ✓ 0 ⊘ 0 ✗; o mutante que volta o `-I` deixa o (i) vermelho.
37. (non-blocking, limite) `color.grep=always`/`color.ui=always` no config do usuário dá «unmeasured»: falha fechada, só local. Cura possível: `--no-color`.
38. (non-blocking, limite) `_mpc_sig_re` interpola o prefixo sem escape de ERE, e o sed aceita versão vazia enquanto o regex exige um caractere. Inalcançável com a constante atual; a assinatura não pode ter metacaractere de ERE.
39. (non-blocking, limite) Um ledger assinado de fixture dentro de `.claude/validation/fixtures/` entraria na união e esconderia crescimento. Hoje só o ledger casa (`git grep -l` medido pelo revisor).
40. (non-blocking, limite) O caso «blob ilegível» depende de o objeto estar solto; empacotado, a fixture cai em «não montou» (falha fechada).
41. (non-blocking, limite) A fixture não tem dois ledgers assinados no merge-base: o mutante que para no 1º arquivo da união sobrevive (prova do revisor em fixture avulsa).
42. (non-blocking, limite) A fixture não tem HEAD com assinatura de versão antiga: trocar a igualdade exata do «unsigned» pelo regex sobrevive.
43. (non-blocking, limite) O cabeçalho do ledger não explica a assinatura da linha 1 (o que «unsigned» e «misplaced» cobram).
44. (non-blocking, limite) O comentário e o `record_pass` da fixture da (i) dizem «v2 e v2.0» e não citam o caso «main em v2.0-rc.1»; o dado de `sig_v20` é `v2.0-rc.1`.
45. a 47. (non-blocking, curados no resíduo em 72e834e6b) O resíduo citava o nome antigo do ledger, contava «sete mutantes» numa lista de seis grupos e tinha `pr: pendente`.
48. (non-blocking, limite) `ops/testing/selftest-family-times.tsv` não tem linha da `mutant_positive_control`; ela ganha tempo depois de rodar na main, como diz o commit 1fce25930.

Os limites de 37 a 44 e o 48 seguem a regra combinada para este fecho: achado não bloqueante vira limite, não cura.

### Lição das 13 passadas

Foram 13 passadas e um bloqueante no pre-pr, por dois motivos:
- A classe «identidade por nome» só foi curada na 11ª. As passadas 8, 9 e 10 curaram três instâncias da mesma classe (nome do ledger, cópia, nome da família) antes de a cura atacar a classe. A 11ª achou o último nome, a versão.
- Duas curas de achados não bloqueantes abriram achados bloqueantes. A restrição a `.claude/validation/` (31) abriu o 33. O regex de v2.0 (34) abriu o 35.

Mecanismo: o SAC-1073 e o SAC-1083 carregam a cura no processo. Os dois pedem o mesmo:
- curar a classe, não a instância;
- achado não bloqueante vira limite, não cura no meio do ciclo.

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
- Limites da catraca de crescimento (i), não bloqueantes:
  - CRLF e BOM no merge-base: falha fechada, e só com a main já vermelha. Na HEAD dão «unsigned» (✗).
  - `$1` fora da raiz do repo.
  - `.claude/validation` como symlink.
  - `realpath --relative-to` só existe no GNU.
  - Apagar a assinatura E a catraca juntas é sabotagem. Quem pega é a guarda de inventário de famílias.
  - Uma cópia assinada fora de `.claude/validation/` fica fora da união, por desenho.
- O hook do recibo do ciclo perdeu dois recibos do `/engineer:work`: o hash de um transcript de 196 MB levou 10,7 s, acima do teto de 10 s. Registrado como SAC-1036.
