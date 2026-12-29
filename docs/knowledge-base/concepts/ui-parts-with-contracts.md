# Peças com contrato: o método para telas que não divergem

> **Versão**: 1.0.0 | **Última atualização**: 2026-12-29 | **Categoria**: Conceitos
> Quando a mesma coisa aparece em vários lugares da tela, ela é **uma peça só**, com um **contrato** escrito e um
> **teste** que reprova quem a desenha por fora.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.0.0 |
| **Data de criação** | 2026-12-29 |
| **Categoria** | Conceitos |
| **Origem** | Pedidos do maestro em 28 e 29/12/2026, com as palavras abaixo |
| **Card** | SAC-1728 |
| **Grafo** | `docs/onion/graph/ui-parts-contract-2026-12.kg.yaml` (decisão `D_UI_PARTS_CONTRACT_METHOD_1229`) |
| **Estado** | Método desenhado e aprovado. A 1ª aplicação está em construção, e o teste ainda não rodou em uso real |

## 🎯 Quando usar

Use quando a mesma coisa aparece em **três lugares ou mais** e já mostra pelo menos um destes sinais:

- ela muda de cara, de palavra ou de ação conforme o painel;
- um conserto na tela precisa ser repetido em mais de um arquivo;
- uma parte da tela mostra o dado novo e outra segue com o velho.

Não use para um elemento que existe num lugar só. O contrato custa trabalho, e ali ele não protege nada.

**A ressalva mais forte vem de quem defende contratos.** Nathan Curtis diz que, com 25 peças simples numa plataforma só,
isso não importa e não se deve gastar com isso. Por isso o método não pede contrato para tudo, só para a peça que passa
na régua acima. Se ela ainda não divergiu, uma função comum basta.

**De onde veio.** O maestro (a pessoa que decide pelo projeto) viu, na fábrica 3D da casa (uma tela em 3D que mostra o
trabalho em curso), painéis com ações e outros sem, e disse: «parece que essas
coisas deveriam ser mapeadas e ter contratos ou algo assim». Depois perguntou se o desenho tinha «as ações ali e
eventos», e aprovou a proposta: «aceito as recomendações do arquiteto». Por fim pediu: «mapeie e monte a documentação
disso para que isso nao se perca».

## 🗺️ Os seis passos

| # | Passo | O que sai dele |
|---|---|---|
| 1 | **Mapear** o que existe | uma lista datada: que peça aparece onde, com arquivo e linha, e em que diverge |
| 2 | **Desenhar a peça única** | os tamanhos dela, a ordem dos campos e a palavra de cada estado |
| 3 | **Escrever o contrato** | uma tabela que o programa lê, não um texto solto |
| 4 | **Ter um leitor só** | um lugar lê o dado e avisa todas as peças |
| 5 | **Criar o teste** | reprova quem desenha por fora; o que já existia entra numa lista que só encolhe |
| 6 | **Trocar em fatias** | um painel primeiro, com foto de antes e depois; os outros em seguida |

A pessoa dona do produto vê o desenho, com antes e depois, **entre o passo 3 e o passo 4**. Nada se constrói antes.

### 1. Mapear

Abra o código e a tela, e anote cada lugar que desenha a mesma coisa. Compare as palavras, a ordem, o tempo, a cor e as
ações. O mapa envelhece logo, porque cita linhas de código: guarde-o como retrato, com a data.

### 2. Desenhar a peça única

- Uma função decide **o que** a peça diz. Cada tamanho decide só **como caber**.
- O tamanho menor corta do fim. Ele nunca troca a ordem.
- Cada estado tem uma palavra só, na mesma cor, em todo lugar.
- Se um painel pede uma aparência que só ele usa, ele deve ter outra peça. Ação diferente por papel não conta.

### 3. Escrever o contrato

| Parte | A pergunta que ela responde |
|---|---|
| **Dados** | O que a peça recebe? O que acontece quando falta um campo? |
| **Tamanhos** | Que campos aparecem em cada um? |
| **Estados** | Quais são, com que palavra e que cor? Entram também «lendo», «vazio» e «sem medida» |
| **Ações** | O que a pessoa pode pedir aqui? Quando o botão fica apagado, qual é o motivo? |
| **Eventos que saem** | O que a peça avisa aos outros? |
| **Eventos que chegam** | O que faz a peça mudar? |
| **Quem pode pedir** | Que papéis podem pedir cada ação? Um agente de IA conta como papel |
| **Sem suporte** | O que aparece onde a peça não pode ser desenhada? No mínimo, um texto |
| **Quem usa** | Que arquivos chamam a peça? |
| **Versão** | Que número sobe quando um campo sai ou muda de sentido? |

