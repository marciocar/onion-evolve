---
branch: chore/members-dev-pilot-sim-1129
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: e3d235d8d69af0a02847b0bf21630e8e08e33673c845e1176769095236b5fa23
reviewed_code_sha256: cc654377b10bccdd3e796b5b79422c3667ffc84b93e44f1dae34f19ad3fabf07
findings_total: 5
findings_real: 5
findings_blocking: 0
findings_fixed: 3
tokens: 108189
duration_min: 4
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Refutador separado (general-purpose, opus), sem o contexto da conversa, só leitura, mandato de refutar."
nota: "PR de guarda (members.yaml + pino de jwks): o merge é do maestro."
---

# Passada adversarial: `chore/members-dev-pilot-sim-1129`

Este PR registra o membro SIMULADO `dev-nwrjqojj`, do piloto do canal dev↔brain, com a chave de teste pinada.

O refutador achou cinco problemas. Três foram curados e dois ficaram declarados.

1. **Média, curado.** O comentário dizia «fala só com a brain». Na verdade o membro alcança também o inbox do
   core, que é aberto, porque o `sends_to` só declara. O comentário agora diz isso.
2. **Média, curado.** O comentário dizia que a privada ficava «no notebook do dev». Ela mora na VPS, num
   scratchpad 0600 da conta do core. O comentário diz onde ela está de fato.
3. **Baixa, curado.** A entrada no `can_receive_from` da brain não autoriza um consumer, porque quem autoriza é
   o parent. Tirei a entrada e documentei a revogação de verdade: a lista na hora, e o kid e o membro por PR.
4. **Baixa, declarado.** A volta brain → dev fica bloqueada (`exposes_downstream` vazio). É o mesmo padrão do
   outro filho da brain, e a volta vem pelo `tasks/get` da ponte, não por sinal.
5. **Baixa, declarado.** O campo `logto:` não é validado. O valor é fictício, e a validação entra com o mapa
   único de identidade (item 5 do MVP).

Depois das curas, o `members-validate.sh` passa (44 membros) e a ida ao hub sai AUTORIZADO no
`trust-topology-check`. Não houve vazamento de nome: o `private-name-check` deu 0.
