---
branch: feat/engineer-cycle-conductor
pr: 1823
date: 2026-12-02
reviewed_diff_sha256: 0ed919d326e8a62378ef7193d5d66ab64d72a67a1767eb98320187fe004b2b76
reviewed_code_sha256: 77a89c8e7c20087c7027945ee740a624cbd314d3ddd775223be82802bc425a6d
reviewed_head: 82b95bfba
findings_total: 36
findings_real: 33
findings_blocking: 9
findings_fixed: 25
tokens: 618566
duration_min: 8
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: subagente sonnet isolado (sem o contexto do autor, só leitura e git -C), 6 passadas
nota: "SAC-672. Quatro passadas do refutador: a 1ª sobre o diff inteiro (REPROVADO, 4 bloqueadores), a 2ª, a 3ª e a 4ª sobre o delta de cada cura (REPROVADO 2, REPROVADO 2, APPROVED 0). Todos os 8 bloqueadores curados com caso e mutante na bancada; os limites restantes estão declarados na §4 da doutrina. Depois do CI vermelho do bundle (#1823), a 5ª passada (sobre a cura do gate e da REGRA 74) reprovou com 2 bloqueadores: 1 curado, 1 contestado com medida; a 6ª confirmou e aprovou. reviewed_head é a cabeça que a 6ª leu."
---

# Passada adversarial: `feat/engineer-cycle-conductor`

## O que muda

O `/engineer:cycle <CARD>` (SAC-672) conduz um card pelo ciclo do task manager: collect → refine →
start → task → validate-task → task-check → pre-pr → pr → done. Cada etapa só é aceita quando o
artefato dela é medido; a etapa fora de ordem recusa com o comando da devida; cada aceite comenta no
card e transiciona o status pelo `tm.sh`; o caminho leve é declarado e medido pelo `cycle-classify.sh`.
Peças: superfície `.claude/commands/engineer/cycle.md`, doutrina
`.claude/commands/common/prompts/cycle-doctrine.md`, executor e medidor
`.claude/validation/engineer-cycle.sh`, bancada `run_engineer_cycle_selftests` (22 casos, cada um com
mutante provado).

## Achados do autor (dogfood, antes do refutador)

- **Falso positivo no card real.** No próprio SAC-672, o `refine` passou: o item «/product:refine
  (critérios de aceite no card)» contava como a seção. Curado: o rótulo é a linha inteira. Caso (j).
- **Sublinhado escapado** (`NÃO\_IMPLEMENTADA`) como defesa: medido que a API devolve cru; mantido como
  normalização. Caso (k).

## 1ª passada (diff inteiro): REPROVADO, 11 achados, 10 reais, 4 bloqueadores

1. Negativa fora da forma canônica («NÃO FOI IMPLEMENTADA») passava como `IMPLEMENTADA`. **Curado**: linha
   normalizada e negador recusa. Caso (f2).
2. O `done` não conferia a cabeça do PR mergeado. **Curado**: exige a do pre-pr. Caso (l).
3. Rótulo em negrito não encerrava a seção de critérios. **Curado**. Caso (m).
4. Comentário falho depois da transição deixava o TM à frente do estado. **Curado**: o status volta.
   Caso (n).
5–10. Limites: veredito do comentário mais novo sem token (curado: só conta comentário com token); `pr`
   só aceitava aberto (curado: aceita mergeado com a cabeça certa); sem trava (curado: `flock` por
   card); rewind sem rastro (curado: comenta no card); telemetria sujava a worktree (curado); exceção
   saía rc 1 (curado: rc 2). Estado e variáveis editáveis: **declarado** («conduz, não tranca»).
11. Cobertura: casos para gate vermelho (o), task (p), start com fronteira (q) acrescentados.

## 2ª passada (delta): REPROVADO, 7 achados, 2 bloqueadores

1. A fronteira de letra fez «PARCIALMENTE IMPLEMENTADA» passar. **Curado**. Caso (r).
2. O rollback só lia o status do Linear. **Curado**: lê `status.status` do ClickUp; sem status legível
   não transiciona. Caso (s).
