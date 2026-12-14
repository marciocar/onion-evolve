---
branch: feature/scene-3d-viewer
pr: pendente
date: 2026-12-14
reviewed_diff_sha256: 744dbf0137293024c1c9428ea0c65313af3a9fa2a779707daf4042d970fa8f76
reviewed_code_sha256: 8f22f4e98151c02af7a604366011c77ad62f9802b403e85aa8027c00b7e668e1
reviewed_head: eec6122ba
findings_total: 19
findings_real: 18
findings_blocking: 4
tokens: 0
duration_min: 0
findings_fixed: 12
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refuter-1211f
nota: "Seis passadas isoladas (mktemp, só leitura): 1ª, 2ª, 3ª e 4ª REPROVARAM com 1 bloqueante cada, curado neste PR; a 5ª, de delta sobre daafc0de7, APROVOU com 0 bloqueantes e 4 não-bloqueantes; a 6ª, de delta sobre eec6122ba (só o rótulo encurtado do E_2D_SEEN_IN_BROWSER e carimbos), APROVOU. Cada linha da seção Achados conta um achado (a 2ª passada conta as 20 formas como um achado só). tokens e duration_min = 0: não somados entre as cinco passadas (as duas de delta foram medidas: ~60 mil tokens e 20 min; ~45 mil tokens e 9 min)."
---

# Passada adversarial: `feature/scene-3d-viewer`


## O que muda

SAC-1211, fatia 2 da projeção em cena (SAC-1154): o 2D visto num Chromium headless (um defeito curado: a cápsula
«Sua vez» verde com dado velho), o visor 3D em `/3d` (WebGL 1 cru, sem biblioteca e sem URL externa, lendo só a função
de estado do adaptador), a guarda `scene_viewer_check.py` (external-url, 3d-own-state, 3d-no-fallback) e 48 casos novos
na família `run_scene_selftests` (94 mutantes, contados da bancada). KB `scene-projection.md` 1.2.0; nós `E_2D_SEEN_IN_BROWSER` e `D_SCENE_3D_PRIMITIVES`.

