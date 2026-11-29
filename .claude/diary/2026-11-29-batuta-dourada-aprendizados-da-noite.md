---
date: 2026-11-29
instance: onion-evolve
type: learning
classification: public
tags: [baton, autonomy, cycle, load, refuter]
affects: [meta, engineering, product]
breadcrumb_for: []
share_with: []
next_recommended: "Na próxima frente importante, abrir /engineer:start antes do primeiro commit e conferir que cada card nasce, anda e fecha no task manager com o PR ligado"
review_after: 2027-02-27
conflict_class: dynamic
significance: "Numa noite com autonomia total, o que travou não foi permissão: foi carga da máquina, ciclo pulado e revisão sem teto de passadas."
---

## Signal
Com a autonomia dada a cada sessão (PR, merge, comando e shell), o gargalo mudou de lugar. Saiu da palavra do maestro e foi para três coisas mensuráveis:
1. **A carga da máquina.** Ela ficou entre 14 e 25 a noite toda. Lint e pré-voo morreram por tempo, e o lease de carga adiou merges. Sem o lease, várias sessões teriam derrubado a VPS.
2. **O ciclo pulado.** A autonomia das sessões e a superação do I3 (um escritor por repo) foram do selo direto para a construção, sem a sessão de feature. O maestro pegou e decidiu que frente importante passa pelo ciclo inteiro: collect, refine, start, task, validate-task, task-check, pre-pr e pr. Isso virou o card SAC-577 (a trava do ciclo em 4 peças).
3. **A revisão sem teto.** O refutador do PR B, a concessão do dono, achou furo real em cada uma das 8 passadas. Cada furo era verdadeiro, mas sem teto a revisão não converge. A cura foi fixar a última passada e mandar o resto para lacuna declarada com card próprio (SAC-580).

## Evidence
- Teto de agentes estourado: um colega abriu 5 subagentes, que somados davam 7 com a carga em 15 ou mais. O teto da casa é 5 no total, não por colega.
- Colega em espera de fundo não acorda sozinho. Foi preciso cutucar, como já registrado na casa.
- Comando repassado sem conferir: um clone por SSH falhou na VPS, que só usa HTTPS. O maestro, confuso com comandos vindos de três sessões, pediu primeiro um card único e depois autonomia total.
- O Linear tinha 231 cards abertos, e a batida da batuta via só 100. A triagem fechou 21 cards já feitos e 11 duplicados, e deu dono a 82. O teto da leitura subiu para 500 (PR #1787).
- Uma sessão nova com o mesmo teto de autorização de outra recusou relay como autorização. Isso estava certo: o maestro confirmou direto em cada chat.

## Next crumb
Medir, na próxima noite autônoma:
- quantos merges o lease de carga adiou;
- quantas passadas cada refutador precisou até convergir.

Se o padrão se repetir, o teto de passadas vira regra do preâmbulo de execução, e não decisão caso a caso do líder.
