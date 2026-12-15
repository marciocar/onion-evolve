---
branch: feat/baton-pulse-drain-offload
pr: pendente
date: 2026-12-15
reviewed_diff_sha256: 01ae27f1ecd0793685e7e8baa205a9bd8d7f6fb13b94d28ba942376cdb9b23f3
reviewed_code_sha256: 48f95e38cf9f7b78b940894a710dccc7ddb990fb6e362af50db7ada5cab34fd1
reviewed_head: 7e4edccca
findings_total: 22
findings_real: 22
findings_blocking: 3
tokens: 480007
duration_min: 24
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (general-purpose, contexto limpo, clone mktemp), 4 passadas"
nota: "1ª passada no 6e974da12 (9 reais, 2 bloqueantes); 2ª no delta das curas (3, 0); 3ª no delta do pré-PR (6, 1: a regex do id, curada pelo ID_OK do create-search-gate.py); 4ª, a final, na versão rebaseada sobre a main 25698fbdb (4, 0). Os 4 revisores do pré-PR não entram na conta: os achados deles foram curados ou viraram limite abaixo. tokens e minutos são a soma das 4 passadas medida pelo harness."
---

# Passada adversarial: `feat/baton-pulse-drain-offload`

## O que muda

O card das linhas DRENAR e OFFLOAD (SAC-1293). O pulso da batuta guarda o histórico da carga e emite DRENAR com carga
alta sustentada e a fila parada, e OFFLOAD do card `[core]` pronto mais pesado para a rota declarada. O hook de fim de
turno barra o turno que recebeu essas linhas e só relatou.

## Achados

1ª passada (6e974da12), curados no 0a9d26ffe:
- **(blocking) DRENAR falso com batidas a 30 s.** O timer do retrato e o /loop gravam no mesmo histórico, e um pico de
  1 min dava DRENAR «há 0 min». Cura: a sequência alta precisa cobrir BATON_DRAIN_MIN_S (300 s), com cada buraco
  ≤ BATON_DRAIN_GAP_S. Caso dt4.
- **(blocking) Registro que falhou cumpria o hook.** Um `tm.sh comment.add` com `is_error` cumpria o DRENAR e o OFFLOAD.
  Cura: `_i not in failed` nas barras 2, 3, 4 e 5 (a barra 2, do DESPACHAR, tinha o mesmo defeito antes deste PR).
  Casos dn1, dn2 e dn3.
- **Cláusula dos 30 min morta.** Ela some com a cura acima, e o mutante do dt2b agora morde na condição.
- **Byte não-UTF-8 desligava o DRENAR para sempre, e o load `inf` contava como carga alta.** Cura: `errors='replace'`
  e `math.isfinite`. Casos dh2 e dh2b.
- **«carga» casava em qualquer ponto da linha FALTA.** Cura: `startswith('FALTA carga ')`.

2ª passada (só o delta): sem bloqueante. Ela mediu o pulso rodado de verdade, inclusive com o timer de 10 min (o
buraco de 600 s não quebra a sequência) e com a borda exata de 299 s e 300 s, e mediu o hook contra um transcript forjado.

3ª passada (só o delta do pré-PR): um bloqueante, regressão da cura da barra 4. A regex nova recusava o id entre
aspas e os ids do ClickUp, Asana e Zoho. Cura: o id vem do `ID_OK` do `create-search-gate.py`, lido em tempo de
execução (fonte única, a mesma lição do SAC-1023); ilegível, o hook falha aberto e avisa. Casos dn6, dn6b e dn6c.

4ª passada (a final, na versão rebaseada sobre a main, com o conflito do pulso dos órfãos do SAC-1137): sem
bloqueante. Os dois lados ficaram nos 5 pontos do conflito, e o pulso rodado de verdade emite as linhas de ambos.

## Mutantes

Cada caso novo tem mutante que morde: dh1*, dh2*, dt1–dt4, dfa*, dfb, dfc, dfu, dst*, dof1–dof4, d15*, d1/d2*, o1*,
dn1–dn3. A 2ª passada conferiu o motivo da mordida dos mutantes do delta.

## Limites declarados

- O hook lê o comando, não o efeito: citar `tm.sh comment.add` e o card no texto do comando basta (v1).
- PR verde parado conta como fila parada, qualquer que seja o motivo da espera (inclusive a palavra do maestro).
- Um pid reusado faz bilhete morto do lease contar como vivo.
- O `_cycle` e as sessões de outras worktrees não são lidos na exclusão do OFFLOAD; a worktree em si é.
- O hook julga o tool_result do comando Bash inteiro: um tm.sh encadeado com um passo que falha conta como registro
  falho, e o teto anti-laço segura a repetição.
- O hook vê só o `is_error` do Bash: um tm.sh com a falha mascarada (`|| true`, `; echo`) conta como registro feito.
- O selftest fixa só que a duração mínima fica entre 30 s e 600 s; o valor 300 foi testado à mão (299 não dispara,
  300 dispara).
- O DRENAR se cumpre com SendMessage a QUALQUER sessão (v1); a v2 exige as donas dos processos de topo.
- Duas sessões gravando o histórico ao mesmo tempo podem perder uma linha.
- **Fase 2, fora deste PR:** a linha LIBERAR (a janela de drenagem nasce com prazo, e a batida depois dele cobra a
  liberação das sessões que aderiram). O core abre um card próprio para ela.
- **Lacunas de teste baixas do pré-PR, declaradas:**
  - sem caso: os ramos de erro do histórico (OSError, gravação falha, load não medido); o roubo com delta zero ou
    negativo, o /proc/stat ilegível e a borda exata de 50%; as bordas exatas de 1200 s (buraco e idade do PR);
  - sem caso: o BATON_DRAIN_LOAD inválido; o carimbo sem --self com DRAIN; o fallback /run/user do lease e o
    PermissionError do pid; a fronteira da regex do `_off_busy` no pulso (no hook ela tem caso); o card só no
    context.md; os campos `dr` e `off` do sha;
  - só por override de bancada: o caminho real da cabeça da fila (parse, cache e TTL).
- O hook lê o comando: um registro depois de `cd …&&`, `printf`, `git log --grep` ou comentário de shell ainda cumpre a
  barra 4; a v2 troca a leitura do comando por um carimbo gravado pelo próprio `tm.sh comment.add`.
- A barra 5 (OFFLOAD) aceita o mesmo que a barra 2 (`comment.add|status.transition` com o id), inclusive um grep.
- O card escalado na mesma batida não tem caso próprio fora do OFFLOAD (o dof5 cobre o despachado).
- O caminho real do pr-ready (rótulo NÃO MEDIDA com rc ≠ 0/1 e o 0600 do cache) foi medido à mão; a bancada usa o override.
- Uma rota antiga com `#` no fim da linha passa a mandar para outro endereço, sem aviso (a página diz que `#` só
  comenta a linha inteira).
- O argv `cpu_total` do DRENAR só é lido antes de o censo do SAC-1137 reusar o nome; mover o bloco mudaria o roubo sem erro.
- O id do card precisa vir literal: `comment.add "$CARD"` não é reconhecido e o hook barra até o teto de 3.
- O `_bpr` não faz `-u` de `BATON_DRAIN_*`, `BATON_PR_QUEUE_TTL` e `BATON_ORPHAN_*`: um shell com elas exportadas
  reprova a bancada (vermelho falso, nunca verde falso).
- A falha aberta do `ID_OK` se declara no stderr de um hook Stop, que a sessão pode não ver (não medido).
