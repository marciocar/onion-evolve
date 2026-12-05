---
branch: main
pr: pendente
date: 2026-12-05
reviewed_diff_sha256: 63cd466f83b9e1884e5eaa118224b498a92bff42b97bfbe2bea493b4db8c2b27
reviewed_code_sha256: dfb7350da6287ca43941fd834dd6f3fb33c3667b0965f0d0abfab9cb99ef6a37
reviewed_head: 86e29f03393b4a28194f6eee44edea59357e8537
findings_total: 27
findings_real: 21
findings_blocking: 2
tokens: 560000
duration_min: 70
findings_fixed: 13
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: subagentes refutadores isolados (só leitura, mktemp -d): três lentes em paralelo (maquinaria, o artefato mente, lado do adotante) e uma passada sobre as curas
elenxo_isolado: true
nota: "Passo 6 do /engineer:pr: três refutadores por lente em paralelo sobre 6cfce1bc1; a maquinaria REPROVOU (2 bloqueantes), o texto e o adotante aprovaram com ressalvas. Curas em 34d3c5f04..cbd16216f, carimbo em 46c08e160; a passada sobre as curas APROVOU (3 achados reais, 0 bloqueantes). tokens e duration_min aproximados. Depois do rebase sobre origin/main, uma leitura mínima conferiu os 18 commits iguais pelo range-diff, o code_id igual e o carimbo novo (só pre_pr_head e done_at mudaram): APROVADO."
---

# Passada adversarial: `main`


## O que muda

SAC-774: o /engineer:cycle ganha entrega por push direto (--delivery push --target <branch>), as etapas pr e done medem o push em fast-forward e o aceite no card, a base do pre-pr sai da branch de destino (GitFlow: origin/develop) e, no push, é o ponto de fork congelado; o carimbo registra entrega, destino e base, e a REGRA 125 mede com a base de integração ou origin/<GITHUB_BASE_REF>. Pedido do hub de 04/12.

## Achados

Lente maquinaria (REPROVOU):
1. (blocking, curado 02e802c19) --target aceitava a própria branch de feature e o ciclo fechava em DONE sem integrar nada; casos b1a-b1f.
2. (blocking, curado 151000d82) o juiz confiava na base escrita no carimbo; origin/<branch do PR> com code_id do vazio deixava o carimbo universal; casos z3-z5.
3-7. (non-blocking) mutantes que faltavam na validação do target e da base (curados com casos); --target refs/heads/ aceito (curado bc2b5c3ea); base_sha sobrevivendo à troca de destino (curado 36e7163ed); remote_above_head 0 em silêncio e fallback para origin/main (limites).

Lente o artefato mente (aprovou com ressalvas): cabeçalho contraditório sobre a base sem push, comentário que prometia demais sobre a REGRA 125, critério 4 do card só em parte (develop só local) e o cabeçalho da REGRA 125 sem a origem da base: curados em 6cab07f89 e cbd16216f; develop só no origin declarado como limite 11 (aceitar reabria o caso develop-fantasma).

Lente do adotante (aprovou com ressalvas): rebase antes do push quebrava a etapa pr (curado bc02144d7, frozen_base); branch de ambiente nova com dica errada (curado 697d120ef); mensagens do push falando de pr-finalize e da REGRA 125 (curado 9a330e031); --target origin/staging aceito (curado bc2b5c3ea).

Passada sobre as curas (APROVOU): (1) com HEAD destacado ou nome local diferente do remoto, o begin passa do check_target e só o aceite humano segura (limites 8 e 10; texto do limite 8 mais largo que a isenção); (2) o recibo do engineer:pre-pr não se amarra ao HEAD (SAC-782); (3) as bases válidas vêm do próprio PR (limite 12, camada de conformidade).

## Mutantes

Famílias engineer_cycle, cycle_receipt e resolve: 286 passaram, 0 falharam; cada cura com caso e mutante provado.

## Limites declarados

- Limites 1 a 12 da §6 da doutrina do ciclo, entre eles: pipeline da branch de ambiente não medido; REGRA 125 só em PR; o pr mede que o destino contém o HEAD; autoria do aceite não verificada; develop só no origin.
- Estado do ciclo cai no versionamento do adotante (o .gitignore dele não cobre .claude/sessions): limite 9, vira card.
