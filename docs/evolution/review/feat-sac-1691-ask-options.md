---
branch: feat/sac-1691-ask-options
pr: pendente
date: 2026-12-27
reviewed_diff_sha256: ddc791a16af893c49c6ffe25f25963157baecccecf85321984b3caa9f9c73bf5
reviewed_code_sha256: 1e17b84eed3a258e3fed1b4f4cb17e58b4d7810ef793ab460bc6207ad1bb0954
reviewed_head: 746587f7b589d73733ac8b35b21d17ead27b2d88
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 0
duration_min: 20
findings_fixed: 3
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, que aprovou a versão entregue e releu o delta das curas"
nota: "tokens: 0 = não medido. O rebase sobre a main não teve conflito; o range-diff mostra os quatro commits iguais."
---

# Passada adversarial: `feat/sac-1691-ask-options`

## O que muda

A pergunta reservada ao maestro leva 2 a 4 opções com rótulo, efeito, recomendada e card. A cena do operador as entrega em
`options`, e a resposta volta pela `key`. A tela escolhe; ela não autoriza merge, segredo nem publicação.

## Achados

1. **Curado na doc:** a cena antiga mostra a pergunta sem opções, e a resposta dela é recusada (rc 6). A doutrina manda
   republicar a cena antes do primeiro uso.
2. **Curado:** a leitura conferia menos que o `claim`. Agora uma régua só, a do `claim`, julga nos dois lados.
3. **Curado:** um TAB na 2ª linha, escrito à mão, deslocava a pergunta. Agora a fonte degrada e a dona ainda fecha.
4. O censo antigo mostra o JSON da 2ª linha até o adotante atualizar.
5. Um script antigo que renova a reserva apaga as opções. A resposta antiga é recusada, e a pergunta segue aberta.
6. A leitura custa cerca de 40 ms por reserva com opções.
7. Sem `python3`, a reserva boa sai como fora da forma. A falha é fechada.

## Mutantes

Um ou mais por cura, nas bancadas da reserva, da cena e do sinal.

## Limites declarados

- Achados 4 a 7: ficam como estão, sem perda de resposta nem resposta na pergunta errada.
- Com 20 reservas estruturadas numa máquina muito lenta, a fonte pode passar de 10 s e sair «não medida», nunca «nada espera».
