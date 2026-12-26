---
branch: fix/bench-inherited-1226
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 8a7b003150f09613e084b5142031b90378679ff4f0ba12deb426d633632fcb20
reviewed_code_sha256: f647d209e1f5757093a97005271f2334f5130a8c8ca78dd4f1a770819d9582f6
reviewed_head: 3308d36ca9b3dd1ac8a4ce1d385bb61aec70c4f7
findings_total: 38
findings_real: 38
findings_blocking: 9
tokens: 2064406
duration_min: 138
findings_fixed: 16
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "quatro leitores isolados (vigia em duas leituras, emissor em duas, faixas e seletor em três), cada um em cópia própria"
nota: "Cada peça foi lida no ramo dela; aqui os commits entram em linha reta, com conflito só no inventário gerado. A última cura do seletor (o juiz volta ao bash -n) e as curas dos achados 8 e 9 (vindos da bancada completa, não de leitor) foram lidas pelo core, sem leitor isolado. findings_fixed conta os 9 bloqueantes e 7 dos demais; o resto está nos limites. duration_min soma as janelas dos leitores, com espera."
---

# Passada adversarial: `fix/bench-inherited-1226`

## O que muda

- **Emissor de baseline (KG-vps-740):** script que só cita `--emit-baseline` deixa de contar como emissor; conta quem trata a opção em rótulo de `case` ou em comparação. O mutante do aviso de clone prova antes a cópia limpa.
- **Vigia do pré-commit (KG-232):** o gate do commit e a bancada morrem quando o git que os chamou morre, e o vizinho do mesmo grupo segue vivo.
- **Bancada do gerenciador local em faixas (KG-vps-741):** os casos rodam em faixas paralelas; no sinal ao pai, faixas e netos morrem antes de a pasta temporária ser apagada.
- **Seletor de famílias do pré-voo (KG-vps-742):** mudar uma função auxiliar escolhe quem a chama. Mudar o portão do `item.create`, o saldo ou o nó do card escolhe as seis famílias que passam por eles. O fim de cada função é o primeiro `}` na coluna 0 que o `bash -n` aceita.

## Achados

Bloqueantes, todos curados:

1. O vigia morria junto no sinal ao grupo.
2. O git morto antes de o vigia nascer passava sem ser visto.
3. O cabeçalho do vigia prometia proteção sem `setsid`; o limite agora está dito.
4. A expressão do emissor ainda tomava mensagem por emissor, em três cenários.
5. A família que chama a auxiliar mudada sumia da seleção sem aviso (`a2a_verify`).
6. O SIGTERM tardio no pai deixava a pasta temporária da bancada em faixas.
7. O juiz único do seletor podia executar um trecho da bancada; voltou ao `bash -n`.
8. O caso da prioridade inválida do gerenciador local parava no portão novo e não provava mais o adaptador; a main estava vermelha nele.
9. A guarda de âncoras não procurava na pasta da adoção e acusava de morta uma âncora viva.

## Bancada

A completa, sobre a soma das peças, deu 13.879 casos verdes, 2 falhas (achados 8 e 9) e 1 pulado (sem pwsh). Depois das curas, 24 famílias na cabeça lida: 420 verdes, 0 falhas.

## Mutantes

Cada cura tem caso e mutante que morre pelo motivo certo, conferidos pelos leitores ou pela bancada: (g-MUT2) e (g2) do emissor, (lanes) e (lanes-late) das faixas, (r8d-MUT), (r8e-MUT2) e (r8f-MUT) do seletor, os do vigia em `pre_merge_commit`, (root) do gerenciador local, (0b-MUT) das âncoras e (r9-MUT) do mapa.

## Limites declarados

- O emissor é lido por linha, não pelo shell: rótulos com alternativa vazia, `--emit-baseline=*)` e comparações com prefixo ficam fora e saem com rc 3.
- O vigia não viaja ao pré-commit do adotante; sem `setsid`, o sinal ao grupo o alcança; `nohup` não protege a bancada do fim do shell, `setsid` protege.
- As faixas dependem do `prctl` do Linux; no sinal tardio pode sobrar um `tmp.*` de neto no `TMPDIR`.
- O seletor não reconhece os cabeçalhos `f() (`, `function f {` e `f () {`; nenhuma auxiliar da bancada os usa hoje.
- A família `quota_fallback` também passa pelo portão e ficou fora do mapa: é longa e não está na tabela de tempos.
