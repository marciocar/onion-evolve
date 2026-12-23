# 🧪 Sistema Integrado de Testes e Validação

> **Versão**: 3.1.0 | **Última atualização**: 2026-06-17

Documentação completa do conjunto integrado de comandos, agentes e knowledge bases para testes e validação no Sistema Onion.

---

## 📊 Visão Geral do Sistema

O Sistema de Testes e Validação é composto por **4 camadas integradas** (que testam o **projeto-alvo**) mais uma **5ª camada meta** (que testa as próprias **guardas determinísticas do framework**):

```
┌─────────────────────────────────────────────────────────────┐
│  📚 KNOWLEDGE BASE (Framework de Testes)                    │
│  └─ framework-testes.md - Fonte de verdade                 │
└─────────────────────────────────────────────────────────────┘
                        ↓
┌─────────────────────────────────────────────────────────────┐
│  🤖 AGENTES ESPECIALIZADOS (3 agentes)                      │
│  ├─ @test-agent - Estratégias completas                    │
│  ├─ @test-engineer - Implementação prática                 │
│  └─ @test-planner - Planejamento e cobertura               │
└─────────────────────────────────────────────────────────────┘
                        ↓
┌─────────────────────────────────────────────────────────────┐
│  🔧 COMANDOS DE TESTE (3 comandos)                          │
│  ├─ /test/unit - Testes unitários                          │
│  ├─ /test/integration - Testes de integração               │
│  └─ /test/e2e - Testes end-to-end                         │
└─────────────────────────────────────────────────────────────┘
                        ↓
┌─────────────────────────────────────────────────────────────┐
│  ✅ COMANDOS DE VALIDAÇÃO (6 comandos)                       │
│  ├─ /validate/workflow - Validação de workflows           │
│  ├─ /validate/test-strategy/create - Criar estratégias    │
│  ├─ /validate/test-strategy/analyze - Analisar estratégias│
│  ├─ /validate/qa-points/estimate - Estimar QA points     │
│  ├─ /validate/collab/three-amigos - Sessões colaborativas│
│  └─ /validate/collab/pair-testing - Teste em par          │
└─────────────────────────────────────────────────────────────┘

      ╞═══════════ META (testa o próprio framework) ═══════════╡

┌─────────────────────────────────────────────────────────────┐
│  🛡️ AUTO-TESTE DE GUARDAS DETERMINÍSTICAS                    │
│  ├─ lint-artifacts.sh - guardas do framework (ver registro) │
│  ├─ fixtures/ + manifest.tsv - inputs ruins/bons conhecidos │
│  └─ lint-selftest.sh - assere que cada guarda ainda reage  │
└─────────────────────────────────────────────────────────────┘
```

---

## 📚 Camada 1: Knowledge Base - Framework de Testes

### 📄 `docs/knowledge-base/frameworks/framework-testes.md`

**Propósito**: Fonte de verdade única para todas as práticas de teste.

**Conteúdo Principal**:

#### 1. **Modelo V de Testes**
```
DESENVOLVIMENTO          ←→          TESTE                    QA POINTS
├── Requisitos           ←→          Acceptance Testing       8-13 pts
├── Análise/Design       ←→          System Testing          5-8 pts
├── Arquitetura          ←→          Integration Testing     3-5 pts
└── Implementação        ←→          Unit Testing           1-3 pts
```

#### 2. **Três Perspectivas de Teste**

**White-box (Developer)**:
- Foco: Código interno, cobertura, caminhos de execução
- Ferramentas: Jest, PyTest, JUnit, Coverage.py
- Métricas: Coverage >80%, Mutation Score >70%

**Black-box (QA)**:
- Foco: Requisitos, casos de uso, jornada do usuário
- Ferramentas: Cypress, Selenium, Manual testing
- Métricas: QA Velocity, Estimation Accuracy >80%

**Grey-box (Cross-Dev)**:
- Foco: Integração, contratos de API, tratamento de erros
- Ferramentas: Postman, API testing, Integration suites
- Métricas: API Contract Coverage 100%, Integration Pass Rate >95%

#### 3. **Sistema de QA Story Points**

