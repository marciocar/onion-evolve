# scene — projeção só leitura do estado medido num lugar (scene.v1)

O padrão, o agendamento do retrato e as garantias estão em
[`docs/knowledge-base/concepts/scene-projection.md`](../../../docs/knowledge-base/concepts/scene-projection.md).

| Arquivo | Papel |
|---|---|
| `schema/scene.v1.schema.json` | contrato da forma |
| `scene_lint.py` | lint: forma + regras nomeadas (rc 0/1/2) |
| `adapter_baton_pulse.py` | lê o `pulse-latest.tsv` do `baton-pulse.sh --snapshot` |
| `scene_server.py` | visor local, só 127.0.0.1, só GET/HEAD |
| `scene_calls.py` + `schema/scene-calls.v1.schema.json` | o bloco `calls` do `/api/state`: o que espera o maestro, com fonte e idade; sem `label` fora do `--operator` (KG-vps-543); com `maestro-merge-repos.txt` na pasta do censo, só o PR dos repos dele vira pedido (SAC-1670). Traz também o leitor da lista viva, que corrige o estado das sessões a cada 10 s, só com `--operator` (KG-vps-746) |
| `scene_work.py` + `schema/scene-work.v1.schema.json` | o bloco `work` do `/api/state`: os cards, os PRs abertos e os merges das últimas 24 h de cada posto, com fonte e idade; vazio fora do `--operator`; os visores desta pasta ainda não o desenham (KG-vps-744). Serve também a lista única dos cards abertos, `GET /api/work/cards[?sig=<rev>]`, com ou sem posto, só com `--operator`; a fonte `seats` só é `measured` com todas as leituras que decidem posto terminadas bem (classe `SeatReads`), e o `seat_unmeasured` marca o card cujo posto não se sabe (SAC-1696). O `stage`, opcional, é a etapa devida do ciclo do card. E as entregas de hoje, `GET /api/work/deliveries[?sig=<rev>]`, do git local (SAC-1704) |
| `../task-manager/work_now.py` | o registro do card que cada sessão declara (SAC-1692), lido pelo `scene_work.py` só das sessões vivas; sai no campo `declared` do `work`: a hora da declaração por item, e por posto `declared`, `undeclared` (sem card declarado), `expired` (a declaração passou de 24 h sem renovação e não conta como trabalho) ou `unmeasured` |
| `scene_live.py` | os avisos do `work`, só no servidor com `--operator` e com página aberta: PR e merge por pergunta condicional ao GitHub a cada 30 s por repo, card quando o `tm.sh` avisa; a lista completa do pulso, a cada 10 min, segue como rede (KG-vps-762) |
| `scene_forecasts.py` + `schema/scene-forecasts.v1.schema.json` | as previsões de entrega dadas ao maestro (KG-vps-867): `add`, `done` e `list` sobre um registro local só de acréscimo, servido em `/api/work/forecasts` só com `--operator` |
| `viewer/` | 2D em SVG (`/`) e 3D em WebGL cru (`/3d`, cai no 2D sem WebGL, com shader falho ou com contexto perdido) |
| `scene_viewer_check.py` | guarda do visor: sem URL externa (lê o valor inteiro entre aspas, sem tab e com entidade decodificada; esquema ou «//» fora do loopback reprova, a autoridade falha fechado, nenhum WebSocket/EventSource nos visores; a barreira de fato é o CSP do servidor, que a bancada confere), o 3D só lê a função de estado, queda para o 2D presente e com motivo próprio por shader e por contexto perdido (rc 0/1/2) |
| `scene_tour.py` + `tour/tour-shim.js` | tour público estático por retrato congelado e higienizado (KG-123): GET pelo retrato, todo outro método `{ok:false}`, EventSource stub, `connect-src 'none'`, lista de permissão do retrato, varredura das portas (sub,word,home) antes de publicar, escrita atômica |
| `session_signal.py` | transporte do 3D até uma sessão (SAC-1535): `send` põe o sinal no box de entrada do repo de destino (a campainha o entrega na moldura UNTRUSTED, como dado), `status <id>` devolve o estado (delivered, read, acked, replied, expired) e a resposta por polling, `list --card <ref>` devolve os pedidos de um card, com a ação e o aceite (`send --card --action`, `reply --verdict`, SAC-1723), `answer <id> --owner` fecha a pergunta que o recado responde (KG-vps-612), `reply <id> --text` grava a resposta (com `--ref`, até 5 referências do trabalho: card, pr, doc ou result, KG-vps-680) de dentro do repo de destino, uma por sinal e dentro do prazo, nos dois tipos (`ask-status` e `message`, SAC-1629); o sinal a um posto de outra máquina entra na caixa do core, que o leva e responde pelo mesmo `reply`, com `via` no `send` e no `status` (KG-vps-655; `SESSION_SIGNAL_RELAY=off` volta a recusar); o `send` diz em `notified` se há sessão aberta com a campainha rodando, que recebe o aviso na hora (`true`, `false`, ou `null` sem sessão viva ou sem medida), e `watch` espera até chegar sinal, resposta ou envio que a página não confirmou, imprime um JSON por linha, sem texto de recado, e sai (KG-vps-631); com `--owner <nome>`, o `watch` fecha na hora a pergunta que o sinal responde, e com `--skip-own-replies` a resposta da própria sessão não o termina (KG-vps-828); registro fora do repo; rc 0/2/3/4/5 |
| `demo/` | cena e retrato **sintéticos** |

```bash
python3 -I .claude/utils/scene/scene_lint.py .claude/utils/scene/demo/scene.demo.yaml
python3 -I .claude/utils/scene/scene_server.py --demo        # 2D em /, 3D em /3d
python3 -I .claude/utils/scene/scene_server.py --scene <cena.yaml> --operator   # a cena do dono: trabalho, estado em segundos e texto dos pedidos
python3 -I .claude/utils/scene/scene_viewer_check.py
python3 -I .claude/utils/scene/scene_work.py <cena.yaml> --operator   # o trabalho de cada posto, em JSON
```

Bancada: família `run_session_signal_selftests` (o `--selftest` do transporte, com mutante), família `run_scene_work_selftests` (o bloco `work`) e família `run_scene_selftests` em `.claude/validation/lint-selftest.sh`. Os casos do 3D cobrem a guarda do visor
(com mutantes), as rotas `/3d`, `/index3d.html` (301) e `/scene3d.js`, o cache (ETag, 304 e gzip) e o `view` do
`/api/state` (KG-129), o CSP exato em toda resposta (a barreira de fato, com mutantes), a queda sem WebGL num navegador headless quando existe
(`ONION_SCENE_BROWSER` aponta o binário; sem ela, a bancada procura o chrome-headless-shell do ms-playwright e depois o PATH, e o pré-voo repassa a variável, preenchida do ms-playwright do HOME real; sem navegador, skip declarado) e o bind medido no socket. Os casos z cobrem o verbo do 3D (KG-130): a luz pela idade do retrato, as ofertas de card do hub até a sala, o foco guiado e a guarda `shared-verb`. Os casos z6 a z8 cobrem a interação e o celular (KG-128): a faixa de uma linha, o 1º Tab, a câmera de gesto e a guarda `mobile-touch`.
