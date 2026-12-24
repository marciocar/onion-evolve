#!/usr/bin/env bash
# kg-radar.sh — radar determinístico do Knowledge Graph SDAAL (motor soberano do core).
#
# Uso: bash .claude/validation/kg-radar.sh <arquivo.kg.yaml> [<modo>...]  (modos COMPÕEM: `--integrity --schema` roda os dois e reprova se qualquer um reprovar)\n       modos: --parity-tsv|--radar|--state|--reconcile|--integrity|--domain|--provenance|--freshness|--freshness-tsv|--open-tsv|--weights-tsv|--status-tsv|--schema|--triples|--validade
#      (sem flag = radar + state + reconcile + integrity + domain + provenance + freshness + schema)
#
# Doutrina: docs/knowledge-base/concepts/knowledge-graph-sdaal.md
#   RADAR           = atenção — peso do nó × centralidade (grau).
#                     peso = impact(1-5) × confidence(0-1) × fator de status
#                     fator: open=1.0 · confirmed=1.0 · drifted=1.3 (SOBE — mediu e divergiu)
#                            unverifiable=1.0 · refuted=0 · superseded=0.2 · done=0.1
#   ESTADO          = a FILA DE ABERTOS — o que segue `open` neste grafo, por atenção.
#                     É o irmão do RADAR, pedido em 2026-07-16 e construído em 2026-08-06.
#                     POR QUE NÃO É REDUNDANTE COM O RADAR (medido antes de escrever): das 79
#                     `question` abertas nos grafos ativos, só 21 (26%) aparecem no top-10 do
#                     --radar; 58 (73%) são INVISÍVEIS hoje. Nos dois maiores grafos ativos,
#                     1 de 16 e 1 de 13. A fórmula de atenção favorece nó `confirmed` bem
#                     conectado, e afunda justamente o que ainda está aberto.
#                     POR QUE MODO, E NÃO SCRIPT NOVO: um `kg-state.sh` seria o TERCEIRO parser
#                     de YAML do repo, e kg-view.sh:17-31 já escreveu essa dívida em letra
#                     grande ("DOIS PARSERS, DUAS VERDADES… mentira com cara de relatório").
#                     POR QUE UM GRAFO POR VEZ: a fila cross-grafo nasce MURO — 319 dos 571
#                     nós `open` do corpus vivem num único arquivo de reconciliação, que
#                     sessão nenhuma abre. Por grafo: mediana 4, e o top-7 cobre 100% de 37
#                     dos 43 grafos com aberto (86%).
#   RECONCILIAÇÃO   = arestas REFUTES/SUPERSEDES (as auto-correções explícitas do grafo)
#   INTEGRIDADE     = ids duplicados · aresta para nó inexistente · nó órfão (grau 0) ·
#                     contradição (REFUTES entrando em nó que segue confirmed/open) ·
#                     enum inválido (node_type/edge_type/plane/status/layer)
#   RADAR-DE-DOMÍNIO= completude da camada `layer: domain` (⚠ atenção, NÃO reprova):
#                     estado-absorvente · EVENT-sem-efeito · STATE-sem-dona ·
#                     RULE-sem-trace · fonte-única (>1 READS saindo — ADR design-extends-kg)
#   PROVENIÊNCIA    = decisão ancorada em origem (⚠ atenção, NÃO reprova — completude da camada
#                     audit): decisão VIVA sem NENHUMA proveniência (nem aresta TRACES_TO nem
#                     campo `trace:` inline `arquivo:linha`, nem `provenance.source` — contrato
#                     v4.1, SAC-96). Reconciliada (superseded/refuted)
#                     é história — não cobrada (mesmo racional do FRESCOR).
#   FRESCOR         = frescor da SSOT (⚠ atenção, NÃO reprova — nó stale mente, não corrompe):
#                     STALE-MISSING (nó plane:PROD sem verified_at:) · STALE-OLD (verified_at
#                     anterior à meta.baseline) · UNANCHORED (node_type: claim com verified_at:
#                     mas SEM verified_against: — carimbo sem alvo declarado; os demais tipos
#                     ancoram por trace:/TRACES_TO e não são cobrados) · MISPLANED (plane:PROD
#                     com verified_against: branch|commit — o nó afirma sobre o VIVO e declara
#                     ter olhado a FONTE; contradição interna, vale p/ TODOS os tipos; `commit`
#                     de sentido-EXECUÇÃO — commit-sonda, commit barrado/recusado — não acusa), e
#                     plane:PROD com base em relato (`evidence_class: testimony` ou
#                     `provenance.method: testimony: …`, ou o alias `testemunho: …` —
#                     contrato v4.1, SAC-96; forma canônica em inglês desde o v4.16).
#                     Determinístico: compara duas datas / dois campos do arquivo, sem "agora"
#                     (ADR onion-adr-kg-freshness-gate, proposta #2 (dogfood de campo)).
#                     STALE-EXPIRED (2026-10-21) é a EXCEÇÃO declarada, e usa hoje: nó com
#                     reverify_every (contrato kg-ssot v4.8) cujo verified_at + cadência já passou.
#                     A data vem do `kg_validate.py --due` (kg-ssot.due/1), nunca deste radar;
#                     NÃO MEDIDO quando o leitor falta ou não tem --due. Ver o bloco VENCIMENTO.
#                     O --freshness-tsv NÃO o carrega (11 colunas exatas, consumidores por coluna).
#   CAMPAINHA       = (--doorbell; no --all só quando há o que cobrar) sinal do doc-bridge sem ack além do
#                     teto de avisos da campainha, lido do estado dela na máquina. ⚠ atenção, NÃO reprova.
#   SCHEMA          = versão de schema (✗ REPROVA na divergência — radar não sabe ler o arquivo):
#                     meta.schema_version ≠ a versão que o radar entende → recusa; ausente → ⚠
#                     retrocompat (ADR onion-adr-kg-freshness-gate, proposta #1).
#   FRESCOR-TSV     = a FILA de re-verificação, legível por máquina (irmão do FRESCOR, como
#                     TRIPLES é do grafo): 1 linha/nó vivo rastreado, ordenada por atenção.
#                     Colunas: id·node_type·plane·status·impact·confidence·atenção·verified_at·
#                     verified_against·trace·verdict. Escopo NÃO é "o flagado" — nó com verdict
#                     OK entra igual (o caso que criou o fluxo mente COM carimbo do dia).
#   FILA-ABERTA-TSV = a FILA COMPLETA de trabalho aberto, legível por máquina (irmão-máquina do
#                     ESTADO, `--open-tsv`). Existe porque o ESTADO não pode servir a este
#                     consumidor: ele EXCLUI o top-10 do radar (o que o faz complementar, e está
#                     certo lá) e TRUNCA em 7 (display humano). Medido no corpus: 584 nós de
#                     trabalho aberto em 46 grafos, e o único modo de leitura mostrava SETE.
#                     Colunas: arquivo·id·node_type·plane·status·impact·confidence·atenção·
#                     verified_at·trace·VEREDITO·label. A 1ª é o ARQUIVO porque o radar lê um grafo
#                     por vez (arestas não cruzam arquivo) e a fila do corpus é o laço de quem chama.
#                     ESCOPO por DENYLIST (`trabalhoPendente`): fora só `confirmed`/`done`/
#                     `superseded`/`refuted`. `drifted` e `unverifiable` ENTRAM — são reconciliação
#                     DEVIDA, e eram exatamente o que a allowlist do ESTADO perdia em silêncio.
#                     VEREDITO: `STATUS-DESCONHECIDO` (fora do enum) · `SEM-STATUS` · `-`. Status
#                     fora do enum recebe fator 1.3 e SOBE — clamp em 0 o mandava para o fim da
#                     fila, que é onde o `--top N` corta: promessa de fail-visible entregando
#                     fail-quiet por afundamento.
#   TRIPLES         = grafo como triplas `from EDGE to [on evento]` p/ consumo por LLM
#
# Camadas (campo opcional `layer`, default audit — retrocompatível):
#   audit  = grafo epistêmico da investigação (claim/evidence/decision/question)
#   domain = SSOT de domínio (entity/state/event/rule/invariant/policy), durável;
#            o audit TRACES_TO o domain (distinção epistêmico×domínio — sinal
#            2026-07-08-kg-dogfood-completo-promover, promoção schema+método).
#
# Soberania: motor próprio do core (decisão D_NO_VENDOR_RADAR) — NÃO é port do radar.js de um adotante.
# Shell/awk puro por design (economia de motores: gate determinístico não aluga LLM).
# Exit: 0 = ok · 1 = INTEGRIDADE ou SCHEMA encontrou problema · 2 = erro de uso/arquivo.
set -euo pipefail

# Versão de schema que ESTE radar entende. Bump quando a gramática do .kg.yaml mudar de forma
# incompatível — o gate de SCHEMA recusa arquivos que declaram outra versão (proposta #1).
RADAR_SCHEMA="1"

# SITIO UNICO do fator de status. FAIL-LOUD se faltar: fonte ausente nunca vira aprovacao.
_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/status-factor.awk"
[ -f "${_LIB}" ] || { echo "kg-radar: lib/status-factor.awk AUSENTE (${_LIB}) — o fator de status vive la, e sem ele o radar nao sabe pesar nada." >&2; exit 2; }
STATUS_FACTOR="$(cat "${_LIB}")"

FILE="${1:-}"
MODE="${2:---all}"

# ⚠️ MODOS COMPOSTOS — o `$3` caía no chão, EM SILÊNCIO. Sinal de campo do adotante
# de um adotante (2026-08-31), confirmado aqui em 2026-09-07: `kg-radar.sh <g> --integrity
# --schema` rodava SÓ a integridade e devolvia exit 0 como se tivesse rodado as duas. Medido: 97
# sítios no repo usam essa forma, e dois deles são gates de PASSO ZERO (`kg-drive-project.sh` e
# `kg-realign-project.sh`, que PARAM se o radar reprovar) — mais o predicado de selo criado hoje.
# Ou seja: a casa inteira vinha declarando uma prova mais forte do que a que rodava.
#
# Por que re-invocar em vez de reescrever o awk: o veredito de cada modo já mora dentro do awk e
# cada modo tem seu próprio `exit`. Um laço externo preserva TODOS os 97 sítios sem tocar em 700
# linhas de parser, e o rc composto é o que a chamada sempre quis dizer: reprova se QUALQUER modo
# reprovar. Chamada de um modo só não muda em nada — nem de caminho, nem de custo.
#
# ⚠️ E o alívio, medido antes de curar: rodado sozinho, o `--schema` passa em 91 de 91 grafos
# versionados. Nenhum defeito foi publicado por causa disto — o que houve foi afirmação mais forte
# que a medição, que é a classe que esta casa persegue.
if [ "$#" -gt 2 ]; then
  _rc=0
  for _m in "${@:2}"; do
    # ⚠️ ALLOWLIST: modo desconhecido era fail-open SILENCIOSO — `--schemaa` sumia e somava rc=0.
    #    A classe curada aqui estava a um typo de distância de voltar pela porta ao lado.
    case "${_m}" in
      --radar|--state|--reconcile|--integrity|--domain|--provenance|--freshness|--freshness-tsv|--open-tsv|--weights-tsv|--status-tsv|--parity-tsv|--schema|--triples|--validade|--doorbell|--all) : ;;
      *) printf 'kg-radar: modo desconhecido: %s\n' "${_m}" >&2; exit 2 ;;
    esac
  done
  for _m in "${@:2}"; do
    bash "${BASH_SOURCE[0]}" "${FILE}" "${_m}"; _one=$?
    # ⚠️ 2 é ERRO DE USO/ARQUIVO e NÃO pode virar 1 (grafo reprovado) — contrato escrito no
    #    cabeçalho deste arquivo. Antes, arquivo ausente + forma composta devolvia 1.
    [ "${_one}" -eq 2 ] && exit 2
    [ "${_one}" -eq 0 ] || _rc=1
  done
  exit "${_rc}"
fi
# ⚠️ LITERAL EM ASPAS SIMPLES + printf. A 1ª versão desta mensagem trazia `--integrity --schema`
#    entre CRASES dentro de aspas DUPLAS: o shell tentava EXECUTAR, emitia "command not found",
#    comia o exemplo e ainda imprimia `\n` literal. É o mesmo defeito que este autor curou, no
#    mesmo dia, em seed-adoption-graph.sh — a partir de um sinal de campo sobre exatamente isso.
[ -n "$FILE" ] && [ -f "$FILE" ] || {
  printf '%s\n' 'uso: kg-radar.sh <arquivo.kg.yaml> [<modo>...]' \
    '      os modos COMPÕEM: "--integrity --schema" roda os dois e reprova se qualquer um reprovar' \
    '      modos: --radar|--state|--reconcile|--integrity|--domain|--provenance|--freshness' \
    '             --freshness-tsv|--open-tsv|--weights-tsv|--status-tsv|--parity-tsv|--schema|--triples|--validade|--doorbell' >&2
  exit 2; }

# ══ LEITURA POR FORMATO: .kg.json ENTRA PELO MESMO PARSER (2026-11-22) ═══════════════════════════
# A kg-ssot 4.56.0 trouxe `kg_migrate.py format --to json`, e o contrato aceita o grafo em JSON
# (`as_source`: todo nome que termina em `.json`, sensível a maiúsculas). Este radar lê YAML por
# LINHA, e um .kg.json saía com "nenhum nó encontrado" e rc 1: o grafo correto reprovava, e a casa
# perdia o radar no primeiro grafo migrado (sinal do hub, 2026-11-21; reproduzido aqui).
# A CURA É NO PONTO DE LEITURA, e não um segundo awk: o JSON é lido pelo `json` da biblioteca
# padrão e reescrito como YAML de BLOCO na gramática que o awk abaixo já lê (lista com traço
# indentado, campo do nó na coluna do `id:`, todo texto entre aspas duplas sem escape, que o `trim`
# do awk devolve cru). O arquivo traduzido é entrada DESTE awk, não YAML para outro leitor. Daí em
# diante é o MESMO awk, com as MESMAS guardas: um formato, um veredito. Duas ordens são impostas,
# porque o awk depende delas e o mapa do JSON não tem ordem: `id` abre o item de `nodes` e `from`
# abre o item de `edges`.
# TETO DECLARADO: o texto livre (label, verified_against) aparece CRU nos dois, e o escape que o
# .kg.yaml escreveu à mão (\" entre aspas duplas, '' entre simples) não volta do JSON, que guarda só
# o valor: nesses campos a saída mostra o valor, e o .kg.yaml mostrava a grafia. Veredito e colunas
# estruturadas (id, tipo, plano, status, pesos, datas) e o rc são iguais, medidos nos 75 grafos de
# docs/onion/graph convertidos pelo kg_migrate, em 15 modos. E a LINHA citada numa acusação (chave
# repetida, "linhas 8 e 13") é a do arquivo traduzido, que o usuário não vê: o id e o campo é que valem.
# Valor ANINHADO além do campo do nó vai em flow numa linha, e meta vem antes de nodes e edges: ver o
# comentário de flow() abaixo. null vira campo vazio, como no .kg.yaml.
# FAIL-CLOSED com rc 2 (erro de arquivo, nunca veredito): python3 ausente, sintaxe fora da RFC 8259,
# NaN/Infinity, CHAVE REPETIDA e raiz que não é objeto. A chave repetida num campo de NÓ o YAML deste
# radar acusa no --integrity; no JSON ela não sobrevive à tradução (o mapa guarda uma só), e o perfil JSON do
# contrato a recusa como parse.duplicate-key, então aqui ela para a leitura com o nome do código.
# O que o radar NÃO julga no .kg.yaml ele também não julga no .kg.json: faixa de número (I-JSON) e
# profundidade são do contrato (kg-contract-check.sh), nos dois formatos.
# O nome original segue em `arq` (o sufixo .proposal.kg.json liga o modo proposta), e o leitor do
# contrato no --due recebe o arquivo ORIGINAL, que ele lê em JSON por conta própria.
READ_FILE="$FILE"
case "$FILE" in *.json)
  command -v python3 >/dev/null 2>&1 || { printf 'kg-radar: %s é .kg.json e python3 está ausente: sem leitor de JSON, não opino (fail-closed).\n' "$FILE" >&2; exit 2; }
  _json_tmp="$(mktemp -d)"; trap 'rm -rf "${_json_tmp}"' EXIT
  _json_rc=0
  python3 -I -B -c '
