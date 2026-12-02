# Acelerar o caminho do merge ao CI no core

> **Versão**: 1.0.0 | **Última atualização**: 2026-11-30 | **Categoria**: Conceitos
> Por que uma leva de PRs leva horas para entrar na main, o que a medição mostrou e em que ordem curar sem
> perder cobertura. Card SAC-625. Grafo: `docs/evolution/research/merge-accel-2026-11/merge-accel-2026-11.kg.yaml`.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.0.0 |
| **Data de Criação** | 2026-11-30 |
| **Última Atualização** | 2026-11-30 |
| **Categoria** | Conceitos |
| **Peças** | o caminho verificado de merge do core · `.claude/validation/lint-selftest.sh` (a bancada) · `.github/workflows/onion-selftest.yml` |
| **Decisões anteriores** | `D_MERGE_PROCESS_ONION_2026_10`, `D_POSTMERGE_PROJECTION_WRITER_2026_10` (Fase 0: strict local), `D_B1_GATED_VARIANTE_CHECKRUN_REGISTRADA` |

---

## 🎯 O problema

Em 30/11 o maestro mergeou 7 PRs em sequência pelo caminho verificado, e o lote levou cerca de 4 horas.
O caminho verificado mergeia um PR só quando a base dele é a ponta da main (o «strict local»). Se a main andou,
ele rebaseia o PR. Depois disso, ou espera o CI do head novo, ou entra pelo **caminho rápido**: o merge sem
esperar, que vale quando o rebase não mexeu em nada que o PR muda.

## 📏 O que a medição mostrou

Nos 60 últimos merges, 21 PRs foram rebaseados, e 18 deles esperaram o CI inteiro de novo. Os motivos:

| Motivo da espera | Casos |
|---|---|
| A bancada (`lint-selftest.sh`) mudou nos dois lados | 8 |
| Uma projeção gerada saiu diferente depois do rebase | 6 |
| A worktree não estava no head julgado | 3 |
| Um arquivo real do PR mudou na main | 1 |
| Entraram pelo caminho rápido | 3 |

A bancada é **um arquivo de 67 mil linhas**, e quase todo PR mexe nele, porque cada peça nova traz a sua
família de testes. É ela que mais serializa os merges; as projeções vêm em segundo lugar.

O CI de um PR leva ~6 min de lint e 16,7 min de bancada (mediana), num executor hospedado pelo GitHub e sem fila.
A seleção por família quase não economiza: 9 de 17 runs caíram na bancada completa, e o modo seletivo saiu
**mais lento** que o completo (23 min contra 16), porque uma faixa ficou com 21 min e outras com 1 a 3.

## 🚫 Duas premissas que caíram

- **A fila de merge do GitHub (merge queue) não existe no core.** A documentação primária diz que ela só
  está disponível em repositório de **organização**. O core é de dono User. Para ter a fila, o maestro precisa
  transferir o repo para uma organização, e isso muda a URL de portas, adotantes e remotes.
- **O core não usa o executor de 2 vagas.** Aquele executor é o da VPS, que serve a messaging. O CI do core
  roda no executor hospedado do GitHub, já dividido em 7 faixas. O ganho na bancada está em **equilibrar as
  faixas**, não em dividir entre 2 vagas.

## 🧭 A ordem (selo do maestro para a cura 2; ordem aprovada pelo core)

1. **A, o caminho rápido:**
   - a bancada mudada nos dois lados entra sem esperar quando as **famílias são disjuntas** e nenhum lado
     mexeu no motor. Quem julga é a própria regra de blocos da bancada (`--blocks-pair`);
   - a worktree fora do head julgado entra sem esperar quando o **conteúdo do PR é o mesmo** (modo e blob de
     cada arquivo; no resíduo, tudo menos o carimbo do sha) antes e depois do rebase;
   - e, na bancada, nenhuma família que um lado mudou pode citar arquivo que o outro lado mudou.
2. **B, as faixas recalibradas:** a tabela de tempos com a medida de agora, um modelo de paralelismo que
   não empilhe trabalho numa faixa só, e a família `selftest_lanes` partida (ela sozinha é o piso do seletivo).
3. **T, o trem de merge local:** o verificado empilha os PRs prontos numa branch de integração, roda o CI uma
   vez na árvore combinada e mergeia todos se passar. Meta: o lote de 7 PRs sair das ~4 h de 30/11, medido
   depois de cada PR.
4. **C, o escritor pós-merge (as projeções fora do PR):** o gatilho selado em 14/10 já foi atingido, com 41%
   dos commits da main sendo de projeção contra o teto de 25%.

A fila nativa do GitHub (organização) só reabre se a medida do trem falhar: selo do maestro, «Opção 1, depois
de feito medir, se não ficar como esperado avaliamos a opção 2».

## ⚠️ O que a cura A rende hoje (medido, não prometido)

Replay nos casos reais:

- **worktree fora do head:** 2 de 3 teriam o conteúdo idêntico e entrariam. O 3º head nunca foi empurrado, então
  não dá para medir;
