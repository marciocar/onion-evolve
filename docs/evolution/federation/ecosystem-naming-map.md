# Mapa de nomes do ecossistema

> **Core-only.** Este arquivo não viaja no `/meta:adopt`: ele cita ids de adotante, e as guardas que
> varrem o que viaja (REGRA 36 e REGRA 106) reprovariam esse id fora daqui. A regra e o porquê estão na
> KB [ecosystem-naming](../../knowledge-base/concepts/ecosystem-naming.md). A decisão é o nó
> `D_ECOSYSTEM_NAMING_PATTERN_1127` (grafo `docs/onion/graph/onion-identity-2026-07.kg.yaml`); o card, SAC-567.

**Quem confere:** o `members-validate.sh` (REGRA 66 no lint) reprova quando um membro do
`members.yaml` falta aqui, quando uma linha daqui não é membro, ou quando o alias diverge do registro.
Registrou um membro novo? Acrescente a linha dele aqui no mesmo PR.

**Como ler a coluna «conforme»:**

- **sim**: o id já segue o prefixo do tipo.
- **não**: é peça de um tipo do padrão, com id antigo. Ganha alias registrado e gatilho de rename; o id
  não muda até o gatilho.
- **n/a**: projeto de adotante comum ou membro técnico. O padrão de prefixo não se aplica.

**Classe** (decisão do maestro de 2026-11-28, SAC-569): `client` é protegido pela varredura de nome de cliente
(REGRA 36 e REGRA 106); `internal` é peça ou serviço do próprio Onion, com nome público. Sem `class:` no registro, o
membro é `client`. Hoje são `internal` os serviços da VPS, o vigia e o onion-bridge (SAC-811); marcar outra peça é decisão por membro.

| id atual | tipo | conforme | alias | gatilho de rename | classe |
|---|---|---|---|---|---|
| `onion-evolve` | fonte (o core) | sim | — | — | client |
| `metagamify` | projeto adotante | n/a | — | — | client |
| `pulse-mais` | projeto adotante (organização externa) | n/a | — | — | client |
| `granaai` | projeto adotante | n/a | — | — | client |
| `ticket-ai` | projeto adotante (T2, sob um hub) | n/a | — | — | client |
| `gustavo-pulga` | projeto adotante | n/a | — | — | client |
| `onion-mini` | porta | sim | — | — | client |
| `onion-standalone` | porta | sim | — | — | client |
| `hub-operacoes-enterprise` | hub adotante | n/a | — | — | client |
| `brain-granaai` | company brain | não | `company-brain-granaai` | renomear na migração para a AWS | client |
| `vendas-pdi-enterprise` | projeto adotante | n/a | — | — | client |
| `onion-core` | porta | sim | — | — | client |
| `onion-plugins` | porta | sim | — | — | client |
| `onion-codex` | porte | sim | — | — | client |
| `marcio-pessoal` | braço de pesquisa do método (linhagem do second brain) | n/a | — | — | client |
| `second-brain-marcio` | second brain | sim | — | — | client |
| `onion-pedro` | projeto adotante (o prefixo onion- é anterior ao padrão) | n/a | — | — | client |
| `onion-arthur` | projeto adotante (o prefixo onion- é anterior ao padrão) | n/a | — | — | client |
| `poc-venda-direta-pdi` | projeto adotante | n/a | — | — | client |
| `arandek` | projeto adotante | n/a | — | — | client |
| `onion-dist` | peça do Onion (investigação) | sim | — | — | client |
| `sge` | projeto adotante | n/a | — | — | client |
| `hub-formacao-enterprise` | hub adotante | n/a | — | — | client |
| `sacola-de-ideias` | projeto adotante | n/a | — | — | client |
| `portal-gamificacao` | projeto adotante | n/a | — | — | client |
| `jogo-da-vida` | projeto adotante | n/a | — | — | client |
| `onion-slm` | peça do Onion | sim | — | — | client |
| `onion-factory` | peça do Onion | sim | — | — | client |
| `onion-construction` | peça do Onion | sim | — | — | client |
| `onion-curation` | peça do Onion | sim | — | — | client |
| `agente-whatsapp` | projeto adotante | n/a | — | — | client |
| `onion-company-brain-product` | peça do Onion | sim | — | — | client |
| `onion-kg-ssot` | peça do Onion | sim | — | — | client |
| `bomtexto` | projeto adotante | n/a | — | — | client |
| `maestro-notebook-test` | membro de teste (dispositivo) | n/a | — | — | client |
| `maestro-peer-test` | membro de teste (dispositivo) | n/a | — | — | client |
| `dev-nwrjqojj` | membro de teste (dispositivo, piloto SIMULADO do canal dev↔brain) | n/a | — | — | client |
| `watcher-onion-evolve` | serviço do core (vigia de webhooks) | não | `onion-vps-watcher` | renomear na próxima rotação da chave A2A do vigia (o kid leva o id: watcher-onion-evolve-N) | internal |
| `onion-vps-ops` | peça do Onion (operação da VPS) | sim | — | — | client |
| `onion-svc-librechat` | serviço da VPS | não | `onion-vps-librechat` | renomear junto com a renomeação do repo do serviço pela sessão onion-vps-ops | internal |
| `onion-svc-gokapi` | serviço da VPS | não | `onion-vps-gokapi` | renomear junto com a renomeação do repo do serviço pela sessão onion-vps-ops | internal |
| `onion-svc-logto` | serviço da VPS | não | `onion-vps-logto` | renomear junto com a renomeação do repo do serviço pela sessão onion-vps-ops | internal |
| `onion-svc-waha` | serviço da VPS | não | `onion-vps-waha` | renomear junto com a renomeação do repo do serviço pela sessão onion-vps-ops | internal |
| `onion-svc-vaultwarden` | serviço da VPS | não | `onion-vps-vaultwarden` | renomear junto com a renomeação do repo do serviço pela sessão onion-vps-ops | internal |
| `onion-vps-supabase` | serviço da VPS | sim | — | — | internal |
| `onion-vps-vikunja` | serviço da VPS | sim | — | — | internal |
| `onion-messaging` | peça do Onion | sim | — | — | client |
| `onion-central` | peça do Onion (central de conversa) | sim | — | — | client |
| `onion-bridge` | serviço do core na VPS (ponte: a2a, /chat, persona) | não | `onion-vps-bridge` | renomear junto com a renomeação do repo do bridge pela sessão dona | internal |
| `consultoria-analise-de-caso` | projeto adotante | n/a | — | — | client |
| `brain-onion-evolve` | Persona do Onion Evolve (categoria à parte) | sim | — | — | client |
