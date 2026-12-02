---
title: Radar E3 r29 — o delta do Claude Code 2.1.333 e 2.1.334 contra o Onion
date: 2026-12-02
kg: docs/evolution/research/radar-E3-2026-12-02-r29/radar-E3-2026-12-02-r29.kg.yaml
run_id: "nenhum (sem Workflow: rodada conduzida por um agente do core, com um juiz subagente independente)"
tokens: 238226   # o juiz; o contexto do agente que conduziu a rodada não tem contador
agents: 2
duration_min: 50   # do esqueleto à aplicação do juiz; o juiz sozinho levou 30 min
review_after: 2027-01-01
type: research
mode: cc-update
---

# Radar E3 r29 — o delta do Claude Code 2.1.333 e 2.1.334

Esta é a rodada 29 do radar do Claude Code. O radar é o eixo E3 do radar de mundo. Ele mede o que cada versão nova do Claude Code muda no Onion.

**Versões:** a baseline estava na 2.1.332. O disco está na 2.1.334. A sessão da rodada roda a 2.1.333 e não reiniciou, por decisão do maestro. O delta tem duas versões, com 551 itens copiados byte a byte em `data/2.1.333.txt` (268) e `data/2.1.334.txt` (283).

**O que esta rodada mede e o que ela não mede.** A medição da 2.1.334 é do CHANGELOG da 2.1.334 e do binário em disco (`claude -p` com API falsa). O que só a versão nova tem **não foi observado em sessão viva**: nenhuma sessão do core rodou a 2.1.334 durante a rodada.

O grafo tem 14 nós (teto 25): 2 do esqueleto, 9 da rodada, 1 de uma omissão do juiz e 2 superações. O juiz conferiu as duas cópias contra o CHANGELOG oficial, e elas batem byte a byte.

## O que toca a casa (medido no vivo)

- **Auto-compact perto de 400K** (`data/2.1.334.txt` l.132). Das 40 sessões mais recentes do core, 11 passaram de 400K tokens de contexto. O pico foi de 966.629. Nenhum settings da casa fixa a janela. A mudança está em implantação gradual, e a casa não está nos casos que já valem hoje. Quando ela chegar à conta, essas sessões vão compactar mais cedo. A 2.1.333 (l.178) também deixou de reanexar arquivos e resultados salvos depois de compactar. A chave `autoCompactWindow` já existe no binário 2.1.334. Ação: **SAC-663**, que é medir depois do restart e decidir se a casa fixa a janela.
- **Correio do time** (`data/2.1.333.txt` l.88, l.112 e l.146). A 2.1.333 cura três defeitos que a casa sentiu: mensagem perdida na caixa do time, a descrição enganosa do SendMessage e a sessão de fundo ociosa que não se aposentava. Dois desses sintomas já estão escritos no `/meta:baton` e no `/meta:restart`. A perda de mensagem está só na memória da sessão. Ação: **SAC-664**, que é re-testar com um colega real e corrigir memória, comandos e KB.
- **O `.claudeignore` não tem efeito conhecido no harness.** O juiz achou isto a partir da l.133 da 2.1.334. A doc oficial e o CHANGELOG não citam o arquivo, e o nome não aparece no binário 2.1.333 nem no 2.1.334 (indício, não prova). O CLAUDE.md, o `@claude-code-specialist` e o checklist da KB de janela de contexto davam o arquivo como mecanismo. **Este PR corrige os três.** A linha do CLAUDE.md passou a apontar a regra `deny` de `Read(...)`, dentro do teto de bytes. O `.claudeignore` da raiz continua lá, e levar o que ele lista para regras `deny` mexe em guarda, então fica fora deste PR.
- **`--allowedTools` em vários valores** (2.1.333 l.177). Esta mudança não pega o revisor do CI. A forma da casa passa do lançamento nos binários 2.1.332, 2.1.333 e 2.1.334. O juiz achou a forma que para: uma lista seguida de prompt sem `--`. A casa não usa essa forma. A action junta a lista num valor só antes do SDK.
- **Quem serve.** O host está na 2.1.334, e a sessão da rodada na 2.1.333. O bridge está na 2.1.323 (SDK 0.3.323), 10 versões atrás. O revisor do CI usa a action v1.0.290, cujo lock fixa o SDK em 0.3.332 e o CLI em 2.1.332. Os alvos novos são o SDK 0.3.334 e a action v1.0.292. A **SAC-432** foi comentada e teve o título corrigido. O PR onion-bridge #112 segue aberto.
- **Guardas de deriva de binário.** A `channel_session` segue verde. A `cited_directive` segue vermelha na 2.1.334 pelo mesmo motivo desde a 2.1.329: só mudaram nomes de função e de variável local, e as duas regex da diretiva são idênticas às da 2.1.332. A cura está na SAC-433, que segue em Backlog. O juiz não conseguiu rodar essa família porque a fila de carga estava cheia. A rodada a rodou depois do juiz, então este nó **não foi julgado**.
- **Medido sem toque.** O teto de despertar de hook `asyncRewake` não pega a casa: não há hook async, e os três hooks de Stop conferem `stop_hook_active`. Também não pegam a casa:
  - o PostToolUse gerenciado (o settings gerenciado não tem hooks);
  - as chaves aninhadas em `paths:` (nenhuma);
  - o fim de linha do Windows (nenhum arquivo com CR);
  - o REVIEW.md (não existe);
  - o SessionStart de plugin (o plugin publicado não tem);
  - o commit local em worktree retomada (as 5 worktrees de agente são de PRs já mergeados).

  O travamento do Grep com regra deny de Read (2.1.333 l.120) pegava a casa, que tem 12 dessas regras, e a sessão já roda a cura.

