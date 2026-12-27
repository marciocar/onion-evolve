---
branch: feat/sac-1696-card-list
pr: pendente
date: 2026-12-27
reviewed_diff_sha256: ef2dffe4194e2302aa8d96d93fc5ff74d2c1844c12f5dceed3e1e631ee6d15bc
reviewed_code_sha256: a424cad8b870a9edae026716a355196704ecfad800be6731bf4662b37ef0ffc3
reviewed_head: 514688e25ee47bac2f1ab13e945362e458ffc0e9
findings_total: 12
findings_real: 12
findings_blocking: 2
tokens: 0
duration_min: 40
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada em três passadas: reprovou duas e aprovou a terceira"
nota: "tokens: 0 = não medido. Depois da 3ª passada só entrou o parágrafo do limite no doc e o rebase, provado por range-diff."
---

# Passada adversarial: `feat/sac-1696-card-list`

## O que muda

A cena do operador serve, em `GET /api/work/cards`, a lista única dos cards abertos do task manager e do armazém local, para
a página achar um card por número ou por palavra. O `/api/state` não muda.

## Achados

1. **Bloqueante, curado:** com a lista de sessões ou os rótulos sem leitura, o card ia ao posto errado e a resposta dizia
   `measured`.
2. **Bloqueante, curado:** o mesmo sem o retrato do pulso. A regra foi invertida: o posto nasce não medido, e `seats` só sai
   `measured` com todas as leituras bem terminadas.
3. `KG-<n>` só declarado, de outro repo, entrava ambíguo. Agora fica fora da lista.
4. Card local de título igual ao remoto sumia. Só o id em comum funde.
5. Registro de posse falho calava o posto. Coberto pela regra do achado 2.
6. A URL aceitava aspas e `<`. Agora recusa.
7. Sessão viva em repo sem posto saía como «pronto». Agora sai em curso, sem posto.
8. Dono com dois postos saía sem posto e sem aviso. Agora `stations` traz os dois.
9. Pasta de registros ilegível derrubava a lista. Agora só degrada a fonte.
10. Três mutantes sobreviviam. Ganharam caso.
11. O posto que só a lista viva conhece aparece depois do primeiro `/api/state`. Limite declarado.
12. O `project()` ainda monta blocos que a lista descarta. Fica como está: a resposta lida sai em 29 ms.

## Mutantes

64 nos casos `list-*`, todos mortos, e uma varredura que derruba cerca de 30 leituras, uma a uma, nas duas cenas.

## Limites declarados

- Quem pede só `/api/work/cards`, sem `/api/state`, vê sem posto a sessão aberta depois do último retrato.
- Linha privada que o `ownership.sh` ignora em prosa, `members.yaml` cortado que ainda é YAML válido e sessão viva com a
  pasta apagada não degradam `seats`.
- Com a máquina muito carregada, a resposta passa de 200 ms: é espera por CPU.
