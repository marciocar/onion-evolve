# Changelog

[English](CHANGELOG.md) | **Português (Brasil)**

As mudanças relevantes do KG-SSOT ficam aqui, no formato do [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/),
com as releases marcadas como `kg-ssot-vX.Y.Z`. A versão do contrato (`v4.N`) é a do contrato do `.kg.yaml` e do
`.kg.json` que a release leva; ela só muda quando o contrato muda. Cada seção é também o corpo da release no GitHub.
Esta é a tradução; a fonte é o [CHANGELOG.md](CHANGELOG.md) em inglês. As releases anteriores à 4.16.0 estão no
[ADOPTING.pt-BR.md](ADOPTING.pt-BR.md).

## [Unreleased]

## [4.83.0] - 2026-12-28

Sem mudança de contrato (segue v4.37), e a suíte de conformidade dá os mesmos 1100 vereditos. Uma ferramenta nova acha a linha nos textos
privados que os seus nós citam, e três ferramentas passam a dizer o que não conseguiram ler ou não acharam. Esta release declara
`class: feature` com o escopo `kg_texts build search verify`, `kg_ask unreadable` e `kg_ask --root, kg_gate and kg_validate
--corpus untracked graphs notice` (`contract_changed: false`, `verdicts_changed: true`). Esse `true` segue a regra de que toda mudança no
código do validador ou do gate o declara; ali só mudou o aviso no stderr. A identidade do contrato não muda, e o gate
não traz dívida de catraca a aceitar. **Como a 4.82.0, esta release é assinada com uma chave SSH e não tem atestação do
GitHub** (manual, capítulo 6). Também não tem pacote: o PyPI, o npm, o GHCR, o MCP Registry e o arquivo MCPB seguem na 4.80.0, e por isso o
hook do pre-commit não instala a partir desta tag; mantenha o `rev` dele em `kg-ssot-v4.80.0`.

### Adicionado

- `tools/kg_texts.py`: um índice por palavra dos textos privados que os nós citam pelo `provenance.sha256`, guardado fora
  do git, com `build`, `search` e `verify`. Ele junta plural e verbo do português, deixa de fora e avisa o texto que
  falta ou mudou, e recusa gravar dentro de um repositório git.
- O `kg_ask.py` nomeia o que não conseguiu ler (o grafo que não abre ou não parseia, a pasta sem permissão) no campo novo
  `unreadable`, só quando há algum, e numa linha do formato human. **Quando nenhum nó pôde ser lido por isso, o rc
  agora é `2`**, e não `1` (com `--index-vectors`, e não `0`). O cache não responde mais por um grafo que você não pode mais ler. A ordem, a confiança e os outros
  códigos de saída não mudam.
- O `kg_ask.py --root`, o `kg_gate.py` e o `kg_validate.py --corpus` avisam no stderr quando não leem
  nenhum grafo porque o git não rastreia nenhum naquela pasta, embora ela tenha arquivos de grafo. A saída, o veredito e o rc não
  mudam. O `kg_query.py --root` lê pela mesma regra e ainda não avisa. Um grafo rastreado em qualquer lugar da pasta cala o aviso,
  inclusive os que vêm dentro de uma release completa vendorizada.

## [4.82.0] - 2026-12-23

Sem mudança de contrato (segue v4.37) e sem mudança de veredito no validador ou no gate. Uma release já pode ser conferida por
assinatura SSH, e duas ferramentas passam a dizer o que
antes calavam: o `kg_vendor.py update`, que não conferiu a release, e o `kg_ask.py`, quais palavras da pergunta não achou. Esta
release declara `class: feature` com o escopo `kg_vendor update --verify-ssh-signature --signer --manifest --signature`,
`kg_release_verify`, `kg_ask unmatched_terms` e `kg_vendor update check attestation_status`
(`contract_changed: false`, `verdicts_changed: false`). A identidade do contrato não muda, e o gate não traz dívida de
catraca a aceitar.

### Adicionado

- **`kg_vendor.py update --verify-ssh-signature SIGNERS --signer NOME`**, uma segunda prova de origem ao lado da atestação do GitHub,
  para a release assinada sem o GitHub Actions: o mesmo manifesto da release, assinado com uma chave SSH. Ela prova quem
  aprovou exatamente esses arquivos, e não que o CI rodou. SIGNERS é um arquivo `allowed_signers` seu: o que estiver dentro do vendor,
  da fonte local ou do kit é recusado. O carimbo a registra em `signature`, com a impressão da chave. Passar de uma prova à
  outra é sempre explícito, e com esta opção uma tag mais antiga que o vendor é recusada. **Esta release é assinada assim
  e não tem atestação do GitHub**: os passos da primeira subida estão no manual, capítulo 6.
- **`tools/kg_release_verify.py`**, um arquivo só, sem dependência além de Python, git e `ssh-keygen`, confere uma release assinada
  antes de rodar qualquer coisa dela. Um repositório com o kit anterior à 4.82.0 o copia por um PR revisado.
- **O `kg_vendor.py update` diz quando não conferiu a atestação.** Trazer uma tag da 4.47.0 em diante sem
  `--verify-attestation` avisa no stderr, com o comando que confere; o código de saída não muda, e o
  `--no-verify-attestation` cala o aviso. O carimbo guarda o motivo no campo novo `attestation_status` (`not-checked` ou `waived`), e o `check` o mostra. Os kits anteriores leem o carimbo novo
  sem mudança. Um `--attestation-repo` malformado agora para o update (código de saída 2) mesmo quando nada seria conferido.
- O `kg_ask.py` lista em `unmatched_terms` as palavras da pergunta que nenhum nó tem no label, no id ou na narrative,
  e o formato human ganha uma linha com elas. Essa palavra baixa a confiança mesmo quando o nó devolvido é o certo; a confiança e o código de saída
  continuam como eram.

### Corrigido

- O `kg_conformance.py` agora passa com o pacote instalado dentro de um repositório git que não o rastreia, como o `.venv` de
  um projeto: 7 casos de `latest/` falhavam ali com um `integrity.dangling-external` falso.

## [4.81.0] - 2026-12-21

Sem mudança de contrato (segue v4.37) e sem mudança de veredito no validador ou no gate. O `tools/kg_ask.py`, até
aqui uma ferramenta do repositório, passa a viajar na release completa: uma resposta curta a uma pergunta sobre os
grafos, citando o nó. Esta release declara `class: feature` com o escopo `kg_ask --rare-terms --vectors
--local-rerank --index-vectors --fetch-cross-encoder` (`contract_changed: false`,
`verdicts_changed: false`). A identidade do contrato não muda, e o gate não traz dívida de catraca a aceitar. Nada do
que já viajava muda de comportamento. **As opções híbridas ainda não foram medidas contra o critério delas:** seguem desligadas por padrão (nas perguntas
de ajuste que ele respondeu, um processo novo por pergunta teve p95 de 6,03 s com o `--vectors` e de 9,09 s com o
`--vectors --local-rerank`, que ocupa de 1,3 a 1,5 GB de memória), e
a medição contra um critério registrado antes do teste cego, no repositório de trabalho, roda depois desta tag.

### Adicionado

- **`tools/kg_ask.py` na release completa.** Lê o corpus pelo `kg_query.py` (as mesmas regras do `--root`, mais o
  `--with PREFIXO=PASTA`), pontua por BM25F sobre o label, o id e a narrative, e responde com o label, o selo do
  maestro quando há, a data, o id e o grafo, ou se abstém com código de saída 1 abaixo de um piso de confiança; a
  resposta nunca é inventada. Um cache do índice por arquivo fica em `$XDG_CACHE_HOME/kg-ssot/ask/` (ou
  `$KG_ASK_CACHE_DIR`), e `--no-cache` o desliga. Códigos de saída: 0 respondeu, 1 sem resposta, 2 uso errado. Três
  opções de busca, todas desligadas por padrão:
  - `--rare-terms K` (`KG_ASK_RARE_TERMS`) pontua só os K termos de maior idf da pergunta;
  - `--vectors` (`KG_ASK_VECTORS=1`) funde a lista léxica por fusão recíproca de posições (RRF, k = 60) com os
    vizinhos do embedder do extra vector, com um cache de vetores por grafo e `--index-vectors` para embutir tudo
    antes;
  - `--local-rerank` (`KG_ASK_LOCAL_RERANK=1`) reordena as 20 primeiras com um cross-encoder local fixado
    (`cross-encoder/mmarco-mMiniLMv2-L12-H384-v1`, ONNX qint8, revisão e sha256 fixados no código).
  A saída padrão, o código de saída e o piso de confiança são os da ferramenta do repositório na 4.80.0; os campos
  novos do JSON são aditivos e só aparecem com as opções; sem o extra ou os modelos, o ask responde pelo BM25F, com
  uma linha no stderr. O cliente opcional `--rerank-socket`, de um serviço local de reordenação, também viaja, sem
  mudança.
- **`kg_ask.py --fetch-cross-encoder`** baixa os dois arquivos fixados do cross-encoder para `$KG_SSOT_MODEL_DIR`
  (padrão: `.cache/kg-ssot/models` na pasta pessoal), conferindo o sha256 de cada um antes de pô-lo no lugar; uma pergunta nunca
  baixa nada. O `kg_vector.py` não muda.

**O que ele não faz:** o `kg_ask.py` não está no perfil `gate`, no pacote PyPI nem no MCP Bundle; o servidor MCP não o
chama; a resposta e as mensagens próprias dele saem só em inglês (a mensagem do `kg_query.py` ou do `kg_vector.py` segue a
língua do ambiente, o `KG_SSOT_LANG` ou o locale). **O macOS não é testado.**

## [4.80.0] - 2026-12-18

Nenhuma mudança de contrato (segue v4.37) e nenhuma mudança de veredito do validador nem do gate. Uma ferramenta nova
viaja na release completa: o `tools/kg_index.py`, um índice SQLite derivado e só de leitura de um corpus de grafos,
com os dois formatos em `spec/index-snapshot.schema.json` e `spec/index-delta.schema.json`. Esta release declara
`class: feature` com o escopo `kg_index build export delta apply recipe` (`contract_changed: false`,
`verdicts_changed: false`). A identidade do contrato não muda, e o gate não traz dívida de catraca para aceitar. Nada
do que já viajava muda de comportamento: o `kg_query.py` e o servidor MCP não usam o índice. **O macOS não é
testado.** A ferramenta do repositório `tools/kg_ask.py` (fora da superfície da release) muda: o núcleo léxico passa
a ser o BM25F, com uma escala de confiança nova (ver Alterado abaixo; até 2026-12-18 esta entrada estava por engano
na 4.79.0, mas o código só chega nesta tag).

### Adicionado

- **O `tools/kg_index.py`: um índice SQLite derivado e só de leitura (`kg-ssot.index.snapshot/1`) de um corpus de
  grafos `.kg.yaml` e `.kg.json`.** O git segue como a fonte, e o índice se reconstrói a partir dele. Ele lê o corpus
  pelo `kg_query.py`, com as mesmas regras de arquivo do `--root` (os arquivos que o git rastreia, menos as exclusões
  padrão e as pastas do vendor). Cinco verbos. O `build` (`--root PASTA`, a árvore de trabalho, ou `--repo PASTA
  --commit REV`, os objetos de um commit) grava o retrato: os nós, as arestas internas e externas, os grafos, um índice
  de texto (FTS5) sobre label e narrative, e o meta. Dois builds do mesmo commit, com o mesmo Python e o mesmo SQLite,
  dão o mesmo sha256; não há carimbo de hora, e o `built_at` é a data do commit. O `export` imprime a exportação
  canônica, uma linha JSON por linha de tabela, cujo sha256 é o mesmo entre plataformas e versões do SQLite. O `delta`
  grava as operações de linha (`kg-ssot.index.delta/1`) que levam um retrato a outro, e o `apply` confere que o
  retrato é a origem do delta, aplica numa cópia, confere que a cópia chega ao destino prometido e só então troca o
  `--out`. O `recipe` responde as 17 receitas do `kg_query.py` (`spec/kg-query-recipes.json`) sobre o retrato, com a
  semântica do `kg_query`: o mesmo conjunto, os mesmos grupos, campos e total do `kg_query --format json`, inteiros e
  sem página (a ordem fora da fila da atenção pode diferir); a opção que o índice ainda não responde sai com rc 2 e
  manda rodar o `kg_query`. O build recusa, com rc 2 e as duas chaves na mensagem, dois ids que o índice gravaria como
  a mesma chave (um surrogate solto e o mesmo texto escrito com a barra). Ele pede um SQLite com FTS5 e as funções
  JSON, e diz quando faltam. rc: 0 feito, 2 entrada quebrada.
  **O que ele não faz:** o `kg_query.py` e o servidor MCP (`kg_mcp.py`) não o leem, e nenhuma outra ferramenta da
  release o constrói ou lê sozinha; ele nunca grava no corpus, só no `--out`; o sha256 de um delta prova que ele
  chega ao destino, não quem o escreveu. Ele viaja na release completa, fora do perfil `gate`, do pacote PyPI e do
  MCP Bundle. **O macOS não é testado:** o CI o roda só no Linux e no Windows.
  **Medido em 2026-12-18 contra um critério registrado antes do código (aprovado):** paridade das receitas com o
  `kg_query` em 58 de 58 casos não vazios, em três corpus; a mesma exportação canônica no Linux e no Windows (Python
  3.12 e 3.15); três deltas que chegam ao destino, e a recusa da origem errada; numa máquina Linux de 8 CPUs com nice
  19, um corpus de 302 grafos e 10.112 nós construído em 11,8 s, um delta com a prova em 7,0 s, um retrato de
  45.989.888 bytes e um p95 de 98,66 ms na receita mais lenta (`field-holders`), contra o limite de 100 ms.
  **Ressalva:** esse p95 tem pouca margem e foi medido com loadavg entre 2,6 e 5,3 em 8 CPUs; sob carga mais alta, a mesma
  receita passa de 100 ms.
- **O `tools/kg_ask.py` (ferramenta do repositório, fora da superfície da release) pode pedir a um serviço local de
  reordenação que reordene as respostas: `--rerank-socket CAMINHO`, ou a variável `KG_ASK_RERANK_SOCKET` (a opção
  vence a variável; não há caminho padrão).** O cliente manda a pergunta e os 100 primeiros candidatos do BM25F (id,
  grafo e o texto do nó, label + narrative cortado em 1500 caracteres) por um socket Unix local, uma linha de JSON
  UTF-8 em cada sentido (`"v": 1`, pedido de até 256 KiB, resposta de até 64 KiB), e usa a ordem que o serviço
  devolve. O teto é de 3 s de relógio, do connect ao último byte. **Qualquer falha cai no BM25F puro**, com o mesmo
  resultado e o mesmo rc, e uma linha no stderr (`kg_ask: rerank unavailable (<status>); answered with BM25F`): socket
  ausente, conexão recusada ou sem permissão, nenhuma resposta completa em 3 s, resposta malformada ou de versão
  errada, ids fora do resultado do BM25F, serviço ocupado ou com erro, ou plataforma sem socket Unix (o CPython no
  Windows). Com o socket ligado, o JSON ganha `retrieval` (`bm25f` ou `rerank`, o caminho que respondeu) e `rerank`
  (`{status, ms, server, dropped}`), e cada item ganha `rerank_score`; a `confidence`, o `score` e o rc seguem os do
  BM25F. **Sem a opção e sem a variável, a saída não muda nem num byte**, e o formato human não ganha campo (com o serviço, o nó mostrado segue a ordem reordenada). O rc segue o 1º do BM25F, então o 1º reordenado pode ficar abaixo do piso de confiança com rc 0.
  O ranking BM25F não muda. O formato do cache do ask passou a `kg-ask/5` (agora guarda o texto do nó), então a 1ª
  rodada depois da atualização relê todos os grafos.

### Alterado

- **Mudança de comportamento no `tools/kg_ask.py` (ferramenta do repositório, fora da superfície da release, consumida
  pelo repositório): o núcleo léxico agora é BM25F, e a escala da confiança mudou.** Cada termo da pergunta soma idf ·
  tf~ · (k1 + 1) / (k1 + tf~) (k1 1,2, b 0,75), com os pesos de campo label 3, id 2, narrative 1, um peso de tipo do nó
  (decision, evidence e rule 1; claim 0,95; question 0,85; os demais 0,9) e 0,7 para o nó superseded ou refuted, ou
  alcançado por uma aresta SUPERSEDES do mesmo arquivo. Sai a regra de que o nó precisa de pelo menos metade dos termos
  da pergunta: a pergunta longa e parafraseada agora acha o nó que antes perdia. Com a intenção de decisão («o que
  decidimos sobre X»), o escore do nó decision é multiplicado por 1,4 (um peso, não uma data). **A data não ordena mais
  nada; o grafo fala pela SUPERSEDES, que rebaixa o nó substituído (x0,7), mas não põe a decisão nova no topo: a posição
  da nova segue o escore léxico dela.** Só as `edges` de dentro de um arquivo são lidas; as `external_edges` (SUPERSEDES
  entre arquivos) não são (6 no corpus da curadoria, 2 delas com alvo vivo). Uma regra que punha na frente a decisão
  mais nova do assunto foi tentada e saiu: ela escolhia a decisão nova que só tocava o assunto. Sem ela, a decisão que é
  a resposta vem em 1º nos quatro casos que a revisão levantou neste repositório: «o que decidimos sobre a licença?»,
  «...sobre o espelho público?», «...sobre o servidor mcp?» e «...sobre o hook da release?». «O que decidimos sobre o
  rastreador próprio?» responde com a decisão antiga do rastreador; mesmo com a SUPERSEDES da nova, a antiga cai, mas a
  nova pode não vir em 1º (simulado: entre o 10º e o 14º, com uma evidência no topo). O número de versão vira dois
  termos, o exato (`4.65.0` -> `4x65x0`, que não colide com `4.6.50`) e o colado (`4650`, como o id escreve); `v4.36`
  também casa com `V436`. **A confiança sai do mesmo escore que ordena** (o escore sobre o máximo dele para a pergunta),
  então nunca sobe ao descer na lista; cada item de `alternatives` traz a sua `confidence`, exibida com 4 casas,
  arredondada para baixo. O piso padrão é 0,2606: foi escolhido nas mesmas 60 perguntas de desenvolvimento em que é
  medido, então é otimista; nelas, ele se abstém em 18 das 20 sem resposta e em 26 das 40 com resposta. Nessas 60, com o
  piso, o nó certo é o 1º em 10 de 40 e fica entre os 3 em 11 de 40 (com equivalentes), contra 4 e 4 antes. **Um corte
  calibrado na escala antiga (por exemplo, 0,65) precisa ser recalibrado.** O `score` de uma alternativa passa a ser o
  escore que ordena.

## [4.79.0] - 2026-12-17

Nenhuma mudança de contrato (segue v4.37) e nenhuma mudança de veredito do validador nem do gate. O servidor MCP de
referência (`tools/kg_mcp.py`) deixa de fora os mesmos caminhos que o `kg_query.py --root`, e o `--read-only` não
grava nada no armazém. Esta release declara `class: feature` com o escopo `kg_mcp --exclude --no-default-excludes`,
`kg_mcp --read-only`, `kg_store open_store read_only` e `packaging mcpb include_vendor_and_fixtures`
(`contract_changed: false`, `verdicts_changed: false`). A identidade do contrato não muda, e o gate não traz dívida
de catraca para aceitar. **Uma mudança de comportamento para quem usa o servidor MCP:** se você guarda grafos seus sob
`vendor/`, `fixtures/` ou `docs/materials/`, suba o servidor com `--no-default-excludes` (no MCP Bundle, ligue
**Include vendor and fixtures**).

### Alterado

- **Mudança de comportamento no servidor MCP de referência (`tools/kg_mcp.py`): ele passa a deixar de fora os mesmos
  caminhos que o `kg_query.py --root`.** O servidor recebe `--exclude GLOB` (repetível) e `--no-default-excludes`, com
  os mesmos padrões (`vendor/*`, `fixtures/*`, `*/fixtures/*`, `docs/materials/*` e toda pasta com o carimbo do
  vendor, `.kg-ssot-version`) e a mesma regra de casamento (`kg_query.file_kept`, fnmatch sobre o nome no armazém, com
  `*` atravessando `/`). O grafo excluído é invisível para `kg_list`, `kg_get`, `kg_query`, `kg_terms` e `kg_history`:
  `kg_get` e `kg_history` respondem "não encontrado", com a mensagem que diz que o caminho está excluído (a mesma,
  exista o grafo ou não). `kg_write` e `kg_delete` num caminho excluído são recusados com esse motivo: o servidor não
  grava onde não lê. O `kg_validate`, e o julgamento de cada gravação, seguem com o armazém inteiro como corpus, com os
  excluídos: o filtro tira ruído da leitura, não muda o que o contrato julga. No perfil "atrás de proxy", o filtro vale
  dentro de cada área, sobre o nome relativo a ela. Até a 4.78.0 o servidor listava tudo; no clone de um repositório
  que vendoriza o kit, o `kg_list` devolvia as fixtures de conformidade do vendor ao lado dos grafos reais. **Se você
  guarda grafos seus sob `vendor/`, `fixtures/` ou `docs/materials/`, suba o servidor com `--no-default-excludes`** (e,
  se precisar, com os seus `--exclude`). No MCP Bundle (Claude Desktop e outros clientes), a mesma chave é a nova
  opção do usuário **Include vendor and fixtures** (`include_vendor_and_fixtures`, desligada por padrão): o armazém que
  guardou grafos sob `fixtures/` ou `vendor/` pelo bundle a liga nas configurações da extensão. O `--max-graphs` segue
  contando todo grafo do armazém, os excluídos inclusive, porque limita o que o armazém guarda, não o que o servidor
  mostra.

### Corrigido

- **O `kg_mcp.py --read-only` não grava nada.** Com `--backend git` (fora do `--serve-ref`), abrir o armazém
  acrescentava a linha `.kg-store.lock` ao `.git/info/exclude` e criava o arquivo `.kg-store.lock` na raiz, mesmo com
  `--read-only`. O armazém passa a receber `read_only` (`kg_store.open_store(..., read_only=True)`, nos três backends):
  nada é criado, alterado ou apagado sob a raiz nem no `.git` dela, e `write`, `delete` e `write_many` são recusados.
  O `--init` com `--read-only` também não cria nada: fica sem efeito, com aviso no stderr. Por isso, o
  `--init --read-only` numa raiz que não existe deixa de subir (rc 2, a raiz não abre), a não ser com
  `--store-optional`, que sobe só com `kg_validate` e `kg_schema_help` e diz o motivo ao modelo. O MCP Bundle com a
  opção só de leitura deixa de criar a pasta do armazém.

## [4.78.0] - 2026-12-16

Nenhuma mudança de contrato (segue v4.37) e nenhuma mudança de veredito de comando. O `tools/kg_change.py` viaja: o
plano de mudança por id de nó, com `check`, `apply` e `revert` (manual, capítulo 8). Esta release declara
`class: feature` com o escopo `kg_change check apply revert` (`contract_changed: false`, `verdicts_changed: false`). A
identidade do contrato não muda, e o gate não traz dívida de catraca para aceitar. As outras ferramentas e a saída
delas não mudam.

### Adicionado

- O `tools/kg_change.py`, o plano de mudança por id de nó para arquivos `.kg.yaml`. Um plano JSON lista operações por
  id: `set` (um campo escalar no topo de um nó, com `after` para posicionar um campo novo e `value_file` para ler o
  valor de um arquivo), `append` (texto no fim de um campo de texto), `add-node`, `add-edge` (entre nós do mesmo
  grafo, com o `edge_type` lido do esquema MUST vigente) e `invalidate` (`superseded` ou `refuted`, com a aresta do
  contrato a partir do sucessor e o motivo em `x_invalidated`; nunca apaga). O `check` aplica o plano em memória e
  imprime o diff, o veredito MUST e o sha256 de antes e de depois, sem gravar. O `apply` grava todos os arquivos ou
  nenhum, só quando cada arquivo passa no MUST e, com `--expect`, nada mudou desde o check; grava um recibo antes da
  primeira troca, e cada troca é atômica. O `revert` devolve os arquivos aos bytes de antes, com o mesmo sha256, e
  recusa o arquivo que mudou depois do apply. A edição é cirúrgica: comentários, ordem e o formato do resto ficam byte
  a byte, e o leiaute que a ferramenta não sabe editar é recusado, nunca editado em silêncio. A saída humana segue a
  língua de saída, como nas outras ferramentas. Limites: só `.kg.yaml`, nada de `external_edges`, nada de remoção, e a
  forma do plano e a do recibo não fazem parte do contrato. Códigos de saída: `0` feito; `1` recusa (inclusive o
  plano ou recibo que não existe ou não se lê); `2` uso errado; `3` a gravação falhou no meio: uma troca falhou no
  `apply` (as feitas são desfeitas, e se o desfazer falha a mensagem manda rodar o `revert`), um arquivo não ficou com
  o sha256 esperado depois do `apply`, ou o `revert` não conseguiu devolver um arquivo ou o arquivo devolvido não tem o
  sha256 de antes. Ele está em `files`, não no perfil `gate` nem no pacote PyPI.

## [4.77.0] - 2026-12-15

Contrato v4.37, só SHOULD: nenhum grafo que passava reprova, e nenhum veredito MUST muda. O evento externo gravado num
nó ganha um perfil canônico, o `x_event`, com os nomes do núcleo do CloudEvents 1.0, julgado só quando presente. O
`strict-1` não muda. O contrato SHOULD muda, então o gate imprime o aviso `· identidade` uma vez; os códigos novos são
dívida herdada num nó intacto. O que o consumidor vê é novo: os avisos do `x_event`, só num nó que leva a chave. A
suíte vai de 1087 a 1100 casos. **Esta é uma release de segurança:** com o PyYAML até a 6.0.4, a
saída humana do `kg_validate.py` (também com `--spike`), a conferência de projeção do `kg_trace.py` e o `kg_migrate.py` constroem inteiros em
base 60, e um YAML hostil com números sexagesimais longos custa CPU quadrática (25,0 s contra 1,7 s num grafo de 480
KB); o PyYAML fixado sobe para a 6.0.5, que corrige a CVE-2026-142207. O que fazer, por canal: no pip, o `pip install -U kg-ssot` traz o PyYAML 6.0.5, porque o pacote passa a exigir
`PyYAML>=6.0.5` (se você fixa o PyYAML por conta própria, suba o pino para a 6.0.5); no vendor, reinstale o venv com
`--require-hashes -r vendor/kg-ssot/tools/requirements.txt`; na imagem, baixe a da 4.77.0 (a da 4.76.0 trazia a
6.0.4); a extensão do Claude Desktop e o hook do pre-commit (`kg-ssot-pre-commit`) instalam o `kg-ssot==4.77.0` e
recebem o mesmo piso; o pacote npm não usa o
PyYAML (o leitor dele é JavaScript, sobre o `ajv` e o `yaml`), então ali nada muda. Esta release declara `class: security`
(`contract_changed: true`, `verdicts_changed: true`), com essa CVE em `advisories`.

### Adicionado

- **Contrato v4.37: o evento externo, `x_event`.** Um perfil de nó, em qualquer nó, julgado só quando presente, com os
  nomes dos atributos de contexto do núcleo do CloudEvents 1.0. É a opção B da decisão do perfil de evento (selada em
  2026-10-30 como «A hoje, B no gatilho»), antecipada em 2026-12-14 sem esperar o gatilho.
  - **Obrigatórios:** `id`, `source`, `specversion` e `type`, em texto não vazio. O ausente alerta como
    `form.required.node.x_event.<atributo>`, e o vazio como `form.range.node.x_event.<atributo>`.
  - **Opcionais:** `time`, `subject`, `datacontenttype` e `dataschema`, em texto não vazio quando presentes (o
    `subject` vazio alerta como `form.range.node.x_event.subject`). O `time` é data e hora RFC 3339 entre aspas, como
    `"2026-10-30T12:00:00Z"`; fora disso alerta como `form.pattern.node.x_event.time`, e sem aspas alerta como
    `yaml.unquoted-date`, o código que já existia.
  - **`null` é ausente.** No formato JSON do CloudEvents, `null` quer dizer atributo não definido, então o atributo com
    `null` alerta como `form.type.node.x_event.<atributo>`: deixe-o de fora. Um `x_event` que não é mapa alerta como
    `form.type.node.x_event`.
  - **Aberto, e sem conferência de duplicata.** Atributo de extensão passa. Dois nós com o mesmo `source` e `id` e
    `x_jti` diferentes na `provenance` são o reenvio legítimo (cada entrega assinada tem o seu token), e nada alerta.
  - **Três cuidados de mapeamento, no manual.** O payload (`data`, `data_base64`) não entra no nó: fica um ponteiro
    (`provenance.locator` ou uma chave `x_`; o `dataschema` fica para o esquema) e um `sha256`, se precisar. O `source`
    nunca é caminho de máquina. O `time` é texto entre aspas.
  - **O que o seu gate vê.** O contrato SHOULD muda, então o gate imprime o aviso `· identidade` uma vez, e o
    `kg_gate.py --update` grava a identidade nova. Os códigos novos olham só o próprio nó, então entram no
    `INHERIT_SINCE` (v4.37): num nó intacto são dívida herdada, não piora. Medido em 2026-12-14, nenhum grafo rastreado
    deste repositório fora da suíte, nem do core no head daquele dia, usa `x_event` como chave, então ninguém ganha
    dívida nova hoje. O leitor JavaScript dá os mesmos avisos sem mudança, porque o perfil é só schema. A suíte ganha 13
    casos em `latest/form/event/`, as seis fixtures pré-registradas para a decisão, um evento completo e as seis abaixo:
    vai de 1087 a 1100 casos.
  - **Mais seis fixtures cobrem o perfil na suíte (SAC-1271).** O `time` sem deslocamento, o `time` com espaço no
    lugar do `T`, o `x_event` que não é mapa, e o `source`, o `datacontenttype` e o `dataschema` vazios, cada uma com
    o código que o leitor de referência emite. Antes delas, só os testes de unidade pegavam um leitor sem essas
    conferências, e um leitor de terceiro passava a suíte inteira sem elas.

