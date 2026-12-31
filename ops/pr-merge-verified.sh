#!/usr/bin/env bash
# Merge de PR que NÃO CONSEGUE declarar sucesso falso.
#
# ── POR QUE EXISTE (defeito medido, 2026-08-16) ─────────────────────────────────────────
# Eu escrevia, a cada PR, uma linha de merge seguida de `echo "MERGED <n>"`. No PR #618 o
# `gh pr merge` falhou (o PR estava CONFLICTING porque outro merge tocara o mesmo arquivo)
# e o `echo` imprimiu **MERGED** assim mesmo — porque estava ENCADEADO, não CONDICIONADO.
# Só não virou relato falso ao maestro porque eu reparei, de passagem, numa frase do `gh`
# ("add the --auto flag") que só aparece quando o merge não acontece. Sinal fraco lido por
# acaso é o oposto de verificação.
# Corrigir aquele script seria nota. O que reincide é o PADRÃO de escrever o cuidado à mão
# em cada sessão — então o cuidado vira ARTEFATO, e o caminho do merge passa a ser um só.
#
# ── O QUE ELE GARANTE (e a ordem importa) ───────────────────────────────────────────────
#  1. LÊ A FONTE do veredito de revisão — a linha `onion-review-verdict` — nunca o `pass`
#     do `onion-review`, que sai VERDE POR DESENHO quando o revisor falha (soft-pass).
#  2. Recusa se qualquer check falhou, ou se ainda há check pendente.
#  3. Confere o RC do `gh pr merge` (o defeito de origem). O merge vai SEMPRE amarrado ao head
#     julgado (`--match-head-commit`, 2026-10-27): push que cai entre o julgamento e o merge faz o
#     forge recusar, e a recusa sai nomeada ("o head mudou depois do julgamento (X → Y)").
#  4. PROVA INDEPENDENTE: relê o estado do PR na API; só declara sucesso se `state=MERGED`
#     e `mergedAt` não for nulo. O sucesso é afirmado pelo ESTADO, nunca pelo comando.
#
# Uso: bash ops/pr-merge-verified.sh <numero> [--repo owner/nome] [--keep-branch] [--sync]
#   REPO SEM CI (SAC-302): se o repo do PR não tem workflow nenhum (actions/workflows total_count 0,
#           LIDO), o modo declarado "repo sem CI" roda o gate LOCAL (o do Onion, ou ops/local-gate.sh do
#           repo) na árvore de onde o comando roda, que tem de ser o clone do repo do PR, no head do PR e
#           limpa; registra no PR que não havia CI. Nunca vale para o core. Leitura que falha = recusa.
#           Workflow no head com zero lido é "CI que ainda não rodou" = recusa. Neste modo o ops/local-gate.sh
#           declarado vence o gate vendorizado; o repo adotado que não o declara é recusado na hora (KG-vps-652).
#   --sync: após PROVAR o merge pelo estado, faz `git checkout main + pull --ff-only` — o sync
#           gated que substitui o `checkout main` encadeado à mão (que me deixou em main após um
#           merge recusado, 2026-08-26). Superação de sync-only-after-merge-succeeds, virada mecanismo.
#   --merge-commit: mergeia com `gh pr merge --merge` (merge commit) em vez de --rebase/--squash, com
#           os MESMOS gates (checks, veredito, dispensa, prova pelo estado). Para o PR de UPDATE de um
#           adotante: ele traz um merge real com `onion/vendor`, e rebase ou squash o linearizam — a
#           `onion/vendor` deixa de ser ancestral da main e o update seguinte acusa conflito espúrio
#           (medido 2026-10-08 num adotante: PR por rebase → conflito em lint-selftest.sh no update
#           seguinte; o PR que preservou a ancestralidade teve de ser mergeado à mão).
#   --assert-ancestor <ref>: depois do merge PROVADO, confere `merge-base --is-ancestor <ref>
#           origin/<base>`; se não for ancestral, sai rc=3 nomeando a ref (o merge aconteceu — o que
#           falhou foi a ancestralidade pedida). Use com --merge-commit: --assert-ancestor onion/vendor.
#   AUTO-REBASE (sem flag, 2026-10-08): PR CONFLICTING (que o GitHub não testa) é rebaseado sozinho
#           pelo `pr-finalize --rebase --push` na worktree local da branch, até ONION_MERGE_REBASE_MAX
#           (2) vezes; conflito de fonte para nomeado; sem worktree local, diz o comando e para. Depois
#           espera as runs do head novo nascerem e terminarem (ONION_MERGE_WAIT_SECS, 1800).
#           REPO ALHEIO (2026-10-25): worktree da branch SEM ops/pr-finalize.sh (adotante chamando com --repo)
#           ⇒ rebase próprio: só docs/backlog.md e docs/onion/kg-read-index.tsv se resolvem, pelo gerador do
#           alvo; outro conflito aborta com a branch intacta; lint do alvo antes do push --force-with-lease.
#           E avisa (sem bloquear) quando outro PR aberto toca a mesma projeção: serialize.
#           RASTRO NO PR (H5 de D_MERGE_PROCESS_ONION_2026_10, 2026-10-13): cada auto-rebase — o que
#           deu certo e o recusado por conflito de fonte — deixa um COMENTÁRIO no PR com head antigo →
#           novo, a causa (projeção gerada ou fonte) e a tentativa N/MAX. Antes eram ≥14 rebases
#           invisíveis. Comentário que falha vira AVISO nomeado (o rebase já aconteceu; calar é o defeito).
#   --no-wait-after-rebase: depois de UM auto-rebase bem-sucedido, sai rc=4 SEM esperar o CI do head
#           novo. É o modo do `ops/merge-serial.sh` (core-only): ele segura o lock só no rebase e no merge e
#           espera o CI FORA do lock. ONION_MERGE_REBASE_DONE=<n> diz quantos rebases já houve na série
#           (o limite ONION_MERGE_REBASE_MAX vale para a série inteira, não por chamada).
#   MERGE SEM O CI DO HEAD NOVO (sem flag, D_MERGE_SEM_CI_APOS_REBASE_LIMPO, 2026-10-13, "A agora, B se
#           precisar"): depois de um auto-rebase LIMPO, o merge NÃO espera o CI do head novo quando TODAS
#           as condições valem — (1) sem --wait-ci-after-rebase; (2) a worktree estava no head que o PR
#           mostrava (nada de verde de um head que não é o rebaseado: force-push no meio); (3) nenhum
#           alarme de main quebrado aberto; (4) no head ANTERIOR, os checks exigidos pelo ruleset
#           (ops/github-ruleset-main.json) verdes e nenhum outro falho não dispensado; (5) o que a main
#           trouxe entre o merge-base velho e o novo não toca arquivo do PR (projeção gerada fora da
#           conta: é ela que conflita, e o pr-finalize a regenera); (6) o head novo MERGEABLE; (7) o ruleset sem regra além dos checks (o --admin contorna o ruleset INTEIRO). Os gates
#           de sempre rodam contra o head ANTERIOR, e o merge vai por `--admin --match-head-commit
#           <head novo>`: o ruleset exige os checks no head do PR, e o bypass (admin, modo pull_request)
#           é a única porta para um head sem checks. Forge recusou ⇒ volta a esperar (rc 4 na série).
#           A decisão é impressa e vai no comentário do auto-rebase. Rede: a bancada completa no push ao
#           main + o alarme (ops/testing/main-bench-alarm.sh). JANELA DECLARADA: quebra SEMÂNTICA entre
#           dois PRs que mudam arquivos diferentes passa e só a completa do main pega.
#           CONDIÇÃO (8), FASE 0 de D_POSTMERGE_PROJECTION_WRITER_2026_10 (2026-10-14): as projeções geradas do
#           head novo (regeneradas na árvore COMBINADA pelo pr-finalize) têm de ser BYTE-IDÊNTICAS às que o
#           head anterior trazia. Mudou alguma ⇒ o CI nunca viu aquela projeção, e não há caminho rápido.
#   STRICT LOCAL (sem flag, FASE 0 de D_POSTMERGE_PROJECTION_WRITER_2026_10, 2026-10-14): o ruleset do main
#           tem strict_required_status_checks_policy: false (medido), então o forge aceita PR ATRÁS do main
#           e mergeia uma árvore combinada que o CI nunca viu (o 478/479 do backlog: dois PRs fazem o mesmo
#           477→478 no cabeçalho, o merge textual soma os itens). Aqui a base do PR tem de ser a PONTA da
#           base: lido no forge (compare <base>...<head>, behind_by), que é o merge-base do head com a base
#           ≠ ponta da base. Atrás ⇒ o MESMO auto-rebase do CONFLICTING (pr-finalize --rebase --push, que
#           regenera as projeções na árvore combinada e as commita no head), com o MESMO teto de tentativas,
#           e o head novo espera o CI salvo a condição (8). Ilegível ⇒ não mergeio (fail-closed). Com
#           --merge-commit, PR atrás é RECUSADO: o rebase linearizaria o merge que é o conteúdo.
#   ADIADO PELA CARGA (2026-11-22): o pr-finalize do auto-rebase recusado pelo lease de carga (rc 75, ou o motor
#           antigo com `PR-FINALIZE: carga: … load-lease rc=4`) sai rc 5 com "ADIADO PELA CARGA, rode de novo" —
#           nunca "conflito de FONTE", e sem rastro no PR, porque nada foi enviado.
#   --wait-ci-after-rebase: opt-out — depois do auto-rebase, espera o CI do head novo como antes.
#   PROVENANCE DA BRANCH (sem flag, SAC-80, 2026-10-09): se o PR ADICIONA em `*.kg.yaml` um `source:`
#           com `@<sha>` de commit que NÃO é ancestral da base (commit da própria branch), o rebase o
#           reescreveria e a provenance ficaria fora da main. Sem --merge-commit, RECUSA antes do
#           merge nomeando sha e arquivo; com --merge-commit, mergeia e confere depois que cada sha
#           é ancestral de origin/<base> (rc 3 se não for, como o --assert-ancestor).
#   RASCUNHO (sem flag, 2026-10-25): PR em rascunho (isDraft) é RECUSADO antes de qualquer efeito —
#           rebase, push, comentário, merge —, rc 1, nomeando o rascunho. Rascunho é o autor dizendo
#           "ainda não"; mergear por cima disso é decidir por ele. Leitura ilegível do isDraft = recusa.
#   --allow-draft: opt-in explícito, para a bancada (e para quem decidiu mergear o rascunho de propósito).
#   --foreign-repo: o MERGE ALHEIO DELEGADO à sessão do core (D_DELEGATE_FOREIGN_MERGE_VERIFIED_1113, selado pelo
#           maestro em 2026-11-13). O veto do MOAT (pretooluse-moat-gate.sh, core-only) só deixa a sessão rodar este
#           script com `--repo` de outro repositório quando a flag está na linha; as condições que o hook não mede
#           moram AQUI, e cada uma recusa antes de qualquer efeito: (1) `--repo` presente e diferente do core;
#           (2) o repo registrado em docs/evolution/federation/members.yaml lido de origin/main do core, com kind
#           que não é `source` nem `door` (porta é publicação, D_DOOR_PUBLISH_STAYS_WITH_MAESTRO_1113); (3) sem
#           --dispensa, --ci-inoperante e --allow-draft, e nunca o modo "repo sem CI": o CI do repo tem de existir e
#           estar verde no head; (4) SEM CONFLITO: PR CONFLICTING ou atrás da base é recusado, nunca rebaseado (o
#           caminho delegado não reescreve a branch alheia); (5) o RESÍDUO da REGRA 56 no PR,
#           docs/evolution/review/<branch>.md, lido no head, com verdict aprovado e reviewed_diff_sha256 carimbado.
#   --one-touch-request / --one-touch: o «PODE RODAR», autorização de um toque NÍVEL 1 (2026-11-18, desenho aprovado
#           pelo maestro: «Opção 1 para começar, mas isso pode virar até 2fa no futuro»). O ato que só o maestro roda
#           (o PR de GUARDA da sessão do core, inclusive o que toca a própria catraca, que antes exigia --maestro no
#           terminal dele) passa a sair da sessão quando o maestro digita a frase no prompt DAQUELA sessão:
#             1. a sessão roda com --one-touch-request: TODOS os gates de sempre rodam (CI verde no head, ponta da base,
#                rascunho, provenance, catraca do repo próprio); no lugar do merge, grava o PEDIDO canônico
#                (.claude/utils/approval/act-request.schema.json) e imprime UMA linha «… responda: pode rodar»;
#             2. o hook UserPromptSubmit grava a aprovação quando o prompt é a frase sozinha (10 min, uso único);
#             3. a sessão roda com --one-touch: os mesmos gates; a autorização viva tem de casar repo, ref, PR e o sha
#                RECALCULADO na hora (o hash bate), estar no TTL, sem uso no livro do executor e com o prompt humano no
#                transcript (origin.kind=human, promptSource typed|queued). Ela substitui só a exigência do --maestro
#                no PR de guarda (o _guard_pr_gate); não dispensa check, não declara CI inoperante, não abre repo alheio.
#           PALAVRA COM NÚMERO (2026-11-25, pedido do maestro): «pode rodar 1763», «merge #1763», «pode rodar 1763 e
#           1765», a mensagem inteira, dispensam o passo 1: o hook lê o PR no forge (repo do cwd) e grava uma aprovação por
#           número com o head daquele instante; a sessão roda direto o passo 3 (`<n> --one-touch`), e o executor acha a
#           aprovação daquele PR (o consume recebe --pr). Gates, head amarrado, transcript humano e uso único: os mesmos.
#           Com autorização viva NÃO há auto-rebase: precisar de rebase, ou o sha ter mudado, GASTA a autorização e
#           recusa em uma linha. Repo de OUTRO DONO (cliente) segue recusado SEMPRE pela catraca, autorizado ou não.
#           Sem as flags, nada muda. Deploy, firewall, segredo e publicação externa ficam fora da v1.
#           TETO HONESTO: é camada de CONFORMIDADE, não fronteira de segurança. No mesmo usuário Unix o agente pode
#           forjar o arquivo de aprovação; o que se impede é a sessão se autoautorizar por engano ou por mensagem de
#           outra sessão. A fronteira é o nível 2 (aprovação fora da banda, numa identidade que o agente não controla:
#           DM assinada pela ponte da onion-messaging, ou review no forge por conta humana; RFC 9470, CIBA, NIST
#           800-63-4 AAL2/AAL3), declarado no esquema e recusado na v1, como o nível 3 (passkey/2FA).
#   PR DE GUARDA SEM A PALAVRA (sem flag, D_SESSION_AUTONOMY_GUARD_MERGE_1129, 2026-11-29, decisão do maestro: «Livres,
#           com refutador isolado»): na sessão do core, o PR de guarda INCLUSIVE o que toca a própria catraca (members.yaml,
#           este script, o moat-targets.tsv, o hook do MOAT e o juiz, o settings) é mergeado pela sessão quando o resíduo
#           da REGRA 56 declara `elenxo: true`, `elenxo_isolado: true`, verdict aceito e o diff carimbado, e o CI está
#           verde. Na catraca, a mais: o script que julga é o de origin/main byte a byte, e o verdict é APPROVED, FIXED ou
#           REJECTED_AND_FIXED. Todo merge de guarda por este caminho deixa ANTES o registro no PR (comentário com a marca
#           `onion-autonomous-guard-merge` + rótulo `maestro-review`) para o maestro revisar depois. A palavra («pode
#           rodar») segue aceita e não deixa registro (ele já viu). --dispensa, --ci-inoperante e --maestro seguem dele.
#   LISTA PRIVADA DE SESSÕES DONAS (sem flag, D_PRIVATE_OWNER_SESSIONS_1119, 2026-11-19): a catraca do repo próprio lê
#           também ${ONION_PRIVATE_OWNERS_FILE:-~/.config/onion/private-owner-sessions.tsv}, FORA do repo, com
#           `member_id<TAB>dono/repo<TAB>owner_session` por linha, para o membro de consultoria que no members.yaml tem
#           id neutro e `remote: n/a` (o endereço leva o nome do cliente e não vai ao core público). Só vale quando o alvo
#           não casa remote público; o arquivo em modo 600 (mais aberto recusa); o membro neutro existe em
#           origin/main com `kind: adopter`; o dono do slug é o do core; a recusa DA CATRACA nomeia o member_id, nunca o slug (fora dela, o slug que veio no --repo pode aparecer); no CI
#           não é lida. As regras completas estão no bloco da catraca (_pmv_private_row).
#   MESMA DONA REGISTRADA (sem flag, D_SERVICE_REPOS_OWNER_VPS_OPS_1120, 2026-11-20): a regra (3) da catraca aceita também o
#           alvo cujo membro declara a MESMA owner_session que o membro do repo da sessão (a onion-vps-ops e os repos de
#           serviço da VPS). Só sessão que não é a do core, alvo pela lista pública e que não é a fonte, e o repo da sessão
#           registrado pelo remote público, do dono do core, nem porta nem fonte, nem repo de serviço (kind method ou
#           onion_version: n/a: a sessão aberta num clone de serviço não mergeia os irmãos). Cliente, porta e lista privada: como antes.
#   «PODE RODAR» NO DELEGADO (mesmo selo, acréscimo do maestro): na sessão do core, --foreign-repo combina com
#           --one-touch-request/--one-touch; com a palavra do maestro, e SÓ no alvo que não vendoriza (onion_version: n/a, o
#           repo de serviço), o modo «repo sem CI» vale no delegado (gate local no clone do alvo, no head, limpo) e o PR sem
#           resíduo passa (resíduo presente segue julgado). Alvo que vendoriza, ou sem a palavra: nada muda.
set -uo pipefail

PR="${1:?uso: $0 <numero-do-PR> [--repo owner/nome] [--keep-branch] [--allow-draft] [--dispensa <check> --motivo <texto>]}"; shift || true
REPO_ARG=()
DEL=(--delete-branch)
DO_SYNC=0   # --sync: o script faz `checkout main + pull`, mas SÓ dentro do ramo do merge PROVADO

# ── ESCAPE NOMEADO: dispensar UM check, com registro (2026-09-17) ────────────────────────
# O maestro autorizou mergear sem a revisão semântica quando o gate DETERMINÍSTICO está
# verde — "com o escape registrando qual check foi dispensado". O desenho abaixo existe para
# que isso NÃO vire override geral, que é como toda válvula dessas morre:
#   · só dispensa check que se DECLARA informativo (a lista abaixo, não qualquer nome);
#   · o check dispensado tem de estar de fato FALHANDO — dispensa preventiva é recusada;
#   · qualquer OUTRO check falho continua matando o merge;
#   · `--motivo` é obrigatório, e o registro vai para o PR (comentário) ANTES do merge —
#     se o registro falhar, o merge não acontece. Registro é precondição, não cortesia:
#     dispensa que só existe no terminal de quem mergeou é dispensa que ninguém audita.
# A lista é curta DE PROPÓSITO. Ampliá-la é ato deliberado, com o porquê escrito aqui.
#   onion-review-verdict → o critério de entrada MUDOU em 2026-09-20 e a justificativa antiga
#   caiu junto. Ele dizia de si "não bloqueia o merge — informa", e a dispensa se apoiava nessa
#   auto-declaração. Agora ele BLOQUEIA em dois casos distintos, e o escape cobre os dois por
#   razões diferentes:
#     (1) NÃO revisou (revisor morreu/sem saldo) — mergear sem revisão semântica é decisão
#         humana e deve ser consciente; o escape é a forma consciente dela.
#     (2) revisou e APONTOU violação — o revisor é LLM e erra. A saída para o falso-positivo
#         tem de ser dispensa NOMEADA E REGISTRADA, nunca gate mudo nem merge por fora.
#   Ou seja: a lista continua com um membro só, mas agora por um critério declarado aqui em vez
#   de herdado de uma frase que o próprio check deixou de dizer.
_DISPENSAVEIS=(onion-review-verdict)
DISPENSA=(); REASON=""; CI_INOPERANTE=0; CI_INOPERANTE_PROVADO=""; NO_CI_PROVADO=""
MERGE_COMMIT=0; ASSERT_ANCESTOR=""; NO_WAIT_AFTER_REBASE=0; WAIT_CI_AFTER_REBASE=0; ALLOW_DRAFT=0
DELEGATED_FOREIGN=0   # --foreign-repo: o merge alheio delegado (D_DELEGATE_FOREIGN_MERGE_VERIFIED_1113)
MAESTRO=0             # --maestro: o merge alheio do maestro, fora do caminho delegado
BATON=0               # --baton: o --maestro veio da sessão pela batuta digitada (SAC-671); a catraca segue fora dela
OT_REQUEST=0; OT_USE=0; OT_LIVE=0   # --one-touch-request / --one-touch: o «pode rodar», nível 1 (2026-11-18)
OT_WORD_PR=0   # a autorização viva é a PALAVRA COM NÚMERO (verify rc 4, 2026-11-25): não vale para PR que muda a catraca
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) REPO_ARG=(--repo "$2"); shift 2 ;;
    --dispensa) DISPENSA+=("${2:?--dispensa exige o NOME do check}"); shift 2 ;;
    --ci-inoperante) CI_INOPERANTE=1; shift ;;
    --motivo) REASON="${2:?--motivo exige texto}"; shift 2 ;;
    # BASE DE STACK: apagar a branch da base FECHA o PR filho (não re-aponta) — está
    # registrado como mecânica de stack desde 2026-07. Ao mergear uma base com PR
    # empilhado em cima, use --keep-branch; o GitHub re-aponta o filho, e a branch se
    # apaga à mão depois. Sem esta opção o mecanismo teria destruído um PR ao "acertar".
    --keep-branch) DEL=(); shift ;;
    --sync) DO_SYNC=1; shift ;;
    --merge-commit) MERGE_COMMIT=1; shift ;;
    --no-wait-after-rebase) NO_WAIT_AFTER_REBASE=1; shift ;;
    --wait-ci-after-rebase) WAIT_CI_AFTER_REBASE=1; shift ;;
    --allow-draft) ALLOW_DRAFT=1; shift ;;
    --foreign-repo) DELEGATED_FOREIGN=1; shift ;;
    # a forma com valor não é a flag: antes caía no `*) shift` e o hook a lia como o marcador (refutador do #1647, B1)
    --foreign-repo=*) printf '✗ %s\n' "'$1' não é forma aceita: o merge alheio delegado é a palavra nua --foreign-repo. Nada foi feito."; exit 1 ;;
    # o escape do MAESTRO para o merge alheio sem o caminho delegado (pelo terminal dele, ou pelo `!` com esta flag); a
    # sessão não o usa: `--maestro` é palavra da assinatura do ato no ops/moat-targets.tsv, e o veto barra
    --maestro) MAESTRO=1; shift ;;
    # a forma da BATUTA (SAC-671): o veto do MOAT só deixa a sessão passar o --maestro junto desta flag, e ela tira do
    # alcance o PR que muda a catraca ou a própria batuta (refutador isolado de 2026-12-02: sem isto a janela com prazo
    # mergeava o afrouxamento do veto e virava escape permanente)
    --baton) BATON=1; shift ;;
    --one-touch-request) OT_REQUEST=1; shift ;;
    --one-touch) OT_USE=1; shift ;;
    --assert-ancestor) ASSERT_ANCESTOR="${2:?--assert-ancestor exige a ref (ex.: onion/vendor)}"; shift 2 ;;
    *) shift ;;
  esac
done

say() { printf '  %s\n' "$*"; }
die() { printf '✗ %s\n' "$*"; exit 1; }

_em() { # $1=agulha, resto=palheiro → 0 se presente
  local a="$1"; shift
  local x; for x in "$@"; do [ "$x" = "$a" ] && return 0; done; return 1
}
_dispensado() { [ "${#DISPENSA[@]}" -eq 0 ] && return 1; _em "$1" "${DISPENSA[@]}"; }

