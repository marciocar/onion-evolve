# «Pode rodar» — autorização de um toque

A doutrina da autorização que o maestro dá no prompt da sessão. Ela cobre **dois atos**, o merge e o
relógio do pulso da batuta (desde 27/12/2026), no **nível 1**.
Decisão de 18/11/2026, com a ressalva dele: «Opção 1 para começar, mas isso pode virar até 2fa no futuro; eu tenho
que poder rodar as coisas e me identificar se o nível de segurança exigir». Por isso todo ato carrega um **nível**.

## O fluxo (o maestro só digita a frase)

1. A sessão prepara o ato **pelo executor**: `bash ops/pr-merge-verified.sh <N> --one-touch-request` (core-only). O executor roda **todos** os gates dele (CI verde no head, ponta da base, rascunho,
   catraca do repo próprio) e só então grava o **pedido** canônico em
   `${XDG_STATE_HOME:-~/.local/state}/onion/approvals/requests/<session>.json`. Ele mostra **uma linha**:
   `⏸ merge <repo>#<PR> @<sha curto> (<branch>) — responda: pode rodar`.
2. O maestro digita `pode rodar` no prompt **daquela** sessão. O hook `UserPromptSubmit`
   (`.claude/hooks/userprompt-one-touch-approval.sh`) grava a **aprovação**: o hash do pedido, 10 minutos contados
   **a partir da palavra** e uso único. O hook devolve à sessão uma linha com o comando a rodar, que é sempre o
   `<N> --one-touch` do executor (SAC-917, medido no merge do #1857 em 07/12/2026): o hook só repete o comando gravado
   no pedido quando ele segue a forma que o executor grava; senão diz o canônico e nota como pedir. O
   `one_touch.py request` à mão é a forma interna do executor e recusa o `--run` fora dessa forma (flag do maestro,
   outro script, outro PR ou repo, comando encadeado).
3. A sessão roda o ato. O **executor** confere a autorização contra o estado atual e grava o uso no **livro dele**
   antes do merge.

A recusa sempre cabe em uma linha e diz o que fazer.

## O relógio do pulso (27/12/2026): o segundo ato

Pedido do maestro: executar «sem que um humano tenha que rodar o comando mais (no maximo autorizar)». O ato
`baton-pulse-timer` tem dois verbos, `install` e `uninstall`, e o executor é o próprio `ops/baton-pulse-timer.sh` (core-only).

1. A sessão roda `bash ops/baton-pulse-timer.sh install --one-touch-request` (core-only). O script faz o ensaio, confere as
   precondições e só então grava o pedido. A última linha diz o que vai acontecer, o checkout que o relógio vai rodar, se ele substitui o
   relógio atual, o desfazer e «responda: pode rodar».
2. O maestro digita `pode rodar`. O hook grava a aprovação e devolve o comando canônico.
3. A sessão roda o mesmo script com `install --one-touch`. Ele confere a palavra, grava o uso no livro **antes** do
   efeito, executa o mesmo caminho do `--apply` e prova com um `status` à parte:

| Fim | rc | O que fazer |
|---|---|---|
| `PROVADO` | 0 | nada |
| `PROVADO com medição degradada (rc N)` | 0 | o relógio está ligado: ler o motivo no retrato (`degraded`) e esperar a rodada seguinte, em 10 min; se repetir, curar a causa. Não precisa de outra palavra |
| `FALHOU` | 1 | ler o motivo, curar e pedir de novo |
| `DESCONHECIDO` | 3 | medir com o `status` antes de pedir; nunca repetir sozinho |

- **O que a palavra amarra**: a sessão, o ato, o verbo, o repo, o sha256 do script e o sha256 do conteúdo (caminhos, units
  que o ato grava, o medidor que elas rodam e as units que estavam instaladas).
- **Se algo mudou depois da palavra**: as precondições vêm antes e recusam **sem gastar** (script ou motor diferente de
  origin/main, checkout fora da main, mudança não commitada). Passadas elas, conteúdo diferente recusa e **gasta** a
  palavra; script diferente do que pediu recusa sem gastar, e a palavra só serve ao script do pedido.
- **Código revisado**: o script e o motor têm de ser os de `origin/main`, byte a byte, no pedido e no uso.
- **Bancada**: `BPT_*` recusa, salvo com `ONION_BATON_TIMER_TEST=1`, que sai escrito no pedido.
- **O que ela não amarra**: o que o medidor chama por dentro, e o que entrar na main depois do install. O relógio roda o
  checkout principal, na versão em que ele estiver.
- **Um pedido por sessão**, e o livro é um só. O relógio recusa pedir com um merge vivo na fila, e diz qual. O merge
  segue como era: o pedido dele substitui o do relógio.
- `--apply` continua existindo, para o terminal do maestro, e continua vetado à sessão.
- A **palavra com número**, abaixo, é só do merge.

## Como levar outro ato para o «pode rodar»

Um ato por vez, por PR, com a palavra do maestro. O script precisa ter, antes:

1. **Sem root**: nada de `sudo` nem de senha no terminal.
2. **Ensaio**: sem flag, mostra o que faria e não muda nada; se uma precondição falha, sai com erro.
3. **Desfazer**: um verbo do próprio script, já exercido.
4. **Status que prova**: uma leitura à parte, com linha de máquina (`state=…`), que separa «não está» de «não consegui ler».

Depois, no motor: a linha em `ACT_POLICY`, a entrada em `VERB_ACTS` (script, verbos, o texto que o maestro lê e o desfazer) e
o esquema. No script: `--one-touch-request` e `--one-touch`, iguais aos de origin/main, com o sha256 de tudo o que ele instala, o livro antes do efeito
e a prova depois. Na bancada: um caso por recusa, cada um com um mutante. Deploy, firewall, segredo e publicação não entram.

## A palavra com número (25/11/2026): sem o pedido prévio

Pedido do maestro: «quando eu digo "pode rodar 1763" ou "merge 1763" ou similar que você tenha certeza do que eu
estou falando, execute se ok». A frase que **nomeia o PR** pula o passo 1:

- **Frases aceitas** (a mensagem inteira, sem diferença de caixa, um ponto ou exclamação final tolerado): um verbo da
  lista fechada (`pode rodar`, `pode mergear`, `pode fazer o merge`, `pode fazer merge`, `merge`, `mergeia`,
  `mergear`), um conectivo opcional (`do`, `o`, `pr`) e de 1 a 5 números, com ou sem `#`, separados por espaço,
  vírgula ou `e`. Ex.: `pode rodar 1763`, `merge #1763`, `merge do PR #1763`, `pode rodar 1763 e 1765`.
- **Não registram**: texto a mais (`pode rodar 1763 agora`), pergunta (`merge 1763?`: pergunta não é ordem), mais de 5
  números, número com zero à esquerda, moldura de outra sessão. O hook diz em uma linha por que não registrou.
- **O que o hook grava**: para cada número, lê o PR no forge pelo repo do `origin` do cwd (estado e head) e grava
  `approvals/<session>.pr-<n>.json`, com o head daquele instante, nível 1, 10 minutos e uso único. PR inexistente,
  fechado ou mergeado não registra. Só registra o checkout que tem o executor do merge verificado (o hash do pedido
  cobre o conteúdo dele). A saída diz o comando, um por PR: o executor com `<n> --one-touch`.
- **O que o executor confere**: o mesmo de sempre (todos os gates, CI verde no head, ponta da base, catraca) e, da
  aprovação daquele PR, o repo, o head (andou depois da palavra: recusa e gasta), a frase humana no transcript que
  **nomeia aquele número** e o livro. O id da palavra no livro leva o número (`prompt_id#1763`), então dois números
  na mesma mensagem são dois usos.
- **No PR de guarda** ela substitui o `--maestro` no gate de guarda, como a palavra solta já substituía, **com duas
  exceções**: (1) PR que muda a **própria catraca** (o executor do merge verificado, o tsv de alvos do MOAT, o hook e o
  juiz do MOAT, o tokenizador, o `members.yaml`, o `settings`): a palavra com número **não basta**, porque ela amarra o
  head lido na hora do hook, que o maestro não viu; o hook não registra e o executor recusa (código 4 do `verify`);
  ali segue o pedido com o sha na tela e o «pode rodar» solto; (2) com o revisor do CI em fallback, ou em PR que muda a
  maquinaria do revisor, o resíduo isolado (`elenxo_isolado: true`) segue exigido pelo gate de fallback de guarda,
  com palavra ou sem ela.
- **Head recém-empurrado**: o hook recusa se o head do PR tem menos de 120 s e pede a frase de novo: o maestro digitou
  olhando um PR que acabou de mudar. A idade vem de um carimbo do **servidor**, o `created_at` mais antigo dos
  check-suites do sha (o GitHub o grava quando o push chega), nunca da `committer.date`, que quem commita escreve
  (`GIT_COMMITTER_DATE`). Head sem check-suite recusa («o CI ainda não viu este head»).
  **Tetos declarados** (3ª rodada da revisão isolada): (1) o check-suite é por **sha**, não por push: reempurrar um sha
  antigo herda o carimbo antigo (risco baixo: o executor exige CI verde no head, e o PR da catraca já não sai por
  palavra com número); (2) repo **sem CI** nunca registra palavra com número (falha fechada): ali segue o pedido e o
  «pode rodar» solto.
- **Lista de arquivos**: todas as páginas (`--paginate`) e o nome antigo da renomeação (`previous_filename`), como o
  executor: renomear um arquivo da catraca para fora não escapa. A regex da catraca do motor é a mesma do executor
  (a bancada compara as duas byte a byte).
- **Vírgula**: só com espaço depois (`1763, 1765`); `1,763` não vira `#1` e `#763`.
- **Palavra vencida ou gasta** não sombreia o pedido vivo do mesmo PR: o executor a ignora e usa o pedido; sem pedido,
  diz «a palavra com número para o PR #n venceu/já foi usada: diga de novo».
- **«pode rodar» solto** segue igual: vale para o pedido vivo da sessão.

## Quem autoriza: medido, não suposto (18/11/2026)

| sinal | prompt digitado pelo humano | mensagem de outra sessão (peer) |
|---|---|---|
| `origin.kind` no transcript | `human` | `peer` (com `from: uds:…`) |
| `promptSource` | `typed` (ou `queued`, digitado com a sessão ocupada) | `system` |
| `isMeta` | ausente | `true` |
| corpo | o texto | moldura `<cross-session-message …>` |

Também chegam como `user` as `task-notification` (`origin.kind: task-notification`, `promptSource: system`) e as
sugestões aceitas (`promptSource: suggestion_accepted`). **Nenhuma das duas autoriza**: sugestão é texto que o modelo
propôs.

O payload do hook (2.1.327, medido num diretório temporário) traz `session_id`, `transcript_path`, `cwd`,
`prompt_id`, `permission_mode`, `hook_event_name` e `prompt`, e **não traz a origem**. O hook dispara também para a
mensagem de peer e para a notificação de tarefa. O harness grava a entrada do prompt no transcript **depois** do hook:
na 1ª mensagem de uma sessão, o arquivo nem existe quando o hook roda. Daí a divisão:

- o **hook** confere o texto: a frase é o prompt inteiro (sem contar espaços nas pontas, caixa e um ponto ou
  exclamação final), sem moldura de outra sessão ou de sistema. Mensagem fora disso não autoriza, e ele diz por quê.
  Quando registra, a linha dele é condicional («vale se o maestro DIGITOU a frase»), porque a origem ele não vê;
- o **executor** confere a origem: entre as entradas do `prompt_id` no transcript, julga a que traz a frase (a
  auto-compactação disparada no envio grava o resumo com o mesmo `promptId`, antes) e exige `origin.kind: human`,
  `promptSource` `typed` ou `queued` e nenhum `isMeta`. O prazo de 10 minutos conta do horário dessa entrada.
- **no meio do turno** (medido em 20/11/2026, SAC-485, prompt_id `d82f5d09` e `81ad8498`): quando o maestro digita
  com a sessão trabalhando, o hook recebe o `prompt_id` **do turno em curso**, e a mensagem entra no transcript como
  `type: attachment` com `attachment.type: queued_command`, **sem** `promptId`: a frase em `attachment.prompt`, a
  origem em `attachment.origin` (`human` traz `commandMode: prompt` e `humanTurn: true`; peer traz `origin.kind: peer`
  e `isMeta`). O executor aceita essa forma só se ela está **dentro** do turno do `prompt_id` (o último `promptId` visto
  antes dela é o do payload), nasceu a até 30 s da gravação da aprovação, tem `humanTurn: true`, `commandMode: prompt`,
  `origin.kind: human`, nenhum `isMeta` e, se trouxer `promptSource`, ele é `typed` ou `queued`. Antes da cura o leitor
  só via a forma de topo e recusava («a frase … não está no transcript»). **Limite medido**: nenhuma das 44 mensagens
  humanas do meio do turno traz `promptSource`, então esta forma não distingue digitado de sugestão aceita; os 32
  aceites de sugestão medidos vieram com a sessão parada (forma de topo, recusada). Se o harness passar a marcar
  `promptSource` aqui, o executor já o julga;
- o **livro do executor** guarda o hash da aprovação **e** o id da palavra (o `prompt_id` no topo; `prompt_id/uuid` da
  mensagem no meio do turno; `prompt_id/*` quando o consume não leu o transcript, que gasta todo o turno): regravar a aprovação para a mesma palavra gera hash novo, mas não um segundo uso, e duas
  palavras no mesmo turno são duas palavras.

Falha **fechada** nos dois: o que não dá para ler não autoriza.

O teto inclui a **injeção pelo terminal**: no mesmo usuário Unix, `tmux send-keys 'pode rodar' Enter` no painel da
sessão é gravado pelo harness como digitação humana legítima, nas duas formas. Só o nível 2 (identidade que o agente
não controla) fecha isso.

## O esquema de ato (compartilhado)

[`act-request.schema.json`](act-request.schema.json) define o **pedido** (`onion.act-request/1`) e a **aprovação**
(`onion.act-approval/1`). O hash é sha256 do JSON canônico: chaves ordenadas, sem espaços e em UTF-8, no estilo JCS,
calculado sem o campo `hash`. Ele cobre o alvo (repo, ref completo, sha e PR; no ato com verbo, repo, verbo e conteúdo), o nível, os `approvals_required`, quem
pediu, o horário e o `nonce`. O hash da aprovação cobre `expires_at`, os aprovadores e o seu próprio `nonce`.

- `approvals_required: [{role, scope: content|execution, min_level}]`. O **dono da área** aprova o conteúdo, o «o
  quê». O **maestro** aprova a execução, o «como», quando o ato toca produção, segurança ou credencial. Há ato que pede
  os dois.
- Cada aprovação recebida guarda `{role, approver_id, channel, level, at}`. Os canais são `prompt` (nível 1),
  `slack-signed` (nível 2) e `passkey` (nível 3).
- **A v1 implementa só `role: maestro`, `scope: execution` e `channel: prompt`.** Qualquer outra combinação está
  declarada no esquema e é recusada com mensagem clara.

O esquema serve também aos atos da vps-ops (`tools/acts/<ato>.sh`: um comando e um log). O log desta peça segue o
mesmo formato: `<estado>/acts/approval-<evento>-<UTC>.log`, cuja última linha é `✓ RESULTADO …` ou `✗ RESULTADO …`.
`<estado>/usage.tsv` mede a experiência: ato, nível e segundos entre o pedido e a palavra.

- `effect: read|write|external` diz o que o ato faz. **Leitura pura nunca pede aprovação.** O merge é `external`.
- **Aprovação por plano** (declarada, fora da v1): aprovar passo a passo é «terrível», mediu o hub. Um pedido `act:
  plan` traz N passos, cada um com o efeito em linguagem simples, mais o escopo (a tarefa) e o prazo (ex.: 30 min). Um
  único «pode rodar» vale para o lote, e cada passo executado ainda confere o hash dele contra o plano. O motor de hoje
  recusa `plan` com mensagem clara.

### Restrições do esquema (alinhadas com os atos da vps-ops)

- O hash cobre o **conteúdo** do executor (`executor.script_sha256`) e os argumentos (`executor.args`), não só o nome
  do ato. O executor recalcula o sha256 do próprio script na conferência e recusa se ele mudou desde o pedido.
- O alvo é **neutro**: sem hostname, IP ou caminho de máquina.
- **Segredo nunca** entra em argumento, log ou hash.
- O log fica **fora do repo**, em diretório modo 700.
- Ato que pede TTY (a senha do GPG, por exemplo) declara `requires_tty: true` e **nunca** é autorizável por palavra.
  O motor recusa esse pedido, e o ato fica para o maestro rodar no terminal dele.
- **Defesa contra lavagem de permissão:** a palavra só vale quando o maestro a digita na **própria** sessão que pediu.
  Repasse de peer nunca conta, nem quando a outra sessão diz que o maestro autorizou lá. Cada sessão pede a sua
  palavra.

## Limites da v1

- Fora do merge, vale só para `install` e `uninstall` do relógio do pulso. Qualquer outro ato é recusado.
- No merge, vale para repo da lista fechada (o core e quem declara `owner_session` no `members.yaml`), inclusive o PR
  que toca a própria catraca, que antes só saía com `--maestro`. A autorização **substitui o `--maestro` só nisso**:
  não dispensa check, não declara CI inoperante e não abre repo alheio.
- Desde 2026-11-29 (`D_SESSION_AUTONOMY_GUARD_MERGE_1129`) a palavra é **aceita, não exigida** no PR de guarda da
  sessão do core, salvo na lista que a pede sempre (esta pasta inclusive, `docs/onion/session-merge-autonomy.md` (core-only)): com o resíduo de refutador isolado (na catraca, aprovando ou curando, e julgado pelo script de
  origin/main) a sessão mergeia sozinha e deixa o registro no PR para o maestro revisar depois
  (`docs/onion/session-merge-autonomy.md`, core-only).
- Repo de **outro dono** (cliente) segue recusado **sempre**, mesmo com autorização viva.
- No merge, a palavra vale só para o **repo da própria sessão**: com ela, o core não mergeia repo de outra sessão (o
  `--foreign-repo` é recusado junto). Repo com sessão própria viva tem o PR e o merge feitos por ela; o core só avisa.
- No merge, com autorização viva **não há auto-rebase**. Se o PR precisar de rebase, ou se o sha mudar, a autorização é gasta e
  o executor recusa: «o sha mudou: peça de novo depois do verde». A palavra vale para o ato final (o merge do sha X),
  não para a sequência.
- Deploy, firewall, segredo e publicação externa ficam **fora** da v1.
- O corpo da aprovação nunca passa pela campainha (doorbell). Se um dia algo passar por lá, será só um ponteiro.

## Honestidade: conformidade, não fronteira de segurança

No mesmo usuário Unix, o agente **pode forjar** o arquivo de aprovação, o livro e até o transcript. A camada impede a
sessão de se **autoautorizar por engano**, ou por mensagem de outra sessão. Ela **não** impede um agente hostil.

Não usamos o `ask` de hook: há relatos de que ele é aprovado sozinho em `bypassPermissions`, que é o modo das sessões
da casa. O veto `exit 2` do `--maestro` segue intacto. A autorização entra por outra porta, mais estreita.

## Pontos de extensão

- **Nível 2, fora da banda:** uma identidade que o agente não controla. O transporte declarado é a
  **ponte de mensageria da família**: DM no Slack pela ponte, com o portão por identidade da ponte verificando a assinatura,
  ou WhatsApp no celular do maestro. O mercado indica o mesmo caminho: review no forge por uma conta humana enquanto os
  agentes usam identidade própria (bot ou GitHub App); step-up de autenticação (RFC 9470); aprovação desacoplada no
  dispositivo do usuário (OpenID CIBA); NIST SP 800-63-4, AAL2. Entra **só onde o risco do ato pedir**.
- **Nível 3:** passkey ou 2FA (NIST SP 800-63-4, AAL3).

O canal novo entra em `IMPLEMENTED` e `ACT_POLICY` no [`one_touch.py`](one_touch.py), com a verificação dele, e
nunca por fora do motor.
