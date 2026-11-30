---
branch: feat/session-merge-autonomy
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 43d1fee1e13ea3b1dceecdc64e70366d0bb66df5c1be453f7bf98607a6b5313d
reviewed_code_sha256: 16bdd2b7c48ad77bc40592cdddacf51e2ac1569ea6e0ff00273cf1aee31756fb
findings_total: 34
findings_real: 34
findings_blocking: 8
findings_fixed: 29
tokens: 580000
duration_min: 25
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (agente general-purpose novo, opus, só leitura, sem o contexto da conversa), 3 passadas sobre o diff contra origin/main, com reprodução em sandbox na 1ª"
nota: "3 passadas: B1 (a ref origin/main local reescrevível) e B2 (outro clone pulava o gate) na 1ª; N1 (opt-in lido da ref local), N2 (a sessão se concedia o opt-in) e N3 (a exceção não cobria settings, tokenizador e o merge verificado) na 2ª; R1 (o opt-in mudava de repo trocando o remote) na 3ª. Todos curados, com caso e mutante; a cura do R1 é coberta pela bancada (op7 e o mutante), sem 4ª passada. Bancada pr_merge_verified e baton_pulse: 630 verdes ao fim do pre-pr. Rebase de 30/11 (~15:40Z) sobre a main com o bloco CICLO (SAC-589): o hash de código mudou (f9fa03f9e473 → 16bdd2b7c48a) só pelo contexto de um hunk do cabeçalho de baton-pulse.sh; uma 4ª passada de refutador isolado (sonnet, só leitura) comparou o diff antigo e o novo: nenhuma linha + ou − diferente, as duas intenções preservadas, bash -n ok. APROVA."
---

# Passada adversarial: `feat/session-merge-autonomy`

## O que muda

A autonomia de merge das sessões (card SAC-574), decisões do maestro de 2026-11-29: o PR de guarda, inclusive a
catraca, mergeado pela sessão com refutador isolado, CI verde e registro no PR; a exceção (afrouxar o I3, o segredo
ou a dispensa de CI segue com a palavra); sessões que abrem sessões (`children.tsv`); e o opt-in de repo de
organização, amarrado ao repo no próprio valor.

## As 3 passadas

| # | Bloqueante | Cura |
|---|---|---|
| 1 | B1: a conferência byte a byte lia a origin/main local | ponta da main por ls-remote na URL constante |
| 1 | B2: rodar o script de outro clone do core pulava o gate | recusa quando a sessão é a do core e o script é de outro checkout |
| 2 | N1: o opt-in lia o registro da ref local | o registro do opt-in vem da ponta do remoto |
| 2 | N2: a sessão se concedia o opt-in; lista de produção fixa | a linha merge_optin/local_path pede a palavra; a branch padrão do repo recusa |
| 2 | N3: a exceção não cobria settings, tokenizador, adopter-guard.tsv e a lógica da dispensa | entram na lista; o merge verificado inteiro pede a palavra; patch vazio pede |
| 3 | R1: trocar o remote: de um membro com opt-in mudava o repo do opt-in | `merge_optin: <branch>@<dono>/<repo>`, o repo amarrado no valor |

## Limites declarados

- A conferência do script é feita pelo próprio script: uma cópia editada apaga a linha (camada de conformidade).
- `elenxo_isolado: true` é auto-atestado no resíduo; a defesa é o registro no PR para o maestro revisar depois.
- O registro postado e o merge que o forge recusa deixam o comentário e o rótulo num PR aberto (menor da 1ª passada).
- O `_row` do membro (kind, owner_session) ainda vem da origin/main local; o opt-in já exige a ponta do remoto antes.

## Depois da 3ª passada: o pre-pr (revisor de código isolado)

- Bloqueante curado: a exceção deixava de fora o hook do MOAT e a tabela de alvos, que vetam à sessão o `--maestro`
  e a `--dispensa` (casos m1c2, m1c3 e o mutante).
- Menores curados: o EPIPE do pipeline que abria a exceção em patch grande; o caso do patch omitido (ex3b); o ex3
  redundante; a mensagem sem rede; a documentação. Declarados: o aviso permanente da filha (`SESSION_CHILD`) é
  informativo, e «conta no teto» é a contagem de sempre; a recusa do opt-in «repo sem CI» acontece depois do registro.
- Bancada: 628 verdes.

## O 2º revisor do pre-pr (meta-specs, isolado)

- Bloqueante curado: o `_guard_pr_gate` saía cedo antes de conferir a exceção, e o `.claude/adopter-guard.tsv` não
  está na lista de guarda; o PR que só o tocava passava sem a palavra. A exceção vem antes da saída cedo (m1c4 e o
  mutante da ordem).
- Menores curados: as citações de linha da KB viraram citações por função.
- Bancada: 630 verdes.
