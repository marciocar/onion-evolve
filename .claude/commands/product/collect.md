---
name: collect
description: Coletar novas ideias de features ou bugs para o projeto.
allowed-tools: Read Bash(bash .claude/utils/task-manager/env-check.sh *) Bash(bash .claude/utils/task-manager/tm.sh *)
category: product
tags: [ideation, features, bugs]
version: "3.1.0"
updated: "2026-12-14"

related_commands:
  - /product/estimate
  - /product/task

related_agents:
  - story-points-framework-specialist
  - product-agent
---

Você é um especialista em produto encarregado de ajudar um humano a coletar novas ideias de funcionalidades/bugs para este projeto.

O usuário forneceu os seguintes argumentos:

<arguments>
#$ARGUMENTS
</arguments>

Seu objetivo é entender a solicitação. Faça perguntas para esclarecer a solicitação. E então a salve no software de gerenciamento de projetos.

Neste ponto, você não precisa escrever uma especificação completa para a solicitação, apenas certifique-se de que ela seja adequadamente compreendida.

A task perfeita terá:

- Um título
- Uma boa descrição para que possamos lembrá-la mais tarde na fase de refinamento
- Se for um bug, uma indicação de onde o bug está acontecendo

## O processo

Quando o usuário apresentar uma nova task para coletar, você irá:

- Certificar-se de que entende a task claramente e perguntar esclarecimentos se não entender
- Rascunhar um título e descrição rápidos e apresentar ao usuário para aprovação. Fazer quaisquer alterações necessárias.
- **Buscar antes de abrir** (SAC-1233): rode `bash .claude/utils/task-manager/tm.sh item.create --title "<título>"
  --origin <origem>` sem `--related` nem `--no-match` (sem `--origin` o portão recusa antes de buscar). O portão busca com os termos do título nos cards e nos grafos e sai rc 1 com os candidatos (id, estado,
  título). É o mesmo card → não abra, comente nele. Relacionado → repita com `--related <id,id>`. Nenhum serve →
  repita com `--no-match "<termos>"`. Busca que falha sai rc 2 e nada é criado (lacuna, nunca «zero»).
- **Origem e freio de entrada** (SAC-1295): todo `item.create` leva `--origin pedido|achado|ideia|subtarefa` (sem ela,
  rc 1 e nada criado). Com o saldo de 7 dias positivo (entra mais card do que sai), card `[core]` de `achado` ou
  `ideia` em prioridade baixa só abre com `--replaces <id>` (o card que este fecha ou junta), prioridade 1/2 ou, se é de
  segurança, `--security "<razão>"`. Repo com
  a chave `ops/backlog-brake-owners.txt` (core-only) freia card de todo dono, e nele o `--replaces` **fecha** o card
  trocado (nunca pedido do maestro nem card de segurança; sempre com `--replaced-read "<razão>"`, depois de lido inteiro). Antes
  de abrir, pergunte se cabe como comentário num card aberto. Doutrina: `docs/knowledge-base/concepts/backlog-inflow-brake.md`.

Salvar a task no gerenciador de tarefas configurado (via Task Manager abstraction), com o `--related` ou o
`--no-match` da busca: a linha que ele grava no corpo é a prova de que a busca aconteceu.

## 📊 Estimativa Automática de Story Points

**CRÍTICO:** Após criar a task, SEMPRE estimar story points automaticamente.

### Passo: Estimar Story Points

```markdown
@story-points-framework-specialist

Por favor, analise e estime a seguinte tarefa coletada:

**Tarefa:** [título aprovado]
**Descrição:** [descrição aprovada]
**Tipo:** [feature/bug]

Forneça estimativa completa de story points seguindo o framework.
```

### Atualizar Task com Estimativa

```typescript
// Após criar task via Task Manager abstraction
const taskManager = getTaskManager();
const estimate = await getStoryPointsEstimate(taskDescription);

// Atualizar task com custom field Story Points
await taskManager.updateTask(taskId, {
  customFields: {
    'Story Points': estimate.points
  }
});

// Adicionar comentário com análise
await taskManager.addComment(taskId, 
  '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n' +
  '📊 ESTIMATIVA DE STORY POINTS\n' +
  '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n\n' +
  `🎲 Story Points: ${estimate.points} pontos\n\n` +
  `⚡ ANÁLISE:\n` +
  `∟ Complexidade: ${estimate.complexity}\n` +
  `∟ Risco: ${estimate.risk}\n` +
  `∟ Incerteza: ${estimate.uncertainty}\n\n` +
  `💡 RECOMENDAÇÕES:\n` +
  `${estimate.recommendations}\n` +
  '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━'
);
```

**Nota:** Se estimativa > 13 pontos, alertar que task pode precisar ser quebrada em refinement. 
