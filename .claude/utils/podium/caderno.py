"""Caderno da Mestra (RFC-0006 D21/D22): as lições que o maestro aprovou viram parte do papel dela.

Uma lição nasce PROPOSTA (pela Mestra no fechamento do dia, ou pelo terminal), com a evidência de onde veio.
Só o maestro aprova, edita, descarta ou aposenta (o servidor confere o ator). As aprovadas entram no papel da
Mestra e das ajudantes, numa seção própria, e valem a partir da próxima vez que elas abrem. Lição com escopo
"geral" (vale além deste repositório) também vira entrada do /meta:diary quando aprovada (F12.3).
"""
from __future__ import annotations

import json
import os
import time
from pathlib import Path

NAME = "caderno.json"
SCOPES = ("repo", "geral")


def _slug(text: str) -> str:
    import re
    import unicodedata
    s = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()
    words = re.findall(r"[a-z0-9]+", s)[:7]
    return "-".join(words) or "licao"


def diary_entry(repo: Path, item: dict, now: float | None = None) -> Path:
    """Ponte para o /meta:diary (D22): a lição "geral" aprovada vira uma entrada do diário do Onion, no formato dele,
    visível ao core (classification protected) para o Marcio e o Onion aproveitarem."""
    now = now or time.time()
    day = time.strftime("%Y-%m-%d", time.localtime(now))
    review = time.strftime("%Y-%m-%d", time.localtime(now + 90 * 86400))
    instance = Path(repo).name
    try:
        for ln in (Path(repo) / ".claude" / ".onion-version").read_text().splitlines():
            if ln.startswith("instance:"):
                instance = ln.split(":", 1)[1].strip() or instance
    except OSError:
        pass
    d = Path(repo) / ".claude" / "diary"
    d.mkdir(parents=True, exist_ok=True)
    path = d / f"{day}-podium-{_slug(item['text'])}.md"
    path.write_text(f"""---
date: {day}
instance: {instance}
type: learning
classification: protected
tags: [podium, mestra, orquestracao]
affects: [meta, engineering]
breadcrumb_for: []
share_with: []
next_recommended: ""
review_after: {review}
conflict_class: static
---

## Signal
{item['text']}

## Evidence
- {item['evidence']}
- Proposta {'pela Mestra' if item.get('by') == 'mestra' else 'no Pódio'} e aprovada pelo maestro em {day} (lição {item['id']} do
  caderno da Mestra, Pódio, RFC-0006 §15.3).{chr(10) + '- Texto editado pelo maestro; a proposta original era: ' + item['original'] if item.get('original') else ''}

## Next crumb
Se a regra vale para a orquestração de sessões em geral (não só neste repositório), levar ao core do Onion junto com o
Pódio e a Mestra (RFC-0006), para virar parte do papel padrão da Mestra.
""")
    return path


class CadernoError(Exception):
    pass


class Caderno:
    def __init__(self, state_dir: Path):
        self.path = Path(state_dir) / NAME
        try:
            d = json.loads(self.path.read_text())
            self.items = d.get("items", []) if isinstance(d, dict) else []
        except (OSError, ValueError):
            self.items = []

    def _save(self) -> None:
        tmp = self.path.with_suffix(".tmp")
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            json.dump({"items": self.items}, f, ensure_ascii=False, indent=1)
        os.replace(tmp, self.path)

    def _get(self, lid: str) -> dict:
        for it in self.items:
            if it["id"] == lid:
                return it
        raise CadernoError("Lição não encontrada.")

    def view(self) -> list[dict]:
        return list(self.items)

    def propose(self, text: str, evidence: str, scope: str = "repo", by: str = "mestra", now: float | None = None) -> dict:
        text, evidence = (text or "").strip(), (evidence or "").strip()
        if not text or not evidence:
            raise CadernoError("Lição precisa do texto e da evidência (quando e como o maestro decidiu).")
        if scope not in SCOPES:
            raise CadernoError("Escopo: repo ou geral.")
        if any(it["text"].lower() == text.lower() and it["status"] in ("proposed", "approved") for it in self.items):
            raise CadernoError("Essa lição já está no caderno.")
        now = now or time.time()
        it = {"id": f"L{len(self.items) + 1}", "text": text[:1500], "evidence": evidence[:1500], "scope": scope,
              "status": "proposed", "by": by, "created": now, "decided": None}
        self.items.append(it)
        self._save()
        return it

    def decide(self, lid: str, what: str, text: str | None = None, now: float | None = None) -> dict:
        """Só o maestro: approve | discard | retire | edit (edit também aprova)."""
        it = self._get(lid)
        now = now or time.time()
        if what in ("approve", "edit"):
            if what == "edit":
                if not (text or "").strip():
                    raise CadernoError("O texto editado está vazio.")
                it["original"] = it.get("original") or it["text"]
                it["text"] = text.strip()[:1500]
            it.update(status="approved", decided=now)
        elif what == "discard":
            if it["status"] != "proposed":
                raise CadernoError("Só se descarta lição proposta; a aprovada se aposenta.")
            it.update(status="discarded", decided=now)
        elif what == "retire":
            if it["status"] != "approved":
                raise CadernoError("Só se aposenta lição aprovada.")
            it.update(status="retired", decided=now)
        else:
            raise CadernoError("Ação inválida.")
        self._save()
        return it

    def role_section(self) -> str:
        """O trecho que entra no papel da Mestra e das ajudantes."""
        ok = [it for it in self.items if it["status"] == "approved"]
        if not ok:
            return ""
        lines = ["", "## Caderno: lições aprovadas pelo maestro", "",
                 "Valem como regra, acima do seu julgamento e abaixo de uma ordem nova do maestro. Cada uma diz de onde veio.",
                 ""]
        for it in ok:
            lines.append(f"- **{it['text']}** _(de onde veio: {it['evidence']})_")
        return "\n".join(lines) + "\n"
