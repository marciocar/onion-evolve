# 🔁 Doutrina do `/engineer:cycle` — o ciclo do task manager como etapa travada

Fragmento canônico do [`/engineer:cycle`](../../engineer/cycle.md). O executor é
`.claude/validation/engineer-cycle.sh`; a bancada é `run_engineer_cycle_selftests`. A superfície
referencia este arquivo e não o copia.

**De onde vem.** Ordem do maestro de 2026-12-02, verbatim: «tem que ter um "comando" maquinaria que
eu chamos que obrigue a fazer as tarefas com o ciclo do TM» (card SAC-672). A trava de 29/11 (SAC-577)
já tinha o critério (`cycle-classify.sh`), o aviso do pulso (`baton-pulse.sh`) e a regra do lint, mas
nenhum condutor, e o core pulou o ciclo de novo no SAC-671. Aviso não obriga; o condutor obriga.

## 1. O que o condutor É

Um estado **por card** e uma régua de etapas. A etapa só é aceita quando o **artefato dela existe e
passa na medição**; a etapa fora de ordem é recusada com o comando da etapa devida. A sessão faz o
trabalho de cada etapa com o comando da casa; o condutor só mede, transiciona e grava.

| etapa | comando da casa | o que se mede (nunca a palavra da sessão) | status no TM |
|---|---|---|---|
| `collect` | `/product:collect` | o card se lê pelo `tm.sh item.read` e tem título | — |
| `refine` | `/product:refine` | a linha-rótulo «Critérios de aceite» (ou «Acceptance criteria») no corpo, com ≥1 item de lista antes do próximo cabeçalho ou rótulo; a menção no meio de uma frase não conta | Todo |
| `start` | `/engineer:start` | `.claude/sessions/<slug>/` na worktree com `STATE.md` ou `context.md` que cita o card | In Progress |
| `task` | `/product:task` | ≥1 subtarefa no card (`hierarchy.subtasks`) | — |
| `validate-task` | `/product:validate-task` | o comentário de validação mais novo, posterior à etapa anterior, com o veredito `APROVADA` e só ele | — |
| `work` | `/engineer:work` | o Phase-Subtask Mapping do `context.md` da sessão; a subtarefa de cada fase em Done; um recibo de `/engineer:work` por fase (só no ciclo novo) | — |
| `task-check` | `/product:task-check` | o comentário de verificação mais novo, posterior à etapa anterior, com o status `IMPLEMENTADA` e só ele | — |
| `pre-pr` | `/engineer:pre-pr` | worktree limpa, ≥1 commit além da base, o gate da casa sai 0 (`CYCLE_PREPR_GATE`, ou o `lint-artifacts.sh` do repo conduzido; sem nenhum, «NÃO MEDI»); com o lint do repo, a projeção gerada velha que o `regen-core-projections.sh` cobre recusa antes dele (as outras, como o `docs/backlog.md` e o núcleo de princípios, só o lint confere), com o comando que cura; antes dela, em segundos, e só se o diff toca as pastas que o `pipe-verdict-check.sh` varre, um grafo, ou a ferramenta e a base do lint de nomes, recusam com o nome do arquivo o veredito por cano fora da base dele (acima, ou curado sem baixá-la) e a sigla sem termo (o lint de nomes do core); a checagem ausente, que não mediu ou que passou de 60 s é dita numa linha, como a sigla que veio da base fora do diff, e a etapa segue: o lint inteiro não refaz nenhuma das duas; no core, quem as julga depois é a bancada (o cano) e o gate do contrato dos grafos (a sigla), no fechamento do PR; no repo sem essas peças, ninguém, e com `CYCLE_PREPR_GATE` nenhuma roda; antes de tudo isso, em menos de um segundo, o resíduo da branch cujo selo não vale para o código de agora recusa, pela mesma conta de código do pr-finalize (o esquema do resíduo e a base em dia ficam com ele; sem resíduo, e no repo adotado, segue; o caminho leve e a entrega por push não a fazem); a recusa do gate cita as violações HARD e o log inteiro; grava o HEAD e escreve o carimbo `docs/evolution/cycle/<CARD>.json` | — |
| `pr` | `/engineer:pr` | PR aberto (ou já mergeado) da branch que cita o card e cuja cabeça é o HEAD gravado no `pre-pr`, ou descende dele por commit só de carimbo; no `--delivery push`, `origin/<target>` contém esse HEAD (§6) | In Review |
| `done` | merge humano | o PR gravado está `MERGED` **com a cabeça do `pre-pr`** (ou ela mais o carimbo); no `--delivery push`, o comentário «ACEITE DA ENTREGA» com `ACEITA` (§6) | Done |

