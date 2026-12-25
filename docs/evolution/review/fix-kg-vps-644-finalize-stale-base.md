---
branch: fix/kg-vps-644-finalize-stale-base
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: e436bc6af48cbcae0ab656c3bc4795a27e57fe7d646b1cb45e6ec9fce3634c88
reviewed_code_sha256: 192e963302f089585912d0ac75eadc60cf5cea3324514dc4be53e224327ee09d
reviewed_head: 1211efeb7a29846753ba44a6425418bf5c483478
findings_total: 24
findings_real: 24
findings_blocking: 4
tokens: 724431
duration_min: 12
findings_fixed: 13
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "quatro refutadores isolados: três leituras reprovaram; o quarto reprovou, retirou o bloqueante ao ler o merge verificado e aprovou; um quinto leitor conferiu o rebase sobre a main e aprovou"
nota: "a contagem é pelas listas dos quatro relatos, mais um achado da bancada; o bloqueante retirado conta como real e virou limite. A 52f8c334 difere da 208720ab, aprovada, só em duas linhas de comentário e no lugar da função, relidos pelo mesmo leitor"
---

# Passada adversarial: `fix/kg-vps-644-finalize-stale-base`

Nasce em cima da `fix/kg-vps-641-stale-base-seal` (o selo do pre-commit contra base velha) e usa a função dela: entra depois.

## O que muda

O `ops/pr-finalize.sh` calculava o selo do resíduo contra a `origin/main` desta cópia. Com ela parada, e o ramo saído de uma main
mais nova, o selo somava o código de outros PRs e saía errado e calado, com rc 0. Provado com o motor rodando, no caso (bv-MUT).

Agora `_base_check` pergunta a `onion_r56_base_fresh`, na etapa 0a, junto da conferência do esquema do resíduo:

- **Uma pergunta por rodada, antes da espera pela vez**, com ou sem `--rebase`, e também no `--check`, na árvore de origem.
- **Base velha ou não medida**: a rodada para ali, sem ter carimbado nada, e diz a causa e o comando.
- As isenções da 0a (o PR que edita o próprio revisor e o gêmeo com o resíduo da mãe) seguem isentas: não gravam selo.

## Achados

1ª leitura, REPROVADO, dois bloqueantes: um selo já errado casava com a mesma base velha, e o ✅ da guarda deixava a rodada passar;
e o `--check`, numa worktree descartável, não via o fetch recém-feito e anunciava uma recusa falsa.

2ª, REPROVADO, um bloqueante nascido da cura: a rodada supunha que o fetch do `--rebase` atualiza a `origin/main`, e no clone de um
ramo só ele sai 0 e a deixa velha.

3ª, REPROVADO, um bloqueante: a pergunta vinha depois da espera, que passa dos 15 minutos em que o fetch vale, e um ramo com a base
certa era recusado se a main andasse no meio. Daí a pergunta única, antes da espera.

4ª, REPROVADO e depois APROVADO: o PR empilhado cuja mãe entra durante a espera. O leitor retirou o bloqueante ao ler o
`pr-merge-verified.sh`, que mede o atraso contra a base antes de todo merge. É o primeiro limite abaixo.

Da bancada, na gravação deste resíduo: o caso (g) da família `pr_queue` ancora em duas linhas vizinhas do motor, e a função nova
as separava. A função mudou de lugar; o caso ficou como estava.

Depois do merge da KG-vps-641, a branch foi rebaseada, e o selo antigo contava também o código dela. Um quinto leitor isolado
comparou os dois diffs: as linhas são as mesmas, o `pr-finalize.sh` e a biblioteca são os mesmos arquivos byte a byte, e a
KG-vps-554, que entrou no meio, não toca o que esta branch usa. APROVADO. Ele não rodou os casos; o pré-voo do fechamento os roda.

## Casos

Na família `pre_push`: (bv1) a (bv6) e o mutante (bv-MUT), que tira a pergunta e grava o selo da base velha. O (bv3) e o (bv4)
reprovam na versão da 1ª leitura; o (bv5), na da 2ª; o (bv6), na da 3ª.

## Limites declarados

- PR empilhado cuja mãe entra durante a espera: o selo fica velho, como se ela entrasse logo depois da rodada. Quem barra é o merge
  verificado; o rebase muda o código, e o selo pede re-revisão. O merge pela interface do GitHub não passa por essa medida.
- Sem rede e sem fetch dos últimos 15 minutos a rodada recusa, dizendo NÃO MEDIDO, também com o resíduo já em dia.
- Main do remoto à frente e nenhum fetch: recusa também quando o selo sairia certo. Custa um `git fetch`, na etapa barata.
- Clone de um ramo só: a recusa se repete depois do conselho, que não atualiza a `origin/main` ali. O texto é da KG-vps-641.
- A biblioteca lê a base de `ONION_R56_BASE` ou da branch de integração, e a guarda, de `origin/HEAD`. No core as duas são a main.
- Não exercitados: `--push`, ssh e https reais, e uma espera real de 15 minutos (o caso envelhece o FETCH_HEAD).
