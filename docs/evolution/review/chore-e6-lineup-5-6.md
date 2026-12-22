---
branch: chore/e6-lineup-5-6
pr: 1971
date: 2026-12-22
reviewed_diff_sha256: f54c4714dca08453ead73e84f95a8bd9a537537dfac5af84e976b3ed105bd109
reviewed_code_sha256: afb49c0d3385f292c7b96ad0bd6120aa264d7e48b5c99d6e7935272f721c49a9
reviewed_head: 5a628de355039587a56502b81159e21fb88b3b16
findings_total: 3
findings_real: 3
findings_blocking: 0
tokens: 70000
duration_min: 10
findings_fixed: 0
verdict: APPROVED
elenxo: true
reviewer: refutador isolado (subagente opus, cópia mktemp, só leitura)
nota: "passada sob nice com a carga em ~29; sem bancada completa, só as funções citadas"
---

# Passada adversarial: `chore/e6-lineup-5-6`

## O que muda

A escada de modelos do eixo E6 passa a ter o Opus 5.6 como primário (`session_models`: opus-5-6, fable-5-2, opus-5-5,
opus-5), e o piso sobe ao Sonnet 5.6. O `fallbackModel` do `settings.json` é a projeção da escada. É um selo direto do
maestro de 22/12: a guarda PreModelSwitch vetou o `/model` dele para o Opus 5.6.

## Achados

1. **A guarda aceita e ainda veta (medido).** Com um evento simulado no `premodelswitch-guard.sh`: o opus-5-6 e o
   opus-5-6[1m] passam pelo picker (rc 0); o claude-opus-4 é vetado (rc 2); o sonnet-5-6 é vetado pelo picker (rc 2,
   é o piso) e passa pelo fallback (rc 0, DEGRADADA); o sonnet-5-5 é vetado (rc 2, o piso antigo sai). Com o baseline
   da origin/main, o opus-5-6 dá rc 2, que é o veto que o maestro viu, reproduzido.
2. **REGRA 70 (fallbackModel do settings.json é PROJEÇÃO da escada de modelos).** `check_fallback_model_parity`
   (lint-artifacts.sh:5599-5618) fica em silêncio, porque session_models[1:] mais o piso dão o fallbackModel. O mutante
   com o settings.json da main dá VIOLATION HARD. O `--only` nos 2 arquivos dá 0 HARD, e a REGRA 83 (Id de modelo
   VERSIONADO só na SSOT declarada) fica muda.
3. **Nada assume a ordem antiga.** O `git grep` no `.claude/` não acha sonnet-5-5 nem fable-5-2 fora do settings. As
   bancadas usam fixture própria (`ONION_RADAR_BASELINES`).
4. **(non-blocking) O Fable vira degradação.** A troca opus-5-6→fable-5-2 pelo picker grava `ladder=degraded`, e o
   aviso de sessão degradada aparece a cada prompt. Isso é coerente com a palavra do maestro («o primário é o opus
   5.6»), mas inverte o comentário «primário: sempre o máximo» da doutrina. É contradição a declarar: o comentário
   novo no baseline traz a palavra dele, datada, e a memória da diretriz foi atualizada.

5. **2ª passada isolada, só o delta c6ef72401..5a628de35 (o Sonnet 5.6 secundário, palavra do maestro).** APROVADO.
   Pelo picker, opus-5-6, sonnet-5-6 e fable-5-2 dão rc 0; sonnet-5-5 dá rc 2 (é o piso); pelo fallback, sonnet-5-5 dá
   rc 0 (degradada ao piso); claude-opus-4 dá rc 2. A REGRA 70 fica muda, e o mutante que troca sonnet-5-6 com fable-5-2
   dá HARD. (non-blocking) opus-5-6→sonnet-5-6 grava `ladder=degraded`, o que é coerente com «secundário». Nada assume
   o piso 5.6.

## Mutantes

- O settings.json da main contra a escada nova dá REGRA 70 HARD (a guarda pega a projeção defasada).
- O baseline da main com a troca para o opus-5-6 dá rc 2 (o veto original, reproduzido).

## Limites declarados

- O aviso de sessão degradada na tela (`session-degraded-notice.sh`) não imprimiu com a entrada simulada da 2ª passada:
  a linha `degraded` no log está provada, o aviso na tela não.

- NÃO MEDIDO: o acesso real da conta ao claude-sonnet-5-6 e ao claude-opus-5-6. O `ops/model-lineup-probe.sh` gasta
  chamadas de API e não rodou. Se o piso não responder, o fallback quebra. Gatilho: a primeira sessão aberta no 5.6
  confirma o primário; a sonda do piso roda na próxima rodada E6.
- O nó de grafo que sela a troca da doutrina do «máximo» fica para a rodada r34 do radar (a medição do Claude Code
  2.1.354–355), que cita este selo.