«Quem pode pedir» e «Sem suporte» entraram depois do desenho aprovado. Elas, «Eventos que chegam» e «Versão» ainda
não têm conferência.

Cada evento tem um nome, os dados que leva e **um só emissor**. Um contrato só com os dados de entrada não basta: a
maior parte da divergência mora nos eventos e nos estados.

### 4. Ter um leitor só

Sem isso, cada painel relê na sua hora, e a tela discorda de si mesma. Com um leitor só, a mudança chega a todos os
tamanhos na mesma leitura. Se um aviso se perder, o leitor relê tudo em vez de tentar adivinhar.

**A regra do «feito».** Pedir não é fazer. A tela só diz «feito» quando uma leitura nova mostra a mudança. Antes disso,
diz o que sabe: pedido enviado, recebido, aceito, recusado ou vencido.

### 5. Criar o teste

São quatro conferências:

1. **Ninguém desenha por fora.** As palavras da peça só podem ser pedidas de dentro dela. O erro diz o arquivo, a linha
   e a função a chamar.
2. **O mesmo objeto diz o mesmo.** Um exemplo por estado passa por todos os tamanhos, e os campos em comum são iguais.
3. **O contrato é verdadeiro.** Todo arquivo listado em «quem usa» chama a peça, e toda peça citada existe.
4. **Ações e eventos cumprem o contrato.** Todo evento que sai é emitido por um só lugar, nenhum evento sai sem estar
   na tabela, e toda ação que fica apagada tem o motivo. Um pedido sem leitura nova nunca vira «feito».

As três primeiras já estavam no desenho aprovado. A quarta nasceu da revisão deste texto e **ainda não foi construída**.
Sem ela, a parte de ações e eventos do contrato é só uma promessa escrita.

O desenho antigo entra numa lista de exceções que **só encolhe** (a catraca da casa). Assim o teste nasce ligado, sem
obrigar a consertar tudo no primeiro dia. Ela não é a
[Catraca de decisões](decision-ratchet-doctrine.md), que trata de quem autoriza cada ato. O teste não julga espaço nem posição: isso se vê na foto.

Três cuidados que vêm de quem já fez, com os links na seção da comunidade:

- **Conte por arquivo.** Arquivo novo começa em zero, e o antigo só reprova se passar da própria conta.
- **Quem conserta baixa a conta no mesmo PR** (o pedido de entrada da mudança). Sem isso, sobra folga para o desenho antigo voltar.
- **O erro ensina a cura.** Ele diz o que trocar e pelo quê, não só que está errado.

### 6. Trocar em fatias

A primeira fatia tira o incômodo mais visível e já nasce com o contrato e o teste. Cada fatia vai ao ar e é vista antes
da seguinte.

## 🧪 Exemplo inventado: o pedido de uma cafeteria

O pedido aparece no telão, na lista do balcão e na página do cliente.

| Campo | Telão | Lista | Página |
|---|---|---|---|
| Número | sim | sim | sim |
| Estado | sim | sim | sim |
| Tempo | não | «preparando há 4 min» | com a hora de início |
| Itens | não | os 2 primeiros | todos |
| Ação | nenhuma | «Entregar», para a equipe | «Cancelar», para o cliente |

Um trecho do contrato:

```yaml
order:
  v: 1
  inputs: { number: required, state: required, started_at: optional, items: optional }
  missing: { started_at: sem hora, items: sem lista }
  sizes:
    board: [number, state]
    row: [number, state, time, items, action]
    page: [number, state, time, items, action]
  states:
    waiting: { word: na fila, color: neutral }
    preparing: { word: preparando, color: active }
    ready: { word: pronto, color: attention }
    delivered: { word: entregue, color: quiet }
    cancelled: { word: cancelado, color: quiet }
    unknown: { word: sem medida, color: dashed }
  list_states: { loading: lendo, empty: nenhum pedido, partial: pode faltar pedido }
  actions:
    deliver: { sizes: [row], who: [staff], enabled_when: [ready], reason: só dá para entregar o que está pronto }
    cancel: { sizes: [page], who: [customer], enabled_when: [waiting], reason: só dá para cancelar o que está na fila }
  fallback: "Pedido {number}: {state}"
  emits:
    order.deliver_requested: { number, at }
    order.cancel_requested: { number, at }
  reacts_to: [order.changed, order.cancel_answered]
  users: [board.js, counter-list.js, order-page.js]
```

