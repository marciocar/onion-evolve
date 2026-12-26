# Um dono por repo, com escritores orquestrados — a superação do I3

> **Versão**: 1.1.0 | **Última atualização**: 2026-12-07 | **Categoria**: Conceitos
> O I3 era «um escritor por repo»: nenhuma sessão escrevia no repo de outra. Desde 2026-11-29 ele é
> «um dono por repo, com escritores orquestrados». Várias sessões podem escrever no mesmo repo quando a
> sessão dona comanda, cada escritor trabalha na própria branch e worktree, o dono serializa o merge e
> fica rastro. Escrever sem o dono saber continua proibido: isso é conflito, não orquestração.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.1.0 |
| **Data de Criação** | 2026-11-29 |
| **Última Atualização** | 2026-12-07 |
| **Categoria** | Conceitos |
| **Origem** | Decisão do maestro de 2026-11-29, card SAC-575 |
| **Grafo** | `docs/onion/graph/colaboracao-onion-2026-07.kg.yaml` (decisão `D_I3_ONE_OWNER_ORCHESTRATED_WRITERS_1129`, ligada ao invariante `IN_I3`; a posse registrada em `coordenacao-selos-arquivo-2026-11.kg.yaml`, `C_ADOPTER_GUARD_HONORS_OWNER_SESSION_1207`) |
| **Padrões-irmãos** | [nascimento de peça](piece-birth.md) · [modos de uso da federação](federation-usage-modes.md) · [doutrina da batuta](../../../.claude/commands/common/prompts/baton-doctrine.md) |

---

## 1. A decisão

Fala do maestro, verbatim: «O I3 um por repo pode ser quebrado se orquestrado, concorda? no caso 1
estará comandando, será uma combinação, uma superação. Não em conflito, isso tem que estar claro?
concorda?»

O core concordou. O pedido seguinte, também verbatim: «precisaos documentar esta superação e criar card
e trabalhar nela para poder ser mais produtivos».

O I3 nasceu para impedir duas sessões de pisarem no mesmo checkout e o core de commitar no repo de um
adotante sem ele saber. O dano que ele evita é a escrita **sem coordenação**. A escrita coordenada por
quem responde pelo repo não causa esse dano, e o «um escritor» deixava trabalho parado esperando a única
sessão que podia escrever.

## 2. A regra nova

Várias sessões escrevem no mesmo repo quando valem **as cinco condições**:

1. **O repo tem uma sessão dona registrada**, que comanda. É o `owner_session:` do
   `docs/evolution/federation/members.yaml` (o core é dono do core).
2. **Quem escreve o faz por pedido ou aceite do dono**, nunca por conta própria.
3. **Cada escritor tem branch e worktree próprias.** Nunca o checkout nem a branch de outro escritor,
   nem a do dono.
4. **O merge é serializado pelo dono**, ou delegado por ele de forma explícita.
5. **Fica rastro** de quem pediu, quem escreveu e qual PR.

### 2.1 O grafo no nível 1 (uma pessoa, várias sessões, clones e worktrees)

O grafo e o KG-SSOT são o centro do conhecimento, e por isso têm regra própria:

- **Quem não é dono não escreve direto no nó do `.kg.yaml` do dono.** Ele propõe pela fila de propostas do
  grafo (`docs/evolution/kg-inbox/`, aplicada pelo `/meta:kg-inbox`), e o dono aplica. A alternativa é
  ficar com **nós próprios**, com prefixo de id por escritor, que ninguém mais edita.
- **Projeção gerada** (o `docs/backlog.md`, o `docs/onion/kg-read-index.tsv` e as outras) é sempre
  **regenerada depois do merge**, pelo gerador dela. Nunca se resolve à mão um conflito nela.

O **nível 2** (pessoas diferentes: identidade, confiança, proveniência, LGPD) está fora desta regra. Ele
é o card SAC-576 e vai a um Delphi.

## 3. O que continua proibido

- Escrever em repo alheio **sem o dono saber**.
- Escrever com o dono **ausente e sem delegação**.

Isso é conflito, e o veto segue valendo.

## 4. A exceção que segue com o maestro

O maestro confirmou, verbatim: «confirmo a exceção, siga em frente». Segue pedindo a palavra dele o PR que
**afrouxa**:

- qualquer uma das cinco condições acima;
- as guardas de segredo e de `.env`;
- a dispensa de CI.

Afrouxar uma dessas proteções não entra no merge livre das sessões, mesmo com refutador isolado aprovando.

## 5. O que muda e o que não muda

**Não muda:**

