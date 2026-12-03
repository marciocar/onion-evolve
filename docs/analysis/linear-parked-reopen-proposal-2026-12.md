# Proposta: o que volta à janela ativa do Linear (dezembro de 2026)

> **Proposta, não ato.** Nenhum card foi reaberto. Reabrir é ato posterior do core: desarquivar o card no Linear.
> O `tm.sh` tem `item.archive` e **ainda não tem** o verbo de desarquivar, então hoje o caminho é a interface do
> Linear. A fonte é o grafo [`linear-parked-2026-12.kg.yaml`](../onion/graph/linear-parked-2026-12.kg.yaml): o campo
> `x_reopen_proposal` de cada nó. Este arquivo é a projeção legível dele. Card SAC-764.

## De onde vem

Em 03/12 o Linear guardou só a janela ativa, e 193 cards foram estacionados no grafo, um nó por card. O backup
integral de cada card ficou fora do git. Cinco passadas de leitura sobre esses backups deram valor aos nós:

| Passada | O que gravou no grafo | Resultado |
|---|---|---|
| Tema | `x_theme` em cada nó | 17 temas |
| Duplicado | aresta `SUPERSEDES` do card que fica para o que ele cobre; o coberto vira `superseded` | 6 pares |
| Dependência | aresta `DEPENDS_ON`, só quando o texto do card a declara | 17 novas, 25 no total |
| Dor e quem paga | `x_pain`, curto: a dor e quem paga por ela | 193 nós |
| Narrativa | `narrative` em português simples, com cada sigla da casa explicada na primeira menção | 193 nós |

A leitura achou também 5 cards que parecem entregues (`x_close_candidate`), com a evidência em cada um.

## O topo proposto

A ordem é a do radar do grafo (`kg-radar.sh --open-tsv`): impacto × confiança × (1 + grau). O impacto e a confiança
saíram da passada de dor; o grau sai das arestas.

**Limite declarado: a ordem é em parte circular.** O grau conta as arestas `SUPERSEDES` e `DEPENDS_ON` que esta
mesma leitura criou. Um card que cobre um duplicado ganha um ponto de grau, e uma mãe ganha um por filha. Por isso
a lista de fora do topo explica cada nó de atenção alta que ficou de fora.

| # | Card | Tema | Prioridade | Pontos | Onda | Início previsto | Prazo previsto | Atenção | Dor (quem paga) |
|---|---|---|---|---|---|---|---|---|---|
| 1 | SAC-572 | VPS: segurança, carga, backup e infraestrutura | 2 (alta) | 13¹ | 5 | 2026-12-20 | 2026-12-24 | 9.6 | sessões com sudo sem senha · paga: maestro (risco) |
| 2 | SAC-518 | fila de PR e merge verificado | 1 (urgente) | 3¹ | 1 | 2026-12-04 | 2026-12-07 | 8.4 | 11 PRs de guarda só descobriram no merge que o resíduo não passava · paga: maestro (merges refeitos) |
| 3 | SAC-551 | guardas e vetos | 1 (urgente) | 5¹ | 1 | 2026-12-04 | 2026-12-07 | 8.0 | comando negado roda em bypass se vier depois de um enchimento longo · paga: segurança de toda sessão |
| 4 | SAC-74 | auto-drive | 2 (alta) | 13+ | 5 | 2026-12-20 | não se aplica: o épico fecha com as partes 2, 3 e 4 | 7.5 | o maestro conduz cada item até o merge à mão · paga: maestro (tempo) |
| 5 | SAC-562 | Second Brain | 2 (alta) | —² | 1 | 2026-12-04 | não se aplica: a mãe fecha com as fases | 7.5 | pessoa sem um segundo cérebro ligado ao da empresa · paga: mercado novo |
| 6 | SAC-536 | VPS: segurança, carga, backup e infraestrutura | 2 (alta) | 5¹ | 4 | 2026-12-16 | 2026-12-19 | 7.2 | a carga da VPS passa de 20 com passos pesados ao mesmo tempo · paga: todas as sessões |
| 7 | SAC-393 | guardas e vetos | 2 (alta) | 5¹ | 2 | 2026-12-08 | 2026-12-11 | 7.2 | atualização do Claude Code pode desligar um veto em silêncio · paga: segurança das sessões |
| 8 | SAC-112 | auto-drive | 2 (alta) | 8 | 5 | 2026-12-20 | 2026-12-23 | 6.0 | sem ordem topológica, item dependente roda antes da base · paga: sessões do core (retrabalho) |
| 9 | SAC-580 | guardas e vetos | 2 (alta) | 3¹ | 2 | 2026-12-08 | 2026-12-11 | 5.6 | escrita na pasta .ssh e na configuração global do git envenena toda sessão · paga: segurança da máquina |
| 10 | SAC-560 | guardas e vetos | 1 (urgente) | 3¹ | 1 | 2026-12-04 | 2026-12-07 | 5.6 | apagar a main no remoto passa no hook e na lista de negação; nos adotantes não se mediu se o servidor recusa · paga: adotantes |
| 11 | SAC-552 | guardas e vetos | 2 (alta) | 5¹ | 2 | 2026-12-08 | 2026-12-11 | 5.6 | diretiva de comando de fora roda sem passar pelas guardas · paga: segurança das sessões |
| 12 | SAC-402 | guardas e vetos | 2 (alta) | 5¹ | 3 | 2026-12-12 | 2026-12-15 | 5.6 | o arquivo de segredos ainda é carregado por source, e o veto não pode ser armado · paga: segurança dos segredos |
| 13 | SAC-184 | ponte web, chat e persona no Slack | 2 (alta) | 5 | 3 | 2026-12-12 | 2026-12-15 | 5.6 | tokens de acesso no armazenamento local do navegador, expostos a XSS (injeção de script na página) · paga: maestro e usuários do chat |
| 14 | SAC-605 | sessões, batuta e Linear | 2 (alta) | 5¹ | 3 | 2026-12-12 | 2026-12-15 | 5.4 | o Linear trava no teto, e o card não reflete o trabalho · paga: maestro |
| 15 | SAC-535 | fila de PR e merge verificado | 2 (alta) | 8¹ | 4 | 2026-12-16 | 2026-12-19 | 4.8 | merge de guarda um por um, com o maestro presente · paga: maestro (tempo) |

