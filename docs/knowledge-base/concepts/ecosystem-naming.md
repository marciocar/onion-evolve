# Nomes do ecossistema — prefixo por tipo, alias em vez de rename

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.1.0 |
| **Data de Criação** | 2026-11-27 |
| **Última Atualização** | 2026-11-28 |
| **Categoria** | Concepts |
| **Aplicação** | Sistema Onion: como nomear cada peça do ecossistema no registro da federação (`members.yaml`) |

### Fontes

- Decisão do maestro de 2026-11-27, nó `D_ECOSYSTEM_NAMING_PATTERN_1127` no grafo `docs/onion/graph/onion-identity-2026-07.kg.yaml` (card SAC-567).
- Padrão de mercado de prefixo por tipo de recurso: [Azure Cloud Adoption Framework: define your naming convention](https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/resource-naming) (nov/2026).
- KBs irmãs: [Onboarding do adotante](adopter-onboarding.md).

---

## 1. O padrão

Cada peça nova leva no nome um prefixo que diz o tipo dela:

| Tipo | Forma do nome | Exemplo |
|---|---|---|
| Company Brain de uma empresa | `company-brain-<empresa>` | `company-brain-acme` |
| Second Brain de uma pessoa | `second-brain-<pessoa>` | `second-brain-ana` |
| Peça do Onion | `onion-<peça>` | `onion-<peça>` |
| Serviço da VPS | `onion-vps-<serviço>` | `onion-vps-<serviço>` |

A **Persona do Onion Evolve** é uma categoria à parte. Ela é o cérebro do próprio Onion Evolve, que não
é company brain nem second brain. Ela é uma peça (`piece: true`), mas é a única peça cujo nome não leva o
prefixo `onion-`: o nome dela é fixo e está no registro da federação. Ela não tem isenção nas guardas: o
nome é varrido como qualquer id.

O projeto comum de um adotante (o produto de um cliente, um site, um experimento) **não** entra no
padrão. Ele não é peça do ecossistema, então o nome dele segue sendo o slug do projeto.

## 2. Por que o nome importa tanto

O `id` de um membro no registro da federação é **termo de varredura**. As guardas do lint leem os ids
do registro e procuram cada um deles no que viaja para os adotantes:

- a REGRA 36 (Superfície VENDORIZADA sem nome comercial de cliente) procura os ids de adotante;
- a REGRA 106 (Superfície que viaja passa pela varredura de vazamento da publicação) procura os ids
  `onion-*` de adotante;
- a REGRA 119 (O diff não acrescenta nome de repo ou de clone de adotante não federado) usa os ids como a
  lista do que já é público.

Por isso, renomear custa caro. O nome antigo some do registro, mas continua escrito em grafos,
mensagens e históricos. A guarda deixa de procurar por ele, e esse nome vira um ponto cego.

## 3. A regra do alias e do gatilho

**O que já existe não é renomeado.** Uma peça antiga que fica fora do padrão ganha dois campos no
registro:

- `aliases:` é a lista dos nomes do padrão. Ela é escrita **numa linha só**, por exemplo
  `aliases: [company-brain-acme]`, porque os leitores das guardas são scripts awk e só leem essa forma.
- `rename_trigger:` é o evento com nome em que o rename vai acontecer, por exemplo «renomear na migração
  para a AWS».

O alias é um nome registrado de verdade:

- as guardas procuram o alias do mesmo jeito que procuram o id;
- um alias não pode ser igual a nenhum id nem a outro alias, sem diferença de maiúscula e minúscula;
- um alias começa e termina em letra ou dígito, e não pode ser só o prefixo (`company-brain`, `second-brain`,
  `onion`, `onion-vps`, `brain`), porque isso colide com nomes do próprio framework (o Company Brain também é
  nome de vertical);
- o alias precisa ser lido igual pelo validador e pelos leitores awk das guardas. Por isso a chave fica
  simples (`aliases:`, sem aspas, sem tag, sem escape) e direto no membro, nunca aninhada noutro bloco;
