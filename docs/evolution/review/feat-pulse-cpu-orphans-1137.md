---
branch: feat/pulse-cpu-orphans-1137
pr: pendente
date: 2026-12-15
reviewed_diff_sha256: 64964b9d0daae541c46e327817f9093a6240e2ecbc43b754feded08e2cedf24b
reviewed_code_sha256: b313325330ac273df141868ac67f2670ad308a28176b3f9d7920a46b25a772d9
reviewed_head: c3620ade260aaf27402a63de50a4807c76376eb0
findings_total: 13
findings_real: 10
findings_blocking: 0
tokens: 180418
duration_min: 11
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (agente general-purpose, só leitura, cópia mktemp refut-1137 do head c3620ade2)
nota: "Pré-voo verde no head antes da passada (475 casos, carimbo --stamped rc 0). Antes dela, quatro revisores do pré-PR acharam o órfão sem idade que saía «0 pesados», a sessão viva sem pid que sumia da CPU, o /tmp contado dentro da janela e o sha que oscilava com a contagem parcial; tudo curado no c3620ade2, com caso e mutante. A passada isolada não rodou a bancada (o sandbox dela negou criar .git) e compensou rodando o censo extraído contra a fixture BP_CP: os números bateram."
---

# Passada adversarial: `feat/pulse-cpu-orphans-1137`

## O que muda

O pulso da batuta (`.claude/validation/baton-pulse.sh`, nível 0) passa a medir três coisas (SAC-1137). A CPU por sessão
dona vem de duas fotos de `/proc` numa janela de 10 s, por um censo em fundo sob `timeout`, com o delta de cada processo
atribuído ao ancestral que é sessão viva. Os órfãos têm pai 1 ou systemd; o pesado se julga pela subárvore e soma na dona
pelo cwd. O terceiro número são os diretórios `/tmp/tmp.*` acumulados. Saem as linhas `cpu`, `proc_orphan` e `tmp_acc`
no `--tsv` (o cabeçalho não muda), uma seção em «Carga» e o aviso no `--quiet`. A cura sai como texto, e a medida que
falha vira lacuna.

## Achados

Os 13 achados são todos LIMITE; nenhum faz a medida mentir em silêncio no caminho normal.

1. Corrida na 1ª foto: o filho colhido entre a leitura do pai e a dele entra com a vida inteira (reproduzido com
   fixture: 6000%). Pode dar um ORPHAN_HEAVY falso numa batida. O aviso de soma acima da capacidade só pega o total.
2. A CPU do decide-census e do `claude agents --json`, que rodam junto da janela, soma na sessão que roda a batida.
   Só o censo e o `timeout` saem da conta.
3. O tempo por processo inclui o roubo do provedor (steal), medido entre 446% e 494% na VPS. Por isso «total X% de
   800%» engana numa máquina com steal alto.
4. Daemon legítimo fora da lista (servidor do VS Code, `serve-proto.mjs`) conta como órfão e pode virar pesado.
5. O passo longo com nohup, que a guarda da casa manda usar, fica com pai 1 e acorda a batida enquanto dura; não há
   forma de calar.
6. O cp7 usa o `$PPID` da bancada como sessão viva sem pid no censo; se esse pai morrer, o caso cai por engano
   (hipótese).
7. A folga do cp6 é de menos de 1 s entre o teto interno (3 s) e o externo (4 s); sob carga, a partida pode trocar o
   motivo e o grep falha (hipótese).
8. Sem mutante: a chave `po` do sha, o `SELF`, a seção «Carga», o rc 124 e o rc ≠ 0 do censo, a ordem do cwd mais
   longo e o corte de « (deleted)».
9. Doc: o Procedimento do `baton.md` não manda avisar a dona pelo soquete (só o item novo diz); o `baton.md` omite o
   uid 0; o cabeçalho omite o `(sd-pam)`.
10. Morto por SIGKILL (o `restart-drain.sh` usa `subprocess.run(timeout=120)`), o pulso deixa o censo vivo até 40 s.
    Nos caminhos rápidos (`BATON_DECIDE_TSV`), a janela soma até 10 s de parede.
11. No `--tsv`, a coluna `queue` leva a % de CPU e `idle_min` leva a idade do órfão: sentido novo em coluna antiga.
12. A lacuna «sessão viva sem pid» diz que a CPU dela está «fora das sessões», mas o órfão dela, pelo cwd, soma nela.
13. `BATON_ORPHAN_CPU_PCT=nan` ou negativo cala os pesados sem lacuna.

## Mutantes

São 14 casos novos na família `baton_pulse`, cada um com o seu mutante reprovando (`_bpcase`):
- cp1, cp1b, cp1c e cp1d: o desconto do filho colhido, a atribuição pela árvore, a recursão do neto e o pid reusado;
- cp2, cp2b e cp2c: a regra do órfão, o pesado pela subárvore e o pai systemd;
- cp3: os diretórios do `/tmp`;
- cp4 e cp6: a lacuna de `/proc` ilegível e o teto interno;
- cp6b: o `/tmp` PARTIAL;
- cp7 e cp7b: o órfão sem idade e a sessão sem pid;
- cp5: o `--quiet` acordado.

A família passou com 324 ✓, 0 falhas e 0 pulados no c3620ade2. O pré-voo passou com 475 casos.

## Limites declarados

Os 13 achados acima seguem como limites, sem cura neste PR. A cura de qualquer um muda o código e exige repetir o
pré-voo, que nesta máquina passou de uma hora por espera de carga. Eles vão para o card de seguimento
SAC-1279. Fora do escopo, e já com card próprio: a bancada deixa linhas de sessões de 4 s no
`.claude/session-lifecycle.jsonl` rastreado (SAC-1278). O cuidado com os timeouts externos do censo, rc 124, segue sem
caso determinístico, porque o teto interno vence antes.
