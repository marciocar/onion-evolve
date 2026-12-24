---
branch: feat/kg-vps-605-worlds-door
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 06910e445c4bb2e9e4e87deb09ad8f62e4fff85890f4cceaf0dc09c648cbdd80
reviewed_code_sha256: a38bf37f872765413d7f9ba5fc6aa97e8e6585bd4e1b0d8c073d0bd7ac58877d
reviewed_head: 6b99b304133bd080e9e1a5363b14838fb43f4074
findings_total: 14
findings_real: 14
findings_blocking: 1
tokens: 545050
duration_min: 29
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "três leituras isoladas: 9b654fcab aprovada com sete achados menores; o delta até 3d4839fab reprovado; o delta até 18bc12fa6 aprovado; o delta de uma linha até 6b99b304 aprovado"
nota: "tokens medidos nos transcritos dos três leitores. Duração: 9 + 10 + 5 min de leitura."
---

# Passada adversarial: `feat/kg-vps-605-worlds-door`

## O que muda

- `ops/caddy/conf.d/worlds.caddy`: worlds.onionevolve.com atrás de senha, só GET e HEAD.
- `ops/worlds-scene-service.sh`: a cena pública como serviço de usuário na 4182, sem `--operator`, com commit fixado, volta e recusas.
- `ops/caddy/service-vhosts.tsv`: a linha do vhost do Nango, com o conteúdo no repo dele.
- `ops/moat-targets.tsv`: o `--apply` e a unit da cena entram na fronteira do que só o humano faz.
- `docs/onion/worlds-door-card.md` e o grafo do mapa: os atos em ordem e a decisão.

## Achados

**1ª leitura, em 9b654fcab: aprovado, 7 menores**

1. (curado) O card não dizia que a página precisa do modo público, nem como conferi-la com o Host certo.
2. (curado) `systemctl` na unit da cena não estava na lista do MOAT.
3. (curado) O `uninstall` apagava unit que não criou.
4. (curado) O `uninstall` apagava a unit com o serviço ainda vivo.
5. (curado) O `rollback` aceitava cópia alterada.
6. (curado) O script chamava de «visão pública» uma cena que ainda traz ids e títulos.
7. (curado em parte) Cabeçalhos dobrados: os da página saem. O 401 ainda mostra `Server: Caddy`.

**2ª leitura, delta até 3d4839fab: reprovado, 1 bloqueante**

8. (bloqueante, curado) Sem resposta do systemd, o `uninstall` dizia «serviço removido» com o processo vivo.
9. (curado) O `rollback` ignorava `__pycache__` na conferência, e um `.pyc` plantado rodava.
10. (curado) Texto morto numa mensagem de erro.

**3ª leitura, delta até 18bc12fa6: aprovado, 4 menores**

11 a 14 estão em «Limites declarados».

## Mutantes

Família `worlds_scene_service`, no notebook, em 18bc12fa6: 6 casos e 6 mutantes, 12 passaram, 0 falharam, 78 s.

## Limites declarados

- A recusa do `__pycache__` e a dos estados `deactivating` e `activating` foram provadas pela leitura, e não têm caso na bancada.
- Sem barramento, o `uninstall` diz «o serviço não parou» quando só não conseguiu confirmar. O lado é seguro: a unit fica.
- `unknown` conta como parado. O systemd 255 daqui não o emitiu nos casos medidos.
- A unit nunca rodou no systemd de verdade: a prova é a conferência do primeiro `--apply`.
- A senha é o único fator, e o Caddy não limita tentativas. O login pelo Logto é a fatia seguinte.
- A proteção dos nomes está no modo público da página (onion-factory), não neste repo.

## Delta de uma linha na bancada

O pré-voo reprovou um cano no veredito do caso da volta da cena (a catraca do `shell_pipefail_robustness`). A cura lê a saída sem cano. O leitor isolado provou a frase presente (passa, 300 de 300) e quatro estados que têm de reprovar: frase ausente, frase fora das três últimas linhas, arquivo ausente e status com rc 1. As duas famílias passaram.
