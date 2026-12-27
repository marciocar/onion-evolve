# Autonomia de merge das sessões — o que cada sessão faz sozinha e o que sobra ao maestro

> **Versão**: 1.1.0 | **Última atualização**: 2026-12-27 | **Categoria**: Operação do core (core-only)
> Cada sessão do ecossistema abre o próprio PR, julga se está ok, mergeia e testa o que subiu. O PR que
> muda guarda, inclusive o que muda a própria catraca, também é dela, quando um refutador isolado aprova e
> o CI está verde. O merge deixa um registro no PR para o maestro revisar depois. A palavra dele continua
> aceita, mas deixa de ser exigida. O que sobra ao maestro é dispensar CI, o repo de outro dono, deploy,
> segredo, publicação e relógio. A proteção contra dano não muda.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.1.0 |
| **Data de Criação** | 2026-11-29 |
| **Última Atualização** | 2026-12-27 |
| **Categoria** | Operação do core (core-only: não viaja aos adotantes) |
| **Origem** | Decisão do maestro de 2026-11-29 («Livres, com refutador isolado»), card SAC-574 |
| **Grafo** | `docs/onion/graph/coordenacao-selos-arquivo-2026-11.kg.yaml` (decisão `D_SESSION_AUTONOMY_GUARD_MERGE_1129`, ligada a `D_SESSIONS_MERGE_OWN_PRS_INCL_GUARD_1118`) |
| **Mecanismo** | `ops/pr-merge-verified.sh` (core-only): `_guard_pr_gate`, `_ratchet_self_is_main`, `_autonomous_guard_record` |
| **Padrões-irmãos** | [nascimento de peça](../knowledge-base/concepts/piece-birth.md) · [doutrina da batuta](../../.claude/commands/common/prompts/baton-doctrine.md) · [doutrina das guardas](../../.claude/commands/common/prompts/guard-doctrine.md) |

---

## 1. A decisão

Fala do maestro, verbatim: «quero que cada uma tenha a independencia de fazer seus próprios PR, Merge,
Rodar Comandos e Shell e tudo mais, elas devem fazer este julgamento, se fez, era para fazer, está ok,
testou, validou ... se está ok merge e teste se funcionou o que subiu, simples. ... ai sim o que sobrar é
meu.»

Na pergunta seguinte, sobre os PRs que mudam guarda (o hook de merge, o registro de membros, as
bancadas), ele escolheu **«Livres, com refutador isolado»** e descartou «Seguem com a sua palavra».

A decisão é sobre **autorizar**. Ela não tira a proteção de segredo, o I3 (um escritor por repo) nem o
veto de force-push.

## 2. Onde a palavra era exigida (medido em origin/main antes da mudança; citado por função, porque as linhas mudam)

| Grupo | Ponto | O que fazia | Depois desta decisão |
|---|---|---|---|
| Catraca de PR de guarda | `ops/pr-merge-verified.sh`, `_guard_pr_gate` (l.788 em origin/main antes da mudança) | PR que toca a catraca (members.yaml, o próprio script, `moat-targets.tsv`, o hook do MOAT, o juiz, o tokenizador, o settings) recusava «segue do maestro mesmo com resíduo isolado» | **Passa pela sessão** com as exigências da seção 3 |
| Catraca de PR de guarda | `_guard_pr_gate` (o resíduo isolado) | PR de guarda fora da catraca já passava com resíduo isolado (desde 2026-11-18) | Igual, e agora deixa registro |
| Catraca de PR de guarda | `_guard_pr_gate` (a palavra com número) | A palavra com número («pode rodar 1763») não basta em PR que muda a catraca | Igual (a palavra com número amarra um head que o maestro não viu). A sessão não precisa dela: o refutador basta |
| Catraca de PR de guarda | `.claude/hooks/userprompt-one-touch-approval.sh` + `--one-touch` | A palavra destravava o PR de guarda | Igual. É aceita e deixa de ser exigida |
| Merge em repo alheio | `_own_repo_gate`, regra 1 da catraca do repo próprio | Repo de outro dono (cliente, empresa) é recusado sempre | **Fica.** O dono vem da constante do script, não do registro |
| Merge em repo alheio | `_own_repo_gate`, regras 2 e 3 | Sem `owner_session`, ou repo que não é o da sessão, recusa | Fica. A sessão do core segue com `--foreign-repo` (`ops/moat-targets.tsv:197`) |
| Merge em repo alheio | `ops/moat-targets.tsv:187` + `pretooluse-moat-gate.sh:222` | `--repo` alheio sem `--foreign-repo` é ato do maestro | Fica |
| Dispensar CI | o bloco que recusa `--dispensa`/`--ci-inoperante` na sessão do core, `ops/moat-targets.tsv:187` | `--dispensa`, `--ci-inoperante` e `--maestro` são do maestro | **Fica.** Dispensar CI não é julgamento da sessão |
| Ato de produção | `pretooluse-moat-gate.sh:207-235`, `ops/moat-targets.tsv` (linhas `deploy`, `ato`, `relogio`) | Deploy, publicação, push de porta e relógio vetados à sessão, salvo as formas `delega` | Fica |
| Proteção contra dano | `pretooluse-merge-gate.sh:121` e `:164`, `pretooluse-protect-main.sh`, `pretooluse-env-guard.sh`, o ramo `alheio` do MOAT e `pretooluse-adopter-guard.sh` | `gh pr merge` cru, push na main, force-push, leitura de `.env` e escrita em repo alheio (I3) | **Fica.** Não é «pedir a palavra», é rota e proteção |

