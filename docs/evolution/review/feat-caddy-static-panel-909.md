---
branch: feat/caddy-static-panel-909
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: pendente
reviewed_head: 28f4edb98
findings_total: 10
findings_real: 10
findings_blocking: 6
tokens: 649000
duration_min: 60
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose opus, sem o contexto nem o raciocínio do autor, mandato de refutar; só leitura, rm só no próprio mktemp), em quatro passadas: e0b52cf2c, aff2a1dbd, 98140dd0c e 28f4edb98"
nota: "SAC-909. O vhost estático com senha do painel (linha file:<raiz>) entra no limite do repo do install-caddy-config. Quatro passadas do mesmo refutador isolado, com caddy adapt real e o Caddy servindo em loopback dentro do mktemp dele, sem /etc e sem o Caddy servido: REJECTED (3 achados), REJECTED (3 + 1 da bancada), REJECTED (1 + 1 teórico) e APPROVED (2 teóricos, declarados como teto). Tokens e minutos são os relatos do próprio refutador por passada (~119k+159k+178k+193k; ~5+11+5+12 min), mais os da sessão do autor entre elas."
---

# Passada adversarial: `feat/caddy-static-panel-909`

## O que muda

- `ops/caddy/service-vhosts.tsv`: a coluna 6 aceita `file:<raiz absoluta>` na forma canônica, e entra a linha
  `panel.caddy` (`~/onion-vps-ops`, `origin/main`, `panel.onionevolve.com`, `file:/var/www/onion-panel`).
- `ops/install-caddy-config.sh`, no `adapt_guard`, para a linha `file:`:
  - allowlist própria de handlers: subroute, vars, headers, authentication, static_response e file_server;
  - `vars` só com `root` igual à raiz declarada;
  - file_server sem `browse` e sem `fs`, e com `root`, se houver, igual à raiz;
  - authentication só com o provider http_basic;
  - simulação da ordem: o adapt põe a raiz no `vars`, e o file_server sem raiz serve o diretório de trabalho do Caddy.
- Para todas as linhas de serviço, saídas das passadas:
  - placeholder `{file.`/`{env.` também nas chaves do JSON;
  - `{$VAR}` recusado no texto;
  - `import` recusado como substring;
  - allowlist de matcher;
  - o texto renderizado conferido;
  - o alfabeto do segredo.

Medição de partida, 07/12, caddy v2.11.4, sobre `caddy/panel.caddy` no `origin/main` 2ff71f0 da vps-ops. O adapt gera:
- subroute;
- vars com `root: /var/www/onion-panel`;
- headers;
- authentication http_basic;
- static_response 405;
- file_server **sem** root.

## Achados

### 1ª passada (e0b52cf2c): REJECTED

1. **Real e bloqueante, curado.** A rota do `handle` pertence a um group. Quando outra rota do mesmo group casava, a
   rota da raiz era pulada, e o file_server servia o diretório de trabalho do Caddy. O refutador mediu em execução:
   `GET /x/canary.txt` voltou 200 com um arquivo de fora da raiz.
   - Cura: rota com `group` conta como condicional.
   - Casos novos: caddy real e JSON.
2. **Real e bloqueante, curado. Já existia antes desta branch, nas linhas de upstream.** Em `header {env.X} 1`, o
   placeholder vai para a CHAVE do JSON, e o walk só lia valores. Medido em execução.
   - Cura: o walk também julga as chaves.
3. **Real e não bloqueante, curado.** O parse expande `{$VAR}` com o ambiente de quem lê o arquivo, então o juiz
   julgava um valor e o vivo carregava outro.
   - Cura: `{$` no texto é recusado. Nenhuma das 8 fontes o usa.

### 2ª passada (aff2a1dbd): REJECTED

4. **Real e bloqueante, curado.** O render montava um placeholder com o segredo. `{@@X@@:{fi}le.a}` mais o hash bcrypt
   (que começa com `$`) vira `{file.a}` no parse. Medido em execução: `SECRETFILE-CONTENT [200]`.
   - Cura: `{$`, `{file.` e `{env.` conferidos no texto renderizado.
