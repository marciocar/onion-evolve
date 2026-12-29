---
branch: fix/scene-sweep-split
pr: pendente
date: 2026-12-28
reviewed_diff_sha256: 45f568945a921b081c9e7b4fc75e501a9dfe847795736fc7745728daa885459b
reviewed_code_sha256: a5e5809461d1669f60b14f8884854c96f64928ec8bbcb3f30348a9d04c2c0a8a
reviewed_head: c9cde3c24cc51b1b996fcabd9d371fd0b2ad883e
findings_total: 3
findings_real: 3
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "agente separado de quem escreveu"
nota: "tokens e duration_min: 0 = não medido. O resíduo foi escrito por quem fez a mudança, com o resultado que o leitor entregou."
---

# Passada adversarial: `fix/scene-sweep-split`

## O que muda

Só a bancada e o autoteste mudam (SAC-1724). O caso `list-seat-sweep` vira `list-seat-reads` e quatro `list-sweep-*`, para caber no limite de 60 s com a máquina lenta. No `session_signal.py`, os três vigias que esperam um evento saem nele, com teto de segurança de 120 s; o vigia do silêncio segue com a janela de 1 s.

## Achados

1. O mutante que cala o vigia fica mais lento: espera até 30 s, e não 8 s.
2. Se o autoteste morrer no meio, um vigia órfão pode sobrar por até 120 s.
3. O caso `list-sweep-claims` tem folga curta com a máquina carregada: 10 s de CPU e 17 s de relógio, medidos com carga entre 9 e 20.

Nenhum bloqueia. A leitura confirmou as 67 entradas iguais às de antes, todas ainda reprovando, e a produção intacta.

## Mutantes

Os 13 da varredura foram repontados e morrem pelo caso que os nomeia. Um mutante de cada um dos quatro vigias também morre pelo caso certo. A família inteira não rodou aqui: fica para o fechamento.

## Limites declarados

- Os três achados acima ficam como estão.
- Outros dois vigias do mesmo arquivo usam `--max 20` de relógio e não foram medidos.
