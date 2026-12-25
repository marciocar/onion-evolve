---
branch: fix/lint-lost-hard-count
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 3dba9b40fa24655b997896b24dd0106a4850478bd8f7c6d8ed0ea4a236c8ed12
reviewed_code_sha256: bbdf714486761eef6b5d35fd82b27a6ff3577b19596032d4479036f85edf5a22
reviewed_head: 537ad8ac705aae2a0c6602395c2914308d8af1f4
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 203290
duration_min: 8
findings_fixed: 1
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em duas passadas: a cura inteira (APROVADO) e o delta da mensagem do caso (f) (APROVADO)"
nota: "as passadas foram no 6b0871fe e no 537ad8ac"
---

# Passada adversarial: `fix/lint-lost-hard-count`

## O que muda

A REGRA 17 (Frontmatter: valor escalar com ': ' não-aspado) imprimia a violação e o lint saía rc 0: o corpo do laço rodava num subprocesso e o
contador do processo principal não andava. As REGRAS 68 (Confiança alta com fonte fraca) e 69 (Roster de fontes com revisita vencida), que só
avisam, tinham a mesma forma. As três passam a ler o resultado do awk numa variável, com o laço no processo principal. O texto das violações
não muda.

## Achados

1. **(não bloqueia, curado)** A mensagem do caso (f) dizia «nenhum violation() dentro de pipe», mais do que o detector vê. Agora ela nomeia as
   formas que ele vê, e o comentário nomeia as que escapam.
2. **(não bloqueia, já existia)** Arquivo ilegível é pulado pela REGRA 17, só com o erro do `head` no stderr.
3. **(não bloqueia, já existia)** Na REGRA 69, um campo vazio desloca as colunas do aviso.
4. **(não bloqueia, limite)** O detector do caso (f) não vê `a | (violation …)` com o parêntese colado.

## Mutantes

- (g) A forma antiga da REGRA 17 reposta: imprime 1, conta 0, e os casos (e) e (f) reprovam.
- O leitor conferiu que o (f) acusa as três formas antigas, e que o (e) reprova se a função mudar de forma.

## Limites declarados

- O caso (f) não vê o laço na linha seguinte ao pipe, `| if`, `$(violation …)`, `( violation … )`, o parêntese colado nem função auxiliar no pipe.
  Nenhuma dessas formas existe hoje no lint: o leitor rodou as regras em série e as 16 violações saíram do processo principal.
- A main e as cópias adotadas nesta máquina não têm violação da REGRA 17 escondida. Adotantes fora dela não foram medidos.