Toda etapa aceita deixa **um comentário no card** com a evidência medida e a próxima etapa. Se o
`tm.sh` falha na transição, a etapa **não é gravada**. Se falha no comentário depois da transição, o
status é devolvido ao anterior e a etapa não é gravada; se nem a devolução passa, a recusa diz isso.
O status anterior se lê no formato de cada executável (Linear `state.name`, ClickUp `status.status`);
card sem status legível não é transicionado («NÃO MEDI»), porque não haveria para onde voltar.

**Provider medido:** ao vivo, só o **Linear** (02/12, no próprio SAC-672). O **ClickUp** é lido pela
forma do código do `clickup.py` (`name`, `status.status`, comentários `text`/`date_iso`, subtarefa
`custom_id`/`id`); a bancada prova os comentários e o status, não o título nem a subtarefa. A primeira
condução real num ClickUp é a medição que falta.
Duas execuções no mesmo card não correm juntas: há trava por card.
Com o ciclo aberto, `tm.sh status.transition <CARD> Done` dado à mão recusa e nomeia a etapa devida (SAC-1733): o Done é do
`advance <CARD> done`. Cancelar e voltar à fila seguem livres.
O ciclo que não vai ser cumprido se encerra com `engineer-cycle.sh close <CARD> --reason "<motivo>"` (três palavras, dez letras):
comenta «CICLO ENCERRADO SEM AS ETAPAS» com o que faltou, não marca etapa nenhuma e libera o Done à mão. Ele não vale como ciclo
completo: o carimbo passa a `receipt_policy: closed`, que a REGRA 125 (PR de maquinaria traz o carimbo do ciclo com recibos)
recusa depois de o carimbo ser commitado. Com a worktree sumida não há carimbo a marcar: o `close` avisa, e o CI não vê o
encerramento (só o `lint-pr` desta máquina, pelo estado). O `begin` do mesmo card o reabre na etapa em que parou. O sinal que deixa o `advance` passar (`TM_CYCLE_ADVANCE`) é
conveniência, não fronteira de segurança.
A worktree gravada no `begin` segue a regra da entrega (KG-72): `begin <CARD> --worktree DIR` num ciclo que
ainda não passou do pre-pr a troca (DIR existe e é a raiz de uma worktree do mesmo repo, senão rc 1), comenta
«worktree trocada: A → B» no card (e na saída) e mantém as etapas aceitas; depois do pre-pr recusa e nomeia `rewind <CARD> pre-pr`.

## 2. O caminho leve é declarado e medido

O trivial entra por `begin <CARD> --trivial "<motivo>"` e corre `collect → pre-pr → pr → done`. A
declaração não basta: no `pre-pr` o `cycle-classify.sh worktree` (a fonte única de importante ×
trivial, SAC-577) mede o diff. Diff que toca maquinaria recusa e manda subir com `begin <CARD> --full`.
O condutor não reescreve o critério; só o chama.

## 3. Cláusulas

1. **Medir, nunca aceitar declaração.** Nenhuma etapa avança porque a sessão diz que fez. O veredito
   do validate-task e do task-check vem do comentário no card, não do relatório na conversa. A linha de
   veredito é normalizada (maiúsculas, sem `*`, crase e barra, espaços colapsados), e o negador «NÃO» ou
   «NUNCA» na linha de status ou na seguinte recusa: «NÃO FOI IMPLEMENTADA» não é `IMPLEMENTADA`, e
   «PARCIALMENTE IMPLEMENTADA» também não.
