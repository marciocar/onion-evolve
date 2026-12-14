# 🛡️ Doutrina da forja de GUARDAS

O conjunto que uma guarda pede — irmão do [`forge-doctrine`](forge-doctrine.md), que forja
**comando-com-framework**. Guarda é outro animal: não tem superfície invocável (ela **dispara
sozinha**), não produz conhecimento (ela **barra**), e o que a mata não é falta de uso — é
**passar verde**.

**Por que esta doutrina existe, medido em 2026-10-02:** forjar guarda é o procedimento **mais
repetido** desta casa — **206 famílias de bancada** e **13 guardas com `--selftest` próprio** (pré-leva; esta forja soma a 14ª) — e era
o único **sem superfície**. Cada forja relia um molde escolhido de memória, e a sessão decidia o
substrato por lembrança. O `/meta:forge` tem medidor; a forja de guarda não tinha.

## As 7 peças de uma guarda

| # | peça | o que ela compra | modo de falha se ausente |
|---|---|---|---|
| 1 | **o DEFEITO MEDIDO** | a guarda nasce de dano observado, com data e evidência | guarda de hipótese: custo de manutenção sem dívida que a pague |
| 2 | **o MOLDE medido** (censo, não memória) | o substrato certo — hook `Stop`, `PreToolUse`, check de lint, regra embutida | copia-se o 1º molde lembrado e o veto nasce no lugar errado |
| 3 | **o ARTEFATO** | o veto propriamente dito | — |
| 4 | **as DUAS POLARIDADES** no `--selftest` | acusa o defeito **e** cala no caso honesto | guarda que só tem o caso positivo é superfície: ninguém sabe se ela acusa o inocente |
| 5 | **o MUTANTE** | prova que o caso **morde** | caso decorativo — passa verde com a cura revertida, e dá licença |
| 6 | **o REGISTRO** | ela dispara | guarda exercitada e morta: o censo mede exatamente isto |
| 7 | **o TETO declarado** | quem lê sabe o que ela **não** vê | guarda que parece cobrir a classe e cobre uma redação |

## As cláusulas

### 1. Sem defeito medido, não se forja
Guarda é dívida de manutenção permanente. A pergunta não é *"isto seria bom vigiar?"* — é *"que dano
já aconteceu, quando, e com que evidência?"*. Sem resposta datada, o desfecho correto é **nó com
gatilho nomeado**, não guarda. É a objeção `N=1` que sobreviveu a refutação na forja de comandos.

### 2. O MUTANTE é o que separa guarda de enfeite — e ele não se detecta por grep
Reverta a cura e **exija que o caso reprove**. Medido nesta casa: um caso de bancada com
`grep -qF "onion_regen <alvo> 21"` passava **verde** com o alvo trocado para `21x`, porque `-qF` é
substring; só a **deleção** da linha reprovava. O caso cobria metade do que anunciava, e meia
cobertura **dá licença**. O censo de guardas **não** vê isto — por isso a cláusula é de julgamento.

### 3. O VOCABULÁRIO é o defeito dominante, não a lógica
Medido 3× num dia: em guarda de lista, o que falha é a **lista de formas**, não o algoritmo. Três
consequências práticas:
- **o motor do padrão decide a sintaxe**: `[[:space:]]` é POSIX do `grep` e o `re` do Python o trata
  como *nested set* — a 1ª redação do `background-state-needs-evidence` (veto de prosa
  aposentado em 2026-10-14 pela sonda `background-task-probe.sh`) ficou **cega ao `ps`** que ela
  existia para exigir;
- **o locale do hook não é o seu**: `Viola..es` casa em UTF-8 e **não** em locale `C`, que é o do
  hook. Rode a bancada com `LC_ALL=C`. **E meça com o BINÁRIO do script, nunca com a ferramenta da
  shell** — medido em 2026-10-02 ao forjar este próprio conjunto: um caso reprovou por `n[ãa]o` em
  locale `C` (o `ã` tem 2 bytes, o conjunto casa 1), eu "refutei" o diagnóstico rodando `grep` na
  shell interativa — onde ele é uma **função que chama o ugrep**, que casa por caractere em qualquer
  locale — e quase **reverti a cura certa**. Com `/usr/bin/grep` a conta fecha: `rc=1` em `C`, `rc=0`
  em `C.UTF-8`;
