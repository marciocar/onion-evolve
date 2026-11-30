---
branch: chore/vhost-supabase-ticket
pr: pendente
date: 2026-11-30
reviewed_diff_sha256: 9957a00f12fc08937953cd7f3cb1083586457552f87e74b7c34ae6c8bf2c2d8b
reviewed_code_sha256: 0b18cbdf3025925eacb361082dcbe4deb74dfe2af3162c6b127f496e99545b9a
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 87589
duration_min: 1
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "Agente refutador separado (general-purpose, sonnet), só leitura, sem o contexto da conversa, com mandato de REFUTAR; não escreveu a mudança. Uma passada: APROVA, com 2 observações não bloqueantes."
nota: "tokens e duração vêm do relógio do harness (87589 tokens, 32 s, arredondado para 1 min)."
---

# Passada adversarial: `chore/vhost-supabase-ticket`

## O que muda

Uma linha nova em `ops/caddy/service-vhosts.tsv`: `supabase-ticket.caddy`, no clone `~/onion-vps-supabase`, ref `origin/main`, fonte `caddy/supabase-ticket.caddy`, host `supabase-ticket.onionevolve.com` e upstream `127.0.0.1:3071`.

É o nome público do Supabase self-hosted do TicketAi: decisão D2 do maestro (30/11), com o DNS criado às 14:39Z. O conteúdo do vhost mora no repo do serviço. O maestro decidiu publicar junto com o corte, e a instalação é ato dele.

## Achados

1. **Formato:** 6 colunas por TAB, aceitas pelo parser (`ops/install-caddy-config.sh:99-106`).
2. **Ref:** o `origin/HEAD` do clone é `main`.
3. **Porta:** a `3071` é o `SB_API_PORT` da instância (`instances/ticketai.instance:5`), publicado só em loopback (`docker-compose.yml:247`).
4. **Fonte ausente:** sem a fonte na ref, o vhost fica pendente e o que está no ar segue como está (`install-caddy-config.sh:134-135`, `157-171`, `513`, `555`).
5. **Colisões:** nenhum nome, host ou upstream colide; nenhuma bancada conta as linhas do tsv.
6. **Observação (limite):** o gateway é Envoy, com alias `kong`, e não Kong. A descrição do PR fala em «gateway».
7. **Observação (limite):** quando a fonte entrar no repo do serviço, o vhost só vale depois do `git fetch` no clone (`service-vhosts.tsv:7`).

## Mutantes

Não se aplica: a mudança é uma linha de dado, sem código.

## Limites declarados

- As observações 6 e 7.
