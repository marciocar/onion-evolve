# Fábrica e construção dos mundos 3D — papéis, ligações e padrões

---

## 📋 Metadata

| Campo | Valor |
|-------|-------|
| **Versão** | 1.0.0 |
| **Data de Criação** | 2026-12-21 |
| **Última Atualização** | 2026-12-21 |
| **Categoria** | Concepts |
| **Aplicação** | Ecossistema Onion: quem projeta, quem valida e quem desenha os mundos 3D, e por qual contrato eles se ligam |

---

Os mundos 3D do Onion são feitos por duas peças, cada uma com uma sessão dona (I3, um escritor por repo), mais uma
sessão auxiliar da fábrica no notebook. As duas peças se ligam por contrato, e nenhuma escreve no repo da outra; a
auxiliar escreve no repo da fábrica por clone e branch próprios, e quem revisa e faz o merge é a onion-factory. Decisão do maestro em 2026-12-21, card SAC-1538 (a planta
do sítio como contrato).

## Quem faz o quê

| Peça | Onde roda | É dona de | Não faz |
|---|---|---|---|
| **onion-construction** | notebook (poupa a CPU da VPS) | as **plantas** de cada sítio: terreno, área externa, tamanho do prédio, ambientes por tipo e o arranjo de cada um, por mundo; o catálogo de tipos | não muda o contrato, não desenha |
| **onion-factory** | VPS | o **contrato** (`plan.v1` e o contrato de cena), o validador, o adapter `/api/conveyor`, a esteira e o merge do mundo | não projeta a planta de cada mundo |
| **onion-factory-notebook** (auxiliar da onion-factory, não é membro) | notebook (Chrome com GPU) | os PRs do **render** no repo da fábrica (`public/conveyor.js`, `public/plan-live.js`): salão, ambientes, lobby, área externa, câmera e tour; a onion-factory revisa e faz o merge | não faz merge, não muda o contrato nem a planta |

O core (onion-evolve) orquestra, revisa e leva as decisões ao maestro. A curadoria (onion-curation) faz a espiada de
mercado antes de cada desenho. A messaging leva os recados entre as sessões.

## O fluxo

1. A **construção** escreve a planta do sítio.
2. A **fábrica** valida a planta pelo `plan.v1`, recusa a inválida dizendo o motivo, e serve a válida pelo adapter.
3. O **notebook** desenha o mundo a partir do que a fábrica serve, e mede a tela.

## A planta

A planta cobre o **sítio inteiro**, não só o salão de produção:

- o terreno e a área externa;
- o tamanho do prédio e de cada ambiente;
- os ambientes por **tipo**: produção, sala de reunião, auditório, setor, sala de trabalho, lobby, doca, escritório;
- o **arranjo** dentro de cada ambiente: fileira, ilha, estações soltas ou outro desenho;
- a ligação entre os ambientes (portas e corredores), para a navegação, o tour e a câmera.

Não há teto fixo nem forma fixa. Tipo novo de ambiente ou de arranjo entra **por registro**, nunca por `if` no
código. A planta padrão reproduz o sítio de hoje, com o kit idêntico na tela.

## Padrões de projeto

Pergunta do maestro em 2026-12-21: seguimos padrões como o
[Factory Method](https://refactoring.guru/design-patterns/factory-method)? Seguimos, e cada um tem o seu lugar:

| Padrão | Onde |
|---|---|
| Factory Method com registro | cada tipo de ambiente e de arranjo é uma fábrica registrada por nome; a planta escolhe pelo nome |
| Abstract Factory | a skin de cada mundo (Onion, a de um cliente, marketing) é uma família de peças trocada inteira |
| Builder e Director | a construção é o Director (decide o quê e em que ordem); o render é o Builder (monta) |
| Prototype | plantas-modelo (escritório padrão, auditório padrão) que se clonam e ajustam |

Por baixo de tudo, o mercado de cena 3D e de jogos usa layout orientado a dado. A espiada da curadoria confirma ou
refuta essa leitura antes do desenho do `plan.v1`.

## Fontes

- Registro: `docs/evolution/federation/members.yaml` (membros `onion-construction` e `onion-factory`).
- Cards: SAC-1538 (planta como contrato), KG-181 (fileiras por sala), KG-162 (épico dos mundos 3D), KG-207 (o par
  da planta na fábrica).
