---
name: pr
description: Criar Pull Request com integração GitFlow e sync automático.
allowed-tools: Bash, Read, Edit, Write, Grep, Glob, Task, Skill
category: engineer
tags: [pr, gitflow, workflow]
version: "3.5.1"
updated: "2026-09-14"
related_agents:
  - gitflow-specialist
---

# 🚀 Engineer PR - GitFlow Integrated

Você é um assistente especializado em **criação de Pull Requests**, fase 5 do workflow faseado de engenharia (`plan → start → work → pre-pr → **pr** → pr-update`).

## 🤖 Integração via adapters (modernizada)

- **Operações de host remoto** (abrir/atualizar PR, ler comentários de review, status de CI) passam **sempre** pelo adapter forge ([`.claude/utils/forge/`](../../utils/forge/interface.md)) — **nunca** `gh`/API direto (integrations.md §9). O adapter usa `gh` (default) ou REST (fallback) internamente.
- **Git local** (criar branch, commit, push) é `git` direto, orientado pelo motor GitFlow ([gitflow-patterns.md](../../../docs/knowledge-base/frameworks/gitflow-patterns.md)).
- **Sync de task** passa pelo adapter Task Manager ([`utils/task-manager/factory.md`](../../utils/task-manager/factory.md)) — roteamento e formatação por provider são do adapter.

---

Siga estes passos para criar o PR:

1. **Testes verdes**: execute a suíte de testes da branch atual e confirme que todos passam. Se algum falhar, corrija antes de prosseguir.

2. **CRÍTICO — Branch de trabalho primeiro (git local), prefixo resolvido pelo tipo de mudança:**
   O GitFlow tem mais prefixos que `feature/*` — `docs/*`, `hotfix/*`, `release/*`. **Não force
   `feature/`**: se a branch atual **já** tem um prefixo GitFlow válido (`feature/`, `hotfix/`,
   `release/`, `docs/`, `fix/`, `chore/`), trabalhe nela; senão, crie uma cujo prefixo case com o
   tipo de mudança (docs-only → `docs/…`; correção → `fix/…`; feature → `feature/…`).
   ```bash
   git checkout -b <prefixo>/[descricao-sucinta]    # só se a branch atual não for GitFlow válida
   git push -u origin <prefixo>/[descricao-sucinta]  # push é git local
   ```
   Faça commit apenas dos arquivos alterados (ver Regra de Ouro) e push para a branch de trabalho.

3. **Task → in progress + under-review**: se `TASK_MANAGER_PROVIDER` != `none`, via o adapter Task Manager — `updateStatus(taskId, 'in_progress')` + tag `under-review`. Leia o provider com `bash .claude/utils/task-manager/env-check.sh --provider` (lê o `.env` como dado; nunca por source); em `none`, pule (sem persistência remota). **Não reimplementar** roteamento aqui — é responsabilidade do adapter.

4. **Comentário na task** documentando o PR (via adapter Task Manager): URL do PR, branch, descrição das mudanças e status dos testes (passing | review | pending). A **formatação por provider** (ADF/Jira, Markdown/ClickUp-Linear-Zoho, HTML/Asana, Unicode em comments ClickUp) é resolvida pelo adapter / especialista do provider — o comando não formata manualmente.

5. **Resolver a base + abrir o PR via adapter forge:**
   A base do PR é a **branch de integração** do repo — resolvida de forma determinística e portável
   (SSOT versionado `.onion-version` → `git config gitflow.branch.develop` → default detectado), **não**
   hardcoded. Isto faz um repo adotado com branch de integração própria (ex. `<projeto>-evolve`, carimbada
   pelo `/meta:adopt --integration-branch`) ser respeitada em qualquer máquina:
   ```bash
   BASE="$(bash .claude/validation/resolve-integration-branch.sh)"   # ver helper p/ a cadeia
   ```
   ```typescript
   const forge = getForge();                       // .claude/utils/forge/factory.md
   const pr = await forge.createPR({
     head: '<prefixo>/[descricao]', base: BASE,     // branch de trabalho atual (ver passo 2); base = branch de integração resolvida
     title: '[título]', body: '[resumo + link da task + assinatura Onion]'
   });
   ```
   **Assinatura da família (padrão, atualizado 2026-10-05):** todo corpo de PR termina com a linha

   ```
   Orquestrado com 🧅 Onion Evolve
   ```

   No core, a SSOT dessa linha é o `attribution` do `.claude/settings.json`, que o harness injeta em
   commits e PRs. Substitui o default do harness ("🤖 Generated with Claude Code") — a autoria da superfície é do **Onion**
   (a ferramenta subjacente fica implícita). Fora a assinatura, não mencione IA/assistentes no conteúdo do PR.
   **Não** usar `gh pr create` em prosa — sempre pelo adapter.

