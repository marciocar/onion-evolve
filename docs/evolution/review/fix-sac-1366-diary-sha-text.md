---
branch: fix/sac-1366-diary-sha-text
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 60f9b02ad5a1aecc5f885293bdf753695722df090e8c0b1e3f1349360a095ea5
reviewed_code_sha256: c78e5019d7b3fbc953a63518e0a0e172b960624cd4e0bd63c6bfd326f9a2e0b1
reviewed_head: 8d96eca1c71ebdc5a9ab77c3975c2539b3aa6345
findings_total: 9
findings_real: 9
findings_blocking: 2
tokens: 417659
duration_min: 18
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em três leituras: a entrega (REPROVADO, 1 bloqueante), a cura da porta mini (REPROVADO, 1 bloqueante) e a cura dos plugins (APROVADO)"
nota: "as leituras foram no 886945a6, no 387ad115 e no 8d96eca1; a mensagem do 1º commit (ee2aa367) é de 16/12 e ainda diz «38 de 38»"
---

# Passada adversarial: `fix/sac-1366-diary-sha-text`

## O que muda

Um sha ou texto com forma de número saía sem aspas do escritor de grafo e voltava número no leitor do contrato: o diário de hora em
hora perdia a batida. A regra de aspas passa a morar em `utils/kg/yaml_text.py`, usada pelo diário e pelo provider local de tarefas.

## Achados

**1ª leitura, da entrega: REPROVADO.**

1. **(blocking)** A porta mini levava o `adapters/kg.py` sem o `yaml_text.py`, e o provider local sairia rc 2 mesmo com a kg-ssot
   vendorizada. Curado na lista do `roles.yaml`, com o caso `minidoor`.
2. Octal e hexadecimal não tinham caso, e o mutante sobrevivia. Curado: `0o17` e `0x1F` entraram no `numtext`.
3. O `card-node.py` culpava o PyYAML por qualquer falha de carga. Curado.
4. O caractere U+0085 volta como espaço. Limite declarado.
5. O sha do caso (c) do diário é fixo dentro de cada ambiente, não entre ambientes. Limite declarado.

**2ª leitura, da cura da mini: REPROVADO.**

6. **(blocking)** Nos plugins o provider quebrava: um saía com traceback, outro não levava o arquivo. Curado: o adapter acha o arquivo
   ao lado do task manager, o `onion-engineering` leva a pasta, e o caso `plugin` monta os três plugins de verdade.
7. O caso `minidoor` reprovava num adotante sem commit. Curado: só roda na fonte.
8. O caso não medido contava como verde. Curado: sai «NÃO MEDIDO» e fora da conta.

**3ª leitura, da cura dos plugins: APROVADO.**

9. A pasta `utils/kg` leva ao `onion-engineering` o `kg-migrate-v3.py` (102 KB), que só serve ao core. Limite declarado.

Resistiram: 30 mil textos sorteados e todas as formas pedidas, como valor e como chave; 1 diário, 84 nós de card e 713 cards locais
regravados em memória, sem mudança de valor nem de tipo.

## Mutantes

- Bancada do provider local: 20 de 20 casos, 43 de 43 mutantes. O caso `plugin` traz o próprio mutante (procurar em `.claude/`).
- Diário: cinco casos novos, cada um com um mutante que morre.
- Três mutantes do refutador: dois morreram na 1ª leitura; o do octal, que sobreviveu, morre desde a cura.

## Limites declarados

- U+0085 vira espaço, e o surrogate solto o leitor recusa.
- O sha do caso (c) muda com `i18n.commitEncoding` ou com autor vindo do ambiente.
- O `kg-migrate-v3.py` já viajava em outros três plugins com a mesma pasta; tirá-lo de todos fica fora deste PR.
- Fora de grafo, três escritores gravam `source_commit` sem aspas (`write-stamp.sh`, `decouple-source.sh`, `emit-inbound-report.sh`).
  Quem os lê hoje usa awk; um leitor YAML quebraria.
- Não medidos: plugin instalado no cache real do Claude Code, e outras versões do git além da 2.43.0.