O cliente pede para cancelar. A página diz «pedido de cancelamento enviado», e só diz «cancelado» quando
`order.changed` chega com o estado `cancelled`. O telão e a lista mudam na mesma leitura.

## 📖 Como cada parte se chama no mercado

O método não é invenção nossa. Ele junta práticas conhecidas.

| Parte | Nome conhecido | Fonte |
|---|---|---|
| O mapa | inventário de interface | [Brad Frost, 2013](https://bradfrost.com/blog/post/interface-inventory/) |
| Montar a tela por peças | *atomic design* | [Brad Frost, *Atomic Design*, cap. 2](https://atomicdesign.bradfrost.com/chapter-2/) |
| O contrato | contrato de componente | [Nathan Curtis, 2026](https://nathanacurtis.substack.com/p/component-contracts-and-schemas) |
| Eventos e estados no contrato | contrato de componente testável | [Harshit Vora, 2026](https://hackernoon.com/your-cross-platform-ui-isnt-parityits-drift-with-matching-pixels) |
| O leitor só | fonte única da verdade | [Redux, três princípios](https://redux.js.org/understanding/thinking-in-redux/three-principles) |
| O teste que protege o desenho | *architectural fitness function* (medida automática que diz se uma regra da arquitetura segue valendo) | [Thoughtworks Radar, 2018](https://www.thoughtworks.com/radar/techniques/architectural-fitness-function) |

**O que é nosso:** a escolha das linhas da tabela, a linha «Sem suporte» e o nome «peças com contrato», **proposto** em
29/12/2026, que o maestro ainda não confirmou.
«Catraca» é a tradução de *ratchet*, termo que outros times já usam.

**O que as fontes não resolvem.** «Contrato de componente» não tem um padrão único: são artigos e guias de quem pratica.
A tabela do passo 3 é a nossa escolha.

## 🖼️ Quando a peça vive numa interface rica

Interface rica é a que mostra painel, botão e formulário dentro de uma conversa ou de uma cena, às vezes montada por um
agente de IA. Ali o contrato vale mais ainda: quem monta a tela não é só uma pessoa. Quatro projetos abertos já resolvem
partes disso:

| Projeto | O que ele faz | O que levamos para o contrato |
|---|---|---|
| [A2UI](https://a2ui.org/specification/v1.0-evolution-guide/) | o agente descreve a tela em dados e só usa peças de um **catálogo**; na versão 1.0, o catálogo diz qual versão do protocolo segue e se cada função é chamada pelo programa que desenha, pelo agente ou pelos dois; outro campo pode exigir um gesto da pessoa | a linha «quem pode pedir», adaptada para papéis |
| [AG-UI](https://docs.ag-ui.com/concepts/events) | o estado chega inteiro ou em mudanças pequenas; se algo não bate, a tela pode pedir o estado inteiro de novo | a regra do leitor que relê |
| [json-render](https://json-render.dev/docs/catalog) | cada peça do catálogo declara dados, encaixes e uma descrição; as ações têm lista própria | o contrato como dado que o programa confere |
| [MCP Apps](https://modelcontextprotocol.io/extensions/apps/overview) | a tela roda isolada dentro da conversa; ela pede a ação, e quem hospeda controla o que é permitido | pedir não é fazer: a peça pede, outro decide |

A linha «Sem suporte», com o texto no lugar da peça, é escolha nossa.

**A regra para agentes:** o agente escolhe peças do catálogo e preenche os dados. Ele não inventa peça, cor nem palavra.
Pedido feito pela tela não vira autorização sozinho.

**O que não adotamos:** nenhuma dessas ferramentas entra por causa deste método. Copiamos as ideias. Adotar uma delas é
outra decisão, com o próprio estudo.

O que a casa já tinha estudado, em dois registros que ficam só no repositório do núcleo: a dissecação da interface
inteligente e do MCP Apps, de outubro de 2026 (`intelligent-ui-2026-10`), que recomendou aproveitar o mecanismo aberto e
não copiar o produto; e a pesquisa da interface de orquestração, de dezembro de 2026 (`orchestration-interface-2026-12`),
que recomendou uma fila do que espera a pessoa como vista principal.

## 👥 O que a comunidade faz (consulta de 29/12/2026, 00h23 UTC)

Consultamos Hacker News, GitHub e Lobsters, com foco nos últimos 30 dias, e a busca na web. Lemos os casos e as páginas
citados abaixo; do restante, só os títulos.

| Caso | O que mostra |
|---|---|
| [AutoGPT, outubro de 2026](https://github.com/Significant-Gravitas/AutoGPT/pull/16394) | cerca de 9.000 desenhos fora da regra entraram numa lista por arquivo; o novo reprova. Um [passo posterior](https://github.com/Significant-Gravitas/AutoGPT/pull/16411) apagou a camada antiga e tornou obrigatório baixar a conta; ainda restavam cerca de 2.100 casos |
| [Regent, outubro de 2026](https://github.com/leon-marzahn/regent/pull/107) | a mesma conta por arquivo, num projeto pequeno |
| [Lalia, 28/12/2026](https://github.com/pickforge/lalia/pull/179) (mesclado em 29/12, UTC) | os 101 achados antigos não travam; travam o desenho novo por fora e a exceção nova, que só o dono aceita |
| [Systomic](https://systomic.dev/), publicado no Hacker News em 07/12/2026 | ferramenta de conferência em que anotações na própria peça descrevem o contrato |

**O que isso confirma:** o teste com lista que só encolhe já é prática de outros times, não ideia nossa.

**O que as pessoas sentem agora.** A conversa mais movimentada que achamos em dezembro foi sobre [uma proposta de desenho
para o KDE](https://news.ycombinator.com/item?id=51046184), de 25/12, com 192 comentários. A falta de consistência entre
os aplicativos volta várias vezes. [Uma pessoa](https://news.ycombinator.com/item?id=51059216) descreve o mesmo problema
que deu origem a este método: às vezes há uma barra, às vezes um menu, às vezes os dois, e não se sabe o que está onde.

**Regra escrita não segura sozinha.** Em 28/12, [outra pessoa](https://news.ycombinator.com/item?id=51095519) contou que
o modelo de IA ignora com frequência a instrução de não encher a tela de texto, escrita nos arquivos de desenho dela. É um relato só, mas explica por
que o passo 5 é um teste, e não um texto.

**O que não achamos nas comunidades:** debate sobre o método em si. As publicações de dezembro sobre ferramentas, como Systomic,
[Astryx](https://news.ycombinator.com/item?id=51076046) e [AG-UI](https://news.ycombinator.com/item?id=50746304), tinham
no máximo 2 pontos e nenhum comentário. O Lobsters não trouxe nada do tema, e a busca não devolveu nada do Reddit. Também
não achamos projeto que já teste os **eventos**; Vora, na tabela acima, propõe isso, e o nosso ainda não o faz. Ausência de crítica não é prova de que funciona.

**O aviso que veio junto:** regra que acusa o que é aceitável faz as pessoas desligarem a conferência
([Ravi Rawal, outubro de 2026, em tradução](https://guibai.dev/a/7701902591035605030/en/), sobre aplicativos Android). Comece por poucas regras certas.

## ⚠️ Onde o método falha

- **Contrato que ninguém confere.** Curtis avisa que um contrato velho é pior que nenhum, porque as pessoas confiam
  nele. A parte da tabela que nenhum teste lê deve ganhar teste ou sair.
- **A mesma decisão escrita em dois lugares.** Eles vão se contradizer. A palavra, a cor e o tempo moram num lugar só.
- **Uma peça para tudo.** Cheia de exceções, ela fica pior que duas peças.
- **Palavra escrita direto no código.** Quem não passa pelo grupo de palavras da peça escapa da conferência 1.
- **O método não diz se a peça é a certa para a tela.** Isso é de quem usa: mostre antes de construir.

## ✅ Para começar em outro projeto

1. Escolha **um** objeto que passa na régua de «Quando usar».
2. Faça o mapa dele e mostre as diferenças.
3. Copie a tabela do passo 3 e preencha.
4. Mostre o antes e o depois a quem decide.
5. Construa a primeira fatia com o contrato e o teste juntos.

## 🔗 Ligações

- [Linguagem Simples por superfície](plain-language-by-surface.md): a palavra que a pessoa lê na tela
- [Catraca de decisões](decision-ratchet-doctrine.md): quem decide cada ato que um botão pede
- [Projeção em cena](scene-projection.md): a cena 3D que lê os dados da casa
- Contexto de design (por padrão `docs/design-context/`, a pasta que cada casa escreve para si): cores e identidade, que alimentam a peça
