---
branch: chore/kg-ssot-4820-signed
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 1e77dac568e53c24f84d43a5c580fb80f150243bb25d8001820444104612bc2e
reviewed_code_sha256: 61e12d24c49adf2481493a5799588ae3c182f7b1bd87c02bf61322d79ac1a9c6
reviewed_head: 95f4c6af687ccfd7a8f8ad77680433f24369b713
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 133701
duration_min: 3
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado (Opus), só leitura, uma passada sobre o 95f4c6af"
nota: "3,1 minutos pelo transcrito; tokens são o contexto do refutador na última resposta"
---

# Passada adversarial: `chore/kg-ssot-4820-signed`

## O que muda

- A chave pública e o conferidor da assinatura entram em `ops/kg-ssot-trust/`, num commit anterior ao do vendor.
- O `vendor/kg-ssot` sobe da 4.80.0 para a 4.82.0, a primeira release assinada por chave SSH.

## Achados

O refutador tentou outra chave, outro namespace, manifesto alterado, sem assinatura, `allowed_signers` vazio ou ausente,
signatário errado, `ssh-keygen` fora do PATH, arquivo a mais, sha errado e caminho para fora: tudo recusado. O vendor bate byte
a byte com o manifesto assinado, e refazer o `update` deu o mesmo resultado.

Nenhum bloqueia. Três vão para a KG-vps-497 (a assinatura se confere sozinha):

- O comando de subida que o `currency-census.sh` sugere sai rc 2, porque não leva a assinatura. Falha fechado, com mensagem.
- O gate confere o vendor contra o carimbo, não contra o manifesto assinado: vendor alterado com o carimbo refeito passa.
- Os casos do conferidor não moram na bancada.

O quarto é limite, abaixo.

## Mutantes

Nenhum: não há código próprio novo com bancada. Os casos do refutador rodaram numa cópia.

## Limites declarados

- A assinatura foi conferida na subida; o gate só confere o vendor contra o carimbo.
- O conferidor é idêntico ao da release. A independência vem de ter sido lido antes do uso, não de autoria separada.
- O caso do signatário `*` literal e o conteúdo novo do `kg_ask.py` não foram julgados na passada.
