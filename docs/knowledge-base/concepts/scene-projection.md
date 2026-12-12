# Projeção em cena: os rituais e os agentes de um adotante vistos como um lugar

> **Versão**: 1.0.0 | **Última atualização**: 2026-12-12 | **Categoria**: Conceitos
> Uma **cena** é a projeção, só leitura, de um estado que o Onion já mede (o pulso da batuta, por
> exemplo) num lugar com salas, estações e atores. O contrato é o **scene.v1**: a cena declara as
> fontes, os estados e o mapa de classe medida para estado. O visor só desenha o que o adaptador
> resolveu. Nada é escrito em lugar nenhum.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.0.0 |
| **Data de Criação** | 2026-12-12 |
| **Última Atualização** | 2026-12-12 |
| **Categoria** | Conceitos |
| **Grafo** | `docs/evolution/dissect/codetavern-factory-2026-12/codetavern-factory-2026-12.kg.yaml` (decisão `D_CODETAVERN_VERDICT`, molde `P_MOLD_SCENE_V1_VISUAL`) |
| **Origem** | SAC-1154, selado pelo maestro em 2026-12-12 («Selar e construir») |
| **Referência dissecada** | `docs/evolution/dissect/codetavern-factory-2026-12/` (veredito: rejeitar o código, colher 5 padrões) |
| **Peças** | `.claude/utils/scene/` (schema, lint, adaptador, servidor, visor) |
| **Bancada** | família `run_scene_selftests` (36 casos, 3 mutantes) |

---

## 🎯 O padrão

Cinco padrões de valor, colhidos da referência e selados no grafo de dissecação:

1. **Uma só função de estado, várias formas de desenhar.** O adaptador resolve cada ator para
   `{state, sentence, attention, visual}`, e a figura, a dica, o painel, o rótulo de leitor de tela e
   a lista «Sua vez» leem esse mesmo objeto. Hoje a forma é 2D (SVG); o 3D, quando vier, lê o mesmo.
2. **Linguagem corporal por estado.** Cada estado tem uma pose (`work`, `wave`, `rest`, `blocked`,
   `pass`, `fail`, `away`), uma cor e um selo. A cor de estado nunca repete a cor de uma estação (o
   lint reprova `state-color-reused-by-station`).
3. **«Sua vez» primeiro.** O topo mostra quantos atores pedem a atenção de quem olha e quem são.
4. **O ponto ao vivo nomeia a fonte atrasada.** Fica verde com o retrato fresco. Fica âmbar quando
   a fonte passou do `stale_after`, quando o retrato saiu degradado ou quando o servidor parou de
   responder, e nos três casos diz qual fonte e por quê. Fica vermelho na recusa.
5. **Degradação.** Com `prefers-reduced-motion` não há animação, e com a aba oculta o polling cai
   de 4 s para 30 s. O retrato ausente vira «não medido» em todo ator, nunca uma cena vazia.

## 🧱 As peças

| Peça | O que faz | Retorno |
|---|---|---|
| `schema/scene.v1.schema.json` | a forma (fonte única) | — |
| `scene_lint.py <cena>` | forma + regras nomeadas (`unknown-source`, `actor-without-binding`, `state-without-sentence`, `source-without-stale-after`, `state-color-reused-by-station`, `unknown-state`, `unknown-station`, `duplicate-id`) | 0 ok · 1 defeito · 2 não mediu |
| `adapter_baton_pulse.py <cena> [--tsv F]` | lê o `pulse-latest.tsv` com o cabeçalho conferido contra o `SNAPSHOT_HEADER` do `baton-pulse.sh`; o degradado vem da linha `measure/sessions` do próprio TSV, e um `.meta` de outra rodada (`state_sha` diferente) é ignorado | 0 (medido, degradado, stale ou não medido, no JSON) · 1 recusa de cabeçalho · 2 não mediu |
| `scene_server.py --scene <cena> \| --demo` | serve o visor em `127.0.0.1` (fixo), recusa Host fora do loopback (403) e todo método que não é GET/HEAD (405) | — |
| `viewer/` | o 2D em SVG | — |

## ▶️ Como rodar

```bash
# a demo, com cena e retrato sintéticos
python3 -I .claude/utils/scene/scene_server.py --demo
# a cena de verdade, lendo o retrato da batuta (pasta de estado padrão)
python3 -I .claude/utils/scene/scene_server.py --scene <sua-cena>.yaml
```

Abra o endereço impresso (`http://127.0.0.1:4180/`). Para ver de outra máquina, use um túnel SSH
(`ssh -L 4180:127.0.0.1:4180 <host>`): o servidor nunca escuta fora do loopback.

## ⏰ Como agendar o retrato (`--snapshot`)

A cena lê o retrato e **nunca roda o pulso**. Quem grava o retrato é o
`.claude/validation/baton-pulse.sh <repo> --snapshot`. Ele escreve `pulse-latest.tsv` e
`pulse-latest.meta` (0600) na pasta de estado da batuta (`${BATON_STATE_DIR}` ou
`${XDG_STATE_HOME:-~/.local/state}/onion/baton`).

- **No core:** o relógio já existe, `ops/baton-pulse-timer.sh` (core-only). É um timer systemd de
  usuário que roda a cada 10 min e só mede com o checkout na `main`. Ligar o relógio é **ato do
  maestro** (MOAT): `! bash ops/baton-pulse-timer.sh status` (core-only), depois `install` (dry-run) e
  `install --apply`.
- **No adotante que não tem o `--snapshot`** (o hub, pelo testemunho registrado em `E_HUB_PULSE_ABSENT`: Onion f75412b, sem `--snapshot`):
  1. atualize o Onion do repo; o `--snapshot` chega com a atualização;
  2. agende a rodada por um relógio que o dono do repo controla, por exemplo um timer de usuário
     com o mesmo desenho (oneshot, `Nice=10`, a cada 10 min).
  Até lá, a cena mostra «não medido» com a razão, e isso é o comportamento certo.
- **Sem relógio nenhum:** rode o `--snapshot` à mão antes de abrir a cena. O ponto fica âmbar
  assim que o retrato passa do `stale_after` da fonte.

## 🔒 Garantias e limites

- **Só leitura:** nenhuma peça escreve, chama rede externa ou roda o pulso.
- **Sem dado de sessão no repo:** a demo é sintética (`demo-core`, `demo-hub`…). A cena pública
  (`/api/scene`) não leva o binding nem os nomes de repo.
- **O 3D não está nesta fatia.** Ele foi declarado fatia 2 porque o 2D ainda não foi visto num
  navegador real. Quando vier, usa primitivas e lê a mesma função de estado.
- **Fatia 2 também:** o adaptador do `log-exec` do hub (start/end com pass/fail), em card próprio.

## 🔗 Relacionados

- Grafo da dissecação: `docs/evolution/dissect/codetavern-factory-2026-12/codetavern-factory-2026-12.kg.yaml`
  (`D_CODETAVERN_VERDICT`, `P_MOLD_SCENE_V1_VISUAL`, `E_HUB_PULSE_ABSENT`)
- Pulso da batuta: `/meta:baton` e `.claude/validation/baton-pulse.sh`
- [Sem dependência de serviço externo](no-external-service-dependency.md)