- **zero-por-vocabulário é pior que não medir**: lê-se como "não há". O 1º dogfood do próprio
  `guard-census.sh` devolveu **0 casos** para três checks que têm `--selftest`, porque contava duas
  convenções de asserção e a casa tem cinco.

### 4. A guarda erra para o lado de CALAR, nunca de acusar
Falso positivo treina a sessão a ignorar o veto, e veto ignorado é pior que veto ausente. Quando a
guarda **não sabe**, ela declara que não sabe (o idioma `ISENÇÃO`/`NÃO MEDIDO` desta casa), jamais
afirma conformidade. É o P0 da REGRA 30.

### 5. Guarda que terceiro dispara à distância é superfície, não proteção
Medido em 2026-10-02: a REGRA 22 julgava **intake não-confiável**, então qualquer adotante podia
deixar o gate do core vermelho só mandando um sinal. Antes de selar, pergunte **quem controla a
entrada** que a guarda lê.

### 6. O registro é parte da forja, não o passo seguinte
O censo mede as duas mortes: **registrada e sem `--selftest`** (dispara sem ser exercitada) e **com
`--selftest` e não registrada** (exercitada e nunca dispara). O 1º dogfood do censo acusou a guarda
que estava sendo forjada **naquele instante** na segunda categoria.

### 7. Guarda que lê um CAMPO do harness re-mede o campo a cada versão
Campo que o harness manda e não documenta pode mudar de nome sem aviso, e aí a guarda emudece verde. Medido em
2026-11-12 (Claude Code 2.1.322): o PreToolUse de Bash vindo de subagente traz `agent_id` no topo do JSON, e o da
sessão principal não. O veto `pretooluse-subagent-background-wait.sh` (SAC-421) barra `run_in_background` só quando
esse campo existe, porque o aviso de fim de tarefa de fundo não acorda subagente que encerrou o turno. A sonda que
mediu o campo é re-rodada no `/meta:cc-update`. Entrada que não parseia **cala, declarada** (cláusula 4): ela vem
do harness, e fechar barraria todo Bash de toda sessão. Grafo:
`docs/evolution/research/guard-subagent-background-wait-2026-11/subagent-background-wait-2026-11.kg.yaml`.

