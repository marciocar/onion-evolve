---
branch: fix/env-advice-read-as-data
pr: pendente
date: 2026-12-13
reviewed_diff_sha256: ba82b2d754c28a1fae60d119163586f5999af46efe561325c594e3e7101199c0
reviewed_code_sha256: 90de1b04dbbbeb3a12d45403c4ddf5ba1cbe9dd1aa473aea592deb84cc4f4562
reviewed_head: 854d5cc39
findings_total: 8
findings_real: 8
findings_blocking: 2
tokens: 200000
duration_min: 81
findings_fixed: 3
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refuter-1190c
nota: "três passadas isoladas, cada uma numa worktree mktemp só leitura, com fixtures e env -i. A 1ª (head 4c5bfbbed) reprovou: o hook dava conselho de credencial para none e para valor inválido; o achado 2 dela (guarda e --set-provider prometiam o tm.sh para todo provider) também foi curado. A 2ª (26651e475) reprovou: o «para conferir» com --check aprovava a credencial só no arquivo, curado com --env-only. A 3ª (61d899277) aprovou: 30 ataques com o rc prometido, bancada 69/0 e 3 mutantes aplicados à mão mortos. tokens e minutos somam a 2ª (75k, 45 min) e a 3ª (85k, 27 min); os da 1ª não foram medidos. Uma 4ª passada (40k, 9 min) aprovou o delta 61d899277..854d5cc39, a linha do command-creator sem caminho .claude/ nu (REGRA 74), com o mutante da linha antiga dando 1 HARD no bundle montado."
---

# Passada adversarial: `fix/env-advice-read-as-data`

## O que muda

- Os três emissores que um agente obedece na hora (aviso do SessionStart em `task-manager-provider-hook.sh`, veto
  da guarda `pretooluse-env-guard.sh` e `env-check.sh --set-provider`) deixam de recomendar `set -a; source .env`
  (que EXECUTA o arquivo) e passam a apontar o caminho que lê o `.env` como dado, por uma régua de dois ramos:
  provider COM executável (`adapters/<p>.py|.sh`: linear, clickup, kg) → `tm.sh`, que lê o `.env` sozinho;
  SEM executável (jira, asana, zoho) → o adapter em prosa lê o AMBIENTE, então direnv, pass ou o mecanismo de
  secrets do projeto. `none` diz modo offline; valor inválido manda ao `/meta:setup-integration` sem ecoar o valor.
- 2ª passada isolada: o `env-check.sh` ganha o modo `--env-only` (só com `--check` e `--test`; com `--env` ou
  outro modo sai com rc 2). Nele o `value_of` não cai no arquivo: a chave ausente do ambiente sai como
  `❌ <CHAVE> (ausente do ambiente)` com rc 6 (código novo, documentado no cabeçalho), e o `--test` para antes da
  rede. O conselho dos três emissores para quem não tem executável manda conferir com
  `env-check.sh --env-only --check <p>` (ou `--test`); o `--check` comum segue lendo o arquivo, que é o caminho
  do `tm.sh`. O `/meta:setup-integration` diz o mesmo.
- Medido (fixture, `env -i`, provider jira, as 3 chaves só no arquivo): antes, `--check` → ✅ nas 3, rc 0; depois,
  `--env-only --check jira` → ❌ nas 3, rc 6, e `--env-only --test jira` → ❌, rc 6; com as 3 exportadas,
  `--env-only --check jira` → ✅, rc 0.
- Prosa: `/meta:setup-integration`, `/meta:adopt`, `/meta:federation-publish`, `/meta:federation-register`,
  `/engineer:pr`, `/engineer:pr-update`, o `@command-creator-specialist`, o preâmbulo de agente,
  a doutrina de guarda, os padrões de criação de comando e as KBs do GLPI e do Zoho trocam o source pelo caminho
  que lê como dado. A varredura (e2) barra a volta da recomendação no corpus de comandos, agentes, skills e KBs.

## Achados

- **1ª passada, 1 (blocking, curado):** o ramo novo do hook dizia «entregue as credenciais por direnv ou pass» para
  `none` e para valor inválido. Cura: `case` antes da checagem de executável (none = modo offline; inválido =
  /meta:setup-integration, sem eco), com casos em (s).
- **1ª passada, 2 (non-blocking, curado):** a guarda do arquivo de ambiente e o `--set-provider` prometiam o `tm.sh`
  para qualquer provider; passaram a usar a mesma régua de dois ramos do hook.
- **1ª passada, 3 (LIMITE, SAC-1195):** o carregamento por `source` sobrevive em `adapters/zoho.md` e no `zoho-token.sh`.
- **2ª passada, 1 (blocking, curado):** o «para conferir» dos providers sem executável (`--check` comum)
  aprovava a credencial que está só no arquivo enquanto o adapter lê o ambiente. Cura: o modo `--env-only`, casos
  (s4)/(s5) e mutantes.
- **2ª passada, 2 (LIMITE, SAC-1221):** o eco cru do valor vindo do ambiente, pré-existente.
- **2ª passada, 3 (LIMITE, SAC-1195):** a prosa dos adapters manda pôr a credencial no arquivo.
- **3ª passada, L1 (LIMITE):** valor só de espaços conta como presente no `has_key` (o `--check` comum já fazia).
- **3ª passada, L2 (LIMITE):** `--env-only` com provider que tem executável sai rc 6 com a nota «não cega».

