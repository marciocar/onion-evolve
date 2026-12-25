---
branch: docs/sac-689-channels-kb
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: pendente
reviewed_head: 47e5e144e46818d7d13cae756940cd23988c6f4a
findings_total: 10
findings_real: 10
findings_blocking: 2
tokens: 189741
duration_min: 7
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em quatro passadas: a KB inteira (REPROVADO, 2 bloqueantes) e três deltas das curas (APROVADO)"
nota: "as passadas foram no 65d1752f, e76722bb, 315bebaa e 47e5e144"
---

# Passada adversarial: `docs/sac-689-channels-kb`

## O que muda

Nasce o mapa dos oito canais do ecossistema (`docs/knowledge-base/concepts/ecosystem-channels.md`): para que serve cada um, quem opera, como
conferir, o limite e o que é ato do maestro. A KB irmã (`inter-session-channels-a2a.md`) tem um trecho vencido corrigido, e o grafo do canal A2A
ganha o nó `E_ECOSYSTEM_CHANNELS_KB_1225`. Só texto: nenhum código muda.

## Achados

1. **(bloqueia, curado)** O texto mandava reiniciar a ponte com o script que só instala. Agora diz os dois, na ordem.
2. **(bloqueia, curado)** O comando de conferir a campainha não conta a fila, e o texto não dizia. Quem lesse zero acharia que não há nada.
3. **(não bloqueia, curado)** «Veja se chegou» apontava para comandos que medem a saúde do canal, não a mensagem.
4. **(não bloqueia, curado)** Faltava o erro 502 ainda aberto no canal entre dev e Brain.
5. **(não bloqueia, curado)** A KB irmã dizia que faltava rodar o canal nativo. Ele rodou em 2026-11-09 e não passou.
6. **(não bloqueia, curado)** Faltava avisar que os arquivos da federação não vão para a instalação de projeto único.
7. **(não bloqueia, curado)** Quatro frases ficaram mais exatas nas releituras: a lista da fila, o alcance do reinício da ponte, quem vê os sinais
   sem ack e quando rodar o `verify`.

## Mutantes

Nenhum: o PR só muda texto e grafo. O leitor abriu os arquivos e os nós citados e rodou os comandos que só leem.

## Limites declarados

- Nenhum serviço vivo foi medido: a KB diz isso na seção 7 dela.
- O que se afirma de peças que moram em outros repositórios vem dos grafos do core.
- Os dois HTML que o card pede ficam fora do repositório e são outra fatia.
