---
branch: feat/member-class-client-internal
pr: pendente
date: 2026-11-28
reviewed_diff_sha256: 0ec5825579d4d786f16430950bedbe0535d9586bc89b67c478f7c7d63b5a2c53
reviewed_code_sha256: 8119c6b57a70f01aa4bc2000677a1a0fcbc19d741c473b5c0098ef6868b3b6a7
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 154579
duration_min: 11
findings_fixed: 7
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose novo, sem o contexto nem o raciocínio do autor, mandato de refutar), que rodou os três leitores da classe lado a lado em registros construídos, o lint por arquivo e as famílias da bancada"
nota: "Chave + nome + classe (decisão do maestro de 2026-11-28, SAC-569): class client|internal, a varredura de nome de cliente protege só o client, serviços da VPS e o vigia internal com aliases onion-vps-*."
---

# Passada adversarial: `feat/member-class-client-internal`

## O que muda

- `members.yaml`: `class: client|internal` por membro (ausente = client). Os cinco `onion-svc-*` e o
  `watcher-onion-evolve` são `internal` e ganham os aliases `onion-vps-<serviço>` com gatilho de rename.
- `members-validate.sh`: classe no vocabulário, leitura awk × yaml igual, internal sem nome de cliente, internal
  com nome `onion-`, aviso na passagem client → internal, coluna classe no mapa.
- REGRA 36 (lint) e REGRA 106 (`door-leak-scan.sh`) derivam termos só do client. A REGRA 119 e o P2 não mudam:
  os dois já tratam todo nome do registro como público (o refutador conferiu o argumento no código).
- KB `ecosystem-naming.md` (seção «Chave, nome e classe») e o mapa com a classe.

## Achados

| # | Severidade | Achado | Cura |
|---|---|---|---|
| 1 | importante | escrever `class: internal` num adotante tirava o cliente da varredura e o validador aceitava | internal exige id ou alias `onion-`; a passagem client → internal contra o registro-base dá AVISO; fixture `members-bad-internal-no-onion-prefix.yaml` |
| 1b | importante | termo privado com espaço («Zorba Tron») não casava com o alias `onion-vps-zorba-tron` | comparação na forma espremida (só letras e dígitos), como o P8; caso (d) da bancada |
| 2 | menor | classe que não é texto dava traceback | reprova com mensagem; fixture `members-bad-class-not-text.yaml` |
| 3 | menor | sem a lista privada, a checagem pulava calada | AVISO «NÃO VERIFICADO contra a lista» quando há internal; caso (d2) |
| 4 | menor | comentário do registro dizia que o alias `onion-vps-*` era evitado | comentário atualizado para a classe |
| 5 | menor | a KB dizia «contém» e o código casava só pedaço entre separadores | o código passou a casar na forma espremida, e a KB descreve isso |
| 6 | menor | o ramo da lista privada não tinha caso na bancada | casos (d) e (d2) |
| 7 | menor, anterior | o awk da REGRA 36 não tirava as aspas do id (`- id: "x"` saía da varredura) | as aspas saem do id |

O que o refutador tentou e não quebrou: caixa, tag, espaço antes dos dois-pontos, comentário colado, classe
duplicada, nula, com tab, aninhada, como 1ª chave do item, `- name:` antes do `id:` e item em fluxo — os três
leitores (REGRA 36, door-leak-scan e o validador) concordam ou o validador reprova. O registro real passa com e sem
a lista; comparado à `origin/main`, só saem da varredura o vigia e os cinco serviços; o `--emit-members-tsv` não muda.

## Limites declarados

- O aviso de passagem client → internal depende do registro-base (`origin/main` ou `--base`); em checkout raso ele cala.
- Marcar outras peças do Onion como `internal` (kg-ssot, messaging, curadoria…) é decisão por membro e não entrou aqui.

Bancada: `member_class` (9 casos, 3 mutantes), `ecosystem_naming`, `members_registry` e `federation_a2a` verdes
(22 + 124).

O CI do 1º push pegou uma âncora de mutante antiga da família `door_leak_scan`, que citava a linha da família word sem o filtro de classe. A âncora foi atualizada, e a família passou com 20 de 20.
