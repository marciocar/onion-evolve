---
branch: fix/trust-internal-service-to-standalone-1037
pr: pendente
date: 2026-12-09
reviewed_diff_sha256: 648df97ff9a8b84b3c51f2c3314108bd7ca7d73d7f86d68edcbd69d4c2dcfa4f
reviewed_code_sha256: 695dc1932bfea61656438c9dbfec794d3e0cf2ec132f5dc0eb4f34fc04dc29df
reviewed_head: a07919e54
findings_total: 22
findings_real: 20
findings_blocking: 2
tokens: 713335
duration_min: 15
findings_fixed: 16
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado só leitura (general-purpose, mktemp), 5 passadas, lentes maquinaria e «o artefato mente?»
nota: "6 passadas (a 6ª, no head a07919e54, revisou o delta da cura de CI: here-string no lugar de printf|grep -q, APROVADO; heads anteriores 0ed61b1dc, e53c6ed7a, 8554eee29, bc3a5acb2, 760367d61); a 5ª rodou duas vezes (a 1ª saiu sem texto final por 69 min e ficou fora da soma de duração e de tokens). real = 21 menos 2 não verificáveis. PR é CATRACA (members.yaml): merge só com «pode rodar» do maestro."
---

# Passada adversarial: `fix/trust-internal-service-to-standalone-1037`

## O que muda

SAC-1037 (POC da central de conversa, SAC-947). O `trust-topology-check.sh` ganha a regra do serviço interno: um
emissor `standalone` + `kind: method` + `class: internal` faz relay/advise para um `standalone` (nunca porta nem
fonte) quando os dois lados declaram: o destino é EXTRA na lista `a2a.sends_to` do emissor (o 1º elemento é o
receptor principal) e o emissor está em `trust.can_receive_from` do destino. O par se lê pelo PyYAML com a régua do
loader do validador. `members-validate.sh` aceita `sends_to` em lista (extras só sob a mesma regra), e o
`a2a-doctor.sh` usa o 1º elemento como receptor default. O `members.yaml` declara vigia → central nos dois lados.

## Achados

Passada 1 (head 0ed61b1dc):
- M1 BLOCKING (curado): o awk linha a linha lia `sends_to`/`can_receive_from` dentro de uma string YAML de várias
  linhas e dava AUTORIZADO falso com o validador verde. Cura: a regra nova lê o par pelo PyYAML. A metade antiga
  (o `id_in_list` dos ramos hub↔hub, correct e downstream) ficou fora do diff → SAC-1042.
- M2 NON-BLOCKING (curado): o gate aceitava porta, escalar e standalone na 1ª posição, que o validador recusa.
  Agora a régua é a mesma.
- M3 NON-BLOCKING (curado pela leitura PyYAML): lista em bloco ou quebrada em linhas era recusada pelo gate.
- L1, L2, L3 NON-BLOCKING (curados): comentário «cai no bloqueio abaixo» que não caía; «a mesma regra» que não era;
  comentário «fala só com o core» no vigia; mensagem «tem de ser standalone (role 'standalone')»; a ajuda do doctor.

Passada 2 (head e53c6ed7a), sem BLOCKING:
- N1 (curado): o gate aceitava chave repetida, id repetido e merge key que o validador recusa.
- N2 (curado): o `err` (sem PyYAML) saía rc 2 sem log e mudava o rc de pares laterais comuns; agora cai no bloqueio
  standalone, rc 1 e logado.
- N3 (curado): o mutante do correct trocava 4 linhas; agora todo mutante precisa trocar exatamente uma.
- N4 (curado no gate): âncora/alias. No validador, vai para o SAC-1042.
- N5 (curado): emissor igual ao destino virava os dois lados num só (gate e validador).
- N6 (fora do escopo, ramos antigos) → SAC-1042.

Passada 3 (delta do 8554eee29), sem BLOCKING: dois textos mentiam («a régua do validador» com âncora, que ele não
recusa; «nunca julga o que o validador reprova», com o extra igual ao membro) e a mensagem de id ausente só pegava
dois ausentes. Os três foram curados no bc3a5acb2.

Passada 4 (delta do bc3a5acb2): 1 BLOCKING (curado no 760367d61). O ISV_NOTE não era inicializado, e um valor no
ambiente com | e quebra de linha forjava linha no trust-log em todo bloqueio standalone. A mensagem de id ausente
também foi curada. Um terceiro item (o que o comentário atribui ao validador) não era verificável pela pasta.

Passada 5 (delta do 760367d61), sem BLOCKING, rodada duas vezes: nenhuma variável de ambiente chega ao log nem muda o
veredito. Um mutante sem a inicialização grava as linhas injetadas, e o final não grava. Os NON-BLOCKING ficam como
limites: o id não-texto de um membro alheio derruba a rota (fail-closed, coerente com o validador, que também o
reprova); falta catraca para o ISV=ok exportado num par de dois standalone; o id entre aspas no awk é antigo (SAC-1042).

## Mutantes

trust_topology (41/41): 8 mutantes, cada um troca exatamente uma linha e vira AUTORIZADO num caso que o original
bloqueia: sem kind method, sem class internal, sem destino standalone, porta aceita, correct aceito, sem sends_to, sem
can_receive_from, extra incluindo o principal. O caso da injeção do ISV_NOTE pega o mutante sem a inicialização
(medido pelo refutador da 5ª passada: o mutante grava 2 linhas injetadas, o final 0). As variantes de chave repetida, id repetido e âncora davam rc 0 no
script do commit e53c6ed7a e dão rc 1 agora (medido). federation_a2a (133/133): 2 mutantes no validador
(can_receive_from do extra, class internal).

## Limites declarados

- (6ª passada, non-blocking) Nos dois casos novos da bancada, o `.` de `svc-nosend.a2a.sends_to` é regex e casa qualquer caractere. O resto da frase fixa segue exigido; `grep -qF` deixaria literal. Não muda o resultado em relação ao head revisado antes.

- O `id_in_list` (awk) dos ramos antigos segue lendo campo dentro de string de várias linhas: SAC-1042.
- O validador ainda aceita âncora/alias no registro (o gate do serviço interno recusa): SAC-1042.
- A regra exige `python3` + PyYAML no ambiente do gate; sem eles o vigia segue bloqueado (fail-closed, logado).
- As cópias vendorizadas do `a2a-doctor.sh` (messaging, central, o gate pinado em /usr/local/lib/onion-core-gate)
  dariam o texto da lista como receptor default só ao vigia sem `--receiver`; diagnóstico, não produção.
- Produção: a fila da onion-central usa o gate do checkout ~/onion-evolve (ao vivo); as outras 3 unidades usam o gate
  pinado. Re-pinar é ato de deploy do maestro.
- Um id não-texto de qualquer membro derruba a rota do serviço interno (fail-closed); o validador o reprova antes.
- Sem catraca para `ISV=ok` exportado num par de dois standalone (o `read` sobrescreve; coberto só pelo refutador).
- Este PR é catraca (members.yaml): o merge é do maestro.
