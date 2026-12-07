---
branch: feat/caddy-static-panel-909
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: 4a3ab8207bfcabbdc514b1979e8213aa2f7cb3b36e785262ab442550ffcac4f2
reviewed_code_sha256: 5d0c12aa616b0482e4d81b9df25bfdf0517d5a00658e1bc5b9ec79fd9378c3a8
reviewed_head: 69099300c
findings_total: 12
findings_real: 12
findings_blocking: 6
tokens: 864000
duration_min: 40
findings_fixed: 11
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose opus, sem o contexto nem o raciocínio do autor, mandato de refutar; só leitura, rm só no próprio mktemp), em cinco passadas: e0b52cf2c, aff2a1dbd, 98140dd0c, 28f4edb98 e 53273adef"
nota: "SAC-909. O vhost estático com senha do painel (linha file:<raiz>) entra no limite do repo do install-caddy-config. Cinco passadas do mesmo refutador isolado, com caddy adapt real e o Caddy servindo em loopback dentro do mktemp dele, sem /etc e sem o Caddy servido: REJECTED (3), REJECTED (3 + 1 da bancada), REJECTED (1 bloqueante + 1 não bloqueante), APPROVED (2 tetos, curados depois) e APPROVED (2 não bloqueantes: um caso de bancada curado e a senha literal, que vai para o SAC-923). Depois do APPROVED da 5ª mudou só a bancada (o tr2 recusa saída com Traceback) e o nó do grafo; o mesmo refutador conferiu esse delta em 69099300c (APPROVED, mutante q4 reprovando 137/1). Tokens e minutos são os relatos do refutador por passada (~119k+159k+178k+193k+215k; ~5+11+5+12+7 min), sem contar a sessão do autor."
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

10. **Dois tetos, não bloqueantes, curados no lote do pré-PR.** Os dois dependiam de um VALOR de segredo que o
    `caddy-site-secrets.sh` não gera hoje.
    - Segredo começando com `/` ou `-` mudaria o papel do token. Cura: o 1º caractere fica em `[A-Za-z0-9$]`.
    - Segredo de valor literal `import`. Cura: o render conta `import`, `{$`, `{file.` e `{env.` contra o texto
      neutralizado, e assim um fragmento num comentário também não esconde o montado.

### Lote do pré-PR (53273adef), revisores de branch

Os quatro revisores (código, testes, metaspec e docs) não acharam bloqueante. O que mudou:
- a linha `file:` passa a EXIGIR `authentication` incondicional antes de todo file_server. Esta é uma decisão de
  desenho além do brief, coerente com «vhost estático com senha»;
- handler que não é string é recusado sem traceback;
- casos honestos e lacunas de bancada;
- comentários do script e do tsv.

### 5ª passada (53273adef): APPROVED

11. **Real e não bloqueante, NÃO curado: vai para o SAC-923.** A senha pode ser uma que o próprio repo conhece: um hash
    literal em `basic_auth` passa, porque o juiz exige a autenticação, mas não que a senha venha de um `@@MARCADOR@@`.
    Não atravessa o limite do repo, porque a raiz é escrita pelo próprio serviço.
12. **Real e não bloqueante, curado (bancada).** O caso do handler que não é string não mordia: o traceback do Python
    3.15 imprime a própria linha do `no()`. Cura: o `tr2` exige também a ausência de `Traceback`. O mutante M27 agora
    reprova o caso.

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
- `basic_auth` só num caminho, num `handle` ou num `not path`: recusado;
- `basic_auth {}` sem contas: 401 em tudo (falha fechada);
- a contagem do render não tem como esconder um fragmento;
- sem regressão nas 7 fontes reais de upstream;
- o trecho real do painel passa, sem falso positivo.

## Limites (o que a guarda NÃO vê)

- symlink DENTRO da raiz apontando para fora: o Caddy o segue, e o juiz não lê o disco;
- a origem da senha (achado 11, SAC-923);
- o adapt roda sobre o arquivo isolado: por isso o `import` é recusado, e não julgado.

## Bancada e mutantes

- Bancada (`--selftest`, pelo `apply_config`, como o runner invoca): **138/138 com o caddy real** e **120/120 sem caddy**
  (o caminho do CI), no código final.
- Mutantes: 27, um por peça da cura revertida. Cada um reprova o caso que nomeia, com rc 2 e a mensagem da regra.
  - **M01 a M10 e M23 a M27:** rodados no código final.
  - **M11 a M19:** rodados no 98140dd0c; **M20 a M22:** rodados no 28f4edb98. Os anchors deles não mudaram, e o `tr2`
    só ficou mais estrito. A nova rodada foi parada pela carga da VPS (15 a 24) e pela ordem de fechar o PR.
  - O refutador rodou de novo, por conta própria, os mutantes das curas de cada passada.

## Ato do maestro, depois do merge

1. ff com fetch do clone da vps-ops;
2. DNS de panel A;
3. `ops/caddy-site-secrets.sh panel`;
4. `ops/install-caddy-config.sh --plan` e depois o install;
5. `curl`: 401 sem senha, 200 com senha e 405 no POST.

Nada foi instalado no Caddy servido nem escrito em `/etc`.
