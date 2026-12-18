---
title: "Second Brain pessoal × Company Brain — vertical do Onion? (decisão aberta, recomendação C com limites)"
date: 2026-11-25
kg: docs/evolution/research/second-brain-company-brain-2026-11/second-brain-company-brain-2026-11.kg.yaml
run_id: wf_4dcf9417-edc
tokens: 7762046
agents: 106
duration_min: 23.9
genre: decision
mode: decision
budget: { maxFetch: 15, maxVerify: 25 }
review_after: 2027-01-16
kg79_rounds:
  - { run_id: wf_7d0797d8-725, mode: primaries, tokens: 2972803, agents: 42, duration_min: 25.3, sources: 18 }
  - { run_id: wf_652506da-34d, mode: primaries, tokens: 1122457, agents: 15, duration_min: 13.9, sources: 6 }
kg79_ceiling: "1,5M no despacho do core; o maestro autorizou ~3-4M sem cortes em 2026-12-17; medido 4.095.260 (≈0,1M acima, declarado)"
---

# Second Brain pessoal × Company Brain — decisão aberta

> **Projeção** do grafo `second-brain-company-brain-2026-11.kg.yaml` (234 nós desde a rodada KG-79 de 2026-12-17, eram 74; radar `--integrity --schema` exit 0; contrato exit 0).
> Se esta prosa divergir do grafo, vale o grafo. Nó de decisão: **`D_SECOND_BRAIN_VERTICAL_2026_11`**, **selada pelo maestro em 2026-11-25** (ver «Selos de 25/11» abaixo). O run em si não selou nada: nasceu `open`.
> Retorno íntegro do run em `data/wf_4dcf9417-edc-return.json`; os das duas rodadas KG-79 em `data/wf_7d0797d8-725-return.json` e `data/wf_652506da-34d-return.json`.

## Rodada KG-79 (2026-12-17): a empresa com Company Brain, cada pessoa com o seu Second Brain

Pedido do maestro, despachado pelo core como o card local KG-79. A pergunta nova é
**`Q_KG79_COMPANY_BRAIN_PERSONAL_SECOND_BRAIN_EXIT_MAP_1217`**: quem é dono da memória pessoal de IA numa conta da
empresa, o que acontece com ela quando a pessoa sai, se a pessoa a leva, o que a lei brasileira diz e o que um
contrato de saída do pessoal para a empresa precisa ter. Foram duas rodadas em modo primaries, com leitura integral,
ancoragem por um verificador separado e Elenxo. Nenhuma decisão nova: a **`D_SECOND_BRAIN_VERTICAL_2026_11`** segue
selada como estava. A `Q_SECOND_BRAIN_COMPANY_BRAIN_2026_11` passou a `done`, porque a decisão de 25/11 a responde.

### O mapa medido: a memória pessoal numa conta da empresa

