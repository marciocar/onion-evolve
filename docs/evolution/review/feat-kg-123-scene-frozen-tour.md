---
branch: feat/kg-123-scene-frozen-tour
pr: pendente
date: 2026-12-19
reviewed_diff_sha256: 6d3edfd77d1591a1e21268dd6a7b607b580560ade89d9063ff36be47ecd68967
reviewed_code_sha256: b2e8ef6c91e35c42b2a865c6f53c51ceefcced48c6420aafb0e046e75aadb9d9
reviewed_head: ba57007d0
findings_total: 14
findings_real: 12
findings_blocking: 2
tokens: 165000
duration_min: 35
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "refutador isolado em duas passadas, conduzido pelo team-lead (cópia mktemp, só leitura, sem o raciocínio do autor); a 1ª leu 0b303a37, a 2ª (delta) leu d6b7f30e4, a 3ª (delta mínima) leu dd2ffe1c7"
nota: "KG-123, fatia 7 da Fábrica 3D: tour público por retrato congelado e higienizado. 1ª passada sobre 0b303a37: 7 achados, 7 reais, 2 bloqueantes, todos curados em 65c4aaed4. 2ª passada (delta) sobre d6b7f30e4: aprovou as 7 curas e achou 3 novos, 3 reais, 0 bloqueantes, curados em dd2ffe1c7. 3ª passada (delta mínima) sobre dd2ffe1c7: APROVADO, 2 achados, 2 reais, 0 bloqueantes, ambos limites do filtro de texto, declarados e não curados (curar reabriria a passada). tokens: ~60000 na 1ª (estimativa do core), ~45000 na 2ª, ~25000 na 3ª. duration_min: ~15 + ~9 + ~6."
---

# Passada adversarial: `feat/kg-123-scene-frozen-tour`

## O que muda

Um gerador novo, `.claude/utils/scene/scene_tour.py`, monta o tour público da cena numa pasta estática que abre sem
servidor (inclusive por `file://`). O retrato de `/api/scene` e `/api/state` fica congelado em `tour-data.js` e passa
por uma lista de permissão tipada. Depois a pasta passa pela varredura de vazamento das portas (`door-leak-scan.sh`,
famílias `sub,word,home`), numa temporária irmã que só vira o destino com tudo verde. O shim `tour/tour-shim.js`
responde GET pelo retrato só na mesma origem, devolve `{ok:false}` a todo outro método e troca o `EventSource` por um
stub fechado. Os visores mudam em um ponto: com `frozen: true` dizem «Retrato congelado em <data>», sem âmbar.

## Achados

1ª passada, sobre `0b303a37`: 7 achados, 7 reais, 2 bloqueantes. Todos curados em `65c4aaed4`.

1. **(bloqueante)** A varredura rodava `word,home` e deixava a `sub` de fora: um id de adotante sem prefixo `onion-` no
   título saía publicado. Curado: `sub,word,home` com o registro; sem registro, só `home`, e a saída declara isso.
2. **(bloqueante)** `--out` que é link simbólico: o `rmtree` falhava calado e os arquivos ficavam no alvo. Curado:
   o link recusa com rc 2, e a escrita atômica (achado 4) tira o `rmtree` do destino.
3. Higiene por lista de bloqueio (e-mail, IP, URL, token, `../`, `~user`, `C:/` passavam). Curado: lista de permissão
   tipada; campo desconhecido sai descartado e nomeado; `class` só pelo `binding.map`; texto livre com filtro de
   segredo e contato.
4. Falha no meio da escrita deixava pasta parcial. Curado: temporária irmã, `os.replace` com tudo verde, `finally`.
5. O tour nascia com «Atrasada… 168 h». Curado: os visores leem `frozen:true` e dizem «Retrato congelado em <data>».
6. O shim casava só o sufixo do caminho, e outra origem respondia pelo retrato. Curado: mesma origem e caminho exato.
7. A bancada não pegava os achados 1 e 3. Curado: casos (t2), (t3), (t7), (t8), (t9) e (t6), cada um com mutante.

2ª passada (delta), sobre `d6b7f30e4`: aprovou as 7 curas; 3 achados novos, 3 reais, 0 bloqueantes. Curados em
`dd2ffe1c7`, que a 3ª passada leu.

8. O `mkdtemp` nasce 0700 e o `--out` saía 700 (servidor de outro usuário não lê). Curado: `chmod` pelo umask, lido de
   `/proc/self/status` sem alterar o do processo. Caso (t10).
9. `~` e `..` soltos barravam texto comum («Carregando... ~5 min»). Curado: `~/` e `~conta`; `..` só como segmento de
   caminho. Caso (t3b).
10. Faltava `.live.frozen` no `scene.css`. Curado: bolinha na cor neutra.

3ª passada (delta mínima), sobre `dd2ffe1c7`: APROVADO; 2 achados, 2 reais, 0 bloqueantes, ambos limites do filtro
de texto (11 e 12, em `## Limites declarados`), não curados.

## Mutantes

A família `run_scene_tour_selftests` roda em modo estrito com 11 casos, 0 pulados e 0 falhas. Cada mutante abaixo foi
medido divergindo:

- shim sem o portão de método e shim sem a conferência de origem (t2);
- gerador sem o filtro de texto (t3) e com o `~` solto de antes (t3b);
- gerador sem filtro e sem varredura, que publica a home real (t4);
- gerador sem a família `sub` (t7);
- lista de permissão com o descarte virando cópia, e sem o enum de `class` (t8);
- gerador sem a recusa do link (t9);
- gerador sem o `chmod` (t10);
- tour com `frozen:false`, que volta a «Atrasada» no navegador (t6).

A família `scene` inteira segue verde em modo estrito (137 casos).

## Limites declarados

- O filtro de texto é por padrão: nome de pessoa ou de cliente fora do registro da federação não é visto (a família
  `sub` vê só os ids registrados), nem segredo montado por partes.
- A varredura tem os tetos dela: conta de outra máquina fora do registro não é vista.
- A frase do veredito é a da hora do congelamento; o tour não publica sozinho, publicar é ato de quem roda o gerador.
- **3ª passada, achado 11 (limite):** `~Root` (maiúscula) e `~_x` passam, porque o padrão é `~[a-z]` sem `re.I`;
  `C:..\x` e `C:..` também passam, porque o padrão do drive exige `:` seguido de barra. Nenhum traz nome de máquina ou
  de conta real. Cura possível: `re.I` no `~` e `[A-Za-z]:(\.\.|[\\/])` no drive. Gatilho: a próxima fatia que tocar
  o `scene_tour.py`.
- **3ª passada, achado 12 (registro de comportamento, não falha):** `1.. 2` e `.. x` passam; `x ..\y` e `a/..` barram.

### Passada do rebase (head ba57007d0, sobre a main 5e28a69ab)

Uma passada isolada só do rebase, que trouxe o KG-116 (polling por `?sig`) para os mesmos arquivos. O que o PR
acrescenta ficou idêntico em `scene.js`, `scene3d.js`, `scene_tour.py`, `tour-shim.js`, `scene.css` e na bancada. Só a
KB mudou: o cabeçalho foi conciliado para a 1.6.0, com as seções das duas fatias. Foram 2 achados, os dois LIMITE:

13. O modo congelado ignora o `?sig`: o shim roteia só pelo `pathname`, devolve o corpo inteiro e o visor re-renderiza a
    cada 4 s. Isso é correto, porque o retrato é constante, mas custa um render inútil por ciclo.
14. Nenhum caso de bancada exercita o `?sig` contra o shim.
