# Ligar o envio do retrato do notebook à VPS (KG-vps-450)

Três blocos de colar, **do maestro**. Nenhuma sessão roda estes comandos: criar acesso e agendar são atos dele. Core-only.

O notebook manda à VPS, a cada 10 minutos e quando uma sessão muda de estado, um retrato mínimo: a hora da medida e, por
sessão de `onion-evolve`, `onion-factory` e `onion-construction`, o estado, há quantos minutos está parada e
se está ocupada agora (sim ou não, desde 2026-12-26). As outras sessões viram só um número. Desde 2026-12-27
vai também, num recado à parte, se cada sessão daqueles repos espera você (sim ou não) e o número de perguntas abertas,
sem texto. A mudança de estado de uma sessão da pasta padrão o manda em segundos. Pergunta aberta ou respondida sem
mudança de estado, e sessão de outra pasta de config, esperam a próxima rodada: até 10 minutos. A dúvida, como um menu
que você mesmo abriu, vai como «não». Quem recebe é um usuário da VPS que não faz mais nada.

| Peça | Onde | Dono |
|---|---|---|
| chave só para isto, sem senha | notebook, `~/.ssh/onion-pulse` | você |
| usuário `onion-pulse`, sem senha e sem grupo extra | VPS | root |
| recebedor e linha da chave | VPS, `/usr/local/lib/onion-pulse/` | root |
| retrato e recado da espera | VPS, `/var/lib/onion-pulse/notebook.tsv` e `notebook.waits.json` | `onion-pulse`; os outros só leem |

**Antes de começar:** este PR na main dos dois lados. Rode cada bloco na pasta principal do core.

Tudo passa pelo `ops/pulse-share-setup.sh`. Sem `--apply` ele só ensaia. Com `--apply`, mostra cada comando antes de
rodar e para na primeira falha, com «PARE» e o motivo. Repetir um bloco é seguro.

## Bloco 1, no notebook: a chave

```bash
bash ops/pulse-share-setup.sh key --apply
```

Copie a linha que aparece. Ela é pública; o arquivo sem `.pub` nunca sai do notebook.

## Bloco 2, na VPS: quem recebe

Entre com o usuário que roda a cena e troque o texto entre aspas pela linha do bloco 1:

```bash
sudo bash ops/pulse-share-setup.sh vps 'COLE_A_LINHA_AQUI'
```

É o ensaio: leia os comandos. Se estiver certo:

```bash
sudo bash ops/pulse-share-setup.sh vps 'COLE_A_LINHA_AQUI' --apply
```

Ele confere o sshd e a soma do recebedor, cria o usuário e as pastas, põe o atalho para a cena ler e só no fim instala a
chave. A linha dela tem `restrict`, que tira terminal e túneis, e `command`, que a prende a gravar o retrato do notebook,
peça ela o que pedir. As pastas do programa e da chave são de root: o recebedor não muda o que roda nem quem entra.

## Bloco 3, no notebook: provar e ligar

Troque o endereço e a porta:

```bash
bash ops/pulse-share-setup.sh notebook --host ENDEREÇO_DA_VPS --port PORTA --apply
```

Passaram as três provas? Ligue:

```bash
bash ops/pulse-share-timer.sh install --apply
```

Na 1ª vez, o ssh pede para conferir a VPS. O primeiro comando escreve o apelido `onion-pulse` no topo do `~/.ssh/config`
(com cópia ao lado) e faz três provas: a chave entra e só fala com o recebedor, não ganha terminal, não abre túnel. Se uma
falhar, nada é ligado: desfaça. O segundo manda um envio na hora e só liga o relógio se a VPS o aceitar.

O relógio só envia com o checkout na main, sem mudança por commitar nas peças do envio e sem commit que a `origin/main`
não tenha. Fora disso ele recusa, o motivo fica no `bash ops/pulse-share-timer.sh status`, e o retrato na VPS envelhece à vista.

## Desfazer

Na VPS, o primeiro comando que ele roda já corta o acesso:

```bash
sudo bash ops/pulse-share-setup.sh vps --undo --apply
```

No notebook:

```bash
bash ops/pulse-share-timer.sh uninstall --apply
bash ops/pulse-share-setup.sh notebook --undo --apply
```

Ficam no notebook, sem efeito: a pasta `~/.local/state/onion/pulse-share/` (horas e a assinatura do último envio), a
identidade da VPS no `~/.ssh/known_hosts` e a cópia `~/.ssh/config.bak-onion-pulse`.

## Trocar a chave ou o recebedor

Enquanto o recebedor da VPS for anterior ao campo «ocupada» ou ao recado da espera, o envio sai sem eles. Para a tela
mostrar quem está ocupado e quem espera você, repita o bloco 2 na VPS.

Mudou o `ops/pulse-share.py`? Repita o bloco 2, com a mesma chave. Para trocar a chave, desfaça os dois lados e recomece.
