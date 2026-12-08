---
branch: chore/register-onion-central
pr: 1863
date: 2026-12-08
reviewed_diff_sha256: 389697123c6dba86dbfd889c4ddb8b280f80e4053b7831bc2ed5c0d790ac9979
reviewed_code_sha256: 1414a65996da25c0f7252e9fc5a542be06327419a1fdb41a24b2e2b737a11aea
reviewed_head: d77c4704a
findings_total: 7
findings_real: 1
findings_blocking: 1
tokens: 35000
duration_min: 6
findings_fixed: 1
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, mktemp, sem troca de HEAD), 2 passadas — a 1ª no head 517e313ca (REJECTED, mapa ausente), a 2ª só no delta da cura no head rebaseado d77c4704a (APPROVED)
nota: "registro da peça onion-central no members.yaml; o único achado real (membro fora do mapa de nomes, members-validate rc 1) foi curado no commit seguinte, com members-validate rc 0 medido pelo core"
---

# Passada adversarial: `chore/register-onion-central`

## O que muda

- `docs/evolution/federation/members.yaml`: entrada `onion-central` (role standalone, kind adopter, piece true, owner_session onion-central, onion_version 85e03c2be2dc, adopted_at 2026-12-08, greenfield).
- `docs/evolution/federation/ecosystem-naming-map.md`: a linha da peça.

## Achados

1. (blocking, curado) `members-validate.sh` saía rc 1: «membro 'onion-central' do registro não está no mapa». Cura: a linha no mapa; medido depois: rc 0, 47 membros.
2. (non-blocking) O carimbo real do alvo bate com a entrada (role adopted × standalone, como a onion-messaging; source_commit, adopted_at, mode).
3. (non-blocking) A forma segue a da onion-messaging; falta só o comentário de carimbo do registry-pins.sh.
4. (non-blocking) A REGRA 92 (Papel da porta no registro concorda com o CARIMBO dela) não acusou a entrada.
5. (non-blocking) O id não colide com termo do framework (`git grep -w onion-central` vazio fora do outbox).
6. (non-blocking) Sem dado pessoal nem nome de cliente.
7. (non-blocking) ownership.sh e check-member-registered não rodaram na passada.

## Limites declarados

- A cura do achado 1 teve uma 2ª passada isolada só no delta do mapa, no head rebaseado d77c4704a: APPROVED, members-validate rc 0 (47 membros). Ressalva dela: não conferiu o formato que a guarda de rename pede para a linha do mapa.
- Os checks das REGRAS 36, 106 e 119 não rodaram isolados na passada; o lint do pr-finalize e o CI os rodam.
