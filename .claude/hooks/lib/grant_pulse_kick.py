#!/usr/bin/env -S python3 -I
"""grant_pulse_kick.py — dispara o pulso completo da batuta quando a batuta acaba de ser concedida (SAC-1580).

POR QUÊ : em 21/12 seis gates pesados do core rodaram juntos na VPS (lint de 40 a 50 min contra 15 a 20 sozinho, carga
          17 a 37, notebook livre) e ninguém mediu na concessão da batuta. A concessão passa a disparar o pulso.
COMO    : o hook UserPromptSubmit (userprompt-one-touch-approval.sh) chama este auxiliar com o MESMO payload, depois que o
          motor baton_grant.py respondeu. O motor só grava o marcador <estado>/grant-pulse-<sessão>.tsv (epoch, «-»,
          saída); aqui, marcador desta sessão com pid «-» e epoch recente (≤ 120 s) dispara o pulso EM FUNDO
          (`timeout 600 nice -n 10 bash <pulso> <cwd> --self <sessão>`, sessão nova, stdout na saída do marcador) e
          regrava o marcador com o pid. Sem marcador fresco não faz nada (todo prompt passa por aqui).
          O disparo mora FORA do baton_grant.py de propósito: o que aquele motor executa é fecho do veto do MOAT (REGRA
          117), e o pulso não precisa virar guarda.
SAÍDA   : nenhuma no stdout (o hook imprime um JSON só, o do motor). Falha é dita no stderr e o marcador fica com «-»: a
          barra (7) do stop-baton-dispatch-guard.sh cobra o carimbo do pulso do mesmo jeito.
ESCAPES : ONION_BATON_GRANT_PULSE=off desliga; ONION_BATON_GRANT_PULSE_CMD troca o medidor (bancada).
ESTADO  : BATON_STATE_DIR, senão $XDG_STATE_HOME/onion/baton (o mesmo do pulso e do motor).
"""
import json
import os
import re
import subprocess
import sys
import time

FRESH_S = 120


def main():
    if os.environ.get("ONION_BATON_GRANT_PULSE", "on") == "off":
        return 0
    try:
        payload = json.loads(sys.stdin.read() or "{}")
    except (ValueError, OSError):
        return 0
    if not isinstance(payload, dict):
        return 0
    sid = str(payload.get("session_id") or "")
    if not re.fullmatch(r"[A-Za-z0-9_-]{8,128}", sid):
        return 0
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    sd = os.environ.get("BATON_STATE_DIR") or os.path.join(base, "onion", "baton")
    marker = os.path.join(sd, "grant-pulse-%s.tsv" % sid)
    try:
        f = open(marker, encoding="utf-8").read().rstrip("\n").split("\t")
    except OSError:
        return 0
    if len(f) < 3 or not f[0].isdigit() or f[1] != "-" or time.time() - int(f[0]) > FRESH_S:
        return 0
    here = os.path.dirname(os.path.abspath(__file__))
    pulse = os.environ.get("ONION_BATON_GRANT_PULSE_CMD") or os.path.normpath(
        os.path.join(here, "..", "..", "validation", "baton-pulse.sh"))
    cwd = payload.get("cwd") if isinstance(payload.get("cwd"), str) and os.path.isdir(payload.get("cwd")) else os.getcwd()
    out = f[2]
    try:
        if not os.path.isfile(pulse):
            raise OSError("medidor ausente: %s" % pulse)
        fd = os.open(out, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
        try:
            p = subprocess.Popen(["timeout", "600", "nice", "-n", "10", "bash", pulse, cwd, "--self", sid], cwd=cwd,
                                 env=dict(os.environ, CLAUDE_CODE_SESSION_ID=sid), stdin=subprocess.DEVNULL, stdout=fd,
                                 stderr=subprocess.STDOUT, start_new_session=True)
        finally:
            os.close(fd)
    except (OSError, subprocess.SubprocessError) as e:
        print("grant_pulse_kick: pulso da concessão NÃO disparado (%s); o fim do turno cobra o carimbo" % e, file=sys.stderr)
        return 0
    try:
        tmp = "%s.%d.tmp" % (marker, os.getpid())
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write("%s\t%d\t%s\n" % (f[0], p.pid, out))
        os.replace(tmp, marker)
    except OSError as e:
        print("grant_pulse_kick: pid %d do pulso não gravado no marcador (%s)" % (p.pid, e), file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
