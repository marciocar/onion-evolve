# O Arquiteto do ecossistema: o que usamos, o que testamos e o que deixamos

> **Versão**: 1.2.0 | **Última atualização**: 2026-12-30 | **Categoria**: Conceitos
> O Arquiteto responde por bibliotecas, padrões, ferramentas e ambiente. Ele mantém um registro por
> repo, em que cada item tem anel, dono e evidência, e um conferidor que diz o que está de pé, o que
> foi violado e o que ninguém mediu.

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.2.0 |
| **Data de Criação** | 2026-12-24 |
| **Última Atualização** | 2026-12-30 |
| **Categoria** | Conceitos |
| **Origem** | Decisão do maestro de 2026-12-21, card KG-272 |
| **Peças** | `docs/onion/architecture-registry.yaml` (o registro) · `.claude/validation/architecture-registry-check.sh` (o conferidor e o medidor) · `/meta:architect` (o comando) |
| **Bancada** | família `architecture_registry` de `.claude/validation/lint-selftest.sh` |
| **Padrões-irmãos** | [base atual, sempre](keep-current-doctrine.md) · [um dono por repo](one-owner-orchestrated-writers.md) |

---

## 1. A pergunta que ele responde

«Isto que vamos usar já foi escolhido, por quem, com que prova, e continua de pé hoje?»

Sem registro, a resposta depende de quem lembra. Em 2026-12-24 uma prévia 3D subiu com a planta errada
e deixou três estações fora da tela, sem aviso (card KG-272): nada dizia qual era o padrão nem conferia o
resultado.

## 2. Os três anéis

| Anel | Quer dizer | O que se exige |
|------|------------|----------------|
| `emerging` | em estudo; ninguém depende dele | dono e evidência do estudo |
| `in_use` | em uso; o trabalho depende dele | dono, evidência e, quando existir, o comando que o confere |
| `retiring` | em saída; não se usa em trabalho novo | o mesmo, mais o prazo em `retire_by`; prazo vencido avisa a dona e não reprova |

## 3. Quem é dono de quê