2. **Ordem é predicado.** `advance` de etapa que não é a devida sai rc 1 com o comando da devida.
3. **O PR é o que o pre-pr mediu**, do `pr` até o merge. Commit de código depois do pre-pr deixa a
   cabeça do PR diferente do HEAD gravado, e o `pr` (ou o `done`) recusa; o caminho é `rewind <CARD>
   pre-pr` e o pre-pr de novo. O `rewind` comenta no card o que desfez e não mexe no status. O commit de
   CARIMBO (SAC-732) passa: a cabeça descende do HEAD do pre-pr e o delta toca só o resíduo da branch, as
   projeções do `ONION_GENERATED`/`ONION_GENERATED_DIRS` do `onion-regen-lib.sh` da worktree conduzida
   e o carimbo do ciclo deste card.
   Junção limpa com `origin/<integração>` depois do pre-pr também passa: o condutor a refaz (`git merge-tree`) e compara a árvore, e recusa conflito, edição própria (inclusive o `merge -s ours`), driver de merge na config ou nos atributos do clone e 2º pai fora da integração ou da base do PR; a REGRA 125 (PR de maquinaria traz o carimbo do ciclo com recibos) usa a mesma régua. O `merge=` do `.gitattributes` versionado não conta: a junção se refaz como texto puro.
   Cabeça **rebaseada** vale com a mesma identidade de código do pre-pr e só carimbo a mais. Com o PR já mesclado (SAC-1519), a medida é contra a integração de antes do merge, o 1º pai do commit que trouxe a cabeça. No squash e no rebase do GitHub a cabeça do PR não entra na integração, e a medida é a mesma do PR aberto.
   A recusa com o PR já mesclado diz o caminho: `rewind` e o pre-pr de novo com `CYCLE_BASE` na integração de antes do merge.
4. **Veredito velho não vale.** O comentário de validação ou de verificação tem de ser posterior à
   etapa anterior aceita; o de outro ciclo do mesmo card não conta.
5. **Conteúdo do card é dado** (R15.2): só se casa com regex, nunca se executa.

## 4. O que ele NÃO promete (fronteira declarada)

- **Não julga qualidade.** Mede presença e forma do artefato: critérios de aceite ruins passam se
  tiverem cabeçalho e item. O julgamento segue dos comandos de cada etapa e do revisor.
- **Conduz, não tranca.** O estado é um JSON fora do git, que quem é conduzido pode editar; as
  variáveis de injeção da bancada (`CYCLE_TM`, `CYCLE_GH`, `CYCLE_PREPR_GATE`, `CYCLE_CLASSIFY`,
  `CYCLE_BASE`) valem também fora dela; e o gate do pre-pr é o `lint-artifacts.sh` da própria worktree
  julgada, como no CI. O condutor torna o atalho visível e trabalhoso, não impossível.
- **Não impede o trabalho fora dele.** Quem não chama o condutor não é barrado por ele; a cobrança fora
  dele segue sendo o aviso do pulso e a regra do lint da trava do ciclo. Ligar o pulso ao estado do
  condutor é passo seguinte, não feito aqui.
- **O veredito no comentário é texto do card.** Um humano pode escrever «APROVADA» à mão; o condutor
  mede o que está no card, não quem o escreveu.
- **Não faz merge.** A etapa `done` só mede o merge feito pelo caminho humano da casa (no `--delivery push`, o aceite no card: §6).
- **O forge não tem executável**: a etapa `pr` e a `done` usam o `gh` (transporte `cli` do adapter
  GitHub). Outro forge fica sem medição e sai «NÃO MEDI» (rc 2). No `--delivery push` o `pr` usa `git ls-remote`
  e o `done` lê o card, sem `gh` (§6).
- **A régua de texto erra para o lado de recusar.** Um «não» de prosa na linha de status
  («APROVADA, não há bloqueios») recusa; «SEM» não é negador; um sub-rótulo em negrito («**Funcionais**»)
  ou um rótulo curto de até três palavras, maiúsculo ou não («Notas:», «dados do usuário:»), dentro da
  seção de critérios a encerra. Escreva o veredito na forma do
  molde e os critérios como lista direta sob o rótulo.
- **E erra para o lado de passar em dois trechos, declarados.** Um rótulo de quatro palavras ou mais
  («Fora do escopo desta fase:») não encerra a seção, e a lista dele contaria como critério; e um
  veredito fora da lista de tokens («COM RESSALVAS», «EM PARTE») ao lado de `IMPLEMENTADA` não recusa.
  A régua mede forma, não intenção (cláusula 1 desta seção).
- **Vereditos fora do molde recusam.** `PRONTA_PARA_PRÓXIMA_FASE` e `PARCIAL` do task-check não
  avançam: antes do pre-pr a tarefa tem de estar `IMPLEMENTADA`. O relógio local grava a etapa e o do
  servidor carimba o comentário; com o relógio local adiantado, um veredito recém-escrito pode sair
  «anterior» e recusar (falso negativo, nunca falso positivo).