3–7. Limites: rótulo «Rótulo:» cortava frase (estreitado a até 3 palavras); doutrina dizia «qualquer
   negador» (corrigido: NÃO ou NUNCA); negador por linha (curado: par); «não» de prosa recusa
   (declarado); mutante do (f) morde pela mensagem (declarado aqui).

## 3ª passada (delta): REPROVADO, 6 achados, 2 bloqueadores

1. O `item.read` real do ClickUp tem outra forma (`name`, `text`, `date_iso`). **Curado**: `card_view`
   normaliza. Caso (t).
2. O negador no par não tinha caso que o mordesse. **Curado**. Caso (f3).
3–6. Limites declarados na doutrina: rótulo de 4+ palavras não encerra a seção; tokens fora da lista
   («COM RESSALVAS») não recusam; «não» de prosa na linha seguinte recusa.

## 4ª passada (delta): APPROVED, 5 achados, 0 bloqueadores

1. `date_iso` sem milissegundos no mesmo segundo: **curado** (normaliza para `.000Z`).
2. O caso (t) não prova título nem subtarefa do ClickUp: **declarado** na doutrina.
3. Texto da doutrina sobre o ClickUp: **corrigido**.
4. `state` da evidência `None` no ClickUp: **curado** (`current_status`).
5. Rótulo minúsculo encerra a seção: **declarado**.

## CI do bundle de plugin (depois do rebase em be634b5a5)

O CI reprovou `materialize-repo (a)/(c)`, `plugin-bundle: montagem` e `plugin-runtime`. Medido localmente
com o `materialize-marketplace-repo.sh`: o `assemble-plugin.sh` recusava porque o executor citava o
`lint-artifacts.sh` como script irmão, que não viaja no plugin. A dependência é de outra natureza: o gate
do pre-pr é o lint **do repo conduzido**, rodado na worktree dele. Cura: o gate se resolve na worktree;
sem `CYCLE_PREPR_GATE` e sem o lint lá, a etapa sai «NÃO MEDI» (caso (u), com mutante). A REGRA 74
pegou depois a doutrina citada por caminho `.claude/` no cabeçalho do executor, que agora a cita pelo nome.
Famílias `plugin_bundle`, `plugin_runtime`, `materialize_repo` e `engineer_cycle`: 60 passaram, 0
pulados, 0 falharam.

### 5ª passada (delta be634b5a5..6c6f5cb3a): REPROVADO, 5 achados, 3 reais, 2 bloqueadores

1. `'lint-artifacts' + '.sh'` ofuscava o detector do montador. **Curado**: caminho por extenso com o motivo
   declarado (relativo à worktree conduzida).
2. O link para a doutrina morreria no plugin. **Contestado com medida**: o montador reescreve o link morto
   para o texto `common:prompts:cycle-doctrine` (via `plugin-dead-link-check.sh --rewrite`), como nos
   irmãos `pre-pr` e `start`; `grep -c common/prompts` no `cycle.md` montado dá 0.
3–5. Limites: caminhos nus nos comandos são reescritos pelo montador; `tm.sh` e `cycle-classify.sh`
   viajam; o caso (u) passa a afirmar que a fixture não tem o lint (**curado**).

### 6ª passada (delta 6c6f5cb3a..82b95bfba): APPROVED, 2 achados, 0 bloqueadores

1. Limite: no plugin a doutrina é só nome, como todo `common:prompts:*` (convenção da casa).
2. Limite: o detector de irmão do montador é lexical e não distingue dependência do repo conduzido de
   irmão esquecido; aqui o resultado é o correto.

## O que fica declarado sem prova

- Ao vivo, só o Linear foi medido (no SAC-672: `collect` aceito e comentado, `refine` recusado,
  etapa pulada recusada). O ClickUp é a forma do código do adapter.
- O pulso da batuta ainda não lê o estado do condutor.
- A cura final (2 linhas da 4ª passada) foi exercida pela bancada, não por nova passada.
- `tokens` soma as seis passadas do refutador (132586 + 107682 + 103784 + 93398 + 91299 + 89898);
  `duration_min` é a soma das seis (3,2 + 1,6 + 1,6 + 1,0 + 0,7 + 0,6 min), arredondada para 8.
