---
branch: fix/kg-vps-641-stale-base-seal
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 0e1893674804efade198797fef5460985723b99e6428e4d4b655727b55999497
reviewed_code_sha256: ef57f19f7cda508664e6d11c87b4ce96c8eace09373d08736d3f010430da8a87
reviewed_head: 2a1e4414d01cc03da6136e2df34d853660778ce6
findings_total: 23
findings_real: 23
findings_blocking: 9
tokens: 236667
duration_min: 24
findings_fixed: 17
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, quatro leituras: três reprovaram, a quarta aprovou"
nota: "tokens e minutos somam as três primeiras leituras; os da quarta não foram medidos. O refutador leu a árvore antes do commit, e o código gravado é o mesmo"
---

# Passada adversarial: `fix/kg-vps-641-stale-base-seal`

## O que muda

O pre-commit troca o `pendente` do resíduo por um selo do código revisado, contado desde o merge-base com a `origin/main` desta
cópia. Num clone com a `origin/main` parada, e o ramo saído de uma main mais nova, o selo somava o código de outros PRs e saía
errado e calado. Medido em três resíduos de 2026-12-24 (KG-vps-574, KG-vps-621 e SAC-1001), trocando só a base.

Agora `onion_r56_base_fresh`, em `onion-regen-lib.sh`, confere a base antes do selo:

- **Um `git fetch` desta cópia, de até 15 minutos, basta**, se trouxe a própria branch-alvo do próprio `origin` na ponta que a
  cópia tem. É o que faz o conselho do aviso curar também onde a ida à rede do hook não autentica.
- Senão, **uma ida à rede** (`ls-remote`), com teto de 10 s, sem perguntar nada e sem apagar o comando de ssh da pessoa.
- **Base velha ou não medida**: o campo fica `pendente`, e o aviso diz a causa e o `git fetch`.
- A base é a que a biblioteca resolve, e não «main» fixo. Sem remoto `origin`, carimba como antes e avisa.

## Achados

1ª leitura, REPROVADO, cinco bloqueantes: com PR aberto o pendente barra o commit (decisão do core: serve, selo errado é pior);
no clone parcial, uma segunda ida à rede sem teto; na própria branch de integração, a base comparada não era a usada; sem o
comando `timeout` não havia teto; o conselho não curava com askpass ou plink.

2ª, REPROVADO, dois bloqueantes nascidos da cura: o fetch de um fork dispensava a conferência; a integração apagada no remoto e
velha aqui dava selo errado. O core pediu, à parte, o caso do fetch de outra branch e o mutante que olha só a hora.

3ª, REPROVADO, dois bloqueantes: a url `git@host:caminho` não era reconhecida no FETCH_HEAD; uma frase do aviso prometia um
commit que a REGRA 56 recusa.

4ª, APROVADO, com um limite novo, o primeiro da lista abaixo.

## Mutantes

Dezessete, todos mordem, cada um no caso (bf) da família `hook_regen_table`. A biblioteca de antes da cura falha no mesmo caso.

## Limites declarados

- O git grava a url sem o usuário e sem o `.git`. Dois repositórios que só diferem nisso (pastas `up` e `up.git`, ou o mesmo caminho
  relativo de dois usuários no mesmo host) passam por um só; se as duas mains estiverem paradas no mesmo commit, o selo errado
  ainda sai calado. No GitHub o caminho traz dono e repositório, e não acontece.
- `git fetch --append` conserva linhas antigas no FETCH_HEAD, e uma delas pode parecer recente. Não medido.
- Clone `--single-branch`, ou uma branch de integração local velha: o aviso se repete depois do conselho. É recusa, nunca selo.
- Vários resíduos no mesmo commit pagam uma ida à rede cada um.
- `ops/pr-finalize.sh` sem `--rebase` carimba por outro caminho e não confere a base: é a KG-vps-644.
- Remoto real por ssh ou https, plink e VS Code reais, macOS e bash 3.2 não foram exercitados: só remoto em pasta local, um git e um
  ssh de imitação. A trava da forja nega escrever `remote.*`, e a bancada não a contorna.