# ══ O SCRIPT RECUSA O MERGE ALHEIO DA SESSÃO DO CORE SEM O CAMINHO DELEGADO (refutador do #1647, 2026-11-13) ═══════
# O veto do hook lê a linha de comando, e a linha mente: `--motivo --foreign-repo` (a flag vira valor), `<<< --foreign-repo`
# (stdin, não argv), `GH_REPO=x` e `cd /outro/repo` (o alvo sem --repo). Então o script decide por conta própria:
#   · o ALVO é o que o gh usaria: --repo, senão GH_REPO, senão o origin do diretório atual;
#   · a SESSÃO DO CORE é um processo do Claude Code entre os ancestrais deste, com o cwd num checkout deste repositório
#     (mesmo git common dir). Medido em /proc, não no ambiente: CLAUDECODE e CLAUDE_PID se apagam com `env -u`;
#   · sessão do core + alvo que não é o core + sem --foreign-repo nem --maestro = recusa, antes de qualquer efeito.
# A sessão de OUTRO repo da família (o adotante que mergeia o próprio repo por este script, com --repo) não é a do core,
# e segue como sempre. TETO: um processo desligado da árvore (setsid/nohup com o pai morto) perde o ancestral; o hook
# barra essas formas na linha.
# (B1 da revisão de 2026-11-18) minúsculas ANTES do sed: `HTTPS://github.com/x/y` virava dono "https:"
_slug_norm() { tr '[:upper:]' '[:lower:]' <<< "$1" | sed -E 's#^(git@[^:]+:|ssh://git@[^/]+/|https?://([^@/]+@)?[^/]+/|github\.com/)##; s#\.git$##; s#/+$##'; }
_claude_ancestor_cwd() { # o cwd do processo do Claude Code mais próximo entre os ancestrais; vazio se não há
  local pid="$PPID" exe n=0
  while [ -n "${pid}" ] && [ "${pid}" -gt 1 ] && [ "${n}" -lt 64 ]; do
    exe="$(readlink "/proc/${pid}/exe" 2>/dev/null)"
    case "${exe}" in */claude/versions/*|*/bin/claude) readlink "/proc/${pid}/cwd" 2>/dev/null; return 0 ;; esac
    pid="$(awk '/^PPid:/{print $2}' "/proc/${pid}/status" 2>/dev/null)"; n=$((n+1))
  done
}
_PMV_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# o caminho ABSOLUTO do próprio script, fixado ANTES do `cd` de _pmv_cd_script_repo (revisão isolada de 2026-11-21, B1):
# chamado por caminho relativo de fora de um checkout, o BASH_SOURCE[0] relativo deixava de resolver depois do cd, e o
# _rm_script vazio fazia o _fallback_guard_gate passar o PR de guarda sem o resíduo. Daqui em diante, só _PMV_SELF.
_PMV_SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
_PMV_COMMON="$(git -C "${_PMV_DIR}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"
# ── RODADO DE FORA DE UM CHECKOUT (2026-11-21) ─────────────────────────────────────────────────────────────────────
# De ~ (ou de qualquer pasta que não é árvore git), o gh sem --repo não resolve o repo e o script morria na âncora com
# «não consegui LER o estado do PR», e o git (ls-remote, fetch, worktree) lia o nada. O repo vem então da pasta do
# PRÓPRIO script (o checkout de onde ele é), não do cwd: o script entra nela antes de resolver qualquer alvo. Com
# --repo, entra só se o origin do checkout do script é esse mesmo repo (o gh já resolve pelo --repo; o git precisa do
# clone certo, e outro clone seria o errado). cwd DENTRO de uma árvore git não muda nada: lá o cwd é o dado de sempre
# (o modo "repo sem CI", o adotante, a catraca). A sessão do core segue medida pelo cwd do processo do Claude Code.
# Efeito declarado: de fora de um checkout, o modo "repo sem CI" (que antes recusava "não roda dentro de um clone") passa
# a julgar a árvore do checkout do script, que é o repo do alvo (sem --repo, ou com --repo igual ao origin dele); para o
# core ele segue recusado. Daqui em diante o caminho do script é _PMV_SELF, nunca o BASH_SOURCE[0] relativo.
_pmv_cd_script_repo() {
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 && return 0
  [ -n "${_PMV_COMMON}" ] || return 0
  if [ "${#REPO_ARG[@]}" -ge 2 ]; then
    [ "$(_slug_norm "${REPO_ARG[1]}")" = "$(_slug_norm "$(git -C "${_PMV_DIR}" remote get-url origin 2>/dev/null)")" ] || return 0
  fi
  cd "${_PMV_DIR}" 2>/dev/null || return 0
  say "ℹ️  a pasta de onde rodei não é checkout git: uso o repo do próprio script (${_PMV_DIR})"
}
_pmv_cd_script_repo || true
_SESSION_CWD="$(_claude_ancestor_cwd)"
_CORE_SESSION=0
# a BANCADA (lint-selftest.sh) roda este script sob a sessão de quem a dispara, com --repo de sandbox: ela exporta
# ONION_PR_MERGE_VERIFIED_TEST=1. Na linha de comando da sessão o hook do MOAT veta a variável (como os modos de teste
# dos outros wrappers), então ela não é um escape para a sessão. TETO: um script não versionado que a exporte por dentro
# segue julgado pelo corpo, e o corpo a cita. (A2 da revisão de 2026-11-18) a variável só vale adiante, depois da
# constante: na sessão do CORE (cujo hook a veta na linha) ou numa cópia de bancada (constante trocada); numa sessão de
# outro repo com o script versionado ela é IGNORADA, porque o moat-judge que a veta é só do core.
[ -n "${_SESSION_CWD}" ] && [ -n "${_PMV_COMMON}" ] \
  && [ "$(git -C "${_SESSION_CWD}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" = "${_PMV_COMMON}" ] && _CORE_SESSION=1
# O SLUG DO CORE é uma CONSTANTE (4ª passada do refutador do #1647): nem a config do git (GIT_DIR, insteadOf, include,
# .git/config editado: F1 da 3ª) nem o members.yaml do checkout (a sessão o edita, e o commit também é dela) dizem quem é
# o core. O members.yaml só se CONFERE contra a constante: o `remote:` do membro `kind: source` que diverge dela recusa,
# na sessão do core e no caminho delegado.
_PMV_CORE_CONST=marciocar/onion-evolve
if [ "${ONION_PR_MERGE_VERIFIED_TEST:-0}" = 1 ]; then
  # sessão do core = a do checkout deste script OU a de um checkout cujo origin é o core (a bancada roda cópias do script
  # em sandbox, sob a sessão do core). TETO: uma sessão que reaponta o próprio origin para o core passa; o veto de forja
  # (`git remote set-url`) é do hook do core.
  if [ "${_CORE_SESSION}" = 1 ] || [ "${_PMV_CORE_CONST}" != "marciocar/onion-evolve" ] \
     || { [ -n "${_SESSION_CWD}" ] && [ "$(_slug_norm "$(git -C "${_SESSION_CWD}" remote get-url origin 2>/dev/null)")" = "marciocar/onion-evolve" ]; }; then
    _SESSION_CWD=""; _CORE_SESSION=0
  elif [ -n "${_SESSION_CWD}" ]; then printf '  %s\n' "ℹ️  ONION_PR_MERGE_VERIFIED_TEST ignorada: é modo de bancada, e esta sessão não é a do core (D_SESSIONS_MERGE_OWN_PRS_INCL_GUARD_1118)"; fi
fi
# (refutador isolado de 2026-11-29, B2) a sessão cujo checkout tem o origin do core É a sessão do core, de onde quer
# que o script venha. Rodado de OUTRO checkout (um `git clone` em /tmp), o _CORE_SESSION saía 0 e o gate de guarda,
# o resíduo e o registro auditável eram pulados. No core, o merge roda o script do checkout da própria sessão.
if [ -n "${_SESSION_CWD}" ] && [ "${_CORE_SESSION}" != 1 ] \
   && [ "$(_slug_norm "$(git -C "${_SESSION_CWD}" remote get-url origin 2>/dev/null)")" = "$(_slug_norm "${_PMV_CORE_CONST}")" ]; then
  die "esta sessão é a do core (o origin de ${_SESSION_CWD} é ${_PMV_CORE_CONST}), e o script veio de outro checkout (${_PMV_DIR}): na sessão do core, o merge roda o ops/pr-merge-verified.sh do checkout dela. Nada foi feito."
fi
_PMV_MEMBERS_SRC="$(awk '
  /^[[:space:]]*-[[:space:]]+id:/ { if (src && rem != "") { print rem; exit } src = 0; rem = "" }
  /^[[:space:]]+kind:[[:space:]]*source([[:space:]#]|$)/ { src = 1 }
  /^[[:space:]]+remote:/ { v = $0; sub(/^[[:space:]]+remote:[[:space:]]*/, "", v); sub(/[[:space:]]+#.*$/, "", v); gsub(/["'"'"' ]/, "", v); rem = v }
  END { if (src && rem != "") print rem }' "${_PMV_DIR}/docs/evolution/federation/members.yaml" 2>/dev/null | head -1)"
_PMV_CORE_SLUG="$(_slug_norm "${_PMV_CORE_CONST}")"
_PMV_MEMBERS_SRC="$(_slug_norm "${_PMV_MEMBERS_SRC}")"
# Sem --repo, o gh NÃO resolve pelo origin: um remote com `remote.<nome>.gh-resolved` (o `gh repo set-default`) vence
# (re-refutação do #1647, N1: `git remote add sge …; gh repo set-default …/sge; bash pmv.sh 12` mergeava no sge). Então o
# alvo sem --repo é o conjunto de TODOS os remotes do repo do cwd, mais o GH_REPO e os gh-resolved com nome de repo; se
# algum diverge do core, o alvo é esse, e a sessão do core recusa. Remote ilegível conta como divergente.
_pmv_remote_slugs() {
  local u v
  while read -r _ u _; do [ -n "${u}" ] && _slug_norm "${u}"; done < <(git remote -v 2>/dev/null)
  while read -r _ v; do case "${v}" in ""|base|other) ;; *) _slug_norm "${v}" ;; esac; done \
    < <(git config --get-regexp '^remote\..*\.gh-resolved$' 2>/dev/null)
  [ -z "${GH_REPO:-}" ] || _slug_norm "${GH_REPO}"
}
if { [ "${_CORE_SESSION}" = 1 ] || [ "${DELEGATED_FOREIGN}" -eq 1 ]; } && [ -n "${_PMV_MEMBERS_SRC}" ] \
   && [ "${_PMV_MEMBERS_SRC}" != "${_PMV_CORE_SLUG}" ]; then
  die "o members.yaml deste checkout diz que o core (kind: source) é '${_PMV_MEMBERS_SRC}', e a constante do script diz '${_PMV_CORE_SLUG}': o registro foi mexido ou o script está errado. Nada foi feito."
fi
if [ "${#REPO_ARG[@]}" -ge 2 ]; then _PMV_TARGET="$(_slug_norm "${REPO_ARG[1]}")"
else
  _PMV_TARGET=""
  while read -r _s; do
    [ -n "${_s}" ] || continue
    if [ "${_s}" != "${_PMV_CORE_SLUG}" ]; then _PMV_TARGET="${_s}"; break; fi
    _PMV_TARGET="${_s}"
  done < <(_pmv_remote_slugs | awk '!seen[$0]++')
fi
# (5ª passada, decisão do maestro de 2026-11-13) PATH fixo SEMPRE que a sessão do core chama, não só no delegado: um gh
# ou git falso no PATH da sessão mentiria o CI, o estado e o merge de qualquer PR
# (9ª passada) e o git sem objetos de `git replace`: o replace desviava o show do resíduo, o rev-parse e o merge-base
_pmv_fix_path() { PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; GIT_NO_REPLACE_OBJECTS=1; export PATH GIT_NO_REPLACE_OBJECTS; hash -r; }
[ "${_CORE_SESSION}" = 1 ] && _pmv_fix_path
# --dispensa e --ci-inoperante são do MAESTRO (5ª passada): pela sessão do core, só com --maestro, que o hook veta à sessão
if [ "${_CORE_SESSION}" = 1 ] && [ "${MAESTRO}" -eq 0 ] && { [ "${#DISPENSA[@]}" -gt 0 ] || [ "${CI_INOPERANTE}" -eq 1 ]; }; then
  die "--dispensa e --ci-inoperante são só do maestro (--maestro, pelo terminal dele ou pelo \`!\`): a sessão do core não dispensa check nem declara CI inoperante. Nada foi feito."
fi
if [ "${_CORE_SESSION}" = 1 ] && [ -n "${_PMV_TARGET}" ] && [ "${_PMV_TARGET}" != "${_PMV_CORE_SLUG}" ] \
   && [ "${DELEGATED_FOREIGN}" -eq 0 ] && [ "${MAESTRO}" -eq 0 ]; then
  die "merge em '${_PMV_TARGET}' (não é o core) pela sessão do core: só pelo caminho delegado, '--repo <dono/repo> --foreign-repo' como palavra nua (D_DELEGATE_FOREIGN_MERGE_VERIFIED_1113). O maestro roda com --maestro. Nada foi feito."
fi
# e o gh nunca resolve o alvo pela config na sessão do core: sem --repo, o alvo é o core, dito explicitamente (F1). O GH_REPO
# vale para todo `gh` deste script sem mudar a lógica de "repo alheio", que segue lendo o --repo
if [ "${_CORE_SESSION}" = 1 ] && [ "${#REPO_ARG[@]}" -lt 2 ] && [ -n "${_PMV_CORE_SLUG}" ]; then
  GH_REPO="${_PMV_CORE_SLUG}"; export GH_REPO
fi
# B4: no caminho delegado o AMBIENTE não pode forjar as condições. PATH fixo (um gh falso no PATH mentiria CI e PR) e
# recusa de variável que muda o que o git e o gh leem (GIT_CONFIG_* troca o origin; GH_REPO troca o alvo; GH_* além do
# token muda host e config). GIT_EDITOR e os demais GIT_* de interface não mudam o que se lê, e passam.
_delegated_env_guard() {
  local v bad=""
  for v in $(compgen -e); do
    case "${v}" in
      GIT_CONFIG*|GIT_DIR|GIT_WORK_TREE|GIT_COMMON_DIR|GIT_EXEC_PATH|GIT_SSH|GIT_SSH_COMMAND|GIT_OBJECT_DIRECTORY|GIT_ALTERNATE_OBJECT_DIRECTORIES|GIT_INDEX_FILE|GIT_NAMESPACE|GIT_PROXY_COMMAND|GIT_CEILING_DIRECTORIES|GIT_SSL_*|XDG_CONFIG_HOME|XDG_CONFIG_DIRS|SSL_CERT_*|CURL_CA_BUNDLE|REQUESTS_CA_BUNDLE|NODE_EXTRA_CA_CERTS) bad="${bad} ${v}" ;;
      *_PROXY|*_proxy) bad="${bad} ${v}" ;;
      GH_TOKEN) ;;
      GH_*) bad="${bad} ${v}" ;;
    esac
  done
  [ -z "${bad}" ] || die "o merge alheio delegado (--foreign-repo) recusa estas variáveis de ambiente, que mudam o que o git e o gh leem:${bad}. Rode sem elas. Nada foi feito."
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; export PATH; hash -r
  GIT_NO_REPLACE_OBJECTS=1; export GIT_NO_REPLACE_OBJECTS   # (9ª passada) o replace não desvia o que o git lê
  # N2 da re-refutação: o HOME decide o ~/.gitconfig (insteadOf troca o origin) e o config.yml do gh (http_unix_socket
  # desvia todo o HTTP). HOME fixo pelo passwd do usuário, e o diretório de config do gh dentro dele
  local h; h="$(getent passwd "$(id -un)" | cut -d: -f6)"
  [ -n "${h}" ] && [ -d "${h}" ] || die "não li o HOME de $(id -un) no passwd: sem ele o git e o gh leriam config de outro lugar. Nada foi feito."
  HOME="${h}"; GH_CONFIG_DIR="${h}/.config/gh"; export HOME GH_CONFIG_DIR
}
[ "${DELEGATED_FOREIGN}" -eq 1 ] && _delegated_env_guard
# ══ CATRACA DO REPO PRÓPRIO (D_SESSIONS_MERGE_OWN_PRS_INCL_GUARD_1118, 2026-11-18) ════════════════════════════════
# O dono selou que cada sessão do ecossistema merja o PRÓPRIO PR (inclusive o de guarda) e, no mesmo dia: «ainda assim
# precisamos ter uma catraca com regra, para evitar casos de merge na master da granaai». A regra, antes de qualquer
# efeito, para QUALQUER sessão do Claude Code entre os ancestrais (não só a do core) e sem --maestro:
#   (1) o alvo é de quem é dono do core (o dono da constante _PMV_CORE_CONST): repo de cliente ou de empresa (outro dono
#       no host) é SEMPRE recusado, mesmo listado, com resíduo isolado e CI verde. Só o dono mergeia lá;
#   (2) LISTA FECHADA, a do members.yaml de origin/main do core (o registro que já existe; nenhuma lista nova): entra o
#       membro `kind: source` (o core) e o que declara `owner_session:` (a sessão dona, D_BACKBONE_OWNER_1112), nunca o
#       `kind: door` (porta é publicação, D_DOOR_PUBLISH_STAYS_WITH_MAESTRO_1113). O que não está nela é recusado;
#   (3) o alvo é o repo da própria sessão (o do cwd dela; a do core é dona do core), salvo a COORDENAÇÃO: a sessão do core
#       com --foreign-repo (D_DELEGATE_FOREIGN_MERGE_VERIFIED_1113), que segue com as condições dela e agora também (1)+(2).
# TETO: o registro é lido de origin/main sem buscar (o que a última busca trouxe); o dono do alvo é o do slug, não o do
# host. O maestro, pelo terminal dele (sem ancestral) ou pelo `!` com --maestro, fica fora da catraca.
# ── LISTA PRIVADA DE SESSÕES DONAS (D_PRIVATE_OWNER_SESSIONS_1119, decisão do maestro por formulário, 2026-11-19) ──
# O repo de consultoria leva o nome do cliente no endereço, e o endereço não pode ir ao core público: no members.yaml ele
# fica com id NEUTRO e `remote: n/a`, e por isso a lista fechada (que casa pelo `remote:`) não o enxergava. A exceção
# aprovada: a catraca lê TAMBÉM uma lista FORA do repo, ${ONION_PRIVATE_OWNERS_FILE:-~/.config/onion/private-owner-sessions.tsv},
# com `member_id<TAB>dono/repo<TAB>owner_session` por linha (`#` comenta). As regras, todas antes de qualquer efeito:
#   · só é consultada quando o alvo NÃO casa nenhum `remote:` do members.yaml (o público vence; a lista não amplia membro
#     que já tem endereço);
#   · o arquivo tem modo sem bit para grupo e outros (600 ou 400); mais aberto, recusa;
#   · o member_id existe no members.yaml de origin/main com `kind: adopter` (nunca door) e `remote: n/a` (o membro neutro);
#     se ele declara owner_session lá, a da linha tem de ser a mesma; linha de membro inexistente não vale;
#   · as condições de antes seguem: o dono do slug é o dono do core (a regra (1) recusa cliente SEMPRE, listado ou não),
#     o repo é o da própria sessão, e adiante CI verde, rascunho, provenance e o resto do caminho verificado;
#   · a recusa DESTA catraca nunca imprime o slug privado, só o member_id (o terminal pode ir parar num log público).
#     TETO: fora dela (o modo "repo sem CI", a sessão do core sem --foreign-repo) o slug que quem chama digitou no --repo
#     ainda pode aparecer; e a owner_session sai no aceite, então ela também não leva nome de cliente;
#   · no CI (CI=true ou GITHUB_ACTIONS=true) a lista não é lida: lá ela não existe, e o comportamento é o de antes.
# TETO HONESTO: o arquivo mora no mesmo usuário Unix que o agente; é camada de conformidade, como o resto da catraca. O que
# ele impede é a sessão mergear repo fora da lista por engano, não um agente que forja o arquivo de propósito.
_PMV_PRIVATE_OWNERS="${ONION_PRIVATE_OWNERS_FILE:-${HOME:-/nonexistent}/.config/onion/private-owner-sessions.tsv}"
_pmv_private_lines() { # $1=slug normalizado → "member_id<TAB>owner_session" de cada linha que casa; nada no CI ou sem arquivo
  { [ "${CI:-}" = true ] || [ "${GITHUB_ACTIONS:-}" = true ]; } && return 0
  [ -f "${_PMV_PRIVATE_OWNERS}" ] && [ -r "${_PMV_PRIVATE_OWNERS}" ] || return 0
  local _id _sl _os _rest
  while IFS=$'\t' read -r _id _sl _os _rest || [ -n "${_id}" ]; do
    _id="$(tr -d '[:space:]' <<< "${_id}")"; _os="$(tr -d '[:space:]' <<< "${_os}")"; _sl="$(tr -d '[:space:]' <<< "${_sl}")"
    case "${_id}" in ''|'#'*) continue ;; esac
    [ -n "${_sl}" ] && [ "$(_slug_norm "${_sl}")" = "$1" ] && printf '%s\t%s\n' "${_id}" "${_os}"
  done < "${_PMV_PRIVATE_OWNERS}"
}
_pmv_private_row() { # $1=linhas que casaram  $2=members.yaml de origin/main → _PMV_PRIV_ROW="adopter<TAB>owner_session", ou morre
  local _lines="$1" _m="$2" _n _id _os _mode _mrow _mk _mo _mr _lbl
  _n="$(awk 'NF' <<< "${_lines}" | wc -l)"
  _id="$(head -1 <<< "${_lines}" | cut -f1)"; _os="$(head -1 <<< "${_lines}" | cut -f2)"
  _lbl="o membro privado '${_id}'"
  _mode="$(stat -L -c '%a' -- "${_PMV_PRIVATE_OWNERS}" 2>/dev/null)"
  [[ "${_mode}" =~ ^[0-7]{3,4}$ ]] && [ $(( 8#${_mode} & 8#077 )) -eq 0 ] \
    || die "${_lbl}: a lista privada de sessões donas tem modo ${_mode:-ilegível}, mais aberto que 600 (chmod 600 nela). Não a uso. Nada foi feito."
  [ "${_n}" -eq 1 ] || die "${_lbl}: o alvo casa ${_n} linhas da lista privada de sessões donas: ambíguo, não escolho uma. Nada foi feito."
  _mrow="$(awk -v want="${_id}" '
    function norm(v) { sub(/[[:space:]]+#.*$/, "", v); sub(/[[:space:]]*\(.*$/, "", v); gsub(/["'"'"' ]/, "", v); return tolower(v) }
    function flush() { if (id != "" && id == want && out == "") out = (kind == "" ? "?" : kind) "\t" (own == "" ? "-" : own) "\t" (rem == "" ? "-" : rem); id = ""; kind = ""; own = ""; rem = "" }
    /^[[:space:]]*-[[:space:]]+id:/ { flush(); i = $0; sub(/^[[:space:]]*-[[:space:]]+id:[[:space:]]*/, "", i); sub(/[[:space:]#].*$/, "", i); gsub(/["'"'"']/, "", i); id = i }
    /^[[:space:]]+kind:/ { k = $0; sub(/^[[:space:]]+kind:[[:space:]]*/, "", k); sub(/[[:space:]#].*$/, "", k); kind = k }
    /^[[:space:]]+owner_session:/ { o = $0; sub(/^[[:space:]]+owner_session:[[:space:]]*/, "", o); sub(/[[:space:]#].*$/, "", o); gsub(/["'"'"']/, "", o); own = o }
    /^[[:space:]]+remote:/ { v = $0; sub(/^[[:space:]]+remote:[[:space:]]*/, "", v); rem = norm(v) }
    END { flush(); print out }' <<< "${_m}")"
  [ -n "${_mrow}" ] || die "${_lbl} não existe no members.yaml de origin/main do core: linha privada de membro inexistente não vale. Registre o membro neutro por PR. Nada foi feito."
  _mk="$(cut -f1 <<< "${_mrow}")"; _mo="$(cut -f2 <<< "${_mrow}")"; _mr="$(cut -f3 <<< "${_mrow}")"
  [ "${_mk}" = adopter ] || die "${_lbl} tem kind: ${_mk} no members.yaml: a lista privada só vale para membro kind: adopter (porta é publicação, D_DOOR_PUBLISH_STAYS_WITH_MAESTRO_1113). Nada foi feito."
  [ "${_mr}" = "n/a" ] \
    || die "${_lbl} não é o membro neutro (remote: n/a) no members.yaml: a lista privada não amplia membro com remote público nem sem remote. Nada foi feito."
  [ -n "${_os}" ] || die "${_lbl}: a linha da lista privada não diz a owner_session. Nada foi feito."
  [ "${_mo}" = "-" ] || [ "${_mo}" = "${_os}" ] \
    || die "${_lbl}: a owner_session da lista privada ('${_os}') difere da do members.yaml ('${_mo}'). Nada foi feito."
  _PMV_PRIV_ROW="adopter"$'\t'"${_os}"
}
_pmv_member_row() { # $1=slug normalizado $2=members.yaml → "kind<TAB>owner_session" (owner "-" se ausente) do 1º membro cujo
  # remote: casa, ou nada. UM leitor para o alvo e para o repo da sessão (D_SERVICE_REPOS_OWNER_VPS_OPS_1120)
  awk -v want="$1" '
    function norm(v) { sub(/[[:space:]]+#.*$/, "", v); sub(/[[:space:]]*\(.*$/, "", v); gsub(/["'"'"' ]/, "", v); sub(/^(https?:\/\/)?(www\.)?github\.com\//, "", v); sub(/\.git$/, "", v); sub(/\/+$/, "", v); return tolower(v) }
    function flush() { if (rem != "" && rem == want && out == "") out = (kind == "" ? "?" : kind) "\t" (own == "" ? "-" : own); rem = ""; kind = ""; own = "" }
    /^[[:space:]]*-[[:space:]]+id:/ { flush() }
    /^[[:space:]]+kind:/ { k = $0; sub(/^[[:space:]]+kind:[[:space:]]*/, "", k); sub(/[[:space:]#].*$/, "", k); kind = k }
    /^[[:space:]]+owner_session:/ { o = $0; sub(/^[[:space:]]+owner_session:[[:space:]]*/, "", o); sub(/[[:space:]#].*$/, "", o); gsub(/["'"'"']/, "", o); own = o }
    /^[[:space:]]+remote:/ { v = $0; sub(/^[[:space:]]+remote:[[:space:]]*/, "", v); rem = norm(v) }
    END { flush(); print out }' <<< "$2"
}
_pmv_member_nonvendor() { # $1=slug $2=members.yaml → rc 0 se o 1º membro cujo remote casa declara onion_version: n/a
  # (o repo de serviço, que não vendoriza o Onion e não tem a REGRA 56); mesmo casamento de remote do _pmv_member_row
  [ "$(awk -v want="$1" '
    function norm(v) { sub(/[[:space:]]+#.*$/, "", v); sub(/[[:space:]]*\(.*$/, "", v); gsub(/["'"'"' ]/, "", v); sub(/^(https?:\/\/)?(www\.)?github\.com\//, "", v); sub(/\.git$/, "", v); sub(/\/+$/, "", v); return tolower(v) }
    function flush() { if (rem != "" && rem == want && out == "") out = (ver == "" ? "-" : ver); rem = ""; ver = "" }
    /^[[:space:]]*-[[:space:]]+id:/ { flush() }
    /^[[:space:]]+onion_version:/ { x = $0; sub(/^[[:space:]]+onion_version:[[:space:]]*/, "", x); sub(/[[:space:]#].*$/, "", x); gsub(/["'"'"']/, "", x); ver = x }
    /^[[:space:]]+remote:/ { v = $0; sub(/^[[:space:]]+remote:[[:space:]]*/, "", v); rem = norm(v) }
    END { flush(); print out }' <<< "$2")" = "n/a" ]
}
# (2026-11-29, insumo do hub dentro da decisão «cada sessão faz o próprio merge») o repo de ORGANIZAÇÃO (outro dono no
# host) entra quando o membro declara `merge_optin: <branch de integração>@<dono>/<repo>` no members.yaml (o registro é
# PR de guarda, que pede o refutador; a branch não pode ser main/master/production/prod). Aí o merge vale SÓ nessa base,
# com CI verde do próprio repo (nem o modo «repo sem CI», nem --ci-inoperante, nem --dispensa: CI fora do ar com o
# resíduo local como evidência é dispensa, e dispensa é do maestro) e com o registro de cada merge no PR.
_ORG_OPTIN=""
# a ponta da main do core, medida no REMOTO (definida aqui porque o opt-in e a catraca a usam)
_pmv_main_tip() {
  local _l _v; local -a _u=()
  for _v in $(compgen -e); do case "${_v}" in GIT_*) _u+=(-u "${_v}") ;; esac; done
  _l="$(cd / && env "${_u[@]}" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
        git -c protocol.allow=never -c protocol.https.allow=always ls-remote "https://github.com/${_PMV_CORE_CONST}" refs/heads/main 2>/dev/null | head -1)"
  [[ "${_l}" =~ ^([0-9a-f]{40})[[:space:]]+refs/heads/main$ ]] && printf '%s' "${BASH_REMATCH[1]}"
}
_pmv_member_optin() { # $1=slug $2=members.yaml → o merge_optin do 1º membro cujo remote casa, ou nada
  awk -v want="$1" '
    function norm(v) { sub(/[[:space:]]+#.*$/, "", v); sub(/[[:space:]]*\(.*$/, "", v); gsub(/["'"'"' ]/, "", v); sub(/^(https?:\/\/)?(www\.)?github\.com\//, "", v); sub(/\.git$/, "", v); sub(/\/+$/, "", v); return tolower(v) }
    # (3ª passada do refutador, R1) o opt-in AMARRA o repo no próprio valor (`<branch>@<dono>/<repo>`): trocar o remote:
    # do membro, ou fundir blocos apagando um `- id:`, não leva o opt-in para outro repo
    function flush() { if (rem != "" && rem == want && out == "") { at = index(opt, "@"); if (at > 1 && tolower(substr(opt, at + 1)) == want) out = substr(opt, 1, at - 1) }; rem = ""; opt = "" }
    /^[[:space:]]*-[[:space:]]+id:/ { flush() }
    /^[[:space:]]+merge_optin:/ { o = $0; sub(/^[[:space:]]+merge_optin:[[:space:]]*/, "", o); sub(/[[:space:]#].*$/, "", o); gsub(/["'"'"']/, "", o); opt = o }
    /^[[:space:]]+remote:/ { v = $0; sub(/^[[:space:]]+remote:[[:space:]]*/, "", v); rem = norm(v) }
    END { flush(); print out }' <<< "$2"
}
_own_repo_gate() {
  [ -n "${_SESSION_CWD}" ] || return 0
  # (A1 da revisão de 2026-11-18) --maestro só pula a catraca na sessão do CORE, cujo hook veta a flag na linha (o maestro
  # a usa pelo `!`). Em sessão de OUTRO repo nenhum hook a barra (o moat-judge vendorizado não a cita): lá ela não vale,
  # e o maestro de verdade roda no terminal dele, sem ancestral Claude.
  [ "${_CORE_SESSION}" = 1 ] && [ "${MAESTRO}" -eq 1 ] && return 0
  local _t _own _m _row _corown="${_PMV_CORE_SLUG%%/*}"
  _t="${_PMV_TARGET}"; [ "${#REPO_ARG[@]}" -ge 2 ] && _t="$(_slug_norm "${REPO_ARG[1]}")"
  [ "${_CORE_SESSION}" = 1 ] && [ "${#REPO_ARG[@]}" -lt 2 ] && _t="${_PMV_CORE_SLUG}"
  [ -n "${_t}" ] || die "não sei em que repo este merge cairia (sem --repo e sem remote legível): a sessão só mergeia no repo próprio, listado. Nada foi feito."
  # (D_PRIVATE_OWNER_SESSIONS_1119) o alvo listado na lista privada aparece nas mensagens só pelo member_id, nunca pelo slug
  local _priv _lbl="'${_t}'" _lown=" (${_t%%/*})"
  _priv="$(_pmv_private_lines "${_t}" 2>/dev/null)"
  [ -n "${_priv}" ] && { _lbl="o membro privado '$(head -1 <<< "${_priv}" | cut -f1)'"; _lown=""; }
  _m="$(git -C "${_PMV_DIR}" show origin/main:docs/evolution/federation/members.yaml 2>/dev/null)" \
    || die "não li docs/evolution/federation/members.yaml de origin/main do core: sem a lista fechada não sei se ${_lbl} é repo que a sessão pode mergear. Nada foi feito."
  if [ -z "${_corown}" ] || [ "${_t%%/*}" != "${_corown}" ]; then
    # (2ª passada do refutador, N1) o registro do opt-in vem da ponta da main lida no REMOTO, nunca da ref local, que a
    # sessão reescreve (`git fetch origin X:refs/remotes/origin/main`); sem a ponta, não há opt-in (fecha)
    local _opt="" _tipm _mt _dflt _optwhy="que este repo não declara"
    if [ -z "${_priv}" ] && _tipm="$(_pmv_main_tip)" && [ -n "${_tipm}" ] \
       && _mt="$(git --no-replace-objects -C "${_PMV_DIR}" show "${_tipm}:docs/evolution/federation/members.yaml" 2>/dev/null)"; then
      _opt="$(_pmv_member_optin "${_t}" "${_mt}")"
    elif [ -z "${_priv}" ]; then _optwhy="que não li (a ponta da main não se leu no remoto: sem rede, ou o commit não está neste clone)"; fi
    # (N2) a branch do opt-in nunca é a padrão do repo (a de produção, com o nome que tiver), nem main/master/production/prod
    if [ -n "${_opt}" ]; then
      _dflt="$(gh api "repos/${_t}" --jq '.default_branch' 2>/dev/null)" || _dflt=""
      [ -n "${_dflt}" ] || die "${_lbl}: não li a branch padrão do repo, e sem ela não sei se o opt-in (${_opt}) é a produção. Nada foi feito."
      [ "$(tr '[:upper:]' '[:lower:]' <<< "${_opt}")" != "$(tr '[:upper:]' '[:lower:]' <<< "${_dflt}")" ] \
        || die "${_lbl}: o opt-in aponta a branch padrão do repo (${_dflt}), que é a produção: o merge pela sessão vale só na integração. Nada foi feito."
    fi
    case "$(tr '[:upper:]' '[:lower:]' <<< "${_opt}")" in
      ""|main|master|production|prod) die "${_lbl} é de outro dono${_lown}, não da família Onion de ${_corown}: repo de cliente ou de empresa só o dono mergeia, nunca a sessão, nem com resíduo isolado e CI verde (D_SESSIONS_MERGE_OWN_PRS_INCL_GUARD_1118), salvo o opt-in de organização (merge_optin: <branch>@<dono>/<repo> no members.yaml), ${_optwhy}. Nada foi feito." ;;
    esac
    _ORG_OPTIN="${_opt}"
    say "ℹ️  repo de organização com opt-in: o merge pela sessão vale só na base ${_ORG_OPTIN}, com CI verde e registro no PR"
  fi
  _row="$(_pmv_member_row "${_t}" "${_m}")"
  # (D_PRIVATE_OWNER_SESSIONS_1119) só quando o alvo não casa nenhum remote público: a lista privada, com as condições dela
  local _via_priv=0
  if [ -z "${_row}" ] && [ -n "${_priv}" ]; then _PMV_PRIV_ROW=""; _pmv_private_row "${_priv}" "${_m}"; _row="${_PMV_PRIV_ROW}"; _via_priv=1; fi
  local _k="${_row%%$'\t'*}" _o="${_row#*$'\t'}"
  case "${_k}" in
    "") die "${_lbl} não está na lista fechada (members.yaml de origin/main do core, nem a lista privada de sessões donas): a sessão só mergeia repo registrado como o core ou com sessão dona declarada (owner_session). Registre por PR, ou o dono roda com --maestro. Nada foi feito." ;;
    door) die "${_lbl} é PORTA (kind: door): merge nela publica, e a publicação segue com o dono (D_DOOR_PUBLISH_STAYS_WITH_MAESTRO_1113). Nada foi feito." ;;
    source) : ;;
    *) [ "${_o}" != "-" ] || die "${_lbl} está no registro (kind: ${_k}) mas sem owner_session: fora da lista fechada, a sessão não mergeia lá. Declarar a sessão dona é PR no members.yaml; até lá, o dono roda com --maestro. Nada foi feito." ;;
  esac
  if [ "${_CORE_SESSION}" = 1 ]; then _own="${_PMV_CORE_SLUG}"
  else _own="$(_slug_norm "$(git -C "${_SESSION_CWD}" remote get-url origin 2>/dev/null)")"; fi
  # (A3 da revisão de 2026-11-18) sem --repo, o gh resolve por GH_REPO ou pelo gh-resolved, não pelo 1º remote: mais de um
  # slug não-core distinto entre remotes, gh-resolved e GH_REPO é alvo ambíguo, e recusa
  if [ "${#REPO_ARG[@]}" -lt 2 ] && [ "${_CORE_SESSION}" != 1 ]; then
    local _nc; _nc="$(_pmv_remote_slugs | awk -v c="${_PMV_CORE_SLUG}" 'NF && $0 != c && !seen[$0]++' | wc -l)"
    [ "${_nc}" -le 1 ] || die "sem --repo, os remotes, o gh-resolved e o GH_REPO apontam ${_nc} repos distintos: o gh poderia mirar outro que não ${_lbl}. Diga o alvo com --repo. Nada foi feito."
  fi
  # (D_SERVICE_REPOS_OWNER_VPS_OPS_1120, 2026-11-20) MESMA DONA REGISTRADA: a sessão mergeia também o repo cujo membro
  # declara a MESMA owner_session que o membro do repo dela (a onion-vps-ops e os repos de serviço da VPS). Só para sessão
  # que NÃO é a do core (a do core segue pelo --foreign-repo), alvo pela lista PÚBLICA (a privada não amplia por aqui),
  # alvo que não é a fonte, e o repo da sessão registrado pelo remote público, do dono do core, nem porta nem fonte.
  local _srow="" _via_owner=0
  if [ "${_t}" != "${_own}" ] && [ "${_CORE_SESSION}" != 1 ] && [ "${_via_priv}" = 0 ] && [ "${_k}" != source ] \
     && [ "${_o}" != "-" ] && [ -n "${_own}" ] && [ "${_own%%/*}" = "${_corown}" ]; then
    _srow="$(_pmv_member_row "${_own}" "${_m}")"
    # o repo da sessão é a CASA da dona, nunca um repo de serviço (kind method ou onion_version: n/a): a sessão aberta num clone de serviço não
    # mergeia os irmãos nem a casa (achado 3 da passada adversarial)
    _pmv_member_nonvendor "${_own}" "${_m}" && _srow=""
    case "${_srow%%$'\t'*}" in ""|door|source|method) ;; *) [ "${_srow#*$'\t'}" = "${_o}" ] && _via_owner=1 ;; esac
  fi
  if [ "${_t}" != "${_own}" ] && [ "${_via_owner}" != 1 ]; then
    [ "${_CORE_SESSION}" = 1 ] && [ "${DELEGATED_FOREIGN}" -eq 1 ] \
      || die "${_lbl} não é o repo desta sessão ($([ -n "${_own}" ] && [ -n "$(_pmv_private_lines "${_own}" 2>/dev/null)" ] && printf 'outro membro privado' || printf "'%s'" "${_own:-ilegível}")) nem tem a mesma sessão dona registrada: cada sessão mergeia só o próprio repo e os da mesma owner_session no members.yaml; em outro, só a coordenação do core pelo --foreign-repo. Nada foi feito."
  fi
  say "✓ catraca do repo próprio: ${_lbl} é da família e está na lista fechada$([ "${_via_priv}" = 1 ] && printf ' (pela lista privada de sessões donas)')$([ "${_via_owner}" = 1 ] && printf ' (pela mesma sessão dona do repo desta sessão)') (${_k}$([ "${_o}" != "-" ] && printf ', sessão dona %s' "${_o}"))"
  # (A3) e o gh mira o que a catraca julgou: sem --repo, GH_REPO explícito
  if [ "${#REPO_ARG[@]}" -lt 2 ] && [ "${_CORE_SESSION}" != 1 ]; then GH_REPO="${_t}"; export GH_REPO; fi
}
_own_repo_gate
# ══ «PODE RODAR» (nível 1, 2026-11-18): as formas que a autorização de um toque não aceita, antes de qualquer efeito ══
_OT_ENGINE="${_PMV_DIR}/.claude/utils/approval/one_touch.py"
_OT_SID="${CLAUDE_CODE_SESSION_ID:-}"
if [ "${OT_REQUEST}" -eq 1 ] || [ "${OT_USE}" -eq 1 ]; then
  [ "${OT_REQUEST}" -eq 1 ] && [ "${OT_USE}" -eq 1 ] && die "--one-touch-request pede e --one-touch usa: uma de cada vez. Nada foi feito."
  # (D_SERVICE_REPOS_OWNER_VPS_OPS_1120, acréscimo do maestro em 2026-11-20) o --foreign-repo entra: o maestro diz «pode
  # rodar» na sessão do CORE para o merge de um repo da lista fechada (a catraca acima já exigiu owner_session registrada)
  { [ "${MAESTRO}" -eq 0 ] && [ "${#DISPENSA[@]}" -eq 0 ] && [ "${CI_INOPERANTE}" -eq 0 ] && [ "${ALLOW_DRAFT}" -eq 0 ]; } \
    || die "o «pode rodar» vale só para o merge verificado puro (ou o delegado, --foreign-repo): sem --maestro, --dispensa, --ci-inoperante e --allow-draft. Nada foi feito."
  [ "${DELEGATED_FOREIGN}" -eq 0 ] || [ "${_CORE_SESSION}" = 1 ] \
    || die "o «pode rodar» com --foreign-repo é da sessão do core. Nada foi feito."
  [ -n "${_SESSION_CWD}" ] || die "o «pode rodar» é da sessão do Claude Code; fora dela (o seu terminal), rode com --maestro. Nada foi feito."
  [ -n "${_OT_SID}" ] || die "sem CLAUDE_CODE_SESSION_ID não sei qual sessão pediu: a palavra só vale na sessão que pediu. Nada foi feito."
  command -v python3 >/dev/null 2>&1 && [ -f "${_OT_ENGINE}" ] \
    || die "sem python3 ou sem .claude/utils/approval/one_touch.py não confiro a autorização (falha fechada). Nada foi feito."
fi
_ot_engine() { python3 -I "${_OT_ENGINE}" "$@"; }



if [ "${#DISPENSA[@]}" -gt 0 ]; then
  [ -n "$REASON" ] || die "--dispensa exige --motivo: dispensa sem razão escrita é override, e override não se audita"
  for _d in "${DISPENSA[@]}"; do
    _em "$_d" "${_DISPENSAVEIS[@]}" \
      || die "check '${_d}' NÃO é dispensável — a lista é [${_DISPENSAVEIS[*]}], e só entra nela check que se declara informativo. Ampliar é ato deliberado: edite _DISPENSAVEIS com o porquê."
  done
fi

# 1+2 — checks e a FONTE do veredito
# ⚠️ `gh pr checks` sai NÃO-ZERO quando algum check FALHOU (e 8 quando há pendente) — não só
# quando não consegue ler. A v1 traduzia qualquer rc≠0 como "não consegui ler os checks", e
# no PR #623 isso ESCONDEU a verdade (o lint tinha reprovado): mensagem errada é diagnóstico
# errado, e mandou o autor procurar problema de acesso onde havia regressão. Agora a saída é
# capturada SEM matar o script, e quem decide é o conteúdo — não o código de saída do gh.
# ⚠️ ANCORAGEM NO HEAD (defeito medido no PR #634, 2026-08-19): entre um push novo e o GitHub
# REGISTRAR os checks dele há uma janela em que `gh pr checks` ainda mostra os checks do commit
# ANTERIOR — e o merge saiu 1 SEGUNDO depois de os runs novos nascerem, lendo verde velho. A cura:
# amarrar a leitura ao SHA do head e exigir que os check-runs DESSE SHA existam e estejam completos.
# (Sem check-run algum para o head = a janela da corrida → recusar e mandar esperar, nunca assumir.)
# ── ÂNCORA DE ESTADO (topo, antes de qualquer gate) ───────────────────────────────────
# Ler o estado DEPOIS de um `gh` que falhou só prova algo se soubermos que o PR não estava
# mergeado ANTES. Reprovada pelo Elenxo em 2026-09-07 na 1a versao: a leitura engolia o erro
# do `gh` e devolvia string vazia, nenhum `case` a barrava, e o ramo "mergeou mas a limpeza
# falhou" declarava sucesso para um merge de OUTRA PESSOA, feito dias antes. Cura: LER VAZIO
# E ERRO SAO A MESMA COISA AQUI — nao consigo saber, entao nao prossigo (fail-closed).
# Fica no TOPO porque a mensagem certa ("ja estava mergeado") tem de ser alcancavel; atras dos
# gates de check, um PR ja mergeado morria dizendo "check-run concluiu em falha", diagnostico errado.
pr_state() { gh pr view "$PR" "${REPO_ARG[@]}" --json state,mergedAt --jq '"\(.state)|\(.mergedAt)"' 2>/dev/null; }
state_before="$(pr_state)"
[ -z "$state_before" ] && die "não consegui LER o estado do PR #${PR} antes do merge (gh falhou/sem auth?) — não prossigo: sem a âncora, qualquer falha adiante viraria falso positivo"
case "$state_before" in
  MERGED\|*) die "PR #${PR} JÁ ESTAVA MERGED antes desta execução (mergedAt=${state_before#*|}) — não declaro merge que não foi meu" ;;
  # (2026-11-25, palavra com número) PR fechado sem merge recusa AQUI, antes do auto-rebase e do comentário: antes, só
  # o forge recusava, depois de o script já ter empurrado a branch e comentado no PR
  CLOSED\|*) die "PR #${PR} está FECHADO (sem merge): não há o que mergear. Nada foi feito." ;;
esac
# ── RASCUNHO É RECUSADO ANTES DE QUALQUER EFEITO (2026-10-25, observação do par na bancada do #1355) ──
# O auto-rebase reescreve a branch, empurra e comenta ANTES do merge: num rascunho, isso é mexer no
# trabalho que o autor declarou não pronto. Por isso o gate mora aqui, junto da âncora de estado, antes
# da guarda de provenance, do aviso de serialização, do rebase, do comentário e do merge. A leitura é
# fail-closed como a âncora: ilegível não é "não é rascunho".
if [ "${ALLOW_DRAFT}" -ne 1 ]; then
  _is_draft="$(gh pr view "$PR" "${REPO_ARG[@]}" --json isDraft --jq '.isDraft' 2>/dev/null)"
  case "${_is_draft}" in
    false) : ;;
    true) die "PR #${PR} é RASCUNHO (isDraft) — não rebaseio, não empurro, não comento, não mergeio. Tire do rascunho (gh pr ready ${PR}) ou, de propósito, rode com --allow-draft." ;;
    *) die "não consegui LER se o PR #${PR} é rascunho (isDraft='${_is_draft}') — não prossigo: rascunho ilegível não é rascunho ausente" ;;
  esac
fi

# ── O RAIO-X ANTES DOS GATES (SAC-625, 2026-11-30): ops/pr-ready.sh mede TUDO o que este script vai cobrar e diz,
# de uma vez, cada pendência com a cura. É INFORMATIVO: os gates abaixo continuam decidindo, um por um. Só no repo
# do core, fora da bancada (que tem o próprio gh de mentira) e fora do merge alheio delegado.
if [ -z "${ONION_PR_MERGE_VERIFIED_TEST:-}" ] && [ "${#REPO_ARG[@]}" -lt 2 ] && [ -x "$(dirname "${_PMV_SELF}")/pr-ready.sh" ]; then
  say "raio-x do PR #${PR} (ops/pr-ready.sh, informativo — quem decide são os gates abaixo):"
  # o verificado escolhe o verificado: o ONION_PR_READY_PMV herdado não decide o que o raio-x extrai (achado A1);
  # teto de 120 s — um `gh` pendurado não segura o merge
  env -u ONION_PR_READY_PMV -u ONION_PR_READY_LEASE timeout 120 bash "$(dirname "${_PMV_SELF}")/pr-ready.sh" "${PR}" --quiet 2>&1 | sed 's/^/    /' || true
fi
# ── A CABEÇA DA FILA (SAC-649, 2026-12-02; «três rebases é falta de método», o #1811): merge de PR que NÃO é a cabeça
# marcada, com a cabeça em fechamento, AVISA e segue (a cabeça vai precisar de rebase); o auto-rebase de um PR fora da
# cabeça leva o motivo ao pr-finalize (que o registra), e o merge provado da cabeça a limpa. A leitura é UMA só, a do
# ops/pr-queue.sh head. Só no repo do core, fora da bancada (gh de mentira) e fora do merge alheio, como o raio-x.
_PQ="$(dirname "${_PMV_SELF}")/pr-queue.sh"; _PQ_ON=0
[ -z "${ONION_PR_MERGE_VERIFIED_TEST:-}" ] && [ "${#REPO_ARG[@]}" -lt 2 ] && [ -f "${_PQ}" ] && _PQ_ON=1
[ "${_PQ_ON}" = 1 ] && { timeout 120 bash "${_PQ}" head pre-merge "${PR}" 2>&1 | sed 's/^/  /' || true; }
HEAD_SHA="$(gh pr view "$PR" "${REPO_ARG[@]}" --json headRefOid --jq '.headRefOid' 2>/dev/null)"
[ -z "$HEAD_SHA" ] && die "não consegui ler o headRefOid do PR #${PR}"
OWNER_REPO="$(gh pr view "$PR" "${REPO_ARG[@]}" --json headRepository,headRepositoryOwner \
  --jq '.headRepositoryOwner.login + "/" + .headRepository.name' 2>/dev/null)"
HEAD_REF="$(gh pr view "$PR" "${REPO_ARG[@]}" --json headRefName --jq '.headRefName' 2>/dev/null)"
# ══ PROVENANCE QUE CITA A PRÓPRIA BRANCH × REBASE (SAC-80, 2026-10-09) ══════════════════════════
# Defeito medido num adotante (sinal 2026-10-08-rebase-merge-breaks-kg-provenance): o contrato do
# .kg.yaml pede `provenance.source: "<caminho>@<sha>"`, e este script mergeia por REBASE por padrão.
# O rebase reescreve os SHAs da branch; o grafo que citava um commit da própria branch entrou na main
# apontando para commit FORA da main — 6 provenance quebradas, com radar, lint e CI verdes.
# A guarda olha só o que o PR ADICIONA em `*.kg.yaml`, e só o VALOR de uma chave `source:` (em bloco,
# ou dentro de um mapa em fluxo `{…source: …}`): `@<hex>` em label/narrative/locator é prosa, não
# proveniência, e não dispara. O sha é classificado pelo GIT, nunca pela forma:
#   · não resolve como commit neste repo (outro repo da família, hex que não é sha, sha curto
#     ambíguo) → fora do escopo, contado e dito;
#   · resolve e É ancestral da base → nada a fazer (o rebase não o toca);
#   · resolve e NÃO é ancestral da base → é commit da branch: o rebase o tira da main.
# Sem --merge-commit, RECUSA antes de qualquer efeito (comentário, rebase, merge). Com --merge-commit,
# segue, e depois do merge PROVADO confere a ancestralidade de cada um (o mecanismo do --assert-ancestor).
# PR que não toca .kg.yaml não faz leitura nenhuma de git — o comportamento antigo fica intacto.
# Ler é fail-closed SÓ quando há .kg.yaml no PR: sem os commits locais não sei classificar, e não
# classificar seria deixar passar exatamente o caso que esta guarda existe para pegar.
KG_BRANCH_SHAS=""   # "sha<TAB>arquivo", um por linha
_PR_FILES=""        # os arquivos do PR, um por linha (lidos uma vez, no _kg_guard_pre)
_kg_base=""
# ── A CORRIDA LOGO APÓS O PUSH (2026-11-21) ────────────────────────────────────────────────────────────────────────
# Rodado logo depois do push (ou da abertura do PR), a API dos arquivos do PR ainda não responde e o script recusava na
# 1ª leitura. Agora tenta de novo com espera crescente, TETO DECLARADO: as esperas entre as leituras são estas (5
# leituras, 50 s), e nenhuma soma passa de 60 s, mesmo com ONION_MERGE_FILES_WAITS (a bancada usa zeros). Esgotou,
# recusa como antes (fail-closed) e diz quanto esperou. Só a leitura falha (rc≠0) se repete: o que ela decide não muda.
_PMV_FILES_WAITS="${ONION_MERGE_FILES_WAITS:-5 10 15 20}"
_kg_guard_pre() {
  local _slug="${OWNER_REPO:-}"; [ "${#REPO_ARG[@]}" -ge 2 ] && _slug="${REPO_ARG[1]}"
  local _files _w _slept=0 _tries=1
  local -a _waits=(); read -r -a _waits <<< "${_PMV_FILES_WAITS}"
  # o nome NOVO e o ANTIGO (rename): só o .filename deixava o PR que renomeia ops/moat-targets.tsv fora da guarda (6ª
  # passada); o arquivo `removed` vem pelo .filename
  until _files="$(gh api "repos/${_slug}/pulls/${PR}/files?per_page=100" --paginate --jq '.[] | .filename, (.previous_filename // empty)' 2>/dev/null)"; do
    _w="${_waits[$((_tries-1))]:-}"
    case "${_w}" in ''|*[!0-9]*) _w="" ;; esac
    { [ -n "${_w}" ] && [ $((_slept + _w)) -le 60 ]; } \
      || die "não consegui LER os arquivos do PR #${PR} — tentei ${_tries} vez(es) e esperei ${_slept}s (teto de 60s: a corrida logo após o push já teria passado). Sem eles não sei se o .kg.yaml cita commit da branch (SAC-80). Não prossigo."
    say "ℹ️  não li os arquivos do PR #${PR} (tentativa ${_tries}; logo após o push a API ainda não os tem?) — espero ${_w}s e tento de novo"
    sleep "${_w}"; _slept=$((_slept + _w)); _tries=$((_tries + 1))
  done
  _PR_FILES="${_files}"   # o aviso de serialização (repo alheio) reusa esta leitura, sem 2ª chamada
  grep -qE '\.kg\.yaml$' <<< "${_files}" || return 0
  _kg_base="$(gh pr view "$PR" "${REPO_ARG[@]}" --json baseRefName --jq '.baseRefName' 2>/dev/null)"
  [ -n "${_kg_base}" ] || die "o PR #${PR} toca .kg.yaml e eu não li a base — não consigo checar a provenance (SAC-80). Não prossigo."
  git fetch -q origin "${_kg_base}" 2>/dev/null \
    || die "o PR #${PR} toca .kg.yaml e não consegui buscar origin/${_kg_base} — rode a partir de um clone deste repo (SAC-80). Não prossigo."
  local _base_sha; _base_sha="$(git rev-parse -q --verify 'FETCH_HEAD^{commit}' 2>/dev/null)"
  [ -n "${_base_sha}" ] || die "o PR #${PR} toca .kg.yaml e a base buscada não resolve como commit (SAC-80). Não prossigo."
  if ! git cat-file -e "${HEAD_SHA}^{commit}" 2>/dev/null; then
    git fetch -q origin "pull/${PR}/head" 2>/dev/null || { [ -n "${HEAD_REF}" ] && git fetch -q origin "${HEAD_REF}" 2>/dev/null; }
  fi
  git cat-file -e "${HEAD_SHA}^{commit}" 2>/dev/null \
    || die "o PR #${PR} toca .kg.yaml e não tenho o head ${HEAD_SHA:0:8} localmente — sem ele não sei se a provenance cita a branch (SAC-80). Rode a partir de um clone deste repo. Não prossigo."
  # flags canônicas: sem cor, sem textconv/diff externo da config pessoal ([[r56-sha-canonical-flags]])
  local _diff
  _diff="$(git -c core.quotepath=off diff --no-color --no-ext-diff --no-textconv --unified=0 \
           "${_base_sha}...${HEAD_SHA}" -- '*.kg.yaml' 2>/dev/null)" \
    || die "o PR #${PR} toca .kg.yaml e o git diff da base ao head falhou (SAC-80). Não prossigo."
  # arquivo<TAB>valor-do-source, das linhas ADICIONADAS. O valor é cortado no fim da string citada
  # (ou no `,`/`}`/` #` se não for citado): o `method:` ao lado, num mapa em fluxo, não entra.
  local _pairs
  _pairs="$(LC_ALL=C awk -v sq="'" '
    /^\+\+\+ /{ f=substr($0,5); sub(/^b\//,"",f); next }
    /^\+/ {
      l=substr($0,2)
      if (l ~ /^[ \t]*(-[ \t]+)?source:/ || l ~ /\{[^}]*source:/) {
        v=l; sub(/^[^{]*\{[^}]*source:|^[ \t]*(-[ \t]+)?source:/,"",v); sub(/^[ \t]+/,"",v)
        q=substr(v,1,1)
        if (q=="\"" || q==sq) { v=substr(v,2); i=index(v,q); if (i>0) v=substr(v,1,i-1) }
        else { sub(/[,}].*$/,"",v); sub(/[ \t]+#.*$/,"",v) }
        print f "\t" v
      }
    }' <<< "${_diff}")"
  local _f _v _sha _full _n_anc=0 _n_out=0 _seen=""
  while IFS=$'\t' read -r _f _v; do
    [ -n "${_f}" ] || continue
    for _sha in $(LC_ALL=C grep -oE '@[0-9a-f]{7,40}([^0-9A-Za-z_]|$)' <<< "${_v}" | LC_ALL=C grep -oE '[0-9a-f]{7,40}'); do
      case " ${_seen} " in *" ${_sha}|${_f} "*) continue ;; esac
      _seen="${_seen} ${_sha}|${_f}"
      _full="$(git rev-parse -q --verify "${_sha}^{commit}" 2>/dev/null)" || { _n_out=$((_n_out+1)); continue; }
      if git merge-base --is-ancestor "${_full}" "${_base_sha}" 2>/dev/null; then
        _n_anc=$((_n_anc+1))
      else
        KG_BRANCH_SHAS="${KG_BRANCH_SHAS}${_sha}"$'\t'"${_f}"$'\n'
      fi
    done
  done <<< "${_pairs}"
  [ "${_n_out}" -gt 0 ] && say "ℹ️  provenance: ${_n_out} @sha no .kg.yaml não resolve(m) como commit neste repo (outro repo, ou não é sha) — fora do escopo desta guarda"
  if [ -z "${KG_BRANCH_SHAS}" ]; then
    say "✓ provenance: .kg.yaml do PR com ${_n_anc} @sha ancestral(is) da base e nenhum commit da branch — o modo de merge não importa"
    return 0
  fi
  local _lst; _lst="$(printf '%s' "${KG_BRANCH_SHAS}" | awk -F'\t' 'NF{printf "%s%s em %s", (n++?"; ":""), $1, $2}')"
  if [ "${MERGE_COMMIT}" -ne 1 ]; then
    die "o .kg.yaml do PR cita commit da PRÓPRIA BRANCH em provenance.source (${_lst}) — o --rebase reescreveria esse SHA e a provenance ficaria fora da main (SAC-80). Nada foi mergeado. Rode de novo com --merge-commit, que preserva o SHA."
  fi
  say "✓ provenance cita commit da branch (${_lst}); --merge-commit preserva o SHA — confiro a ancestralidade depois do merge"
}
_kg_guard_post() { # depois do merge PROVADO: cada sha da branch tem de ser ancestral de origin/<base>
  [ -n "${KG_BRANCH_SHAS}" ] || return 0
  if ! git fetch -q origin "${_kg_base}" 2>/dev/null; then
    printf '✗ merge PROVADO, mas não consegui ler origin/%s para conferir a provenance da branch — NÃO afirmo que ela vale\n' "${_kg_base:-?}"; exit 3
  fi
  local _sha _f _bad=""
  while IFS=$'\t' read -r _sha _f; do
    [ -n "${_sha}" ] || continue
    git merge-base --is-ancestor "${_sha}" FETCH_HEAD 2>/dev/null || _bad="${_bad}${_bad:+; }${_sha} em ${_f}"
  done <<< "${KG_BRANCH_SHAS}"
  if [ -n "${_bad}" ]; then
    printf '✗ merge PROVADO, mas a provenance cita commit que NÃO é ancestral de origin/%s: %s — o PR entrou linearizado?\n' "${_kg_base}" "${_bad}"; exit 3
  fi
  say "✓ provenance: os commits da branch citados pelo .kg.yaml são ancestrais de origin/${_kg_base}"
}
_kg_guard_pre
# (5ª passada, item 3 da decisão do maestro de 2026-11-13) PR do CORE que toca GUARDA (os hooks e o settings.json que os
# registra, o moat-targets.tsv, os scripts delegados e o fecho deles, o sudoers) não é mergeado pela sessão: quem muda a
# cerca não a atravessa sozinho. Desde 2026-11-18 (D_SESSIONS_MERGE_OWN_PRS_INCL_GUARD_1118) a sessão o atravessa
# com o resíduo de refutador independente (o _guard_pr_gate abaixo); sem ele, segue do maestro (--maestro).
# A LISTA DE GUARDA é DERIVADA do moat-targets.tsv (o desta árvore e o de origin/main, somados: mais caminho é mais
# estrito), nunca escrita à mão (6ª passada: a regex deixava de fora o publish-door.sh e os outros scripts de ato):
# os scripts das linhas `ato` e `delega` e os wrappers das linhas de deploy/relógio. Somam-se os fixos: o próprio tsv, o
# members.yaml (o registro amplia a delegação), os workflows, ops/review/, a catraca da REGRA 117, os hooks e o
# settings.json que os registra, o sudoers e o fecho dos scripts delegados. Entrada terminada em / é prefixo.
_guard_paths() {
  { cat "${_PMV_DIR}/ops/moat-targets.tsv" 2>/dev/null; git -C "${_PMV_DIR}" show origin/main:ops/moat-targets.tsv 2>/dev/null; } \
    | awk -F'\t' '!/^[[:space:]]*#/ && NF >= 3 { if (($1 == "ato" || $1 == "delega" || $1 == "fecho") && $2 == "script") print $3; else if (($1 == "deploy" || $1 == "relogio") && NF >= 4 && $4 ~ /^ops\//) print $4 }'
  # (7ª passada) + as linhas `fecho` (o que os atos executam, conferido pela REGRA 117) e os .githooks/
  printf '%s\n' ops/moat-targets.tsv docs/evolution/federation/members.yaml .github/workflows/ ops/review/ .githooks/ \
    .claude/validation/act-signature-check.sh .claude/hooks/ .claude/settings.json .claude/settings.local.json ops/sudoers/ \
    ops/bridge-backup.sh ops/bridge-hardening.sh ops/chat-runner.sh ops/delegated-ops.sh
}
_guard_hits() { # stdin = os arquivos do PR; imprime os que são guarda
  local g f; local -a G; mapfile -t G < <(_guard_paths | awk 'NF && !seen[$0]++')
  while IFS= read -r f; do
    [ -n "${f}" ] || continue
    for g in "${G[@]}"; do
      case "${g}" in */) [ "${f#"${g}"}" != "${f}" ] && { echo "${f}"; break; } ;; *) [ "${f}" = "${g}" ] && { echo "${f}"; break; } ;; esac
    done
  done
}
# (2026-11-18, D_SESSIONS_MERGE_OWN_PRS_INCL_GUARD_1118) o dono selou que a sessão merja o PRÓPRIO PR, inclusive o de
# guarda. A troca: o que antes era «é do maestro» agora é «é da sessão, com o resíduo da REGRA 56 (PR aberto carrega
# RESÍDUO da passada adversarial) declarando refutador INDEPENDENTE» — `elenxo: true`, `elenxo_isolado: true`, verdict
# aceito e o diff carimbado, lidos no head. Sem isso, recusa como antes, dizendo o que falta. Tudo o mais do caminho
# verificado segue adiante (CI verde no head, ponta da main, rascunho, provenance). O deploy, a produção, o firewall, o
# segredo e a publicação externa NÃO mudam: são outras linhas do moat-targets.tsv, que o hook segue vetando à sessão.
# TETO DECLARADO (o mesmo do fallback do revisor): `elenxo_isolado: true` é AUTO-ATESTADO no resíduo.
# _isolated_residue_ok <slug> <por-quê> — lê o resíduo da branch no head e morre com o que falta; ao passar, deixa
# _IR_REL, _IR_V e _IR_H (o caminho, o verdict e o sha do diff revisado). Usado aqui e no fallback do revisor.
# ── O GÊMEO DO HOTFIX (SAC-1052, decisão O1 do maestro, nó Q_GT_REGRA56_TWIN_RESIDUE_1209) ────────────────────────────
# Medido no hub em 09/12: o gêmeo (`hotfix/<n>-develop`, a cópia da correção para a integração) não traz resíduo, e os
# gates pelo nome da branch o recusavam com o código já revisado na mãe. Aqui o PR que não traz o resíduo próprio e está
# na convenção da lib (onion_r56_twin_parent) vale pelo resíduo da MÃE, lido no head do PR dela, se o código dos dois PRs
# é o MESMO: o patch por arquivo que o forge devolve (pulls/<n>/files), com o contexto e sem os números do `@@`, fora só
# os dois resíduos; o blob sha no lugar do patch que o forge omite (binário, arquivo grande).
# POR QUE NÃO o reviewed_code_sha256 do resíduo: medido no hub, 0 de 161 resíduos o têm (lá não há pr-finalize), e a
# fórmula local (onion_codehash) não se reproduz pelo forge. O resíduo da mãe segue julgado inteiro, pelas regras de cada
# chamador (verdict aceito, diff carimbado, e no merge da sessão o elenxo isolado).
# TETO DECLARADO: o PR da mãe é o mais recente, aberto ou mergeado, com head <mãe> no mesmo repo; vizinhança diferente na
# integração, ou projeção gerada que o gêmeo regenerou diferente, recusa o cherry-pick legítimo (o gêmeo traz resíduo
# próprio, como antes da O1).
# _r56_lib → o caminho de uma cópia TEMPORÁRIA da onion-regen-lib.sh da PONTA DA MAIN do core (a mesma que o
# _ratchet_self_is_main lê), nunca a da árvore nem a de uma env (achado bloqueante da 2ª passada isolada: a lib decide
# quem é gêmeo e o que entra no id, e uma cópia editada fazia os dois PRs darem o mesmo id). Fora do verificado (o
# pr-ready, que extrai esta função) a ponta é a origin/main deste clone. Quem chama apaga o arquivo.
_r56_lib() {
  local _tip _f
  # no verificado, SÓ a ponta remota (vazia ⇒ recusa, como o _ratchet_self_is_main); a origin/main local só no pr-ready,
  # que não tem o _pmv_main_tip e só aconselha (3ª passada isolada)
  if declare -F _pmv_main_tip >/dev/null; then _tip="$(_pmv_main_tip)"
  else _tip="$(git --no-replace-objects -C "${_PMV_DIR}" rev-parse -q --verify refs/remotes/origin/main 2>/dev/null)"; fi
  [ -n "${_tip}" ] || { _R56_LIB_WHY="a ponta da main do core não se leu no remoto"; return 1; }
  git --no-replace-objects -C "${_PMV_DIR}" cat-file -e "${_tip}^{commit}" 2>/dev/null \
    || { _R56_LIB_WHY="o commit ${_tip:0:12} da ponta da main não está neste clone (git fetch origin main)"; return 1; }
  _f="$(mktemp)" || return 1
  git --no-replace-objects -C "${_PMV_DIR}" show "${_tip}:.claude/validation/onion-regen-lib.sh" > "${_f}" 2>/dev/null \
    || { rm -f "${_f}"; return 1; }
  printf '%s\n' "${_f}"
}
# _r56_pr_files <slug> <pr> → «arquivo<TAB>status<TAB>anterior<TAB>blob<TAB>patch em base64», uma linha por arquivo
_r56_pr_files() {
  gh api --paginate "repos/$1/pulls/$2/files?per_page=100" \
    --jq '.[] | [.filename, .status, (.previous_filename // "-"), .sha, ((.patch // "") | @base64)] | @tsv' 2>/dev/null
}
# _r56_pr_code_id <linhas do _r56_pr_files> <resíduo da mãe> <resíduo do gêmeo> → sha256 do patch por arquivo, com o
# contexto e sem os números do `@@`, fora SÓ os dois resíduos (achado da 2ª passada: a lista de projeções do core não vale
# no repo alheio, onde as regras delas não rodam). Vazio de arquivos dá o sha do vazio, que o chamador recusa.
_r56_pr_code_id() {
  local _f _st _pf _sha _p
  while IFS=$'\t' read -r _f _st _pf _sha _p; do
    [ -n "${_f}" ] && [ "${_f}" != "$2" ] && [ "${_f}" != "$3" ] || continue
    printf 'file %s %s %s\n' "${_f}" "${_st}" "${_pf}"
    if [ -z "${_p}" ]; then printf 'blob %s\n' "${_sha}"
    else base64 -d <<< "${_p}" | LC_ALL=C sed -e 's/^@@ [^@]* @@.*/@@/'; fi
  done <<< "$(LC_ALL=C sort <<< "$1")" | sha256sum | cut -c1-64
}
# _r56_twin_remote <slug> → rc 0 e «<resíduo da mãe>\t<head do PR da mãe>\t<PR da mãe>» quando o PR #${PR} (branch
# ${HEAD_REF}) é gêmeo com o código da mãe · rc 1 e o porquê no stdout quando é gêmeo e não casa · rc 3 = não é gêmeo
_r56_twin_remote() {
  local _slug="$1" _lib="" _o _m _mrc _mrel _msha2 _mres _rh _cmp _st _cf _trel _row _mpr _msha _ma _tw _a _b _ms _ts
  # forma barata antes da rede: nome fora das duas formas da convenção não é gêmeo, e não lê lib nenhuma (3ª passada).
  # PAR: é a forma do onion_r56_twin_parent da lib; a lib decide o resto (barras, vazio, caracteres). Mudou lá, muda aqui.
  case "${HEAD_REF}" in hotfix-twin/?*|hotfix/?*-develop) ;; *) return 3 ;; esac
  _R56_LIB_WHY=""
  # sem subshell, para o _R56_LIB_WHY chegar; o temporário é local (nunca um caminho herdado do ambiente)
  _o="$(mktemp)" || { echo "mktemp falhou: a convenção do gêmeo não se lê"; return 1; }
  _r56_lib > "${_o}" 2>/dev/null && _lib="$(cat "${_o}")"; rm -f "${_o}"
  [ -n "${_lib}" ] || {
    echo "não li a onion-regen-lib.sh da ponta da main do core (${_R56_LIB_WHY:-git show falhou}): a convenção do gêmeo não se lê"; return 1; }
  # rc 4 = a lib não carregou ou não tem a função (a main antes da O1): o porquê sai, em vez de «não é gêmeo» (pre-pr)
  _m="$( . "${_lib}" >/dev/null 2>&1 && declare -F onion_r56_twin_parent >/dev/null || exit 4
         onion_r56_twin_parent "${HEAD_REF}" )"; _mrc=$?
  rm -f "${_lib}"
  [ "${_mrc}" != 4 ] || { echo "a onion-regen-lib.sh da ponta da main não carregou ou não tem onion_r56_twin_parent: a convenção do gêmeo não se lê"; return 1; }
  [ "${_mrc}" = 0 ] || return 3
  _mrel="docs/evolution/review/${_m//\//-}.md"; _trel="docs/evolution/review/${HEAD_REF//\//-}.md"
  # o PR da mãe: head EXATA <mãe> no MESMO repo, aberto ou mergeado (o fechado sem merge foi recusado: não empresta nada)
  _row="$(gh api "repos/${_slug}/pulls?head=${_slug%%/*}:${_m}&state=all&per_page=20" \
    --jq "map(select(.head.ref == \"${_m}\" and .head.repo.full_name == \"${_slug}\" and (.state == \"open\" or .merged_at != null))) | .[0] // empty | \"\\(.number)\\t\\(.head.sha)\"" 2>/dev/null)"
  [ -n "${_row}" ] || { echo "é gêmeo de ${_m}, e não achei PR aberto ou mergeado da mãe em ${_slug}"; return 1; }
  _mpr="${_row%%$'\t'*}"; _msha="${_row#*$'\t'}"
  _ma="$(_r56_pr_files "${_slug}" "${_mpr}")" && _tw="$(_r56_pr_files "${_slug}" "${PR}")" && [ -n "${_ma}" ] && [ -n "${_tw}" ] \
    || { echo "não li os arquivos do PR #${_mpr} (a mãe) ou do #${PR} (o gêmeo)"; return 1; }
  # o gêmeo que traz o resíduo da mãe o traz IGUAL (o mesmo blob do PR dela), nunca outra versão dele
  _ts="$(awk -F'\t' -v f="${_mrel}" '$1 == f {print $4; exit}' <<< "${_tw}")"
  _ms="$(awk -F'\t' -v f="${_mrel}" '$1 == f {print $4; exit}' <<< "${_ma}")"
  [ -z "${_ts}" ] || [ "${_ts}" = "${_ms}" ] \
    || { echo "o gêmeo #${PR} traz ${_mrel} diferente do PR da mãe #${_mpr}"; return 1; }
  _a="$(_r56_pr_code_id "${_ma}" "${_mrel}" "${_trel}")"; _b="$(_r56_pr_code_id "${_tw}" "${_mrel}" "${_trel}")"
  [ "${_b}" != "$(printf '' | sha256sum | cut -c1-64)" ] || { echo "o gêmeo #${PR} não tem código no patch: nada a herdar da mãe"; return 1; }
  [ "${_a}" = "${_b}" ] || { echo "o código do gêmeo #${PR} não é o da mãe #${_mpr} (${_m}): o patch difere (linhas, contexto ou arquivos)"; return 1; }
  # o resíduo da mãe revisou o código do HEAD dela (o pre-pr achou: o resíduo lido no head só tinha o diff em 64 hex, e
  # um push depois da revisão passava): o reviewed_head é ancestral do head, e entre os dois só o resíduo e o carimbo do
  # ciclo. E a mãe não mudou de head durante a leitura dos arquivos.
  _msha2="$(gh api "repos/${_slug}/pulls/${_mpr}" --jq '.head["sha"]' 2>/dev/null)"
  [ -n "${_msha2}" ] && [ "${_msha2}" = "${_msha}" ] \
    || { echo "o PR da mãe #${_mpr} mudou de head durante a leitura (${_msha:0:8} → ${_msha2:0:8}): rode de novo"; return 1; }
  _mres="$(gh api -H 'Accept: application/vnd.github.raw+json' "repos/${_slug}/contents/${_mrel}?ref=${_msha}" 2>/dev/null)" \
    || { echo "não li ${_mrel} no head ${_msha:0:8} do PR da mãe #${_mpr}"; return 1; }
  _rh="$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1' <<< "${_mres}" \
        | sed -n 's/^reviewed_head:[[:space:]]*//p' | head -1 | tr -d '"'"'"'[:space:]')"
  [[ "${_rh}" =~ ^[0-9a-f]{7,40}$ ]] \
    || { echo "o resíduo da mãe #${_mpr} não diz o reviewed_head (o commit que o refutador leu): o código do head dela pode não ser o revisado"; return 1; }
  # o nome anterior também (renomear código para um caminho permitido não o esconde) e o teto de 300 arquivos do compare
  # recusa (a lista truncada esconderia o código): 6ª passada isolada
  _cmp="$(gh api "repos/${_slug}/compare/${_rh}...${_msha}" \
    --jq 'if ((.files // []) | length) >= 300 then "truncado" else .status, (.files // [] | .[] | .filename, (.previous_filename // empty)) end' 2>/dev/null)" \
    || { echo "não comparei o head revisado ${_rh:0:8} com o head ${_msha:0:8} da mãe #${_mpr}"; return 1; }
  _st="$(head -1 <<< "${_cmp}")"
  [ "${_st}" != truncado ] || { echo "a comparação do head revisado com o da mãe #${_mpr} passa de 300 arquivos: não se prova que o código não mudou"; return 1; }
  case "${_st}" in identical|ahead) ;;
    *) echo "o head revisado ${_rh:0:8} não é ancestral do head ${_msha:0:8} da mãe #${_mpr} (${_st:-sem status})"; return 1 ;; esac
  while IFS= read -r _cf; do
    case "${_cf}" in ''|"${_mrel}"|docs/evolution/cycle/*) ;;
      *) echo "a mãe #${_mpr} mudou depois de revisada: ${_cf} entre ${_rh:0:8} e ${_msha:0:8}"; return 1 ;; esac
  done <<< "$(tail -n +2 <<< "${_cmp}")"
  printf '%s\t%s\t%s\n' "${_mrel}" "${_msha}" "${_mpr}"
}
_DF_NONVENDOR=0   # o alvo do delegado não vendoriza (onion_version: n/a); posto no _delegated_foreign_gate
_FB_OK_VERDICTS="APPROVED FIXED REJECTED_AND_FIXED NO_FINDINGS"
_isolated_residue_ok() {
  local _slug="$1" _why="$2" _rel _body _fm _dup _v _h _e _ei _ref="${HEAD_SHA}" _tw _twrc=3
  [ -n "${HEAD_REF}" ] || die "${_why}, e não li a branch do PR para achar o resíduo. Nada foi mergeado."
  _rel="docs/evolution/review/${HEAD_REF//\//-}.md"
  # o gêmeo do hotfix sem resíduo próprio vale pelo da mãe, com o mesmo código (SAC-1052, O1)
  if ! grep -qxF -- "${_rel}" <<< "${_PR_FILES}"; then
    _tw="$(_r56_twin_remote "${_slug}")" && _twrc=0 || _twrc=$?
    [ "${_twrc}" != 1 ] || die "${_why}; o PR não traz ${_rel}, e o resíduo da mãe não vale: ${_tw}. Nada foi mergeado."
    [ "${_twrc}" != 0 ] || { _rel="${_tw%%$'\t'*}"; _ref="$(cut -f2 <<< "${_tw}")"; }
  fi
  [ "${_twrc}" = 0 ] || grep -qxF -- "${_rel}" <<< "${_PR_FILES}" \
    || die "${_why}; o PR não traz ${_rel}. Nada foi mergeado."
  _body="$(gh api -H 'Accept: application/vnd.github.raw+json' "repos/${_slug}/contents/${_rel}?ref=${_ref}" 2>/dev/null)" \
    || die "${_why}; não li ${_rel} no head ${_ref:0:8}. Nada foi mergeado."
  _fm="$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1' <<< "${_body}")"
  [ -n "${_fm}" ] || die "${_why}; ${_rel} sem frontmatter. Nada foi mergeado."
  _dup="$(awk '/^[A-Za-z_][A-Za-z0-9_]*:/{k=$0; sub(/:.*/,"",k); if (c[k]++==1) printf "%s ", k}' <<< "${_fm}")"
  [ -z "${_dup}" ] || die "${_why}; ${_rel} repete chave no frontmatter (${_dup}): o bash lê a 1ª e o YAML a última. Nada foi mergeado."
  _fmv() { sed -n "s/^$1:[[:space:]]*//p" <<< "${_fm}" | head -1 | tr -d '"'"'"'[:space:]'; }
  _e="$(_fmv elenxo | tr '[:upper:]' '[:lower:]')"; _ei="$(_fmv elenxo_isolado | tr '[:upper:]' '[:lower:]')"
  [ "${_e}" = "true" ] || die "${_why}; ${_rel} declara elenxo: '${_e:-ausente}' (exige true). Nada foi mergeado."
  [ "${_ei}" = "true" ] \
    || die "${_why}; ${_rel} não declara elenxo_isolado: true (veio '${_ei:-ausente}'): Elenxo do mesmo agente é uma voz só. Nada foi mergeado."
  _v="$(_fmv verdict | tr 'a-z-' 'A-Z_')"
  case " ${_FB_OK_VERDICTS} " in
    *" ${_v} "*) [ -n "${_v}" ] || die "${_why}; ${_rel} sem verdict. Nada foi mergeado." ;;
    *) die "${_why}; ${_rel} tem verdict '${_v:-ausente}' (aceitos: ${_FB_OK_VERDICTS}). Nada foi mergeado." ;;
  esac
  _h="$(_fmv reviewed_diff_sha256)"
  grep -qE '^[0-9a-f]{64}$' <<< "${_h}" \
    || die "${_why}; ${_rel} tem reviewed_diff_sha256 '${_h:-ausente}': o resíduo não foi carimbado (o pr-finalize carimba). Nada foi mergeado."
  _IR_CODE="$(_fmv reviewed_code_sha256)"
  unset -f _fmv
  _IR_REL="${_rel}"; _IR_V="${_v}"; _IR_H="${_h}"
}
# os arquivos que SÃO a catraca (M1 e 2ª revisão de 2026-11-18): lista única para o gate de guarda e a palavra com número
_ratchet_hits() { grep -xE 'docs/evolution/federation/members\.yaml|ops/pr-merge-verified\.sh|ops/moat-targets\.tsv|\.claude/hooks/pretooluse-moat-gate\.sh|\.claude/hooks/lib/moat-judge\.py|\.claude/hooks/lib/invocation-lines\.sh|\.claude/settings(\.local)?\.json'; }
# A BATUTA NÃO MEXE NA CATRACA (SAC-671): com --baton, o PR que toca a catraca ou a maquinaria da batuta é recusado antes
# de qualquer efeito; o resto do gate de guarda o --maestro pula, como sempre (o diário da batuta é o registro).
# (SAC-1515) o helper e o gancho da batuta dourada absoluta também são a maquinaria da batuta
_baton_paths() { grep -xE '\.claude/utils/approval/.+|\.claude/hooks/pretooluse-baton-grant-guard\.sh|\.claude/hooks/userprompt-one-touch-approval\.sh|\.claude/utils/orchestration/golden-baton\.sh|\.claude/hooks/lib/golden-baton-arm\.sh'; }
_baton_gate() {
  [ "${BATON}" -eq 1 ] || return 0
  [ "${MAESTRO}" -eq 1 ] || die "--baton só acompanha o --maestro (a forma da batuta: <N> --maestro --baton). Nada foi feito."
  local _c; _c="$({ _ratchet_hits <<< "${_PR_FILES}"; _baton_paths <<< "${_PR_FILES}"; } | head -3 | tr '\n' ' ')"
  [ -z "${_c}" ] || die "o PR #${PR} toca a catraca ou a batuta (${_c% }): a batuta não alcança o que a sustenta. Esse merge segue do maestro, pelo terminal dele (! bash ops/pr-merge-verified.sh ${PR} --maestro) ou pela palavra: a sessão pede com bash ops/pr-merge-verified.sh ${PR} --one-touch-request, ele responde «pode rodar» e a sessão roda ${PR} --one-touch (SAC-917). Nada foi feito."
  say "✓ pela batuta (SAC-671): --maestro da sessão, fora da catraca"
}
_guard_pr_gate() {
  [ "${_CORE_SESSION}" = 1 ] && [ "${MAESTRO}" -eq 0 ] || return 0
  # «pode rodar»: o pedido nasce aqui (o que ele destrava é este gate), e a autorização viva o substitui
  [ "${OT_REQUEST}" -eq 1 ] && return 0
  # (revisão isolada de 2026-11-25, A) a palavra com número amarra o head lido no hook, que o maestro não viu: no PR que
  # muda a própria catraca ela NÃO basta; ali segue o pedido com o sha na tela e o «pode rodar» solto
  if [ "${OT_LIVE}" -eq 1 ] && [ "${OT_WORD_PR}" -eq 1 ] && [ -n "$(_ratchet_hits <<< "${_PR_FILES}")" ]; then
    _ot_engine consume --session "${_OT_SID}" --pr "${PR}" --outcome "refused: word with number on ratchet PR" >/dev/null
    die "o PR #${PR} muda a própria catraca ($(_ratchet_hits <<< "${_PR_FILES}" | head -3 | tr '\n' ' ')): a palavra com número não basta. Peça com --one-touch-request (o sha aparece na tela) e o maestro responde «pode rodar». A palavra foi gasta. Nada foi mergeado."
  fi
  [ "${OT_LIVE}" -eq 1 ] && { say "✓ PR de guarda pelo «pode rodar» (nível 1): a autorização viva substitui o --maestro"; return 0; }
  if [ "${#REPO_ARG[@]}" -ge 2 ] && [ "$(_slug_norm "${REPO_ARG[1]}")" != "${_PMV_CORE_SLUG}" ]; then return 0; fi
  # (revisão de meta-specs do pre-pr) ANTES da saída cedo: o .claude/adopter-guard.tsv não está na lista de guarda, e o PR
  # que só o tocava saía daqui sem a palavra.
  # (2026-11-29, a EXCEÇÃO confirmada pelo maestro: «confirmo a exceção, siga em frente») o PR que pode AFROUXAR o I3 (um
  # dono por repo), as guardas de segredo e de .env ou a dispensa de CI segue pedindo a palavra dele, mesmo com
  # refutador isolado aprovando. Pelo arquivo não se distingue afrouxar de apertar: a lista é conservadora (tocou, pede).
  local _w; _w="$(_word_only_hits)"
  [ -z "${_w}" ] || die "o PR #${PR} toca GUARDA que pode afrouxar a proteção (${_w% }): afrouxar o I3, as guardas de segredo, a dispensa de CI ou a maquinaria da aprovação segue com a palavra do maestro, mesmo com refutador isolado (D_SESSION_AUTONOMY_GUARD_MERGE_1129, exceção confirmada). Peça com --one-touch-request e ele responde «pode rodar». Nada foi feito."
  local _g; _g="$(_guard_hits <<< "${_PR_FILES}" | head -5 | tr '\n' ' ')"
  [ -z "${_g}" ] && return 0
  # (M1 da revisão de 2026-11-18) os três arquivos que SÃO a catraca: com o resíduo auto-atestado a sessão poderia se dar
  # `owner_session:` num repo de cliente sob o dono do core, ou abrir o script. Até 2026-11-29 o PR que tocava qualquer um
  # seguia do maestro; desde D_SESSION_AUTONOMY_GUARD_MERGE_1129 passa pela sessão com as exigências a mais abaixo. O
  # repo de cliente segue recusado pela regra (1) da catraca do repo próprio, que lê o dono da CONSTANTE, não do registro.
  # (2ª revisão, 2026-11-18) e o que a catraca PRESSUPÕE: o veto do hook do core ao --maestro e à variável de bancada
  # (A1/A2 se apoiam nele). O hook, o juiz e o tokenizador que ele carrega, e o settings que o registra (o local também:
  # pode desligar hooks). Sem eles na lista, um PR de guarda tirava o veto e o seguinte atravessava a catraca.
  # (2026-11-29, D_SESSION_AUTONOMY_GUARD_MERGE_1129) a catraca também passa pela sessão, com três exigências a mais que
  # o resto da guarda: (a) quem julga é o script de origin/main, byte a byte (a cópia da árvore, que o próprio PR pode
  # ter mudado, não julga a si mesma); (b) o refutador isolado APROVOU ou CUROU (${_RATCHET_OK_VERDICTS}), nunca só
  # «sem achados»; (c) o registro auditável no PR, adiante, antes do merge. A palavra do maestro segue aceita, não exigida.
  local _cat; _cat="$(_ratchet_hits <<< "${_PR_FILES}" | head -3 | tr '\n' ' ')"
  [ -z "${_cat}" ] || _ratchet_self_is_main \
    || die "o PR #${PR} toca a própria catraca (${_cat% }): pela sessão, quem julga é o ops/pr-merge-verified.sh da ponta da main do remoto, byte a byte, e este (${_RSM_MINE:0:12}) não confere (${_RSM_MAIN:-ausente na ponta}). Rode do checkout do core na main atual (git pull). Nada foi feito."
  _isolated_residue_ok "${_PMV_CORE_SLUG}" "o PR #${PR} toca GUARDA (${_g% }): a sessão o mergeia só com o resíduo da branch declarando refutador independente (D_SESSION_AUTONOMY_GUARD_MERGE_1129); sem ele, o merge é do maestro (! bash ops/pr-merge-verified.sh ${PR} --maestro) ou pela palavra: a sessão pede com bash ops/pr-merge-verified.sh ${PR} --one-touch-request (SAC-917)"
  if [ -n "${_cat}" ]; then
    case " ${_RATCHET_OK_VERDICTS} " in
      *" ${_IR_V} "*) : ;;
      *) die "o PR #${PR} toca a própria catraca (${_cat% }): pela sessão, o refutador isolado tem de ter APROVADO ou CURADO (${_RATCHET_OK_VERDICTS}), e ${_IR_REL} diz '${_IR_V}' (D_SESSION_AUTONOMY_GUARD_MERGE_1129). Nada foi mergeado." ;;
    esac
  fi
  _AG_REC=1; _AG_GUARD="${_g% }"; _AG_RATCHET="${_cat% }"
  say "✓ PR de GUARDA pela sessão: resíduo ${_IR_REL} com refutador independente (elenxo_isolado: true), verdict ${_IR_V}, diff ${_IR_H:0:12}$([ -n "${_cat}" ] && printf ', catraca julgada pelo script de origin/main') (D_SESSION_AUTONOMY_GUARD_MERGE_1129)"
}
# os arquivos da EXCEÇÃO (pedem a palavra do maestro): os vetos do I3 (o de repo alheio do adotante, a lib dele e o ramo
# alheio do juiz do MOAT), os de segredo (a leitura do .env e o espelho do deny) e, no merge verificado, as linhas
# da dispensa de CI (lidas no patch do PR; patch ilegível com o script no PR = pede a palavra, fail-closed)
# (2ª passada do refutador, N3) mais: o settings que REGISTRA os hooks (desregistrar desliga o veto), o tokenizador que eles
# carregam, a lista local do adotante, e o merge verificado INTEIRO (a dispensa de CI mora nele, e o grep por palavra não
# pegava mudança de lógica sem a palavra), e o hook do MOAT com a tabela de alvos (revisão de código do pre-pr: são eles
# que vetam à sessão o --maestro, a --dispensa e o --ci-inoperante). No members.yaml, só as linhas que ampliam.
# (2026-12-27) a maquinaria da aprovação pede a palavra: a pasta .claude/utils/approval/ inteira, o hook da
# palavra e a batuta (a guarda da concessão, o golden-baton.sh e a lib que o arma).
_WORD_ONLY_RE='^(\.claude/hooks/pretooluse-adopter-guard\.sh|\.claude/hooks/lib/adopter-(judge\.py|scope\.sh)|\.claude/hooks/lib/moat-judge\.py|\.claude/hooks/lib/invocation-lines\.sh|\.claude/hooks/pretooluse-env-guard\.sh|\.claude/hooks/pretooluse-deny-mirror\.sh|\.claude/settings(\.local)?\.json|\.claude/adopter-guard\.tsv|ops/pr-merge-verified\.sh|\.claude/utils/approval/.+|\.claude/hooks/userprompt-one-touch-approval\.sh|\.claude/hooks/pretooluse-baton-grant-guard\.sh|\.claude/utils/orchestration/golden-baton\.sh|\.claude/hooks/lib/golden-baton-arm\.sh|\.claude/hooks/pretooluse-moat-gate\.sh|ops/moat-targets\.tsv)$'
_word_only_hits() {
  local _h _pt _slug="${_PMV_CORE_SLUG}"
  _h="$(LC_ALL=C grep -E "${_WORD_ONLY_RE}" <<< "${_PR_FILES}" | head -3 | tr '\n' ' ')"
  if grep -qxF 'docs/evolution/federation/members.yaml' <<< "${_PR_FILES}"; then
    _pt="$(gh api "repos/${_slug}/pulls/${PR}/files?per_page=100" --paginate --jq '.[] | select(.filename == "docs/evolution/federation/members.yaml") | .patch // ""' 2>/dev/null)" || _pt=""
    if [ -z "$(tr -d '[:space:]' <<< "${_pt}")" ]; then
      _h="${_h}docs/evolution/federation/members.yaml (patch ilegível ou omitido: não sei se amplia o registro) "
    elif LC_ALL=C grep -qE '^[+-][[:space:]]*(local_path|merge_optin):' <<< "${_pt}"; then
      _h="${_h}docs/evolution/federation/members.yaml (local_path ou merge_optin) "
    fi
  fi
  printf '%s' "${_h}"
}
# o script que roda é o da PONTA DA MAIN DO REMOTO no MESMO caminho, byte a byte. (refutador isolado de 2026-11-29, B1) a
# ref origin/main local é da sessão (`git fetch origin feat/x:refs/remotes/origin/main` a avança sem force): a ponta se
# mede como o moat-judge.py mede a dele, por `git ls-remote` na URL constante, com a config do git isolada (sem
# insteadOf, sem GIT_*, só https), e o objeto tem de existir aqui. Sem rede, ou sem o objeto, recusa (fail-closed).
# TETO: é o próprio script que confere; uma cópia editada apaga esta função. O que a conferência impede é o script
# da branch do PR julgar a si mesmo por engano, não um agente que reescreve o script de propósito.
_ratchet_self_is_main() {
  local _tip
  _RSM_MINE="$(git --no-replace-objects -C "${_PMV_DIR}" hash-object -- "${_PMV_SELF}" 2>/dev/null)"
  _tip="$(_pmv_main_tip)"
  [ -n "${_tip}" ] || { _RSM_MAIN="a ponta da main não se leu no remoto"; return 1; }
  git --no-replace-objects -C "${_PMV_DIR}" cat-file -e "${_tip}^{commit}" 2>/dev/null \
    || { _RSM_MAIN="o commit ${_tip:0:12} da ponta da main não está neste clone (git fetch)"; return 1; }
  _RSM_MAIN="$(git --no-replace-objects -C "${_PMV_DIR}" rev-parse -q --verify "${_tip}:${_PMV_SELF#"${_PMV_DIR}"/}" 2>/dev/null)"
  [ -n "${_RSM_MINE}" ] && [ "${_RSM_MINE}" = "${_RSM_MAIN}" ]
}
# ══ REGISTRO AUDITÁVEL DO MERGE DE GUARDA PELA SESSÃO (D_SESSION_AUTONOMY_GUARD_MERGE_1129, 2026-11-29) ══════════════
# O maestro: «se está ok merge e teste se funcionou o que subiu ... ai sim o que sobrar é meu», e para os PRs de guarda
# «Livres, com refutador isolado»: a sessão mergeia, ele revisa DEPOIS. O depois precisa de onde olhar: um comentário
# no PR com a marca `onion-autonomous-guard-merge` (PR, head julgado, resíduo, veredito, diff revisado, guarda e catraca
# tocadas) e o rótulo `maestro-review`. A consulta do maestro: gh pr list --state merged --label maestro-review.
# O comentário é PRECONDIÇÃO (como o da dispensa): o corpo é conferido antes de postar, e se o post falhar o merge não
# acontece. O rótulo é melhor esforço (cria o rótulo se faltar; falhou, avisa): o comentário já é o registro.
_RATCHET_OK_VERDICTS="APPROVED FIXED REJECTED_AND_FIXED"
_AG_REC=0; _AG_GUARD=""; _AG_RATCHET=""
_AG_MARK="<!-- onion-autonomous-guard-merge -->"
_AG_LABEL="maestro-review"
_autonomous_guard_record() {
  [ "${_AG_REC}" -eq 1 ] || return 0
  local _b _x
  _b="$(printf '%s\n' "${_AG_MARK}" \
    "## 🧾 Merge de GUARDA pela sessão, sem a palavra do maestro (revisão dele depois)" "" \
    "| campo | valor |" "|---|---|" \
    "| PR | #${PR} |" \
    "| head julgado | \`${1}\` |" \
    "| resíduo | \`${_IR_REL}\` |" \
    "| veredito do refutador isolado | ${_IR_V} |" \
    "| diff revisado (sha256) | \`${_IR_H}\` |" \
    "| guarda tocada | ${_AG_GUARD:-—} |" \
    "| catraca tocada | ${_AG_RATCHET:-—} |" \
    "| decisão | D_SESSION_AUTONOMY_GUARD_MERGE_1129 |" "" \
    "Fila de revisão do maestro: \`gh pr list --state merged --label ${_AG_LABEL}\` (tirar o rótulo = revisado).")"
  for _x in "${_AG_MARK}" "#${PR}" "${1}" "${_IR_V}" "${_IR_H}"; do
    grep -qF -- "${_x}" <<< "${_b}" || die "o corpo do registro do merge de guarda saiu INCOMPLETO (falta: ${_x}): merge abortado antes de postar. Nada foi mergeado."
  done
  gh pr comment "$PR" "${REPO_ARG[@]}" --body "${_b}" >/dev/null 2>&1 \
    || die "não consegui REGISTRAR no PR #${PR} o merge de guarda pela sessão: o registro é precondição (é dele que o maestro revisa depois). Nada foi mergeado."
  say "✓ registro auditável no PR #${PR} (comentário ${_AG_MARK}), antes do merge"
  if ! gh pr edit "$PR" "${REPO_ARG[@]}" --add-label "${_AG_LABEL}" >/dev/null 2>&1; then
    gh label create "${_AG_LABEL}" "${REPO_ARG[@]}" --color FBCA04 >/dev/null 2>&1 || true
    gh pr edit "$PR" "${REPO_ARG[@]}" --add-label "${_AG_LABEL}" >/dev/null 2>&1 \
      || say "⚠️  não pus o rótulo ${_AG_LABEL} no PR #${PR}: o registro é o comentário; ache-o pela marca ${_AG_MARK}"
  fi
}
# o «pode rodar» confere a autorização ANTES do gate de guarda: repo, ref, PR e o sha lido agora; o sha que mudou GASTA
# a autorização (ela valia para o merge do sha X, não para a sequência) e recusa em uma linha
_ot_target_args() { printf '%s\n' --act merge --repo "${_OT_REPO}" --ref "refs/heads/${HEAD_REF}" --sha "${HEAD_SHA}" --pr "${PR}" --session "${_OT_SID}" --script "${_PMV_SELF}"; }
_one_touch_gate() {
  [ "${OT_USE}" -eq 1 ] || return 0
  local _o _rc; _o="$(_ot_engine verify $(_ot_target_args))"; _rc=$?
  case "${_rc}" in
    0) say "${_o}"; OT_LIVE=1 ;;
    4) say "${_o}"; OT_LIVE=1; OT_WORD_PR=1 ;;
    3) _ot_engine consume --session "${_OT_SID}" --pr "${PR}" --outcome "refused: sha changed" >/dev/null; die "${_o#✗ } Nada foi mergeado." ;;
    *) die "«pode rodar» recusado: ${_o#✗ } Nada foi mergeado." ;;
  esac
}
_OT_REPO="${_PMV_TARGET:-${_PMV_CORE_SLUG}}"
[ "${#REPO_ARG[@]}" -ge 2 ] && _OT_REPO="$(_slug_norm "${REPO_ARG[1]}")"
[ "${_CORE_SESSION}" = 1 ] && [ "${#REPO_ARG[@]}" -lt 2 ] && _OT_REPO="${_PMV_CORE_SLUG}"
_one_touch_gate
_baton_gate
_guard_pr_gate
# ══ MERGE ALHEIO DELEGADO (--foreign-repo, D_DELEGATE_FOREIGN_MERGE_VERIFIED_1113, 2026-11-13) ══════════════════
# O selo delega à sessão o merge de PR num repo da família, só por este caminho, com CI verde, sem conflito e com
# resíduo. O veto do MOAT (core-only) exige a flag na linha de comando; o que ele não consegue medir se mede aqui,
# antes de qualquer efeito (comentário, rebase, merge). O CI verde é o gate de sempre adiante (check-runs do head,
# completos e sem falha); a flag só tira as saídas que o contornam. O conflito se recusa no laço do auto-rebase.
_delegated_foreign_gate() {
  [ "${DELEGATED_FOREIGN}" -eq 1 ] || return 0
  # (5ª passada, item 1) o script que roda a forma delegada é o de origin/main, byte a byte: a cópia editada na árvore
  # (um `return 0` no gate) não é a revisada
  local _mine _main
  _mine="$(git -C "${_PMV_DIR}" hash-object -- "${_PMV_SELF}" 2>/dev/null)"
  _main="$(git -C "${_PMV_DIR}" rev-parse -q --verify "origin/main:ops/pr-merge-verified.sh" 2>/dev/null)"
  [ -n "${_mine}" ] && [ "${_mine}" = "${_main}" ] \
    || die "o merge alheio delegado roda só o ops/pr-merge-verified.sh de origin/main, byte a byte; este (${_mine:0:12}) difere (${_main:0:12}). Rode de um checkout em origin/main. Nada foi feito."
  local _why="o merge alheio pela sessão é delegado só pelo caminho verificado, com CI verde, sem conflito e com resíduo (D_DELEGATE_FOREIGN_MERGE_VERIFIED_1113)"
  [ "${#REPO_ARG[@]}" -ge 2 ] || die "--foreign-repo exige --repo <dono>/<repo>. Nada foi feito."
  [ "${#DISPENSA[@]}" -eq 0 ] || die "--foreign-repo não aceita --dispensa: ${_why}. Dispensa em repo alheio é do maestro. Nada foi feito."
  [ "${CI_INOPERANTE}" -eq 0 ] || die "--foreign-repo não aceita --ci-inoperante: ${_why}. Nada foi feito."
  [ "${ALLOW_DRAFT}" -eq 0 ] || die "--foreign-repo não aceita --allow-draft: ${_why}. Nada foi feito."
  local _t _cdir _core _m _kind
  _t="$(_slug_norm "${REPO_ARG[1]}")"
  _cdir="$(cd "$(dirname "${_PMV_SELF}")/.." && pwd)"
  _core="${_PMV_CORE_SLUG}"   # do members.yaml do checkout, nunca da config do git (F1)
  [ -n "${_core}" ] && [ "${_t}" = "${_core}" ] \
    && die "--foreign-repo com o próprio core ('${_t}'): o merge do core segue sem a flag. Nada foi feito."
  # o registro vale como está na origin/main do core: só conta depois de passar por PR e merge (o vendor_push lê igual)
  git -C "${_cdir}" fetch -q origin main 2>/dev/null || say "ℹ️  não busquei origin/main do core: o registro é lido da cópia local"
  _m="$(git -C "${_cdir}" show origin/main:docs/evolution/federation/members.yaml 2>/dev/null)" \
    || die "não li docs/evolution/federation/members.yaml de origin/main do core: sem o registro não sei se '${_t}' é da família. Nada foi feito."
  _kind="$(awk -v want="${_t}" '
    function norm(v) { sub(/[[:space:]]+#.*$/, "", v); gsub(/["'"'"' ]/, "", v); sub(/^(https?:\/\/)?github\.com\//, "", v); sub(/\.git$/, "", v); return tolower(v) }
    function flush() { if (rem != "" && rem == want && out == "") out = (kind == "" ? "?" : kind); rem = ""; kind = "" }
    /^[[:space:]]*-[[:space:]]+id:/ { flush() }
    /^[[:space:]]+kind:/ { k = $0; sub(/^[[:space:]]+kind:[[:space:]]*/, "", k); sub(/[[:space:]#].*$/, "", k); kind = k }
    /^[[:space:]]+remote:/ { v = $0; sub(/^[[:space:]]+remote:[[:space:]]*/, "", v); rem = norm(v) }
    END { flush(); print out }' <<< "${_m}")"
  # (D_SERVICE_REPOS_OWNER_VPS_OPS_1120) o leitor acima não tira o « (privado)» do remote, e o membro privado registrado
  # assim não casa. Ele fica como está (o alcance do delegado para os membros que já existiam não muda: decisão do maestro);
  # o leitor da catraca entra SÓ para o repo de serviço, o membro que não vendoriza (onion_version: n/a)
  if [ -z "${_kind}" ] && _pmv_member_nonvendor "${_t}" "${_m}"; then
    _kind="$(_pmv_member_row "${_t}" "${_m}")"; _kind="${_kind%%$'\t'*}"
  fi
  case "${_kind}" in
    "") die "'${_t}' não está registrado em members.yaml (origin/main do core): ${_why}, num repo da família registrado. Nada foi feito." ;;
    source) die "'${_t}' é a própria fonte (kind: source): o merge do core segue sem a flag. Nada foi feito." ;;
    door) die "'${_t}' é uma PORTA (kind: door): o merge nela publica, e a publicação das portas segue com o maestro (D_DOOR_PUBLISH_STAYS_WITH_MAESTRO_1113). Nada foi feito." ;;
  esac
  say "✓ merge alheio delegado: '${_t}' registrado em members.yaml (kind: ${_kind})"
  # o RESÍDUO da REGRA 56, pela convenção do AUTOMATE do drive: docs/evolution/review/<branch com / trocado por ->.md
  local _rel="docs/evolution/review/${HEAD_REF//\//-}.md" _body _fm _v _h _dup
  [ -n "${HEAD_REF}" ] || die "não li a branch do PR #${PR}: sem ela não acho o resíduo. Nada foi feito."
  # (D_SERVICE_REPOS_OWNER_VPS_OPS_1120) com o «pode rodar» o PR do repo de SERVIÇO sem resíduo passa: a palavra do maestro,
  # digitada no prompt da sessão, é o que o --maestro seria. O resíduo PRESENTE segue julgado inteiro.
  # Só no membro que NÃO vendoriza (onion_version: n/a): o repo que vendoriza tem a REGRA 56, e lá o resíduo segue exigido.
  _DF_NONVENDOR=0; _pmv_member_nonvendor "${_t}" "${_m}" && _DF_NONVENDOR=1
  if { [ "${OT_REQUEST}" -eq 1 ] || [ "${OT_USE}" -eq 1 ]; } && [ "${_DF_NONVENDOR}" = 1 ]; then
    grep -qxF -- "${_rel}" <<< "${_PR_FILES}" || { say "ℹ️  o PR #${PR} não traz resíduo (${_rel}): repo que não vendoriza o Onion, e o «pode rodar» do maestro o substitui"; return 0; }
  fi
  # o gêmeo do hotfix sem resíduo próprio vale pelo da mãe, com o mesmo código (SAC-1052, O1): a dor medida no hub
  local _ref="${HEAD_SHA}" _tw _twrc=3
  if ! grep -qxF -- "${_rel}" <<< "${_PR_FILES}"; then
    _tw="$(_r56_twin_remote "${_t}")" && _twrc=0 || _twrc=$?
    [ "${_twrc}" != 1 ] || die "o PR #${PR} não traz o resíduo ${_rel}, e o resíduo da mãe não vale: ${_tw}. Nada foi feito."
    if [ "${_twrc}" = 0 ]; then
      _rel="${_tw%%$'\t'*}"; _ref="$(cut -f2 <<< "${_tw}")"
      say "✓ gêmeo (O1, SAC-1052): sem resíduo próprio; vale o da mãe ${_rel} (PR #$(cut -f3 <<< "${_tw}")), com o mesmo patch"
    fi
  fi
  [ "${_twrc}" = 0 ] || grep -qxF -- "${_rel}" <<< "${_PR_FILES}" \
    || die "o PR #${PR} não traz o resíduo ${_rel} (REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial)): ${_why}. Nada foi feito."
  _body="$(gh api -H 'Accept: application/vnd.github.raw+json' "repos/${_t}/contents/${_rel}?ref=${_ref}" 2>/dev/null)" \
    || die "não li ${_rel} no head ${_ref:0:8} do PR #${PR}. Nada foi feito."
  _fm="$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1' <<< "${_body}")"
  [ -n "${_fm}" ] || die "${_rel} sem frontmatter. Nada foi feito."
  _dup="$(awk '/^[A-Za-z_][A-Za-z0-9_]*:/{k=$0; sub(/:.*/,"",k); if (c[k]++==1) printf "%s ", k}' <<< "${_fm}")"
  [ -z "${_dup}" ] || die "${_rel} repete chave no frontmatter (${_dup}): o bash lê a 1ª e o YAML a última. Nada foi feito."
  _v="$(sed -n 's/^verdict:[[:space:]]*//p' <<< "${_fm}" | head -1 | tr -d '"'"'"'[:space:]' | tr 'a-z-' 'A-Z_')"
  case "${_v}" in
    APPROVED|FIXED|REJECTED_AND_FIXED|NO_FINDINGS) : ;;
    *) die "${_rel} tem verdict '${_v:-ausente}': o merge delegado exige APPROVED, FIXED, REJECTED_AND_FIXED ou NO_FINDINGS. Nada foi feito." ;;
  esac
  _h="$(sed -n 's/^reviewed_diff_sha256:[[:space:]]*//p' <<< "${_fm}" | head -1 | tr -d '"'"'"'[:space:]')"
  grep -qE '^[0-9a-f]{64}$' <<< "${_h}" \
    || die "${_rel} tem reviewed_diff_sha256 '${_h:-ausente}': o resíduo não foi carimbado (o pr-finalize do repo carimba). Nada foi feito."
  say "✓ resíduo ${_rel}: verdict ${_v}, diff revisado ${_h:0:12}"
}
_delegated_foreign_gate
# ══ AUTO-REBASE EM REPO ALHEIO: o adotante NÃO tem ops/pr-finalize.sh (medido 2026-10-25) ════════════════
# Adotantes sem `ops/` (onion-kg-ssot, onion-curation) mergeiam por ESTE script, chamado do core com
# `--repo`, de dentro do repo deles. O auto-rebase abaixo rodava `bash ops/pr-finalize.sh --rebase --push` na
# worktree da branch — e o motor não existe lá: rc 127 (PR #227 do kg-ssot). Sem worktree, a mensagem mandava
# rodar o mesmo motor ausente (#230). Medido 4 vezes num dia (#225, #227, #229, #230), e o conflito típico era
# SÓ de projeção gerada e commitada: docs/backlog.md e docs/onion/kg-read-index.tsv.
# Decisão do maestro (opções (a) + (c) da proposta do kg-ssot). A (b), `merge=ours` no .gitattributes, foi
# RECUSADA: o merge do GitHub ignora o driver, e o "nosso lado vence" esconderia projeção defasada.
#   (a) worktree da branch sem o motor ⇒ rebase PRÓPRIO, estreito de propósito: só as duas projeções acima
#       se resolvem sozinhas, cada uma regenerada pelo gerador do PRÓPRIO alvo (nunca o do core: o alvo
#       projeta os grafos dele, com o vendor dele). Qualquer outro arquivo em conflito ⇒ `rebase --abort`, a
#       branch fica no head de antes, e o rc≠0 nomeia o arquivo. Gerador ausente ou que falha ⇒ o mesmo.
#       Depois do rebase limpo as projeções são regeneradas de novo na árvore COMBINADA (o merge textual
#       limpo também soma itens — o 478/479 do backlog), o lint do alvo julga (0 HARD), e só então o push,
#       com --force-with-lease AMARRADO ao head que o PR mostrava. Com --merge-commit, recusa: o rebase
#       linearizaria o merge que é o conteúdo. Sem o caminho rápido do CI: o head novo espera o CI dele.
#   (c) antes de qualquer efeito, AVISO (não bloqueia) quando outro PR aberto do mesmo repo toca a mesma
#       projeção: o merge de um deixa o outro em conflito nela, e serializar é o que evita a volta.
# Repo alheio = a raiz de onde o script roda não tem ops/pr-finalize.sh (o aviso e a mensagem sem worktree);
# o rebase olha a worktree da BRANCH, que é onde o motor teria de rodar.
_FOREIGN_PROJ="docs/backlog.md docs/onion/kg-read-index.tsv"
_foreign_is_proj() { case " ${_FOREIGN_PROJ} " in *" $1 "*) return 0 ;; esac; return 1; }
_FOREIGN_REPO=0
_top="$(git rev-parse --show-toplevel 2>/dev/null)"
# fora de qualquer repo (`_top` vazio) também é alheio: o motor do core não está ao alcance de quem chamou
[ -f "${_top:-/nonexistent}/ops/pr-finalize.sh" ] || _FOREIGN_REPO=1
_FR_MSG=""; _FR_OUT=""; _FR_BASE=""
# _FR_OUTCOME: o desfecho CURTO da recusa ("recusado: <o quê>"), que vai para a linha do head e para o
# desfecho do rastro no PR. Antes o rastro dizia só "head → —", e quem lia o PR não sabia por que parou
# (observação do par que rodou a bancada do #1355). Cada sítio de recusa o escreve; o _FR_MSG segue longo.
_FR_OUTCOME=""
_foreign_gen() { # $1=worktree $2=projeção → regenera no lugar pelo gerador do alvo; rc≠0 com _FR_MSG
  local _w="$1" _p="$2" _g _tmp _rc=0 _empty_ok=0
  case "${_p}" in
    docs/onion/kg-read-index.tsv) _g=.claude/validation/kg-trace.sh ;;
    docs/backlog.md)              _g=.claude/validation/kg-backlog-project.sh ;;
    *) _FR_MSG="${_p} não é projeção conhecida"; _FR_OUTCOME="recusado: ${_p} não é projeção conhecida"; return 1 ;;
  esac
  [ -f "${_w}/${_g}" ] || { _FR_MSG="gerador ausente para ${_p}: ${_g} não existe no repo alvo"; _FR_OUTCOME="recusado: gerador ausente para ${_p}"; return 1; }
  _tmp="$(mktemp)"
  if [ "${_p}" = docs/onion/kg-read-index.tsv ]; then
    local _err; _err="$(mktemp)"
    ( cd "${_w}" && bash "${_g}" . --emit-index ) > "${_tmp}" 2>"${_err}" || _rc=$?
    # rc 3 = índice VAZIO (nenhum nó com trace resolvível): legítimo no dia 1 do adotante. Mas o rc é DECLARAÇÃO:
    # grafo ILEGÍVEL também sai rc 3 (medido na passada adversarial, com o kg-trace e o vendor reais), e aí o
    # índice povoado viraria vazio com rc 0. Só aceito o vazio quando a base também o tem vazio (ou não o tem),
    # e nunca com "ilegível" no stderr do gerador.
    if [ "${_rc}" -eq 3 ]; then
      if LC_ALL=C grep -qi 'ileg' "${_err}"; then
        _FR_MSG="o gerador de ${_p} disse índice vazio (rc 3) com grafo ILEGÍVEL — não troco o índice por um vazio"
      elif [ -n "$(git -C "${_w}" show "origin/${_FR_BASE}:${_p}" 2>/dev/null)" ]; then
        _FR_MSG="o gerador de ${_p} disse índice vazio (rc 3), e origin/${_FR_BASE} tem o índice povoado — vazio aqui é perda, não projeção"
      else _rc=0; _empty_ok=1; fi
    fi
    rm -f "${_err}"
    [ -z "${_FR_MSG}" ] || { rm -f "${_tmp}"; _FR_OUTCOME="recusado: índice vazio do gerador de ${_p} não provado"; return 1; }
  else
    ( cd "${_w}" && bash "${_g}" --markdown ) > "${_tmp}" 2>/dev/null || _rc=$?
  fi
  [ "${_rc}" -eq 0 ] || { rm -f "${_tmp}"; _FR_MSG="o gerador de ${_p} falhou (${_g}, rc=${_rc})"; _FR_OUTCOME="recusado: gerador de ${_p} falhou (rc=${_rc})"; return 1; }
  # vazio sem o rc 3 não é projeção: é gerador mudo, e sobrescrever o vivo com nada é pior que a defasagem
  [ -s "${_tmp}" ] || [ "${_empty_ok}" -eq 1 ] \
    || { rm -f "${_tmp}"; _FR_MSG="o gerador de ${_p} saiu VAZIO (${_g}) — não sobrescrevo o vivo"; _FR_OUTCOME="recusado: gerador de ${_p} saiu vazio"; return 1; }
  # `cat >`, não `mv`: o mktemp nasce 0600, e o mv levaria esse modo para a árvore do alvo
  cat "${_tmp}" > "${_w}/${_p}"; rm -f "${_tmp}"
}
_foreign_rb_busy() { ( cd "$1" && { [ -d "$(git rev-parse --git-path rebase-merge)" ] || [ -d "$(git rev-parse --git-path rebase-apply)" ]; } ); }
_foreign_rebase() { # $1=worktree $2=base $3=head que o PR mostra → rc 0 = rebaseado, regenerado, julgado e ENVIADO
  local _w="$1" _b="$2" _exp="$3" _before _c _f _i _lint _lrc _wn
  _FR_MSG=""; _FR_OUT=""; _FR_BASE="${_b}"; _FR_OUTCOME=""
  # o _FR_MSG vai para o comentário do PR, e o repo pode ser público: o nome da worktree, nunca o caminho da máquina
  _wn="worktree '$(basename "${_w}")'"
  _before="$(git -C "${_w}" rev-parse HEAD 2>/dev/null)"
  # a worktree tem de estar NO head do PR: atrás dele, o push com lease no head do PR descartaria commits do
  # remoto; à frente, publicaria commits que ninguém julgou. Nos dois casos, quem decide é o dono da branch.
  [ -n "${_before}" ] && [ "${_before}" = "${_exp}" ] \
    || { _FR_MSG="a ${_wn} está em ${_before:0:8} e o PR em ${_exp:0:8} — sincronize a worktree com a branch do PR antes"; _FR_OUTCOME="recusado: worktree fora do head do PR"; return 1; }
  { git -C "${_w}" diff --quiet && git -C "${_w}" diff --cached --quiet; } \
    || { _FR_MSG="a ${_wn} tem mudança não commitada — não rebaseio por cima de trabalho em curso"; _FR_OUTCOME="recusado: worktree com mudança não commitada"; return 1; }
  git -C "${_w}" fetch -q origin "+refs/heads/${_b}:refs/remotes/origin/${_b}" 2>/dev/null \
    || { _FR_MSG="não consegui buscar origin/${_b} na ${_wn}"; _FR_OUTCOME="recusado: fetch de origin/${_b} falhou"; return 1; }
  # MERGE COMMIT NA BRANCH: o rebase simples lineariza e DESCARTA o que mora só no merge (a resolução, ou a
  # mudança de um "evil merge") — com lint verde e rc 0 (medido na passada adversarial: src/evil.sh sumiu do
  # head enviado). E as mensagens deste script mandam fazer exatamente `git merge origin/<base>` na branch.
  [ -z "$(git -C "${_w}" rev-list --merges "origin/${_b}..HEAD" 2>/dev/null)" ] \
    || { _FR_MSG="a branch carrega commit de MERGE — o rebase o linearizaria e descartaria o que mora só nele; rebaseie à mão, decidindo o que o merge carrega (ou, se o merge é o conteúdo, rode com --merge-commit depois de mergear a base na branch e esperar o CI)"; _FR_OUTCOME="recusado: a branch carrega commit de merge"; return 1; }
  # daqui em diante, toda saída de falha devolve a branch ao head de antes: "recusado" quer dizer "nada mudou".
  # A exceção é o push que CHEGOU (rc mentindo, ou morte logo depois): aí o fato é o ref remoto, e desfazer o
  # local deixaria o rastro dizendo "nada mudou" sobre uma branch reescrita (o mesmo princípio do SAC-85 abaixo).
  _fr_pushed() { local _r; _r="$(git -C "${_w}" ls-remote origin "refs/heads/${HEAD_REF}" 2>/dev/null)"; _r="${_r%%[[:space:]]*}"
                 [ -n "${_r}" ] && [ "${_r}" != "${_before}" ] && [ "${_r}" = "$(git -C "${_w}" rev-parse HEAD 2>/dev/null)" ]; }
  _undo() { _foreign_rb_busy "${_w}" && git -C "${_w}" rebase --abort >/dev/null 2>&1; git -C "${_w}" reset -q --hard "${_before}" >/dev/null 2>&1; }
  # MORTE NO MEIO (SAC-136 do pr-finalize: o Claude Code mata comando de fundo): sem trap, a worktree ficava em
  # rebase, ou reescrita e não enviada, e a rodada seguinte recusava por "suja"/"fora do head" (medido com SIGTERM
  # no lint e no gerador). Armado até o fim da função; o que já chegou ao remoto não se desfaz.
  _fr_on_death() { _fr_pushed || _undo; }
  trap '_fr_on_death' EXIT
  trap '_fr_on_death; trap - EXIT; exit 143' TERM
  trap '_fr_on_death; trap - EXIT; exit 130' INT
  trap '_fr_on_death; trap - EXIT; exit 129' HUP
  _fr_off() { trap - EXIT TERM INT HUP; }   # desarma; o `return` fica no chamador (return numa função aninhada só sai dela)
  if ! git -C "${_w}" rebase "origin/${_b}" >/dev/null 2>&1; then
    for _i in $(seq 1 200); do
      _foreign_rb_busy "${_w}" || break
      _c="$(git -C "${_w}" -c core.quotepath=off diff --name-only --diff-filter=U)"
      [ -n "${_c}" ] || { _undo; _FR_MSG="o rebase parou sem conflito nomeável — abortado, a branch segue em ${_before:0:8}"; _FR_OUTCOME="recusado: rebase parou sem conflito nomeável"; _fr_off; return 1; }
      for _f in ${_c}; do
        _foreign_is_proj "${_f}" \
          || { _undo; _FR_MSG="conflito REAL em ${_f} — só ${_FOREIGN_PROJ// /, } se resolvem sozinhas; rebase abortado, a branch segue em ${_before:0:8}"; _FR_OUTCOME="recusado: conflito de fonte em ${_f}"; _fr_off; return 1; }
      done
      for _f in ${_c}; do
        _foreign_gen "${_w}" "${_f}" || { _undo; _FR_MSG="${_FR_MSG} — rebase abortado, a branch segue em ${_before:0:8}"; _fr_off; return 1; }
        git -C "${_w}" add -- "${_f}"
        # a mesma forma de linha do pr-finalize: a causa do rastro no PR é lida dela
        _FR_OUT="${_FR_OUT}conflito de projeção resolvido em ${_f} (regenerado pelo gerador do alvo)"$'\n'
      done
      # a projeção regenerada pode igualar o commit à base (o commit só mexia nela): aí ele some, por --skip
      if git -C "${_w}" diff --cached --quiet; then
        GIT_EDITOR=true git -C "${_w}" rebase --skip >/dev/null 2>&1 && ! _foreign_rb_busy "${_w}" && break
      else
        GIT_EDITOR=true git -C "${_w}" rebase --continue >/dev/null 2>&1 && ! _foreign_rb_busy "${_w}" && break
      fi
    done
    _foreign_rb_busy "${_w}" && { _undo; _FR_MSG="o rebase não terminou — abortado, a branch segue em ${_before:0:8}"; _FR_OUTCOME="recusado: o rebase não terminou"; _fr_off; return 1; }
  fi
  # a prova é a ancestralidade, não o rc (o rebase pode falhar sem deixar estado)
  git -C "${_w}" merge-base --is-ancestor "origin/${_b}" HEAD \
    || { _undo; _FR_MSG="o rebase NÃO pôs origin/${_b} debaixo do HEAD — nada enviado"; _FR_OUTCOME="recusado: origin/${_b} não ficou debaixo do HEAD"; _fr_off; return 1; }
  # a árvore COMBINADA: regenera as projeções que o alvo versiona, e o que mudou vira commit próprio
  for _f in ${_FOREIGN_PROJ}; do
    git -C "${_w}" ls-files --error-unmatch -- "${_f}" >/dev/null 2>&1 || continue
    _foreign_gen "${_w}" "${_f}" || { _undo; _FR_MSG="${_FR_MSG} (na árvore combinada) — nada enviado, a branch segue em ${_before:0:8}"; _fr_off; return 1; }
    git -C "${_w}" add -- "${_f}"
  done
  if ! git -C "${_w}" diff --cached --quiet; then
    # --no-verify: o gate deste commit é o lint do alvo, logo abaixo, sobre a árvore inteira — uma passada, não duas
    git -C "${_w}" commit -q --no-verify -m "docs: projeções geradas regeneradas na árvore combinada" >/dev/null 2>&1 \
      || { _undo; _FR_MSG="não consegui commitar as projeções regeneradas na ${_wn} — nada enviado"; _FR_OUTCOME="recusado: commit das projeções regeneradas falhou"; _fr_off; return 1; }
    _FR_OUT="${_FR_OUT}projeções regeneradas na árvore combinada e commitadas"$'\n'
  fi
  if [ -f "${_w}/.claude/validation/lint-artifacts.sh" ]; then
    _lint="$(cd "${_w}" && LC_ALL=C bash .claude/validation/lint-artifacts.sh 2>&1)"; _lrc=$?
    if grep -qF 'MORREU' <<< "${_lint}" || [ "${_lrc}" -ne 0 ]; then
      # N HARD lido da linha do sumário do lint do alvo; sem ela (lint morto ou de outra forma), diz o rc
      local _nh; _nh="$(LC_ALL=C grep -m1 -oE 'Violações HARD *: *[0-9]+' <<< "${_lint}" | LC_ALL=C grep -oE '[0-9]+$')" || _nh=""
      if grep -qF 'MORREU' <<< "${_lint}"; then _FR_OUTCOME="recusado: lint do alvo morreu (rc=${_lrc})"
      elif [ -n "${_nh}" ]; then _FR_OUTCOME="recusado: lint do alvo com ${_nh} HARD"
      else _FR_OUTCOME="recusado: lint do alvo reprovou (rc=${_lrc})"; fi
      _undo; _FR_MSG="o lint do alvo reprovou o head rebaseado (rc=${_lrc}): $(grep -m1 -E 'Violações HARD|MORREU' <<< "${_lint}") — nada enviado, a branch segue em ${_before:0:8}"; _fr_off; return 1
    fi
    _FR_OUT="${_FR_OUT}gate do alvo: lint-artifacts.sh rc 0 (0 HARD)"$'\n'
  else
    _FR_OUT="${_FR_OUT}o alvo não tem .claude/validation/lint-artifacts.sh — gate local não rodou; o CI do head novo é a cobertura"$'\n'
  fi
  if ! git -C "${_w}" push -q --force-with-lease="refs/heads/${HEAD_REF}:${_exp}" origin "HEAD:refs/heads/${HEAD_REF}" >/dev/null 2>&1; then
    # o rc do push é declaração: se o ref remoto JÁ é o head novo, o push chegou e o fluxo segue por ele
    if _fr_pushed; then _FR_OUT="${_FR_OUT}o push saiu rc≠0, mas o ref remoto já é o head novo — sigo pelo ref"$'\n'
    else _undo; _FR_MSG="o push --force-with-lease (amarrado a ${_exp:0:8}) foi recusado — alguém empurrou na branch? Nada enviado"; _FR_OUTCOME="recusado: push com lease recusado"; _fr_off; return 1; fi
  fi
  _FR_OUT="${_FR_OUT}enviado ${HEAD_REF} @ $(git -C "${_w}" rev-parse --short HEAD)"$'\n'
  _fr_off; return 0
}
_warn_serialize() { # (c): aviso, nunca bloqueio — leitura que falha vira linha ℹ️, e o fluxo segue
  [ "${_FOREIGN_REPO}" -eq 1 ] || return 0
  local _mine="" _f _n _open _theirs
  for _f in ${_FOREIGN_PROJ}; do grep -qxF -- "${_f}" <<< "${_PR_FILES}" && _mine="${_mine} ${_f}"; done
  [ -n "${_mine}" ] || return 0
  _open="$(gh pr list "${REPO_ARG[@]}" --state open --limit 50 --json number --jq '.[].number' 2>/dev/null)" \
    || { say "ℹ️  não li os PRs abertos — não sei se outro PR toca${_mine} (aviso de serialização desligado)"; return 0; }
  while IFS= read -r _n; do
    case "${_n}" in ''|*[!0-9]*) continue ;; esac
    [ "${_n}" = "${PR}" ] && continue
    _theirs="$(gh pr view "${_n}" "${REPO_ARG[@]}" --json files --jq '.files[].path' 2>/dev/null)" \
      || { say "ℹ️  não li os arquivos do PR #${_n} — não sei se ele toca${_mine}"; continue; }
    for _f in ${_mine}; do
      grep -qxF -- "${_f}" <<< "${_theirs}" && say "⚠️  PR #${_n} também toca ${_f}: serialize (o merge de um deixa o outro em conflito nessa projeção)"
    done
  done <<< "${_open}"
  return 0
}
_warn_serialize
# ══ AUTO-REBASE: PR em CONFLICTING não dispara CI ══════════════════════════════════════════════
# Defeito medido em 2026-10-07/08: 25 PRs, 33 commits de "projeções geradas regeneradas". Todo PR
# commita as projeções (backlog, testing-state, kg-read-index; plugins/ até a F4 das portas), então cada merge deixa os
# PRs abertos CONFLICTING — e o GitHub NÃO dispara CI em PR em conflito. A espera ficava parada em
# "no checks reported" (#957 duas vezes, #959, #960, #975) até alguém rodar o rebase à mão. Desde o
# #973 o `pr-finalize --rebase --push` resolve com segurança o conflito SÓ de projeção (regenera
# as projeções) e RECUSA conflito de fonte. Aqui ele é DISPARADO sozinho:
#   · só na worktree LOCAL da branch do PR (achada por `git worktree list`), nunca às cegas: sem
#     worktree, digo o comando exato e paro (fail-loud — esperar em silêncio era o defeito);
#   · conflito de FONTE para com rc≠0 nomeando o arquivo — o rebase nunca esconde conflito real;
#   · LIMITE de tentativas (ONION_MERGE_REBASE_MAX, default 2): conflito que volta não vira laço;
#   · depois do rebase, as runs do head NOVO têm de NASCER e terminar (check presente, não só
#     "sem vermelho"), com prazo (ONION_MERGE_WAIT_SECS); prazo vencido = paro e digo.
# Leitura vazia de `mergeable` não é CONFLICTING: só o literal dispara; o resto segue os gates de sempre.
pr_mergeable() { gh pr view "$PR" "${REPO_ARG[@]}" --json mergeable --jq '.mergeable' 2>/dev/null; }
_wt_of_branch() { # $1=branch → caminho da worktree que a tem em checkout (vazio se nenhuma)
  git worktree list --porcelain 2>/dev/null \
    | awk -v b="branch refs/heads/$1" '/^worktree /{w=substr($0,10)} $0==b{print w; exit}'
}
_REBASE_MAX="${ONION_MERGE_REBASE_MAX:-2}"
_WAIT_SECS="${ONION_MERGE_WAIT_SECS:-1800}"
_POLL_SECS="${ONION_MERGE_POLL_SECS:-30}"
# ══ RASTRO DO AUTO-REBASE NO PR (H5, D_MERGE_PROCESS_ONION_2026_10, 2026-10-13) ════════════════
# Medido: ≥14 auto-rebases sem rastro nenhum no PR — quem lia o PR via um head trocado sem saber por
# quê. O rebase É um efeito sobre o PR (reescreve a branch), então o registro mora no PR. Diferente da
# dispensa, aqui o registro NÃO é precondição: quando o comentário é postado o rebase já aconteceu, e
# morrer depois dele deixaria o PR rebaseado e o merge parado pelo motivo errado. Falha ⇒ AVISO
# NOMEADO no terminal (nunca falha calada), e o merge segue os gates de sempre.
_rebase_trail() { # $1=head antigo $2=head novo (ou "—") $3=causa $4=N/MAX $5=desfecho [$6=desfecho curto, sem head novo]
  local _body _hd="\`${2:0:12}\`"
  # sem head novo, a seta sozinha ("→ —") não dizia nada: o desfecho curto vai na própria linha do head
  [ "$2" = "—" ] && _hd="— (${6:-sem head novo})"
  _body="$(printf '%s\n' \
    "## 🔁 Auto-rebase de \`ops/pr-merge-verified.sh\`" \
    "" \
    "| | |" \
    "|---|---|" \
    "| head | \`${1:0:12}\` → ${_hd} |" \
    "| causa | ${3} |" \
    "| tentativa | ${4} |" \
    "| desfecho | ${5} |" \
    "" \
    "${_RB_REASON_TEXT}" \
    "${_RB_ENGINE_TEXT}")"
  if ! command -v gh >/dev/null 2>&1; then
    say "⚠️  auto-rebase SEM RASTRO no PR #${PR}: \`gh\` indisponível — head ${1:0:8} → ${2:0:8}, causa: ${3} (${4})"
    return 0
  fi
  if gh pr comment "$PR" "${REPO_ARG[@]}" --body "${_body}" >/dev/null 2>&1; then
    say "✓ auto-rebase registrado no PR #${PR} (comentário: ${1:0:8} → ${2:0:8}, ${4})"
  else
    say "⚠️  auto-rebase SEM RASTRO no PR #${PR}: \`gh pr comment\` falhou — head ${1:0:8} → ${2:0:8}, causa: ${3} (${4}). Registre à mão."
  fi
}
# ══ PULAR A ESPERA DO CI DO HEAD NOVO? (D_MERGE_SEM_CI_APOS_REBASE_LIMPO, 2026-10-13) ═══════════════════
# Medido: cada merge da fila levava 20–25 min, quase tudo esperando o CI do head NOVO depois do
# auto-rebase — e o head novo só difere do verificado pelo que a main trouxe e pelas projeções
# regeneradas. O ruleset do main é LOOSE (strict_required_status_checks_policy: false), mas exige os
# checks NO HEAD DO PR: um head recém-empurrado não tem nenhum, e o merge normal é recusado (o `gh pr
# merge` sem --admin ainda LIGARIA o auto-merge em vez de mergear). A porta que mantém o head verificado
# é o bypass do ruleset (admin, `bypass_mode: pull_request`, lido ao vivo como current_user_can_bypass =
# pull_requests_only) com `--match-head-commit`: o forge só mergeia SE o head ainda é o que eu julguei.
# O GitHub rebasear no merge (sem push de head novo) não serve aqui: o auto-rebase roda em PR
# CONFLICTING (que o forge não rebaseia) e, desde a FASE 0 de D_POSTMERGE_PROJECTION_WRITER_2026_10, em PR
# ATRÁS da base — e o rebase do forge no merge é justamente a árvore combinada que o CI nunca viu.
# Cada condição falha para o lado de ESPERAR, nunca para o de pular. Projeção gerada não conta no
# cruzamento de arquivos porque É ela que conflita (medido no #1071: testing-inventory.md) — sem isso a
# regra nunca valeria; a regeneração é determinística, e o pr-finalize roda o lint (0 HARD) no head novo.
SKIP_CI=0; SKIP_DECISION=""; GATE_SHA=""
# uma linha por nome, a check-run mais recente (ver "UMA LINHA POR NOME" adiante, no gate)
_LATEST_PER_NAME_JQ='[.check_runs[]] | group_by(.name) | map(max_by(.id)) | .[] | .name + "\t" + .status + "\t" + (.conclusion // "-")'
_SKIP_HERE="$(cd "$(dirname "${_PMV_SELF}")" && pwd)"
_ALARM_TITLE="🚨 main quebrado — a bancada completa reprovou no push ao main"   # o TITLE de ops/testing/main-bench-alarm.sh
# _pr_content_sig <worktree> <base> <head> <lib> → a assinatura EXATA do conteúdo do PR: para cada caminho que o PR
# muda (base..head, sem as projeções geradas da lib), o modo e o blob dele no head (ou «ausente»). Resíduo de
# revisão (docs/evolution/review/*.md) entra pelo conteúdo SEM as linhas reviewed_*_sha256, que o pr-finalize
# recarimba a cada rebase; o resto do resíduo conta (o lint de artefatos o julga). A 1ª versão usava
# `git patch-id --stable`, e a revisão adversarial mediu o furo: ele ignora espaço em branco e posição do
# hunk, e um commit local que só reindenta passaria. rc≠0 = não medi (o chamador espera).
_pr_content_sig() {
  local _w="$1" _b="$2" _h="$3" _lib="$4" _g _ex=() _x _names _ls _out=""
  _g="$(. "${_lib}" >/dev/null 2>&1; printf '%s %s' "${ONION_GENERATED:-}" "${ONION_GENERATED_DIRS:-}")"
  [ -n "${_g// /}" ] || return 1
  for _x in ${_g}; do _ex+=(":(exclude)${_x%/}"); done
  _names="$(git -C "${_w}" -c core.quotepath=off diff --no-ext-diff --no-renames --name-only "${_b}" "${_h}" -- . "${_ex[@]}")" || return 1
  while IFS= read -r _x; do
    [ -n "${_x}" ] || continue
    case "${_x}" in
      docs/evolution/review/*.md)
        if git -C "${_w}" cat-file -e "${_h}:${_x}" 2>/dev/null; then
          _ls="review $(git -C "${_w}" show "${_h}:${_x}" | grep -v '^reviewed_\(diff\|code\)_sha256:' | sha256sum | cut -c1-64)" || return 1
        else _ls="ausente"; fi ;;
      *)
        _ls="$(git -C "${_w}" ls-tree "${_h}" -- "${_x}")" || return 1
        [ -n "${_ls}" ] || _ls="ausente"
        _ls="${_ls%%$'\t'*}" ;;
    esac
    _out="${_out}${_x}"$'\t'"${_ls}"$'\n'
  done <<< "${_names}"
  printf '%s' "${_out}" | LC_ALL=C sort | sha256sum | cut -c1-64
}
# _bench_blocks_disjoint <worktree> <head julgado> <base nova> <head novo> → rc 0 = a main e o PR mudaram famílias
# DISJUNTAS da bancada e nenhum lado tocou o motor (imprime "main: …; PR: …"); rc 1 = não (imprime o porquê). O
# juiz é a regra do BLOCO da bancada IRMÃ deste script (a da main, como o ruleset e a lib), lendo os commits na
# worktree: o que a main mudou = head julgado → head novo (o arquivo do lado "depois" tem os blocos do PR, e o fecho
# de acoplamento pega bloco do PR que chama helper de bloco que a main mudou); o que o PR mudou = base nova → head novo.
_BENCH_REL=".claude/validation/lint-selftest.sh"
# CITAÇÃO CRUZADA (achado 3 da revisão adversarial): família disjunta não basta. Se a família que a main mudou
# cita um arquivo que o PR muda, ninguém a rodou contra o arquivo do PR, e vice-versa. O juiz recebe a lista do
# OUTRO lado (--blocks-cites) e devolve, na 2ª linha, `cita=família:caminho,…`; qualquer citação ⇒ espera.
# $5 = arquivos do PR (fora a bancada e as projeções) · $6 = arquivos que a main mudou (idem)
_bench_blocks_disjoint() {
  local _w="$1" _o="$2" _nb="$3" _n="$4" _j="${_SKIP_HERE}/../${_BENCH_REL}" _mo _po _m _p _mc _pc _x _cf
  [ -r "${_j}" ] || { echo "sem a bancada irmã (${_BENCH_REL}) não sei ler os blocos"; return 1; }
  _cf="$(mktemp)" || { echo "sem arquivo temporário para a lista de citações"; return 1; }
  printf '%s\n' "$5" > "${_cf}"
  _mo="$(LC_ALL=C env -u ONION_SELFTEST_REPLAY_SYNTH_BOUNDS bash "${_j}" --blocks-pair "${_o}..${_n}" --blocks-root "${_w}" --blocks-cites "${_cf}" 2>/dev/null)" \
    || { rm -f "${_cf}"; echo "o juiz do bloco falhou no lado da main (bancada irmã sem --blocks-pair?)"; return 1; }
  printf '%s\n' "$6" > "${_cf}"
  _po="$(LC_ALL=C env -u ONION_SELFTEST_REPLAY_SYNTH_BOUNDS bash "${_j}" --blocks-pair "${_nb}..${_n}" --blocks-root "${_w}" --blocks-cites "${_cf}" 2>/dev/null)" \
    || { rm -f "${_cf}"; echo "o juiz do bloco falhou no lado do PR (bancada irmã sem --blocks-pair?)"; return 1; }
  rm -f "${_cf}"
  _m="${_mo%%$'\n'*}"; _p="${_po%%$'\n'*}"
  [ "${_m}" != ALL ] || { echo "a main mudou o motor da bancada (ou um bloco ilegível)"; return 1; }
  [ "${_p}" != ALL ] || { echo "o PR mudou o motor da bancada (ou um bloco ilegível)"; return 1; }
  case "${_mo}" in *$'\n'cita=*) ;; *) echo "o juiz não devolveu a linha de citações (lado da main)"; return 1 ;; esac
  case "${_po}" in *$'\n'cita=*) ;; *) echo "o juiz não devolveu a linha de citações (lado do PR)"; return 1 ;; esac
  _mc="${_mo##*$'\n'cita=}"; _pc="${_po##*$'\n'cita=}"
  [ -z "${_mc}" ] || { echo "família que a main mudou cita arquivo do PR (${_mc%%,*})"; return 1; }
  [ -z "${_pc}" ] || { echo "família que o PR mudou cita arquivo que a main mudou (${_pc%%,*})"; return 1; }
  for _x in ${_m//,/ }; do
    case ",${_p}," in *",${_x},"*) echo "a main e o PR mudaram a mesma família da bancada (${_x})"; return 1 ;; esac
  done
  echo "main: ${_m:-só comentário}; PR: ${_p:-só comentário}"
}
_skip_ci_decide() { # $1=head julgado (antes do rebase) $2=head novo $3=worktree $4=HEAD da worktree antes do rebase
  local _old="$1" _new="$2" _w="$3" _wb="$4" _slug _req _runs _r _bad _al _omb _nmb _bd _pf _x _hit="" _extra=""
  SKIP_DECISION=""
  [ "${WAIT_CI_AFTER_REBASE}" -eq 1 ] && { SKIP_DECISION="espera: opt-out --wait-ci-after-rebase"; return 1; }
  [ -n "${_old}" ] || { SKIP_DECISION="espera: sem o head julgado não sei de quem é o verde"; return 1; }
  # A worktree fora do head julgado (SAC-625): antes, esperar SEMPRE. Medido em 30/11: 3 de 18 esperas eram a
  # worktree já rebaseada por uma rodada anterior, com o MESMO conteúdo do PR. A condição agora é o conteúdo:
  # adiada para depois dos merge-bases, e o patch do PR (sem projeção nem resíduo) tem de ser o MESMO antes e
  # depois do rebase. Commit local que o PR não mostrava (o caso (g)) muda o patch, e continua esperando.
  local _wb_off=0; [ "${_wb}" = "${_old}" ] || _wb_off=1
  _slug="${OWNER_REPO:-}"; [ "${#REPO_ARG[@]}" -ge 2 ] && _slug="${REPO_ARG[1]}"
  _al="$(gh issue list "${REPO_ARG[@]}" --state open --limit 100 --json number,title \
         --jq ".[] | select(.title == \"${_ALARM_TITLE}\") | .number" 2>/dev/null)" \
    || { SKIP_DECISION="espera: não consegui LER as issues de alarme do main — não pulo o CI sem saber se o main está quebrado"; return 1; }
  [ -z "${_al}" ] || { SKIP_DECISION="espera: alarme de main quebrado ABERTO (issue #${_al%%$'\n'*}) — com o main quebrado só o conserto entra, e nunca sem CI"; return 1; }
  _req="$(python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
for r in d.get("rules",[]):
    if r.get("type")=="required_status_checks":
        for c in r["parameters"]["required_status_checks"]: print(c["context"])
    else: print("__REGRA__ " + str(r.get("type")))' "${_SKIP_HERE}/github-ruleset-main.json" 2>/dev/null)"
  [ -n "${_req}" ] || { SKIP_DECISION="espera: não li os checks exigidos de ${_SKIP_HERE}/github-ruleset-main.json"; return 1; }
  # o --admin contorna o ruleset INTEIRO, não só os checks: com outra regra no ruleset (review obrigatório,
  # histórico linear…) o pulo a contornaria calado. Só pulo enquanto a única regra é a dos checks.
  if grep -q '^__REGRA__ ' <<< "${_req}"; then
    SKIP_DECISION="espera: o ruleset tem regra além dos checks ($(grep '^__REGRA__ ' <<< "${_req}" | cut -d' ' -f2 | paste -sd, -)) — o bypass a contornaria junto"; return 1
  fi
  _runs="$(gh api "repos/${_slug}/commits/${_old}/check-runs?per_page=100" --jq "${_LATEST_PER_NAME_JQ}" 2>/dev/null)" \
    || { SKIP_DECISION="espera: não li os check-runs do head anterior ${_old:0:8}"; return 1; }
  # ZERO check-runs (total_count: 0) não é "vermelho": é o PR que nasceu ou foi empurrado JÁ em conflito, e
  # o GitHub não roda CI de pull_request em PR em conflito (medido no #1092, 2026-10-13). A decisão é a
  # mesma (espera), mas a mensagem antiga dizia "não está verde" para os dois casos e mandava procurar
  # um check vermelho que não existe. A mensagem diz "caso típico", não "a causa": zero check-runs é o
  # SINAL, e outro motivo (workflow filtrado, CI ainda não criado) dá o mesmo zero.
  grep -q . <<< "${_runs}" \
    || { SKIP_DECISION="espera: o head anterior ${_old:0:8} não tem check-run nenhum — o caso típico é o PR aberto/empurrado já em conflito (o GitHub não roda CI de pull_request em PR em conflito), então nunca houve verde para ler; espera o CI do head novo"; return 1; }
  for _r in ${_req}; do
    awk -F'\t' -v n="${_r}" '$1==n && $2=="completed" && $3=="success"{f=1} END{exit !f}' <<< "${_runs}" \
      || { SKIP_DECISION="espera: o check exigido '${_r}' não está verde no head anterior ${_old:0:8}"; return 1; }
  done
  awk -F'\t' 'NF && $2!="completed"{f=1} END{exit !f}' <<< "${_runs}" \
    && { SKIP_DECISION="espera: há check-run não completo no head anterior ${_old:0:8}"; return 1; }
  _bad=""
  while IFS=$'\t' read -r _x _ _r; do
    case "${_r}" in failure|cancelled|timed_out|action_required|stale) _dispensado "${_x}" || _bad="${_bad}${_x} " ;; esac
  done <<< "${_runs}"
  [ -z "${_bad}" ] || { SKIP_DECISION="espera: check falho não dispensado no head anterior ${_old:0:8}: ${_bad% }"; return 1; }
  # o que a main trouxe (merge-base velho → novo) × os arquivos do PR (antes e depois do rebase)
  _nmb="$(git -C "${_w}" merge-base "${_new}" origin/main 2>/dev/null)"
  _omb="$(git -C "${_w}" merge-base "${_old}" "${_nmb:-x}" 2>/dev/null)"
  [ -n "${_omb}" ] && [ -n "${_nmb}" ] || { SKIP_DECISION="espera: não calculei os merge-bases velho/novo na worktree"; return 1; }
  _bd="$(git -C "${_w}" -c core.quotepath=off diff --no-ext-diff --no-textconv --name-only "${_omb}" "${_nmb}" 2>/dev/null)" \
    || { SKIP_DECISION="espera: não li o diff do rebase (${_omb:0:8}..${_nmb:0:8})"; return 1; }
  _pf="$( { git -C "${_w}" -c core.quotepath=off diff --no-ext-diff --no-textconv --name-only "${_omb}" "${_old}" \
           && git -C "${_w}" -c core.quotepath=off diff --no-ext-diff --no-textconv --name-only "${_nmb}" "${_new}"; } 2>/dev/null)" \
    || { SKIP_DECISION="espera: não li os arquivos do PR na worktree"; return 1; }
  local _lib="${_SKIP_HERE}/../.claude/validation/onion-regen-lib.sh"
  [ -r "${_lib}" ] && ( . "${_lib}" >/dev/null 2>&1; declare -F onion_is_generated >/dev/null ) \
    || { SKIP_DECISION="espera: sem onion-regen-lib.sh não sei o que é projeção gerada"; return 1; }
  if [ "${_wb_off}" -eq 1 ]; then
    local _pa _pb
    _pa="$(_pr_content_sig "${_w}" "${_omb}" "${_old}" "${_lib}")" && _pb="$(_pr_content_sig "${_w}" "${_nmb}" "${_new}" "${_lib}")" \
      || { SKIP_DECISION="espera: a worktree estava em ${_wb:0:8} e o PR em ${_old:0:8}, e não consegui comparar o conteúdo — o verde lido não seria do head rebaseado"; return 1; }
    [ "${_pa}" = "${_pb}" ] \
      || { SKIP_DECISION="espera: a worktree estava em ${_wb:0:8} e o PR em ${_old:0:8}, e o conteúdo do PR mudou no rebase — o verde lido não seria do head rebaseado"; return 1; }
    _extra="${_extra}, a worktree estava em ${_wb:0:8} (fora do head julgado) com o MESMO conteúdo do PR"
  fi
  _hit="$(. "${_lib}" >/dev/null 2>&1; while IFS= read -r _x; do
            [ -n "${_x}" ] || continue
            grep -qxF -- "${_x}" <<< "${_pf}" || continue
            onion_is_generated "${_x}" || printf '%s\n' "${_x}"
          done <<< "${_bd}")"
  # A BANCADA DOS DOIS LADOS (SAC-625): medido em 30/11, 8 de 18 esperas eram só o monolito da bancada, que
  # quase todo PR muda (cada peça traz a sua família). Cruzamento ali não espera quando o juiz do BLOCO da
  # própria bancada diz que os dois lados mudaram famílias DISJUNTAS e nenhum tocou o motor.
  # Só pergunta ao juiz (~15 s por lado) quando a bancada é o ÚNICO cruzamento: outro arquivo já manda esperar.
  if [ "${_hit}" = "${_BENCH_REL}" ]; then
    local _bj
    local _prf _mnf
    _prf="$(. "${_lib}" >/dev/null 2>&1; while IFS= read -r _x; do [ -n "${_x}" ] && [ "${_x}" != "${_BENCH_REL}" ] && ! onion_is_generated "${_x}" && printf '%s\n' "${_x}"; done <<< "${_pf}" | LC_ALL=C sort -u)"
    _mnf="$(. "${_lib}" >/dev/null 2>&1; while IFS= read -r _x; do [ -n "${_x}" ] && [ "${_x}" != "${_BENCH_REL}" ] && ! onion_is_generated "${_x}" && printf '%s\n' "${_x}"; done <<< "${_bd}" | LC_ALL=C sort -u)"
    if _bj="$(_bench_blocks_disjoint "${_w}" "${_old}" "${_nmb}" "${_new}" "${_prf}" "${_mnf}")"; then
      _hit="$(grep -vxF -- "${_BENCH_REL}" <<< "${_hit}" || true)"
      _extra="${_extra}, a bancada mudou dos dois lados em famílias disjuntas (${_bj})"
    else
      SKIP_DECISION="espera: o rebase trouxe mudança em arquivo(s) do PR: $(printf '%s\n' "${_hit}" | head -5 | paste -sd' ' -) — ${_bj}"; return 1
    fi
  fi
  [ -z "${_hit}" ] || { SKIP_DECISION="espera: o rebase trouxe mudança em arquivo(s) do PR: $(printf '%s\n' "${_hit}" | head -5 | paste -sd' ' -)"; return 1; }
  # (8) FASE 0 de D_POSTMERGE_PROJECTION_WRITER_2026_10: o pr-finalize regenerou as projeções na árvore
  # COMBINADA e as commitou no head novo. Se alguma ficou diferente do que o head anterior (o que o CI julgou)
  # trazia, o CI nunca viu essa projeção — e foi exatamente assim que o 478/479 entrou no main. Byte a byte,
  # pelo git; a lista é a da FONTE ÚNICA (onion-regen-lib.sh). Ler falhou ⇒ espera.
  local _gen _pd
  _gen="$(. "${_lib}" >/dev/null 2>&1; printf '%s %s' "${ONION_GENERATED:-}" "${ONION_GENERATED_DIRS:-}")"
  [ -n "${_gen// /}" ] || { SKIP_DECISION="espera: a lista de projeções geradas saiu vazia — não sei comparar as projeções"; return 1; }
  # shellcheck disable=SC2086  # a lista é de caminhos sem espaço, separados por espaço (a forma da lib)
  # REGIME POSTMERGE (SAC-626, D_POSTMERGE_WRITER_LIGADO_2026_11): o PR não carrega projeção, então a projeção do
  # head novo é a da main e PODE diferir da do head anterior sem que o PR tenha escrito nada — quem a julga é o
  # escritor pós-merge, na main. A pergunta vira outra: o head novo CARREGA projeção (merge-base novo → head novo)?
  # Carrega ⇒ espera (a REGRA 124 reprova no CI). Não carrega ⇒ a condição vale. No regime inpr, a de sempre.
  local _projmsg="projeções regeneradas na árvore combinada idênticas às do head anterior" _pmode; _pmode="$(. "${_lib}" >/dev/null 2>&1; onion_projection_mode "${_w}" 2>/dev/null || printf inpr)"
  if [ "${_pmode}" = postmerge ]; then
    # shellcheck disable=SC2086
    _pd="$(git -C "${_w}" -c core.quotepath=off diff --no-ext-diff --no-textconv --name-only "${_nmb}" "${_new}" -- ${_gen} 2>/dev/null)" \
      || { SKIP_DECISION="espera: não li se o head novo carrega projeção"; return 1; }
    [ -z "${_pd}" ] || { SKIP_DECISION="espera: regime postmerge e o head novo carrega projeção(ões): $(printf '%s\n' "${_pd}" | head -5 | paste -sd' ' -) — devolva a versão da main (pr-finalize faz)"; return 1; }
    _projmsg="regime postmerge: o PR não carrega projeção (o escritor pós-merge as escreve na main)"
  else
  _pd="$(git -C "${_w}" -c core.quotepath=off diff --no-ext-diff --no-textconv --name-only "${_old}" "${_new}" -- ${_gen} 2>/dev/null)" \
    || { SKIP_DECISION="espera: não comparei as projeções do head anterior com as do head novo"; return 1; }
  [ -z "${_pd}" ] || { SKIP_DECISION="espera: a regeneração na árvore combinada mudou projeção(ões) que o head anterior trazia: $(printf '%s\n' "${_pd}" | head -5 | paste -sd' ' -) — o CI nunca viu essa projeção"; return 1; }
  fi
  # (9) o head novo AINDA na ponta: o main pode ter andado entre o rebase e esta decisão, e aí o forge
  # rebasearia no merge — a combinação que o CI não viu, de novo. (A última leitura antes do merge cobre o
  # resto da janela; esta existe para o rastro no PR não anunciar um merge sem CI que não vai acontecer.)
  local _bh; _bh="$(_behind_base)" || { SKIP_DECISION="espera: não li a distância do head novo até a ponta de '${_BASE_REF}'"; return 1; }
  [ "${_bh}" -eq 0 ] || { SKIP_DECISION="espera: o main andou ${_bh} commit(s) depois do rebase — o head novo não está mais na ponta de '${_BASE_REF}'"; return 1; }
  local _m _k=0; _m="$(pr_mergeable)"
  while [ "${_m}" = UNKNOWN ] && [ "${_k}" -lt 6 ]; do sleep "${_POLL_SECS}"; _m="$(pr_mergeable)"; _k=$((_k+1)); done
  [ "${_m}" = MERGEABLE ] || { SKIP_DECISION="espera: o head novo está '${_m:-ilegível}', não MERGEABLE"; return 1; }
  SKIP_DECISION="SEM esperar o CI do head novo: rebase limpo, checks exigidos ($(printf '%s\n' "${_req}" | paste -sd, -)) verdes no head anterior ${_old:0:8}, o rebase não tocou arquivo do PR${_extra}, ${_projmsg}, sem alarme de main aberto"
  return 0
}
_mg="$(pr_mergeable)"
_n=0; while [ "$_mg" = UNKNOWN ] && [ "$_n" -lt 6 ]; do sleep "${_POLL_SECS}"; _mg="$(pr_mergeable)"; _n=$((_n+1)); done
# ONION_MERGE_REBASE_DONE: rebases que a SÉRIE já fez neste PR (o ops/merge-serial.sh (core-only) chama este
# script uma vez por rodada) — sem ele o limite valeria por chamada e o laço voltaria pela porta da série.
_rebases="${ONION_MERGE_REBASE_DONE:-0}"
case "${_rebases}" in ''|*[!0-9]*) die "ONION_MERGE_REBASE_DONE='${_rebases}' não é inteiro — não sei quantos rebases já houve" ;; esac
# ══ STRICT LOCAL: a base do PR tem de ser a PONTA da base (FASE 0 de D_POSTMERGE_PROJECTION_WRITER_2026_10) ══
# O ruleset do main tem strict_required_status_checks_policy: false (medido, ops/github-ruleset-main.json):
# o forge mergeia PR ATRÁS do main, e a árvore que entra é a COMBINADA, que o CI nunca viu. Foi assim que o
# backlog entrou com 479 itens e o cabeçalho de 478 (E_OBJECAO_PER_PR_GATE_BLIND_STRICT_FALSE,
# E_OBJECAO_INCIDENT_ACCUSES_MERGE_WITHOUT_CI). Ligar o strict no ruleset curaria o mesmo no forge, mas ele
# barra o PR atrás sem rebaseá-lo; aqui o PR atrás é REBASEADO pelo mesmo auto-rebase do CONFLICTING (o
# pr-finalize regenera as projeções na árvore combinada e as commita no head), e o head novo espera o CI,
# salvo a condição (8) do caminho rápido (projeções byte-idênticas às do head anterior).
# A leitura é do FORGE (compare <base>...<head>: behind_by = commits da base que o head não tem, isto é,
# merge-base(head, base) ≠ ponta da base): é a base que o forge vai usar no merge, não a minha cópia local.
# Ilegível ⇒ não mergeio: sem saber se a base é a ponta, o merge pode ser exatamente o do 478/479.
# a base é lida UMA vez, aqui fora: _behind_base roda em $(…), e o que ela atribuísse morreria no subshell
_BASE_REF="$(gh pr view "$PR" "${REPO_ARG[@]}" --json baseRefName --jq '.baseRefName' 2>/dev/null)"
if [ -n "${_ORG_OPTIN}" ]; then
  [ -n "${_BASE_REF}" ] && [ "${_BASE_REF}" = "${_ORG_OPTIN}" ] \
    || die "repo de organização com opt-in: o merge pela sessão vale só na base ${_ORG_OPTIN}, e o PR #${PR} mira '${_BASE_REF:-ilegível}' (produção e hotfix ficam com o dono). Nada foi feito."
  { [ "${CI_INOPERANTE}" -eq 0 ] && [ "${#DISPENSA[@]}" -eq 0 ] && [ "${ALLOW_DRAFT}" -eq 0 ]; } \
    || die "repo de organização com opt-in: sem --ci-inoperante, --dispensa e --allow-draft (CI fora do ar com o resíduo local como evidência é dispensa de CI, e ela é do maestro). Nada foi feito."
fi
_behind_base() { # imprime quantos commits a base tem que o head não tem; rc≠0 = não consegui medir
  local _slug="${OWNER_REPO:-}" _b; [ "${#REPO_ARG[@]}" -ge 2 ] && _slug="${REPO_ARG[1]}"
  [ -n "${_BASE_REF}" ] || return 1
  _b="$(gh api "repos/${_slug}/compare/${_BASE_REF}...${HEAD_SHA}" --jq '.behind_by' 2>/dev/null)" || return 1
  case "${_b}" in ''|*[!0-9]*) return 1 ;; esac
  printf '%s' "${_b}"
}
_behind="$(_behind_base)" \
  || die "não consegui medir se a base do PR #${PR} é a ponta de '${_BASE_REF:-?}' (compare do forge ilegível) — não mergeio sem saber: o ruleset tem strict=false, e um PR atrás entraria com a árvore combinada que o CI nunca viu"
[ "${_behind}" -gt 0 ] && say "PR #${PR} está ${_behind} commit(s) atrás de '${_BASE_REF}' — strict local: o merge exige a base na ponta (rebase antes)"
# PR atrás com --merge-commit: o rebase linearizaria o merge que É o conteúdo (o PR de update de adotante
# com onion/vendor). Recusa e diz o caminho; o CONFLICTING com --merge-commit segue como antes (declarado).
if [ "${_behind}" -gt 0 ] && [ "$_mg" != CONFLICTING ] && [ "${MERGE_COMMIT}" -eq 1 ]; then
  die "PR #${PR} está ${_behind} commit(s) atrás de '${_BASE_REF}' e o modo é --merge-commit — o auto-rebase linearizaria o merge da branch. Mergeie a base na branch à mão (git merge origin/${_BASE_REF}), espere o CI e rode de novo. Nada foi mergeado."
fi
_RB_REASON_TEXT=""
_RB_ENGINE_TEXT="O rebase rodou na worktree local da branch por \`ops/pr-finalize.sh --rebase --push\`, que resolve só conflito de projeção gerada (e, pelo driver das famílias, o acréscimo lado a lado de famílias da bancada) e regenera as projeções na árvore combinada."
_FOREIGN_RB=0
while [ "$_mg" = CONFLICTING ] || [ "${_behind}" -gt 0 ]; do
  # «pode rodar»: sem auto-rebase. O pedido só nasce na ponta; a autorização viva se GASTA e recusa (o sha mudaria)
  [ "${OT_REQUEST}" -eq 1 ] && die "o PR precisa de rebase antes do pedido: rode ops/pr-finalize.sh --rebase --push, espere o verde e peça de novo. Nada foi feito."
  if [ "${OT_LIVE}" -eq 1 ]; then
    _ot_engine consume --session "${_OT_SID}" --pr "${PR}" --outcome "refused: rebase needed" >/dev/null
    die "o PR precisa de rebase e o sha vai mudar: a autorização foi gasta; rebaseie, espere o verde e peça de novo. Nada foi mergeado."
  fi
  # merge alheio delegado: SEM CONFLITO é condição do selo, e o caminho delegado não reescreve a branch alheia
  [ "${DELEGATED_FOREIGN}" -eq 1 ] \
    && die "PR #${PR} está $([ "$_mg" = CONFLICTING ] && echo CONFLICTING || echo "${_behind} commit(s) atrás de '${_BASE_REF}'") — o merge alheio delegado (--foreign-repo) exige o PR sem conflito e na ponta da base, e não rebaseia a branch de outro repo. Rebaseie na sessão do repo, espere o CI e rode de novo. Nada foi mergeado."
  _rebases=$((_rebases+1))
  if [ "$_mg" = CONFLICTING ]; then
    _rb_state="CONFLICTING"
    _RB_REASON_TEXT="O PR estava CONFLICTING (o GitHub não dispara CI em PR em conflito)."
  else
    _rb_state="atrás de '${_BASE_REF}' (${_behind} commit(s), sem conflito)"
    _RB_REASON_TEXT="O PR estava ATRÁS de \`${_BASE_REF}\` (${_behind} commit(s)) sem conflito. O ruleset não exige branch atualizada (strict=false), então o merge entraria com uma árvore combinada que o CI nunca viu: strict local (FASE 0 de D_POSTMERGE_PROJECTION_WRITER_2026_10)."
  fi
  [ "$_rebases" -le "$_REBASE_MAX" ] \
    || die "PR #${PR} segue ${_rb_state} depois de ${_REBASE_MAX} rebase(s) automático(s) — algo volta a conflitar (ou o main não para de andar) a cada vez; não entro em laço. Investigue a branch '${HEAD_REF}' ou rode de novo com o main parado."
  # SAC-80: o rebase da branch reescreveria os commits que o .kg.yaml cita — e aí nem o --merge-commit
  # os salva (a citação passa a apontar para o commit velho, órfão). Conflito assim se resolve à mão.
  [ -z "${KG_BRANCH_SHAS}" ] \
    || die "PR #${PR} está ${_rb_state} e o .kg.yaml cita commit da própria branch ($(printf '%s' "${KG_BRANCH_SHAS}" | awk -F'\t' 'NF{printf "%s%s", (n++?" ":""), $1}')) — o auto-rebase reescreveria esses SHAs e a citação ficaria órfã (SAC-80). Resolva o conflito mergeando a base na branch, à mão, e rode de novo."
  _wt="$(_wt_of_branch "${HEAD_REF}")"
  if [ -z "$_wt" ] && [ "${_FOREIGN_REPO}" -eq 1 ]; then
    # o adotante não tem o motor: a mensagem diz o comando que ELE tem (o #230 do kg-ssot recebeu o do core)
    die "PR #${PR} está ${_rb_state} (o GitHub não dispara CI em PR em conflito, e não testa a árvore combinada de PR atrás) e a branch '${HEAD_REF}' não está em nenhuma worktree deste repo — não rebaseio às cegas. Este repo não tem ops/pr-finalize.sh; na worktree da branch: git fetch origin ${_BASE_REF} && git rebase origin/${_BASE_REF} — conflito só em ${_FOREIGN_PROJ// /, }: regenere (bash .claude/validation/kg-backlog-project.sh --write ; bash .claude/validation/kg-trace.sh . --emit-index > /tmp/idx.tsv && mv /tmp/idx.tsv docs/onion/kg-read-index.tsv, rc 3 = índice vazio só se a base também o tem vazio), git add, git rebase --continue; conflito em outro arquivo: resolva à mão. Depois rode o lint (bash .claude/validation/lint-artifacts.sh), git push --force-with-lease, e este comando de novo."
  fi
  [ -n "$_wt" ] \
    || die "PR #${PR} está ${_rb_state} (o GitHub não dispara CI em PR em conflito, e não testa a árvore combinada de PR atrás) e a branch '${HEAD_REF}' não está em nenhuma worktree deste repo — não rebaseio às cegas. Rode na worktree da branch: bash ops/pr-finalize.sh --rebase --push ; depois rode este comando de novo."
  _old_head="${HEAD_SHA}"
  _wt_before="$(git -C "$_wt" rev-parse HEAD 2>/dev/null)"
  if [ ! -f "${_wt}/ops/pr-finalize.sh" ]; then
    # (a) repo alheio: o rebase próprio do verificado (ver "AUTO-REBASE EM REPO ALHEIO", lá em cima)
    [ "${MERGE_COMMIT}" -eq 1 ] \
      && die "PR #${PR} está ${_rb_state}, o modo é --merge-commit e a worktree ${_wt} não tem ops/pr-finalize.sh — não rebaseio: o rebase linearizaria o merge que é o conteúdo da branch. Mergeie a base na branch à mão (git merge origin/${_BASE_REF}), espere o CI e rode de novo. Nada foi mergeado."
    _FOREIGN_RB=1
    # neutro: na recusa ele entra no rastro também, e não pode narrar o que não aconteceu
    _RB_ENGINE_TEXT="Caminho de repo alheio de \`ops/pr-merge-verified.sh\` (o repo não tem \`ops/pr-finalize.sh\`): só \`docs/backlog.md\` e \`docs/onion/kg-read-index.tsv\` se resolvem sozinhas, pelo gerador do próprio repo; qualquer outro conflito aborta com a branch no head anterior."
    say "PR #${PR} ${_rb_state} — auto-rebase ${_rebases}/${_REBASE_MAX} na worktree ${_wt} (repo sem ops/pr-finalize.sh: rebase próprio, só projeção conhecida se resolve)"
    if ! _foreign_rebase "${_wt}" "${_BASE_REF}" "${_old_head}"; then
      _rebase_trail "${_old_head}" "—" "${_FR_MSG}" "${_rebases}/${_REBASE_MAX}" "${_FR_OUTCOME:-recusado} — nada mudou na branch; resolver à mão" "${_FR_OUTCOME:-recusado}"
      die "auto-rebase RECUSADO (repo sem ops/pr-finalize.sh): ${_FR_MSG}. Nada foi mergeado."
    fi
    printf '%s' "${_FR_OUT}" | sed 's/^/  /'
    # o de sucesso sai do que a função DISSE que fez (o lint só é citado se rodou)
    _RB_ENGINE_TEXT="${_RB_ENGINE_TEXT} Nesta rodada: $(printf '%s' "${_FR_OUT}" | paste -sd ';' - | sed 's/;/; /g')."
    _rb_out="${_FR_OUT}"; _rb_rc=0
  else
  say "PR #${PR} ${_rb_state} — auto-rebase ${_rebases}/${_REBASE_MAX} na worktree ${_wt} (pr-finalize --rebase --push)"
  # o teto da espera pelo lease fica ABAIXO do timeout de quem chama (o merge-serial dá 1200 s ao verificado, e o
  # lease espera 1800 s por padrão): sem isto o timeout vencia antes e o adiamento virava "não sei" (revisão de 2026-11-22)
  # 1 espera só (SAC-625): a fila da carga, no caminho do merge, é da SÉRIE (ops/merge-serial.sh), fora do lock e do teto dela
  # SAC-649: fora da cabeça (rc 1 do head is), o rebase vai com o motivo, pelo ambiente (o pr-finalize DA BRANCH pode não
  # ter a flag --force-rebase); o pr-finalize que conhece a cabeça o registra, o antigo o ignora
  _rb_env=()
  if [ "${_PQ_ON}" = 1 ]; then
    timeout 120 bash "${_PQ}" head is "${PR}" >/dev/null 2>&1; _pq_is=$?
    if [ "${_pq_is}" -eq 1 ]; then
      _rb_env=("ONION_PR_FINALIZE_FORCE_REBASE=pr-merge-verified: auto-rebase de #${PR}, merge pedido fora da cabeça da fila (avisa, não barra)")
      say "⚠️  #${PR} não é a cabeça da fila — o auto-rebase segue com o motivo registrado (aviso, não trava)"
    fi
  fi
  _rb_out="$(cd "$_wt" && env "${_rb_env[@]}" ONION_LOAD_WAIT_MAX="${ONION_MERGE_LEASE_WAIT_MAX:-600}" ONION_LOAD_QUEUE_ROUNDS=1 bash ops/pr-finalize.sh --rebase --push 2>&1)"; _rb_rc=$?
  fi
  # ══ ADIADO PELA CARGA (defeito medido em 2026-11-21/22) ═══════════════════════════════════════════════════════
  # O pr-finalize pega a vaga do lease de carga depois do rebase LOCAL e antes do pré-voo, do lint e do push; quando o
  # lease recusa (teto estourado, vaga ocupada), nada foi enviado: a branch do PR segue no head de antes, e o
  # rebase local, se houve, fica na worktree para a próxima rodada. Até aqui esse rc caía no ramo abaixo e o script relatava
  # "conflito de FONTE", mandando resolver à mão um conflito que não existia. Contrato: rc 75 (EX_TEMPFAIL) do
  # pr-finalize. A worktree roda o pr-finalize DA BRANCH, que pode ser anterior ao rc 75: o motor antigo sai rc 1
  # com a linha `PR-FINALIZE: carga: … load-lease rc=4`, e ela vale igual. Sai rc 5, próprio, sem rastro no PR
  # (nada mudou nele). O lease que NÃO MEDIU (rc 2) também não é conflito de fonte: para nomeando o lease.
  if [ "$_rb_rc" -eq 75 ] || { [ "$_rb_rc" -eq 1 ] && LC_ALL=C grep -q '^PR-FINALIZE: carga: .*load-lease rc=4' <<< "$_rb_out"; }; then
    printf '✗ auto-rebase ADIADO PELA CARGA — o lease de carga não liberou a vaga do pr-finalize (pr-finalize rc=%s); nada foi enviado, a branch do PR segue no head de antes (o rebase local, se houve, fica na worktree) e NÃO é conflito de fonte. Rode de novo quando a carga cair (bash ops/load-lease.sh status); com o rebase local na worktree, a próxima rodada espera o CI do head novo. pr-finalize disse: %s\n' \
      "$_rb_rc" "$(printf '%s\n' "$_rb_out" | LC_ALL=C grep 'carga' | tail -1)"
    exit 5
  fi
  if [ "$_rb_rc" -eq 1 ] && LC_ALL=C grep -q '^PR-FINALIZE: carga: .*load-lease rc=2' <<< "$_rb_out"; then
    die "auto-rebase NÃO RODOU: o lease de carga não mediu (load-lease rc=2) — não é conflito de fonte; veja bash ops/load-lease.sh status na worktree ${_wt}. Nada foi mergeado."
  fi
  # o driver das famílias (SAC-146) RESOLVEU a fonte: a branch local ficou rebaseada, e o pr-finalize parou no
  # carimbo, porque o hash de código muda pelo contexto. Não é "conflito de FONTE", nem "nada mudou".
  _fam="$(LC_ALL=C grep -o 'conflito de famílias acrescentadas lado a lado resolvido em [^ ]*' <<< "$_rb_out" | sed 's/^.* resolvido em //' | sort -u | paste -sd, -)"
  if [ "$_rb_rc" -ne 0 ] && [ -n "${_fam}" ] && ! grep -q 'conflito REAL em ' <<< "$_rb_out"; then
    _rebase_trail "${_old_head}" "—" "famílias da bancada acrescentadas lado a lado: ${_fam} (resolvido pelo driver)" "${_rebases}/${_REBASE_MAX}" "PARADO — rebaseado só na worktree, NÃO enviado; o resíduo pede re-revisão" "parado: rebaseado só na worktree, o resíduo pede re-revisão"
    die "auto-rebase PARADO no carimbo do resíduo: o driver das famílias resolveu ${_fam}, a branch em ${_wt} está rebaseada e NÃO foi enviada, e o hash de código mudou pelo contexto — re-revise (reviewed_diff_sha256: pendente, com reviewed_head: <o commit que o refutador leu>) e rode bash ops/pr-finalize.sh --push lá. pr-finalize disse: $(printf '%s\n' "$_rb_out" | tail -2 | tr '\n' ' ')"
  fi
  # SAC-649: rc 77 é a recusa da cabeça da fila (a cabeça mudou entre a leitura daqui e a do pr-finalize), não conflito
  # e a recusa do PRÓPRIO pedido (o motivo não pôde ser registrado: estado da fila sem escrita) também não é conflito
  [ "$_rb_rc" -ne 0 ] && LC_ALL=C grep -q '^PR-FINALIZE: pr-queue recusou o pedido da cabeça' <<< "$_rb_out" \
    && die "auto-rebase NÃO RODOU: o registro do rebase fora da cabeça falhou (estado da fila sem escrita: bash ops/pr-queue.sh head) — não é conflito de fonte; nada mudou na branch. pr-finalize disse: $(LC_ALL=C grep 'pr-queue recusou' <<< "$_rb_out" | head -1)"
  [ "$_rb_rc" -eq 77 ] && die "auto-rebase RECUSADO pela cabeça da fila (pr-finalize rc 77) — não é conflito de fonte; nada mudou na branch. Veja bash ops/pr-queue.sh head e rode de novo. pr-finalize disse: $(printf '%s\n' "$_rb_out" | grep 'cabeça' | head -2 | tr '\n' ' ')"
  if [ "$_rb_rc" -ne 0 ]; then
    _real="$(grep -o 'conflito REAL em [^ ]*' <<< "$_rb_out" | head -1)"
    if [ -n "${_real}" ]; then _rb_outcome="recusado: conflito de fonte em ${_real#conflito REAL em }"
    else _rb_outcome="recusado: pr-finalize rc=${_rb_rc}"; fi
    _rebase_trail "${_old_head}" "—" "fonte: ${_real:-pr-finalize rc=${_rb_rc}}" "${_rebases}/${_REBASE_MAX}" "${_rb_outcome} — nada mudou na branch; resolver à mão" "${_rb_outcome}"
    die "auto-rebase RECUSADO (${_real:-rc=${_rb_rc}}) — conflito de FONTE não se resolve sozinho e não escondo conflito real; resolva à mão na worktree ${_wt}. pr-finalize disse: $(printf '%s\n' "$_rb_out" | tail -2 | tr '\n' ' ')"
  fi
  _new="$(git -C "$_wt" rev-parse HEAD 2>/dev/null)"
  # ══ A API DO PR ATRASA O PUSH (SAC-85, medido em 2026-10-09 no merge do #985) ══════════════════
  # O push da branch rebaseada já tinha chegado (remoto em 74f0441a), e a leitura do `headRefOid`,
  # feita logo depois, ainda devolveu o head VELHO (4f535a00). O script parou dizendo que "a branch
  # rebaseada não é a do PR" — diagnóstico errado: era só a API do PR que ainda não tinha refletido
  # o push. A cura separa as duas perguntas:
  #   · o FATO é o ref remoto da branch (`git ls-remote`), não a API do PR. Se ele é legível e NÃO é
  #     o HEAD da worktree, o push não chegou à branch do PR → paro na hora, sem esperar nada;
  #   · a API do PR é ESPERADA, com teto (ONION_MERGE_HEAD_SYNC_TRIES × ONION_MERGE_HEAD_SYNC_POLL),
  #     porque o `mergeable` e as runs lidas adiante dependem de o PR já enxergar o head novo.
  #     Teto vencido = paro e digo qual das duas coisas aconteceu, nunca sigo com o head velho.
  if [ -n "$_new" ]; then
    _ls="$(git -C "$_wt" ls-remote origin "refs/heads/${HEAD_REF}" 2>/dev/null)" || _ls=""
    _remote="${_ls%%[[:space:]]*}"
    [ -n "$_remote" ] && [ "$_remote" != "$_new" ] \
      && die "depois do auto-rebase a branch remota '${HEAD_REF}' está em ${_remote:0:8}, e o HEAD da worktree em ${_new:0:8} — o push não chegou à branch do PR; paro."
    _sync_max="${ONION_MERGE_HEAD_SYNC_TRIES:-24}"; _sync_poll="${ONION_MERGE_HEAD_SYNC_POLL:-5}"
    _s=0
    while :; do
      HEAD_SHA="$(gh pr view "$PR" "${REPO_ARG[@]}" --json headRefOid --jq '.headRefOid' 2>/dev/null)"
      [ "$HEAD_SHA" = "$_new" ] && break
      _s=$((_s+1))
      if [ "$_s" -ge "$_sync_max" ]; then
        [ -n "$_remote" ] \
          && die "depois do auto-rebase a branch remota já está em ${_new:0:8}, mas o PR #${PR} ainda mostra o head ${HEAD_SHA:0:8} após ${_sync_max} leituras — o GitHub não refletiu o push; rode este comando de novo em instantes."
        die "depois do auto-rebase o head do PR (${HEAD_SHA:0:8}) não virou o HEAD da worktree (${_new:0:8}) em ${_sync_max} leituras, e o ref remoto não foi legível — ou a branch rebaseada não é a do PR, ou o GitHub não refletiu o push; paro."
      fi
      sleep "${_sync_poll}"
    done
  else
    HEAD_SHA="$(gh pr view "$PR" "${REPO_ARG[@]}" --json headRefOid --jq '.headRefOid' 2>/dev/null)"
  fi
  # a causa vem do que o pr-finalize RESOLVEU (uma linha por projeção em conflito); sem nenhuma, o
  # rebase local foi limpo e quem disse CONFLICTING foi o forge — e isso também é dito, não inventado.
  _proj="$(LC_ALL=C grep -o 'conflito de projeção resolvido em [^ ]*' <<< "$_rb_out" | sed 's/^conflito de projeção resolvido em //' | LC_ALL=C sort -u | paste -sd, - | sed 's/,/, /g')"
  if [ -n "${_fam}" ]; then _causa="famílias da bancada acrescentadas lado a lado: ${_fam} (resolvido pelo driver)${_proj:+; projeção gerada: ${_proj}}"
  elif [ -n "${_proj}" ]; then _causa="projeção gerada: ${_proj}"
  elif [ "${_rb_state}" = CONFLICTING ]; then _causa="nenhum arquivo em conflito no rebase local (o forge marcou CONFLICTING)"
  else _causa="base atrás da ponta: ${_rb_state} — strict local"; fi
  # repo alheio: o caminho rápido lê o ruleset e a lib de projeções do CORE, que não descrevem o alvo — espera
  if [ "${_FOREIGN_RB}" -eq 1 ]; then
    SKIP_DECISION="espera: repo sem ops/pr-finalize.sh — o caminho rápido (merge sem o CI do head novo) não vale fora do core"
  elif _skip_ci_decide "${_old_head}" "${HEAD_SHA}" "${_wt}" "${_wt_before}"; then
    SKIP_CI=1; GATE_SHA="${_old_head}"
    say "decisão: merge ${SKIP_DECISION}"
    _rebase_trail "${_old_head}" "${HEAD_SHA}" "${_causa}" "${_rebases}/${_REBASE_MAX}" "rebaseado e enviado; merge ${SKIP_DECISION} (bypass do ruleset com --match-head-commit; rede: bancada completa no push ao main)"
    break
  fi
  say "decisão: ${SKIP_DECISION}"
  _rebase_trail "${_old_head}" "${HEAD_SHA}" "${_causa}" "${_rebases}/${_REBASE_MAX}" "rebaseado e enviado; o CI do head novo roda antes do merge (${SKIP_DECISION})"
  if [ "${NO_WAIT_AFTER_REBASE}" -eq 1 ]; then
    printf '↻ PR #%s rebaseado (%s → %s, %s/%s) — saio rc=4 SEM esperar o CI do head novo (--no-wait-after-rebase)\n' \
      "$PR" "${_old_head:0:8}" "${HEAD_SHA:0:8}" "${_rebases}" "${_REBASE_MAX}"
    exit 4
  fi
  _mg="$(pr_mergeable)"
  _n=0; while [ "$_mg" = UNKNOWN ] && [ "$_n" -lt 6 ]; do sleep "${_POLL_SECS}"; _mg="$(pr_mergeable)"; _n=$((_n+1)); done
  # o main pode ter andado DURANTE o rebase: relê a distância do head novo; ilegível ⇒ não mergeio
  _behind="$(_behind_base)" \
    || die "depois do auto-rebase não consegui medir se o head ${HEAD_SHA:0:8} está na ponta de '${_BASE_REF}' — não mergeio sem saber"
done
# ══ REPO SEM CI ≠ LEITURA QUE FALHOU ≠ JANELA PÓS-PUSH (SAC-302, medido 2x em 06-07/11) ══════════
# Num repo sem NENHUM workflow (o onion-bridge no PR #93, o adotante de consultoria no PR #2 dele), o
# script recusava por "ZERO check-runs" e o --ci-inoperante recusava dizendo "não consegui LER os runs",
# embora a leitura funcionasse: actions/runs e actions/workflows davam total_count 0. Zero runs foi lido
# como falha de leitura, e o adotante com a guarda de push na main ficou sem caminho de merge.
# A sonda separa os três estados pelo que MEDE: rc da API ≠ 0 (leitura falhou), total_count de workflows
# == 0 lido com sucesso (repo sem CI), e total_count > 0 (o CI existe; zero check-runs é a janela).
# Lida UMA vez e guardada: _WF_RC (rc da leitura), _WF_COUNT (inteiro ou vazio), _WF_MSG (o que o gh disse).
_WF_RC=""; _WF_COUNT=""; _WF_MSG=""
_ci_workflow_probe() {
  [ -n "${_WF_RC}" ] && return 0
  local _slug="${OWNER_REPO:-}" _e _o; [ "${#REPO_ARG[@]}" -ge 2 ] && _slug="${REPO_ARG[1]}"
  _e="$(mktemp)"
  _o="$(gh api "repos/${_slug}/actions/workflows?per_page=1" --jq '.total_count' 2>"${_e}")"; _WF_RC=$?
  _WF_MSG="$(head -c 300 "${_e}" | tr '\n' ' ')"; rm -f "${_e}"
  case "${_o}" in ''|*[!0-9]*) [ "${_WF_RC}" -eq 0 ] && { _WF_RC=97; _WF_MSG="total_count ilegível ('${_o}')"; } ;; *) _WF_COUNT="${_o}" ;; esac
  return 0
}
_NO_CI_SKIP_WAIT=0
if [ "$_rebases" -gt 0 ] && [ "${SKIP_CI}" -eq 0 ]; then
  _ci_workflow_probe
  if [ "${_WF_RC}" -eq 0 ] && [ "${_WF_COUNT}" -eq 0 ]; then
    _NO_CI_SKIP_WAIT=1
    say "auto-rebase feito — o repo NÃO tem workflow (total_count 0, lido): não há runs para esperar; o gate local julga o head ${HEAD_SHA:0:8} adiante"
  fi
fi
if [ "$_rebases" -gt 0 ] && [ "${SKIP_CI}" -eq 0 ] && [ "${_NO_CI_SKIP_WAIT}" -eq 0 ]; then
  say "auto-rebase feito — esperando as runs do head ${HEAD_SHA:0:8} NASCEREM e terminarem (prazo ${_WAIT_SECS}s)"
  _t0w="$(date +%s)"
  while :; do
    _runs="$(gh api "repos/${OWNER_REPO}/commits/${HEAD_SHA}/check-runs?per_page=100" \
      --jq '.check_runs[] | .name + "\t" + .status' 2>/dev/null)"
    if [ -n "$_runs" ] && printf '%s\n' "$_runs" | awk -F'\t' '$2!="completed"{exit 1}'; then break; fi
    [ $(( $(date +%s) - _t0w )) -ge "$_WAIT_SECS" ] \
      && die "as runs do head ${HEAD_SHA:0:8} não nasceram/terminaram em ${_WAIT_SECS}s depois do auto-rebase — rode este comando de novo quando o CI terminar."
    sleep "${_POLL_SECS}"
  done
fi
# ══ API DE CHECKS EM FALHA ≠ ZERO CHECK-RUNS ═════════════════════════════════════════════════
# Defeito medido em 2026-10-07 (sinal de um adotante): a API de check-runs do GitHub devolveu HTTP
# 500 para QUALQUER commit por ~7 minutos. Com `2>/dev/null` o erro virava saída vazia, e a saída
# vazia caía no ramo de ZERO check-runs, que mandava esperar os checks nascerem e oferecia o escape
# `--ci-inoperante`. A direção (não mergear) estava certa; o diagnóstico mandava esperar a coisa
# errada e apontava um escape que ali seria o erro. O rc do `gh api` é lido à parte, e o erro dele
# é dito pelo nome.
# ⚠️ UMA LINHA POR NOME, A MAIS RECENTE (medido no PR #1076, 2026-10-13): um 2º run do workflow no MESMO
# head (label posta/tirada, re-disparo) cria OUTRA suíte, e a API devolve as DUAS check-runs de mesmo nome
# mesmo sem `filter=all` — e o `statusCheckRollup` também. Sem dedupe, um veredito velho em falha bloquearia
# para sempre o verde novo, e dois verdes viravam "SUCCESS\nSUCCESS" ≠ SUCCESS. O id cresce no tempo, então
# o maior id do nome é o run vigente (o mesmo que o GitHub mostra no `gh pr checks`).
# (o _LATEST_PER_NAME_JQ mora lá em cima, junto da decisão de pular o CI, que também o usa)
# o head JULGADO: o do PR, ou — no merge sem o CI do head novo — o head ANTERIOR, cujo verde foi lido
GATE_SHA="${GATE_SHA:-${HEAD_SHA}}"
[ "${SKIP_CI}" -eq 1 ] && say "gates de checks ancorados no head ANTERIOR ${GATE_SHA:0:8} (o merge vai no head ${HEAD_SHA:0:8} por --match-head-commit)"
_cr_err="$(mktemp)"
head_runs="$(gh api "repos/${OWNER_REPO}/commits/${GATE_SHA}/check-runs?per_page=100" \
  --jq "${_LATEST_PER_NAME_JQ}" 2>"${_cr_err}")"
_cr_rc=$?
if [ "${_cr_rc}" -ne 0 ]; then
  _cr_http="$(grep -oE 'HTTP [0-9]{3}' "${_cr_err}" | head -1)"
  _cr_msg="$(head -c 300 "${_cr_err}" | tr '\n' ' ')"
  rm -f "${_cr_err}"
  # 5xx é a API fora (esperar resolve); 4xx é a LEITURA recusada (repo/sha/credencial — esperar não resolve)
  case "${_cr_http}" in
    "HTTP 4"*) _cr_acao="a leitura foi RECUSADA — confira repo, head e credencial do gh; esperar não resolve" ;;
    *)         _cr_acao="tente de novo quando a API voltar" ;;
  esac
  die "API de checks indisponível (${_cr_http:-rc=${_cr_rc}}) ao ler os check-runs do head ${HEAD_SHA:0:8} — não é janela pós-push nem CI morto; NÃO use --ci-inoperante. ${_cr_acao}. gh disse: ${_cr_msg}"
fi
rm -f "${_cr_err}"
# ── O GATE LOCAL, EXERCIDO (não citado) ─────────────────────────────────────────────────────────
# Um só corpo para os dois caminhos sem CI: o escape --ci-inoperante (CI morto) e o modo "repo sem CI"
# (SAC-302). $1 = raiz onde o gate roda, $2 = prefixo das recusas. Deixa em _GATE_DESC o que MEDIU.
# Ordem: o gate do Onion (.claude/validation/lint-artifacts.sh + lint-selftest.sh), que é o que o
# --ci-inoperante sempre rodou; sem ele, o gate que o REPO declara em ops/local-gate.sh (rc 0 = verde);
# sem nenhum dos dois, recusa: merge sem CI e sem gate é merge sem cobertura nenhuma.
# $3 = declared-first (o modo "repo sem CI" e, desde o SAC-1747, o CI morto do repo DERIVADO): o gate declarado vence o vendorizado. Medido no PR #2 do
# adotante de consultoria em 2026-11-07: a bancada VENDORIZADA dele aborta por arquivos que só o core tem,
# então um adotante sem CI recusava para sempre mesmo com a declaração do repo à mão. No CI morto
# (--ci-inoperante), quem decide é o _ci_dead_gate_mode: no core, na porta e no repo sem carimbo segue o gate do Onion.
_GATE_DESC=""
# (SAC-1747, pedido do maestro em 2026-12-31) O repo DERIVADO com o CI morto usa o gate que ele declara, versionado no
# head, e sem ele é recusado na hora: a bancada vendorizada pede peças que só o core tem (medido no onion-messaging em
# 2026-12-22: abortou depois de 3h40). Derivado = tem carimbo, o role não é source e não é porta. O core nunca é
# derivado, diga o carimbo o que disser: um PR daqui que trouxesse o carimbo e um gate vazio trocaria a bancada por ele.
_slug_of_url() { sed -E 's#^(git@[^:]+:|ssh://git@[^/]+/|https?://([^@/]+@)?[^/]+/)##; s#\.git$##; s#/+$##' <<< "$1" | tr '[:upper:]' '[:lower:]'; }
# (SAC-1747, achado da onion-vps-ops) O gate do CI morto julgava a pasta de onde foi chamado: do clone principal, na main,
# saía verde sobre a main e o registro dizia cobertura do PR. A árvore tem de ser a do repo do PR, no head dele, limpa.
_ci_dead_tree_ok() { # $1 = raiz; recusa (die) quando ela não é o PR
  local _r="$1" _want _have _h _dirty
  _want="${OWNER_REPO:-}"; [ "${#REPO_ARG[@]}" -ge 2 ] && _want="${REPO_ARG[1]}"
  _want="$(tr '[:upper:]' '[:lower:]' <<< "${_want}")"
  _have="$(_slug_of_url "$(git -C "${_r}" remote get-url origin 2>/dev/null)")"
  [ -n "${_want}" ] && [ "${_have}" = "${_want}" ] \
    || die "--ci-inoperante: a árvore ${_r} é de '${_have:-sem origin}', não de '${_want:-alvo não lido}' — o gate julgaria outro repo. Rode de dentro da worktree do PR."
  _h="$(git -C "${_r}" rev-parse HEAD 2>/dev/null)"
  [ -n "${_h}" ] && [ "${_h}" = "${HEAD_SHA}" ] \
    || die "--ci-inoperante: a árvore ${_r} está em ${_h:0:8}, e o head do PR é ${HEAD_SHA:0:8} — o gate julgaria outro código. Rode de dentro da worktree do PR, no head dele."
  _dirty="$(git -C "${_r}" status --porcelain --untracked-files=no 2>/dev/null)" \
    || die "--ci-inoperante: não consegui ler o estado da árvore ${_r}. Recusa."
  [ -z "${_dirty}" ] \
    || die "--ci-inoperante: a árvore ${_r} tem mudança rastreada fora de commit — o gate julgaria o que não está no PR."
}
_ci_dead_gate_mode() { # $1 = raiz → imprime declared-first no derivado; nada nos outros
  local _st="$1/.claude/.onion-version"
  [ -f "$1/ops/pr-finalize.sh" ] && return 0
  [ "$(_slug_of_url "$(git -C "$1" remote get-url origin 2>/dev/null)")" = "${_PMV_CORE_CONST}" ] && return 0
  [ -f "${_st}" ] || return 0
  grep -qE '^kind:[[:space:]]*door' "${_st}" && return 0
  [ "$(awk '/^role:/{print $2; exit}' "${_st}")" = "source" ] && return 0
  printf 'declared-first'
}
# O LOG INTEIRO DO GATE LOCAL (SAC-625): a recusa citava só a 1ª linha do sumário, e quem ia curar não via o resto.
# Agora a saída inteira do lint, da bancada e do gate declarado vai para um arquivo, e a recusa cita o caminho.
_GATE_LOG=""
_gate_log() { # $1 = rótulo, stdin = saída → anexa ao log da rodada (cria na 1ª vez); falha de E/S não muda o veredito
  [ -n "${_GATE_LOG}" ] || _GATE_LOG="$(mktemp "${TMPDIR:-/tmp}/pmv-gate-${PR:-x}-XXXXXX.log" 2>/dev/null)" || { _GATE_LOG=""; return 0; }
  { printf '══ %s ══\n' "$1"; cat; printf '\n'; } >> "${_GATE_LOG}" 2>/dev/null || true
}
_gate_cite() { [ -n "${_GATE_LOG}" ] && printf ' Log inteiro do gate local: %s' "${_GATE_LOG}"; }
_gate_touch() { # os arquivos do PR que decidem qual gate julga ou como ele julga, para o registro no PR
  grep -E '^(\.claude/validation/lint-artifacts\.sh|\.claude/validation/lint-selftest\.sh|ops/local-gate\.sh|\.claude/\.onion-version)$' <<< "${_PR_FILES}" | paste -sd' ' -
}
_run_local_gate() {
  local _root="$1" _px="$2" _lint_out _lint_rc _bench_out _bench_rc _bench_pass _g_out _g_rc _role _hint="" _declared=0
  if [ -f "${_root}/ops/local-gate.sh" ]; then
    # o porcelain da árvore não vê arquivo não rastreado: só o gate VERSIONADO no head julga, falte ou não a bancada
    if [ "${3:-}" = "declared-first" ]; then
      git -C "${_root}" ls-files --error-unmatch ops/local-gate.sh >/dev/null 2>&1 && _declared=1
    elif [ ! -f "${_root}/.claude/validation/lint-artifacts.sh" ] || [ ! -f "${_root}/.claude/validation/lint-selftest.sh" ]; then _declared=1; fi
  fi
  [ "${3:-}" = "declared-first" ] && _hint=" Se a bancada vendorizada não é satisfazível neste repo, ele declara o próprio gate em ops/local-gate.sh (rc 0 = verde), que vale antes do vendorizado neste modo; o registro no PR diz qual rodou."
  # (KG-vps-652) repo adotado sem gate declarado: a bancada vendorizada pede peças que só o core tem. Medido em 2026-12-24
  # no onion-construction: 567 s até a recusa. Recusa antes de rodar; o carimbo sem role vale como adotado, a mesma
  # leitura do onion-version.sh. Vale nos dois caminhos sem CI (SAC-1747). A porta (kind: door) é
  # projeção gerada, onde um gate declarado à mão se perderia: segue como era.
  if [ "${3:-}" = "declared-first" ] && [ "${_declared}" -eq 0 ] && [ -f "${_root}/.claude/.onion-version" ] \
     && ! grep -qE '^kind:[[:space:]]*door' "${_root}/.claude/.onion-version"; then
    _role="$(awk '/^role:/{print $2; exit}' "${_root}/.claude/.onion-version")"
    [ "${_role:-adopted}" = "source" ] \
      || die "${_px}: este repo é '${_role:-adopted}' (.claude/.onion-version) e não declara gate próprio; a bancada vendorizada do Onion pede peças que só o core tem, então nem a rodei. Declare o seu ops/local-gate.sh (rc 0 = verde), versionado no head do PR, e rode de novo."
  fi
  if [ "${_declared}" -eq 0 ] && [ -f "${_root}/.claude/validation/lint-artifacts.sh" ] && [ -f "${_root}/.claude/validation/lint-selftest.sh" ]; then
    say "    rodando o gate determinístico LOCAL em ${_root} (é ele que substitui o CI; não aceito número citado)"
    _lint_out="$(LC_ALL=C bash "${_root}/.claude/validation/lint-artifacts.sh" 2>&1)"; _lint_rc=$?
    _gate_log "lint-artifacts.sh rc=${_lint_rc}" <<< "${_lint_out}"
    grep -qF 'MORREU' <<< "${_lint_out}" \
      && die "${_px}: o lint MORREU antes do sumário — não pude julgar, logo não libero.$(_gate_cite)"
    [ "${_lint_rc}" -eq 0 ] \
      || die "${_px}: lint local rc=${_lint_rc} (há HARD). A cobertura que substituiria o CI está VERMELHA — recusa. $(printf '%s\n' "${_lint_out}" | grep -m1 'Violações HARD')$(_gate_cite)"
    _bench_out="$(LC_ALL=C bash "${_root}/.claude/validation/lint-selftest.sh" --jobs auto 2>&1)"; _bench_rc=$?
    _gate_log "lint-selftest.sh rc=${_bench_rc}" <<< "${_bench_out}"
    grep -qF 'ABORTOU' <<< "${_bench_out}" \
      && die "${_px}: a bancada ABORTOU antes da soma — o verde parcial não vale. Recusa.${_hint}$(_gate_cite)"
    [ "${_bench_rc}" -eq 0 ] \
      || die "${_px}: bancada local rc=${_bench_rc}. $(printf '%s\n' "${_bench_out}" | grep -m1 'Falharam')${_hint}$(_gate_cite)"
    # ⚠️ ÂNCORA NO SUMÁRIO, NÃO NA PRIMEIRA OCORRÊNCIA DA PALAVRA. A 1ª versão era
    # `awk '/Passaram/{print $3; exit}'` e casou o NOME DE UM CASO — existe um caso chamado
    # `selftest-lanes: (h) --jobs 2 agrega 2 workers ⇒ Passaram 2, exit 0`, que aparece na linha 61 de
    # uma corrida de 1516 linhas. O `exit` garantiu que o sumário real (linha 1516) nunca fosse lido, e
    # o registro do PR #881 saiu com `bancada (h) casos`. O VEREDITO estava certo (veio do rc), o
    # NÚMERO do rastro de auditoria estava errado — e rastro com número errado é a classe que este
    # script existe para combater. Ancorado na FORMA do sumário (`Passaram : <n>` no início da linha,
    # com dois-pontos) e tomando a ÚLTIMA ocorrência, que é a agregada.
    _bench_pass="$(printf '%s\n' "${_bench_out}" | awk '/^[[:space:]]*Passaram[[:space:]]*:[[:space:]]*[0-9]+[[:space:]]*$/{v=$3} END{print v}')"
    grep -qE '^[0-9]+$' <<< "${_bench_pass}" \
      || die "${_px}: não consegui LER a contagem da bancada do sumário (li '${_bench_pass}'). O veredito seria correto pelo rc, mas eu não registro no PR um número que não sei — e registro sem número não audita. Recusa."
    say "    ✓ gate local EXERCIDO: lint 0 HARD · bancada ${_bench_pass:-?} casos, 0 falhas"
    _GATE_DESC="lint 0 HARD · bancada ${_bench_pass} casos/0 falhas"
  elif [ "${_declared}" -eq 1 ]; then
    say "    rodando o gate DECLARADO pelo repo em ${_root} (ops/local-gate.sh)"
    _g_out="$(cd "${_root}" && LC_ALL=C bash ops/local-gate.sh 2>&1)"; _g_rc=$?
    _gate_log "ops/local-gate.sh rc=${_g_rc}" <<< "${_g_out}"
    [ "${_g_rc}" -eq 0 ] \
      || die "${_px}: o gate declarado do repo (ops/local-gate.sh) saiu rc=${_g_rc} — a cobertura que substituiria o CI está VERMELHA. Recusa. Última linha: $(printf '%s\n' "${_g_out}" | tail -1)$(_gate_cite)"
    say "    ✓ gate local EXERCIDO: ops/local-gate.sh rc 0"
    _GATE_DESC="gate declarado do repo (ops/local-gate.sh) rc 0"
  else
    die "${_px}: ${_root} não tem gate local — nem o do Onion (.claude/validation/lint-artifacts.sh + lint-selftest.sh) nem um declarado pelo repo (ops/local-gate.sh). Sem CI e sem gate não há cobertura nenhuma: recusa. Declare o gate do repo em ops/local-gate.sh (rc 0 = verde) e rode de novo."
  fi
}
# ══ ZERO CHECK-RUNS: janela pós-push, ou CI MORTO? ═══════════════════════════════════════════
# A v1 tratava os dois casos como um só e mandava esperar. Em 2026-09-28 o segundo aconteceu: o CI
# do repositório entrou em `startup_failure` em TODAS as branches (inclusive main), com zero jobs
# criados e runs não re-executáveis. Os checks NUNCA iam nascer, e a mensagem "espere" virou uma
# instrução impossível de cumprir — o gate deixou de ser guarda e passou a ser impasse.
# O escape `--ci-inoperante` existe para esse caso e SÓ para ele. Ele não acredita em quem o invoca:
#   (1) PROVA a inoperância lendo o FORGE — os runs recentes do repo têm de ser `startup_failure`.
#       Se houver run bem-sucedido recente, é janela pós-push e o escape RECUSA (espere, como antes).
#       Se existirem check-runs para o head, o caso é `--dispensa` nome-a-nome, não este.
#   (2) RODA o gate determinístico local AQUI DENTRO — lint (0 HARD) e bancada (0 falhas). Não aceita
#       número que eu diga: mede. É a diferença entre cobertura declarada e cobertura exercida, e é
#       a razão de este escape não ser um `--force` com nome bonito.
#   (3) Exige `--motivo` e REGISTRA no PR antes do merge, dizendo que a cobertura é LOCAL e que a
#       semântica e o CI não foram medidos.
if [ -z "$head_runs" ]; then
  # Os três estados (SAC-302): a sonda de workflows decide qual dos ramos abaixo vale.
  _ci_workflow_probe
  [ "${_WF_RC}" -eq 0 ] \
    || die "ZERO check-runs no head ${HEAD_SHA:0:8} e não consegui LER os workflows do repo (rc=${_WF_RC}: ${_WF_MSG}) — sem essa leitura não sei se é janela pós-push, CI morto ou repo sem CI. Recusa (fail-closed); tente de novo quando a API responder."
fi
if [ -z "$head_runs" ] && [ "${_WF_COUNT}" -eq 0 ]; then
  # ══ MODO DECLARADO "REPO SEM CI" ══════════════════════════════════════════════════════════════
  # O repo não tem workflow nenhum (lido, não suposto). Esperar checks seria esperar o que nunca nasce,
  # e o --ci-inoperante (que prova CI MORTO) não se aplica: não há CI para estar morto. O que substitui
  # o CI é o gate LOCAL do repo, exercido aqui, na árvore de onde o comando roda — e ela tem de ser o
  # repo do PR, no head do PR, sem mudança rastreada. O merge e o comentário no PR dizem que não havia CI.
  # NUNCA vale para o core: o core tem CI, e workflow "sumido" ali é defeito a investigar, não modo.
  _nc_slug="${OWNER_REPO:-}"; [ "${#REPO_ARG[@]}" -ge 2 ] && _nc_slug="${REPO_ARG[1]}"
  # (D_SERVICE_REPOS_OWNER_VPS_OPS_1120) o modo 'repo sem CI' no delegado só com o «pode rodar» (a palavra do maestro)
  [ "${DELEGATED_FOREIGN}" -eq 1 ] && { { [ "${OT_REQUEST}" -eq 0 ] && [ "${OT_USE}" -eq 0 ]; } || [ "${_DF_NONVENDOR}" != 1 ]; } \
    && die "o repo '${_nc_slug}' leu ZERO workflows: o merge alheio delegado (--foreign-repo) exige CI verde, e o modo 'repo sem CI' (gate local) fica com o maestro (ou, no repo de serviço que não vendoriza, com o «pode rodar» dele: --one-touch-request). Nada foi mergeado."
  _core_slug="$(_slug_of_url "$(git -C "${_SKIP_HERE}/.." remote get-url origin 2>/dev/null)")"
  _nc_target="$(tr '[:upper:]' '[:lower:]' <<< "${_nc_slug}")"
  _nc_core_die() { die "o repo '${_nc_slug}' leu ZERO workflows, e o modo 'repo sem CI' NUNCA vale para o core ($1; o core tem CI, e workflow sumido aqui é defeito a investigar, não modo). Recusa."; }
  [ -n "${_core_slug}" ] && [ "${_nc_target}" = "${_core_slug}" ] && _nc_core_die "o alvo é o repo de origem deste script"
  [ "${CI_INOPERANTE:-0}" -eq 1 ] && { say "ℹ️  --ci-inoperante não se aplica: o repo não tem CI para estar morto — segue o modo 'repo sem CI'"; CI_INOPERANTE=0; }
  say "⚠️  repo '${_nc_slug}' SEM workflow (actions/workflows total_count 0, lido) — modo declarado 'repo sem CI': o gate LOCAL substitui o CI"
  [ -n "${_top}" ] || die "modo 'repo sem CI': este comando não roda dentro de um clone — o gate local precisa da árvore do repo do PR. Rode a partir do clone de '${_nc_slug}', no head do PR."
  _nc_origin="$(_slug_of_url "$(git -C "${_top}" remote get-url origin 2>/dev/null)")"
  [ "${_nc_origin}" = "${_nc_target}" ] \
    || die "modo 'repo sem CI': a árvore ${_top} é de '${_nc_origin:-sem origin}', não de '${_nc_slug}' — o gate julgaria outro repo. Rode a partir do clone do repo do PR."
  [ -f "${_top}/ops/pr-finalize.sh" ] && _nc_core_die "a árvore do PR tem o motor do core, ops/pr-finalize.sh"
  _nc_head="$(git -C "${_top}" rev-parse HEAD 2>/dev/null)"
  [ "${_nc_head}" = "${HEAD_SHA}" ] \
    || die "modo 'repo sem CI': a árvore ${_top} está em ${_nc_head:0:8}, e o head do PR é ${HEAD_SHA:0:8} — o gate tem de rodar NO head do PR. Faça checkout da branch '${HEAD_REF}' atualizada (git fetch origin && git checkout ${HEAD_REF} && git pull --ff-only) e rode de novo."
  [ -z "$(git -C "${_top}" status --porcelain --untracked-files=no 2>/dev/null)" ] \
    || die "modo 'repo sem CI': a árvore ${_top} tem mudança rastreada não commitada — o gate julgaria o que NÃO está no PR. Limpe (commit ou stash) e rode de novo."
  # O estado "o CI existe e ainda não rodou" também lê zero: o PR que cria o 1º workflow não tem run, e a
  # API só lista o workflow depois dele. O head do PR, já provado limpo acima, desempata.
  _nc_wf="$(git -C "${_top}" ls-files -- ':(glob).github/workflows/*.yml' ':(glob).github/workflows/*.yaml' | head -3 | paste -sd' ' -)"
  [ -z "${_nc_wf}" ] \
    || die "modo 'repo sem CI': a API leu zero workflows, mas o head ${HEAD_SHA:0:8} traz ${_nc_wf} — o CI existe e ainda não rodou (o PR que cria o 1º workflow, ou as Actions desligadas no repo). Recusa: espere os checks nascerem; com as Actions desligadas, ligue-as ou tire o arquivo do PR."
  _run_local_gate "${_top}" "modo 'repo sem CI'" declared-first
  _nc_gate_touch="$(_gate_touch)"
  NO_CI_PROVADO="actions/workflows total_count 0 (lido) · ${_GATE_DESC} no head ${HEAD_SHA:0:8}${_nc_gate_touch:+ · ⚠️ o PR altera o próprio gate: ${_nc_gate_touch}}"
elif [ -z "$head_runs" ]; then
  if [ "${CI_INOPERANTE:-0}" -ne 1 ]; then
    die "ZERO check-runs registrados para o head ${HEAD_SHA:0:8} — provável janela pós-push; espere os checks nascerem (a corrida do #634). Se o CI do repositório estiver MORTO (startup_failure repo-wide, checks que nunca nascem), use --ci-inoperante --motivo \"…\": ele PROVA a inoperância no forge e RODA o gate local antes de deixar passar."
  fi
  say "⚠️  ZERO check-runs no head — avaliando o escape --ci-inoperante (que PROVA antes de permitir)"

  # (1) PROVA DE INOPERÂNCIA, lida do forge — nunca da minha afirmação.
  # ⚠️ O PREDICADO LÊ A SEQUÊNCIA NO TOPO, NÃO A JANELA — e a 1ª versão errava justamente isso.
  # Ela contava `success` em qualquer lugar dos últimos 12 runs e recusava se houvesse algum. Medido
  # em 2026-09-28: havia 2, de 26/09 23:32 e 23:46 — os ÚLTIMOS VERDES ANTES da quebra, com os 7
  # `startup_failure` todos DEPOIS. Ou seja, a guarda leu história antiga como prova de CI vivo e
  # recusou pelo motivo errado. (Errou para o lado seguro, e ainda assim errou — que é exatamente o
  # que a casa diz sobre falso negativo: mais seguro que o inverso, e ainda engana.)
  # A pergunta certa é "a sequência MAIS RECENTE é de falha?". `gh run list` devolve do mais novo para
  # o mais velho, então a resposta é o comprimento da RAJADA inicial de `startup_failure`.
  # rc e vazio são coisas diferentes (SAC-302): rc≠0 é a leitura que falhou; rc 0 e vazio é "nenhum run".
  _recentes="$(gh run list "${REPO_ARG[@]}" --limit 12 --json conclusion --jq '.[].conclusion' 2>/dev/null)"; _rl_rc=$?
  [ "${_rl_rc}" -eq 0 ] || die "--ci-inoperante: não consegui LER os runs recentes no forge (rc=${_rl_rc}) — sem essa leitura eu não afirmo que o CI está morto. Recusa (fail-closed)."
  [ -n "${_recentes}" ] || die "--ci-inoperante: o repo tem ${_WF_COUNT} workflow(s) e NENHUM run registrado (lido) — CI que nunca rodou não é CI morto por startup_failure; o escape exige a rajada. Recusa."
  _streak="$(printf '%s\n' "${_recentes}" | awk '$0!="startup_failure"{exit} {n++} END{print n+0}')"
  _topo="$(printf '%s\n' "${_recentes}" | head -1)"
  say "    forge: rajada inicial de ${_streak} startup_failure (run mais recente: ${_topo})"
  [ "${_topo}" = "startup_failure" ] \
    || die "--ci-inoperante: o run MAIS RECENTE é '${_topo}', não startup_failure — o CI está respondendo. Se os checks deste head só estão atrasados, espere; o escape não cobre impaciência."
  [ "${_streak}" -ge 3 ] \
    || die "--ci-inoperante: rajada de apenas ${_streak} startup_failure no topo (esperado >= 3). Uma ou duas falhas de startup podem ser transitórias — o escape exige padrão, não episódio."

  # (2) O GATE LOCAL É EXERCIDO AQUI, não citado. Sem isto o escape seria um --force com nome bonito.
  _ci_root="${REPO_ROOT:-$(git rev-parse --show-toplevel)}"
  _ci_dead_tree_ok "${_ci_root}"
  _run_local_gate "${_ci_root}" "--ci-inoperante" "$(_ci_dead_gate_mode "${_ci_root}")"
  _ci_dead_tree_ok "${_ci_root}"   # de novo: quem troca de ramo no meio, ou um gate que muda a árvore, julgou outro código
  _ci_touch="$(_gate_touch)"; _ci_loose="$(git -C "${_ci_root}" ls-files --others --exclude-standard | wc -l | tr -d ' ')"
  CI_INOPERANTE_PROVADO="rajada de ${_streak} startup_failure no topo do forge · ${_GATE_DESC} no head ${HEAD_SHA:0:8}${_ci_touch:+ · ⚠️ o PR altera o próprio gate: ${_ci_touch}}$([ "${_ci_loose}" = 0 ] || printf ' · %s arquivo(s) fora do git na árvore' "${_ci_loose}")"
else
printf '%s\n' "$head_runs" | awk -F'\t' '$2!="completed"{exit 1}' \
  || die "check-run do head ${HEAD_SHA:0:8} ainda não-completo — merge recusado (esperar não é opcional)"
fi
# ══ REVISÃO DESLIGADA ≠ REVISÃO APROVADA (2026-10-13, D_REVIEW_MODE_SWITCH_PADRAO_OFF) ══════════
# Com o interruptor (`vars.ONION_REVIEW_MODE`, padrão off), o `onion-review-verdict` sai VERDE quando
# a revisão foi desligada — e verde, sozinho, diria "aprovado". A distinção vem da ANOTAÇÃO-marca do
# check (`review-mode-decide.sh --print-marker`), lida aqui: desligada NÃO pede dispensa nem comenta,
# mas é DITA como "não medida", nunca como aprovação.
# ⚠️ E O DESLIGAMENTO NÃO APAGA UM ACHADO: se um run ANTERIOR do veredito NESTE MESMO head revisou e
# reprovou ("apontou N violação"), e o mais recente diz "desligada" (label review:ia removida depois,
# modo trocado para off), o achado continua de pé — o merge exige a mesma dispensa nomeada de sempre.
# Sem isto, tirar a label depois do parecer seria o jeito mudo de virar um vermelho em verde.
# Leitura que falha = recusa (fail-closed), como a dos check-runs acima.
_REVIEW_OFF=""; _REVIEW_PRIOR_REPROVOU=""
# _RV_STATE: none (nenhum veredito lido neste head) · success (o mais recente é verde) · other (não é verde: o caminho
# de sempre decide). _REVIEW_POS: a anotação da marca POSITIVA (o revisor rodou e aprovou), emitida pelo juiz da base.
_RV_STATE="none"; _REVIEW_POS=""; _POS_PROV=""
_rm_script="$(cd "$(dirname "${_PMV_SELF}")" && pwd)/review/review-mode-decide.sh"
if [ -n "$head_runs" ] && [ -f "${_rm_script}" ]; then
  _rm_marker="$(bash "${_rm_script}" --print-marker)"
  _rv_runs="$(gh api "repos/${OWNER_REPO}/commits/${GATE_SHA}/check-runs?check_name=onion-review-verdict&filter=all&per_page=100" \
    --jq '[.check_runs[]] | sort_by(.id) | reverse | .[] | "\(.id)\t\(.conclusion // "-")\t\(.app.slug // "-")\t\(.details_url // "-")"' 2>/dev/null)" \
    || die "não consegui LER o histórico do onion-review-verdict no head ${HEAD_SHA:0:8} — sem ele não sei se a revisão foi desligada ou se um achado anterior foi apagado. Tente de novo."
  _rv_first=1
  while IFS=$'\t' read -r _rv_id _rv_concl _rv_app _rv_url; do
    [ -n "${_rv_id}" ] || continue
    if [ "${_rv_first}" -eq 1 ]; then
      _rv_first=0
      [ "${_rv_concl}" = "success" ] || { _RV_STATE="other"; break; }   # o mais recente não é verde: o caminho de sempre decide
      _RV_STATE="success"
      _rv_ann="$(gh api "repos/${OWNER_REPO}/check-runs/${_rv_id}/annotations" --jq '.[].message' 2>/dev/null)" \
        || die "não consegui LER as anotações do onion-review-verdict (check-run ${_rv_id}) — não sei se o verde é aprovação ou desligamento."
      _REVIEW_OFF="$(LC_ALL=C grep -m1 -F -- "${_rm_marker}" <<< "${_rv_ann}" || true)"
      # marca vazia (juiz antigo, sem --print-reviewed-marker) nunca vira grep -F "" (que casaria tudo)
      _rm_pos="$(bash "${_rm_script}" --print-reviewed-marker 2>/dev/null)" || _rm_pos=""
      case "${_rm_pos}" in onion-review-*:) _REVIEW_POS="$(LC_ALL=C grep -m1 -F -- "${_rm_pos}" <<< "${_rv_ann}" || true)" ;; esac
      # PROVENIÊNCIA da marca positiva (4ª passada do refutador do #1652, Z1b): a anotação só vale vinda de uma check-run
      # do app github-actions cuja run é do .github/workflows/onion-review.yml. Check-run de MESMO NOME criada por outro
      # workflow, ou por outro app (um token com checks:write), escreve a anotação que quiser. Uma leitura só, da run
      # desta check-run (o run id sai do details_url), sem laço.
      if [ -n "${_REVIEW_POS}" ]; then
        _rv_rid="$(sed -nE 's#.*/actions/runs/([0-9]+)(/.*)?$#\1#p' <<< "${_rv_url:-}")"
        if [ "${_rv_app:-}" != "github-actions" ]; then _POS_PROV="a check-run é do app '${_rv_app:--}', não do github-actions"
        elif [ -z "${_rv_rid}" ]; then _POS_PROV="a check-run não aponta uma run de Actions (details_url '${_rv_url:--}')"
        else
          _rv_wf="$(gh api "repos/${OWNER_REPO}/actions/runs/${_rv_rid}" --jq '.path' 2>/dev/null)" || _rv_wf=""
          [ "${_rv_wf%%@*}" = ".github/workflows/onion-review.yml" ] \
            || _POS_PROV="a run ${_rv_rid} é do workflow '${_rv_wf:-ilegível}', não do .github/workflows/onion-review.yml"
        fi
        if [ -n "${_POS_PROV}" ]; then say "⚠️  marca positiva DESCARTADA: ${_POS_PROV}"; _REVIEW_POS=""; fi
      fi
      [ -n "${_REVIEW_OFF}" ] || break               # verde que não é desligamento: aprovação de verdade
      continue
    fi
    [ "${_rv_concl}" = "failure" ] || continue
    _rv_ann="$(gh api "repos/${OWNER_REPO}/check-runs/${_rv_id}/annotations" --jq '.[].message' 2>/dev/null)" \
      || die "não consegui LER as anotações do run anterior ${_rv_id} do onion-review-verdict — não sei se ele apontou violação."
    if LC_ALL=C grep -qE 'apontou [1-9]' <<< "${_rv_ann}"; then _REVIEW_PRIOR_REPROVOU="${_rv_id}"; break; fi
  done <<< "${_rv_runs}"
fi
if [ -n "${_REVIEW_PRIOR_REPROVOU}" ]; then
  _dispensado onion-review-verdict \
    || die "o onion-review-verdict mais recente diz revisão DESLIGADA, mas um run anterior NESTE head (check-run ${_REVIEW_PRIOR_REPROVOU}) REVISOU e APONTOU violação. Desligar depois não apaga o achado: corrija, ponha a label review:ia de volta, ou dispense nomeado (--dispensa onion-review-verdict --motivo \"<por que o achado não procede>\")."
  # entra na lista de falhos para a dispensa NÃO ser recusada como preventiva: o achado existe
  head_runs="${head_runs}"$'\n'"onion-review-verdict"$'\t'"completed"$'\t'"failure"
fi
# ══ FALLBACK DO REVISOR × GUARDA (2026-11-13, D_REVIEW_AUTO_WITH_FALLBACK_1113) ═══════════════════════
# Num PR que toca GUARDA, o verde do onion-review-verdict só vale como revisão com a MARCA POSITIVA
# (`onion-review-revisado:`, emitida pelo juiz lido da BASE quando o revisor rodou e o gate de achados aprovou, com o
# sha deste head). Qualquer outro verde é FALLBACK (2ª passada do refutador do #1652, B1): a marca de desligado (modo
# off, chave ausente, falta de crédito, action auto-pulada), verde sem marca nenhuma, ou nenhum veredito no head. E a
# marca NÃO vale quando o PR muda a maquinaria do revisor (_REVIEW_MACHINERY_RE): o workflow de um pull_request é o do
# HEAD, então um PR que o edita forja qualquer anotação.
# Em fallback, o que substitui o parecer do CI é o resíduo da REGRA 56 (PR aberto carrega RESÍDUO da passada
# adversarial) com Elenxo por refutador INDEPENDENTE: `elenxo: true` e `elenxo_isolado: true` (o campo do AUTOMATE do
# drive e do #1647), verdict aceito e o diff carimbado. Sem isso, recusa. PR que não toca guarda segue sem exigência.
# A lista de guardas é a do ops/review/guard-paths.sh (uma só, a mesma da regra do `auto`), lida pela API com o nome
# antigo do rename. Vale no CORE (a lista é dele); em repo alheio, dito e pulado. Veredito vermelho segue o caminho
# de sempre (dispensa nomeada). Leitura que falha = recusa (fail-closed): "não medi" não vira "não toca".
# TETO DECLARADO: `elenxo_isolado: true` é AUTO-ATESTADO no resíduo; o script exige a declaração, não a prova.
# A MAQUINARIA do revisor (3ª passada do refutador do #1652, N2): além do workflow e dos scripts do veredito, o que o CLI
# do revisor CARREGA do head do PR — os hooks e o settings que os registra (o próprio onion-review.yml o registra:
# "settings e 14 hooks presentes"), o CLAUDE.md, os agentes, as skills e o .mcp.json. Um hook do PR roda dentro do job
# e escreve a anotação que quiser. Medido sobre TODOS os arquivos do PR (nome antigo do rename incluso), não só a guarda.
# (3ª passada, X1) E o que os hooks EXECUTAM: o settings.json roda .claude/validation/*.sh no SessionStart e os hooks
# carregam .claude/utils/ — código assim reescreve o claude-execution-output.json no RUNNER_TEMP (fora da árvore, a
# guarda dirty-tree não vê) e forja 0 achados. Por isso .claude/validation/ e .claude/utils/ INTEIROS anulam a marca, e
# também .claude/rules/, .claude/commands/ e .claude/output-styles/ (o que o CLI carrega como instrução).
_REVIEW_MACHINERY_RE='^(\.github/workflows/|ops/review/|\.claude/validation/review-verdict\.sh$|\.claude/utils/forge/post-review-comment\.sh$|\.claude/hooks/|\.claude/settings[^/]*\.json$|(.*/)?CLAUDE(\.local)?\.md$|\.claude/agents/|\.claude/skills/|\.mcp\.json$|\.claude/validation/|\.claude/utils/|\.claude/rules/|\.claude/commands/|\.claude/output-styles/)'
_fallback_guard_gate() {
  # veredito VERMELHO (ou achado anterior apagado por desligamento): sem dispensa, o caminho de sempre recusa adiante.
  # COM a dispensa nomeada, num PR de guarda ela também exige o resíduo independente (3ª passada do refutador, N3):
  # dispensar o parecer do CI não pode ser mais barato do que não tê-lo.
  local _disp=""
  if [ -n "${_REVIEW_PRIOR_REPROVOU}" ] || [ "${_RV_STATE}" = "other" ]; then
    _dispensado onion-review-verdict || return 0
    _disp=1
  fi
  [ -f "${_rm_script}" ] || return 0
  local _here _slug _core _gh _grc=0 _gout
  _here="$(cd "$(dirname "${_PMV_SELF}")" && pwd)"
  _slug="${OWNER_REPO:-}"; [ "${#REPO_ARG[@]}" -ge 2 ] && _slug="${REPO_ARG[1]}"
  # sem --repo, o script roda contra o repo do checkout (o core); com --repo, só vale se for o próprio core
  _core="$(git -C "${_here}/.." remote get-url origin 2>/dev/null | sed -E 's#^(git@[^:]+:|ssh://git@[^/]+/|https?://([^@/]+@)?[^/]+/)##; s#\.git$##; s#/+$##' | tr '[:upper:]' '[:lower:]')"
  if [ "${#REPO_ARG[@]}" -ge 2 ] && [ "$(tr '[:upper:]' '[:lower:]' <<< "${REPO_ARG[1]}")" != "${_core:-?}" ]; then
    [ -n "${_REVIEW_OFF}" ] && say "ℹ️  revisão em fallback num repo alheio (${_slug}): a lista de guardas é do core, a exigência do resíduo independente não se aplica aqui."
    return 0
  fi
  _gh="${_here}/review/guard-paths.sh"
  [ -f "${_gh}" ] || die "não achei ${_gh}: sem a lista de guardas não sei se o PR #${PR} exige o resíduo independente. Nada foi mergeado."
  _gout="$(bash "${_gh}" --pr "${PR}" --repo "${_slug}" 2>&1)" || _grc=$?
  case "${_grc}" in
    1) [ -n "${_REVIEW_OFF}" ] && say "⊘ revisão em fallback e o PR não toca guarda: sem exigência extra (o gate determinístico cobre)."; return 0 ;;
    0) : ;;
    *) die "não medi se o PR #${PR} toca guarda (${_gout:0:200}). Nada foi mergeado." ;;
  esac
  local _mach _reason
  local _allf _arc=0
  _allf="$(bash "${_gh}" --pr "${PR}" --repo "${_slug}" --all 2>&1)" || _arc=$?
  [ "${_arc}" -eq 0 ] || die "não li todos os arquivos do PR #${PR} (${_allf:0:200}): sem eles não sei se o PR muda a maquinaria do revisor. Nada foi mergeado."
  _mach="$(LC_ALL=C grep -E "${_REVIEW_MACHINERY_RE}" <<< "${_allf}" | head -3 | paste -sd' ' -)"
  if [ -z "${_disp}" ] && [ -n "${_REVIEW_POS}" ] && [ -z "${_REVIEW_OFF}" ] && [ -z "${_mach}" ] && LC_ALL=C grep -qF -- "${GATE_SHA}" <<< "${_REVIEW_POS}"; then
    say "✓ PR de GUARDA revisado pelo CI: marca positiva do juiz da base no head ${GATE_SHA:0:8}"
    return 0
  fi
  if [ -n "${_disp}" ]; then _reason="o veredito do revisor não aprovou e foi DISPENSADO (a dispensa não substitui a revisão num PR de guarda)"
  elif [ -n "${_REVIEW_OFF}" ]; then _reason="o revisor do CI não julgou (${_REVIEW_OFF#*: })"
  elif [ -n "${_mach}" ]; then _reason="o PR muda a maquinaria do revisor (${_mach}), e a marca do CI não vale para quem a reescreve"
  elif [ "${_RV_STATE}" = "none" ]; then _reason="não li veredito do revisor neste head"
  elif [ -n "${_POS_PROV}" ]; then _reason="a marca positiva não vale: ${_POS_PROV}"
  else _reason="o veredito verde não traz a marca positiva do juiz da base para o head ${GATE_SHA:0:8}"; fi
  local _paths
  _paths="$(head -5 <<< "${_gout}" | paste -sd' ' -)"
  _isolated_residue_ok "${_slug}" "o PR #${PR} toca GUARDA (${_paths}) e ${_reason}: o merge exige o resíduo da REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial) com refutador independente (D_REVIEW_AUTO_WITH_FALLBACK_1113)"
  say "✓ PR de GUARDA sem revisão válida do CI (${_reason}): resíduo ${_IR_REL} com refutador independente (elenxo_isolado: true), verdict ${_IR_V}, diff ${_IR_H:0:12}"
}
_fallback_guard_gate
# ══ CONTA DO GITHUB TRAVADA POR COBRANÇA (SAC-1719, decisão 2A do maestro, 2026-12-30) ══════════════════════════════
# Sem crédito, o job nem começa e o check conclui em falha com UMA anotação, a frase abaixo. No core, isso ocupa o
# lugar do «CI verde» e de mais nada: segue se toda falha do head é essa, há pré-voo verde da árvore do head, o resíduo
# isolado vale para o código dele e o PR não toca o que pede a palavra do maestro (_word_only_hits). Quem julga é a cópia
# da ponta da main, nunca a do PR, e o lint roda aqui, na worktree da branch (o carimbo desconta as projeções). Job que
# rodou e reprovou traz outra anotação («Process completed…»): por isso a frase tem de ser a ÚNICA. O histórico do head
# conta (filter=all): a falha de verdade seguida de um re-disparo travado, ou pulado, continua barrando.
_BILLING_MSG='The job was not started because your account is locked due to a billing issue.'
_BILLING=""; _BILLING_WHY=""; _BILLING_STAMP=""; _BILLING_GUARD=""
_billing_ok() { [ -n "${_BILLING}" ] && grep -qxF -- "$1" <<< "${_BILLING}"; }
_billing_lock_gate() { # rc 0 = _BILLING traz os checks aceitos; rc 1 = _BILLING_WHY diz o que faltou
  local _core="${_PMV_CORE_SLUG}" _all _id _name _ann _names="" _out _rc=0 _w _rules _tip _f _n _pp
  [ "$(_slug_norm "${OWNER_REPO}")" = "${_core}" ] && { [ "${#REPO_ARG[@]}" -lt 2 ] || [ "$(_slug_norm "${REPO_ARG[1]}")" = "${_core}" ]; } \
    || { _BILLING_WHY="só vale no core"; return 1; }
  [ "${SKIP_CI}" -eq 0 ] || { _BILLING_WHY="o head julgado não é o do PR"; return 1; }
  # o que decide aqui é, byte a byte, o da ponta da main no remoto: o PR não traz o próprio juiz
  _tip="$(_pmv_main_tip)"
  [ -n "${_tip}" ] || { _BILLING_WHY="a ponta da main não se leu no remoto"; return 1; }
  for _f in ops/pr-merge-verified.sh ops/review/guard-paths.sh ops/testing/preflight-run.sh .claude/validation/onion-regen-lib.sh ops/github-ruleset-main.json; do
    _out="$(git --no-replace-objects -C "${_PMV_DIR}" rev-parse -q --verify "${_tip}:${_f}" 2>/dev/null)" && [ -n "${_out}" ] \
      && [ "$(git --no-replace-objects -C "${_PMV_DIR}" hash-object --no-filters -- "${_PMV_DIR}/${_f}" 2>/dev/null)" = "${_out}" ] \
      || { _BILLING_WHY="${_f} em ${_PMV_DIR} não é o da ponta da main ${_tip:0:12}, ou não o li (git fetch, e rode pela cópia da main)"; return 1; }
  done
  _all="$(gh api "repos/${_core}/commits/${HEAD_SHA}/check-runs?filter=all&per_page=100" \
    --jq '"total\t\(.total_count)", (.check_runs | group_by(.name)[] | select(max_by(.id).conclusion != "success") | .[] | select(.conclusion as $c | ["success","skipped","neutral"] | index($c) | not) | "\(.id)\t\(.name)")' 2>/dev/null)" \
    || { _BILLING_WHY="não li o histórico de checks do head"; return 1; }
  _out="$(sed -n 's/^total\t//p' <<< "${_all}")"
  [[ "${_out}" =~ ^[0-9]+$ ]] && [ "${_out}" -le 100 ] || { _BILLING_WHY="histórico de checks ilegível ou acima de 100 (${_out:-vazio})"; return 1; }
  while IFS=$'\t' read -r _id _name; do
    [ "${_id}" != total ] && [ -n "${_name}" ] || continue
    _ann="$(gh api "repos/${_core}/check-runs/${_id}/annotations?per_page=100" --paginate --jq '.[].message' 2>/dev/null)" \
      || { _BILLING_WHY="não li as anotações de ${_name} (check-run ${_id})"; return 1; }
    [ "$(sort -u <<< "${_ann}")" = "${_BILLING_MSG}" ] \
      || { _BILLING_WHY="${_name} (check-run ${_id}) não falhou só pela conta travada"; return 1; }
    _names="${_names}${_name}"$'\n'
  done <<< "${_all}"
  [ -n "${_names}" ] || { _BILLING_WHY="nenhuma falha com a anotação da conta travada"; return 1; }
  # (decisão do maestro, 2026-12-30, «Vale a de 29/11»: D_SESSION_AUTONOMY_GUARD_MERGE_1129) o PR de guarda passa, com as
  # exigências do _guard_pr_gate, que já rodou; só o da exceção espera a palavra dele. A lista de guardas entra no registro
  # e confere que os arquivos do PR se leram inteiros (rc 2 = não mediu)
  _out="$(bash "${_SKIP_HERE}/review/guard-paths.sh" --pr "${PR}" --repo "${_core}" 2>&1)" || _rc=$?
  [ "${_rc}" -le 1 ] || { _BILLING_WHY="não medi os arquivos do PR (guard-paths rc ${_rc}): ${_out:0:200}"; return 1; }
  _BILLING_GUARD="$(head -5 <<< "${_out}" | paste -sd' ' -)"
  _out="$(_word_only_hits)"
  [ -z "${_out}" ] || { _BILLING_WHY="o PR toca trava da exceção (${_out% }): com a conta travada este script não o mescla, nem com --maestro; ele se mescla pelo terminal do maestro"; return 1; }
  # o --admin contorna o ruleset inteiro: só com a regra dos checks sozinha nele, como no caminho sem o CI do head novo
  # 1ª linha: os tipos de regra; as outras: os checks exigidos, e cada um tem de existir no head (o que nunca nasceu não falhou)
  _rules="$(python3 -I -c 'import json,sys
r=json.load(open(sys.argv[1],encoding="utf-8"))["rules"]
print(",".join(x["type"] for x in r))
for x in r:
    for c in x.get("parameters",{}).get("required_status_checks",[]): print(c["context"])' "${_PMV_DIR}/ops/github-ruleset-main.json" 2>/dev/null)" || _rules=""
  [ "${_rules%%$'\n'*}" = required_status_checks ] || { _BILLING_WHY="o ruleset tem regra além dos checks, ou não o li (${_rules%%$'\n'*})"; return 1; }
  while IFS= read -r _n; do
    [ -n "${_n}" ] && grep -qxF -- "${_n}" <<< "$(cut -f1 <<< "${head_runs}")" \
      || { _BILLING_WHY="o check exigido ${_n:-(o ruleset não lista nenhum)} não existe no head"; return 1; }
  done <<< "$(sed 1d <<< "${_rules}")"
  # na worktree da branch, limpa (fora a telemetria dos hooks) e no head: o --stamped desconta o resíduo pelo nome da branch, e o lint lê o disco
  _w="$(_wt_of_branch "${HEAD_REF}")"
  [ -n "${_w}" ] || { _BILLING_WHY="sem worktree local da branch ${HEAD_REF}, onde o lint roda"; return 1; }
  [ "$(git -C "${_w}" rev-parse HEAD 2>/dev/null)" = "${HEAD_SHA}" ] || { _BILLING_WHY="a worktree ${_w} não está no head ${HEAD_SHA:0:8}"; return 1; }
  _out="$(git -C "${_w}" status --porcelain --untracked-files=normal -- . ':(exclude,glob).claude/*.jsonl' ':(exclude,glob)docs/onion/metrics/*.jsonl' 2>&1)" && [ -z "${_out}" ] \
    || { _BILLING_WHY="a worktree ${_w} não está limpa: ${_out:0:200}"; return 1; }
  # o pré-voo e o lint rodam com o Python da casa (os pinos do CI), não com o do PATH fixo deste script
  _pp="${HOME}/.venvs/onion-core/bin:"; [ -x "${_pp%:}/python3" ] || _pp=""
  _BILLING_STAMP="$(cd "${_w}" && PATH="${_pp}${PATH}" bash "${_SKIP_HERE}/testing/preflight-run.sh" --stamped "${HEAD_SHA}" 2>&1)" \
    || { _BILLING_WHY="sem pré-voo verde no head: ${_BILLING_STAMP:0:400}"; return 1; }
  [[ "${_BILLING_STAMP}" != *PARCIAL* ]] \
    || { _BILLING_WHY="o pré-voo do head é PARCIAL, e sem CI ninguém roda o resto: rode ONION_SELFTEST_FULL=1 bash ops/testing/preflight-run.sh na worktree da branch (${_BILLING_STAMP:0:300})"; return 1; }
  _isolated_residue_ok "${_core}" "conta do GitHub travada por cobrança: sem CI, o merge exige a leitura isolada"
  # a leitura vale para o código que entra: o hash do ops/pr-ready.sh (a mesma lib), medido no commit do head
  _out="$(cd "${_w}" && . "${_SKIP_HERE}/../.claude/validation/onion-regen-lib.sh" >/dev/null 2>&1 && onion_codehash_at "${_IR_REL}" "${HEAD_SHA}" "${HEAD_REF}" 2>/dev/null)" || _out=""
  [ -n "${_out}" ] && [ "${_out}" = "${_IR_CODE}" ] \
    || { _BILLING_WHY="o código do head não é o revisado, ou não medi (resíduo ${_IR_CODE:0:12}, head ${_out:0:12})"; return 1; }
  # as libs são as dos pinos? quem confere é o _pins_check do pré-voo; o --families-only passa por ele e não roda bancada.
  # Sem o arquivo de pinos, ou aninhado, ele sairia 0 sem medir
  _out="não há vendor/kg-ssot/tools/requirements.txt em ${_w}"
  [ -f "${_w}/vendor/kg-ssot/tools/requirements.txt" ] \
    && _out="$(cd "${_w}" && PATH="${_pp}${PATH}" env -u ONION_IN_PREFLIGHT bash "${_SKIP_HERE}/testing/preflight-run.sh" --families-only 2>&1)" \
    || { _BILLING_WHY="as libs do python3 não são as dos pinos, ou não medi: $(head -2 <<< "${_out}" | paste -sd' ' - | cut -c1-600)"; return 1; }
  # por último, que custa minutos: o carimbo desconta as projeções, e quem as confere no CI é o lint
  say "conta travada: rodando o lint em ${_w} (minutos)"
  _out="$(cd "${_w}" && PATH="${_pp}${PATH}" bash .claude/validation/lint-artifacts.sh 2>&1)" || { _BILLING_WHY="o lint reprovou em ${_w}: $(tail -4 <<< "${_out}" | paste -sd' ' -)"; return 1; }
  _BILLING="${_names%$'\n'}"
}
# Falhos do head, um por linha — e a dispensa é aplicada NOME A NOME, nunca em bloco.
_falhos="$(printf '%s\n' "$head_runs" | awk -F'\t' '$3=="failure"||$3=="cancelled"||$3=="timed_out"{print $1}')"
[ -n "${_falhos}" ] && [ "${#DISPENSA[@]}" -eq 0 ] && { _billing_lock_gate || true; }
_not_waived=""
while IFS= read -r _f; do
  [ -n "$_f" ] || continue
  _dispensado "$_f" || _billing_ok "$_f" || _not_waived="${_not_waived}${_f} "
