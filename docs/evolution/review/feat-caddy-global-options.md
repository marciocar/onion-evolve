---
branch: feat/caddy-global-options
pr: pendente
date: 2026-12-30
reviewed_diff_sha256: f1794e33d5f587a481bfab72db381bbafd280611f4efd1367e1f8c6b799fb396
reviewed_code_sha256: 9e91c34f344089c5ed729851bd47c94836e242e61f6d7dd316b7cb389a259f48
reviewed_head: 4cfc388c4f26a649f2c9440ebdcdaf89d7d62d70
findings_total: 3
findings_real: 3
findings_blocking: 0
tokens: 0
duration_min: 4
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: leitor isolado, agente próprio, só leitura
nota: "uma leitura, aprovada, em cerca de 3,5 minutos; o consumo de tokens não foi medido, e o zero no campo quer dizer isso"
---

# Passada adversarial: `feat/caddy-global-options`

## O que muda

Sete linhas em `ops/caddy/Caddyfile`: o bloco de opções globais do Caddy, com a administração num socket da conta do serviço. Nenhum site muda.

## Achados

Três, nenhum bloqueante, os três sobre o texto do comentário e a janela entre o merge e o ato. Ficam declarados abaixo.

## Mutantes

Não há código novo a mutar. O leitor conferiu que, sem o bloco, o arquivo é igual byte a byte ao da `main`, e que a configuração adaptada só difere na administração.

## Limites declarados

- Entre o merge e o ato do onion-vps-ops, o install do core falha no reload e restaura o backup; os sites seguem no ar. Por isso o ato roda logo depois do merge.
- A volta é o mesmo ato, seguida do revert deste bloco aqui.
- O leitor validou a configuração sem os arquivos importados do servidor, que a conta dele não lê.
- O reload pelo socket foi julgado por leitura, não executado.
