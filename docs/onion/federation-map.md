# Mapa de Adoções — Federação Onion (GERADO; não editar à mão)

> Gerado por `.claude/validation/graph.sh --map` de `docs/evolution/federation/members.yaml` (SSOT).
> **Derivado**, não desenhado à mão — muda quando o `members.yaml` muda. Renderiza no GitHub sem build.

```mermaid
flowchart TD
  onion_evolve["onion-evolve<br/>source"]:::source
  metagamify["metagamify<br/>standalone · legacy"]:::standalone
  pulse_mais["pulse-mais<br/>standalone · greenfield"]:::standalone
  granaai["granaai<br/>standalone · regulated"]:::standalone
  ticket_ai["ticket-ai<br/>consumer · legacy"]:::consumer
  gustavo_pulga["gustavo-pulga<br/>standalone · greenfield"]:::standalone
  onion_mini["onion-mini<br/>mini · distilled"]:::mini
  onion_standalone["onion-standalone<br/>standalone · greenfield"]:::standalone
  hub_operacoes_enterprise["hub-operacoes-enterprise<br/>hub · greenfield"]:::hub
  brain_granaai["brain-granaai<br/>hub · brownfield"]:::hub
  vendas_pdi_enterprise["vendas-pdi-enterprise<br/>standalone · greenfield"]:::standalone
  onion_core["onion-core<br/>source · greenfield"]:::source
  onion_plugins["onion-plugins<br/>plugins · greenfield"]:::plugins
  onion_codex["onion-codex<br/>standalone · distilled"]:::standalone
  marcio_pessoal["marcio-pessoal<br/>standalone · regulated"]:::standalone
  second_brain_marcio["second-brain-marcio<br/>standalone · regulated"]:::standalone
  onion_pedro["onion-pedro<br/>standalone · greenfield"]:::standalone
  onion_arthur["onion-arthur<br/>standalone · greenfield"]:::standalone
  poc_venda_direta_pdi["poc-venda-direta-pdi<br/>standalone · greenfield"]:::standalone
  arandek["arandek<br/>standalone · legacy"]:::standalone
  onion_dist["onion-dist<br/>standalone · greenfield"]:::standalone
  sge["sge<br/>standalone · regulated"]:::standalone
  hub_formacao_enterprise["hub-formacao-enterprise<br/>hub · greenfield"]:::hub
  sacola_de_ideias["sacola-de-ideias<br/>standalone · greenfield"]:::standalone
  portal_gamificacao["portal-gamificacao<br/>standalone · greenfield"]:::standalone
  jogo_da_vida["jogo-da-vida<br/>standalone · greenfield"]:::standalone
  onion_slm["onion-slm<br/>standalone · greenfield"]:::standalone
  onion_curation["onion-curation<br/>standalone · greenfield"]:::standalone
  agente_whatsapp["agente-whatsapp<br/>standalone · greenfield"]:::standalone
  onion_company_brain_product["onion-company-brain-product<br/>standalone · greenfield"]:::standalone
  onion_kg_ssot["onion-kg-ssot<br/>standalone · greenfield"]:::standalone
  bomtexto["bomtexto<br/>standalone · greenfield"]:::standalone
  maestro_notebook_test["maestro-notebook-test<br/>standalone · greenfield"]:::standalone
  maestro_peer_test["maestro-peer-test<br/>standalone · greenfield"]:::standalone
  watcher_onion_evolve["watcher-onion-evolve<br/>standalone · greenfield"]:::standalone
  onion_vps_ops["onion-vps-ops<br/>standalone · greenfield"]:::standalone
  onion_svc_librechat["onion-svc-librechat<br/>standalone · greenfield"]:::standalone
  onion_svc_gokapi["onion-svc-gokapi<br/>standalone · greenfield"]:::standalone
  onion_svc_logto["onion-svc-logto<br/>standalone · greenfield"]:::standalone
  onion_svc_waha["onion-svc-waha<br/>standalone · greenfield"]:::standalone
  onion_svc_vaultwarden["onion-svc-vaultwarden<br/>standalone · greenfield"]:::standalone
  onion_vps_supabase["onion-vps-supabase<br/>standalone · greenfield"]:::standalone
  onion_vps_vikunja["onion-vps-vikunja<br/>standalone · greenfield"]:::standalone
  onion_messaging["onion-messaging<br/>standalone · greenfield"]:::standalone
  onion_central["onion-central<br/>standalone · greenfield"]:::standalone
  onion_bridge["onion-bridge<br/>standalone · greenfield"]:::standalone
  consultoria_analise_de_caso["consultoria-analise-de-caso<br/>standalone · greenfield"]:::standalone
  brain_onion_evolve["brain-onion-evolve<br/>standalone · greenfield"]:::standalone
  dev_nwrjqojj["dev-nwrjqojj<br/>consumer · greenfield"]:::consumer
  onion_factory["onion-factory<br/>standalone · legacy"]:::standalone
  onion_construction["onion-construction<br/>standalone · greenfield"]:::standalone
  metagamify -->|adopts| onion_evolve
  pulse_mais -->|adopts| onion_evolve
  granaai -->|adopts| onion_evolve
  granaai -.->|can-correct| onion_evolve
  ticket_ai -->|adopts| brain_granaai
  gustavo_pulga -->|adopts| onion_evolve
  onion_mini -->|adopts| onion_evolve
  onion_standalone -->|adopts| onion_evolve
  hub_operacoes_enterprise -->|adopts| onion_evolve
  brain_granaai -->|adopts| onion_evolve
  brain_granaai -.->|can-correct| onion_evolve
  vendas_pdi_enterprise -->|adopts| onion_evolve
  onion_core -->|adopts| onion_evolve
  onion_plugins -->|adopts| onion_evolve
  onion_codex -->|adopts| onion_evolve
  marcio_pessoal -->|adopts| onion_evolve
  second_brain_marcio -->|adopts| onion_evolve
  onion_pedro -->|adopts| onion_evolve
  onion_arthur -->|adopts| onion_evolve
  poc_venda_direta_pdi -->|adopts| onion_evolve
  arandek -->|adopts| onion_evolve
  onion_dist -->|adopts| onion_evolve
  sge -->|adopts| onion_evolve
  hub_formacao_enterprise -->|adopts| onion_evolve
  sacola_de_ideias -->|adopts| onion_evolve
  portal_gamificacao -->|adopts| onion_evolve
  jogo_da_vida -->|adopts| onion_evolve
  onion_slm -->|adopts| onion_evolve
  onion_curation -->|adopts| onion_evolve
  agente_whatsapp -->|adopts| onion_evolve
  onion_company_brain_product -->|adopts| onion_evolve
  onion_kg_ssot -->|adopts| onion_evolve
  bomtexto -->|adopts| onion_evolve
  maestro_notebook_test -->|adopts| onion_evolve
  maestro_peer_test -->|adopts| onion_evolve
  watcher_onion_evolve -->|adopts| onion_evolve
  onion_vps_ops -->|adopts| onion_evolve
  onion_svc_librechat -->|adopts| onion_evolve
  onion_svc_gokapi -->|adopts| onion_evolve
  onion_svc_logto -->|adopts| onion_evolve
  onion_svc_waha -->|adopts| onion_evolve
  onion_svc_vaultwarden -->|adopts| onion_evolve
  onion_vps_supabase -->|adopts| onion_evolve
  onion_vps_vikunja -->|adopts| onion_evolve
  onion_messaging -->|adopts| onion_evolve
  onion_central -->|adopts| onion_evolve
  onion_bridge -->|adopts| onion_evolve
  consultoria_analise_de_caso -->|adopts| onion_evolve
  brain_onion_evolve -->|adopts| onion_evolve
  dev_nwrjqojj -->|adopts| brain_granaai
  onion_factory -->|adopts| onion_evolve
  onion_construction -->|adopts| onion_evolve
  classDef source fill:#1f6feb,color:#fff,stroke:#0b3d91;
  classDef hub fill:#238636,color:#fff,stroke:#033a16;
  classDef standalone fill:#8957e5,color:#fff,stroke:#3c1e70;
```

