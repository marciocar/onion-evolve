---
branch: feat/kg-vps-612-answer-closes-call
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 8318050d09963f14756a0ef7ab6da6cef9d87aa92ac8d1d8e35cb2ceb0e18681
reviewed_code_sha256: a9ae2ee7361a701e5ebe5164448831f6c78b29169e64515745c13ec2c441a430
reviewed_head: 8e461fc99895da2fcc4b1aa65dd45ca6252d6112
findings_total: 16
findings_real: 16
findings_blocking: 3
tokens: 683853
duration_min: 16
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "agente isolado, quatro leituras: a primeira reprovou com 3 bloqueantes; as três seguintes aprovaram"
nota: "O autor escreveu os casos do comando; os erros plantados do leitor foram escritos à parte."
---

# Passada adversarial: `feat/kg-vps-612-answer-closes-call`

## O que muda

A resposta dada na tela 3D fecha a pergunta certa com um comando, `session_signal.py answer`. O id do pedido passa a sair
de um sal gravado (0600), da chave da reserva, do texto com as opções e de quantas vezes a chave já fechou: sobrevive ao
reinício da cena e muda quando a pergunta muda. O recado escolhe; nunca vale como autorização.

## Achados

1ª leitura, no `da5a1481`, **REPROVADO**:

1. **(blocking)** A resposta a uma pergunta fechava outra, quando a mesma dona renovava a reserva com texto novo, ou
   soltava e refazia no mesmo segundo. Curado sem relógio: o id segue o conteúdo da pergunta.
2. **(blocking)** O `answer` dizia `closed: true` com a escolha perdida, porque o `release` não conferia a escrita no
   `resolved.log`. Curado: rc 2 antes de soltar a reserva. O `--takeover` tinha o mesmo defeito e foi curado junto.
3. **(blocking)** A cena pública mostrava o mesmo id da visão do operador, e ele fechava a reserva. Curado: a pública
   mostra outro id, que não fecha nada.
4. **(non-blocking)** Recado vencido era aceito; opções repetidas, com espaço duplo ou caractere invisível também. Curados.
5. **(non-blocking)** Quatro recusas sem caso que mordesse. Curado, com caso e mutante para cada uma.
6. **(non-blocking)** Hardlink do sal e pasta 0777 são aceitos sem aviso. Vira limite.

2ª leitura, no `8e12b833`, **APROVADO**: os cenários da 1ª foram repetidos e caíram. Faltava o caso da pergunta trocada entre
a leitura e o fechamento (curado), e cinco limites foram para a documentação.

3ª leitura, no `cd0db364`, **APROVADO**: só casos de teste e documentação mudaram, e os três erros que sobreviviam morrem.

4ª leitura, no `8e461fc9`, **APROVADO**: o pré-voo achou um mutante da conferência de permissão que passou a sobreviver, porque a
leitura nova do `resolved.log` também recusa a pasta sem acesso. O caso agora exige o motivo, e os dois mutantes morrem.

## Mutantes

O `--selftest` do `session_signal.py` fechou com 217 de 217, com um mutante para cada recusa do `answer`. Dos erros
plantados pelo leitor, os cinco da 1ª leitura e os três da 2ª, que passavam verdes, agora morrem por caso de comportamento.

## Limites declarados

- Só fecha com a opção exata, sem diferenciar maiúsculas; «A, mas espere» não fecha, e a sessão lê e decide.
- Só a cena com `--operator` serve para responder. O id fica estável quando as cenas subirem com este código.
- `[opções: …]` escrito à mão na pergunta pula a conferência das opções.
- Se a mesma dona solta e refaz a mesma pergunta entre a leitura e o fechamento, o recado fecha a refeita.
- Linha cortada no fim do `resolved.log` pode mudar ou repetir o id. Log gravado com a reserva que não sai dá rc 4, e o log
  já diz `fechada`.
- Hardlink do sal e pasta com permissão larga não são recusados.
- Não medido: sal de outro usuário, disco cheio de verdade, o relay entre máquinas e a página que envia o recado.
