#!/usr/bin/env python3
"""quota-fallback.py — o tm.sh grava no kg LOCAL quando o provider remoto recusa por cota, e sobe depois (SAC-1294).

Por que existe: o plano grátis do Linear para em 250 issues ativas e recusa criar com «usage limit exceeded». O tm.sh
saía rc 1 e o trabalho parava, ou o card virava .md solto. Palavra do maestro em 2026-12-15: «ele faz localmente o tm,
ou seja, não ter espaço não é desculpa».

Contrato (o tm.sh e o create-search-gate.py chamam `quota-fallback.py <provider> <py|sh> <executável> <verbo> [args]`):
  · item.create, hierarchy.subtask_create, comment.add: tenta o remoto. SÓ quando o executável devolve rc ≠ 0 com o JSON
    {"reason": "quota"} grava pelo adapters/kg.py, sai rc 0, avisa no stderr e devolve o id KG-<n> com "pending_sync".
    Qualquer outro erro passa como veio. Se nem o local grava, o rc é o da recusa: nunca um rc 0 sem registro. Repo sem
    o kg_store da kg-ssot (nem no vendor, nem no tools/ do próprio produto) sai rc 2 dizendo o que falta (SAC-1527);
  · id KG-<n> do armazém local: pendente opera no local; já enviado vira o id remoto e opera no provider;
  · item.read e hierarchy.subtask_list de card remoto: as subtarefas locais pendentes entram na lista, com "local": true;
  · sync [--dry-run]: sobe os pendentes na ordem em que nasceram. rc 0 nada ficou para trás · 1 algum item falhou e
    segue pendente · 3 o provider segue sem espaço (parou ali; o resto segue pendente);
  · local.pending: os cards locais ainda não enviados (o portão de busca do item.create e o saldo do backlog leem
    daqui). «unreadable» nomeia o que há no disco e a leitura não trouxe: a lista está incompleta, e quem conta não
    pode somar (SAC-1653). «delivery_uuid» é o id com que o card sobe: quem soma o local ao provider reconhece por ele o
    que já chegou lá e ainda não foi marcado aqui. Sem armazém, as duas listas vêm vazias;
  · local.aliases <id>: os outros ids do mesmo card, um por linha (KG-<n>, KG-<origem>-<n> e o id remoto). O registro
    cortado, de que não dá para saber o id remoto, sai como «?KG-<n>=<caminho>». Lê só os registros de entrega, sem abrir o armazém. O tm.sh pergunta antes de um Done (SAC-1733);
  · o resto é repassado ao executável sem tocar.

Onde grava: ${XDG_STATE_HOME:-~/.local/state}/onion/tm-local/<repo>-<hash do git common dir>/ (pasta 0700), um armazém
por repositório: o sync de um repo nunca sobe ao workspace de outro. TM_LOCAL_ROOT (absoluto) troca o caminho. Dentro:
  store/      o armazém do adapter kg (um grafo por card; a FONTE do conteúdo)
  delivery/   um KG-<n>.json por card: o uuid do envio, o estado da entrega e o id remoto
Comentário ou subtarefa de card REMOTO mora num card-espelho (project = tm-mirror, título = id remoto), que não sobe.

Pessoas (SAC-1007): --assignee e --requester ficam no card local e sobem com ele no sync; `me` se guarda como veio e quem o
resolve é o provider. Seguidor somado no local sobe depois do card. Pessoa que o provider não acha (inexistente, ambígua,
inativa) não prende o card: ele sobe sem ela, com aviso em `warnings` e o nome em `people_failed` no registro de entrega.
No envio retomado o responsável do provider vence, e a divergência sai em `conflicts`.

Não duplicar: o uuid do envio é gravado ANTES da chamada e vai como id da issue ou do comentário. Queda entre criar e
marcar deixa "sending": o sync seguinte procura aquele uuid no remoto e, se achar, marca, subindo antes a edição local
feita desde o envio, campo a campo (catch_up). Se a procura errar, o provider recusa o id repetido.
Uma trava por armazém serializa a gravação local e cada passo do sync.
Só quem chama dispara o sync: nada aqui agenda.

Origem no id (KG-62, 2026-12-18): cada máquina tem o próprio armazém, e um KG-1 da VPS e um KG-1 do notebook eram
cards diferentes com o mesmo nome. O card local passa a nascer KG-<origem>-<n> (KG-vps-3, KG-nb-3). A origem é um rótulo
curto (2 a 8 letras minúsculas), nunca endereço nem hostname, lido de TM_LOCAL_ORIGIN ou do arquivo `origin` na pasta
tm-local da máquina (${XDG_STATE_HOME:-~/.local/state}/onion/tm-local/origin), gravado uma vez por quem opera a máquina.
Sem rótulo, o card nasce KG-<n> como antes, com aviso: o fallback existe para nunca perder card, e recusar aqui faria o
card sumir na hora em que o provider está fora. O card antigo KG-<n> segue lido por KG-<n> e também por KG-<origem>-<n>
(alias na leitura; nada é renomeado no disco). Card que já subiu opera no provider, e o aviso manda citar o id remoto.
"""
import contextlib
import fcntl
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys
import time
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
KG = os.path.join(HERE, "adapters", "kg.py")
KEY_RE = re.compile(r"^KG-(?:([a-z]{2,8})-)?([1-9][0-9]{0,8})$")
REF_RE = re.compile(r"(?<![\w-])KG-(?:[a-z]{2,8}-)?[1-9][0-9]{0,8}(?![\w-])")
ORIGIN_RE = re.compile(r"^[a-z]{2,8}$")
MIRROR = "tm-mirror"
KG_STATES = {"backlog", "todo", "in progress", "in review", "done", "canceled"}
PRIORITY = {"none": "0", "urgent": "1", "high": "2", "normal": "3", "medium": "3", "low": "4"}
LOCK_WAIT_S = 120
NOTICE = "gravado local, aguardando sync"


class Fail(Exception):
    def __init__(self, msg, rc=1):
        super().__init__(msg)
        self.rc = rc


class NoStore(Fail):
    """O repo não tem o kg_store da kg-ssot: falta de instalação (rc 2), e nada se grava até alguém a curar."""


def say(msg):
    print(f"tm (local): {msg}", file=sys.stderr)


def emit(obj):
    print(json.dumps(obj, ensure_ascii=False, indent=2))


# ── armazém local ────────────────────────────────────────────────────────────
def root_dir(kind="tm-local", env="TM_LOCAL_ROOT"):
    """A pasta de estado deste repositório, fora dele. O card-node.py usa a mesma regra para os nós dos cards."""
    forced = os.environ.get(env, "").strip()
    if forced:
        if not os.path.isabs(forced):
            raise Fail(f"{env} precisa ser caminho absoluto (recebi '{forced}')", 2)
        return forced
    r = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], capture_output=True, text=True)
    home = os.path.realpath(r.stdout.strip() if r.returncode == 0 and r.stdout.strip() else os.getcwd())
    name = os.path.basename(os.path.dirname(home) if os.path.basename(home) == ".git" else home)
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    slug = re.sub(r"[^A-Za-z0-9._-]", "_", name) or "repo"
    return os.path.join(base, "onion", kind, f"{slug}-{hashlib.sha256(home.encode()).hexdigest()[:8]}")


