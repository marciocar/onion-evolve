---
branch: feat/two-machines-scene
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 6f7baf8556583cd9f8e8675ffee419d766e35be49470a8fac43685cf05b8a6b2
reviewed_code_sha256: 7b2d8dd0da80396f4d9591e89dd18f1ec331569e227ebe0f512ef8a4b0c5410b
reviewed_head: af702198c98b5031e906d20d686321d589be9b1d
findings_total: 24
findings_real: 24
findings_blocking: 17
tokens: 609085
duration_min: 37
findings_fixed: 22
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "três refutadores isolados no notebook, só leitura: identidade dos postos (3 leituras), idade e leitura (4), segurança do envio (3); um quarto leu o commit final e a cura dele na VPS (2)"
nota: "dos três do notebook conto só os bloqueantes: 17 relatados, 16 distintos; tokens só dos três; minutos dos quatro, o quarto aproximado"
---

# Passada adversarial: `feat/two-machines-scene`

## O que muda

- A cena mostra sessões de mais de uma máquina, cada uma no seu posto, com a idade da fonte dela.
- O notebook manda à VPS um retrato mínimo (repositório, classe, minutos parada) por SSH de saída, com chave presa a um
  recebedor. Nada se instala sozinho: chave, recebedor e agendador são atos do maestro, com ensaio e desfazer.

## Achados

Por revisor, bloqueantes em cada leitura, todos curados com caso e mutante:

1. Identidade dos postos: 4, 2, 0. Entre eles, `machine` com hífen dobrado e membros de mesmo slug.
2. Idade e leitura: 5, 2, 0, 0. Entre eles, o relógio adiantado, que também veio de outro revisor.
3. Segurança do envio: 3, 1, 0. Entre eles, o instalador que apagaria o `~/.ssh/config`.

4. Commit final, na VPS: 1 bloqueio e 5 não bloqueantes, todos curados, e a cura foi relida e aprovada em af702198.
   - Bloqueio: `--port 99999` gravava o `~/.ssh/config` antes de o ssh aceitar o arquivo, e todo ssh da máquina parava.
     Agora a porta vai de 1 a 65535 e o ssh lê uma cópia antes da troca.
   - A chave de outra origem com o mesmo nome era adotada e apagada; meia chave dizia «chave criada»; o apelido com `=`
     passava; dois mutantes do recebedor sobreviviam; a KB dizia que o transporte ainda viria.

## Mutantes

Guarda completa no notebook, na árvore 48abe2168ee5: rc 0 em 1601 s, 5805 verificações certas, 0 falhas, 0 pulos.
O rebase sobre a main não mudou nenhuma linha do código. Depois dela veio só a cura do quarto revisor, com 3 casos e 7
mutantes novos, conferidos na VPS; a porta e o arquivo recusado foram provados também com o ssh de verdade.

## Limites declarados

- A recusa do recado ambíguo só vale quando os dois repositórios de mesmo slug são membros (hoje, nenhum caso).
- A cópia do `~/.ssh/config` é a da primeira vez e pode ficar velha.
- Linha local descartada, porque a máquina tem fonte própria, não é contada.
- Hostname diferente do `machine` declarado vira posto à parte.
- Retrato com hora futura, parado no disco, volta a valer quando o relógio local a alcança (KG-vps-480); o recebedor
  recusa essa hora na entrada.
- Não medido: sshd, useradd e as três provas contra um servidor real. A bancada usa falsificações.
- Se sobrar meia chave no notebook, o desfazer para e pede para tirá-la à mão antes de repetir.
- Um `Host` com `onion-pulse` só no comentário da linha também é recusado.
- Nenhuma cena em uso declara `machine` antes de a página 2D da fábrica entrar.
