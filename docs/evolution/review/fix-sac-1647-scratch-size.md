---
branch: fix/sac-1647-scratch-size
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: e679bbc139d3ac99d6a474d7535c807ce17503c9f5e3b0577a18ac6f48e77c6f
reviewed_code_sha256: 7d150f9d55ff58461ea4de93281d4d00bcbf67799e0843eb3622cb093271083e
reviewed_head: 3c7f53abd8d0f83c1ed00cb207fbf172d529e109
findings_total: 18
findings_real: 18
findings_blocking: 3
tokens: 748412
duration_min: 30
findings_fixed: 12
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, três leituras: a primeira reprovou com 3 bloqueantes, a segunda e a terceira aprovaram"
nota: "leituras no dc30f1bc, no 4f791bc3 e no 3c7f53ab; a duração não conta 37 min em que o leitor ficou parado num comando"
---

# Passada adversarial: `fix/sac-1647-scratch-size`

## O que muda

A batida da batuta mede, em fundo e com prioridade ociosa, a pasta de rascunhos de cada sessão viva e as sobras de bancada em `/tmp`. Acima do limite,
avisa com a sessão dona, o tamanho e o caminho. Limites tirados de medida: 5.134 MiB por sessão e 5.327 MiB de sobras. Nada é apagado.

## Achados

1ª leitura, no `dc30f1bc`, **REPROVADO**. Bloqueantes:
- medida velha passava por «dentro do limite» quando a releitura era cortada. Curado: sai como medida parcial, com lacuna.
- o estado mudava sem o aviso entrar nem sair. Curado: o último aviso provado fica guardado e só troca com medida que prove a troca.
- o texto prometia completar uma subpasta maior que o tempo da batida. Curado no texto: ela fica em «pelo menos N».

Curados sem bloquear: pasta ilegível ou link dava zero; cache adulterado derrubava a batida ou saía negativo; limite inválido desligava o aviso
calado; sem a raiz, a linha curta repetia a lacuna; oscilação em volta do limite; texto dos dois limites; dois erros plantados sem caso.

2ª leitura, no `4f791bc3`, **APROVADO**: os três bloqueantes caíram nos mesmos cenários, e cinco achados novos ficaram nos limites.

3ª leitura, no `3c7f53ab`, **APROVADO**: o pré-voo mostrou que a cena 3D não conhecia as linhas `scratch` e `leftover`; as duas foram declaradas.

## Mutantes

27 casos `sz`, um mutante cada, todos mortos. O leitor plantou 3 erros na segunda leitura; os 2 vivos estão nos limites.

## Limites declarados

- O aviso mantido não expira enquanto a sessão viver; uma subpasta que nunca se lê inteira o prende, e o tamanho mostrado é o da última prova.
- Arquivo de aviso adulterado pode derrubar a batida; apague o `scratch-alert.json`.
- Aviso ilegível se perde sem lacuna própria, até a próxima medida.
- Dois erros plantados sem caso: a pasta incompleta que não vai ao fim da fila, e a validação do `scratch-alert.json` desligada.
- Hardlink entre subpastas conta repetido.
- Ligar um ator da cena a `scratch` ou `leftover` publica caminho e nome de sessão, como já acontece com `session`; não use em cena pública.
- O limite por sessão é provisório: há uma pasta só no topo da medida. O das sobras compara o acúmulo com o pior dia medido, e o aviso já nasce ligado.
- NÃO MEDIDO: batida real com cache vazio nesta versão, host sem `ionice`, gravações concorrentes com vereditos diferentes.
