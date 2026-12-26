---
title: "Manual de uso — a cena do Onion em 2D e 3D"
category: concepts
tags: [scene, cena, visor, 3d, batuta, manual]
status: candidato
date: 2026-12-20
---

# Manual de uso — a cena do Onion em 2D e 3D

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.1.0 |
| **Categoria** | Concepts |
| **Data** | 2026-12-20 (card KG-157); trabalho do posto, estado em segundos e pedidos em 2026-12-26 |
| **Aplicação** | Subir a cena, abrir o 2D e o 3D, ler a tela e resolver os problemas comuns |
| **KBs irmãs** | [scene-projection.md](scene-projection.md) (o que a cena é e o que garante) · [scene-authoring-guide.md](scene-authoring-guide.md) (como criar) |
| **Mapa** | `docs/onion/scene-map.html` (no core: HTML autocontido, abre no navegador sem rede) |

> Este manual diz **como usar**. As garantias e os limites estão na KB
> [scene-projection.md](scene-projection.md). Cada tecla e cada comando daqui foi conferido no código de
> `.claude/utils/scene/` em 2026-12-20. O que trata do `--operator`, do trabalho do posto e dos pedidos foi rodado
> em 2026-12-26 com dados sintéticos.

---

## 1. O que é a cena

A cena mostra o estado das sessões como um lugar. Cada sessão é um **ator** numa **estação**. As estações
ficam em **salas**. O estado vem do retrato do pulso da batuta. Na cena do dono (`--operator`), a lista viva de sessões
corrige esse estado em segundos. A cena só lê: ela não muda nada.

Há dois visores com o mesmo conteúdo:

- o **2D**, um desenho plano (SVG), no endereço `/`;
- o **3D**, uma fábrica em perspectiva (WebGL), no endereço `/3d`.

## 2. Subir a demo

A demo usa uma cena e um retrato **sintéticos**. Nada nela é dado real.

```bash
python3 -I .claude/utils/scene/scene_server.py --demo
```

O servidor imprime o endereço, por exemplo `scene-server: http://127.0.0.1:4180/ (read only; snapshot …)`.
Abra esse endereço no navegador. A porta padrão é 4180. Para outra porta, use `--port`:

```bash
python3 -I .claude/utils/scene/scene_server.py --demo --port 4190
```

O retrato da demo é de 2026-12-12. Por isso a demo sempre abre com a faixa **âmbar** «Atrasada»: o retrato
passou do limite de 20 min da fonte. Isso é o comportamento certo.

## 3. Subir a cena real

A cena real lê o retrato que o pulso da batuta grava.

1. Grave um retrato (ou deixe um relógio gravar):

   ```bash
   bash .claude/validation/baton-pulse.sh <repo> --snapshot
   ```

   O retrato vai para `pulse-latest.tsv` e `pulse-latest.meta`, na pasta `${BATON_STATE_DIR}` ou em
   `${XDG_STATE_HOME:-~/.local/state}/onion/baton`.
   No core, o relógio é o `ops/baton-pulse-timer.sh` (core-only), e ligá-lo é ato do maestro. Os detalhes estão na KB, em «Como agendar o retrato».

2. Suba o servidor com a sua cena:

   ```bash
   python3 -I .claude/utils/scene/scene_server.py --scene <sua-cena>.yaml
   ```

   Para ler um retrato fora da pasta padrão, passe `--tsv <arquivo>`.

3. Para ver a **sua** cena por inteiro, acrescente `--operator`:

   ```bash
   python3 -I .claude/utils/scene/scene_server.py --scene <sua-cena>.yaml --operator
   ```

   Só com ele saem o trabalho de cada posto (seção 6), o estado das sessões em segundos e o texto dos pedidos. Se o
   servidor roda de um checkout e o pulso mede outro, diga qual com `--repo <checkout do pulso>`.

   > O `--operator` mostra títulos de cards e de PRs. Use-o só para você. Sem ele, o resto da resposta ainda traz os nomes
   > das sessões: para publicar, use o tour congelado (seção 11).

