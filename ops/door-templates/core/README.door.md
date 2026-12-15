<div align="center">

<img src="docs/onion/assets/onion-core-hero.svg" alt="Onion Evolve: método, guardas e memória para o seu agente de IA. Produto, engenharia e governança, para Claude Code." width="100%">

<br>

![Comandos](https://img.shields.io/badge/comandos-{{COMMANDS}}-D97757)
![Agentes](https://img.shields.io/badge/agentes-{{AGENTS}}-D97757)
![Skills](https://img.shields.io/badge/skills-{{SKILLS}}-D97757)
![Regras que reprovam](https://img.shields.io/badge/regras_que_reprovam-{{RULES_HARD}}-8A2BE2)
[![Código: MIT](https://img.shields.io/badge/código-MIT-3FB950)](LICENSE)

**[Comece agora](#-comece-em-dois-minutos) · [O ciclo](#-da-ideia-ao-pull-request) · [As guardas](#%EF%B8%8F-guardas-que-dizem-não) · [A memória](#-memória-que-se-confere) · [Perguntas](#-perguntas-frequentes) · [O que vem na caixa](#-o-que-vem-na-caixa)**

</div>

---

Agentes de IA escrevem código rápido. O difícil é o resto: lembrar por que algo foi decidido, seguir o
processo até o fim e não declarar pronto o que ninguém conferiu.

O **Onion Evolve** coloca esse resto dentro do [Claude Code](https://code.claude.com/docs). Ele é uma
pasta `.claude/` que você instala no seu projeto, com o ciclo inteiro de trabalho em comandos e com
guardas que **barram** o passo errado, em vez de só aconselhar.

| Sem método | Com o Onion |
|---|---|
| A decisão de ontem se perde na conversa | A decisão vira um nó no grafo, com origem e data |
| O agente diz «pronto» e você confia | Uma regra mede e reprova o que não está |
| Cada pessoa usa a IA de um jeito | O time inteiro percorre o mesmo ciclo |
| A sessão caiu e o contexto foi junto | `/catch-up` reconstrói onde você parou |
| O segredo do `.env` entra na conversa | O gancho barra a leitura direta antes de ela acontecer |

<p align="center"><img src="docs/onion/assets/onion-core-map.svg" alt="Você fala com os comandos, que acionam agentes; as guardas conferem e o grafo guarda as decisões para a próxima sessão" width="100%"></p>

### Por que não basta um `CLAUDE.md`?

Porque instrução é conselho: o modelo lê, concorda e, numa conversa longa, esquece. O Onion usa três
mecanismos que não dependem de o modelo lembrar:

1. **Ganchos** que rodam antes da ação e a impedem.
2. **Regras** que conferem a entrega e reprovam, na sua máquina e no CI.
3. **Um grafo versionado** que guarda o porquê de cada decisão fora da conversa.

> **In English:** Onion Evolve is an executable method for Claude Code: commands, agents and deterministic
> guards that take an idea from product to pull request. The documentation is in Brazilian Portuguese.

## 🚀 Comece em dois minutos

Você precisa do Claude Code, `git`, `bash`, `jq` e Python 3 com PyYAML.

**1. Conheça por dentro**

```bash
git clone https://github.com/marciocar/{{SLUG}}.git
cd {{SLUG}} && claude
```

Na sessão, rode `/warm-up` para carregar o contexto e `/onion` para perguntar o que quiser: «por onde
começo?», «qual comando usar para uma correção urgente?».

**2. Leve para o seu projeto**

Na mesma sessão, aponte para a pasta do projeto, ou para a URL git dele:

```
/meta:adopt ~/meu-projeto
```

Ele trabalha numa branch própria (`onion/adopt`), mostra a diferença e espera a sua confirmação antes de
copiar os arquivos. Funciona em projeto novo, legado ou regulado.

**3. Comece a usar**

Revise a branch `onion/adopt`, integre no seu projeto e abra o `claude` lá dentro. O primeiro comando pode
ser `/onion`.

## 🔄 Da ideia ao pull request

```mermaid
flowchart LR
  A["💡 /product:collect<br>anota a ideia"] --> B["🔍 /product:refine<br>esclarece"]
  B --> C["🏗️ /engineer:start<br>contexto e arquitetura"]
  C --> D["📋 /product:task<br>decompõe"]
  D --> E["⚙️ /engineer:work<br>fase por fase"]
  E --> F["✅ /engineer:pre-pr<br>confere tudo"]
  F --> G["🚀 /engineer:pr<br>abre o PR"]
```

Cada etapa deixa um artefato, e você pode parar e retomar em qualquer uma. Quer
conduzir o card inteiro sem perder etapa? `/engineer:cycle` mede o que cada uma entregou e recusa avançar
quando falta. Ele conduz, não tranca: o atalho continua possível, só deixa de ser invisível.

O card mora onde o seu time já trabalha:

| Onde ficam as tarefas | Comandos do ciclo | `/engineer:cycle` |
|---|---|---|
| Linear | conector executável | funciona |
| ClickUp | conector executável | suportado, ainda sem uso real medido; a lista precisa de um status de revisão |
| `kg`: arquivos seus, sem serviço externo | conector executável | funciona |
| Jira, Asana, Zoho Projects | adaptador documentado, que o agente segue pela API | ainda não |

## 👥 O que muda para cada pessoa

<table>
<tr>
<td width="50%" valign="top">

**👩‍💻 Quem desenvolve**

Começa cada tarefa com contexto e arquitetura escritos, para quando quiser e retoma sem reexplicar tudo.

`/engineer:start` · `/engineer:work` · `/catch-up`

</td>
<td width="50%" valign="top">

**🧭 Quem lidera a técnica**

Padroniza o ciclo do time e deixa a conferência repetitiva com a máquina. A revisão humana cuida do que importa.

`/engineer:cycle` · `/engineer:pre-pr` · `/meta:decide`

</td>
</tr>
<tr>
<td width="50%" valign="top">

**💡 Quem cuida do produto**

Transforma ideia solta e transcrição de reunião em tarefa clara, estimada e rastreável.

`/product:collect` · `/product:extract-meeting` · `/product:estimate`

</td>
<td width="50%" valign="top">

**⚖️ Quem responde por governança**

Gera documentação de apoio para ISO 27001, ISO 22301, SOC 2 e PMBOK, com especialistas dedicados.

`/docs:build-compliance-docs` · `@security-information-master`

</td>
</tr>
</table>

## 🛡️ Guardas que dizem não

Instrução o modelo pode esquecer. Um gancho que sai com código 2 impede a ação antes de ela acontecer.
Esta é a resposta real, abreviada, quando o agente tenta abrir o seu `.env`:

<p align="center"><img src="docs/onion/assets/onion-core-guard.svg" alt="Terminal: o agente tenta ler o arquivo .env e a guarda nega, indicando o caminho seguro" width="100%"></p>

Há guardas também para force-push na branch de produção e para o descarte de trabalho não commitado no
checkout principal. E o Onion traz {{RULES}} regras de conformidade, {{RULES_HARD}} delas com poder de
reprovar. Cada repositório roda as que valem para o papel dele, com um comando:

```bash
bash .claude/validation/lint-artifacts.sh
```

O mesmo comando serve no seu CI. A lista do que cada regra previne está em
[`lint-rules.md`](.claude/validation/lint-rules.md).

> As guardas são uma camada de conformidade, não uma fronteira de segurança. Elas evitam o erro do dia a
> dia e não substituem permissões, revisão humana nem isolamento.

## 🧠 Memória que se confere

Decisões, evidências e dúvidas ficam num grafo em YAML, versionado junto com o código. O radar lê o grafo
e responde, sem gastar tokens, o que está aberto, o que se contradiz e o que envelheceu (saída resumida):

<p align="center"><img src="docs/onion/assets/onion-core-radar.svg" alt="Terminal: o radar lista as decisões por peso, o que está em aberto e a integridade do grafo" width="100%"></p>

Veja no seu terminal, com o exemplo que já vem no repositório:

```bash
bash .claude/validation/kg-radar.sh vendor/kg-ssot/spec/examples/decision.kg.yaml
```

Comece o seu com `/meta:kg novo minha-investigacao`. O guia é curto:
[primeiros passos com o grafo](docs/knowledge-base/concepts/kg-getting-started.md).

## 📦 O que vem na caixa

| | Quantos | Para quê |
|---|---:|---|
| **Comandos** | {{COMMANDS}} | Os passos do trabalho, do produto ao PR |
| **Agentes** | {{AGENTS}} | Especialistas em revisão, testes, arquitetura, compliance e mais |
| **Skills** | {{SKILLS}} | Capacidades que o Claude Code ativa sozinho quando cabem |
| **Bases de conhecimento** | {{KBS}} | Doutrina e padrões que os agentes consultam |
| **Regras** | {{RULES}} | O que o Onion confere por máquina, conforme o papel do repositório |

Os números saem do próprio repositório a cada publicação: [inventário completo](docs/onion/inventory.md).

<details>
<summary><b>Conheça alguns dos agentes</b></summary>

<br>

| Área | Agentes |
|---|---|
| Desenvolvimento | `@react-developer` `@nodejs-specialist` `@postgres-specialist` `@c4-architecture-specialist` |
| Revisão e testes | `@code-reviewer` `@test-engineer` `@test-planner` |
| Produto | `@product-agent` `@task-specialist` `@story-points-framework-specialist` |
| Governança | `@iso-27001-specialist` `@iso-22301-specialist` `@soc2-specialist` `@pmbok-specialist` |
| Segurança e infraestrutura | `@linux-security-specialist` `@docker-specialist` |

Não sabe qual chamar? Pergunte ao `/onion`.

</details>

**Alguns comandos para experimentar**

| Quero… | Comando |
|---|---|
| Retomar de onde parei | `/catch-up` |
| Documentar a arquitetura de um projeto existente | `/docs:build-tech-docs` |
| Transformar a transcrição de uma reunião em decisões e tarefas | `/product:extract-meeting` |
| Decidir pendências com opções e recomendação | `/meta:decide` |
| Conectar Jira, ClickUp, Asana ou Linear | `/meta:setup-integration` |
| Criar um agente sob medida para o meu time | `/meta:create-agent` |

## 🧅 Qual porta é a sua

| Porta | Para quem |
|---|---|
| **onion-core** (aqui) | Empresas e times: tudo, inclusive levar o Onion a outros repositórios e ligá-los entre si |
| [onion-standalone](https://github.com/marciocar/onion-standalone) | Um projeto só, com a mesma maquinaria e sem a parte de vários repositórios |
| [onion-plugins](https://github.com/marciocar/onion-plugins) | Quem prefere instalar pelo `/plugin` do Claude Code |
| [onion-mini](https://github.com/marciocar/onion-mini) | Quem está começando e quer um caminho só |

## ❓ Perguntas frequentes

<details>
<summary><b>Meu projeto já tem uma pasta <code>.claude/</code>. Vou perder o que fiz?</b></summary>

Não. A adoção mostra a diferença antes de escrever, trabalha numa branch separada e não sobrescreve o que
já existe sem a sua revisão.
</details>

<details>
<summary><b>Como recebo as versões novas?</b></summary>

Com `/meta:adopt <projeto> --update`, depois que a branch da adoção já foi integrada. A atualização chega como um merge do git, e o que você personalizou
aparece como conflito normal, para você resolver.
</details>

<details>
<summary><b>Preciso contratar algum serviço além do Claude Code?</b></summary>

Não. As guardas, as regras e o radar do grafo rodam na sua máquina. Gerenciador de tarefas e outras
integrações são opcionais.
</details>

<details>
<summary><b>É muita coisa. Preciso usar tudo?</b></summary>

Não. Comece por `/onion` e por um comando do ciclo. Se quiser um caminho só, o
[onion-mini](https://github.com/marciocar/onion-mini) foi feito para isso.
</details>

<details>
<summary><b>Posso usar na minha empresa?</b></summary>

Pode, inclusive em trabalho que gera receita: o que você constrói com o Onion é seu. O código é MIT. A
documentação e a doutrina são CC BY-NC 4.0: adapte e cite a origem, mas não as revenda nem as transforme
em curso ou treinamento pago. O resumo está no [LICENSE-DOCS](LICENSE-DOCS).
</details>

## 📚 Para ir mais fundo

- [As regras de base do projeto](docs/meta-specs/index.md)
- [Bases de conhecimento](docs/knowledge-base/index.md)
- [O grafo como fonte da verdade](docs/knowledge-base/concepts/knowledge-graph-sdaal.md)
- [Como o Onion testa a si mesmo](docs/knowledge-base/concepts/onion-dogfooding-doctrine.md)

## 🤝 Sobre este repositório

Esta é a porta pública do Onion Evolve: a maquinaria completa, sem o histórico interno de
desenvolvimento. Cada versão é gerada do repositório de evolução, então uma mudança feita direto aqui
seria sobrescrita. Achou um defeito ou tem uma ideia?
[Abra uma issue](https://github.com/marciocar/{{SLUG}}/issues).

**Licenças:** código em [MIT](LICENSE); documentação e doutrina em [CC BY-NC 4.0](LICENSE-DOCS).

<sub>Gerado do core no pin `{{PIN}}` · papel `{{ROLE}}`.</sub>
