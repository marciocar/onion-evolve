---
branch: fix/session-open-user-home
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: 11
findings_real: 11
findings_blocking: 3
tokens: 0
duration_min: 0
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: PREENCHA
nota: "Contagens da 1ª à 3ª passada reconstruídas dos corpos de commit da branch (1da5511e8, 607ccaf93) e do relato da sessão coordenadora; os relatórios dos revisores ficam com ela. tokens e duration_min = 0: não medidos por esta sessão. reviewed_head, reviewer e elenxo_isolado ficam para o revisor do delta final (2f8d0ce47..head), porque a cura do não bloqueante (a) mudou código depois da 3ª passada."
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
     conversa», rc 5, com a dica de `--new` e do `--dir`; ancestral sem permissão ou pasta ilegível segue rc 2. Por
     isso este resíduo espera o revisor do delta final.
   - (b) declarado em Limites (1).
   - (c) declarado em Limites (2).

## Mutantes

Cada cura tem caso e mutante na bancada, conferidos pelas famílias `session_open`, `onion_attach` e
`task_manager_kg` rodadas uma por vez pelo lease em P1. A cura (a) trouxe os casos (dir9) no `session_open` e (np3) no
`onion_attach`, com o mutante que sobe só um nível (o comportamento anterior); os mutantes de (dir7), (dir8), (np) e
(np2) voltaram a ancorar na regra nova.

## Limites declarados

1. **(b) Card sem `state` no `kg.py`**: não entra em nenhum filtro de tipo de estado (o `item.list` com filtro o pula),
   enquanto um estado desconhecido cai em `backlog`. As duas leituras de «estado que não sei» divergem; o card sem
   `state` só aparece no `item.list` sem filtro.
2. **(c) `project.read` e `status.transition` do `kg.py`** seguem sem a proteção contra card sem `state` que o
   `item.read` e o `item.list` ganharam. Não exercido por caso nesta branch.