import json, re, sys
src, out = sys.argv[1], sys.argv[2]
def die(code, msg):
    sys.stderr.write("kg-radar: %s ilegível como .kg.json (%s): %s\n" % (src, code, msg))
    sys.exit(2)
try:
    text = open(src, encoding="utf-8").read()
except (OSError, UnicodeDecodeError) as exc:
    die("parse.yaml-error", "leitura falhou: %s" % exc)
if text.startswith("﻿"):
    text = text[1:]
if not text.strip(" \t\n\r"):
    die("parse.empty-document", "arquivo vazio")
dups = []
def pairs(items):
    obj = {}
    for k, v in items:
        if k in obj:
            dups.append(k)
        obj[k] = v
    return obj
def no_const(name):
    raise ValueError("%s não é JSON (RFC 8259)" % name)
try:
    doc = json.loads(text, object_pairs_hook=pairs, parse_constant=no_const)
except (ValueError, RecursionError) as exc:
    die("parse.yaml-error", str(exc)[:200])
if dups:
    die("parse.duplicate-key", "chave repetida: %s" % ", ".join(sorted(set(map(str, dups))))[:200])
if not isinstance(doc, dict):
    die("parse.root-not-mapping", "a raiz não é objeto")
BARE = re.compile(r"^[A-Za-z_][A-Za-z0-9_-]*$")
def key(k):
    return k if BARE.match(k) else json.dumps(k, ensure_ascii=False)
def scalar(v):
    if v is None:
        # VAZIO, nunca a palavra null: no .kg.yaml o null escrito é `campo:` sem valor, e o awk lê vazio como
        # ausente. Com "null" o awk lia o texto: layer null reprovava e trace null valia como proveniência.
        return ""
    if v is True:
        return "true"
    if v is False:
        return "false"
    if isinstance(v, str):
        # O awk não lê escape: o trim tira UMA aspa de cada ponta e devolve o miolo cru. Então o texto vai
        # entre aspas duplas SEM escapar, e o radar vê o valor do JSON. Só o caractere de controle (a quebra
        # de linha partiria a linha do awk) sai no escape do JSON.
        if any(ord(c) < 32 or ord(c) == 127 for c in v):
            return json.dumps(v, ensure_ascii=False)
        return chr(34) + v + chr(34)
    return json.dumps(v)
def first(d, k):
    if isinstance(d, dict) and k in d:
        return dict([(k, d[k])] + [(a, b) for a, b in d.items() if a != k])
    return d
lines = []
def flow(v):
    # Valor ANINHADO além do campo do nó vai em estilo flow numa linha só (JSON é YAML flow válido). O awk lê
    # status:, trace:, impact: em QUALQUER coluna: em bloco, um x_prev: {status: done} sobrescrevia o status do
    # nó, e uma lista de mapas com id virava nó fantasma (passada adversarial). Flow é o que o .kg.yaml escrito
    # à mão costuma usar ali, e o awk o ignora do mesmo jeito.
    if isinstance(v, (dict, list)):
        return json.dumps(v, ensure_ascii=False)
    return scalar(v)
def put(pre, sv):
    lines.append(pre + (" " + sv if sv != "" else ""))
def emit_field_map(d, ind, lead=None, block_keys=()):
    # Um mapa de CAMPOS (meta, item de nodes/edges/external_edges, provenance): chave por linha, valor escalar
    # na linha ou aninhado em flow. Só o provenance do nó desce em bloco, porque o awk o lê pela coluna.
    for i, (k, v) in enumerate(d.items()):
        pre = (lead if (lead is not None and i == 0) else " " * ind) + key(k) + ":"
        if k in block_keys and isinstance(v, dict) and v:
            lines.append(pre); emit_field_map(v, ind + 2)
        else:
            put(pre, flow(v))
for sect, k in (("nodes", "id"), ("edges", "from")):
    if isinstance(doc.get(sect), list):
        doc[sect] = [first(it, k) for it in doc[sect]]
order = ["meta"] + [k for k in doc if k != "meta"]  # meta ANTES de nodes/edges: o awk fecha o meta na 1a seção
for k in order:
    if k not in doc:
        continue
    v = doc[k]
    if isinstance(v, dict) and v:
        lines.append(key(k) + ":"); emit_field_map(v, 2)
    elif isinstance(v, list) and v:
        lines.append(key(k) + ":")
        for it in v:
            if isinstance(it, dict) and it:
                emit_field_map(it, 4, lead="  - ", block_keys=(("provenance",) if k == "nodes" else ()))
            else:
                put("  -", flow(it))
    else:
        put(key(k) + ":", flow(v))
try:
    body = "".join(l + "\n" for l in lines).encode("utf-8")
except UnicodeEncodeError:
    die("parse.yaml-error", "surrogate solto (I-JSON)")
with open(out, "wb") as fh:
    fh.write(body)
' "$FILE" "${_json_tmp}/graph.kg.yaml" || _json_rc=$?
  [ "${_json_rc}" -eq 0 ] || exit 2
  READ_FILE="${_json_tmp}/graph.kg.yaml" ;;
esac

# ══ CAMPAINHA: SINAL SEM ACK ALÉM DO TETO (SAC-383) ══════════════════════════════════════════════
# O prazo é o teto da própria campainha: ela marca `expired_at` quando esgota os avisos sem ack. Retido
# (`held`) é o excesso da 1ª execução, que nunca toca e por isso nunca expira: entra na cobrança junto.
# O estado é da MÁQUINA e por repo, não do grafo, então o arquivo do argumento não pesa aqui. No `--all`
# só fala quando há o que cobrar (rodam dezenas por sessão, e no CI não há estado); pedido por nome,
# diz também quando não pôde medir. Nunca muda o rc: é atenção, como o FRESCOR.
_radar_doorbell() {  # $1 = full | quiet
  local _root _py _out _line _st _ex _he
  _root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
  # relativo ao radar: num plugin ele viaja sem o leitor, e a resposta é NÃO VERIFICADO
  _py="$(dirname "${BASH_SOURCE[0]}")/../utils/co-evolution/doorbell-state.py"
  _out=""
  if [ -f "${_py}" ] && command -v python3 >/dev/null 2>&1; then
    _out="$(python3 -I -S -B "${_py}" --repo "${_root}" --list 2>/dev/null)"
  fi
  _line="${_out%%$'\n'*}"; _st="${_line#state=}"; _st="${_st%% *}"
  _ex="${_line##*expired=}"; _ex="${_ex%% *}"; _he="${_line##*held=}"; _he="${_he%% *}"
  case "${_st}" in
    read)
      if [ "${_ex}" -gt 0 ] || [ "${_he}" -gt 0 ] || [ "$1" = full ]; then
        printf '🔕 CAMPAINHA: %s expirado(s) e %s retido(s) sem ack neste repo\n' "${_ex}" "${_he}"
        printf '%s\n' "${_out}" | awk -F'\t' 'NR>1 && NF==3 { printf "   · %-8s %s  %s\n", ($1=="expired" ? "expirado" : "retido"), $2, $3 }'
      fi ;;
    absent)
      [ "$1" = full ] && printf '🔕 CAMPAINHA: NÃO VERIFICADO (não há estado dela nesta máquina para este repo)\n' ;;
    unreadable)
      printf '🔕 CAMPAINHA: NÃO VERIFICADO (o estado dela existe e não se lê)\n' ;;
    *)
      [ "$1" = full ] && printf '🔕 CAMPAINHA: NÃO VERIFICADO (leitor ausente ou python3 indisponível)\n' ;;
  esac
  return 0
}
case "$MODE" in
  --doorbell) _radar_doorbell full; exit 0 ;;
  --all) _radar_doorbell quiet ;;
esac

# `hoje` entra como VARIÁVEL e não por `systime()` para tornar o veredito REPRODUTÍVEL — dá para
# fixá-la num teste em vez de esperar o relógio. (A 1ª redação justificava também com "o `mawk` não
# tem systime/strftime". Medido na passada adversarial: este radar NÃO RODA sob mawk — morre em
# `asorti never defined`, rc=2, saída zero. A razão da portabilidade era verdadeira sobre o awk e
# FALSA sobre este script; ficou só a que o artefato sustenta.)
HOJE="$(date -u +%Y-%m-%d)"

# ══ VENCIMENTO POR CADÊNCIA (STALE-EXPIRED) — CONSUMIDO do kg-ssot, NUNCA reimplementado ═══════
# O contrato v4.8 (kg-ssot 4.15.0) trouxe `reverify_every` (duração ISO 8601 só com data) e
# `reverify_on`, e o leitor de referência calcula o vencimento: `kg_validate.py --due <hoje>
# --format json`, formato kg-ssot.due/1 (vendor/kg-ssot/spec/due.schema.json). A regra de soma
# (meses pelo calendário, 31/jan + P1M = fim de fevereiro) mora LÁ: um segundo cálculo aqui seria o
# terceiro leitor discordando do mesmo byte. Combinado com a sessão do kg-ssot: a forma só muda
# com due/2, avisada antes, e due/2 aqui vira NÃO MEDIDO (nunca leitura chutada).
# Decisão de origem: D_AUDIT_VOCAB_CONTRACT_VS_CORE_SPLIT_1021 (opção A, maestro, 2026-10-21) em
# docs/evolution/research/audit-evidence-machinery-2026-10/.
#
# FORA DO VEREDITO: o vencimento é aviso do FRESCOR, nunca exit não-zero (nó vencido mente, não
# corrompe — o mesmo racional da seção inteira).
# ZERO RUÍDO: grafo que não declara `reverify_every`/`reverify_on` não paga o processo Python nem
# ganha linha nova. O pré-filtro é grep de chave em bloco (a única forma que este radar lê); um
# falso positivo (a chave citada no começo de linha de uma narrativa) só custa a chamada, porque
# relatório vazio não imprime nada.
# FAIL-CLOSED DECLARADO: leitor ausente, sem `--due` (vendor anterior à 4.15.0), rc != 0, JSON
# ilegível, schema_version diferente de kg-ssot.due/1 ou arquivo que o leitor não parseia ⇒ a
# linha diz NÃO MEDIDO e o porquê. Nunca "0 vencidos" por ausência de medição.
# ONION_KG_DUE_VALIDATOR troca o leitor (bancada e cópia mutante do radar, que mora fora do repo).
DUE_STATE="skip"; DUE_REPORT=""; DUE_FILE=""
case "$MODE" in --all|--freshness)
  if grep -qE '^[[:space:]]*(-[[:space:]]+)?reverify_(every|on)[[:space:]]*:' -- "$READ_FILE"; then
    _due_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
    . "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../utils/kg/kgssot-tools.sh" 2>/dev/null || kgssot_tools_dir() { return 1; }  # resolver único (sem ele: o caminho de hoje)
    _due_t="$(kgssot_tools_dir "${_due_root}")" || _due_t="${_due_root}/vendor/kg-ssot/tools"
    _due_v="${ONION_KG_DUE_VALIDATOR:-${_due_t}/kg_validate.py}"
    if [ ! -f "${_due_v}" ]; then
      DUE_STATE="unmeasured"; DUE_REPORT="leitor do contrato ausente (${_due_v})"
    elif ! command -v python3 >/dev/null 2>&1; then
      DUE_STATE="unmeasured"; DUE_REPORT="python3 ausente"
    else
      _due_tmp="$(mktemp -d)"; trap 'rm -rf "${_due_tmp}" "${_json_tmp:-}"' EXIT  # o tmp do .kg.json junto: trap novo substitui o anterior
      _due_rc=0
      python3 -I -B "${_due_v}" --due "${HOJE}" --format json -- "$FILE" >"${_due_tmp}/due.json" 2>"${_due_tmp}/due.err" || _due_rc=$?
      if [ "${_due_rc}" -ne 0 ]; then
        # `|| true` DENTRO do grupo: stderr mudo (leitor morto por SIGKILL/OOM) faz o grep -v sair 1, e
        # sob set -e + pipefail isso matava o radar inteiro com rc 1 e saída vazia (refutador, 2026-10-21).
        DUE_STATE="unmeasured"
        _due_last="$( { grep -v '^[[:space:]]*$' "${_due_tmp}/due.err" || true; } | tail -n 1 | head -c 200 | tr '\n\t' '  ')"
        _due_hint=""; case "${_due_last}" in *"unrecognized arguments"*--due*) _due_hint="; vendor anterior à 4.15.0, sem --due" ;; esac
        DUE_REPORT="o leitor do contrato falhou no --due (rc ${_due_rc}${_due_hint}): ${_due_last:-stderr vazio}"
      else
        # A cadência FORA DA FORMA (`"30 dias"`, `30`) o --due descarta calado, e quem a julga é o SHOULD
        # do mesmo leitor. Sem esta 2ª leitura o nó sumia e a contagem parecia completa (refutador,
        # 2026-10-21). rc 0/1 é veredito (passa/reprova); outro rc é leitura que não aconteceu.
        _ver_rc=0
        python3 -I -B "${_due_v}" --format json -- "$FILE" >"${_due_tmp}/verdict.json" 2>/dev/null || _ver_rc=$?
        _tr_rc=0
        # Só TRADUZ os dois JSON para linhas TAB (o awk não lê JSON); não decide vencimento algum.
        python3 -I -B -c '
import json, re, sys
due_path, ver_path, ver_rc, today, out_path = sys.argv[1:6]
lines = []
def err(msg):
    with open(out_path, "w", encoding="utf-8") as fh:
        fh.write("ERR\t%s\n" % msg)
    sys.exit(0)
clean = lambda v: str(v).replace("\t", " ").replace("\n", " ")
try:
    rep = json.load(open(due_path, encoding="utf-8"))
except (OSError, ValueError) as exc:
    err("JSON ilegível do --due: %s" % clean(exc))
if not isinstance(rep, dict) or rep.get("schema_version") != "kg-ssot.due/1":
    err("formato %r, este radar lê só kg-ssot.due/1" % (rep.get("schema_version") if isinstance(rep, dict) else type(rep).__name__))
for key in ("due", "unstamped", "event", "broken"):
    if not isinstance(rep.get(key), list):
        err("relatório kg-ssot.due/1 sem a lista %r (fora do due.schema.json)" % key)
if rep.get("as_of") != today:
    err("relatório para %r, pedido para %s" % (rep.get("as_of"), today))
for b in rep["broken"]:
    err("o leitor do contrato não parseou o arquivo: %s" % clean(b.get("error")))
if ver_rc not in ("0", "1"):
    err("o veredito do contrato não rodou (rc %s): a cadência fora da forma não foi lida" % ver_rc)
try:
    ver = json.load(open(ver_path, encoding="utf-8"))
    occ = [o for r in ver["results"] for o in r.get("occurrences", [])]
except (OSError, ValueError, KeyError, TypeError) as exc:
    err("veredito do contrato ilegível: %s" % clean(exc))
for d in rep["due"]:
    lines.append("\t".join(["DUE"] + [clean(d.get(k)) for k in ("id", "verified_at", "reverify_every", "due_on", "days_late")]))
for d in rep["unstamped"]:
    lines.append("UNSTAMPED\t%s\t%s" % (clean(d.get("id")), clean(d.get("reverify_every"))))
for d in rep["event"]:
    lines.append("EVENT\t%s" % clean(d.get("id")))
for o in occ:
    code = str(o.get("code", ""))
    m = re.match(r"^nó (.+)$", str(o.get("place", "")))
    if re.match(r"^form\.[a-z_]+\.node\.reverify_every$", code) and m:
        lines.append("MALFORMED\t%s\t%s" % (clean(m.group(1)), code))
with open(out_path, "w", encoding="utf-8") as fh:
    fh.write("".join(l + "\n" for l in lines))
