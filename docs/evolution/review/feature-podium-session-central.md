---
branch: feature/podium-session-central
pr: 1804
date: 2026-11-30
reviewed_diff_sha256: 3e2a1d16c0ae15992969b04f0b45279d0e926010a3dfec865bcd6ef2d99f0662
findings_total: 39
findings_real: 35
tokens: 438559
duration_min: 8
findings_fixed: 28
verdict: REPROVADO_E_CURADO
elenxo: sim
reviewer: 3 refutadores em paralelo (subagentes), um por lente — maquinaria, o artefato mente?, pelo lado do adotante — sobre a cópia congelada a952ac22c
nota: "findings_real desconta 4 duplicados entre lentes (o teste preso ao nome da pasta veio das três). duration_min é a parede do refutador mais lento (8,2 min); a triagem e as curas vieram depois, na mesma sessão. 7 reais ficaram como limite declarado por decisão do maestro."
---

# Passada adversarial: `feature/podium-session-central`

## O que muda

O PR traz o Pódio (`.claude/utils/podium/`): uma central local das sessões do Claude Code de um repositório, no
navegador, com a Mestra, uma sessão que orquestra as outras. Junto vêm a esteira de merge e o aprendizado da
Mestra. O desenho e o veredito do uso real estão no RFC-0006 (`docs/evolution/rfc/rfc-0006-podium-session-central.md`,
§16). O PR também acrescenta à skill `onion-wizard` a pergunta, sempre opcional, de instalar o Pódio depois de um
adopt, create ou update.

## Achados

Os três refutadores reprovaram. A seguir, por grupo, com o desfecho de cada um.

**Curados neste PR, com teste novo quando há código (241 → 243 testes):**
- **Esteira, merge depois de cancelar.** A thread do motor e a do HTTP mexiam no mesmo lote sem trava. Medido:
  um cancelar respondido no meio de um tick deixava o merge acontecer. Agora há um `RLock` nas mutações.
- **Esteira, marcador citado no meio da frase.** `ESTEIRA OK #N` dentro de "quando terminar respondo…" encerrava a
  sessão com a pipeline rodando. Agora o marcador só vale numa linha própria.
- **Caracteres de controle.** O `send-keys -l` repassava Ctrl-U, ESC e Ctrl-C ao TUI, o que foi medido num tmux
  isolado. Agora são removidos na digitação.
- **Guarda do código.** Havia três falhas: (a) ela dependia do nome da pasta do clone e o teste falhava fora de
  `onion-pessoal`; (b) um `cd` para dentro do repositório do Pódio isentava a sessão; (c) no layout vendorizado ela
  se desligava sozinha e, ao mesmo tempo, vetava trabalho normal em worktrees irmãs. Agora decide pelo caminho
  resolvido do código e pelo repositório atendido (vindo do diretório de estado), e cobre os dois layouts em teste.
- **Desvios do veto da Mestra.** Passavam `PODIUM_SLOT=`, `env -u`, `unset`, `cd .claude/podium && cat t*n`,
  `tmux` por caminho absoluto e leitura do token por `./`, `../` ou por Grep a partir de um ancestral. Agora são
  vetados, com teste.
- **Primeiro pedido de sessão criada pela Mestra.** Ia cru, aceitando "!" e sem assinatura. Agora segue a regra
  da resposta.
- **A Mestra trazia sessão do terminal**, o que fazia SIGTERM no `claude` do maestro. Agora é recusado.
- **Ajudante vencida deixava o `claude` órfão.** Agora o grupo inteiro é encerrado (`killpg`).
- **`__pycache__` no repositório atendido.** Agora há `sys.dont_write_bytecode`.
- **Dados do adotante nos exemplos e testes** (ids do ClickUp, nomes de task, nome do check). Trocados por
  exemplos neutros.
- **Texto que mentia, corrigido no RFC e no README:**
  - "o hook nunca bloqueia", quando ele nega de propósito;
  - a proteção de segredos lidos no cartão, que nunca foi construída e agora é pendência declarada (o README diz
    o que o spool guarda);
  - a colagem por `paste-buffer` e o "enviar mesmo assim", superados no uso;
  - o D16 dizia "tira do lote", e o código para a esteira;
  - contagens defasadas;
  - anexos de texto não declarados;
  - "age só pelo mestra-ctl";
  - caminhos pessoais nas instruções;
  - o comentário com o detalhe da conta.

**Limite declarado, por decisão do maestro (2026-11-30), no RFC §16 e no README:**
- texto depois de um comando "/" da lista sai sem assinatura;
- a delegação não confere se o PR é da sessão indicada;
- sessão encerrada antes de confirmar a pipeline conta como parada inofensiva;
- check pendente segura a esteira sem prazo;
- a ajudante fica numa sessão só pelo prompt;
- o veto contra a Mestra usar o token do maestro é por texto, porque ela roda com o mesmo usuário;
- os 15 min de "mãos fora" não contam o que o maestro digita direto no terminal.

Cada um vai com o porquê, para o core opinar.

**Limite do ambiente, declarado:** WSL2, a função `claude` do `.bashrc`, GitFlow com merge commit, ClickUp como
task manager, e o nome da sessão no tmux pelo nome da pasta.

**Não real ou cosmético (4):** `ResourceWarning` na suíte; e contagens de uso que só existem no disco do
adotante (NÃO MEDIDO por uma lente, não falso).

## Mutantes

Os HARD de maquinaria passavam pela suíte antiga. Cada cura trouxe o teste que o refutador mostrou faltar:
- `test_marker_counts_only_on_its_own_line`;
- `test_cancel_during_a_slow_tick_never_merges_after_it`;
- `test_control_characters_never_reach_the_tui`;
- `test_vendored_layout_guards_the_code_but_not_the_project`;
- `test_a_cd_into_the_podium_repo_does_not_open_the_door`;
- `test_review_bypasses_are_closed`;
- `test_first_prompt_of_a_new_session_follows_the_reply_rules`;
- `test_bringing_a_terminal_session_is_the_maestros`.

A suíte passa numa cópia com outro nome de pasta e ambiente limpo (`env -i`), que era onde ela falhava.

## Limites declarados

- **Os testes do Pódio não rodam no CI do core.** Nenhum workflow chama o `unittest` de `.claude/utils/podium/tests`.
  Ligar a suíte ao gate é decisão do core.
- **O lint local não varreu nomes privados de cliente.** A fonte privada de termos não existe nesta máquina, e o
  CI tem o secret.
- **O Python local é 3.12.3, e o CI usa 3.15.** Sem regressão esperada, porque o código é só biblioteca padrão.
