---
branch: fix/session-open-user-home
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: 15
findings_real: 15
findings_blocking: 4
tokens: 0
duration_min: 6
findings_fixed: 13
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: PREENCHA
nota: "Contagens da 1ª à 3ª passada reconstruídas dos corpos de commit da branch (1da5511e8, 607ccaf93) e do relato da sessão coordenadora, e as da 4ª do relato dela; os relatórios dos revisores ficam com ela. tokens = 0: não medido. duration_min = 6 é só a 4ª passada (aproximado); as três primeiras não foram medidas. reviewed_head, reviewer e elenxo_isolado ficam para a 5ª passada (delta 183ec450c..head), porque a cura da 4ª mudou código."
---

# Passada adversarial: `fix/session-open-user-home`

## O que muda

Card local KG-6, pedido do maestro de 2026-12-16: o `ops/onion-attach.sh` e o `ops/session-open.sh` abrem a sessão
noutra máquina pela pasta do usuário logado (o leitor de posse troca a pasta do usuário de quem escreveu o registro pela
de quem roda), e os dois aceitam `--dir` com ou sem `--resume`: a pasta do repo ou a que o contém. No caminho, o
`item.read` de um card local passou a trazer título e estado das subtarefas (o condutor do ciclo lia «status None»).

## Achados

1. **Head `7b54f3642`, REPROVADO** (6 achados, 2 bloqueantes, todos curados em `1da5511e8`). O `--dir` com a pasta que
   contém o repo achava a pasta pela sessão dona antes do nome digitado e abria o repo errado num repo de serviço; o
   `onion-attach --resume` aceitava um `--dir` que não é a pasta do transcript. Curados também: filha sem `state`
   derrubava o `item.read` da mãe, `--list --dir` calado, `--dir` em sessão viva ignorado sem aviso, máquina sem pasta
   de projetos virando «o leitor falhou».
2. **Delta `7b54f3642..1403c3439`, REPROVADO** (2 achados, 1 bloqueante, curados em `607ccaf93`). A cura de «pasta de
   projetos ausente» usava só o `-e`, que dá falso também com a pasta-mãe sem permissão: pasta que não se lê virava
   «abra uma nova». Curado junto: card sem `state` derrubava o `item.list`.
3. **Delta `1403c3439..2f8d0ce47`, APROVADO** (3 não bloqueantes):
   - (a) **curado depois da passada**: numa máquina onde o Claude Code nunca rodou (sem `~/.claude`), a pasta de
     projetos e a mãe dela faltam, e o `onion-attach` dava rc 2 «o leitor de transcript falhou». Agora os dois scripts
     sobem pelas ancestrais que faltam até a primeira que existe: se for uma pasta que se atravessa, é «nenhuma
     conversa», rc 5, com a dica de `--new` e do `--dir`. Este resíduo e o corpo do `ba480f282` diziam que «pasta
     ilegível segue rc 2» nos dois scripts; a 4ª passada mostrou dois caminhos em que não era verdade.
   - (b) declarado em Limites (1).
   - (c) declarado em Limites (2).
4. **Delta `2f8d0ce47..183ec450c`, REPROVADO** (4 achados, 1 bloqueante; ~6 min):
   - **bloqueante, curado**: com a pasta de conversas que existe e não se lê (`~/.claude` 000 ou 600, link quebrado,
     arquivo, `projects` 000), o `onion-attach --resume <id>` dizia «não achei», rc 5, e o `session-open <nome>` sem
     `--resume` sugeria `--new`, rc 5, e com `--new` abria. Agora o `onion-attach` propaga o rc 2 do leitor, e o
     `resolve_id` do `session-open` recusa com rc 2, inclusive para a pasta daquele repo dentro da de projetos. Com
     `--new` digitado também recusa: o `--new` só abre quando não há conversa com o nome (havendo, retoma), e ali não se
     sabe. A máquina sem `~/.claude` segue rc 5 com a dica, e `--new` abre.
   - não bloqueante, curado: a dica de sessão nova trazia `[--dir <pasta…>]` na linha do comando e falhava colada
     inteira. O comando fica sozinho na linha, e o `--dir` vai numa frase à parte.
   - não bloqueante, curado: o caminho do core com espaço saía sem citação na dica.
   - não bloqueante, curado: `projects` com permissão 400 (lista, não atravessa) dizia «não achei». O leitor confere
     agora também a travessia, rc 2.

   Curado junto, da mesma classe, achado por quem curava (não conta nos 4): um **transcrito ilegível numa pasta que se
   lê** era pulado como se não tivesse o título. Agora, sem outra conversa que case, é rc 2 («não consegui ler N
   conversa(s)»), sem `--new`; com outra que case, abre e avisa. A contagem mora no leitor (`session-transcript.sh`, modo
   `unread` e rc 6 do `by-title`), e os dois scripts a usam. O `--resume` do id ilegível também é rc 2.

## Mutantes

Cada cura tem caso e mutante na bancada, conferidos pelas famílias `session_open`, `onion_attach` e
`task_manager_kg` rodadas uma por vez pelo lease em P1. A cura (a) trouxe os casos (dir9) no `session_open` e (np3) no
`onion_attach`, com o mutante que sobe só um nível (o comportamento anterior); os mutantes de (dir7), (dir8), (np) e
(np2) voltaram a ancorar na regra nova. A cura da 4ª passada trouxe (dir10) a (dir16) no `session_open` e (np4) a (np14) no
`onion_attach`; (dir13) e (np6) colam a dica como um terminal colaria, com o core num caminho com espaço.

## Limites declarados

1. **(b) Card sem `state` no `kg.py`**: não entra em nenhum filtro de tipo de estado (o `item.list` com filtro o pula),
   enquanto um estado desconhecido cai em `backlog`. As duas leituras de «estado que não sei» divergem; o card sem
   `state` só aparece no `item.list` sem filtro.
2. **(c) `project.read` e `status.transition` do `kg.py`** seguem sem a proteção contra card sem `state` que o
   `item.read` e o `item.list` ganharam. Não exercido por caso nesta branch.