| Fornecedor | Quem liga a memória | O admin vê o conteúdo? | Na saída da pessoa | A pessoa leva? |
|---|---|---|---|---|
| Anthropic (Claude Team/Enterprise) | o dono, para a organização inteira (`E_KG79_ANTHROPIC_ORG_MEMORY_SWITCH`) | não (`E_KG79_ANTHROPIC_OWNER_CANNOT_VIEW_MEMORY`) | remover não apaga conta nem dados; a retenção personalizada não cobre a memória de quem saiu; a exclusão é pedida ao Suporte (`E_KG79_ANTHROPIC_EXIT_RETENTION_NOT_COVERING_MEMORY`) | só enquanto membro, e só se o dono ligou «Allow members to export their own data» (`E_KG79C_ANTHROPIC_MEMBER_MEMORY_EXPORT_NEEDS_OWNER_SWITCH`); depois da saída, nenhum artigo diz (`E_KG79C_ANTHROPIC_LEAVING_ORG_ONLY_ARTIFACT_LINKS`) |
| OpenAI (ChatGPT Business) | o admin; desligar no workspace APAGA as memórias dos membros (`E_KG79_OPENAI_WORKSPACE_OFF_DELETES_MEMORIES`) | não medido | conversas do removido não vão ao dono e ficam retidas sem prazo no Business (`E_KG79_OPENAI_REMOVED_MEMBER_CHATS_NOT_TRANSFERRED`, `E_KG79_OPENAI_BUSINESS_RETAINS_INDEFINITELY`); o artigo não fala de memória | não medido |
| Microsoft (365 Copilot) | a memória mora numa pasta oculta da caixa Exchange do usuário (`E_KG79_MS_COPILOT_MEMORY_IN_EXCHANGE_MAILBOX`) | sim: pesquisa, exporta e apaga via eDiscovery, sem trilha de auditoria no Purview (`E_KG79_MS_ADMIN_EDISCOVERY_EXPORT_DELETE_MEMORY`, `E_KG79_MS_MEMORY_NO_AUDIT_NO_RESTRICTION`) | **contraditório**: a página de 2026-12-08 diz que a retenção do Purview não se aplica à memória; a MC1478965, lida num espelho, diz que o DLM passa a reter (`E_KG79C_MS_PURVIEW_RETENTION_NOT_FOR_MEMORY_PAGE_1208` × `E_KG79C_MS_MC1478965_MIRROR_DLM_RETAINS_MEMORY`) | não medido |
| Google (Gemini no Workspace) | o admin decide se o histórico é salvo e por quanto tempo (`E_KG79_GOOGLE_ADMIN_SETS_CONVERSATION_RETENTION`) | os dados são da empresa como cliente (`E_KG79_GOOGLE_WORKSPACE_DATA_IS_CUSTOMER_DATA`) | o que não é transferido é apagado, recuperável por 20 dias (`E_KG79_GOOGLE_UNTRANSFERRED_DATA_DELETED`) | Takeout só se o admin habilitar e antes da exclusão; a cobertura do Gemini não foi verificada (`E_KG79_GOOGLE_TAKEOUT_BEFORE_DELETION_IF_ENABLED`). As fontes tratam do HISTÓRICO, não da memória |
| Glean (Assistant) | memória privada por usuário | não (`E_KG79_GLEAN_MEMORY_PRIVATE_ADMIN_CANNOT_VIEW`) | apagada junto com o usuário (`E_KG79_GLEAN_USER_DELETED_MEMORY_DELETED`) | nenhuma página fala de exportação |
| Notion (Agent) | memórias privadas; o dono desliga para o workspace (`E_KG79_NOTION_AGENT_MEMORIES_PRIVATE_OWNER_SWITCH`) | não medido | páginas privadas ficam ocultas; só o dono Enterprise as transfere, em até 30 dias, a outro usuário atual (`E_KG79C_NOTION_ONLY_ENTERPRISE_OWNER_TRANSFERS_DEPROVISIONED`, `E_KG79C_NOTION_TRANSFER_WINDOW_UNDER_30_DAYS`) | nenhuma página diz; o «owned» do Notion é papel de produto, não titularidade (`E_KG79C_NOTION_LEAVER_MAY_LEAVE_OWNED_PAGES`) |

**Leitura do mapa:** em nenhum dos seis a pessoa leva a memória por direito do produto. Quando há saída, ela
passa pela chave do dono (Anthropic), por um pedido da empresa (Google) ou não existe (Glean). O controle é sempre
da organização. A diferença está em ver ou não o conteúdo: a Microsoft vê e apaga sem trilha, enquanto Anthropic,
Glean e Notion declaram que o admin não vê.

### A lei no Brasil (texto, não interpretação)

- **LGPD:** finalidade, necessidade, transparência e prestação de contas no art. 6º, I, III, VI e X
  (`E_KG79_LGPD_ART6_*`); portabilidade no art. 18, V, que depende de regulamento da ANPD não ancorado
  (`E_KG79C_LGPD_ART18_V_PORTABILITY`); eliminação no art. 18, VI, que vale só para o que foi tratado com
  consentimento (`E_KG79C_LGPD_ART18_VI_ERASURE_CONSENT`); registro das operações no art. 37
  (`E_KG79C_LGPD_ART37_RECORD_OF_PROCESSING`). A exceção do uso pessoal (art. 4º, I) foi rejeitada na ancoragem
  e segue aberta.