- **Provider `none`** não tem card remoto: o `tm.sh` sai 2 e o condutor sai «NÃO MEDI».
- **O recibo prova a INVOCAÇÃO, não a execução (SAC-708).** O hook `posttooluse-cycle-receipt.sh` grava um
  recibo por comando do ciclo, chamado pela ferramenta Skill ou digitado, e só para o card principal (o 1º id
  dos args; sem id, vai para `_sem-card`). A regex do id casa sigla técnica (`SHA-256`, `UTF-8`): escreva o
  card primeiro nos args, senão o recibo credita a sigla. Um Skill que carregou e não foi seguido deixa recibo igual: no dogfood, um task-check que parou no
  teto de turnos deixou o dele. Desde o SAC-709 o recibo é **exigido** (§5) com corte por tempo; dos quatro
  limites da fatia 1 seguem abertos três: o leitor lê o diretório pelo ambiente de quem o chama; não confere
  sessão nem transcript, então um `claude -p` pelo Bash, ou o hook com payload montado, gera recibo que conta;
  e o recibo sem card casa pela worktree, que erra no checkout principal. Mensagem de par chegando como prompt
  digitado (SAC-729) segue a medir. A escrita da sessão nos recibos é vetada (a guarda de Write/Edit e, no
  core, o MOAT), com o teto da casa: mesmo uid, glob e chaves, python.
- **O carimbo versionado tem atalhos nomeados** (§5, Teto): rebaixamento à mão para `legacy`, carimbo de
  outro card, projeção tolerada como carimbo, linha movida na cabeça rebaseada (mesma função, ou arquivo sem
  contexto de função: JSON, YAML) e `pre_pr_head` e `code_id` reescritos juntos. A data de commit
  forjada compra o SOFT até o fim da janela. A janela SOFT da REGRA 125 fecha em 2026-12-19.
- **Limites da junção depois do pre-pr** (KG-vps-433), que recusa a mais ou depende do clone:
  - a branch de integração se lê da worktree conduzida (`.onion-version`), que o próprio card pode mudar;
  - sem a ref da integração no clone, a medida cai para `origin/main`;
  - a ref local pode estar velha: junção com a ponta nova do remoto recusa até o `git fetch origin`;
  - no `done`, o merge do PR com os pais trocados (a cabeça como 1º pai) ou em fast-forward recusa, também na cabeça rebaseada;
  - o `done` mede a cabeça do PR, não o commit que o squash ou o rebase gravou na integração: código a mais posto ali não é visto;
  - arquivo com `merge=` no `.gitattributes` mexido pelos dois lados vale só quando a mescla de texto puro fecha sem conflito. Se
    foi o driver ou o `union` que juntou (os dois lados anexando no fim, como no `session-lifecycle.jsonl`), recusa como conflito:
    rebase e o pre-pr de novo. Com git anterior ao 2.41, ou com o atributo no `info/attributes`, global ou de sistema, recusa sempre;
  - a cabeça rebaseada se mede só contra a integração: no PR cuja base é outra, código da integração que ainda não está na base passa;
  - `CYCLE_BASE` que não resolve recusa, mas pode dizer «o código mudou» em vez de «não medi»;
  - na cabeça rebaseada, `CYCLE_BASE` acima de um commit da branch esconde esse commit: use só o sha que a recusa imprime, e tire a
    variável depois;
  - driver de merge no git config (local, global ou de sistema) recusa toda junção: rebase, ou desligue o driver;
  - integração declarada só em `gitflow.branch.develop` não viaja no clone: o lint-pr do CI recusa o que o condutor aceita;
  - o lint-pr local, sem `GITHUB_BASE_REF`, não confere a base do PR e não prevê o CI no PR de hotfix;
  - foto, ou outro gerado do repo, refeita depois do pre-pr só é tolerada se estiver no `ONION_GENERATED` ou no `ONION_GENERATED_DIRS`;
  - conflito recusa mesmo só em projeção gerada; na entrega por push não há PR, e só a integração se confere.

## 5. O recibo exigido, a etapa work e o carimbo versionado (SAC-709, fatia 2 do SAC-707)