- alias sem gatilho é erro, e gatilho sem alias também.

Quando o gatilho chega, o rename é um ato próprio: o id passa a ser o alias, e todas as referências
mudam no mesmo movimento.

## 4. Chave, nome e classe

Desde 2026-11-28 (decisão do maestro, SAC-569), o registro separa três coisas:

- o **id** é uma chave estável. Ele não muda à toa, porque outros arquivos apontam para ele;
- o **nome** e os **aliases** são rótulos. Eles podem crescer sem mudar a chave;
- a **classe** (`class: client` ou `class: internal`) diz se o nome precisa de proteção.

| Classe | O que é | O que a varredura faz |
|---|---|---|
| `client` | projeto de um adotante ou qualquer membro cujo nome identifica alguém de fora | a REGRA 36 e a REGRA 106 procuram o id e os aliases no que viaja e reprovam se acharem |
| `internal` | peça ou serviço do próprio Onion | o nome é público: a varredura não o procura |

O **default é seguro**: membro sem `class:` é `client`. Esquecer a classe nunca tira um cliente da proteção.

Um membro `internal` não pode carregar nome de cliente. O validador compara os nomes só pelas letras e
dígitos, sem maiúsculas, e reprova quando o id, um alias ou o `name:` dele contêm o id ou o alias de um
membro `client`, ou um termo da lista privada de clientes. O termo da lista nunca é impresso. Se a lista não
puder ser lida, o validador avisa que essa parte não foi verificada.

Todo `internal` precisa ter um id ou um alias com o prefixo `onion-`, porque ele é peça ou serviço do
próprio Onion. Quando um membro passa de `client` para `internal`, o validador avisa no PR, para o revisor
confirmar.

A REGRA 119 e o filtro P2 do `projection-safety.sh` não mudam com a classe. Os dois tratam todo nome do
registro como público (a 119 só acusa nome que **não** está no registro), então valem igual para as duas
classes.

## 5. Quem confere

O `bash .claude/validation/members-validate.sh` confere o registro. A REGRA 66 (Registro da federação
validado no gate) o roda no lint.

| O que ele confere | Efeito |
|---|---|
| Forma do alias, colisão com id ou alias, prefixo nu, alias sem gatilho, leitura divergente entre o validador e as guardas | **reprova** |
| Membro **novo** fora dos prefixos do padrão | **aviso** (não reprova) |
| No core, o mapa de nomes ao lado do registro (obrigatório): todo membro uma vez, com os mesmos aliases, o mesmo gatilho e a mesma classe | **reprova** |
| Classe fora de `client`/`internal`, leitura da classe divergente entre o validador e as guardas, `internal` com nome de cliente | **reprova** |

O aviso de membro novo não reprova por uma razão concreta. O registro não tem um campo com o tipo da
peça, e o projeto comum de um adotante não tem prefixo no padrão. Um erro que reprovasse acusaria todo
adotante novo legítimo. O aviso só aparece no PR que registra o membro, porque compara com o registro
da `origin/main`.

**O mapa** fica no core, em `docs/evolution/federation/ecosystem-naming-map.md`. Ele lista todas as
peças com estas colunas: id atual, tipo, conforme o padrão, alias e gatilho de rename. Esse arquivo não
viaja no `/meta:adopt`, porque cita ids de adotante, e as guardas que varrem o que viaja o reprovariam.

## 6. Como registrar uma peça nova

1. Escolha o prefixo pelo tipo da peça (seção 1).
2. Antes de registrar, faça o grep do nome contra o framework (`.claude/` e `docs/`). O id vira termo
   de varredura, e um nome que já aparece no que viaja faz a REGRA 36 ou a REGRA 106 reprovar.
3. Decida a classe: `internal` só para peça ou serviço do próprio Onion; na dúvida, deixe sem `class:` (vale `client`).
4. Registre no `members.yaml` e acrescente a linha no mapa, com a classe, no mesmo PR.
5. Rode `bash .claude/validation/members-validate.sh`.