- **Lei 9.609, art. 4º:** o programa feito no contrato é do empregador. É do empregado só com as DUAS condições
  do §2º (`E_KG79_LEI9609_ART4_P2_EMPLOYEE_TWO_CONDITIONS`), o que completa a `E_OBJECAO_04`. Isso cobre programa de
  computador, não memória nem texto, que caem na Lei 9.610, não lida.
- **Lei 9.279, arts. 88, 90 e 91:** invenção do empregador, do empregado ou comum, e a presunção de um ano depois
  da saída (`E_KG79_LEI9279_ART88_P2_ONE_YEAR_PRESUMPTION`). Para a memória, é analogia.
- **CLT, arts. 611-A e 611-B:** o rol do 611-A é exemplificativo e o do 611-B é taxativo. Que a IA no trabalho seja
  tema negociável pelo inciso X é inferência, declarada como tal (`E_KG79_CLT_611A_X_TIMEKEEPING_NEGOTIABLE`).
- **ANPD:** há nós sobre IA e direitos do titular (`E_KG79_ANPD_*`), mas **nenhuma posição sobre o trabalho**. O
  documento da 1ª rodada saiu sem id nem URL, e a fonte da rodada complementar não foi alcançada. As
  `E_OBJECAO_06`, `E_OBJECAO_35`, `E_OBJECAO_54` e `E_OBJECAO_55` seguem abertas.

### O contrato de saída do pessoal para a empresa: elementos com base ancorada

1. **Finalidade nomeada** de cada fluxo do Second Brain para o Company Brain (LGPD art. 6º, I).
2. **Mínimo necessário:** só o recorte que a finalidade pede, nunca o cérebro inteiro (art. 6º, III).
3. **Transparência:** a pessoa sabe o que sai, para onde e por quanto tempo (art. 6º, VI).
4. **Trilha:** registro de cada operação (art. 37) e demonstração de medidas (art. 6º, X). Isso é o que a
   Microsoft hoje NÃO dá à memória (`E_KG79_MS_MEMORY_NO_AUDIT_NO_RESTRICTION`).
5. **Titularidade separada do produto:** o que é programa ou invenção segue as Leis 9.609 e 9.279; o resto do
   cérebro pessoal fica sem regra ancorada aqui.

É a opção C já selada em `D_INDIVIDUAL_ORGANIZATION_SHARING_CRITERION` (fluxo assimétrico por finalidade), agora
com o texto legal citado. Desenho, não parecer jurídico.

### Retenção quando o produto acaba

- **Mem:** somente-leitura desde 18/12/2026 e fim em 15/01/2027, com exportação em ZIP pelo computador
  (`E_KG79_MEM_HELP_TIMELINE_READ_ONLY_SHUTDOWN`, `E_KG79_MEM_HELP_EXPORT_ZIP_FROM_DESKTOP`). Isso supera em tier a
  `E_F15`. A política de privacidade não promete eliminação depois do fim: a regra geral é eliminar ou anonimizar
  sem prazo, e os backups ficam isolados sem prazo (`E_KG79C_MEM_POLICY_*`). O destino dos dados é
  **indeterminado, com transferência possível em venda de ativos** (trecho visto, não ancorado). A rota acionável é
  o titular pedir o encerramento da conta antes de 15/01/2027.
- **Ollie:** fim em 06/11/2026 (`E_KG79_OLLIE_SUNSET_NOV_6_2026`), o que supera a data da `E_F10` sem confirmar a
  causa que ela atribui. A carta não diz o destino dos dados (`E_KG79_OLLIE_LETTER_SILENT_ON_DATA_FATE`).

### O que as comunidades dizem (vozes, não maioria)

Cada nó é **um comentário ou um usuário**, nunca «a comunidade». No HN, um comentário guarda as notas de longo prazo
em Markdown e SQLite locais, e outro pergunta se os dados do Mem viram ativo vendido. Um diz que indivíduos acham a
memória do Claude ou do GPT suficiente, e outro que Markdown local serve a uma pessoa e não a um time. No Obsidian,
um usuário extrai lições gerais do cofre de trabalho para o pessoal sem levar o cofre, e outro avisa que o OneDrive
do empregador é mau lugar para o que se quer manter. No Latent Space, a tese registrada é que a memória é a camada
de valor e que a memória gerenciada tranca no fornecedor. O Reddit não foi alcançado daqui (403), e o «Show HN:
Pluto» não foi lido.

