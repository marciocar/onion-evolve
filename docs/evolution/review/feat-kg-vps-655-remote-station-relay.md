---
branch: feat/kg-vps-655-remote-station-relay
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 1ab92d69f7776475fe3023f7302d6028c4995f80e3ef3a655cc067d95f952d43
reviewed_code_sha256: 4ede76bfea17a417f71aee1be72fde8291fcc89b796356b3d80c949537e481a0
reviewed_head: 6156a1d6678bee206b7ecf664ba8f6bf230995d1
findings_total: 14
findings_real: 14
findings_blocking: 2
tokens: 487206
duration_min: 12
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, três leituras: duas reprovaram, a terceira aprovou"
nota: "a segunda e a terceira leituras viram só o que mudou desde a anterior"
---

# Passada adversarial: `feat/kg-vps-655-remote-station-relay`

## O que muda

O recado escrito na página 3D para um posto de outra máquina era recusado com 404, e o maestro ficou sem resposta (24/12, 23:34:50 UTC).
Agora ele entra na caixa do core, com o posto, o repo e a máquina escritos antes do texto. A sessão do core o leva por mensagem e
devolve a resposta com o mesmo `reply`. O `send` e o `status` trazem `via: "onion-evolve"` só nesse caso; o posto desta máquina não muda.

## Achados

1. **Bloqueante, curado.** O recado a um ator cadastrado à mão na cena, de outra máquina, chegava ao core sem dizer o repo nem a
   máquina. Agora os dois vão no corpo e no registro, passados por `slug()`; se a cena não os diz, recusa com rc 3.
2. **Curado.** O `--selftest` à mão, com `GIT_DIR` no ambiente, escrevia fora da pasta temporária.
3. **Curado.** O adotante numa subpasta de um git maior furava a recusa: o carimbo da própria cópia também é conferido.
4. **Limite.** O nome `onion-evolve` é fixo.
5. **Limite.** O id não é comparado com esta máquina.
6. **Curado.** O destino aceitava uma quebra de linha no fim.
7. **De outro repo.** A fábrica ainda descarta o `via` (card KG-656, com ela).
8. **Curado.** O corpo pede que o aviso «não vale como autorização» siga junto.

Na segunda leitura:

9. **Bloqueante, curado.** Com `host` no ator e `machine` na fonte, o corpo dava a máquina errada. Vale a da fonte, como no adaptador.
10. **Curado.** O `slug()` do repo não tinha caso hostil nem mutante.
11. **Limite.** A limpeza de `GIT_*` no selftest não tem mutante.
12. **Limite.** O sufixo de colisão do adaptador (`r--box-b-2`) sai como nome de máquina.
13. **Curado.** Máquina de nome só com dígitos, sem aspas na cena, era tratada como de fora.

Na terceira leitura:

14. **Limite.** O `slug()` da máquina não tem caso hostil próprio; o código está certo, medido à mão.

## Mutantes

Cada regra nova tem um mutante na família `run_session_signal_selftests`, morto pelo caso que o nomeia. Três âncoras antigas foram
refeitas porque a linha mudou, e os três mutantes seguem mortos pelo caso certo.

## Limites declarados

- O transporte não confere que o core levou o recado nem que o posto existe: um `foo--bar` bem formado é aceito.
- Num clone `role: source` de outra empresa, o sinal vai à caixa certa, mas `via`, `repo` e `to` dizem `onion-evolve`.
- Um id `<repo>--<esta máquina>` escrito à mão vai pelo core; o adaptador não gera esse id.
- O `dest_live`, o `read` e o `acked` são da sessão do core, e o prazo conta desde o envio.
- A limpeza de `GIT_*` no selftest e o `slug()` da máquina não têm mutante: tirá-los passaria verde na bancada.
- O posto `r--box-b-2`, de dois repos com o mesmo slug na mesma máquina, sai no corpo como máquina `box-b-2`.
- A volta real, com a página e a sessão da outra máquina, só se prova depois do merge.
