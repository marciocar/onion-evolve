# 📱 adapter — WhatsApp pelo WAHA (`provider: waha`)

> O 1º adapter do contrato [`onion.chat/v1`](../interface.md). **Escopo:** só canais internos e com os sócios; a
> conversa com cliente final vem depois pela Cloud API oficial do WhatsApp Business, com o mesmo contrato e outro
> adapter (`D_WAHA_INTERNAL_ONLY_OFFICIAL_FOR_CUSTOMERS_1121`). O WAHA não é oficial: o número pode ser banido, e o
> contrato exige que a fila sobreviva à perda do canal.

## Onde roda

**Não no core.** O executável mora na peça de mensageria, que opera o canal e lê a chave do WAHA pela própria
unidade; o agente nunca vê a chave. Hoje a peça tem:

- **envio**: `tools/notify-partner` (código em `tools/notify/remind.py`), por apelido da lista fechada, com quem
  pediu em cada envio, teto por destino e dia com linha pending, guarda de vazamento e anexo conferido;
- **recepção**: o vigia (`watcher/`) confere o HMAC do webhook do WAHA e põe na fila durável (`queue/`) o
  `message.received` com os 5 campos na forma chat-v1 (desde o #59 da peça); a fila deduplica e tem `ack`,
  reentrega e dead-letter.

A declaração do que cada parte cumpre está em [`waha.capabilities.tsv`](waha.capabilities.tsv). A 1ª medida foi
por leitura do código em 2026-11-22 (a `origin/main` do repo da peça, conferida por `git ls-remote`); as linhas
atualizadas depois citam o PR da peça e a bancada dele, com o WAHA simulado. O core não rodou nada contra o WAHA real.

## O que falta para ficar conforme (lado da peça)

Medido com `conformance.py capabilities adapters/waha.capabilities.tsv --strict` em 2026-12-06: 15 de 17
capacidades obrigatórias implementadas (eram 3 de 17 na 1ª medida, de 2026-11-22). As últimas a fechar foram a
perda do número sem perder a fila (#104 da peça), a guarda de audiência no envio (#105) e o segredo fora da saída
(#110), conferidas como MERGED no repo da peça. O item da chave do WAHA no credstore (`LoadCredential`) não tem
linha no tsv; o estado dele não foi medido aqui (ver o [README](../README.md)).

Faltam duas:

- **Teto e ritmo** (`rule.rate_cap_pending`): o envio tem teto por dia e ritmo por conversa desde o #106, mas a
  resposta no fio (`watcher reply`) não tem nenhum dos dois.
- **Retenção** (`rule.retention`).

Na retenção, o prazo foi selado pelo maestro em 2026-12-05: **30 dias**, único,
para vínculos, quarentena, mapa reverso e backups da fila (`D_WAHA_THIRD_PARTY_RETENTION_30D_1205`). O backup
externo do `sessions/` do WAHA **segue cifrado e se mede**: a vps-ops lê só o esquema do SQLite do NOWEB, sem ler
conteúdo, e se ele guardar corpos os 30 dias valem também para o backup
(`D_WAHA_SESSIONS_BACKUP_ENCRYPTED_MEASURE_1205`). Os dois selos moram no grafo do contrato
(`docs/onion/graph/chat-channel-contract-2026-11.kg.yaml`).

## Mapeamento WAHA → contrato (o que a peça precisa ler)

| campo do contrato | de onde vem no WAHA |
|---|---|
| `provider_message_id` | o id da mensagem no evento `message` do webhook, pseudonimizado (ele leva o número) |
| `requested_at` | o carimbo da mensagem no WhatsApp (assinado no corpo), não a hora de recebimento |
| `requester.provider_id` | o remetente (no grupo, o participante; não o grupo), pseudonimizado |
| `place.id` / `place.kind` | o chat (`@g.us` = `group`, `@c.us` ou LID = `direct`); o id, pseudonimizado |
| `thread.reply_to` | a mensagem citada, quando houver |
| `audience.members` | os participantes do grupo; na conversa direta, as duas pontas |

> Os nomes exatos dos campos do WAHA não estão pinados aqui, de propósito: a versão do WAHA é da peça, e o
> mapeamento se prova na bancada dela, não nesta prosa.