done <<< "$_falhos"
[ -n "${_not_waived// /}" ] \
  && die "check-run do head ${HEAD_SHA:0:8} concluiu em falha e NÃO foi dispensado: ${_not_waived}— merge recusado${_BILLING_WHY:+ (caminho da conta travada: ${_BILLING_WHY})}"
# Dispensa PREVENTIVA é recusada: só se dispensa o que de fato está falhando agora.
for _d in "${DISPENSA[@]:-}"; do
  [ -n "$_d" ] || continue
  grep -qxF "$_d" <<< "$_falhos" \
    || die "'--dispensa ${_d}' recusada: esse check NÃO está falhando no head ${HEAD_SHA:0:8}. Dispensa preventiva é cheque em branco para a próxima vez que ele falhar."
done
if [ "${#DISPENSA[@]}" -gt 0 ]; then
  say "⚠️  check(s) DISPENSADO(S) por decisão humana: ${DISPENSA[*]}"
  say "    motivo: ${REASON}"
elif [ -n "${_BILLING}" ]; then
  say "⚠️  conta do GitHub travada por cobrança: nenhum check falho chegou a rodar ($(paste -sd' ' <<< "${_BILLING}")). Valem o lint e o pré-voo do head e o resíduo ${_IR_REL} (${_IR_V})"
