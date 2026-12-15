---
branch: feat/hourly-training-diary
pr: pendente
date: 2026-12-14
reviewed_diff_sha256: 3e264f82c04afda3a6967244b3b3c17c1a5c3bcf5480e24c7ddc568ef84462cb
reviewed_code_sha256: b8193fed8c87da4775df0ba722f93a88356f651cff2562e85458dca14cd6051f
reviewed_head: 883e9777f
findings_total: 15
findings_real: 15
findings_blocking: 2
tokens: 0
duration_min: 0
findings_fixed: 13
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "passada do autor (achados 1-6); refutador isolado no head f9c54edcb (7-13: REPROVOU com 2 bloqueantes); a mesma passada no delta 763df74c9 (14-15: APROVOU, sem bloqueante); olhar curto do delta 883e9777f (APPROVED, 0 achados)"
nota: "Quatro passadas. O refutador isolado REPROVOU o head f9c54edcb com 2 bloqueantes, curados com caso e mutante; a passada do delta APROVOU o head 763df74c9 com 2 achados não bloqueantes, ambos curados; o olhar curto do delta 883e9777f (a cura do prev) APROVOU, com 0 achados. tokens e duration_min = 0: não medidos. A bancada local não rodou (o lease estourou com o PSI de CPU em 47-53%); o juiz da bancada é o CI."
---

# Passada adversarial: `feat/hourly-training-diary`

## O que muda

A batida da batuta (`baton-pulse.sh --diary`) grava o diário de hora em hora (SAC-1261, fatia 1): o `diary-beat.sh` lê o TSV do mesmo pulso, mede o git e grava no máximo 1 nó `evidence` por hora, só com mudança, num grafo por mês fora do repo, depois da varredura de vazamento das portas, do contrato e do radar. O bloco do `--tsv` do pulso segue igual ao da main; com `--diary`, o stdout vai para o arquivo só durante ele.

## Achados

1. O mutante (f) da bancada trocava só metade da condição: a regex da linha sha seguia recusando, e o mutante não provaria nada. Curado: a âncora passou a ser o `die` do TSV incompleto.
2. O `x_event.source` derivava da instância (nome da pasta do repo), fora do perfil do kg-ssot. Curado: `urn:onion:baton:hourly` fixo, mais o gate do perfil e o caso (h) com mutante.
3. O rótulo do nó da espiada passava de 280 caracteres (SHOULD do contrato). Curado no rebase.
4. (CI, shard 6) A refatoração do --tsv em `emit_tsv` mudou as linhas `print` em que os mutantes sn1 e sn3 ancoram: o mutante virou no-op e a fixture morreu. Curado: o bloco volta byte a byte, e o --diary desvia o stdout só durante ele.
5. (CI, shard 8) O `[ "${_rc}" = 0 ] && _diary_section;` na linha final quebrava o caso (i) do pr-queue, que exige seções nuas. Curado: a checagem do rc foi para dentro da função.
6. (CI, shard 8) A linha final precisa terminar em `_linear_archive_section; exit` (caso (f) do linear-archive). Curado: a seção do diário entra antes dela.

7. (refutador, BLOQUEANTE) A carga gravada saía sempre 1.0: o regex pegava o «1» de «load1». Curado: ancora no número depois de «load1 »; caso (j).
8. (refutador, BLOQUEANTE) Rodado de fora de um repo, o diário recusava um grafo válido: o contrato saía rc 2 e o diário dizia «RECUSADO pela contrato ()», com rc 1. Curado: as guardas rodam de dentro da raiz do repo dono delas, e «não julgou» sai rc 2 com o motivo verbatim; casos (k) e (l).
9. (refutador) Duas gravações concorrentes perdiam uma entrada. Curado: flock em volta de ler, acrescentar e trocar o grafo; caso (m).
10. (refutador) Faltava o mutante que desliga o gate do perfil do x_event. Curado: caso (i).
11. (refutador) O corpo do PR e o resíduo ainda falavam em emit_tsv, que foi revertido. Curado.
12. (refutador, LIMITE) O x_diary não grava o «rc do pulso» que o critério cita: o diário só roda com o pulso em rc 0. Declarado na KB.
13. (refutador, LIMITE) A granularidade do critério é por dia, e a entrada não liga lição por SUPPORTS. Declarado na KB.
14. (passada do delta) A entrada anterior saía do `ds[-1]`, e com gravação fora de ordem a impressão digital comparava com uma entrada mais velha. Curado: maior `x_event.time`; caso (n), com mutante.
15. (passada do delta, não bloqueante) O resíduo estava defasado: o reviewed_head antigo, e o pr e o reviewed_diff_sha256 em pendente. Curado no 749340816 (resíduo somado às três passadas, com o reviewed_head da cura), e o carimbo sai do gerador (pr-finalize).

Olhar curto do delta 883e9777f: APPROVED, 0 achados.

## Mutantes

Família `diary_beat`, de (a) a (h), cada caso com cópia limpa como controle positivo e um mutante: specversion removido, checagem da hora desligada, impressão digital ignorada, regex do (#N) quebrada, varredura removida, linha sha ignorada, varredura forçada sem registro, source virando caminho. Mais (i) gate do perfil desligado, (j) regex da carga sem âncora, (k) sem o chdir, (l) «não julgou» virando rc 1 e (m) sem a trava e (n) com `ds[-1]` no lugar da maior hora. Na `baton_pulse`, o caso (c2) com o mutante que tira a chamada `_diary_section`. Nenhum rodou verde localmente; o juiz é o CI.

## Limites declarados

- O `x_event.time` editado à mão e sem aspas compararia fora de ordem (a maior hora sai da comparação como texto).

- Sem passada isolada nem Elenxo nesta rodada.
- Ainda não se provou que a saída do `--tsv` ficou igual depois da refatoração: a família `baton_pulse` no CI é a prova.
- O diário mede a ref local `origin/main` (sem fetch).
