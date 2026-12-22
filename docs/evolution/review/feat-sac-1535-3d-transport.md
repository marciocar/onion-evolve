---
branch: feat/sac-1535-3d-transport
pr: 1970
date: 2026-12-22
reviewed_diff_sha256: 29add588cc24958ca2fb4f735341073d40e1ee123def0bcce14a70a5d3a44e7b
reviewed_code_sha256: ed43be8738309e8cfab649801f7db7f505855290d8eb5008da3015ff76cafa9e
reviewed_head: a4b48097ee0ef8772645086ecc40d694faf20e7c
findings_total: 12
findings_real: 11
findings_blocking: 5
tokens: 340000
duration_min: 9
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: general-purpose opus (quatro passadas: o diff inteiro, as curas, os nits e o delta do grafo)
nota: "tokens somados das duas passadas grandes (110k + 105k), a 3ª é curta; o 9º achado da 1ª passada (base defasada) se curou no rebase e não conta como real do código"
---

# Passada adversarial: `feat/sac-1535-3d-transport`

## O que muda

A CLI `.claude/utils/scene/session_signal.py` (send, status e reply) leva um sinal do 3D da fábrica até uma sessão:
o arquivo no box de entrada do repo de destino, que a campainha vigia e entrega na moldura UNTRUSTED, o registro
fora do repo e o estado e a resposta por polling do id. Família `run_session_signal_selftests` no lint-selftest,
linha na README da cena e o grafo `scene-session-signal-2026-12`.

## Achados

1ª passada (o diff inteiro), 9 achados:

1. ALTA, a campainha não tocava num repo com carimbo `role: source`: a caixa ia para `inbound/`. Curado: `entry_box()`
   segue a tabela de papéis da campainha; caso novo no selftest.
2. ALTA, sessão que roda numa worktree não vê o sinal (vai ao checkout principal). Limite declarado (abaixo).
3. MÉDIA, `dest_live` falso com a sessão viva quando o retrato grava a pasta e não o id do membro. Curado: compara
   os dois; caso novo.
4. MÉDIA, escrita não atômica no repo alheio e registro órfão na falha. Curado: temporário com ponto + hardlink +
   remoção do registro; caso novo.
5. MÉDIA, caminho de worktree no corpo do sinal. Curado: `core_checkout()` aponta o checkout principal.
6. BAIXA, sha256 não conferido no ack. Curado: leitura, ack e `_processed/` só contam com o sha igual; caso novo.
7. BAIXA, o diretório de registro precisa ser o mesmo no remetente e no destino. Limite declarado.
8. BAIXA, bidi e largura zero passavam. Curado: categorias Cf, Zl e Zp recusadas; caso novo.
9. Base defasada: curado no rebase (não é achado do código).

2ª passada (as curas, commit 7d8888af3): as seis curas certas; 3 nits reais, todos curados em 401dab82e
(carimbo ilegível vai ao inbound sem traceback; surrogate solto recusa rc 2, caso novo; o temporário do registro não
sobra numa falha). A 3ª passada, sobre essas curas (commit 401dab82e), APROVOU: o --selftest deu 32/32, e os três nits ficaram curados sem defeito novo (~113 mil tokens, 1 min). A 4ª passada, isolada, viu só o delta 455e3770..a4b48097: o resíduo e a troca de «(I3)» por «(onion-invariants:I3)» na l.55 do grafo, cura da etapa de contrato KG-SSOT do pr-finalize. Ela APROVOU: o delta não toca código, o kg-contract-check deu rc 0 e o kg-radar --integrity --schema também (~12 mil tokens, 2 min). Limite: «onion-invariants» é esquema declarado em texto (memory-mechanisms-2026-11.kg.yaml:185), não aresta que o contrato resolva.

## Mutantes

Pelo `ops/mutate-and-restore.sh`, todos mortos (rc do comando 1): a conferência do repo no reply, a cerca da moldura,
o ack da campainha, o `_processed/`, o reply repetido, a caixa por papel (`role: source`) e a conferência do sha.
Na família do lint-selftest, o mutante do reply sem conferência do repo morre pelo selftest (29/31 na 2ª passada).

## Limites declarados

- Sessão que roda numa worktree tem a campainha na worktree e não vê o sinal entregue no checkout principal:
  o status fica `delivered` e vence.
- O remetente e a sessão de destino precisam ler o mesmo diretório de registro (`SESSION_SIGNAL_STATE_DIR` ou
  `XDG_STATE_HOME`).
- A escrita atômica usa hardlink: sem ele (vfat) o send recusa com rc 4, limpo. Registro e `.lock` sem poda.
- O reply confere o repo, não um adversário com shell na mesma conta; o pedido chega como DADO e a sessão decide
  responder.
- A ponta a ponta 3D → sessão → 3D depende do card par na fábrica (nó `Q_SSIG_END_TO_END_3D_1222`).
