# Freio de entrada do backlog — medir o saldo e segurar o que entra

> **Versão**: 1.2.0 | **Última atualização**: 2026-12-26 | **Categoria**: Conceitos
> Um backlog que recebe mais cards do que fecha cresce sem fim, e nenhuma triagem dá conta. A cura é de
> fluxo: medir **entrada contra saída**, contar os abertos **de verdade** e frear a entrada de baixo valor
> enquanto o saldo for positivo.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.2.0 |
| **Data de Criação** | 2026-12-17 |
| **Categoria** | Conceitos |
| **Origem** | Pedido do maestro em 2026-12-17 (SAC-1295), citado abaixo; alcance largo decidido em 2026-12-26 (SAC-1655) |
| **Grafo** | `docs/onion/graph/rito-task-manager-2026-09.kg.yaml` (decisão `D_BACKLOG_INFLOW_BRAKE_1217`) |
| **Mecanismo** | `.claude/utils/task-manager/backlog-balance.py` (o saldo) · `create-search-gate.py` (origem e freio) · `adapters/linear.py` (guarda do arquivamento) · `baton-pulse.sh` (a linha no pulso) |
| **Triagem** | o script de triagem e o relatório de 17/12 ficam só no repo do core (não viajam) |

---

## Por que existe

O maestro, em 17/12: «estamos abrindo mais cards que fechando», e sobre a primeira proposta: «mesmo não criando
como CARD voce está aumentando o número das tarefas sem finalização. Quais são os caminhos e ações efetivas,
pensadas, medidas e não só imaginadas sem critério».

Medido no mesmo dia: 870 cards criados em 30 dias (38% subtarefas), saldo de **+39 na semana** (+118, +74, +43 e
+55 nas quatro anteriores) e **488 abertos reais**, dos quais **259 arquivados ainda abertos**. O contador visível
(229) escondia mais da metade: o teto do plano gratuito do Linear conta só os cards não arquivados, e arquivar
aberto aliviava o teto sem fechar nada.

## O padrão de mercado (consolidado)

