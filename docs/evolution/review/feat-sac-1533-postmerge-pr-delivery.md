---
branch: feat/sac-1533-postmerge-pr-delivery
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: f4914aabb79a64ed2d968ee03dd50ce4e6f3b7819e39aceb9db7b9c24fec5a56
reviewed_code_sha256: 99a711a4370c11de480be02d723e9f8c8c4ef21499cdc92b6c4c6633c8fda598
reviewed_head: 75112e3ec5a3c2774fab2f2699ec3b0ccfec49b6
findings_total: 12
findings_real: 12
findings_blocking: 1
tokens: 287740
duration_min: 18
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "dois refutadores isolados: um leu a 1ª versão (REPROVADO, 1 bloqueante); outro leu a cabeça final inteira e o delta das últimas curas (APROVADO)"
nota: "as passadas foram no 8e5127eb, no c14ff7c4 e no 1d76793d; o rebase entre os dois últimos não mudou o motor; a base subiu para ef6c7a68 com as linhas de código idênticas, e depois da leitura só entrou a contagem de Knowledge Bases em três documentos, delta lido por um terceiro refutador isolado (APROVADO)"
---

# Passada adversarial: `feat/sac-1533-postmerge-pr-delivery`

## O que muda

O escritor pós-merge (`ops/postmerge-writer.sh`) ganha `--deliver pr`: em vez de empurrar as projeções na main, empurra uma branch
`chore/postmerge-<ponta>` e abre o PR dela, para rodar fora do Actions. O merge segue humano. A bancada que ele chama passa a rodar em faixas
(`--jobs auto`), também no modo push. O regime do repositório não muda: segue `inpr`, e ninguém chama o modo novo ainda.

## Achados

1. **(bloqueia, curado)** Um PR de fork com o mesmo nome de branch era dado como o nosso. Só vale PR do próprio repositório, contra a mesma base
   e com a cabeça igual ao commit da branch.
2. **(não bloqueia, curado)** `gh pr create` com rc 0 e sem URL virava entrega. Agora é erro, rc 9.
3. **(não bloqueia, curado)** A lista de PRs ilegível era engolida. Agora é erro, antes de qualquer push.
4. **(não bloqueia, curado)** Com a main andando, o PR saía atrasado e sem aviso. Agora recomeça da ponta nova, com teto, e lista os PRs velhos.
5. **(não bloqueia, curado)** Re-rodar abria outro PR quando o da ponta tinha sido fechado. Agora recusa, rc 7, dizendo qual.
6. **(não bloqueia, fica para fatia própria)** A REGRA 124 (Projeção gerada não viaja no PR quando o escritor pós-merge está ligado) reprovaria este
   PR no regime `postmerge`. Hoje o regime é `inpr`; ligá-lo muda guarda e espera a palavra do maestro.
7. **(não bloqueia, curado)** Três mutantes do leitor sobreviviam. A bancada tem um caso e um mutante por peça do contrato.
8. **(não bloqueia, curado)** Ponta da main ilegível podia passar por «parada» sem a bancada ver. Caso `tip-gone`.
9. **(não bloqueia, curado)** O aviso de que os PRs velhos não foram lidos não tinha caso. Caso `old-unread`.
10. **(não bloqueia, curado)** O cabeçalho prometia `antigos=` em toda saída. Agora diz quando ele sai.
11. **(não bloqueia, curado)** Uma lista de PRs que chega como objeto vazio valia como «sem PR». Agora é erro. Caso `list-object`.

## Mutantes

17 de 17 do contrato da entrega reprovam, cada um no seu caso; mais os 4 do motor, o do push forçado, o da branch trocada pela main e os dois que
tiram o `--jobs auto`.

## Limites declarados

- O diagrama de `onion-framework-identity.md` ainda traz contagens antigas («SKILLS — 11», «Knowledge Bases (121)»), fora do que o lint
  confere. Achado pelo leitor do delta; fica para o próximo PR de documentos.
- Nada rodou contra o GitHub real: o `gh` é de mentira na bancada. O ensaio de ponta a ponta espera a palavra do maestro.
- Resta a janela entre a última conferência da main e a abertura do PR: o PR pode nascer um commit atrás.
- O `--jobs auto` com várias famílias foi medido no notebook (692 s contra 3303 s), não pelo leitor.
