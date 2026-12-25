---
branch: docs/sac-689-channels-kb
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 236d7c96a29962f0a6f8823853e2f7b6777c755c00e2db0ac60496e52748e3d3
reviewed_code_sha256: 1672a17b9e250a11ba0dcc228100e14448838d68c758fd04607b3ee86f4c84fe
reviewed_head: cd8bf9a70a9cffc248a047c389106a341e01a459
findings_total: 17
findings_real: 17
findings_blocking: 4
tokens: 404221
duration_min: 10
findings_fixed: 17
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em sete passadas: a KB inteira (REPROVADO, 2 bloqueantes), três deltas das curas (APROVADO), o trecho novo do cliente do dev (REPROVADO, 2 bloqueantes) e dois deltas dele (APROVADO)"
nota: "as passadas foram no 65d1752f, e76722bb, 315bebaa, 47e5e144, 27e822e4, 6333443f e cd8bf9a7"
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
8. **(bloqueia, curado)** O trecho novo só proibia commitar a resposta privada em repositório público. Vale para qualquer repositório.
9. **(bloqueia, curado)** Faltava dizer que o cliente não mostra o texto da resposta e como recebê-lo. O dev seguiria a KB e não veria nada.
10. **(não bloqueia, curado)** Cinco acertos no mesmo trecho: a quem pedir o cliente, quando o `wait` para, a fonte declarada, o que é a
    impressão digital e o que o caminho da caixa exige.

## Mutantes

Nenhum: o PR só muda texto e grafo. O leitor abriu os arquivos e os nós citados e rodou os comandos que só leem.

## Limites declarados

- Nenhum serviço vivo foi medido: a KB diz isso na seção 7 dela.
- O que se afirma de peças que moram em outros repositórios vem dos grafos do core. A exceção é o cliente do dev e a caixa da ponte, lidos na
  origem, sem rodar.
- Os dois HTML que o card pede ficam fora do repositório e são outra fatia.
