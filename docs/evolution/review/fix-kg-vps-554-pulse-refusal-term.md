---
branch: fix/kg-vps-554-pulse-refusal-term
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: pendente
reviewed_head: 4ed8f9f8f
findings_total: 11
findings_real: 11
findings_blocking: 4
tokens: 0
duration_min: 18
findings_fixed: 11
verdict: REJECTED
elenxo: true
reviewer: "leitura isolada, 1ª passada"
nota: "tokens: 0 quer dizer não medido. O veredito é o da 1ª leitura, em 4ed8f9f8f. As curas vieram depois dela e esperam a releitura; findings_fixed é contagem de quem curou, não do revisor."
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