else
  say "✓ check-runs ancorados no head ${HEAD_SHA:0:8}: todos completos, nenhum falho"
fi

if [ "${SKIP_CI}" -eq 1 ]; then
  # `gh pr checks` e o statusCheckRollup leem o head ATUAL do PR — o novo, ainda sem checks. Lê-los aqui
  # seria julgar o head errado; o ângulo ancorado por SHA (acima) é a leitura deste caminho.
  say "2º ângulo (gh pr checks) não lido: ele segue o head novo ${HEAD_SHA:0:8}, que não tem CI por desenho deste caminho"
  checks=""
else
checks="$(gh pr checks "$PR" "${REPO_ARG[@]}" 2>&1)"
GHRC=$?
[ -z "$checks" ] && die "não consegui ler os checks do PR #${PR} (saída vazia, rc=${GHRC})"
printf '%s\n' "$checks" | sed 's/^/  /'
printf '%s\n' "$checks" | awk '{print $2}' | grep -q pending && die "há check PENDENTE — merge recusado (esperar não é opcional)"
fi
# mesma leitura pelo 2º ângulo (`gh pr checks`), com a MESMA dispensa nome-a-nome
_f2="$(printf '%s\n' "$checks" | awk '$2=="fail"{print $1}')"
_n2=""
while IFS= read -r _f; do
  [ -n "$_f" ] || continue
  _dispensado "$_f" || _billing_ok "$_f" || _n2="${_n2}${_f} "