### Mudado

- As dependências fixadas do leitor de referência sobem para o PyYAML 6.0.5 (`tools/requirements.txt`, instalado com
  `--require-hashes`), que corrige as regressões das chaves de merge da 6.0.4 e limita a leitura de inteiros em base
  60 (CVE-2026-142207), e o pacote do PyPI passa a exigir `PyYAML>=6.0.5` (exigia `>=6.0.2`), então o `pip install -U
  kg-ssot` traz a correção. Com a 6.0.4, três caminhos construíam inteiros em base 60 a partir de YAML não confiável: a
  saída humana do `kg_validate.py` na linha de comando (também com `--spike`), a conferência de projeção do `kg_trace.py` (o frontmatter de
  uma página) e o `kg_migrate.py` (o arquivo de perfil), com CPU quadrática em números sexagesimais longos (medido:
  25,0 s contra 1,7 s de um controle do mesmo tamanho, num grafo de 480 KB). O gate, a saída `--format json` e o
  servidor MCP leem pelo perfil núcleo do YAML 1.2 e não estavam expostos. A imagem OCI da 4.76.0 trazia a 6.0.4. A
  suíte de conformidade dá o mesmo resultado que com a 6.0.4.

## [4.76.0] - 2026-12-14

Nenhuma mudança de contrato (segue v4.36) e nenhuma mudança de veredito de comando. O primeiro token do `change.scope`
do `spec/release.json` também aceita `release`, para uma mudança no metadado da própria release, e esta release declara
`class: feature` com o escopo `release change.scope` (`contract_changed: false`, `verdicts_changed: false`). A
identidade do contrato não muda, e o gate não traz dívida de catraca para aceitar. As ferramentas e a saída delas não
mudam. Por trás da release, e sem viajar com ela, cada release passa a ser medida nos consumidores antes do corte: a
candidata roda as famílias afetadas da bancada de testes do core e o gate dele, contra o vendor em uso, e o hook da
release recusa a tag sem um recibo limpo dessa rodada. A definição de `feature` no ADOPTING e no capítulo 6 do manual
passa a dizer «um campo ou valor novo»: um valor novo num vocabulário que o consumidor lê, como aqui, é feature.

### Adicionado

- O `change.scope` do `spec/release.json` aceita `release` como primeiro token, para uma mudança no metadado da própria
  release (como o `spec/release.json`), ao lado de `contract`, `conformance`, `docs`, `packaging` e `skill`. A 4.75.0
  teve de escrever `docs spec/release.json change` por falta dela. Um consumidor que confere o primeiro token contra
  uma lista fechada deve acrescentar `release`.

## [4.75.0] - 2026-12-13

Nenhuma mudança de contrato (segue v4.36) e nenhuma mudança de veredito de comando: o `spec/release.json` ganha um
objeto `change` que declara a classe da release para a ferramenta que automatiza a atualização, e esta release é a
primeira a levá-lo (`class: feature`, `contract_changed: false`, `verdicts_changed: false`): uma `feature` é comportamento novo numa
ferramenta que viaja, ou um campo novo que o consumidor lê numa superfície que viaja, como este. A identidade do contrato
não muda, e o gate não traz dívida de catraca para aceitar. O que o consumidor vê é novo: o objeto `change` no
`spec/release.json` e a seção dele no ADOPTING e no capítulo 6 do manual; as ferramentas, a saída delas e os outros
arquivos não mudam.

### Adicionado