O servidor confere a cena com o lint antes de subir. Cena com defeito não sobe: ele lista os defeitos e sai
com código 1.

### Ver de outra máquina

O servidor só escuta em `127.0.0.1`. Para ver de outra máquina, abra um túnel SSH:

```bash
ssh -L 4180:127.0.0.1:4180 <host>
```

Depois abra `http://127.0.0.1:4180/` na sua máquina. Use `127.0.0.1` ou `localhost` no endereço: outro
nome recebe 403.

## 4. Abrir o 2D e o 3D

- **2D:** `http://127.0.0.1:4180/`. O link «Ver em 3D» no topo leva ao 3D.
- **3D:** `http://127.0.0.1:4180/3d`. O link «Ver em 2D» no topo leva de volta.
- O endereço antigo `/index3d.html` redireciona para `/3d`.

Se o navegador não consegue desenhar o 3D, a página volta sozinha ao 2D e diz por quê (veja a seção 13).

## 5. Ler a tela

### O topo

| Elemento | O que diz |
|---|---|
| Título | o título da cena |
| **Sua vez N** | quantos atores esperam você. Clique para abrir a lista. Cada item leva ao ator. |
| **Seu próximo passo** | a ação do primeiro ator que espera você. Clique para ir até ele. Some quando ninguém espera. |
| **Tour** | liga e desliga o tour guiado |
| **Som** | liga e desliga o som. Começa desligado. |
| **1×** / **1,5×** | a velocidade do tour |
| **Ponto ao vivo** | o frescor do retrato, numa linha (veja abaixo) |
| Teclas | um resumo das teclas e o link do outro modo |

### O ponto ao vivo e a faixa

A faixa ao lado do ponto diz o veredito, a fonte e a hora, numa linha só.

| Ponto | Faixa | Quer dizer |
|---|---|---|
| verde | «Ao vivo · fonte às HH:MM» | retrato fresco |
| **âmbar** | «Atrasada · fonte das HH:MM» | o retrato passou do limite (`stale_after`) da fonte |
| **âmbar** | «Parcial · fonte das HH:MM» | o retrato saiu degradado (parte das fontes não foi medida) |
| **âmbar** | «Servidor calado há mais de 1 min · último HH:MM» | o servidor não responde há 60 s |
| vermelho | «Recusado · motivo» | o retrato tem outra forma e foi recusado |
| cinza | «Não medido · motivo» | não há retrato, ou ele não pôde ser lido |
| cinza | «Retrato congelado em …» | o tour público: nada ali é ao vivo |

O motivo inteiro não cabe na faixa. Para lê-lo, pare o mouse sobre o ponto: ele aparece na dica. O leitor de
tela lê o motivo inteiro.

Quando o ponto não está verde, as figuras esmaecem e a cápsula «Sua vez» e o «Seu próximo passo» ficam âmbar: o dado
velho não pode parecer fresco.

### A luz da sala

A luz também diz a idade do retrato. O retrato fresco tem luz cheia. A luz cai aos poucos até o limite da
fonte. O retrato atrasado deixa a cena bem escura, e o servidor calado, a fonte ausente ou recusada deixam
ainda mais escura. Uma sala em que nenhum ator casou uma linha do retrato fica no escuro, mesmo com a fonte
fresca: ali o retrato não diz nada.

### As estações e os atores

- Cada **estação** tem uma cor de identidade e um número (01, 02…). No 3D, ela pode ter um objeto que diz o
  ofício: estante, câmera, mesa com monitor, antena ou rack.
- Cada **ator** tem uma pose, uma cor e uma frase pelo estado. Exemplos da demo: trabalhando, acenando (precisa
  de você), descansando, «!» vermelho (fora do ar).
- Passe o mouse (ou o foco do teclado, no 2D) sobre o ator para ver a dica.
- Clique no ator (ou Enter e Espaço no 2D) para abrir o **painel**. O painel diz a frase do estado, a próxima
  ação, como o retrato mediu o ator («Medido como: em atividade») e as colunas conhecidas («Ociosa há»,
  «Fila», «Detalhe», «Referência»). O botão «Fechar» ou o Esc fecham o painel.