**Fórmula**:
```
QA Points = Complexidade Base + Risco + Tipo de Teste

Escala:
1 ponto  = 1-2 horas   (micro-teste)
2 pontos = 2-4 horas   (formulário simples)
3 pontos = 4-6 horas   (workflow básico)
5 pontos = 6-10 horas  (feature completa)
8 pontos = 10-16 horas (sistema crítico)
13 pontos = 16-24 horas (épico de teste)
```

#### 4. **Técnicas por Perspectiva**

- **White-box**: Code Coverage, Mutation Testing, TDD, BDD
- **Black-box**: Partição de Equivalência, Valor Limite, Tabela de Decisão, Exploratório
- **Grey-box**: Contract Testing, Fuzzing, Load/Stress Testing

**Como é usado**:
- Todos os comandos e agentes consultam este framework antes de executar
- Garante consistência em todas as estimativas e estratégias
- Base para templates e checklists

---

## 🤖 Camada 2: Agentes Especializados

### 1. **@test-agent** - Estrategista Completo

**Responsabilidades**:
- ✅ Domínio total do Framework de Testes
- ✅ Criação de estratégias multi-perspectiva
- ✅ Desenvolvimento de pipelines automatizados
- ✅ Implementação de boas práticas
- ✅ Resolução de problemas de qualidade

**Quando usar**:
- Criar estratégias completas de teste
- Otimizar pipelines de CI/CD
- Resolver problemas complexos de qualidade
- Implementar métricas avançadas

**Exemplo de uso**:
```bash
@test-agent "Criar estratégia completa de testes para feature de checkout"
```

### 2. **@test-engineer** - Implementador Prático

**Responsabilidades**:
- ✅ Escrever testes unitários práticos
- ✅ Verificar comportamento real do código
- ✅ Testar código como está (não modificar para testes)
- ✅ Sinalizar lacunas sem corrigir

**Quando usar**:
- Implementar testes unitários específicos
- Verificar qualidade de código existente
- Encontrar problemas reais no código

**Exemplo de uso**:
```bash
@test-engineer "Criar testes unitários para UserService.validateEmail()"
```

### 3. **@test-planner** - Planejador e Analista

**Responsabilidades**:
- ✅ Análise sistemática da base de código
- ✅ Identificação de testes ausentes
- ✅ Recomendação de estratégia de testing
- ✅ Geração de relatórios de cobertura

**Quando usar**:
- Analisar cobertura de testes do projeto
- Planejar estratégia de testes para nova feature
- Identificar gaps de teste

**Exemplo de uso**:
```bash
@test-planner "Analisar cobertura de testes e recomendar melhorias"
```

---

## 🔧 Camada 3: Comandos de Teste

### 1. **`/test/unit`** - Testes Unitários (White-box)

**Funcionalidades**:
- Auto-detecção de framework (Jest, Vitest, PyTest, JUnit)
- Análise de código para identificar funções testáveis
- Geração automática de arquivos de teste
- Execução com coverage e watch mode

**Parâmetros**:
```bash
/test/unit <file-path> [--generate] [--run] [--coverage] [--watch] [--framework]
```

**Exemplo**:
```bash
/test/unit src/services/UserService.ts --generate --run --coverage
```

**Integração**:
- Usa `framework-testes.md` para padrões White-box
- Integra com `@test-engineer` para validação
- Gera testes seguindo padrão AAA (Arrange, Act, Assert)

### 2. **`/test/integration`** - Testes de Integração (Grey-box)

**Funcionalidades**:
- Auto-detecção de framework (Supertest, Pact, Postman)
- Geração de testes de contrato de API
- Suporte a boundary testing (timeouts, erros)
- Suporte a fuzzing (dados malformados)

**Parâmetros**:
```bash
/test/integration <api-endpoint> [--generate] [--run] [--contract] [--boundary] [--fuzz] [--framework]
```

**Exemplo**:
```bash
/test/integration /api/users --generate --run --contract --boundary
```

**Integração**:
- Usa `framework-testes.md` para técnicas Grey-box
- Foca em contratos de API e integrações
- Valida tratamento de erros e limites