def store_tools():
    """(pasta do kg_store, origem) ou (None, o que falta), pela regra única do utils/kg/kgssot_tools.py. O card-node.py
    pergunta aqui também (SAC-1527)."""
    repo = os.path.realpath(os.path.join(HERE, "..", "..", ".."))
    rule = os.path.join(repo, ".claude", "utils", "kg", "kgssot_tools.py")
    if os.path.isfile(rule):
        spec = importlib.util.spec_from_file_location("kgssot_tools", rule)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        if hasattr(mod, "store_tools"):
            return mod.store_tools(repo)
    # cópia parcial, sem a regra (ou com a antiga) que prova o tools/ do repo: só o vendor vale
    vendor = os.path.join(repo, "vendor", "kg-ssot", "tools")
    found = os.path.isfile(os.path.join(vendor, "kg_store.py"))
    return (vendor, "vendor") if found else (None, f"não há kg_store.py em {vendor}")


def need_store():
    tools, why = store_tools()
    if tools is None:
        raise NoStore(f"este repo não tem o kg_store da kg-ssot, que é o armazém local: {why}. Vendorize a kg-ssot em "
                      "vendor/kg-ssot, ou libere espaço no provider, e repita o comando. Se o vendor já existe, ele é parcial (o perfil gate não traz o kg_store.py): refaça com kg_vendor.py update --tag <tag> --profile full --source <clone ou URL da kg-ssot>, sem copiar o arquivo à mão", 2)


def key_num(key):
    return int(KEY_RE.fullmatch(key).group(2))


def read_origin(root):
    """(rótulo, de onde veio). O rótulo vem de TM_LOCAL_ORIGIN, senão do arquivo `origin` na pasta tm-local (ao lado dos
    armazéns). Sem rótulo, ou com rótulo ilegível ou inválido, devolve '' com aviso: o card nasce KG-<n> como antes e nunca
    se perde por configuração (o fallback existe para não perder card), e o id nunca sai de um rótulo adivinhado."""
    tag, where = os.environ.get("TM_LOCAL_ORIGIN", "").strip(), "TM_LOCAL_ORIGIN"
    if not tag:
        where = os.path.join(os.path.dirname(root), "origin")
        try:
            with open(where, encoding="utf-8") as fh:
                tag = fh.read().strip()
        except FileNotFoundError:
            return "", where
        except (OSError, UnicodeDecodeError) as e:
            say(f"o rótulo de origem em {where} não se lê ({type(e).__name__}): o card nasce sem origem; conserte o arquivo")
            return "", where
    if not ORIGIN_RE.fullmatch(tag):
        say(f"rótulo de origem inválido em {where}: '{tag[:40]}' (2 a 8 letras minúsculas, como vps ou nb); "
            "o card nasce sem origem")
        return "", where
    return tag, where


def unreadable_config():
    """TM_ASSIGNEE_GUARD só poderia vir do arquivo, e o arquivo existe e não se lê?"""
    path = os.environ.get("TM_ENV_FILE", "")
    if os.environ.get("TM_ASSIGNEE_GUARD", "").strip() or not os.path.isfile(path):
        return False
    try:
        with open(path, "rb"):
            return False
    except OSError:
        return True


