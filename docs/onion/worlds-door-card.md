# Card do maestro: o mundo 3D em worlds.onionevolve.com

> Autorizado pelo maestro em 2026-12-24: na internet, atrás de senha, só para ver (KG-vps-605). Os atos abaixo são
> **seus**: a sessão ensaia e não aplica. Cada comando é uma linha só. Nó no grafo: `D_WORLDS_PUBLIC_DOOR_1224`.

## O caminho de um pedido

| Peça | Onde | Dona |
|---|---|---|
| Porta pública: senha, só GET e HEAD | `ops/caddy/conf.d/worlds.caddy` | onion-evolve |
| Página | `127.0.0.1:4172` | onion-factory (código) e onion-vps-ops (serviço) |
| Cena, visão pública, sem `--operator` | `127.0.0.1:4182`, `ops/worlds-scene-service.sh` | onion-evolve |

## Ligar, nesta ordem

Rode no checkout principal do onion-evolve, na `main`, depois do merge.

⚠️ **Faça o passo 1 logo depois do merge.** Com o `worlds.caddy` na `main` e sem a senha gerada, o
`install-caddy-config.sh` recusa a instalação inteira, também para os outros sites. Os que já estão no ar não caem.

1. Senha (gerada e guardada no `pass`, nunca mostrada): `! bash ops/caddy-site-secrets.sh worlds onion/worlds WORLDS`
2. Cena, ensaio: `! bash ops/worlds-scene-service.sh install`
3. Cena, para valer: `! bash ops/worlds-scene-service.sh install --apply`
4. Página: o instalador da onion-vps-ops, que entrega o comando dela. Ela precisa estar no **modo público**, que só
   aceita o endereço da internet (um pedido direto ao loopback dá 403, e isso está certo). Só siga se isto der 200:
   `curl -s -o /dev/null -w '%{http_code}\n' -H 'Host: worlds.onionevolve.com' http://127.0.0.1:4172/`
5. DNS, na sessão da onion-vps-ops: `! bash tools/acts/dns-hostinger.sh set worlds A vps-ipv4 --apply`
6. Porta pública, ensaio, com o DNS já respondendo: `! bash ops/install-caddy-config.sh --plan`
7. Porta pública, para valer: `! bash ops/install-caddy-config.sh`
8. Senha no celular: usuário `maestro`; a senha sai com `pass show onion/worlds-basic-auth`, num terminal só seu.

## Provar de fora (no 4G, não na rede da VPS)

- Sem senha, tem de dar 401: `curl -s -o /dev/null -w '%{http_code}\n' https://worlds.onionevolve.com/api/onion/history`
- Com senha (o curl pergunta), 200: `curl -s -o /dev/null -w '%{http_code}\n' -u maestro https://worlds.onionevolve.com/`
- Com senha, POST dá 405: `curl -s -o /dev/null -w '%{http_code}\n' -u maestro -X POST https://worlds.onionevolve.com/`
- No celular, a cena abre e se atualiza.

O estado da cena, a qualquer hora: `! bash ops/worlds-scene-service.sh status`

## Voltar e desligar

- Cena na cópia anterior: `! bash ops/worlds-scene-service.sh rollback --apply`
- **Fechar a porta já:** `! sudo rm /etc/caddy/conf.d/worlds.caddy && sudo systemctl reload caddy`
- Fechar de vez: tirar `ops/caddy/conf.d/worlds.caddy` do repo por PR. Sem isso, o próximo `install-caddy-config.sh`
  põe a porta de volta.
- Desligar a cena: `! bash ops/worlds-scene-service.sh uninstall --apply`
- Trocar a senha: `! bash ops/caddy-site-secrets.sh worlds onion/worlds WORLDS --rotate` e, em seguida, o passo 7.

## O que esta porta não resolve

- A senha é o único fator, e o Caddy não limita tentativas. A gerada tem 32 caracteres: não a troque por uma curta.
- Quem protege os nomes é o modo público da página («Posto N», «Card N»), não a cena: a 4182 ainda traz ids e títulos.
  Antes de uma segunda pessoa, resolva `Q_PUBLIC_PRIVACY`.
- O nome do site fica público no registro de certificados.
- O login pelo Logto é a fatia seguinte.