## Membros (derivado do SSOT)

| id | tier | mode | specializations | pin |
|----|------|------|-----------------|-----|
| onion-evolve | source |  | framework-template, sdaal, co-evolution, dogfooding, breadcrumbs | `—` |
| metagamify | standalone | legacy | gamification, nx-monorepo, asana-integration, metagamification | `21213cc6c3d6` |
| pulse-mais | standalone | greenfield | education, srl-plea, learning-materials | `c711baa17617` |
| granaai | standalone | regulated | regulated-fintech, canonicalization, ssot-governance | `6cc162f32d1c` |
| ticket-ai | consumer | legacy | saas-multitenant, help-center, lovable-origin | `79452017f23d` |
| gustavo-pulga | standalone | greenfield | field-dogfood, greenfield-adoption | `7fd9392cd43b` |
| onion-mini | mini | distilled | distilled-methodology, entry-level, multi-platform, task-management-lite, plea-cycles | `eb598aa5bcdd` |
| onion-standalone | standalone | greenfield | framework-door, role-scoped-adopt, public-distribution, claude-code | `eb598aa5bcdd` |
| hub-operacoes-enterprise | hub | greenfield | hub, task-manager-integration, itsm | `58f162825541` |
| brain-granaai | hub | brownfield | company-brain, clickup, pesquisa-primaria | `c091dc66cf5c` |
| vendas-pdi-enterprise | standalone | greenfield | vendas, spec-as-code, rag-bridge | `4299290b73d4` |
| onion-core | source | greenfield | public-door, full-machinery, hub-role, deterministic-guards | `eb598aa5bcdd` |
| onion-plugins | plugins | greenfield | plugin-marketplace, public-distribution, claude-code | `eb598aa5bcdd` |
| onion-codex | standalone | distilled | substrate-port, openai-codex, portability-proof, deterministic-guards | `n/a` |
| marcio-pessoal | standalone | regulated | life-kg, kg-sdaal-method, research-arm, n1-dogfood | `n/a` |
| second-brain-marcio | standalone | regulated | second-brain | `19304c943bcb` |
| onion-pedro | standalone | greenfield | field-dogfood, greenfield-adoption, compliance | `165e1e13b11f` |
| onion-arthur | standalone | greenfield | greenfield-adoption, design, branding, storytelling | `165e1e13b11f` |
| poc-venda-direta-pdi | standalone | greenfield | greenfield-adoption, document-comparison, compliance-nda, public-procurement | `219e9a5f365b` |
| arandek | standalone | legacy | field-dogfood, legacy-adoption, monorepo, upstream-signal | `40fe1629d59f` |
| onion-dist | standalone | greenfield | distribution-algorithms, kg-sdaal-method, research-arm, benchmarking | `e88c1e11e051` |
| sge | standalone | regulated | licitacao-publica, lei-14133, regulated-greenfield, analise-tecnica, checklist-qualidade | `1d04d4e24cec` |
| hub-formacao-enterprise | hub | greenfield | hub-de-adocao, formacao-hands-on, company-brain, spec-as-code | `f32e2f931c73` |
| sacola-de-ideias | standalone | greenfield | astro-site, institutional, greenfield-dogfood | `8e2517724c0a` |
| portal-gamificacao | standalone | greenfield | gamification, maagica, collaborator-layer, kg-sealing-field-signal, domain-kb-two-layers | `ce60ec13f298` |
| jogo-da-vida | standalone | greenfield | gamification, maagica, expo-universal, turborepo, kg-radar-js-port, pre-adoption-dogfood | `df031ef53683` |
| onion-slm | standalone | greenfield | slm, eval-de-dominio, roteiro-gradual | `9e75a73d0401` |
| onion-curation | standalone | greenfield | curadoria, dissecacao, mercado | `4e488f2fef65` |
| agente-whatsapp | standalone | greenfield | whatsapp, agente-de-conversa, canal-de-conversa | `6276201205d3` |
| onion-company-brain-product | standalone | greenfield | company-brain, produto, atendimento | `56bcd68122bd` |
| onion-kg-ssot | standalone | greenfield | kg-ssot, schema, produto | `fb2a7d72c98c` |
| bomtexto | standalone | greenfield |  | `bd769f168411` |
| maestro-notebook-test | standalone | greenfield | a2a-spike | `n/a` |
| maestro-peer-test | standalone | greenfield | a2a-spike | `n/a` |
| watcher-onion-evolve | standalone | greenfield | webhooks, a2a | `n/a` |
| onion-vps-ops | standalone | greenfield | operacao, infra, vps | `6760a7bede50` |
| onion-svc-librechat | standalone | greenfield | servico-vps | `n/a` |
| onion-svc-gokapi | standalone | greenfield | servico-vps | `n/a` |
| onion-svc-logto | standalone | greenfield | servico-vps | `n/a` |
| onion-svc-waha | standalone | greenfield | servico-vps | `n/a` |
| onion-svc-vaultwarden | standalone | greenfield | servico-vps | `n/a` |
| onion-vps-supabase | standalone | greenfield | servico-vps | `n/a` |
| onion-vps-vikunja | standalone | greenfield | servico-vps | `n/a` |
| onion-messaging | standalone | greenfield | mensageria, channels-mcp, a2a | `e4c954ebad47` |
| onion-central | standalone | greenfield | central-de-conversa, roteador-brain, conectores | `85e03c2be2dc` |
| onion-bridge | standalone | greenfield | servico-vps, a2a, ponte | `n/a` |
| consultoria-analise-de-caso | standalone | greenfield | consultoria, extract-meeting, pain-price | `e4c954ebad47` |
| brain-onion-evolve | standalone | greenfield | persona, ecosystem-brain | `n/a` |
| dev-nwrjqojj | consumer | greenfield | a2a-spike | `n/a` |
| onion-factory | standalone | legacy | mundos-3d, visualizacao-de-sessoes, kit-de-fabrica | `496895c3afb4` |
| onion-construction | standalone | greenfield | mundos-3d, plantas, construcao-de-sitios | `678f9e0f126f` |
