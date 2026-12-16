---
branch: chore/register-second-brain
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: bbfb09846176da4f233b625b7da9f9edffae758e6588b72ee8a4033b4b1791f8
reviewed_code_sha256: 95f1ca071d152149740c3caf14d5f5db2b5af4f857e2b050463b28057af56da3
reviewed_head: d86e49c555623aa1956f54a2018c79fb4b67bf5f
findings_total: 8
findings_real: 8
findings_blocking: 0
tokens: 173707
duration_min: 20
findings_fixed: 3
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um subagente general-purpose só leitura, em cópia mktemp, com mandato de refutar e reprovar na dúvida; três passadas (head inteiro e dois deltas)"
nota: "elenxo_isolado: true porque o revisor é um subagente separado, que não escreveu o diff. tokens = contador final do revisor nas três passadas. A família session_open não foi medida pelo revisor (lease segurou pela carga); o pré-voo do autor a rodou no ambiente do runner: 311 verdes."
---

# Passada adversarial: `chore/register-second-brain`

## O que muda

SAC-1323: o membro `second-brain-marcio` entra no registro com o pino `19304c943bcb` e adoção em 2026-12-16; remote e local_path `n/a`, endereço só na lista privada de sessões donas. KG-22: `metagamify` e `hub-operacoes-enterprise` passam a `local_path: n/a` (pastas ausentes nesta máquina; remotos seguem). O `ownership.sh` passa a ler `n/a` como pasta desconhecida, com caso e mutante na família `session_open`.

## Achados

1. **Head `4825931b3`, APROVADO** (5 limites, 0 bloqueantes). Sem vazamento do endereço privado no diff, na árvore ou nas projeções; catraca reconhece o membro pela lista privada e recusa na `origin/main`; REGRA 36 limpa; projeções em dia. Curados: o `mode: regulated` divergia do carimbo sem dizer (agora declarado); o `ownership.sh` lia `n/a` como caminho (nome de sessão «a», `who a` ambíguo).
2. **Head `6ab736844`, APROVADO** (2 limites). A cura não quebra `who`/`merge-alone`/`row` nem a paridade com a catraca. Curado: a cura ganhou caso e mutante na bancada.
3. **Head `d86e49c55` (código de `75c04565e`), APROVADO** (1 limite). O caso (g8) prova o que diz e o mutante aplica e morre.

## Mutantes

(g8) `if (lp == "n/a") lp = "";` → `if (0) lp = "";`: o membro volta a ter nome «a» e `who a` casa; o caso cai. Morto na passada 3 (medido pelo revisor) e no pré-voo do autor.

## Limites declarados

- O endereço do repo privado não está escrito, mas é inferível (nome do repo = id público; o dono no forge já aparece no registro). Repo privado: inferir não dá acesso.
- `registry-pins.sh` responde ILEGÍVEL para o membro novo: o `member-path.sh` não lê a 4ª coluna da lista privada. A cura é uma linha no mapa local, fora do repo.
- O clone privado fica fora de `onion_adopter_repos` (só lista `local_path` absoluto), como o outro membro privado já existente.
- A cura do `ownership.sh` só reconhece o literal `n/a`; `N/A` ou prosa ainda viram pasta. Nenhum membro usa essas formas hoje.
- O caso (g8) junta stderr com stdout e corta com `cut`; uma nota nova em stderr quebraria o caso por formato.