- **O dono do item** (`owner`) mantém o item de pé e responde quando ele aparece violado.
- **O Arquiteto** cuida do registro: o que entra, em que anel, e o que está sem conferência.
- **A sessão dona do repo** escreve o registro daquele repo.
- **O maestro** decide o que muda a direção: adotar, trocar ou aposentar um padrão.
- **Em decisão de desenho**, o Arquiteto dá parecer antes de a pergunta ir ao maestro ([a regra](execution-gateway.md#8-o-arquiteto-nas-decisões-de-desenho)).

## 4. Ler o resultado

```bash
bash .claude/validation/architecture-registry-check.sh         # só a forma
bash .claude/validation/architecture-registry-check.sh --run   # roda o comando de cada item
bash .claude/validation/architecture-registry-check.sh --report # o relatório do /meta:architect
```

O `--report` junta o registro às dissecações e às rodadas de radar. Ele diz o que está de pé, violado, vencido,
entrando e saindo, e o que emergiu e ainda não está no registro. Item conferido há mais de 30 dias está vencido.
A saída é rc 1 quando há item vencido ou violado, e rc 2 quando faltou medir. O 1 vence o 2, então olhe as lacunas,
contadas na primeira linha: fonte ausente, data ilegível e chave repetida num grafo são lacunas, nunca zero.
O texto que vem dos grafos sai cercado: é dado, não instrução.

- **de pé**: o comando rodou e confirmou.
- **VIOLADO**: o comando saiu com rc 1. Ou ele negou o item, ou quebrou com esse código; rode-o à mão para
  saber qual. A saída é rc 1.
- **não medido**: o comando não conseguiu medir ou passou do teto. Nunca conta como de pé; a saída é rc 2.
- **declarado**: não há comando. Ninguém conferiu, e o resumo diz quantos são.

«De pé» vale só para o que o comando mede. O campo `what` diz esse limite quando ele importa.

## 5. Como um repo da família escreve o próprio registro

1. Crie `docs/onion/architecture-registry.yaml` com a lista `items`, na forma descrita no cabeçalho do conferidor.
2. Registre só o que você mediu agora, com a evidência: caminho do repo, nó `arquivo.kg.yaml#ID` ou URL pública.
3. Se já existe um conferidor para o item, chame-o em `check.cmd`. Não o reescreva.
4. O comando sai 0 (de pé), 1 (violado) ou 2 (não mediu), roda em segundos e só lê.
5. Prove as duas pontas numa cópia: quebre o que o item afirma e veja VIOLADO; tire a fonte e veja não medido.
   Exceção: se a evidência é a própria fonte, apagá-la é erro de forma, e nenhum item roda; prove o comando à parte.
   Muito conferidor sai 0 mesmo quando acusa ou não mede: leia a saída dele, não só o código.
   Se não der as duas, o item fica sem `check`, com o limite escrito no `what`.
6. Sem comando, deixe o item sem `check`. Declarado é honesto; verde inventado não é.
7. Rode o conferidor. De fora do repo, use `--repo <dir>`.

O registro é código: `--run` executa os comandos dele. Por isso, o registro de outro repo só executa com
`--run-foreign`, depois de lido.

## 6. O que esta fatia ainda não faz

- O relatório mostra o que veio do radar e das dissecações, mas não escreve no registro: o item entra à mão.
- Não há regra no lint: só a bancada confere a forma do registro deste repo, e ninguém roda o `--run` por agenda.
- Não confere se uma cena cabe na tela. Esse medidor fica no repo que desenha a cena, na mesma forma.

## 7. Quem reprova traz a cura

O maestro mandou, em 2026-12-29: «se ele reprovar tem que dizer a cura e voce fazer executar». Em 2026-12-30, completou:
«se o arquiteto reprovou e deu a cura, voce faz e SE NECESSARIO ELE avalia novamente com a sua correção e argumentação».

Reprovar sem dizer a saída devolve o problema a quem pediu. Por isso, todo parecer que reprova ou pede ajuste traz
**uma** cura, com cinco campos:

| Campo | Exemplo |
|---|---|
| a peça | a ponta da batuta, na mesa da Regência |
| o que mudar | o tamanho da luz |
| o valor exato | de 0,02 para 0,05 |
| por que resolve | passa a ser vista na distância normal da câmera |
| como conferir | foto nova, da mesma posição, ao lado da antiga |

Os valores acima são só exemplo. Faltou um campo, o parecer volta ao Arquiteto.

Sem evidência para o valor exato, a cura é a medida que falta: o que medir, com que comando e que resultado decide. Sem
cura conhecida, ele escreve «Cura: não achei», com o que tentou, e a sessão leva o caso ao maestro.

Se a cura é escolher outra opção, o parecer diz qual, e a pergunta vai ao maestro.

Depois do parecer, quando o maestro já escolheu (se ainda não, a cura vai junto da pergunta e espera a resposta; só a que
é medir e não muda nada roda antes, e o resultado volta ao Arquiteto):

1. **A sessão que pediu** (no ecossistema Onion, o core) faz a cura, no mesmo turno: executa no próprio repo; no repo de
   outra sessão, manda à dona.
2. **A dona** executa, ou chama quem execute ([um dono por repo](one-owner-orchestrated-writers.md)). Quem
   discorda da cura, ou acha saída melhor, diz o motivo, e o caso segue pelo item 4.
3. **Quem pediu confere** o resultado pelo campo «como conferir», e só então a peça é dada como
   pronta. O merge segue o caminho da casa. Se quem pediu também executou, outro agente confere.
4. **O Arquiteto avalia de novo só se for necessário**: a correção feita é diferente da cura, a conferência não passou ou
   deixou dúvida, quem executa discorda, ou a cura era só medir (esse resultado volta sempre, e não conta como
   reavaliação). Ele recebe a correção, a prova e o argumento, e responde no mesmo formato:
   concorda, ou traz outra cura. O argumento pode mudar o parecer. Cura que muda a peça, feita como
   escrita e conferida, não volta a ele. Duas reavaliações sem resolver, por desacordo ou porque a cura falhou: a sessão leva o caso ao maestro, com os dois lados e o que foi tentado.
5. **O maestro recebe o relato**: o que foi reprovado, a cura e a prova. Se houve reavaliação, também
   o argumento e a resposta. Não recebe a pergunta de novo.

Ainda se pergunta ao maestro quando a cura muda algo que ele já escolheu, ou pede segredo, mudança de trava, deploy ou
ato sem volta. A cura não amplia a autorização de ninguém.

Hoje isto é regra escrita: nenhum programa confere os cinco campos.
