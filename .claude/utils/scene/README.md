# scene — projeção só leitura do estado medido num lugar (scene.v1)

O padrão, o agendamento do retrato e as garantias estão em
[`docs/knowledge-base/concepts/scene-projection.md`](../../../docs/knowledge-base/concepts/scene-projection.md).

| Arquivo | Papel |
|---|---|
| `schema/scene.v1.schema.json` | contrato da forma |
| `scene_lint.py` | lint: forma + regras nomeadas (rc 0/1/2) |
| `adapter_baton_pulse.py` | lê o `pulse-latest.tsv` do `baton-pulse.sh --snapshot` |
| `scene_server.py` | visor local, só 127.0.0.1, só GET/HEAD |
| `viewer/` | 2D em SVG |
| `demo/` | cena e retrato **sintéticos** |

```bash
python3 -I .claude/utils/scene/scene_lint.py .claude/utils/scene/demo/scene.demo.yaml
python3 -I .claude/utils/scene/scene_server.py --demo
```

Bancada: família `run_scene_selftests` em `.claude/validation/lint-selftest.sh`.
