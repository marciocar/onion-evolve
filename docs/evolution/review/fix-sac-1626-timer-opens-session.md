---
branch: fix/sac-1626-timer-opens-session
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: pendente
reviewed_head: 19c586d15381b08aa30417782cef8fadcaeb758c
findings_total: 0
findings_real: 0
findings_blocking: 0
tokens: 134234
duration_min: 5
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado no notebook, só leitura, sem contexto anterior; leu esta mudança junto com o ramo do lint, no commit 19c586d1, antes da separação"
nota: "tokens e duração são os da leitura inteira, dos dois ramos juntos; o refutador julgou esta parte por leitura, e quem a executou foi a bancada"
---

# Passada adversarial: `fix/sac-1626-timer-opens-session`

## O que muda

- O texto da unit do timer da batuta é um heredoc expansível, e um comentário dele citava o claude entre crases: montar o
  texto abria uma sessão de verdade. As crases viram aspas angulares.
- O caso `tm1` ganha um claude falso que denuncia pelo rastro, e o mutante com a crase de volta.

## Achados

Nenhum. O refutador confirmou que o texto só expande as duas variáveis que deve, e que o mutante morre pelo rastro, antes
das outras asserções.

## Limites declarados

- Medido antes da cura: 12 sessões reais por rodada da `baton_pulse`, gravadas no registro da árvore. Unit já instalada
  com o texto antigo não é reescrita: basta rodar o ato de novo.
- Só este instalador foi curado; a busca pelo mesmo erro em `ops/` não achou outro.
