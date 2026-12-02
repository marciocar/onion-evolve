---
branch: docs/radar-e3-r29
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: 24452190f0630fc373c3ea44ad251c70031cecd17271efe7d5d94654a3f32673
reviewed_code_sha256: 9dc1cfa80654930065f2bbb0362001ea416cbaf93a202b8694676bc9ab1cdb83
findings_total: 6
findings_real: 2
findings_blocking: 0
tokens: 111426
duration_min: 2
findings_fixed: 2
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente general-purpose sonnet isolado (não-fork, sem nome), mandato REFUTAR o diff stageado"
nota: "tokens e duração são do refutador do resíduo. O juiz da rodada (opus, effort high, 238.226 tokens, 30 min) é outra passada, registrada em data/judge-verdicts.json da rodada (8 SUSTENTA, 2 EXAGERA, 0 REPROVA, 5 omissões aplicadas). O diff é o grafo, os dados e a SYNTHESIS da rodada, o selo do eixo E3 e a correção do .claudeignore no CLAUDE.md, no agente claude-code-specialist e no checklist da KB de janela de contexto. Depois da passada, a única mudança foi mecânica e pedida pela REGRA 121 (Grafo novo ou tocado não cita repositório não conferível por terceiro): os hex do pin da action passaram a anthropics/claude-code-action@<hex> no grafo e no judge-verdicts.json."
---

# Passada adversarial: `docs/radar-e3-r29`

## O que muda

A rodada 29 do radar do Claude Code (2.1.333 e 2.1.334, sem reiniciar a sessão: a 2.1.334 foi medida pelo CHANGELOG e pelo binário, não em sessão viva). Mais o selo da baseline do eixo E3 e a cura de um defeito achado pelo juiz: o `.claudeignore` que o CLAUDE.md, o `@claude-code-specialist` e o checklist da KB davam como mecanismo não tem efeito conhecido no harness.

## Achados

O refutador conferiu as contagens (14 nós, placar 8/2/0, SAC-663, SAC-664 e SAC-432 iguais no grafo, na SYNTHESIS e no selo), as linhas citadas do CHANGELOG e dos comandos, o radar e o contrato (rc 0) e o teto do CLAUDE.md (rc 0).

- **Real, curado.** O texto dizia que o Grep lê `.ignore`, mas o binário mostra `.ignore` e `.rgignore` na lista das sugestões de arquivo, não no Grep. O agente e o checklist passaram a chamar o `.ignore` de convenção do ripgrep, com o aviso de que ele não é barreira de segurança; o nó deixou de afirmar o que o Grep lê.
- **Real, curado.** A edição do checklist da KB (l.599) estava fora do stage. Entrou no PR, e o nó a declara.
- **Cosmético, curado.** A ausência do nome no binário era chamada de medição. Agora é indício, e a prova principal é a doc oficial, que não cita o arquivo.
- **Cosmético, curado.** O template de `.ignore` do agente ganhou o aviso de que `.ignore` não protege segredo.
- **Cosmético, não curado.** A linha do CLAUDE.md ficou telegráfica. A forma mais clara passa do teto de bytes da REGRA 109 (Catraca de tamanho do CLAUDE.md), e subir o teto mexe em guarda.
- **Falso-positivo.** O único casamento do grep de vazamento é a própria expressão de checagem em `judge-verdicts.json`.

## Mutantes

Não se aplica: nenhuma guarda nem código de produção mudou.

## Limites declarados

- O que só a 2.1.334 tem não foi observado em sessão viva; a lista está em NÃO-VERIFICADOS na SYNTHESIS.
- A família `cited_directive` foi rodada pela rodada depois do juiz (a fila de carga não deixou o juiz rodá-la), e esse nó não foi julgado.
- O `.claudeignore` da raiz continua no repo. Levar o que ele lista para regras `deny` de `Read` mexe em guarda e fica fora deste PR.