- a **entrega sem commit** (co-deliver, co-relay, a fila A2A): o produtor que não foi chamado pelo dono
  continua entregando sem commitar;
- o **push na main** e o **force-push**: seguem vetados a todos;
- o repo de **outro dono** (cliente, empresa): segue fora, porque não tem dono na família que possa pedir.

**Muda:** um escritor chamado pelo dono pode commitar e empurrar a **própria branch** no repo do dono e
abrir PR lá. O merge segue com o dono.

## 6. As guardas hoje, e como passam a aceitar o escritor orquestrado

Medido em origin/main de 2026-11-29:

| Guarda | O que barrava | Como aceita o escritor orquestrado |
|---|---|---|
| Ramo `alheio` do `.claude/hooks/pretooluse-moat-gate.sh` (core) | `git push` que muda o ramo de produção, força ou apaga num clone de membro registrado. Branch de tópico e commit local **já passam** | Nada a mudar para a branch própria. O push na main segue vetado |
| `.claude/hooks/pretooluse-adopter-guard.sh` com `lib/adopter-judge.py` (adotante) | Todo git que escreve e toda escrita de shell, Write e Edit num repo registrado que não é o do projeto | Aceita a worktree que o dono **concedeu**, enquanto a concessão vale (`onion_adopter_grants` em `lib/adopter-scope.sh`) |
| `.claude/adopter-guard.tsv` (adotante) | Linhas `allow` isentam um caminho **para sempre**, e só o maestro as escreve | A concessão do dono substitui o `allow` permanente para o caso orquestrado |

### 6.1 A concessão do dono

A concessão sai de dois lugares: a linha do `owner-grants.tsv` (esta seção, com prazo) e a posse registrada no
`members.yaml` (§6.2, sem prazo). As duas caem no mesmo juiz.

A sessão dona escreve, no **checkout principal** do repo dela, o arquivo `.claude/owner-grants.tsv`, uma
linha por concessão (separada por TAB):

```
grant	<raiz do escritor>	<worktree concedida>	<branch>	<vence AAAA-MM-DD>	<ref: card ou PR>
```

A guarda do escritor (`pretooluse-adopter-guard.sh`) lê o arquivo de cada repo registrado e trata a
worktree como um `allow` só quando **todas** valem:

- a raiz do escritor é a do projeto que está escrevendo;
- a worktree existe, é worktree **do repo do dono** (o mesmo git-common-dir) e **não** é o checkout
  principal dele (condição 3);
- a worktree tem o gitdir **próprio** (`<common>/worktrees/<nome>`) e está **na branch concedida**, que não
  é `main` nem `master`: trocar o `.git` dela ou trocar de branch faz a concessão deixar de valer;
- o prazo tem a forma `AAAA-MM-DD` e hoje (UTC) não passou dele;
- e todo git na worktree concedida vai com os **hooks e o fsmonitor desligados no próprio comando**:
  `git -C <wt> -c core.hooksPath=/dev/null -c core.fsmonitor=false <subcomando>`. É a única forma aceita, e
  essas são as únicas opções globais além de `-C`. Qualquer hook roda código da árvore que o escritor controla:
  o trampolim do Onion faz `exec` do hook da worktree, e o `reference-transaction` roda em todo update de ref,
  sem `--no-verify`. O gate de qualidade do escritor é o CI do PR, não o hook local.
  No comando também não vale variável de ambiente além de `LC_ALL`, `LANG` e `TZ`, nem `export`, `declare`,
  `source`, `env` ou `alias` antes do git: `EDITOR`, `PATH`, `LD_PRELOAD` e `SSH_ASKPASS` punham código do
  escritor no git (7ª passada do refutador).
- **O atrito é declarado:** o escritor orquestrado escreve o par em todo git
  (`git -C <wt> -c core.hooksPath=/dev/null -c core.fsmonitor=false commit -m …`). O `git commit` simples, como os
  comandos `/engineer:*` e `/git:*` emitem, veta na worktree concedida, e o brief do escritor tem de dizer a forma.

Mais duas: o prazo é uma data real e vai no máximo a 30 dias de hoje (sem teto, `9999-12-31` virava
allow eterno), e a linha editada no Windows (CRLF) vale.

