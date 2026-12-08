# Second Brain e a central: o produto, a versão pessoal e o uso no WhatsApp

> **Versão**: 1.0.0 | **Última atualização**: 2026-12-08 | **Categoria**: Conceitos
> O company-brain é o **produto**. O second-brain é a **versão pessoal** dele. A onion-central é o **uso**
> do second brain de uma pessoa no WhatsApp, como o Instinct faz: ela é canal e agente, e não tem memória
> própria.

---

## 📋 Metadata

| Campo | Valor |
|---|---|
| Decisão | `D_SECOND_BRAIN_CENTRAL_FRAME_1208` em `docs/evolution/research/second-brain-company-brain-2026-11/second-brain-company-brain-2026-11.kg.yaml` |
| Vertical de origem | `D_SECOND_BRAIN_VERTICAL_2026_11` (25/11) |
| Cards | épico SAC-941; orquestração da POC SAC-947 |
| Mapa | `docs/onion/poc-central-map.html` (mapa local, só no core: no adotante o caminho não existe) |

## O arranjo

| Camada | O que é | Exemplos |
|---|---|---|
| Produto | o motor, sem dado de ninguém | company-brain |
| Uso por empresa | o produto rodando com o dado de uma empresa | um `brain-<empresa>` por empresa (por exemplo, com Slack e ClickUp) |
| Versão pessoal | o mesmo produto, para uma pessoa | second-brain |
| Uso pessoal | a versão pessoal com o dado de uma pessoa | `second-brain-<pessoa>` |
| Uso por canal | conversar com o uso pessoal fora do terminal, e ele agir | onion-central no WhatsApp |

**Por que assim.** Tiago Forte define o second brain como um **sistema**, e o app é só um elemento dele.
Luhmann descrevia o fichário como uma segunda memória **com quem se conversa**. A central é essa conversa
por um canal: o cérebro continua sendo o sistema por trás. As fontes, lidas pela onion-messaging em 08/12,
estão no card SAC-941.

**A fronteira do dado.** O dado pessoal mora só no repo privado da pessoa (`second-brain-<pessoa>`). Ele
nunca vai para o core, para as portas públicas nem para o painel. O pessoal e a organização não se
misturam: é a mesma separação que o hub-app já faz, `p:<sub>` para o pessoal e `o:<orgId>` para a
organização.

## O fluxo da demo de 10/12

1. A pessoa escreve do próprio número para o número do Onion (o WAHA em GOWS, a 2ª instância).
2. O WAHA entrega por `hooks.onionevolve.com` ao vigia da onion-messaging, que normaliza para
   `onion.chat/v1` (com o `@lid` do GOWS) e põe na fila assinada.
3. A onion-central consome a fila, classifica e age:
   - pergunta → `kg_ask` da kg-ssot;
   - card → o task manager do Onion;
   - agenda → leitura do endereço iCal.
4. A resposta volta pelo `watcher reply`, e o painel `panel.onionevolve.com` mostra o laço, sem dado pessoal.

Na demo, o grafo do kg-ssot comum e o da curadoria fazem o papel do second-brain da pessoa. Depois
da palestra, a raiz do grafo da central passa a ser o repo privado dela (SAC-946).

## O que isto NÃO é

- Não é um terceiro cérebro: a central não guarda memória própria.
- Não é a porta do cérebro de time: o time continua no `brain-<empresa>` dele.
- Não conecta o WhatsApp pessoal de cada usuário: todos escrevem para **um** número da central (SAC-930).
