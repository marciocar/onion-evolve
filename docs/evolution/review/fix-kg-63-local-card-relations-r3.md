---
branch: fix/kg-63-local-card-relations-r3
pr: pendente
date: 2026-12-19
reviewed_diff_sha256: 2c21648906e844e0ce0ee8b47bea5d2d374acb928bbc16d07d1aade9007517ca
reviewed_code_sha256: 2d5275b72a12191e1e67be31fc63ea72f1bd33126b86749b260f1b4193fb8403
reviewed_head: 35ce20ebf
rounds: 6
findings_total: 19
findings_real: 19
findings_blocking: 3
tokens: 0
duration_min: 0
findings_fixed: 15
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: core (quatro passadas isoladas do ciclo e uma leitura do core, na VPS)
nota: "Cinco passadas do core. 1ª no head 3f1e20fac: 6 reais, 2 bloqueantes, 4 curados no 988df04 (a parte 4 foi para o KG-127, o alias não reproduziu). 2ª no delta 3f1e20fac..988df04: 4 reais, 1 bloqueante, 4 curados. 3ª no delta staged sobre o 988df04: 5 reais, 0 bloqueantes, 5 curados. 4ª com execução, sobre o 988df04 mais o delta dd44f287 (sha256 do diff staged contra o 988df04), estado do 7d0685c67: APROVADO COM RESSALVAS, 3 reais, 0 bloqueantes, 2 curados neste commit, o 3º não pede cura. 5ª do próprio core, só por leitura e sem rodar a bancada, sobre o delta 1b416b5b (git diff 7d0685c67, as 2 curas e o linear.md abaixo de 900 linhas): APROVADO, 0 achados; a bancada que vale é a do notebook (fallback 43/43, 79/79 mutantes). O reviewed_diff_sha256 é o diff que a guarda mede para o estado lido pela 4ª mais o delta lido pela 5ª. tokens e duration_min = 0: não somados entre as passadas (1ª: ~120 mil tokens e 25 min, estimados; 4ª: ~55 min, tokens não medidos; 2ª e 3ª não reportadas)."
---

# Passada adversarial: `fix/kg-63-local-card-relations-r2`

## O que muda

Relação estruturada entre cards (KG-63): `link.create` no adapter `kg` e no Linear (`issueRelationCreate`), o
`--related` do `item.create` grava a relação, e o `tm.sh sync` leva as relações dos cards locais ao provider depois
dos cards. A cura desta rodada:
- a falha transitória do `link.create` (rede, tempo, 5xx, 429, limite de taxa) deixa a relação pendente, sem
  `links_failed`, e o sync sai rc 3 com `stopped: "transient"`;
- a cota no `link.create` para o sync como cota (o `linear.py` passou a pôr o motivo no JSON desse verbo);
- a recusa do provider vai para `links_failed` com o motivo, e o sync sai rc 1;
- o rc 3 do `tm.sh sync` passa a significar «ficou pendência para retentar (cota ou falha transitória)», no `tm.sh`,
  no `/meta:baton` e no README.

## Achados

| # | Achado | Triagem | Desfecho |
|---|---|---|---|
| 1 | Falta a parte 4 do escopo: a página aninha as subtarefas sob a mãe, com contador e as relações como links | blocking | fora deste PR: foi para o KG-127 (o gerador mora fora do repo, na VPS) |
| 2 | `send_links` transforma falha transitória em `links_failed` permanente, nunca retentada, e o sync sai rc 0 | blocking | curado: `Transient` pendente, rc 3 com a causa; a cota também (motivo no JSON do `link.create`) |
| 3 | `relates` simétrica duplica (A relates B e B relates A viram duas) | non-blocking | curado no `kg` e no Linear (lê `inverseRelations`) |
| 4 | `FOREIGN_RE` aceita id em minúscula | non-blocking | curado: a chave de time é maiúscula |
| 5 | `json.loads` do `push()` fora do try: resposta não-JSON derruba o sync | non-blocking | curado: vira falha nomeada do card |
| 6 | O alias `KG-<origem>-<n>` não é aceito como destino do `link.create` | non-blocking | não reproduziu: pelo `tm.sh`, `link.create KG-nb-2 KG-nb-1` grava `to: KG-1` (o alias resolve) |
| 7 | (2ª) O rc 3 do `sync()` escondia a falha real (card que não subiu, relação recusada) | blocking | curado: a falha real vence a pendência, rc 1 |
| 8 | (2ª) A retentativa de relação não tinha teto | non-blocking | curado: `TM_LINK_RETRIES` (padrão 5), depois `links_failed` com o motivo |
| 9 | (2ª) Mutantes sobreviventes no `linear.py` | non-blocking | curado: casos `linknet` e `linkrate` com mutantes |
| 10 | (2ª) O LIMITE do `inverseRelations` estava só no GraphQL falso | non-blocking | curado: declarado |
| 11 | (3ª) `TM_LINK_RETRIES` inválido virava falha por card dentro do `send_links` | non-blocking | curado: rc 2 no `sync()`, caso `retriesbad` |
| 12 | (3ª) O mutante «cota no sync sai 0» matava cota e transitória juntas | non-blocking | curado: separado em três (cota, transitória, cota contra falha real), caso `quotarefused` |
| 13 | (3ª) O contador de tentativas não zerava na recusa e colidia com `out["links_retry"]` | non-blocking | curado: `tries.pop` na recusa, chave `link_tries` |
| 14 | (3ª) O `RATE_RE` ancorado muda o que é transitório | non-blocking | curado: declarado no README |
| 15 | (3ª) Cota com falha real passa a sair rc 1, não 3 | non-blocking | curado: declarado no README |
| 16 | (4ª) A validação do `TM_LINK_RETRIES` no `sync()` é larga: fila vazia e `--dry-run` saem rc 2 | non-blocking | curado: valida só com fila e fora do dry-run; o `retriesbad` cobra, com mutante |
| 17 | (4ª) Os dois `tries.pop` (recusa e sucesso) não têm mutante que os prove | non-blocking | curado: caso `linktries` com dois mutantes |
| 18 | (4ª) A superfície nova (rc 1 no lugar de 3, `RATE_RE` ancorado) já está declarada no README | non-blocking | nada a fazer |

