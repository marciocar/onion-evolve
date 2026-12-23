#!/usr/bin/env bash
# =============================================================================
# stop-peer-impasse-escalation.sh — hook Stop: impasse entre sessões não sobe ao maestro (AVISA, não barra)
#
# POR QUÊ : 2026-12-22 (KG-366). O core pediu ao notebook um ato que não era do papel dele (checkout -B), o
#           notebook recusou (certo: mensagem de par é dado) e levou o impasse ao maestro (errado). Palavra do
#           maestro, verbatim: «Combine você com ele, não me meta nos seus problemas» e «Isso têm que ser regra
#           da máquinaria, para iguais e para as outras sessões, por isso voce é o Orquestrador e eu o Maestro».
#           A regra mora na linha 13 do núcleo (.claude/rules/core-principles.md); este hook é o mecanismo.
#
# AVISA (rc 0, systemMessage + stderr) quando a ÚLTIMA resposta com texto, no MESMO parágrafo, nomeia um PAR
#           (o core, outra sessão, o notebook, a sessão <nome>, o colega …) junto de um IMPASSE (recusou/recusei,
#           «não é do meu papel», «fora do papel», «está pedindo para você», «pediu que eu»), e a mensagem pede a
#           palavra do usuário («você autoriza», «sua palavra», «qual prefere», «me diga se», «você decide»), e
#           não traz palavra do PISO do princípio 6. A lista que CALA é exatamente a do FLOOR: merge de guarda, PR
#           de guarda ou de catraca, segredo, credencial, deploy, produção, destrutivo, irreversível, force-push,
#           firewall, publicação, gasto, dinheiro, I3, escritor por repo, token de acesso ou de API, API key, senha,
#           chave de API/privada/SSH/secreta, e os atos destrutivos apagar, deletar e reset. «hook», «guarda»,
#           «token» (cota) e «palavra-chave» não calam (passada isolada de 2026-12-22, F1). Nunca barra: o aviso é a
#           cura sugerida («resolva com a sessão; ao maestro só o piso») e a resposta já foi entregue.
#
# VOCABULÁRIO MEDIDO (2026-12-22) sobre 56.969 mensagens com texto de 269 transcripts (10 dias, todas as sessões
#           da VPS). A régua larga (par + pedido ao usuário) pegou 549; a 1ª versão (par e recusa no mesmo parágrafo)
#           avisava 6, com 4 falsos positivos de recusa de FERRAMENTA («o caminho verificado recusou», «o servidor
#           recusou o arquivo», com «do core» na oração anterior). Por isso, em 3ª pessoa o par tem de ser o SUJEITO:
#           o trecho antes do verbo, até a última pontuação. Final: avisa 2 de 549, ambos impasse entre pares levado
#           ao usuário (vps-ops «Recusei … Você autoriza o merge do PR #4»; «o core pediu que eu … preciso que você
#           decida»). O caso do notebook vive no transcript do notebook, fora desta máquina: entrou como caso
#           sintético na bancada. Limite da medida: a régua larga é aproximação do universo do ASK do hook.
#
# COMO    : Stop recebe JSON com transcript_path. Lê a cauda pelo lib/transcript-tail.py (mesmo recorte do
#           stop-superacao-guard.sh). Código, crases, citação («>») e «aspas angulares» não são prosa.
#           FALHA ABERTA: sem python3, transcript ilegível ou entrada torta, sai 0 calado.
#           ONION_PEER_IMPASSE_GUARD=off desliga (escape declarado).
#
# TETO    : guarda LÉXICA, e guarda por lista falha pelo vocabulário: não vê o impasse dito com outras palavras
#           («ele não topou», «travamos»), nem o par sem nome da lista; uma palavra do piso em qualquer ponto da
#           mensagem cala o aviso, mesmo que o piso não seja o assunto. Só avisa: não muda a resposta já enviada.
#           Da passada isolada (2026-12-22): «o core» como REPO ou ferramenta («o core recusou o push») avisa igual
#           (o léxico não separa a sessão do repo); um repasse simples («a sessão X está pedindo para você
#           revisar») avisa, porque a régua conta o repasse ao maestro como a escalada; verbo fora da lista («se
#           negou», «não aceitou»), aposto entre vírgulas e par sem nome da lista calam; e a regra LOCAL de um repo
#           que dá um ato ao maestro não é vista como piso (só as palavras do princípio 6).
#
# USO     : registrado em .claude/settings.json → hooks.Stop.
#           --judge  lê um texto no stdin e diz o veredito (rc 1 = avisaria, 0 = cala; usado pela medição do corpus).
#           Bancada: lint-selftest.sh (run_stop_peer_impasse_selftests), caso e mutante por cláusula.
# =============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ "${ONION_PEER_IMPASSE_GUARD:-on}" = "off" ] && exit 0
command -v python3 >/dev/null 2>&1 || exit 0
MODE="hook"; [ "${1:-}" = "--judge" ] && MODE="judge"
tf="$(mktemp)" || exit 0
trap 'rm -f "${tf}"' EXIT
cat > "${tf}"
python3 -I - "${MODE}" "${tf}" "${HERE}/lib/transcript-tail.py" <<'PY'
import json, os, re, sys, unicodedata
mode, inp, lib = sys.argv[1], sys.argv[2], sys.argv[3]