Cura da reprovação do refutador isolado: o `host_of` lê o host pelo parse WHATWG (`\` vale `/` em http(s) e ws(s)),
e `http://evil.example\@localhost/x.js` passou de rc 0 a rc 1; a guarda fecha `srcset` com «//host», `wss?://` e
WebSocket/EventSource no 2D; o shader ou link falho cai em `/?3d=shader` com texto próprio no 2D, não mais em
«não tem WebGL»; a KB conta os casos e mutantes da bancada.

Da 2ª passada do pre-pr (revisor e planejador de testes): a troca de `\` por `/` fazia o escape no host passar
(`http://localhost\u002eevil.example/x` em JS e `\2e` em CSS: rc 1 antes, rc 0 depois da 1ª cura). Agora a
autoridade falha fechado (`\`, `%`, `&` ou caractere fora do alfabeto de host contam como externo), o separador
aceita `\` (`http:\\host`, `\\host`), tab e quebra de linha dentro de URL entre aspas somem antes do parse, a
guarda cobre `imagesrcset`, `poster`, `formaction`, `data`, `fetch('//host')` no JS e WebSocket inline no HTML, e as
âncoras da queda contam só código (o texto num comentário não vale). O mutante (r7) achou que `fell === 'context-lost'`
aparecia duas vezes no 2D: a guarda passou a ancorar a condição inteira do aviso.

Conferido contra os `confirmed` do grafo da dissecação que este PR edita: a proibição de WebSocket/EventSource e o
polling por revisão seguem `E_N2_MECHANISM` (o molde faz polling condicional, sem websocket nem SSE no servidor), e o
visor só no loopback, sem rede de fora, segue `E_N2_NETWORK_SECURITY`. Nenhum dos dois é contrariado.

Da 2ª passada isolada: 20 formas davam rc 0 com o Chromium indo a outro host. A guarda passou a ler o VALOR INTEIRO
de cada string entre aspas: tira `\t\r\n`, decodifica entidades HTML nos `.html` e só então julga; esquema ou duas
barras de qualquer lado (`//`, `\\`, `/\`, `\/`, `///`) com host que não é exatamente o loopback contam como
externo, e a autoridade falha fechado. Antes → depois: userinfo com `)`, `>`, `'`, `` ` `` e espaço (HTML) e `)` (JS)
rc 0 → 1; `htt⇥p://` e `https:/⇥/` rc 0 → 1; `fetch('///host')`, `fetch('\\\\host')`, `fetch('/\\host')` e
`fetch('//%65host')` rc 0 → 1; `http&#58;//` e `&#47;&#47;` rc 0 → 1; `background=`, `ping=`, `fetch('//host')`
inline no HTML e `image-set("//host")` rc 0 → 1; `<img src="http://www.w3.org/2000/svg">` rc 0 → 1 (o namespace
vale só em `createElementNS(` ou numa constante `*NS`). A âncora escondida atrás de um literal de regex segue rc 0:
virou LIMITE declarado e medido (r8). A barreira de fato é o CSP: o caso (u) confere o valor exato, num cabeçalho
só, em toda rota, `/3d` inclusa, e no 403, 404, 405 e HEAD.

Da 2ª leitura do pre-pr (revisor do delta): o branco e o controle iniciais caíam só depois de `=` ou `(`
(`{ u: " //host" }`, `"\x01//host"` rc 0 → 1); o valor sem aspas não era lido (`src=https:host`, `url(https:host)`,
`src=&#47;&#47;host` rc 0 → 1); o valor acima de 2048 caracteres não era lido (rc 0 → 1); o namespace valia numa
atribuição encadeada (rc 0 → 1); e o cheque (u) aceitava diretiva repetida, que o navegador lê pela 1ª ocorrência
(`connect-src *; …; connect-src 'self'` dava ok, agora reprova). O (u) deixou de depender do curl, que não usa.

Do planejador de testes do pre-pr: o ramo de esquema não-http não tinha caso (`ftp://` passaria num mutante que só
olhasse http/ws), nem CR/LF, nem `srcset` com `,ftp://`, nem `background`/`ping` sem aspas, nem a aceitação do
loopback legítimo (`LOCALHOST:8080`, `[::1]:8080`, `createElementNS` com o namespace inline): todos ganharam caso.
O relativo ao protocolo (`//localhost/x`) passou a contar sempre como externo, como a guarda já fazia por regex, e a
docstring diz isso.

Da 3ª passada isolada (bloqueante): as respostas de erro do `BaseHTTPRequestHandler` saíam `text/html` sem CSP, sem
`nosniff` e sem `no-store`, pelo `send_error` de dentro do `parse_request` e do `handle_one_request`, antes do `_send`
e da checagem de Host. Medido por socket cru, antes → depois: `GARBAGE` 400, `GET / HTTP/3.0` 505, `GET / HTTP/x`
400, 150 cabeçalhos 431, cabeçalho de 70 mil caracteres 431 e URL de 70 mil caracteres 414 saíam sem os três
cabeçalhos e agora saem `application/json` com o CSP exato, `nosniff` e `no-store`. O `send_error` passou a sair
pelo `_send`, e o HTTP/0.9 (`GET /` sem versão, que não leva cabeçalho e respondia o corpo cru) é recusado com 400
em HTTP/1.0. Na guarda, o `host_of` cortava no primeiro `]` (`http://[::1].evil.example/x` rc 0 → 1: o `]` tem de
fechar o host ou vir antes de `:`), e o HTML aninhado num `srcdoc` com entidades passava (rc 0 → 1: o valor de
`srcdoc`, depois do `html.unescape`, é varrido de novo como HTML). O mutante «sem `connect-src`» do (u2) não mudava a
semântica, porque o `default-src 'self'` cobre a conexão: virou `default-src *`.

Do pre-pr desta cura (revisor do delta e planejador de testes): o srcdoc aninhado não tinha teto (1100 níveis davam
`RecursionError` com rc 1 e traceback, e não a linha `viewer-check:`); agora, além de 8 níveis, o aninhamento é
defeito nomeado. Faltavam casos para o srcdoc em dois níveis, com aspas simples e em maiúsculas (três mutantes da
guarda sobreviviam): o (p31) os cobre. O (u) ganhou HEAD nos erros crus, `Connection: close` e corpo vazio no HEAD,
e o caso novo achou um defeito: o HEAD de uma 505 levava corpo, porque a 505 sai do `parse_request` antes de o
`self.command` ser lido; o método agora vem da linha de requisição quando falta (u4).

Cura da 4ª passada isolada (bloqueante): o método do HEAD era lido com `split(" ", 1)`, e a linha com tab
(`HEAD\t/\tHTTP/3.0`) ou com branco inicial (` HEAD / HTTP/3.0`), que a biblioteca aceita (ela usa `split()`),
dava a 505 com 39 bytes de corpo. Agora é `split(None, 1)`, com guarda para a linha vazia: as duas formas dão 505
com o CSP exato e corpo vazio. O (u) ganhou as duas por socket cru, e o (u5) é o mutante que volta ao
`split(" ", 1)`.

## Achados

- 1ª passada isolada: `host_of` aceitava `\\@` no userinfo (blocking, curado); `srcset` no 2º candidato, `wss://`, WebSocket e EventSource no 2D, a queda por shader sem texto próprio e a contagem da KB (5, curados).
- 2ª passada isolada: 20 formas davam rc 0 com o navegador indo a outro host (blocking, curado, em 6 classes); a âncora atrás de literal de regex (LIMITE medido pelo r8).
- 3ª passada isolada: respostas de erro da biblioteca sem CSP (blocking, curado); `]` do IPv6, `srcdoc` aninhado e o mutante vazio do (u2) (3, curados).
- 4ª passada isolada: HEAD de 505 com tab ou branco inicial levava corpo (blocking, curado); HEAD de 414 leva 25 bytes (LIMITE); `.meta` não UTF-8 derruba o adaptador (fora do escopo: card SAC-1225).
- 6ª passada (delta sobre eec6122ba, APPROVED): o rótulo novo não perde fato (o que saiu segue em verified_against, provenance e narrative) e a dívida de rótulo voltou a 2160, igual à base; sem achado novo.
- 5ª passada (delta, APPROVED): `head` minúsculo não é HEAD pela RFC 9110 (não é defeito); linha sem palavras fecha sem resposta (LIMITE); HEAD 400 sem caso próprio na bancada (LIMITE); redação do comentário do `_send` (LIMITE).

## Mutantes

Da bancada (cada um com guarda de mutação aplicada): (p2) script de CDN, (p3) `src="//host"`, (p4) `127.0.0.1.evil.example` no lugar do loopback, (p6) `@import "//host"` e
userinfo, (q) pose de `scene.states`, (q2) pose fixa, (r) sem a queda, (r3) o 2D com outro parâmetro, (r4) queda vazia,
(r2) queda medida no navegador, (s) bind em 127.0.0.2 visto no socket, (t) sem a rota `/3d`; da cura do refutador:
(p7) `evil.example\@localhost` e `\@127.0.0.1` (dois mutantes), (p8) `srcset` com «//host» no 2º candidato, (p9)
`wss://evil.example`, (p10) WebSocket no 2D, (p11) EventSource no 2D, (r5) shader sem motivo próprio no 3D e 2D sem
ler `shader` (dois mutantes); da 2ª passada do pre-pr: (p12) `ws://` e `wss://…\@localhost` (2), (p13) separador
`\` (3), (p14) escape na autoridade em JS, CSS, entidade HTML e `%2e` (4), (p15) tab no host (1), (p16) `imagesrcset`,
`poster`, `formaction` e `data` (4), (p17) aspa no 1º candidato do srcset (1), (p18) `fetch('//host')` (1), (p19)
WebSocket inline no HTML (1), (r6) a queda só em comentário no 3D e no 2D (2), (r7) contexto perdido e texto por motivo
(4); da 2ª passada isolada: (p20) userinfo com `)`, `>`, `'`, `` ` ``, espaço e `)` no JS (6), (p21) tab no esquema e
no separador (2), (p22) `///`, `\\`, `/\` e `//%65` no JS (4), (p23) entidade HTML no esquema e nas barras (2),
(p24) `background`, `ping` (1º e 2º item), JS inline no HTML e `image-set` (5), (p25) namespace num `src` (1), (u2)
CSP sem `connect-src` (trocado por `default-src *` na 3ª passada isolada), com `connect-src *` e com `connect-src *` repetido antes do `'self'` (3); da 2ª leitura do
pre-pr: (p26) branco e controle iniciais e valor sem aspas (5), (p27) valor de 2100 caracteres e namespace numa
atribuição encadeada (2); do planejador de testes do pre-pr: (p28) `ftp://` no src e no JS, CR e LF no esquema,
`srcset` com `,ftp://` e `background`/`ping` sem aspas (7), (p29) namespace com sufixo (1, com o legítimo aceito no
mesmo caso); da 3ª passada isolada: (p30) `[::1].evil.example` e HTML aninhado no `srcdoc` (2), mais a guarda sem o
fecho do `]` e a guarda sem a varredura do `srcdoc` (2, cada uma deixa o seu ataque passar com rc 0), (u3) o servidor
sem a sobrescrita do `send_error` (1, o trecho de socket cru do (u) reprova), e o (u2) trocou «sem `connect-src`» por
`default-src *`; do pre-pr desta cura: (p31) srcdoc em dois níveis e em 12 níveis (2), mais a guarda sem o `re.I`, só
com aspas duplas, sem o unescape de dentro e sem o teto (4), e (u4) o método só do `self.command` (1); da 4ª passada isolada: (u5) o método partido só no
espaço (1). Total contado da bancada: 94 mutantes em 48 casos do 3D; (p), (p5) e (u) são controles sem mutante e
(r8) mede um limite declarado (84 casos na família; 0 skip nesta máquina, com curl, `/proc/net/tcp` e
Chromium headless: sem navegador o (r2) vira skip declarado).

