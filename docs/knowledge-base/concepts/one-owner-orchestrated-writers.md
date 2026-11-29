# Um dono por repo, com escritores orquestrados — a superação do I3

> **Versão**: 1.0.0 | **Última atualização**: 2026-11-29 | **Categoria**: Conceitos
> O I3 era «um escritor por repo»: nenhuma sessão escrevia no repo de outra. Desde 2026-11-29 ele é
> «um dono por repo, com escritores orquestrados». Várias sessões podem escrever no mesmo repo quando a
> sessão dona comanda, cada escritor trabalha na própria branch e worktree, o dono serializa o merge e
> fica rastro. Escrever sem o dono saber continua proibido: isso é conflito, não orquestração.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.0.0 |
| **Data de Criação** | 2026-11-29 |
| **Última Atualização** | 2026-11-29 |
| **Categoria** | Conceitos |
| **Origem** | Decisão do maestro de 2026-11-29, card SAC-575 |
| **Grafo** | `docs/onion/graph/colaboracao-onion-2026-07.kg.yaml` (decisão `D_I3_ONE_OWNER_ORCHESTRATED_WRITERS_1129`, ligada ao invariante `IN_I3`) |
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

| Guarda | O que barra hoje | Como passa a aceitar (PR seguinte) |
|---|---|---|
| Ramo `alheio` do `.claude/hooks/pretooluse-moat-gate.sh` (core) | `git push` que muda o ramo de produção, força ou apaga num clone de membro registrado. Branch de tópico e commit local **já passam** | Nada a mudar para a branch própria. O push na main segue vetado |
| `.claude/hooks/pretooluse-adopter-guard.sh` com `lib/adopter-judge.py` (adotante) | Todo git que escreve e toda escrita de shell, Write e Edit num repo registrado que não é o do projeto | Aceitar o escritor que tem **concessão viva** do dono para aquele repo e branch |
| `.claude/adopter-guard.tsv` (adotante) | Linhas `allow` isentam um caminho **para sempre**, e só o maestro as escreve | A concessão do dono substitui o `allow` permanente para o caso orquestrado |

A **concessão** proposta é uma linha versionada no repo do dono, escrita pela sessão dona (o commit dela
é o rastro da condição 5), com o dono, o escritor, o repo, o prefixo de branch e o prazo. A guarda do
escritor lê a concessão do repo alvo e deixa passar só a escrita na branch e na worktree concedidas,
dentro do prazo. Sem concessão, ou com concessão vencida, barra como hoje.

Entrega em dois PRs: este, com o selo e a doutrina, e o seguinte, com as guardas, a concessão e a
bancada (com concessão passa, sem ela barra, vencida barra).

## 7. Teto declarado

- Até o PR das guardas, a regra nova está escrita mas as guardas do adotante seguem barrando a escrita
  alheia. Quem quiser escrever orquestrado antes disso usa o caminho de hoje: o dono abre a branch, ou o
  maestro declara um `allow`.
- No core, o ramo `alheio` do MOAT deixa passar a branch de tópico de **qualquer** escritor, chamado ou não: ele
  não confere concessão nem worktree própria, então as condições 2 a 5 não são cobradas ali. A cobrança é a
  concessão do PR seguinte, e até lá é julgamento da sessão.
- A concessão é conformidade, não fronteira de segurança: no mesmo usuário Unix um agente pode forjar o
  arquivo. O que se impede é a escrita por engano e sem rastro.