¹ Pontos estimados nesta proposta, na escala de Fibonacci, a validar por quem começar o card. SAC-74, SAC-112 e
SAC-184 já tinham pontos no card.

² Mãe sem pontos próprios.

**Prioridade urgente** só para os três furos medidos que tocam a segurança ou o merge de toda sessão: SAC-551 (a lista
de negação se perde em bypass), SAC-560 (apagar a main no remoto passa no hook e na lista de negação) e SAC-518 (o
resíduo de revisão nasce sem os campos do merge de guarda). O resto entra como alta, que basta para a janela ativa.

**Mães.** A janela ativa traz o pai de todo card ativo:

- **SAC-74** vem com a parte 2 do auto-drive (SAC-112). O épico não fecha na onda 5: as partes 3 e 4 (SAC-113 e
  SAC-114) ficam fora do topo, e o card estima 13 pontos ou mais, porque a soma das filhas passa de 20.
- **SAC-562** é a mãe do Second Brain e volta como pai do mínimo viável 0 (SAC-563), que não foi estacionado.
  Ao reabrir, confira se o SAC-563 está ativo: se não estiver, a mãe pode ficar estacionada.
- **SAC-419** (batuta fase 2: oferecer à sessão ociosa o trabalho pronto) é pai do SAC-509, que segue ativo, e
  volta pela mesma regra, **além** dos 15 do topo: atenção 4,5, sem onda nem prazo próprio. Ficou de fora do
  ranking porque perdeu a aresta inferida 528→419, curada na revisão.

### Ondas

Cada onda tem no máximo 3 cards de trabalho, pelo teto de 3 PRs na fila do core, e começa no dia seguinte ao prazo
previsto da anterior. As mães não abrem PR próprio.

| Onda | Início previsto | Cards | Por quê |
|---|---|---|---|
| 1 | 2026-12-04 | SAC-551, SAC-560, SAC-518 (e a mãe SAC-562) | furos medidos de segurança e de merge |
| 2 | 2026-12-08 | SAC-393, SAC-580, SAC-552 | guardas e vetos |
| 3 | 2026-12-12 | SAC-402, SAC-184, SAC-605 | segredos, token do chat e limpeza do Linear pela batuta |
| 4 | 2026-12-16 | SAC-535, SAC-536 | vazão: merge de guarda em lote e fila de passo pesado |
| 5 | 2026-12-20 | SAC-572, SAC-112 (e a mãe SAC-74) | planos longos: privilégio das sessões e auto-drive |

### Como sai o prazo

Regra da casa: data é previsão e nasce no compromisso, quando alguém valida a estimativa e começa o card
([doutrina da data no compromisso](../../.claude/commands/common/prompts/commitment-date-doctrine.md)). Aqui o
prazo é o início previsto da onda mais o P80 (o valor que 80% dos casos não passam) medido nos backups locais de
cards fechados:

- **fila** (de criado a iniciado): P80 de 47 horas, em 37 cards fechados com início e conclusão;
- **trabalho** (de iniciado a concluído): 2,83 horas por ponto, no P80 conformal do `velocity-meter.py`
  (a posição arredondar para cima((n+1) × 0,8)), em **só 4 cards** com pontos e início.

Prazo = início + arredondar para cima ((47 h + pontos × 2,83 h) / 24 h) dias.

**Limites declarados:**

- 4 cards não calibram nada. O `velocity-meter.py` diria `insufficient_sample` para essa base, e a data aqui é
  **provisória**. Ao reabrir, quem começar o card valida os pontos, e a data passa a sair do medidor.
- Somar o P80 da fila com o P80 do trabalho não dá o P80 da soma; o próprio medidor avisa disso. A conta é uma
  ordem de grandeza, não uma garantia.

## Fora do topo, com atenção alta

| Card | Atenção | Por que ficou fora |
|---|---|---|
| SAC-439 | 6,0 | o próximo passo é ato do maestro, e o backup diário cifrado já entrou em 24/11: conferir o que sobra antes |
| SAC-113 | 6,0 | parte 3 do auto-drive; depende da parte 2 (SAC-112), que está no topo |

Primeiros fora do corte, empatados em 4,8 com o SAC-535 (que entrou por ser o mecanismo que o maestro escolheu na
retro de 21/11): SAC-481 (um PR que muda o próprio gate se aprova, em repo sem CI) e SAC-400 (8 vulnerabilidades
conhecidas na ponte web, uma crítica).

## Candidatos a fechar

Cards que a leitura achou entregues. Fechar também é ato do core, depois de conferir.

| Card | Evidência |
|---|---|
| SAC-104 | comentário de 12/10 no card: ajuste de endurecimento aplicado na unidade; conferir o arquivo na máquina e fechar |
| SAC-258 | comentário do card: site, demo e medida de origem prontos e publicados; falta só publicar os textos, que é o SAC-428; fechar este e deixar o lançamento lá |
| SAC-486 | PR do backup diário cifrado mergeado em 24/11 (conferido no GitHub); fechar |
| SAC-501 | PR da base de conhecimento mergeado em 21/11 (conferido no GitHub); conferir o segundo PR do comentário e fechar |
| SAC-504 | plano de uma ausência já encerrada; os itens vivos têm card próprio; fechar |

## Duplicados

| Fica | Coberto (vira `superseded` no grafo) |
|---|---|
| SAC-605 | SAC-521 |
| SAC-439 | SAC-463 |
| SAC-393 | SAC-263 |
| SAC-572 | SAC-495 |
| SAC-629 | SAC-181 |
| SAC-518 | SAC-422 |

SAC-535 e SAC-506 são parecidos, mas não duplicados: o 506 traz uma cura própria (aceitar o PR atrasado só por
commits que não tocam os mesmos arquivos), e por isso segue aberto.

## Temas

| Tema | Nós |
|---|---|
| sessões, batuta e Linear (`sessions-baton`) | 24 |
| guardas e vetos (`guards`) | 18 |
| VPS: segurança, carga, backup e infraestrutura (`vps-security`) | 17 |
| radar das versões do Claude Code (`cc-radar`) | 16 |
| produto de grafo (KG-SSOT) (`kg-ssot-product`) | 15 |
| maquinaria de decisão e doutrina (`decision-machinery`) | 15 |
| ponte web, chat e persona no Slack (`bridge-chat`) | 13 |
| fila de PR e merge verificado (`merge-pipeline`) | 12 |
| adoção e update dos adotantes (`adoption`) | 11 |
| Company Brain (`company-brain`) | 11 |
| federação entre agentes e campainha (`federation`) | 11 |
| bancada de modelos (`model-bench`) | 7 |
| modelo pequeno local (`slm`) | 6 |
| hub de adotante (`adopter-hub`) | 5 |
| auto-drive (`auto-drive`) | 4 |
| higiene do grafo do core (`core-graph`) | 4 |
| Second Brain (`second-brain`) | 4 |

## Revisão

Um refutador isolado, só leitura, conferiu 78 cards contra o backup na primeira passada e reprovou com nove achados
para curar e onze menores. As curas estão nesta versão; o registro fica no resíduo
[`docs-linear-parked-value.md`](../evolution/review/docs-linear-parked-value.md).