**A worktree divide o repositório com o dono**: refs, config, as outras worktrees e o reflog. Por isso,
no git, o caminho concedido não basta. Na worktree concedida vale uma **lista fechada** de formas: add,
rm, mv, restore, commit, reset, stash (push, pop, apply, list, show), merge, rebase sem branch nomeada,
cherry-pick, revert, apply, `checkout -- <arquivos>` (só com o `--` primeiro: trocar de branch recusa) e `push <remoto> HEAD:<a branch concedida>`, cada uma só
com as opções da lista. Opção fora da lista recusa, e é assim que `rebase --exec`, `push --receive-pack` e
afins ficam de fora. Todo o resto (update-ref, branch, tag, notes, config, worktree, reflog, gc, remote,
pull, o push para outra branch ou para caminho local) se julga como repo alheio, e o `.git` da worktree
segue vetado.
Sem essa restrição (1ª passada do refutador), o escritor reescrevia a main do dono e, por
`config core.hooksPath`, rodava código no checkout dele.

O que não casa é ignorado, e o veto segue como antes. O arquivo mora no checkout principal do dono, que o
veto proíbe o escritor de tocar. Commitada pelo dono, a linha é o rastro da condição 5 (quem pediu, quem
escreveu, o card).

Fluxo: o dono cria a worktree e a branch para o escritor (`git worktree add ~/worktrees/<repo>/<branch>
-b <branch>`), escreve a linha da concessão e avisa. O escritor commita e empurra a branch dali e abre o
PR. O dono revisa e mergeia, e apaga a linha (ou deixa vencer).

Bancada (`run_adopter_guard_selftests`, casos gr1 a gr13): a escrita da própria branch passa; cada condição
veta quando falta; e cada condição tem mutante que prova que ela é a causa da sua recusa (prazo, calendário,
condição 3, escritor, common-dir, branch, a lista do git, o par que desliga hooks e o sinal do pré-filtro).

### 6.2 A posse registrada (SAC-892, 2026-12-07)

A concessão por linha tem prazo de 30 dias e é escrita à mão. Para a sessão que é **dona registrada** de outros
repos, isso era fricção sem ganho: em 07/12 a sessão que opera os serviços da VPS ficou parada na worktree de um deles até o
maestro rodar o grant pelo `!`, embora o `members.yaml` já a registrasse como `owner_session` dos repos de serviço.

Agora a `owner_session` também concede (`onion_adopter_owner_grants` em `lib/adopter-scope.sh`), sem prazo, quando:

- o registro lido é o `members.yaml` de **origin/main** do core (só conta depois de PR e merge; a cópia de trabalho
  não conta, e a guarda nunca o escreve);
- a **casa** do escritor (a raiz do projeto, ou o checkout principal dela quando a sessão abre numa worktree) é o
  `local_path` de um membro que declara `owner_session` S e vendoriza o Onion (não `kind: method`, `door` nem
  `source`, nem `onion_version: n/a`);
- o alvo é outro membro com a mesma S, que não é `source` nem `door`;
- a worktree é do alvo, não é o checkout principal, tem gitdir próprio e está numa branch nomeada que não é `main`,
  `master` nem a `integration_branch` do alvo.

A derivada sai na mesma forma da linha e cai no mesmo juiz: lista fechada de git, push amarrado à branch, forma
estrita (`git -C <wt> -c core.hooksPath=/dev/null -c core.fsmonitor=false <sub>`, com `cd` e variável barrados).
O **fast-forward do checkout principal** fica fora de propósito: os serviços rodam dele (o `working_dir` do compose,
medido em 07/12), então avançá-lo é ato perto de deploy, do maestro.

O nome da sessão não chega ao hook (medido no Claude Code 2.1.337: há `CLAUDE_PROJECT_DIR`, `CLAUDE_CODE_SESSION_ID`
e `TMUX`, que é o socket). A dona é a raiz do projeto, como na catraca do merge verificado. Conformidade, não fronteira.

Quando a sessão abre fora do `local_path` (numa worktree da casa), a raiz tem de estar **registrada** como worktree
da casa (`git worktree list` dela). Sem isso, a sessão que reescreve o próprio `.git` para apontar a casa da dona
herdaria a posse (achado do refutador isolado). E a raiz que já é `local_path` de outro membro nunca usa esse
caminho. Teto honesto, medido na 2ª passada: isso fecha o redirecionamento de um passo e o de dois passos por um
**membro** (`.git` apontado para a worktree da dona + `git worktree repair` na raiz, que põe a raiz na lista dela);
para um adotante **fora** do registro, a cadeia de dois passos segue aberta até o SAC-915, porque o `repair` na raiz
é julgado pelo cwd e passa. O mesmo vale para um membro cujo `local_path` é um **symlink** (a raiz chega resolvida e
o registro guarda o caminho literal, então ele se comporta como fora do registro); medido em 07/12, nenhum `local_path`
do registro real é symlink.

**A primeira worktree** (SAC-1662, 2026-12-26). A posse só valia dentro de uma worktree que já existia, então a dona
nunca abria a primeira. No checkout principal do repo dela a guarda aceita um ato só, numa forma só:

