---
branch: fix/cycle-stamp-rebase-826
pr: 1851
date: 2026-12-06
reviewed_diff_sha256: 8090b4b0c77766d9cff11f00211ef17963b3a75767f888cb6d5549714937af24
reviewed_code_sha256: 602354460c62e6653b6e028fbfdc064048d0ff995d89efe5d9a6e1ba60a89958
reviewed_head: 33b25f401
findings_total: 18
findings_real: 18
findings_blocking: 0
tokens: 423800
duration_min: 62
findings_fixed: 13
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Três refutadores isolados (general-purpose), um por lente, só leitura, com mandato de refutar e o diff na mão, sem a conclusão do autor. Segurança: APPROVED_WITH_NITS (3 achados). Correção no fluxo real: REJECTED (3 achados; o maior, card nativo do ClickUp), e depois APPROVED_WITH_NITS na re-revisão do delta 61fbc6cd9..0bd0e4145. Bancada: APPROVED_WITH_NITS (8 achados, 7 mutantes, 2 executados antes da ordem de carga e os 7 executados depois pelo autor). As lentes de segurança e de bancada leram 61fbc6cd9; a de correção releu a cura em 0bd0e4145, a linha da doutrina em 9c7b95ad8 (2 nits de redação, curados) e deu APPROVED em 81fb7eca8. Depois do rebase, o CI mediu 47 famílias contra o teto 46 do selector-per-file; a cura (33b25f401, o teto vai a 47) passou por um 4º refutador isolado da lente de bancada: APPROVED_WITH_NITS, com 2 achados não bloqueantes."
nota: "tokens = a soma dos três refutadores, com a re-revisão incluída; duration_min = a soma das passadas declaradas pelas ferramentas (o tempo de parede foi cerca de 35 min, em paralelo). A bancada do 3º refutador foi parada pela ordem de carga do core (VPS em 41)."
---

# Passada adversarial: `fix/cycle-stamp-rebase-826`

## O que muda

A REGRA 121 (Grafo novo ou tocado não cita repositório não conferível por terceiro), na camada HEX-NAO-CONFERIDO-EM-DADO
do `private-repo-cite-check.sh`, deixa de acusar o valor de `pre_pr_head` num carimbo do ciclo com a forma exata do
`write_stamp`. A REGRA 125 (PR de maquinaria traz o carimbo do ciclo com recibos) já tolerava esse campo inalcançável
depois do rebase do pr-finalize. A bancada ganha o s6 (rebase de verdade, 9 vizinhas), o s6-clone, o s6-mut e o s6-keys.

## Achados

Segurança:
1. Maior, curado no comentário e declarado: no CI a camada COMMIT-PRIVADO-EM-DADO fica vazia, então um carimbo forjado à
   mão com commit privado no `pre_pr_head` passa. O comentário dizia «segue julgando» e agora declara o resíduo.
2. Menor, curado: a guarda aceitava subconjunto de chaves. Agora exige `set(d) == STAMP_KEYS`.
3. Menor, LIMITE pré-existente: o escape `\u` em JSON de dado esconde hex de todas as camadas (SAC-840).

Correção no fluxo real:
1. Maior (motivo do REJECTED), LIMITE: o card nativo do ClickUp (`86adfe9eb`) segue reprovado. Fica de fora por desenho:
   isentar `card` e `subtask` nesse formato aceitaria um prefixo curto de commit privado (SAC-839).
2. Menor, curado: STAMP_KEYS era copiado à mão. O s6-keys agora cobra igualdade com o `write_stamp`.
3. Menor, curado: o s6 não usava a forma do gravador. Agora usa `json.dumps(indent=1, sort_keys=True)` com as 11 chaves.

Bancada:
1 a 6. Médio e baixo, curados: os mutantes que tiravam card, schema, code_id, a igualdade do hex, o fullmatch da linha e
   o fullmatch do caminho sobreviviam. Cada um tem agora a sua vizinha.
7. Nit, LIMITE pré-existente da família: o `_prc_box` que falha por dentro deixa o mktemp sem apagar.
8. Nit, curado: a redação do comentário do s6, que falava em «outro hex» e na verdade era o mesmo hex.

Doutrina do ciclo (re-revisão de 9c7b95ad8):
1. Menor, curado: a frase não dizia que o card nativo do ClickUp fica fora.
2. Menor, curado: a frase não dizia que só o valor da linha `"pre_pr_head"` fica isento.

## Mutantes

O mutante da isenção (`if False:`) faz o s6-mut morder. Os 7 mutantes da passada, executados um a um contra o s6
isolado em 0bd0e4145, foram todos mortos (s6 reprovou): card, schema, code_id, eq, linesearch, pathsearch e subset.
Sem a cura (guarda da origin/main), o mesmo s6 dá HARD na linha do `pre_pr_head`: o defeito reproduzido.

## Limites declarados

- Sobre-seleção do resíduo (33b25f401, nit 1 do 4º refutador): o (s6-keys) cita o engineer-cycle.sh, que nomeia
  docs/evolution/review/, e por isso o PR com resíduo passa a rodar a private_repo_cite sem causa real. O fecho por
  script só acrescenta família, de propósito, e a citação é necessária para mudar o engineer-cycle.sh rodar o (s6-keys).
- Folga zero no teto do selector-per-file (47 contra 47, nit 2): o próximo leitor do diretório pede outro aumento medido.
- SAC-839: card nativo do ClickUp num repo de papel source. Inclui o fork de consultoria do onion-core, que roda a
  REGRA 121 (re-revisão, nit 2).
- SAC-840: escape `\u` em JSON de dado.
- O carimbo forjado no CI passa (resíduo da própria isenção; é um sha solto, que o gravador nunca produz).
- O carimbo legado de 8 chaves (o formato do SAC-709) fica fora da isenção. Hoje é inócuo, porque ele já está na base e
  não é julgado de novo, e o gravador atual grava sempre as 11 chaves (re-revisão, nit 1).
- Chave nova no `write_stamp`: o s6-keys reprova, e na falta dele a guarda volta ao HARD (falha fechada).
- Pré-voo do pr-finalize: o lint da etapa 4 roda antes do push, com a `origin/<branch>` velha ainda alcançando a
  cabeça anterior. Para o carimbo, a isenção torna isso irrelevante. Para outro hex do próprio PR, o cego continua.
- `_prc_box` com falha interna vaza o mktemp (pré-existente, vale para a família).
