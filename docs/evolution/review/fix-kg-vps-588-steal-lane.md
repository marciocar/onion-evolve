---
branch: fix/kg-vps-588-steal-lane
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: pendente
reviewed_head: faad60d1d
findings_total: 6
findings_real: 6
findings_blocking: 0
tokens: 130128
duration_min: 11
findings_fixed: 3
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "leitura isolada de ba4057be7, aprovada com cinco achados menores; leitura isolada do delta até faad60d1d, aprovada com um"
nota: "tokens medidos no transcrito do leitor que terminou. Um leitor anterior parou sem veredito (128836 tokens) e não conta na soma. A do delta também não: não foi medida."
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
