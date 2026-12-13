---
branch: docs/dissect-codetavern-3d
pr: pendente
date: 2026-12-13
reviewed_diff_sha256: f51d3cf365861a89abcb01e1c4892db1ed9e18e7266fbe7abeb4bf8f56f8954f
reviewed_code_sha256: 4dbcbf26d6a0aa724e75c4b952a90636c649f32ed4399808151a41d05733b164
reviewed_head: efa25be36
findings_total: 7
findings_real: 7
findings_blocking: 1
tokens: 145000
duration_min: 43
findings_fixed: 1
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: code-reviewer (passada isolada, só leitura numa cópia git archive de cada head; 3 passadas)
nota: "1ª passada sobre 9e9adb159 REPROVOU (1 blocking: REGRA 8); 2ª sobre 21267deaf APROVOU sem achado novo. 3ª sobre efa25be36 (só a recontagem do índice da KB e o inventário do harness regenerado) APROVOU sem achado. Antes da 1ª, o gate de grafos rodou e curou 3 menções ambíguas de E1 (SAC-1173). tokens e duração declarados pelo refutador."
---

# Passada adversarial: `docs/dissect-codetavern-3d`

## O que muda

- a dissecação da fábrica de vídeo com cena 3D (STAGE0, SYNTHESIS, grafo): rejeita o USO do código (sem licença) e colhe o conceito
- o molde «projeção em cena» no core: contrato scene.v1 (schema), `scene_lint.py`, `adapter_baton_pulse.py`, `scene_server.py` e o visor local
- a KB `scene-projection.md` e a família `scene` da bancada, com mutantes

## Achados

1. (blocking) REGRA 8 (Inventário canônico sincronizado com o filesystem) HARD: o inventário contava uma KB a menos que o disco. CURADO em 21267deaf (/meta:inventory, --fix e duas frases à mão); a 2ª passada conferiu: inventário bate, 0 HARD nos arquivos que viajam, nenhuma contagem antiga de KB sobrando.
2. (non-blocking) O adapter dá `measured` para retrato truncado (sem a linha `sha`).
3. (non-blocking) O lint de cena deixa passar binding.kind desconhecido, `match: {}`, chave de map fora das classes, cor repetida, chave YAML duplicada e id com `\n` final.
4. (non-blocking) A KB promete «nada é escrito», e o import cria `__pycache__`.
5. (non-blocking) Retrato degradado nunca vira «stale».
6. (non-blocking) Flag desconhecida no lint sai rc 0; porta ocupada no servidor dá traceback; `x_who_pays` do grafo defasado.
7. (non-blocking) Citações de ops/ no que viaja estão marcadas «(core-only)»; a REGRA 100 não acusou nada novo.

O que resistiu, medido: família `scene` 36/36 com os mutantes; servidor só em 127.0.0.1, sem travessia de caminho, 405 em escrita, 403 em Host estranho; visor sem `innerHTML`; licença conferida pelo sha256 do zip; nenhuma cópia de código de terceiro.

## Mutantes

Os da família `scene` (casos (d), (k) e (o)), rodados pelo refutador na cópia: cada um prova que o caso depende da guarda.

## Limites declarados

- Achados 2 a 6: non-blocking, curados fora deste PR no card SAC-1174 (gatilho: o próximo PR do molde de cena), para não reabrir a passada.
- Achado 7: conforme; nada a curar.

## Os `confirmed` do grafo editado (REGRA 87)

Este PR cria o grafo da dissecação e, depois da passada, acrescenta o nó de termo `T_DISSECT_E1_ELIMINATORIO`.
Conferido contra os `confirmed` de maior impacto, nenhum é contrariado:
- `E_N2_NETWORK_SECURITY` (o servidor da fábrica escuta só em 127.0.0.1, recusa Host estranho, prende o estático à raiz):
  o molde do core segue a mesma postura, e a passada mediu isso ao vivo no `scene_server.py`.
- `E_N2_MECHANISM` (um processo Node com estado em JSON local e polling por revisão; cena em código imperativo): é
  justamente o que o veredito rejeita copiar; o core colhe o conceito com cena declarativa (`scene.v1`) e não usa o código.