## Limites declarados

Da sessão de execução, para o refutador conferir: o estado «late» (servidor calado por mais de 1 min) no canvas, a
restauração do contexto WebGL e a nova tentativa da carga da cena foram lidos no código, não medidos no navegador; o
fallback no navegador vira skip em máquina sem Chromium; o 3D não foi visto em GPU real nem em navegador que não seja
Chromium.

Da cura do refutador e da 2ª passada isolada: a guarda pega o descuido textual; a barreira contra serviço externo é
o CSP do scene_server, que a bancada confere (casos u e u2). Ficam como limite da guarda a URL montada por
concatenação ou template, o escape de JS ou CSS no esquema ou no separador (`htt\x70://`, `\2f` em CSS,
`https:\/\/` em JS), a URL sem aspas quebrada por tab ou linha e o `<meta http-equiv=refresh>`. O stripper não
tokeniza literal de regex nem `${}` aninhado; âncora dentro de string conta (o caso r8 mede: a âncora atrás de
`/"/` passa com rc 0). O (u2) prova mutantes de diretiva, não a omissão do cabeçalho numa rota só: hoje um `_send`
único manda o mesmo CSP a toda resposta, os erros da biblioteca inclusos, e o (u) confere cada rota e dez erros por
socket cru, mas nenhum mutante remove o cabeçalho de uma rota isolada. Dos mutantes do (u2), o `default-src *`, o
`connect-src *` e a diretiva repetida medem a barreira; o antigo «sem `connect-src`» não media (o `default-src 'self'`
cobre) e saiu. Os erros por socket cru na bancada são dez (linha malformada, HTTP/3.0, HTTP/x, HTTP/0.9, URL de 70
mil, 150 cabeçalhos, e HEAD com HTTP/3.0 em três formas e com 150 cabeçalhos); o cabeçalho de 70 mil caracteres foi medido à mão (431 com CSP) e não está na bancada.
O achado de dentro de um srcdoc pode sair repetido no nível de fora (o texto de dentro segue no de fora): é
barulho, não omissão, e ficou assim. O desenho do servidor conta com o `protocol_version` em HTTP/1.0 (uma requisição
por conexão); subir para 1.1 pede rever o corpo não lido do 403 e do 405. O caminho de exceção dentro do `do_GET` foi
lido (o socketserver fecha sem resposta), não medido. O `srcdoc` montado por concatenação ou atribuído por JS cai no limite geral da concatenação; o literal entre aspas
segue lido como valor. A queda por shader (`/?3d=shader`) foi lida no código e na guarda estática, não provocada num
navegador. O `3d-own-state` não vê pose derivada de `a.class` (hoje o código está correto; fica como limite, sem cura).

Da 4ª passada isolada: o HEAD de uma 414 leva corpo, porque a biblioteca zera a linha de requisição antes do erro
(`requestline` e `command` ficam vazios; ler o método do `raw_requestline` ficou de fora). A 505 e a 431 do HEAD saem sem corpo, e a bancada confere as duas.

Da passada de delta: linha sem palavras (vazia ou só brancos) fecha a conexão sem resposta, então sem CSP, porque a biblioteca retorna sem `send_error`; os HEAD 400 da primeira linha (versão inválida, quatro palavras, HTTP/0.9) saem sem corpo pelo mesmo código da 505, mas nenhum caso da bancada os prende; o comentário do `_send` cita só a 505, e os 400 da primeira linha também saem antes do `self.command`.
