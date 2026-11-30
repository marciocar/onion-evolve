---
branch: chore/register-onion-svc-supabase
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 978f26feb95ffd3b5daa43543a217455a54436f32246722a2b10d582549c3744
reviewed_code_sha256: 01b9c487ad8aed82b50e07d8a2d83ab0c8f60b33641035b5748cbe276f277392
findings_total: 0
findings_real: 0
findings_blocking: 0
tokens: 86536
duration_min: 1
findings_fixed: 0
verdict: NO_FINDINGS
elenxo: true
elenxo_isolado: true
reviewer: "subagente general-purpose isolado (opus), só leitura, sem o contexto da conversa, com mandato de refutar"
nota: "Registro do repo de serviço onion-vps-supabase no members.yaml (catraca), com a vps-ops dona."
---

# Passada adversarial: `chore/register-onion-svc-supabase`

## O que muda

O membro `onion-vps-supabase` entra em `docs/evolution/federation/members.yaml`, e uma linha entra no mapa de nomes. É o repo de serviço privado do Supabase self-hosted da VPS, com `owner_session: onion-vps-ops`, `class: internal` e `integration_branch: main`. O id já nasce no padrão `onion-vps-<serviço>`, sem alias.

Sem o registro, o `pr-merge-verified.sh` recusava o merge do PR #2 desse repo, porque ele não estava na lista fechada.

## Achados

O refutador isolado aprovou, sem achados, nos 5 pontos:
- o bloco segue o molde dos irmãos campo a campo. A branch `main` foi conferida no remoto;
- a falta de alias e de `rename_trigger` é a forma certa para quem nasce no padrão;
- o id não colide com termo do framework (`git grep` só acha o próprio registro e a linha do mapa);
- `members-validate.sh` dá rc 0, com 44 membros;
- o registro não afrouxa o I3 (um escritor por repo), as guardas de segredo nem a dispensa de CI. Ele dá à dona o mesmo caminho verificado dos irmãos.

## Mutantes

Não se aplica: o PR acrescenta um registro, sem código de guarda.

## Limites declarados

- O selftest `members_registry` não rodou na passada: a carga estava em 16,9, acima de 12. Ele roda no CI.
