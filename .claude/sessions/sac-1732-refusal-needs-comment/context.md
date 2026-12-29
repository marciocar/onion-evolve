# SAC-1732: a recusa com prazo volta a exigir o motivo no card

Por quê: `baton-pulse.sh --refuse <card>` sozinho deixava o turno acabar, e o motivo não chegava ao card.
Resultado: cada card recusado no turno pede também o comentário nele. Sem o comentário, o fim de turno é barrado e a
mensagem dá o comando que falta. Vale para o DESPACHAR, a escada e o OFFLOAD.
Continua igual: comentário no card sem recusa, agente aberto (DESPACHAR), mensagem à par e sessão aberta (escada).
Limites: comentário de outro card que cite este id no texto conta; rodar o pulso de novo depois da recusa regrava o
carimbo sem o card, e aí a barra não o cobra.

## 📋 Phase-Subtask Mapping

| fase | título | subtarefa |
|---|---|---|
| 1 | Recusa só fecha o turno com o motivo no card | SAC-1732 |
