---
branch: feat/sac-1513-scene-discover
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: 64071e7bd61ee2092b09b9ebef61a984f1d39c8fef9344c9945e216e6278fa25
reviewed_code_sha256: 9b915193ce28f9cb97a6ec936a6c600dcdaf633bb82c856240eaad0f75f37a0b
reviewed_head: b867e96ce
findings_total: 10
findings_real: 7
findings_blocking: 0
tokens: 50000
duration_min: 10
findings_fixed: 2
verdict: FIXED
elenxo: true
reviewer: sonnet (2 passadas isoladas, mktemp, só leitura)
nota: "1ª passada sobre 4127c2b95; 2ª só sobre o delta 4127c2b95..b867e96ce"
---

# Passada adversarial: `feat/sac-1513-scene-discover`

## O que muda

O `scene.v1` ganha o bloco opcional `discover`: estações e atores nascem do retrato da batuta sem editar o YAML. O ator manual vence. Quem some vira `absent` com `last_seen_at` e sai depois de `absent_after`. Retrato degradado congela a descoberta. `/api/scene` leva `rev`, e `/api/state` leva `discovered` e `scene_rev`. O lint valida o bloco, e a coluna opcional `host` cria a sala `host-<slug>`.

## Achados

1ª passada (APROVADO, 0 bloqueante; scene e scene_tour 309/0; sonda de (c) e (d) com 7 casos, todos congelam ou marcam absent como prometido):
- (non-blocking, CURADO em b867e96ce) slugs que colidem (`foo_bar`, `foo-bar`, `foo.bar`) caíam na mesma estação com ids de ator duplicados; agora levam sufixo. Caso `(dz) collide`, com mutante reprovado.
- (non-blocking, CURADO em b867e96ce) a KB não dizia que a `rev` vai no `/api/scene` também sem discover.
- (non-blocking, LIMITE) repo de slug vazio é descartado em silêncio (declarado na KB).
- (non-blocking, LIMITE) descongelar depois de pausa longa apaga quem sumiu há mais de `absent_after` sem passar por `absent` no visor.
- (non-blocking, LIMITE) injeção pelo retrato: id, sala e estação passam por `_slug`; o título vai por `textContent`. XSS no navegador lido no código, não medido.
- (non-blocking, LIMITE) `effective_scene` faz deepcopy a cada `/api/state`: custo, não correção.

2ª passada (APROVADO, 0 bloqueante; scene 297/0):
- (non-blocking, LIMITE) o id gerado depende da ordenação: se `foo-bar` some, `foo_bar` herda o id `foo-bar`. A memória usa a chave bruta, então o estado fica certo; o visor pode mostrar um salto.

## Mutantes

12 na família scene para a descoberta: new-actor, manual-wins, absent, expire, host, lint-unknown-room, lint-unknown-source, lint-absent-reserved, server, frozen, collide e tour. Todos reprovam.

## Limites declarados

- A memória de ausência vive só no processo do `scene_server` e zera no reinício.
- O `baton-pulse.sh` ainda não escreve a coluna `host`; o transporte do pulso do notebook é fatia própria.
- O id gerado por colisão de slug depende da ordenação dos repos presentes.
- O critério «a sessão da fábrica 3D aparece na cena da VPS» foi medido numa cópia do `vps.scene.yaml`; o arquivo vivo recebe o bloco `discover` depois do merge.
