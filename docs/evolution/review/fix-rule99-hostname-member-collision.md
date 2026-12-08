---
branch: fix/rule99-hostname-member-collision
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: 22cd6cb44b8dcf3ef30a894e5c12de85386ea1761e1e4009c08c07aa9871f9b3
reviewed_code_sha256: 214989e9cda6e53c5716a5626141bd61320723953e1f9c518d9deadd5a67e145
reviewed_head: d240d6d5f
findings_total: 12
findings_real: 11
findings_blocking: 0
tokens: 259954
duration_min: 19
findings_fixed: 9
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente opus isolado, não-fork, três passadas (746db4243 e d240d6d5f), prompt neutro sem a conclusão do autor"
nota: "tokens e duração somam as três passadas, medidos pelo uso que o harness devolve"
---

# Passada adversarial: `fix/rule99-hostname-member-collision`

## O que muda

SAC-926 (a REGRA 99 lia o hostname do notebook como caminho de máquina). Na máquina cujo hostname é igual ao id de um
membro do `members.yaml`, a REGRA 99 (Nó de .kg.yaml sem caminho de máquina, julgado pela classe) acusava 65 HARD
falsos sobre o nome do repo e travava todo commit dali. `machine_path.known_hosts` passa a não contar como host o
hostname do PROCESSO que é id de membro; a forma `HOST_FORM`, os hosts injetados e os `host:` das linhagens seguem
acusando. O modo humano da guarda diz o hostname que não julgou. Medido pelo refutador: 65 linhas no `--tsv` na
`origin/main`, 0 na branch. Prova pedida: os três commits passaram pelo pre-commit sem `--no-verify` (0 HARD).

## Achados

1ª passada (sobre a cura inicial, antes do commit): APROVADO com 6 não-bloqueantes, todos curados no 746db4243:
- a troca de caixa do incidente real sem caso → (n2) com mutante que tira o `.lower()`;
- `members:` de forma inesperada quebrava fora do `try` (rc 1 com traceback) → checagem de forma, (r) com mutante;
- `KG_MACHINE_PATH_PROCESS_HOST` vazio tirava o host real → a variável só SOMA host;
- o sombreamento era calado → o modo humano o diz (q);
- o comentário de limite não nomeava os outros consumidores → nomeados;
- atribuição morta no (o) → removida.

Também curado no mesmo commit, porque travava a prova: a família do pre-push montava `PATH=…:${PATH}` numa string com
divisão de palavras, e o PATH do WSL tem entradas com espaço; o `env` executava o pedaço (rc 127, vermelho também na base).

2ª passada (746db4243): APROVADO com 4 não-bloqueantes:
- o comentário dizia que os consumidores «limpam» texto (falso: um acusa, o outro recusa escrita) → corrigido (d240d6d5f);
- registro ausente sem caso próprio → (s);
- (q) sem mutante → mutante que apaga o print;
- a armadilha do `_ppc` não estava escrita junto dele → comentário;
- (limite) o silêncio medido na máquina sombreada e o risco de qualquer id sombrear → declarados no comentário e abaixo.

3ª passada (d240d6d5f, só o delta): APROVADO; 1 baixo (abaixo, como limite) e 1 informativo (o comentário do `_ppc` confere).

## Mutantes

(n) sem o sombreamento, o nome do membro volta a HARD · (n2) sem o `.lower()`, a caixa trocada volta a HARD · (r) sem
a checagem de forma, a guarda quebra sem julgar · (q) sem o print, o sombreamento some do modo humano. Todos mordem
(`lint-selftest.sh --families kg_machine_path`, 39 verdes; `--families pre_push` verde).

## Limites declarados

- Na máquina sombreada, o hostname citado como máquina (`conta@<hostname>`, `<hostname>.local`) passa calado; só as
  formas de caminho seguem. A guarda erra para o lado de calar, e o modo humano diz que não julgou.
- Qualquer id de membro sombreia, não só os adotantes: uma máquina da casa com hostname igual a um id também cala.
  Endurecer para `kind: adopter` fica como opção, sem caso medido que a peça.
- O contrato do grafo e o migrador herdam o mesmo silêncio e não o declaram na saída deles.
- O mutante do (q) confere só a ausência da frase: uma guarda mutada que quebrasse também passaria. Cura barata: exigir
  a linha de resumo `grafo(s)` no mesmo caso.
- O ciclo do card não abriu deste notebook: `engineer-cycle.sh begin SAC-926` saiu rc 2, porque o provider `jira` não
  tem adapter executável aqui. A REGRA 125 (PR de maquinaria traz carimbo do ciclo) fica com a sessão dona.