## Mutantes

Novos na `task-manager-quota-fallback-bench.py` (66/66 mordem no 988df04): transitória vira recusa, transitória sai
rc 0, 5xx e 429 sem motivo, `link.create` sem motivo no JSON, recusa de relação sai rc 0, Linear duplica a
simétrica, kg duplica a simétrica, id de fora em minúscula, resposta não-JSON derruba o sync. Casos novos:
`linktransient` (500, 429, limite de taxa), `linkquota`, `linksym`, `pushjson`; o `linkrefused` cobra o motivo e o rc 1.

No estado lido pela 4ª passada (988df04 + dd44f287): `task-manager-quota-fallback-bench.py` 42/42 casos e 76/76
mutantes, medidos no notebook; card-node 22/22 e 36/36, kg 17/17 e 41/41, medidos nas duas pontas.
Com as curas da 4ª (estado do commit seguinte ao 7d0685c67): fallback 43/43 casos e 79/79 mutantes, cópia limpa
verde; novos o caso `linktries` e os mutantes «teto validado no dry-run», «link_tries sujo depois de subir» e
«link_tries sujo depois da recusa».

## Limites declarados

- A parte 4 do KG-63 (a página aninha subtarefas, e os 22 pares mãe-filha) saiu para o KG-127: o gerador
  `kg-cards-page.py` mora fora do repo, na VPS.
- O achado 6 (alias como destino) não se reproduziu; fica aberto até uma repro.
- A 5ª passada foi do core, só por leitura, sem rodar a bancada (APROVADO, 0 achados).
- A REGRA 5 (limite de linhas por tipo de artefato) recusou o push do 7d0685c67: o `linear.md` tinha 902 linhas (alvo 900); o delta da 5ª junta comentários e o deixa em 899, sem perder conteúdo.
- A 4ª passada não mediu a bancada do fallback inteira (estourou 900 s duas vezes na VPS); vale a medida do notebook.
- Bancada, lint e Linear real não foram medidos pela passada; o caminho real do `issueRelationCreate` segue não
  medido com a chave (só contra o GraphQL falso da bancada).
- tokens e duration_min ficam 0: não somados entre as passadas (ver `nota:`).

## Rebase para a -r3 (2026-12-20, notebook)

O core passou a cura ao notebook e decidiu o rebase sobre a origin/main numa branch nova `-r3` (a `-r2` pediria
force-push, que é barrado). O merge da main na `-r2` travava na REGRA 56 (o PR aberto carrega o resíduo da passada
adversarial), porque o commit de merge contava como código do PR o que veio da main: o defeito virou o card SAC-1520.
O código do PR fora de `docs/` é idêntico ao da `-r2`: o hash das linhas +/− é `74e66fdbda0f` nas duas. A única
mudança é a projeção `docs/onion/cycle-map.html`, refeita pelo `cycle-map.sh` a cada passo do rebase. O
`reviewed_head` passa a `6f4605681`, o estado que a 4ª passada (sobre `7d0685c67`) mais a 5ª (sobre o delta
`git diff 7d0685c67`) leram juntas; o `reviewed_diff_sha256` volta a `pendente`, e o carimbo fica com a prova da
maquinaria (`onion_r56_pending_check`). Nenhum hash foi escrito à mão.

## 6ª passada, isolada, sobre o rebase (2026-12-20, notebook)

Um revisor isolado, de prompt neutro e só leitura, tentou refutar que a `-r3` (head `35ce20ebf`, sobre `12ffaf125`) é o
mesmo trabalho que a `-r2` (`6f4605681`). Veredito APPROVED: os 12 arquivos do PR têm blob idêntico, o hunk do PR no
`baton.md` é o mesmo (a main mexeu em outro trecho), e o `cycle-map.html` se reproduz byte a byte pelo `cycle-map.sh`
com as mesmas 4 folhas de capacidade mudadas. Bancadas na `-r3`: fallback 43/43 casos e 79/79 mutantes, kg 17/17 e
41/41, card-node 22/22 e 36/36. ~45 mil tokens e ~35 min. Um achado real, não bloqueante e não curado aqui:
- a bancada do fallback carrega `quota-fallback.py` do diretório real por `exec_module` e grava
  `.claude/utils/task-manager/__pycache__/quota-fallback.cpython-312.pyc` no repo (ignorado pelo `.gitignore`, nenhum
  arquivo versionado tocado). A cura (`sys.dont_write_bytecode = True` antes do `exec_module`) muda código já revisado
  e fica para o próximo toque na bancada; gatilho: o próximo PR que editar `task-manager-quota-fallback-bench.py`.
Depois a branch foi rebaseada de novo sobre `d4a49734f` (a main andou); o hash das linhas +/− do código fora de
`docs/` segue `74e66fdbda0f`, e o `cycle-map.html` foi regenerado. O `reviewed_head` passa a `35ce20ebf`, o head que a
6ª passada leu.