## 3. O desenho

Na sessão do core, o PR de guarda (a lista derivada do `moat-targets.tsv` mais os fixos) passa pela
sessão quando:

1. o resíduo da REGRA 56, `docs/evolution/review/<branch>.md` lido no head, declara `elenxo: true`,
   `elenxo_isolado: true`, um verdict aceito e o `reviewed_diff_sha256` carimbado;
2. o CI está verde no head (o gate de sempre, adiante no script).

Se o PR toca a **própria catraca**, valem duas exigências a mais:

3. quem julga é o `ops/pr-merge-verified.sh` de origin/main, byte a byte. A cópia da árvore, que o
   próprio PR pode ter mudado, não julga a si mesma;
4. o refutador isolado **aprovou ou curou**: verdict `APPROVED`, `FIXED` ou `REJECTED_AND_FIXED`. Um
   `NO_FINDINGS` sozinho não basta.

Todo merge de guarda por esse caminho deixa o **registro auditável** no PR **antes** do merge:

- um comentário com a marca `<!-- onion-autonomous-guard-merge -->`, com o PR, o head julgado, o
  resíduo, o veredito, o sha do diff revisado, a guarda e a catraca tocadas e a decisão;
- o rótulo `maestro-review` (o script o cria se faltar).

O comentário é precondição. Se o post falha, o merge não acontece. O rótulo é melhor esforço: o
comentário já é o registro.

**Onde o maestro revisa:** `gh pr list --repo <dono>/onion-evolve --state merged --label maestro-review`.
Tirar o rótulo marca o PR como revisado.

O merge pela palavra (`--one-touch`) não deixa esse registro, porque o maestro já viu o pedido.

### 3.1 A exceção confirmada pelo maestro

O maestro, verbatim: «confirmo a exceção, siga em frente». Segue pedindo a palavra dele, **mesmo com o
refutador isolado aprovando**, o PR que pode **afrouxar**:

- o I3, que passou a «um dono por repo, com escritores orquestrados» (`D_I3_ONE_OWNER_ORCHESTRATED_WRITERS_1129`):
  o veto de repo alheio do adotante (`pretooluse-adopter-guard.sh`, `lib/adopter-judge.py`, `lib/adopter-scope.sh`) e o
  juiz do MOAT, que tem o ramo alheio (`lib/moat-judge.py`);
- as guardas de segredo e de `.env` (`pretooluse-env-guard.sh`, `pretooluse-deny-mirror.sh`);
- o que desliga ou encolhe esses vetos sem tocá-los: o `settings.json` que registra os hooks, o tokenizador que eles
  carregam (`lib/invocation-lines.sh`), a lista local do adotante (`.claude/adopter-guard.tsv`) e, no `members.yaml`, as
  linhas `local_path` e `merge_optin` (patch ilegível ou omitido também pede);
- a dispensa de CI: o `ops/pr-merge-verified.sh` **inteiro**, porque ela mora nele e a busca por palavra não pegava
  mudança de lógica sem a palavra;
- o que veta à sessão o `--maestro`, a `--dispensa` e o `--ci-inoperante`: o hook do MOAT
  (`pretooluse-moat-gate.sh`) e a tabela de alvos (`ops/moat-targets.tsv`);