class Local:
    def __init__(self):
        self.root = root_dir()
        self.delivery = os.path.join(self.root, "delivery")
        self.origin, self.origin_from = read_origin(self.root)

    def canon(self, key):
        """O alias da leitura: KG-<origem desta máquina>-<n> lê o card antigo KG-<n> quando só ele existe."""
        m = KEY_RE.fullmatch(key or "")
        if not m or not m.group(1) or m.group(1) != self.origin:
            return key
        cards = os.path.join(self.root, "store", "cards")
        if os.path.isfile(os.path.join(cards, f"{key.lower()}.kg.yaml")):
            return key
        legacy = f"KG-{m.group(2)}"
        return legacy if os.path.isfile(os.path.join(cards, f"{legacy.lower()}.kg.yaml")) else key

    def exists(self):
        return os.path.isdir(os.path.join(self.root, "store"))

    @contextlib.contextmanager
    def lock(self):
        os.makedirs(self.delivery, mode=0o700, exist_ok=True)
        os.chmod(self.root, 0o700)
        with open(os.path.join(self.root, ".lock"), "w") as fh:
            limit = time.monotonic() + LOCK_WAIT_S
            while True:
                try:
                    fcntl.flock(fh, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    break
                except BlockingIOError:
                    if time.monotonic() > limit:
                        raise Fail(f"o armazém local {self.root} está travado há {LOCK_WAIT_S}s por outro processo")
                    time.sleep(0.1)
            yield

    def kg(self, *args, stdin=None, guard=False):
        """guard=True só no item.create pedido por alguém: a subtarefa e o card-espelho ficam fora da guarda de
        responsável, e um `refuse` ali perderia o card ou o comentário recusado por cota (SAC-1007)."""
        env = {**os.environ, "KG_TASKS_ROOT": os.path.join(self.root, "store"), "KG_KEY_ORIGIN": self.origin,
               "KG_PERSON_ME": "remote"}
        if not guard:
            env["TM_ASSIGNEE_GUARD"] = "off"
        elif unreadable_config():      # o kg.py recusaria (rc 2), e o card recusado por cota não ficaria em lugar nenhum
            say("não consegui ler a configuração do repo: a guarda de responsável vale o padrão (warn)")
            env["TM_ASSIGNEE_GUARD"] = "warn"
        r = subprocess.run(["python3", "-I", "-B", KG, *args], capture_output=True, text=True, env=env, input=stdin)
        if r.returncode != 0:
            raise Fail(f"o adapter kg local recusou {args[0]} (rc {r.returncode}): {r.stderr.strip()[:400]}", r.returncode)
        if guard:
            sys.stderr.write(r.stderr)      # o aviso «sem --assignee»: a recusa por cota calou o do provider
        return json.loads(r.stdout)

    def entry(self, key, card=None):
        """O registro de entrega de um card. Card sem registro (queda entre gravar o card e a entrega) vale como
        pendente: nada some calado. None = o card não é deste armazém."""
        path = os.path.join(self.delivery, f"{key}.json")
        try:
            with open(path, encoding="utf-8") as fh:
                return json.load(fh)
        except FileNotFoundError:
            pass
        except (OSError, ValueError) as e:
            raise Fail(f"registro de entrega de {key} ilegível: conserte {path} ({e}). Não envio sem saber se já foi")
        if card is None:
            if not os.path.isfile(os.path.join(self.root, "store", "cards", f"{key.lower()}.kg.yaml")):
                return None
            card = self.kg("item.read", key, "--lean")
        mirror = (card.get("project") or {}).get("name") == MIRROR
        return {"remote": card["title"] if mirror else None, "status": "sent" if mirror else "pending", "dirty": True}

    def aliases(self, ident):
        """(os outros ids do mesmo card, {id em dúvida: registro que não se lê}). Um registro ruim nunca vira «não há outro» nem
        «é o mesmo card»: quem pergunta confere se há algo sob aquele id."""
        found, doubt = set(), {}
        if KEY_RE.match(ident):
            key = self.canon(ident)
            found |= {key, (self.entry(key, {}) or {}).get("remote")}
        else:
            try:
                names = os.listdir(self.delivery)
            except FileNotFoundError:
                names = []
            except OSError as e:
                raise Fail(f"não li os registros de entrega em {self.delivery} ({type(e).__name__})", 2)
            for name in (n for n in names if n.endswith(".json")):
                path, text = os.path.join(self.delivery, name), ""
                try:
                    with open(path, encoding="utf-8") as fh:
                        text = fh.read()
                    # interpretar os 500 registros a cada Done custa caro: só o que cita o id, ou o que veio cortado
                    # (o save fecha o registro com um «}» na 1ª coluna; o «}» de dentro vem recuado)
                    if f'"{ident}"' not in text and text.rstrip().endswith("\n}"):
                        continue
                    if json.loads(text).get("remote") != ident:
                        continue
                except FileNotFoundError:
                    continue
                except (OSError, ValueError, AttributeError):
                    said = re.search(r'"remote"\s*:\s*(?:null\b|"([^"]*)")', text)   # cortado depois do remote: ele já responde
                    if not said:
                        doubt[name[:-len(".json")]] = path
                    if not said or said.group(1) != ident:
                        continue
                found.add(name[:-len(".json")])
        # o card antigo KG-<n> também responde por KG-<origem>-<n>, quando não há outro card com esse nome
        for k in [k for k in (*found, *doubt) if k and re.fullmatch(r"KG-[0-9]+", k)] if self.origin else []:
            other = f"KG-{self.origin}-{key_num(k)}"
            if self.canon(other) == k:
                found.add(other) if k in found else doubt.setdefault(other, doubt[k])
        return sorted(found - {ident, None}), {k: p for k, p in doubt.items() if k not in found}

    def save(self, key, entry):
        path = os.path.join(self.delivery, f"{key}.json")
        with open(path + ".tmp", "w", encoding="utf-8") as fh:
            json.dump(entry, fh, ensure_ascii=False, indent=1)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(path + ".tmp", path)

    def cards(self):
        """{KG-n: (card, entrega)} na ordem de nascimento."""
        if not self.exists():
            return {}
        rows = self.kg("item.list", "--with-description", "--limit", "1000000")["issues"]
        return {c["identifier"]: (c, self.entry(c["identifier"], c))
                for c in sorted(rows, key=lambda c: key_num(c["identifier"]))}

    def on_disk(self):
        """(ids dos cards que há no disco, motivo de não conseguir listar). O exists() diz «não» também para pasta sem
        permissão, e o item.list do kg pula o card ilegível com rc 0: sem isto os dois viravam contagem menor, calada."""
        try:
            os.stat(self.root)
            store = os.path.join(self.root, "store")
            os.listdir(store)
            names = os.listdir(os.path.join(store, "cards"))
        except FileNotFoundError:
            return [], ([f"{self.root}: symlink sem destino"] if os.path.islink(self.root) else [])
        except OSError as e:
            return [], [f"{self.root}: {type(e).__name__}"]
        keys = [n[:-len(".kg.yaml")] for n in names if n.endswith(".kg.yaml")]
        return [k.upper()[:3] + k[3:] for k in keys if KEY_RE.match(k.upper()[:3] + k[3:])], []

    def by_remote(self, remote):
        return next((k for k, (_, e) in self.cards().items() if e.get("remote") == remote), None)

    def mirror(self, remote):
        """O card local que representa o card remoto: o que subiu de lá, ou um espelho novo."""
        key = self.by_remote(remote)
        if key is None:
            key = self.kg("item.create", "--title", remote, "--project", MIRROR)["identifier"]
            self.save(key, {"remote": remote, "status": "sent", "dirty": False})
        return key


# ── provider remoto ──────────────────────────────────────────────────────────
class Remote:
    def __init__(self, provider, kind, exe):
        self.provider = provider
        self.cmd = ["python3", "-I", "-B", exe] if kind == "py" else ["bash", exe]

    def call(self, *args, stdin=None, env=None):
        return subprocess.run([*self.cmd, *args], capture_output=True, text=True, input=stdin, env={**os.environ, **(env or {})})

    def become(self, args):
        sys.stdout.flush()
        sys.stderr.flush()
        os.execvp(self.cmd[0], [*self.cmd, *args])


def reason_of(r):
    """O motivo que o executável remoto pôs no JSON do stdout ao falhar (quota, transient), ou None. Nunca a prosa."""
    if r.returncode == 0:
        return None
    try:
        return json.loads(r.stdout).get("reason")
    except (ValueError, AttributeError):
        return None


def is_quota(r):
    return reason_of(r) == "quota"


def replay(r):
    sys.stdout.write(r.stdout)
    sys.stderr.write(r.stderr)
    return r.returncode


def parse_opts(args):
    """--chave valor e posicionais, já aceitos pelo executável remoto ou conferidos aqui."""
    o, pos, i = {}, [], 0
    while i < len(args):
        if args[i].startswith("--"):
            if i + 1 >= len(args):
                raise Fail(f"{args[i]} exige valor", 2)
            o[args[i][2:]] = args[i + 1]
            i += 2
        else:
            pos.append(args[i])
            i += 1
    return o, pos


# ── criar ────────────────────────────────────────────────────────────────────
def create(local, remote, verb, args):
    o, pos = parse_opts(args)
    is_sub = verb == "hierarchy.subtask_create"
    parent = (pos[0] if pos else None) if is_sub else o.get("parent")
    refused = None
    if parent and KEY_RE.match(parent) and local.canon(parent) != parent:   # mãe citada pelo alias KG-<origem>-<n>
        args = [local.canon(parent) if a == parent else a for a in args]
        parent = local.canon(parent)
    parent_entry = local.entry(parent) if parent and KEY_RE.match(parent) else None
    if parent_entry and parent_entry.get("remote"):   # a mãe já subiu: vale o id remoto
        args = [parent_entry["remote"] if a == parent else a for a in args]
        parent, parent_entry = parent_entry["remote"], None
    if parent_entry is None:
        refused = remote.call(verb, *args)
        if not is_quota(refused):
            return replay(refused)
    elif not (o.get("title") or "").strip():
        raise Fail(f"{verb} exige --title", 2)
    card, tried, unsaved = None, False, None
    try:
        need_store()
        with local.lock():
            # relê sob a trava: a mãe pode ter subido enquanto esperávamos, e o id local dela segue valendo
            pkey = parent if parent_entry else (local.mirror(parent) if parent else None)
            state = o.get("state")
            prio = str(o.get("priority", "0")).lower()
            kg_args = ["--title", o["title"], "--priority", PRIORITY.get(prio, prio)]
            for name, value in (("--description", o.get("description")), ("--project", o.get("project")), ("--parent", pkey),
                                ("--assignee", o.get("assignee")), ("--requester", o.get("requester")),
                                ("--state", state if state and state.lower() in KG_STATES else None)):
                if value:   # o kg.py recusa valor que começa com --; a quebra de linha antes não muda o markdown
                    kg_args += [name, "\n" + value if name == "--description" and value.startswith("--") else value]
            # a entrega se grava ANTES do card, com nome provisório: disco cheio ou pasta sem escrita param aqui, sem
            # card no armazém, e quem repetir não duplica
            local.save("birth", {"remote": None, "status": "pending", "dirty": False, "uuid": str(uuid.uuid4()),
                                 "team": o.get("team"), "state": state})
            tried = True
            card = local.kg("item.create", *kg_args, guard=not is_sub)
            os.replace(os.path.join(local.delivery, "birth.json"), os.path.join(local.delivery, f"{card['identifier']}.json"))
    except (Fail, OSError, subprocess.SubprocessError, ValueError) as e:
        if card is None:
            return not_recorded(refused, e, tried and "o título aparece em tm.sh sync --dry-run")
        unsaved = e      # o card ESTÁ no armazém, e sem registro vale como pendente
    if unsaved:
        # sem registro, o sync só sabe o que está no card: o estado que o kg conhece sobe; o resto do pedido se perde
        lost = [f"--team {o['team']}"] if o.get("team") and not parent else []
        if state and state.lower() not in KG_STATES - {"backlog"}:
            lost.append(f"--state {state}")
        say(f"{card['identifier']} está no armazém, mas sem o registro de entrega ({unsaved}): não repita a criação; "
            f"o sync o sobe{' sem o ' + ' e sem o '.join(lost) if lost else ' como foi pedido'}")
    why = f"o {remote.provider} recusou por cota" if refused else f"a mãe {parent} ainda não subiu"
    say(f"{why}; {card['identifier']} {NOTICE} (tm.sh sync)")
    if not local.origin:
        say(f"o id {card['identifier']} não diz de que máquina veio: grave o rótulo curto da máquina (vps, nb) em "
            f"{local.origin_from} para os próximos nascerem KG-<origem>-<n> (KG-62)")
    emit({**card, "local": True, "pending_sync": True, "provider": remote.provider})
    return 0


def not_recorded(refused, exc, check):
    """check = onde conferir, quando o adapter kg chegou a ser chamado para gravar. A recusa dele (rc > 0) garante que nada entrou; morto por
    sinal ou com resposta ilegível, não se sabe, e a mensagem diz isso."""
    if refused is not None:
        sys.stderr.write(refused.stderr)
    if check and not (isinstance(exc, Fail) and exc.rc > 0):
        say(f"não sei se foi gravado no armazém local: antes de repetir, confira: se entrou, {check} ({exc})")
    else:
        say(f"NÃO foi gravado em lugar nenhum: {exc}")
    if isinstance(exc, NoStore):
        return exc.rc
    return max(getattr(exc, "rc", 1), 1) if refused is None else refused.returncode     # morto por sinal: rc < 0


# ── comentar ─────────────────────────────────────────────────────────────────
def comment_body(args):
    """(id, corpo, args para o remoto, stdin do remoto). A entrada padrão só se lê uma vez: daqui ela vai aos dois."""
    pos, path, i, ended = [], None, 0, False
    while i < len(args):
        a = args[i]
        if not ended and a == "--":
            ended = True
        elif not ended and (a == "--body-file" or a.startswith("--body-file=")):
            if "=" in a:
                path = a.split("=", 1)[1]
            else:
                i += 1
                path = args[i] if i < len(args) else None
        else:
            pos.append(a)
        i += 1
    if path is None and len(pos) == 2 and pos[1] == "-":
        body = sys.stdin.read()
        return pos[0], body, [pos[0], "--body-file", "/dev/stdin"], body
    if path is not None and len(pos) == 1:
        try:
            with open(path, encoding="utf-8") as fh:
                body = fh.read()
        except (OSError, UnicodeDecodeError) as e:
            raise Fail(f"--body-file ilegível: {e}", 2)
        return pos[0], body, [pos[0], "--body-file", "/dev/stdin"], body
    if path is None and len(pos) == 2:
        return pos[0], pos[1], args, None
    return None, None, args, None    # forma errada: o executável dá o uso


def comment(local, remote, args):
    ident, body, rargs, stdin = comment_body(args)
    if ident and KEY_RE.match(ident) and local.canon(ident) != ident:   # alias KG-<origem>-<n> do card antigo (KG-62)
        rargs = [local.canon(ident) if a == ident else a for a in rargs]
        ident = local.canon(ident)
    entry = local.entry(ident) if ident and KEY_RE.match(ident) else None
    if entry and entry.get("remote"):
        say(f"{ident} já subiu como {entry['remote']}: cite {entry['remote']} daqui em diante (o {ident} é só alias local)")
        rargs = [entry["remote"] if a == ident else a for a in rargs]
        ident, entry = entry["remote"], None
    refused = None
    if entry is None:
        refused = remote.call("comment.add", *rargs, stdin=stdin)
        if ident is None or not is_quota(refused):
            return replay(refused)
    check = None
    try:
        need_store()
        with local.lock():
            key = ident if entry else local.mirror(ident)
            e = local.entry(key)
            e["dirty"] = True     # antes de gravar: a queda no meio deixa o card marcado, nunca um comentário esquecido
            local.save(key, e)
            # o comentário pendente de card remoto não aparece no item.read dele: só no arquivo do espelho
            check = (f"o comentário aparece em tm.sh item.read {key}" if entry else
                     f"o comentário aparece em {os.path.join(local.root, 'store', 'cards', key.lower() + '.kg.yaml')}")
            out = local.kg("comment.add", key, "--body-file", "/dev/stdin", stdin=body)
    except (Fail, OSError, subprocess.SubprocessError, ValueError) as exc:
        return not_recorded(refused, exc, check)
    say(f"comentário de {ident} {NOTICE} (tm.sh sync)")
    emit({**out["comment"], "body": body, "issue": ident, "local_issue": key, "local": True, "pending_sync": True,
          "provider": remote.provider})
    return 0


# ── ler ──────────────────────────────────────────────────────────────────────
def pending_dependencies(cards, ident, box):
    """Junta às dependências lidas no remoto as que esperam o sync no armazém local (SAC-1692). True se juntou alguma."""
    def name(key):
        return (cards[key][1].get("remote") if key in cards else None) or key
    added = False
    for key, (card, e) in cards.items():
        if e.get("remote") and not e.get("links"):
            continue      # tudo o que este card tinha a dizer já subiu
        settled = {*(e.get("links_sent") or []), *(f.get("rel") for f in e.get("links_failed") or [])}   # subiu ou foi recusada
        for r in card.get("relations") or []:
            kind, me, other = r["type"], name(key), name(r["identifier"])
            if kind not in ("blocks", "blocked_by") or ident not in (me, other) or f"{kind}|{other}" in settled:
                continue
            side = "depends_on" if (kind == "blocked_by") == (me == ident) else "needed_by"
            ref = other if me == ident else me
            if ref not in box[side]:
                box[side].append(ref)
                box["recorded"] = added = True
    return added


def with_local_children(local, remote, verb, args):
    r = remote.call(verb, *args)
    if r.returncode != 0:
        return replay(r)
    data = json.loads(r.stdout)
    if verb == "item.read" and not isinstance(data.get("hierarchy"), dict) and not isinstance(data.get("dependencies"), dict):
        return replay(r)      # o --lean não tem onde pôr subtarefa nem relação: não lista o armazém (KG-vps-858)
    ident = data.get("identifier") if verb == "item.read" else data.get("parent")
    try:
        on_disk, unread = local.on_disk()
        cards = local.cards()
        lost = bool(unread or set(on_disk) - set(cards))      # pasta sem permissão não é pasta vazia
    except (Fail, OSError, ValueError) as e:     # o armazém local com defeito não derruba a leitura do remoto
        say(f"lacuna: não li as subtarefas locais pendentes ({e})")
        cards, lost = {}, True
    keys = {k for k, (_, e) in cards.items() if e.get("remote") == ident}
    kids = [{"identifier": c["identifier"], "title": c["title"], "state": c["state"], "local": True, "pending_sync": True}
            for c, e in cards.values() if not e.get("remote") and (c.get("parent") or {}).get("identifier") in keys]
    deps = data.get("dependencies") if verb == "item.read" else None
    linked = isinstance(deps, dict) and pending_dependencies(cards, ident, deps)
    if lost and isinstance(deps, dict) and deps["recorded"] is False:
        deps["recorded"], linked = None, True      # o card local que não se leu pode ter a relação
    box = data.get("hierarchy") if verb == "item.read" else data
    if not isinstance(box, dict) or not (kids or linked):     # item.read --lean não traz a hierarquia
        return replay(r)
    box["subtasks"] = list(box.get("subtasks") or []) + kids
    if "count" in box:
        box["count"] = len(box["subtasks"])
    sys.stderr.write(r.stderr)
    emit(data)
    return 0


def on_local_card(local, remote, verb, args):
    key = args[0]
    with local.lock():      # a mesma trava do sync: a edição não cai entre ele ler o card e marcar o envio
        entry = local.entry(key)
        if not entry or not entry.get("remote"):
            if verb == "estimate.points":   # o sync não leva pontos: aceitar aqui os perderia em silêncio (SAC-1592)
                raise Fail(f"{key} ainda não subiu ao provider, e o sync não leva story points: rode `tm.sh sync` e "
                           "grave os pontos no id remoto. Enquanto o provider não tem espaço, anote os pontos na descrição "
                           f"(`tm.sh item.update {key} --description \"...\"`), que sobe com o card; nada gravado", 2)
            out = local.kg(verb, *args)
            emit({**out, "local": True, "pending_sync": True} if isinstance(out, dict) else out)
            return 0
    # já subiu: a regra é citar o id remoto daqui em diante, e o local vira só o caminho de volta
    say(f"{key} já subiu como {entry['remote']}: cite {entry['remote']} daqui em diante (o {key} é só alias local)")
    remote.become([verb, entry["remote"], *args[1:]])


# ── sync ─────────────────────────────────────────────────────────────────────
class Quota(Exception):
    pass


# Teto da retentativa de relação (KG-63, passada de delta): falha transitória seguida N vezes na mesma relação (um 5xx
# ou 429 que nunca passa) deixa de ser transitória e vai para links_failed com o motivo. TM_LINK_RETRIES troca o teto.
LINK_RETRIES = 5


def link_retries():
    try:
        n = int(os.environ.get("TM_LINK_RETRIES", LINK_RETRIES))
    except ValueError:
        raise Fail(f"TM_LINK_RETRIES inválido: '{os.environ.get('TM_LINK_RETRIES')}' (inteiro ≥ 1)", 2)
    if n < 1:
        raise Fail(f"TM_LINK_RETRIES inválido: '{n}' (inteiro ≥ 1)", 2)
    return n


class Transient(Fail):
    """Falha que passa sozinha (rede, tempo, 5xx, 429, limite de taxa): a mesma chamada vale de novo no próximo sync."""


class PersonRefused(Fail):
    """O provider não tem a pessoa pedida (inexistente, ambígua ou inativa): repetir a chamada não muda nada."""
    def __init__(self, msg, info):
        super().__init__(msg)
        self.role, self.person, self.why = info.get("role"), info.get("person"), info.get("why")


def push(remote, verb, *args, stdin=None, env=None):
    r = remote.call(verb, *args, stdin=stdin, env=env)
    why = reason_of(r)
    if why == "quota":
        raise Quota()
    if why == "person":
        raise PersonRefused(f"{verb}: {r.stderr.strip()[-300:]}", json.loads(r.stdout))
    if r.returncode != 0:
        raise (Transient if why == "transient" else Fail)(f"{verb}: {r.stderr.strip()[:300]}")
    try:
        return json.loads(r.stdout)
    except ValueError:
        # resposta que não é JSON vira falha deste card, nunca um traceback que derruba o sync inteiro
        raise Fail(f"{verb}: resposta do provider não é JSON: {r.stdout.strip()[:160]!r}")


def swap_refs(local, text):
    def one(m):
        e = local.entry(local.canon(m.group(0)))
        return (e or {}).get("remote") or m.group(0)
    return REF_RE.sub(one, text or "")


FIELDS = (("title", "item.update"), ("description", "item.update"), ("state", "status.transition"))


def digest(text):
    return hashlib.sha256(text.encode("utf-8", "surrogatepass")).hexdigest()


def values(card):
    return {"title": card["title"], "description": card.get("description") or "", "state": card["state"]["name"]}


def there(field, text):
    """O hash de um valor como o provider o guarda: espaço nas pontas e maiúscula do estado não são edição."""
    return digest(text.strip().lower() if field == "state" else text.strip())


def requester_line(card, text):
    """(linha `Solicitante:`, resto) da descrição do provider. A linha é o adapter remoto quem põe, ao criar com
    --requester: não é edição alheia, e reescrever a descrição sem ela apagaria quem pediu."""
    head, _, rest = text.partition("\n")
    if card.get("requester") and head.startswith("Solicitante:"):
        return head, rest.lstrip("\n")
    return "", text


def keep_remote(local, key, field, ident, text):
    """Grava num arquivo novo o valor que está no provider e vai ser trocado pelo local. Falhou, nada se sobrescreve."""
    folder = os.path.join(local.root, "overwritten")
    path = os.path.join(folder, f"{key}-{field}-{uuid.uuid4().hex[:12]}.txt")
    try:
        os.makedirs(folder, mode=0o700, exist_ok=True)
        with open(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w", encoding="utf-8") as fh:
            fh.write(text)
            fh.flush()
            os.fsync(fh.fileno())
    except (OSError, ValueError) as exc:
        raise Fail(f"{field} de {ident} mudou nos dois lados e não consegui guardar o valor de lá ({exc}); não sobrescrevi")
    return path


def catch_up(local, remote, key, card, e, made, conflicts):
    """O card já está lá de um envio sem confirmação (`made`). Campo a campo, sobe só o que mudou no LOCAL desde um dos
    envios incertos. Se o mesmo campo também mudou lá, vence o local, e o valor de lá é guardado antes e avisado.
    "sent" = por envio incerto, [hash local, hash do que foi enviado] de cada campo. "known" = hashes de valores de lá
    que não são edição alheia por descobrir: os que este sync mandou, como o provider os devolveu, e os já guardados."""
    ident, now, found = made["identifier"], values(card), values(made)
    line, found["description"] = requester_line(card, found["description"])
    for field, verb in FIELDS:
        mine = digest(now[field])
        if all(s[field][0] == mine for s in e["sent"]):
            continue
        want = now[field] if field == "state" else swap_refs(local, now[field])
        if there(field, found[field]) != there(field, want):
            known = e.setdefault("known", {}).setdefault(field, [])
            if there(field, found[field]) not in [*known, *(s[field][1] for s in e["sent"])]:
                path = keep_remote(local, key, field, ident, found[field])
                conflicts.append({"field": field, "local": key, "remote": ident, "file": path})
                say(f"{field} de {ident} não é o que foi enviado e mudou também em {key}: vale o local; "
                    f"o valor que estava lá ficou em {path}")
                known.append(there(field, found[field]))
            known.append(there(field, want))     # antes do envio: a resposta pode se perder
            local.save(key, e)
            full = f"{line}\n\n{want}" if field == "description" and line else want
            back = push(remote, verb, ident, *([want] if field == "state" else [f"--{field}", full]))
            if field != "state" and isinstance(back.get(field), str):
                known.append(there(field, requester_line(card, back[field])[1] if field == "description" else back[field]))
        for s in e["sent"]:
            s[field][0] = mine
        local.save(key, e)


ROLES = {"assignee": "responsável", "requester": "solicitante", "watcher": "seguidor"}


def warning(role, who, exc):
    """Uma pessoa que não chegou ao provider. why: not_found, ambiguous ou inactive; None = outra falha, dita em error."""
    return {"role": role, "person": who, "why": getattr(exc, "why", None), "error": str(exc)[:300]}


def send_people(remote, card, ident, resumed, lost):
    """Depois de o card existir lá: os seguidores somados no local e, quando o envio foi retomado (a resposta se perdeu),
    também o solicitante, que pode não ter chegado. Pessoa recusada não prende o card: vai para `lost`, com a cura no stderr."""
    known = {(x["role"], x["person"]) for x in lost}
    for who in card.get("watchers") or []:
        role = "requester" if who == card.get("requester") else "watcher"
        if (role == "watcher" or resumed) and (role, who) not in known:
            try:
                push(remote, "watcher.add", ident, who)
            except (Fail, Quota) as exc:
                lost.append(warning(role, who, exc))
                say(f"{ident} subiu, mas watcher.add de {who} falhou ({str(exc)[:160]}). Cura à mão: tm.sh watcher.add {ident} {who}")


def keep_assignee(remote, key, card, ident, conflicts, lost):
    """Envio retomado: o card já está lá e alguém pode ter trocado o responsável. Vale o do provider; a divergência (o
    `--clear` local inclusive) vira conflito com os dois valores, nunca uma escrita. Falha de rede aqui deixa o envio incerto."""
    there = push(remote, "assignee.list", ident)["assignee"]
    mine = (card.get("assignee") or {}).get("name")
    mine_id = None
    if mine:
        try:
            mine_id = push(remote, "assignee.list", "--resolve", mine)["people"][0]["id"]
        except PersonRefused as exc:
            lost.append(warning("assignee", mine, exc))
            say_lost(key, lost[-1])
            if not there:
                return
    if mine_id != (there or {}).get("id"):
        theirs = there and (there.get("email") or there.get("name"))
        conflicts.append({"field": "assignee", "local": key, "remote": ident, "local_value": mine, "remote_value": theirs})
        say(f"o responsável de {ident} é {theirs or '(nenhum)'} e o de {key} é {mine or '(nenhum)'}: vale o do provider."
            + (f" Para trocar: tm.sh assignee.set {ident} {mine}" if mine_id else ""))


def say_lost(key, x):
    say(f"{key}: o {ROLES[x['role']]} «{x['person']}» não foi achado no provider ({x['why']}); o card sobe sem essa pessoa, e o "
        "nome fica no registro local")


def create_there(remote, args, lost):
    """item.create; a pessoa que o provider não acha sai do pedido, com aviso, e o card nasce sem ela. A recusa de pessoa vem
    antes da escrita, então repetir aqui não duplica. Qualquer outra falha sobe como veio."""
    while True:
        try:
            # a guarda vale quando o card nasce, não aqui: um `refuse` deixaria o card sem dono preso no armazém
            return push(remote, "item.create", *args, env={"TM_ASSIGNEE_GUARD": "off"})
        except PersonRefused as exc:
            if exc.role not in ("assignee", "requester") or f"--{exc.role}" not in args:
                raise
            at = args.index(f"--{exc.role}")
            lost.append(warning(exc.role, args[at + 1], exc))
            args = args[:at] + args[at + 2:]


def send_card(local, remote, key, card, e, conflicts, warnings):
    parent = (card.get("parent") or {}).get("identifier")
    parent_remote = (local.entry(parent) or {}).get("remote") if parent else None
    if parent and not parent_remote:
        raise Fail(f"a mãe {parent} ainda não subiu")
    made, resumed, lost = None, False, []     # lost = as pessoas que não chegaram ao provider
    if e.get("status") == "sending":       # um envio anterior não foi confirmado: já existe lá?
        r = remote.call("item.read", e["uuid"], "--lean")
        made = json.loads(r.stdout) if r.returncode == 0 else None
        if made:
            resumed = True
            catch_up(local, remote, key, card, e, made, conflicts)
            keep_assignee(remote, key, card, made["identifier"], conflicts, lost)
    if made is None:
        e.setdefault("uuid", str(uuid.uuid4()))
        uncertain = (e.get("sent") or []) if e.get("status") == "sending" else []
        state = card["state"]["name"]
        asked = e.get("state") or ""
        if state.lower() == (asked.lower() if asked.lower() in KG_STATES else "backlog"):
            state = e.get("state")         # ninguém o mexeu no local: vale o que foi pedido ao criar, ou o padrão de lá
        # sem --state, o estado é o padrão do time, que não se sabe daqui: supõe Backlog
        going = {"title": swap_refs(local, card["title"]), "description": swap_refs(local, card.get("description")),
                 "state": state or "Backlog"}
        birth = {f: [digest(v), there(f, going[f])] for f, v in values(card).items()}
        e.update(status="sending", sent=[*uncertain, birth])
        local.save(key, e)
        args = ["--id", e["uuid"], "--title", going["title"]]
        for name, value in (("--description", going["description"]),
                            ("--project", (card.get("project") or {}).get("name")), ("--parent", parent_remote),
                            ("--team", None if parent_remote else e.get("team")), ("--state", state),
                            ("--assignee", (card.get("assignee") or {}).get("name")), ("--requester", card.get("requester")),
                            ("--priority", str(card["priority"]) if card.get("priority") else None)):
            if value:
                args += [name, value]
        try:
            made = create_there(remote, args, lost)
        except Quota:
            # ESTE envio com certeza não criou; um anterior sem confirmação continua incerto
            e.update(status="sending" if uncertain else "pending", sent=uncertain)
            local.save(key, e)
            raise
        for x in lost:
            say_lost(key, x)
    e.update(remote=made["identifier"], url=made.get("url"), status="sent", dirty=True)
    local.save(key, e)
    if made.get("watcher_applied") is False:
        say(f"{made['identifier']} subiu, mas o solicitante não virou seguidor. Cura à mão: "
            f"tm.sh watcher.add {made['identifier']} {card['requester']}")
        lost.append(warning("requester", card["requester"], "o solicitante não virou seguidor"))
    send_people(remote, card, made["identifier"], resumed, lost)
    if lost:
        e["people_failed"] = lost
        local.save(key, e)
        warnings += [{"local": key, "remote": made["identifier"], **x} for x in lost]
    return {"local": key, "remote": made["identifier"], "url": made.get("url")}


def send_comments(local, remote, key, e):
    sent = 0
    done = e.setdefault("comments", {})
    for c in local.kg("item.read", key)["comments"]:
        n = c["id"].split("#c")[1]
        d = done.setdefault(n, {"uuid": str(uuid.uuid4()), "status": "pending"})
        if d["status"] == "sent":
            continue
        if d["status"] == "sending":
            there = {x["id"] for x in push(remote, "comment.list", e["remote"])["comments"]}
        else:
            there = set()
            d["status"] = "sending"
            local.save(key, e)
        if d["uuid"] not in there:
            try:
                push(remote, "comment.add", e["remote"], "--id", d["uuid"], "--body-file", "/dev/stdin",
                     stdin=swap_refs(local, c["body"]))
            except Quota:
                d["status"] = "pending"
                local.save(key, e)
                raise
        d["status"] = "sent"
        local.save(key, e)
        sent += 1
    e["dirty"] = False
    local.save(key, e)
    return sent


def send_links(local, remote, key, e):
    """As relações do card (KG-63) sobem depois dele e do destino: destino local ainda não enviado espera o próximo sync.
    O que subiu fica em links_sent; o link.create do Linear relê as relações antes e também não duplica.
    Relação que o provider RECUSA (verbo ausente, issue de destino inexistente, validação) NÃO prende o card: fica em
    links_failed, com o motivo, aviso e a cura à mão, e o sync segue. A falha TRANSITÓRIA (rede, tempo, 5xx, 429) deixa
    a relação pendente, sem links_failed, para o próximo sync. A cota para o sync, como nos cards.
    A retentativa tem teto: na TM_LINK_RETRIES-ésima falha transitória seguida da mesma relação, ela vai para
    links_failed com o motivo (a contagem fica em link_tries, e zera quando a relação sobe ou vai para links_failed).
    Devolve (enviadas, transitórias, recusadas agora)."""
    sent, left, retry, refused = 0, 0, 0, 0
    done = e.setdefault("links_sent", [])
    failed = e.setdefault("links_failed", [])
    tries = e.setdefault("link_tries", {})
    cap = link_retries()
    for r in local.kg("item.read", key, "--lean").get("relations") or []:
        to, kind = r.get("identifier"), r.get("type")
        if to and KEY_RE.fullmatch(to):
            te = local.entry(local.canon(to))
            if not te or not te.get("remote"):
                left += 1
                continue
            to = te["remote"]
        sig = f"{kind}|{to}"
        if sig in done or any(f.get("rel") == sig for f in failed):
            continue
        try:
            push(remote, "link.create", e["remote"], to, "--type", kind)
        except Transient as exc:
            tries[sig] = tries.get(sig, 0) + 1
            if tries[sig] >= cap:
                refused += 1
                failed.append({"rel": sig, "error": f"{tries.pop(sig)} falhas transitórias seguidas, a última: {str(exc)[:240]}"})
                local.save(key, e)
                say(f"a relação {e['remote']} {kind} {to} falhou {cap} vez(es) seguidas por falha transitória e foi para "
                    f"links_failed ({str(exc)[:160]}). Cura à mão: tm.sh link.create {e['remote']} {to} --type {kind}")
                continue
            left += 1
            retry += 1
            local.save(key, e)
            say(f"a relação {e['remote']} {kind} {to} não subiu por falha transitória ({str(exc)[:160]}); "
                f"segue pendente para o próximo sync ({tries[sig]} de {cap} tentativas)")
            continue
        except Fail as exc:
            refused += 1
            tries.pop(sig, None)
            failed.append({"rel": sig, "error": str(exc)[:300]})
            local.save(key, e)
            say(f"a relação {e['remote']} {kind} {to} não subiu ({str(exc)[:160]}); o card segue enviado. "
                f"Cura à mão: tm.sh link.create {e['remote']} {to} --type {kind}")
            continue
        done.append(sig)
        tries.pop(sig, None)
        local.save(key, e)
        sent += 1
    e["links"] = left > 0
    local.save(key, e)
    return sent, retry, refused


def link(local, remote, args):
    """link.create com card local de um dos lados (KG-63): grava no armazém local e sobe no sync. Os dois lados já
    no provider: vai direto a ele."""
    o, pos = parse_opts(args)
    if len(pos) != 2:
        raise Fail("uso: tm.sh link.create <de> <para> [--type relates|blocks|blocked_by|duplicates]", 2)
    src, dst = (local.canon(x) if KEY_RE.match(x) else x for x in pos)
    se = local.entry(src) if KEY_RE.match(src) else None
    de = local.entry(dst) if KEY_RE.match(dst) else None
    if KEY_RE.match(src) and se is None:
        raise Fail(f"{src} não está no armazém local", 1)
    if KEY_RE.match(dst) and de is None:
        raise Fail(f"{dst} não está no armazém local", 1)
    remote_src = se.get("remote") if se else src
    remote_dst = de.get("remote") if de else dst
    kind = ["--type", o["type"]] if o.get("type") else []
    if remote_src and remote_dst:
        remote.become(["link.create", remote_src, remote_dst, *kind])
    with local.lock():
        holder = src if se is not None else local.mirror(src)     # card remoto apontando para um local: o espelho guarda
        out = local.kg("link.create", holder, dst, *kind)
        e = local.entry(holder)
        e["links"] = True
        local.save(holder, e)
    say(f"relação {src} {out['type']} {dst} {NOTICE} (tm.sh sync)")
    emit({**out, "from": src, "local": True, "pending_sync": True})
    return 0


rename_left = 1.0      # segundos que o sync inteiro ainda pode esperar pelo registro de card das sessões


def adopt_node(ident, key):
    """O card subiu: o id remoto ganha o nó, com as arestas do grafo local (SAC-1244). Falha do nó não desfaz o envio."""
    r = subprocess.run(["python3", "-I", "-B", os.path.join(HERE, "card-node.py"), "adopt", ident, "--from", key],
                       capture_output=True, text=True)
    if r.returncode != 0:
        say(f"{ident} subiu sem nó no grafo: {r.stderr.strip()[:300]} (cura: card-node.py ensure {ident})")
    work = os.path.join(HERE, "work_now.py")     # a sessão que declarou o KG-<n> passa a declarar o id remoto (SAC-1692)
    if os.path.isfile(work):
        global rename_left
        t0 = time.monotonic()
        subprocess.run(["python3", "-I", "-B", work, "rename", key, ident, "--wait", f"{rename_left:.3f}"], stdout=subprocess.DEVNULL)
        rename_left = max(0.0, rename_left - (time.monotonic() - t0))


def waiting(e):
    return not e.get("remote") or bool(e.get("dirty")) or bool(e.get("links"))


def sync(local, remote, args):
    if args not in ([], ["--dry-run"]):
        raise Fail("uso: tm.sh sync [--dry-run]", 2)
    cards = local.cards()
    queue = [k for k, (_, e) in cards.items() if waiting(e)]
    out = {"synced": [], "comments_sent": 0, "links_sent": 0, "links_retry": 0, "links_refused": 0, "failed": [],
           "conflicts": [], "warnings": [], "pending": queue, "stopped": None}
    if args:
        out["cards"] = [{"local": k, "title": cards[k][0]["title"]} for k in queue]
    if args or not queue:
        emit(out)
        return 0
    link_retries()   # TM_LINK_RETRIES inválido para aqui com rc 2, só quando há o que enviar e antes de qualquer envio
    for key in queue:
        try:
            with local.lock():
                card, e = local.cards()[key]     # relê sob a trava: outro sync pode ter acabado de enviar
                if not e.get("remote"):
                    out["synced"].append(send_card(local, remote, key, card, e, out["conflicts"], out["warnings"]))
                    adopt_node(e["remote"], key)
                if e.get("dirty"):
                    out["comments_sent"] += send_comments(local, remote, key, e)
        except Quota:
            out["stopped"] = "quota"
            break
        except (Fail, OSError) as exc:
            out["failed"].append({"local": key, "error": str(exc)})
    # as relações depois de todos os cards: o destino que nasceu depois da origem já tem id remoto nesta mesma passada.
    # Roda também quando a cota parou os cards: relação não conta na cota de issues, e o card que já subiu não fica
    # pendente só por ela
    for key, (_, e) in local.cards().items():
        if not (e.get("remote") and e.get("links")):
            continue
        try:
            with local.lock():
                sent, retry, refused = send_links(local, remote, key, local.cards()[key][1])
            out["links_sent"] += sent
            out["links_retry"] += retry
            out["links_refused"] += refused
        except Quota:
            out["stopped"] = "quota"
            break
        except (Fail, OSError) as exc:
            out["failed"].append({"local": key, "error": str(exc)})
    out["pending"] = [k for k, (_, e) in local.cards().items() if waiting(e)]
    if not out["stopped"] and out["links_retry"]:
        out["stopped"] = "transient"
    emit(out)
    # A falha real se diz SEMPRE, e vence a pendência: rc 1 = falhou (um card não subiu, ou o provider recusou uma
    # relação); rc 3 = só ficou pendência para retentar, e a saída diz a causa (cota ou falha transitória)
    for f in out["failed"]:
        say(f"{f['local']} não subiu e segue pendente: {f['error']}")
    if out["links_refused"]:
        say(f"{out['links_refused']} relação(ões) recusadas pelo {remote.provider} ficaram em links_failed, com o motivo")
    if out["stopped"] == "quota":
        say(f"{'e ' if out['failed'] or out['links_refused'] else ''}por cota: o {remote.provider} segue sem espaço, "
            f"{len(out['pending'])} pendente(s) guardado(s) em {local.root}")
    if out["stopped"] == "transient":
        say(f"{'e ' if out['failed'] or out['links_refused'] else ''}por falha transitória: {out['links_retry']} "
            f"relação(ões) seguem pendentes e voltam no próximo sync ({len(out['pending'])} card(s) pendente(s))")
    if out["failed"] or out["links_refused"]:
        return 1
    return 3 if out["stopped"] else 0


def main(argv):
    if len(argv) < 4:
        raise Fail("uso interno: quota-fallback.py <provider> <py|sh> <executável> <verbo> [args]", 2)
    remote, verb, args = Remote(*argv[:3]), argv[3], argv[4:]
    if verb == "item.create" or verb == "hierarchy.subtask_create":
        return create(Local(), remote, verb, args)
    if verb == "comment.add":
        return comment(Local(), remote, args)
    if verb == "link.create" and any(KEY_RE.match(a) for a in args[:2]):
        return link(Local(), remote, args)
    if verb == "sync":
        return sync(Local(), remote, args)
    if verb == "local.aliases":
        found, doubt = Local().aliases(args[0]) if args else ([], {})
        print("\n".join([*found, *(f"?{k}={path}" for k, path in sorted(doubt.items()))]))
        return 0
    if verb == "local.pending":
        local = Local()
        keys, unreadable = local.on_disk()   # antes da leitura: card que nasce no meio não vira «ilegível»
        cards = local.cards()
        emit({"issues": [{**c, "delivery_uuid": e.get("uuid")} for c, e in cards.values() if not e.get("remote")],
              "unreadable": unreadable + sorted(k for k in keys if k not in cards)})
        return 0
    if verb in ("item.read", "hierarchy.subtask_list") or (args and KEY_RE.match(args[0])):
        local = Local()
        if args and KEY_RE.match(args[0]):
            args = [local.canon(args[0]), *args[1:]]
        if args and KEY_RE.match(args[0]) and local.entry(args[0]):
            return on_local_card(local, remote, verb, args)
        if verb in ("item.read", "hierarchy.subtask_list") and (local.exists() or local.on_disk()[1]):
            return with_local_children(local, remote, verb, args)
    remote.become([verb, *args])


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Fail as exc:
        say(str(exc))
        sys.exit(exc.rc)