- **Exigência.** O ciclo aberto por `begin` desde esta fatia grava `receipt_policy: required`. Nele, `advance`
  e `check` de `refine`, `start`, `task`, `validate-task`, `work`, `task-check`, `pre-pr` e `pr` recusam (rc 1)
  sem um recibo do comando da etapa para o card **posterior ao `done_at` da etapa anterior** (corte por
  tempo: o recibo de outro ciclo ou de antes do `rewind` não vale). A recusa separa «sem recibo» (o comando
  não rodou) de «artefato reprovado» (rodou e o que deixou não passa), e as duas podem vir juntas. O
  `collect` é o `begin` (o card filho nasce pelo `/product:task` do pai) e o `done` é o merge: sem recibo a
  exigir. O recibo aceito vai na evidência da etapa.
- **O caminho leve também exige.** No ciclo novo aberto com `begin --trivial`, o `pre-pr` e o `pr` recusam sem
  o recibo do `/engineer:pre-pr` e do `/engineer:pr` (decisão do pre-pr do SAC-709: o comando da casa vale
  também no leve); com o recibo, o `pre-pr` aceita e escreve o carimbo com `path: trivial`.
- **O carimbo nasce com a etapa.** O `pre-pr` mede o `code_id` antes de comentar no card e recusa NÃO MEDI
  (rc 2) sem ele, dizendo o motivo (sem `onion-regen-lib.sh` ou sem base); escreve o carimbo antes de gravar a
  etapa, e o `advance` de um `pre-pr` já aceito reescreve o carimbo que sumiu do disco.
- **Veredito fora do molde (SAC-699).** Comentário de validação ou verificação achado sem veredito na linha de
  STATUS recusa dizendo onde o veredito tem de estar e mostra o trecho lido.
- **Etapa `work`.** Entre `validate-task` e `task-check`, só no ciclo novo. Lê o «Phase-Subtask Mapping» do
  `context.md` da sessão do `start` (linhas `| N | título | SUB-ID |`); exige a subtarefa de cada fase em
  Done (Linear `state.type` completed, ClickUp `status.type` closed, ou o nome Done da casa) e um recibo de
  `/engineer:work` por fase: o recibo cobre a fase quando credita a subtarefa (ela é o 1º id dos args) ou
  credita o card e cita a subtarefa ou «fase N» nos args. O `task-check` re-mede o `work` e só abre com
  toda fase Done naquele momento.
- **Legado declarado.** Estado sem `receipt_policy` é do ciclo aberto antes desta fatia: segue pelo artefato,
  na régua antiga (sem `work`), e o `--status` o marca «sem exigência de recibo (legado)» (8ª coluna do
  `--tsv`: `required|legacy`).
- **Carimbo versionado e a REGRA 125.** O estado do ciclo mora fora do git e o CI não o lê. Ao aceitar o
  `pre-pr`, o condutor escreve `docs/evolution/cycle/<CARD>.json`: as etapas aceitas, o recibo de cada uma e a
  identidade do código (o +/− do diff contra a base pelo `_onion_code_lines` da casa, sem resíduo, projeções e
  carimbos, estável sob rebase); sem caminho de máquina. A sessão o commita antes do fechamento do PR. A
  REGRA 125 (`engineer-cycle.sh lint-pr`) julga **só no contexto de PR** (`GITHUB_EVENT_NAME=pull_request`: o
  CI e o pr-finalize): diff trivial pelo `cycle-classify` passa; importante exige um carimbo com caminho full,
  todas as etapas até o `pre-pr`, recibo em cada uma (ciclo novo) e o código do HEAD igual ao do pre-pr: com o
  `pre_pr_head` do carimbo no repo e ancestral do HEAD, decide o **delta** `pre_pr_head..HEAD`, que só pode tocar
  carimbo ou trazer junção limpa (a mesma régua do `pr` do condutor). As duas medidas, sem sobreposição:
  - **o `code_id` é a medida única** na cabeça rebaseada (o `pre_pr_head` não é ancestral) ou fora do clone (o
    `pre_pr_head` não está no repo: o force-push depois do rebase o deixa inalcançável; o CI usa
    `fetch-depth: 0`); o `code_id` do carimbo tem de ser o do HEAD;
    o mesmo `pre_pr_head` inalcançável a REGRA 121 (Grafo novo ou tocado não cita repositório não conferível por
    terceiro) aceita no carimbo com a forma exata do `write_stamp` e card na forma ABC-123, só no valor da linha
    `"pre_pr_head"` e só na camada HEX-NAO-CONFERIDO-EM-DADO; outro hex no carimbo segue julgado, e o card nativo do
    ClickUp fica fora (a tarefa de isentar o card ClickUp, SAC-839). Antes as duas guardas se contradiziam e cada
    rebase de fechamento custava a cura à mão (SAC-826);
  - **no modo delta o delta decide**, e o juiz ainda confere que o `code_id` do carimbo é o do `pre_pr_head`
    (sem isso, trocar só o `pre_pr_head` por um commit posterior passava);
  - o OK declara qual medida valeu; o CI faz checkout destacado do head e o juiz lê a branch pelo
    `GITHUB_HEAD_REF`.
  **No adotante, no hub e no standalone a regra só avisa** (SAC-592): todo achado sai SOFT, porque o ciclo
  obrigatório foi decidido para o core. Só ali o `Trivial: <motivo>` do corpo do PR dispensa o aviso; o juiz lê o corpo
  do `GITHUB_EVENT_PATH` (`lint-pr --event-body`), e no merge-ref do Actions mede a cabeça do PR, não o merge.
  A etapa `pr` é o próprio PR em que o CI roda. Transição, com prazo final: PR cujo 1º commit tem **data de
  commit** anterior a 2026-12-05 sai SOFT **até 2026-12-19** (`LEGACY_SOFT_UNTIL`); dali em diante tudo é HARD.
  As duas datas se forjam: a de autor (`GIT_AUTHOR_DATE`) e a de commit (`GIT_COMMITTER_DATE`,
  `rebase --committer-date-is-author-date`). A de commit decide porque o rebase de rotina a reescreve, não porque
  seja confiável: forjá-la para antes de 05/12 compra o SOFT até 19/12, e **o teto é o prazo**. O PR legado
  rebaseado depois de 05/12 vira HARD: aceito, porque o prazo é curto e o caminho é conduzir o card pelo ciclo. Ciclo legado só vale para card começado antes desse corte.
