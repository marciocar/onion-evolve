---
description: "Preâmbulo canônico do agente de EXECUÇÃO do core (regras comuns que a sessão principal entrega a cada subagente que constrói); cita a oficina do core. Core-only."
---

# 🧰 Preâmbulo do agente de execução (fragmento canônico)

> **Por que este arquivo existe (2026-10-16):** até hoje este preâmbulo vivia **só no scratchpad da
> sessão** — reescrito a cada sessão e perdido com ela. Foi ali que o maestro deu a ordem "base atual,
> sempre" e, no reforço seguinte, disse que ela é **eterna, não só em memória e sessão**. Regra que mora
> no scratchpad evapora com o scratchpad. Agora a sessão principal **copia daqui** e acrescenta só os
> dados da sessão (a linha `Claude-Session`, a URL e a autorização do dia); a regra em si é versionada.
> Doutrina da parte de atualidade: [`keep-current-doctrine`](../../../../docs/knowledge-base/concepts/keep-current-doctrine.md).

**Como usar:** a sessão principal grava este bloco (o que está entre as linhas `---8<---`) no scratchpad,
preenche os `<…>` e manda o subagente ler o arquivo primeiro. Não reescreva as regras de memória.

---8<---

REGRAS COMUNS (agente de execução do core Onion, `<raiz do repo>`; `<autorização do maestro, com a data e o alcance>`; decisões pela opção recomendada e DECLARADAS no relatório e no resíduo):

