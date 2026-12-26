---
branch: fix/bench-inherited-1226
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 0b93681b801c937d28a4444deaccbe16611cc45d9949ec6cb000f1caea4c25dd
reviewed_code_sha256: 59a2f8493ca661727c7dd66af213228284c1d7640175d4413e6ae50ee2539df7
reviewed_head: a624ac27d9ff0c4cec8d00b131b816dc0d4aac43
findings_total: 36
findings_real: 36
findings_blocking: 7
tokens: 2064406
duration_min: 138
findings_fixed: 14
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "quatro leitores isolados (vigia em duas leituras, emissor em duas, faixas e seletor em três), cada um em cópia própria"
nota: "Cada peça foi lida no ramo dela; aqui os commits entram em linha reta, com conflito só no inventário gerado. A última cura do seletor (o juiz volta ao bash -n) foi lida pelo core, sem leitor isolado. findings_fixed conta os 7 bloqueantes e 7 dos demais; o resto está nos limites. duration_min soma as janelas dos leitores, com espera."
---

# Passada adversarial: `fix/bench-inherited-1226`

## O que muda

- **Emissor de baseline (KG-vps-740):** script que só cita `--emit-baseline` deixa de contar como emissor; conta quem trata a opção em rótulo de `case` ou em comparação. O mutante do aviso de clone prova antes a cópia limpa.
- **Vigia do pré-commit (KG-232):** o gate do commit e a bancada morrem quando o git que os chamou morre, e o vizinho do mesmo grupo segue vivo.
- **Bancada do gerenciador local em faixas (KG-vps-741):** os casos rodam em faixas paralelas; no sinal ao pai, faixas e netos morrem antes de a pasta temporária ser apagada.
- **Seletor de famílias do pré-voo (KG-vps-742):** mudar uma função auxiliar escolhe quem a chama. O fim de cada função é o primeiro `}` na coluna 0 que o `bash -n` aceita.

## Achados

Bloqueantes, todos curados:

1. O vigia morria junto no sinal ao grupo.
2. O git morto antes de o vigia nascer passava sem ser visto.
3. O cabeçalho do vigia prometia proteção sem `setsid`; o limite agora está dito.
4. A expressão do emissor ainda tomava mensagem por emissor, em três cenários.
5. A família que chama a auxiliar mudada sumia da seleção sem aviso (`a2a_verify`).
6. O SIGTERM tardio no pai deixava a pasta temporária da bancada em faixas.
7. O juiz único do seletor podia executar um trecho da bancada; voltou ao `bash -n`.

## Mutantes

Cada cura tem caso e mutante que morre pelo motivo certo, conferidos pelos leitores ou pela bancada: (g-MUT2) e (g2) do emissor, (lanes) e (lanes-late) das faixas, (r8d-MUT), (r8e-MUT2) e (r8f-MUT) do seletor, e os do vigia em `pre_merge_commit`.

## Limites declarados

- O emissor é lido por linha, não pelo shell: rótulos com alternativa vazia, `--emit-baseline=*)` e comparações com prefixo ficam fora e saem com rc 3.
- O vigia não viaja ao pré-commit do adotante; sem `setsid`, o sinal ao grupo o alcança; `nohup` não protege a bancada do fim do shell, `setsid` protege.
- As faixas dependem do `prctl` do Linux; no sinal tardio pode sobrar um `tmp.*` de neto no `TMPDIR`.
- O seletor não reconhece os cabeçalhos `f() (`, `function f {` e `f () {`; nenhuma auxiliar da bancada os usa hoje.