### 3. **`/test/e2e`** - Testes End-to-End (Black-box)

**Funcionalidades**:
- Auto-detecção de framework (Cypress, Playwright, Selenium)
- Geração de cenários baseados em features
- Selectors inteligentes (data-attributes, semantic)
- Gravação de vídeo/screenshots

**Parâmetros**:
```bash
/test/e2e <feature-name> [--generate] [--run] [--headless] [--record] [--framework]
```

**Exemplo**:
```bash
/test/e2e login --generate --run --record
```

**Integração**:
- Usa `framework-testes.md` para técnicas Black-box
- Foca em jornada do usuário
- Valida experiência completa

---

## ✅ Camada 4: Comandos de Validação

### 1. **`/validate/workflow`** - Validação de Workflows

**Funcionalidades**:
- Validação de sincronização Git (local vs remoto)
- Validação de working directory
- Validação de gestão de sessões
- Validação de limpeza de branches
- Validação de compliance e segurança
- Validação de integração ClickUp

**Parâmetros**:
```bash
/validate/workflow [pr-merge|cleanup|development|complete]
```

**Exemplo**:
```bash
/validate/workflow pr-merge
```

**Output**:
- Score de qualidade (0-100%)
- Estatísticas detalhadas
- Ações recomendadas/obrigatórias

### 2. **`/validate/test-strategy/create`** - Criar Estratégia de Teste

**Funcionalidades**:
- Cria estratégias completas baseadas no Framework
- Cálculo automático de QA Story Points
- Estratégias multi-perspectiva (White/Grey/Black-box)
- Integração com task managers (ClickUp/Asana)
- Geração de épicos e subtasks estruturadas

**Parâmetros**:
```bash
/validate/test-strategy/create <feature-name> [--risk-level] [--complexity] [--task-manager] [--project-id] [--dry-run]
```

**Exemplo**:
```bash
/validate/test-strategy/create checkout --risk-level alto --complexity complexo
```

**Integração**:
- **OBRIGATORIAMENTE** lê `framework-testes.md` antes de executar
- Usa `@test-agent` para validação de estratégia
- Cria tasks no task manager com QA points calculados

### 3. **`/validate/test-strategy/analyze`** - Analisar Estratégia

**Funcionalidades**:
- Análise de estratégias existentes
- Identificação de gaps
- Recomendações de melhoria
- Validação de conformidade com framework

**Parâmetros**:
```bash
/validate/test-strategy/analyze <feature-name> [--output-format]
```

### 4. **`/validate/qa-points/estimate`** - Estimar QA Story Points

**Funcionalidades**:
- Cálculo preciso usando fórmula do Framework
- Análise contextual inteligente
- Breakdown por perspectiva (White/Grey/Black-box)
- Sugestões de técnicas apropriadas
- Integração com task managers

**Parâmetros**:
```bash
/validate/qa-points/estimate "<task-description>" [--complexity] [--risk] [--type] [--task-id] [--update] [--breakdown] [--suggest-techniques]
```

**Exemplo**:
```bash
/validate/qa-points/estimate "Testar fluxo completo de checkout com múltiplos métodos de pagamento" --breakdown --suggest-techniques
```

**Integração**:
- **OBRIGATORIAMENTE** lê `framework-testes.md` para fórmula exata
- Usa análise contextual para auto-detectar complexidade/risco
- Pode atualizar task manager automaticamente

### 5. **`/validate/collab/three-amigos`** - Sessão Three Amigos

**Funcionalidades**:
- Facilita sessões PO + Developer + QA
- Gera agenda estruturada
- Template de ata
- Checklist de outputs
- Estimativa conjunta de Dev + QA points

**Parâmetros**:
```bash
/validate/collab/three-amigos <story_id> [--task-manager] [--generate-agenda]
```

**Exemplo**:
```bash
/validate/collab/three-amigos CU-123 --generate-agenda
```

**Outputs**:
- User story refinada
- Dev story points estimados
- QA story points estimados
- Cross-testing points identificados
- Test strategy definida
- Definition of Done acordada

### 6. **`/validate/collab/pair-testing`** - Teste em Par

