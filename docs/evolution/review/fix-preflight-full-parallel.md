---
branch: fix/preflight-full-parallel
pr: pendente
date: 2026-12-11
reviewed_diff_sha256: e79e89531b7c013c801dfc1f2c63b60f824c0f0c05c3d0f1ef53a93db2eadce6
reviewed_code_sha256: 19b9d1830cfedcf7216d44ad80ed5fee75659458c956b966be681ef19cba28a6
reviewed_head: 13c6eb1ce
findings_total: 6
findings_real: 6
findings_blocking: 1
tokens: 377000
duration_min: 7
findings_fixed: 3
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: dois subagentes general-purpose isolados, mandato de refutar, só leitura (mktemp -d para sandbox); a 2ª passada leu o head 86e363076 e depois o delta até 13c6eb1ce
nota: "1ª passada REPROVOU: machine_slots (g), que roda o preflight-run.sh real, esperava a completa sem argumento. Curado em 86e363076. 2ª passada APROVOU 86e363076 com 3 non-blocking; (a) e (b) curados em 13c6eb1ce e o delta APROVADO. A rodada completa paralela real ficou NÃO MEDIDA: carga 24-33 na janela; será medida no fechamento do #1877, que é a rodada real."
---

# Passada adversarial: `fix/preflight-full-parallel`

## O que muda

O `ops/testing/preflight-run.sh` passa `--jobs auto` à bancada nos dois ramos da completa: a subida de vendor
(`vendor_why`, SAC-647) e o `ONION_SELFTEST_FULL=1`. Antes, os dois zeravam o `sel` e a bancada rodava serial.
Os workers pegam as vagas da máquina, cujo diretório sai do uid, e o `ONION_LOAD_LEASE_HELD` do pr-finalize
atravessa o `env -i`.

## Achados

1. **Blocking, curado.** O caso `machine_slots` (g) esperava `ARGS:` vazio na completa e reprovaria no CI. O
   seletor do pré-voo não escolhia essa família. Agora o caso exige `ARGS:--jobs auto`.
2. **Non-blocking, fora do escopo.** O seletor do pré-voo não escolhe as famílias que exercitam o script mudado.
   Virou o card SAC-1135.
3. **Non-blocking, aceito como histórico.** A nota 14 de `fix-preflight-selects-fixtures.md` diz que a completa
   segue serial. É o registro daquele PR, com carimbo próprio; editá-lo mexeria no carimbo, e a edição foi
   desfeita. A superação fica no nó novo do grafo.
4. **Non-blocking, curado.** O comentário do `_m_run` dizia que a completa não passa argumento.
5. **Non-blocking, curado.** A peça não tinha nó no grafo. Agora tem `C_PECA_COMPLETA_EM_FAIXAS_2026_12_11` em
   `docs/evolution/research/merge-accel-2026-11/merge-accel-2026-11.kg.yaml`.
6. **Non-blocking, limite.** Ver os limites abaixo: risco de vaga e de disco, e a medição de tempo do card.

## Mutantes

- (n-MUT) troca `sel=(--jobs auto)` por `sel=()` nos 2 ramos da completa. Com isso (m) e (n) voltam a `FULL`,
  e o caso reprova. A âncora confere 2 trocas.
- O `preflight-run.sh` de origin/main reprova (m) e (n), medido. Cada ramo tem um caso que morde sozinho,
  medido pelo refutador.

## Limites declarados

- A completa local com `--jobs auto` põe nproc workers disputando as vagas da máquina com outras bancadas. Uma
  família que esperar mais que o teto (1800 s) vira «SEM VAGA», um vermelho espúrio. O disco do `/tmp` também
  pesa mais que nas faixas do CI.
- O tempo do #1877 (2h20 e 5h10 serial, contra 1h28 com `--jobs auto`) é declaração do card, não medição desta
  peça.
- A rodada completa paralela desta peça ficou NÃO MEDIDA. Ela largou com carga 7,5, esperou a vaga pesada do
  lease e foi abortada quando a carga passou de 15. A carga ficou em 24-33 na janela. A medida real fica para o
  fechamento do #1877. A meta é ≤ 45 min.
- O «≤ nproc» supõe que nenhum chamador de fora use `ONION_SELFTEST_SLOT_DIR` ou `ONION_SELFTEST_MACHINE_SLOTS`,
  porque o `env -i` apaga as duas variáveis só do lado do pré-voo.
- O fan-out de 4 agentes do `/engineer:pre-pr` foi substituído pelas duas passadas do refutador isolado, por
  urgência declarada pelo core.