done <<< "$_f2"
[ -n "${_n2// /}" ] && die "há check FALHO não dispensado: ${_n2}— merge recusado"

if [ "${SKIP_CI}" -eq 1 ]; then
  verdict="$(awk -F'\t' '$1=="onion-review-verdict"{print toupper($3); exit}' <<< "${head_runs}")"
else
verdict="$(gh pr view "$PR" "${REPO_ARG[@]}" --json statusCheckRollup \
  --jq '[.statusCheckRollup[] | select(.name=="onion-review-verdict")] | sort_by(.startedAt // .completedAt // "") | last | select(. != null) | (.conclusion // .state)' 2>/dev/null)"
fi
if [ -z "$verdict" ]; then
  say "⚠️  sem linha 'onion-review-verdict' neste repo — a revisão adversarial NÃO foi medida aqui."
  say "    (repos sem o gate: o resíduo da REGRA 56 e a passada humana são a única cobertura)"
elif [ "$verdict" != "SUCCESS" ] && _dispensado onion-review-verdict; then
  say "⚠️  onion-review-verdict = ${verdict} — DISPENSADO por decisão humana, não aprovado."
  say "    O gate determinístico (lint + bancada) é a cobertura que sobra; a semântica NÃO foi medida."
elif [ "$verdict" != "SUCCESS" ] && _billing_ok onion-review-verdict; then
  say "⚠️  onion-review-verdict = ${verdict} pela conta travada: o revisor do CI não rodou; vale a leitura isolada do resíduo."