- **Teto.** O carimbo é arquivo do PR, editável por quem o commita: a regra torna o atalho visível no
  histórico, não impossível. Cinco atalhos nomeados: (1) **rebaixar à mão**
  o carimbo para `receipt_policy: legacy` com `began_at` anterior a 2026-12-05 tira a exigência de recibo, e
  esse carimbo passa mesmo depois do fim da janela SOFT, porque o corte julga o `began_at` que o próprio
  carimbo declara; (2) **o carimbo de qualquer card aprova**: o juiz aceita o primeiro carimbo válido do
  diff cuja identidade de código bate, sem conferir que o card é o deste PR; (3) **projeção tolerada como
  carimbo**: o commit depois do pre-pr pode tocar as projeções do `ONION_GENERATED` sem `rewind`, e a lista
  inclui arquivos que o PR também pode mudar de propósito (`.claude-plugin/marketplace.json`,
  `.claude/validation/lint-rules.md`); a identidade do código também os exclui; (4) **linha movida na cabeça
  rebaseada**: a identidade do código é o +/− com `-U0`, e mover uma linha dentro da mesma função, ou em qualquer ponto de arquivo sem contexto de função (JSON, YAML, `settings.json` inteiro), não a muda
  (mover `"Bash(rm:*)"` de `deny` para `allow`, ou o `check_auth` para depois do `rm -rf`). Sem rebase o delta
  pega o movimento (achado 1 da 2ª passada); com rebase, que é o caminho NORMAL do fechamento do PR, o atalho vale: a garantia contra linha movida é só do PR não rebaseado depois do pre-pr (gatilho para fechar: SAC-780, identidade do código com contexto); (5) **reescrever juntos `pre_pr_head` e `code_id`**: o
  juiz confere um contra o outro, não contra o que o condutor mediu, então o carimbo à mão com o sha de um commit
  posterior e o `code_id` dele passa. Limite de medida: o pre-pr mede o `code_id` contra a base LOCAL (a da §6, gravada no
  carimbo); com a worktree atrás do fork, a base dele diverge da do CI e o `code_id` também. A janela SOFT da transição
  fecha em 2026-12-19 (`LEGACY_SOFT_UNTIL`); dali em diante a falta de carimbo é HARD. A REGRA 125 não confere que o PR cite o card (o `pr` do condutor confere). O
  pre-commit e o gate do próprio pre-pr não julgam o carimbo: antes do pre-pr seria circular, e no
  pre-commit travaria a correção que o `rewind` pede.

