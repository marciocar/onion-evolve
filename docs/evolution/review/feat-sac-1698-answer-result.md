---
branch: feat/sac-1698-answer-result
pr: pendente
date: 2026-12-27
reviewed_diff_sha256: c95aa755f6f19f93cda8fe10491851ab4c1fa2a787a7f0363b84dfa4484fba72
reviewed_code_sha256: d38e6c1248feddb36ab97ac11807b6e54f8e4e31f825ae738b821a95679c769e
reviewed_head: 869da7f1760936786d4c9cac12c8db9ec1fa04d5
findings_total: 7
findings_real: 7
findings_blocking: 1
tokens: 0
duration_min: 30
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada em duas passadas: reprovou a primeira e aprovou a segunda"
nota: "tokens: 0 = não medido. Depois da 2ª passada só entrou uma frase na doc."
---

# Passada adversarial: `feat/sac-1698-answer-result`

## O que muda

O `answer` do `session_signal.py` grava no registro do sinal o que houve com a escolha vinda da tela, e o `status` o devolve. A
página passa a poder dizer se a pergunta fechou ou por que não fechou.

## Achados

1. **Bloqueante, curado:** se o veredito se perdia depois do fechamento (gravação que falha ou processo que morre), a rodada
   seguinte gravava `refused: 8`, e a tela diria «recusada» de uma escolha que valeu. Agora a recusa procura no `resolved.log`
   se este mesmo recado já fechou a pergunta.
2. O registro só tinha a chave `closed` conferida. Agora confere a forma inteira.
3. A recusa rc 9 continua no `status` depois que a dona fecha a pergunta à mão. Dito na doc.
4. O log que não se lê faz a recusa sair só com aviso, sem veredito. Dito na doc.
5. Nenhum caso prova a trava contra um `reply` simultâneo. Limite.
6. Se o `release` grava o log e não consegue apagar a reserva, o `status` diz fechada com a reserva ainda aberta. O defeito é do
   `maestro-ask.sh`, anterior a este PR, e exige falha de disco. Limite.
7. Na recusa rc 8 de um recado que já valeu, a saída do `answer` não diz isso à sessão; o `status` diz. Limite.

## Mutantes

17 do leitor nos casos novos, todos mortos, além dos declarados na tabela do próprio arquivo.

## Limites declarados

- Os achados 5, 6 e 7.
- A página só mostra o resultado quando a fábrica repassar o campo `answer`.