' "${_due_tmp}/due.json" "${_due_tmp}/verdict.json" "${_ver_rc}" "${HOJE}" "${_due_tmp}/report.tsv" || _tr_rc=$?
        if [ "${_tr_rc}" -ne 0 ] || [ ! -f "${_due_tmp}/report.tsv" ]; then
          DUE_STATE="unmeasured"; DUE_REPORT="tradução do --due falhou (rc ${_tr_rc})"
        elif grep -q $'^ERR\t' "${_due_tmp}/report.tsv"; then
          DUE_STATE="unmeasured"; DUE_REPORT="$(grep -m1 $'^ERR\t' "${_due_tmp}/report.tsv" | cut -f2-)"
        else DUE_STATE="ok"; DUE_FILE="${_due_tmp}/report.tsv"; fi
      fi
    fi
  fi ;;
esac
# Por ARQUIVO e não por ENVIRON: string de ambiente tem teto de 128 KiB (MAX_ARG_STRLEN), e um grafo
# com ~2.100 nós vencidos derrubava o awk com rc 126 (refutador, 2026-10-21). A razão do NÃO MEDIDO
# é uma linha curta e segue por -v.
DUE_REPORT="$(printf '%s' "${DUE_REPORT}" | tr '\\' '/' | head -c 400)"

# ══ O BASH EXPANDE O PROGRAMA EM C; O AWK RODA NO LOCALE DE QUEM CHAMOU (SAC-792, 2026-12-05) ══
# O comando abaixo é UMA palavra de ~100 KiB (o programa awk entre aspas). Em locale UTF-8 o bash gasta ~320 ms
# nela, a cada chamada, antes de o awk nascer (medido por strace: ~416 ms de CPU entre ler o script e o clone;
# 372 ms a chamada inteira contra 53 ms com LC_ALL=C). O custo é da EXPANSÃO da palavra, que roda no locale da
# hora de executar, e não do parse: embrulhar estas linhas num `{ }` (parse do bloco inteiro antes do LC_ALL=C)
# não muda o tempo (medido na bancada, 2026-12-05). Por isso a troca vale enquanto vier antes do comando. O lint chama o radar centenas de
# vezes (paridade, integridade, marcador de nascimento, em 296 grafos), e foi isso que levou o lint de ~16 s
# para mais de 590 s. Expandir em C é seguro: aspas simples copiam os bytes como estão, e nenhum byte de uma
# sequência UTF-8 multibyte vale 0x27 (a aspa). O awk recebe o LC_ALL ORIGINAL pelo prefixo; vazio equivale a
# não definido (glibc ignora LC_ALL vazio), então o awk vê o mesmo locale de antes e a saída fica igual byte a
# byte. Esta é a ÚLTIMA instrução do script: o locale C não alcança mais nada do bash.
_RADAR_CALLER_LC_ALL="${LC_ALL:-}"
LC_ALL=C
LC_ALL="${_RADAR_CALLER_LC_ALL}" awk -v mode="$MODE" -v radarSchema="$RADAR_SCHEMA" -v arq="$FILE" -v hoje="${HOJE}" -v dueState="${DUE_STATE}" -v dueFile="${DUE_FILE}" -v dueWhy="${DUE_REPORT}" "${STATUS_FACTOR}"'
/^---[ \t]*$/ { docSeps++ }
# ── DENYLIST, NÃO ALLOWLIST — a lição de 2026-08-07 ─────────────────────────────────────────
# Quando `drifted`/`unverifiable` entraram (2026-08-06), os predicados escritos como ALLOWLIST
# (`== "confirmed"`, `confirmed || open`) os deixaram de fora EM SILÊNCIO, enquanto os escritos
# como DENYLIST os trataram certo POR CONSTRUÇÃO — as três denylists corretas se acham grepando
# pela string  nstatus[id] == "superseded" || nstatus[id] == "refuted"  (FRESCOR, PROVENIÊNCIA,
# FRESCOR-TSV).
# ⚠️ SEM ASPAS SIMPLES NESTE ARQUIVO: o programa awk inteiro vive dentro de aspas simples do
# shell, então uma aspa simples num COMENTÁRIO termina o programa cedo — o radar passa a imprimir
# NADA com exit 0. Aconteceu aqui, escrevendo justamente o comentário sobre fail-open, e `bash -n`
# não pega. Só a CONTAGEM de linhas de saída pega.
# Âncora de grep e não número de linha DE PROPÓSITO: a 1ª versão deste bloco citou
# "linhas 274/452/490" e elas apodreceram NA PRÓPRIA INSERÇÃO que as escreveu — o comentário é o
# artefato durável desta mudança e nasceu mentindo, num commit cuja tese é "o texto declara uma
# coisa e o artefato faz outra". Achado pelo Elenxo 2026-08-07.
#
# Um enum que CRESCE quebra allowlist e não quebra denylist — então o predicado nomeia quem NÃO
# conta, e todo status futuro entra por default.
#
# O QUE O CORPUS PROVA, E O QUE NÃO PROVA (medido 2026-08-07, e a 1ª versão exagerou):
#   · a mudança é INERTE no corpus — 0 avisos novos. Mas o corpus NÃO distingue esta fronteira
#     de quase nenhuma outra: mesmo `supersederCount(s){return 1}` dá 0 avisos, porque os 137
#     alvos de SUPERSEDES já estão todos reconciliados (113 superseded · 13 refuted · 11 done) e
#     os 116 de REFUTES também. A prova de COMPORTAMENTO é a fixture, não o corpus.
#   · a única alavanca que o corpus expõe é `done` no lado do alvo: 11 acusações — e as 11 são
#     `question`, o que virou a exclusão TIPADA abaixo.
#   · efeito interno: `supersededByLive` passa a contar 119 arestas em vez de 102 (+17, os
#     supersedes de origem `done`), todas inertes hoje porque apontam para alvos já mortos.
#   · o fail-open é LATENTE, não histórico: 0 nós `drifted` em 2.095, e 0 supersederes
#     `drifted`/`unverifiable` em 137 arestas. Ele foi demonstrado NA FIXTURE, não no campo.

# O SUPERSEDER conta? Fora: `open` (relação ainda não assentada — justificativa original de
# 2026-08-05, 1 caso medido: E_engine_measured) e os mortos (`refuted`/`superseded`), cuja
# própria superação é duvidosa. Dentro: confirmed · drifted · unverifiable · done.
# `drifted` é o caso que motivou isto: statusFactor lhe dá 1.3 dizendo "nó VIVO, mais urgente que
# confirmed", e a allowlist antiga dizia "não é confirmed, logo não conta" — duas doutrinas no
# mesmo arquivo. O efeito era fail-open: a aresta sumia e a seção imprimia ✅ sem ter avaliado.
function supersederCount(s) { return (s != "open" && s != "refuted" && s != "superseded") }

# O ALVO ainda precisa reconciliar? Fora: `superseded`/`refuted` (já reconciliados) e a
# `question` fechada como `done` — que é o remédio que ESTA MESMA seção prescreve ("pergunta
# RESPONDIDA … fechar como `done`"); cobrá-la seria o gate punindo quem obedeceu.
#
# A EXCLUSÃO É POR TIPO, NÃO POR STATUS, e a 1ª versão errou nisso (Elenxo 2026-08-07). Excluir
# `done` de todos os tipos calava um caso com a assinatura EXATA do defeito que este arquivo
# cura: uma `decision` fechada, superada por nó vivo, saía com "✅ nenhum alvo por reconciliar".
# Medido: dos 11 alvos `done` do corpus, 11 são `question` — a exclusão tipada tem churn ZERO e
# fecha o buraco. A razão antiga ("criaria 11 acusações novas") era CONVENIÊNCIA ocupando o lugar
# do critério: verdadeira no número, errada no motivo.
function pendingTarget(s, t) { return (s != "superseded" && s != "refuted" && !(s == "done" && t == "question")) }

# O nó ainda é TRABALHO por fazer? Pergunta DIFERENTE das duas acima (que são sobre reconciliação),
# por isso predicado próprio — o pecado é a MESMA pergunta respondida em dois lugares, não perguntas
# distintas com nomes distintos.
#
# ⚠️ DENYLIST, e a forma importa mais que a lista. O `--state` nasceu com ALLOWLIST
# (`nstatus[id] != "open"`), e em 2026-08-06 o enum cresceu POR BAIXO dela: `drifted` e
# `unverifiable` são a saída do `/meta:kg-freshness` e significam **reconciliação DEVIDA** — o
# trabalho mais urgente que existe. A allowlist os descartava em silêncio, e a fila de abertos ficava
# cega justamente para o que acabou de provar que o mundo andou. Era o 4º sítio da mesma classe
# (C_ALLOWLIST_QUEBRA_COM_ENUM_QUE_CRESCE, elenxos-2026-08-07); os outros três já foram curados.
# Com denylist, um status NOVO entra na fila por default: fail-visible em vez de fail-open.
function trabalhoPendente(s) { return (s != "confirmed" && s != "done" && s != "superseded" && s != "refuted") }

function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); gsub(/^["'\'']|["'\'']$/, "", s); return s }

# VALOR DE ENUM, POR IGUALDADE (2026-11-17). Os cinco enums da INTEGRIDADE eram conferidos com
# index(lista, valor), que casa SUBSTRING: `edge_type: SUPPORT`, `node_type: clai`, `plane: D` e
# `layer: aud` passavam com exit 0, e um valor com espaço que atravessa dois itens da lista
# ("REFUTES SUPERSEDES") também, inclusive em external_edges, que já cercava o valor com espaços.
# Vazio nunca pertence: campo obrigatório ausente continua reprovando.
function enumHas(list, v,   n, a, k) {
  if (v == "") return 0
  n = split(list, a, " ")
  for (k = 1; k <= n; k++) if (a[k] == v) return 1
  return 0
}

# MISPLANED, sentido da palavra: `commit` em verified_against só é LEITURA DE FONTE quando nomeia
# o commit lido. Quando nomeia o commit que o gate BARROU (commit-sonda, commit recusado/bloqueado,
# hook que bloqueia o commit), é EXECUÇÃO ao vivo, e PROD ali é legítimo.
# Crédito: sinal de campo de um adotante (2026-10-11): o DETERMINISTIC_GATE dele
# carimbava "commit-sonda que o gate barrou" e levou MISPLANED; contornou reescrevendo a frase.
# Cura POR OCORRÊNCIA, nunca por nó: (1) `commit <sha>` acusa SEMPRE, venha o que vier antes ou
# depois; (2) só as ocorrências de sentido-execução saem da string; (3) o que sobrar de
# branch|commit continua acusando. Assim um carimbo com as DUAS leituras segue acusado.
# `@<sha>` sozinho NÃO passou a acusar: `onion@<sha>` é stamp de pin, o caso ambíguo que o
# MISPLANED deixa fora de propósito; alargar o gate não é o objeto desta cura.
# Passada adversarial (2026-10-11) apertou três pontos: o sha vale com até 3 separadores quaisquer
# (crase, parêntese, #), porque sha entre crases é a forma comum; `reprov`/`vet` SAÍRAM da lista,
# porque são vocabulário de REVISOR, e revisor lendo o diff é leitura de fonte; e o radical tem
# âncora à esquerda (`desbloqueado o commit` não é commit barrado). TETO DECLARADO: `recusado o
# commit` dito por um revisor ainda cala, e um carimbo que cita commit barrado E leitura sem as
# palavras branch/commit/sha (ex.: `HEAD lido`) também cala. É o limite de regra por vocabulário.
function misplanedSourceRead(v,   w) {
  w = tolower(v)
  if (w ~ /(^|[^a-z])commit[^0-9a-z]{1,3}[0-9a-f]{7,40}([^0-9a-z]|$)/) return 1
  gsub(/commit[-_ ]sonda/, " ", w)
  gsub(/commit[-_ ]((foi|e|sai|saiu|ficou)[-_ ])?(barrad|recusad|bloquead)[oa]s?/, " ", w)
  gsub(/(^|[^a-z])(barr|recus|bloque)[a-z]*[-_ ]((o|a|um|seu)[-_ ])?(([0-9]+[^-_ ]*|primeiro|proprio)[-_ ])?commit([^a-z]|$)/, " ", w)
  return (w ~ /(^|[^a-z])(branch|commit)([^a-z]|$)/)
}

BEGIN { section = ""; nid = ""; ne = 0; metaClosed = 0; metaFieldIndent = -1 }

# comentários e vazio fora de valores
/^[[:space:]]*#/ { next }

