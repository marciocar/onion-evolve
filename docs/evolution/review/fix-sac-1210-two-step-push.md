---
branch: fix/sac-1210-two-step-push
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: 6c0563b87cea28fba074ffcf6d1f43d4ffce8b6e0d04d1a317358711e94355c5
reviewed_code_sha256: 76f7bc25ea88696a782db3b5f218c67deba3ff6b8996e5290b2ff3e084b60032
reviewed_head: dcfdcd67f
findings_total: 17
findings_real: 17
findings_blocking: 6
tokens: 0
duration_min: 27
findings_fixed: 9
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "subagente separado, só leitura, que não escreveu o diff (1ª passada em 70caa104057a, 2ª em 665845f7a, 3ª em 0537c8040, 4ª em 55b675f60, 5ª em 43740dee1 e dcfdcd67f)"
nota: "Totais somados das 5 passadas. A 5ª leu só a cura de bancada (fixture sem origin/HEAD), aprovou e deu 2 não bloqueantes: a pasta temporária no caminho de falha (curada) e a mesma classe em outras famílias (limite). A 4ª leu o head final e aprovou: 0 bloqueante do delta; os 4 achados dela são limites (SAC-1425 e Limites declarados). tokens não foi medido (0); duration_min é só o da 2ª passada. Os detalhes das formas ficam no card, porque este repo é público."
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
4. **O `cd` que pode falhar ou não rodar vale pelas duas pastas** (2ª passada): o push se julga na pasta nova e na atual, e
   recusa se uma delas estiver na produção. Passa quando o `cd` está ligado ao push por `&&` ou pela
   condição do `if`/`while`; `|| exit`, `|| return` e `set -e` não contam como prova (3ª passada). A recusa ensina a
   ligar por `&&`, a usar `git -C <pasta absoluta>`, ou a dizer o destino.
5. **Pasta só conhecida em runtime** (2ª passada): branch por extenso passa; o que depende da branch atual de lá recusa,
   com essa causa; a config consultada é a da casa.

## Achados

1. **Head `70caa104057a`, REPROVADO** (3 achados, 3 bloqueantes, curados no código e ainda não relidos), por classe:
   falha ao ler a config deixava a guarda aberta (regressão); destino que não se resolve por inteiro passava; fetch
   que reescreve a referência local de produção a partir de outra fonte passava. Direção seguida: inverter para a
   lista do que se prova seguro.
2. **Head `665845f7a`, REPROVADO** (2ª passada, 27 min, 7 achados, 2 bloqueantes), por classe:
   - (bloqueante) o `cd` se supunha certo, e o push se julgava só pela pasta nova. Regressão: a base barrava a forma com
     força. Curado;
   - (bloqueante) falso veto por pasta só conhecida em runtime, com causa falsa na mensagem e forma ensinada que também
     recusava. Curado;
   - (tratado como bloqueante a pedido do core) o fetch com destino por extenso fora da produção recusava. Curado;
   - valor dinâmico no lado da origem do refspec, e remoto-espelho ou config ilegível: declarados em Limites;
   - duas classes que já existem na base: card próprio (KG-40, local, a sincronizar com o Linear);
   - a frase «sem veto a menos» do grafo: corrigida e remedida.
3. **Achado do autor durante a cura** (não é de revisor): o `cd` dentro de corpo de função, de lista mandada para o fundo e
   de grupo em pipe tinha o mesmo defeito, e um deles também era regressão contra a base. Curado, com caso e mutante.
4. **Head `0537c8040`, REPROVADO** (3ª passada, 1 bloqueante, curado e ainda não relido): duas das três provas de que o `cd`
   deu certo supunham que o script se encerra quando ele falha, e isso nem sempre acontece. A cura retira as duas provas, em
   vez de listar exceções.
5. **Head `55b675f60`, APROVADO** (4ª passada, 4 achados, 0 bloqueante do delta): a classe da 3ª fechou. Os quatro achados
   ficam como limites: um que já existe na base e não é do delta (o `cd` redefinido como função na mesma linha passa) e a
   falta de casos de `until`/`while` com o `cd` na condição, ambos no card SAC-1425; uma recusa a mais e o `cd` que falha por
   permissão, declarados em Limites.

## Medições da 2ª cura

- Comandos reais: 1.930 de 14 dias, contra a base `0682e887f`, em merge-gate e protect-main: **0 vetos a menos**,
  46 a mais. Reposta no disco a worktree que já foi removida desde então, restam 18 a mais, todos de classe declarada.
- Latência medida pelo revisor da 2ª passada (mediana, base contra `665845f7a`): `git push` 200 → 232 ms, `git status`
  156 → 185 ms, comando comum 143 → 151 ms.
- Latência do código final, medida pelo autor: `git push` 185 → 241 ms, `git status` 144 → 187 ms, comando comum
  121 → 143 ms, `cd` e push 213 → 235 ms (mediana de 15, base contra agora, intercaladas, carga de 9,6 a 10,1).

## Mutantes

72 cenários novos para os três bloqueios da 1ª passada e 45 para a 2ª, na família
`push_effective_dest` da bancada (`.claude/validation/lint-selftest.sh`). A tabela forma × (base, 1ª cura, agora,
git real) sai por `ONION_PUSH_DEST_TABLE=<refs>` e fica fora do repo.

## Limites declarados

Por classe, sem inventário (o inventário mora nos cards).

Não vê: o que um comando anterior já mudou na identidade do origin ou no transporte; a config de outro repo, e o fetch,
quando a pasta só se conhece em runtime; o que só se conhece em runtime sem nada literal que o denuncie; script em arquivo; escrita de ref
por outra via (SAC-1336); branch de integração que não é a produção (SAC-1335). Medido só no git 2.43.

Recusa a mais: origem do refspec só conhecida em runtime, ainda que o destino seja literal; remoto-espelho e config
ilegível, que recusam também a forma com o destino por extenso; e o `cd` para pasta que a própria linha cria, quando nada o
liga ao push por `&&` e a pasta atual está na produção, inclusive com `|| exit` ou `set -e`, que antes passavam.

Também não vê (3ª passada): o `cd` para pasta que a própria linha apaga; e o fetch para uma ref que a mesma linha transformou
em ponteiro.

Da 4ª passada: não vê o `cd` redefinido como função na mesma linha, que já passava na base, e faltam casos de `until`/`while`
com o `cd` na condição (os dois no SAC-1425); não vê o `cd` literal para pasta que existe e falha por permissão (a guarda o
toma por certo). Recusa a mais: `cd --`, `pushd` e `-C` relativo.

Cura de bancada depois da 4ª passada (17/12): o fetch da fixture grava `refs/remotes/origin/HEAD` no git ≥ 2.48 do CI (ubuntu-26.04) e o b3k1 perdia o mutante; a fixture agora apaga o ponteiro e falha se ele ficar, sem tocar o hook. A 5ª passada aprovou; outras famílias com `remote add origin` e fetch não foram varridas, e a sentinela só dispara no git novo.
