---
branch: fix/kg-78-gokapi-upload-type
pr: pendente
date: 2026-12-18
reviewed_diff_sha256: 6266e7200e4bd6e27cf2d804f776c6bbd27f528971a334361bea0fa117111a83
reviewed_code_sha256: 15e857ed361e39b769726df07bbf3b8a6aaf0a82625dac048db34346e4f32581
reviewed_head: 08341ddd62347bda1a254746cf1765f7584d7783
findings_total: 5
findings_real: 5
findings_blocking: 0
tokens: 98925
duration_min: 2
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente general-purpose novo, sem o contexto do autor, só leitura numa cópia em mktemp, default REPROVADO, triagem da review-triage.md): 1 rodada no PR inteiro"
nota: "KG-78. Aprovado na 1ª rodada; os 5 achados são LIMITE e entram declarados abaixo. Experimentos só em mktemp com servidor falso em 127.0.0.1, sem rede externa nem chave real."
---

# Passada adversarial: `fix/kg-78-gokapi-upload-type`

## O que muda

O `ops/gokapi-upload.sh` passa a mandar sempre o tipo da parte do arquivo (`;type=`). O tipo vem do `--type`, senão
da extensão por uma tabela própria (sem distinguir maiúscula), senão `application/octet-stream`. O `--type` só aceita
tipo/subtipo simples e sai rc 2 antes de ler a chave. O `GOKAPI_URL` aceita http só em loopback, para a bancada. A
família nova `gokapi_upload` da bancada sobe um servidor falso que, como o Gokapi, recusa a parte sem tipo.

## Achados

O refutador atacou cinco frentes, com experimento em cada uma:

- **Tipo pela extensão.** `semext`, `a.unknownext`, `.bashrc`, `dir.x/arquivo` e `fim.` saem octet-stream; `X.JPEG`
  sai image/jpeg. Um nome com aspa ou `;type=evil` não injeta tipo: a aspa vira `_` e o nome vai entre aspas.
- **`--type`.** Os valores `$'text/plain\n'`, `$'text/plain\nx'`, `'text/plain '`, `a/b,c` e `text/plain;x` saem
  rc 2. No `=~` do bash, o `$` não casa antes de uma quebra de linha.
- **Padrão octet-stream.** É o tipo genérico de mercado, e o servidor falso o aceita.
- **A chave.** Ela não aparece na stdout nem na stderr, mesmo com `bash -x` e `SHELLOPTS=xtrace`. No argv também não:
  um curl falso que grava os argumentos achou zero ocorrências. URLs como `http://localhost.evil.com`,
  `http://127.0.0.1@evil`, `http://127.0.0.1.nip.io` e `http://0x7f000001` saem rc 2.
- **A bancada.** Com a cura revertida (`patch -R`), os casos (a), (b), (c) e os três mutantes falham.

Os cinco achados reais são LIMITE (non-blocking) e estão listados abaixo.

## Mutantes

- **m1** tira o `;type=`. Morre pelo motivo certo: sai rc 4 e o servidor registra `<vazio>`, ou seja, o 400 por
  tipo vazio.
- **m2** tira o padrão octet-stream. Morre na conferência local do tipo (rc 2), não no 400 do servidor.
- **m3** tira a conferência do `--type`. Morre como declara: o `;filename=outro` chega ao curl e sai rc 0.

## Limites declarados

- A mensagem de recusa do `GOKAPI_URL` não cita a exceção de http em loopback (127.0.0.1, localhost, [::1]).
- O m2 morre na conferência local do tipo (rc 2), não na recusa do servidor. Quem garante o padrão octet-stream exato
  é o caso (b).
- O (d) sozinho não distingue a regex da falta do `--type`, porque o script antigo também sairia rc 2. Quem prova
  que o (d) depende da regex é o m3.
- A bancada de mutantes precisa que o dono possa escrever no SUT. Sem essa permissão, ela falha fechada.
- O aceite do tipo foi provado contra o servidor falso. O Gokapi real foi medido só no defeito (o 400 com tipo vazio).