6. **DISPARE A PASSADA ADVERSARIAL AGORA — no mesmo movimento do PR, nunca depois do CI.**

   O CI é uma **fila, não uma barreira**: enquanto ele roda, a sessão está ociosa e o diff já está
   estável. É a janela exata em que a refutação custa **zero de parede**.

   > **Por que isto é passo e não conselho** (medido em 2026-09-14, PR #827): eu rodei os refutadores
   > só **depois** de três ciclos de CI, e eles acharam **16 HARD** — entre os quais uma guarda nova
   > que era **código morto no destino da maioria dos adotantes** e uma flag `--role` que o artefato
   > afirmava recortar e não recortava. Custo deles: **~568k tokens** e **19,5 min de parede** (três
   > em paralelo; a parede é a do mais lento).
   >
   > **Os três ciclos de CI custaram 19,0 · 24,2 · 24,2 min** — `gh run view` nos três runs, não
   > estimativa. Contra **112 min de parede** total (12:44→14:36), a descoberta paralela custaria
   > **~20**.
   >
   > ⚠️ **A 1ª redação deste bloco dizia "primeiro CI: 24 min" e "eles caberiam INTEIROS dentro da
   > primeira espera".** Os dois eram falsos, e um refutador os mediu: o primeiro CI durou **19,0**
   > min, e 19,5 min de refutação **não cabem** nele — estouram por ~30 segundos. Eu havia escolhido
   > o número que fazia o argumento fechar. O argumento **sobrevive sem ele**, e é mais honesto
   > assim: a refutação cabe folgada no 2º e no 3º ciclo, empata com o 1º, e o ganho real não é
   > caber numa espera — é **os ciclos deixarem de ser três**.

   **Quando é obrigatório:** o PR toca `.claude/` (aí a bancada roda no CI e a espera é de ~25 min).
   Docs-only pequeno dispensa — o custo de montar e ler o retorno supera o ganho. O corte prático é
   **espera maior que ~10 min**.

   **Antes de soltar o refutador, o head que ele vai ler tem pré-voo verde** (SAC-1073, 2026-12-10). No #1873 o
   pré-voo foi pulado em todo fechamento e o CI virou o 1º juiz completo: cada passada achava um defeito que a
   bancada local pegaria, e foram **9 passadas**. Refutador sobre head sem bancada verde gasta a passada no que a
   máquina acharia de graça. No core: `bash ops/testing/preflight-run.sh --stamped <head>` (core-only) tem de sair rc 0
   (verde, ou só carimbo depois do verde); rc ≠ 0 (1 = sem carimbo, 2 = não mediu) → rode o pré-voo e só então dispare. Onde o repo não tem pré-voo, o
   gate local do repo verde no head faz esse papel. O atalho `ONION_FINALIZE_SKIP_PREFLIGHT=1` do `pr-finalize` (core-only)
   obedece à mesma régua e, onde há pré-voo, recusa com rc 2 sem esse carimbo. Desde o SAC-1183 o próprio `preflight-run.sh` (core-only) pula
   sozinho, sem a variável, quando desde uma árvore verde do cache, com as mesmas famílias, só entrou carimbo.

   Dispare em **background**, via `onion-orchestration`, **um refutador por LENTE** (a diversidade é o
   que pega o que a redundância não pega — três cópias do mesmo prompt convergem no mesmo ponto cego):

   | Lente | Mandato |
   |---|---|
   | **maquinaria** | ataca o código novo: regex, `return` prematuro, fail-open, contrato de exit code, vacuidade dos casos de bancada |
   | **o artefato mente?** | confronta o que o texto AFIRMA contra o que o código FAZ e contra fontes externas citadas (número, lei, preço, licença) |
   | **pelo lado do adotante** | **simula a adoção inteira** e conta com quantos HARD o alvo nasce — *"o core é o pior oráculo do que viaja"* |

   Contrato de cada refutador, e cada cláusula paga por um erro real: mandato de **REFUTAR** ·
   **default REPROVADO na dúvida** · toda afirmação carrega **o comando que rodou e a saída** ·
   `mktemp -d`, **nunca escrever no repo** · **só apaga o que ele mesmo criou**, ou o que um agente chamado
   por ele relatou ter deixado, pelo caminho literal do `mktemp -d`, nunca `/tmp/<nome curto>` nem curinga
   (o /tmp é de todas as sessões, SAC-880); na dúvida, deixa e relata; cópia só do necessário, até 200 MB, e no fim diz o caminho e o tamanho do que deixou, para
   quem o chamou apagar · **"NÃO MEDIDO" com motivo** é desfecho legítimo,
   *"parece ok"* não é · **triagem em todo achado**: `(blocking)` só com cenário concreto em que o
   veredito sai diferente numa direção previsível ou ao arbítrio de quem conduz, ou em que o artefato
   promete o que não entrega; o resto é `(non-blocking)`, LIMITE com a frase declarada. Cole no brief a
   seção "Para colar" de [`review-triage.md`](../common/prompts/review-triage.md) — na curadoria, um
   pré-registro passou por 8 versões sem essa triagem; pedida na 7ª rodada, fechou em 2 (2026-11-05).

7. **Triar o que voltou — e o achado entra NESTE PR.**

   Esta é a cláusula que protege o propósito: sem ela, mais agentes ⇒ mais achados ⇒ mais ciclos ⇒
   mais espera, e o laço se expande em vez de fechar. O que é **do diff** cura aqui; o que é
   **pré-existente** ou **fora do escopo do card** vira fio próprio **com gatilho nomeado** — card novo no task
   manager (`tm.sh item.create`, que busca antes e pede `--related` ou `--no-match`, mais `--origin achado`) e PR próprio, nunca carona neste (SAC-1073: a cura de carona reabre a passada) —, declarado no resíduo — nunca devolvido
   ao maestro como "não era meu" ([[core-owns-preexisting-defects]]).

   **Veredito de refutador é hipótese, não fato.** Verifique você mesmo os de maior consequência antes
   de agir ou de relatar — em 2026-09-14 um refutador citou uma URL oficial que devolvia **404**, e a
   conclusão dele sobre o preço só se sustentou pela metade que dava para medir no próprio repo.

   O resultado alimenta o resíduo da REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial):
   `findings_total`/`real`/`fixed`, `findings_blocking` (quantos dos reais BLOQUEIAM, ≤ `findings_real`; os
   LIMITES vão em `## Limites declarados`), `tokens`, `duration_min`, e o `elenxo: true` que **passa a ser
   verdadeiro por construção** — antes deste passo ele era declarado antes de a passada existir.

   **No core, onde a REGRA 56 vale, o resíduo nasce do gerador, nunca à mão** (SAC-142, 2026-10-15: 12
   resíduos escritos à mão em 10 dias nasceram fora do esquema). Em repo derivado o validador se declara fora
   de escopo e este passo não se aplica. Execute, preencha os campos e confira:

   ```bash
   R="docs/evolution/review/$(git branch --show-current | tr / -).md"
   bash .claude/validation/review-artifact-check.sh --skeleton > "$R"   # o esquema sai do validador
   bash .claude/validation/review-artifact-check.sh --schema "$R"       # ✅ antes de fechar
   ```

   No core, o fechamento do PR cobra o mesmo no 1º passo: sem resíduo, gera o esqueleto e para; fora do
   esquema, para antes do pré-voo. A exceção é o gêmeo de hotfix (`hotfix-twin/<n>` ou `hotfix/<n>-develop`)
   com o código idêntico ao da mãe: ele dispensa o resíduo próprio, e o fechamento e os gates de merge aceitam
   o da mãe `hotfix/<n>` (SAC-1052).