# `metaClosed` marca aqui, e NAO numa regra propria: as trocas de secao tem `next`, entao uma
# regra posterior para `/^nodes:/` nunca executaria — foi o defeito da 1a tentativa desta cura.
# E SO AO SAIR DA SECAO META (SAC-1579, 2026-12-21): a forma antiga fechava em QUALQUER troca, e um
# `external_edges:` no topo (a ordem do workflow onion-research) fechava o meta ANTES de ele abrir;
# o review_after e o target sumiam e a VALIDADE dizia «não declara», rc 0. O 2º `meta:` segue
# ignorado: a saída do 1º já fechou.
/^nodes:/ { if (section == "meta") metaClosed = 1; section = "nodes"; next }
/^edges:/ { if (section == "meta") metaClosed = 1; section = "edges"; nid = ""; next }
/^meta:/  { section = "meta"; next }
# ARESTA PARA NÓ DE OUTRO GRAFO (contrato v4.3, 2026-10-10, SAC-98): `external_edges:` no topo, uma
# aresta por item, exatamente uma ponta externa `<caminho>#<id>` (a outra é um nó daqui; `from` ausente
# = o grafo inteiro). Este radar é de UM arquivo: não confere a ponta externa (é o gate do contrato que
# a confere contra o corpus, integrity.dangling-external). Lê a ponta LOCAL, porque ela conta como
# ligação (nó ligado só por aresta externa NÃO é órfão) e porque ponta local inexistente é integridade
# deste arquivo. Sem esta seção o bloco caía na seção anterior: depois de `edges:`, um `- from:` externo
# virava aresta intra-arquivo pendurada e o `edge_type:` do item sobrescrevia o da última aresta.
/^external_edges:/ { if (section == "meta") metaClosed = 1; section = "external"; nid = ""; next }
section == "external" && /^[[:space:]]+-[[:space:]]/ { nx++ }
section == "external" && /^[[:space:]]+(-[[:space:]]+)?(from|to):/ {
  v = $0; sub(/^[[:space:]]+(-[[:space:]]+)?/, "", v)
  xk = v; sub(/:.*/, "", xk); sub(/^(from|to):/, "", v); v = trim(v)
  if (v !~ /#/) { xlocal[nx] = v; xlocalKey[nx] = xk }
  next
}
section == "external" && /^[[:space:]]+(-[[:space:]]+)?edge_type:/ { v = $0; sub(/^[[:space:]]+(-[[:space:]]+)?edge_type:/, "", v); xtype[nx] = trim(v); next }
section == "external" { next }

# Legibilidade da gramática (guarda anti-fail-open — sinal de campo 2026-07-17): conta as
# linhas COM conteúdo dentro de nodes:. Se a seção tem conteúdo e mesmo assim o parser não extrai
# NENHUM nó, a forma do arquivo não é a gramática deste radar. Sem `next` — só conta e segue.
section == "nodes" && NF > 0 { nodeSectionLines++ }

section == "nodes" && /^[[:space:]]+- id:/ {
  nid = trim($0); sub(/^- id:/, "", nid); nid = trim(nid)
  if (nid in nodeSeen) dup[nid] = 1
  nodeSeen[nid] = 1
  order[++nn] = nid
  # Indentação dos CAMPOS deste nó = a do traço + 2 (é onde o `id:` vive). Só chave nesta coluna
  # conta como chave do nó: texto de bloco (`>-`) e mapas aninhados ficam mais à direita.
  match($0, /-/); fieldIndent = RSTART + 1
  inProv = 0; provIndent = -1
  next
}
section == "nodes" && nid != "" {
  line = $0; sub(/#.*$/, "", line)
  # CHAVE REPETIDA, QUALQUER CHAVE (2026-10-08, sinal de campo de um adotante com leitor YAML 1.2):
  # o YAML exige chave única num mapa. Um leitor tipado (PyYAML) fica com a ÚLTIMA em silêncio, e
  # este radar lia as duas como texto — a proveniência sumia sem erro. A guarda abaixo de 2026-08-12
  # só cobria 4 campos (verified_*, valid_from, source_tier) e só quando os valores DIFERIAM; o
  # defeito medido foi `trace` repetido em 5 grafos do core. Agora vale para toda chave do nó,
  # inclusive com valor igual (duas linhas iguais também são mapa inválido).
  if (match($0, /^ +[A-Za-z_][A-Za-z0-9_]*:/) && RLENGTH > 0) {
    _ind = match($0, /[^ ]/) - 1
    if (_ind == fieldIndent) {
      _k = substr($0, _ind + 1); sub(/:.*/, "", _k)
      if ((nid "|" _k) in nodeKeySeen) { if (!((nid "|" _k) in dupKey)) dupKey[nid "|" _k] = "linhas " nodeKeySeen[nid "|" _k] " e " NR }
      else nodeKeySeen[nid "|" _k] = NR
    }
  }
  # ── PROVENANCE (bloco ANINHADO, contrato v4.1 — SAC-96, 2026-10-09) ─────────────────────────────
  # O contrato lê dois campos de dentro do bloco que este radar ignorava: `provenance.method` da
  # classe `testimony:` (ou o alias `testemunho:`, contrato v4.16) em PROD alerta integrity.testimony-in-prod (aqui: MISPLANED), e a decision
  # com `provenance` já tem origem (não alerta integrity.untraced-decision). Os dois avisos do radar
  # liam só `evidence_class` e `trace:`/TRACES_TO, e divergiam do contrato em ~256 nós e 9 decisões.
  # Leitura POSICIONAL, como a chave repetida acima: o bloco abre com `provenance:` SEM valor na
  # coluna dos campos do nó, e só vale chave na coluna do 1º filho. Um `method:` em outro mapa
  # aninhado, ou num texto de bloco, fica de fora. Lê de $0 (não de `line`): a fonte pode ter `#`.
  if ($0 !~ /^[[:space:]]*$/) {
    _pi = match($0, /[^ ]/) - 1
    if (_pi <= fieldIndent) { inProv = (_pi == fieldIndent && line ~ /^ *provenance:[[:space:]]*$/); provIndent = -1 }
    else if (inProv) {
      if (provIndent < 0) provIndent = _pi
      if (_pi == provIndent) {
        if ($0 ~ /^ *source:/) { v = $0; sub(/^ *source:/, "", v); provSource[nid] = trim(v) }
        if ($0 ~ /^ *method:/) { v = $0; sub(/^ *method:/, "", v); provMethod[nid] = trim(v) }
      }
    }
  }
  # ── CAMPO SÓ EM POSIÇÃO DE CAMPO (âncora ^[[:space:]]*<campo>:) ──────────────────────────────
  # O parser é line-based: um match SOLTO (`line ~ /layer:/` + `sub(/.*layer:/…)`) lê CONTEÚDO como
  # CONFIGURAÇÃO — basta um label citar o token. Real, não hipotético:
  #     label: "66 nos, TODOS layer:audit, ZERO domain"
  # virava `✗ layer inválido: [audit, ZERO domain]` e REPROVAVA um grafo correto. A defesa já
  # existia — mas só para `trace:` (comentário abaixo) — e ficou fechada em 1 de 7 campos. Agora
  # a ancoragem cobre a classe inteira EM TODAS AS SEÇÕES: `nodes` (node_type/plane/layer/impact/
  # confidence/status/verified_*/label), `edges` (to/edge_type/on) e `meta` (schema_version/baseline).
  # Crédito: sinal de campo de uma estrela adotante (2026-07-19), que pushou um grafo quebrado
  # exatamente por isto — um repo que FALA de layers/status escreve esses tokens em prosa o tempo todo.
  # Âncora também no `sub`: casar ancorado e extrair solto (`.*campo:`) recortaria pela ÚLTIMA
  # ocorrência da linha, devolvendo o rabo do label quando o valor cita o próprio token.
  if (line ~ /^[[:space:]]*node_type:/)  { v = line; sub(/^[[:space:]]*node_type:/, "", v);  ntype[nid] = trim(v) }
  if (line ~ /^[[:space:]]*plane:/)      { v = line; sub(/^[[:space:]]*plane:/, "", v);      plane[nid] = trim(v) }
  if (line ~ /^[[:space:]]*layer:/)      { v = line; sub(/^[[:space:]]*layer:/, "", v);      layer[nid] = trim(v) }
  if (line ~ /^[[:space:]]*impact:/)     { v = line; sub(/^[[:space:]]*impact:/, "", v);     impact[nid] = trim(v) + 0 }
  if (line ~ /^[[:space:]]*confidence:/) { v = line; sub(/^[[:space:]]*confidence:/, "", v); conf[nid] = trim(v) + 0 }
  if (line ~ /^[[:space:]]*status:/)     { v = line; sub(/^[[:space:]]*status:/, "", v);     nstatus[nid] = trim(v) }
  # evidence_class (opt-in, 2026-09-02, Q_TESTEMUNHO_NAO_MEDIVEL_0804): `testimony` marca o nó cuja
  # fonte é RELATO (intenção, fato de campo fora do repo) — a única checagem disponível é o texto
  # que codificou o relato, circular por construção. Sem o marcador, esses nós passavam nos três
  # vereditos com carimbo fresco, indistinguíveis de um nó medido. Default (ausente) = measured.
  if (line ~ /^[[:space:]]*evidence_class:/) { v = line; sub(/^[[:space:]]*evidence_class:/, "", v); eclass[nid] = trim(v) }
  # provenance.method (2026-10-12, decisão do maestro sobre o selo do /meta:decide): só para reconhecer a decisão
  # SELADA PELO MAESTRO, que é done em DEV por natureza (ver o aviso decision-done-em-DEV abaixo).
  if (line ~ /^[[:space:]]+method:/) { v = line; sub(/^[[:space:]]+method:/, "", v); pmethod[nid] = trim(v) }
  if (line ~ /^[[:space:]]*verified_against:/) {
    v = line; sub(/^[[:space:]]*verified_against:/, "", v)
    if (nid in verifiedAgainst && verifiedAgainst[nid] != trim(v)) dupKey[nid "|verified_against"] = verifiedAgainst[nid] " -> " trim(v)
    verifiedAgainst[nid] = trim(v)
  }
  else if (line ~ /^[[:space:]]*verified_at:/) {
    v = line; sub(/^[[:space:]]*verified_at:/, "", v)
    # CHAVE REPETIDA: atribuição simples faz a ÚLTIMA vencer, em SILÊNCIO. Medido em 2026-08-12:
    # cinco nós deste repo carregavam DUAS linhas `verified_at:` (08-10 e 08-11) porque um carimbo
    # aplicado à mão INSERIU em vez de SUBSTITUIR. O comportamento estava correto POR ACIDENTE — o
    # arquivo afirmava duas verdades e nenhuma guarda olhava para isso (nem --integrity, nem
    # --schema, nem o lint). Registrar em vez de sobrescrever calado: o próximo carimbo ingênuo
    # criaria uma TERCEIRA linha e o grafo continuaria "verde".
    if (nid in verifiedAt && verifiedAt[nid] != trim(v)) dupKey[nid "|verified_at"] = verifiedAt[nid] " -> " trim(v)
    verifiedAt[nid] = trim(v)
  }
  # BI-TEMPORAL: `valid_from` (quando o FATO passou a valer) e `source_tier` (autoridade da fonte).
  # ⚠️ ATE 2026-09-22 O MOTOR NAO LIA NENHUM DOS DOIS — sinal de campo de um adotante (2026-09-10,
  # item 6), que mediu a gramatica prometendo bi-temporal contra um `grep` de ZERO no motor. A
  # massa, medida com ANCORA de campo (`^[[:space:]]+valid_from:`) no corpus de `git ls-files
  # '*.kg.yaml'`: 110 ocorrencias de `valid_from` em 9 grafos + 343 de `source_tier` = 453 campos
  # sem consumidor. O primeiro numero que escrevi aqui — 465/12/349 — saiu de um grep SEM ancora,
  # que conta prosa, label e trace citando o nome do campo: a passada adversarial o derrubou, e o
  # erro pertence a mesma classe que este commit existe para curar. Campo que ninguem le nao e
  # gramatica, e cerimonia: quem preenche acredita estar informando o motor, e nao esta.
  # A deteccao de CHAVE REPETIDA acima vale para os dois: um `valid_from` duplicado agora alimenta
  # um VEREDITO, entao o last-wins silencioso deixou de ser so ruido.
  else if (line ~ /^[[:space:]]*valid_from:/) {
    v = line; sub(/^[[:space:]]*valid_from:/, "", v)
    if (nid in validFrom && validFrom[nid] != trim(v)) dupKey[nid "|valid_from"] = validFrom[nid] " -> " trim(v)
    validFrom[nid] = trim(v)
    # A FORMA crua, antes do trim (que tira as aspas): só dígitos SEM aspas é inteiro para YAML.
    validFromBare[nid] = (v ~ /^[[:space:]]*[0-9]+[[:space:]]*$/)
  }
  else if (line ~ /^[[:space:]]*source_tier:/) {
    v = line; sub(/^[[:space:]]*source_tier:/, "", v)
    if (nid in sourceTier && sourceTier[nid] != trim(v)) dupKey[nid "|source_tier"] = sourceTier[nid] " -> " trim(v)
    sourceTier[nid] = trim(v)
  }
  # Proveniência inline: a MIGALHA `arquivo:linha` (suporte de campo 2026-07-17). Âncora
  # em ^…trace: — um match solto casaria com label que cita "trace:"/"TRACES_TO" (este repo fala
  # de rastreabilidade sobre si mesmo), false-positivando a origem. Foi o PROTÓTIPO da defesa acima.
  if (line ~ /^[[:space:]]*trace:/) { v = line; sub(/^[[:space:]]*trace:/, "", v); traceInline[nid] = trim(v) }
  # label: lê de $0 (não de `line`) de propósito — o texto do label pode conter `#` legítimo, e a
  # poda de comentário o truncaria. Match agora ancorado como os demais (antes casava solto e só o
  # sub era ancorado: numa linha de OUTRO campo que citasse "label:", o valor virava a linha inteira).
  if ($0 ~ /^[[:space:]]*label:/) { v = $0; sub(/^[[:space:]]*label:/, "", v); label[nid] = trim(v) }
  next
}

section == "edges" && /^[[:space:]]+- from:/ {
  ne++
  v = trim($0); sub(/^- from:/, "", v); efrom[ne] = trim(v)
  next
}
# ARESTAS/META — mesma ancoragem dos nós (2ª metade do fix; a 1ª cobriu só a seção `nodes`).
# Dois vetores reais que o match solto abria aqui:
#   (a) `to: D_migrate_to:v2` — `sub(/.*to:/)` recorta na ÚLTIMA ocorrência e devolve "v2":
#       nó inexistente → falso "aresta para nó inexistente" reprovando um grafo correto;
#   (b) `/on:/` casava QUALQUER linha contendo "on:" como substring — inclusive `reason:`
#       (reas·on:), que é campo válido da migalha TRACES_TO. Bastava uma aresta com `reason:`
#       para o atributo `on:` (evento gatilho de TRANSITIONS) ser lido do campo errado.
# Ancorar em posição de campo mata os dois. (O antigo `!/edge_type/` virou redundante: uma linha
# `edge_type:` não casa `^[[:space:]]*to:`.)
section == "edges" && /^[[:space:]]*to:/ { v = $0; sub(/^[[:space:]]*to:/, "", v); eto[ne] = trim(v); next }
section == "edges" && /^[[:space:]]*edge_type:/ { v = $0; sub(/^[[:space:]]*edge_type:/, "", v); etype[ne] = trim(v); next }
# GATILHO DE TRANSITIONS: `trigger:` (2026-10-07). A chave antiga era `on:`, e YAML 1.1 lê `on` como o
# BOOLEANO true — um leitor tipado via o evento órfão onde este radar (texto) via a ligação: dois
# leitores discordando do mesmo byte. O contrato formal do .kg.yaml, em curso, fixa perfil YAML 1.2
# restrito com `on` PROIBIDO. `on:` segue LIDO (grafo fora do corpus não quebra) e é ACUSADO como
# legado no --integrity; `eon` guarda o gatilho venha de qual chave vier.
section == "edges" && /^[[:space:]]*trigger:/ { v = $0; sub(/^[[:space:]]*trigger:/, "", v); eon[ne] = trim(v); next }
section == "edges" && /^[[:space:]]*on:/ { v = $0; sub(/^[[:space:]]*on:/, "", v); eon[ne] = trim(v); eonLegacy[ne] = 1; next }

# meta: campos de governança de frescor/schema (proposta #1/#2 — ADR kg-freshness-gate)
# A COLUNA DOS CAMPOS DE META é medida na PRIMEIRA chave de meta, e por isso esta regra vem ANTES de toda
# regra de meta com `next` (2026-11-22). Ela morava depois de schema_version, baseline e review_after: com um
# desses como 1a chave (a ordem mais comum de escrever), a coluna ficava em -1 e o review_after era descartado
# em SILÊNCIO, e o --validade dizia que o grafo não o declarava. Latente no corpus (200 grafos com
# review_after, 0 cegos: todos abrem o meta com outra chave), achado ao ler .kg.json com as chaves do topo em
# ordem alfabética (passada adversarial do fix/kg-radar-json).
section == "meta" && metaFieldIndent < 0 && /^[[:space:]]+[A-Za-z_][A-Za-z0-9_]*:/ {
  metaFieldIndent = match($0, /[^[:space:]]/) - 1
}
section == "meta" && /^[[:space:]]*schema_version:/ { v = $0; sub(/^[[:space:]]*schema_version:/, "", v); metaSchema = trim(v); next }
section == "meta" && /^[[:space:]]*baseline:/       { v = $0; sub(/^[[:space:]]*baseline:/, "", v);       metaBaseline = trim(v); next }
# ⚠️ `review_after` É LIDO AQUI DESDE 2026-09-18, e a razão veio de dois sinais de campo do mesmo
# adotante (2026-09-10 e 2026-09-11). O campo existe na gramática e em 16 grafos; quem o cobrava era
# só a REGRA 67 — SOFT, e no LINT. Então **quem rodava o radar nunca sabia que o grafo tinha vencido**,
# e o radar saía VERDE sobre conhecimento caduco. Nas palavras do sinal: *"não é feature nova, é parar
# de esconder"*. Não reprova (a doutrina do sinal é explícita: nada disso nasce bloqueando — gate que
# impede trabalho é contornado com --no-verify na primeira sexta-feira, e aí se perde o mecanismo E a
# informação). Avisa, onde todos olham.
# ⚠️ AS MESMAS DUAS GUARDAS DO `target:` — e a lição é que elas NAO se herdam por proximidade.
# A 1a redacao desta regra (2026-09-18) casava `^[[:space:]]*review_after:` solto, a TRINTA linhas
# do bloco que explica, para o `target:`, as tres portas que esse padrao abre. A passada adversarial
# do proprio PR reabriu as tres, e aqui a direcao e FAIL-OPEN (last-wins: um `review_after` futuro
# aninhado num submapa, num bloco literal, ou num `meta:` reaberto depois de `nodes:`, SOBRESCREVE o
# vencido e o grafo caduco sai verde). Campo novo em parser existente herda a superficie de ataque
# do parser, nunca as curas dele.
section == "meta" && metaClosed == 0 && /^[[:space:]]+review_after:/ {
  if (match($0, /[^[:space:]]/) - 1 == metaFieldIndent) {
    v = $0; sub(/^[[:space:]]*review_after:/, "", v); sub(/[[:space:]]+#.*$/, "", v)
    metaReviewAfter = trim(v)
  }
  next
}
# `target:` é o que faz de um arquivo uma PROPOSTA: ele declara o grafo vivo onde o conteúdo vai
# aterrissar. Ver a GUARDA DE MODO PROPOSTA na INTEGRIDADE para o que isso muda — e o que não muda.
# ── O GATILHO DA PROPOSTA, e ele é ESTREITO DE PROPÓSITO ──────────────────────────────────────
# A 1ª versão casava `^[[:space:]]*target:` — qualquer indentação, em qualquer lugar de `meta:`.
# A passada adversarial de 2026-09-11 abriu TRÊS portas de ativação acidental num grafo vivo, e as
# três reprovam pelo mesmo motivo: um relaxamento de gate nunca pode ser ligado por acidente.
#   (a) `target:` ANINHADO em sub-mapa (`meta: → migracao: → target:`) ligava o modo;
#   (b) `target:` dentro de um bloco literal (`nota: |`) ligava o modo — e esta é a classe que este
#       arquivo DECLARA ter curado em l.246-258. A ancoragem cobre contra SUBSTRING, não contra
#       prosa indentada que começa com o token. Nos campos antigos (schema_version/baseline) a
#       falha cai para o lado barulhento; neste ela cai para o lado FAIL-OPEN;
#   (c) `meta:` REABERTO depois de `nodes:` desligava as duas cobranças com duas linhas no fim de
#       qualquer grafo.
# As três curas, na ordem em que fecham:
#   1. `metaClosed` — só o PRIMEIRO bloco meta conta, e ele acaba quando `nodes:`/`edges:` abre;
#   2. `metaFieldIndent` — `target:` só vale na MESMA indentação dos outros campos diretos de meta,
#      travada pelo primeiro campo visto. Isto fecha (a) E (b) de uma vez: sub-mapa é mais fundo, e
#      conteúdo de bloco literal também — por construção da gramática YAML.
# A indentação do primeiro campo direto de `meta:` trava a régua. Só ela — e isto é resultado de
# MEDIÇÃO, não de economia: a 1ª versão desta cura rastreava blocos literais (`nota: |`) em
# paralelo, e a varredura de mutação mostrou que desligar esse rastreio NÃO muda veredito nenhum.
# É redundante por construção: conteúdo de bloco YAML é sempre MAIS indentado que a chave que o
# abre, logo nunca casa a indentação de um campo direto. Guarda que não pode rejeitar nada é
# exatamente o que esta onda está removendo do resto da casa — não vou deixá-la aqui.
# (a regra que mede a coluna dos campos de meta mora ANTES do schema_version: ver o comentário lá)

# COMENTÁRIO INLINE SAI. `target:` é um CAMINHO que a selagem consome, e o exemplo do próprio
# README traz ` # ← o gatilho` na mesma linha: sem esta poda o valor vira caminho+comentário. O
# padrão é o do YAML — só ESPAÇO seguido de `#` abre comentário, então `a#b` continua inteiro.
section == "meta" && metaClosed == 0 && /^[[:space:]]+target:/ {
  if (match($0, /[^[:space:]]/) - 1 == metaFieldIndent) {
    v = $0; sub(/^[[:space:]]*target:/, "", v); sub(/[[:space:]]+#.*$/, "", v); metaTarget = trim(v)
    metaTargetSeen = 1
  }
  next
}

END {
  VN = "entity claim decision question evidence artifact state event rule invariant policy"
  VE = "SUPPORTS REFUTES SUPERSEDES CAUSES DEPENDS_ON TRACES_TO HAS_STATE TRANSITIONS EMITS CONSTRAINS READS WRITES"
  VX = " SUPERSEDES CONSTRAINS SUPPORTS REFUTES TRACES_TO DEPENDS_ON "   # external_edges (contrato v4.3): lista fechada, casamento por palavra inteira
  VP = "DEV PROD"
  VL = "audit domain"
  problems = 0

  # ── GUARDA DE LEGIBILIDADE (o radar tem que saber que NÃO SABE) ────────────────────────────
  # Zero nós extraídos = o radar não leu o arquivo. Sem esta guarda, todo veredito abaixo é
  # VACUOSAMENTE verdadeiro ("não há contradição em conjunto vazio") e o gate fica verde guardando
  # NADA — o falso-verde que o sinal de campo (2026-07-17) pegou num CI regulado, onde
  # "o gate de rastreabilidade estava verde" é frase que aparece em auditoria. Nenhum KG legítimo
  # tem zero nós. Mesma classe do bug do jq (2026-07-01): guarda que falha na direção do silêncio —
  # lá fail-closed (barulhento, pego no mesmo dia), aqui fail-open (silencioso, durou commits).
  # Reprova ANTES de opinar: o selo (meta.schema_version) atesta a intenção do gerador, não a forma
  # do artefato, por isso ele não salva — a forma só se verifica parseando.
  if (nn == 0) {
    print "══ LEGIBILIDADE — o radar conseguiu ler o arquivo? (✗ reprova) ══"
    if (nodeSectionLines > 0) {
      print "  ✗ gramática não reconhecida: a seção nodes: tem " nodeSectionLines " linha(s) de conteúdo,"
      print "    mas o radar extraiu 0 nós. Este radar entende nós como LISTA indentada:"
      print "        nodes:"
      print "          - id: <ID>"
      print "            node_type: <tipo>          # (não `type:`)"
      print "    e arestas como \"- from:\" INDENTADO + \"edge_type:\". Regenere na gramática canônica"
      print "    (ver /meta:kg) ou corrija o gerador."
    } else {
      print "  ✗ nenhum nó encontrado: seção nodes: ausente ou vazia — isto não é um .kg.yaml legível."
    }
    if (metaSchema != "") {
      print "  NOTA: o arquivo declara schema_version \"" metaSchema "\", mas o SELO atesta a INTENÇÃO do"
      print "        gerador, não a FORMA do artefato — por isso ele não pegou isto."
    }
    print "  Abortando sem opinar: um veredito de integridade aqui seria vacuoso (falso-verde)."
    print ""
    exit 1
  }

  # layer default (retrocompat: grafo sem layer = 100% audit)
  for (i = 1; i <= nn; i++) {
    id = order[i]
    if (layer[id] == "") layer[id] = "audit"
    if (layer[id] == "domain") hasDomain = 1
  }

  # grau (centralidade MVP) + contradições + agregados de domínio
  for (i = 1; i <= ne; i++) {
    deg[efrom[i]]++; deg[eto[i]]++
    if (etype[i] == "REFUTES")     refutedBy[eto[i]]++
    # SUPERSEDES só ACUSA se o superseder está VIVO — ver supersederCount(). Superseder `open`
    # significa relação ainda não assentada, e o alvo legitimamente segue confirmado até que ela
    # assente (medido 2026-08-05: dos 15 alvos não-reconciliados do corpus, 1 — E_engine_measured —
    # tinha superseder `open`; acusá-lo seria cobrar reconciliação de superação que ninguém fechou).
    # Era ALLOWLIST de um valor até 2026-08-07, e por isso engolia superseder `drifted` — defeito
    # LATENTE (0 ocorrências no corpus), demonstrado na fixture supersedes-mixed, não em campo.
    if (etype[i] == "SUPERSEDES" && supersederCount(nstatus[efrom[i]])) supersededByLive[eto[i]]++
    if (etype[i] == "TRANSITIONS") { transOut[efrom[i]]++; transIn[eto[i]]++ }
    if (etype[i] == "HAS_STATE")   ownedState[eto[i]]++
    if (etype[i] == "TRACES_TO")   traceOut[efrom[i]]++
    if (etype[i] == "READS")       readsOut[efrom[i]]++
    if (eon[i] != "")              { onUsed[eon[i]] = 1; deg[eon[i]]++ }  # trigger: (ou on: legado) conecta o evento (não é órfão)
    outDeg[efrom[i]]++
  }
  # a ponta local de uma aresta externa conta como ligação (contrato v4.3): sem isto, um nó ligado só
  # a outro grafo saía "órfão (grau 0)" num grafo que o contrato aprova
  for (i = 1; i <= nx; i++) if (xlocal[i] != "") deg[xlocal[i]]++

  if (mode == "--triples") {
    for (i = 1; i <= ne; i++) {
      t = efrom[i] " " etype[i] " " eto[i]
      if (eon[i] != "") t = t " trigger " eon[i]
      print t
    }
    exit 0
  }

  # Irmão-MÁQUINA do --freshness (como --triples é do grafo): a fila de re-verificação, em TSV.
  # Existe porque a saída humana do --freshness é prosa pt-BR com emoji — parseá-la para
  # alimentar um fluxo seria frágil por construção. Uma linha por nó frescor-rastreado e VIVO.
  #
  # ORDEM: atenção desc — MESMA fórmula do --radar (impact × confidence × statusFactor × (1+grau)).
  # A decisão que carrega peso aqui: o escopo NÃO é "o que o radar flagou". O caso que motivou o
  # fluxo (C_ancestor_cap_zeroes_floors do grafo do M2) tem verdict OK — carimbo do dia, alvo
  # declarado, os três vereditos passam — e MENTE assim mesmo. Filtrar por flagado nasceria cego
  # ao caso fundador. O carimbo diz se a SSOT está bem-formada; a atenção diz o que custa caro
  # estar errado. Re-verifica-se pelo CUSTO DO ERRO, não pela ausência do carimbo.
  if (mode == "--freshness-tsv") {
    # PRIMEIRA PASSADA — calcula atenção e ELEGE quem entra. A segunda passada emite ORDENADO.
    # POR QUE EXISTE (achado de revisão adversarial, 2026-08-06): o cabeçalho deste bloco DECLARA
    # "ORDEM: atenção desc — MESMA fórmula do --radar" desde que nasceu, e a implementação iterava
    # `order[i]` — ORDEM DE ARQUIVO. O `asorti()` só existia no --radar. Ou seja: o instrumento que
    # esta casa usa para medir declarado-vs-verificado tinha, ele mesmo, uma declaração não
    # verificada. Medido no grafo da VPS: ENT_logto (14.25) saía ANTES de ENT_whatsapp (14.40).
    # O dano não é cosmético: quem consome a fila corta em --top N, e um corte sobre ordem errada
    # descarta o nó de MAIOR atenção. E numa corrida serial a ordem decide qual worker aprende
    # primeiro — foi essa ambiguidade que quase inverteu a conclusão do M8.
    for (i = 1; i <= nn; i++) {
      id = order[i]
      if (plane[id] != "PROD" && verifiedAgainst[id] == "") continue
      if (nstatus[id] == "superseded" || nstatus[id] == "refuted") continue   # história, não SSOT viva
      sf = statusFactor(nstatus[id]); if (sf < 0) sf = 0
      att[id] = impact[id] * conf[id] * sf * (1 + deg[id])
      elegivel[id] = 1
    }
    fn = asorti(att, fsorted, "@val_num_desc")
    for (i = 1; i <= fn; i++) {
      id = fsorted[i]
      if (!(id in elegivel)) continue
      if (verifiedAt[id] == "") verdict = "STALE-MISSING"
      else if (eclass[id] == "testimony") verdict = "TESTIMONY"   # não re-verificável por máquina — consumidor NÃO enfileira
      else if (verifiedAgainst[id] == "" && ntype[id] == "claim") verdict = "UNANCHORED"
      else if (metaBaseline != "" && verifiedAt[id] "" < metaBaseline "") verdict = "STALE-OLD"
      else verdict = "OK"
      printf "%s\t%s\t%s\t%s\t%s\t%s\t%.2f\t%s\t%s\t%s\t%s\n",
        id, ntype[id], plane[id], nstatus[id], impact[id], conf[id], att[id],
        (verifiedAt[id] == "" ? "-" : verifiedAt[id]),
        (verifiedAgainst[id] == "" ? "-" : verifiedAgainst[id]),
        (traceInline[id] == "" ? "-" : traceInline[id]),
        verdict
    }
    exit 0
  }

  # ══ A FILA COMPLETA DE TRABALHO ABERTO, LEGÍVEL POR MÁQUINA ═══════════════════════════════════
  # Irmão-MÁQUINA do `--state`, como o `--freshness-tsv` é do `--freshness`. E existe porque o
  # `--state` NÃO PODE servir a este consumidor, por duas decisões que estão CERTAS lá e são
  # venenosas aqui:
  #   · ele EXCLUI o top-10 do radar por construção (é o que o faz complementar, e está escrito no
  #     bloco dele que sem isso 51% da saída — e 100% num grafo — repetia o radar);
  #   · ele TRUNCA em 7 linhas, porque é display humano.
  # Medido no corpus: 584 nós de trabalho aberto em 46 grafos, e o único modo de leitura mostra 7.
  # Navegar o próprio backlog era impossível, e toda priorização feita assim era opinião.
  #
  # ORDEM: atenção desc — MESMA fórmula do `--radar`, e pelo mesmo motivo do `--freshness-tsv`:
  # quem consome uma fila corta em `--top N`, e corte sobre ordem errada descarta o de maior peso.
  #
  # ESCOPO POR ARQUIVO, de propósito: o radar lê um grafo por vez (arestas não cruzam arquivo). A
  # fila do corpus é o laço de quem chama — por isso a 1ª coluna é o ARQUIVO, sem a qual o id
  # sozinho não localiza nada num corpus de 57 grafos.
  if (mode == "--open-tsv") {
    for (i = 1; i <= nn; i++) {
      id = order[i]
      if (!trabalhoPendente(nstatus[id])) continue
      # ⚠️ STATUS DESCONHECIDO SOBE, NAO AFUNDA — e a diferenca entre fail-visible e fail-quiet.
      # O comentario do `trabalhoPendente` promete que "um status NOVO entra na fila por default".
      # Ele entrava — e o clamp em 0 o mandava para o FIM da fila ordenada por atencao, que e
      # exatamente onde o `--top N` corta. Medido: no com `status: blocked` e impact 5 saia em 16o de
      # 17, abaixo de nos de impact 1. Promessa de visibilidade entregando invisibilidade por
      # afundamento — o mesmo modo de falha que o comentario do `refuted` neste arquivo ja nomeia
      # ("apaga o sinal em vez de perde-lo"). 1.3 e a MESMA escolha ja tomada para `drifted`, e pelo
      # mesmo motivo: status fora do enum e pergunta aberta sobre o proprio enum.
      # Escopo LOCAL ao --open-tsv de proposito: mexer no clamp do --radar/--state mudaria a janela
      # de top-10 e quebraria a complementaridade que funda o --state.
      sf3 = statusFactor(nstatus[id]); if (sf3 < 0) sf3 = 1.3
      oatt[id] = impact[id] * conf[id] * sf3 * (1 + deg[id])
      oelegivel[id] = 1
    }
    on = asorti(oatt, osorted, "@val_num_desc")
    for (i = 1; i <= on; i++) {
      id = osorted[i]
      if (!(id in oelegivel)) continue
      printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%.2f\t%s\t%s\t%s\t%s\n",
        arq, id, ntype[id], (plane[id]=="" ? "-" : plane[id]), (nstatus[id]=="" ? "-" : nstatus[id]), impact[id], conf[id], oatt[id],
        (verifiedAt[id] == "" ? "-" : verifiedAt[id]),
        (traceInline[id] == "" ? "-" : traceInline[id]),
        (nstatus[id] == "" ? "SEM-STATUS" : (statusFactor(nstatus[id]) < 0 ? "STATUS-DESCONHECIDO" : "-")),
        label[id]
    }
    exit 0
  }

  # ══ O VETOR DE PESOS — TODOS os nós, para comparação entre motores ═══════════════════════════
  # Nasceu de uma passada adversarial que derrubou a versão anterior da paridade do `kg-view`, e o
  # que ela derrubou vale escrito porque é uma armadilha geral, não um bug local: comparar duas
  # implementações por um ESCALAR AGREGADO (a soma dos pesos) não prova que elas concordam.
  #   · o cancelamento é EXPLORÁVEL, e foi medido: uma lente que troca os pesos de dois nós inverte
  #     a ORDEM DE URGÊNCIA e a soma continua idêntica — 10.40+8.00 == 8.00+10.40, guarda VERDE;
  #   · e a soma só cobria os nós EM ABERTO: 4 dos 7 valores do enum (`confirmed`/`done`/
  #     `superseded`/`refuted`) ficavam fora, então divergir neles saía verde por construção.
  # Por isso aqui é VETOR, e é o corpo INTEIRO: quem compara faz `diff` das duas listas e qualquer
  # divergência aparece com o id ao lado. De quebra some a razão de o consumidor replicar a denylist
  # de escopo — cópia de regra que existia só para poder somar.
  #
  # ORDEM POR ID (não por atenção): o consumidor é `diff`, que precisa de ordem ESTÁVEL. Ordenar por
  # peso faria uma divergência de peso deslocar todas as linhas seguintes e o diff apontaria o
  # arquivo inteiro em vez do nó culpado.
  # CLAMP EM 0, como o `--radar` e como a lente — NÃO o 1.3 do `--open-tsv`. O 1.3 é declaradamente
  # LOCAL à fila (fazer status desconhecido SUBIR em vez de afundar onde o `--top N` corta); aqui o
  # consumidor é a paridade, que compara a lente contra o PAINEL. Usar 1.3 faria toda divergência de
  # status-fora-do-enum acusar peso, sem que nenhuma das duas implementações estivesse errada.
  # --status-tsv — `id<TAB>status` de TODOS os nós, inclusive os de atenção ZERO.
  # POR QUE EXISTE (2026-09-06): o `--freshness-tsv` OMITE o nó de atenção 0 (todo `refuted`), e o
  # `kg-realign-project.sh` precisava justamente do status do SUPERADOR para aplicar o mesmo critério
  # que este arquivo já aplica na reconciliação (`supersederCount`: superador morto não conta). Sem um
  # feed completo, o realign acusava drift tipo-(c) PERMANENTE num grafo que este radar dava ✅ — duas
  # doutrinas na mesma casa, sobre o mesmo grafo. Feed novo e aditivo; nenhum consumidor existente muda.
  if (mode == "--status-tsv") {
    for (i = 1; i <= nn; i++) printf "%s\t%s\n", order[i], nstatus[order[i]]
    exit 0
  }

  # --parity-tsv: o vetor de pesos e a INTEGRIDADE numa passada só, separados por `#weights` e `#integrity`. É o que o
  # `kg-view.sh --assert-parity` compara, em todo grafo, a cada lint: eram duas chamadas deste script por grafo. Com
  # nó legível, cada metade é a saída do modo próprio, e o exit é o do --integrity (bancada: kg-view V7); sem nó, a recusa de
  # sempre, sem os separadores.
  if (mode == "--weights-tsv" || mode == "--parity-tsv") {
    if (mode == "--parity-tsv") print "#weights"
    for (i = 1; i <= nn; i++) {
      id = order[i]; sfw = statusFactor(nstatus[id]); if (sfw < 0) sfw = 0
      watt[id] = impact[id] * conf[id] * sfw * (1 + deg[id])
    }
    wn = asorti(watt, wsorted, "@ind_str_asc")
    for (i = 1; i <= wn; i++) printf "%s\t%.2f\n", wsorted[i], watt[wsorted[i]]
    if (mode == "--weights-tsv") exit 0
    print "#integrity"; mode = "--integrity"
  }

  if (mode == "--all" || mode == "--radar") {
    print "══ RADAR — atenção (peso × centralidade) ══"
    for (i = 1; i <= nn; i++) {
      id = order[i]; sf = statusFactor(nstatus[id]); if (sf < 0) sf = 0
      att[id] = impact[id] * conf[id] * sf * (1 + deg[id])
    }
    n = asorti(att, sorted, "@val_num_desc")
    top = (n < 10) ? n : 10
    for (i = 1; i <= top; i++) {
      id = sorted[i]
      if (att[id] <= 0) break
      printf "  %5.1f  %-18s %s(%s/%s)  %s\n", att[id], id, ntype[id], plane[id], nstatus[id], label[id]
    }
    print ""
  }

  # ESTADO — a fila de abertos. Irmão do RADAR: mesma fórmula de atenção, escopo invertido.
  # O RADAR responde "o que pesa"; o ESTADO responde "o que falta". Um nó `confirmed` de impacto 5
  # domina o primeiro e não tem nada a fazer no segundo.
  #
  # APOSTA DECLARADA (2026-08-06) — este modo não nasce de pull medido, e sim da convicção de que
  # a sessão que abre um grafo quer ver o que segue aberto nele. O que o mataria está escrito:
  # 5 aberturas de sessão com o --state na saída e ZERO id citado seguido de ação. Nesse caso o
  # modo sai do caminho padrão (do --all) e o aprendizado e que `status: open` e RESIDUO, nao
  # estado de trabalho — o que mataria a classe inteira "projetar estado a partir de status".
  # A EXCLUSÃO DO TOP-10 NÃO É DETALHE — É O QUE FAZ O MODO EXISTIR. Medido na 1ª versão, que
  # ordenava todos os `open` por atenção: 51% do que ela exibia JÁ estava no --radar, e num grafo
  # (m3-federation-admin) a sobreposição era de 100%. Ordenar por atenção traz de volta os mesmos
  # nós pesados que o radar mostra — o modo virava vista filtrada do que já se via. Excluindo o
  # top-10 por construção, o ESTADO passa a ser 100% complementar: só o que o radar AFUNDA.
  if (mode == "--all" || mode == "--state") {
    print "══ ESTADO — a fila de abertos (o que o RADAR afunda) ══"
    for (i = 1; i <= nn; i++) {                       # atenção de TODOS (o --radar pode não ter rodado)
      id = order[i]; sf2 = statusFactor(nstatus[id]); if (sf2 < 0) sf2 = 0
      ratt[id] = impact[id] * conf[id] * sf2 * (1 + deg[id])
    }
    rn = asorti(ratt, rord, "@val_num_desc")
    rtop = (rn < 10) ? rn : 10
    for (i = 1; i <= rtop; i++) if (ratt[rord[i]] > 0) noRadar[rord[i]] = 1
    nopen = 0
    for (i = 1; i <= nn; i++) {
      id = order[i]
      if (!trabalhoPendente(nstatus[id])) continue    # DENYLIST: `drifted`/`unverifiable` SAO trabalho
      nopen++
      if (id in noRadar) continue                    # já visível no RADAR — não repetir
      satt[id] = ratt[id]
    }
    sn = asorti(satt, sord, "@val_num_desc")
    if (nopen == 0)      print "  ✅ nada em aberto neste grafo"
    else if (sn == 0)    printf "  ✅ os %d aberto(s) deste grafo já aparecem no RADAR acima\n", nopen
    else {
      stop = (sn < 7) ? sn : 7
      for (i = 1; i <= stop; i++) {
        id = sord[i]
        printf "  %5.1f  %-24s %s  %s\n", satt[id], id, ntype[id], label[id]
      }
      if (sn > stop) printf "  … e mais %d fora do radar — %d aberto(s) no total\n", sn - stop, nopen
    }
    print ""
    delete satt; delete sord; delete ratt; delete rord; delete noRadar
  }

  if (mode == "--all" || mode == "--reconcile") {
    print "══ RECONCILIAÇÃO — REFUTES / SUPERSEDES ══"
    found = 0
    for (i = 1; i <= ne; i++)
      if (etype[i] == "REFUTES" || etype[i] == "SUPERSEDES") {
        found++
        printf "  %-10s %s → %s\n", etype[i], efrom[i], eto[i]
        printf "             ∟ alvo: %s\n", label[eto[i]]
      }
    if (!found) print "  (nenhuma — grafo sem auto-correções registradas)"

    # ⚠ ALVO NÃO-RECONCILIADO — o buraco que a INTEGRIDADE não cobre.
    #
    # POR QUE EXISTE (medido 2026-08-05): a linha 438 cobra contradição SÓ para REFUTES. SUPERSEDES
    # passa em silêncio — e de 137 arestas SUPERSEDES no corpus, 15 apontam para um alvo que segue
    # `confirmed` ou `open`. Duas decisões de impacto 5 vivem hoje superadas e confirmadas ao mesmo
    # tempo, sem um único aviso.
    #
    # POR QUE ⚠ E NÃO ✗ (a refutação que forjou esta forma): o remédio óbvio — virar o status —
    # PRODUZ DADO ERRADO em boa parte dos casos. `statusFactor(superseded)` = 0.2 corta 80% da
    # atenção e a linha 226 tira o nó do frescor; 6 dos 15 alvos estão no top-10 do próprio grafo e
    # sairiam. Há casos em que o superseder apenas REFINA (o alvo segue vigente — é `CONSTRAINS`,
    # já no enum da linha 148 e idioma dominante no grafo do M2: 43 CONSTRAINS contra 14 SUPERSEDES)
    # e casos em que o alvo era PERGUNTA respondida (fecha como `done`, não como história superada).
    # Um gate HARD que compra verde CORROMPENDO o grafo é o verde falso invertido. Por isso: nomeia,
    # não reprova. `problems` fica intocado.
    #
    # PROMOÇÃO A ✗ HARD: gated. Gatilho escrito — um 16º caso aparecer DEPOIS da triagem dos 15.
    swarn = 0
    for (i = 1; i <= nn; i++) {
      id = order[i]
      if (supersededByLive[id] > 0 && pendingTarget(nstatus[id], ntype[id])) {
        if (ntype[id] == "question")
          printf "  ⚠ %s: pergunta RESPONDIDA segue status=%s — fechar como `done` (respondida ≠ superada)\n", id, nstatus[id]
        else
          printf "  ⚠ %s: recebe SUPERSEDES e segue status=%s — reconciliar: `superseded` se deixou de valer · `CONSTRAINS` se o superseder apenas REFINA · ou justificar por escrito\n", id, nstatus[id]
        swarn++
      }
    }
    if (found && swarn == 0) print "  ✅ nenhum alvo de SUPERSEDES ficou por reconciliar"

    # ⚠ DECISÃO `done` EM DEV (2026-10-06, sinal de campo de um adotante, operador MU-18): a gramática diz que
    # `decision` só vira `done` verificada em PROD, e o motor só rebaixava a atenção (DEV/done = 0,5), sem
    # aviso — 20 de 20 mutações passaram caladas. ⚠ AGREGADO, não um por nó: o corpus tem 95 casos em 36
    # grafos, e 95 linhas por leitura ensinariam a ignorar o aviso. Não reprova (`problems` intocado).
    ndd = 0; ddids = ""; ndm = 0
    for (i = 1; i <= nn; i++) {
      id = order[i]
      # EXCEÇÃO (2026-10-12, decisão do maestro): decisão selada pelo maestro (método "testemunho: decisão do
      # maestro…", o que o kg-decide-seal.sh grava) é conhecimento de ADOTAR, não claim verificada em produção — e
      # em PROD o contrato a acusaria de testimony-in-prod. Ela fica em DEV e não entra no aviso; PROD continua
      # exigindo medição. Sinal de campo do adotante KG-SSOT, que achou a contradição em dogfood. Desde o
      # contrato v4.16 a classe aceita também a forma canônica em inglês (`testimony: decisão do maestro…`).
      if (ntype[id] == "decision" && nstatus[id] == "done" && plane[id] == "DEV" && pmethod[id] ~ /^["\x27]?(testimony|testemunho): decisão do maestro/) { ndm++; continue }
      if (ntype[id] == "decision" && nstatus[id] == "done" && plane[id] == "DEV") {
        ndd++
        if (ndd <= 5) ddids = ddids (ddids == "" ? "" : ", ") id
      }
    }
    if (ndm > 0) printf "  · %d decisão(ões) selada(s) pelo maestro em DEV (testemunho do selo, aceita por desenho)\n", ndm
    if (ndd > 0)
      printf "  ⚠ decision-done-em-DEV: %d decisão(ões) `done` com plane: DEV (%s%s) — a gramática pede `done` verificada em PROD: promova o plane com verified_at, ou volte a open\n", ndd, ddids, (ndd > 5 ? ", …" : "")
    print ""
  }

  if (mode == "--all" || mode == "--domain") {
    print "══ RADAR-DE-DOMÍNIO — completude da camada domain (⚠ atenção, não reprova) ══"
    if (!hasDomain) {
      print "  (camada domain ausente — grafo puramente epistêmico/audit)"
      print ""
    } else {
      warns = 0
      for (i = 1; i <= nn; i++) {
        id = order[i]
        if (layer[id] != "domain") continue
        # 1. estado-absorvente: recebe TRANSITIONS mas nenhuma sai (limbo? terminal legítimo? decidir)
        if (ntype[id] == "state" && transIn[id] > 0 && transOut[id] == 0) {
          print "  ⚠ estado-absorvente: " id " (recebe TRANSITIONS, nenhuma sai — limbo ou terminal legítimo?)"; warns++
        }
        # 2. EVENT-sem-efeito: evento que não dispara nada (sem aresta de saída e sem uso em on:)
        if (ntype[id] == "event" && outDeg[id] == 0 && !(id in onUsed)) {
          print "  ⚠ EVENT-sem-efeito: " id " (não origina aresta nem dispara TRANSITIONS via on:)"; warns++
        }
        # 3. STATE-sem-dona: estado que nenhuma entity possui via HAS_STATE
        if (ntype[id] == "state" && ownedState[id] == 0) {
          print "  ⚠ STATE-sem-dona: " id " (nenhuma entity o possui via HAS_STATE)"; warns++
        }
        # 4. RULE-sem-trace: regra/invariante/política não ancorada no código
        if ((ntype[id] == "rule" || ntype[id] == "invariant" || ntype[id] == "policy") && traceOut[id] == 0) {
          print "  ⚠ RULE-sem-trace: " id " (sem TRACES_TO — regra não ancorada em artefato)"; warns++
        }
        # 5. fonte-única: nó de domínio lendo de 2+ fontes (ADR design-extends-kg — atom-map)
        if (readsOut[id] > 1) {
          print "  ⚠ fonte-única violada: " id " (" readsOut[id] " arestas READS saindo — 1 átomo = 1 fonte)"; warns++
        }
      }
      if (warns == 0) print "  ✅ camada domain completa (sem lacunas nas 5 checagens)"
      print ""
    }
  }

  # ══ VALIDADE — o conhecimento deste grafo ainda vale? (⚠ atenção, NÃO reprova) ═════════════════
  # Nasceu de DOIS sinais do mesmo adotante (2026-09-10 §7 e 2026-09-11 §2), e a frase deles é o
  # desenho inteiro: *"não é feature nova, é parar de esconder"*. O campo `meta.review_after` está na
  # gramática e em 16 grafos; quem o cobrava era só a REGRA 67 — SOFT, e no LINT. Quem rodava o radar
  # via VERDE sobre conhecimento caduco, o que é pior que não ter o campo: é um painel que afirma
  # saúde sem ter olhado para a validade.
  # NÃO REPROVA, por doutrina explícita do sinal: *"nada disso nasce bloqueando — um gate que impede
  # trabalho é contornado com --no-verify na primeira sexta-feira, e aí se perde o mecanismo E a
  # informação"*. A métrica de saúde é o número diminuindo, como em toda catraca desta casa.
  # ⚠️ O "NÃO MEDIDA" NASCEU NO MODO QUE NINGUEM CHAMA — e isso anulava metade da cura. A 1a redacao
  # so declarava a ausencia em `--validade`, um modo com ZERO chamadores no repo; em `--all` (o
  # default, e o que os 97 sitios usam) o radar ficava MUDO diante de grafo sem `review_after`.
  # Medido no corpus vivo: 131 grafos, 25 falam, 106 calam. A frase do comentario acima — "a guarda
  # declara que nao sabe, em vez de passar em silencio" — valia so onde ninguem olhava, que e
  # exatamente a classe que este trabalho inteiro persegue: a guarda dizendo mais do que faz.
  # Agora a ausencia e declarada TAMBEM em `--all`, em uma linha (o painel nao vira muro de texto).
  if (mode == "--all" || mode == "--validade") {
    # ⚠️ `hoje` VAZIO nao e "hoje": sem ele toda comparacao de string vira verde. Declara e para.
    if (hoje !~ /^[0-9]{4}-[0-9][0-9]-[0-9][0-9]$/) {
      print "══ VALIDADE — o conhecimento ainda vale? ══"
      print "  ⚠ a data de HOJE não chegou legível ao radar — a validade NÃO FOI MEDIDA."
      print "    (sem referência não há comparação; a guarda declara, nunca aprova por omissão)"
      print ""
    } else if (metaReviewAfter == "") {
      print "══ VALIDADE — o conhecimento ainda vale? ══"
      print "  ⚠ este grafo não declara meta.review_after — a validade NÃO FOI MEDIDA aqui."
      if (mode == "--validade") {
        print "    (a guarda declara que não sabe, em vez de passar em silêncio)"
      }
      print ""
    } else if (metaReviewAfter !~ /^[0-9]{4}-[0-9][0-9]-[0-9][0-9]$/) {
      # ⚠️ SEM ESTE RAMO A COMPARACAO E DE STRING CRUA, e ela aprova lixo: `em breve` e `2026-9-8`
      # (nao zero-padded, vencido ha 10 dias) saiam AMBOS como "dentro da validade". A cura ja existia
      # no proprio repo — a REGRA 67 (Grafo de pesquisa com REVISITA carimbada) exige AAAA-MM-DD no
      # lint; o radar e que comparava sem olhar a forma.
      print "══ VALIDADE — o conhecimento ainda vale? ══"
      print "  ⚠ meta.review_after ILEGÍVEL (" metaReviewAfter ") — esperado AAAA-MM-DD."
      print "    A validade NÃO FOI MEDIDA: comparar string crua aprovaria lixo e data sem zero à"
      print "    esquerda (2026-9-8 é MENOR que 2026-09-18 como texto, e está vencida há 10 dias)."
      print ""
    } else {
      print "══ VALIDADE — o conhecimento ainda vale? (⚠ atenção, não reprova) ══"
      if (metaReviewAfter < hoje) {
        print "  ⚠ REVISITA VENCIDA: meta.review_after " metaReviewAfter " < hoje " hoje
        print "    O grafo inteiro pode estar caduco. Re-meça os nós plane:PROD (/meta:kg-freshness)"
        print "    e o externo (/onion-research --revisit); depois carimbe review_after de novo."
        print "    ⚠ RE-TESTAR, nunca RE-CARIMBAR: carimbo sem medição é reflexão falsa persistida."
      } else {
        print "  ✅ dentro da validade (review_after " metaReviewAfter " ≥ hoje " hoje ")"
      }
      print ""
    }
  }

  if (mode == "--all" || mode == "--provenance") {
    # ══ BI-TEMPORAL — o fato e a verificação são datas DIFERENTES (⚠ atenção, não reprova) ══
    # A gramática promete `valid_from` (quando o fato passou a valer) ≠ `verified_at` (quando EU o
    # verifiquei), mais `source_tier` (autoridade). O motor não lia nenhum até 2026-09-22 — 453
    # campos no corpus sem consumidor. Esta seção é o mínimo que os torna LOAD-BEARING.
    # DUAS medidas, e cada uma DECLARA o que não alcançou (a seção VALIDADE acima já tinha este
    # molde — `ILEGÍVEL … NÃO FOI MEDIDA` — e a 1ª versão desta seção não o copiou: 65 dos 110 nós
    # caem no gate de formato, e ela imprimia ✅ sobre ZERO comparação em 3 grafos reais):
    #   (a) ordem — verificar um fato ANTES de ele passar a valer é impossível, e denuncia carimbo
    #       copiado ou data trocada. Compara na GRANULARIDADE QUE O DADO TEM: a 1ª versão exigia
    #       AAAA-MM-DD dos dois lados e, medido, isso deixava 65 dos 110 nós do corpus de fora —
    #       não por lixo (há ZERO lixo lá), mas porque `valid_from` legítimo vem em precisão
    #       REDUZIDA do próprio ISO-8601: `2026`, `2026-09`. Uma fonte que datou o fato pelo ano
    #       não tem dia para dar. Como ISO-8601 ordena lexicograficamente, truncar o mais preciso
    #       ao tamanho do mais grosso compara certo — e o que sobra de fato ilegível é DECLARADO
    #       (o molde `ILEGÍVEL … NÃO FOI MEDIDA` que a seção VALIDADE acima já tinha).
    #   (b) escala — `source_tier` fora de 1–10 é autoridade que o motor não consegue ler.
    if (mode == "--all") {
      _bt_cov = 0; _bt_cmp = 0; _bt_unread = 0; _bt_bad = ""; _bt_tier = 0; _bt_tierbad = ""
      for (i in validFrom) {
        if (validFrom[i] == "") continue
        _bt_cov++
        _vf = validFrom[i]; gsub(/^["\047]|["\047]$/, "", _vf)
        _va = (i in verifiedAt) ? verifiedAt[i] : ""; gsub(/^["\047]|["\047]$/, "", _va)
        if (_vf !~ /^[0-9]{4}(-[0-9][0-9](-[0-9][0-9])?)?$/ \
            || _va !~ /^[0-9]{4}(-[0-9][0-9](-[0-9][0-9])?)?$/) { _bt_unread++; continue }
        _bt_cmp++
        # granularidade comum = o mais CURTO dos dois (ISO-8601 ordena por prefixo)
        _g = (length(_vf) < length(_va)) ? length(_vf) : length(_va)
        if (substr(_va, 1, _g) < substr(_vf, 1, _g)) {
          _bt_bad = _bt_bad "\n    ✗ " i ": verified_at " _va " ANTES de valid_from " _vf
        }
      }
      for (i in sourceTier) {
        if (sourceTier[i] == "") continue
        _bt_tier++
        if (sourceTier[i] !~ /^([1-9]|10)$/) {
          _bt_tierbad = _bt_tierbad "\n    ✗ " i ": source_tier " sourceTier[i] " fora da escala 1–10"
        }
      }
      if (_bt_cov > 0 || _bt_tier > 0) {
        print "══ BI-TEMPORAL — o fato ≠ a verificação (⚠ atenção, não reprova) ══"
        printf "  %d nó(s) com valid_from (%d comparável(is)) · %d com source_tier\n", _bt_cov, _bt_cmp, _bt_tier
        if (_bt_bad != "") {
          print "  ⚠ VERIFICAÇÃO ANTES DO FATO — impossível, e denuncia carimbo copiado:" _bt_bad
        } else if (_bt_cmp > 0) {
          printf "  ✅ nenhuma verificação anterior ao fato, nos %d par(es) comparável(is)\n", _bt_cmp
        }
        if (_bt_unread > 0) {
          printf "  ⚠ %d nó(s) com valid_from/verified_at ILEGÍVEL — a ordem NÃO FOI MEDIDA neles (esperado AAAA-MM-DD)\n", _bt_unread
        }
        if (_bt_tierbad != "") {
          print "  ⚠ source_tier FORA DA ESCALA — autoridade declarada que o motor não lê:" _bt_tierbad
        }
        print ""
      }
    }

    print "══ PROVENIÊNCIA — decisão ancorada em origem (⚠ atenção, não reprova) ══"
    # Completude da camada AUDIT: uma decisão deveria apontar PARA a sua origem — a aresta
    # TRACES_TO (ADR/artefato) ou a migalha `trace: arquivo:linha` inline. Sem NENHUMA das
    # duas, a decisão é uma afirmação sem chão: quem lê não consegue voltar ao "porquê". É
    # AVISO (não toca `problems`, não muda o exit) — o oposto do falso-verde: barulho honesto
    # sobre uma lacuna, não uma reprovação.
    pwarns = 0; ndec = 0
    for (i = 1; i <= nn; i++) {
      id = order[i]
      if (ntype[id] != "decision") continue
      # Decisão reconciliada (superseded/refuted) é HISTÓRIA, não SSOT viva — cobrar a origem
      # dela é ruído que treina o leitor a ignorar o aviso (mesmo racional do FRESCOR, dogfood
      # 2026-07-17). A guarda mira a decisão VIVA sem chão.
      if (nstatus[id] == "superseded" || nstatus[id] == "refuted") continue
      ndec++
      # A `provenance` estruturada (source não vazio) também é origem — é o que o contrato v4.1 diz
      # em integrity.untraced-decision ("sem trace, sem provenance e sem TRACES_TO"). Antes do
      # SAC-96 (2026-10-09) o radar cobrava 9 decisões de 4 grafos que já declaravam a fonte.
      if (traceOut[id] == 0 && traceInline[id] == "" && provSource[id] == "") {
        print "  ⚠ decisão-sem-proveniência: " id " (sem aresta TRACES_TO, sem campo trace: inline e sem provenance.source — origem não ancorada)"; pwarns++
      }
    }
    if (ndec == 0) print "  (nenhuma decisão viva no grafo — nada a verificar)"
    else if (pwarns == 0) print "  ✅ " ndec " decisão(ões) viva(s) com proveniência ancorada"
    print ""
  }

  if (mode == "--all" || mode == "--schema") {
    print "══ SCHEMA — versão da gramática do .kg.yaml (✗ reprova na divergência) ══"
    if (metaSchema == "") {
      print "  ⚠ schema_version ausente no meta: — declare schema_version: \"" radarSchema "\" (retrocompat: aceito por ora)"
    } else if (metaSchema != radarSchema) {
      print "  ✗ schema_version divergente: arquivo declara [" metaSchema "], radar entende [" radarSchema "] — rode kg migrate ou atualize o radar"
      problems++
    } else {
      print "  ✅ schema_version " metaSchema " (bate com o radar)"
    }
    # MULTI-DOCUMENTO (2026-10-06, sinal de campo de um adotante): este radar lê linha a linha e aceita
    # `---` no meio do arquivo; o kg-drive-project.sh e o kg-realign-project.sh usam parser YAML de
    # documento ÚNICO e recusam (exit 2). Aviso, não reprova: o arquivo é legível AQUI.
    if (docSeps >= 2) {
      print "  ⚠ multi-documento: " docSeps " separadores `---` — o /meta:drive e o kg-realign recusam este arquivo (parser de documento único); tire os `---` (os campos viram chaves de topo, nenhum dado muda)"
    }
    print ""
  }

  if (mode == "--all" || mode == "--freshness") {
    print "══ FRESCOR — SSOT re-verificada contra o vivo (⚠ atenção, não reprova) ══"
    # Rastreado por frescor = plane:PROD (alvo implícito: o artefato vivo) OU qualquer nó que
    # declare verified_against: (opt-in — nomeia o artefato MÓVEL que rastreia: branch/commit/
    # deploy/config). Um nó DEV que aponta p/ branch/commit também apodrece (sinal de campo
    # ssot-como-runtime, §2: C_CONSOLIDATION_MAP stale). Não inunda claims epistêmicos comuns.
    fwarns = 0; ntracked = 0; fsuppressed = 0; ftestimony = 0
    for (i = 1; i <= nn; i++) {
      id = order[i]
      if (plane[id] != "PROD" && verifiedAgainst[id] == "") continue
      # Nó já reconciliado (superseded/refuted) é HISTÓRIA, não SSOT viva: append-mostly o mantém
      # para auditoria, mas ninguém raciocina a partir dele — cobrar re-verificação é ruído que
      # treina o leitor a ignorar o aviso. Achado de dogfood (2026-07-17, re-verificação dos 24
      # nós de identidade): 4 nós recém-supersededos seguiam sendo cobrados.
      if (nstatus[id] == "superseded" || nstatus[id] == "refuted") continue
      ntracked++
      if (verifiedAt[id] == "") {
        print "  ⚠ STALE-MISSING: " id " (frescor rastreado — plane:PROD ou verified_against: — sem verified_at:; re-verifique contra o vivo)"; fwarns++
      } else {
        # UNANCHORED — o carimbo existe mas NÃO diz contra O QUÊ. "Verificado" sem alvo
        # declarado é declaração, não verificação: o radar não consegue julgar a semântica,
        # mas pode EXIGIR que o alvo seja escrito — e é escrevendo-o que o desalinhamento
        # fica legível a quem lê. Sinal de campo 2026-07-25 (adotante): nós com plane:PROD e
        # verified_at "porque um curl respondera" — mas o curl mediu o CORE e a claim era
        # sobre o ADOTANTE. O carimbo estava no artefato errado, e nada no arquivo denunciava.
        # UNANCHORED cobra quem AFIRMA — não quem ANCORA, nem quem PERGUNTA. Whitelist por
        # `node_type: claim`, mesmo idioma do bloco PROVENIÊNCIA (que filtra por `decision`).
        # MEDIDO nos 22 grafos do core (2026-07-26): sem o filtro são 275 avisos, 170 deles em
        # tipos que JÁ carregam a âncora por outro campo — 114 `evidence` (a evidência É a
        # âncora; 101 delas já trazem `trace:`), 17 `decision` (a proveniência já é cobrada no
        # bloco acima: dois nomes para a mesma obrigação), 21 `entity` (domínio ancora por
        # `trace:` + READS/WRITES, o contrato do modo `map`), 15 `artifact` (o nó NOMEIA o
        # alvo — alvo do alvo é tautologia) e 3 `question` (pergunta não afirma).
        # 275 avisos treinam o leitor a ignorar: é o mesmo racional que já pula superseded/refuted.
        # A guarda vive AQUI, no ramo, e NÃO como `continue` no laço: STALE-MISSING e STALE-OLD
        # continuam valendo para TODOS os tipos. (Um `continue` quebraria os casos (b)/(c)/(f)
        # do selftest, cujos sujeitos são `state` e `decision` — a suíte é a guarda desta guarda.)
        # Whitelist, não blacklist: ntype vazio/inválido já REPROVA na INTEGRIDADE (VN, exit 1).
        if (verifiedAgainst[id] == "" && ntype[id] == "claim") {
          print "  ⚠ UNANCHORED: " id " (verified_at " verifiedAt[id] " SEM verified_against:; declare o ALVO da claim — carimbo sem alvo não distingue verificado de declarado)"; fwarns++
        } else if (verifiedAgainst[id] == "") {
          fsuppressed++   # supressão CONTADA, nunca silenciosa — ver linha-resumo abaixo
        }
        if (eclass[id] == "testimony") {
          # TESTEMUNHO: re-carimbar seria circular (a fonte é o relato). Não cobra STALE-OLD; CONTA
          # em linha própria para o leitor saber que o carimbo fresco NÃO é medição.
          ftestimony++
        } else if (metaBaseline != "" && verifiedAt[id] "" < metaBaseline "") {
          print "  ⚠ STALE-OLD: " id " (verified_at " verifiedAt[id] " anterior à baseline " metaBaseline " — a verdade pode ter envelhecido)"; fwarns++
        }
      }
      # TESTIMONY-UNMARKED — o alvo declarado É um relato (`relato-*`) mas o nó não se classifica:
      # continua a passar por medido. Determinístico: só o vocabulário já usado por esta casa.
      # Só o PRIMEIRO token do alvo, e só quando ele COMEÇA por `relato` — um carimbo de censo que
      # CITA "relato-do-maestro-*" no texto não é relato (guarda-por-lista falha pelo vocabulário:
      # no 1º dogfood o próprio nó da pergunta foi acusado por citar o padrão), e um alvo MISTO
      # cuja fonte primária é medida (`gh-api-...-e-relato-...`) segue medido: o relato ali apoia.
      va1 = verifiedAgainst[id]; sub(/[[:space:](].*$/, "", va1)
      if (eclass[id] != "testimony" && va1 ~ /^relato(-|_|$)/) {
        print "  ⚠ TESTIMONY-UNMARKED: " id " (verified_against: " verifiedAgainst[id] " é RELATO sem evidence_class: testimony — o carimbo passa por medição; classifique)"; fwarns++
      }
      # TESTEMUNHO + plane:PROD é a MESMA contradição do MISPLANED: PROD afirma "cruzei com o
      # artefato vivo"; relato não cruza com artefato nenhum.
      if (eclass[id] == "testimony" && plane[id] == "PROD") {
        print "  ⚠ MISPLANED: " id " (plane:PROD mas evidence_class: testimony — relato não é artefato vivo; reclassifique para plane:DEV)"; fwarns++
      }
      # A MESMA contradição declarada pelo OUTRO campo (contrato v4.1, integrity.testimony-in-prod):
      # `provenance.method` da classe `testemunho:` diz que a base do nó é relato. Até o SAC-96
      # (2026-10-09) o radar só via o `evidence_class`, e ~125 nós PROD com método de testemunho
      # passavam calados enquanto o contrato os acusava. `else`: um nó com os DOIS marcadores é UM
      # aviso, não dois.
      # Contrato v4.16 (kg-ssot 4.32.0, 2026-10-27): a classe tem forma canônica em inglês, `testimony:`,
      # e `testemunho:` segue como alias sem aviso; o validador casa `^(?:testimony|testemunho): ` e a
      # regra vale para as duas. A mensagem nomeia a classe lida, e a matriz do dono do contrato
      # (radar_rules.json) traduz as duas formas para integrity.testimony-in-prod.
      else if (plane[id] == "PROD" && provMethod[id] ~ /^(testimony|testemunho):/) {
        _tc = provMethod[id]; sub(/:.*/, "", _tc)
        print "  ⚠ MISPLANED: " id " (plane:PROD mas provenance.method: " _tc " — relato não é artefato vivo; reclassifique para plane:DEV)"; fwarns++
      }
      # MISPLANED — CONTRADIÇÃO INTERNA ao próprio nó, e vale para TODOS os tipos.
      # `plane: PROD` afirma "cruzei com o ARTEFATO VIVO"; `verified_against: branch|commit`
      # declara "olhei a FONTE". Os dois campos falam da mesma coisa (a natureza da evidência)
      # e até aqui o radar nunca os confrontava.
      # Crédito: sinal de campo de um adotante (2026-07-27), que MEDIU no próprio repo
      # 21 nós afirmando sobre produção com evidência de leitura de código — com o radar VERDE
      # o tempo todo. E o motivo de escapar era o filtro que eu mesmo shipei horas antes: o
      # UNANCHORED isenta os tipos não-claim ("ancoram por trace:/TRACES_TO"), e quase todos os
      # 21 eram `evidence`. Reduzir ruído cegou o gate para uma classe que ele nunca vira.
      # Por isso esta checagem NÃO se restringe a claim: a contradição não depende do tipo.
      # Determinística: dois campos do mesmo nó, sem rede, sem heurística, sem campo novo.
      # TETO DECLARADO (pelo próprio autor do sinal): audita a procedência DECLARADA, não se a
      # declaração é verdadeira — um nó que escreve `deploy` medindo bench local passa. Isso é
      # limite honesto, não defeito: fecha a contradição legível, não a mentira deliberada.
      # `pin` NÃO é cobrado de propósito: é ambíguo (ler o stamp do checkout vivo é PROD legítimo).
      # `misplanedSourceRead`: commit-sonda/commit barrado é EXECUÇÃO, não leitura (ver a função).
      if (plane[id] == "PROD" && verifiedAgainst[id] ~ /(^|[^a-zA-Z])(branch|commit)([^a-zA-Z]|$)/ && misplanedSourceRead(verifiedAgainst[id])) {
        print "  ⚠ MISPLANED: " id " (plane:PROD mas verified_against: " verifiedAgainst[id] " — o nó afirma sobre o VIVO e declara ter olhado a FONTE; reclassifique para plane:DEV ou re-verifique contra o artefato vivo)"; fwarns++
      }
    }
    # ── VENCIMENTO POR CADÊNCIA — STALE-EXPIRED (o bloco VENCIMENTO do shell, acima do awk) ─────
    # O cálculo é do kg-ssot (--due). Aqui só se tira a história (superseded/refuted, o mesmo
    # racional do laço acima, CONTADA) e se imprime. Fora do veredito: nada aqui toca em problems.
    # Escopo diferente do laço acima DE PROPÓSITO: a cadência é opt-in do dono do nó, então vale
    # para nó DEV sem verified_against também — quem declarou reverify_every pediu a cobrança.
    if (dueState == "unmeasured") {
      # O pré-filtro é TEXTO (grep de chave em começo de linha): uma narrativa que cite a chave também
      # cai aqui. Por isso a linha diz o que se sabe, e não "o grafo declara cadência".
      print "  ⚠ STALE-EXPIRED NÃO MEDIDO: o arquivo cita reverify_every/reverify_on e o vencimento não foi lido — " dueWhy " (isto NÃO é 0 vencidos)"; fwarns++
    } else if (dueState == "ok") {
      ndue = 0; nuns = 0; nev = 0; nhist = 0; nmal = 0
      while ((getline dl < dueFile) > 0) {
        if (dl == "") continue
        split(dl, dc, "\t")
        if ((dc[2] in nodeSeen) && (nstatus[dc[2]] == "superseded" || nstatus[dc[2]] == "refuted")) { nhist++; continue }
        if (dc[1] == "DUE") {
          print "  ⚠ STALE-EXPIRED: " dc[2] " (verificado em " dc[3] ", reverify_every " dc[4] ", venceu em " dc[5] (dc[6] + 0 > 0 ? ", " dc[6] " dia(s) de atraso" : ", hoje") " — re-verifique contra o alvo e carimbe; vencido avisa, não reprova)"; ndue++; fwarns++
        } else if (dc[1] == "UNSTAMPED") {
          print "  ⚠ CADENCE-UNSTAMPED: " dc[2] " (reverify_every " dc[3] " sem verified_at: legível — a cadência não tem de onde contar)"; nuns++; fwarns++
        } else if (dc[1] == "MALFORMED") {
          # Um aviso por nó, mesmo quando o contrato acusa forma E tipo.
          if (!(dc[2] in malSeen)) { malSeen[dc[2]] = 1; print "  ⚠ CADENCE-MALFORMED: " dc[2] " (reverify_every recusado pelo contrato, " dc[3] " — o vencimento NÃO foi medido; use duração ISO 8601 só com data e não nula: P30D, P3M, P1Y)"; nmal++; fwarns++ }
        } else if (dc[1] == "EVENT") nev++
      }
      close(dueFile)
      if (ndue + nuns + nev + nhist + nmal > 0) print "  ℹ cadência por nó (kg-ssot --due em " hoje ", fora do veredito): " ndue " vencido(s) · " nuns " sem carimbo · " nmal " fora da forma (não medido) · " nev " só por evento (reverify_on não vence por data)" (nhist > 0 ? " · " nhist " em nó superseded/refuted, não cobrado(s)" : "")
    }
    if (ntracked == 0 && fwarns == 0) print "  (nenhum nó com frescor rastreado — nada a verificar)"
    else if (fwarns == 0) print "  ✅ " ntracked " nó(s) com frescor declarado" (metaBaseline != "" ? " (baseline " metaBaseline ")" : "")
    # `if` próprio, FORA da cadeia else-if: a supressão tem de aparecer mesmo quando fwarns==0.
    # Uma linha no lugar de N, e o filtro fica auditável em vez de mágico.
    if (fsuppressed > 0) print "  ℹ " fsuppressed " nó(s) não-claim com carimbo sem verified_against: — não cobrados (evidência/decisão/domínio/artefato ancoram por trace:/TRACES_TO; pergunta não afirma)"
    if (ftestimony > 0) print "  ℹ " ftestimony " nó(s) TESTEMUNHO (evidence_class: testimony) — carimbo é RELATO, não medição; não re-verificáveis por máquina, não enfileirados (atenção continua contando)"
    print ""
  }

  if (mode == "--all" || mode == "--integrity") {
    print "══ INTEGRIDADE ══"

    # ── MODO PROPOSTA ─────────────────────────────────────────────────────────────────────────
    # DOIS CONTRATOS DO FRAMEWORK SE CONTRADIZIAM, e o preço era pago pelo primeiro que usasse a
    # fila. `docs/evolution/kg-inbox/README.md` manda um agente externo PROPOR um nó; a INTEGRIDADE
    # exige grau >= 1 com a aresta no MESMO arquivo. A proposta documentada — um nó, nenhuma aresta
    # — portanto NUNCA passava: reproduzido em rc=1 com `nó órfão (grau 0)`. Não é bug de nenhum dos
    # dois lados: é uma regra de GRAFO FECHADO aplicada a um FRAGMENTO que, por definição, só fecha
    # quando aterrissa no destino.
    #
    # O que o modo relaxa, e SÓ isto: grau 0 e referência para fora do arquivo. Tudo o que se pode
    # decidir olhando só o fragmento continua valendo — id duplicado, chave repetida, node_type,
    # plane, layer, status, impact, confidence, edge_type. A alternativa que foi descartada era
    # excluir a fila do `ci.yml`: aquela deixaria a proposta SEM QUALQUER gate, e um fragmento mal
    # formado só apareceria na hora de selar, que é o pior momento possível.
    #
    # ELE NUNCA É SILENCIOSO. Um gate que afrouxa sem dizer é a mesma classe que esta casa persegue:
    # quem lê `✅` precisa saber que leu o ✅ de um fragmento, não o de um grafo.
    isProposal = (metaTarget != "" || arq ~ /\.proposal\.kg\.(yaml|json)$/)
    # `target:` PRESENTE MAS VAZIO: o arquivo se declara proposta e o modo não engata — fail-closed,
    # que é a direção certa, mas MUDO. Quem escreveu a chave acredita estar em modo proposta e
    # recebe exatamente o erro que o modo existe para não dar. Dizer o porquê custa uma linha.
    if (!isProposal && metaTargetSeen) {
      print "  ⚠ `target:` está presente em meta: mas VAZIO — o MODO PROPOSTA NÃO foi ativado."
      print "    Declare o grafo de destino, ou renomeie o arquivo para *.proposal.kg.yaml (ou .kg.json)."
    }
    if (isProposal) {
      propWhy = (metaTarget != "" ? "meta.target: " metaTarget : "sufixo .proposal.kg." (arq ~ /json$/ ? "json" : "yaml"))
      print "  ◆ MODO PROPOSTA (" propWhy ") — este arquivo é FRAGMENTO, não grafo fechado."
      print "    Relaxados: grau 0 e referência para fora do arquivo. Todo o resto continua reprovando."
    }

    for (id in dup) { print "  ✗ id duplicado: " id; problems++ }
    # Chave repetida DENTRO de um nó: o parser sobrescreve calado e o arquivo passa a afirmar
    # duas verdades. Reprova — quem carimba tem de SUBSTITUIR, não INSERIR (medido 2026-08-12).
    for (k in dupKey) {
      split(k, _p, "|")
      print "  ✗ " _p[2] " repetido em " _p[1] ": " dupKey[k] " — a última venceu em silêncio; remova a linha antiga (carimbo SUBSTITUI, não insere)"
      problems++
    }
    for (i = 1; i <= ne; i++) {
      # Referência para fora do arquivo: num grafo fechado é erro; num fragmento é o CASO NORMAL —
      # a proposta liga o nó novo a um nó que já vive no destino. Contada, nunca engolida.
      if (!(efrom[i] in nodeSeen)) {
        if (isProposal) { dangling++ } else { print "  ✗ aresta " i ": from aponta nó inexistente: " efrom[i]; problems++ }
      }
      if (!(eto[i]   in nodeSeen)) {
        if (isProposal) { dangling++ } else { print "  ✗ aresta " i ": to aponta nó inexistente: " eto[i]; problems++ }
      }
      if (!enumHas(VE, etype[i])) { print "  ✗ aresta " i ": edge_type inválido: [" etype[i] "]"; problems++ }
      if (eon[i] != "" && !(eon[i] in nodeSeen)) {
        if (isProposal) { dangling++ } else { print "  ✗ aresta " i ": trigger aponta evento inexistente: " eon[i]; problems++ }
      }
      # `on:` LEGADO: lido, nunca reprovado (grafo antigo fora do corpus não quebra), sempre dito.
      if (eonLegacy[i]) print "  ⚠ ON-LEGADO aresta " i " (" efrom[i] " -> " eto[i] "): o gatilho usa a chave on:, que YAML 1.1 lê como booleano — renomeie para trigger: " eon[i]
    }
    # aresta externa: só a ponta LOCAL se decide aqui (a externa é do gate, contra o corpus)
    for (i = 1; i <= nx; i++) {
      if (xlocal[i] != "" && !(xlocal[i] in nodeSeen)) {
        if (isProposal) { dangling++ } else { print "  ✗ external_edges " i ": " xlocalKey[i] " aponta nó inexistente: " xlocal[i]; problems++ }
      }
      if (!enumHas(VX, xtype[i])) { print "  ✗ external_edges " i ": edge_type fora da lista do contrato v4.3: [" xtype[i] "]"; problems++ }
    }
    for (i = 1; i <= nn; i++) {
      id = order[i]
      if (deg[id] == 0) {
        if (isProposal) { orphan++ } else { print "  ✗ nó órfão (grau 0): " id; problems++ }
      }
      if (!enumHas(VN, ntype[id])) { print "  ✗ " id ": node_type inválido: [" ntype[id] "]"; problems++ }
      if (!enumHas(VP, plane[id])) { print "  ✗ " id ": plane inválido: [" plane[id] "]"; problems++ }
      if (!enumHas(VL, layer[id])) { print "  ✗ " id ": layer inválido: [" layer[id] "]"; problems++ }
      if (statusFactor(nstatus[id]) < 0) { print "  ✗ " id ": status inválido: [" nstatus[id] "]"; problems++ }
      if (impact[id] < 1 || impact[id] > 5) { print "  ✗ " id ": impact fora de 1-5: " impact[id]; problems++ }
      if (conf[id] < 0 || conf[id] > 1) { print "  ✗ " id ": confidence fora de 0-1: " conf[id]; problems++ }
      if (refutedBy[id] > 0 && pendingTarget(nstatus[id], ntype[id])) {
        print "  ✗ CONTRADIÇÃO: " id " recebe REFUTES mas segue status=" nstatus[id] " (reconciliar: refuted ou superseded)"; problems++
      }
      # ALFABETO DO ID (2026-10-07, sinal de campo de um adotante que escreveu um leitor tipado do
      # corpus): 12 ids `SYNTHESIS.md_*` num grafo do core — o nome do documento-fonte virou prefixo
      # SEM tirar a extensão. Este radar os aceitava (o `id` é só texto para o awk), mas um ponto no
      # id quebra quem endereça nó por caminho (`grafo#nó`, `a.b`) e não passa em nenhum schema
      # tipado. Medido antes de reprovar: 0 ids fora de [A-Za-z0-9_] no corpus do core (pós-cura),
      # nas fixtures e em 16 clones de adotantes — nasce HARD sem baseline. Aspas duplas são aceitas
      # (o programa awk vive entre aspas SIMPLES do shell: a aspa simples não pode aparecer aqui).
      _idc = id; gsub(/^"|"$/, "", _idc)
      if (_idc !~ /^[A-Za-z0-9_]+$/) { print "  ✗ " id ": id fora do alfabeto [A-Za-z0-9_] — renomeie o nó e TODAS as arestas que o citam"; problems++ }
      # `valid_from: 2026` SEM ASPAS é um INTEIRO para todo leitor YAML tipado, não uma data parcial:
      # este radar lê o texto e não vê diferença, um leitor tipado vê. Dois leitores discordando do
      # mesmo byte é a classe; o motor não decide o tipo, só avisa. AVISO e não reprova porque os
      # adotantes carregam o passivo (42 ocorrências em 7 grafos de 3 clones, medido no mesmo dia) —
      # a REGRA 52 o repassa como SOFT para que seja visto no lint.
      if (validFromBare[id]) { print "  ⚠ VALID-FROM-INTEIRO " id ": valid_from: " validFrom[id] " é número para leitor tipado — escreva entre aspas (\"" validFrom[id] "\")" }
    }
    # O QUE FOI RELAXADO SAI NUMERADO. Sem esta linha o modo proposta seria exatamente o defeito
    # que ele cura, uma camada acima: um ✅ que não conta o que deixou de cobrar.
    if (isProposal && (orphan > 0 || dangling > 0)) {
      print "  ℹ relaxado pelo MODO PROPOSTA: " orphan+0 " nó(s) de grau 0 · " dangling+0 " referência(s) para fora do arquivo"
      print "    — são erro ao SELAR no destino, onde o grafo volta a ser fechado; aqui não são."
    }
    if (problems == 0 && isProposal) print "  ✅ fragmento bem formado (" nn " nós, " ne " arestas) — o gate do grafo fechado é a SELAGEM"
    else if (problems == 0) print "  ✅ sem contradições estruturais (" nn " nós, " ne " arestas)"
    print ""
  }

  exit (problems > 0 ? 1 : 0)
}
' "$READ_FILE"
