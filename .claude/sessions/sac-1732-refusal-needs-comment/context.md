# SAC-1732: a recusa com prazo volta a exigir o motivo no card

Por quê: `baton-pulse.sh --refuse <card>` sozinho deixava o turno acabar, e o motivo não chegava ao card.
Resultado: toda recusa gravada pela sessão no turno pede o comentário no próprio card, haja ou não agente aberto e esteja
ou não o card no carimbo do pulso. Sem ele, o fim de turno é barrado e a mensagem dá o comando que falta.
Continua igual, sem recusa: comentário no card, agente aberto (DESPACHAR), mensagem à par e sessão aberta (escada).
Nó do grafo (D_ADV) não é card: a recusa basta. O ID_OK também aceita esse id, então a separação é pela forma do id.

Limites declarados:
- Conta o comentário de outro card que cite o id recusado no mesmo comando.
- Conta o texto só citado que imita o comando, como um heredoc que grava um arquivo.
- Não conta o id montado no laço (`SAC-$n`) nem o lido de arquivo.
- Não conta o comentário feito num comando que termina com rc 1, mesmo que ele tenha sido gravado.
- Não conta o comentário feito por dentro de um script próprio: o comando não mostra o `tm.sh` nem o id.
- Id errado no `--refuse` também é cobrado, e o comentário pedido falha porque o card não existe.
- Não vê o comentário feito por subagente nem o feito antes do último prompt; a barra solta no teto anti-laço.

## 📋 Phase-Subtask Mapping

| fase | título | subtarefa |
|---|---|---|
| 1 | Recusa só fecha o turno com o motivo no card | KG-vps-943 |
