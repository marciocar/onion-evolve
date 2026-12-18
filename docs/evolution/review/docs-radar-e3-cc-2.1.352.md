---
branch: docs/radar-e3-cc-2.1.352
pr: pendente
date: 2026-12-18
reviewed_diff_sha256: 59c867a9a447c13dc34eebcabe5d0b3c90caacf495d9df931c2937abdeea721d
reviewed_code_sha256: d410a1e227ee61a9994b629dbf9deeb80165487f50a296ff6e88f8fadab195c5
reviewed_head: 5df536aef
findings_total: 26
findings_real: 26
findings_blocking: 2
tokens: 451137
duration_min: 23
findings_fixed: 17
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Dois refutadores separados, subagentes general-purpose opus não-fork, só leitura e sem ter escrito a mudança, com mandato de REFUTAR: o juiz da rodada (critérios CU1 a CU7 pré-registrados, sobre o grafo antes do 1º commit) e o Elenxo do PR (sobre o HEAD 6eaba0b84)."
nota: "tokens = juiz 283611 + Elenxo 167526 (contador do harness); duração = 15 + 8 min de parede. O reviewed_head foi movido de 6eaba0b84 (o head que o Elenxo leu) para 8a120d371: o delta entre os dois é só a aplicação dos achados dele no grafo, na SYNTHESIS e na baseline (documento), mais o rebase sobre a origin/main a39c5b9ae, que não toca nenhum arquivo do PR; e depois para 6a767f816, cujo delta é só a reescrita dos hex de commit da action no judge-verdicts.json para dono/repo@sha (REGRA 121), e por fim para 7848bcc08, cujo delta é só a troca de códigos soltos (rodada N, ids de critério) por termo na prosa do grafo, pedida pelo contrato KG-SSOT, e para 5df536aef, que troca um último hex local da r31 por descrição no judge-verdicts.json (REGRA 121). Achados: 6 vereditos negativos e 12 omissões do juiz, 8 do Elenxo. Os 9 NÃO-VERIFICADOS da SYNTHESIS são as omissões do juiz que ficaram declaradas, não corrigidas."
---

# Passada adversarial: `docs/radar-e3-cc-2.1.352`

## O que muda

- Rodada 32 do radar E3, que mede o que as versões 2.1.339 a 2.1.352 do Claude Code mudam no Onion. Entram o grafo `radar-E3-2026-12-18-r32.kg.yaml` (24 nós), as 11 cópias do CHANGELOG em `data/`, os critérios e vereditos do juiz em `data/judge-verdicts.json`, a `SYNTHESIS.md` e a baseline do E3 em `docs/onion/radar-baselines.yaml`, selada na 2.1.352.
- Nenhum hook, guarda ou script muda. As ações viraram cards: KG-107 a KG-111, no kg local, porque o Linear está sem cota. A SAC-810 e a SAC-987 foram comentadas.

## Achados

**Juiz da rodada:** 14 SUSTENTA, 5 EXAGERA e 1 REPROVA, com rc 0 no `judge-verdict-check.sh`.

1. REPROVA (bloqueava): a pergunta da cura dos Stop hooks dizia que não havia card. Havia: SAC-987, com a branch empurrada. Corrigido: o nó aponta a SAC-987 e não se criou card novo.
2. EXAGERA: a SAC-432 estava cancelada, e havia um 2º consumidor do SDK, o hub. Corrigido.
3. EXAGERA: a sonda do parser não fixava o modo de execução. Corrigido: sessão interativa, com a 2.1.348 l.77 citada.
4. EXAGERA: a guarda de vazio citava uma linha errada. Corrigido: o ramo (4), com impacto 1, e a pergunta saiu do grafo.
5. EXAGERA: dois «só» não reproduziam nos itens sem toque. Corrigido.
6. EXAGERA: o estado da r31 estava errado (upstream e diff). Corrigido.
7. a 18. Doze omissões:
   - a do `pgrep -f` virou nó e card (KG-111);
   - duas foram absorvidas em narrativas;
   - nove ficaram em NÃO-VERIFICADOS;
   - à parte das omissões, o CU4 do juiz deu o 3º SUPERSEDES (a deriva do cited-directive da r30).

**Elenxo do PR:** 8 achados reais.

19. BLOQUEAVA: o KG-107 duplicava a SAC-628, a subida viva do SDK do bridge. Corrigido: o KG-107 ficou com o pin do revisor e o hub, e o grafo e a SYNTHESIS citam a SAC-628.
20. O `pgrep` como último comando de `bash -c` dá 0. Corrigido no nó e no KG-111.
21. A contagem das omissões estava errada (11 em vez de 9 mais 2). Corrigido.
22. A citação de linha da baseline era deslocada pelo próprio PR. Corrigido: a citação passou a ser pela chave.
23. O número de worktrees era vivo. Corrigido: «na medição».
24. O custo estava escrito antes do fim. Corrigido.
25. Duas ressalvas do juiz não tinham sido aplicadas (as regras com `paths:` e o alcance das curas de subagente). Corrigido.
26. A base estava defasada. Corrigido pelo rebase.

## Mutantes

Não se aplica: o PR é documento e grafo, sem código executável. Os gates rodados sobre o artefato foram `kg-contract-check.sh` rc 0, `kg-radar.sh --integrity --schema` rc 0 e `judge-verdict-check.sh` rc 0.

## Limites declarados

- O comentário com o alvo novo na SAC-628 falhou no `tm.sh comment.add` com «Entity not found: Issue», embora o `item.read` dela funcione. Erro de ferramenta, não medido além disso.
- A pergunta do reteste do subagente de fundo da r30 segue aberta, sem SUPERSEDES. O alvo novo foi para a SAC-810.
- O `channel_session` não foi re-rodado pelo Elenxo, só pela rodada (89 de 89).