elif [ "$verdict" != "SUCCESS" ]; then
  die "onion-review-verdict = ${verdict} — o revisor NÃO aprovou (o 'pass' do onion-review é soft e não vale)"
elif [ -n "${_REVIEW_PRIOR_REPROVOU}" ]; then
  say "⚠️  onion-review-verdict = SUCCESS por DESLIGAMENTO, sobre um achado anterior neste head (check-run ${_REVIEW_PRIOR_REPROVOU}) — DISPENSADO por decisão humana, não aprovado."
elif [ -n "${_REVIEW_OFF}" ]; then
  say "⊘ onion-review-verdict = SUCCESS por revisão DESLIGADA, não por aprovação — a semântica NÃO foi medida; sem dispensa, por desenho (D_REVIEW_MODE_SWITCH_PADRAO_OFF)."
  say "    anotação: ${_REVIEW_OFF}"
else
  say "✓ onion-review-verdict = SUCCESS (fonte lida, não inferida)"
fi

# STRICT LOCAL, ÚLTIMA LEITURA (FASE 0 de D_POSTMERGE_PROJECTION_WRITER_2026_10): entre o auto-rebase (ou a
# 1ª leitura) e este ponto pode ter passado a espera inteira do CI — e o main anda nesse meio-tempo. O
# --match-head-commit amarra o HEAD, não a BASE: se a base andou, o forge rebasearia no merge e a árvore
# combinada seria de novo uma que o CI não viu. Relê ANTES de qualquer registro no PR (dispensa, CI morto).
_behind="$(_behind_base)" \
  || die "não consegui medir, logo antes do merge, se o head ${HEAD_SHA:0:8} está na ponta de '${_BASE_REF}' — não mergeio sem saber. Nada foi mergeado."
