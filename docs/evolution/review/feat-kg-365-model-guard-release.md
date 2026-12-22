---
branch: feat/kg-365-model-guard-release
pr: pendente
date: 2026-12-22
reviewed_diff_sha256: pendente
reviewed_head: 35e168238
findings_total: 13
findings_real: 13
findings_blocking: 3
tokens: 315895
duration_min: 15
findings_fixed: 11
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "general-purpose opus, 3 passadas isoladas (sem fork) numa cópia mktemp: artefato inteiro, delta 1, delta 2"
nota: "a 1ª passada REPROVOU (F1 a F7); a 2ª aprovou com ressalvas (A1 a A3 e TAB), curadas; a 3ª aprovou com 2 ressalvas baixas, declaradas como limite"
---

# Passada adversarial: `feat/kg-365-model-guard-release`

## O que muda

A guarda `premodelswitch-guard.sh` deixa de vetar (palavra do maestro em 2026-12-22, «Libera e corrige»). O modelo
mais novo que a escada passa com `ladder=ahead` e abre a correção: uma linha em `pending.tsv`, o aviso com o próximo
passo e um card por modelo, pelo `tm.sh` em segundo plano. O mais velho, ou o piso pelo `/model`, passa degradado e
visível. O `onFailure: block` sai do settings, porque o hook não veta mais.

## Achados

1ª passada (artefato inteiro, head 81a5c949a), REPROVADO:
- F1 (alta, bloqueia): a volta de fora da escada ao primário não desligava o aviso. Curado: `pf=-1` com `pt=0` restaura.
- F2 (média, bloqueia): outra grafia do mesmo degrau virava «mais velho». Curado: `_rung` casa família e versão.
- F3 (média, bloqueia): a bancada não pegava card em primeiro plano nem saída vazada. Curado: caso de tm lento (8 s).
- F4 (baixa): o marcador não caía quando o tm falhava. Curado: cai no rc diferente de 0 e 1.
- F5 (baixa): sem HOME, o `set -u` derrubava o hook. Curado: cai em `.claude/sessions/model-lineup`.
- F6 (baixa, já existia): campo do payload injetava chave no log; lixo virava título de card. Curado: `_j` e alfabeto.
- F7 (nit): comentário antigo citando `block`. Curado.

2ª passada (delta 1, head 64254ce7f), APROVADO COM RESSALVAS:
- A1 (média): o modelo novo com outra grafia dava várias pendências e cards. Curado: canonização do `to_base`.
- A2 (baixa): `setsid` sem `-f` (busybox) apagava o marcador. Curado: cai no segundo plano comum.
- A3 (nit): dois mutantes sobreviviam (piso com data e rc 1). Curado: dois casos na bancada.
- TAB (baixa, fora do delta): TAB ou quebra de linha deslocava os campos. Curado: todo espaço vira `_`.

3ª passada (delta 2, head 35e168238), APROVADO COM RESSALVAS: as duas ressalvas estão em Limites.

## Mutantes

- O veto de volta (`ladder=ahead; _log block; exit 2`): reprova na bancada (limpa rc 0, mutante rc 2).
- O card sem o redirecionamento e o card em primeiro plano: os dois reprovam no caso de tm lento (cerca de 9 s).
- Sem a cura F1, sem `_j` ou sem o alfabeto: reprovam (2ª passada).

## Limites declarados

- O canônico não normaliza o número: `claude-opus-6`, `-06` e `-6-0` geram três pendências e três cards. Ids com
  `-0` já existiram (`claude-sonnet-4-0`); o custo é um card a mais, que o portão de busca do `item.create` costuma pegar.
- A bancada não tem caso para o `setsid` sem `-f` nem para TAB no payload; as duas curas foram medidas pelo refutador.
- «Mais novo» se infere do id, não de um catálogo. Família ausente da escada com geração menor que a maior conta como mais velha.
- O veto para id malformado não foi mantido. Não há medida de payload malformado vindo do harness, e o id ilegível passa como `unknown`, com aviso.