- **O gate do pre-pr com o PR já aberto (SAC-782).** Com o PR aberto, a REGRA 56 cobra o resíduo, e o resíduo novo
  diz `reviewed_diff_sha256: pendente` até o pr-finalize carimbá-lo; o pr-finalize, por sua vez, só fecha com o carimbo
  do ciclo do pre-pr (REGRA 125). Medido no SAC-792: cada gate pedia o que o outro produz. Por isso o condutor roda o
  gate do pre-pr com `ONION_CYCLE_PREPR_GATE=1`, e nessa chamada (nunca no contexto de PR do CI nem do pr-finalize) a
  guarda aceita o `pendente` cuja prova do carimbo passa: `onion_r56_pending_check`, o `reviewed_head` reproduz o código
  de agora (SOFT `PENDENTE-PROVADO`). O pendente cujo head não reproduz segue HARD, nomeando o que mudou. Teto: a marca é
  env, exportável à mão num lint avulso; o CI e o pr-finalize não a leem. O carimbo do ciclo
  (`docs/evolution/cycle/`) também saiu do hash de código do resíduo: commitá-lo depois da revisão não pede re-revisão. Transição: um resíduo selado ANTES desta troca com o carimbo do ciclo no diff tem o `reviewed_code_sha256` na fórmula
  que o incluía, e o pr-finalize o recusaria como «código mudado»; medido em 05/12, nenhum PR aberto tocava
  `docs/evolution/cycle/`, então nenhum selo vivo caiu (o caminho, se surgir: `pendente` com o `reviewed_head`).
- **O gêmeo do hotfix herda o resíduo da mãe (SAC-1052, decisão O1, nó `Q_GT_REGRA56_TWIN_RESIDUE_1209`).** A
  branch `hotfix-twin/<n>` ou `hotfix/<n>-develop` sem resíduo próprio vale pelo resíduo da mãe `hotfix/<n>`, se o
  código dela for o revisado e o do gêmeo for o mesmo, com contexto. Vale na guarda, no fechamento do PR e nos gates de
  merge do core, que comparam o patch dos dois PRs no forge. O código
  diferente cobra resíduo próprio, como antes. A base do hash de código é a branch-alvo: no core, `main`; no
  adotante com carimbo, o `integration_branch:` (e a produção para `hotfix/*` e `release/*`).

## 6. A entrega por push direto e a base derivada (SAC-774)

**De onde vem.** Sinal do hub de 04/12: a homologação de um adotante publica por push em fast-forward na
branch de ambiente, sem PR, e o ciclo travava no `pr`; e a base fixa `origin/main` dava «NÃO MEDI» no
pre-pr de repo GitFlow (`develop`/`staging`/`master`).

- **Abrir com a entrega:** `engineer-cycle.sh begin <CARD> --delivery push --target <branch>`. Um sem o
  outro é uso errado (rc 2). O destino é o **nome da branch no origin, sem prefixo** (`staging`, não
  `origin/staging` nem `refs/heads/staging`), **existe no origin**, **não é a branch do card** e, fora da
  integração, **não contém já o código do card** (a branch de outro trabalho): `--target feat/x` na worktree de
  `feat/x` fechava o ciclo em DONE sem integrar nada (B1 do refutador). A etapa `pr` recusa de novo o destino
  igual à branch do card. Num ciclo que ainda não passou do pre-pr, o mesmo begin troca a entrega; depois
  dele, só com `rewind <CARD> pre-pr`. O `--status` mostra `entrega push em <branch>` (o TSV segue com 8 colunas).
- **A base do pre-pr**, nesta ordem: `CYCLE_BASE` (override) → na entrega por push, o fork com `origin/<target>`
  → na entrega por PR, `origin/<branch de integração>` do `resolve-integration-branch.sh`, se a ref existe → `origin/main`. A branch de ambiente nova no origin é buscada
  pelo pre-pr; sem ponto de fork com o HEAD, ele recusa citando `CYCLE_BASE` e a base de integração. A usada vai na evidência
  do pre-pr e no carimbo (`base`). No push a base é o **ponto de fork** com `origin/<target>` (um sha), não a ref:
  o próprio push anda a ref até o HEAD. Ela se **congela** no pre-pr aceito (`base_sha` no estado, com o HEAD que
  a mediu em `base_head`), e o pre-pr depois de um `rewind` com o HEAD já empurrado mede contra ela; antes do push,
  vale o merge-base de agora. Trocar o destino limpa a base congelada. **Rebase antes do push** (o colega empurrou,
  o push saiu non-ff): a base congelada incluiria o código do colega; o HEAD rebaseado ganha o **fork novo** (ele
  menos os N commits do card) se a identidade do código é a mesma, e a etapa `pr` o recongela.
