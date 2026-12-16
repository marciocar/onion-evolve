---
branch: fix/sac-1210-two-step-push
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: pendente
reviewed_head: 70caa104057a
findings_total: 3
findings_real: 3
findings_blocking: 3
tokens: 0
duration_min: 0
findings_fixed: 3
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente separado, só leitura, que não escreveu o diff (1ª passada sobre a cura inicial)"
nota: "A cura dos três bloqueios foi escrita depois da passada e ainda NÃO foi relida por um refutador: reviewed_head aponta o que ele leu, e o carimbo recusa até a 2ª passada trocar o head. tokens e duration_min não foram medidos (0). Os detalhes das formas ficam no card, porque este repo é público."
---

# Passada adversarial: `fix/sac-1210-two-step-push`

## O que muda

O merge-gate e o juiz do adotante julgam o push e o fetch pelo destino que o git realmente usa: a config do repo
(lida uma vez por repo) somada ao que a própria linha de comando muda. O que não se prova seguro recusa, dizendo a
causa e a forma que passa.

**Mudanças de comportamento (vetos novos, aceitos pelo core em 2026-12-16):**

1. **Config e push na mesma linha recusam**, qualquer que seja a chave ou o arquivo de config gravado. A recusa
   ensina a forma que passa: gravar a config numa chamada e empurrar em outra, que então é julgada pela config já gravada.
2. **Fetch do origin com refspec que só se conhece em runtime recusa** (`git fetch origin "$SHA"` e afins), porque
   não se prova que ele não reescreve a referência local da produção; o sha por extenso passa. A recusa ensina a
   forma que passa: escrever o refspec por extenso, ou `git fetch origin`.
3. **A config que não se lê não é config vazia**: falha de leitura recusa push e fetch; byte fora do UTF-8 na config
   se lê normalmente.

## Achados

1. **Head `70caa104057a`, REPROVADO** (3 achados, 3 bloqueantes, curados no código e ainda não relidos), por classe:
   falha ao ler a config deixava a guarda aberta (regressão); destino que não se resolve por inteiro passava; fetch
   que reescreve a referência local de produção a partir de outra fonte passava. Direção seguida: inverter para a
   lista do que se prova seguro.
2. **2ª passada: pendente**, sobre o head que sair do squash.

## Mutantes

72 cenários novos para os três bloqueios, cada um com mutante que morde e controle vizinho que passa, na família
`push_effective_dest` da bancada (`.claude/validation/lint-selftest.sh`). A tabela forma × (base, 1ª cura, agora,
git real) sai por `ONION_PUSH_DEST_TABLE=<refs>` e fica fora do repo.

## Limites declarados

Por classe, sem inventário (o inventário mora nos cards): o que um comando anterior já mudou na identidade do origin
ou no transporte; o que só se conhece em runtime sem nada literal que o denuncie; script em arquivo; escrita de ref
por outra via (SAC-1336); branch de integração que não é a produção (SAC-1335). Medido só no git 2.43.
