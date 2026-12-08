---
branch: feat/onion-attach-default-bypass
pr: 1862
date: 2026-12-07
reviewed_diff_sha256: 908dee7f4949dca5d68ac088cc5c4d7def8f0ebe04b09603df85bf644a15e402
reviewed_code_sha256: 6af9010991ed6e710536340626c298d994a4da10f6a5dd39ffb440cdee6a7741
reviewed_head: 7467bb4b7
findings_total: 13
findings_real: 13
findings_blocking: 1
tokens: 250004
duration_min: 12
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente opus isolado, não-fork, três passadas (cura inicial, 0c0a0b690 e ed6f4ba9a), e uma 4ª por subagente sonnet isolado sobre a cura do trace (7467bb4b7), prompt neutro sem a conclusão do autor"
nota: "tokens e duração somam a 2ª e a 3ª passadas; a 1ª não foi medida (o uso dela se perdeu na compactação do contexto); o refutador leu ed6f4ba9a, e o reviewed_head é a cópia rebaseada sobre caea1e3d7, de patch +/− idêntico (medido); a 4ª passada (cura do trace como string, exigida pelo contrato KG-SSOT) deu NO_FINDINGS, com 80470 tokens e 4,5 min somados; observação não bloqueante dela: o trace em \"a; b\" não é conferido por máquina, como nos outros nós da casa"
---

# Passada adversarial: `feat/onion-attach-default-bypass`

## O que muda

SAC-927, ordem do maestro em 2026-12-07: o `onion-attach` reabre a sessão em `bypassPermissions` por padrão.
`--mode <modo>` e `ONION_ATTACH_MODE` trocam o padrão (`--mode` vence a variável); modo fora da lista do
`session-open.sh` recusa; sessão viva com `--mode` digitado entra e avisa que o modo não se aplica; `--mode` sem
nome recusa. Guia do tmux (seção 5 e tabela) e nó `D_ONION_ATTACH_DEFAULT_BYPASS_1207` no grafo do onion-attach.

## Achados

1ª passada (sobre a mudança inicial): REJEITADO, 6 achados reais, 1 bloqueante, todos curados no 0c0a0b690:
- (bloqueante) a bancada dependia do `ONION_ATTACH_MODE` de quem roda (7 falhas com a variável exportada) → `env -u`;
- a validação da variável quebrava o `--install` e a listagem → a checagem foi para a reabertura;
- `--mode` em sessão viva era ignorado calado → aviso;
- o guia exagerava o que as guardas seguram em bypass → «camada de conformidade, não fronteira de segurança»;
- lacunas de cobertura → (m4) a (m8);
- mensagem de commit com espaços → corrigida.

2ª passada (0c0a0b690): APROVADO, 4 não-bloqueantes, curados no ed6f4ba9a: (m7b) aviso no fundo nativo, (m9)
precedência, (m10) lado negativo do aviso, (m11) `--mode` sem nome recusa; o guia e o `verified_against` do nó.

3ª passada (ed6f4ba9a, só o delta): APROVADO, 3 ressalvas menores, declaradas abaixo.

## Mutantes

(d), (d2), (e3), (m1) a (m11) e (m7b): cada caso tem mutante que reverte a cura e reprova
(`lint-selftest.sh --families onion_attach`, 100 casos, 0 falhas, também com `ONION_ATTACH_MODE=default` exportado).
Radar do grafo `--integrity --schema` rc 0.

## Limites declarados

- O guia diz que o Claude Code pode recusar o `bypassPermissions` (root, política gerenciada) e que aí a reabertura
  falha: nem a recusa nem o rc do `session-open` nesse caso foram medidos. Cura barata: «pode falhar», com a fonte.
- Na linha nova do guia, dois parênteses seguidos deixam o segundo (os outros modos) solto do exemplo.
- `--install-tmux --check --mode plan` recusa com «--mode pede o nome da sessão junto», e o nome também não serviria
  ali: «--mode só vale com o nome da sessão» seria mais exato.
- Commits com `--no-verify` (0c0a0b690 e ed6f4ba9a), feitos pelo maestro: o pre-commit do notebook acusava 65 HARD da
  REGRA 99 (Nó de .kg.yaml sem caminho de máquina, julgado pela classe), anteriores à mudança, curados no PR #1861
  (SAC-926). Este resíduo entra depois do rebase sobre a main com o #1861, pelo pre-commit normal.
