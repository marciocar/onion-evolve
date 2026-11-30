# Pódio — a central das suas sessões do Claude Code

Uma página no navegador onde você vê **quem está esperando você**, lembra **onde cada sessão estava**
e **responde** sem abrir terminal. Roda só na sua máquina (WSL), um repositório por vez.
Desenho e decisões: RFC-0006 do Onion (docs/evolution/rfc/rfc-0006-podium-session-central.md, no repositório do core).

## Instalar num repositório

```bash
P=.claude/utils/podium   # dentro do repositório que adotou o Onion
python3 -I $P/podium.py --repo ~/meu-repo install --dry-run   # mostra o diff do settings.local.json
python3 -I $P/podium.py --repo ~/meu-repo install             # grava (com backup) e ignora o estado no git
python3 -I $P/podium.py --repo ~/meu-repo install-launcher    # atalho "Pódio meu-repo" na Área de Trabalho
python3 -I $P/podium.py --repo ~/meu-repo doctor              # confere tudo
```

- O `install` mexe **só** no `<repo>/.claude/settings.local.json` (nunca no `settings.json`) e põe
  `/.claude/podium/` no `.git/info/exclude`. O `uninstall` desfaz e devolve o arquivo como estava.
- Os hooks chamam o script pelo caminho absoluto e **sempre saem com código 0**: se o Pódio sumir ou
  der erro, a sessão segue normalmente. Bloqueiam só de propósito, por decisão (`deny`): a guarda do código
  do Pódio em toda sessão e o veto da Mestra na sessão dela.
- Sessões que já estavam abertas passam a aparecer quando forem reabertas (pelo Pódio ou no terminal).

## Usar

- **Abrir:** clique no atalho "Pódio <repo>". Se o servidor não estiver no ar, ele sobe no WSL sem
  janela; esse processo também mantém o WSL vivo sem terminal aberto. A porta padrão é 7801.
- **Desligar:** `python3 -I $P/podium.py --repo ~/meu-repo stop` (as sessões no tmux continuam).
- **Fila:** à esquerda, quem espera você há mais tempo fica em cima (resposta, permissão ou pergunta).
- **Cartão:** em ordem de conversa — pedido original, recap do Claude Code, turno anterior, seu último
  pedido e a resposta logo acima da caixa. Enquanto a sessão trabalha, "Trabalhando…" mostra o que
  ela está fazendo.
- **Teclas:** Enter envia · Shift+Enter quebra a linha · Ctrl+Shift+Enter envia e vai para a próxima
  · Alt+↓ próxima da fila · `/` lista os comandos do repo.
- **Imagens:** cole (Ctrl+V) ou arraste na caixa. Elas ficam em `.claude/podium/uploads/` (apagadas
  em 7 dias) e a mensagem leva o caminho; a sessão abre a imagem para ver.
- **Permissão e pergunta:** aprove, negue ou negue com instrução pela página; o menu do terminal
  continua valendo ao mesmo tempo (vale quem responder primeiro).
- **Estacionar:** tira a sessão da fila e dos avisos até você interagir. Pedido de permissão ou
  pergunta tiram do estacionamento.
- **Avisos:** "Ativar avisos" liga a notificação do navegador; o título da aba pisca quando alguém
  entra na fila e a janela não está em foco. "Testar aviso" confere se o Windows deixa passar.
- **Entrar no terminal da sessão:** "Ver terminal" mostra a tela e o comando
  (`wsl -d Ubuntu tmux attach -t podium-<repo>-<nome>`; sair sem fechar: Ctrl+B e depois D).

## A Mestra (RFC-0006 §15)

Uma sessão do Claude Code que cuida das outras. Ela é a tela inicial do Pódio.

- **Abrir:** "Abrir a Mestra" na tela inicial. Ela roda com o papel em `mestra/ROLE.md.tmpl` e sem
  Edit, Write, Agent nem SendMessage. Age nas sessões só pelo `.claude/podium/mestra-ctl`; lê o resto
  (`gh pr view`, `git log`, o task manager) direto.
- **O que faz sozinha:** manda seguir o plano aprovado, pede checagens, lembra padrões da casa. O
  resto (produto, caminho, permissão, produção) ela escala com recomendação, em "Precisam de você".