### NÃO-VERIFICADOS da rodada KG-79 (declarado)

- **Objeções que bloqueiam e seguem de pé:**
  - o destino da memória do Copilot na saída (`E_OBJECAO_41`), pela contradição entre a página e o espelho da MC1478965;
  - a posição da ANPD no trabalho (`E_OBJECAO_54`, `E_OBJECAO_55`);
  - a exportação depois da saída na Anthropic.
- **Não medidos:**
  - ChatGPT: a memória do membro removido;
  - Gemini: a memória («Saved info») no Workspace;
  - Notion e Glean: a titularidade contratual;
  - Lei 9.610;
  - LGPD art. 4º, I.
- **Contas:** 1ª rodada com 18 fontes, 70 ancoradas e 24 rejeitadas (18 exageradas, 4 não encontradas e 2 afirmadas
  sem citação); complementar com 6 fontes, 5 lidas, 23 ancoradas e 6 rejeitadas. A contabilidade está em
  `E_LACUNAS_KG79_2026_12` e `E_LACUNAS_KG79C_2026_12`.
- **Nós antigos tocados:** o verificador do motor tratou o grafo como novo e exigiu `trace` com caminho ou URL. O
  escritor trocou o `trace` de 49 nós antigos e guardou o texto original em `x_trace_note` (os 49 conferem, medido
  na passada isolada). Só 9 dos traces novos são URL, todas já presentes no arquivo antigo; os outros 40 são caminho
  de arquivo, 24 deles para esta SYNTHESIS (projeção do grafo), e o modo de re-medir original vive só em
  `x_trace_note`. A `E_F15` passou a `superseded`. Nenhum nó antigo saiu.

### valeu-a-pena (KG-79)

São **4.095.260 tokens** nas duas rodadas, para **160 nós novos**: ≈ 25,6k por nó, contra ≈ 42k da rodada de primárias
de referência (`wf_1865aba9-e20`) e ≈ 291k da varredura. O teto do despacho era de 1,5M. O maestro escolheu «sem
cortar (~3-4M)» antes do run, e o medido ficou ≈ 0,1M acima desse teto, declarado aqui. Valeu no lado empresa
(cinco dos seis fornecedores com primária) e na lei (texto ancorado). Não fechou o que mais importava ao maestro,
se a pessoa leva a memória, porque as próprias fontes dos fornecedores não dizem.

## Custo declarado (run de 25/11)

| Item | Valor |
|---|---|
| Tokens | 7.762.046 |
| Workers do run | 106 · 15 fontes · 58 claims · 25 verificadas (19 confirmadas, 6 refutadas) |
| Parede | ≈ 23,9 min (1.432.945 ms) |
| Orçamento | `maxFetch` 15 · `maxVerify` 25 |
| Elenxo | sim (modo decisão): 37 objeções sobreviventes, todas modeladas como `E_OBJECAO_` |

## Selos de 25/11 (depois do run, pelo `/meta:decide`, destino desenho)

- **`D_SECOND_BRAIN_VERTICAL_2026_11`:** escolhida **C (central de decisão do company-brain) primeiro, depois B (vertical irmã federada) usando o aprendizado de A (ADR-003)**. Descartadas: A como caminho principal agora; D antes de decidir. Pedido junto: Delphi com os envolvidos, trazido ao `/meta:decide`, e jornadas certificadas fim a fim de forma ordenada e progressiva.
- **`D_SECOND_BRAIN_ORDER_1125`** (Delphi `second-brain-order-1125`, 3 rodadas, 4 participantes, 0 objeções; síntese em `data/delphi-second-brain-order-1125.md`): **Selar e começar (MVP 0 primeiro)**. Ordem Lean: MVP 0, MVP 1 (5 dias, N=1, fila única), incremento 1 só se uso ≥ 3 de 5 dias e ação ≥ 50% em 24 h, incremento 2, depois B. O ambiente de teste do Slack fica, e o aviso do MVP 1 sai também pelo WhatsApp via WAHA.
- **`E_MVP0_MEDIDA_1125`:** o MVP 0 já rodou: 3 de 3 decisões reais seladas, laço fechado, ≈ 2 min 39 s de resposta e ≈ 4 min até o último selo, 2 recusas do selador por flag nova (relato da sessão que o executou).

