# A lista de revogação da federação A2A

> Contrato do item 1 do MVP do canal dev↔brain (Delphi `dev-brain-3x3-1127`, desenho selado pelo maestro em
> 27/11 com a troca da curadoria: revogação em falha fechada). Nó: `D_DEV_BRAIN_REVOCATION_LIST_FORMAT_1129` em
> [a2a-backbone-product-2026-11.kg.yaml](../research/a2a-backbone-product-2026-11/a2a-backbone-product-2026-11.kg.yaml).
> Leitor e escritor de referência: [`a2a-revocation.py`](../../../.claude/utils/federation-transport/a2a-revocation.py).

## O problema

O item 1 do MVP pede três coisas:

1. uma chave revogada é recusada por mecanismo medido;
2. a ponte e o repassador leem a MESMA lista, a cada mensagem;
3. desligar a pessoa no Logto revoga o membro no mesmo ato.

A curadoria acrescentou a falha fechada: sem lista legível, recusa.

## O que já existia (medido em 29/11)

- **A lista de permissão.** A chave pública do membro fica pinada em
  `.claude/utils/federation-transport/jwks/<kid>.pem`, e o `kid` fica declarado em `members.yaml` (`a2a.keys`).
  O `a2a-verify.sh` exige as duas coisas. Elas entram por PR e só valem depois do merge.
- **O convite da ponte.** O arquivo de convites do onion-bridge (`a2a-invites.json`) tem um campo `revoked` em
  cada convite, e o `a2a-invite.sh revoke` o marca. O arquivo é relido a cada POST, mas é privado da ponte: o
  repassador não o lê, e ele só fala do bearer, não da chave.
- **Nenhuma lista comum.** Revogar uma chave hoje é tirar o `kid` por PR. Isso leva horas e não passa pelo
  desligamento no Logto.

## A decisão: uma lista de negação, no modelo da CRL

O padrão de mercado para «esta credencial já não vale, antes de vencer» é a **CRL do X.509** (RFC 5280 §5). Ela
traz número de sequência, data de emissão (`thisUpdate`), data da próxima emissão (`nextUpdate`) e um motivo por
entrada. Quem lê depois do `nextUpdate` trata a lista como vencida. A alternativa, publicar o JWKS sem a chave
revogada, foi descartada aqui. O JWKS do core é pinado por PR e não tem prazo, então tirar a chave dele não
revoga «no mesmo ato» e não dá falha fechada.

A lista é **de negação**, por cima da lista de permissão. O pino continua entrando por PR. A revogação sai na hora,
sem PR, e vence o pino. Membro ou `kid` fora da lista segue as regras de sempre do gate.

## O formato (versão 1)

```json
{
  "version": 1,
  "type": "onion-a2a-revocation-list",
  "issuer": "onion-evolve",
  "sequence": 7,
  "this_update": "2026-11-29T15:00:00Z",
  "next_update": "2026-12-06T15:00:00Z",
  "members": [
    { "member": "<id do membro>", "revoked_at": "2026-11-29T14:58:12Z", "reason": "logto-suspended",
      "logto_sub": "<id do usuário no Logto>" }
  ],
  "keys": [
    { "kid": "<kid>", "member": "<dono do kid>", "revoked_at": "2026-11-29T14:00:00Z", "reason": "key-compromise" }
  ]
}
```

| Campo | Regra |
|---|---|
| `version` | `1`. Outra versão (ou booleano) torna a lista inválida |
| `type` | exatamente `onion-a2a-revocation-list` |
| `issuer` | id de membro do emissor (hoje, `onion-evolve`) |
| `sequence` | inteiro ≥ 1. Toda escrita soma 1, como o `cRLNumber` |
| `this_update` | quando a lista foi escrita: UTC, `AAAA-MM-DDTHH:MM:SSZ`. Até 5 min no futuro |
| `next_update` | quando a lista vence. Precisa ser maior que `this_update` e ficar a no máximo 31 dias dele |
| `members[]` | membro revogado inteiro: todas as chaves dele, em todo receptor que confere a lista (ver «Quem lê») |
| `keys[]` | um `kid` revogado, de qualquer membro que o apresente |
| `reason` | `unspecified`, `key-compromise`, `superseded`, `cessation-of-operation` (o CRLReason do RFC 5280) ou `logto-suspended` |
| `logto_sub` | opcional, só em `members[]`: o id do usuário no Logto, a chave do mapa único do item 5 |