**Funcionalidades**:
- Facilita sessões de teste em par
- Suporte a múltiplas combinações (Dev+Dev, Dev+QA, QA+QA)
- Estrutura de sessão com driver/navigator
- Documentação de findings em tempo real

**Parâmetros**:
```bash
/validate/collab/pair-testing <feature-name> [--pair-type] [--duration]
```

---

## 🛡️ Camada 5 (Meta): Auto-teste de Guardas Determinísticas

As 4 camadas acima validam o **projeto-alvo**. A 5ª camada é **meta**: valida as próprias **guardas determinísticas** do framework — `.claude/validation/lint-artifacts.sh` (o número de regras vive em [`lint-rules.md`](../../.claude/validation/lint-rules.md), **gerado** por `rules-registry.sh` — não se digita aqui; as HARD bloqueiam o CI via `onion-validate.yml`, as SOFT alertam) e validadores irmãos como `federation-contract-validate.sh`.

**Problema que resolve**: uma guarda que silenciosamente para de funcionar (regex quebrada, allowlist larga demais) não é pega por nada — é a meta-falha "guarda parcial" aplicada às próprias guardas. A disciplina de *failure-mode test* (criar input ruim → confirmar que a guarda flagra) funcionava de forma **ad-hoc**; esta camada a torna **permanente e bloqueante no CI**.

### Componentes

| Componente | Papel |
|---|---|
| `.claude/validation/fixtures/**` | Artefatos mínimos, cada um isolando UMA regra (casos `bad`/`good`/`exempt`) |
| `.claude/validation/fixtures/manifest.tsv` | Registro `kind · fixture · target · verdict · keyword` — uma linha por fixture |
| `.claude/validation/lint-selftest.sh` | Runner: injeta cada fixture e assere o veredito real vs esperado. **Faixas** (2026-09-03): `--list`/`--map` (mapa família→arquivo DERIVADO do corpo das famílias), `--families`, `--affected <paths>`/`--affected-staged` (failsafe: infra da bancada ou arquivo não citado ⇒ tudo), `--jobs N\|auto` (workers `--child` com fila dinâmica; worker sem trailer de soma ou família reivindicada-e-não-concluída = FALHA; 0 guardas exercidas = FALHA), `--timing`, `--dry-run` |

### Como funciona

- **modo `lint`**: monta um sandbox (cópia de `.claude/` + `docs/` + `CLAUDE.md`, para `inventory.sh` ver os números reais), injeta a fixture com nome único, roda `lint-artifacts.sh` como **caixa-preta** e assere por path: `bad` → deve haver violação citando a fixture (com o keyword da regra certa); `good`/`exempt` → não pode haver.
- **modo `contract`**: roda `federation-contract-validate.sh <fixture>` e assere o exit code (`pass`=0 / `fail`≠0).

### Tempo por regra do lint (SAC-792, 2026-12-05)

`ONION_LINT_TIMING=1 bash .claude/validation/lint-artifacts.sh` imprime no **stderr** as regras mais lentas, o total e o
tempo fora das regras; o stdout e o código de saída não mudam (a família `lint_timing` da bancada prova). Variáveis:
`ONION_LINT_TIMING_TOP` (padrão 10), `ONION_LINT_TIMING_FILE=<caminho>` (TSV `microssegundos<TAB>regra`, gravado regra a
regra, sobrevive a timeout) e `ONION_LINT_RULE_SOFT_S` (padrão 15 s: «AVISO SOFT» só no stderr, porque tempo depende da
carga). Se o lint morrer, ele nomeia a regra em curso. A medição achou a regressão de 12/2026: em UTF-8, o bash gasta ~7x por chamada
na expansão da palavra que guarda o programa awk do `kg-radar.sh` (não no parse), curada com a expansão em `LC_ALL=C` e o awk no locale de quem chamou. O `--only`
também escopa a REGRA 62 (Projeção GERADA em sincronia com a fonte (docs/backlog.md)): ela só roda quando o alvo é um
grafo, a projeção, o gerador ou um dos motores.

### Regras lentas em paralelo (KG-vps-432, 2026-12-23)