if [ "${_behind}" -gt 0 ]; then
  if [ "${NO_WAIT_AFTER_REBASE}" -eq 1 ]; then
    printf '↻ PR #%s: o main andou %s commit(s) depois da leitura (head %s) — saio rc=4 sem mergear: a série o traz de novo e o auto-rebase o põe na ponta\n' \
      "$PR" "${_behind}" "${HEAD_SHA:0:8}"
    exit 4
  fi
  die "o main andou ${_behind} commit(s) desde a leitura, e o head ${HEAD_SHA:0:8} não está mais na ponta de '${_BASE_REF}' — o merge entraria com a árvore combinada que o CI não viu (strict local). Nada foi mergeado; rode de novo (o auto-rebase o traz para a ponta)."
fi

# 3 — o RC do merge, que é o defeito de origem
# ESTRATÉGIA COM FALLBACK (defeito medido 2026-08-21, PR #645): --rebase falha em stack
# RE-APONTADA ("This branch can't be rebased") — o topo, cujo GitHub re-apontou p/ main após
# o merge da base. O helper conhece a stack (--keep-branch) mas cravava --rebase e recusava um
# merge legítimo (4/4 verdes, CLEAN). Agora: tenta --rebase; se a saída disser "can't be
# rebased", degrada p/ --squash com os MESMOS gates já validados (checks+veredito lidos acima).
# NÃO afrouxa nada: o squash só muda como o histórico entra, não SE os gates passaram.
# t0 — instante ANTES do merge. A âncora cobre só o "antes"; a janela âncora→merge é onde a
# corrida vive (outra pessoa, --auto, merge queue). Um mergedAt ANTERIOR a t0 nao pode ser deste
# run. Tolerancia de 300s para desvio de relogio entre esta maquina e o GitHub — e se a data nao
# for parseavel, FAIL-CLOSED (nao declaro o que nao consigo datar).
# ── REGISTRO DA DISPENSA — PRECONDIÇÃO DO MERGE, não cortesia ────────────────────────────
# A dispensa vive no PR, onde qualquer um a lê depois, e não no terminal de quem mergeou. Se o
# comentário não for postado, o merge NÃO acontece: uma dispensa que ninguém consegue auditar é
# indistinguível de um merge por fora do gate — que é exatamente o que este escape existe para
# evitar. O comentário nomeia O CHECK, o MOTIVO e o HEAD, porque "dispensei um check" sem dizer
# qual é a mesma classe de declaração vazia que este script inteiro combate.
# ── REGISTRO DO ESCAPE DE CI MORTO — mesma precondição do --dispensa, e pelo mesmo motivo ───────
# Um merge sem CI que não deixe rastro no PR é indistinguível de um merge por fora do gate. Aqui o
# registro carrega o que foi PROVADO (a leitura do forge) e o que foi EXERCIDO (o gate local), mais o
# que continua NÃO MEDIDO — o CI e a semântica. O corpo é CONTADO antes de postar, como no --dispensa:
# um `gh pr comment` bem-sucedido com corpo vazio é o modo-de-falha que custou o registro do #874.
if [ "${CI_INOPERANTE:-0}" -eq 1 ]; then
  [ -n "$(printf '%s' "${REASON}" | tr -d '[:space:]')" ] \
    || die "--ci-inoperante exige --motivo com conteúdo — merge sem CI e sem justificativa escrita não se audita."
  _reg_ci="$(printf '%s\n' \
    "## ⚠️ Merge SEM CI — escape \`--ci-inoperante\`" \
    "" \
    "O CI do repositório está inoperante e este merge passou por um escape **nomeado**, que" \
    "**provou** a inoperância e **exerceu** a cobertura local antes de permitir." \
    "" \
    "| | |" \
    "|---|---|" \
    "| head | \`${HEAD_SHA}\`" \
    "| provado no forge + exercido localmente | ${CI_INOPERANTE_PROVADO:-<não registrado>} |" \
    "| motivo | ${REASON} |" \
    "" \
    "**O que NÃO foi medido:** o CI (está morto) e a revisão semântica. A cobertura deste merge é o" \
    "gate local da tabela acima (${_GATE_DESC}), executado pelo próprio script nesta máquina, não citado" \
    "por quem mergeou." )"
  for _ex in "Merge SEM CI" "${REASON}"; do
    grep -qF -- "${_ex}" <<< "${_reg_ci}" \
      || die "o corpo do registro de CI-inoperante saiu INCOMPLETO (falta: ${_ex}) — merge abortado antes de postar."
  done
  gh pr comment "$PR" "${REPO_ARG[@]}" --body "$_reg_ci" >/dev/null 2>&1 \
    || die "não consegui REGISTRAR o escape de CI-inoperante no PR #${PR} — merge abortado. O registro é precondição."
  say "✓ escape de CI-inoperante registrado no PR #${PR}, antes do merge"
