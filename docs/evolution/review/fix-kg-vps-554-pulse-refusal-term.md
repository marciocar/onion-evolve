---
branch: fix/kg-vps-554-pulse-refusal-term
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 986de2600cad66e926c0294847665ce5e0cef1367405ddcc3c6e15129bd607a1
reviewed_code_sha256: 69191897c2b9397b62a88c9bf15fafa6ab20ae79e6e625770f1d7625acf12c7f
reviewed_head: a84ac90b85383fb752341a7ce9eee96d78a14f09
findings_total: 23
findings_real: 23
findings_blocking: 8
tokens: 940666
duration_min: 41
findings_fixed: 21
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "leitura isolada, quatro rodadas: três reprovaram, a quarta aprovou"
nota: "tokens e minutos somam as rodadas 2 a 4; os tokens da primeira não foram medidos. Depois da quarta só mudou o texto de um motivo, sugerido por ela"
---

# Passada adversarial: `fix/kg-vps-554-pulse-refusal-term`

## O que muda

O `--quiet` da batida agrupa os avisos repetidos. `--refuse <card> --reason … [--for 6h]` tira o card da oferta de quem
recusou até o prazo. O hook de fim de turno aceita essa recusa no lugar do despacho.

## Achados

Bloqueantes, todos curados com caso e mutante:

1. O corte em 3 ids do `ESCALATE_WAIT` escondia P1. Agora todo P1 sai escrito, e só o resto corta em 3 (rf15).
2. Épico cuja fatia não é executável sumia, e a saída dizia que a fatia era ofertada. Agora uma linha diz «épico X: nenhuma
   fatia executável» com o motivo de cada fatia (rf16, rf16b).
3. O hook aceitava recusa datada no futuro em todo turno até vencer. Hora além de agora + 60 s não vale, no hook (rf3 da
   família do hook) nem no medidor (rf14).
4. A recusa de uma sessão tirava o card das outras. Agora vale só para quem recusou, e as outras leem «recusado por
   <sessão> até <hora>: <motivo>» (rf17, rf17b, rf17c).

Não bloqueantes, todos curados:

5. O card recusado saía no OFFLOAD de quem recusou (rf18).
6. Motivo de enfeite passava. Agora pede 3 palavras e 10 letras, e não uma letra só repetida (rf4, rf4c, rf4d).
7. O id não era normalizado. Agora é gravado e lido em maiúsculas (rf19, rf19b; rf4b no hook).
8. Com byte inválido no registro, o `--refuse` dizia «recusado» e nada se lia. Agora separa o arquivo, grava um novo com as
   linhas legíveis e diz os dois nomes (rf20).
9. Uma recusa cumpria vários DESPACHAR. Agora é uma por card exigido (rf4 no hook).
10. O `--self` aceitava o id de outra sessão. Agora sai com rc 2 (rf21).
11. A documentação não dizia quando o sha muda com uma recusa. Agora diz, e o caso rf23 mede.

## Leituras seguintes

Segunda leitura (`6c44ddec8`): REPROVADO, três bloqueantes, todos curados: os mutantes de (cl) e (dof5) tinham perdido a âncora;
o épico cuja fatia é de dona parada, ou recusada por ela, saía como se a fatia fosse ofertada (rf16c, rf16d); o card de dona única
recusado sumia do texto das outras sessões (rf17d). A recusa vencida ganhou caso no hook (rf5). O `--refuse` não conferir o id
virou limite.

Terceira (`b2ee42930`): REPROVADO, um bloqueante, curado: o OFFLOAD escolhia o épico com fatia aberta (dof5b). Junto: a batida
calada repetia os motivos e não tinha prova (rf17e, rf17f), e dois textos diziam mais que o código. O motivo repetido no card de
duas donas virou limite.

Quarta (`ccde10ba1`), só do delta: APROVADO. Ela sugeriu o texto «épico com fatia aberta», já posto.

## Mutantes

A leitura plantou 6 mutantes e 4 sobreviveram. Cada um ganhou caso: trava de gravação removida (rf22), data futura aceita no
medidor (rf14), hora errada em «o primeiro volta em» (rf13c) e limiar do `AGENT_SILENT` de 24 h para 0 (rf9b).

## Limites declarados

- A lista do backlog não traz card em andamento: o épico cuja única fatia aberta já começou ainda é ofertado. O motivo «em
  andamento» só sai quando o provider devolve a fatia nesse estado.
- O comentário num dos cards exigidos segue cumprindo o conjunto (regra anterior, mantida por decisão).
- Sem `CLAUDE_CODE_SESSION_ID` no ambiente, o `--refuse` confia no `--self`.
- O motivo é declaração de quem escreve: a régua barra o enfeite, não a mentira.
- Rodaram só os casos extraídos das duas famílias. Família inteira, bancada e lint inteiros não rodaram nesta passada.
- O `--refuse` não confere se o id existe: id errado recebe «recusado com prazo», e o card exigido segue devido.
- No card de duas donas, a mesma recusa sai no DESPACHAR, na linha das outras sessões e na oferta.
- Na batida que fala, os motivos das outras sessões saem inteiros, sem teto de quantidade.
- Fatia de dona ocupada ou com fila só é ofertada na batida da própria dona.