- **O `spec/release.json` declara a classe da mudança (SAC-1184).** Um objeto `change` no topo diz que tipo de release
  ela é, para a ferramenta que automatiza a atualização: `class` (`security`, `breaking`, `contract`, `feature`,
  `fix` ou `cosmetic`, uma por release, a mais alta que se aplica), `contract_changed`, `verdicts_changed`, `scope` (a
  ferramenta e a flag ou a visão, como `kg_audit --view profile xlsx`) e `advisories` (o id GHSA ou OSV, ou a URL, do
  que uma release `security` corrige). O CI da release confere a declaração contra a tag anterior: a classe casa com o
  salto de versão, o `contract_changed` casa com o contrato (a versão e o nome e o conteúdo dos schemas), o
  `verdicts_changed: false` e o `cosmetic` casam com o diff (nos vereditos, os schemas do contrato, o mapa dos perfis
  estritos, o validador e o gate com os imports e, do lado conservador, a suíte e o schema do perfil estrito; sem o
  `kg_i18n.py`, a tabela das identidades, o `spec/release.json`, o `spec/examples/` e os schemas de saída), e o arquivo
  de `tools/` ou de `spec/` que o adotante deixa de receber (apagado, renomeado, fora do `files` ou de um perfil, ou
  movido para o `mirror_only`) pede `breaking`; a suíte (`spec/conformance/`), que é para quem escreve leitores, só
  conta no diff. Uma release `cosmetic` também só muda o `spec/release.json` em `version`, `tag` e `change`, e entrega o
  mesmo conjunto de arquivos em `tools/` e `spec/`, nos `files` e em cada perfil. Release sem o campo (toda tag anterior a esta) tem classe não declarada. O sentido de cada chave está no
  [ADOPTING.pt-BR.md](ADOPTING.pt-BR.md#ler-a-classe-da-mudança-desde-a-4750).

## [4.74.0] - 2026-12-13

Nenhuma mudança de contrato (segue v4.36) e nenhuma mudança de veredito de comando: no `xlsx`, o `kg_audit --view
profile` grava o texto decimal do contrato como célula numérica, e a tabela de preço soma. A identidade do contrato não
muda, e o gate não traz dívida de catraca para aceitar. O que o consumidor vê é novo: as células numéricas da saída
`xlsx` da visão profile; o `csv`, o `json` e as outras visões e comandos não mudam.

### Mudado

- **`kg_audit --view profile`: o texto decimal vira célula numérica no `xlsx` (SAC-1138).** Antes, todo valor saía
  como célula de texto, e um preço como `"340.00"` não somava. Agora o valor que é texto e casa com o decimal do
  contrato (`^-?[0-9]+(\.[0-9]+)?$`, o padrão do `x_price_item` no v4.35) é gravado como número, com as casas do texto
  no formato (`0.00` para `"340.00"`, `0.000` para `"0.105"`). O número YAML, o texto que não é decimal (`"1,5"`,
  `"1e3"`), o texto com zero à esquerda na parte inteira (`"007"`, `"00123"`, um código ou um CEP que perderia os zeros) e o decimal com mais de 15 dígitos significativos ou mais de 30 casas (o teto do Excel) seguem texto, para
  não perder precisão calado. O `csv` e o `json` não mudam, e os mesmos grafos seguem dando os mesmos bytes.

## [4.73.0] - 2026-12-12

Contratos v4.35 e v4.36, só SHOULD: nenhum grafo que passava reprova, e nenhum veredito MUST muda. O item de tabela
de preço ganha um perfil canônico, o `x_price_item`, só com o núcleo que uma decisão selada em 2026-12-11 assentou, e
o perfil de verificação pede de quem é a verdade externa sempre que houver uma. O `strict-1` não muda. O contrato
SHOULD muda, então o gate imprime o aviso `· identidade` uma vez; os códigos novos são dívida herdada num nó intacto.
O que o consumidor vê é novo: os avisos do `x_price_item`, o `form.required.node.x_verification.external_relation` e a
correção da dívida herdada do gate para um código que se repete no nó. A suíte vai de 1068 a 1087 casos.

### Adicionado

- **Contrato v4.35: o item de tabela de preço, `x_price_item`.** Um perfil de nó aberto, em qualquer nó: não fecha as
  chaves e não exige campo, e o perfil que não é mapa não é julgado.
  - **O preço é texto decimal.** `price`, `unit_amount` e `flat_amount`, no perfil e em cada item de `tiers`, vão como
    texto decimal entre aspas (`"0.10"`, `"-1.75"`, `"300"`), na unidade maior da moeda. O número sem aspas alerta
    como `form.type.node.x_price_item.<campo>`: o YAML lê `0.1` como ponto flutuante binário, e `0.1 + 0.2` dá
    `0.30000000000000004`. O texto que não é decimal (vírgula, expoente, símbolo de moeda) alerta como
    `form.pattern.node.x_price_item.<campo>`. Em `tiers`, o campo é `tiers.unit_amount` ou `tiers.flat_amount`.
  - **O item não é arredondado, e o arredondamento é do faturamento.** O preço não tem teto de casas. O modo, a etapa
    e o incremento do arredondamento são regra da fatura, fora do item, e o contrato não prescreve modo.
  - **A moeda é a ISO 4217 em maiúsculas.** `price_currency` tem três letras A-Z; fora disso, alerta como
    `form.pattern.node.x_price_item.price_currency` (minúsculas, como `brl`) ou
    `form.type.node.x_price_item.price_currency` (um número, como 986).
  - **Texto livre, e a fonte no `provenance`.** A categoria e as outras chaves são livres; a fonte com a página vai no
    `provenance` do nó, sem campo novo. Pacote, mínimo ou máximo com período, `unit_code` e a precedência entre
    vigências ficam fora do perfil até uma fonte os assentar.
  - **O que o seu gate vê.** O contrato SHOULD muda, então o gate imprime o aviso `· identidade` uma vez, e o
    `kg_gate.py --update` grava a identidade nova. Os códigos novos olham só o próprio nó, então entram no
    `INHERIT_SINCE` (v4.35): num nó intacto são dívida herdada, não piora. O gate agora conta cada ocorrência de um
    código no nó ao decidir a herança, então o nó cujas três faixas levam número sem aspas é herdado inteiro. Medido em
    2026-12-11, nenhum grafo rastreado deste repositório fora da suíte e das fixtures de teste, nem do core no head
    daquele dia, usa `x_price_item` como chave, então ninguém ganha dívida nova hoje. A suíte ganha 15 casos em
    `latest/form/price-item/`, seis deles das três linhas sintéticas que o hub do pedido mandou: vai de 1068 a 1083
    casos.
- **Contrato v4.36: a verdade externa pede a relação.** Um `x_verification` com `external_truth` em texto não vazio e
  sem `external_relation` alerta como `form.required.node.x_verification.external_relation`, em qualquer verdict.
  Sem essa chave, o `integrity.verification-diverged-without-third-party` (v4.34) não pode disparar, e a refutação
  contra uma fonte da própria organização passava calada, que é o caso que esse aviso existe para pegar. A sugestão
  veio do primeiro adotante do perfil, e uma decisão selada em 2026-12-11 a fez só aviso. O `external_truth` vazio,
  só com espaço ou fora de texto não pede a relação.
  - **O que o seu gate vê.** O contrato SHOULD muda de novo, então o aviso `· identidade` e o `kg_gate.py --update`
    cobrem as duas versões de uma vez. O código olha só o próprio nó, então entra no `INHERIT_SINCE` (v4.36): num nó
    intacto é dívida herdada, não piora; o nó tocado é cobrado, e declarar o `external_relation` paga. Medido em
    2026-12-11, nenhum nó de grafo rastreado deste repositório fora da suíte, nem do core no head daquele dia, traz
    `x_verification.external_truth`, então ninguém ganha dívida nova hoje. A suíte ganha 4 casos em
    `latest/form/verification/`, e cinco casos antigos passam a declarar a relação ou a listar o aviso novo, sem
    mudar veredito: vai de 1083 a 1087 casos.

### Corrigido

- **CORREÇÃO: a dívida herdada do gate conta cada ocorrência de um código no nó.** Antes, o nó contava uma vez e era
  comparado com as ocorrências do grafo inteiro, então um código herdável que se repete num nó saía como falso
  `PIOROU` 0 → 1 num nó intacto. Isso já acontecia desde o v4.32 com o `form.type.node.x_decision.rejected.item`, um
  por item de `rejected` que não é texto, e aconteceria com as faixas do `x_price_item`. Agora esse nó é dívida
  trazida pelo contrato, e o nó tocado segue cobrado.

## [4.72.0] - 2026-12-11

Nenhuma mudança de contrato (segue v4.34) e nenhuma mudança de veredito de comando existente: o `kg_audit` ganha uma
visão que dispõe qualquer perfil `x_` numa planilha derivada do grafo. A identidade do contrato não muda, e o gate não
traz dívida de catraca para aceitar. O que o consumidor vê é novo: o `kg_audit --view profile --profile <chave>`, com
schema JSON próprio (`spec/audit-profile.schema.json`); as outras visões e comandos não mudam.

### Adicionado

- **`kg_audit --view profile`: qualquer perfil `x_` como planilha derivada do grafo.** O `--profile <chave>` dá uma
  linha por nó que tem o perfil em mapa: as colunas fixas Grafo, Nó, Rótulo, Status e Tipo, e depois uma coluna por
  chave do perfil (o mapa aninhado achatado por ponto, como `vigencia.de`, e a lista como texto). O XLSX tem uma aba
  por grafo de origem (o nome saneado, cortado em 31 caracteres e desempatado) e a aba comparativa, ordenada pelo
  `--group-by <campo>` ou chamada `Todos` sem ele (`All` na saída em inglês); csv (com a fórmula neutralizada), json
  (schema próprio, `kg-ssot.audit-profile/1`, em `spec/audit-profile.schema.json`) e human também valem. A falha é
  fechada no MUST de todo grafo que cita a chave do perfil (rc 2), duas chaves que caem na mesma coluna dão rc 2, e `--questionnaire`, `--column`, `--as-of`, `--fail-on-gap`, o
  `--profile` sem a visão e um `--group-by` que não é coluna dão rc 2. A saída é determinística. O caso de uso é a
  tabela de preço: cada item cobrado é um nó com um perfil `x_`, e a planilha nunca diverge do grafo. O nome do perfil é
  escolha do adotante até o contrato ter um canônico.

## [4.71.0] - 2026-12-11

Contrato v4.34, só SHOULD: nenhum grafo que passava reprova, e nenhum veredito MUST muda. O perfil de verificação
(`x_verification`, v4.33) passa a dizer de quem é a verdade externa e por que uma conferência ficou unverifiable, por
uma decisão selada em 2026-12-11 que se apoia nas normas internacionais de auditoria de evidência de auditoria e de
confirmação externa (ISA 500 e ISA 505). O `strict-1` não muda. O contrato SHOULD muda, então o gate imprime uma vez o
aviso `· identity`; os códigos novos são dívida herdada num nó intacto. Duas coisas que um consumidor vê: um código
SHOULD troca por outro (sai o `form.exclusive.node.x_verification`, entra o
`form.required.node.x_verification.unresolved_reason`) ao lado de um aviso novo do leitor, e o `kg_gate.py --staged`
não quebra mais num grafo excluído que não pode ser lido.

- **Contrato v4.34: `external_relation` e `unresolved_reason`.** Duas chaves opcionais no `x_verification`. O
  `external_relation` diz de quem é a verdade externa: `third_party` (um terceiro fora da organização, como a fatura do
  fornecedor ou o extrato do banco), `organization` (interna à organização: o relatório do sistema de origem da
  própria empresa é independente do caminho da consulta, mas não é externo) ou `self` (o autor da entrega); fora do
  enum alerta como `form.enum.node.x_verification.external_relation`. O `unresolved_reason` é texto não vazio, como no
  v4.23: por que a conferência ficou `unverifiable`, como a diferença de corte, timing ou escopo ainda não
  reconciliada, a fonte inacessível ou que não conhece o assunto, ou o canal duvidoso; fora da forma alerta como
  `form.type.node.x_verification.unresolved_reason` ou `form.pattern.node.x_verification.unresolved_reason`.
- **Sai o `form.exclusive.node.x_verification`, entra o `form.required.node.x_verification.unresolved_reason`.** Ter a
  verdade externa à mão não decide o verdict, e a diferença tem de ser investigada antes de refutar. Então
  `external_truth` com o verdict `unverifiable` não alerta mais por si: alerta só quando falta o `unresolved_reason`.
- **A regra de refutação, no manual (capítulo 3).** A verdade externa refuta sozinha (`diverged` e `REFUTES`) só
  quando três condições valem juntas: a fonte é `third_party` e conhece o assunto; nenhum caminho próprio a contradiz;
  e a diferença foi investigada e não se explica por corte, timing ou escopo, como a `divergence` registra. Quando a
  refutação se apoia só na verdade externa e essas condições não valem, a fonte `organization`, ou o terceiro que
  conhece pouco o assunto, só baixa a confiança; a diferença ainda não reconciliada, a fonte inacessível ou o canal
  duvidoso deixam o verdict `unverifiable`, com `unresolved_reason`. A refutação que se apoia em outra coisa, como a
  conferência pelo caminho independente, segue podendo dar `diverged`, e a `divergence` diz em que ela se apoia.
- **Um aviso do leitor, nos dois leitores:** `integrity.verification-diverged-without-third-party`, numa `evidence`
  viva (nem `superseded` nem `refuted`) cujo verdict é `diverged`, com `external_truth` não vazio e
  `external_relation` `self` ou `organization`: essa fonte não refuta sozinha. Se a refutação se apoia em outra coisa,
  como o caminho independente, a `divergence` o diz e o verdict fica; se ela se apoia só nessa fonte, baixe a confiança
  ou investigue a diferença antes de refutar. Ele olha só o nó, não as arestas dele. Sem `external_truth` válido, o
  `external_relation` não é comparado, e sem `external_relation`, nada alerta.
- **O que o seu gate vê.** O contrato SHOULD muda, então o gate imprime uma vez o aviso `· identity`, e o
  `kg_gate.py --update` grava a identidade nova. Os códigos novos olham só o próprio nó, que o hash do nó cobre, então
  entram na `INHERIT_SINCE` (v4.34); o código que saiu deixa a lista. Uma linha de base que guarda a dívida por código
  vê, no mesmo nó, o `form.exclusive.node.x_verification` sumir e o
  `form.required.node.x_verification.unresolved_reason` aparecer, numa verificação com `external_truth`, o verdict
  `unverifiable` e sem `unresolved_reason`. No nó intacto é dívida herdada, não piora. Se uma linha de base ainda
  acusar piora, acrescente o `unresolved_reason` ou registre com o motivo, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression
  "contract v4.34: the unresolved reason replaces the exclusive warning, debt that already existed"`. Medido em
  2026-12-11: nenhum grafo rastreado deste repositório fora da suíte e das fixtures de teste, nem do primeiro adotante
  no head atual, tem `external_truth` com o verdict `unverifiable` ou usa `external_relation`, então ninguém ganha
  dívida nova hoje. A suíte ganha 17 casos e perde 1 (o caso `warn-verification-unverifiable-with-external-truth` virou
  `warn-verification-unverifiable-external-truth-without-reason`): vai de 1052 a 1068 casos.

- **Correção: o `kg_gate --staged` não quebra mais num grafo excluído que não é UTF-8.** Ele decodificava todo grafo do
  índice do git antes de aplicar as exclusões, e uma fixture em `*/fixtures/*` que não é UTF-8 dava `GATE BROKEN` (rc 2)
  em todo commit com grafo staged. Agora o grafo excluído ou de vendor que não se lê não é julgado, como no modo
  completo, e segue contando como mudado: o grafo julgado que o cita por `external_edges` e perde a ponta reprova com
  `integrity.dangling-external`, como no modo completo. O grafo julgado que não se lê segue dando rc 2.

## [4.70.0] - 2026-12-11

Sem mudança de contrato (ele segue v4.33) e sem mudança de veredito em nenhum comando que já existia: o gate ganha um
modo para o pre-commit, e a saída humana do `kg_query --fields` mostra os campos pedidos. A identidade do contrato não
muda, e o gate não traz dívida de catraca para aceitar. Duas coisas que um consumidor vê: o `kg_gate.py --staged` é
novo (lê o índice do git, julga os grafos que citam um staged e vem com um `.pre-commit-hooks.yaml` que o espelho
leva), e a saída humana do `kg_query` ganha uma linha recuada por campo quando o `--fields` é dado.

### Adicionado

- **`kg_gate --staged`, o modo do pre-commit.** Ele julga o que o commit leva, lido do índice do git e nunca do disco:
  o MUST de cada grafo staged contra o corpus do índice, a ponta externa quebrada (`integrity.dangling-external`) em
  todo grafo que cita um staged por `external_edges` (um dependente reverso), e a dívida dos nós tocados desde o `HEAD`
  (com o `--profile`, quando dado). Validar só os arquivos alterados perdia a aresta que chega: renomear ou apagar um nó
  quebrava os grafos que apontam para ele com toda conferência verde. O dependente reverso paga só esse código, nunca a
  dívida antiga dele. Sem nenhum grafo staged, ele para antes de ler o corpus; uma opção que ele ainda não aplica sai rc 2.
  Medido num corpus de 1365 grafos com 5 staged: cerca de 6 s.
- **`.pre-commit-hooks.yaml`** (hook `kg-gate-staged`, `pass_filenames: false`, `always_run: true`) e o calço
  instalável `pyproject.toml` de que ele precisa, que fixa o pacote `kg-ssot` da release; o `kg_hygiene.py` confere o pin
  contra o `spec/release.json`. Os dois vão só ao espelho (o framework pre-commit lê o hook de lá), não ao kit vendorizado, e as dependências do hook instalam sem pin por hash.

### Corrigido

- **`kg_query --fields` na saída humana.** Até a 4.69.0 os campos pedidos só saíam no `--format json` (em `extra`) e no
  `--format brief`; a saída humana imprimia o nó e as arestas e os deixava de fora, e as receitas `parked-triggers` e
  `dissect-triggers` escondiam o gatilho que existem para mostrar. Agora cada campo casado sai numa linha recuada abaixo
  do nó, antes das arestas (`    chave: valor`), com a chave e o valor numa linha e o valor cortado em 160
  caracteres com reticências. **Mudança visível:** a
  saída humana ganha essas linhas só quando o `--fields` é dado; a linha do nó, o JSON e a forma curta não mudam.

## [4.69.0] - 2026-12-09

Sem mudança de contrato (segue v4.33) e sem mudança de veredito: o leitor ensina em execução, e o migrador ganha um verbo
para as datas. A identidade do contrato não muda, e o gate não traz dívida a aceitar na catraca. Dois comportamentos que
quem consome vê mudam: o `kg_validate.py --json OUT` agora recusa (rc 2, nada gravado) o destino que termina em
`.kg.yaml` ou `.kg.json` ou que é um dos arquivos lidos, e a pasta que não existe dá rc 2 no lugar de um traceback com
rc 1; e o `message` do `integrity.dangling-from`, `-to`, `-trigger` e `-on` muda de texto no veredito do
`--format json` (o `code` e o rc não mudam).

- **`kg_validate.py --explain CÓDIGO [--format json]`.** Explica um código sem ler arquivo: a severidade, a mensagem, o
  conserto, o exemplo de `spec/examples/` e a seção do capítulo de Problemas comuns. A severidade vem da camada que
  emite o código, a mesma divisão da saída; o código cuja forma reprova num caso e avisa noutro diz `MUST or SHOULD`, e o
  que só o `kg_trace.py` ou o `kg_criterion.py` emitem diz `CHECK` e nomeia a ferramenta. O exemplo vem de um mapa
  explícito (`EXPLAIN_EXAMPLES`); o código sem exemplo próprio aponta `spec/examples/minimal.kg.yaml`. O
  `--format json` dá o objeto `kg-ssot.explain/1`. O código desconhecido, ou o `--explain` misturado com arquivos, com
  outro modo ou com uma opção do veredito (`--schema`, `--should-schema`, `--limit`, `--stdin-format`), é rc 2; o
  valor padrão da opção escrito explicitamente (`--limit 50`) passa, porque é a mesma chamada. O
  `integrity.dangling-from`, `-to`, `-trigger` e `-on` ganham mensagem própria, e o `message` dessas ocorrências muda de
  texto também no veredito do `--format json`; o código e o rc não mudam. O capítulo de Problemas comuns ganha a seção dos códigos das conferências de corpus.
- **MCP: `kg_schema_help` por `node_type`.** O argumento opcional (um enum dos 11 tipos com exemplo em
  `spec/examples/`, anunciado no `inputSchema`) devolve `{node_type, example, required, required_when, hints}` daquele
  tipo: o texto do exemplo, os campos que o nó dele exige no MUST (e o `provenance` condicional, com o próprio `if` do
  schema) e os consertos que valem para ele. Sem o argumento, a resposta é byte a byte a de antes. O tipo fora do enum
  é erro da ferramenta.
- **`kg_migrate.py dates plan|apply`.** Põe aspas em cada data ISO sem aspas (`AAAA-MM-DD`, com ou sem hora) num lugar
  de data do contrato, pelo texto: só o valor muda. O lugar de data é casado pelo caminho nos schemas MUST e SHOULD,
  nunca só pelo nome, então `baseline` ou `from` dentro do seu próprio campo `x_` não é tocado; `AAAA` e `AAAA-MM` só
  ganham aspas onde o schema aceita data parcial (`valid_from`). A data em estilo de fluxo, com âncora ou alias, o
  escalar de bloco, o valor de lugar de data que não é data e a data sem aspas fora de um lugar de data vão ao revisor. O `apply` roda as conferências do `methods`, conta os avisos que caem e os arquivos com
  `yaml.unquoted-date` antes e depois, e uma segunda rodada não grava nada. Numa cópia dos 7 grafos do corpus deste
  produto com o aviso: 320 datas com aspas, 4 para o revisor, o aviso caiu de 7 arquivos para 2.
- **Receita `dissect-triggers`.** O `spec/kg-query-recipes.json` ganha a `dissect-triggers` (`--has x_dissect_trigger
  --fields x_dissect_trigger`), o campo de gatilho de um nó dissecado, que a `parked-triggers` (só o `x_park_trigger`)
  nunca achava. Ficam duas receitas porque o `--has` repetido é E. Agora são 19 receitas.
- **Limites.** O `--explain` responde «código desconhecido» para `semantic.*` e `ratchet.*` de propósito: eles são do
  gate e da catraca, não do leitor. O `kg_schema_help` por tipo traz só o `required` do MUST; o SHOULD de um tipo está
  no schema inteiro. O caminho do manual que o `--explain` dá é sempre o do inglês, e o manual não está no pacote do
  PyPI. O caminho do exemplo que ele dá está na release e no pacote do PyPI, mas não no perfil `gate` do vendor, que
  não traz o `spec/examples/`. O `kg-migrate` não é entry point do pacote: rode o `tools/kg_migrate.py` da release ou do vendor.
- **Corrigido: o `kg_validate.py --json` não sobrescreve mais um grafo.** O `--json OUT` recebe o arquivo a gravar,
  então `kg_validate.py --json time.kg.yaml` trocava o grafo pelo relatório do spike, sem aviso. O destino que termina
  em `.kg.yaml` ou `.kg.json`, ou que é um dos arquivos lidos (o mesmo caminho resolvido, ou um hardlink), agora é
  entrada quebrada (rc 2), e nada é gravado. A pasta que não existe também dá rc 2 com mensagem, no lugar de um
  traceback com rc 1.

## [4.68.0] - 2026-12-09

Sem mudança de contrato (segue v4.33) e sem mudança de veredito. O `kg_query` ganha receitas com nome para as perguntas
que as sessões fazem aos grafos, fica honesto no rc do `--edge-type` e fecha três lacunas da mesma coleta. A identidade
do contrato não muda, e o gate não traz dívida a aceitar na catraca. Códigos de saída do `kg_query` mudam: o
`--edge-type` desconhecido e o `--edge-type` onde nenhuma aresta é percorrida davam rc 0 e agora dão rc 2; o `--edges
--edge-type` dava rc 2 e agora filtra as arestas.

- **Mudou: o `--edge-type` é conferido, e o tipo que não existe agora dá rc 2.** Até aqui, o tipo desconhecido, em
  minúscula ou em lista com vírgula dava rc 0 e só o nó do centro. Agora o `--edge-type` passa por um ponto só: os
  tipos válidos são o enum de `edge_type` do contrato (interno e externo) mais os tipos que o corpus usa; `A,B` é o mesmo
  que repetir a opção; a minúscula é lida como o tipo, com aviso no stderr; e o tipo que não existe é entrada quebrada
  (rc 2), com o valor e a lista dos válidos. Isso muda o rc de quem passava um tipo desconhecido, de 0 para 2, e é esse o
  objetivo. Vale em `--around`, `--chain` e `--edges` (onde o `--edge-type` agora filtra as arestas, e o
  `--where edge_type=VALOR` é conferido do mesmo jeito). Onde nenhuma aresta é percorrida (a consulta de nós sem
  `--around`, `--decision`, `--revisit`), a opção é recusada (rc 2) em vez de ignorada. A ferramenta `kg_query` do MCP
  acompanha; o aviso da minúscula vai no `hint` dela.
- **Receitas com nome: `--recipe`.** O `spec/kg-query-recipes.json` (`kg-ssot.query-recipes/1`, na release) traz 18
  receitas, cada uma uma pergunta com as opções que a respondem. `kg_query --recipe NOME PARAM=VALOR ...` expande uma e a
  roda, e o resto da linha de comando continua valendo: a opção que se repete (`--where`, `--edge-type`) soma à da
  receita, e a de valor único (`--limit`) a substitui; `--recipe list` lista as receitas; a receita de `kg_diff`
  imprime o comando (rc 0). A ferramenta `kg_query` do MCP aceita `recipe: {name, params}` pela mesma regra (a lista
  dada junto soma, o valor único substitui), e o `sort` dela ganha `attention`.
- **Listas de ids: `--ids-file` e `--exclude-ids-file`.** Um id por linha, `#` para comentário. No `--edges`, a lista de
  inclusão deixa as arestas com as duas pontas nela, e a de exclusão tira as arestas com qualquer ponta nela. O eco da
  consulta ganha `exclude_ids` (`spec/query.schema.json`).
- **O `--where` compara números e lê os campos do núcleo.** `>`, `>=`, `<` e `<=` comparam números; as chaves ganham
  `trace`, `impact`, `confidence` e o `label.length` virtual. `--where label.length>280` dá a mesma contagem do
  `form.range.node.label` do `kg_validate`. O grau também aceita as comparações. `impact` e `confidence` são números
  também no `=` (`impact=4.0` casa o 4); o texto, o `^=`, o `*=` e o operador escrito ao contrário (`impact=>4`) dão
  rc 2.
- **A forma curta: `--format brief`.** Uma linha por resultado (o id e os `--fields`), dentro do `--limit`, e uma última
  linha `… N more`.

## [4.67.0] - 2026-12-08

Sem mudança de contrato (segue v4.33) e sem mudança de veredito: o leitor explica mais. Todo código MUST da suíte de
conformidade agora sai com dica, a dica dos códigos do `strict-1` aparece no SHOULD e no `kg_gate.py --touched`, a
suíte ganha um exemplo mínimo por tipo de nó (vai de 1041 a 1052 casos), e o manual ganha a tabela de qual peça cobra
o quê, a receita de editar um grafo com segurança e «Não há v5». A identidade do contrato não muda: só o campo `hint`
do veredito ganha texto, e o gate não traz dívida a aceitar na catraca.

- **Todo código MUST da suíte de conformidade agora traz dica.** A suíte exercita 86 códigos MUST, e 73 deles saíam
  sem `hint` no veredito; agora todos os 86 saem com dica (209 de 209 ocorrências, eram 49). Os mapas escritos à mão
  (`HINTS`, as dicas de perfil e de proveniência) seguem valendo primeiro; depois deles, o `hint_of()` ganha um último
  passo por família para `form.{required,enum,type,pattern,range,const}.<escopo>.<campo>`, lido do schema do contrato
  que julgou o texto: a lista do `enum`, o valor do `const`, o tipo com os limites e a forma de um `$defs` conhecido
  (data, data parcial, id de nó, referência externa), para a dica não envelhecer quando o contrato muda. Ela termina
  apontando a seção do `docs/manual/03-format.md` (o pt-BR, em pt-BR). `integrity.dangling-{from,to,trigger,external,
  external-local}` e `parse.*` ganham dicas próprias, com o conserto. Toda dica nova tem tradução pt-BR. Sem mudança
  de contrato (segue v4.33), sem mudança de veredito, e a identidade do contrato não muda: só o campo `hint` do
  veredito ganha texto. Um teste em `tools/test_kg_validate.py` reprova se um código MUST da suíte sair sem dica.
- **A dica dos códigos do strict-1 agora aparece também no SHOULD.** Na saída humana (`kg_validate.py --where`), os
  cinco códigos que um perfil estrito cobra no nó tocado (`form.deprecated.node.provenance.method`,
  `yaml.unquoted-date`, `integrity.bare-decision`, `integrity.untraced-decision`,
  `integrity.superseded-without-successor`, lidos de `spec/kg-strict-profiles.json`) saem com a dica abaixo do aviso,
  antes de o perfil reprová-los. Os outros avisos SHOULD seguem sem a dica longa, para a saída não pesar; o
  `--format json` traz a dica de todos. O `kg_gate.py --touched` imprime a dica do leitor abaixo de cada dívida em nó
  tocado. Sem mudança de contrato e sem mudança de veredito.
- **Um exemplo mínimo por tipo de nó, na suíte.** `spec/examples/<tipo>.kg.yaml`, um por `node_type` do contrato
  (11: `entity`, `claim`, `decision`, `question`, `evidence`, `artifact`, `state`, `event`, `rule`, `invariant`,
  `policy`), cada um um grafo pequeno que passa no MUST sem aviso SHOULD e conforma ao `strict-1`. Eles entram na suíte
  de conformidade como casos positivos em `latest/form/examples/` (a suíte vai de 1041 a 1052 casos); o manifesto só
  aceita arquivo da própria pasta, então cada caso é uma cópia, e um teste exige que ela siga idêntica ao exemplo, byte
  a byte. A dica de um campo de nó (`form.*.node.*`) agora aponta o exemplo do tipo do nó.
- **Documentação: qual peça cobra o quê, edição segura e «não há v5».** O capítulo 6 do manual ganha a tabela das
  cinco peças que conferem um grafo (o MUST e o SHOULD do `kg_validate.py`, a catraca do gate, o `--touched` e o perfil
  `strict-1`), com o que cada uma cobra, quando dispara e o comando exato, conferido num repositório de demonstração. O
  capítulo 8 ganha a receita de editar um grafo com segurança com as ferramentas de hoje (a branch, a validação,
  aposentar com `superseded` ou `refuted` em vez de apagar, o diff do `kg_diff.py` e desfazer pelo git ou pelo
  histórico do `kg_store.py`), e diz o que ainda não existe: o patch por id de nó, o plano validado antes de aplicar e
  o revert dele, previstos sem data. O capítulo 4 ganha a seção «Não há v5», com o que reabriria uma, e o capítulo 9
  a pergunta «O que a v5 muda para mim?». A skill `kg-ssot` aponta os exemplos por tipo de nó, o `strict-1` e «não há
  v5», e deixa de dizer que a classe do method em português passa sem aviso. Tudo com a tradução pt-BR.
- **A dica gerada segue a regra que falhou.** Na revisão da branch, a dica por família passa a escolher o ramo do schema
  pelo tipo de regra: o `pattern` dá a forma (nunca o tipo), o `range` dá os limites, o `enum` dá uma lista que não é
  vazia; um campo que o schema seguinte explica é lido nele, e um `form.type` numa lista ou num mapa diz também que um
  valor dentro dele pode estar fora do modelo JSON. A família nunca junta os ramos `if`/`then`/`else` de uma regra,
  nem lê um pattern de dentro de um `not`: um campo cuja regra é condicional ou negada (as pontas de uma aresta
  externa, o `provenance.locator` pelo `scheme`, a duração zero de `reverify_every` e `retain_for`, o `scheme` de um
  `node_sha256`) ganha dica escrita à mão, e um teste varre a suíte atrás de dica de pattern, enum ou const que o
  valor de que ela trata já cumpre (a dica que oferece alternativas é presa por outro teste, sobre os códigos
  condicionais), e a dica de data diz uma data real do calendário. As referências das dicas nomeiam o capítulo do manual do kg-ssot
  e o caminho dele na release completa; o exemplo de um tipo de nó só é citado quando tem o campo, e os capítulos
  3, 6 e 8 dizem que os exemplos estão na release completa e no repositório, não no perfil `gate` do vendor.

## [4.66.2] - 2026-12-07

Sem mudança de contrato (segue v4.33) e sem mudança de veredito: uma correção no armazém versionado (`kg_store.py`) e no
registro de execuções do `kg_rituals.py`, que agora separam os registros do JSON Lines só por `\n`. O contrato do
`.kg.yaml`, a sua identidade e a suíte de conformidade (1041 casos) não mudam, e o gate não imprime aviso novo: não há
dívida a aceitar na catraca.

- **Correção: separador de linha dentro da mensagem não corrompe mais o armazém versionado.** O `kg_store.py` lia o
  `.kg-store/events.jsonl` com `str.splitlines()`, que também quebra a linha em U+2028, U+2029, U+0085, `\x1c`-`\x1e`,
  `\x0b`, `\x0c` e `\r`. O `json.dumps(ensure_ascii=False)` deixa os três primeiros crus dentro da string, então um
  `write` com um deles na mensagem ou no autor deixava um armazém que depois falhava toda leitura com "corrompido:
  Unterminated string". O armazém agora separa os registros só por `\n`, e grava U+2028, U+2029 e U+0085 escapados
  (`\u2028`, `\u2029`, `\u0085`), para que um leitor de fora que use `splitlines()` também o leia. Um armazém gravado
  por uma versão anterior, com esses caracteres crus, volta a ser lido sem migração. O `history` do armazém git tinha a
  mesma quebra na saída do `git log` (um autor com um desses caracteres dava `ValueError`, e um com `\x1f` deslocava
  os campos): agora separa só por `\n` e os campos por NUL, que a mensagem e o autor nunca contêm.
- **Correção: o registro de execuções do `kg_rituals.py` separa o JSON Lines só por `\n`.** Um evento com U+2028,
  U+2029 ou U+0085 cru dentro de uma string (como um produtor em JavaScript o grava) era contado como `not-json` e
  ignorado. O `kg_rituals.py` está no perfil `gate`; o contrato do `.kg.yaml`, a suíte de conformidade e os vereditos
  não mudam.

## [4.66.1] - 2026-12-06

Sem mudança na versão do contrato (segue v4.33) e sem mudança de veredito: a superfície da release deixa de prometer
uma v5 ou um MUST futuro. Não há v5 prevista (decisão de 2026-11-28): o contrato segue v4, com o perfil opcional
`strict-1`. A suíte de conformidade não muda (1041 casos), e o `strict-1` não muda.

- **Documentação: sem promessa de v5.** O README, o ADOPTING, o manual e o README da suíte de conformidade não dizem
  mais que um aviso vai reprovar no v5 ou numa versão futura. O estado no README diz isso: não há v5 prevista, o
  contrato segue v4, com o perfil opcional `strict-1`. O apelido em português da classe do `provenance.method`
  (`form.deprecated.node.provenance.method`) segue aviso no v4, e o `strict-1` o reprova no nó tocado; um `method` fora
  da forma `<classe>: <detalhe>` (`form.pattern.node.provenance.method`) segue aviso, e o `strict-1` não o cobra; o
  `integrity.refutes-unreconciled` segue SHOULD, sem versão maior prevista que o torne MUST.
- **Só texto em `spec/` e em `tools/`.** Mudam as descrições do esquema SHOULD, do
  `spec/kg-migrate-profile.schema.json` e de dois manifestos de fixture, e a dica do
  `form.deprecated.node.provenance.method` no `kg_validate.py` (o apelido «ainda passa; o perfil strict-1 o reprova no
  nó tocado», no lugar de «sai no v5»), com a sua tradução em português do Brasil; a tradução da dica do `form.pattern.node.provenance.method` também perde o «até o v5». Nenhum código de aviso, nenhuma
  severidade e nenhum caso da suíte mudam.
- **O que o seu gate vê.** A identidade do contrato é o sha256 dos bytes dos esquemas MUST e SHOULD, e a descrição do
  esquema SHOULD mudou, então a identidade muda enquanto a versão do contrato segue v4.33. No update, o gate imprime o
  aviso `· identity` uma vez e passa; com `--strict-identity`, ele reprova até o `kg_gate.py --update` gravar a
  identidade nova. Nenhum veredito muda, então não há dívida a aceitar na catraca.

## [4.66.0] - 2026-12-06

Sem mudança de contrato (segue v4.33) e sem mudança de veredito: uma correção no `kg_store.py`, a pedido de um
adotante. O contrato do `.kg.yaml` não muda, a suíte de conformidade não muda (1041 casos), e o gate vendorizado não
muda: o `kg_store.py` não está no perfil `gate`.

- **Correção: criação concorrente de um armazém novo.** Vários processos que abrem `kg_store.open_store(..., init=True)`
  na mesma raiz nova e aninhada ao mesmo tempo não falham mais: a raiz é criada com `exist_ok` (os ancestrais também),
  e a conferência de diretório e não symlink continua depois dela; no armazém git, o `git init` roda sob a trava do
  armazém (`.kg-store.lock`), e quem chega depois dela acha o `.git` pronto. A pedido de um adotante.

## [4.65.0] - 2026-12-05

Contrato v4.33, só SHOULD: nenhum grafo que passava reprova, e nenhum veredito MUST muda. O perfil de verificação, a
pedido de um adotante que confere por um caminho independente toda inferência sobre um conjunto de dados antes de
entregá-la, para que um número derivado de consulta não chegue a uma pessoa sem conferência e o grafo mostre qual
conferência rodou. O `strict-1` não muda.

- **Contrato v4.33: o perfil `x_verification`.** Num nó `evidence`, a conferência de uma entrega: `method` (como foi
  conferida), `independent_path` (a outra consulta, a outra fonte ou um verificador de contexto limpo, que recebe só a
  pergunta e o acesso, nunca a resposta) e `verdict` (`confirmed`, `diverged` ou `unverifiable`), obrigatórias;
  `external_truth` (contra o que se reconciliou, como a fatura ou um total conhecido), opcional e ausente quando não
  há; e `divergence` (a diferença achada, com o número e a unidade dentro do texto), opcional e obrigatória quando o
  verdict é `diverged`. Todas são texto não vazio, como no v4.23. `external_truth` com o verdict `unverifiable` alerta
  como `form.exclusive.node.x_verification`. Fora da forma alerta como `form.<tipo>.node.x_verification.<campo>`; em
  outro tipo de nó, como `form.misplaced.node.x_verification`, como o `x_decision`; no `meta`, não é julgado. Não há
  campo para a entrega: ela é a aresta que sai da verificação, com os tipos que o contrato já tem, `SUPPORTS` para
  `confirmed`, `REFUTES` para `diverged` e `TRACES_TO` para `unverifiable`. A correção posterior é a entrega nova que
  `SUPERSEDES` a errada; até lá, a `REFUTES` mantém o `integrity.refutes-unreconciled` nela quando a entrega está no
  mesmo grafo. Com a entrega em outro grafo (a `REFUTES` nas `external_edges`), nada cobra a correção, como acontece
  com qualquer `REFUTES` externa. A verificação de uma
  medida (`x_measurement`, v4.31) é o mesmo nó, com a aresta para o nó da medida.
- **Dois avisos do leitor, nos dois leitores**, numa `evidence` viva (nem `superseded` nem `refuted`) com
  `x_verification`, contando as arestas que saem dela em `edges` e nas `external_edges`:
  `integrity.verification-without-delivery` (nenhuma `SUPPORTS`, `REFUTES` ou `TRACES_TO` sai dela) e
  `integrity.verification-verdict-edge-mismatch` (`confirmed` com uma `REFUTES`, `diverged` sem `REFUTES` ou com uma
  `SUPPORTS`, `unverifiable` com uma `SUPPORTS` ou uma `REFUTES`). Um aviso por nó.
- **O que o seu gate vê.** O contrato SHOULD muda, então o gate imprime uma vez o aviso `· identity`, e o
  `kg_gate.py --update` grava a identidade nova. Os códigos de forma do `x_verification` e os dois avisos olham só o
  próprio nó e as arestas que saem dele, que o hash do nó cobre, então entram na `INHERIT_SINCE` (v4.33), menos a
  chave desconhecida dentro do perfil, que não tem nome fixo. Medido em 2026-12-05: nenhum grafo deste repositório
  nem do primeiro adotante, no commit fixado e no head atual, usa `x_verification`, então ninguém ganha dívida nova
  hoje. Dois grupos novos na suíte (`latest/form/verification/` e `latest/integrity/verification/`): a suíte vai de
  995 a 1041 casos.

## [4.64.0] - 2026-12-05

Contrato v4.32, só SHOULD: nenhum grafo que passava reprova, e nenhum veredito MUST muda. O ledger de decisões, pedido
pelo primeiro adotante, que registra cada decisão do dia como nó datado, num grafo por mês por repositório: ele trocou
uma regra técnica três vezes em três dias, e nada no grafo dizia que decisão substituiu qual. O `strict-1` não muda.

- **Contrato v4.32: o perfil `x_decision`.** Num nó `decision`: `decided_by` (o papel ou a pessoa com autoridade para
  decidir), `source_url` (o fio de onde veio; a forma de URL não é julgada), `rejected` (a lista das opções
  descartadas, um texto por item, que pode ser vazia) e `theme` (um slug, a forma do `meta.slug`), todas obrigatórias.
  Só espaço, inclusive o Unicode, conta como vazio, como no v4.23. Fora da forma, alerta como
  `form.<tipo>.node.x_decision.<campo>`; em outro tipo de nó, como `form.misplaced.node.x_decision`, como o
  `x_ritual`; no `meta`, não é julgado. Não há campo para o que a decisão substitui: isso é a aresta `SUPERSEDES`, da
  decisão nova para a antiga.
- **Um aviso do leitor, nos dois leitores.** `integrity.decision-theme-without-supersedes`: dois nós `decision` `done`
  no mesmo grafo com o mesmo `theme` e sem caminho de arestas `SUPERSEDES` entre eles, num sentido ou no outro. O
  caminho conta só a lista `edges` e é transitivo (`A SUPERSEDES B SUPERSEDES C` cobre A e C; duas arestas que chegam
  ao mesmo nó, não). Um aviso por par, no nó mais novo: o de `verified_at` posterior quando a ordem é certa, e, sem
  isso, o declarado depois. A decisão `superseded` ou `refuted`, e a que não está `done`, fica de fora.
- **O que o seu gate vê.** O contrato SHOULD muda, então o gate imprime uma vez o aviso `· identity`, e o
  `kg_gate.py --update` grava a identidade nova. Os códigos de forma do `x_decision` olham só o próprio nó, e por isso
  entram na `INHERIT_SINCE` (v4.32), menos a chave desconhecida dentro do perfil, que não tem nome fixo. O aviso novo
  depende do tema, do status e das arestas de outra decisão, e fica de fora, como o
  `integrity.answered-question-open`: a decisão intacta que passa a avisar porque outra do mesmo tema fechou compara
  como antes e pede `--accept-regression`. Medido em 2026-12-05: nenhum grafo deste repositório nem do primeiro
  adotante, no commit fixado e no head atual dele, usa `x_decision` ou uma chave `theme`, então ninguém ganha dívida
  nova hoje. Dois grupos novos na suíte (`latest/form/decision/` e `latest/integrity/decision/`): a suíte vai de 946 a
  995 casos.

## [4.63.0] - 2026-12-04

Contrato v4.31, só SHOULD: nenhum grafo que passava reprova, e nenhum veredito MUST muda. O nó de medição, pedido pelo
primeiro adotante para a aderência medida da esteira dele: a medida como fato datado que um refutador refaz, e não
relatório de agente. O `strict-1` não muda.

- **Contrato v4.31: o perfil `x_measurement`.** No nó: `metric` (`name`, e um `unit` opcional), `window` (`from` e
  `to`, datas ou data-horas RFC 3339, a forma do `x_criterion.registered_at`), `source` (o comando ou o arquivo que o
  refutador roda de novo), um `fp_sample` opcional (`n` de 1 em diante, `false_positives` de 0 em diante, e `method`)
  e `contestable_by` (um papel, nunca uma pessoa); `metric`, `window`, `source` e `contestable_by` são obrigatórias.
  Fora da forma, alerta como `form.<tipo>.node.x_measurement.<campo>`; no `meta`, não é julgado, como os outros perfis
  do nó. A regra versionada não muda: o `x_criterion` e o `x_measured_under` (v4.12) ficam como estavam.
- **Três avisos do leitor, nos dois leitores.** `integrity.measurement-without-rule` (nó com `x_measurement` e sem
  `x_measured_under` com ao menos um critério), `integrity.measurement-window-inverted` (`window.from` depois de
  `window.to`, só quando a ordem é certa: com uma só data, o fuso desconhecido dá um dia de folga, como no critério) e
  `integrity.measurement-fp-exceeds-sample` (`fp_sample.false_positives` maior que `fp_sample.n`).
- **`provenance.scheme: receipt`.** O recibo de uma sessão, com o locator `receipt:<repo>/<sessão>/<arquivo>`: três
  segmentos não vazios, sem barra nem espaço dentro e sem `..` em lugar nenhum. Fora da forma, alerta como
  `form.pattern.node.provenance.locator`. O `kg_trace check` o conta como `form_only`, como o `pdf`, o `media` e o
  `html`.
- **O que o seu gate vê.** O contrato SHOULD muda, então o gate imprime uma vez o aviso `· identity`, e o
  `kg_gate.py --update` grava a identidade nova. Os três avisos e os códigos de forma do `x_measurement` olham só o
  próprio nó, e por isso entram na `INHERIT_SINCE` (v4.31): num nó intacto, a dívida que eles trazem é herdada, não
  piora. Dois casos ficam de fora e comparam como antes: a chave desconhecida dentro do perfil
  (`form.unknown-key.node.x_measurement.<nome>`, que não tem nome fixo) e o `form.pattern.node.provenance.locator` num
  locator `receipt`, código que já existia para os outros schemes. Medido em 2026-12-04: nenhum grafo deste
  repositório nem do primeiro adotante, no commit fixado e no head atual dele, usa `x_measurement` ou
  `scheme: receipt`, então ninguém ganha dívida nova hoje. Grupos e casos novos na suíte (`latest/form/measurement/`,
  `latest/integrity/measurement/` e os casos `receipt` em `latest/form/provenance-scheme/`): a suíte vai de 881 a 946
  casos.

## [4.62.0] - 2026-12-02

Sem mudança de contrato (segue v4.30) e sem mudança de veredito: uma correção na saída do `kg_trace.py projection` da
4.60.0, relatada pelo primeiro adotante ao subir o seu pin para a 4.61.0. O contrato do `.kg.yaml` não muda, a suíte
de conformidade não muda (881 casos), e o rc da projeção não muda.

- **`kg_trace projection`: as páginas do `kg:` ganham baldes de aviso próprios.** Desde a 4.60.0, a página que declara
  a projeção só pelo `kg:` também alimentava `uncited`, `elsewhere`, `outside` e `superseded_cited`, sem nada que a
  separasse de uma página do `projection_of`. Essas entradas agora vão a `kg_uncited`, `kg_elsewhere`, `kg_outside` e
  `kg_superseded_cited` (mesma forma, aditivas na `kg-ssot.projection/1`, fora do `required`), e as quatro chaves
  antigas voltam a ter só páginas do `projection_of`, como antes da 4.60.0. Só avisos: o rc não muda. A saída em texto
  dá a `kg_uncited`, `kg_elsewhere` e `kg_superseded_cited` uma linha por item, rotulada como aviso do `kg:`, e conta
  os quatro na linha de resumo do `kg:`; o `kg_outside`, como o `outside`, só aparece nessa contagem. Os itens do
  `kg:` mudaram de chave desde a 4.60.0: quem os lia nas chaves antigas passa a ler as novas, e quem valida a saída
  contra a própria cópia do `spec/projection.schema.json`, que tem `additionalProperties: false`, tem de atualizá-la.

## [4.61.0] - 2026-11-30

Sem mudança de contrato (segue v4.30) e sem mudança de veredito: o candidato 4 da decisão da v5, o último do lote
final («rótulo factual curto, separado da narrativa»), aprovado só como aviso, com 280 caracteres, sem barrar. O
aviso já existe, com esse limite exato: `form.range.node.label`, SHOULD do contrato desde o v2 (`maxLength: 280` no
`label` do nó), contado em code points, fora de todo perfil estrito. Por isso não há código novo, nem v4.31, nem
dívida nova para ninguém; o `strict-1` não muda, e não há `strict-2`.

- **Conformidade: o tamanho do rótulo não normaliza nem conta grafemas.** Dois casos em `latest/form/narrative/`
  fixam o que a suíte já dizia em prosa: um rótulo de 140 letras, cada uma seguida de um acento agudo combinante
  (NFD), tem 280 code points e não alerta (um leitor que conta bytes UTF-8 veria 420), e uma letra a mais dá 281 code
  points em 141 grafemas, que alerta (um leitor que passa a NFC, ou conta grafemas, veria 141). A suíte vai de 879 a
  881 casos; o leitor de referência e o leitor JS passam nos dois.
- **Docs: a direção da escala do `source_tier` fica escrita.** A referência do formato do manual (nas duas línguas) e
  a referência do contrato da skill passam a dizer que o `source_tier` vai de 1 a 10, que 10 é a fonte mais forte e 3
  ou menos é fraca, e avisam do erro comum de ler tier 1 como «fonte primária». Só documentação, sem mudança de
  contrato (segue o v4.30) e sem aviso novo de leitor: o inteiro de 1 a 10 já é fechado pelo MUST, as duas leituras
  em uso (10 é a mais forte e «tier 1 = primária») usam os mesmos valores e um leitor não as distingue, e nenhum grafo
  declara escala. As descrições do schema ficam como estão, porque fazem parte dos bytes da identidade do contrato. É a
  cura de documentação do candidato 11 da decisão da v5 («escala de tier declarada no grafo»), cujo destino segue com o
  mantenedor, medida antes de construir: cerca de uma leitura invertida em 3.366 nós com tier.

## [4.60.0] - 2026-11-30

Sem mudança de contrato (segue o v4.30) e sem mudança de veredito: o candidato 15 da decisão da v5, o segundo do lote
final, como mudança de ferramenta do `kg_trace.py projection`, como toda mudança do checador de projeção desde a 4.35.0.
O contrato do `.kg.yaml` não muda, a suíte de conformidade não muda (879 casos), o `strict-1` não muda, e não há
`strict-2`.

- **`kg_trace projection`: a página com `kg:` declara a projeção.** A chave `kg:` de uma migalha ou de um resumo, que
  diz de que grafo ele nasceu, é lida como `projection_of` daquele grafo: a página com `kg:` e sem `projection_of` é
  conferida, e conta em `kg_pages`. Vale um caminho, uma lista, ou um caminho seguido de comentário (`caminho — por
  quê`): os pedaços que terminam em `.kg.yaml` ou `.kg.json`, caminho ou URL, são os grafos (aspas, parênteses, link
  Markdown e pontuação final são cortados), e o resto é comentário, inclusive outra URL. Ali nada reprova, para o que
  passava seguir passando: o id que não resolve em nenhum grafo vai a `kg_missing`, e o `kg:` que não nomeia um grafo
  que se lê vai a `kg_unresolved`, os dois avisos. Na varredura, a página que só o `kg:` traz, e que o checador pulava,
  nunca dá rc 2: o frontmatter que não se lê (um comentário com `: `, por exemplo), o corpo fora de UTF-8, ou o
  `projection_ignore` ou o `projection_faithful` malformado vão a `kg_broken`, aviso, e a página não é conferida; a
  revisão separada pegou essa regressão antes do merge. Com as duas chaves, vale o `projection_of`, e o grafo do `kg:`
  que ele não lista vai a `kg_mismatch` (aviso). O `projection_faithful` só vale com `projection_of`. As cinco chaves são
  aditivas na `kg-ssot.projection/1`, fora do `required`; o consumidor que valida contra uma cópia velha do schema, com
  `additionalProperties: false`, tem de atualizá-la, como no `superseded_cited` da 4.46.0.
- **Medido em 2026-11-30, antes e depois.** No primeiro adotante, no commit atual: 1 página conferida antes (pelo
  `projection_of`), 174 depois (173 só pelo `kg:`), 132 ids em `kg_missing` em 54 páginas, 8 `kg:` que não resolvem,
  rc 0 antes e depois. Neste repositório: 48 páginas antes, 73 depois (25 só pelo `kg:`), 5 ids em `kg_missing` e 3 em
  `kg_unresolved`, rc 0 antes e depois. Nenhuma página dos dois tem um `kg:` fora do seu `projection_of`. As páginas novas também alimentam `elsewhere`,
  `outside`, `uncited` e `superseded_cited`: neste repositório o `elsewhere` vai de 1 a 63 e o `superseded_cited` de 14
  a 28, e no primeiro adotante o `superseded_cited` vai de 0 a 36; toda entrada nova vem de página nova, e o rc não
  muda. É
  heurística: um nome entre crases que não é nó (uma variável de ambiente) também cai em `kg_missing`; liste-o no
  `projection_ignore`, ou declare `projection_of` para a página reprovar no id que falta.

## [4.59.0] - 2026-11-30

Contrato v4.30, só SHOULD: nenhum grafo que passava reprova, e nenhum veredito MUST muda. Um aviso do leitor da
decisão da v5 (o candidato 7, o primeiro do lote final: 7, 15, 11 e 4, uma minor cada), nos dois leitores; o
`strict-1` não muda, e não há `strict-2`.

- **Contrato v4.30: a seta invertida.** O `integrity.inverted-supports` avisa na aresta `SUPPORTS` da lista `edges`
  que sai de uma afirmação (`claim`, `decision`, `rule` ou `policy`) e chega a uma `evidence` do mesmo grafo. A
  direção do contrato é a evidência apoiar a afirmação (`evidence SUPPORTS claim`): troque `from` e `to`, ou, quando a
  afirmação só levou à medição, diga isso com `TRACES_TO` saindo da evidência. Um aviso por aresta, no lugar da
  aresta, porque é a aresta que se conserta. O conjunto de tipos de afirmação é o da medição da
  v5, sem o `hypothesis`, que não está no enum de `node_type`; `question`, `entity`, `artifact`, `invariant`, `state`
  e `event` não são julgados. Medido em 2026-11-30: 47 arestas no core, no commit fixado (os 46 e
  47 da medição da v5), e 9 arestas em 4 grafos deste repositório fora das fixtures da suíte de conformidade, todas saindo de uma `claim`. Lidas as 9 à mão: uma é
  caso sintético, e em 7 a `evidence` é um agregado (o resumo de uma rodada de pesquisa, ou a evidência que uma claim de
  «superação» reafirma), e em uma é uma objeção que a claim alimenta; ali o conserto pode ser outra aresta, não a troca.
  É heurística, e por isso fica aviso.
- **Limite declarado: a aresta entre grafos.** A aresta das `external_edges`, ou a que tem o alvo em outro arquivo, não
  é julgada: o leitor lê um arquivo só e não conhece o `node_type` do nó em outro grafo. A seta invertida entre grafos
  segue passando.
- **O que o seu gate vê.** O contrato SHOULD muda, então o gate imprime uma vez o aviso `· identity`, e o
  `kg_gate.py --update` grava a identidade nova. O `integrity.inverted-supports` depende do `node_type` das duas pontas
  da aresta, e o hash do nó vê a aresta, mas não o tipo do nó do outro lado; por isso fica fora da `INHERIT_SINCE`
  (como o `integrity.answered-question-open` no v4.29; o v4.30 vai na `INHERIT_NONE`): onde ele aparecer, vire a seta
  ou aceite a dívida com o motivo, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression
  "contract v4.30: inverted SUPPORTS edges"`. Um grupo novo na suíte, `latest/integrity/inverted/`, e um caso antigo
  (`latest/integrity/references/valid-chain.kg.yaml`) que passa a levar também o aviso novo: a suíte vai de 866 a 879
  casos.

## [4.58.0] - 2026-11-29

Contrato v4.29, só SHOULD: nenhum grafo que passava reprova, e nenhum veredito MUST muda. Dois avisos do leitor da
decisão da v5 (candidatos 8 e 14), nos dois leitores; o `strict-1` não muda.

- **Contrato v4.29: a pergunta respondida que segue aberta.** `integrity.answered-question-open` avisa na `question`
  ainda pendente (nem `done`, nem `superseded`, nem `refuted`) que um nó do mesmo grafo já respondeu, por uma de duas
  formas: um nó assentado (nem `open`, nem `refuted`, nem `superseded`) a `SUPERSEDES`, que é a regra do aviso
  «pergunta RESPONDIDA» do radar, ou uma `decision` `done` a `SUPPORTS` ou `TRACES_TO`. Só a lista `edges` conta: o nó de
  outro grafo não tem o status lido aqui. Não há tipo de aresta novo (o enum de `edge_type` segue fechado): feche a
  pergunta (`done`; respondida não é superada) ou, se ela segue aberta de fato, diga por quê na narrative e use a aresta
  que diz o que ela é (a pergunta `TRACES_TO` a decisão de onde nasceu, ou `CONSTRAINS` quando só refina).
- **Contrato v4.29: o trace que não é âncora.** `integrity.trace-not-a-path` avisa no `trace` com texto que não é
  caminho, URL, nó (`kg-node://`) nem lista deles (separada por espaço, `·`, vírgula ou ponto e vírgula): o trace com
  comando (cano, crase ou `$(` antes do primeiro `#` de um pedaço que não é URL, ou `grep`, `rg`, `bash`, `python`,
  `curl`, `jq`, `sed`, `awk`, `WebFetch` e `WebSearch` entre espaços) ou com prosa. A parte julgada é a de antes de `#`,
  `:` ou `?`, como no `kg_trace.py`: `ops/x.sh:257,330` e `docs/a.md:232-233,310-314` são caminhos, e um `|` na query de
  uma URL não é comando; letra de qualquer escrita é caractere de caminho. O como-foi-medido vai em `provenance.method`,
  e o lugar dentro da fonte em `provenance.locator`. Nenhum disco é lido: quem confere se o caminho existe segue sendo o
  `kg_trace.py`. O arquivo da raiz sem ponto (`LICENSE`), o id solto de um nó, a expansão de chaves
  (`docs/x-{a,b}.md`), o prefixo de repositório (`repo:docs/x.md`), o til da pasta pessoal e o caminho do Windows são lidos como
  palavra; depois do primeiro `:` de um pedaço nada é julgado (como no `kg_trace.py`), e o acento escrito decomposto (NFD, a letra seguida da marca combinante) é lido como prosa. Só a URL http(s) fica isenta das marcas de comando: `/var/log/x.log|sort` é comando. É muita dívida real: medido em 2026-11-29, pega 913 dos 3324 nós deste repositório (27%, 37% dos traces) e
  1673 dos 9507 nós do core (18%, 24% dos traces), e uma amostra aleatória de 20 disparos deu 20 traces que não são
  âncora (comandos e prosa). No gate do adotante é dívida herdada do contrato (abaixo).
- **O que o seu gate vê.** O contrato SHOULD muda, então o gate imprime uma vez o aviso `· identity`, e o
  `kg_gate.py --update` grava a identidade nova. O `integrity.trace-not-a-path` lê só o campo do próprio nó e é dívida
  herdada do contrato (`INHERIT_SINCE`): no nó intacto desde a base, nenhuma piora e nenhum `--accept-regression`. O
  `integrity.answered-question-open` depende do status de outro nó, que o hash da pergunta não vê, e fica fora dessa
  tabela: onde ele aparecer, feche a pergunta ou aceite a dívida com o motivo, `python3 -I -B
  vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.29: answered questions still open"`. Dois
  grupos novos na suíte, `latest/integrity/answered/` e `latest/integrity/anchor/`, e onze casos antigos que passam a
  levar também o aviso novo: a suíte vai de 831 a 866 casos.

## [4.57.0] - 2026-11-29

Contratos v4.27 e v4.28, só SHOULD: nenhum grafo que passava reprova, e nenhum veredito MUST muda. O sinônimo condicional do `x_term`, a data do fato declarada como ausente (`x_valid_from_status`), o perfil estrito opcional `strict-1` no `kg_gate.py --touched --profile` e a dívida trazida pelo contrato, para um código SHOULD novo num nó que não mudou não ser piora.

- **Dívida trazida pelo contrato no gate do adotante.** A base passa a gravar a versão do contrato (`contract_version`
  no `contract.json`) e um hash por nó (`nodes` em cada registro de grafo: o nó como o `--touched` o compara, mais as
  arestas que saem dele ou chegam a ele). Um código SHOULD que o contrato passou a emitir depois da versão da base
  (`INHERIT_SINCE` no `kg_gate.py`, hoje os quatro códigos da v4.28), num nó cujo hash bate com o da base, é dívida
  trazida pelo contrato: linha própria no relatório, sem piora, gravada pelo `--update` (`inherited` no registro do
  grafo) sem `--accept-regression`, e ela só pode cair. A base gravada antes (sem a versão do contrato nem o hash) na
  pasta `.kg-ssot/gate/` é completada pelo commit que a gravou por último: os grafos como estavam ali dão o hash, e a
  tabela nova das identidades publicadas (`spec/kg-contract-identities.json`, gerada das tags `kg-ssot-v*` e embarcada
  no kit) dá a versão do contrato pela identidade que a base gravou, com o kit no vendor ou pelo pacote. Assim, quem
  atualiza para a v4.28 com a pasta `.kg-ssot/gate/` e o histórico do git não precisa de `--accept-regression` para os
  avisos da v4.28 em nós que não mudaram desde aquele commit; o comando de aceitar fica só para o arquivo único
  `--baseline X.json`, o clone raso, a base mudada desde o commit dela ou em commit nenhum e a identidade fora da
  tabela, e o gate diz o
  motivo numa linha própria. Só é trazido o código que a base nunca gravou, e nunca mais que
  o aumento. Grafo novo, nó novo ou mudado e código fora da tabela ou já conhecido pela versão da base comparam como
  antes. O conteúdo do arquivo citado em `trace` não entra no hash. O `kg_ratchet.py`, que guarda contagens agregadas,
  não muda. Decidido depois de um Delphi com três sessões adotantes.
- **Contrato v4.28, só SHOULD: a data do fato declarada como ausente.** Um nó pode dizer `x_valid_from_status:
  unknown` (o fato tem data, que ninguém sabe) ou `none` (o fato não tem data: regra, definição, política), julgado só
  quando presente; outro valor alerta como `form.enum.node.x_valid_from_status`. Três avisos do leitor, nos dois
  leitores: `integrity.web-evidence-without-valid-from` (uma `evidence` com `impact` 4 ou mais e
  `provenance.locality: web`, sem `valid_from` e sem a marca, que o cala no nó), `integrity.valid-from-status-conflict`
  (a marca junto com `valid_from`: ou a data é conhecida, ou não é; vale para `none` e para `unknown`, extensão da
  guarda selada, porque `none` com data também é contradição) e `integrity.valid-from-status-none-on-evidence`. O
  `kg_gate.py --touched` passa a reprovar também o nó tocado que carrega o conflito, e as duas catracas (o gate do
  adotante e o `kg_ratchet.py`) contam os nós marcados `unknown` como `ratchet.valid-from-status-unknown`, por nó em qualquer
  granularidade (o gate a imprime numa linha `RATCHET`, não como aviso SHOULD), que não pode
  crescer sem `--accept-regression`, para o `unknown` nunca virar mordaça calada. A data de acesso nunca vai no
  `valid_from`. Grupo novo da suíte, `latest/integrity/date/`, e quatro casos em `latest/form/profiles/`: a suíte vai
  de 818 a 831 casos. Nada que passava reprova.
- **A identidade do contrato no seu gate muda, e chega um código SHOULD novo.** O schema SHOULD muda, então o gate
  imprime o aviso `· identidade` na primeira passada depois do update e passa, salvo com `--strict-identity`; o
  `kg_gate.py --update` grava a identidade nova. Uma `evidence` web de `impact` 4 ou mais sem `valid_from` ganha o
  código novo `integrity.web-evidence-without-valid-from` (no corpus do core medido em 2026-11-28: 674 nós em 88
  grafos). Num nó que não mudou desde a base, com a pasta `.kg-ssot/gate/` e o histórico do git, ele é dívida trazida
  pelo contrato: linha própria no relatório, sem piora e sem `--accept-regression`. Só num nó novo ou mudado, ou nos
  quatro casos que ainda pedem aceite (o arquivo único `--baseline X.json`, o clone raso, a base mudada desde o commit
  ou em commit nenhum, e a identidade fora da tabela), ele é dívida SHOULD nova que reprova na catraca: escreva a data
  do fato, ou `x_valid_from_status: unknown` onde a fonte não dá nenhuma, ou aceite a dívida com o motivo,
  `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.28: web evidence without
  the date of the fact, debt that already existed"`. O grafo sem essa evidência não vê nada novo.
- **Perfil estrito opcional `strict-1` (só o gate; o contrato não muda).** `kg_gate.py --touched BASE --profile
  strict-1` cobra também, nos nós tocados desde o ancestral comum de BASE e HEAD, cinco códigos SHOULD que o leitor já
  dá: `form.deprecated.node.provenance.method`, `yaml.unquoted-date`, `integrity.bare-decision`,
  `integrity.untraced-decision` e `integrity.superseded-without-successor`. O nó não tocado segue com a dívida. A data
  sem aspas cai no nó cuja subárvore a tem; a de fora de um nó (meta, aresta) não é cobrada pelo perfil, nem a gravada só no carimbo (verified_at ou verified_against sozinhos não tocam o nó), e pôr aspas
  numa data não toca o nó. Os perfis moram em `spec/kg-strict-profiles.json` (`kg-ssot.strict-profiles/1`, validado por
  `spec/strict-profiles.schema.json`): perfil publicado é congelado, e regra nova só entra num perfil novo, então uma
  versão menor nunca muda o perfil que alguém ligou. `spec/kg-contract-v4.strict-1.schema.json` é a parte que um
  validador de JSON Schema de prateleira confere num arquivo (recusa só o apelido em português da classe de `provenance.method`);
  aviso não é não conformidade. Perfil desconhecido, ou `--profile` sem `--touched`, dá rc 2. Nada que passava reprova.
- **O perfil estrito na suíte de conformidade, um relatório completo e uma trava nos perfis congelados.** Um caso da
  suíte pode trazer `profiles` (`{"strict-1": true}`): o arquivo conforma ao perfil quando os códigos que o leitor
  emite não têm nenhum dos códigos do perfil e o esquema do perfil o aceita; o `kg_conformance.py` compara também esse
  veredito, e perfil que o mapa não tem é suíte quebrada (rc 2). A suíte julga o arquivo inteiro, e o gate cobra só
  nós, então a data sem aspas só no `meta` reprova o veredito do perfil na suíte e não é cobrada pelo gate. Nove casos novos em `latest/form/strict-1/`,
  `latest/yaml/strict-1/` e `latest/integrity/strict-1/`, todos `valid: true`. O `kg_gate.py --profile-report NOME`
  é um modo que nunca reprova: lista, por grafo e por código, a dívida do perfil em todos os nós do corpus, para rodar
  a cada tag e para medir a dívida antes de ligar o perfil. Quais grafos ligaram um perfil não é medido, porque o
  perfil é ligado no CI de quem adota e não no grafo; isso fica para uma decisão de desenho. Neste repositório, o
  `spec/kg-strict-profiles.lock` guarda, por perfil congelado, o sha256 dos códigos e o caminho e o sha256 do esquema;
  a higiene da release reprova quando um perfil congelado muda de códigos ou de esquema, sai do mapa, descongela, ou
  tem um `frozen` que não é booleano. A linha da trava que está na tag `kg-ssot-v*` mais nova que leva o arquivo tem de
  continuar igual (só se acrescenta linha), então editar o mapa e a trava no mesmo PR também reprova; essa âncora vale
  a partir da primeira release que levar a trava. Nada que passava reprova.
- **Contrato v4.27, só SHOULD: o sinônimo condicional do `x_term`.** Um sinônimo ganha `scope.level: condition` com
  `scope.when`, uma lista não vazia de condições `{field, equals}` que têm de valer todas (o OU são dois sinônimos com o
  mesmo literal); o órgão emissor é a condição de nome convencionado `issuer`. Um `when` com outro `level` alerta como
  `form.misplaced.node.x_term.labels.scope.when`, e o mesmo `field` duas vezes num `when`, como
  `integrity.term-condition-field-duplicate`, nos dois leitores. O `kg_vocab.py lookup --when campo=valor` (repetível) e
  o `when` no `kg_terms` do MCP dão o contexto; sem ele, o sinônimo condicional não resolve, e os exportadores o deixam
  fora dos rótulos do SKOS simples e dos sinônimos do Ossie (`kg:conditionLabel` no SKOS-XL). Um leitor anterior ao
  v4.27 lê `condition` como level desconhecido, que nunca resolve: falha fechado (ele ainda aplica em todo lugar um
  `when` sob `level: domain`, e por isso essa forma alerta). Um `case` ao lado do `when` também restringe. A suíte vai de 787 a 809 casos. Nada
  que passava reprova.
- O manual diz a quem escreve leitor próprio para listar `*.kg.yaml` e `*.kg.json` ao percorrer um corpus (capítulo 7,
  Escrever um leitor). Um leitor que lista só `*.kg.yaml` fica cego para os grafos no perfil JSON.

## [4.56.1] - 2026-11-22

O contrato não muda: o gate passa a medir os grafos `.kg.json` que antes pulava.

- **O `kg_gate.py` mede o `.kg.json` rastreado como o `.kg.yaml`** (um relato de campo na 4.56.0). Até a 4.56.0 o
  gate, com a linha de base e com `--touched`, dava rc 0 sem nunca ler um `.kg.json`: a base não pedia o registro dele
  e a saída não o listava, enquanto o `kg_validate.py` media o mesmo arquivo. Um grafo novo em `.kg.json` entrava sem
  gate nenhum ver, e o `kg_migrate.py format --to json` (4.56.0) incentiva o formato. Agora o `.kg.json` é lido pelo
  leitor do `kg_validate.py` no perfil JSON do contrato e vai a todo lugar aonde o `.kg.yaml` vai: o corpus com os
  mesmos excludes padrão (`*/fixtures/*`, `docs/materials/*`, o vendor) e o `--exclude`, a linha de base (o `--update`
  grava o registro dele; o novo sem registro é julgado como o `.kg.yaml` novo), o `--granularity node`, o `--touched`
  (o `.kg.json` alterado é comparado nó a nó, e a base dele também é lida no perfil JSON), a saída, o `--sources`, o
  `--private-repos` e o `--rituals-overdue`. A ponta externa de uma `external_edges` num `.kg.json` agora também é
  conferida pelo gate (`integrity.dangling-external`). As conferências de classificação já liam os dois formatos. O
  `.kg.json` rastreado que não é UTF-8 é entrada quebrada (rc 2), como o `.kg.yaml` ilegível já era.
- **Se você já rastreia `.kg.json`, a catraca vê grafos novos na primeira rodada depois do update.** O que passa no
  MUST e não traz dívida SHOULD passa, e o `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update` o registra. O que
  sobe a dívida SHOULD ou reprova no MUST reprova a rodada: conserte, ou registre como dívida herdada com o motivo,
  `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "os grafos .kg.json entraram no gate:
  dívida que já existia"`. Para deixar um arquivo de fora de propósito, use `--exclude GLOB`. O repositório sem
  `.kg.json` não vê nada novo.
- "Não dá para usar `external_edges` no perfil JSON" (o mesmo relato): dá. O contrato as aceita num `.kg.json`,
  apontando para um `.kg.yaml` ou para um `.kg.json` (o caso da suíte
  `latest/integrity/external-corpus/valid-corpus-json-to-json.kg.json`), e o `kg_validate.py --corpus <raiz>` confere
  a ponta. O que faltava era o gate medir o `.kg.json` que aponta.

## [4.56.0] - 2026-11-21

Contrato v4.26, só SHOULD: nada que passava reprova, e nenhum veredito MUST muda.

- Contrato v4.26: o perfil canônico `x_processing_purpose`, só no `meta` e julgado só quando presente e só pela forma:
  a finalidade do tratamento do dado que o grafo guarda, como ponteiro para um vocabulário com versão fixada. O
  contrato não traz catálogo de finalidades; o sentido fica no vocabulário, um externo como o DPV (Data Privacy
  Vocabulary) do W3C, ou o seu próprio. É uma lista não vazia de itens `{ref, scheme, release, label}`: `ref` é
  obrigatório, um IRI `https://` numa forma simples (para um vocabulário externo) ou a forma `<caminho>.kg.yaml#<id>` (ou `.kg.json`)
  do `externalRef` (para um nó `x_term` do seu próprio vocabulário no mesmo repositório); `scheme` é obrigatório, um
  slug como o `x_term.scheme`, sem ponto, então não leva versão; `release` é o IRI `https://` da release datada do
  vocabulário, obrigatório quando o `ref` é IRI, porque é a release que fixa a versão; e `label` é texto opcional não
  vazio, nunca dado pessoal, porque vai ao git. O item é fechado: outra chave sem `x_` alerta como `form.unknown-key`.
  Fora da forma, alerta como `form.type`, `form.range`, `form.required` ou `form.pattern` em `meta.x_processing_purpose`
  e nas chaves dele; no nó, como `form.misplaced.node.x_processing_purpose`; na aresta, é uma chave `x_` livre. A forma
  do IRI usa a classe de espaço explícita do v4.23, não o `\s`, que difere entre as expressões regulares do Python e do
  JavaScript: o U+FEFF em qualquer ponto do `ref` ou do `release`, ou um `label` feito só de espaços e U+FEFF, alerta, e o U+0085 passa, nos dois leitores. Limites
  declarados: do `ref` local só a forma é julgada (não se confere se o arquivo e o nó existem), o IRI em si não é
  validado, o `label` de caracteres invisíveis passa como texto, e o item repetido não alerta. Os dois leitores dão o
  mesmo veredito; a suíte vai de 745 a 787 casos (`latest/form/purpose/`).
- **A identidade do contrato no seu gate muda.** O schema SHOULD muda, então o gate imprime o aviso `· identidade` na
  primeira rodada depois da atualização e passa, salvo com `--strict-identity`; o `kg_gate.py --update` grava a
  identidade nova. O grafo que já leva um `x_processing_purpose` fora da forma, ou num nó, vê dívida SHOULD nova e
  reprova na catraca: corrija a forma, ou aceite-a como linha de base com o motivo, `python3 -I -B
  vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.26: the purpose of processing, debt that
  already existed"`. O grafo sem a chave não vê nada novo.
- `kg_migrate.py format --to json [--apply] [--json] [--root DIR] [--repo-name NOME] GRAFO...`: o grafo passa de `.kg.yaml` a
  `.kg.json`, e quem o cita acompanha. O grafo passa pelo parse do contrato, é escrito como JSON e relido pelo leitor no
  perfil JSON; o documento tem de voltar igual. Um valor que o JSON não guarda, um destino que já existe e um grafo que
  o git não rastreia ou que tem mudança não commitada recusam o grafo; os comentários não vão ao JSON, e o plano os
  conta. Todo valor de texto de um grafo rastreado que começa pelo caminho antigo (sozinho, seguido de `#`, ou seguido
  de `:` e um dígito, também na forma `<repo>:<caminho>`) é reescrito por texto, ocorrência por ocorrência, e por isso
  os comentários e as aspas ficam; o caminho no meio da prosa fica e é contado, e os arquivos fora dos grafos que citam
  o caminho saem listados para revisão à mão. O gate roda em todo arquivo tocado, antes e depois, com o corpus: nenhum
  arquivo pode ganhar código MUST nem aviso SHOULD, e o citador que não dá para reescrever recusa os grafos que cita. O
  `plan` (o padrão) não escreve nada; o `--apply` é uma transação: confere que toda escrita pode acontecer, move o grafo
  por `git mv` e desfaz tudo se um movimento ou uma escrita falhar. rc 0 no plano ou no apply limpo, 1 quando o `apply`
  recusou um grafo, 2 na entrada quebrada (manual, capítulo 5).
- Corrigido: links relativos que a cópia vendorizada da release não resolvia, e que o verificador de documentação de um
  adotante acusou em `vendor/kg-ssot`. Os GIFs da demo do README vivem em `docs/demo/`, que só o repositório público
  leva, e passam a apontar para ele por URL absoluta; no manual em português do Brasil, a âncora de dados pessoais do
  capítulo 5 e o link do `SECURITY.md` do capítulo 6 passam a resolver.

## [4.55.0] - 2026-11-18

Contrato v4.25, só SHOULD: nada que passava reprova, e nenhum veredito MUST muda.

- Contrato v4.25: o perfil canônico `x_ritual`, o ritual do agente, num nó `rule` ou `policy`, julgado só quando
  presente e só pela forma, nunca pelo relógio. `purpose` (texto não vazio), `kind` (`deterministic` ou `judgment`),
  `autonomy` (`notify` ou `act`) e `emits` (o `type` CloudEvents de cada execução, com prefixo DNS reverso) são
  obrigatórios; `sources` e `delivery` (listas de `{channel, ref}` e de `{channel, to}`, com `channel` em slug e sem
  lista de valores), `promote` (`on_failure`, `on_change` ou `every_run`) e `calendar` são opcionais. A cadência
  julgada é o `reverify_every` ou o `reverify_on` do próprio nó, que o `kg_validate.py --due` já lê: com o perfil, o nó
  sem nenhum dos dois alerta como `form.required.node.x_ritual.cadence`, e o nó sem `owner` como
  `form.required.node.owner`. O `calendar` é `{rrule, dtstart, tz}`: o valor da RRULE da RFC 5545 num subconjunto
  estrito (maiúsculas, `FREQ` primeiro e uma vez, os 14 nomes da gramática, sem parte repetida, nunca `COUNT` com
  `UNTIL`, as faixas e as regras entre partes da prosa da RFC), com toda regra alertando como
  `form.pattern.node.x_ritual.calendar.rrule`; o `dtstart` na forma básica da RFC 5545, no calendário; e o `tz` na forma
  de nome de fuso da IANA (a regra da `theory.html` da base tz: partes de até 14 caracteres separadas por `/`, nenhuma
  começando por `-`, nunca `.` nem `..` e nunca `Etc/Unknown`; o perfil pede também que cada parte comece por letra ou
  `_`, como todo nome da base, o que exclui um deslocamento como `+0300`, enquanto `UTC-3`, `GMT+3` e `EST5` seguem
  passando pela forma). O ano `0000` alerta no `dtstart` e no `UNTIL`, como em toda data do contrato, um desvio
  declarado da gramática da RFC. O `tz`
  com `dtstart` em UTC alerta como `form.exclusive.node.x_ritual.calendar`, e o `dtstart` local sem `tz` como
  `form.required.node.x_ritual.calendar.tz`. Se o fuso existe na base não é julgado: depende da máquina. Em outro tipo de
  nó, o perfil alerta como `form.misplaced.node.x_ritual`. Os padrões são gerados de uma tabela da gramática, sem
  lookahead e sem dependência nova. Os dois leitores dão o mesmo veredito; a suíte vai de 621 a 745 casos
  (`latest/form/ritual/`, com os 53 valores RRULE distintos dos exemplos da RFC 5545 como caso válido).
- **A identidade do contrato no seu gate muda.** O schema SHOULD muda, então o gate imprime o aviso `· identidade` na
  primeira rodada depois da atualização e passa, salvo com `--strict-identity`; o `kg_gate.py --update` grava a
  identidade nova. O grafo que já leva um `x_ritual` fora da forma, ou num nó que não é `rule` nem `policy`, vê dívida
  SHOULD nova e reprova na catraca: corrija a forma, ou aceite-a como linha de base com o motivo, `python3 -I -B
  vendor/kg-ssot/tools/kg_gate.py --update --accept-regression "contract v4.25: the agent ritual, debt that already
  existed"`. O grafo sem a chave não vê nada novo.
- `kg-mcp --serve-ref REF`, só com `--backend git` e `--read-only`: o armazém serve exatamente a árvore de uma ref do
  clone (`git ls-tree` e `git cat-file`), não a árvore de trabalho, que era o que o armazém git lia até aqui (os nomes
  rastreados do `git ls-files`, com o texto do disco, mudança não commitada incluída). A branch (`refs/heads/NOME` ou
  `NOME`) é servida enquanto o `HEAD` do clone descende dela (`git merge-base --is-ancestor`); a tag (`refs/tags/NOME`)
  é servida na árvore exata de `NOME^{commit}`; um padrão com um `*` (`refs/tags/hub-v*`) serve a maior versão semver,
  pela precedência do semver, e a tag fora de semver não conta. A ref é relida quando `HEAD`, `packed-refs`, uma ref
  solta ou o arquivo de signatários muda; a ref que deixa de verificar fecha a leitura, como a política de áreas
  inválida, e reabre quando volta a verificar, sem cair para uma tag anterior. O `kg_history` e o `kg_get` com `ref`
  param no commit servido. A ref que não verifica na partida é rc 2, mesmo com `--store-optional`; no perfil "atrás de
  proxy", a regra vale para cada área, e cada área compartilhada da política que existe tem de servir a ref na partida.
  Nada é escrito no clone.
- `kg-mcp --verify-signers @ARQ`, só com `--serve-ref` e obrigatório para tag: o arquivo `allowed_signers` do git. A
  tag tem de ser anotada e ter assinatura SSH válida (`git -c gpg.format=ssh -c gpg.ssh.allowedSignersFile=ARQ
  verify-tag`), com o próprio nome no cabeçalho `tag` do objeto assinado; na branch, o commit da ponta é conferido com
  `git verify-commit`. A assinatura ausente ou inválida não sobe (rc 2) ou fecha a leitura. GPG e X.509 ficam fora desta
  versão, e o arquivo tem de ficar fora de `--root`.
- `kg-mcp --secret-file @ARQ`, exclusivo com `--secret-env`: o segredo compartilhado lido de um arquivo com as regras do
  `@ARQ` do `--area-policy-digest` (uma linha, brancos das pontas ignorados, até 4.096 bytes, BOM do UTF-8 aceito,
  UTF-16 recusado com a dica de salvar em UTF-8), relido quando o arquivo muda. O arquivo que quebra com o servidor de
  pé o fecha (401 para toda requisição) até voltar a valer. O valor nunca aparece na saída nem nos erros.
- `kg-mcp --serve-state DIR`, obrigatório com padrão de tag: o piso de versão. A maior versão já servida fica fora do
  clone e fora de `--root`, e uma menor nunca é servida, também depois de reiniciar: apagar a tag mais alta no remoto (e
  buscar com `--prune-tags`) não faz quem lê voltar. O pré-lançamento não conta num padrão.
- O modo servido fica endurecido: o `.git/config` do clone não troca o programa que verifica a assinatura nem roda
  código (o servidor fixa `gpg.ssh.program`, `gpg.minTrustLevel`, os programas de GPG e X.509, `core.fsmonitor`,
  `core.hooksPath`, `core.pager`, `diff.external` e outros na linha de comando); o `git replace` e os enxertos não trocam
  o conteúdo depois da conferência (`GIT_NO_REPLACE_OBJECTS`, um arquivo de enxertos vazio), e o clone com enxertos, o
  raso e o que toma objetos de fora são recusados; a assinatura conferida é o bloco da última linha `-----BEGIN`, que
  tem de ser SSH. Cada git tem 30 segundos, e a falha de execução fecha só aquela resposta, sem ficar registrada contra
  a ref. Cada requisição lê um retrato só da ref.
- O modo servido não busca nada e não roda comando do clone: o git roda com `GIT_NO_LAZY_FETCH` e
  `protocol.allow=never`, e o clone parcial (`extensions.partialClone` ou um remoto promisor), a worktree ligada
  (`.git/commondir`) e o link simbólico em `.git` são recusados, como os enxertos, o clone raso e os alternates de fora.
  O `git` e o `ssh-keygen` rodam pelos caminhos absolutos achados na partida. O piso é gravado sob trava, guardando o
  maior, e na mesma precedência só a mesma tag (nome e objeto) é servida; o diretório ou o arquivo de estado que o grupo
  ou os outros podem gravar é recusado. Declarado: o piso é confiança no primeiro uso, e a branch não tem piso.
- O modo servido pede um git que respeite o `GIT_NO_LAZY_FETCH` (2.45.1, ou 2.39.4, 2.40.2, 2.41.1, 2.42.2, 2.43.4,
  2.44.1), provado na partida num repositório temporário; cada protocolo que o git conhece é fixado em `never` pelo
  nome, porque um `protocol.<nome>.allow` no clone venceria o `protocol.allow`; e o clone parcial é recusado a cada
  requisição, e um promisor posto num arquivo incluído depois da partida fecha a leitura.
- Capítulo 6, passo 5: servir a tag assinada do hub como serviço do systemd, com `LoadCredential=` para a política, o
  digest dela, o segredo e o arquivo `allowed_signers`, com o `StateDirectory=` para o piso e um fetch sem
  `--prune-tags`.
- O relatório do ritmo, `kg_validate.py --rituals QUANDO [--runs ARQ]... [--grace PT30M]`: fora do veredito, como o
  `--due`, ele lista por `owner` cada ritual (um nó com `x_ritual`) com falha aberta, nunca executado, atrasado (pela
  cadência ou pelo calendário), só por evento ou em dia, com a última execução e a próxima. `QUANDO` é uma data ou um
  instante RFC 3339. Ele lê o grafo (o `verified_at`, que tem precisão de dia, e as execuções `evidence` com
  `TRACES_TO` para o ritual) e, com `--runs`, o registro de execuções do executor: o CloudEvents de cada execução, com
  `type` igual ao `emits` e `subject` igual a `<meta.id>#<id do nó>`, e duas extensões do KG-SSOT, `kgssotoutcome`
  (`pass`, `fail` ou `error`) e `kgssotstarted` (a execução cobre a ocorrência em que começou). O registro dá a hora,
  e o ritual de hora em hora se mede com ele. Com o calendário expandido, é ele que decide o atraso (a cadência conta
  dias corridos e não sabe do fim de semana); sem ele, decide a cadência. O
  calendário só se expande com o extra novo `rituals` (`python-dateutil`, `pip install "kg-ssot[rituals]"` ou
  `tools/requirements-rituals.txt` com hash), e só depois de passar na forma do SHOULD; sem o extra, o relatório diz
  que o atraso é só pela cadência. O JSON é o novo `kg-ssot.rituals/1` (`spec/rituals.schema.json`); o
  `kg-ssot.due/1` não muda.
- `kg_gate.py --rituals-overdue [--as-of QUANDO] [--runs ARQ]... [--grace PT30M]`, desligado por padrão: reprova (rc
  1) quando um ritual passou do prazo. Ele lê o relógio, e por isso fica fora do veredito e da base, e não combina com
  `--update` nem com `--touched`; rode num job agendado.
- O contrato não muda com o relatório: o `x_ritual` segue julgado só pela forma. Os exemplos de ritual de segunda a
  sexta dos capítulos 3 e 8 passam a usar `reverify_every: P3D`, o maior intervalo entre duas execuções (de sexta a
  segunda), como o capítulo 3 o define.

## [4.54.0] - 2026-11-17

Contrato v4.24, só SHOULD: nada que passava reprova, e nenhum veredito MUST muda. O que muda para o
adotante: a política de áreas do `kg-mcp` e do `kg_gate.py --classification-floor`, em que a política com `levels` que
deixa uma área compartilhada fora de `ceilings` passa a ser inválida. Dê teto a cada área compartilhada antes de
atualizar.

- Contrato v4.24: o perfil canônico `x_downgrade`, só no `meta` e julgado só quando presente e só pela forma: a trilha
  dos rebaixamentos de nível do grafo inteiro, uma lista não vazia de registros com `from` e `to` (níveis), `reason`,
  `approved_by` e `ref` (texto não vazio) e `date` (uma data do calendário). Fora da forma, alerta como `form.type`,
  `form.range`, `form.required` ou `form.pattern` em `meta.x_downgrade` e nas chaves dele; no nó, como
  `form.misplaced.node.x_downgrade`. Os dois leitores dão o mesmo veredito; a suíte vai de 597 a 621 casos
  (`latest/form/downgrade/`).
- `kg_gate.py --classification-downgrade --area-policy ARQ`, desligado por padrão, nos dois modos, com ou sem o piso e
  a conferência de citação: reprova (rc 1) a queda do nível de um grafo frente à base sem a trilha dela. É o desenho
  escolhido para a lacuna "The level is declared, not checked": baixar o rótulo é um ato com motivo, com uma segunda
  pessoa e com referência. A base é a do `--touched` (contra o índice do git) ou, no modo da catraca, `--base REF` (o
  ancestral comum de `REF` e `HEAD`, contra o checkout). O grafo alterado é pareado com a base pelo caminho, pelo
  `meta.id` e pelo rename que o git detecta com a quebra de reescrita (`-B -M`, que conta o grafo movido por cima de um
  caminho que existia); o nível da base é o maior entre os pares. O grafo apagado e recriado com outro caminho e outro
  `meta.id`, diluído abaixo da semelhança do git, não pareia (declarado, para o detector de conteúdo). Na queda, o último registro de `meta.x_downgrade` tem de registrá-la (`from` e `to`
  iguais aos dois níveis, os textos não vazios, `date` do calendário) e vir depois da trilha da base, que fica como
  era, e o `approved_by` não pode nomear, pelo e-mail ou pelo nome e sem distinguir caixa, o autor ou o committer de
  commit que mudou o nível desde a base, nem quem vai commitar. O nível desconhecido agora reprova;
  o desconhecido na base conta como o mais alto. A saída nomeia o arquivo e os níveis, nunca o motivo, o aprovador ou a
  referência. Sem base, sem `--area-policy`, com `--update`, `--base` com `--touched` e `--base` sozinho são entrada
  quebrada (rc 2). O gate não autentica o aprovador: a trava é o review do pull request, com a branch protection e o
  `CODEOWNERS` (manual, capítulo 6, passo 7). O que fica fora: o grafo que nasce com o rótulo baixo, ou copiado para
  outro repositório, não tem base para comparar (a lacuna "A level that starts too low is not checked"); o detector de
  conteúdo vem depois.
- **A identidade do contrato no seu gate muda.** O schema SHOULD muda, então o gate imprime o aviso `· identidade` na
  primeira rodada depois da atualização e passa, salvo com `--strict-identity`; o `kg_gate.py --update` grava a
  identidade nova. O grafo que já leva um `x_downgrade` fora da forma, ou no nó, vê dívida SHOULD nova e reprova na
  catraca: corrija a forma, ou aceite-a como linha de base com o motivo, `python3 -I -B vendor/kg-ssot/tools/kg_gate.py
  --update --accept-regression "contract v4.24: the downgrade trail, debt that already existed"`. O grafo sem a chave
  não vê nada novo.

- `kg_trace.py` (e por isso o `kg_gate.py --sources` e o `--classification-cites`, que usam o mesmo resolvedor): o trace e
  o `provenance.source` passam a ser lidos sem os `<>` em volta (o delimitador de URI do apêndice C da RFC 3986) e sem o
  prefixo `kg-node://` do esquema do contrato, e o caminho para no `?` (a query), como já parava no `#` e no `:`.
  `<docs/a.md>` e `docs/a.md?plain=1` resolvem, onde antes eram `not_path` e ficavam sem julgamento, e
  `kg-node://docs/a.kg.yaml#N` (também `kg-node:///…`) resolve, onde antes era `absolute`; `<https://…>` é `absolute`.
  **Uma conferência mais apertada:** as mesmas formas nomeando um arquivo que não existe (`<docs/gone.md>`,
  `docs/gone.md?x`) eram `not_path` (rc 0) e passam a `missing` (rc 1, `integrity.trace-target-missing`), e também
  `kg-node://docs/gone.md` e `kg-node:///docs/gone.md`, que eram `absolute` (rc 0). A saída do
  `kg_trace.py check` neste repositório e no corpus do framework é igual byte a byte antes e depois. O alvo que só
  resolve normalizando (`docs//x`) segue sem ser lido.

- `kg_gate.py --classification-cites --area-policy ARQ`, desligado por padrão, com ou sem o `--classification-floor`:
  reprova (rc 1) o grafo que cita, num campo estruturado, um grafo rastreado de nível maior que o dele, pela ordem dos
  `levels` da política. É o desenho escolhido para a lacuna "Não há redação nó a nó": o nó mais sensível que o grafo
  vai para um grafo próprio, e o grafo de nível menor não pode apontar para ele. Os campos lidos são as duas
  pontas das `external_edges`, o `trace`, o `provenance.source` e o `provenance.locator` (texto, lista ou mapa,
  qualquer `scheme`) e o `criterion` do `x_measured_under`; o valor que menciona um grafo é resolvido pelo resolvedor
  do `kg_trace.py` (uma fonte só para os dois), e a citação que resolve em mais de um lugar é julgada pelo maior nível
  entre eles. O texto livre não é lido. O maior citando o menor passa. A saída nomeia os dois arquivos e os níveis, nunca o id citado. O nível
  desconhecido de uma das pontas e o grafo que cita e não parseia reprovam (a falha fecha); o valor com a forma de caminho relativo
  que não resolve também reprova (negar por padrão), e o valor que é exatamente o caminho de um grafo do índice do git
  resolve para ele (com acento, espaço, `+` ou `@` também); todo valor lido é também varrido atrás do caminho de cada grafo do
  índice (a partir da raiz, da pasta do grafo e da pasta pai dela, sem distinção de caixa), com fronteira de caminho (a
  regra de uma varredura de segredos), e cada grafo achado é julgado pelo nível, a citação a uma revisão antiga pelo
  nível de hoje. A varredura nunca tira a falha fechada, salvo quando o valor inteiro, sem a pontuação de fronteira das
  pontas, é exatamente um grafo do índice (o caminho com ponto final). A prosa que não nomeia grafo, o valor que nomeia
  só o próprio grafo, toda URL, o caminho absoluto (o do Windows inclusive) e o marcador `private-cite:` são contados e
  não julgados. Com `--touched`, só o par com uma ponta alterada, lido do índice. O
  `--area-policy` passa a valer com qualquer das duas opções, e o vazio é entrada quebrada (rc 2). Não combina com
  `--update`. Sem a opção, nada muda. O capítulo 5 a documenta ("Citação entre níveis"), e o capítulo 6 ganha o passo
  "Separar o nó sensível"; a lacuna vira "Não há rótulo por nó, por desenho", com o que fica de fora (o nó rotulado
  dentro de um grafo menor, o texto livre, a citação para outro repositório). Nenhuma mudança de contrato.

- Política de áreas: com `levels`, toda área compartilhada tem teto (negar por padrão). A canônica e cada grupo (e por
  isso toda área que um papel lê) têm de ser chave de `ceilings`; a política que deixa uma de fora é inválida, com
  `ceilings: with levels, every shared area has a ceiling; without one: ÁREAS`, que nomeia cada área sem teto, em
  ordem alfabética. Antes, essa área não era julgada e servia todo nível a quem a lia, inclusive o nível desconhecido e
  o arquivo que não parseia. **Mudança de comportamento:** uma política que carregava na 4.53.0 pode agora ser
  recusada. O `kg-mcp` não sobe com ela (rc 2, `--area-policy não carregou`), o que já está de pé fecha na releitura
  seguinte (nenhuma área compartilhada é servida até o arquivo ser corrigido, e ninguém grava se o último arquivo
  válido tinha `roles`), e o `kg_gate.py --classification-floor` para com `GATE QUEBRADO` (rc 2) antes de julgar
  qualquer grafo. Isso vale mesmo para quem usa a política só no piso do gate e nunca sobe o `kg-mcp`. O que fazer: dar
  teto a cada área compartilhada; para a área que deve servir todo nível conhecido, use o último de `levels` (o nível
  desconhecido passa a ficar escondido ali também). O `kg-mcp` também se recusa, fora do leitor, a servir área
  compartilhada sem teto numa política com `levels`. A política sem `levels` (sem classificação) e a área própria da identidade não mudam. A lacuna "A área
  sem teto serve todo nível" sai da lista do capítulo 6, e os capítulos 5 e 6 dizem a regra e a mensagem.

- A política de áreas fixada por digest: `--area-policy-digest sha256:HEX|@ARQ`, nova e opcional no `kg_gate.py` (com
  `--area-policy`) e no `kg_mcp.py` (com `--area-policy`), e `python3 -I tools/kg_policy.py digest ARQ`, que imprime o
  digest de uma política (rc 0) ou por que ela é inválida (rc 2). O digest é o SHA-256 do JSON canônico da política
  como o leitor a vê: a formatação, a ordem das chaves, a ordem e a repetição dos membros de um grupo, do `read` de um
  papel e dos papéis de um membro, e a caixa de um e-mail não o mudam; a ordem de `levels`, um teto, um membro, um
  papel e o `default_level` mudam. Fixe o mesmo valor, literal ou num arquivo commitado lido com `@ARQ`, nas duas
  pontas: a política com outro digest para o gate com `GATE QUEBRADO` (rc 2) antes de julgar qualquer grafo, sem
  digest na mensagem (um log de CI pode ser público), impede o `kg-mcp` de subir (rc 2) e, trocada com o servidor de
  pé, fecha a leitura como a política inválida quando o carimbo do arquivo muda. As duas pontas têm de rodar a mesma
  release. Com o pacote, o comando é `python3 -m kg_ssot.kg_policy digest ARQ`. A marca de ordem de bytes do UTF-8 no
  `@ARQ` é aceita, e o arquivo em UTF-16 é recusado com uma dica. O valor
  malformado e a opção sem `--area-policy` são entrada quebrada (rc 2). Sem a opção, nada muda. A lacuna "Nada confere
  que o gate e o servidor leem a mesma política" sai da lista do capítulo 6, que passa a recomendar fixar; quem não
  passa a opção continua sem conferência.

- O manual ganha um guia de ponta a ponta da classificação de sensibilidade, no capítulo 6 ("Classificar por
  sensibilidade, de ponta a ponta"): escolher os níveis, marcar `x_classification`, escrever uma política de áreas com
  tetos e papéis, ligar o `kg_gate.py --classification-floor` no CI e servir pelo `kg-mcp --area-policy` com o mesmo
  arquivo. Ele diz o que o pacote de auditoria não faz (o `kg_audit.py` não lê nível nem audiência) e lista as lacunas
  levantadas contra esta release, cada uma marcada como medida ou declarada: o nível declarado e nunca conferido contra
  o conteúdo, sem redação nó a nó, o texto livre que não é cortado, nada que confira que o gate e o servidor leem a
  mesma política nem que o piso fica acima do teto, o caminho excluído que o piso não julga, o grafo que entra e sai de
  uma branch e fica no histórico, o teto aplicado só no perfil atrás de proxy, a área própria sem teto, o histórico que
  lista uma versão mais sensível e o
  teto de papel que outra concessão anula. O capítulo 5 deixa de marcar os papéis como não lançados: saíram na 4.50.0.
  Nenhuma ferramenta muda.

- O guia de ponta a ponta do capítulo 6 fecha o desenho da classificação com duas partes novas. "Quem lê por onde"
  declara a regra: quem não é dev lê só pelo `kg-mcp` por HTTP atrás de um proxy que autentica, com a identidade posta
  pelo proxy a partir de um e-mail verificado, nunca pelo cliente; as ferramentas de linha de comando (`kg_query.py`,
  `kg_trace.py`, `kg_diff.py`, `kg_prov_export.py`), o pacote de auditoria (`kg_audit.py`) e o `kg-mcp` por stdio ou
  com um armazém único são só para dev, fora do alcance do papel de negócio. Um teto para essas ferramentas é melhoria
  posterior, puxada por demanda. "Fora da primeira versão" lista três escolhas deixadas de fora, cada uma com o que a
  reabre: o rótulo por nó (uma medição refeita que cumpra as duas condições registradas antes dela), a negação por
  pessoa e a precedência entre papéis (o primeiro adotante que precisar) e a finalidade do tratamento na lei de
  proteção de dados (uma pergunta própria em aberto, com base na retenção que o contrato já tem e o limite de que o
  histórico do git guarda toda versão). Nenhuma ferramenta muda.

- `kg_vendor.py update --verify-attestation` agora separa o verificador do Sigstore que não subiu da release que não
  verificou. Quando o `gh attestation verify` falha com `no valid Sigstore verifiers could be initialized` ou
  `error creating Sigstore verifier` (não conseguiu gravar o cache TUF, como num sandbox com a pasta pessoal só de
  leitura), a mensagem diz que a conferência não rodou, que isso não diz nada sobre a release, e manda definir
  `XDG_CACHE_HOME` para uma pasta gravável e rodar de novo. Segue rc 2, e o vendor fica intocado; qualquer outra falha
  mantém a mensagem antiga.

## [4.53.0] - 2026-11-16

Sem mudança no contrato: nenhum veredito MUST ou SHOULD muda.

- O `kg_audit.py` falha fechado no grafo que reprova no MUST do contrato. Antes, ele montava o pacote sem validar o
  grafo e só reconhecia evidência por arestas `SUPPORTS` ou `TRACES_TO`: uma aresta com `edge_type` fora do enum
  (`ANSWERS`, ou um `SUPPORT` truncado) fazia a evidência sumir do pacote, mostrava a lacuna falsa
  `no-confirmed-evidence` e saía com rc 0. Agora ele confere os grafos que o pacote lê (os com
  `x_questionnaire`, as respostas que o `DEPENDS_ON` puxa e os grafos com aresta que os toca) com o leitor de referência,
  inclusive a ponta externa quando o grafo dela foi carregado; o grafo sem relação com o pacote não o bloqueia, e o grafo que parseia mas reprova no MUST é entrada
  quebrada: rc 2, nenhum pacote e uma linha por grafo no stderr, com os códigos. Isso muda comportamento documentado: a
  evidência confirmada cujo `verified_at` não é data saía como a lacuna `evidence-unstamped`, e agora para o pacote,
  porque esse `verified_at` já reprova no MUST. O grafo que não parseia segue em `unreadable`, com rc 1. O
  `kg_query.load` ganha `keep_texts`, que guarda o texto de cada grafo lido.

- O perfil `gate` do vendor passa a levar o `tools/kg_vocab.py` (19 arquivos): a conferência de códigos da casa de um
  repositório que adota o Onion o importa, e o adotante que vendoriza só o perfil `gate` saía com exit 1 sem ele. As
  dependências dele (`kg_i18n`, `kg_query`, `kg_validate`) já estavam no perfil. Nenhum veredito muda.

## [4.52.0] - 2026-11-15

Contrato v4.23, só SHOULD: nada que passava reprova, e nenhum veredito MUST muda.

- Contrato v4.23: o prazo de expurgo do grafo inteiro, no `meta`, julgado só quando presente e só pela forma, nunca
  pelo vencimento. `x_dispose_by` é uma data do calendário (`AAAA-MM-DD`), com nome de ação porque *retain* quer dizer
  guarda mínima; `x_dispose_basis` é a base, num texto não vazio; `x_hold` suspende o descarte, um mapa com `reason` e
  `until`. Fora da forma alertam como `form.pattern`, `form.type` ou `form.required` no `meta`; no nó, como
  `form.misplaced.node.<chave>`, como o `x_classification`. A descrição de `provenance.method` ganha a regra do
  subagente: o que um subagente da sessão fez é do autor, com a classe do ato, e `testimony` fica para parte externa.
  Os dois leitores dão o mesmo veredito; a suíte vai de 570 a 597 casos.
- `kg_validate.py --due` lista o expurgo vencido (`dispose`), o suspenso por um `x_hold` vigente (`dispose_held`) e, num
  grafo com `x_dispose_by`, todo nó com `retain_for` como conflito a decidir pelo dono (`dispose_conflict`), sem calcular
  qual prevalece. O vencimento abre o procedimento de descarte; nenhuma ferramenta apaga nada. As três listas só saem
  com conteúdo, então a versão do `kg-ssot.due/1` não muda e o relatório de um grafo sem o perfil sai igual ao de antes.
  O prazo que não é data sai em `dispose_malformed`, e o `x_hold` cujo `until` não se lê é nomeado na entrada
  (`hold_unreadable`). O relatório que traz as listas novas não vale no schema da 4.51 (o topo é fechado): quem valida
  o relatório traz o `spec/due.schema.json` novo. O `days_late` 0 passa a sair como `(na data)`, não `(hoje)`.
- `kg_gate.py --classification-floor NÍVEL --area-policy ARQ`, opcional, nos dois modos: reprova o grafo medido (com
  `--touched`, o grafo alterado) cujo `meta.x_classification` está no nível ou acima, pela ordem de `levels` do arquivo
  de política do kg-mcp. Lê todo `.kg.yaml` e `.kg.json` rastreado, com as fixtures, o `docs/materials/` e o vendor;
  só o `--exclude` explícito tira um caminho, e o valor vazio é entrada quebrada. O grafo sem a chave tem o `default_level` da política; o nível desconhecido reprova. A política
  ausente, ilegível ou inválida, a sem `levels` e o nível que ela não tem são entrada quebrada (rc 2).
- `tools/kg_policy.py`: o leitor puro da política de áreas do kg-mcp, que o `kg_mcp.py` e o gate compartilham; entra no
  perfil `gate`. O `kg_mcp.py` se comporta igual.
- Manual: o procedimento de descarte com registro agregado, o limite do histórico do git, a receita de pre-commit com
  `--touched` e o limite de que no CI o gate barra o merge, não a entrada do dado.

## [4.51.0] - 2026-11-12

Contrato v4.22, só SHOULD: nada que passava reprova, e nenhum veredito MUST muda. Um grafo público que citava um nó de
um repositório privado vazava o nome e o caminho desse repositório, e às vezes um hash de conteúdo adivinhável; no
primeiro adotante, 202 nós citam repositório privado em `provenance.source`, `locator`, `trace`, `verified_against`, no
detalhe do `method` e na prosa.

- Contrato v4.22: o marcador `private-cite:<id>`. O repositório privado vira `private-cite:` e um id aleatório de pelo
  menos 128 bits, um por citação, em base64url de 22 a 43 caracteres. A resolução do id para repositório, commit e
  caminho mora numa tabela dentro do repositório privado de quem é dono da citação, nunca no grafo. O
  `provenance.node_sha256` fica fora (sem opt-in salgado nesta versão), e o locator real também. O marcador vale em
  `provenance.source`, `provenance.locator`, `trace`, `verified_against` e no detalhe do `provenance.method`; na prosa,
  troca-se só o nome do repositório por ele. O `provenance.source` que começa com `private-cite:` e está fora da forma
  alerta como `form.pattern.node.provenance.source`, com uma dica própria; a forma só é julgada ali. Os dois leitores dão
  o mesmo veredito; a suíte vai de 555 a 570 casos.
- `kg_trace.py`: o `provenance.source` ou o `trace` que é o marcador na forma é uma citação declarada não conferível. Nunca é
  lido, nunca conta como ausente e nunca vai à rede; a saída JSON o conta em `schemes.private_cite` e
  `skipped.private_cite`, só quando acima de 0, para a saída sem ele continuar válida no schema da 4.50. O locator de uma
  fonte privada não é julgado contra o `trace`. O `kg_trace.py private-cite-id` imprime um marcador novo
  (`secrets.token_urlsafe(16)`); a forma não prova aleatoriedade nem unicidade, então o id vem dele. O
  `kg_gate.py --sources` não reprova por ele. O valor que começa com `private-cite:` e está fora da forma é conferido como
  fonte ou trace comum e conta como ausente. No `trace`, e só ali, o marcador pode levar o fragmento do nó
  (`private-cite:<id>#D_PLANO_1112`, da troca só do nome do repositório em `repo#D_PLANO_1112`), contado como citação
  privada. Depois do `#` só vai o id do nó, na forma de id do contrato; o caminho, o commit e o nome de arquivo
  ficam na tabela privada. Um trace cujo fragmento traz `/`, `.`, `:`, `#`, `@` ou espaço conta como ausente, de forma ruidosa. Um hash de commit sozinho ou uma palavra solta é id válido e não se distingue, então o id do nó depois do `#` é público: ele não deve nomear assunto, arquivo, caminho ou commit privado.
- `kg_gate.py --private-repos ARQ`, opcional, nos dois modos: o grafo não sabe que um repositório é privado, então o dono
  lista um padrão por linha num arquivo privado (o prefixo de URL, `owner/repo` ou `repo@`; `#` começa um comentário só no
  início da linha, e o padrão com espaço ou `#` no meio dá rc 2, pelo número da linha). Cada valor de texto e cada chave
  de mapeamento dos grafos medidos (o meta, cada campo do nó em qualquer profundidade, as arestas) que cita um padrão sem
  o marcador reprova (rc 1), depois de decodificar o `%xx` e levar a NFC, nomeado por grafo, nó e campo, nunca pelo
  padrão nem pelo valor; a chave, o id de nó ou o caminho do grafo que contém um padrão sai mascarado. O arquivo que não
  se lê ou sem padrão dá rc 2. O padrão com caractere de formatação invisível (Cf do Unicode)
  também dá rc 2. Não cobertos: largura cheia, espaço de largura zero, barra invertida, o nome quebrado num bloco
  dobrado, a dupla codificação (o `%xx` é decodificado uma vez só), os sósias de caractere e o comentário YAML de grafo
  que parseia; não lidos: o `.kg.json` e, por padrão, as fixtures,
  `docs/materials/` e o vendor. A regra está escrita no capítulo 5 do manual, para outras ferramentas a portarem.
- Uma bancada de 24 mutantes, um por regra, todos mortos, nos dois leitores onde a regra é do schema.

## [4.50.0] - 2026-11-12

Sem mudança no contrato (segue o v4.21), e nenhum veredito do contrato muda. O que muda para o adotante: a política de
áreas do `kg-mcp`, em que a chave repetida ou o arquivo acima de 1 MiB passam a invalidar a política; e o
`kg_gate.py --touched`, que deixa de contar como toque a troca do `kg_migrate.py methods`.

- `kg-mcp`: papéis na política de áreas, com teto por papel (item 1 da peça 1 do Company Brain). Duas chaves opcionais
  no `--area-policy`: `roles` dá a cada papel `read` (as áreas compartilhadas que lê), `write` (só `[]` ou `["own"]`, a
  própria área da identidade: restringe ou declara, e nunca amplia a gravação) e `ceilings` (um teto para uma área que o
  papel lê, igual ou abaixo do teto da área); `members` dá papéis a um e-mail ou a todos os membros de um grupo. O
  acesso de uma pessoa é a união das concessões, e um grupo vale como um papel que lê a área com o teto da área. Quando
  duas concessões dão tetos diferentes à mesma área, vale o maior, nunca acima do teto da área. Só com papéis
  `write: []`, o `kg_write` e o `kg_delete` saem da lista de ferramentas e a própria área não é criada. As cinco
  ferramentas de leitura aplicam o teto de cada pessoa, com a mesma resposta do grafo que não existe. Papel malformado
  (sem área, nível desconhecido, teto acima do da área, papel que não existe, tipo errado) invalida a política, que fecha
  a leitura como antes (também chave repetida no mesmo objeto e arquivo maior que 1 MiB); enquanto ela está fechada,
  ninguém grava se a última política válida tinha `roles`. Na carga, o stderr nomeia cada membro para quem outra
  concessão anula um teto de papel (pelo e-mail, dado pessoal no log do operador). Sem `roles`, os vereditos são os da
  4.49.0 menos um: a chave repetida no mesmo objeto e o arquivo maior que 1 MiB passam a invalidar também a política
  sem papéis. O servidor não sobe com ela, e o que já está de pé fecha na recarga: confira a política antes de
  atualizar. Sem mudança de contrato.
- `kg_gate.py --touched`: a classe de `provenance.method` trocada entre um apelido em português e a sua classe
  canônica em inglês (`medição`/`measurement`, `leitura`/`reading`, `juízes`/`judges`, `derivado`/`derived`,
  `testemunho`/`testimony`), com o detalhe depois de `: ` igual byte a byte, não toca mais o nó, como o carimbo de
  frescor não toca. Um lote do `kg_migrate.py methods apply` medido num corpus grande trocou 5.327 apelidos e reprovou
  por 718 dívidas antigas que ele não criou. Qualquer outra mudança segue tocando o nó, no method também: outro
  detalhe, outra classe canônica, mudança de caixa, de acento ou de espaço, ou a provenance que entra ou sai. O mapa
  dos apelidos mora agora no `kg_validate.py`, que as duas ferramentas leem. O `kg_migrate.py methods apply
  --manifest-out ARQ.tsv` grava `graph`, `id`, `old` e `new` de cada troca gravada, o recibo para o pull request. Sem
  mudança de contrato.
- Docs: num sandbox com o cache do usuário (o `.cache` na pasta pessoal) só de leitura, rode o `kg_vendor.py update --verify-attestation` com o
  `XDG_CACHE_HOME` apontando para um diretório gravável (ADOPTING e capítulo 6 do manual).

### Adicionado

- `kg_capture.py cloudevents`, no adaptador de captura do mantenedor, que não viaja na release: lê CloudEvents 1.0 em
  JSON estruturado (um objeto, um array ou JSON Lines, UTF-8 com ou sem BOM, até 64 MiB, de um arquivo ou de `-`, a
  entrada padrão) e escreve PROV-JSON para o `kg_capture.py prov`, que continua sendo o passo que propõe os nós. Cada
  evento vira a atividade `ce:<source>#<id>`, com o `type` como `prov:type` e `prov:label` e o `time` como
  `prov:startTime`; ela usou o `source`, o `subject` e o `dataschema`, quando vêm.
  - Identidade: o mesmo par cru (`source`, `id`) no lote vira uma atividade só (vale o primeiro), e o stderr dá a
    contagem e, quando o repetido diverge em `type`, `time`, `subject` ou num valor de `--fields`, o par e o que
    diverge. Nos ids, `%`, `#`, `|`, `~` e os caracteres de controle saem em percent-encoding (a quebra de linha vira
    `%0A`), para que partes diferentes nunca deem o mesmo id (o `dataschema` também). O userinfo, a query e o fragmento
    saem do `source`, e então o id leva o sufixo `~<8 hex>`, um HMAC-SHA256 do `source` cru, para que fontes que só
    diferem no que saiu fiquem separadas. No rótulo, os caracteres de controle viram espaço.
  - A chave do HMAC é local: `--key-file ARQ` (que vence) ou `KG_CAPTURE_KEY`, com pelo menos 32 bytes depois de tirar
    os espaços das pontas e 16 bytes distintos (o erro cita o mínimo, nunca a chave; o mínimo é de tamanho e de
    variedade, não de entropia: gere a chave com `secrets`, não a digite), guardada por quem roda a captura, fora do
    grafo e do repositório. O `--key-file` tem de ser arquivo regular (um symlink é recusado, sem ser seguido, e o
    aberto tem de ser o mesmo que se conferiu, então um FIFO posto no lugar não trava), de até 4 KiB, fora da árvore git
    do diretório de trabalho (a trava recusa só arquivo dentro da árvore git do diretório de trabalho; um arquivo de
    outro repositório ou um hardlink passam), e avisa quando o grupo ou outros podem lê-lo; um hash curto sem sal
    devolveria por dicionário a senha fraca ou a query curta. Sem chave, um lote em que algum `source` precisa de
    limpeza é recusado (rc 2, falha fechada); sem nenhum `source` assim, a chave não é exigida. A mesma chave dá a mesma
    proposta; trocar ou perder a chave muda o sufixo, e com ele os ids das próximas capturas dessas fontes.
  - A minimização de dados cobre só o `data`: entram só os campos de primeiro nível citados em `--fields` (nenhum, por
    padrão; o ponto é parte do nome, não caminho aninhado), e só valor escalar (até 60 caracteres); um objeto ou uma
    lista vira `<objeto omitido>` ou `<lista omitida>`. O corpo bruto, o `data_base64` e os atributos de extensão
    nunca entram; `source`, `id`, `type`, `subject` e `dataschema` entram como vêm.
  - Recusam o lote inteiro (rc 2), nomeando cada evento: falta de `specversion` "1.0", `id`, `source` ou `type`;
    `source` que não é URI-reference (o valor não é repetido); `subject`, `dataschema` ou `time` que não é texto não
    vazio; `time` fora da forma do RFC 3339 ou impossível no calendário (o segundo 60 vale; o segundo 60 e o minuto do
    offset são conferidos só pela faixa que o `datetime.fromisoformat` aceita, sem tabela de segundos bissextos); lote
    vazio. O teto de 64 MiB é conferido com `stat` antes de ler um arquivo regular, e a entrada padrão ou uma FIFO é
    lida até o teto mais um byte e recusada acima disso.
  - As propostas seguem as regras seladas: nascem `open`, com o method `derived: runtime capture`, e o rótulo diz o
    tipo do evento e a fonte. Uma bancada de 64 mutantes, um por regra, todos mortos; o da lista sem recuo precisa do
    radar no checkout.
- `kg_capture.py prov` escreve as listas com recuo (`nodes:` / `  - id:`), a forma que o radar lê; o rótulo que não
  cabe guarda o nome da atividade e corta o id comprido pelo meio, guardando a cauda, e dois passos com ids parecidos
  deixam de ter o mesmo rótulo. Texto que não é UTF-8 válido (um surrogate solto) dá rc 2 em todos os subcomandos, em
  vez de traceback ou arquivo vazio, e o `--out` sai em UTF-8 com fim de linha LF em todo sistema.

## [4.49.0] - 2026-11-11

Contratos v4.20 e v4.21, só SHOULD: nenhum grafo que passava reprova.

### Contrato v4.21

O plano do vocabulário de `provenance.method`, acordado com o primeiro adotante e com o repositório de curadoria dele.
Dois avisos novos, os mesmos códigos nos dois leitores (Python e JavaScript), e 17 casos novos na suíte (555 em
`latest/`).

- A classe de `provenance.method` em português (`medição`, `leitura`, `juízes`, `derivado`, `testemunho`) segue
  passando, e agora alerta como `form.deprecated.node.provenance.method`: escreva a classe em inglês (`measurement`,
  `reading`, `judges`, `derived`, `testimony`). `form.deprecated` é um tipo novo de código de forma: no JSON Schema, um
  `not` com a forma do apelido e a palavra `deprecated` do vocabulário de metadados do 2020-12, que só anota. O valor que
  já falha a forma (aspa embutida, classe fora da lista, sem `: <detalhe>`) fica só com
  `form.pattern.node.provenance.method`, sem um segundo aviso, e `testemunho` segue valendo como `testimony` para
  `integrity.testimony-in-prod`. O apelido sai no v5, nunca antes de 2027-03-31, e só quando a medida no primeiro
  adotante e no repositório de curadoria dele der zero.
- Proveniência sempre: o nó `evidence` sem `provenance`, em qualquer status exceto `unverifiable`, e a `decision` `done`
  sem `provenance` alertam como `form.required.node.provenance`, o código que o MUST já dá ao nó `confirmed` ou `PROD`.
  O campo é o mesmo, o conserto é o mesmo, e o código fica igual quando o v5 promover a regra. O MUST não muda. No nó em que o MUST já acusa esse
  código, o leitor não o repete como aviso; em outro nó do mesmo documento o aviso segue valendo, porque a deduplicação
  é por ocorrência (código e caminho), e pagar a dívida MUST não aparece como dívida SHOULD nova.
- Os fixtures da suíte que não tratam do apelido passam a escrever a classe em inglês (293 arquivos, só a linha do
  `method` muda), e 45 fixtures ganharam uma `provenance`, para cada caso seguir testando o que testava. Os cinco casos do apelido agora são `warn-method-alias-*`.
- O `kg_migrate.py plan` grava a classe em inglês quando o perfil ainda nomeia a em português (`class:
  leitura` vira `reading: <detalhe>`): a proposta com o apelido levaria o aviso novo e iria para revisão.
- A dívida nova, medida com o `kg_validate` nos grafos `.kg.yaml` que o gate mede: neste repositório (37 grafos), o
  apelido em 0 grafos e 0 ocorrências (os 1230 apelidos foram para a classe em inglês com o
  `kg_migrate.py methods apply`), e a proveniência sempre em 10 grafos e 102 nós (98 `evidence`, 4 `decision`
  `done`); no primeiro adotante, na versão que este repositório fixa (239
  grafos), o apelido em 205 grafos e 5318 ocorrências, e a proveniência sempre em 60 grafos e 157 nós (42 `evidence`,
  115 `decision` `done`); no repositório de curadoria dele (75 grafos), o apelido em 41
  grafos e 433 ocorrências, e a proveniência sempre em 29 grafos e 97 nós (83 `evidence`, 14 `decision` `done`). Nenhum
  outro código muda nos três, e nenhum veredito MUST muda.
- **O seu gate vê dívida nova.** Quando os seus grafos os têm, os dois são códigos novos de dívida SHOULD, e o
  `kg_gate.py` reprova depois da atualização, com linha de base por grafo ou por nó (`--granularity node`). Aceite-os como linha de base, com o motivo,
  o que mantém a catraca contra o crescimento: `python3 -I -B vendor/kg-ssot/tools/kg_gate.py --update
  --accept-regression "contrato v4.21: o apelido em português do method e a proveniência sempre, dívida que já
  existia"`, ou o equivalente do seu gate. Para pagar o apelido em vez disso, o
  `kg_migrate.py methods apply` o troca pela classe em inglês. Rebaixar um nó sem lhe dar fonte (a `evidence`
  `confirmed` para `open`, a `decision` `done` fora de PROD) troca o MUST por este SHOULD no mesmo nó e pede
  `--accept-regression`; o caminho das dicas (`unverifiable`, ou a fonte da decisão como `testimony`) passa limpo.

### Contrato v4.20 e o resto

- Contrato: o perfil canônico `x_classification`, só no `meta` e julgado só quando presente. É o nível de sensibilidade
  do grafo inteiro, em texto com a forma de slug (minúsculas, dígitos e hífen), como `confidential`. Fora dessa forma
  alerta como `form.pattern.meta.x_classification`, e o valor que não é texto como `form.type.meta.x_classification`.
  Os níveis e a ordem deles são da organização e moram na política do servidor, não no grafo; o TLP 2.0 da FIRST é um
  exemplo de mapeamento no manual, não o padrão. No nó, `x_classification` alerta como
  `form.misplaced.node.x_classification`, um tipo novo de código de forma: a unidade é o grafo, e o nó mais sensível que
  o grafo vai para um grafo próprio. Os dois leitores emitem os mesmos códigos, e a suíte ganha 14 casos (538).
- `kg-mcp`: o teto por área. A política de áreas ganha três chaves opcionais que vêm juntas: `levels` (os níveis em
  ordem), `ceilings` (cada área compartilhada para o nível mais alto dela) e `default_level` (o nível do grafo sem
  `x_classification`). Numa área com teto, o grafo acima dele, ou com um nível que `levels` não conhece, sai do
  `kg_list`, do `kg_get` (com `ref` também, em que a versão atual e a pedida são julgadas), do `kg_history`, do
  `kg_query` e do `kg_terms`, e responde como o grafo que não existe; as arestas e os ponteiros para ele saem pelo corte
  do filtro por área. A própria área da identidade não tem teto, e sem `ceilings` nada muda. O rótulo é marcação que a
  política faz valer, não controle de acesso nó a nó, e o histórico do git ainda guarda o nó que foi movido para outro
  arquivo.
- `kg_gate.py --sources`: o gate roda também a conferência de fonte do `kg_trace.py check --strict-sources` sobre os
  grafos `.kg.yaml` que mede, com os excludes dele, e reprova (rc 1) quando um `sha256` ou `node_sha256` citado não
  confere, um locator lido pelo `scheme` não acha o trecho, ou o arquivo citado sumiu do git. Com `--touched`, só os
  grafos alterados e os nós cuja fonte citada mudou. Sem rede: a fonte que é URL conta como não conferida. Vem
  desligado, então nada muda para o adotante que não liga.
- Correção de segurança no `kg_trace.py`: dentro de um repositório git, o `provenance.source` só é lido pelo índice.
  Antes, um nó podia nomear `.git/config/.` (onde o `actions/checkout` guarda o token), um arquivo criado no CI ou um
  arquivo rastreado que o CI reescreveu, e um locator `quote` virava um sim ou não no log. Agora o que se lê é o blob do
  índice, nunca o disco, e a fonte que não está no índice é ausente, exista ou não o arquivo no disco, sem olhar o
  histórico. O caminho com segmento `.git` em qualquer caixa, ou com segmento `.` ou `..`, conta em `outside_root`, e o
  arquivo de um submódulo não baixado, ou o link rastreado que sai da raiz ou aponta para dentro do `.git`, conta em
  `schemes.skipped.untracked`; nenhum deles é lido, e o mesmo vale para o locator JSON alcançado pelo `trace:`. A chave
  `untracked` só aparece quando passa de 0, então a saída sem nenhum segue válida no schema da 4.48. O que um uso local
  pode ver mudar: a fonte citada que ainda não passou por `git add` agora conta como ausente (rc 4 com
  `--strict-sources`; antes, era lida do disco), o arquivo gerado ou ignorado conta como ausente também (deixe esses grafos
  de fora com `--exclude`), e o arquivo editado sem `git add` é julgado pela versão do índice, o que vale também para os
  pins que o `kg_query --revisit` compara. Medido com o `kg_trace check` da 4.48.0 contra este, com e sem
  `--strict-sources`: neste repositório, com os excludes padrão e com `--no-default-excludes` (1 fonte lida, 30 ausentes,
  5 locators JSON ausentes), e no primeiro adotante (4 locators JSON lidos), o rc e todas as contagens são os mesmos,
  porque toda fonte citada ali é rastreada e está igual no disco. A conferência lê o índice uma vez por rodada: no
  primeiro adotante, levou de 6,9 a 7,9 s, contra 6,4 a 6,8 s antes.
- `kg_migrate.py methods plan|apply`: troca o apelido em português da classe de `provenance.method` (`medição`,
  `leitura`, `juízes`, `derivado`, `testemunho`) pela canônica em inglês, pelo texto, para o grafo pagar o apelido que o contrato v4.21
  agora avisa. Só a classe muda; o detalhe depois de `: ` fica byte a byte, e os comentários e as aspas ficam. A cauda (valor
  que começa com aspa dentro do texto, classe fora da lista, sem `: ` depois da classe, maiúscula na classe) é só
  apontada. O `apply` grava sob as mesmas conferências do `keys`, e o `--confirmed-out` lista os nós `confirmed`
  tocados. Sem mudança no contrato, e nenhum veredito muda.

## [4.48.0] - 2026-11-09

Sem mudança de contrato (segue v4.19) e sem mudança de veredito. Tudo aqui só vale quando você pede.

- `kg-mcp`: o filtro por área (`--area-policy ARQUIVO`, sobre `--identity-header`). Um arquivo JSON fora da raiz diz quais
  áreas compartilhadas cada identidade lê: a canônica e os grupos de que é membro. A leitura é a união da própria área com
  essas, cujos grafos aparecem como `@<área>/<grafo>`, e só essas áreas são abertas. A aresta com uma ponta que nenhum nó
  legível resolve sai inteira de `kg_get`, `kg_list`, `kg_history`, `kg_query` e `kg_terms`, sem id, sem arquivo e sem contar,
  assim como um ponteiro a um grafo assim em `provenance`, `trace`, `verified_against`, `verified_scope` ou `reverify_on`.
  Gravar continua sendo só na própria área. Sem a opção, nada muda. Id escrito em texto livre, em campo `x_` ou em mensagem de
  commit não é filtrado.

## [4.47.0] - 2026-11-09

Sem mudança de contrato (segue o v4.19) e sem mudança de veredito. O que um consumidor pode notar: o `kg-mcp` pode reter
um texto, a saída padrão do `kg_prov_export.py` passa a levar o valor de `sealed_by` e `owner`, e os anexos da release
ganham o manifesto do vendor (`<tag>.vendor-manifest.json`). As outras novidades só valem quando pedidas.

- `kg-mcp`: a triagem do conteúdo (`tools/kg_screen.py`). Cada texto devolvido pelas ferramentas que leem conteúdo
  de usuários é triado; o texto com ocultação e instrução juntas é retido, e o que for achado sai na chave nova `kg_screen`.
  Um `pass` não cobre homóglifos, conteúdo codificado nem outras línguas.
- `kg_trace projection`: a página que declara `projection_faithful: true` tem cada bloco de prosa cobrado, e o bloco
  que não cita id de nó (nem está sob um título que cite) entra em `unanchored` (`integrity.projection-unanchored`) e
  reprova. Opcional por página; aditivo na `kg-ssot.projection/1`.
- `kg_prov_export.py` emite `prov:Agent`: `sealed_by` como `prov:wasAttributedTo` (papel `kg:SealerRole`) e `owner` como
  `prov:wasInfluencedBy` (papel `kg:OwnerRole`), cada um com a forma qualificada. O `owner` não é atribuição porque
  atribuição em PROV implica participar da geração da entidade. A saída padrão só muda nos nós com esses campos, e passa
  a levar os valores deles, como o `--full` já levava: mantenha o `sealed_by` como papel ou referência.
- `kg_vendor.py update --verify-attestation`: a árvore vendorizada tem de bater com um manifesto que a release atestou
  (`<tag>.vendor-manifest.json`, novo nos anexos da release a partir desta versão); senão, o update dá rc 2 e não toca no
  vendor. Opcional, porque pede o `gh` e a rede; o carimbo registra e o update seguinte herda.
- `kg_gate.py --touched <base>`: um modo de CI, sem linha de base, que reprova só quando um nó tocado desde o ancestral
  comum de `<base>` e `HEAD` carrega `integrity.bare-decision` ou `integrity.superseded-without-successor`. A dívida
  antiga segue aceita até alguém mexer naquele nó, e carimbar só `verified_at` ou `verified_against` não conta. Precisa do histórico do git (`fetch-depth: 0` no GitHub Actions).

## [4.46.0] - 2026-11-09

Contrato v4.19, só SHOULD: nada que passava reprova, e nenhum veredito MUST muda.

- Dois avisos novos nos dois leitores (Python e JavaScript), com 12 casos novos na suíte (524 em `latest/`):
  `integrity.bare-decision`, a decisão `done` sem `narrative` e sem aresta `SUPPORTS` chegando a ela (fechada sem dizer
  por quê nem no que se apoia), e `integrity.superseded-without-successor`, o nó `superseded` a que nenhuma aresta
  `SUPERSEDES` chega (o grafo não diz o que o substituiu). Os dois contam a aresta declarada no próprio grafo, local ou
  nas `external_edges` com `from` externo, com ou sem o corpus.
- O `kg_trace projection` lista `superseded_cited`: o id citado por uma página que resolve só em nós `superseded` ou
  `refuted` dos grafos dela. É aviso, o rc não muda, e a chave é aditiva na `kg-ssot.projection/1`.
- Seis fixtures antigos da suíte ganharam `narrative` ou um substituto, para cada um seguir testando o que testava.

## [4.45.0] - 2026-11-07

Nenhuma mudança de contrato (segue o v4.18), e nenhum veredito muda. Nada do que um leitor, o gate ou o armazém imprime muda.

- Cada artefato da release tem um SBOM em CycloneDX 1.7 JSON: o wheel e o sdist do PyPI, o tarball npm, o MCP Bundle
  e a imagem OCI. Cada `<artefato>.cdx.json` vai anexado à release do GitHub e atestado com o predicado CycloneDX
  (`gh attestation verify <artefato> --repo marciocar/kg-ssot --predicate-type https://cyclonedx.org/bom`); o SBOM da
  imagem também é atestado no registro. Ele lista as dependências que o artefato declara, lidas de dentro dele, como
  externas (`isExternal`, com a faixa declarada em `versionRange`), com a licença, a versão testada e as dependências
  transitivas do ambiente em que a suíte passou. O SBOM do bundle lista todo pacote do `uv.lock` dele, com o hash de
  cada arquivo, e o da imagem lista a imagem base pelo digest, os pacotes Debian dela, o interpretador Python e toda
  distribuição Python instalada. O pacote-fonte do Debian vai no qualificador `upstream` do purl, que é por onde um
  scanner acha o aviso do Debian, e o interpretador leva o CPE. A faixa declarada não leva purl: um purl sem versão
  casaria qualquer versão num scanner. No grype 0.121.2, o SBOM da imagem dá os mesmos 189 achados do syft, e os do
  wheel, do sdist, do npm e do bundle não dão nenhum abaixo da faixa declarada.
- O lockfile do build do leitor JavaScript sobe o `fast-uri` para a 3.1.9, dentro da faixa do ajv.
- O gerador é o `packaging/sbom/sbom.py`, só com a biblioteca padrão do Python, e viaja na release. Ele recusa o
  artefato que embute código de terceiros (`node_modules`, `site-packages`, um wheel dentro de um pacote): nenhum
  embute hoje, e a afirmação do SBOM é conferida a cada release.
- O `SECURITY.md` é novo: só a release mais recente recebe correção de segurança, o reporte vai pelo GitHub Private
  Vulnerability Reporting do repositório público (sem e-mail), com confirmação em até 7 dias, primeira avaliação em
  até 14 e correção em até 90, o escopo e a divulgação coordenada em 90 dias.
- A higiene da release reprova a release sem o `SECURITY.md` (com as cinco seções e o canal privado), sem o gerador ou
  com um workflow de publicação que não gera, não anexa ou não atesta o SBOM de cada artefato.
- O manual ganha uma seção nova, "Conferir uma release: procedência e SBOM", no capítulo 6.
- **A forma recomendada do `x_event`, não normativa** ([manual, capítulo 3](docs/manual/pt-BR/03-formato.md#registrar-um-evento-externo-forma-recomendada-não-normativa)).
  Um evento externo é um nó `evidence` cujo `x_event` usa os nomes do núcleo do CloudEvents 1.0 (`id`, `source`,
  `type`, `specversion: "1.0"` e, opcionais, `subject`, um `time` RFC 3339 entre aspas, `datacontenttype` e `dataref`).
  O coletor grava o corpo como arquivo, para o qual apontam o `provenance.source` e o `provenance.sha256`; o
  `x_received_at` fica separado do `time` e do `verified_at`; `source` + `id` é a chave de idempotência; sem assinatura
  conferida, o nó fica `open`. Com um exemplo completo que passa no `kg_validate` e no `kg_trace check`. O contrato não
  muda (segue o v4.18): com dois adotantes, ou 50 nós reais nesta forma, ela vira perfil canônico no SHOULD.
- **A forma recomendada do `x_change`, não normativa** ([manual, capítulo 3](docs/manual/pt-BR/03-formato.md#registrar-uma-mudança-planejada-forma-recomendada-não-normativa)),
  irmã do `x_event`. Uma mudança planejada num sistema, numa política ou num processo é uma `decision` cujo `x_change`
  tem `state` (`planned`, `communicated`, `applied`, `verified`, `reverted`), `target`, uma `window` RFC 3339 entre
  aspas, `rollback_plan` (um ponteiro) e, opcionais, `kind` (os tipos do ITIL 4), `ref` e `communicated_by` (a
  `evidence` com o `x_event` do aviso). Cada transição é uma `evidence` com `x_change_transition` (`to`, `at`) que faz
  `SUPPORTS` na decisão; o `verified` pede uma `measurement`, e a reversão faz `SUPERSEDES` na aplicação que desfaz.
  Quem aprovou vai no `sealed_by`, por referência, nunca por nome. O `kg_query --where x_change.state=applied` lista as
  mudanças por estado. Com um exemplo completo que passa no `kg_validate` e no `kg_trace check`. O contrato não muda
  (segue o v4.18): com dois adotantes, ou 50 nós reais nesta forma, ela vira perfil canônico no SHOULD.
- Por quê: o comprador sujeito ao Cyber Resilience Act da UE deve diligência sobre os componentes livres que integra e
  vai pedir SBOM e política de vulnerabilidade. O mantenedor de um projeto livre fora de atividade comercial não tem
  obrigação legal aqui; a release leva os dois mesmo assim.
- **Dado pessoal, LGPD e GDPR** ([ADOPTING.pt-BR.md](ADOPTING.pt-BR.md#dado-pessoal-lgpd-e-gdpr)): uma seção nova sobre
  a eliminação desde o desenho, sem mudança de contrato. Quem adota é o controlador do dado pessoal no grafo e no
  histórico git, e as ferramentas não mandam o grafo a ninguém por si; a pessoa entra por referência, e a tabela que
  liga a referência à pessoa fica fora do git, e a referência segue sendo dado pessoal pseudônimo enquanto essa tabela
  existe, então o `label` e a `narrative` também não podem identificar a pessoa; um `node_sha256` publicado sobre um nó
  que pode identificar uma pessoa é ele mesmo dado pessoal e fica fora de espelho público (salgar o hash ainda não está
  no contrato); nada de espelho público com dado pessoal; reescrever o histórico quebra a verificação por hash e não
  alcança forks nem arquivos; o `owner` é um papel; e o handle de conta e o caminho de máquina com nome de usuário
  também são dado pessoal.

## [4.44.0] - 2026-11-05

Nenhuma mudança de contrato (segue o v4.18), e nenhum veredito muda. O `kg_query` imprime o mesmo, e o `kg_trace check` sem `--strict-sources` mantém os códigos de saída e, num corpus sem a forma `repo#id@commit`, o mesmo `kg-ssot.trace/1`.

- O `kg_refs.py` (`kg-refs`) é novo, com uma saída nova, o `kg-ssot.refs/1` (`spec/refs.schema.json`). Lê uma lista declarada de
  clones locais (`--repo NOME=PASTA`, ou `--repos ARQUIVO`), só pelos objetos do git, sem rede. O `cited-by REPO:ID` diz quem cita
  um nó, em qualquer campo de nó e em que forma, e o `--at NOME=COMMIT` lê um estado anterior. O `pins` compara cada citação a
  outro repositório da lista, no commit fixado, com a ponta: `same`, `changed` (`status`, `text`, `edges`, `file`, `stamp_only`,
  `other`, com o status atual do nó), `gone`, `ambiguous` ou `unchecked`, que cobre também o grafo que escreve o id e não se lê, e os objetos que faltam, como num clone parcial. O `--from REPO` e o `--status gone,changed` só recortam o que
  se lista; a varredura, o `summary` e o rc seguem os da lista inteira, com `gone` e `status` primeiro.
- É consulta, não alarme: a mudança nunca altera o código de saída, e nenhuma opção faz isso. Toda saída traz `scanned` e
  `not_scanned`, porque resposta vazia não prova ausência: rc 0 completa, rc 3 parcial (pasta ausente ou ilegível, nenhum grafo lido onde era preciso, por regras de arquivo que tiraram todos, por um `--at` num estado sem nenhum, por um alvo do `cited-by` sem nenhum ou por uma varredura inteira sem nenhum, commit fixado ausente em qualquer forma, repositório do `--known` sem pasta, nome citado com commit
  fora da lista), rc 4 só no `pins`, numa varredura completa, com algo `ambiguous` ou `unchecked`, e rc 2 sem lista declarada. O
  `--known NOME` declara a rede, com pasta ou sem: com ele, os nomes de fora vão a `mentioned_undeclared`, e as citações com id deles a `outside_citations`, sem mudar o rc. O
  `cited-by` também lista quem cita o arquivo inteiro que contém o nó (`contains_file`).
- O `kg_trace check` conta o `provenance.source` na forma `repo#id@commit`, sem mudar nenhum rc: quando a forma ocorre, uma linha nova
  na saída humana e `schemes.repo_refs` no JSON, que passa a ser o `kg-ssot.trace/2`. O `--strict-sources` lista cada fonte com esquema
  ou sha256 que está ausente e dá rc próprio, o 4, também com o `kg-ssot.trace/2`; a fonte sem nenhum dos dois não se julga, e isso inclui a
  URL com commit e sem hash.
- O limite: acha citação errada, não citação que falta. Lê os campos de nó e as pastas da lista, e não diz nada de um repositório
  de que você não tem a pasta; não foi testado por um terceiro sem acesso a elas.
  Por quê: as cinco perdas medidas em 157 citações entre três repositórios foram uma resposta que ninguém procurou, não um arquivo quebrado.

## [4.43.0] - 2026-11-04

Nenhuma mudança de contrato (segue o v4.18), e nenhum veredito muda. A consulta que funcionava na 4.42.0 imprime o mesmo `kg-ssot.query/1`, salvo as duas recusas novas no fim desta lista.

- O `kg_query --due [--as-of AAAA-MM-DD]` lista os nós de qualquer tipo cujo `verified_at` mais `reverify_every` venceu,
  do mais atrasado para o menos, com `due_on` e `days_late`. A conta é a do `kg_validate --due`, chamada, não copiada; o que
  aquele relatório traz de `x_term`, `x_mirror` e `x_doc_cycle` segue lá. Só esta consulta imprime o `kg-ssot.query/2`: o schema
  é fechado, e os campos novos pedem versão nova. Quem usa o `--due` e confere o `schema_version` deve aceitar o `/2`.
- O `--where` e o `--group-by` de nós aceitam o grau derivado das arestas internas do grafo do nó: `degree.in`,
  `degree.out`, `degree.total`, com o tipo de aresta opcional. O `--where degree.in.SUPPORTS=0` acha os nós sem aresta interna
  `SUPPORTS` no próprio grafo. O `SUPPORTS` de outro grafo não conta: complete com
  `--edges --where edge_type=SUPPORTS --where scope=external`; toda resposta com o grau diz isso no `hint`. O tipo de aresta
  que nenhuma aresta interna tem conta 0 com um
  `hint`, e no `--revisit`, que não tem `hint`, é recusado (rc 2).
- O `--has CAMPO` e o `--missing CAMPO` (repetíveis, com ponto para chave aninhada) testam qualquer campo do nó. O campo
  que falta e o `null` são o mesmo; o texto vazio e o `0` têm valor. Só quando pedidos, o eco do pedido ganha `has` e `missing`. O
  caminho que nenhum nó do corpus tem com valor ganha um `hint`, e o caminho que começa com `degree` é recusado (rc 2).
- O `--group-by` aceita `label` e `narrative`, com o texto inteiro: com `--min-count 2`, os nós com o mesmo texto.
- O `--where` aceita `CHAVE^=VALOR` (começa com) e `CHAVE*=VALOR` (contém), em nós e em arestas: distingue maiúsculas, em
  NFC, e só texto casa, como o `STARTS WITH` e o `CONTAINS` do Cypher. Depois do `=`, o valor é literal.
- O `--chain` é repetível, até 50 ids, e mais de um imprime o novo `kg-ssot.chains/1` (`spec/chains.schema.json`): um
  `kg-ssot.chain/1` por id, com o status de cada origem. Um id só segue imprimindo o `kg-ssot.chain/1`.
- A ferramenta `kg_query` do MCP aceita `due`, `as_of`, `has`, `missing` e `chain`, e a descrição dela traz a gramática nova.
- O `kg_query --help` não descreve mais a ferramenta como na release 4.17.
- Recusa nova: a chave do `--where` que ainda termina em `^ * $ ! < > ~ |` depois de lido o operador dá rc 2, em nós e em arestas.
  O `x_n!=12` procurava uma chave chamada `x_n!` e respondia 0 sem aviso; nenhuma chave real terminava assim nos corpora medidos.
- Recusa nova: a ferramenta `kg_query` do MCP com `edges` não aceita mais `open`, `in_narrative` nem `narrative`, que ela ignorava.
  Por quê: quantas decisões concluídas não têm aresta interna `SUPPORTS`, pergunta que nenhuma consulta só respondia, sai agora
  de uma, com os mesmos 14 de um gabarito e de uma contagem independente num corpus real.

## [4.42.0] - 2026-11-04

Nenhuma mudança de contrato (segue o v4.18), e nenhum veredito muda. O `kg-ssot.query/1` não muda.

- O `kg_query --edges` conta e lista arestas em vez de nós: as internas e as externas. O `--where` e o `--group-by`
  aceitam `edge_type`, `scope`, `file`, `meta.<chave>`, e `from.<campo>` e `to.<campo>` (`id`, `file`, `found`,
  `node_type`, `status`, `plane`, `layer`, `owner`, `x_*` ou `provenance.<chave>`). Sem `--group-by`, imprime a lista
  paginada `kg-ssot.edges/1` (`spec/edges.schema.json`).
- O `--count-distinct CAMPO` (repetível) conta os valores ou combinações distintas em cada grupo; o valor null não
  conta, como no `count(DISTINCT)` do Cypher, nem a combinação com algum null, como no `COUNT(DISTINCT a, b)` do SQL; o `--min-count N` deixa os grupos a partir de N, como o `HAVING` do SPARQL. Os dois valem
  para nós e arestas. Juntos, dão o grau de entrada de um nó por origens distintas.
- O `--where` e o `--group-by` de nós aceitam `provenance.<chave>`, como `provenance.locality`.
- A saída agrupada passa ao `kg-ssot.groups/2`: ganha `subject` (`nodes` ou `edges`) e `counted` (`rows` ou
  `distinct:<campos>`), e uma contagem de distintos pode ser 0. Quem confere o `schema_version` deve aceitar o `/2`.
- A ferramenta `kg_query` do MCP aceita `edges`, `count_distinct` e `min_count`.
  Por quê: na bancada da curadoria, de 15 perguntas de contagem sobre um corpus, mais cinco saem agora só do
  `kg_query`, iguais ao gabarito (contagem por tipo de aresta, grau de entrada, alvos externos, proveniência e
  substituição).

## [4.41.0] - 2026-11-03

Nenhuma mudança de contrato (segue o v4.18), e nenhum veredito muda. O `kg-ssot.query/1` não muda.

- O `kg_query --group-by CAMPO` conta os nós que uma consulta acha, pelo valor de um campo, em vez de listá-los:
  `file`, `node_type`, `status`, `plane`, `layer`, `owner`, um campo `x_*` (com ponto para chave aninhada) ou
  `meta.<chave>` do grafo do nó, repetível até 5 para a combinação. Os filtros valem antes, todos os grupos saem sem
  página, o campo que falta é o próprio grupo `null`, e as contagens somam o `total`. A saída é o novo
  `kg-ssot.groups/1`, com o schema em `spec/groups.schema.json`. A ferramenta `kg_query` do MCP aceita os mesmos campos
  em `group_by`. Não combina com `--semantic`, `--cursor`, `--decision`, `--chain` nem `--revisit` (rc 2). Por quê: num
  teste em que um agente respondeu 15 perguntas de contagem e filtro sobre um corpus, ele escreveu código sobre o YAML
  em vez de usar o `kg_query`, e isso pula o leitor do contrato. O grau de entrada de um nó ainda não está coberto.

## [4.40.2] - 2026-11-03

Sem mudança no contrato (segue v4.18), e nenhum veredito muda.

- O manual mostra como contar a fila de todos os donos numa consulta só: a saída JSON do `kg_query --open` traz o
  `owner` só quando se pede, com `--fields owner`, que o devolve no `extra` de cada nó, com `--limit` até 1000 e o `next_cursor` acima disso.
- Um termo em vigor é `confirmed`, com a `provenance` da fonte dele. O exemplo de termo do manual e os termos de
  `spec/vocab-examples/cmed-dictionary.kg.yaml` estavam `open`, o que punha definições assentadas na fila de nós abertos.

## [4.40.1] - 2026-10-30

Sem mudança no contrato (segue v4.18), e nenhum veredito muda.

- O README e as descrições dos pacotes no PyPI, no npm, no MCP Registry e no bundle MCPB passam a dizer para que o
  KG-SSOT serve: a camada de confiança de um Company Brain, em que uma afirmação confirmada cita a fonte, uma decisão registra o que substituiu e em que se apoia, e uma decisão volta para revisão quando uma fonte que ela fixou muda. Uma seção nova liga cada
  necessidade ao comando que a atende.
- O manual ganha uma receita para o evento externo (um e-mail, uma mensagem de chat, uma edição de wiki) que chegou
  por mensagem assinada: um nó `evidence` com os nomes do CloudEvents 1.0.2 em `x_event`, fixado no documento aceito
  no inbox.
- O `kg-query --revisit --help` passa a nomear os motivos que ele usa de verdade, incluindo o `pin-changed`; ele citava
  o apoio refutado ou substituído, que nunca foi motivo (a 4.36.0 o tirou antes da release).

## [4.40.0] - 2026-10-30

Sem mudança no contrato (segue v4.18). Um documento aprovado volta para a fila de revisão quando muda.

- O `kg_query --revisit` ganha o motivo `pin-changed`: uma decisão viva volta quando um apoio, ou o nó que esse apoio
  cita pelo `kg-node` a um salto, não bate mais com a versão que fixou, pelo `provenance.node_sha256` (o nó foi
  regravado) ou pelo `provenance.sha256` (o texto do arquivo mudou sem passar pelo grafo). É a mesma conferência do
  `kg_trace check`, e o item diz o que mudou, qual fixação, o hash gravado e o de agora; o nó fixado que sumiu do
  documento também acende, com o `current` null. A fixação que não se confere vai para `unresolved` (`pin_malformed`,
  `pin_source_missing`, `pin_unchecked`). As fixações se conferem com `--root`; o apoio lido pelo `--with` ainda não. É a aprovação de um documento controlado: a decisão é
  o testemunho, e uma evidência que a apoia fixa a versão aprovada. O JSON passa a `kg-ssot.revisit/2`.
- O `kg_trace.py digest` aceita um lote: o arquivo que não existe sai `file_missing`, e o que não é UTF-8 sai
  `unreadable` com o `code` `encoding.not-utf8` (ou `io.unreadable`), cada um como resultado da própria referência, e o lote segue (rc 1).
  Só o caminho fora da raiz, ou a referência sem `ARQUIVO#ID`, para o lote com rc 2. O schema passa a amarrar o
  `node_sha256` ao `ok`. O JSON passa a `kg-ssot.digest/2`.
- Daqui em diante, uma saída JSON com schema fechado que ganha valor ou campo sobe a versão do schema. A 4.39.1
  ampliou o `kg-ssot.digest/1` sem subir a versão, o que quebrou quem validava estrito contra o schema da 4.39.0; ela
  fica como publicada, e esta release dá nome à mudança.

## [4.39.1] - 2026-10-29

Sem mudança no contrato (segue v4.18).

- `kg-trace digest`: o grafo que não parseia agora sai `unreadable`, com o `code` do leitor (no texto, `ILEGÍVEL
  ARQUIVO#ID CÓDIGO`), e não mais `not_found`. O nó não foi procurado, então não está ausente. O código de saída segue
  1. Achado num teste de campo da 4.39.0.

## [4.39.0] - 2026-10-29

Sem mudança no contrato (segue v4.18). Quando várias sessões de vida longa dividem um grafo de coordenação, cada uma com
o seu `owner`, cada uma abre com a própria fila.

- `kg_query --where CHAVE=VALOR`: só os nós em que `owner` ou um campo `x_*` (com ponto para uma chave aninhada, como
  `x_raci.responsible`) tem o valor; uma lista casa quando um dos itens casa, e as condições se somam. Vale com o
  `--open`, com os outros filtros e com o `--revisit`, que então julga só as decisões que casam; o JSON ecoa as
  condições em `where`, e a ferramenta `kg_query` do MCP aceita o mesmo filtro. No core do Onion, a fila de cada um dos
  cinco donos bate exatamente com uma contagem independente.
- `kg-trace digest --format json` devolve `kg-ssot.digest/1` (`spec/digest.schema.json`), com o `node_sha256` e o
  `status` de cada referência, para ninguém precisar partir a linha de texto. Com entrada quebrada, o `digest` agora
  para antes de imprimir qualquer resultado, nos dois formatos (antes imprimia as linhas boas antes do erro).
- Ficaram de fora antes do código, com o gatilho escrito: transformar um REFUTES entre grafos de verticais diferentes
  numa `question` com dono (ainda não existe nenhuma aresta assim no corpus a que se destinava), e um `--due` com os
  nós vencidos de qualquer tipo (ainda não há cadência vencida ali).

## [4.38.0] - 2026-10-28

Contrato v4.18, só SHOULD: nada que passava reprova. Um company brain atravessa vários repositórios, e uma decisão num
deles se apoia num selo de outro. Esta versão lê esse apoio onde ele foi fixado, diz quando a fonte dele andou e dá à
ponte para um nó um hash que só esse nó derruba.

- O `kg_query --revisit` e o `--decision` aceitam `--with PREFIXO=PASTA`: o apoio dado por uma URL no
  `provenance.source` é lido no commit fixado, de um clone local. O `--revisit` julga só as decisões locais, e o apoio que
  não se resolve traz o motivo (`no_with`, `not_found`, `not_pinned_url`, `unpinned`, `outside_corpus`); o apoio lido
  sem fixação real nunca é julgado pela árvore de trabalho.
- O `upstream_changed` lista, à parte e nunca como motivo de revisão, as decisões locais cujo apoio tem outro status, ou
  sumiu, na ponta do clone; o `--decision` mostra esse status em `head_status`.
- O `provenance.node_sha256` é o SHA-256 da forma canônica (JCS, RFC 8785) do nó citado, com `scheme: kg-node`: uma
  mudança num nó vizinho do mesmo arquivo não o derruba. O `kg_trace check` o compara
  (`integrity.trace-node-sha256-mismatch`), o `kg_trace.py digest ARQUIVO#ID` o imprime, e o leitor JavaScript exporta
  `nodeCanonical`. Há um JCS só no produto, o estrito do `kg_criterion`, e o nó sem forma JCS (um id repetido, um valor
  inteiro fora de ±(2^53−1)) conta como `not_canonical` em vez de falhar.
- O `kg_trace` deixa de emitir o `DeprecationWarning` do `maxsplit` posicional no Python 3.15.
- A suíte de conformidade passa de 508 para 512 casos.

## [4.37.0] - 2026-10-28

Contrato v4.17, só SHOULD: nada que passava reprova. Uma afirmação já diz de onde veio; agora ela pode dizer exatamente
onde, na fonte, e guardar o hash do que leu, para que uma ferramenta confira os dois.

- O `provenance.scheme` diz como ler o locator: `json-pointer` (RFC 6901), `text` (RFC 5147, posições a partir de 0,
  caracteres em code points e cada quebra de linha como um), `csv` (RFC 7111, um tipo de seleção, a partir de 1), `pdf`
  (RFC 8118, a página física a partir de 1), `media` (Media Fragments, npt, o fim de fora), `quote` (o texto exato),
  `html` (`#id`) e `kg-node` (um nó do grafo nomeado no `source`). As URIs do `conformsTo` do Web Annotation do W3C
  valem como alias, inclusive a da RFC 3778. O locator que não cabe no esquema alerta como
  `form.pattern.node.provenance.locator`.
- O `provenance.sha256` é o SHA-256 do que foi lido, num campo próprio (`form.pattern.node.provenance.sha256`); o
  `kg_trace` calcula o hash de uma fonte do repositório como o git a guarda, então ele é o mesmo no Windows e no Linux.
- O `kg_trace check` lê a fonte pelo esquema e pelo hash: a linha, o caractere, a linha ou coluna do CSV, a citação, o
  nó ou o JSON Pointer existe, e o hash confere (`integrity.trace-locator-out-of-range`, `integrity.trace-quote-missing`,
  `integrity.trace-sha256-mismatch`). Com `--with PREFIXO=PASTA`, a fonte dada por URL é lida no commit fixado, de um
  da raiz de um clone git local; o commit que o clone não tem, ou a pasta que não é a raiz de um clone, nunca é lido
  da árvore de trabalho, e o nome de branch (`main`) conta como `unpinned`. O que não se julga é contado (`form_only`,
  `unpinned`, `malformed`, `not_json`, `not_text`), nunca como ok. A saída JSON ganha `schemes`.
- O leitor JS exporta `textInRange`, que conta code points e quebras de linha como o leitor Python. A suíte de
  conformidade passa de 463 para 508 casos.
- A tensão aberta entre duas afirmações, prevista para esta versão, foi medida pelo critério pré-registrado e ficou de
  fora (2 de 10 com o avaliador cego, contra o piso de 3).

## [4.36.0] - 2026-10-28

Contrato v4.16, sem mudança. Um grafo já guarda a história das suas decisões: a decisão nova substitui a antiga, a
refutação guarda o nó refutado, e nada é apagado. Esta versão torna essa história uma pergunta que se faz.

- O `kg_query --sort attention` ordena os nós pelo peso deles no radar, `impact × confidence × fator do status × (1 +
  grau)`, com o grau no escopo do arquivo do nó e o empate pelo id em ordem decrescente, e dá a mesma fila do radar do
  framework onde o formato nasceu num grafo que passa no MUST.
- O `kg_query --decision <id>` dá a história de uma decisão: o que ela substituiu e o que a substituiu em toda a
  linhagem de `SUPERSEDES`, o que a refuta e a apoia, e em que ela se apoia, com o status de cada um
  (`kg-ssot.decision/1`).
- O `kg_query --revisit [--as-of DATA]` lista as decisões vivas a revisitar, pela atenção, com o motivo:
  `evidence-due`, `review-due` ou `contested`, em que o apoio é o que chega na decisão por `SUPPORTS` e aquilo a que ela
  se liga ou de que depende; o apoio refutado ou substituído é história que o `--decision` mostra, não motivo; as que esperam um evento, as que têm cadência e não
  carimbo, e as que se apoiam em algo fora do corpus saem à parte (`kg-ssot.revisit/1`).
- `kg_trace.py projection`: o id de uma página cujo grafo declarado não se lê deixa de ser `missing`; o erro do grafo
  segue reprovando a página.

## [4.35.0] - 2026-10-27

Contrato v4.16, sem mudança. **Python 3.12 ou mais** (era 3.11): o pacote, o bundle MCPB e a documentação dizem isso,
o CI roda 3.12, 3.14 e 3.15, e o extra opcional `vector` vai até o 3.14 enquanto o `onnxruntime` não sai para o 3.15.

- O `kg_query --chain --with PREFIXO=PASTA` segue uma URL do `provenance.source` para um grafo de outro repositório, só
  para leitura, no commit que a URL cita quando a pasta o tem (`pinned`), senão da árvore de trabalho, com aviso. Um
  ref ausente, ou um arquivo que não está nele, dá elo quebrado; um ref que começa com `-` é recusado.
- O `kg_trace.py projection` confere as páginas Markdown que declaram `projection_of` no frontmatter: cada id de nó
  citado entre crases sai `resolved`, `elsewhere` (aviso), `outside` (em outro repositório não lido) ou `missing`
  (`integrity.projection-id-missing`, rc 1). As palavras do contrato e o `projection_ignore` são contados à parte.
  `--format json` dá `kg-ssot.projection/1` (`spec/projection.schema.json`).
- O `kg_trace check` segue um `provenance.locator` em JSON Pointer (`#/a/b`) dentro do `.json` que a fonte do nó
  nomeia: `integrity.trace-locator-missing` e `integrity.trace-locator-unreadable`, rc 1. A saída ganha `locators`,
  aditivo.
- O `kg_hygiene` reprova arquivo da release que ainda cite o piso antigo do Python.

## [4.34.0] - 2026-10-27

Contrato v4.16, sem mudança. O `kg_query --chain` segue primeiro o `provenance.source`: um nó com `provenance.source`
toma só o fragmento `#<id>` como próximo passo, e um `source` que não nomeia nó de grafo faz do nó a origem, quaisquer
que sejam as arestas que saem dele. As arestas (`TRACES_TO`, ou `--edge-type`) só valem para o nó sem
`provenance.source`, e as que o provenance de um nó deixa de fora saem nomeadas (`edges_not_followed`). Uma origem sem
`provenance.source` sai com `declared: false` e deixa a corrente `weak` nos dois modos. Achado num teste de campo em
grafos reais: uma decisão selada pelo dono, que aponta para a pergunta que responde, aparecia como o primeiro elo da
história da pergunta, e não como a origem.

## [4.33.0] - 2026-10-27

Contrato v4.16, sem mudança. `kg_query --chain <id>` projeta a cadeia de transmissão de um nó até a origem: cada
caminho na ordem das arestas (`TRACES_TO` por padrão, `--edge-type` para outros), e o fragmento do `provenance.source`
quando ele nomeia um nó de um grafo. Cada caminho traz um status (`complete`, `broken`, `cycle`, `too_long`), o elo mais
fraco e a força da origem em eixos separados, e dois graus: o estrito, que conta a origem, e o leniente, que a deixa de
fora. Uma corrente quebrada, em ciclo ou longa demais sai `weak` nos dois modos, e um elo sem `confidence` numérico é o
mais fraco. A saída é humana ou `--format json` (`kg-ssot.chain/1`), com tetos de 200 passos e 1000 caminhos. Os
critérios foram commitados antes do código, e a projeção passa neles nas sondas de uma sessão de fora.

## [4.32.0] - 2026-10-27

Contrato v4.16: a classe de `provenance.method` ganha a forma canônica em inglês, `measurement`, `reading`, `judges`,
`derived` e `testimony`, e as cinco palavras em português (`medição`, `leitura`, `juízes`, `derivado`, `testemunho`)
seguem aceitas como alias, sem aviso. `testimony` e `testemunho` contam igual para `integrity.testimony-in-prod`, nos
leitores Python e JavaScript. Os exemplos, a skill de agente, o exemplo do `kg_schema_help` (agora
`spec/examples/minimal.kg.yaml`), o `kg_capture.py` e a demo usam a forma em inglês; seis casos novos na suíte de
conformidade (463 em `latest/`). Nenhum grafo existente muda de veredito, salvo um nó PROD que já usava `testimony:`,
que passa a receber `integrity.testimony-in-prod` (ver ADOPTING.pt-BR.md).

## [4.31.1] - 2026-10-27

O site de documentação renderiza os blocos de código e os diagramas: sem extensões de Markdown declaradas, o Zensical
deixava o código cercado do README e do manual como crases cruas. O `zensical.toml` agora as declara, e a checagem do
site no CI reprova markdown cru no HTML. Os primeiros links do README viram um só, Documentação, para o site, no lugar de um link para o site e outro
para o manual, que abriam as mesmas páginas. Contrato v4.15, sem mudança.

## [4.31.0] - 2026-10-26

Um site de documentação em https://marciocar.github.io/kg-ssot/, construído do README, do guia de adoção, do changelog e
do manual pelo `tools/kg_site.py` e pelo Zensical, e publicado no GitHub Pages pelo workflow de release; e uma demo de
40 segundos no README, gravada do `docs/demo/demo.sh` e listada no novo `mirror_only` do `spec/release.json`, que a
publica no repositório público e no site, mas não a leva ao vendor dos adotantes. O README e o manual contavam a suíte de conformidade como 438
casos, e `latest/` tinha 457; a contagem foi corrigida, e a checagem de higiene agora a amarra aos manifestos da suíte.
Contrato v4.15, sem mudança.

## [4.30.0] - 2026-10-26

A release traz a skill de agente `skills/kg-ssot/` (formato Agent Skills) e um marketplace de plugin do Claude Code em
`.claude-plugin/`. Num teste pré-registrado, os agentes com a skill acertaram tanto quanto os sem ela (12 de 12), com
45% dos tokens de saída e 54% das chamadas de ferramenta. Contrato v4.15, sem mudança.

## [4.29.1] - 2026-10-26

O `kg_prov_export.py` não emite mais IRI quebrada para ponta de aresta malformada. Contrato v4.15, sem mudança.

### Corrigido

- **O `kg_prov_export.py` não emite mais IRI quebrada para ponta de aresta malformada.** Com `--edges` ou `--full`, uma
  ponta que não era id de nó válido nem referência externa (um caminho absoluto, por exemplo, que o contrato recusa)
  virava IRI local com `/` ou um segundo `#`. O rdflib mantinha a tripla, mas o pyoxigraph e o pyrudof a descartavam
  sem erro, e a mesma saída virava grafos diferentes conforme o leitor. Uma ponta assim agora vai como o literal
  `kg:fromRef` ou `kg:toRef`. Achado pela dissecação dos leitores RDF em outro repositório que usa o KG-SSOT.

## [4.29.0] - 2026-10-26

O extra `rdf` traz o rdflib para ler a exportação PROV, com um job de CI que reconstrói toda aresta a partir do RDF; e o
`kg_prov_export.py --full` exporta o documento inteiro, de modo que o YAML carregado pode ser remontado a partir do RDF.
Contrato v4.15, sem mudança.

### Adicionado

- **O `kg_prov_export.py --full` exporta o documento inteiro.** Ele implica `--edges` e leva também todo campo de cada
  nó e do `meta` como `kg:<chave>` (texto como literal, o resto como JSON tipado `kg:json`). Assim, o YAML carregado
  pode ser remontado a partir do RDF, para SPARQL ou SHACL sobre o mesmo dado. Medido contra critérios registrados
  antes da medição:
  - **Correção:** igualdade estrutural do YAML carregado em 209 grafos.
  - **Custo:** 0,25 s e 19,7 MB para o corpus inteiro do core num runner de CI, contra tetos de 10 s e 100 MB.

  Uma primeira série reprovou num teto de 3 vezes a exportação simples: a razão real é de cerca de 3,6. Esse teto foi
  substituído, depois do resultado, por tetos absolutos fixados sabendo que o custo era de cerca de 1 s. A página da
  medição diz isso, e o código foi congelado antes da segunda série.
- **O extra `rdf`.** O `pip install "kg-ssot[rdf]"`, ou o `tools/requirements-rdf.txt` com hash no vendor, traz o
  rdflib, para ler a saída do `kg-prov-export --edges` em ferramentas RDF. Ele fica fora do perfil `gate`. Um job novo
  de CI lê a saída `--edges` de todo caso válido da suíte e dos grafos do repo, reconstrói cada aresta só a partir do
  RDF, confere as triplas-padrão e serializa em N-Triples.

## [4.28.0] - 2026-10-25

O `kg_prov_export.py --edges` exporta as arestas, com `cito:supports`, `cito:refutes` e `dcterms:replaces` onde há
termo-padrão; sem a opção, a saída não muda. Contrato v4.15, sem mudança.

### Adicionado

- **`kg_prov_export.py --edges` exporta as arestas.** Por padrão, o exportador continua deixando as arestas de fora,
  porque derivação em PROV é produção, não suporte evidencial, e a PROV não tem par para `REFUTES`. Com `--edges`, toda
  aresta, de `edges` e de `external_edges`, vira um recurso `kg:Edge` com o tipo, as pontas e todas as chaves, e por
  isso volta inteira a partir do RDF. Entre dois nós locais, `SUPPORTS`, `REFUTES` e `SUPERSEDES` ganham também as
  triplas-padrão `cito:supports`, `cito:refutes` e `dcterms:replaces`. Nenhuma aresta gera `prov:wasDerivedFrom`, e
  sem a opção a saída não muda.
  - **Como foi medido:** contra critérios registrados antes da medição, em 213 grafos e 9.988 arestas. Todas as
    arestas voltaram a partir do RDF lido pelo rdflib 7.6.0, todas as triplas-padrão saíram na direção certa, e o custo
    foi de 1,7 vez o da exportação simples.

## [4.27.0] - 2026-10-25

Contrato v4.15: a ponta externa pode morar numa pasta com ponto como `.github/`, e `.` e `..` seguem reprovando; o
armazém git julga com o mesmo corpus do gate; o `kg_trace` sai com rc 3 no corpus vazio.

### Mudado

- **Contrato v4.15: a ponta externa pode morar numa pasta com ponto.** O `<caminho>#<id>` exigia que cada segmento
  começasse por letra, dígito ou `_`, e por isso `.github/` e `.config/`, onde um repositório guarda a
  maquinaria, não podiam ser apontadas. O segmento agora pode começar por um ponto seguido de um deles; os segmentos
  `.` e `..` seguem reprovando, porque a regra existe para barrar a travessia. Nada que passava reprova. Os dois
  leitores mudam juntos, na ponta que sai e na que entra, com oito casos novos na suíte (cinco de forma e três de corpus
  com alvo numa pasta com ponto). Achado de um adotante cujos estudos apontam para um registro
  numa pasta com ponto.
- **O armazém git julga com o mesmo corpus do gate.** O `kg_store` (`GitStore`) passa a ler os grafos rastreados em
  pasta com ponto ao conferir a ponta externa: um grafo que aponta para lá pode ser gravado, e uma mudança lá pode
  barrar uma gravação que deixaria a ponta sem alvo. Ele continua sem escrever em pasta com ponto, e o `list()`, o
  `read()` e as ferramentas `kg_query` e `kg_terms` do servidor MCP veem só os nomes do próprio armazém.
- **O `kg_trace.py check` sai com rc 3 quando nenhum grafo foi lido.** Ele imprimia "no graph read" com rc 0, que um
  CI que só olha o rc lia como "todo trace resolve". O JSON já dizia `graphs: 0`.

## [4.26.0] - 2026-10-25

O `kg_query --semantic` acha o nó quando a pergunta usa outras palavras que não as do label, fundindo a busca por
texto e um modelo de embedding local; opcional, e fora de todo veredito. Contrato v4.14, sem mudança.

### Adicionado

- **O `kg_query --semantic`, a busca por sentido.** Uma pergunta com outras palavras que não as do label não achava
  nada: o `--text` casa palavras. O `--semantic "<pergunta>"` ordena os nós que passam nos outros filtros por
  semelhança, com um modelo de embedding multilíngue local; com `--text <termo>`, as duas listas se fundem por RRF
  (k=60). Numa bancada pré-registrada de 20 perguntas de um curador, a fusão achou 14, o vetor sozinho 12 e o texto
  sozinho 9. O JSON ganha `semantic` (modo, modelo com revisão e sha256, uso do índice) e um `rank` por nó; o rc 3 diz
  que o vetor não roda ali, para quem chama cair no `--text` e dizer isso. Sem `--semantic`, a saída não muda. A
  ferramenta `kg_query` do servidor MCP também aceita `semantic`.
- **O `kg_vector.py`, o modelo e o índice.** O `fetch` baixa o modelo ONNX fixado por revisão e sha256, e o `index`
  mantém um cache em `.kg-ssot/vector/` que refaz só os nós que mudaram. Opcional: `pip install "kg-ssot[vector]"`
  (onnxruntime, tokenizers, numpy), ou o `tools/requirements-vector.txt` com hash no vendor. Nada aqui entra em
  veredito. Também no PyPI como `kg-vector`. O perfil `gate` leva o `tools/kg_vector.py` e o
  `tools/requirements-vector.txt` (17 arquivos), porque o `kg_query` importa o módulo para o `--semantic`.

### Corrigido

- **O `kg_query`, o `kg_diff` e o `kg_migrate` escrevem UTF-8 quando a saída vai para arquivo ou pipe.** No Windows
  o padrão era cp1252, e um label com `→` ou um caractere fora dele derrubava o comando; o label com acento saía em
  outra codificação. Achado pelo job novo do CI, que gravava o JSON de uma consulta num arquivo.

## [4.25.1] - 2026-10-24

O `kg_trace.py` passa a dizer onde cada trace resolve, e o perfil `gate` leva o que ele precisa para rodar. Contrato
v4.14, sem mudança.

### Adicionado

- **O `kg_trace.py` diz onde cada trace resolve.** O JSON (`kg-ssot.trace/1`) ganha `resolved_targets`: para cada
  trace que resolve, o arquivo, o id e o tipo do nó, o alvo julgado, o `path` do que o check viu existir, relativo à
  raiz e com os links seguidos, e o `kind` (`file` ou `dir`). Quem monta um índice de leitura a partir dos traces não precisa mais de um resolvedor
  próprio. O campo é aditivo e não obrigatório, e a saída da 4.25.0 segue válida.

### Corrigido

- **O perfil `gate` leva o que o `kg_trace.py` importa.** O perfil passa a ter 15 arquivos: o `tools/kg_trace.py`, o
  `tools/kg_query.py`, que ele importa, e o `spec/trace.schema.json`, que define a saída dele, vêm junto. Antes, um adotante no `--profile gate` não conseguia rodar o check
  do trace. A conferência da release passa a exigir que cada ferramenta de um perfil leve os módulos `kg_*` que importa.

## [4.25.0] - 2026-10-24

O `trace:` de um nó que aponta para um arquivo movido não passa mais em silêncio: o `kg_trace.py` confere cada âncora
contra os arquivos do repositório. Contrato v4.14, sem mudança.

### Adicionado

- **O `kg_trace.py`, o trace que não resolve.** Um `trace:` de nó que aponta para um arquivo movido ou renomeado passava
  no gate em silêncio: o leitor não toca o disco. O `kg_trace.py check --root .` confere cada âncora a partir da raiz
  do repositório e aponta `integrity.trace-target-missing` (`kg-ssot.trace/1`). Ele julga só o texto que parece
  caminho do repositório e conta à parte o que não julga (absoluto ou URL, um `--external-root` declarado, não
  caminho). Um nome sem barra só entra como arquivo rastreado na raiz com o nome exato. Resolve na raiz, na pasta do
  grafo ou na pasta pai dele, e um alvo que sai da raiz não resolve. As regras são o resolvedor de um adotante, medido
  em milhares de traces; no corpus desse adotante a ferramenta julga os mesmos 2.500 nós, com 0 faltando. Também no
  PyPI, como `kg-trace`.

## [4.24.0] - 2026-10-24

Um adotante testa um commit antes da tag sem refazer a tag na máquina, e o vendor de bancada nunca passa por release.
Contrato v4.14, sem mudança.

### Adicionado

- **O `kg_vendor.py update --ref <commit>`, para a bancada antes da tag.** Um adotante que testa uma release antes de
  ela existir precisava refazer a tag de um commit na máquina, porque o `--tag` recusa, com razão, o commit cujo
  `spec/release.json` declara outra versão. O `--ref` traz a árvore de um commit como ela é; o carimbo diz
  `unreleased` e guarda o commit, e o `check` reprova esse vendor (`VENDOR FORA DE RELEASE`, rc 1) sem o
  `--allow-unreleased`, para um vendor de bancada nunca passar por release no CI. O `kg_gate.py` o recusa do mesmo
  jeito (`--allow-unreleased`, e nunca `--update` a partir de um vendor de bancada), para um CI que roda só o gate
  não tomar a bancada por release. Um `update --tag` depois o substitui sem `--force`. Pedido pela bancada de um
  adotante.

## [4.23.0] - 2026-10-23

Um código curto ganha nome legível no próprio vocabulário, e os códigos da prosa são conferidos contra ele, com
catraca. Contrato v4.14: o `x_term.scheme` e um aviso no SHOULD, e nada que passava reprova.

### Adicionado

- **Um código curto com nome legível (contrato v4.14).** Um código como `O1` ou `r16` mantém o id curto e estável e ganha
  um nome num vocabulário: o código é a `notation` de um `x_term`, o nome é o `pref`, e o novo `x_term.scheme` (um slug)
  diz a que vocabulário ele pertence, como o `skos:notation`, o `skos:prefLabel` e o `skos:inScheme` no SKOS. Sem
  esquema, o esquema é o grafo. Os dois leitores alertam `integrity.term-notation-duplicate` quando dois termos vivos
  têm a mesma notation no mesmo esquema (SKOS §6.5.3). Só SHOULD: nada que passava reprova. Medido antes do desenho: 71
  códigos opacos nos grafos do próprio produto, com duas colisões reais (`O1` e `V1` queriam dizer duas coisas cada), e
  centenas nos de um adotante.
- **O `kg_vocab.py` resolve códigos e os confere na prosa.** O `lookup` casa uma `notation` exata, sozinha ou como
  `esquema:notation`; o `terms` dá a cada termo o `scheme` efetivo; o `export --to skos` escreve o `skos:inScheme` e o
  `skos:ConceptScheme`. O novo `lint` lê labels e narrativas, acha códigos por uma regex (`--pattern`) e aponta
  `vocab.notation-duplicate` no corpus inteiro, `vocab.code-unresolved` e `vocab.code-ambiguous` (um código em dois
  esquemas, nenhum do próprio grafo). O `--external soc2='CC[0-9]+'` declara um sistema de códigos de fora, e o
  `--baseline <arquivo> [--update]` é a catraca do gate: os códigos que existem não travam, o novo tem de nascer com
  nome, e nomear o primeiro termo de um código que colide não cobra pelas menções antigas (`reclassified`).

### Mudado

- **O `kg_query.py --text` não dá mais zero calado.** Ele compara sem maiúscula nem acento (`verificacao` casa
  `Verificação`); quando o texto inteiro é um termo do vocabulário (o `pref`, um sinônimo atual ou a `notation`),
  casam também o termo e todo nó com qualquer forma dele como palavra inteira (`expanded`; o sinônimo de caso ou
  aposentado não expande, e a notation casa exata); e o resultado vazio traz um `hint` que diz quando o zero vem dos
  outros filtros. Pedido de um
  adotante que mediu «PDF digitalizado», «reconhecimento óptico» e «verificacao» dando 0 em silêncio.

## [4.22.0] - 2026-10-23

O pacote de auditoria por pergunta: uma linha por item de questionário, com a resposta, a evidência datada e as lacunas
que ele calcula, em CSV, XLSX ou JSON. Contrato v4.13: o `x_questionnaire.role` no SHOULD, e nada que passava reprova.

### Adicionado

- **O pacote de auditoria por pergunta (`kg_audit.py`).** O auditor pede o pacote por pergunta, e até aqui um adotante
  o mantinha à mão ao lado do grafo. A ferramenta exporta uma linha por item de questionário (o par de nome e número
  que o `x_questionnaire` dá): a pergunta, a resposta (pelo perfil, e o nó sem perfil pelo `DEPENDS_ON` numa direção ou
  na outra), o veredito, a evidência exigida, a evidência (`SUPPORTS` para a resposta, ou `SUPPORTS` ou `TRACES_TO` para
  a pergunta, um pedido ou um requisito, também de outro grafo) com a data, o alcance e o vencimento, as contradições
  (`REFUTES`), os pedidos de evidência, o dono e as lacunas que ela calcula: `no-answer` (sem resposta viva: a
  `refuted` ou `superseded` não conta, nem a evidência dela), `contradicted`, `no-confirmed-evidence`, `evidence-unstamped`,
  `evidence-cadence-invalid`, `evidence-due` e `verdict-open`. O que ela não pode usar (um `role` fora do enum, um
  número de pergunta que não é texto, um perfil malformado) sai em `skipped`, no próprio pacote, nunca em silêncio.
  Formatos:
  - CSV, com as perguntas ou com a evidência, e um apóstrofo na frente da célula que rodaria como fórmula;
  - XLSX com as perguntas, a evidência e o que foi pulado, escrito só com a biblioteca padrão, com bytes estáveis;
  - JSON, `kg-ssot.audit/1` (`spec/audit.schema.json`).

  O `--column` traz uma chave própria do adotante na resposta como coluna, o `--as-of` fixa o dia contra o qual a
  evidência vence, e o `--fail-on-gap` dá rc 1 para o CI. Um grafo que não se lê dá rc 1, porque o pacote ficaria
  incompleto em silêncio. Também no PyPI, como `kg-audit`. Medido nos grafos de um adotante antes do corte.
- **O `x_questionnaire.role` (contrato v4.13).** `item`, o padrão; `evidence_request`, o pedido de evidência a uma
  pessoa; ou `evidence_requirement`, a evidência que um item exige. Sem ele, só o prefixo do id os separava. Só SHOULD:
  outro valor alerta como `form.enum.node.x_questionnaire.role`, e nada que passava reprova.

## [4.21.1] - 2026-10-23

O `kg_criterion.py check` acusa o que não consegue conferir em vez de pulá-lo. Contrato v4.12, sem mudança.

### Corrigido

- **O `kg_criterion.py check` não pula mais o critério que não consegue conferir.** Um `sha256` só de dígitos sem
  aspas vira número no YAML, e a versão saía do check com rc 0 e nenhum achado. Agora a versão cujo `sha256` não é
  texto, ou que não tem exatamente um de `ref` e `text` em texto, o `x_measured_under` que não é um mapa com uma lista
  de citações em mapa, e a citação de outro grafo cujo `sha256` não é texto (mesmo quando esse grafo não foi dado)
  saem como `integrity.criterion-malformed`, com rc 1. O leitor já alertava o tipo (`form.type`); só o check passava em
  silêncio. Achado pela bancada de um adotante.

## [4.21.0] - 2026-10-23

A régua fixada antes do dado entra no contrato, e as chaves `x_` próprias de um adotante vão para os perfis canônicos.
Contrato v4.12: dois perfis SHOULD e cinco avisos, e nada que passava reprova.

### Added

- **O critério pré-registrado (contrato v4.12).** Trocar a régua depois de ver o dado vira uma emenda datada em vez
  de uma reescrita, como no OSF Preregistration e nas emendas versionadas de um registro de ensaio clínico. Dois perfis
  SHOULD: `x_criterion`, um nó por versão do critério (`id`, `version`, `registered_at`, `sha256` e `ref` ou `text`;
  `amends` com `reason` na emenda), e `x_measured_under`, no resultado (`measured_at` e `criteria`, uma lista de
  `{criterion, sha256}`). Os dois leitores, Python e JavaScript, avisam cinco coisas entre nós do mesmo grafo, sem
  calcular hash:
  - `integrity.criterion-unknown`: o critério citado, ou o `amends`, não é um nó de critério do grafo;
  - `integrity.criterion-amends-mismatch`: a emenda aponta a versão de outro critério, ou volta a ela mesma;
  - `integrity.criterion-sha-mismatch`: o `sha256` citado não é o da versão;
  - `integrity.measured-post-hoc`: medido na rodada que motivou a versão, ou antes do registro dela;
  - `integrity.measured-order-unknown`: as datas não dizem a ordem (o mesmo dia, ou um dia de distância quando uma
    delas não tem fuso).

  `ref` e `text` juntos alertam `form.exclusive.node.x_criterion`, um tipo novo de forma. Pedido de um adotante cujo
  próprio revisor pegou uma régua trocada depois do dado.
- **O `kg_criterion.py`** imprime o `sha256` de um critério (`digest`):
  - do `text`: UTF-8, LF, sem espaço no fim da linha;
  - de um arquivo inteiro: os bytes, com CRLF trocado por LF;
  - de um item de lista num JSON ou YAML: a forma JCS (RFC 8785), escolhido por JSON Pointer ou pelo `id`.

  O `check` confere cada versão contra o texto ou o arquivo, e cada citação `<caminho>#<id>` de outro grafo
  (`kg-ssot.criterion/1`, `spec/criterion.schema.json`); ele reprova com achado ou com grafo que não se lê, e vai ao
  lado do gate no CI, porque o leitor não calcula hash. É também o comando `kg-criterion` do pacote PyPI.
- A suíte vai de 390 a 438 casos (`latest/form/profiles/` e a nova `latest/integrity/criterion/`).
- **O `kg_migrate.py nest` leva as chaves `x_` próprias de um adotante para um perfil canônico de nó** (`x_mirror`,
  `x_doc_cycle`, `x_questionnaire`), como um mapa diz (`spec/kg-migrate-nest.schema.json`): cada campo de uma
  constante, de uma chave `x_` que sai do nó ou de uma chave que fica, por uma regex e uma tabela de valores
  opcionais. A chave movida por regex ou por prefixo pede `raw: true`, que guarda o valor original em `x_raw`, e nenhum
  texto se perde. O valor sem código, a fonte obrigatória ausente, o perfil que não passa no schema, o alias e o nó em
  estilo de fluxo vão para quem revisa já no plano, nunca são chutados. Pedido de um adotante; numa cópia dos dois
  grafos dele (108 nós, 168 chaves), 106 perfis montados e 2 para revisão.

### Fixed

- **O campo obrigatório ausente conta uma vez.** No leitor de referência, um objeto com N campos obrigatórios faltando
  contava cada um N vezes: o `meta` sem `schema_version` e sem `id` mostrava `form.required.meta.id ×2`, e o nó com três
  campos ausentes, `×3` em cada. O leitor JavaScript já contava certo. O veredito, o conjunto de códigos e a suíte não
  mudam; as contagens no resumo, no `--where`, no veredito JSON e na base do gate por ocorrência caem para o número real.
  Achado da bancada de um adotante.

## [4.20.0] - 2026-10-23

O armazém deixa de julgar de novo o grafo que não mudou, o carimbo do vendor vira regra pública em todas as
ferramentas, e o `kg_diff` dá nome à árvore de trabalho. Contrato v4.11, sem mudança.

### Added

- **O `kg_diff.py` compara com a árvore de trabalho pelo nome.** `--to WORKTREE` é o mesmo que omitir o `--to`, e
  `WORKTREE:CAMINHO` lê o arquivo da árvore de trabalho, então `HEAD:x.kg.yaml WORKTREE:x.kg.yaml` revisa uma edição
  antes do commit (pedido de um adotante; `--to WORKTREE` era revisão inválida). O `WORKTREE:CAMINHO` parte da raiz do
  repositório, como o `REV:CAMINHO`, e o caminho que sai do repositório é entrada quebrada. No JSON, o `after` passa a
  ser `WORKTREE`, no lugar do rótulo em português que a árvore de trabalho tinha. Uma branch ou tag chamada `WORKTREE`
  passa a ser alcançada por `refs/heads/WORKTREE` ou `refs/tags/WORKTREE`.

### Changed

- **O armazém não rejulga mais o grafo que aponta para o gravado e não mudou.** O `kg_store` guarda na memória o
  veredito de cada grafo julgado (`kg_validate.JudgeCache`), pela chave do texto, dos dois schemas, da língua, do limit
  e de se cada ponta externa resolve. Com 50 apontadores de 820 KB, a segunda gravação do alvo foi de 41 s para 3,3 s,
  e gravar o mesmo texto de novo, de 44 s para 0,35 s; a primeira gravação de um processo custa o mesmo. Uma ponta
  externa quebrada ainda reprova, e um contrato novo julga tudo de novo. O `kg_validate.judge()` aceita o cache no
  argumento opcional `cache=`.
- **Uma pasta com o carimbo `.kg-ssot-version` é o vendor, em toda ferramenta que lê um repositório.** Desde a 4.19.1,
  só o `kg_gate.py` a deixava fora do corpus; o `kg_query.py`, o `kg_vocab.py`, o `kg_migrate.py` e o
  `kg_diff.py --from` excluíam só o `vendor/*` na raiz, e um vendor em outra pasta trazia os grafos de exemplo dele. O
  carimbo na raiz do que se lê não conta, em toda ferramenta, inclusive no gate: ler uma pasta que é o vendor lê os
  grafos dela. A regra agora é pública (`kg_validate.VENDOR_STAMP`, `vendor_dirs`, `in_vendor`, `find_vendor_dirs`)
  e está no ADOPTING, para as ferramentas de quem adota seguirem (pedido de um adotante cujo resolvedor de trace
  contou o grafo de exemplo do vendor).

### Fixed

- **Um teste do gate dependia da data.** Cada regressão aceita mora em `accepted/<hash>.json`, e o hash leva a data,
  então a ordem de leitura mudava de um dia para o outro. O teste agora confere que as regressões se acumulam, não a
  ordem delas.

## [4.19.1] - 2026-10-22

O gate deixa o vendor do KG-SSOT fora do corpus do adotante. Contrato v4.11, sem mudança.

### Fixed

- **O `kg_gate.py` contava o grafo de exemplo do vendor como grafo do adotante.** O vendor da 4.19.0 traz
  `spec/vocab-examples/cmed-dictionary.kg.yaml` fora de `fixtures/`, e um `--update` o gravaria na base (achado por um
  adotante antes de qualquer `--update`). O gate passa a deixar fora, por padrão, todo arquivo numa pasta com o
  carimbo `.kg-ssot-version`, onde quer que o vendor esteja; o `--no-default-excludes` o traz de volta.

## [4.19.0] - 2026-10-22

Um vocabulário de domínio que se confere sinônimo por sinônimo, e uma forma para as chaves `x_` que os adotantes
repetem. Contrato v4.11.

### Added

- **O perfil `x_term` (contrato v4.11, SHOULD):** um termo é um nó com o rótulo preferido (`pref`) e os sinônimos,
  cada um com `kind` (`alt` ou `hidden`, como no SKOS), `source`, `locator`, a `version` do documento, `verified_at`,
  `reverify_every`, `scope` (`domain`, ou `case` com o caso nomeado, e uma jurisdição opcional) e `retired` (`true`
  para o nome antigo). O termo aposentado é o nó com `status: superseded` e uma aresta `SUPERSEDES` do termo que o
  substitui. Um exemplo real, tirado do dicionário de dados aberto da CMED/ANVISA, vai em
  `spec/vocab-examples/cmed-dictionary.kg.yaml`.
- **O `kg_vocab.py`:** o `terms` lista os termos e o que vence, o `lookup` resolve um texto para o termo (sem
  maiúscula, acento nem espaço repetido; o sinônimo de caso só com `--case`), e o `export` grava SKOS-XL com os nomes
  da ISO 25964 em Turtle (`--to skos`) ou um item por termo para o Apache Ossie, com o `ai_context.synonyms` e a
  proveniência de cada sinônimo em `custom_extensions` (`--to ossie`). Saída JSON: `kg-ssot.vocab/1`
  (`spec/vocab.schema.json`). Vai também como o comando `kg-vocab` no pacote do PyPI.
- **A ferramenta `kg_terms` no servidor MCP:** a mesma resolução sobre o armazém, só de leitura, com a proveniência
  dos sinônimos e o termo que substitui um termo substituído.
- **Os outros perfis canônicos de `x_` (SHOULD, julgados só quando a chave está presente):** `x_mirror` (um registro
  copiado de outro sistema, com `synced_at` e `resync_every`), `x_doc_cycle` (o ciclo de vida de um documento
  externo), `x_questionnaire` (o elo com as perguntas de um questionário externo), `x_severity` (de `critical` a
  `info`), e `x_confidence` e `x_provisional` na aresta.
- **O `kg_migrate.py keys`:** renomeia para `x_<chave>` cada chave que o contrato não conhece, pelo texto e com
  conferência de invariância; as chaves conhecidas vêm do schema MUST. Medido numa cópia dos 15 grafos do core que
  reprovavam no MUST por chave estranha: 14 passam depois.
- **O `meta.title` e o `meta.slug`** viram chaves conhecidas (MUST, uma ampliação: nada que passava reprova).

### Changed

- **O relatório de vencimento** (`kg_validate.py --due`) lista também os sinônimos do `x_term`, o `x_mirror` e o
  `x_doc_cycle`, com `subject` e `detail`; a entrada do nó e o `schema_version` ficam iguais.
- **Um item de lista dentro do nó leva o caminho no código** (`form.type.node.x_term.labels.item`), nos dois leitores.
- **Nota de atualização:** se você já usa um dos nomes de perfil com outra forma, o gate mostra um código SHOULD
  novo. Medido antes da tag nos três adotantes: um usa (`x_severity` com valores em português, já convertidos). Converta os
  valores ou aceite uma vez com `--accept-regression`. A suíte vai a 390 casos.

## [4.18.0] - 2026-10-22

O KG-SSOT passa a falar inglês primeiro. As ferramentas, a documentação e os cadastros estão em inglês, e a tradução
completa para o português do Brasil vai ao lado. Contrato v4.10, sem mudança.

### Changed

- **As ferramentas imprimem em inglês por padrão.** `kg_validate`, `kg_gate`, `kg_vendor`, `kg_store`, `kg_migrate`,
  `kg_query`, `kg_diff`, `kg_conformance`, `kg_mcp`, `kg_prov_export`, `kg_release_notes` e a CLI do npm escolhem a
  língua como o gettext: `KG_SSOT_LANG`, depois `LANGUAGE`, `LC_ALL`, `LC_MESSAGES` e `LANG`. Um locale `pt_BR` (ou
  `KG_SSOT_LANG=pt-BR`) dá o português do Brasil; `C`, `POSIX` e o que não tem catálogo dão o inglês.
- **Nota de atualização:** o dado para máquina não muda com a língua: as chaves e a estrutura do JSON, os códigos de
  erro, os códigos de saída, o `place` (`nó X`, `aresta #n`) e o `path` do veredito, o lugar do `--where` e o TSV do
  `kg_migrate`. O texto para pessoas muda: a saída de terminal e, dentro do JSON, as frases de `message`, `hint` e
  `error`, que antes eram sempre em português e agora saem em inglês, a menos que o locale seja `pt_BR` (um runner de
  CI com `LANG=C.UTF-8` recebe o inglês). Compare pelo código, nunca pela mensagem. Se o seu CI procura texto na saída
  humana (`PASSA`, `✗ PIOROU`, `ENTRADA QUEBRADA`), fixe `KG_SSOT_LANG=pt-BR` ou case as duas línguas (`PASS`,
  `✗ WORSE`, `BROKEN INPUT`); melhor ainda, decida pelo código de saída.
- O servidor MCP fala inglês em qualquer locale: as descrições das ferramentas, as instruções, os erros e o texto dentro
  dos resultados são protocolo (e prompt para o modelo), e por isso não dependem mais do ambiente do servidor. Um gate
  externo (`--gate-cmd`) chamado pelo servidor recebe `KG_SSOT_LANG=en` pelo mesmo motivo. A vitrine do Claude Desktop
  é traduzida pela localização da extensão.
- Como no gettext, o `LANGUAGE` só vale quando o locale efetivo não é o `C`: `LC_ALL=C` força o inglês mesmo num
  desktop com `LANGUAGE=pt_BR:en`.
- A documentação é escrita em inglês e traduzida para o português do Brasil: `README.md` e `README.pt-BR.md`,
  `ADOPTING.md` e `ADOPTING.pt-BR.md`, `spec/conformance/README.md` e o `.pt-BR.md` dele, e o manual em `docs/manual/`,
  com a tradução em `docs/manual/pt-BR/`. Os capítulos do manual passam a ter nome de arquivo em inglês
  (`04-contract.md`, `05-tools.md`, ...); os capítulos em português ficam com os nomes de antes em `pt-BR/`.
- Os cadastros estão em inglês: os README do PyPI e do npm, a descrição no MCP Registry e a extensão do Claude Desktop
  (`.mcpb`), que leva a localização pt-BR (`mcpb-resources/pt-BR.json`) para o cliente configurado em português.
- O `llms.txt` e o `llms-full.txt` estão em inglês e leem a documentação em inglês.

### Added

- `tools/kg_i18n.py` e o catálogo `locale/pt_BR/LC_MESSAGES/kg-ssot.po` (formato gettext, 446 mensagens). Eles vão na
  release, no perfil `gate` e no pacote Python; o `kg_vendor.py update` os traz com a tag. Sem eles, as ferramentas
  vendoradas não iniciam.
- O `kg_migrate plan --json` informa a entrada quebrada também em JSON (`{"error": ..., "reason": "broken_input"}`,
  saída 2). O erro de uso do parser de argumentos também sai 2, mas não escreve nada no stdout, então um script
  distingue os dois sem casar texto.
- `kg_store.InsideGitWorktree`, uma subclasse de `StoreError` para a raiz do disco ou do versionado dentro de uma
  worktree git, para quem escolhe o backend decidir pelo tipo, e não pela mensagem.

## [4.17.2] - 2026-10-22

O servidor MCP diz ao cliente quais ferramentas só leem. Contrato v4.10, sem mudança.

### Adicionado

- Toda ferramenta do `kg_mcp` passa a anunciar as anotações de ferramenta do MCP: `kg_validate`, `kg_get`, `kg_list`,
  `kg_query`, `kg_history` e `kg_schema_help` só leem e são idempotentes; `kg_write` e `kg_delete` são destrutivas.
  Nenhuma sai do armazém local (`openWorldHint: false`). O cliente pode dispensar a confirmação da leitura e pedir a
  da gravação e da remoção. São dicas; quem decide o que é gravado segue sendo o gate do armazém.

## [4.17.1] - 2026-10-22

Correções de campo na consulta e no diff, achadas pelos adotantes no primeiro uso real da 4.17.0. Contrato v4.10, sem
mudança.

### Modificado

- O `kg_query --root` e o `kg_diff --from` deixam de fora, por padrão, o código vendorizado e os fixtures de teste
  (`vendor/*`, `fixtures/*`, `*/fixtures/*`, `docs/materials/*`). Num adotante, o `--root` lia 411 grafos para 29
  reais. `--no-default-excludes` lê tudo; o caminho dado explicitamente nunca é excluído.
- O JSON do `kg_query` passa a dizer a raiz do corpus (`root`).

### Adicionado

- O `kg_diff` marca como renomeação o campo renomeado com o mesmo valor (`renamed_from` e `renamed_to`). As duas
  entradas ficam no JSON, então o formato `kg-ssot.diff/1` não muda; só o valor não trivial e único dos dois lados é
  pareado.
- Os testes da consulta e do diff rodam no CI.

## [4.17.0] - 2026-10-21

Consulta, projeção e diff de um corpus inteiro de grafos. Contrato v4.10, sem mudança.

### Adicionado

- `kg_query.py`: seleciona nós em muitos grafos (id, prefixo, tipo, status, plano, camada, palavras do label, a fila
  dos abertos, os não conferidos desde uma data, a vizinhança de um nó) e projeta cada aresta com o label da outra
  ponta, local ou externa, com paginação por cursor. Formato `kg-ssot.query/1` (`spec/query.schema.json`).
- A ferramenta `kg_query` no servidor MCP, restrita à área do armazém de quem chama, com teto de bytes por página.
- `kg_diff.py`: compara dois grafos, ou tudo o que mudou entre duas revisões do git, alinhando pelo id do nó e campo a
  campo, lendo o git sem checkout. `--ignore` tira um campo que um gerador recarimba. Formato `kg-ssot.diff/1`
  (`spec/diff.schema.json`).
- Os comandos `kg-query` e `kg-diff` no PyPI; o MCPB lista 8 ferramentas.
- Dois casos de conformidade (356 em `latest/`).

## [4.16.1] - 2026-10-21

Contrato v4.10: o leitor de referência e o leitor JavaScript concordam em três casos raros do YAML. Nenhum veredito
da referência muda, e nenhum dos 1.633 grafos reais medidos em quatro repositórios muda de código.

### Corrigido

- A ordem dos erros segue o documento: a chave repetida que vem antes de uma âncora repetida ou de um alias sem âncora
  dá `parse.duplicate-key`, como no leitor JavaScript.
- Leitor JavaScript: a linha vazia depois de uma quebra escapada entre aspas duplas é uma quebra de linha, como pede a
  especificação do YAML; o BOM no começo não conta como coluna.
- Cinco casos de conformidade (354).

## [4.16.0] - 2026-10-21

O gate sem atrito. Contrato v4.9, sem mudança.

### Modificado

- A base do gate é uma pasta, `.kg-ssot/gate/`, com um registro por grafo pelo `meta.id`: branches que mexem em grafos
  diferentes mexem em arquivos diferentes, e a base mergeia sem conflito.
- A troca de identidade do contrato sem veredito trocado passa com aviso (rc 0); `--strict-identity` volta ao
  comportamento antigo. O vendor confere os schemas contra o carimbo.

[Unreleased]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.19.1...HEAD
[4.19.1]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.19.0...kg-ssot-v4.19.1
[4.19.0]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.18.0...kg-ssot-v4.19.0
[4.18.0]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.17.2...kg-ssot-v4.18.0
[4.17.2]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.17.1...kg-ssot-v4.17.2
[4.17.1]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.17.0...kg-ssot-v4.17.1
[4.17.0]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.16.1...kg-ssot-v4.17.0
[4.16.1]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.16.0...kg-ssot-v4.16.1
[4.16.0]: https://github.com/marciocar/kg-ssot/compare/kg-ssot-v4.15.1...kg-ssot-v4.16.0
