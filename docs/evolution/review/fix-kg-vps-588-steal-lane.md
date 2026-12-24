---
branch: fix/kg-vps-588-steal-lane
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 09cd5ff710101f63073be2205a01ad9c27aa92e055065c958c0585c65f835091
reviewed_code_sha256: 07f8b29ac9ac9f3e70864e2376b4082a185a909109a47eda5e5a35093a707923
reviewed_head: f7a05b6937a8a7e1317a7e15da680065ac76a8ee
findings_total: 9
findings_real: 9
findings_blocking: 1
tokens: 240528
duration_min: 21
findings_fixed: 6
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "leitura isolada de ba4057be7, aprovada com cinco achados menores; leitura isolada do delta até faad60d1d, aprovada com um; leitura isolada da frase da KB, que reprovou e aprovou a cura em 27f693100; a frase do nó do grafo em f7a05b693 aprovada"
nota: "tokens medidos nos transcritos do primeiro leitor que terminou e do leitor da frase da KB. Um leitor anterior parou sem veredito (128836 tokens) e não conta na soma. A do delta também não: não foi medida."
---

# Passada adversarial: `fix/kg-vps-588-steal-lane`

## O que muda

- `ops/load-lease.sh` e `.conf`: com mais de 40% da CPU tomada pelo provedor, a pressão de CPU deixa de segurar o passo P1, que entra um por vez e sem outra vaga pega. O limite de carga não muda.
- O grafo da orquestração sela a decisão do maestro, e a KB dos workers diz o que o lease passou a ler.

## Achados

1. (curado) O alcance era maior que o texto: a exceção vale para qualquer passo P1 que pega vaga, não só o fechamento de PR.
2. (curado) O `.conf` dizia «vazio = desligada», e isso só vale no arquivo. A variável vazia no ambiente cai no valor dele.
3. (limite) Vaga cujo dono morreu com o filho vivo não conta, então um segundo P1 entra. A main já faz assim.
4. (limite) A carga não é relida antes de entrar. A exceção acrescenta uma janela de cerca de 2 s, a da medição do steal.
5. (limite) O caso z8 não prova a trava pelo `check`, porque ele não lê a classe do pedido. Pelo `wait`, prova.
6. (curado) A KB dizia que o P1 passa um por vez sempre que o steal passa de 40%. Só vale com o psi acima de 30.

## Mutantes

Família `load_lease`, no notebook, em ba4057be7: 114 passaram, 0 falharam, com 8 mutantes. O leitor refez três com fontes falsas dele, e os três morreram: steal acumulado no lugar do delta, vaga única aplicada antes da vaga reservada, e a trava do caminho da vaga (pelo `wait`).

## Limites declarados

- Os achados 3, 4 e 5 ficam como estão.
- Uma sequência contínua de P1 segura o P3. Isso vem da fila por classe, que este diff não toca, e foi concluído pela leitura do código.
- O fechamento inteiro sob steal real não foi rodado antes do merge: a prova é o primeiro fechamento depois dele.

## Leitura da frase da KB

7. (curado, bloqueava) A KB omitia que a carga tem de estar abaixo de 15. O exemplo do próprio parágrafo, com carga de 20 a 40, levaria a esperar uma passagem que não acontece.
8. (curado) A exceção só vale para quem pede vaga; o `check` e o `wait` não a têm.
9. (curado) O limite do psi é 30 ou mais, e não acima de 30.

## Frase do nó do grafo

O gate de nomes do contrato recusou a sigla da classe na prosa do nó da guarda. A frase passou a dizer «classe mais alta», e o leitor isolado confirmou que o sentido não mudou.
