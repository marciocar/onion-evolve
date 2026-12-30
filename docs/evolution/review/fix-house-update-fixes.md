---
branch: fix/house-update-fixes
pr: pendente
date: 2026-12-30
reviewed_diff_sha256: d328cdbbeded86ff19ed45c60effc1511073fbffe6bd4726ccb83121fc612248
reviewed_code_sha256: 5a5d7e82875113e55ab1517244b069183f9f624ec87f88f5ffea34b82ebcfab9
reviewed_head: 486cad4a93b8cfd54741123e8879454ac5ef333b
findings_total: 12
findings_real: 12
findings_blocking: 2
tokens: 271000
duration_min: 7
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: leitor isolado, em outra máquina, só leitura
nota: "três leituras: a 17ecf19d reprovou (cerca de 230 mil tokens, 4min16s); o delta até a 18ecfb3f foi aprovado (cerca de 41 mil, 1min37s); o delta até a 486cad4a foi aprovado em cerca de 1 min, lido pela sessão da outra máquina, que não escreveu o código, sem tokens medidos à parte"
---

# Passada adversarial: `fix/house-update-fixes`

## O que muda

Oito consertos no processo que atualiza o Onion nas casas (KG-vps-976), achados nas atualizações de 30/12/2026. O código roda no repo dos outros, então as leituras olharam primeiro o que podia tocar arquivo do dono.

## Achados

Bloqueavam, e foram curados:

- **Arquivo de exemplo de ambiente do dono no commit.** Rodado de dentro da casa, o `durable-commit.sh` comparava o arquivo com ele mesmo e o deixava entrar. Agora o arquivo tem de ser outro, ter o mesmo conteúdo e estar rastreado na fonte; a última condição fecha também o caso da worktree irmã.
- **Nota do dono apagada.** O `stamp-adoption-graph-pin.sh` apagava o que o dono escrevesse na narrativa do nó. Agora só a frase da máquina é trocada.

Não bloqueavam, e foram curados:

- O relatório trocava informação útil por «[caminho local]» e mexia em texto do `git log`.
- A linha final do `vendor-branch.sh` afirmava sobre a remota sem conferir, em dois casos.
- A lista de chaves retiradas aceitava nome parcial ou vazio.
- A troca de caminho alcançava URL.

Antes da primeira leitura, a versão inicial do merge de configuração apagava ajuste próprio da casa. Foi refeita: só sai a chave listada em `hook-keys-retired.tsv`.

## Mutantes

Cada caso novo tem o seu mutante, e todos morrem. As doze famílias tocadas deram 327 casos verdes na 486cad4a, sem falha e sem pulo.

## Limites declarados

- No relatório, o caminho da casa do usuário ainda passa depois de colchete, `<`, vírgula, `|`, `«`, `**`, `-I` ou em `file://`. Está no KG-vps-977.
- Sem caso próprio: o pulo declarado da bancada de cota, o ramo `KIT = ROOT` dela e o motivo «o remoto não tem a branch». Também no KG-vps-977.
- Onde a fonte declara `timeout` numa entrada do Onion, vale o da fonte, como antes.
- Casa que tenha a escada de modelos e um `fallbackModel` próprio diferente pode ver a REGRA 70 (fallbackModel é projeção da escada) reprovar. Não foi medido em casa real.