As chaves de topo são exatamente essas oito, e cada entrada só aceita os campos da tabela. Uma entrada fora da
forma derruba a lista toda. Pular só ela deixaria de pé o membro que ela revogava.

## Onde mora e quem escreve

- **Caminho:** `/srv/onion-a2a/revocations.json`. Quem chama pode trocar por `A2A_REVOCATIONS_FILE`, sempre com
  caminho absoluto. Ficar fora de `/home` é de propósito: a ponte roda como `onion`, o repassador como a conta da
  brain, e o `/home/marcio` é `0750`.
- **Posse e modo:** o diretório é do escritor (a conta do core). O arquivo é do dono do diretório ou do root (um
  `sudo … revoke` grava como root e segue legível). Ninguém mais pode
  gravar neles (o leitor recusa se o grupo ou outros tiverem escrita). O arquivo fica `0644` para os leitores de
  outro uid. `A2A_REVOCATIONS_OWNER_UID` fixa o dono esperado; a ativação o põe na ponte e no repassador.
- **Quem escreve:** só o core, pelo escritor de referência, que grava em temporário, faz `fsync` e `rename` e
  usa trava `flock`:

  ```bash
  a2a-revocation.py init    --issuer onion-evolve                 # uma vez, depois que o root cria o diretório
  a2a-revocation.py revoke  --member <id> --reason logto-suspended --logto-sub <sub>
  a2a-revocation.py revoke  --member <dono> --kid <kid> --reason key-compromise
  a2a-revocation.py refresh                                       # carimba de novo o prazo (timer diário)
  ```

- **No mesmo ato do Logto:** o desligamento da pessoa no Logto dispara o `revoke --member`, que leva junto o
  `logto_sub`. O caminho é o webhook `User.SuspensionStatus.Updated` do Logto (e o `User.Deleted`), recebido
  pelo vigia em `hooks.onionevolve.com`. Até esse fio existir, o operador desliga no Logto e roda o `revoke` na
  mesma operação (ver «O que está simulado»).
- **Integridade:** nesta etapa a integridade vem da posse do arquivo, como no arquivo de convites e no JWKS
  pinado. Uma lista assinada (JWS do emissor, no molde da Token Status List da IETF) fica para quando um leitor
  morar em outra máquina (etapa 3, AWS).

## Como a ponte e o repassador leem

Todo leitor chama o MESMO programa, isolado do diretório corrente:

```bash
python3 -I .claude/utils/federation-transport/a2a-revocation.py check --member <id> [--kid <kid>]
```

A resposta é uma linha JSON com vocabulário fechado. Ela nunca ecoa valor lido do arquivo.

| Saída | `result` | `reason` | O leitor faz |
|---|---|---|---|
| 0 | `allowed` | `ok` | segue para as outras checagens |
| 1 | `revoked` | `member-revoked` ou `kid-revoked` | recusa a operação |
| 3 | `unavailable` | `revocation-list-<motivo>` | **recusa** (falha fechada) |
| 2 | `usage` | `bad-member`, `bad-kid`… | defeito de quem chamou: recusa |

Os motivos do 3 são `absent`, `dir-absent`, `dir-not-directory`, `dir-writable-by-others`, `symlink`,
`unreadable`, `not-regular`, `writable-by-others`, `owner-not-dir-owner`, `dir-owner-foreign`, `owner-not-pinned`,
`too-large`, `not-json`, `duplicate-key`, `not-object`, `bad-keys`, `bad-version`, `bad-type`, `bad-issuer`,
`bad-sequence`, `bad-timestamp`, `issued-in-future`, `bad-validity`, `stale`, `bad-entries`, `bad-member-entry`,
`bad-key-entry`, `path-not-absolute`, `io-error` e `internal-error`.

