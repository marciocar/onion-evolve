---
branch: fix/sac-1655-brake-all-owners
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: dff7e868dd1b38be0592ff4a2843a7a4d269a973e16458741e09a7edb921634b
reviewed_code_sha256: bb441b075a2ebc77b2fd8d3c510e61fad83c8ba39fc18191a376669a892c2c31
reviewed_head: 4fbd828356ce9f64f5d5faa10126ca56bfc486ca
findings_total: 21
findings_real: 21
findings_blocking: 5
tokens: 931461
duration_min: 36
findings_fixed: 14
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "dois subagentes general-purpose sem o contexto do autor, só leitura, mandato de refutar; três passadas"
nota: "as duas primeiras reprovaram, a terceira aprovou no 1ddb417b5; o rebase sobre a main manteve os quatro commits iguais (git range-diff)"
---

# Passada adversarial: `fix/sac-1655-brake-all-owners`

## O que muda

Com o saldo de 7 dias positivo, card de achado ou ideia, de qualquer dono, só abre se fechar outro. O `--replaces`
confere o card trocado e o fecha com o motivo. Pedido, prioridade 1 ou 2, segurança e subtarefa ficam isentos. As
recusas ficam num registro, com o total no pulso, e o `daily` mostra o saldo por dia. Vale só neste repo, por uma chave.
Decisão do maestro em 26/12: «backlog: estreita, com revisao e analise diaria» (SAC-1655).

## Achados

Bloqueantes, todos curados:

1. Card de segurança era freado e podia ser cancelado na troca. Curado: termos no título e no corpo, e o `--security`.
2. A troca cancelava pedido do maestro quando o card não tinha origem. Curado: leitura declarada em toda troca, e a mãe conta.
3. Sete arquivos que viajam citavam `ops/` sem a marca. Curado.
4. Na segunda passada, a lista de segurança ainda deixava passar títulos reais. Curado: lista maior e saída declarada.
5. A troca só relia o card se tivesse esperado a trava. Curado: relê sempre.

Não bloqueantes: nove curados, entre eles três trocas simultâneas do mesmo card, hierarquia cortada lida como vazia,
linha torta que inutilizava o registro e prioridade desconhecida lida como zero.

## Mutantes

61 casos e 145 trocas de defeito, todas mortas; no nó do card, 22 e 36. As duas famílias em paralelo levaram 330 s.

## Limites declarados

- A razão do `--security` pode trazer uma segunda origem no meio da linha, e o `daily` a leria. Cura no SAC-1656.
- `--security` aceita só sublinhados como razão. Cura no SAC-1656.
- A mensagem da prioridade inválida não cita `medium`, que é aceita. Cura no SAC-1656.
- Oito de 93 cards comuns recentes escapam do freio por um termo no corpo; é a troca que a doutrina declara.
- Dos 412 cards trocáveis, 180 passam em todos os testes; sobra de onde tirar.
- Um mutante («fechado trocado») prova só a mensagem.
- A análise diária não está na batida: o core a roda à mão até a revisão de 06/01.
- Não medido: troca escrevendo no Linear ou no ClickUp reais.
