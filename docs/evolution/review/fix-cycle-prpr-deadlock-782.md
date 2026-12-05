---
branch: fix/cycle-prpr-deadlock-782
pr: pendente
date: 2026-12-05
reviewed_diff_sha256: 247b6878ee1a38296212aed3f81c5df3ac1ce9d88e5161cac83d35195dfb0997
reviewed_code_sha256: 7756e67cf50c0111082078e98707233815bdddd1aa73279aa8c6b2e804089b75
reviewed_head: 3cd70cc6b
findings_total: 12
findings_real: 12
findings_blocking: 2
tokens: 295000
duration_min: 45
findings_fixed: 3
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "3 refutadores do /engineer:pr (maquinaria, o artefato mente?, adotante) + re-revisão adversarial das curas"
nota: "tokens e minutos estimados pelos refutadores; a 1ª passada leu 58968269d, a re-revisão leu as curas em 3cd70cc6b"
---

# Passada adversarial: `fix/cycle-prpr-deadlock-782`

## O que muda

Com o PR já aberto, o gate do pre-pr do `/engineer:cycle` reprovava o resíduo `pendente` (REGRA 56) e o
`ops/pr-finalize.sh` reprovava o carimbo do ciclo velho (REGRA 125): impasse. O `review-artifact-check.sh`
agora aceita o pendente quando o condutor marca `ONION_CYCLE_PREPR_GATE=1` (só no subprocesso do gate, nunca
no CI de PR) e o `onion_r56_pending_check` prova que o `reviewed_head` reproduz o código. O hash de código
deixa de contar `docs/evolution/cycle/`; o `_restore_res` do pr-finalize diz quando o carimbo ficou no commit
da rodada; o `STATUS_LINE` do condutor não toma mais `--status` por veredito.

## Achados

1ª passada (3 lentes, 58968269d): blocking 1+1+0, non-blocking 3+2+3.
- (blocking, curado em 3cd70cc6b) `engineer-cycle.sh` STATUS_LINE ancorado no começo da linha: veredito em
  lista numerada, no meio da linha ou no rodapé ClickUp deixava de ser lido e o comentário antigo valia
  (fail-open). Cura: palavra `status` não precedida de hífen; caso (sl2) com mutante da âncora antiga.
- (blocking, curado em 3cd70cc6b) mutantes (rr) e (ph-pf) vazios: a cópia mutada do pr-finalize não achava a
  lib e morria antes de chegar ao trap. Cura: mutante em `pfmut/ops/` com `.claude` ligado, e asserção de
  que a rodada chegou ao trap; a lógica do (ph-pf) estava invertida e foi corrigida.
- (non-blocking, curado) as mensagens `die` dos passos 3/4 e do preflight repetiam a frase enganosa.
- Re-revisão (3cd70cc6b): blocking=0; os dois bloqueios conferidos como curados; 1 limite novo (abaixo).

## Mutantes

(pp) sem a chamada da prova; (pp6) sem o literal pendente; (g) condição invertida; (rr) frase antiga do
`_restore_res`; (ph-pf) mesmo lugar do intacto; (cy) dois mutantes do hash; (sl)/(sl2) âncora antiga;
(o2) sem `env=`; (o3) paridade STAMP_DIR. Todos mordem na família isolada.

## Limites declarados

- A marca `ONION_CYCLE_PREPR_GATE=1` é exportável à mão fora do condutor; o teto é o `GITHUB_EVENT_NAME !=
  pull_request` (o CI de PR julga sem ela). Gatilho: primeira aceitação de pendente fora do condutor.
- O diretório `docs/evolution/cycle/` inteiro sai do hash, não só o carimbo do card. Gatilho: arquivo de
  código passar a morar ali.
- Prova que não se mede (git indisponível) sai ARTEFATO-CADUCO rc 1, não rc 2. Gatilho: falso CADUCO medido.
- `reviewed_head` é declarado, não autenticado: o resíduo afirma o commit lido. Gatilho: assinatura de revisão.
- Worktree defasada guarda a regra velha até o rebase. Gatilho: impasse repetido em branch antiga.
- Cópia parcial da casa (lib ausente) sai NAO-EXECUTOU rc 2. Gatilho: adotante sem a lib.
- Referência citada com token de veredito (`/meta:status`, rodapé ClickUp) gera recusa espúria fail-closed
  no condutor. Gatilho: recusa espúria medida em card real.
- A marca pode vazar a outros subprocessos que o gate do pre-pr dispara. Gatilho: segundo validador que leia a marca.
- Fora do escopo do SAC-782, declarados no card: N4-N9, w7, refatoração judge_stamp/lint_pr, C2 trivial,
  y11, comentário duplicado, raízes múltiplas da REGRA 121, recibo do pre-pr preso ao HEAD, ordem rebase ×
  carimbo. Gatilho de cada um: reincidência medida em ciclo real.