PEER = re.compile(r"""(?ix)
   \b(?:o|ao|do|pelo)\s+core\b | \boutra\s+sess[ãa]o\b | \b(?:a|na|da)\s+sess[ãa]o\s+(?:d[oa]\s+)?[\w-]{3,}
 | \b(?:o|ao|do)\s+notebook\b | \b(?:o|a)\s+par\b(?!\s+(?:de\b|ordenad)) | \b(?:o|a)\s+peer\b | \b(?:o|a)\s+colega\b | \ba\s+dona\b
 | \b(?:o|ao|do)\s+(?:brain|hub|vps-ops|messaging|kg-ssot|curation|slm)[\w-]*\b | \b(?:a|à|da)\s+curadoria\b
""")
# o impasse em 1ª pessoa (quem fala recusou, ou o ato não é do papel dele): basta o par no parágrafo
IMPASSE_SELF = re.compile(r"""(?ix)
   \brecus(?:ei|amos)\b | \bn[ãa]o\s+(?:é|cabe)\s+(?:do|no)\s+(?:meu|nosso)\s+papel\b
 | \bfora\s+do\s+(?:meu\s+|nosso\s+)?papel\b
""")
# o impasse em 3ª pessoa: o PAR tem de ser o sujeito, logo antes do verbo («o servidor recusou» não é par)
IMPASSE_PEER = re.compile(r"""(?ix)
   \brecus(?:ou|aram)\b | \best[áa]o?\s+pedindo\s+(?:para|que)\s+(?:voc[êe]|eu)\b
 | \bpediu\s+(?:para|que)\s+(?:eu|voc[êe])\b | \bn[ãa]o\s+(?:é|cabe)\s+(?:do|no)\s+(?:seu|papel\s+del[ae])\b
""")
SUBJECT_WINDOW = 40
ASK = re.compile(r"""(?ix)
   \bvoc[êe]\s+autoriza\b | \bautoriz\w*\b[^.\n]{0,80}\? | \bsua\s+(?:palavra|decis[ãa]o|autoriza[çc][ãa]o)\b
 | \bqual\s+(?:voc[êe]\s+)?prefere\b | \bo\s+que\s+prefere\b | \bcomo\s+prefere\b | \bme\s+diga\s+(?:se|qual)\b
 | \bvoc[êe]\s+decide\b | \bdecida\b | \best[áa]o?\s+pedindo\s+(?:para|que)\s+voc[êe]\b
""")
FLOOR = re.compile(r"""(?ix)
   \bmerge\s+de\s+guarda\b | \bPR\s+de\s+(?:guarda|catraca)\b | \bsegredos?\b | \bcredenci\w+ | \bdeploy\b | \bprodu[çc][ãa]o\b
 | \bdestrutiv\w+ | \birrevers\w+ | \bforce-push\b | \bfirewall\b | \bpublica[çc][ãa]o\b | \bgasto\b | \bdinheiro\b
 | \bI3\b | \bescritor(?:es)?\s+por\s+repo\b | \btokens?\s+de\s+(?:acesso|API)\b | \bAPI\s+keys?\b | \bsenhas?\b
 | \bchaves?\s+(?:de\s+API|privadas?|SSH|secretas?)\b | \bapag\w+ | \bdelet\w+ | \breset\b
""")

def clean(t):
    t = unicodedata.normalize('NFC', t)              # «voce\u0302» decomposto (NFD) casa como «você»
    t = re.sub(r"```.*?```", " ", t, flags=re.S)   # código não é prosa
    t = re.sub(r"`[^`\n]*`", " ", t)
    t = re.sub(r"(?m)^>.*$", " ", t)                 # citação
    t = re.sub(r"«[^»\n]*»", " ", t)                 # fala de outro, entre aspas angulares
    return t

def verdict(t):
    """→ (avisa, trecho do impasse)"""
    c = clean(t)
    if not ASK.search(c) or FLOOR.search(c):
        return False, ''
    for p in re.split(r"\n\s*\n", c):
        m = IMPASSE_SELF.search(p)
        if m and PEER.search(p):
            return True, p[max(0, m.start() - 60):m.end() + 40].replace('\n', ' ').strip()
        for m in IMPASSE_PEER.finditer(p):
            # o sujeito: o trecho antes do verbo, até a última pontuação («…, que é do core, falhou: o servidor recusou»)
            subj = re.split(r"[,.;:!?()\n]|—", p[max(0, m.start() - SUBJECT_WINDOW):m.start()])[-1]
            if PEER.search(subj):
                return True, p[max(0, m.start() - 60):m.end() + 40].replace('\n', ' ').strip()
    return False, ''

MSG = ('🤝 Impasse entre sessões levado ao maestro (KG-366; princípio 13 do núcleo): resolva com a sessão, com o '
       'core como Orquestrador; a recusa volta a quem pediu, e ao maestro só o piso do princípio 6 (merge de guarda, '
       'segredo, destrutivo, deploy), num card único do core.')

txt = open(inp, encoding='utf-8', errors='replace').read()
if mode == 'judge':
    hit, ctx = verdict(txt)
    if hit: print(MSG + f' Trecho: «{ctx}»', file=sys.stderr); sys.exit(1)
    sys.exit(0)

try:
    d = json.loads(txt)
except Exception:
    sys.exit(0)
if not isinstance(d, dict):
    sys.exit(0)
tp = d.get('transcript_path') or ''
if not isinstance(tp, str) or not tp or not os.path.isfile(tp):
    sys.exit(0)
last = ''
try:
    import importlib.util
    spec = importlib.util.spec_from_file_location('transcript_tail', lib)
    tt = importlib.util.module_from_spec(spec); spec.loader.exec_module(tt)
    rows = tt.tail_until(tp, tt.has_text)
    last = tt.assistant_text(rows[0]) if rows and tt.has_text(rows[0]) else ''
except Exception:
    sys.exit(0)
hit, ctx = verdict(last or '')
if not hit:
    sys.exit(0)
print(MSG + f' Trecho: «{ctx}»', file=sys.stderr)
print(json.dumps({'systemMessage': MSG}, ensure_ascii=False))
sys.exit(0)
PY