Quem lê, e em que momento:

- **O gate do core (`a2a-verify.sh`, camada 5c).** Roda depois da assinatura, porque aí o `from` e o `kid` já
  estão provados. Vale quando o receptor declara `a2a: { revocation: required }` no `members.yaml`, ou quando o
  operador aponta `A2A_REVOCATIONS_FILE`. A exigência do registro entra por PR e não some se faltar uma env. Os
  vetos são `revoked:member`, `revoked:kid`, `revocation-list-unavailable:<motivo>` e
  `revocation-policy-unreadable` (valor desconhecido em `a2a.revocation`).
  A ponte (no `POST /a2a/<receptor>`) e o daemon da fila (no `relay-submit`) já chamam esse gate, então os dois
  passam pela lista sem código novo de leitura, **desde que** o receptor exija a lista ou a env esteja no ambiente
  do processo. Receptor sem a exigência e processo sem a env não conferem a lista: é por isso que a ativação liga a
  exigência nos dois receptores do canal (`brain-granaai` e `onion-evolve`) e põe a env na ponte e no daemon.
- **A ponte, fora do gate.** O `tasks/get` não leva envelope assinado e não passa pelo gate. Por isso a ponte
  chama o `check --member` a cada leitura de caixa e a cada submissão, antes do gate.
- **O repassador.** Ele confere pelo gate da fila. Se quiser recusar antes de gastar o gate, chama o mesmo
  `check`.

## O que acontece sem leitura

Recusa, sempre:

- no gate, veto `revocation-list-unavailable:<motivo>`;
- na ponte, `503` com `revocation-list-unavailable`;
- no repassador, recusa de operador (o 75 do contrato da fila): o envelope fica na pasta, porque o defeito é da
  infra e não do envelope.

A lista vencida também é lista que não serve. Se o `refresh` diário parar, tudo para no `next_update`, e a
falha aparece em vez de deixar passar revogação velha. O prazo padrão é de 7 dias, carimbado de novo todo dia.

## Ativação (em ordem)

1. **Root:** `install -d -o marcio -g marcio -m 0755 /srv/onion-a2a`.
2. **Core:** `a2a-revocation.py init --issuer onion-evolve` e o timer diário do `refresh`.
3. **Ponte e daemon da fila:** `A2A_REVOCATIONS_FILE=/srv/onion-a2a/revocations.json` e
   `A2A_REVOCATIONS_OWNER_UID=<uid do core>` no ambiente dos dois serviços.
4. **Core, por PR:** `a2a: { revocation: required }` nos receptores `brain-granaai` e `onion-evolve`. Só depois
   dos passos 1 a 3. Antes disso, a exigência fecharia as filas vivas.

## O que está simulado e o que fica de fora

- **Simulado:** o diretório em `/srv` (ato de root) e o fio do webhook do Logto até o `revoke`. A bancada roda a
  lista num diretório temporário, e o desligamento é o `revoke --logto-sub` chamado à mão.
- **Sem mutante (declarado):** `owner-not-dir-owner` (forjar outro dono pede root) e o `io-error`/`internal-error`.
- **Readmissão:** fica fora do MVP. A entrada em `members[]` revoga TODO kid do membro, inclusive um kid novo, e o
  escritor não tem `unrevoke`. Readmitir exige tirar a entrada, o que vira subcomando do escritor quando o primeiro
  caso aparecer; até lá, é edição deliberada do operador, com a lista reescrita pelo `refresh` depois.

## Prova

- `a2a-revocation-bench.py`: 67 casos (o que a lista decide, falha fechada, ambiente, escritor, 20 revogações
  concorrentes).
- `a2a-revocation-mutants.sh`: 27 mutantes do leitor e do escritor (inclui a trava `flock`), cada um morto pela bancada.
- `run_a2a_revocation_selftests` no `lint-selftest.sh`: a camada 5c do gate, com 13 casos e 3 mutantes.
