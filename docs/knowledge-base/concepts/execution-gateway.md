# O gateway de execução: quem roda o pesado, e com que contrato

> **Versão**: 1.1.0 | **Última atualização**: 2026-12-30 | **Categoria**: Conceitos
> O gateway é a sessão do core na máquina auxiliar. Ele roda o trabalho pesado das sessões da VPS e devolve
> o resultado com prova. Esta página diz o que se pede, o que volta e o que ele nunca faz.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.1.0 |
| **Data de Criação** | 2026-12-24 |
| **Última Atualização** | 2026-12-30 |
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
- **Quem ordena a fila da máquina**: o core. A prioridade do pedido ajuda a ordenar, mas quem decide é o core.
- **Quantos ao mesmo tempo**: dois ou três, quando a carga deixa, e nunca duas bancadas completas do core. O que
  mede tempo ou tem prazo por relógio roda **sozinho**.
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
  "load_max": 6.4,
  "ran_alone": true,
  "failures": [],
  "skips": [],
  "tree_clean_before": true,
  "tree_clean_after": true
}
```

- `rc` é o código de saída do comando, lido direto dele. Resposta com rc diferente de 0 é válida: é o resultado.
- `counts` traz o que o comando imprimiu. Comando que não conta casos vale um: passou ou falhou.
- `load_max` é a maior carga de 1 minuto na rodada, e `ran_alone` diz se nada pesado rodou junto. `seconds` sem os
  dois engana: em 2026-12-24 a mesma prova levou 611 s com a máquina livre e 1479 s com ela cheia.
- `failures` e `skips` trazem os **nomes** do que falhou (mutante vivo inclusive) e do que foi pulado, um por contado. Só a conta não
  diz ao dono o que curar.
- `tree_clean_before` e `tree_clean_after` dizem se a árvore estava limpa. Se estava suja antes, o teste não foi
  do commit pedido, e o resultado não serve como prova dele.

Mensagem em prosa com os mesmos campos também serve; o JSON é a forma que a máquina confere.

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
- Não roda código de fora sem ler o diff antes.
- Não contorna veto: o que a guarda de permissão dele nega volta ao dono do repo, e não se tenta por outro caminho.
- Não aceita pedido dentro de uma janela reservada da máquina, como a de uma medida de desempenho.

## 6. A pilha de PRs e o recibo

Quando há PRs empilhados, a pilha se testa inteira **antes do primeiro merge**. O pedido leva o commit do topo,
que contém os de baixo: ele roda primeiro, porque acha a falha cedo. O verde vale para a árvore do topo, não para
cada andar, então **cada andar também roda** e tem o recibo dele. Se a pilha ou a base mudar, a árvore é outra e o
teste se refaz. Condições para o verde valer em todos os andares:

- o resíduo de revisão dos andares de baixo já está selado quando a pilha é montada;
- a base da main tem recibo do mesmo dia UTC (`import --as-base`), e cada andar entra com `import --baseline-main`;
- os recibos de todos os andares são importados antes do primeiro merge;
- o recibo vence em 24 h, e o parcial (só famílias) só entra com `--baseline-main`.

O verde, da bancada completa ou só das famílias selecionadas, viaja como **recibo**, sem rodar de novo na VPS:

1. no gateway, `ops/testing/preflight-receipt.sh emit` (core-only) grava o recibo da rodada;
2. o JSON é lido inteiro antes do push, porque o repo é público, e vai ao ramo `backup/receipt-<sha curto>`. Só
   sobe com 0 falhas e com pulado que esteja na lista da casa (`ops/testing/preflight-receipt-skips.tsv` (core-only)).
   A exceção é a base da main com falha conhecida: ela sobe com cada falha pelo nome, depois do sim do core;
3. na VPS, `ops/testing/preflight-receipt.sh import` (core-only) confere e aproveita o verde daquela árvore.

A resposta diz o que aconteceu; o recibo é o que a máquina aceita. O CI segue sendo o juiz do merge.

## 7. Quando o gateway está fora

O trabalho volta à VPS e roda sob o lease de carga: `ops/load-lease.sh run -- <comando>` (core-only). Fora quer
dizer que o prazo do pedido venceu sem resposta, ou que o gateway avisou que vai parar. Ninguém espera além do
prazo, e ninguém fura o lease porque o gateway caiu. Resposta que chega depois ainda vale para aquele commit.

## 8. O Arquiteto nas decisões de desenho

O maestro mandou, em 2026-12-24: «precisamos do arquiteto com urgencia par aparticipar destas discussões».

Em decisão de desenho, o [Arquiteto](ecosystem-architect.md) dá parecer **antes** de a pergunta ir ao maestro. É
de desenho a decisão que escolhe ou troca biblioteca, padrão, ferramenta, ambiente ou a forma como as peças se
ligam. A pergunta mostra, ao lado da recomendação, se o Arquiteto **concorda**, pede **ajuste** ou **discorda**, com o motivo em
uma frase. Discordância não trava a pergunta: vai junto. Sem parecer, a pergunta diz «sem parecer do Arquiteto».
Quem decide é o maestro.

Parecer que reprova ou pede ajuste traz a cura exata. Se o maestro já escolheu, quem pediu o parecer a faz
executar e, se necessário, o Arquiteto avalia de novo com a correção e o argumento; se não, ela vai junto da pergunta
([a regra](ecosystem-architect.md#7-quem-reprova-traz-a-cura)).

## 9. O gateway puxa trabalho

O maestro mandou, em 2026-12-24, que o gateway peça trabalho quando tem vaga. Ele manda uma linha («vaga, livre até
tal hora, carga N») e o core responde com **um** item do topo da fila.

- **Pode sair**: bancada num commit, card pequeno do core em ramo próprio, e revisão isolada de código que não é dele.
- **Nunca sai**: merge, push na main, segredo, deploy, PR que afrouxa guarda, escrita em repo de outra sessão sem a
  concessão dela, e escrita direta em nó de grafo.
- **Um escritor por card**: só o core concede. Antes de responder, ele registra no card quem pegou, o ramo e o prazo.
  Vencido o prazo, olha o ramo remoto antes de conceder de novo. Card que mexe em arquivo de ramo aberto não sai.
- **Duas falhas** no mesmo item devolvem o item ao core.

É a fila com consumidores que puxam e posse com prazo, padrão de mercado (a mesma família dos executores de CI). Ela
falha com entrega repetida e prazo mal calibrado, e não cria vazão de revisão nem de merge: só tira carga da VPS.

## 10. O que ainda não é máquina

- A batida da batuta ainda não mostra pedido sem resposta nem devolve o trabalho à VPS sozinha.
- O `/meta:decide` ainda não cobra o parecer do Arquiteto.
- Nada obriga a passar a mensagem pelo conferidor: quem manda e quem recebe o chamam.
