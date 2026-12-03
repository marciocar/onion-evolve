# Proposta: o que volta à janela ativa do Linear (dezembro de 2026)

> **Proposta, não ato.** Nenhum card foi reaberto. Reabrir é ato posterior do core, por
> `bash .claude/utils/task-manager/tm.sh item.unarchive <card>`. A fonte é o grafo
> [`linear-parked-2026-12.kg.yaml`](../onion/graph/linear-parked-2026-12.kg.yaml): o campo `x_reopen_proposal`
> de cada nó. Este arquivo é a projeção legível dele. Card SAC-764.

## De onde vem

Em 03/12 o Linear guardou só a janela ativa, e 193 cards foram estacionados no grafo, um nó por card. O backup
integral de cada card ficou fora do git. Cinco passadas de leitura sobre esses backups deram valor aos nós:

| Passada | O que gravou no grafo | Resultado |
|---|---|---|
| Tema | `x_theme` em cada nó | 17 temas |
| Duplicado | aresta `SUPERSEDES` do card que fica para o que ele cobre; o coberto vira `superseded` | 7 pares |
| Dependência | aresta `DEPENDS_ON` | 22 novas, 30 no total |
| Dor e quem paga | `x_pain`, curto: a dor e quem paga por ela | 193 nós |
| Narrativa | `narrative` em português simples, com cada sigla da casa explicada na primeira menção | 193 nós |

A leitura achou também 8 cards que parecem entregues (`x_close_candidate`), com a evidência em cada um.

## O topo proposto

A ordem é a do radar do grafo (`kg-radar.sh --open-tsv`): impacto × confiança × (1 + grau). O impacto e a confiança
saíram da passada de dor; o grau sai das arestas. Quatro nós de atenção alta ficaram fora do topo, pelos critérios
da seção seguinte.

| # | Card | Tema | Prioridade | Pontos | Onda | Início previsto | Prazo previsto | Atenção | Dor (quem paga) |
|---|---|---|---|---|---|---|---|---|---|
| 1 | SAC-572 | VPS: segurança, backup e infraestrutura | 2 (alta) | 13¹ | 4 | 2026-12-15 | 2026-12-19 | 9.6 | sessões com sudo sem senha · paga: maestro (risco) |
| 2 | SAC-518 | fila de PR e merge verificado | 1 (urgente) | 3¹ | 1 | 2026-12-04 | 2026-12-07 | 8.4 | 11 PRs de guarda só descobriram no merge que o resíduo não passava · paga: maestro (merges refeitos) |
| 3 | SAC-551 | guardas e vetos | 1 (urgente) | 5¹ | 1 | 2026-12-04 | 2026-12-07 | 8.0 | comando negado roda em bypass se vier depois de um enchimento longo · paga: segurança de toda sessão |
| 4 | SAC-74 | auto-drive | 2 (alta) | 13 | 4 | 2026-12-15 | 2026-12-19 | 7.5 | o maestro conduz cada item até o merge à mão · paga: maestro (tempo) |
| 5 | SAC-536 | VPS: segurança, backup e infraestrutura | 2 (alta) | 5¹ | 3 | 2026-12-11 | 2026-12-14 | 7.2 | a carga da VPS passa de 20 com passos pesados ao mesmo tempo · paga: todas as sessões |
| 6 | SAC-535 | fila de PR e merge verificado | 2 (alta) | 8¹ | 3 | 2026-12-11 | 2026-12-14 | 7.2 | merge de guarda um por um, com o maestro presente · paga: maestro (tempo) |
| 7 | SAC-393 | guardas e vetos | 2 (alta) | 5¹ | 2 | 2026-12-08 | 2026-12-11 | 7.2 | atualização do Claude Code pode desligar um veto em silêncio · paga: segurança das sessões |
| 8 | SAC-419 | sessões, batuta e Linear | 2 (alta) | 5¹ | 3 | 2026-12-11 | 2026-12-14 | 6.0 | sessão ociosa espera com trabalho pronto na fila · paga: maestro (vazão) |
| 9 | SAC-112 | auto-drive | 2 (alta) | 8 | 4 | 2026-12-15 | 2026-12-18 | 6.0 | sem ordem topológica, item dependente roda antes da base · paga: sessões do core (retrabalho) |
| 10 | SAC-580 | guardas e vetos | 2 (alta) | 3¹ | 2 | 2026-12-08 | 2026-12-11 | 5.6 | escrita na pasta .ssh e na configuração global do git envenena toda sessão · paga: segurança da máquina |
| 11 | SAC-560 | guardas e vetos | 1 (urgente) | 3¹ | 1 | 2026-12-04 | 2026-12-07 | 5.6 | apagar a main no remoto passa na guarda dos adotantes · paga: adotantes |
| 12 | SAC-552 | guardas e vetos | 2 (alta) | 5¹ | 2 | 2026-12-08 | 2026-12-11 | 5.6 | diretiva de comando de fora roda sem passar pelas guardas · paga: segurança das sessões |
| 13 | SAC-402 | guardas e vetos | 2 (alta) | 5¹ | 2 | 2026-12-08 | 2026-12-11 | 5.6 | o arquivo de segredos ainda é carregado por source, e o veto não pode ser armado · paga: segurança dos segredos |
| 14 | SAC-184 | ponte web, chat e persona no Slack | 2 (alta) | 5¹ | 2 | 2026-12-08 | 2026-12-11 | 5.6 | tokens de acesso no armazenamento local do navegador, expostos a XSS (injeção de script na página) · paga: maestro e usuários do chat |
| 15 | SAC-605 | sessões, batuta e Linear | 2 (alta) | 5¹ | 3 | 2026-12-11 | 2026-12-14 | 5.4 | o Linear trava no teto, e o card não reflete o trabalho · paga: maestro |