### «O que espera você»

O ator que espera você ganha destaque: no 3D, um anel verde no chão e uma seta acima da estação do primeiro;
no 2D, uma seta e uma borda verdes. A cápsula «Sua vez» conta todos. O botão «Seu próximo passo» e a tecla
**G** fazem o **foco guiado**: a vista vai até o ator, as outras estações escurecem e o painel abre. No 3D,
um caminho se acende do hub até a estação. Esc desfaz.

### O minimapa (só no 3D)

No canto do 3D há um minimapa: uma célula por estação, na cor dela. O contorno diz o estado (verde: espera
você; azul: alguém trabalha). Clique numa célula para voar até a estação. Clique no fundo do minimapa para
voltar ao chão inteiro.

### O hub de despacho e o card viajando

À frente da primeira sala fica o **hub de despacho**. Ali aparecem as **ofertas de card**: os cards que o
pulso oferece a uma sessão. Cada oferta mostra só o id («oferta: KG-12»), nunca o título.

- Quando uma oferta nova chega, ela **viaja** do hub até a estação do ator de destino (no 3D). No 2D, a
  etiqueta aparece na estação e ganha destaque até o próximo retrato.
- Oferta sem destino fica no hub.
- O hub mostra até 8 ofertas. O resto aparece como «+N fora da cena».
- O retrato agendado não traz ofertas. Nesse caso o hub diz «ofertas não medidas neste retrato», nunca zero.

### O que mudou

Quando um ator muda de estado entre dois retratos, a estação dele **pisca** na cor dela por pouco mais de
1 s, e o ator fica marcado até o próximo retrato. O primeiro retrato não pisca nada. A perda e a volta da
medição também não piscam.

### De onde vem o estado do ator

| Como o servidor subiu | De onde vem o estado | De quanto em quanto tempo muda |
|---|---|---|
| sem `--operator` | só do retrato | quando o pulso grava um retrato (no core, a cada 10 min) |
| com `--operator` | da lista viva de sessões desta máquina; na falta dela, do retrato | a lista é lida a cada 10 s, com a página aberta |

- Uma sessão só vira **ausente** quando falta em **duas leituras boas seguidas**. Uma leitura que falha não apaga ninguém: a
  última boa vale por até 20 s, e depois disso vale o retrato ou «Não medido».
- A sessão de **outra máquina** segue o retrato dela, também com `--operator`.
- Uma **parada por ordem** (o `parked.tsv` da pasta do pulso) vale na hora, sem esperar o retrato. A sessão que está
  trabalhando continua «Trabalhando agora».
- Cada ator diz a origem em `state_from`, no `/api/state`: `live` (lista viva) ou `snapshot` (retrato), com a hora e a idade.

## 6. O trabalho de cada posto

Com `--operator`, o servidor diz o que cada posto tem de trabalho real. São quatro números:

| Número | Campo | O que conta |
|---|---|---|
| Em andamento | `in_progress` | os cards que alguém começou |
| Prontos | `ready` | os cards que já podem começar |
| PRs abertos | `prs` | os PRs abertos do repo do posto, de qualquer pessoa |
| Entregas das últimas 24 h | `merged_24h` | os PRs que entraram no `main` nas últimas 24 h |

> **Onde ver:** os números saem no bloco `work` do `/api/state`. O 2D e o 3D desta pasta **ainda não os desenham**: eles são
> para um visor que os mostre, ou para ler por comando.

```bash
curl -s http://127.0.0.1:4180/api/state | python3 -m json.tool | grep -A 30 '"totals"'
```

Exemplo, com dados inventados:

```json
"totals": {
    "core": {"in_progress": 0, "ready": 1, "prs": 1, "merged_24h": 1},
    "hub":  {"in_progress": 1, "ready": 1, "prs": 1, "merged_24h": null}
}
```

Leia assim: o `core` não tem card em andamento, e isso foi medido. No `hub`, as entregas **não foram medidas**.

### Zero, «não medido» e o traço