## Juiz

Um subagente opus, não-fork, com effort high, contra os critérios pré-registrados em `data/judge-verdicts.json`. Placar: **8 SUSTENTA, 2 EXAGERA, 0 REPROVA**. O `judge-verdict-check.sh` saiu com rc 0 e 2 superações, que viraram os nós `C_SUPERACAO_20261202_*`.

Os dois exageros:
- O auto-compact afirmava como certo um efeito que está em implantação gradual.
- O correio do time dizia «sem KB nem mecanismo», mas o `/meta:baton` e o `/meta:restart` já tratam dois sintomas.

Ambos foram reescritos. O juiz também apontou cinco omissões, todas aplicadas:
- a deriva do cited-directive, que ganhou nó;
- o `.claudeignore`, que ganhou nó e foi corrigido neste PR;
- o Grep com deny de Read, a mensagem a agente de Workflow e o `keep_alive` do SDK, que entraram em nós que já existiam.

**Aufhebung.** Caem três nós da r28: as versões de quem serve, a pergunta da subida e o estado da deriva do cited-directive.

## NÃO-VERIFICADOS

- **Tudo o que só a 2.1.334 tem em sessão viva.** A sessão roda a 2.1.333 e não reiniciou, por decisão do maestro. Isso inclui a linha Auto-compact window do `/config`, a busca no `/model`, a correção do `/cd` com CLAUDE.md em worktree e a do progresso de workflow depois de mudar de worktree.
- O efeito real da implantação gradual do auto-compact na conta (SAC-663).
- O correio do time com um colega real na 2.1.333 ou na 2.1.334 (SAC-664).
- O leitor de stream-json do bridge diante das linhas `keep_alive` do SDK novo (outro repo).
- Quais arquivos de ignore o Grep deixa de aplicar na 2.1.334 (l.133).
- O deny em bypass (SAC-551), que não foi re-medido nesta rodada.
- Os itens de mods (as dezenas de `$.…` da 2.1.333), de Code Mode, de VS Code, da web, de Claude Tag e do runner auto-hospedado. A casa não tem mod no repositório, e o resto são superfícies que o core não usa.