¹ Pontos estimados nesta proposta, na escala de Fibonacci, a validar por quem começar o card. Só SAC-74 e SAC-112
tinham pontos no card.

**Prioridade urgente** só para os três furos medidos que tocam a segurança ou o merge de toda sessão: SAC-551 (a lista
de negação se perde em bypass), SAC-560 (apagar a main no remoto passa na guarda dos adotantes) e SAC-518 (o resíduo
de revisão nasce sem os campos do merge de guarda). O resto entra como alta, que basta para a janela ativa.

**SAC-74 e SAC-112 andam juntos:** a janela ativa traz o pai de todo card ativo, e o 112 é a primeira fatia do
auto-drive. As partes 3 e 4 (SAC-113 e SAC-114) esperam a 2 pela aresta `DEPENDS_ON`.

### Ondas

As ondas respeitam o teto de 3 PRs na fila do core: cada onda começa quando a anterior drena.

| Onda | Início previsto | Cards | Por quê |
|---|---|---|---|
| 1 | 2026-12-04 | SAC-551, SAC-560, SAC-518 | furos medidos de segurança e de merge |
| 2 | 2026-12-08 | SAC-393, SAC-580, SAC-552, SAC-402, SAC-184 | guardas e vetos, mais o token do chat |
| 3 | 2026-12-11 | SAC-535, SAC-536, SAC-419, SAC-605 | vazão: merge em lote, fila de passo pesado, batuta |
| 4 | 2026-12-15 | SAC-572, SAC-74, SAC-112 | planos longos: privilégio das sessões e auto-drive |

### Como sai o prazo

Regra da casa: data é previsão e nasce no compromisso, quando alguém valida a estimativa e começa o card
([doutrina da data no compromisso](../../.claude/commands/common/prompts/commitment-date-doctrine.md)). Aqui o
prazo é o início previsto da onda mais o P80 (o valor que 80% dos casos não passam) medido nos backups locais de
cards fechados:

- **fila** (de criado a iniciado): P80 de 47 horas, em 37 cards fechados com início;
- **trabalho** (de iniciado a concluído): 2,0 horas por ponto no P80, em **só 4 cards** com pontos e início.