> **O refutador que reprova aponta o que supera** (SAC-151, maestro 2026-10-15: "um juiz de sim ou
> não sem tentar superação em uma pesquisa pode restringir possibilidades de crescimento e
> inovação; é preciso ter medição e critérios claros"). O subagente que REFUTA a guarda devolve, para
> cada reprovação, o critério pré-registrado com o comando que a checa e a superação
> `{classe, achada, o_que, medida}`. Ou seja, o padrão, o substrato ou a guarda existente que cobriria a classe sem o defeito apontado. A sessão confere com
> `bash .claude/validation/judge-verdict-check.sh <vereditos.json>` (rc 1 = reprovação recusada e
> contada), e a superação achada vira nó.

### 8. Busca sobre transcritos leva teto, e o teto mata o grupo
Medido em 2026-12-14 (SAC-1246): um ugrep órfão varreu ~2 GB de `~/.claude*/projects` por mais de 20 min, e a carga da VPS
compartilhada chegou a 36. O `pretooluse-transcript-search-guard.sh` veta (Bash e Grep) a busca em massa sobre a pasta de
transcritos sem `timeout`. A pasta acima dela também é vetada (`~/.claude`, a HOME), porque a recursão atravessa os
mesmos arquivos. Passam o transcrito único, a auto memory (`projects/<proj>/memory/`) e a busca com teto. No script, o teto é `timeout -k`, que já
sinaliza o próprio grupo de processos. Medido: `setsid` DENTRO do `timeout` tira o neto do grupo, e ele sobrevive ao
estouro. A tarefa de fundo do Claude Code deixar o filho vivo é limite do harness. Grafo:
`docs/evolution/research/guard-transcript-search-2026-12/transcript-search-2026-12.kg.yaml`.

## A camada nativa: o `permissions.deny` portátil

Desde 2026-11-08 o `.claude/settings.json` carrega uma lista pequena de atos irreversíveis e de leitura de
segredos. Ela é a 1ª camada e o hook é a 2ª: nenhuma substitui a outra, e nenhuma é fronteira de segurança.

- **O que entra:** regra sem caminho de máquina e sem nome de cliente, porque ela viaja (as portas que levam settings
  e a adoção nova o copiam; o `--update` soma, e o deny nunca encolhe). Regra local mora em `settings.local.json`. O
  `--diff` do relatório do `--update` nomeia cada regra nova e os `allow` do alvo que ela anula, por comparação de texto.
- **O que fica fora de propósito:** o que a casa faz todo dia (`reset --hard`, `branch -D`, `worktree remove
  --force`, `--force-with-lease`, `rm -rf` de pasta de trabalho) e o que já tem veto por hook com caminho verificado
  (merge e push na main: num repo sem o script verificado o hook avisa em vez de vetar, e o deny tiraria essa saída).
- **O deny não segura toda forma em `bypassPermissions` (medido em 2.1.330–2.1.332, SAC-551):** por isso todo ato
  irreversível do deny tem também veto por hook, e o hook não depende do deny. O `pretooluse-deny-mirror.sh` veta
  `filter-branch`/`filter-repo`, `rm` recursivo da raiz, da home e do `.git` do projeto, `gh repo delete`,
  `gh release delete` e `--visibility`. O `protect-main` veta a força dura e o `clean -x`. Os dois veem também o
  `eval` literal. Regra nova no deny pede o veto irmão no hook, no mesmo PR. Grafo:
  `docs/evolution/research/guard-deny-mirror-2026-11/deny-mirror-2026-11.kg.yaml`.
- **Medido em 2.1.319:** a regra `Read` alcança comando conhecido no Bash **quando o arquivo é nomeado** (`cat`,
  `grep`, `rg`, `sed`, `base64`), e também inspeção (`ls` e `stat` do arquivo: use `test -f`). Vale em
  `bypassPermissions`. Script chamado pela linha **não** é visto, e é assim que o merge verificado e a publicação de
  porta seguem andando.
- **PR de guarda e a catraca do repo próprio (2026-11-18, `D_SESSIONS_MERGE_OWN_PRS_INCL_GUARD_1118`):** o
  O merge verificado do core deixa a sessão mergear o PR que toca guarda sem `--maestro` quando o resíduo declara
  refutador independente (`elenxo_isolado: true`, verdict aceito, diff carimbado), e recusa qualquer merge da sessão fora
  do repo próprio listado (core ou `owner_session:` no `members.yaml` de origin/main, dono da família); o veto `exit 2`
  dos atos do maestro NÃO vira `ask`: a doc não garante que o `ask` do hook sobreviva ao `bypassPermissions`, que é o
  modo desta casa.
  Depois da revisão separada (REJECTED do cf2729c53): `--maestro` e `ONION_PR_MERGE_VERIFIED_TEST` só valem na sessão
  do core, cujo hook os veta; sem `--repo` o gh recebe `GH_REPO` do alvo julgado e alvo ambíguo recusa; e o PR que toca
  o registro de membros, o script do merge verificado, a tabela de atos do MOAT ou o veto de que a catraca depende (o
  `pretooluse-moat-gate.sh`, o `lib/moat-judge.py`, o `lib/invocation-lines.sh` e os `settings*.json`) segue do maestro. **Tetos
  declarados:** host GitHub Enterprise (o slug não carrega o host), chave do `members.yaml` entre aspas, processo
  desligado da árvore (`setsid`/`nohup` com o pai morto perde o ancestral Claude), Claude instalado por npm (o
  executável não casa `*/claude/versions/*` nem `*/bin/claude`) e sessão que reaponta o próprio origin para o core.
  **Lista privada (2026-11-19, `D_PRIVATE_OWNER_SESSIONS_1119`):** o membro de consultoria (id neutro, `remote: n/a`)
  entra pela lista fora do repo (`~/.config/onion/private-owner-sessions.tsv`, modo 600), só quando o alvo não casa
  remote público, com membro `kind: adopter` e `remote: n/a` em origin/main e o mesmo dono do core; a recusa da catraca nomeia o member_id, nunca
  o slug, e no CI a lista não é lida.
- **`Read(...)` de caminho do home vira bloqueio do sistema sob sandbox.** O Claude Code a aplica como negação de leitura
  do sandbox: o processo do Bash não lê aquele caminho, inclusive quando o leitor é a maquinaria. Com a regra do
  `hosts.yml` do `gh`, `gh auth status` e o credential helper do git quebram (medido). A exceção
  `sandbox.filesystem.allowRead` no mesmo caminho vence a negação (medido em fixture e na curadoria, em uso real). A regra
  com glob do `.env` não mostrou efeito sob sandbox: não conte com ela, em nenhum dos dois sentidos. Regra de caminho absoluto nega de verdade, e `test -r` ainda responde legível: decida por abertura real do arquivo. Decisão do maestro de
  2026-11-09, «Manter as 12 e avisar sandbox»: a lista fica, e o `--update` avisa quem tem sandbox, sem escrever no bloco
  dele. O que cada adotante libera é dele.
- **Retirada:** o deny só soma, então regra errada não sai sozinha. A regra listada em `deny-retired.tsv` sai do adotante no
  `--update`, nomeada no relatório. Limite: é por texto, então regra do adotante idêntica à aposentada também sai.
- **A regra `Read` do `.env` também barra `Write` e `Edit`, inclusive arquivo novo.** Custo aceito pelo core em nome
  do maestro (2026-11-08, revogável): criar ou editar `.env` com segredo não é trabalho de agente. `.env.example` segue
  livre, e o `cp .env.example .env` do setup e o `>> .env` passam pelo Bash.
- **O que ela NÃO cobre, medido:** busca recursiva sem nomear o arquivo (`grep -rn X pasta` devolve o `.env` de
  dentro), `bash -c '…'`, `eval`, `rm -Rf`, `find -delete`, interpretador (`python3 -c`), `tar`, `xxd`,
  glob (`cat .e*`), sufixo fora da lista (`.env.foo`), script que faz por dentro, `git -C . push origin x -uf` (flag
  combinada no fim, com `-C`), `git push -uvf`, `-vuf`, `-quf`, `-uqf` e o `-q` no meio do grupo do clean (`-qfdx`,
  `-fqdx`, `-qdfx`, `-fdqx`, `-qfdX`). Lista de formas não fecha contra variação; o que fecha
  é o sistema operacional.
- **Em adotante com sandbox ligado (medido em fixture com `bwrap` real):** `.ssh`, `.aws` e `.gnupg` somem para o processo;
  `.netrc` e o `.credentials.json` do Claude dão *Permission denied*; o source do `.env` e o `cat .env` andam. Nada do que viaja em
  `.claude/` lê os caminhos negados, fora o `hosts.yml`. Em ssh, espere falha no push (`ssh -i` avisa que a chave não é
  acessível); de ponta a ponta **não foi medido**. Assinatura gpg falhou no sandbox com e sem o deny, porque o processo não
  grava no home: o efeito isolado do deny sobre ela **não foi medido**.
- **Custo:** o curinga atravessa espaços, então a menção dentro de `git -C . …` cai junto: `git -C . commit -m "… git
  push --force …"`, `-m "… git clean -x …"`, `git -C . log --grep 'x push -f y'` (no `git commit` sem `-C` não cai).
  E `rm -f my-report /`, porque `-*r*` lê o `r` do nome. Saída: o maestro roda fora da sessão (`!`).
- **Refspec `+` e simulação do clean (2026-11-20, `fix/deny-force-refspec-1120`, medido em 2.1.329):** `git push origin
  +main` força sem flag e passava; caem agora `git push* +*`, `git -* push +*` e `git -* push * +*` (aspas não salvam:
  o motor as tira). Custo: `+` no começo de argumento do push que não é refspec (`-o "ci +skip"`), a menção dentro de
  `git -C . commit -m "… push … +x"` e o pipe, que o motor julga inteiro (`git push origin x | tail -n +2` cai; use
  `| tail -n 2` ou `| sed 1d`). As regras `git clean* -x*`, com o curinga no MEIO, barravam `git clean -n -x`, que só
  lista: o glob não sabe dizer "exceto `-n`". Foram aposentadas em `deny-retired.tsv` e trocadas pelo grupo destrutivo como
  1º argumento (`git clean -fdx*`); a ordem livre (`git clean -f -d -x`, `-e keep -fdx`) é julgada por token no hook
  `pretooluse-protect-main.sh`, que deixa passar `-n` e `--dry-run` (e veta `--exc -n`, porque o git toma o `-n` como
  padrão do `--exclude` abreviado). Teto: o `-n` DEPOIS do grupo (`git clean -fdx -n`, `git clean -x -n`) ou grudado no
  fim dele (`-xn`, `-fdxn`) segue barrado pelo deny; ponha o `-n` antes. `eval` segue fora dos dois. Saiu de brinde o custo `git -C clean status -x`.
- **Notas de campo da messaging (2026-11-24, `fix/deny-field-notes-1124`, medido em 2.1.331):** com `$(…)` ou crase,
  o motor também julga o comando INTEIRO. Por isso `git push … && gh pr create --title "a +b" --body "$(…)"` caía em
  `git push* +*`. As três regras do `+` foram aposentadas e trocadas por `git push origin +*` e `git -* push origin +*`.
  O `+` de refspec em outra posição (`push -u origin +x`, `push upstream +x`) passou ao hook `pretooluse-protect-main.sh`,
  que agora veta a força DURA (`-f`, `--force`, `+ref`, `--mirror`) em qualquer branch. A lease segue vetada só na
  produção. O hook julga o push depois de tirar `FOO=1`, `env` e `command`, e o `+` conta só quando abre um refspec do
  push. Assim, `-o "ci +skip"`, `| tail -n +2` e `v1+build` deixam de cair. No clean, o `*` do fim (`git clean
  -fdx*`) barrava o `-n` depois do grupo. O deny ficou com o grupo EXATO e com cada ordem de {f, d, x|X} (`-xfd`,
  `-dxf`…); o grupo seguido de outra coisa (`-fdx sub/`, `-fdxq`) é do hook, e `git clean -fdx -n`, `-xn` e
  `-x --dry-run` passam. O teto acima caiu. O custo que sobra é a menção ` push origin +` dentro de `git -C . commit -m`. A revisão isolada
  achou o buraco desta troca: a lib isentava OUTRO projeto, e o `+ref` e o clean destrutivo nele passavam nas duas
  camadas. Agora a força dura e o `git clean` são julgados antes da isenção por projeto. O alias por `-c` se expande, e a
  flag do clean vinda de `$X` ou de `$(…)` conta como destrutiva (saída: `git clean -fd -- "$X"`). O `--update` avisa
  quando a retirada depende de um hook que não vale no alvo.

## O que esta doutrina NÃO promete

- **Não garante que a guarda pegue a classe** — só que ela pegue a **forma** que o caso descreve. A
  cláusula 3 existe para isso ser dito, não escondido.
- **Não substitui o Elenxo.** Guarda nova muda o gate de todos; a passada adversarial é onde se
  descobre que ela acusa o inocente.
- **Não sabe medir mutante.** Cláusula 2 é julgamento, e assumida como tal.

## 🔗 Referências

- Medidor (peça 2): `.claude/validation/guard-census.sh` · superfície: [`/meta:forge-guard`](../../meta/forge-guard.md)
- Irmã para comandos: [`forge-doctrine`](forge-doctrine.md) · bancada: `run_guard_forge_selftests`
- Moldes mais exercitados (o censo diz o atual): `.claude/hooks/rule-title-in-prose.sh` (hook `Stop`),
  `.claude/validation/ladder-integrity-check.sh` (check de lint)