## Resumo

Em novembro de 2026 o segundo cérebro pessoal com IA vive mais como camada de memória para desenvolvedores do que como app de consumo. A Mem0 captou US$ 24M e chegou a 186M de chamadas por trimestre em 2025, enquanto apps de consumo morrem: o Mem encerra em 15/01/2027 depois de cerca de US$ 29M investidos, e a Ollie fechou em 06/11/2026. A ponte pessoal-empresa está em construção. O Solid tem grupo de trabalho no W3C, e a Inrupt pede consentimento revogável com auditoria. O Stanford trata a memória como portátil e governada pelo usuário, mas a fronteira é jurídica e de trilha, não criptográfica: revogar não apaga a cópia. A lei sobre quem é dono do gêmeo digital do empregado segue em aberto. Recomendo a vertical Second Brain como irmã do Company Brain. O cérebro pessoal fica do lado do indivíduo, no modelo do ADR-003 (o KG cifrado no celular). A interconexão com a empresa passa pelo kg-ssot e pelo A2A, com fluxo assimétrico por finalidade (a opção C já selada em D_INDIVIDUAL_ORGANIZATION_SHARING_CRITERION). A porta de entrada é o app da central de decisão. Não recomendo abrir agora o mercado de vender ou alugar habilidades e contatos: a pesquisa não confirmou nenhum caso que funcione.

## A decisão e as opções (antes do selo)