```bash
git -C <checkout principal> -c core.hooksPath=/dev/null -c core.fsmonitor=false worktree add -b <ramo novo> <HOME>/worktrees/<nome do checkout>/<pasta> <ponto de partida>
```

O que a guarda exige:

- a forma ao pé da letra, nesta ordem, com caminhos absolutos e ponto de partida. Opção a mais ou a menos, comando
  encadeado, variável, aspas ou prefixo não casam. O par `-c` é o mesmo da worktree concedida e desliga os hooks e o
  fsmonitor do repo na criação;
- o ramo não é `main`, `master`, `HEAD` nem a `integration_branch`, sem distinguir maiúscula, e a primeira parte dele não
  é `refs`, `heads`, `remotes`, `tags`, `origin` nem o nome de um remoto do repo;
- a pasta começa por letra ou dígito, usa só `[A-Za-z0-9._-]`, ainda não existe e não passa por link simbólico;
- nenhum diretório acima do destino, até a raiz do disco, tem `.git`;
- o `core.hooksPath` do repo não é relativo. Nesse caso a criação fica com o maestro.

`worktree remove`, `prune` e `move` seguem negados. O veto mostra a forma inteira e, quando o sabe, o motivo.

**O subagente da dona também pode.** A guarda não distingue a sessão dona dos subagentes dela, nem aqui nem no resto da
posse: eles são escritores que a dona orquestra, e quem responde pelo que abrem é ela.

**Limite:** o `filter` do repo (smudge) com comando de caminho relativo roda da árvore recém-criada, ou seja, do ponto de
partida escolhido no comando. O par `-c` não o desliga, e a guarda não o vê.

Tetos desta derivada:

- **A `owner_session` virou concessão de escrita.** Um PR que muda `owner_session` no `members.yaml` amplia o alcance
  de escrita de uma sessão. Esse PR já segue do maestro (o merge verificado recusa à sessão o PR que toca o registro
  de membros). Medido em 07/12 sobre o registro real: só duas casas ganham worktrees derivadas, a sessão de
  operação da VPS (os 6 repos de serviço) e a sessão de mensageria (o clone de desenvolvimento do bridge, cuja posse o
  registro marca em comentário como proposta a confirmar pelo maestro: o comentário não é lido, a posse vale).
- Alvo **sem** `integration_branch` declarada exclui só `main` e `master` (hoje todos os alvos a declaram).
- O `stash` na worktree concedida escreve `refs/stash`, que o repositório divide com o checkout principal (juiz
  anterior, vale também para a concessão por linha).
- **As travas de concessão viva ficam permanentes na casa dona.** Com concessão, a guarda veta a escrita na config
  global do git e no perfil do shell (`~/.gitconfig`, `~/.bashrc` e afins, e `git config --global|--system`), porque
  entram no git da worktree concedida. Pela linha isso durava o prazo (até 30 dias); pela posse vale enquanto houver
  worktree derivada. Para a sessão de operação da VPS, mexer nesses arquivos passa a ser ato do maestro (`!`).
- **Custo.** A derivação lê o registro com um `git show` por comando e os gitdirs administrativos dos alvos pelo
  `read` do bash, sem processo por worktree (a 1ª redação, com um `rev-parse` por worktree, custava ~0,6 s por
  comando na casa com 16 worktrees; medido em 07/12 com carga ~23).
- **Recusa a mais onde o git aceita** (5ª passada do refutador): a derivação exige o elo literal entre o gitdir
  administrativo e o `.git` da worktree. Worktree com caminho **relativo** (git 2.48+, `worktree.useRelativePaths`;
  a VPS roda o 2.43) ou `.git` com CRLF some da concessão sem aviso. É falso negativo, não brecha: o escape é a linha
  do `owner-grants.tsv` ou o maestro.
- **Curas da 5ª passada** (apertam, não afrouxam): o juiz da concessão só aceita `checkout -- <caminhos>` (o `--`
  primeiro), porque `checkout <branch> --` trocava de branch e o `push origin HEAD` seguinte empurrava a trocada, até
  a `integration_branch` (reproduzido no git real; valia também para a concessão por linha); e o registro é lido de
  `refs/remotes/origin/main`, porque `origin/main` resolve antes uma tag ou branch local de mesmo nome no core.
