---
branch: fix/kg-62-local-card-origin-id
pr: pendente
date: 2026-12-18
reviewed_diff_sha256: a8487a2308f42a37240c1d09760f38c4be27641e55583d0c7662cf35aaf73d01
reviewed_code_sha256: 787e97a966d25dd20d7e9a70bf52ef3a758f3f1d84d8fbaae71cdaeefd4bad13
reviewed_head: 042049795
findings_total: 13
findings_real: 13
findings_blocking: 1
tokens: 215000
duration_min: 5
findings_fixed: 2
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (agente novo, só leitura em mktemp, default REPROVADO), 2 rodadas
nota: "Rodada 1 (head 3c736af15): 1 blocking + 8 limites. Rodada 2 (delta, head 042049795): bloqueio curado, sem regressão; o blocking dela (card-node.py) é o defeito já decidido para o KG-63 e entra como limite; +3 limites. Uma 1ª tentativa da rodada 1 travou esperando aviso de fundo e foi parada sem veredito. tokens somam as duas rodadas válidas; duration_min é a rodada 2."
---

# Passada adversarial: `fix/kg-62-local-card-origin-id`

## O que muda

O card local do fallback de cota nasce `KG-<origem>-<n>` (`KG-vps-3`, `KG-nb-3`), com a origem lida de
`TM_LOCAL_ORIGIN` ou do arquivo `origin` da pasta tm-local; sem rótulo, ou com rótulo inválido ou ilegível, nasce
`KG-<n>` com aviso e nunca se perde. O antigo `KG-<n>` se lê, se move e se comenta também pelo alias
`KG-<origem>-<n>`, o `sync` troca as duas formas pelo id remoto, e operar num card já enviado manda citar o id remoto.
Código da sessão do notebook (3c736af15) mais a cura da rodada 1 feita na VPS (042049795).

## Achados

1. (blocking, curado em 042049795) O `comment.add` pulava o alias e o aviso. Cenário medido: origem `vps` e card
   antigo `KG-2` pendente; `comment.add KG-vps-2` saía rc 2 («id de issue inválido»), pendente e depois do sync, e
   `comment.add KG-2` depois do sync não dava o aviso «cite o id remoto» que o README promete. Cura: `canon` e aviso
   em `comment()`; a bancada ganha o comentário pelo alias no caso `alias` e pelo id local no caso `cite`.
2. (non-blocking, curado) O README dava o caminho fixo `~/.local/state/onion/tm-local/origin`; passa a dar o do
   `XDG_STATE_HOME` e o da pasta-mãe de `TM_LOCAL_ROOT`.
3. Os demais 11 achados são limites (abaixo). Atacados sem defeito: 10 conteúdos ruins no arquivo `origin` (vazio,
   binário, espaço, maiúsculas, mais de 8 letras, uma letra, diretório, permissão negada, duas linhas,
   `TM_LOCAL_ORIGIN` inválido), todos rc 0 com `KG-<n>` e aviso; `REF_RE` não casa dentro de palavras; `KG-3` e
   `KG-vps-3` não coexistem (numeração única por armazém); o comentário pelo alias funciona por texto, `-`, e
   `--body-file`.

## Mutantes

Bancada `task-manager-quota-fallback` no head 042049795, na VPS: 26/26 casos verdes, 48/48 mutantes mordem, cópia
limpa verde. Os dois novos: «comentário sem alias» (o caso `alias` pega com «Entity not found») e «comentário sem
aviso de citar o remoto» (o caso `cite` pega).

## Limites declarados

- **card-node.py só casa `KG-<n>` (KG-63):** com o arquivo `origin` gravado, o card da queda por cota que sobe perde
  o nó do grafo e as arestas (`LOCAL_RE` e o node_id `KG_nb_3` × `KG_NB_3`). Decisão do core: a cura vai no KG-63
  (outro PR), e o rollout do arquivo `origin` («vps»/«nb») só depois do merge dele. Sem o arquivo o id segue
  `KG-<n>` e o defeito não dispara (controle medido pelo refutador).
- O recibo da completa importado do notebook cobre o head 3c736af15, não o 042049795; neste head rodaram a bancada
  focada e as 59 famílias afetadas do pre-commit.
- O alias vale só para o rótulo atual da máquina; trocar o rótulo deixa sem tradução as citações feitas pelo alias
  antigo.
- A bancada simula as duas máquinas como dois rótulos num armazém só; as entradas ilegíveis do arquivo origin foram
  medidas fora da bancada.
- `root()` da bancada não filtra o arquivo origin.
- `KG_KEY_ORIGIN` é variável interna do fallback; definida à mão, muda a forma do id no provider kg puro.
- O campo `format` do `id.validate` não cita a forma com origem.
- O arquivo origin é confiado ao operador da máquina; não há teto de leitura nem limpeza do eco do rótulo inválido.
- O aviso pós-sync pelo alias cita a forma canônica antiga (`KG-1`), não o `KG-nb-1` digitado.
- Com `TM_LOCAL_ROOT` terminado em `/`, o `origin` é lido de dentro da pasta em vez da pasta-mãe.
- Leitura cruzada do card local entre máquinas: próxima fatia (nomeada no README).
