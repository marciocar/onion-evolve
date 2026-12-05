---
title: Radar E3 r30 — o delta do Claude Code 2.1.335 a 2.1.337 contra o Onion
date: 2026-12-05
kg: docs/evolution/research/radar-E3-2026-12-05-r30/radar-E3-2026-12-05-r30.kg.yaml
run_id: "nenhum (sem Workflow: rodada conduzida por um colega do core no ciclo do SAC-801, com um juiz subagente independente)"
tokens: 189231   # o juiz; o contexto do colega que conduziu a rodada não tem contador
agents: 2
duration_min: 90   # do esqueleto à aplicação do juiz; o juiz sozinho levou 12 min; a bancada esperou vaga de carga
review_after: 2027-01-04
type: research
mode: cc-update
---

# Radar E3 r30 — o delta do Claude Code 2.1.335 a 2.1.337

Esta é a rodada 30 do radar do Claude Code. O radar é o eixo E3 do radar de mundo e mede o que cada versão nova do Claude Code muda no Onion.

**Versões:** a baseline estava na 2.1.334. O disco está na 2.1.337. A sessão da rodada roda a 2.1.334 e não reiniciou. O delta tem três versões, com 427 itens copiados byte a byte em `data/2.1.335.txt` (125), `data/2.1.336.txt` (182) e `data/2.1.337.txt` (120).

**O que a rodada mede e o que não mede.** A 2.1.335 a 2.1.337 foram medidas pelo CHANGELOG e pelos binários em disco (`versions/2.1.330` a `2.1.337`). O que só as versões novas têm **não foi observado em sessão viva**.

O grafo tem 12 nós (teto 25): 2 do esqueleto, 7 da rodada e 3 superações do juiz. O juiz conferiu as três cópias contra o CHANGELOG oficial, e elas batem byte a byte.

## O que toca a casa (medido no vivo)

- **A deriva do cited-directive era renomeação, e foi curada neste PR.** O caso (f) da bancada pintava de vermelho todo pré-voo local desde a 2.1.329, e a subida do kg-ssot (SAC-797) precisou do escape. Nos 8 binários 2.1.330 a 2.1.337 as regex e a estrutura são as mesmas. Só as variáveis locais mudam a cada build. O molde agora põe curinga em todo identificador, parâmetro inclusive, exige nomes distintos dentro de cada trecho e amarra entre os trechos a função da máscara e as duas regex. Os casos novos (g1) e (g2) provam as duas metades sem o binário, e por isso rodam também no CI. Renomear passa. Mudar o comportamento reprova, e 10 mutantes provam isso (o molde não confere o comprimento do preenchimento da máscara nem o corpo da normalização): tirar o lookbehind, tirar o `!` da máscara, devolver a variável errada, colidir dois nomes, trocar as regex do laço ou chamar outra função no lugar da máscara. A cópia da guarda foi re-extraída do 2.1.337. A tarefa do curinga nas locais (SAC-433) pedia a mesma cura.
- **O subagente de fundo que não acordava ao fim de um Monitor** (`data/2.1.337.txt` l.31). Essa é a forma de 3 dos 4 incidentes que motivaram a guarda de fundo em subagente. O 4º esperou Bash de fundo sem Monitor, caso que a nota não cobre, e por isso a guarda continua. Ação: o reteste do subagente de fundo (**SAC-810**), depois do restart, incluindo a guarda que não segurou em colegas de time (SAC-768).
- **`claude -p` e SDK saem 1 quando o auto mode não confere uma ação** (l.91). Nenhum caminho headless da casa usa auto mode: o revisor do CI, o chat-runner e a bancada de deny. O bridge tem o modo por variável de ambiente, documentado bypassPermissions; o valor em produção não foi medido.
- **Quem serve.** O host está na 2.1.337 e o bridge na 2.1.323 (SDK 0.3.323), 13 versões atrás. O revisor do CI usa a action v1.0.290 (CLI 2.1.332). Os alvos novos são o SDK 0.3.337 e a action v1.0.295. A tarefa da subida do SDK do bridge e do pin do revisor (**SAC-432**) foi comentada.
- **Sem toque ou toque leve:** o evento de hook `Interrupt`, o `background: false` de skill, o aviso de `bin/` no plugin, a marca ∷ nos avisos (o core lê rc e JSON), a recarga de plugin, os auxiliares de IDE no `claude agents` (nenhum neste host) e a regressão de nome antigo no `--allowedTools`.

## Juiz

4 SUSTENTA, 4 EXAGERA, 0 REPROVA. As 3 superações viraram nós `C_SUPERACAO_20261205_*`, e a do molde foi aplicada no mesmo PR. As 4 omissões entraram nos nós ou estão abaixo.

## NÃO-VERIFICADOS

- **Worktree e branch com barra** (`data/2.1.335.txt` l.22 e `data/2.1.337.txt` l.14). O core usa 75 worktrees e 402 de 604 branches locais com barra. A rodada não mediu se alguma sessão ou subagente foi recusado entre a 2.1.334 e a 2.1.336.
- **A família `channel_session`** (a outra guarda de deriva de binário) não foi re-rodada nesta rodada.
- O resto dos 427 itens (VS Code, web, Windows, desktop, Bedrock, Enterprise Admin Console, computer use, mods) não toca superfície do core e não foi medido.

## O caso (f): avisar «rodada pendente» em vez de barrar?

Decisão: **não curar agora, limitar com gatilho.** O custo medido vinha todo da renomeação (2.1.334 e 2.1.337), e ela deixou de reprovar. O que ainda reprova é mudança real de comportamento do achador de diretivas. Nesse caso a guarda REGRA 98 (Diretiva de injeção escrita como CITAÇÃO não pode estar VIVA) julga com um motor errado, e barrar é o certo. **Gatilho:** se uma deriva real voltar a barrar PR alheio antes de uma rodada do `/meta:cc-update`, o (f) passa a avisar fora da rodada e a barrar só nela.