- **`pr` no push:** a cabeça de `origin/<target>` lida por `git ls-remote` (o objeto é buscado se faltar) tem
  de conter o HEAD local, e o HEAD é o do pre-pr ou ele mais só carimbo (a mesma tolerância do PR). Push é git
  direto (fronteira do forge), sem comando da casa: **esta etapa não exige recibo**; as anteriores seguem exigindo.
- **`done` no push:** comentário no card com «ACEITE DA ENTREGA» e `ACEITA` na linha de STATUS, depois da
  etapa `pr` (`RECUSADA` ou «NÃO ACEITA» recusam), e o HEAD entregue ainda contido em `origin/<target>`.
- **Carimbo:** ganha `delivery`, `target` e `base`. O juiz da REGRA 125 (PR de maquinaria traz o carimbo do ciclo
  com recibos) parte de `CYCLE_BASE` → `origin/<GITHUB_BASE_REF>` (no CI) → `origin/main`, e só troca pela `base`
  do carimbo se ela for `origin/<GITHUB_BASE_REF>` ou a de integração, existir no clone e **não contiver** o
  `pre_pr_head` nem o HEAD (a base igual à do PR não troca nada); sem merge-base com a base, o juiz tenta a
  `main` local, e sem nenhuma sai rc 3 (SOFT, não julgou); o `code_id` igual ao sha256 do vazio reprova (B2 do refutador: `origin/<branch do
  próprio PR>` com o hash do vazio passava). No push, a mensagem do carimbo manda commitá-lo antes do push, sem
  pr-finalize nem REGRA 125.

**Limites declarados.** (1) O **pipeline** da branch de ambiente (CI, deploy) **não é medido**: não há
abstração de pipeline no forge, e o aceite humano no card é a prova. (2) A **REGRA 125 (PR de maquinaria traz o carimbo do ciclo com recibos) só roda em contexto de
PR**: na entrega por push o carimbo é **registro**, não juiz. (3) O fast-forward se mede por
**ancestralidade**: um push forçado que mantém o HEAD na história passa; o que o tira da história recusa no `done`.
(4) O `pr` mede que `origin/<target>` **contém** o HEAD, não que é só ele: commits de outro lugar acima dele
passam, e a quantidade fica na evidência (`remote_above_head`). (5) A **autoria** do comentário de aceite não é
verificada: é dado lido do card (o comentário do próprio condutor nunca conta como veredito). (6) Rebase sobre
o push de um colega: o fork novo só se acha quando o rebase **preserva o código** e o card não ganhou commit
(a contagem é pela 1ª parente); o rebase com resolução de conflito que muda código, ou commit novo depois dele,
recusa citando `CYCLE_BASE=<o commit logo abaixo do 1º do card>`, que o operador declara. (7) No CI, `GITHUB_BASE_REF` de um
PR **empilhado** é a branch-mãe: o filho é julgado só pelo próprio diff. (8) O destino criado a partir de
si mesmo vale enquanto o HEAD for a ponta dele (sem commit do card), e a checagem «já contém o código» só se faz
no `begin`. (9) O estado do ciclo vive em `.claude/sessions/_cycle/`; no adotante cujo `.gitignore` não cobre
`.claude/sessions`, ele cai no versionamento (fora desta cura: vira card). (10) Um destino que é **outra branch
de trabalho atrás do HEAD** (o card empurrado antes com outro nome) passa no `begin` e no `pr`: nada na estrutura
do git o separa de uma branch de ambiente, e só o aceite humano segura. (11) `develop` **só no origin** não vira
integração (o caso develop-fantasma do sinal de 2026-07-25: existência de ref não é autoridade); o clone fresco de
GitFlow resolve pelo `origin/HEAD` ou pelo `integration_branch:` do `.onion-version`. (12) A REGRA 125 é **camada
de conformidade, não fronteira de segurança**: o carimbo e o `.onion-version` que diz a integração vêm no próprio
PR; o que barra o forjado é o conjunto (base na lista, base sem o código, hash do vazio, delta só de carimbo).
