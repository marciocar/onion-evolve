---
branch: feat/kg-vps-543-session-waiting
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: adf853f94df462077e4d8c7ce9bfa366bd979407dde95419cf29fac5f785f2d1
reviewed_code_sha256: b497a40135a741590e147448cb299ca368a61af6bcb0ab4f0187228c49cbecb4
reviewed_head: 8f918f810c924323d3942da52c5b4d7a9548cd6e
findings_total: 36
findings_real: 35
findings_blocking: 6
tokens: 1072809
duration_min: 57
findings_fixed: 34
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "cinco subagentes de contexto isolado (717295fc7, fe7a2bdc9, 480491d31, 063f4a06c, e o quinto só no caso (y3m): a3e86272e reprovada, 8df391e39 aprovada); e um leitor novo só do delta, 8f918f810, aprovado"
nota: "Contagem: cada achado numerado e cada mutante vivo contam um. Tokens somados dos transcritos das quatro leituras: entrada, escrita de cache e saída, sem a leitura de cache. Depois de 063f4a06c só mudou texto (docstring, guia e este arquivo), lido pelo core e não por leitor isolado.. A leitura do delta cobriu dois ramos: metade dos tokens e dos minutos em cada um"
---

# Passada adversarial: `feat/kg-vps-543-session-waiting`

## O que muda

O `/api/state` da cena ganha o bloco `calls`: as perguntas, os PRs e as sessões que esperam o maestro, cada fonte com
estado e idade. O hook `session-waiting.sh` grava, por sessão, desde quando e por que ela espera, sem texto nenhum.

## Achados

| Leitura | Commit lido | Veredito | Bloqueantes | Outros | Minutos |
|---|---|---|---|---|---|
| 1ª | 717295fc7 | reprovado | 2 | 7 | 20 |
| 2ª | fe7a2bdc9 | reprovado | 1 | 6, e 8 mutantes vivos | 7 |
| 3ª | 480491d31 | aprovado | 0 | 6 mutantes vivos e a ressalva do `resume` | 15 |
| 4ª, só a diferença | 063f4a06c | reprovado, salvo se virar limite com o texto certo | 1 | 1 | 5 |

**Bloqueantes, curados com caso e mutante**

- **B1.** A pasta de perguntas sem leitura ou sem execução saía `measured` com zero item. Hoje é `unmeasured`.
- **B2.** O `--calls` apontando para uma pasta deixava um descritor aberto por pedido (de 4 para 24 em 20 leituras).
- **B3.** Um nome de sessão com surrogate solto fechava a conexão do `/api/state` no `--operator`. Hoje o texto de fora é
  higienizado, e o servidor tem duas redes: escape ASCII e 500 com JSON curto.

**Não bloqueantes da 1ª leitura, tratados até a 2ª:** censo sem outro repo e `actor` desconhecido degradam; as perguntas
têm cache de 2,5 s; a idade saiu do motivo; o repo repetido conta uma vez; a hora do PR sai arredondada na visão pública; e
o guia diz que o `--operator` só rege o `calls`.

**Não bloqueantes da 2ª leitura, tratados até a 3ª:** `Interrupt` registrado como síncrono; o `Stop` sem agente apaga a
espera de subagente; `idle` com registro de permissão ou pergunta degrada; o `claude` pendurado tem teto e cai com o grupo;
disco cheio não deixa registro velho; a ordem da lista não muda a revisão. Os 8 mutantes vivos ganharam caso.

**Da 3ª leitura, tratados em 063f4a06c, que a 4ª leu:** os 6 mutantes vivos, na tabela abaixo, e o
`SessionStart` com `source: resume`, que apagava a espera de subagente e deixava a fonte `measured` e vazia. Agora só sai a
espera da conversa principal. Este é o achado fora de `findings_real`: não foi medido se um subagente sobrevive ao `resume`.

**Da 4ª leitura:** depois de um `resume`, com a lista em `waiting`, a espera velha de um subagente empresta o motivo e a hora à
pergunta nova. O item aparece, e nenhum «nada espera você» falso saiu em 42 sequências. O core aceitou como limite: apagar a
espera poderia esconder um subagente vivo, que é o erro mais caro. O texto do hook, do guia e daqui dizia `degraded` sem
essa exceção, e foi corrigido.

### Depois das quatro leituras: o caso (y3m)

- **A bancada do notebook reprovou o (y3m)** no andar da pilha. O mutante sem a captura do arquivo que sumiu passou a
  cair na rede geral do `do_GET`, que também responde 500, e o caso só olhava o código. Cura: o caso compara o corpo.
- **A 5ª leitura reprovou essa cura**: com o servidor mudo, o `cat` do corpo abortava a família em vez de reprovar o
  caso. Cura: servidor mudo vira reprovação. Releitura da linha curada: aprovada, com os dois cenários rodados.

## Mutantes

| Vivo na 3ª leitura | Caso que o mata |
|---|---|
| o 500 leva o texto da exceção, ou a cena | `server-500`; `server-fails` cobre o motivo da projeção |
| a leitura que falha mantém a lista anterior como boa | `session-cache-fail` |
| leituras simultâneas do `claude` | `session-cache-one` |
| `SESSIONS_KEEP` em 2000 s | `session-cache-keep` |
| hora da leitura contada do fim | `session-cache-start` |
| `SESSIONS_WAIT` em 4 s | `session-cache-wait` |

- **3ª leitura, em 480491d31:** `calls` com 62 de 62 casos e 90 de 90 mutantes mortos. `session_waiting` e `scene_sources`
  ficaram incompletas, sem falha até o corte.
- **Depois da cura, só o que foi mexido:** 16 casos do `calls` e 4 do hook verdes; 26 mutantes do `calls` e 10 do hook mortos.
- **Defeito da bancada achado no caminho e curado:** o caso reescrevia o `claude` de mentira durante uma leitura e quebrava
  com «Text file busy», uma vez. Depois da troca atômica, `session-cache-old` passou 5 de 5.

## Limites declarados

- O servidor que morre durante uma leitura pendurada deixa aquele `claude` vivo.
- A espera nova pode aparecer só uma consulta depois, porque a lista é lida em segundo plano.
- A espera de subagente fica até o próximo `Stop` sem agente, mesmo que ele tenha morrido: `degraded` com a lista em `idle`
  ou `busy`; em `waiting`, item com o motivo e a hora da espera mais antiga.
- O hook levou até 2,92 s com a máquina em carga 20; o teto é 3 s, e além dele o evento se perde.
- **Não medido:** a bancada e o lint inteiros; o `kc-e2e` como está escrito; o hook disparado por uma sessão real nas
  leituras; o texto real de `waitingFor` numa permissão; se o Claude Code grava sozinho um nome com surrogate solto.

## Leitura do delta depois da completa do topo

A completa no notebook (`8e0852f36`) reprovou o caso (a) da `selector_per_file`: o comentário do hook citava
`scene_calls.py`, e por isso a `session_waiting` entrava em toda mudança de resíduo. A cura é só no comentário. Um leitor
isolado novo leu a diferença `8df391e39..8f918f810` e aprovou: 52 famílias, só a `session_waiting` saiu.

- LIMITE, anterior a este PR: o hook e o `scene_calls.py` rodam todas as famílias, porque `selftest-covers` conta como
  cobertura fraca. É seguro e caro.