- a maquinaria da aprovação e da batuta: a pasta `.claude/utils/approval/` inteira, o hook da palavra
  (`userprompt-one-touch-approval.sh`), a guarda da concessão (`pretooluse-baton-grant-guard.sh`), o
  `.claude/utils/orchestration/golden-baton.sh` e a lib que o arma (`lib/golden-baton-arm.sh`).

Com isso, da catraca só o `members.yaml` (fora das linhas que ampliam) passa pela sessão com o refutador.

Pelo arquivo não se distingue afrouxar de apertar, então a lista é conservadora: tocou, pede a palavra
(`_word_only_hits` no merge verificado). Patch ilegível com o script no PR também pede (fail-closed).

### 3.1b O opt-in de repo de organização

Insumo do hub, dentro da decisão de cada sessão fazer o próprio merge. O repo de **outro dono** (uma
organização) entra quando o membro declara `merge_optin: <branch de integração>@<dono>/<repo>` no `members.yaml`: o repo vai no próprio valor, e trocar o `remote:` do membro não leva o opt-in para outro repo. O registro
é PR de guarda e pede o refutador isolado. A branch não pode ser `main`, `master`, `production` nem `prod`. A
partir daí:

- o registro do opt-in é lido na **ponta da main medida no remoto**, nunca na ref local, que a sessão reescreve;
- conceder o opt-in é exceção da palavra: a sessão não se concede (a linha `merge_optin` no registro pede o maestro);
- a branch do opt-in nunca é a **branch padrão** do repo (a produção, com o nome que tiver), nem main, master,
  production ou prod, sem diferenciar maiúsculas;
- o merge pela sessão vale **só** na base declarada; produção e hotfix ficam com o dono;
- exige o **CI verde do próprio repo**: nem o modo «repo sem CI», nem `--ci-inoperante`, nem `--dispensa`. CI
  fora do ar com o resíduo local como evidência é dispensa de CI, e ela é do maestro pela exceção;
- cada merge deixa o registro no PR (marca `onion-org-optin-merge`) antes de acontecer.

Sem o opt-in, a regra 1 da catraca segue recusando o repo de outro dono.

### 3.2 Sessões abrem sessões

O maestro, verbatim: «reforço: incluindo elas podem criar e clonar novas sessões permanentes ou temporárias
conforme a necessidade, cada uma é Persona é RESPONSÁVEL por cada Sessão.»

- **Abrir:** qualquer sessão abre outra pelo abridor do core, `bash <core>/ops/session-open.sh <nome> --new`,
  por caminho absoluto (o veto de repo alheio deixa passar o script em arquivo). Clonar é a mesma coisa num
  clone ou numa worktree própria (`claude --worktree`), nunca no checkout de outra sessão.
- **Responder:** a sessão que abre é a **dona** e declara a filha em
  `~/.local/state/onion/baton/children.tsv`, uma linha por filha:
  `<filha><TAB><dona><TAB>permanent|temporary<TAB><até AAAA-MM-DD ou -><TAB><ref>`. O pulso da batuta
  (`baton-pulse.sh`) mostra a filha viva com a dona (`SESSION_CHILD`) e avisa a temporária viva com o prazo
  vencido (`SESSION_TEMP_EXPIRED`), com a cura para a dona: `claude stop <id>` e a linha sai do arquivo.
- **O teto:** segue o vigente, 10 sessões interativas e 5 agentes (`D_SESSION_CAP_10_PLUS_5_AGENTS_1119`), e a
  filha conta nele. Quando o teto bate, decide o **core**, que segura a batuta do ecossistema: a dona pede, e o
  core estaciona uma ociosa (`parked.tsv`) ou nega. O pulso só avisa (`SESSION_CAP`).
- **A higiene** de sempre vale para a filha: tmux nomeado, worktree própria, nunca duas no mesmo checkout.

## 4. Mapa por sessão

Estado em 2026-11-29, lido no `members.yaml` de origin/main e no `CLAUDE.md` de cada repo (só leitura).
O merge de todas passa pelo script do core por caminho absoluto: o `pretooluse-merge-gate.sh`
vendorizado veta o `gh pr merge` cru no adotante carimbado.