## Mutantes

Todos com a guarda de «mutação aplicada» (o trecho casou e o arquivo mudou), sob `env -i` ou fixture:

- **(s-MUT)** hook (sem e com executável), veto e `--set-provider` com a recomendação de source de volta → o
  detector a acha nos quatro.
- **(s2-MUT)** `hookcase` (o hook sem o `case` de none/inválido), `hookinv` (o inválido volta a dar conselho de
  credencial), `guardlist` e `setlist` (a checagem de executável trocada por `true`) → o juiz reprova os quatro.
- **(s3-MUT)** `gwt` (o veto numa worktree sem o caminho do checkout principal cai em «não resolvido») e
  `setnone` (o `--set-provider none` sem o ramo offline promete executável) → mordem.
- **(s4-MUT)** `envfall` (o `--env-only` volta a cair no arquivo: com a credencial só no arquivo dá ✅ e rc 0),
  `hookadv` e `setadv` (o conselho sem executável volta ao `--check` sem o modo) → mordem.
- **(s5-MUT)** o `case` de modos do `--env-only` afrouxado para aceitar qualquer modo → a sonda de recusa (rc 2 em
  `--provider`, `--get`, `--lint`, `--set-provider` e `--env`) morde. O (s5) prova também, com um `curl` falso no
  PATH e contraprova exportada, que o `--test` só-arquivo para antes da rede.
- **(e2-MUT)**, **(e2-MUT-norepo)**, **(e2-MUT-rc)** e **(e2-POS)**: o padrão separa recomendação de menção, a
  varredura fora de git reprova como «não rodou» (e a versão sem essa exigência é pega), e o controle positivo
  acha a frase plantada no escopo.

## Limites declarados

- **LIMITE com card (SAC-1221):** o hook de sessão e o `die` do `--set-provider` ainda ecoam cru o valor que vem do
  AMBIENTE (`TASK_MANAGER_PROVIDER` exportado). Pré-existente; o valor vindo do `.env` já sai trocado por
  «inválido».
- **LIMITE com card (SAC-1195):** a prosa dos adapters manda pôr a credencial no `.env`
  (`.claude/utils/task-manager/adapters/asana.md:29`, `.claude/utils/task-manager/adapters/jira.md:827`), o que
  conflita com «direnv ou pass» do conselho para quem não tem executável; o `zoho.md` já está no SAC-1195.

- **LIMITE com card (SAC-1195):** `.claude/utils/task-manager/adapters/zoho.md:120` (a doc que o agente lê ao
  operar o Zoho) e o `zoho-token.sh` (l.10, l.11 e l.42) ainda mandam `set -a; source .env; set +a`, em
  contradição com o `/meta:setup-integration` deste PR. Fora daqui por escopo: o helper precisa ler as credenciais
  como dado, e o (e2) ainda não varre `.claude/utils/`. Comentado no SAC-1195 em 2026-12-14.
- **LIMITE sem cura:** o regex do (e2) é uma guarda por lista de formas. Passam por ele, com zero ocorrências
  hoje no corpus varrido: «carregue o arquivo .env», `source .env.local`, `source "$ENV_FILE"`,
  `export $(cat .env | xargs)` e `eval "$(cat .env)"`. Uma forma nova de recomendar o carregamento escapa até
  alguém a pôr na lista.
- **LIMITE sem cura:** o veto, sem provider no ambiente, resolve o provider lendo do `.env` (o da raiz ou o do
  checkout principal) SÓ a chave `TASK_MANAGER_PROVIDER`, como dado, pelo `env-check.sh --provider`, a mesma via
  do `tm.sh`; o valor nunca é ecoado. Consequência: os casos de outras famílias que disparam o veto real sem provider
  no ambiente recebem um conselho que depende da máquina (o texto do conselho, nunca o veredito exit 2). Os casos
  desta branch fixam o provider no ambiente ou usam fixture.
- **LIMITE sem cura:** provider AUSENTE tem três rótulos: o aviso de sessão diz `none` (modo offline, aponta o
  /meta:setup-integration), o veto diz «não está resolvido» e o `tm.sh` sai com rc 2. Nenhum dá conselho de
  credencial falso; a unificação do rótulo não é deste card.

- **LIMITE sem cura (3ª passada, L1):** o `has_key` do `env-check.sh` testa só `-n`, então uma credencial só de
  espaços (`JIRA_HOST="   "`) sai ✅ no `--env-only` e o `--test` chega a chamar a rede com o host em branco. O
  `--check` comum já fazia isso antes deste PR. Cura barata para um card próprio: recusar valor sem caractere
  visível e acrescentar o caso em (s4).
- **LIMITE sem cura (3ª passada, L2):** com provider que tem executável (linear, kg, clickup) faltando no ambiente, o
  `--env-only` imprime «ℹ️ a falta no ambiente não o cega (use o --check comum)» e sai com rc 6. Nenhum dos três
  emissores manda esses providers ao modo (medido nos 8 valores); só aparece para quem chama o modo à mão.
