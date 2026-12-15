<div align="center">

<img src="docs/onion/assets/onion-core-hero.svg" alt="Onion Evolve: o método que o seu agente de IA não pula. Produto, engenharia e governança, para Claude Code." width="100%">

<br>

![Comandos](https://img.shields.io/badge/comandos-{{COMMANDS}}-D97757)
![Agentes](https://img.shields.io/badge/agentes-{{AGENTS}}-D97757)
![Skills](https://img.shields.io/badge/skills-{{SKILLS}}-D97757)
![Regras que reprovam](https://img.shields.io/badge/regras_que_reprovam-{{RULES_HARD}}-8A2BE2)
[![Código: MIT](https://img.shields.io/badge/código-MIT-3FB950)](LICENSE)

**[Comece agora](#-comece-em-dois-minutos) · [O ciclo](#-da-ideia-ao-pull-request) · [As guardas](#%EF%B8%8F-guardas-que-dizem-não) · [A memória](#-memória-que-se-confere) · [O que vem na caixa](#-o-que-vem-na-caixa)**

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
| O segredo do `.env` entra na conversa | O gancho barra a leitura antes de ela acontecer |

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
/meta:adopt ~/meu-projeto --dry-run
/meta:adopt ~/meu-projeto
```

O primeiro só mostra o que mudaria. O segundo instala numa branch própria e pede a sua confirmação antes
de escrever. Funciona em projeto novo, legado ou regulado.

## 🔄 Da ideia ao pull request

```mermaid
flowchart LR
  A["💡 /product:collect<br>anota a ideia"] --> B["🔍 /product:refine<br>esclarece"]
  B --> C["📋 /product:task<br>decompõe"]
  C --> D["🏗️ /engineer:start<br>contexto e arquitetura"]
  D --> E["⚙️ /engineer:work<br>fase por fase"]
  E --> F["✅ /engineer:pre-pr<br>confere tudo"]
  F --> G["🚀 /engineer:pr<br>abre o PR"]
```

Cada etapa deixa um artefato, e você pode parar e retomar em qualquer uma. Quer que ninguém pule etapa,
nem o agente? `/engineer:cycle` conduz o card inteiro e só avança quando mede o que a etapa anterior
deveria ter entregado.

O card mora onde o seu time já trabalha. Linear e ClickUp têm conector executável; Jira, Asana e Zoho
Projects têm adaptador documentado, que o agente segue pela API. Não usa nenhum? O conector `kg` guarda
as tarefas em arquivos seus, sem serviço externo.

## 🛡️ Guardas que dizem não

Instrução o modelo pode esquecer. Um gancho que sai com código 2 impede a ação antes de ela acontecer.
Esta é a resposta real quando o agente tenta abrir o seu `.env`:

```
GUARDA-PRETOOLUSE (.env): 'cat' lendo .env — o conteúdo do .env (os segredos)
entraria no contexto e no transcript.
```

Há guardas também para force-push na branch de produção e para o descarte de trabalho não commitado no
checkout principal. E o projeto tem {{RULES}} regras de conformidade, {{RULES_HARD}} delas com poder de
reprovar. Rode todas com um comando:

```bash
bash .claude/validation/lint-artifacts.sh
```

O mesmo comando serve no seu CI. A lista do que cada regra previne está em
[`lint-rules.md`](.claude/validation/lint-rules.md).

> As guardas são uma camada de conformidade, não uma fronteira de segurança. Elas evitam o erro do dia a
> dia e não substituem permissões, revisão humana nem isolamento.

## 🧠 Memória que se confere

Decisões, evidências e dúvidas ficam num grafo em YAML, versionado junto com o código. O radar lê o grafo
e responde, sem gastar tokens, o que está aberto, o que se contradiz e o que envelheceu:

```bash
bash .claude/validation/kg-radar.sh vendor/kg-ssot/spec/examples/decision.kg.yaml
```

```
══ RADAR — atenção (peso × centralidade) ══
    0.6  Q_RETRY            question(DEV/done)  How do we keep a payment retry from charging twice?
    0.6  D_IDEMPOTENCY_KEY  decision(DEV/done)  Payment requests carry an idempotency key.
...
══ INTEGRIDADE ══
  ✅ sem contradições estruturais (2 nós, 1 arestas)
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
| **Regras** | {{RULES}} | O que o projeto confere por máquina |

Os números saem do próprio repositório a cada publicação: [inventário completo](docs/onion/inventory.md).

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