| Sessão | O que faz sozinha hoje | Pode abrir sessões | O que sobra ao maestro | O que ela precisa mudar do lado dela |
|---|---|---|---|---|
| **core** | PR e merge do core, inclusive guarda e catraca (com esta mudança). Merge de repo da família pelo `--foreign-repo`. Deploy só nas formas `delega` | Sim, pelo abridor do core, declarando a filha no `children.tsv` e contando no teto | `--dispensa`, `--ci-inoperante`, `--maestro`; deploy, publicação de porta e relógio fora das formas `delega` | Nada além deste PR |
| **vps-ops** | Merge do próprio repo e dos repos de serviço da mesma `owner_session` (D_SERVICE_REPOS_OWNER_VPS_OPS_1120) | Sim, pelo abridor do core, declarando a filha no `children.tsv` e contando no teto | Deploy, produção, firewall, segredo, publicação | **CLAUDE.md, regra 8:** hoje diz que o PR que toca o limite da sessão (`CLAUDE.md`, `.claude/hooks/`, `.claude/settings*.json`, `.claude/adopter-guard.tsv`, `.claude/rules/`) e o PR de update do Onion seguem do maestro. Pela decisão, passam a ser dela com refutador isolado e CI verde. A regra também diz que o merge em repo de serviço segue do maestro, o que o script já não exige |
| **messaging** | Merge do próprio repo (`owner_session: onion-messaging`) | Sim, pelo abridor do core, declarando a filha no `children.tsv` e contando no teto | Deploy, segredo, publicação | Nenhuma trava contrária no `CLAUDE.md`. Recomendado: escrever a regra do PR de guarda (refutador isolado + registro), porque o script do core só a impõe na sessão do core |
| **kg-ssot** | Merge do próprio repo (`owner_session: onion-kg-ssot`), já documentado no `CLAUDE.md` | Sim, pelo abridor do core, declarando a filha no `children.tsv` e contando no teto | A release (tag `kg-ssot-vX.Y.Z`) é publicação e segue com o veto local dela | Recomendado: a mesma regra do PR de guarda no `CLAUDE.md` |
| **curadoria** | Merge do próprio repo (`owner_session: onion-curation`), já documentado no `CLAUDE.md` | Sim, pelo abridor do core, declarando a filha no `children.tsv` e contando no teto | Deploy, segredo, publicação | Recomendado: a mesma regra do PR de guarda no `CLAUDE.md` |
| **ticket-ai** | Merge do próprio repo (`owner_session: ticket-ai`) | Sim, pelo abridor do core, declarando a filha no `children.tsv` e contando no teto | Deploy e produção, salvo o que o maestro autorizou à parte e nomeado | Recomendado: a mesma regra do PR de guarda no `CLAUDE.md` |
| **slm** | Merge do próprio repo (`owner_session: onion-slm`) | Sim, pelo abridor do core, declarando a filha no `children.tsv` e contando no teto | Deploy, segredo, publicação | Recomendado: a mesma regra do PR de guarda no `CLAUDE.md` |
| **brain-granaai** | Hoje nada pelo script do core: o repo é de outro dono (empresa), e a regra 1 da catraca o recusa. Com este PR, entra pelo **opt-in de organização**: `merge_optin: <branch>@<dono>/<repo>` no `members.yaml`, e o merge vale só nessa base, com CI verde do próprio repo e registro no PR | Roda em outra conta do Claude: o abridor e o pulso desta conta não a enxergam (card de config-dirs pendente) | Merge na produção e no hotfix; CI fora do ar (é dispensa) | Pedir ao core o PR de registro (é guarda: refutador isolado) com `owner_session` e `merge_optin: develop@<dono>/<repo>`; selar o opt-in no grafo do hub |

## 5. Teto declarado

- `elenxo_isolado: true` é **auto-atestado** no resíduo. O script exige a declaração, não a prova de que
  o refutador foi isolado. A defesa é o registro: o maestro vê o resíduo e o veredito depois.
- É camada de conformidade, não fronteira de segurança. No mesmo usuário Unix um agente pode forjar o
  resíduo. O que se impede é o merge por engano, sem refutador e sem rastro.
- O registro mora no forge (comentário e rótulo). Se o repo for apagado, ele vai junto.
- Nas outras sessões, o script do core não exige o resíduo no PR de guarda delas: a lista de guarda é do
  core. A regra do lado delas é a linha «o que ela precisa mudar» do mapa. Enquanto o registro auditável
  padrão não chega a elas, cada uma registra o merge de guarda num comentário no PR: «revisão do maestro
  pendente».
- O `children.tsv` é declarado pela dona: o pulso não descobre filha que ninguém declarou.
