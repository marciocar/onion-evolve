---
branch: feat/kg-vps-612-answer-closes-call
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: e6ba40cbad5994b856003da3115396129994dc85a5dbc92badda3ff40cca23ff
reviewed_code_sha256: 1e92624ae59df2927ca60b826d639cf15d7d0baecd3e893a649f83a9a6891803
reviewed_head: cd0db36401df1c2c299fe724145ae471226bc981
findings_total: 15
findings_real: 15
findings_blocking: 3
tokens: 421778
duration_min: 14
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "agente isolado, três leituras: a primeira reprovou com 3 bloqueantes; a segunda e a terceira aprovaram"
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
