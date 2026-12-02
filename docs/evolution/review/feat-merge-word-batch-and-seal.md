---
branch: feat/merge-word-batch-and-seal
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: d7288c0e03d0287705fe72241ed4165865c15a2fc21187985e610e694a6749ca
reviewed_code_sha256: f0e203d6f91d0154883cc94b9a80dc9790bc9411f6bde8f0021f78e782b17d25
reviewed_head: 400a4ab9ccfeb089461ad074013505cbe8baa63b
findings_total: 39
findings_real: 24
findings_blocking: 0
tokens: 835759
duration_min: 26
findings_fixed: 18
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, sem o contexto da conversa; 7 passadas — o diff inteiro nas 2 primeiras, o diff inteiro com foco no delta das curas na 3ª e na 4ª, a linha do pathspec na 5ª, o comentário do (rh) na 6ª e a linha fecho do residue-reseal no tsv na 7ª, as duas últimas sem achado)
nota: "SAC-651 e SAC-650, empilhado no #1818. Toca ops/moat-targets.tsv (o veto do MOAT) e review-artifact-check.sh: PR de guarda, merge do maestro. A 3ª passada rodou git add -A e reset --hard no repo principal por um cd que falhou (incidente reportado ao core, que conduz a recuperação)."
---

# Passada adversarial: `feat/merge-word-batch-and-seal`

## O que muda

- **SAC-651 (a), a palavra por lote:** o `ops/merge-serial.sh` aceita `--maestro` e o repassa ao `ops/pr-merge-verified.sh` de cada PR da série, em ordem. A linha `ato script ops/merge-serial.sh --maestro` em `ops/moat-targets.tsv` faz o hook do MOAT barrar a sessão na linha da série. Medido antes da linha: o hook real deixava passar `bash ops/merge-serial.sh --maestro 1818 1820` (rc 0), e o verificado, rodando como filho, recebia a flag sem o hook ver. Depois da linha: rc 2. O hook não mudou, só o dado que ele lê.
- **SAC-651 (b), o recarimbo da fórmula com prova:** `onion_r56_reseal_legacy` (lib), `ops/residue-reseal.sh` (CLI, com `--check`) e o `pr-finalize` antes do rebase e no `_restamp`. A função grava a fórmula nova só se a antiga reproduz o selo, e acrescenta a prova no corpo do resíduo: o hash antigo, a fórmula, a base e o hash novo.
- **SAC-650, o selo honesto:** o `pendente` exige `reviewed_head:`. O `onion_r56_pending_check` só deixa carimbar se o código atual for o daquele head. São três condições: o hash +/− do índice igual ao do head, as linhas do índice da KB iguais (só as contagens normalizadas) e, em todo arquivo do PR que a main não tocou, o mesmo blob. O esqueleto deixa `reviewed_head: PREENCHA`, que o esquema reprova.
- **O grafo `merge-accel-2026-11`:** a suspensão do trem (com o card SAC-661), as três peças de 02/12 com o card no `trace`, e a Cura A com o SAC-662.

## Achados

As 5 passadas somam 39 achados. 24 são reais, nenhum bloqueador, 18 curados e o resto declarado abaixo.

1. **MAIOR (1ª), curado em parte e declarado:** o `reviewed_head` é autodeclarado. O esqueleto preenchia o HEAD da hora, que pode já trazer a cura não revisada. Cura: o esqueleto agora deixa `PREENCHA`, e o comentário da lib e o preâmbulo dizem o teto.
2. **MAIOR (1ª), curado:** o índice da KB ficava fora do hash, e a entrada escrita à mão passava. Agora as linhas +/− dele entram com as contagens normalizadas. Na 2ª passada a normalização ficou restrita às formas que o `--write-counts` regrava.
3. **MAIOR (2ª), curado:** a mesma linha movida no mesmo arquivo não muda o hash +/−. Agora o arquivo que a main não tocou tem de ter o mesmo blob do head.
4. **MAIOR (3ª), curado:** os nomes saíam por regex no cabeçalho `diff --git`. Nome não-ASCII (entre aspas) e renomeação (o nome velho) escapavam. Agora vêm de `--name-only -z`.
5. **MAIOR (3ª), curado:** o caso ph6 matava o mutante pelo motivo errado. Agora ele move a linha num arquivo da base com nome não-ASCII, e tem um controle que prova que o hash +/− não vê a mudança.
6. **MENOR, curados:** a conversão antes do rebase deixa de rodar com `pendente`; o texto do lote diz o que o `--maestro` dispensa e o que não dispensa (`_fallback_guard_gate`); o stderr não se mistura mais ao hash; há mensagem de reserva com a lista vazia; a lista virou array; a variável do laço foi renomeada (`mf`); o nome entra no pathspec como `:(literal)`; as mensagens de cura do pr-finalize, do pr-ready e do pr-merge-verified citam o `reviewed_head` e o `residue-reseal`; a contagem de nós do grafo e o rótulo `ato-lote` foram corrigidos; o comentário do `(rl)` não afirma mais um rebase que o caso não mede.

## Mutantes

Cada mudança tem um caso e um mutante que morde, todos verdes na bancada local com `ONION_LOAD_PRIORITY=P3`:

| Caso | Mutante |
|---|---|
| merge_serial (mw) | o `_ARGS` sem o repasse do `--maestro` |
| moat_gate (ato-lote) | o tsv sem a linha `ato` do merge-serial |
| hook_regen_table (ph) | o `pending_check` sempre verde |
| hook_regen_table (ph5) | sem a comparação das entradas da KB |
| hook_regen_table (ph6) | sem a conferência do arquivo inteiro |
| hook_regen_table (rl) | sem a conferência da forma antiga |
| residue_schema (rh) | sem a conferência da forma do `reviewed_head` |
| pre_push (ph-pf) | o motor sem o `pending_check` |

## Limites declarados

- **O `reviewed_head` é declarado por quem escreve o resíduo.** A função prova que nada mudou depois do head declarado, não que o refutador leu aquele head.
- **No arquivo que a main também tocou desde o head, só as linhas +/− contam:** a mesma linha movida ali passa.
- **A normalização da KB é por forma:** um `**2026**` dentro de uma entrada vira contagem.
- **Com `GIT_LITERAL_PATHSPECS=1` exportado, o `:(literal)` não casa nada:** a conferência recusa por excesso (falha fechada). A variável não é usada pela lib.
- **O `2>/dev/null` do `_onion_code_names` falharia aberto se o pré-requisito do `onion_codehash_at` saísse da ordem.** Hoje ele recusa antes.
- **Migração:** os PRs abertos com resíduo `pendente` sem `reviewed_head` passam a ser recusados no carimbo. A receita é uma linha, `reviewed_head: <o commit que o refutador leu>`.
- **O veto do `--maestro` cai pela substituição de comando (`$(echo --maes)tro`),** igual ao do verificado. O mapa do MOAT é camada de conformidade, não fronteira.
- **O head declarado é o merge da base** (`git merge origin/feat/pr-queue-head`, depois da 5ª passada): o código do refutador é o de 94e18aeb5, e o merge só trouxe a cura de CI do #1818 (c47a0b91d, 4 linhas do seletor da bancada), revisada pelo resíduo daquele PR. Nenhuma linha deste PR mudou no merge.
- **O `--maestro` da sessão barrado** está provado em sandbox pelo hook real, que é o caso `ato-lote`. O `!` do maestro passar não se prova em sandbox: ele não passa pelos hooks de ferramenta.
