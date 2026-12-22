---
branch: feat/caddy-vikunja-vhost
pr: pendente
date: 2026-12-22
reviewed_diff_sha256: 6271f4e6ba57f3a1fac6024792bb1e839bf3cfca9b9209f1633281782cc94d65
reviewed_code_sha256: 2cccc13b5344e73ff41bf29b286d1deaeb3879af9b590a935cc39ae980ff328f
reviewed_head: bc4ac9118
findings_total: 8
findings_real: 8
findings_blocking: 0
tokens: 107804
duration_min: 5
findings_fixed: 2
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente general-purpose, mandato REFUTAR, só leitura, numa cópia mktemp -d (Caddyfile, conf.d, instalador e o compose do Vikunja), com caddy v2.11.4 local"
nota: "Duas passadas do mesmo refutador: a 1ª sobre o vhost (6 achados, 0 bloqueantes; curados o nº 2 e o nº 5), a 2ª só sobre as curas (2 achados, 0 bloqueantes, APPROVED). tokens conta só a 1ª passada (107804); a 2ª não devolveu a contagem."
---

# Passada adversarial: `feat/caddy-vikunja-vhost`

## O que muda

- **`ops/caddy/conf.d/vikunja.caddy`** (novo): `task.onionevolve.com` → `reverse_proxy 127.0.0.1:3456` da raiz (o SPA e a
  API `/api/v1` do Vikunja 2.8.0 no mesmo processo), `encode zstd gzip`, `request_body max_size 25MB` (o app limita a
  20 MB), `X-Content-Type-Options`, `Referrer-Policy`, `X-Robots-Tag noindex`, CSP só com `frame-ancestors 'none'` e
  `# verify: https://task.onionevolve.com/api/v1/info 200`. Instalado pelo `ops/install-caddy-config.sh` sem mudança nele.

## Achados

1. **LIMITE, declarado no comentário.** O install instala todo arquivo do conf.d em qualquer execução e não desfaz quando
   o verify falha (000 sem DNS, 502 com o contêiner parado), e o Caddy tenta o ACME sem DNS. Cura: o merge e o reload
   esperam o DNS e a subida do contêiner (dito no corpo do PR e no comentário do vhost).
2. **LIMITE, curado.** Sem CSP nem `X-Frame-Options`, a tela que carrega a sessão ficava emoldurável. Cura: `header
   Content-Security-Policy "frame-ancestors 'none'"` (não toca script nem estilo). 2ª passada: o cabeçalho sai em 200,
   SSE, 502, 413 e 101.
3. **NIT, declarado.** Cabeçalho que o upstream também mande sai duplicado (medido com upstream simulado). Conferir com
   `curl -sI` depois da subida.
4. **NIT, declarado.** Sem `Strict-Transport-Security`; os vizinhos também não mandam. Decisão para todos os vhosts, fora
   deste PR.
5. **NIT, curado.** O comentário dizia 502 antes da subida; sem DNS é 000. Corrigido.
6. **NIT, declarado.** O arquivo não passa no `caddy fmt` (espaços, não tabs), como `gmill.caddy` e `sandbox.caddy`; o
   instalador não cobra.
7. **LIMITE, declarado (2ª passada).** `frame-ancestors 'none'` também barra iframe da própria origem; se o Vikunja
   pré-visualizar anexo (PDF) em iframe próprio, quebra. Cura escolhida: manter `'none'` e testar a pré-visualização de
   anexo no navegador na 1ª subida; a troca para `'self'` fica como saída se quebrar.
8. **NIT, declarado (2ª passada).** O CSP sai duplicado quando o upstream manda o seu; o navegador aplica os dois, e o
   nosso só trata de iframe.

Medido e não refutado: `caddy validate` do estágio com todos os conf.d; ordem das diretivas no adapt (headers,
request_body, encode, reverse_proxy); o `sed` do instalador extrai a linha do verify; websocket 101 com eco; SSE sem
`Content-Encoding` e sem buffer; upload de 21 MB e multipart de 20 MiB passam, 26 MB dá 413 (com e sem chunked).

## Mutantes

Não se aplica: o diff é configuração, sem guarda nova. A família `install_caddy_config` (138 pass / 0 fail) roda o
instalador contra o conf.d real.

## Limites declarados

- Não medido no Vikunja real: `/api/v1/info` 200 sem autenticação, o websocket e o SSE dele, os cabeçalhos que ele manda,
  e se `20MB` do app é MB ou MiB.
- Os vhosts vivos 0640 em `/etc/caddy/conf.d/` não foram lidos; colisão de host com eles só aparece no estágio do install.
- O pré-voo `--plan` do install hoje morre em `hooks.caddy` (onion-messaging proxia `127.0.0.1:3061` e `:8790`, fora da
  coluna de upstreams do `service-vhosts.tsv`): defeito à parte, que barra qualquer install, inclusive este.
