"""yaml_text.py — o Dumper dos escritores de grafo em python: o que é texto sai como texto (KG-3, 2026-12-16).

O PyYAML decide as aspas pelo YAML 1.1 e o contrato (kg_validate) lê pelo YAML 1.2 core, em que o expoente dispensa
ponto e sinal e o zero à esquerda é decimal. O texto `1234567890e12345` saía sem aspas e voltava infinito (MUST
form.type, a gravação se perdia); `0123456789012389` e `0000000000000e12` voltavam número com rc 0, calados.

Regra, para valor e para chave: todo sha (12 a 64 hex) leva aspas sempre, e qualquer outro texto que o 1.2 leria como
número também. O resto segue o PyYAML: número é número, data sai entre aspas, id e enum saem sem elas.

Uso:  sys.path.insert(0, <esta pasta>); import yaml_text; yaml.dump(doc, Dumper=yaml_text.TextSafeDumper, …)
Usam: o diary-beat.sh (o diário da batuta) e o adapter kg do task manager. Sem caminho aqui: esta pasta viaja inteira
em plugins que não levam nenhum dos dois, e a bancada assemble_plugin reprova a citação.
"""
import re

import yaml

SHA_TEXT = re.compile(r"[0-9a-f]{12,64}")
# os mesmos inteiros e floats do Yaml12CoreLoader (vendor/kg-ssot/tools/kg_validate.py)
NUM_12 = re.compile(r"[-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+"
                    r"|[-+]?(?:\.[0-9]+|[0-9]+(?:\.[0-9]*)?)(?:[eE][-+]?[0-9]+)?"
                    r"|[-+]?\.(?:inf|Inf|INF)|\.(?:nan|NaN|NAN)")


class TextSafeDumper(yaml.SafeDumper):
    """SafeDumper cujo texto volta texto no leitor do contrato."""


def _text(dumper, s):
    quoted = SHA_TEXT.fullmatch(s) or NUM_12.fullmatch(s)
    return dumper.represent_scalar("tag:yaml.org,2002:str", s, style="'" if quoted else None)


TextSafeDumper.add_representer(str, _text)