- **Regras no servidor:** toda mensagem dela sai com "[Mestra]"; nunca aprova permissão nem encerra;
  fica 15 min longe de sessão em que você mexeu; insistência devolve a sessão a você; "Pausar" para
  tudo.
- **Esteira de merge:** ela propõe o lote, você aprova (ou delega os merges a ela), e o Pódio faz cada
  merge preso ao commit aprovado, com a gêmea da develop logo depois. Qualquer falha para a esteira.
- **Menu "Mestra ▾" no cartão:** analisar, resolver, finalizar, destravar, resumir. Cada pedido roda
  numa ajudante em paralelo (até 3) e a resposta volta no próprio cartão.
- **O dia:** às 20h ela escreve a nota de passagem e propõe lições; você aprova cada uma no Caderno.
  De manhã abre uma Mestra nova, que começa pela nota.

## Como funciona (resumo)

```
navegador ──HTTP+SSE──▶ podium serve (127.0.0.1) ──tmux──▶ claude (bash -lic: sua função claude)
                              ▲
             spool.jsonl ◀── hooks do Claude Code (settings.local.json)
```

- Cada sessão criada pelo Pódio roda num tmux sem janela, aberta pela **sua** função `claude` do
  `.bashrc` (com o cgroup de memória `claude.slice`), com `PODIUM_SLOT=<nome>` no ambiente.
- A resposta é **digitada** no tmux (a colagem rebaixaria o texto a "material de terceiros").
- O recap nativo do Claude Code é provocado com um "foco perdido" depois de cada turno.
- O cartão lê só a cauda do transcript (até 170 MB medidos, ~0,1 s).

## Segurança

- Servidor só em `127.0.0.1`; toda rota de dados exige o token (arquivo 0600); o `Host` é conferido
  em toda resposta (contra DNS rebinding); escrita exige a mesma origem; CSP `default-src 'self'`.
- Tudo o que vem do transcript é escapado na página; links só `http(s)`.
- O texto que você envia vai para o prompt do Claude, nunca para um shell (tmux por lista de
  argumentos). Anexos: imagem PNG/JPEG/GIF/WEBP conferida pelos bytes, ou texto UTF-8 (colagem grande), até 10 MB.
- O estado (`token`, `spool.jsonl` com seus prompts e o começo das saídas de ferramenta, `podium.db`, `uploads/`)
  fica fora do git e só no seu disco. O spool não esconde segredo que uma ferramenta tenha impresso.

## Limites conhecidos

- Sessões abertas **fora** do Pódio aparecem como "só leitura": dá para acompanhar e aprovar
  permissão, mas não responder por texto.
- O recap depende de um comportamento não documentado do Claude Code (o foco perdido). Se mudar, o
  cartão usa a última resposta.
- `/cost`, `/help`, `/model` e outros abrem um painel no terminal; use "Ver terminal" e Interromper
  (Esc) para fechar.
- Um repositório por servidor e uma máquina. Celular e acesso externo estão fora do MVP.
- Ambiente medido: WSL2 (o atalho e o indicador de máquina são do Windows/Linux), sessões abertas pela função
  `claude` do `.bashrc` (cai no `claude` do PATH sem ela), esteira em GitFlow (master + develop, merge commit)
  com o `gh` autenticado, e vínculo de task pelo id do ClickUp.
- As regras da Mestra valem no servidor para o que ela faz pelo `mestra-ctl`; o que impede que ela fale com o
  servidor como o maestro (lendo o token dele, por exemplo) é o veto no hook, que é **por texto**: um comando
  montado para esconder a intenção pode passar. Ela roda com o mesmo usuário do sistema que você.
- Sessões atendidas podem ler o código do Pódio, mas não gravar nele nem em `.claude/podium/` (a guarda
  `code_guard.py` nega no hook). No Bash a guarda é por texto: um caminho montado em variável passa.
- A confirmação de entrega de mensagem mandada com a sessão trabalhando vem da caixa de entrada vazia
  (o Claude Code não dispara hook nesse caso), alguns segundos depois.

## Testes

```bash
cd .claude/utils/podium
timeout 180 nice -n 10 python3 -m unittest discover -s tests
```

Na página, o endereço com `autoteste=1` no fragmento (depois do `#t=<token>`, com `retrato=1`) roda o autoteste no navegador (não envia nada a
nenhuma sessão) e mostra o resultado no canto.