- **`0`** quer dizer: medimos, e não há nenhum.
- **`null`** quer dizer **não medido**: não sabemos. Nunca o leia como zero.
- Um visor que desenha o bloco deve mostrar `null` como «não medido» ou como um traço (—), nunca como 0.
- O total pode ser `null` e a lista `items` trazer alguns itens: eles existem, mas pode haver outros.

### De onde vem cada número e que idade ele tem

O servidor não consulta a rede. Ele lê o que outras peças já gravaram nesta máquina:

| Número | De onde vem | Quando a fonte se renova |
|---|---|---|
| Em andamento e prontos | os cards que o pulso leu do task manager, mais os guardados nesta máquina que ainda não subiram | os do task manager, na rodada do pulso; os desta máquina, no máximo uma vez por minuto |
| PRs abertos | o censo de PRs, gravado pelo pulso com `--pr-census` | na rodada do pulso |
| Entregas | o `git log` de `origin/main` no checkout do posto | lido no máximo uma vez por minuto, mas só sabe o que o último `git fetch` trouxe |

A idade está em `work.sources`: `at` é a hora da fonte, `age_s` é a idade em segundos e `reason` diz o que faltou. O
`status` diz se dá para confiar:

| `status` | Quer dizer |
|---|---|
| `measured` | medido por inteiro |
| `degraded` | medido em parte; o `reason` diz o que falta |
| `stale` | a fonte tem mais de 25 min; os números são os últimos conhecidos |
| `unmeasured` | não medido |

### Um repo conta num posto só

Se o mesmo repo tem posto aqui e em outra máquina, o trabalho aparece só no daqui. O campo `counted_at` diz em que ator ele
foi contado. Assim, somar os postos nunca conta o mesmo card ou PR duas vezes. Um card com dois donos no título
(`[a/b]`) é a exceção: ele aparece nos dois.

## 7. O que faz um pedido aparecer

O posto fica verde, com «Precisa de você: há um pedido aberto», quando há ao menos um destes:

1. uma **pergunta** registrada para você (`maestro-ask.sh`);
2. uma **sessão** parada, esperando resposta ou permissão;
3. um **PR verde de outro repo** cujo merge é seu.

O pedido só acende o posto quando a fonte dele é atual. Uma fonte com mais de 25 min não acende nada.

### Diga quais merges são seus: `maestro-merge-repos.txt`

O censo sabe que um PR está verde, mas não sabe quem faz o merge. Você diz isso numa lista, na pasta do censo
(`${ONION_CALLS_DIR}` ou `${XDG_STATE_HOME:-~/.local/state}/onion/calls`). É um `dono/nome` por linha, e `#` comenta.

Grave em outro nome e renomeie. A cena lê o arquivo a cada pedido, e um arquivo pela metade esconderia pedidos:

```bash
cd "${ONION_CALLS_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/onion/calls}"
cat > maestro-merge-repos.txt.new <<'EOF'
# repos em que o merge é meu
example-org/demo-hub
example-org/demo-site
EOF
mv maestro-merge-repos.txt.new maestro-merge-repos.txt
```

| A lista | O que vira pedido |
|---|---|
| não existe | todo PR verde de outro repo, e o motivo da fonte avisa que ela falta |
| tem repos | só os PRs desses repos; os outros são contados no motivo e seguem no trabalho do posto |
| está vazia ou só tem comentário | nenhum PR |
| não se lê, ou tem uma linha fora da forma `dono/nome` | todo PR verde de outro repo, com a fonte `degraded` |

Cada repo da lista precisa estar também em `foreign-repos.txt`, na mesma pasta: é ele que diz ao censo quais repos medir.
O repo que falta lá é contado no motivo, e a fonte sai `degraded`.

## 8. Teclas

As teclas valem nos dois visores, salvo onde a tabela diz. Elas não valem com Ctrl, Alt ou Cmd apertados,
nem dentro de um campo de texto.