- **Cura da 6ª passada** (aperta): a global do git com valor separado por espaço (`--namespace x`, `--config-env a=b`,
  `--git-dir X`, `--work-tree X` e afins) fazia o valor passar por subcomando, e o juiz calava, para qualquer sessão,
  com ou sem concessão. Agora ela vira `--opt=valor` antes de achar o subcomando, a mesma lista que o
  `invocation-lines.sh` já usava. Bancada o2c, o4h e o12b com mutante.
- **Teto declarado**: `reset --hard <outra>`, `merge <outra>` e `restore -s <outra>` na worktree concedida mudam o
  conteúdo da branch concedida, não a branch; o push segue amarrado a ela.
- **Custo medido no pre-pr** (08/12, carga 17 a 25): ~160 ms por comando Bash de todo adotante para o `git show` e o
  awk do registro, mesmo para quem sai sem posse. Mover a derivação para depois do pré-filtro: card SAC-935.
- **A casa é filtrada pela lista de exclusão do card** (não é `method`, `door` nem `source`, e não tem `onion_version:
  n/a`): um membro sem `kind` ou sem `onion_version` declarados conta como casa. A posse só entra no registro por PR.
- **No meio de um rebase** o HEAD da worktree fica solto e a concessão some, então `rebase --continue` e `--abort`
  vetam (o mesmo vale para a concessão por linha). O escape é o maestro (`!`).
- **Escrita prévia do lado do alvo** fica fora: `refs/heads/<branch>` como ref simbólica para `master`, ou o
  `commondir` do gitdir administrativo apontado para outro repo, desviam a escrita. Os dois moram no `.git` do alvo,
  que a concessão não deixa escrever.
- Um `.git` escrito numa **subpasta** da worktree concedida (`<wt>/sub/.git`) desvia o git para outro repo: é a classe
  do SAC-915 (a guarda julga pelo caminho, não pelo git-common-dir efetivo), que vale também para quem não tem
  concessão.
- Defeito **anterior** achado no pre-pr: a worktree de um repo registrado fora do caminho dele, e sem o nome dele no
  caminho, não chega ao juiz para quem não tem concessão (o pré-filtro olha caminho e nome). Card SAC-925.
- Defeito **anterior** achado na mesma passada, fora deste escopo: com o `.git` da raiz apontado para outro repo, o
  git «da raiz» é tratado como próprio e escreve no alheio (a guarda julga pelo cwd, não pelo gitdir efetivo).
  Card SAC-915.

Bancada: `run_adopter_owner_session_selftests` (dona passa; não dona, checkout principal, ff, branch trocada,
integration_branch, `main`, HEAD solto, `checkout <branch> --` com `push origin HEAD`, `.git` da worktree trocado, alvo
`door`, forma sem as `-c`, `cd`, variável, casa de serviço, casa sem versão, posse só na cópia de trabalho ou numa
branch local `origin/main` e `.git` da raiz redirecionado vetam), com mutante por
condição; a exclusão do checkout principal tem um mutante de grupo (o par principal e o elo do gitdir).

## 7. Teto declarado

- A concessão vale para a sessão de um **adotante** (o veto dele é o `pretooluse-adopter-guard.sh`). A sessão
  do core escrevendo num adotante passa pelo ramo `alheio` do MOAT, que já deixa a branch de tópico passar.
- A guarda não confere a condição 4 (o merge pelo dono): ela é do caminho verificado de merge e do
  julgamento da sessão dona.
- No core, o ramo `alheio` do MOAT deixa passar a branch de tópico de **qualquer** escritor, chamado ou não: ele
  não confere concessão nem worktree própria, então as condições 2 a 5 não são cobradas ali. A cobrança é a
  concessão do PR seguinte, e até lá é julgamento da sessão.
- Com concessão viva, o git na worktree também recusa o comando que mexe no ambiente (`export`, `declare`,
  `source`, `env`, `eval`, `read` e qualquer `NOME=` fora de `LC_ALL`, `LANG` e `TZ`), e o escritor não escreve a config global do git nem o
  perfil do shell (eles entram no git da worktree). Script em **arquivo** que o escritor roda segue fora do
  veto, como já era antes da concessão (teto declarado do `pretooluse-adopter-guard.sh`).
- O driver do dono (filter, diff, merge) com caminho **relativo** rodaria a partir da raiz da worktree. Hoje nenhum
  existe nesta máquina (medido na 7ª passada); quem criar um declara caminho absoluto.
- Falso positivo declarado: o comando que mexe no ambiente em **outra** parte da linha (`FOO=1 make; git -C <wt> …`)
  recusa a escrita concedida. Separe os comandos.
- A concessão é conformidade, não fronteira de segurança: no mesmo usuário Unix um agente pode forjar o
  arquivo. O que se impede é a escrita por engano e sem rastro.
