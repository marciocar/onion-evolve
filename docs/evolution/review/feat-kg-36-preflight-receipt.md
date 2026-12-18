---
branch: feat/kg-36-preflight-receipt
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: d81c3572a883348f6c7e7a28dd5e6af76ed6409a529a5a2f691b7366fe6f645c
reviewed_code_sha256: d72850ce20aa81061447476d9637502ea5a9afe317e037c8e6ceed9a8e83d373
reviewed_head: f49e296b0bd9831e6c9cd4065b894cadd6ba732d
findings_total: 10
findings_real: 10
findings_blocking: 3
tokens: 169379
duration_min: 10
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (general-purpose, clone mktemp só leitura, padrão REPROVADO), 1 passada e 2 re-revisões
nota: "1ª passada sobre 439f794e0 REPROVADO (1 bloqueio); re-revisão sobre 9628d71f6 REPROVADO (1 bloqueio novo da cura); 2ª re-revisão sobre 9b52a92fc APROVADO; o CI achou o load_max vazio, curado em f49e296b0, 3ª re-revisão APROVADO (0 achado)"
---

# Passada adversarial: `feat/kg-36-preflight-receipt`

## O que muda

O recibo do pré-voo (KG-36): `ops/testing/preflight-receipt.sh emit|import`, `preflight-run.sh --artifacts`, a lista de
pulados aceitos `preflight-receipt-skips.tsv` e a bancada `preflight-receipt-selftest.sh` (família `preflight_receipt`
do lint-selftest.sh). Uma máquina roda a completa e emite o recibo; a outra o confere contra o commit e o `--list` dele
e, com rc 0, grava a linha no `onion-preflight-ok`.

## Achados

1. (blocking, curado em 9628d71f6) A referência de perda de casos era o último recibo aceito de QUALQUER commit
   presente: uma irmã importada por último escondia a queda que o ancestral mostrava (o mesmo recibo saía rc 0 ou rc 2
   pela ordem de import). Agora só ancestral. Caso `referencia-irma` com mutante.
2. (blocking, curado em 9b52a92fc) Da cura 1: com dois ancestrais paralelos (pais de um merge), o desempate pela data
   do recibo escondia a queda feita na resolução do merge. Agora vale a fronteira de ancestrais inteira. Caso
   `referencia-merge` com mutante.
3. (non-blocking, curado) O texto «recibo alterado» prometia mais que o hash: agora diz corrompido no caminho, não forja;
   o cabeçalho diz que o carimbo libera o `--stamped` e nunca o CI.
4. (non-blocking, curado) Linha da lista de pulados com prefixo vazio aceitava qualquer pulado: agora rc 2. Caso
   `lista-prefixo-vazio` com mutante.
5. (non-blocking, curado em parte) Mutante sobrevivente no HEX40 do import: caso `commit-curto` com mutante.
6. (non-blocking, curado) Mesmo commit guardado duas vezes: valia o primeiro pelo nome do arquivo; agora o mais novo.
7. (non-blocking) Datas: limite declarado abaixo.
8. (non-blocking) Sem referência e sem TSV do CI a perda passa calada (declarado no cabeçalho); limite abaixo.
9. (non-blocking) Custo da fronteira de ancestrais; limite abaixo.
10. (blocking, achado pelo CI do #1932, curado em f49e296b0) O caso `(artefatos)` exige `load_max` numérico, e o
    amostrador de carga em segundo plano só gravava depois da 1ª volta: a bancada rápida do runner terminava antes e o
    campo saía vazio. Agora há uma amostra síncrona no começo e outra no fim, com escrita atômica; mutante no
    `_art_load`. A 3ª re-revisão (isolada) aprovou a cura sem achado.

Sem achado: escrita no `onion-preflight-ok` (uma só via `--record-green`, flock e mv atômico; rc 1/2 nunca grava) e
conta de famílias contra o `--list` do commit (medido com `git archive`: 400 famílias, idênticas).

## Mutantes

39 mutantes, um por guarda, todos reprovando o caso dela (`preflight-receipt-selftest.sh --mutants`); 44 casos verdes.
Os 4 mutantes novos desta passada: `referencia-irma`, `referencia-merge`, `lista-prefixo-vazio`, `commit-curto`.

## Limites declarados

- O recibo não protege contra forja: quem refaz o hash passa (medido: recibo com alfa=400 e hash refeito deu rc 0). O
  carimbo importado libera o `--stamped` (atalho do pr-finalize e passada do pre-pr/pr), nunca o CI, que segue juiz.
- A lista de pulados casa por prefixo: o texto depois do prefixo é livre.
- «Do futuro» tolera 5 min de relógio; a duração da rodada não é limitada.
- O TSV do CI só vale quando não há nenhum recibo aceito ancestral; um recibo aceito com aviso vira a régua do próximo.
- Falta caso e mutante para o `os.unlink` do recibo guardado quando o carimbo falha, e para o rótulo do `--machine`.
- A referência custa um merge-base por par de recibos guardados ancestrais (n²) e o guardado não tem poda: com centenas
  de recibos o import fica lento.