| Tecla | 2D | 3D |
|---|---|---|
| **1** a **9** | destaca a estação desse número e abre o painel do primeiro ator dela | voa até a estação e abre o painel do primeiro ator dela |
| **0** | volta à vista do chão inteiro | voa ao chão inteiro |
| **W A S D** | — (não anda no 2D) | anda a câmera pelo chão |
| **G** | foco guiado até o que espera você | foco guiado até o que espera você |
| **T** | inicia ou para o tour | inicia ou para o tour |
| **M** | liga ou desliga o som | liga ou desliga o som |
| **Esc** | para o tour, fecha o painel, desfaz o foco guiado e fecha a lista «Sua vez» | o mesmo |
| **Tab** | o 1º Tab vai ao 1º ator; Shift+Tab volta ao cabeçalho | o mesmo |
| **Enter** ou **Espaço** no ator | abre o painel | abre o painel (o ator é um botão) |

Notas:

- As teclas 1 a 9 só alcançam as nove primeiras estações. Para as outras, use o minimapa (3D) ou o mouse.
- A tecla de uma estação que não existe não faz nada.
- Maiúscula vale igual (W ou w).
- Segurar T ou M não liga e desliga em rajada.
- As teclas de navegação (1–9, 0, G) param o tour: quem navega toma o controle. No 3D o WASD também para; no 2D o
  WASD não faz nada.

## 9. Mouse, toque e celular

### No 3D

- **Arrastar** com o botão esquerdo (ou com um dedo) desloca a câmera pelo chão. O arrasto só começa depois de
  6 px: um toque curto num ator abre o painel.
- **Roda do mouse** aproxima e afasta. Rolar para baixo afasta.
- **Pinça** com dois dedos aproxima e afasta.
- O gesto para o tour e desfaz o foco guiado.
- O botão direito e o do meio ficam com o navegador.
- O gesto vale igual com movimento reduzido: ele não tem voo nem inércia.

### No 2D

Clique ou toque no ator para abrir o painel. A página rola normalmente.

### No celular (tela de até 480 px)

- O cabeçalho esconde o texto das teclas e fica com o link do outro modo.
- O 3D enquadra pela largura. Para ver o fundo da fábrica, arraste.
- O painel vira uma gaveta no rodapé, com até 55% da altura.
- O minimapa encolhe e continua visível.
- O 2D rola de lado: o texto fica legível em vez de encolher.

## 10. O tour guiado

O tour passa por cada estação e mostra uma legenda com o nome, o ofício e quem está lá agora.

- **Iniciar:** botão «Tour» ou tecla **T**. Para começar sozinho ao abrir a página (quiosque, captura), use
  `?tour=1` no endereço: `http://127.0.0.1:4180/3d?tour=1`.
- **Parar:** T de novo, Esc, as teclas 1–9, 0 e G ou, no 3D, o WASD e um gesto de mouse ou toque.
- **Velocidade:** o botão «1×» troca para «1,5×» e de volta.
- **Duração:** cerca de 3 min a 1×. Na demo, com 4 estações, são 156 s. Acima de 21 estações passa de 3 min.
- No 3D cada parada voa a câmera. No 2D a estação é destacada e a legenda aparece embaixo do chão.

## 11. O tour público congelado

O tour público mostra a cena a quem não roda o core. É uma pasta estática: abre sem servidor, até por
duplo clique (`file://`).

```bash
# a partir da demo
python3 -I .claude/utils/scene/scene_tour.py --demo --out <pasta>
# a partir de uma cena e de um retrato
python3 -I .claude/utils/scene/scene_tour.py --scene <cena.yaml> --tsv <pulse-latest.tsv> --out <pasta>
```

- `<pasta>` não pode existir com conteúdo nem ser um link simbólico.
- Abra `<pasta>/index.html` (2D) ou `<pasta>/3d.html` (3D).
- O topo diz «Tour: retrato congelado de …». A faixa diz «Retrato congelado em …», sem âmbar.
- O tour não envia nada e não busca nada na rede.
- O gerador recusa (código 1) o retrato com caminho de máquina, e-mail, IP, URL ou token no texto (só os padrões
  que ele nomeia: confira o texto da cena antes de publicar), e o que a
  varredura de vazamento das portas achar. Nada sai pela metade: ou a pasta fica pronta, ou nada é escrito.