As regras mais lentas do lint (a lista `_PAR_RULES` do `lint-artifacts.sh`) rodam em trabalhadores de fundo; a saída, a
ordem, as contagens e o código de saída são os da série (os casos `lint-parallel` da família `lint_timing` provam).
`ONION_LINT_JOBS=N` fixa quantos processos o lint usa, contando o pai (1 = série); sem ela são até 4, menos quando a
carga da máquina é alta. Trabalhador morto ou espera acima de `ONION_LINT_JOB_TIMEOUT_S` (padrão 1800 s) termina em
«NÃO MEDIDO» e rc 2, nunca em verde. Regra nova só entra na lista se apenas lê o repo e não grava variável que outra leia.

### Disciplina codificada

Toda guarda determinística nova nasce com (a) fixture de failure-mode no manifest e (b) revisão independente de prompt neutro antes do PR. Normativo em [meta-specs/commands.md §11](../meta-specs/commands.md) e [meta-specs/agents.md §9](../meta-specs/agents.md). Roda no CI logo após o linter — ver [ci.md](./ci.md).

**Fora de escopo (deliberado)**: não testa comportamento de LLM (não-determinístico, caro) — isso é coberto, não-deterministicamente, por `/meta:metaspec-validate` + `onion-review.yml`.

---

## 🔄 Fluxos Integrados

### Fluxo 1: Desenvolvimento Completo com Testes

```
1. /product/task "Criar feature de checkout"
   ↓
2. /validate/collab/three-amigos CU-123
   → Estima Dev points + QA points
   → Define test strategy
   ↓
3. /engineer/start checkout
   ↓
4. /test/unit src/services/CheckoutService.ts --generate --run
   → Testes White-box (desenvolvedor)
   ↓
5. /test/integration /api/checkout --generate --run --contract
   → Testes Grey-box (cross-dev)
   ↓
6. /test/e2e checkout --generate --run
   → Testes Black-box (QA)
   ↓
7. /validate/workflow pr-merge
   → Validação final antes de PR
```

### Fluxo 2: Criação de Estratégia Completa

```
1. /validate/test-strategy/create checkout --risk-level alto
   → Lê framework-testes.md
   → Calcula QA points automaticamente
   → Cria épico no ClickUp com subtasks
   ↓
2. @test-agent "Validar estratégia criada"
   → Revisa conformidade com framework
   → Sugere melhorias
   ↓
3. /validate/test-strategy/analyze checkout
   → Analisa gaps e oportunidades
```

### Fluxo 3: Estimativa Precisa de QA

```
1. /validate/qa-points/estimate "Testar sistema de pagamentos" --breakdown
   → Lê framework-testes.md
   → Analisa contexto
   → Calcula: Complexidade (8) + Risco (5) + Tipo (4) = 17 pontos
   → Breakdown:
     - White-box: 3 pontos (unit tests)
     - Grey-box: 5 pontos (integration)
     - Black-box: 9 pontos (E2E + exploratório)
   ↓
2. /validate/qa-points/estimate --task-id CU-456 --update
   → Atualiza task no ClickUp com 17 QA points
```

---

## 📊 Métricas e Dashboards

### Métricas por Perspectiva

**White-box (Dev)**:
- Code Coverage: >80%
- Branch Coverage: >70%
- Mutation Score: >70%
- Unit Test Execution: <30s

**Grey-box (Cross-Dev)**:
- API Contract Coverage: 100%
- Integration Test Pass Rate: >95%
- Cross-team Review Time: <2h average

**Black-box (QA)**:
- QA Velocity: 25 pontos/sprint
- Estimation Accuracy: >80%
- Bug Detection Rate: >85%
- User Story Coverage: 100%

### Dashboard — o que existe, e o que NÃO existia aqui

⚠️ **Até 2026-09-08 esta seção trazia um painel ASCII com números concretos** — `Coverage: 85% ✅ ·
Unit Tests: 247 ✅ · Mutation: 74% ✅ · Bugs Found: 12` — e **nenhum deles tinha produtor**. Eram
as metas da seção anterior redesenhadas como se fossem medição.

