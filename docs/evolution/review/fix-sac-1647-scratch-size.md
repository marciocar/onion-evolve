---
branch: fix/sac-1647-scratch-size
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 89d26a6c43c995248a6748f9bf9dbf8e6f1363d8f1cfd2aa09f86bad877eceba
reviewed_code_sha256: 736363381c19898064c0a141d6bb41036e49a3f015b4c414c010af0caa9051da
reviewed_head: 4f791bc3136450d016340d8af1c02ce9a432482d
findings_total: 16
findings_real: 16
findings_blocking: 3
tokens: 537390
duration_min: 27
findings_fixed: 11
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, duas leituras: a primeira reprovou com 3 bloqueantes, a segunda aprovou"
nota: "leituras no dc30f1bc e no 4f791bc3; a duração não conta 37 min em que o leitor ficou parado num comando"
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

## Mutantes

27 casos `sz`, um mutante cada, todos mortos. O leitor plantou 3 erros na segunda leitura; os 2 vivos estão nos limites.

## Limites declarados

- O aviso mantido não expira enquanto a sessão viver; uma subpasta que nunca se lê inteira o prende, e o tamanho mostrado é o da última prova.
- Arquivo de aviso adulterado pode derrubar a batida; apague o `scratch-alert.json`.
- Aviso ilegível se perde sem lacuna própria, até a próxima medida.
- Dois erros plantados sem caso: a pasta incompleta que não vai ao fim da fila, e a validação do `scratch-alert.json` desligada.
- Hardlink entre subpastas conta repetido.
- O limite por sessão é provisório: há uma pasta só no topo da medida. O das sobras compara o acúmulo com o pior dia medido, e o aviso já nasce ligado.
- NÃO MEDIDO: batida real com cache vazio nesta versão, host sem `ionice`, gravações concorrentes com vereditos diferentes.
