---
branch: fix/seed-graph-contract-keys
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: e51b6d8a534bcb41a09172caab0a98f0ed884c0f68d696ca0d776660c8228fb2
reviewed_code_sha256: ab1d0125aedc8e4c18a2d16c5b60bb7b6121a97ace620833830312f37f085838
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 120280
duration_min: 4
findings_fixed: 3
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente general-purpose isolado (opus), só leitura, sem o contexto da conversa, com mandato de refutar"
nota: "PR toca o lint-selftest.sh (catraca): o merge espera o maestro."
---

# Passada adversarial: `fix/seed-graph-contract-keys`

## O que muda

SAC-583:
- **Semente:** num alvo sem stamp e sem commit, a data deixa de virar `(sem data — ...)` e passa a ser a da semeadura (`date +%F`, o mesmo do write-stamp). Antes, a semente nascia com 2 MUST do contrato.
- **Migração:** o `migrate-seed-graph.sh` passa a mapear as 8 chaves do cabeçalho antigo para `meta.x_<chave>`, o nome do `kg_migrate.py keys` do vendor. Antes, purpose ia para purpose e como_usar para note.
- **Bancada:** ganha (a-keys), (v2-keys), (v3-nostamp) e (v3-MUT).

## Achados

1. **[limite, curado]** A paridade com o `kg_migrate keys` é de nome, não de lugar: o oficial deixa as chaves no topo, e aqui elas vão para `meta`. O comentário agora diz isso.
2. **[limite, curado no comentário]** Passam a existir duas formas na frota: quem migrou antes fica com `meta.purpose` e `meta.note`, e o migrador novo é no-op para esse caso. As duas formas são conformes. A semente atual escreve `purpose` e `note` nativos, com texto dela; o texto do cabeçalho antigo é dado legado e vai para `x_`. A paridade de 3d561219a é superada pelo card SAC-583, que traz o sinal do adotante com kg-ssot 4.56.1.
3. **[nit, curado no comentário]** A (v3-MUT) prova que a (v3) não passa por vacuidade, mas não é o mutante da cura da data. Quem pega essa regressão é a (v3-nostamp): o revisor rodou a semente de origin/main e reproduziu os 2 MUST.
4. **[nit, curado]** A data era em UTC e o write-stamp usa a hora local. O fallback agora usa `date +%F`.

O revisor confirmou:
- as 12 combinações de stamp, commit e flag da semente passam no contrato;
- a migração v1 e v2 sai com as 8 chaves em `x_`, sem colisão;
- nenhum consumidor lê `meta.purpose` ou `meta.note`;
- quem já foi migrado fica idempotente (sha igual).

## Mutantes

- **(v3-MUT):** recoloca `como_usar` no topo do molde. O contrato pega com `MUST form.unknown-key.top.como_usar`.
- **Mapa velho no RENAME** (purpose→purpose, como_usar→note): a asserção de mapa devolve `diverge:purpose,como_usar,purpose,note`, medido à mão e pelo revisor. O contrato sozinho não pegaria, porque o mapa velho também é conforme. Por isso a asserção de mapa é necessária.
- **Seeder de origin/main sem stamp:** a (v3-nostamp) reprova, com 2 MUST.

## Limites declarados

- O SHOULD `form.range.node.label` da fixture legada é dívida herdada do conteúdo, que a migração não altera por desenho.