fi
# ── REGISTRO DO MODO "REPO SEM CI" (SAC-302) — a mesma precondição, pelo mesmo motivo ─────────────
# Merge sem CI tem de dizer, no PR, que não havia CI, e o que o substituiu. Não exige --motivo: o motivo
# é o FATO medido (zero workflows), e é ele que o registro carrega. Corpo contado antes de postar.
if [ -n "${NO_CI_PROVADO}" ] && [ "${OT_REQUEST}" -eq 0 ]; then   # o pedido não mergeia: o registro vai no --one-touch
  # (D_SERVICE_REPOS_OWNER_VPS_OPS_1120) no delegado com a palavra do maestro, o registro diz quem autorizou
  _nc_who=""; [ "${DELEGATED_FOREIGN}" -eq 1 ] && [ "${OT_LIVE}" -eq 1 ] \
    && _nc_who="**Quem autorizou:** a sessão do core, pelo caminho delegado (--foreign-repo), com o «pode rodar» do maestro (nível 1)."
  _reg_nc="$(printf '%s\n' \
    "## ⚠️ Merge SEM CI — o repositório não tem workflow" \
    "" \
    "Este repositório **não tem CI** (\`actions/workflows\` com \`total_count\` 0, lido no forge), e este" \
    "merge passou pelo modo declarado **repo sem CI** de \`ops/pr-merge-verified.sh\`, que **exerceu** o" \
    "gate local do repo no head do PR antes de permitir." \
    "" \
    "| | |" \
    "|---|---|" \
    "| head | \`${HEAD_SHA}\`" \
    "| medido no forge + exercido localmente | ${NO_CI_PROVADO} |" \
    "" \
    "**O que NÃO foi medido:** CI nenhum (não existe) e a revisão semântica. A cobertura deste merge é o" \
    "gate local, rodado pelo próprio script na árvore do PR, não citado por quem mergeou." \
    "${_nc_who}" )"
  for _ex in "Merge SEM CI" "não tem CI" "${HEAD_SHA}" "${_GATE_DESC}"; do
    grep -qF -- "${_ex}" <<< "${_reg_nc}" \
      || die "o corpo do registro de 'repo sem CI' saiu INCOMPLETO (falta: ${_ex}) — merge abortado antes de postar."
  done
  gh pr comment "$PR" "${REPO_ARG[@]}" --body "$_reg_nc" >/dev/null 2>&1 \
    || die "não consegui REGISTRAR o modo 'repo sem CI' no PR #${PR} — merge abortado. O registro é precondição."
  say "✓ modo 'repo sem CI' registrado no PR #${PR}, antes do merge"
fi

# ── REGISTRO DO MERGE COM A CONTA TRAVADA (SAC-1719) — a mesma precondição ──────────────────────
if [ -n "${_BILLING}" ] && [ "${OT_REQUEST}" -eq 0 ]; then
  _reg_bl="$(printf '%s\n' \
    "## ⚠️ Merge SEM CI: conta do GitHub travada por cobrança" "" \
    "| | |" "|---|---|" \
    "| head | \`${HEAD_SHA}\` |" \
    "| checks que não começaram (anotação lida em cada um) | $(paste -sd' ' <<< "${_BILLING}") |" \
    "| guarda tocada | ${_BILLING_GUARD:-nenhuma} |" \
    "| pré-voo | $(paste -sd' ' <<< "${_BILLING_STAMP}") |" \
    "| leitura isolada | \`${_IR_REL}\`, ${_IR_V}, diff \`${_IR_H}\`, código do head = revisado \`${_IR_CODE}\` |" \
    "| decisão | 2A e «Vale a de 29/11» do maestro, 2026-12-30 (SAC-1719, D_SESSION_AUTONOMY_GUARD_MERGE_1129) |" "" \
    "**O que NÃO foi medido:** o CI." )"
  for _ex in "conta do GitHub travada" "${HEAD_SHA}" "${_BILLING_STAMP%%$'\n'*}" "${_IR_REL}" "${_IR_H}" "${_IR_CODE}"; do
    [ -n "${_ex}" ] && grep -qF -- "${_ex}" <<< "${_reg_bl}" \
      || die "o corpo do registro da conta travada saiu INCOMPLETO (falta: ${_ex:-prova vazia}) — merge abortado antes de postar."
  done
  gh pr comment "$PR" "${REPO_ARG[@]}" --body "${_reg_bl}" >/dev/null 2>&1 \
    || die "não consegui REGISTRAR no PR #${PR} o merge com a conta travada — merge abortado. O registro é precondição."
  say "✓ merge com a conta travada registrado no PR #${PR}, antes do merge"
fi

if [ "${#DISPENSA[@]}" -gt 0 ]; then
  # A NOTA DE AUDITORIA NAO PODE AFIRMAR O QUE NAO MEDIU. Ate 2026-09-20 ela dizia, fixa, "o que
  # este check mediria NAO foi medido" — verdade enquanto o `onion-review-verdict` so reprovava
  # por ausencia de revisao. Com o gate de achados, existe o caso oposto: ele MEDIU e ACHOU, e
  # ali a frase antiga registraria mentira no rastro de auditoria. Achado por passada adversarial.
  # Deriva-se do `output` do proprio check; se nao der para ler, DECLARA que nao deu — nunca
  # escolhe um dos dois lados por conveniencia.
  _out_check="$(gh api "repos/${OWNER_REPO}/commits/${GATE_SHA}/check-runs?per_page=100" \
    --jq '.check_runs[] | select(.name=="onion-review-verdict") | ((.output.title // "") + " " + (.output.summary // ""))' 2>/dev/null || true)"
  if [ -n "${_REVIEW_PRIOR_REPROVOU}" ]; then
    _NOTA_DISPENSA="Um run anterior deste check **neste head** (check-run ${_REVIEW_PRIOR_REPROVOU}) **mediu e apontou**, e o mais recente diz revisão **desligada** — a dispensa afirma que o achado **não procede**; desligar não o apagou."
  elif LC_ALL=C grep -qiE 'apontou[^0-9]*[0-9]+|violaç|violac' <<< "${_out_check}"; then
    _NOTA_DISPENSA="Este check **mediu e apontou** — a dispensa afirma que o achado **não procede**, e o parecer está no comentário do PR para quem quiser conferir."
  elif [ -n "${_out_check}" ]; then
    _NOTA_DISPENSA="O que este check mediria **não foi medido**."
  else
    _NOTA_DISPENSA="Não consegui ler o \`output\` do check para dizer se ele mediu ou não — **a nota não afirma nenhum dos dois**; leia o check no PR."
  fi
  _reg="$(printf '%s\n' \
    "## ⚠️ Merge com check DISPENSADO" \
    "" \
    "Este PR foi mergeado por \`ops/pr-merge-verified.sh\` com dispensa **nomeada** de check." \
    "" \
    "| | |" \
    "|---|---|" \
    "| check(s) dispensado(s) | \`${DISPENSA[*]}\` |" \
    "| motivo | ${REASON} |" \
    "| head | \`${HEAD_SHA}\` |" \
    "" \
    "Os demais checks do head passaram — a dispensa é **nome a nome**, e qualquer outro check falho teria recusado o merge. ${_NOTA_DISPENSA}" )"
  # ── O CORPO É CONTADO, NUNCA PRESUMIDO (defeito medido 2026-09-25, PR #874) ────────────
  # A v1 montava o corpo com `printf '%s\n' \\` — dois contra-barras. O primeiro escapava o
  # segundo, então o `printf` recebia UM argumento (o contra-barra literal) e a linha TERMINAVA
  # ali; as linhas seguintes viraram um comando novo, que o bash tentou EXECUTAR
  # (`## ⚠️ Merge com check DISPENSADO: command not found`). Resultado: o `gh pr comment`
  # postou `\` e saiu 0 — o `die` nunca disparou, o script disse "✓ dispensa registrada", e o
  # registro que ele mesmo chama de *precondição de auditoria* não registrou NADA.
  # É a classe que mais mordeu esta casa: o rc do comando é DECLARAÇÃO sobre si; verificar é
  # CONTAR o que ele produziu. Então: o corpo tem de conter o cabeçalho, o nome de cada check
  # dispensado e o motivo — senão não se posta, e não se mergeia.
  # ⚠️ DUAS CORREÇÕES DE UMA PASSADA ADVERSARIAL, ambas medidas (2026-09-25):
  #
  # (i) NADA DE `printf | grep -q` AQUI. Sob `pipefail`, `grep -q` casa no começo e SAI; o `printf`
  #     morre com SIGPIPE e o pipeline devolve 141, que esta guarda leria como "corpo INCOMPLETO" —
  #     recusando um corpo que CONTÉM o termo. Medido com um `--motivo` de 70 KB: 10 de 12 execuções
  #     falharam espuriamente (`rc=141`, `contem=SIM`). É a classe já curada em 489 sítios desta casa
  #     ([[pipefail-epipe-early-closer-class]]), reintroduzida por mim no gate de MERGE — e eu não
  #     tinha caso de bancada nesse tamanho. `<<<` não tem escritor para morrer.
  #
  # (ii) O MOTIVO TEM DE TER CONTEÚDO. `--motivo ""` já era barrado no parse, mas `--motivo " "`
  #      passava, e aí `grep -qF -- " "` casa com qualquer corpo: o elemento que existe para garantir
  #      que a dispensa diga POR QUÊ media zero. Registro cuja justificativa é um espaço não se audita
  #      melhor do que registro nenhum.
  if [ -z "$(printf '%s' "${REASON}" | tr -d '[:space:]')" ]; then
    die "--motivo está em branco (só espaços) — merge abortado. A dispensa precisa dizer POR QUÊ; um motivo vazio faz a própria verificação do registro passar a medir nada."
  fi
  for _exigido in "## ⚠️ Merge com check DISPENSADO" "${DISPENSA[*]}" "${REASON}"; do
    grep -qF -- "$_exigido" <<< "$_reg" \
      || die "o corpo do registro de dispensa saiu INCOMPLETO (falta: ${_exigido}) — merge abortado antes de postar. Registro que não carrega o motivo não se audita, e um \`gh pr comment\` bem-sucedido com corpo vazio é o modo-de-falha que este check existe para barrar."
  done
  gh pr comment "$PR" "${REPO_ARG[@]}" --body "$_reg" >/dev/null 2>&1 \
    || die "não consegui REGISTRAR a dispensa no PR #${PR} — merge abortado. O registro é precondição: dispensa que só existe no meu terminal não se audita."
  say "✓ dispensa registrada no PR #${PR} (comentário), antes do merge"
fi

# ── MERGE INTERNO NA BRANCH × MODO DE MERGE (SAC-76, 2026-10-08) ─────────────────────────────────
# Rebase e squash linearizam um merge que a branch do PR carrega. Quando esse merge É o conteúdo (o
# PR de update de um adotante, que mergeia `onion/vendor`), linearizar destrói a ancestralidade e o
# próximo update conflita em falso. Sem --merge-commit, AVISO — nunca troco o modo em silêncio: uma
# branch com main mergeada por cima (stack, "update branch") também tem merge interno e pode querer
# rebase. Os pais são lidos do FORGE; se a leitura falhar, digo que não sei, e não aviso nada falso.
if [ "${MERGE_COMMIT}" -eq 0 ]; then
  _slug="${OWNER_REPO:-}"; [ "${#REPO_ARG[@]}" -ge 2 ] && _slug="${REPO_ARG[1]}"
  if [ -n "${_slug}" ] && _pais="$(gh api "repos/${_slug}/pulls/${PR}/commits?per_page=100" --jq '.[] | (.parents | length)' 2>/dev/null)"; then
    if grep -qx '[2-9]' <<< "${_pais}"; then
      say "⚠️  a branch do PR carrega commit de MERGE, e este run vai linearizar (--rebase/--squash)."
      say "⚠️  se o merge é o conteúdo (ex.: PR de update de adotante com onion/vendor), interrompa e"
      say "⚠️  rode de novo com --merge-commit — senão a ancestralidade se perde e o próximo update conflita."
    fi
  else
    say "ℹ️  não li os pais dos commits do PR — não sei se a branch carrega merge interno (aviso desligado)."
  fi
fi

t0="$(date -u +%s)"
# HEAD AMARRADO EM TODO CAMINHO (TOCTOU curado em 2026-10-27, caso da curadoria nos PRs #117/#118 de
# 2026-10-26): os gates julgam os check-runs do HEAD_SHA lido (a cura do #634), mas até aqui só o caminho
# sem o CI do head novo passava `--match-head-commit`. Nos outros (rebase, squash, --merge-commit), um
# push que caísse entre a leitura do CI e o merge fazia o forge mergear um head que ninguém julgou — a
# curadoria teve de conferir à mão que o CI era do head novo. Agora o forge SEMPRE recebe o head julgado
# (depois de um auto-rebase, é o head novo cujo CI se esperou, ou o anterior cujo verde vale no caminho
# rápido) e recusa se ele andou; a recusa é lida pelo ESTADO e pelo head relido adiante, nunca pela prosa.
# O bypass do ruleset (--admin) fica SÓ no caminho sem o CI do head novo e no da conta travada (SAC-1719): nos demais o ruleset vale.
[ -n "${HEAD_SHA}" ] || die "não tenho o head julgado (HEAD_SHA vazio) logo antes do merge — sem ele o forge não pode amarrar o merge ao head que o CI julgou. Nada foi mergeado."
JUDGED_HEAD="${HEAD_SHA}"
# «pode rodar»: o PEDIDO nasce aqui, depois de TODOS os gates (CI verde no head julgado), no lugar do merge
if [ "${OT_REQUEST}" -eq 1 ]; then
  _o="$(_ot_engine request $(_ot_target_args) --run "$([ -n "${NO_CI_PROVADO}" ] && printf 'cd %q && ' "${_top}")bash $(printf '%q' "${_PMV_DIR}/ops/pr-merge-verified.sh") ${PR}$([ "${#REPO_ARG[@]}" -ge 2 ] && printf ' --repo %s' "${REPO_ARG[1]}")$([ "${DELEGATED_FOREIGN}" -eq 1 ] && printf ' --foreign-repo')$([ "${MERGE_COMMIT}" -eq 1 ] && printf ' --merge-commit')$([ "${#DEL[@]}" -eq 0 ] && printf ' --keep-branch')$([ -n "${ASSERT_ANCESTOR}" ] && printf ' --assert-ancestor %q' "${ASSERT_ANCESTOR}") --one-touch")" \
    || die "não gravei o pedido: ${_o#✗ } Nada foi feito."
  printf '%s\n' "${_o}"; exit 0
fi
# a autorização viva se GASTA no livro do executor ANTES do merge; o head julgado tem de ser o sha autorizado
if [ "${OT_LIVE}" -eq 1 ]; then
  _o="$(_ot_engine verify $(_ot_target_args))"; _rc=$?
  if [ "${_rc}" -ne 0 ] && [ "${_rc}" -ne 4 ]; then
    _ot_engine consume --session "${_OT_SID}" --pr "${PR}" --outcome "refused: changed before merge" >/dev/null
    die "${_o#✗ } Nada foi mergeado."
  fi
  _o="$(_ot_engine consume --session "${_OT_SID}" --pr "${PR}" --outcome used)" || die "«pode rodar»: ${_o#✗ } Nada foi mergeado."
  say "${_o}"
fi
# o merge de guarda pela sessão sem a palavra deixa o registro ANTES do merge (precondição; ver _autonomous_guard_record)
[ "${OT_LIVE}" -eq 1 ] || _autonomous_guard_record "${JUDGED_HEAD}"
if [ -n "${_ORG_OPTIN}" ]; then
  [ -z "${NO_CI_PROVADO}" ] \
    || die "repo de organização com opt-in: o merge pela sessão exige o CI do próprio repo verde; o modo «repo sem CI» (gate local) não vale aqui. Nada foi mergeado."
  _org_b="$(printf '%s\n' '<!-- onion-org-optin-merge -->' "## 🧾 Merge pela sessão em repo de organização (opt-in, base ${_ORG_OPTIN})" "" \
    "| PR | #${PR} |" "|---|---|" "| head julgado | \`${JUDGED_HEAD}\` |" "| base | ${_BASE_REF} |" "| decisão | D_SESSION_AUTONOMY_GUARD_MERGE_1129 |")"
  grep -qF -- "${JUDGED_HEAD}" <<< "${_org_b}" || die "o registro do merge de organização saiu incompleto. Nada foi mergeado."
  gh pr comment "$PR" "${REPO_ARG[@]}" --body "${_org_b}" >/dev/null 2>&1 \
    || die "não consegui REGISTRAR no PR #${PR} o merge de organização: o registro é precondição. Nada foi mergeado."
  say "✓ registro do merge de organização no PR #${PR}, antes do merge"
fi
MERGE_EXTRA=(--match-head-commit "${JUDGED_HEAD}")
{ [ "${SKIP_CI}" -eq 1 ] || [ -n "${_BILLING}" ]; } && MERGE_EXTRA=(--admin --match-head-commit "${JUDGED_HEAD}")
# o forge recusou e o head do PR já não é o julgado: um push caiu entre o julgamento e o merge.
# Lido pelo headRefOid (dado), não pela mensagem do forge. Ilegível = não afirmo que mudou.
_head_moved_die() {
  local _now
  _now="$(gh pr view "$PR" "${REPO_ARG[@]}" --json headRefOid --jq '.headRefOid' 2>/dev/null)" || return 0
  [ -n "${_now}" ] && [ "${_now}" != "${JUDGED_HEAD}" ] || return 0
  die "o head mudou depois do julgamento (${JUDGED_HEAD:0:8} → ${_now:0:8}); rode de novo. O forge recusou o merge (--match-head-commit) e nada foi mergeado: o head ${_now:0:8} não teve o CI julgado. Saída do gh: $(printf '%s' "$merge_out" | tail -1 | cut -c1-200)"
}
if [ "${MERGE_COMMIT}" -eq 1 ]; then
  say "modo: --merge-commit (gh pr merge --merge) — mesmos gates, só muda como o histórico entra"
  merge_out="$(gh pr merge "$PR" "${REPO_ARG[@]}" --merge "${MERGE_EXTRA[@]}" "${DEL[@]}" 2>&1)"; rc=$?
else
  merge_out="$(gh pr merge "$PR" "${REPO_ARG[@]}" --rebase "${MERGE_EXTRA[@]}" "${DEL[@]}" 2>&1)"; rc=$?
fi
if [ "$rc" -ne 0 ] && [ "${MERGE_COMMIT}" -eq 0 ]; then
  if grep -qi "can't be rebased\|cannot be rebased" <<< "$merge_out"; then
    say "⚠️  --rebase recusado (stack re-apontada); degradando p/ --squash com os mesmos gates"
    merge_out="$(gh pr merge "$PR" "${REPO_ARG[@]}" --squash "${MERGE_EXTRA[@]}" "${DEL[@]}" 2>&1)"; rc=$?
  fi
fi
# o forge RECUSOU o merge sem o CI do head novo (bypass negado, head andou): não é falha do PR — é voltar
# a ESPERAR. Na série, rc 4 (o CI do head novo é esperado fora do lock); direto, para dizendo o que fazer.
if [ "$rc" -ne 0 ] && [ "${SKIP_CI}" -eq 1 ]; then
  case "$(pr_state)" in
    MERGED\|*) : ;;   # mergeou e falhou depois (limpeza): o bloco abaixo prova pelo estado
    *)
      # na série (rc 4) o head que andou também volta à fila e é re-julgado; direto, a recusa diz qual foi
      if [ "${NO_WAIT_AFTER_REBASE}" -eq 1 ]; then
        printf '↻ PR #%s: o forge RECUSOU o merge sem o CI do head novo (%s) — saio rc=4: o head julgado era %s; o CI do head atual é esperado e o merge volta pelo caminho de sempre\n' \
          "$PR" "$(printf '%s' "$merge_out" | tail -1 | cut -c1-200)" "${HEAD_SHA:0:8}"
        exit 4
      fi
      _head_moved_die
      die "o forge RECUSOU o merge sem o CI do head novo ($(printf '%s' "$merge_out" | tail -1 | cut -c1-200)) — nada foi mergeado. Espere o CI do head ${HEAD_SHA:0:8} e rode de novo (ou use --wait-ci-after-rebase)." ;;
  esac
fi
# ── rc != 0 NÃO É, SOZINHO, "não mergeou" (defeito medido 2026-09-07, PR #814) ─────────
# A v1 morria aqui e NUNCA chegava ao passo 4 — a prova pelo ESTADO. Resultado: no merge do
# #814 o `gh` mergeou, apagou a branch e SÓ ENTÃO falhou (`could not determine current branch`,
# HEAD destacado); o script declarou "NÃO declaro merge" para um merge que aconteceu. Falso
# NEGATIVO é mais seguro que o inverso, mas ainda engana: a sessão seguinte tenta re-mergear.
# A cura é a própria filosofia do script — o sucesso é afirmado pelo ESTADO, nunca pelo comando;
# então o FRACASSO também não pode ser afirmado pelo comando sem consultar o estado.
# Isto NÃO afrouxa a guarda: só um estado MERGED **que não existia antes** conta como sucesso,
# e o passo 4 continua sendo quem declara. O que muda é a via do meio, que faltava:
#   não mergeou → die  ·  mergeou e limpou → sucesso  ·  mergeou, limpeza falhou → sucesso + aviso
if [ "$rc" -ne 0 ]; then
  state_after="$(pr_state)"
  # Vazio NAO e "nao mergeou": e "nao consegui ler". Direcao segura e a mesma (die), mas a
  # MENSAGEM tem de dizer qual das duas — afirmar estado='' e inventar um estado que ninguem leu,
  # que e a reincidencia do defeito do #623 documentado acima, so que com o sinal invertido.
  [ -z "$state_after" ] && die "gh pr merge saiu com rc=${rc} e eu NÃO CONSEGUI LER o estado do PR depois (gh falhou?) — não declaro nem merge nem não-merge. Saída do gh: $(printf '%s' "$merge_out" | tail -1)"
  # não mergeou e o head já não é o julgado: a recusa do --match-head-commit, nomeada antes de qualquer
  # leitura da prosa do gh (que muda de versão para versão)
  case "$state_after" in MERGED\|*) : ;; *) _head_moved_die ;; esac
  # O `gh` dizendo que o PR JÁ estava mergeado nunca pode virar sucesso deste run — barra antes
  # de qualquer aritmética de data, e sem depender de relógio nenhum.
  if grep -qi "already been merged\|not mergeable" <<< "$merge_out"; then
    die "gh pr merge saiu com rc=${rc} dizendo que o PR já estava mergeado/não-mergeável — o merge NÃO foi deste run. Saída: $(printf '%s' "$merge_out" | tail -1)"
  fi
  case "$state_after" in
    MERGED\|null|MERGED\|"")
      die "gh pr merge saiu com rc=${rc} e o estado diz MERGED com mergedAt nulo — inconsistente, não declaro. Saída: $(printf '%s' "$merge_out" | tail -1)" ;;
    MERGED\|*)
      _ma="${state_after#*|}"
      _mts="$(date -u -d "${_ma}" +%s 2>/dev/null || true)"
      [ -z "${_mts}" ] && die "o PR está MERGED (mergedAt=${_ma}) mas não consegui DATAR esse carimbo — não atribuo a este run sem poder compará-lo com t0"
      if [ "${_mts}" -lt $(( t0 - 300 )) ]; then
        die "o PR está MERGED, mas mergedAt=${_ma} é ANTERIOR ao início deste merge — o merge foi de outra execução/pessoa (corrida ou --auto). NÃO declaro merge que não foi meu"
      fi
      say "⚠️  o \`gh pr merge\` saiu com rc=${rc}, MAS o merge ACONTECEU (mergedAt=${_ma}, posterior a t0)."
      say "⚠️  o que falhou foi um passo PÓS-merge (tipicamente apagar a branch LOCAL: presa numa worktree, ou é a atual)."
      say "⚠️  saída do gh: $(printf '%s' "$merge_out" | tail -1)"
      if [ -n "${HEAD_REF}" ]; then
        # o gh apaga a local ANTES da remota: falhou na local, a remota nem foi tentada. Três estados, não dois:
        # rc 0 achou, rc 2 (--exit-code) não achou, outro rc = não li (e "não li" não é "já não existe")
        git ls-remote --exit-code origin "refs/heads/${HEAD_REF}" >/dev/null 2>&1; _lsr=$?
        case "${_lsr}" in
          0) say "⚠️  a branch remota SOBROU. Apague com:  git push origin --delete ${HEAD_REF}" ;;
          2) say "✓  a branch remota ${HEAD_REF} já não existe — nada a limpar." ;;
          *) say "⚠️  não li a branch remota (git ls-remote rc=${_lsr}); confira e, se sobrou:  git push origin --delete ${HEAD_REF}" ;;
        esac
        # (2026-11-21) a branch LOCAL que sobrou e a worktree que a prende, lidas do git (dado), não da prosa do gh
        # só quando o checkout de onde rodo É o repo do PR (o alvo dito pelo --repo, senão pelo GH_REPO, igual ao origin
        # daqui; sem nenhum dos dois o gh resolveu pelo próprio checkout): em outro clone uma branch homônima não tem nada a
        # ver com o PR, e o comando sugerido seria destrutivo lá (revisão isolada, A3 e a reconferência)
        _pmv_local_is_target=1; _pmv_t="${GH_REPO:-}"; [ "${#REPO_ARG[@]}" -ge 2 ] && _pmv_t="${REPO_ARG[1]}"
        [ -n "${_pmv_t}" ] && [ "$(_slug_norm "${_pmv_t}")" != "$(_slug_norm "$(git remote get-url origin 2>/dev/null)")" ] && _pmv_local_is_target=0
        if [ "${_pmv_local_is_target}" -eq 1 ] && git show-ref --verify --quiet "refs/heads/${HEAD_REF}" 2>/dev/null; then
          _pmv_branch_wt="$(git worktree list --porcelain 2>/dev/null | awk -v b="branch refs/heads/${HEAD_REF}" '/^worktree /{w=substr($0,10)} $0==b{print w; exit}')"
          if [ -n "${_pmv_branch_wt}" ]; then
            say "⚠️  a branch local ${HEAD_REF} ficou, presa na worktree ${_pmv_branch_wt}. O merge vale; limpe depois, quando ela não estiver mais em uso:"
            say "⚠️     git worktree remove ${_pmv_branch_wt} && git branch -D ${HEAD_REF}"
          else
            say "⚠️  a branch local ${HEAD_REF} ficou. O merge vale; limpe depois:  git branch -D ${HEAD_REF}"
          fi
        fi
      else
        say "⚠️  não li o headRefName; confira a branch remota à mão: git ls-remote origin"
      fi
      ;;
    *)
      die "gh pr merge saiu com rc=${rc} e o PR NÃO está MERGED (estado lido='${state_after%%|*}') — NÃO declaro merge (foi assim que o #618 'mergeou' sem mergear). Saída: $(printf '%s' "$merge_out" | tail -1)" ;;
  esac
fi

# 4 — prova independente: o ESTADO, não o comando
state="$(pr_state)"
# ASSIMETRIA CURADA (Elenxo 2026-09-07, risco 6): o bloco de rc!=0 acima matava em `MERGED|""`
# (mergedAt string VAZIA) e este aqui não tinha o padrão — `MERGED|` cairia em `MERGED|*` e
# declararia SUCESSO com mergedAt vazio. Apertar um lado e deixar o outro frouxo é como o
# defeito volta pela porta que ninguém olhou. E estado ILEGÍVEL (gh mudo) não é "não mergeou":
# é "não sei", e aqui isso também tem de matar, com a mensagem dizendo qual dos dois.
[ -z "$state" ] && die "o merge retornou 0 mas eu NÃO CONSEGUI LER o estado do PR (gh falhou?) — não declaro o que não li"
case "$state" in
  MERGED\|null|MERGED\|)
    die "estado diz MERGED mas mergedAt é nulo/vazio — inconsistente, não declaro" ;;
  MERGED\|*)
    printf '✓ PR #%s MERGED — provado pelo ESTADO (mergedAt=%s)\n' "$PR" "${state#*|}"
    # SAC-649: o merge PROVADO da cabeça a limpa; o de outro PR avisa que a cabeça marcada vai precisar de rebase. Cortesia:
    # nunca muda o rc do merge
    [ "${_PQ_ON:-0}" = 1 ] && { timeout 60 bash "${_PQ}" head post-merge "${PR}" 2>&1 | sed 's/^/  /' || true; }
    [ -n "${NO_CI_PROVADO}" ] && printf '  ⚠️  merge SEM CI (o repo não tem workflow): %s\n' "${NO_CI_PROVADO}"
    # ANCESTRALIDADE PEDIDA (--assert-ancestor): o merge está provado; aqui confiro o que o modo de
    # merge prometia. Falha = rc 3 (distinto do 1 de "não mergeou"), nomeando a ref e a base.
    if [ -n "${ASSERT_ANCESTOR}" ]; then
      _base="$(gh pr view "$PR" "${REPO_ARG[@]}" --json baseRefName --jq '.baseRefName' 2>/dev/null)"
      if [ -z "${_base}" ] || ! git fetch -q origin "${_base}" 2>/dev/null; then
        printf '✗ merge PROVADO, mas não consegui ler a base (%s) para conferir a ancestralidade de %s — NÃO afirmo que ela vale\n' "${_base:-?}" "${ASSERT_ANCESTOR}"; exit 3
      fi
      if git merge-base --is-ancestor "${ASSERT_ANCESTOR}" FETCH_HEAD 2>/dev/null; then
        say "✓ ${ASSERT_ANCESTOR} é ancestral de origin/${_base} — a ancestralidade se manteve"
      else
        printf '✗ merge PROVADO, mas %s NÃO é ancestral de origin/%s — o próximo update vai conflitar em falso (o PR entrou linearizado?)\n' "${ASSERT_ANCESTOR}" "${_base}"; exit 3
      fi
    fi
    _kg_guard_post
    # SUPERAÇÃO (2026-08-26): o sync de main vive AQUI DENTRO — estruturalmente inacessível
    # sem o merge provado pelo estado. Cura o erro que me deixou em main após um merge RECUSADO
    # (o `checkout main` encadeado, não condicionado). Agora "não consigo" repetir, nem esquecendo.
    #
    # MAS NÃO MATA (Elenxo 2026-09-07, risco 5): o `die` aqui fazia o script sair rc=1 DEPOIS do
    # `✓ MERGED` — e `git checkout main` falha quando `main` está tomada por OUTRO worktree, que é
    # exatamente a família de cenário que gerou o #814. Um rc≠0 após um merge PROVADO é o falso
    # negativo que este PR inteiro existe para matar; reintroduzi-lo pelo sync seria circular.
    # O rc deste script responde pelo MERGE, que é o trabalho dele; sincronizar `main` é cortesia.
    # SEMPRE (SAC-143, 2026-10-15): a worktree que tem `main` em uso — o checkout principal, de onde o harness lê os
    # hooks — sobe por fast-forward. Sem isto, hook mergeado não valia na sessão (36 commits atrás, medido). É a
    # mesma cortesia do --sync: nunca muda o rc do merge.
    [ -f "$(dirname "${_PMV_SELF}")/sync-main-worktree.sh" ] && say "$(bash "$(dirname "${_PMV_SELF}")/sync-main-worktree.sh")"
    if [ "${DO_SYNC:-0}" = 1 ]; then
      say "sync: merge provado — checkout main + pull"
      if git checkout main -q && git pull --ff-only origin main -q; then
        say "main sincronizada: $(git rev-parse --short HEAD)"
      else
        say "⚠️  o merge está PROVADO, mas o sync de main falhou (main tomada por outro worktree?)."
        say "⚠️  isto NÃO invalida o merge e NÃO muda o rc. Sincronize à mão quando puder:"
        say "⚠️     git checkout main && git pull --ff-only origin main"
      fi
    fi
    ;;
  *)            die "o merge retornou 0 mas o estado do PR é '${state%%|*}' — declaração ≠ verificação" ;;
esac