| Opção | O quê |
|---|---|
| **A** | retomar o ADR-003 do Onion Pessoal (KG cifrado no celular, só contexto de-identificado à nuvem) |
| **B** | Second Brain como vertical irmã do Company Brain, com interconexão federada (A2A, kg-ssot) |
| **C** | começar pelo app como central de decisão (company-brain PR #29 / SAC-554), com o indivíduo como usuário dentro do Company Brain |
| **D** | rodada complementar antes de decidir: (2) mercados/falhas (GPT Store, Bloomberg, snyk ToxicSkills, Zep wallet fallacy) e eixo BR (ANPD TS-04-2026, Lei 9.609 art. 4º, CLT 483) |

**Recomendação do Elenxo (afirmação de um agente, sem votação): opção C, com limites.** Começar pela central de decisão que já existe no company-brain (PR #29, SAC-554), com o colaborador como usuário que **puxa** do company brain o que lhe cabe, sem fluxo do pessoal para a empresa salvo publicação autoral explícita. Na dúvida, não sai. Íntegra e as seis condições no `narrative` do nó `D_SECOND_BRAIN_VERTICAL_2026_11`. Nenhuma opção foi morta por evidência (0 `REFUTES`, 41 `CONSTRAINS`).

## O mercado

Capital e mercado: (1) A infraestrutura de memória para desenvolvedores atrai capital. A Mem0 captou US$ 24M no total: seed de US$ 3,9M e Série A de US$ 20M liderada pela Basis Set Ventures, com Peak XV, Y Combinator, GitHub Fund e Kindred Ventures (TechCrunch, 28/10/2025). As chamadas de API foram de 35M a 186M por trimestre em 2025. (2) O app de consumo de segundo cérebro perde dinheiro. O Mem queimou cerca de US$ 29M de capital de risco e encerra em 15/01/2027 (anúncio de 17/11/2026). A Ollie, assistente de IA para famílias, fechou em 06/11/2026 por falta de crescimento e de capital (lista "AI graveyard" do TechCrunch, 14/11/2026). (3) Padrões e infraestrutura: o Solid tem grupo de trabalho no W3C (Linked Web Storage, julho de 2026), a Inrupt lançou o ESS 3.0 com Access Grant para agentes de terceiros (27/05/2026) e a MacPaw publicou o Portable Memory (preprint, sem adoção). (4) Analistas jurídicos (Gowling WLG, 30/06/2026; Mondaq, 02/06/2026) apontam a propriedade do gêmeo digital do empregado como questão em aberto. SEM SINAL CONFIRMADO para: rodadas ou M&A de marketplaces de habilidades, conhecimento, agentes ou contatos entre pessoas e empresas (c2c, c2b, b2b2c), receita de criadores individuais, cooperativas de dados com tração, e capital de company brain em novembro de 2026. As claims sobre o Claude Marketplace (23/09/2026, sem repasse a independentes) e o Salesforce AgentExchange foram refutadas. O corpus de setembro já registrava E_MERCADO_NO_CAPITAL_SIGNAL_EMPLOYEE_DATA: nenhum capital medido em dados do empregado.

## Perguntas que ficaram abertas

- O ADR-003 (KG cifrado no celular, só contexto de-identificado à nuvem) aguenta uma terceira parte com interesse oposto, o empregador? Ou precisa de um ADR novo para a saída do pessoal para a empresa, com finalidade, mínimo necessário e trilha, sem depender de revogação?
- Na lei brasileira: o empregado é dono do que está no Second Brain dele e foi feito no expediente, ou isso é produto do trabalho do empregador (art. 4º da Lei 9.609 e art. 88 da Lei 9.279)? Acordo coletivo pelos arts. 611-A e 611-B pode legitimar a ligação entre os dois cérebros? É a mesma lacuna que a rodada D de setembro deixou aberta.
- Qual é o formato de troca entre o Second Brain e o Company Brain: o kg-ssot nativo por A2A, exportação compatível com Solid/LWS ou com o .mem da MacPaw, ou os dois? Qual deles atende à regra de não depender de serviço externo sem isolar o Onion do padrão que vencer?
- O app da central de decisão (company-brain PR #29, card SAC-554) é o lugar certo para o primeiro pedaço pessoal, ou mistura de saída os dois lados no mesmo aparelho, criando o risco de vigilância que a opção C quer evitar?
- Existe algum mercado de habilidades, agentes ou contatos entre pessoas e empresas com receita medida em novembro de 2026? É preciso uma rodada própria com primárias (Anthropic, Salesforce, MCP registry, A2A/AAIF) antes de qualquer decisão sobre o item (2).
- Por que o Mem e a Ollie morreram (retenção, custo de captura, ausência de ciclo de trabalho)? Um segundo cérebro que entra pelo trabalho, com a central de decisão como uso diário, escapa desse padrão? Falta medir com dados de retenção.
- O gêmeo digital do empregado, que o mercado já faz, deve ser uma linha vermelha explícita no desenho do Second Brain, com nó de decisão no grafo e uma guarda que barra treinar sobre o estilo e o julgamento do colaborador sem consentimento?

## O que a pesquisa não cobre

O que a pesquisa NÃO cobre: (a) Item (2) quase vazio. Nenhuma claim confirmada sobre vender, alugar ou cobrar habilidade, conhecimento, estratégia, agentes ou contatos, nem sobre MCP ou A2A como mercado ou sobre cooperativas de dados. A recomendação de não abrir esse mercado agora vem da ausência de evidência, não de evidência contrária. (b) Lei brasileira ausente nesta rodada: as fontes jurídicas são de common law (Reino Unido). O corpus de setembro (compartilhamento-individuo-organizacao-2026-09) já tem o EXEMPLO 7 do Guia de Legítimo Interesse da ANPD, a ausência medida de decisão sancionadora da ANPD sobre monitoramento e as lacunas abertas: acórdão do TST e acordo coletivo pelos arts. 611-A e 611-B da CLT. Esse corpus vale para o Second Brain sem mudança, porque o problema é o mesmo. (c) O que TRANSFERE do corpus, porque é o mesmo problema: D_INDIVIDUAL_ORGANIZATION_SHARING_CRITERION (opção C, fluxo assimétrico por finalidade, com a rodada D como condição) governa a interconexão; o INVARIANTE 0 do ADR-003 (KG no celular, a VPS nunca toca o KG cru) governa o lado pessoal; e a regra de não depender de serviço externo exclui o Solid hospedado por terceiros como dependência obrigatória. Solid e Inrupt, se usados, entram só como ponte opcional. (d) O que DIFERE e precisa ser desenhado frente ao corpus: o ADR-003 previa só envio de contexto de-identificado à nuvem do próprio usuário, não a ida para o Company Brain de um empregador. A empresa é uma contraparte com interesse oposto (vigilância, gêmeo digital). Por isso falta um contrato de saída do pessoal para a empresa com finalidade, mínimo necessário e trilha, e esse contrato não pode contar com a revogação, já que o Solid mostra que revogar não apaga. (e) Pontos fracos: os dados da Mem0 são de outubro de 2025; o fechamento do Mem vem de agregador de tier 4 (falta o anúncio primário); o SwarmVault não tem data; o artigo da Vectorize é de fornecedor sobre concorrente. (f) Não medimos o estado atual dos repos onion-pessoal, onion-pessoal-kg e onion-pessoal-app (parados desde julho) nem a maturidade do PR #29 da central de decisão. A ordem recomendada (começar pelo app da central de decisão) depende disso. (g) A pesquisa não mediu a demanda real do lado pessoal: as mortes do Mem e da Ollie apontam para retenção baixa, mas não sabemos se um segundo cérebro preso ao trabalho, entrando pela central de decisão, escapa desse padrão.

## NÃO-VERIFICADOS (declarado)

- **`unverified`:** 0.
- **`refuted`: 6 claims** (a maioria por fonte fraca ou por escopo, não por evidência contra):

  - (0-3, tier 8) A mesma fonte afirma que esse contexto pessoal deve poder ser compartilhado seletivamente por papel, consentimento e finalidade. É o único trecho sobre fronteira indivíduo×organização, e a página não trata de empresas. — <https://digitaleconomy.stanford.edu/publication/the-future-of-personal-ai-portable-and-persistent-personal-memory-through-a-unified-human-context-protocol/>
  - (0-3, tier 6) A memória de agente é lock-in e hoje é imóvel e sem formato comum entre fornecedores. ChatGPT lançou memória em fev/2024, Gemini em fev/2025 e Claude em set/2025. O paper descreve três falhas: imobilidade de conteúdo, ausência de representação compartilhada e retirada (esquecimento) não comprovável. — <https://research.macpaw.com/publications/portable-memory/portable-memory.pdf>
  - (0-3, tier 5) Grandes plataformas absorveram funções de startups independentes de agentes e automação (Relay encerrou em ago/2026; Notion Mail previsto para 22 set 2026), o que pesa contra um app pessoal sem diferencial. — <https://techcrunch.com/2026/11/14/the-ai-graveyard-a-running-list-of-projects-and-startups-that-didnt-make-it/>
  - (1-2, tier 4) O Claude Marketplace abriu em 23 de setembro de 2026 com mais de 2.000 conectores e plugins. Clientes empresariais aplicam parte do gasto comprometido com a Anthropic em software de parceiros, e não há repasse de receita a desenvolvedores independentes. — <https://www.llms.blog/posts/nobody-got-paid-what-the-gpt-store-chatgpt-apps-and-claude-marketplace-actually-built>
  - (0-3, tier 4) Os marketplaces de IA que funcionam são canais de compra B2B (ex.: Salesforce AgentExchange, lançado em março de 2025 com mais de 200 parceiros), não canais de monetização para criadores individuais. Isso sustenta o fracasso do c2b e do c2c de habilidades e agentes no item (2). — <https://www.llms.blog/posts/nobody-got-paid-what-the-gpt-store-chatgpt-apps-and-claude-marketplace-actually-built>
  - (0-3, tier 3) Um second brain e um company brain compartilham a mesma arquitetura de memória; diferem em consumidor, modelo de permissões e modos de falha, e uma camada bem arquitetada serve ambos da mesma infraestrutura com escopos user_id e org_id. — <https://vectorize.io/articles/second-brain-vs-company-brain>

- **`notVerifiedByBudget`: 33 claims lidas e não verificadas** (o teto `maxVerify` 25 as deixou de fora). Por fonte:

  - 3 × <https://research.macpaw.com/publications/portable-memory/portable-memory.pdf>
  - 2 × <https://www.mondaq.com/uk/contracts-and-commercial-law/1795628/ai-digital-twins-in-the-workplace-the-legal-and-ethical-risks>
  - 2 × <https://www.llms.blog/posts/nobody-got-paid-what-the-gpt-store-chatgpt-apps-and-claude-marketplace-actually-built>
  - 3 × <https://edmcouncil.org/wp-content/uploads/2026/08/EDMWebinar_Solid-and-ODI_Q-and-A_20260714.pdf>
  - 3 × <https://techcrunch.com/2026/11/14/the-ai-graveyard-a-running-list-of-projects-and-startups-that-didnt-make-it/>
  - 1 × <https://code.claude.com/docs/en/memory>
  - 2 × <https://techcrunch.com/2025/10/28/mem0-raises-24m-from-yc-peak-xv-and-basis-set-to-build-the-memory-layer-for-ai-apps>
  - 4 × <https://github.com/swarmclawai/swarmvault>
  - 2 × <https://vectorize.io/articles/second-brain-vs-company-brain>
  - 2 × <https://digitaleconomy.stanford.edu/publication/the-future-of-personal-ai-portable-and-persistent-personal-memory-through-a-unified-human-context-protocol/>
  - 3 × <https://gowlingwlg.com/en/insights-resources/articles/2026/emerging-employment-law-issues-for-employers>
  - 3 × <https://www.inrupt.com/blog/ess-version-3-0-making-consumer-data-ready-for-ai-assistants>
  - 3 × <https://zeli.app/story/50526537>

- **`budgetDropped`: 39 fontes** achadas e não lidas (o teto `maxFetch` 15). As de relevância alta: 
[Zep: The AI Memory Wallet Fallacy](https://blog.getzep.com/the-ai-memory-wallet-fallacy/); [Covington: works council rights in AI implementation projects (jul/2026)](https://www.cov.com/-/media/files/corporate/publications/2026/07/works-council-rights-in-ai-implementation-projects.pdf); [Snyk ToxicSkills: malicious agent skills on ClawHub](https://snyk.io/blog/toxicskills-malicious-ai-agent-skills-clawhub/); [TechCrunch: Meta adquire a Limitless (ex-Rewind)](https://techcrunch.com/2025/12/05/meta-acquires-ai-device-startup-limitless/); [Claude Code Changelog oficial](https://code.claude.com/docs/en/changelog); [TwinMind raises $5.7M for an ambient AI second brain](https://techcrunch.com/2025/09/10/ex-google-x-trio-wants-their-ai-to-be-your-second-brain-and-they-just-raised-6m-to-make-it-happen); [Ardoq acquires GraphLake to build an EA-grade context graph for enterprise AI](https://www.ardoq.com/news/ardoq-graphlake-context-graph-enterprise-ai); [Thoughtworks Radar: context engineering (Adopt)](https://www.thoughtworks.com/en-ec/radar/techniques/context-engineering); [Gartner: What the 2026 Hype Cycle for Agentic AI Reveals](https://gartner.com/en/articles/hype-cycle-for-agentic-ai); [Opal: Private Memory for Personal AI (arXiv, abr/2026)](https://arxiv.org/html/2604.02522v1). A lista integral está no retorno do run.

> ⚠️ Isto pesa sobre o item (2) da pergunta (mercados de vender ou alugar habilidades, agentes e contatos): as claims contrárias foram cortadas ou não lidas. A recomendação de não abrir esse mercado agora vem de **ausência de evidência**, não de evidência contrária. É o motivo da opção D.

## valeu-a-pena

7.762.046 tokens ÷ 70 nós do run ≈ **110.886 por nó**. Só 19 dos 70 nós são achados confirmados (≈ 408 mil por achado); os outros 51 são a pergunta, a decisão, as 4 opções, as 37 objeções do Elenxo, o mercado, as lacunas e 6 superações. O que se comprou: o Elenxo derrubou a premissa da opção A («só de-identificado à nuvem» não confere com o que o app pessoal faz hoje) e separou o que a evidência sustenta do que só a ausência de evidência sugere. O mercado de (2) segue sem prova nos dois sentidos.
