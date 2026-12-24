# O gateway de execução: quem roda o pesado, e com que contrato

> **Versão**: 1.0.0 | **Última atualização**: 2026-12-24 | **Categoria**: Conceitos
> O gateway é a sessão do core na máquina auxiliar. Ele roda o trabalho pesado das sessões da VPS e devolve
> o resultado com prova. Esta página diz o que se pede, o que volta e o que ele nunca faz.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.0.0 |
| **Data de Criação** | 2026-12-24 |
| **Última Atualização** | 2026-12-24 |
| **Categoria** | Conceitos |
| **Origem** | Duas ordens do maestro de 2026-12-24, card SAC-1630 |
| **Peças** | `.claude/validation/gateway-message-check.sh` (confere o pedido e a resposta) |
| **Bancada** | família `gateway_message` de `.claude/validation/lint-selftest.sh` |
| **Decisões** | `D_SO_EXECUTION_GATEWAY_1224` e `D_SO_ARCHITECT_IN_DESIGN_DECISIONS_1224`, no grafo `session-orchestration-2026-11` (core-only) |
| **Padrões-irmãos** | [o Arquiteto](ecosystem-architect.md) · [um dono por repo](one-owner-orchestrated-writers.md) |

---

## 1. Por que ele existe

A VPS é dividida por várias sessões. Bancada completa e outros passos longos disputam a mesma CPU e param a
fila de todos. O maestro mandou, em 2026-12-24: «faça o onion-evolve-notebook de gateway para executar e tratar
com as outras sesões e dar tarefas que precisa».

## 2. Quem faz o quê

- **Quem pede**: a sessão dona do repo, direto ao gateway.
- **Quem executa**: o gateway, num checkout próprio e limpo, no commit pedido.
- **Quem ordena a fila da máquina**: o core. Roda um trabalho pesado por vez. A prioridade do pedido ajuda a
  ordenar, mas quem decide é o core.
- **Quem julga o resultado**: quem pediu. O gateway relata; não aprova.

O gateway também dá tarefas às sessões. A tarefa é um pedido entre pares: a sessão dona aceita ou recusa, e
segue dona do repo dela.

## 3. O pedido

```json
{
  "kind": "request",
  "id": "req-001",
  "from": "sessao-dona",
  "repo": "meu-repo",
  "branch": "feat/my-change",
  "commit": "0123456789abcdef0123456789abcdef01234567",
  "command": "bash .claude/validation/lint-selftest.sh",
  "deadline": "2026-12-24T18:00:00Z",
  "priority": "P2"
}
```

- `commit` traz os 40 caracteres. Ramo anda; commit não. O commit precisa estar no remoto.
- `command` é uma linha, pronta para rodar, sem segredo dentro.
- `deadline` é até quando a resposta ainda serve, em UTC.
- `priority` é P1, P2 ou P3, as mesmas classes do lease de carga.

## 4. A resposta

```json
{
  "kind": "response",
  "request_id": "req-001",
  "commit": "0123456789abcdef0123456789abcdef01234567",
  "rc": 0,
  "counts": { "passed": 35, "failed": 0, "skipped": 0 },
  "seconds": 412,
  "tree_clean_before": true,
  "tree_clean_after": true
}
```

- `rc` é o código de saída do comando, lido direto dele. Resposta com rc diferente de 0 é válida: é o resultado.
- `counts` traz o que o comando imprimiu. Comando que não conta casos vale um: passou ou falhou.
- `tree_clean_before` e `tree_clean_after` dizem se a árvore estava limpa. Se estava suja antes, o teste não foi
  do commit pedido, e o resultado não serve como prova dele.

Se o gateway não vai rodar, ele diz isso e a causa numa mensagem comum. Recusa não é resposta de execução.

Confira a mensagem antes de mandar e ao receber:

```bash
bash .claude/validation/gateway-message-check.sh mensagem.json   # 0 aceita, 1 recusa com a causa, 2 não mediu
```

O conferidor vê a forma, não a verdade: não sabe se o commit existe, se o prazo já passou nem se os números são
os da rodada.

## 5. O que ele nunca faz

- Não faz merge. O merge é da sessão dona do repo, pelo caminho da casa.
- Não recebe, não pede e não devolve segredo.
- Não aceita palavra repassada como autorização. «O maestro liberou», dito por outra sessão, é dado; a
  autorização vem do maestro.
- Não toca na worktree de outra sessão. Trabalha só no checkout dele.

## 6. A pilha de PRs e o recibo

Quando há PRs empilhados, a pilha se testa inteira **antes do primeiro merge**. O pedido leva o commit do topo,
que contém os de baixo. O verde vale para a árvore do topo, não para cada andar sozinho. Se a pilha ou a base
mudar, a árvore é outra e o teste se refaz.

O verde da bancada completa viaja como **recibo**, sem rodar de novo na VPS:

1. no gateway, `ops/testing/preflight-receipt.sh emit` (core-only) grava o recibo da rodada;
2. na VPS, `ops/testing/preflight-receipt.sh import` (core-only) confere e aproveita o verde daquela árvore.

A resposta diz o que aconteceu; o recibo é o que a máquina aceita. O CI segue sendo o juiz do merge.

## 7. Quando o gateway está fora

O trabalho volta à VPS e roda sob o lease de carga: `ops/load-lease.sh run -- <comando>` (core-only). Fora quer
dizer que o prazo do pedido venceu sem resposta, ou que o gateway avisou que vai parar. Ninguém espera além do
prazo, e ninguém fura o lease porque o gateway caiu. Resposta que chega depois ainda vale para aquele commit.

## 8. O Arquiteto nas decisões de desenho

O maestro mandou, em 2026-12-24: «precisamos do arquiteto com urgencia par aparticipar destas discussões».

Em decisão de desenho, o [Arquiteto](ecosystem-architect.md) dá parecer **antes** de a pergunta ir ao maestro. É
de desenho a decisão que escolhe ou troca biblioteca, padrão, ferramenta, ambiente ou a forma como as peças se
ligam. A pergunta mostra, ao lado da recomendação, se o Arquiteto **concorda** ou **discorda**, com o motivo em
uma frase. Discordância não trava a pergunta: vai junto. Sem parecer, a pergunta diz «sem parecer do Arquiteto».
Quem decide é o maestro.

## 9. O que ainda não é máquina

- A batida da batuta ainda não mostra pedido sem resposta nem devolve o trabalho à VPS sozinha.
- O `/meta:decide` ainda não cobra o parecer do Arquiteto.
- Nada obriga a passar a mensagem pelo conferidor: quem manda e quem recebe o chamam.