Prazo = início + arredondar para cima ((47 h + pontos × 2,0 h) / 24 h) dias.

**Limite declarado:** 4 cards não calibram nada. O `velocity-meter.py` diria `insufficient_sample` para essa base, e a
data aqui é **provisória**. Ao reabrir, quem começar o card valida os pontos, e a data passa a sair do medidor.

## Fora do topo, com atenção alta

| Card | Atenção | Por que ficou fora |
|---|---|---|
| SAC-562 | 7,5 | mãe do Second Brain; o grau vem das três fases seguintes, que só começam depois do mínimo viável 0 (SAC-563), que não foi estacionado |
| SAC-113 | 7,5 | parte 3 do auto-drive; depende da parte 2 (SAC-112), que está no topo |
| SAC-114 | 6,0 | parte 4 do auto-drive; depende da parte 3 |
| SAC-392 | 6,0 | depende do SAC-396 (conjuntos de dados), aberto e de valor baixo; volta junto com ele |
| SAC-439 | 6,0 | o próximo passo é ato do maestro, e o backup diário cifrado já entrou em 24/11: conferir o que sobra antes |

Primeiros fora do corte, empatados em 4,8: SAC-481 (um PR que muda o próprio gate se aprova, em repo sem CI) e
SAC-400 (8 vulnerabilidades conhecidas na ponte web, uma crítica).

## Candidatos a fechar

Cards que a leitura achou entregues. Fechar também é ato do core, depois de conferir.

| Card | Evidência |
|---|---|
| SAC-104 | comentário de 12/10 no card: ajuste de endurecimento aplicado na unidade; conferir o arquivo na máquina e fechar |
| SAC-258 | comentário do card: as quatro partes da vitrine prontas e publicadas em cinco canais; fechar e deixar o lançamento no card próprio |
| SAC-424 | PR da rota de envio mergeado em 12/11 (conferido no GitHub); conferir as fases 2 e 3 e fechar |
| SAC-486 | PR do backup diário cifrado mergeado em 24/11 (conferido no GitHub); fechar |
| SAC-488 | PR da extração de reunião mergeado em 22/11 (conferido no GitHub); fechar |
| SAC-501 | PR da base de conhecimento mergeado em 21/11 (conferido no GitHub); conferir o segundo PR do comentário e fechar |
| SAC-504 | plano de uma ausência já encerrada; os itens vivos têm card próprio; fechar |
| SAC-606 | comentário de 29/11: resolvido com a ordem do maestro; fechar |

## Duplicados

| Fica | Coberto (vira `superseded` no grafo) |
|---|---|
| SAC-605 | SAC-521 |
| SAC-439 | SAC-463 |
| SAC-393 | SAC-263 |
| SAC-535 | SAC-506 |
| SAC-572 | SAC-495 |
| SAC-629 | SAC-181 |
| SAC-518 | SAC-422 |

## Temas

| Tema | Nós |
|---|---|
| sessões, batuta e Linear (`sessions-baton`) | 24 |
| guardas e vetos (`guards`) | 18 |
| VPS: segurança, backup e infraestrutura (`vps-security`) | 17 |
| radar das versões do Claude Code (`cc-radar`) | 16 |
| produto de grafo (KG-SSOT) (`kg-ssot-product`) | 15 |
| maquinaria de decisão e doutrina (`decision-machinery`) | 15 |
| ponte web, chat e persona no Slack (`bridge-chat`) | 12 |
| Company Brain (`company-brain`) | 12 |
| fila de PR e merge verificado (`merge-pipeline`) | 12 |
| adoção e update dos adotantes (`adoption`) | 11 |
| federação entre agentes e campainha (`federation`) | 11 |
| bancada de modelos (`model-bench`) | 7 |
| modelo pequeno local (`slm`) | 6 |
| hub de adotante (`adopter-hub`) | 5 |
| auto-drive (`auto-drive`) | 4 |
| higiene do grafo do core (`core-graph`) | 4 |
| Second Brain (`second-brain`) | 4 |