- **Lei de Little**: num sistema estável, `WIP = vazão × tempo de ciclo` (L = λW; J. D. C. Little, *Operations
  Research* 9(3), 1961). Ela só vale em estado estável: quando a **chegada passa da saída**, o sistema não está em
  regime e o WIP cresce sem limite ([Capgemini, Little's Law and Kanban](https://capgemini.github.io/agile/Littles-Law-and-KanBan);
  [Businessmap](https://businessmap.io/continuous-flow/littles-law)).
- **Limite de WIP (Kanban)**: o limite existe para manter o sistema em regime; é o mecanismo que impede a chegada de
  passar da saída ([Zoho, métricas Kanban](https://www.zoho.com/sprints/track-kanban-metrics.html);
  [InfoQ, How Kanban works](https://www.infoq.com/articles/how-kanban-works)).
- **Leitura para o Onion**: com 488 abertos e vazão de ~236 fechamentos por semana, um card novo de backlog espera,
  em média, ~2 semanas só pela fila (488 ÷ 236), e a espera cresce a cada semana de saldo positivo. Card de achado ou
  ideia de baixa prioridade aberto nessa fila tende a virar o «aberto parado» que a triagem depois precisa ler.

## O que é nosso (cunhagem declarada)

O mercado limita o WIP **em execução** (colunas do quadro). Aqui o freio fica na **porta de entrada do backlog**,
porque o chamador que abre card é quase sempre agente, e o conselho («não abra card à toa») já falhou. O freio é
condicional ao saldo medido, tem escape declarado e grava no corpo do card o motivo do escape.

## O mecanismo

1. **Contar de verdade** — `backlog-balance.py measure`: abertos reais (visíveis + arquivados ainda abertos) e
   criados/fechados por semana, de **duas fontes** somadas: o provider (`item.list --include-archived`) e o armazém
   local da queda por cota (`quota-fallback.py … local.pending`, só o que ainda não subiu). `open_local` diz quantos dos
   abertos só existem no local, e o texto diz as duas. Lista truncada ou sem arquivados, ou armazém local ilegível, é
   NÃO MEDI. Quem não tem armazém local tem zero cards locais. Até 2026-12-26 só o provider contava: com a cota do Linear
   cheia, o saldo saía +10 quando o real era +256, e os abertos 410 quando eram 710 (SAC-1653).
2. **Ver no pulso** — o `/meta:baton` mostra a linha «Saldo do backlog» (cache de 1 h).
3. **Origem obrigatória** — `tm.sh item.create --origin pedido|achado|ideia|subtarefa`; sem ela, rc 1. A origem vai
   no corpo e permite medir de onde vem a entrada.
4. **Freio** — com saldo de 7 dias positivo, card `[core]` de `achado` ou `ideia`, no Backlog e em prioridade baixa
   (ausente, 0, 3, 4) é recusado, salvo `--replaces <id>` (o card que este fecha ou junta, gravado no corpo) ou
   prioridade 1/2. Pedido do maestro e subtarefa nunca são freados. Prioridade que não se reconhece («Urgente», «P1») sai
   rc 2, sem criar.
   **Segurança é isenta: a lista ajuda, a declaração decide.** Quem abre um card de segurança passa `--security "<razão>"`:
   o card entra, e a razão vai no corpo dele e no registro local. A recusa do freio lembra essa saída.
   **Alcance largo, por chave do repo** (SAC-1655): com `all` em `ops/backlog-brake-owners.txt` (core-only), a mesma regra vale para
   card de qualquer dono e sem prefixo, e card com termo de segurança no título ou no corpo passa sozinho (a saída diz). O arquivo não viaja: sem
   ele, o repo segue com o freio só de `[core]`; apagá-lo é a volta atrás. Ilegível ou com outro valor, o card no alcance
   é recusado (rc 2).
   **Entra um, sai um**: com a chave, o `--replaces` lê o card trocado inteiro antes de criar e recusa o que está
   fechado, em andamento, em prioridade 1 ou 2, é de segurança (termo no título ou no corpo, dele ou das mães) ou tem subtarefa aberta em qualquer nível. Pedido do
   maestro nunca é trocado: vale a origem «pedido» ou qualquer menção ao maestro no título, no corpo ou num comentário, no
   card ou nas mães dele. O que passa por tudo isso ainda exige, sempre, `--replaced-read "<razão>"`: quem troca declara que
   leu o card inteiro e que ele não é de segurança nem pedido. A razão vai no comentário, e a flag não vence as outras
   recusas. Leitura cortada é rc 2. Card de outro dono sai com aviso.
   Depois que o novo nasce, o trocado recebe o comentário do motivo e passa a Canceled. A saída diz como reabrir
   (`tm.sh status.transition <id> Backlog`). Se o fechamento falhar, o card novo fica e o rc é 4: não repita a criação,
   feche o trocado à mão. Duas trocas do mesmo card ao mesmo tempo: a segunda relê o card depois de travar, tenha esperado ou não, e é recusada sem criar
   (vale na mesma máquina).
   **Recusas**: cada uma, do freio ou da troca, vira uma linha (hora, dono, origem, prioridade, título) num arquivo 0600
   fora do repo, por 120 dias (a troca que só não trouxe a declaração não entra), e o pulso diz quantos títulos distintos foram barrados em 7 dias. Linha torta se conta e
   se pula.
5. **Não esconder aberto** — `tm.sh item.archive` recusa card aberto salvo `--allow-open "<motivo>"`.
6. **Ver por dia** — `backlog-balance.py daily [--days 14]`: criados, fechados e saldo dos cards sem mãe em cada dia de
   Brasília, por origem e por prioridade, com o que o freio barrou. Lê as mesmas duas fontes, sempre ao vivo, e diz
   quantos cards vieram de cada uma: de outro clone o armazém local é outro. Ninguém o chama sozinho: a batida da batuta
   ainda não o roda, e quem quer a análise do dia roda o comando.
7. **Triar com leitura** — um classificador determinístico (na fonte do Onion) propõe candidatos; a classe final é de quem leu o card inteiro, e
   um refutador separado confere uma amostra. Fechar é selo do maestro.

## Critério e re-medição

- **Sucesso**: saldo semanal ≤ 0 por 2 semanas seguidas **e** menos de 250 abertos reais até 2026-12-31.
- **Re-medição**: `python3 .claude/utils/task-manager/backlog-balance.py measure` em 2026-12-24 e 2026-12-31, com o
  número no nó `D_BACKLOG_INFLOW_BRAKE_1217`.
- **Refutador**: se o saldo seguir positivo com o freio ligado, a entrada vem de pedido ou subtarefa (a origem diz
  qual), e o freio precisa de outro alvo; se os abertos reais caírem só por fechamento em lote sem o saldo virar, a
  cura é a triagem, não o freio.

## Limites declarados

- O dono vem do título (`[core…]`): o adapter não escreve label.
- A chave vale para a **cópia** do `tm.sh` que roda: sessão de outro repo que grava no mesmo armazém pela cópia dela não
  passa por este freio, até atualizar a cópia e ter a chave.
- O freio só vê o `tm.sh`: card aberto pela interface do Linear não passa por ele (o pulso mostra o saldo mesmo assim).
- Subtarefa (`hierarchy.subtask_create`) não passa pelo portão: a mãe é a relação, e a origem é implícita.
- O saldo conta todos os cards do workspace, de todas as equipes e sessões, e do armazém local só o **desta máquina**
  para este repo: card preso na cota de outra máquina não aparece até subir.
- Card local que sobe ao provider entre as duas leituras, ou cujo envio caiu antes de ser marcado, conta uma vez: o id
  da entrega é o id dele no provider. Card sem registro de entrega não tem esse id: se sobe entre as duas leituras, conta duas vezes até a medida
  seguinte: nos abertos o erro fica para mais; no saldo pode ficar para menos, quando ele nasceu há mais de 7 dias e
  fechou nesta semana.
- Card cujo arquivo sumiu do armazém não é detectado, mesmo com o registro de entrega pendente: o número sai menor.
- Quem trocou de provider segue contando os pendentes antigos do armazém local, que não sobem (o `sync` só vale no
  Linear).
- Card que sobe passa a contar pela data de criação que o provider lhe dá, não pela do nascimento local.
- Um card local ilegível basta para o saldo ser NÃO MEDI, e o freio recusa (rc 2) até o arquivo ser consertado.
- A origem é declaração de quem abre: `pedido` não se confere (nada prova que o maestro pediu), e a prova é a linha
  «Origem» no corpo, auditável. `subtarefa` exige `--parent`.
- Provider sem `completedAt` (o kg local) conta o fechamento pela última atualização do card fechado.
- Sem a chave, o `--replaces <id>` não se confere: o id não é lido nem fechado, e a prova é a linha «Substitui» no corpo.
- Com ela, a troca acredita em quem declara: `--replaced-read` prova que alguém disse ter lido, não que leu. Pedido
  escrito sem a origem e sem a palavra «maestro» (pelo nome da pessoa, por exemplo) só essa leitura pega.
- Qualquer menção ao maestro barra a troca, inclusive «ato do maestro» num achado: preferimos recusar a mais.
- A lista de termos de segurança sempre deixa escapar algum: ela olha título e corpo, não os comentários. Card de
  segurança sem termo é freado até quem abre usar `--security` ou prioridade 1 ou 2, e na troca só a leitura declarada o
  protege. Card que cite um termo por outro motivo («token» de design) passa pelo freio e não pode ser trocado.
- `--security` também não se confere: quem declara responde pela razão, que fica no corpo e no registro local.
- A trava da troca vale nesta máquina: duas máquinas que troquem o mesmo card ao mesmo tempo podem abrir dois.
- O registro de recusas é desta máquina e começa na primeira recusa: dia anterior sai «sem registro», não zero.
- Card com `--parent` ou com `--state` fora de Backlog não passa pelo freio, qualquer que seja a origem.
- O cache de 1 h não distingue o provider: trocar de provider serve o saldo antigo até o cache vencer. Cache gravado
  antes da soma do armazém local (sem `open_local`) não vale: mede de novo.
- A bancada prova a seção do pulso isolada, não que o pulso a chama.
