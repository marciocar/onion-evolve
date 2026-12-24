---
branch: feat/sac-1629-signal-reply
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 6f042d4606e66818a8c7a75fd5238a99073782aa3d4a7b2eb804fe188662cf47
reviewed_code_sha256: a2ac10501e6caa664fd0cceb8a0337d4fe2be685195167c714aa45508a0ae953
reviewed_head: 93fe4941cfa495551c92c899e0a4f1df232ff1a0
findings_total: 11
findings_real: 11
findings_blocking: 0
tokens: 146502
duration_min: 6
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, só leitura, uma leitura"
nota: "tokens são o contexto do refutador na última resposta"
---

# Passada adversarial: `feat/sac-1629-signal-reply`

## O que muda

- A sessão que recebe um recado do tipo `message` pode responder, uma vez, e a resposta fica no `status` do sinal.
- O texto do recado chega cercado no documento do sinal, como dado.

## O que resistiu

Selftest 49 de 49 na cópia do refutador; 12 mutantes novos mortos pelo caso que os nomeia; cerca de texto, frontmatter, caminho no id e no destino; 4 rodadas de 12 respostas simultâneas, sempre com uma aceita.

## Limites declarados

- A resposta fica disponível pelo `status`; mostrá-la depende da tela da fábrica (KG-516).
- Registro JSON válido mas malformado, ou sem permissão de escrita, sai com rc 1, fora do contrato (SAC-1634).
- O `message` leva o caminho absoluto do script: não versione o sinal em repo público sem tirar o caminho.
- Ack tardio troca `expired` por `acked` (SAC-1634).
- Arquivo de sinal editado ou apagado continua `delivered`.
- Relógio para trás reabre o prazo.
- A conferência do repo não é credencial: vale para o mesmo usuário da máquina.
- O filtro de invisíveis é parcial, e emoji composto com ZWJ é recusado (SAC-1634).
- `reply.by` traz o id da sessão que respondeu.
- A trava da corrida não tem caso na bancada (SAC-1634).
- O comando aponta o checkout principal do core: atualize-o antes de usar.
- O comando de resposta chega na moldura de dado não confiável; uma sessão rigorosa pode reportar o recado e não responder. Só a ponta a ponta mede isso.
