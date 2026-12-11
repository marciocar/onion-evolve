---
branch: fix/cited-directive-reextract-2-1-345
pr: pendente
date: 2026-12-11
reviewed_diff_sha256: dcc87b2ac82c9f24bdbb0363008292df8acefdd2b5de09a34a4a8a7db282898a
reviewed_code_sha256: e120588e506fcb194e4ad902817dfdabe2060685d06aef1c7277f4095ce5850c
reviewed_head: 08721f779
findings_total: 9
findings_real: 9
findings_blocking: 2
tokens: 163003
duration_min: 55
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose, sem o raciocínio do autor, mandato de refutar e reprovar na dúvida), em três rodadas, cada uma sobre um clone somente-leitura do head num mktemp, experimentando em cópia gravável própria"
nota: "SAC-1076. Rodada 1 (2a2e21a6e) REPROVOU com B1 e B2; rodada 2 (83f5399c7) aprovou a cura com 3 limites; rodada 3 (08721f779) aprovou a cura de N2 e N3. Pré-voo verde em cada head (preflight-run.sh rc 0, 160 casos)."
---

# Passada adversarial: `fix/cited-directive-reextract-2-1-345`

## O que muda

- O caso (f) da família `cited_directive` reprovava DERIVA neste host porque o Claude Code instalado (2.1.345)
  não embute mais o fonte JS: do 2.1.339 em diante o binário é só-bytecode (2 marcas `// @bun @bytecode`
  contra 4235 no 2.1.337), e os 3 trechos copiados pela REGRA 98 (Diretiva citada não pode estar viva) não
  existem como texto. Não havia o que re-extrair.
- `_cd_bin_verdict` decide fonte (mais de 50 marcas, ou o literal com barras do trecho 2) ou só-bytecode. Fonte:
  molde estrutural inteiro, como antes. Só-bytecode: as 3 regex no pool de constantes, como substring, e o rótulo
  diz que máscara, laço, flags e extensão das regex não foram medidos.
- Caso (g3) novo: pool íntegro passa; pool sem qualquer das 3 regex reprova; fonte com máscara mutada e trecho 2
  reescrito não cai no ramo do pool (pelas marcas, e sem marcas pelo literal com barras).
- TETO do `cited-directive-check.sh` atualizado. O runner do CI não tem o binário (o log do run 48703909066 da
  main diz «binario ausente neste host») e segue pelo ramo da cópia.
- Paridade de comportamento do 2.1.345 medida uma vez por sonda (`claude -p /probe`, 6 formas): o harness executou
  bloco cercado, crase dupla, diretiva-bloco e prosa, e não executou o span mascarado nem o `!` sem espaço antes,
  exatamente o que o `yDe` copiado acha no mesmo arquivo. É testemunho do autor; o refutador não a repetiu.

## Achados

Rodada 1, REPROVADO:
1. **B1 (bloqueia, curado em 83f5399c7)**: o detector de fonte era o literal do próprio trecho 2. Binário com fonte,
   máscara mutada e `jFr=` reescrito caía no ramo do pool e passava verde (`m2 rc=0`). Cura: contar as marcas.
2. **B2 (bloqueia, curado em 83f5399c7)**: o (g3) só mordia o lookbehind; tirar as outras duas regex do laço passava.
3. N1: a afirmação só-bytecode se confirma (4021 frames zstd, 180 abrem, nenhum com o fonte).
4. N2 da rodada 1: ramo `[ -z _bm ]` sem teste; removido na cura (o molde já implica o literal com barras).

Rodada 2, APROVADO com limites:
5. N3 (curado em 08721f779): fixture do pool sem marcas deixava o limiar `-gt 1` sobreviver no CI.
6. N2 (curado em 08721f779): o pool é checado por substring; rótulo e TETO agora dizem isso.
7. N1b (limite): fonte embutido sem marcas e com trecho 2 reescrito cai no ramo do pool.
8. N1 (limite): só-bytecode com mais de 50 marcas cairia no ramo fonte e reprovaria DERIVA (falha fechada).

Rodada 3, APROVADO:
9. limiares de `-gt 51` a `-gt 61` sobrevivem ao (g3) (o fixture de fonte tem 62 marcas); faixa ainda segura.

## Mutantes

Todos mordem (STRICT, `--families cited_directive`): sem a contagem de marcas · sem o literal com barras · sem cada
uma das 3 regex do laço do pool · limiar `-gt 1`, `-gt 0`, `-ge 0`, `-gt 100` · o reprodutor B1 do refutador (`m2`,
recorte do 2.1.337) agora sai `(f) DERIVA (fonte)`. O (g2) segue reprovando os 10 mutantes. Verde com o host
2.1.345 (ramo só-bytecode), `claude` falso 2.1.337 (ramo fonte) e 2.1.341 (só-bytecode; na rodada 3 não re-medido
pelo refutador por timeout de carga, medido pelo autor no head final).

## Limites declarados

- Ramo só-bytecode: máscara, laço, flags e extensão das regex não são medidos; a regex é conferida como substring.
- N1b: fonte embutido sem marcas (build sem `--bytecode`, `cli.js` do npm) com o trecho 2 reescrito passaria pelo
  pool. Nenhum Claude Code do host tem essa forma hoje.
- Limiar de 50 marcas: valores de 51 a 61 não são distinguidos pelo (g3).
- A sonda de comportamento custa uma chamada ao modelo e não roda na bancada; repeti-la a cada versão nova é o
  caminho de re-medição enquanto o fonte não voltar ao binário.
