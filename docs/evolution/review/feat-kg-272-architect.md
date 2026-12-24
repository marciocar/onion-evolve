---
branch: feat/kg-272-architect
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 40b8b64e88569c6752ac3e21a6b7730000bc88499d314bdaba6e99c045b9ebd8
reviewed_code_sha256: cb93cefd113550b494f965d208d4334dcfe9950b9b8dd7b729da1ddcdfe4667d
reviewed_head: da4e51171088a691ddb8c7e568ebd56081a826b4
findings_total: 22
findings_real: 22
findings_blocking: 5
tokens: 224917
duration_min: 20
findings_fixed: 18
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado (Opus), só leitura, três leituras e uma confirmação do último delta"
nota: "tokens são o contexto do refutador na última resposta; os minutos somam as quatro passagens"
---

# Passada adversarial: `feat/kg-272-architect`

## O que muda

- O registro `docs/onion/architecture-registry.yaml` diz o que se usa, quem responde, em que anel e com que evidência.
- O conferidor `architecture-registry-check.sh` confere a forma e, com `--run`, mede cada item no vivo.
- A família `architecture_registry` entra na bancada, e a página do conceito diz o papel do Arquiteto.

## Achados

| Leitura | Reais | Bloqueantes | Veredito |
|---|---|---|---|
| 1ª, inteira | 14 | 3 | REPROVADO |
| 2ª, inteira | 6 | 1 | REPROVADO |
| 3ª, só o delta | 2 | 1 | REPROVADO |
| confirmação do último delta | 0 | 0 | APROVADO |

Os cinco bloqueantes tinham a mesma forma: um item saía «de pé» sem ter julgado. O último era o mapa de hosts com
dois tabs, que a guarda dos adapters ignora calada; agora sai «não medido».

## Mutantes

Cada caso da família tem o seu, e todos morrem. No notebook, em modo STRICT, sobre o 84cf6448: 35 passaram, 0 falharam.

## Limites declarados

- Processo que troca de sessão com `setsid` pode sobreviver ao fim do check; está no TETO do conferidor.
- Quando a evidência é a própria fonte, apagá-la dá erro de forma e nenhum item roda, em vez de «não medido».
- Hook registrado no `settings.json` e ausente do disco não é acusado por `isolated-python-in-hooks`.
- A exceção da bancada completa no notebook segue sem nó no grafo (SAC-1630).
- Três itens saem violados hoje, e é o que o registro deve dizer: são defasagens reais de versão.
