---
branch: fix/regra5-tm-docs-887
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: cf07065ee65081a512f06adc0af1af087d59a12301cffc0f2e37872a23494209
reviewed_code_sha256: 2b590e48ac9e3ea44cfdd0990e01c1779cce62d0010e86d540105e4813c533cf
reviewed_head: e7c1a61ba
findings_total: 6
findings_real: 5
findings_blocking: 0
tokens: 93000
duration_min: 24
findings_fixed: 5
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: code-reviewer (agente novo, só o diff, sem a conclusão do autor; só leitura, rm só no próprio mktemp)
nota: "quatro passadas do mesmo refutador isolado: 6ec3f8bb0 (3 limites e 1 observação), 644e9ac93 (2 limites), e72b5e648 (nenhum achado) e e7c1a61ba (o label do nó encurtado depois da recusa do contrato KG-SSOT no pr-finalize: nenhum achado). Achados reais: 5; a observação não conta. Tokens e minutos são os relatos do próprio refutador por passada (~60k+15k+10k+8k; ~12+5+4+3 min). Os 3 revisores do pré-PR rodaram antes, na sessão do autor, sem achado bloqueante, e não estão contados"
---

# Passada adversarial: `fix/regra5-tm-docs-887`

## O que muda

A origin/main acusava a REGRA 5 (Limites de linhas, por TIPO de artefato) em dois docs do task manager:
`interface.md` com 513 linhas (núcleo SDAAL, alvo 500) e `adapters/linear.md` com 911 (adapter SDAAL, alvo 900).
Cada um cede uma seção coesa a um irmão citado por ponteiro (sdaal.md §14.5):
- a «Derivação `progress`» vai para `progress-derivation.md` (âncora mantida; links e o comentário de `progress.sh` reapontados);
- a seção «Executável» vai para `adapters/linear-executavel.md`, no molde de `clickup-executavel.md`; 12 fontes da
  declaração `linear.capabilities.tsv` reapontadas (REGRA 103).
Resultado: 469 e 888 linhas. Diff de conteúdo: nenhuma linha perdida, três reescritas de propósito.

## Achados

1. **A bancada não via a regra no irmão.** O caso (c) da família `task_progress` conferia só a interface, que
   virou ponteiro: a tabela de bordas podia sumir do `progress-derivation.md` calada. **Curado** em 644e9ac93.
2. **Grafo apontando o lugar antigo.** O nó `D_PROGRESS_E_DERIVACAO_COM_HELPER` dizia que a regra mora na interface.
   **Curado** em 644e9ac93 (label, provenance.source/locator, verified_at).
3. **Ponteiro infiel.** O ponteiro do `linear.md` resumia «rc 2 uso»; o texto movido diz uso/configuração e stderr.
   **Curado** em 644e9ac93.
4. **Observação de pouco peso, não curada:** o título que ficou no `linear.md` ainda diz «(medição ao vivo de
   2026-10-11)», e a medição agora mora no irmão; o ponteiro logo abaixo diz onde. Não conta como achado real.
5. **Âncora única.** O caso (c) novo ancorava uma linha da tabela; apagar a linha do `count` passava. **Curado** em
   e72b5e648: as cinco linhas e o arredondamento.
6. **Nó contraditório.** O `provenance.method` do mesmo nó ainda dizia «na interface». **Curado** em e72b5e648.

8. **Label acima do teto.** A edição do item 2 levou o label do nó a 303 caracteres (teto 280); o `kg-contract-check.sh`
   dizia conforme («sem piorar o SHOULD herdado»), e quem recusou foi a catraca `ops/kg-gate-ci.sh` no pr-finalize.
   **Curado** em e7c1a61ba (253). O refutador corrigiu a própria passada: tinha medido no caminho errado; a 4ª passada
   rodou os dois e deu 0 achados.

## Mutantes

- Numa cópia em mktemp da worktree (cópia limpa: 23/23 na família `task_progress`): seis mutantes, um por âncora do
  caso (c) (as cinco linhas da tabela e o negrito do arredondamento), cada um reprova o (c) com `regra-sem-tabela`.
- O refutador, à parte, fez 11 mutantes da lógica do laço (cada âncora, troca dos valores de método, arquivo
  inexistente) e todos foram acusados.

## Limites declarados

- A REGRA 5c/5d é SOFT e não barra CI nem pre-commit: a main ficou 29 dias acima do alvo. Este PR não muda a guarda;
  a medida está no card SAC-890 (o buraco de severidade sem catraca).
- O nome `linear-executavel.md` está em português, seguindo o molde existente `clickup-executavel.md`; renomear os dois
  juntos é trabalho à parte.
- Um review histórico (`docs/evolution/review/feat-task-manager-executable-adapter.md:26`) diz «registrado na medição
  do linear.md» sobre uma medição que agora mora no irmão: histórico não se reescreve.
