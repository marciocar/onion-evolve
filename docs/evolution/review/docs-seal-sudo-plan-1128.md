---
branch: docs/seal-sudo-plan-1128
pr: pendente
date: 2026-11-28
reviewed_diff_sha256: 46200b8e05105510439d57320fdafa391872e54cd5c747214b9951907699043c
reviewed_code_sha256: 78c6ba4e426ed21375fda71031f4fd3e9a7069bbe76411c1290ab4cdbef6bca4
findings_total: 6
findings_real: 4
findings_blocking: 1
tokens: 81647
duration_min: 1
findings_fixed: 3
verdict: REJECTED_AND_FIXED
elenxo: false
reviewer: "subagente general-purpose isolado (sonnet), só leitura, sem o contexto da conversa, com mandato de refutar"
nota: "PR só de selo: a resposta do maestro «Selar + mitigação já» ao plano final do sudo (Delphi sudo-nopasswd-sessions-1127 revisto por 3 especialistas), gravada pelo kg-decide-seal.sh."
---

# Passada adversarial: `docs/seal-sudo-plan-1128`

## O que muda

Entra o nó de decisão `D_SUDO_PLAN_EIGHT_STAGES_1128` no grafo `chat-agent-isolation-2026-10`, ligado por TRACES_TO a `C_OPCAO_2_SEPARATE_UID_RUNNER`. Ele registra o plano em 8 etapas para tirar o sudo sem senha da conta das sessões. Destino: mecanismo, com a guarda SAC-572 (a etapa 1).

O teto do meta sobe de 143 para 144 nós, com a justificativa no próprio meta (REGRA 58).

## Achados

O revisor isolado reprovou por um achado bloqueante: o nó não dizia o que era a «mitigação já», que é a própria escolha do maestro. A cura copiou para a narrativa o texto da opção escolhida:
- o maestro não digita senha de sudo em terminal da conta das sessões;
- o gpg-agent fica com cache 0 enquanto houver sessão;
- a etapa 0 vira card para o maestro;
- as etapas 1 e 2 começam com a vps-ops depois do Supabase.

A narrativa também registra a opção descartada e o prazo previsto.

Outros dois achados reais foram curados:
- o `locator` usava aspas de citação num resumo e trazia números do Delphi como se fossem da pergunta; virou resumo declarado, e o Delphi entrou na narrativa como fonte separada;
- a narrativa sugeria que a guarda cobria a decisão inteira; agora diz que o SAC-572 cobre só a etapa 1, e que as etapas 2 a 7 viram cards da vps-ops.

O achado do motivo da mudança de plano (senha capturável na conta das sessões) também entrou na narrativa.

Radar `--integrity --schema` rc 0 e contrato rc 0, com 144 nós.

## Mutantes

Não se aplica: o PR só grava um selo no grafo, sem código.

## Limites declarados

- O rótulo resume as 8 etapas e omite detalhes (SSH próprio da conta admin, units por projeto, reinício dos processos). Eles estão na pergunta resumida do `locator` e na narrativa.
- `impact: 5` e `confidence: 0.9` são os padrões do selador para decisão do maestro por testemunho, sem derivação própria.
- Os caminhos de máquina (/etc, /proc) foram trocados por descrição ("fora da home", "procfs") por exigência da REGRA 99.