- Gerar o tour não publica nada. Publicar a pasta é um ato seu, à parte.
- Hoje o tour público não desenha os objetos de cena, a legenda não traz o ofício da estação e o hub diz
  «ofertas não medidas»: esses campos ficam fora da lista de permissão do gerador.

## 12. Som

- O som começa **desligado**. Ligue com o botão «Som» ou com a tecla **M**.
- A escolha fica guardada no navegador e volta na próxima visita.
- Nada toca antes do seu primeiro clique ou tecla na página. É a regra dos navegadores.
- São três sons curtos: estado novo chegou (dois tons subindo), parada do tour (um tom) e um ator mudou de
  classe (dois tons descendo).
- Com **movimento reduzido** no sistema, o som fica mudo, e o botão diz «Som: ligado (mudo)».

## 13. Carregando, vazio e erro

| O que aparece | Quer dizer | O que fazer |
|---|---|---|
| «Carregando» na faixa | o visor ainda não recebeu a primeira resposta | espere alguns segundos |
| «Não medido · o retrato pulse-latest.tsv não existe» e todos os atores «não medido» | não há retrato | grave um retrato (`baton-pulse.sh <repo> --snapshot`) ou ligue o relógio |
| «Não medido: a cena não carregou (…)» | o visor não leu `/api/scene` | confira se o servidor está no ar; o 3D tenta de novo sozinho |
| «Recusado · cabeçalho do retrato fora do contrato» | o retrato tem outra forma | atualize o Onion: o pulso e a cena mudam juntos |
| Atores com «Sem linha no retrato para este ator» | o retrato foi lido, mas nenhuma linha casou com o ator | confira o `binding.match` do ator na cena |
| Posto com «Ativa há pouco» | a sessão mexeu em algo há menos de 20 minutos, e nada prova que ela trabalha agora. Nos postos de outra máquina aparece mesmo com a sessão ocupada, se o retrato chega sem a prova | nada: com a prova ele diz «Trabalhando agora», e parado passa a «Ociosa» |
| Ator com «Ainda sem fonte de sinal» ou «Sem sessão aberta agora» | nenhuma linha casou, e a cena declara a causa na `absent_sentence` do ator: ninguém mede este posto ainda, ou a sessão dele está fechada | nada: ele muda quando ganhar uma fonte, ou quando a sessão abrir |
| Cena sem atores | a cena não declara atores | veja o manual de criação |

O servidor já diz o estado da tela em `/api/state`, no campo `view` (`ready`, `empty` ou `error`, com o motivo em
`view_reason`). Os visores ainda não desenham uma tela própria para ele: hoje o sinal é a faixa e as frases dos
atores.

## 14. Movimento reduzido

Com a opção de movimento reduzido ligada no sistema:

- a câmera **corta seco** em vez de voar (teclas, minimapa, tour e foco guiado);
- as estações não piscam, a seta e as luzes ficam paradas;
- o card aparece direto no destino, sem viajar;
- o som fica mudo.

Para conferir: no console do navegador (F12), `matchMedia('(prefers-reduced-motion: reduce)').matches` dá `true`. Para ligar o movimento: no Windows, Configurações → Acessibilidade → Efeitos visuais → «Efeitos de animação»; no Mac, Ajustes → Acessibilidade → Tela → desligue «Reduzir movimento»; só no Chrome, F12 → ⋮ → More tools → Rendering → «Emulate CSS media feature prefers-reduced-motion» = `no-preference`.