- **bancada dos dois lados:** o juiz de blocos deixaria passar **1 de 9**. Nos outros, o lado da main soma
  várias levas de merge, e qualquer ambiguidade de leitura em qualquer uma delas vira «tudo». Oito famílias são
  lidas como ambíguas inteiras por uma string multilinha que começa na coluna 0. Curar essa leitura (protótipo
  medido) só troca o motivo nos mesmos 8 casos: aparecem outra família ambígua, um acoplamento real e duas
  mudanças reais de motor.

Rendimento esperado da cura A: **3 a 4 das 18 esperas**. A cura de fundo da causa nº 1 é estrutural: tirar o
monolito do caminho de todo PR, com cada família no seu arquivo. Assim o PR que traz uma peça cria um arquivo
novo em vez de editar o mesmo arquivo de 67 mil linhas que todos editam.

## 🚦 A fila de PRs com teto (SAC-626)

Cada merge desatualiza os outros PRs abertos, e cada um paga um CI inteiro de novo. Por isso a fila tem um teto,
decidido pelo maestro em 30/11: **3 PRs abertos no core**.

- **Medida:** o `pr-queue.sh` lista todos os PRs abertos com a ociosidade, o estado, o `behind_by` e o resíduo de
  cada um. Ele marca três bandeiras:
  - `PR_QUEUE_OVER_CAP`: a fila passou do teto;
  - `PR_STALE`: o PR está há mais de 24 h sem movimento;
  - `PR_EXTERNAL_UNTRIAGED`: o autor não é o dono do repo nem um bot;
  - `PR_GREEN_IDLE`: PR verde, sem guarda e parado há mais de 30 min, ou seja, oferta de merge imediato;
  - `PR_STALE_BEHIND`: o `behind_by` passou do limite, aviso que vem antes de o rebase virar conflito.

  «Verde» nunca sai sozinho: cada linha leva o CI e o `behind_by`. O pulso da batuta imprime essa seção.
- **Ordem de drenagem (critério único):** primeiro o custo de entrar, depois a prioridade do card, depois a
  ociosidade. O custo tem três degraus:
  1. verde e na ponta;
  2. verde sem conflito, que custa só o rebase automático;
  3. o resto.
- **Congelamento:** com a fila acima do teto, o pr-finalize recusa o push que abriria um PR **novo** antes de
  commitar ou rebasear qualquer coisa. Passam três casos:
  - a branch que já tem PR;
  - a que cita um card isento (o que ataca a causa da fila, listado num arquivo);
  - e, só com aviso, o caso de fila ilegível.
- **Escopo:** só o core. Num repo de adotante ou porta, a fila do core não trava nada.
- **Limite:** quem abre PR por fora do pr-finalize não passa pelo congelamento; o pulso mostra a fila do mesmo jeito.

## 🎯 A cabeça da fila (SAC-649)

Em 01/12 o maestro cobrou: «três rebases é falta de método». O #1811 rebaseou três vezes porque vários PRs
fechavam juntos e outros mergearam enquanto ele fechava. A regra: **rebase só no PR que é a cabeça da fila, logo
antes do merge, e nada mais entra na main enquanto a cabeça fecha.** O mecanismo:

- **A cabeça:** (core-only) `bash ops/pr-queue.sh head` mostra a cabeça. `head set <PR>` marca e `head clear` limpa. O estado
  fica fora do repo, em `~/.local/state/onion/pr-queue/`. Sem marca, vale a cabeça **derivada**: o PR pronto mais
  antigo, ou seja, aberto, fora de rascunho e com CI que não está vermelho. O PR em conflito e o de CI pendente contam,
  porque são os que precisam do rebase. A saída diz que ela é derivada.
- **Rebase fora da cabeça é recusado:** o `pr-finalize --rebase` sai com **rc 77** antes de commitar ou rebasear.
  A saída nomeada é `--force-rebase "<motivo>"`, que passa e grava o motivo em `force-rebase.tsv`.
- **Merge fora da cabeça avisa:** o `pr-merge-verified` e o `merge-serial` avisam, sem barrar, quando mergeiam um PR
  que não é a cabeça marcada enquanto ela fecha. O auto-rebase desse PR leva o motivo ao pr-finalize.
- **O merge da cabeça a limpa:** o merge provado da cabeça limpa a marca.
- **Limite:** a cabeça derivada usa a data de criação, não a ordem de drenagem, porque a ordem custaria duas
  chamadas por PR em cada consulta. Quem quer outra ordem marca a cabeça com `head set`.

## 🛡️ O que não muda

- A rede continua sendo a **bancada completa no push à main**, com alarme e PR de revert.
- O caminho rápido continua falhando para o lado de **esperar**: juiz ilegível, motor tocado, família em comum
  citação cruzada ou conteúdo diferente fazem o PR esperar.
- Ruleset, permissões e hooks de guarda só mudam por PR revisado, e o merge é do maestro.

## 🔗 Relacionado

- [Doutrina de Dogfooding](onion-dogfooding-doctrine.md): cada peça tem bancada com mutante.
- [Doutrina do Drive](onion-drive-doctrine.md): onde nasceu o processo de merge em passos.