Isso é exatamente o defeito que o Onion persegue em todo o resto do repositório
([`behavior-over-declaration`](../knowledge-base/agentic-patterns/ai-strategies/behavior-over-declaration.md)):
um artefato afirmando sobre si o que o vivo não sustenta. Pior num documento de TESTES, que é onde
o leitor vai justamente buscar o que foi medido.

**A régua, e ela vale para qualquer painel que venha a existir:** nenhuma célula é impressa sem o
**comando que a produziu** ao lado. Métrica sem produtor imprime `⊘ NÃO MEDIDO` — nunca um número.
É o mesmo terceiro desfecho que a bancada já usa (`⊘` jamais conta como `✓`).

As metas acima seguem valendo como **alvo para o projeto do adotante**. Elas não descrevem este
repositório, que não tem código de aplicação nem medidor de cobertura.

---

## 🎯 Quando Usar Cada Componente

### Para Desenvolvedores

**Durante desenvolvimento**:
- `/test/unit` - Criar testes unitários
- `@test-engineer` - Validar qualidade dos testes

**Antes de PR**:
- `/test/integration` - Testar integrações
- `/validate/workflow` - Validar workflow completo

### Para QA

**Planejamento**:
- `/validate/qa-points/estimate` - Estimar esforço
- `/validate/test-strategy/create` - Criar estratégia completa
- `@test-planner` - Analisar cobertura

**Execução**:
- `/test/e2e` - Testes end-to-end
- `/validate/collab/pair-testing` - Sessões colaborativas

### Para Product Owners

**Refinement**:
- `/validate/collab/three-amigos` - Sessões de refinement
- `/validate/qa-points/estimate` - Entender esforço de teste

### Para Times Cross-funcionais

**Estratégia**:
- `@test-agent` - Criar estratégias completas
- `/validate/test-strategy/create` - Estratégias automatizadas

**Colaboração**:
- `/validate/collab/three-amigos` - Alinhamento de times
- `/validate/collab/pair-testing` - Transferência de conhecimento

---

## 🔗 Integrações

### Task Managers

Todos os comandos de validação integram com:
- **ClickUp** (via MCP)
- **Asana** (via MCP)
- **Linear** (via adapter)

**Funcionalidades**:
- Criar tasks/epics automaticamente
- Atualizar story points
- Sincronizar status
- Adicionar comentários estruturados

### CI/CD

Comandos de teste geram:
- Configurações de pipeline
- Quality gates
- Relatórios de coverage
- Artefatos de teste

---

## 📚 Referências

### Knowledge Bases
- [`framework-testes.md`](../knowledge-base/frameworks/framework-testes.md) - Framework completo
- [`framework-story-points.md`](../knowledge-base/frameworks/framework-story-points.md) - Sistema de estimativas

### Comandos Relacionados
- `/product/task` - Criar tasks
- `/product/estimate` - Estimar story points de desenvolvimento
- `/engineer/start` - Iniciar desenvolvimento
- `/engineer/work` - Trabalhar em task
- `/engineer/pr` - Criar Pull Request

### Agentes Relacionados
- `@product-agent` - Orquestração de produto
- `@code-reviewer` - Review de código
- `@onion` - Orquestrador master

---

## 🚀 Quick Start

### Primeira Vez

1. **Entender o Framework**:
   ```bash
   # Ler framework completo
   cat docs/knowledge-base/frameworks/framework-testes.md
   ```

2. **Criar Primeira Estratégia**:
   ```bash
   /validate/test-strategy/create minha-feature --risk-level médio
   ```

3. **Estimar QA Points**:
   ```bash
   /validate/qa-points/estimate "Testar feature X" --breakdown
   ```

### Uso Diário

**Desenvolvedor**:
```bash
/test/unit src/services/MyService.ts --generate --run --coverage
```

**QA**:
```bash
/test/e2e login --generate --run --record
```

**Time**:
```bash
/validate/collab/three-amigos CU-123 --generate-agenda
```

---

**Responsável**: Sistema Onion v3.0  
**Última Atualização**: 2026-06-17  
**Mantido por**: Comando `/docs/build-index`

