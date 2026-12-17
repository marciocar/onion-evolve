---
branch: fix/session-open-user-home
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: 26052366d754c0f8c79910b01ec08c08486cc8a0a82e444706529d2389181489
reviewed_code_sha256: 708ff79748d13aa0e9c55c6c07da3c4790829717e25fc773529078e263fb0236
reviewed_head: 9d2a44397cfd4ea30bf0df14af139b49ad1bf827
findings_total: 23
findings_real: 23
findings_blocking: 7
tokens: 0
duration_min: 41
findings_fixed: 17
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagentes general-purpose só leitura, em cópia mktemp, com mandato de refutar e reprovar na dúvida; sete passadas, a 5ª e a 6ª do mesmo revisor"
nota: "Contagens da 1ª à 3ª passada reconstruídas dos corpos de commit da branch (1da5511e8, 607ccaf93) e do relato da sessão coordenadora, e as da 4ª do relato dela; os relatórios dos revisores ficam com ela. tokens = 0: não medido. duration_min = 41 é a 4ª (~6), a 5ª (23) e a 6ª (12); as três primeiras não foram medidas."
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
   `unread` e rc 6 do `by-title`), e os dois scripts a usam. O `--resume` do id ilegível
   também é rc 2, salvo no `session-open` com `--dir` (Limites, 3).
5. **Delta `69b3a1f45..b1f026a70`, REPROVADO** (5 achados, 2 bloqueantes; 23 min), os dois por texto que afirmava mais do
   que o código faz, com o comportamento igual ao anterior ao delta:
   - **bloqueante, curado no texto**: o `session-open --resume <id> --dir <pasta>` abre com a conversa ilegível, e a
     recusa sem `--dir` mandava «passe --dir» sem dizer que ele pula a leitura. É escape declarado (Limites, 3): a
     recusa agora manda conferir a permissão e diz o que o `--dir` faz.
   - **bloqueante, curado**: com o registro de posse ambíguo e a conversa ilegível, a mensagem dizia que a conversa não
     existia. Agora diz que não a achou entre as que consegue ler. O rc 2 já estava certo.
   - três não bloqueantes, declarados em Limites (4 a 6).

   A direção foi parar de alargar: a cada passada, uma permissão mais rara. A pasta do
   usuário logado e o `--dir` passam desde a 1ª; a máquina nova, sem `~/.claude`, desde a cura (a), depois da 3ª.
6. **Delta `b1f026a70..acac4314a`, só texto: REPROVADO por uma frase deste resíduo** (3 achados, 1 bloqueante; 12 min), a
   que dizia «passa desde a 1ª» também da máquina nova. Corrigida aqui; o revisor aprovou com essa correção, sem outra
   passada. Não bloqueante corrigido: o limite 5 falava do `--dir` na main, onde ele não existe. Não bloqueante
   declarado: o cabeçalho do `session-open` diz que o transcript «não se lê» com `--resume` e `--dir`; o exato é que a
   leitura não se CONFERE (com outra sessão viva, o aviso de cópia ainda o lê).

7. **Delta `acac4314a..9d2a44397`, APROVADO** (0 achados; ~1 min, ~90 mil tokens, revisor novo): o rebase sobre a
   `c91877f33` não mudou linha nenhuma de código, e o nó do grafo ganhou o `provenance.method`, conferido contra a
   ordem digitada pelo maestro.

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
3. **`session-open --resume <id> --dir <pasta>` não lê o transcript**, e a sessão parada que o harness lista pelo nome
   também abre sem essa leitura: nos dois casos o id já é conhecido, e quem responde pela conversa ilegível é o
   `claude --resume`. O `onion-attach` confere e recusa.
4. **Conversa ilegível de OUTRO projeto**, sem conversa do repo pedido: o `onion-attach` sem `--dir` dá rc 2, porque
   procura o título em todas as pastas. A saída é o `--dir` ou o `session-open --new`; a mensagem não os cita.
5. **Pasta `subagents` ilegível de outro projeto**: o `onion-attach` dá rc 2 também com `--dir`. Sem `--dir`, já era assim na
   main.
6. O ramo «erro de leitura» do leitor (o `grep` que falha no meio) não tem caso na bancada.
