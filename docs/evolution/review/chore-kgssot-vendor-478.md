---
branch: chore/kgssot-vendor-478
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: PREENCHA
findings_real: PREENCHA
findings_blocking: PREENCHA
tokens: PREENCHA
duration_min: PREENCHA
findings_fixed: PREENCHA
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: ""
---

# Passada adversarial: `chore/kgssot-vendor-478`

> Os campos `PREENCHA` do frontmatter e a seção «Achados» são da passada isolada, que o core conduz.
> `reviewed_diff_sha256: pendente` fica: o pr-finalize carimba.

## O que muda

`vendor/kg-ssot` sobe de 4.77.0 para 4.78.0 pela tag oficial `kg-ssot-v4.78.0`, com
`kg_vendor.py update --verify-attestation` rc 0 e `check` rc 0 (1357 arquivos, todos conferidos por sha256).

- **Origem.** A tag pública aponta para o commit `585c4f291481`, e é ele que o carimbo grava. O `9006c1204626` é o commit
  da mesma tag no repositório de desenvolvimento da kg-ssot. Os 1367 arquivos comuns às duas árvores têm o mesmo blob;
  só o `.github/workflows/release.yml` existe apenas na pública, e ele não vem na cópia.
- **Contrato v4.37, sem mudança.** O `change` do `spec/release.json` diz class feature, contract_changed false,
  verdicts_changed false, advisories vazio.
- **Código.** Em `tools/` entra um arquivo só, o `kg_change.py` (plano de mudança por id de nó: `check`, `apply` e
  `revert`). Nenhuma outra ferramenta muda; o resto do diff é documentação, locale, `release.json` e a tabela de
  identidades. Nada no core chama o `kg_change.py` hoje.
- **Base do gate (`.kg-ssot/gate`) intocada.** As notas não pedem regravação e o `ops/kg-gate-ci.sh` passa com a base
  atual: 299 grafos, 299 passam no MUST, 0 na dívida herdada, nenhum código novo. O `contract.json` segue dizendo kit
  4.77.0, que é o kit que gravou a base.
- **Ação pedida pelas notas: nenhuma.** Quem usar o `kg_change.py` deve pôr `.kg-change/` (os recibos) no `.gitignore`.

## Prova prévia

O teste nos consumidores rodou antes, no notebook, contra o core 0682e887f: rc 0, 70 famílias, bancada e gate rc 0 no
candidato e no controle, sem regressão. Recibo
`~/.local/state/onion/measurements/kg-consumer-check-9006c12046263d898a7014aa40e9828121cb76bb.json`
(sha256 00a413a5538e), candidato `9006c1204626`. Não foi repetido aqui.

## Medido nesta branch

O gate do contrato saiu rc 0. As famílias da bancada e o lint entram aqui quando a fila da máquina os liberar.

Card SAC-1379.

## Achados

A preencher pela passada isolada.

## Mutantes

Não se aplica: a subida não muda código do core. A conferência é o hash contra a release atestada.

## Limites declarados

- A prova prévia é do core 0682e887f; a branch parte da 6ac709c14, mais nova.
- A suíte de conformidade do vendor não foi rodada aqui.
- O efeito nos adotantes e nas portas não foi medido.
- A bancada completa e o pré-voo não rodaram nesta etapa: são do core.