## 15. Problemas comuns

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| `NOT MEASURED: a porta 4180 em 127.0.0.1 não abriu` | a porta está ocupada | use `--port <outra>` |
| O servidor sai com `the scene has defects` | a cena tem defeito no lint | rode `python3 -I .claude/utils/scene/scene_lint.py <cena>` e corrija cada linha |
| O navegador recebe 403 | o endereço não é `127.0.0.1` nem `localhost` com a porta certa | abra o endereço que o servidor imprimiu, ou use o túnel SSH |
| A faixa fica âmbar na demo | o retrato da demo é antigo | é esperado |
| A faixa fica âmbar na cena real | o retrato passou do limite, ou o servidor parou | grave um retrato novo; confira o relógio; confira se o servidor está no ar |
| «3D indisponível: este navegador não tem WebGL» | o navegador não tem WebGL | use o 2D, ou outro navegador |
| «3D indisponível: o WebGL deste navegador não compilou o desenho (shader)» | o WebGL falhou ao montar o desenho | use o 2D; avise quem mantém a cena |
| «3D parou: o contexto WebGL foi perdido» | a placa de vídeo reiniciou | clique em «tentar o 3D de novo» |
| O hub diz «ofertas não medidas neste retrato» | o retrato agendado não traz ofertas | é esperado; as ofertas só vêm de um pulso rodado com `--self` |
| O 3D abre mas nada se mexe | o sistema pede movimento reduzido (seção 14), ou a aba está oculta | confira no console e ligue os efeitos de animação (seção 14) |
| O console mostra erro de CSP com `fonts.googleapis.com` vindo de `about:srcdoc` | uma extensão do navegador tentou carregar fonte externa; a cena não carrega nenhuma | nada a fazer: a política da página barrou, como deve |
| O posto não aparece | a cena não declara esse repo, nem o descobre (`discover`); ou a sessão abriu depois do último retrato | declare o ator, ou espere o próximo retrato (até 10 min no core). Para ele nascer em segundos, nomeie o repo em `discover.functions` e suba com `--operator` |
| O posto aparece e diz «Aberta: estado não medido» | a sessão está aberta, mas a lista viva não diz se ela trabalha, ou o `parked.tsv` não pôde ser lido | espere a próxima leitura; se durar, confira o `parked.tsv` |
| `work` sai vazio | o servidor subiu sem `--operator`, ou com `--demo` | suba com `--operator` |
| Um número do trabalho não aparece (`null` ou traço) | não foi medido | leia o `reason` da fonte em `work.sources` e siga as linhas abaixo |
| `in_progress` e `ready` em `null` | o pulso ainda não gravou os cards, a lista veio cortada, ou o servidor olha outro checkout | rode o pulso; confira o `--repo` |
| `prs` em `null` | o repo não está em `foreign-repos.txt`, ou o censo não conseguiu medi-lo | acrescente o repo e espere a próxima rodada com `--pr-census` |
| `merged_24h` em `null` | o checkout não está no registro de posse, está há mais de 25 min sem `git fetch`, ou tem no `main` um commit sem número de PR | rode `git fetch origin` naquele checkout. O commit sem PR deixa de contar 24 h depois |
| Tudo em `null` logo depois de subir | a primeira leitura ainda corre em segundo plano | espere alguns segundos |
| Aparece um pedido que não é seu | sem `maestro-merge-repos.txt`, todo PR verde de outro repo vira pedido; com uma linha torta, também | crie ou corrija a lista (seção 7) |
| Falta um pedido de merge que é seu | o repo não está na lista, ou não está em `foreign-repos.txt`, ou o censo tem mais de 25 min | confira os dois arquivos e o `reason` da fonte `merge` em `calls.sources` |
| A tecla não faz nada | Ctrl, Alt ou Cmd apertado, foco num campo de texto, ou a estação não existe | solte o modificador, clique fora do campo |
| O som não toca | o som está desligado, o movimento reduzido está ligado, ou ainda não houve clique na página | ligue com M; clique na página |
| O W anda a câmera com o painel aberto | é um limite conhecido | feche o painel com Esc antes de andar |

## 16. Resumo

- Suba com `scene_server.py --demo` ou `--scene <cena>`, e abra `/` ou `/3d`.
- Verde é fresco; âmbar é velho, parcial ou servidor calado; vermelho é recusa; cinza é não medido.
- «Sua vez» e G levam ao que espera você.
- Com `--operator`, o estado muda em segundos e o `/api/state` traz o trabalho de cada posto. `null` é não medido, nunca zero.
- `maestro-merge-repos.txt` diz quais merges são seus.
- 1–9, 0, WASD (3D), G, T, M e Esc são as teclas.
- O tour congelado sai do `scene_tour.py` e abre sem servidor.