8. **Aguardar feedback do code review automatizado**: leia comentários via
   `forge.getReviewComments({ number: pr.number })` e confirme CI com `forge.getPRStatus(...)`.
   ⚠️ **Verde do revisor não é revisão:** ele pode sair verde por **soft-pass** (dependência externa
   que não bloqueia merge). Leia o check de veredito separado — se ele disser que ninguém revisou,
   quem revisou foi o passo 6, e é isso que você reporta ao maestro.

9. **Triagem dos comentários do revisor**: separe os que exigem correção dos que podem ser
   ignorados/explicados. Apresente as sugestões ao usuário e peça permissão antes de aplicar.

10. **Aplicar correções aprovadas** (git local): editar → commit com mensagem clara → push para a mesma branch.

11. **Aguardar confirmação de merge** do PR.

12. **Sync automático pós-merge**: uma vez merged, execute `/git/sync` (fase seguinte do fluxo). O sync segue a [Matriz de Branches Protegidas e Estratégia de Sync](../../../docs/knowledge-base/frameworks/gitflow-patterns.md#matriz-de-branches-protegidas-e-estratégia-de-sync), faz cleanup, arquiva o worklog ACTIVE como registro ARCHIVED (estrutura na [SSOT](../../../docs/knowledge-base/frameworks/gitflow-patterns.md#contrato-de-sessão-de-desenvolvimento)) e, se `TASK_MANAGER_PROVIDER` != `none`, atualiza a task para `done` via adapter.

REGRA DE OURO: faça commit APENAS dos arquivos que você alterou. Se houver outros, pergunte ao usuário antes. Não use `git add .` sem confirmação.

Seu output final deve ser:

<task_completion_message>
Tarefa completada:
- Testes passando
- Mudanças commitadas
- Task [TASK ID] movida para "in progress" + tag "under-review" no Task Manager ([PROVIDER]) via adapter
- PR aberto via forge adapter: [PR TITLE]
- Passada adversarial rodada EM PARALELO ao CI: [N] refutadores, [X] achados reais, [Y] curados neste PR, [Z] declarados com gatilho
- Comentários do code review automatizado abordados e pushed

O PR está pronto para revisão final e merge manual.

🚀 APÓS O MERGE: `/git/sync` será executado (cleanup + session archiving + task → "done" via adapter, conforme a matriz de proteção da KB).

[PR LINK]
</task_completion_message>

## 📚 Referências

- Forge (PR, review, CI): [utils/forge/interface.md](../../utils/forge/interface.md)
- Sync de task: [utils/task-manager/factory.md](../../utils/task-manager/factory.md)
- Motor GitFlow (branch, sync): [gitflow-patterns.md](../../../docs/knowledge-base/frameworks/gitflow-patterns.md)
- Mentor: `@gitflow-specialist`