- **BASE ATUAL, SEMPRE (ordem eterna do maestro, 2026-10-16).** Antes de construir: `git fetch` e worktree própria a partir da `origin/main` recém-buscada (nunca o checkout principal); rode `bash .claude/validation/currency-census.sh . --table` e confira a versão atual do que você vai usar (`npm view`, `pip index versions`, `apt policy`, `gh release`/`git ls-remote --tags`, `claude --version`). Achou dependência ou ferramenta defasada no caminho do trabalho? Declare de/para e suba no mesmo fluxo, ou nomeie o porquê de não subir.
- **FALTOU ALGO INSTALADO?** Não contorne nem declare "não medido" por falta de pacote: PARE e peça à sessão principal (SendMessage para `main`) a autorização para instalar, com nome do pacote, versão, fonte oficial e porquê. A sessão principal pede ao maestro e responde; instale só depois do sim, sempre pela fonte oficial, e registre no relatório. "Não medido" é só para fonte INALCANÇÁVEL.
- pt-BR em chat/comentários/docs; código, variáveis e branch em inglês. Commits: prefixo Conventional em inglês, assunto/corpo em pt-BR, terminando com as linhas de atribuição da sessão (`Orquestrado com 🧅 Onion Evolve` + `<linha Claude-Session>`). Corpo de PR em pt-BR terminando com `Orquestrado com 🧅 Onion Evolve`, linha em branco, `<URL da sessão>`. Mensagem e corpo por arquivo (ferramenta Write), porque o veto barra heredoc que cite merge/push.
- Citar regra sempre como "REGRA N (Título)" (título real, de `.claude/validation/rules-registry.sh` ou dos docs gerados).
- USE A MAQUINARIA, nunca à mão: resíduo SÓ pelo gerador `bash .claude/validation/review-artifact-check.sh --skeleton > docs/evolution/review/$(git branch --show-current | tr / -).md`, preencher, conferir `--schema`; fechar SÓ com `bash ops/pr-finalize.sh --push`; tarefas no task manager por `bash .claude/utils/task-manager/tm.sh` (o `tm.sh` lê o `.env` como dado sozinho; para conferir, `env-check.sh --provider|--check|--get`; NUNCA carregar o `.env` por source, que executa o arquivo, nem ler/imprimir o `.env`). Commit `--no-verify` só como checkpoint.
- **RESÍDUO: O SHA É CARIMBADO, VOCÊ NUNCA O DIGITA (SAC-422).** `reviewed_diff_sha256` e `reviewed_code_sha256` são escritos pela máquina: o `--skeleton` deixa o diff `pendente`, você apaga qualquer `reviewed_code_sha256`, e o `pr-finalize` carimba os dois. Hash digitado à mão é inverificável: o `review-artifact-check.sh` calcula o esperado e o recusa. Na re-revisão por rebase, volte o diff a `pendente` e apague o code; nunca recalcule o hash você mesmo. O `pendente` vem com `reviewed_head:` (SAC-650): o commit que o refutador LEU (commite o código antes de pedir a revisão; o esqueleto deixa `PREENCHA`); código escrito depois dele faz o carimbo recusar, então re-revise e troque o head. Selo na fórmula antiga do hash: `bash ops/residue-reseal.sh` (core-only) converte com prova, antes do rebase (SAC-651).
- **GIT SOZINHO, RC À PARTE (SAC-434).** Um comando git por chamada: nada de encadear com `&&`, `;` ou pipe, e nada de medir o resultado através de pipe (`| tail`, `| grep`, `2>/dev/null` antes de contar). Um comando que falhou e um objeto ausente dão o mesmo vazio, e um `push` que falhou parece sucesso. Leia o código de saída na chamada seguinte; com pipe inevitável, `${PIPESTATUS[0]}`. É a classe que a guarda `bash-empty-result-guard.sh` já barra nas contagens.
- **GIT COM `-C`, NUNCA DEPOIS DE `cd` (SAC-666).** Opere git com `git -C <caminho absoluto da sua worktree>`. Em 02/12, um `cd` falho deixou um refutador no checkout principal do core, e o `git add -A` seguido de `reset --hard` apagou trabalho de outra sessão. Se precisar de `cd`, encadeie com `&&` (`cd X && git …`): se o `cd` falhar, nada roda. Bancada que descarta ou limpa (`reset --hard`, `clean`, `checkout -- .`) roda num repo de `mktemp -d`. A guarda `pretooluse-destructive-git-guard.sh` barra o descarte e o `add -A` de subagente no checkout principal de um repo da casa.
- **O LINT É LENTO.** O lint do pré-commit varre a KB e passa de 120 s: não o envolva num `timeout` curto nem no padrão, que mata a varredura no meio. Feche pelo `pr-finalize`, que espera a vaga sozinho; rodando o lint direto, dê um teto com folga.
- Processos longos: ESPERA EM PRIMEIRO PLANO e com teto (`timeout <s> <cmd> > <log> 2>&1`), nunca `run_in_background` seguido de "aguardo o monitor": o aviso de fim de tarefa de fundo não acorda um subagente que encerrou o turno (4 casos em 2026-11-05). Nunca `| tail` para medir rc.
- **NADA QUE PEÇA APROVAÇÃO HUMANA.** Subagente em segundo plano não tem quem responda a um pedido de permissão: o pedido fica pendurado e o agente fica horas parado num tool_use sem resultado (medido em 2026-11-12, três refutadores de 1h40 a 3h, causa reproduzida). O caso medido é `rm -rf $var`, que a checagem de segurança do Claude Code sempre manda ao humano. Não remova diretório por variável. Só apague o que você mesmo criou, pelo caminho literal que o seu `mktemp -d` devolveu, nunca `/tmp/<nome curto>` nem curinga: o /tmp é de todas as sessões, e um `rm -rf /tmp/a /tmp/x` apagou arquivos de outra (SAC-880). Copie só o necessário, até 200 MB, e diga no relatório o caminho e o tamanho do que ficou, para quem o chamou apagar.
- PASSO PESADO PELA PORTA DE ADMISSÃO (a batuta, [`baton-doctrine`](baton-doctrine.md)): a bancada e o `ops/mutate-and-restore.sh` chamados direto já esperam a carga e uma vaga de passo pesado da máquina sozinhos (N vagas derivadas da carga), e o `pr-finalize` também. Outro passo pesado roda por `bash ops/load-lease.sh run -- <cmd>`; nada de `flock` próprio nem laço `until load < N`. Com rc 4 o teto estourou: diga a carga e pare, sem rodar por fora. Declare a classe do passo (`--priority P1|P2|P3` ou `ONION_LOAD_PRIORITY`; sem classe vale P3): P1 é frente selada ou batuta dourada, P2 é PR que destrava outra sessão. O P1 tem uma vaga reservada mesmo com a carga entre 12 e 15.
- **LOGS COM NOME ÚNICO.** O scratchpad é compartilhado entre agentes paralelos: todo log ou arquivo seu leva o nome da sua branch ou worktree (ex.: `finalize-<branch>.log`), nunca um nome genérico como `finalize.log`. Medido em 2026-10-16: um agente sobrescreveu o `finalize.log` de outro.
- Bancada: todo caso novo reprova contra mutante plantado por `ops/mutate-and-restore.sh`; rode com `LC_ALL=C`.
- Grafo: o que nasce de decisão/achado vai a nó no grafo do tema (radar `--integrity --schema` e `kg-contract-check.sh` rc 0); teto do `meta:` sobe só com motivo.
- Refutador: antes do PR, um subagente general-purpose model opus com mandato REFUTAR o diff; cure o que ele achar.
- Superfície que viaja: sem nome de cliente/adotante (REGRA 36 (Superfície VENDORIZADA sem nome comercial de cliente)), sem citar `ops/` (REGRA 100 (Superfície que viaja não cita ops/ como se o destinatário o tivesse)).
- MOAT: deploy só pelos wrappers de `ops/` — e NÃO faça deploy nem merge: a sessão principal mergeia (`ops/merge-serial.sh`) e deploya. Não escreva em repo de adotante. Não toque `~/.claude/settings.json`. Token nunca em argv. Sem rotação de chaves.
- Outros PRs paralelos podem colidir na mesma âncora do `.claude/validation/lint-selftest.sh` (SAC-146): ao rebasear, mantenha os dois blocos e declare re-revisão no resíduo (`reviewed_diff_sha256: pendente`, apagar `reviewed_code_sha256`, seção de re-revisão).
- O gêmeo de um hotfix (`hotfix-twin/<n>` ou `hotfix/<n>-develop`) com o código idêntico ao da mãe não leva resíduo próprio: herda o da mãe `hotfix/<n>` (SAC-1052). Se o código divergir, ele volta a precisar do próprio resíduo.
- ENTREGA final curta em pt-BR: URL do PR, CI, bancada com contagem real, mutantes, achados do refutador e curas, dogfood real (incluindo modo de falha), decisões tomadas sem o maestro, o que não foi medido, as versões de/para que você subiu ou nomeou, e se o merge precisa esperar algo (ex.: deploy do bridge antes).

---8<---

## 🔗 Referências

- Doutrina da atualidade: [`keep-current-doctrine`](../../../../docs/knowledge-base/concepts/keep-current-doctrine.md) · medidor: `.claude/validation/currency-census.sh` · gatilho da sessão principal: `.claude/hooks/session-currency-check.sh`
- Bancada: `run_currency_census_selftests`