5. **Real e bloqueante, curado. Já existia antes desta branch.** O matcher `expression` (CEL) lê disco com
   `ph(req, "fi" + "le.X")`, sem escrever a string `{file.`. O refutador mediu um oráculo booleano sem login.
   - Cura: allowlist de matcher, medida nas 8 fontes (host, path, path_regexp, method e not), mais os inertes.
6. **Real e bloqueante, curado. Já existia antes desta branch.** `import` com glob vazio passa no juiz e, no vivo, carrega
   o que existir no caminho.
   - Cura: `import` recusado.
7. **Real e não bloqueante, curado (bancada).** O caso do `{$VAR}` só mordia pela mensagem.
   - Cura: o mesmo caso agora roda também com o caddy real, onde morde pelo motivo de fundo.

### 3ª passada (98140dd0c): REJECTED

8. **Real e bloqueante, curado.** O lexer aceita o token entre aspas ou crases (`"import" x`), e o adapt real incluía
   o conteúdo.
   - Cura: a SUBSTRING `import` é recusada, em qualquer caixa. Há 0 ocorrências nas 8 fontes, contando comentários.
9. **Real e não bloqueante, curado.** Um segredo com `#` ou `<<` mudaria a estrutura do texto parseado no vivo.
   - Cura: na linha de serviço, o valor fica no alfabeto `[A-Za-z0-9./$_+=-]`, que é o do bcrypt e do hex gerados pelo
     `caddy-site-secrets.sh`.

### 4ª passada (28f4edb98): APPROVED

10. **Dois resíduos teóricos, não bloqueantes e não curados**, declarados como teto. Os dois dependem de um VALOR de
    segredo que o `caddy-site-secrets.sh` não gera hoje (ele só gera bcrypt e hex).
    - Segredo que começa com `/` ou `-`: no vivo, o token mudaria de papel (matcher de caminho, remoção de cabeçalho).
    - Segredo de valor literal `import`: a recusa olha a fonte, não o texto renderizado.

    Os dois estão no nó `Q_CADDY_SECRET_ALPHABET_TETO_1207`, com o gatilho: o gerador passar a emitir outro formato.

Conferido sem achado nas passadas:
- `terminal`, `respond`, `abort` e `redir` encerram a cadeia;
- `handle_errors` com file_server;
- `try_files`, `handle_path`, `rewrite`, `php_fastcgi`, `templates`, `map` e `encode`;
- `vars root` alheio e `root` com matcher;
- `{env.}` em valor;
- `log`, `tls cert key` e `import` de arquivo;
- o lexer: `imp\ort`, `"imp"ort` e continuação de linha não incluem nada;
- snippet, rota nomeada, `{args}` e `invoke`;
- matcher com placeholder no valor: o replacer não reexpande;
- sem regressão nas 7 fontes reais de upstream;
- o trecho real do painel passa, sem falso positivo.

## Bancada e mutantes

- Bancada (`--selftest`, pelo `apply_config`, como o runner invoca): **115/115 com o caddy real** e **98/98 sem caddy**
  (o caminho do CI).
- Mutantes, um por peça da cura revertida, 22 ao todo. Cada um reprova o caso que nomeia, com rc 2 e a mensagem da regra.
  - **M01 a M03 e M20 a M22:** rodados no código final (28f4edb98).
  - **M04 a M19:** rodados no 98140dd0c. O diff até o head final só soma casos e as curas de M21 e M22, sem tocar os
    anchors nem os casos antigos. Rodar de novo foi adiado pela carga da VPS (15 a 24), dentro da regra de carga.
  - O refutador rodou de novo, por conta própria, os mutantes das curas de cada passada.

## Ato do maestro, depois do merge

1. ff com fetch do clone da vps-ops;
2. DNS de panel A;
3. `ops/caddy-site-secrets.sh panel`;
4. `ops/install-caddy-config.sh --plan` e depois o install;
5. `curl`: 401 sem senha, 200 com senha e 405 no POST.

Nada foi instalado no Caddy servido nem escrito em `/etc`.
