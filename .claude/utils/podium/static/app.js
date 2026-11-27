// Pódio — página. Tudo o que vem da API é dado não confiável (R15.2): vai para o DOM escapado.
"use strict";
{
const WAIT = ["waiting_reply", "waiting_permission", "waiting_question"];
const KIND = {waiting_reply: "Resposta", waiting_permission: "Permissão", waiting_question: "Escolha",
              working: "Trabalhando", starting: "Iniciando", ended: "Encerrada"};
const STATE = {waiting_reply: "espera sua resposta", waiting_permission: "pede permissão", waiting_question: "pergunta",
               working: "trabalhando", starting: "iniciando", ended: "encerrada"};
const SRC = {recap: "recap do Claude Code", last_answer: "última resposta da sessão", stop_hook: "última resposta da sessão"};
const $ = id => document.getElementById(id);
const safeUrl = u => /^https?:\/\//i.test(String(u || "")) ? String(u) : "#";
const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({"&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"}[c]));

// --- token: vem no fragmento (#t=…), fica só nesta aba e sai da barra de endereço -------------------
let token = "", wanted = null;
try {
  const ws = location.hash.match(/(?:^#|&)s=([\w-]+)/); if (ws) wanted = ws[1];
  const m = location.hash.match(/(?:^#|&)t=([\w-]+)/);
  if (m) { token = m[1]; sessionStorage.setItem("podium-token", token); history.replaceState(null, "", location.pathname); }
  else token = sessionStorage.getItem("podium-token") || "";
} catch (e) { /* sem sessionStorage: só vale o fragmento */ }

const sessions = new Map();   // id → resumo
const cards = new Map();      // id → cartão completo
const drafts = new Map();     // id → rascunho da resposta
const attachments = new Map(); // id → [{path, url, name}] imagens coladas, ainda não enviadas
const MAX_IMG = 10 * 1024 * 1024;
let sel = null, commands = [], acItems = [], acIdx = 0, cardReq = 0, pendingSlot = null, confirmEnd = null, paneOpen = false;
const DELIVERY_WAIT_S = 10;

function fatal(msg) { const f = $("fatal"); f.textContent = msg; f.hidden = false; }
async function api(path, opts = {}) {
  const r = await fetch(path, {...opts, headers: {"X-Podium-Token": token, "Content-Type": "application/json", ...(opts.headers || {})}});
  let body = null;
  try { body = await r.json(); } catch (e) { /* corpo vazio */ }
  if (r.status === 401) fatal("Token inválido ou ausente. Abra o Pódio pelo link que o servidor mostrou (ou pelo atalho).");
  if (!r.ok) throw new Error((body && body.error) || ("HTTP " + r.status));
  return body;
}

// --- Markdown seguro: escapa tudo antes; só então aplica a marcação --------------------------------
function inline(s) {
  return s.replace(/`([^`]+)`/g, (_, c) => "<code>" + c + "</code>")
    .replace(/\*\*(.+?)\*\*/g, "<b>$1</b>")
    .replace(/(^|[\s(])\*([^*\s][^*]*?)\*(?=[\s).,;:!?]|$)/g, "$1<i>$2</i>")
    .replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, '<a href="$2" target="_blank" rel="noopener noreferrer">$1</a>');
}
function md(text) {
  const out = [], parts = esc(text).split(/^```[^\n]*\n?/m);
  parts.forEach((part, i) => {
    if (i % 2) { out.push('<div class="codebox"><button type="button" class="copy" data-copy>Copiar</button><pre><code>' + part.replace(/\n$/, "") + "</code></pre></div>"); return; }
    for (const block of part.split(/\n{2,}/)) {
      const lines = block.split("\n").filter(l => l.trim());
      if (!lines.length) continue;
      // Desenho de terminal (tabela do Claude Code com │ ─ ┌): mantém o alinhamento num bloco copiável.
      if (lines.filter(l => /[│─┌┐└┘├┤┬┴┼║═╔╗╚╝]/.test(l)).length * 2 >= lines.length) {
        out.push('<div class="codebox"><button type="button" class="copy" data-copy>Copiar</button><pre class="drawing"><code>' + lines.join("\n") + "</code></pre></div>");
        continue;
      }
      if (lines.every(l => /^\s*[-*] /.test(l))) out.push("<ul>" + lines.map(l => "<li>" + inline(l.replace(/^\s*[-*] /, "")) + "</li>").join("") + "</ul>");
      else if (lines.every(l => /^\s*\d+[.)] /.test(l))) out.push("<ol>" + lines.map(l => "<li>" + inline(l.replace(/^\s*\d+[.)] /, "")) + "</li>").join("") + "</ol>");
      else if (lines.length >= 2 && lines.every(l => l.trim().startsWith("|")) && /^\s*\|[\s:|-]+\|\s*$/.test(lines[1])) {
        const cells = l => l.trim().replace(/^\||\|$/g, "").split("|").map(c => inline(c.trim()));
        out.push('<div class="tbl"><table><thead><tr>' + cells(lines[0]).map(c => "<th>" + c + "</th>").join("") + "</tr></thead><tbody>" +
          lines.slice(2).map(l => "<tr>" + cells(l).map(c => "<td>" + c + "</td>").join("") + "</tr>").join("") + "</tbody></table></div>");
      } else if (/^#{1,4} /.test(lines[0]) && lines.length === 1) out.push("<h4>" + inline(lines[0].replace(/^#+ /, "")) + "</h4>");
      else out.push("<p>" + lines.map(inline).join("<br>") + "</p>");
    }
  });
  return out.join("");
}

// --- tempo --------------------------------------------------------------------------------------
function ago(ts) {
  if (!ts) return "";
  const m = Math.floor((Date.now() / 1000 - ts) / 60);
  return m < 1 ? "agora" : m < 60 ? m + " min" : Math.floor(m / 60) + " h " + (m % 60) + " min";
}

function since(ts) { const a = ago(ts); return !a ? "" : a === "agora" ? " agora mesmo" : " há " + a; }

// --- fila ----------------------------------------------------------------------------------------
function groups() {
  const all = [...sessions.values()];
  return {
    wait: all.filter(s => WAIT.includes(s.state)).sort((a, b) => (a.state_since || 0) - (b.state_since || 0)),
    work: all.filter(s => s.state === "working" || s.state === "starting").sort((a, b) => (b.state_since || 0) - (a.state_since || 0)),
    ended: all.filter(s => s.state === "ended").sort((a, b) => (b.state_since || 0) - (a.state_since || 0)),
  };
}
const plain = s => String(s || "").replace(/```[^`]*```/g, " ").replace(/^\s*(?:[-*]|\d+[.)]|#{1,6})\s+/gm, "")
  .replace(/\*\*|__|`/g, "").replace(/\[([^\]]+)\]\([^)]*\)/g, "$1").replace(/\s+/g, " ").trim();
function strip(s) {
  const w = WAIT.includes(s.state);
  return `<button type="button" class="strip ${w ? "wait" : ""} ${s.session_id === sel ? "sel" : ""}" data-id="${esc(s.session_id)}">
    <span class="k ${w ? "" : "work"}">${KIND[s.state] || esc(s.state)}</span>
    <span class="t">${esc(s.title || "(sem título)")}${s.readonly ? '<span class="ro">só leitura</span>' : ""}</span>
    <span class="w">${s.state === "ended" ? "" : ago(s.state_since)}</span>
    <span class="s">${esc(plain(s.where) || s.branch || "")}</span></button>`;
}
function renderRack() {
  const g = groups();
  $("rack").innerHTML = (sessions.size ? "" : '<p class="note">Nenhuma sessão ainda.</p>') +
    `<h2>Esperando você · ${g.wait.length}</h2>${g.wait.map(strip).join("") || '<p class="note">Ninguém esperando.</p>'}
     <h2>Trabalhando · ${g.work.length}</h2>${g.work.map(strip).join("")}
     ${g.ended.length ? `<h2>Encerradas</h2>${g.ended.map(strip).join("")}` : ""}
     <p class="note">Alt+↓ próxima da fila · Ctrl+Enter envia · / lista os comandos</p>`;
  $("nq").textContent = g.wait.length;
  $("nw").textContent = g.work.length;
  document.title = (g.wait.length ? `(${g.wait.length}) ` : "") + "Pódio" + ($("repo").textContent ? " " + $("repo").textContent : "");
}

// --- cartão --------------------------------------------------------------------------------------
function describeInput(inp) {
  if (!inp || typeof inp !== "object") return "";
  if (inp._truncated) return inp._head || "";
  return inp.command || inp.file_path || inp.url || inp.pattern || JSON.stringify(inp, null, 2);
}
function askBox(c) {
  const p = c.pending;
  if (!p) return "";
  if (p.answered) return `<div class="box ask"><h3>${p.kind === "question" ? "Pergunta" : "Permissão"}</h3><div>Respondido. Aguardando a sessão seguir…</div></div>`;
  if (p.kind === "question" && c.readonly) return `<div class="box ask"><h3>Pergunta</h3><div>Esta sessão foi aberta fora do Pódio: responda no terminal dela.</div></div>`;
  if (p.kind !== "question" && c.readonly && !p.request_id) return "";
  if (p.kind === "question") {
    const multi = (p.tool_input && p.tool_input.questions || []).length !== 1 || ((p.tool_input.questions[0] || {}).multiSelect);
    if (multi) return `<div class="box ask"><h3>Pergunta</h3><div>Pergunta com várias partes ou múltipla escolha: responda pelo terminal (Ver terminal).</div></div>`;
    const qs = (p.tool_input && p.tool_input.questions) || [];
    return `<div class="box ask"><h3>Pergunta</h3>${qs.map((q, qi) => `<div class="qtext">${esc(q.question)}</div>
      <div class="opts">${(q.options || []).map((o, i) => `<button type="button" class="opt" data-q="${qi}" data-opt="${i}"><b>${i + 1}. ${esc(o.label)}</b><span>${esc(o.description || "")}</span></button>`).join("")}
      <button type="button" class="opt" data-q="${qi}" data-opt="other"><b>Outra resposta…</b><span>Escreva na caixa abaixo e envie</span></button></div>`).join("")}</div>`;
  }
  const desc = (p.tool_input && p.tool_input.description) || p.message || "";
  return `<div class="box ask"><h3>Pede permissão${p.tool_name ? " · " + esc(p.tool_name) : ""}</h3><div>${esc(desc)}</div>
    ${describeInput(p.tool_input) ? `<div class="codebox"><button type="button" class="copy" data-copy>Copiar</button><pre class="mono">${esc(describeInput(p.tool_input))}</pre></div>` : ""}
    <div class="row"><button type="button" class="btn red" data-act="allow">Aprovar</button><button type="button" class="btn" data-act="deny">Negar</button>
    ${c.readonly ? "" : '<button type="button" class="btn" data-act="denyi">Negar e instruir…</button>'}</div></div>`;
}
function chips(c) {
  const wl = c.worklog || {}, g = c.git || {}, out = [];
  if (wl.clickup) out.push(`<a class="chip" href="${esc(safeUrl(wl.clickup.url))}" target="_blank" rel="noopener noreferrer"><i>ClickUp</i> ${esc(wl.clickup.id)}</a>`);
  if (g.branch) out.push(`<span class="chip" title="${esc(g.worktree)}"><i>branch</i> ${esc(g.branch)}${g.changed_files ? ` · ${g.changed_files} alterados` : ""}</span>`);
  if (wl.slug) out.push(`<span class="chip"><i>worklog</i> ${esc(wl.slug)}</span>`);
  if ((c.recent_prs || []).length) out.push(`<span class="chip"><i>PRs citados</i> ${c.recent_prs.map(p => `<a href="${esc(safeUrl(p.url))}" target="_blank" rel="noopener noreferrer">#${esc(p.number)}</a>`).join(" ")}</span>`);
  if (c.permission_mode) out.push(`<span class="chip"><i>modo</i> ${esc(c.permission_mode)}</span>`);
  if ((c.background_tasks || []).length) out.push(`<span class="chip"><i>em segundo plano</i> ${c.background_tasks.length}</span>`);
  return out.join("");
}
function turnBox(c) {
  const t = c.turn || {}, cur = (c.worklog || {}).current;
  const tools = Object.entries(t.tools || {}).map(([k, v]) => `${k} ×${v}`).join(", ");
  const items = [...(t.files || []).map(f => `<li class="mono" title="${esc(f)}">✎ ${esc(f.split("/").slice(-2).join("/"))}</li>`),
                 ...(t.commands || []).map(x => `<li class="mono">$ ${esc(x)}</li>`)];
  return `<div class="box turn"><h3>Neste turno</h3>
    ${cur && cur.text ? `<div class="task"><b>Tarefa atual:</b> ${esc(cur.text)}${cur.total ? ` (${cur.done} de ${cur.total})` : ""}</div>` : ""}
    ${tools ? `<div class="note">${esc(tools)}</div>` : ""}<ul>${items.join("") || "<li>Nada registrado ainda</li>"}</ul></div>`;
}
function bar(c) {
  if (c.state === "ended") return `<div class="row"><button type="button" class="btn pri" data-act="reopen" ${c.slot ? "" : "disabled"}>Reabrir sessão</button><span id="toast" class="toast"></span><span class="hint">claude --resume num tmux novo</span></div>`;
  if (c.readonly) return `<p class="note">Sessão aberta fora do Pódio: dá para acompanhar, mas não responder por aqui. Para isso, encerre-a e reabra pelo Pódio.</p>`;
  const busy = c.state === "working" || c.state === "starting";
  const late = c.pending_reply_ts && Date.now() / 1000 - c.pending_reply_ts > DELIVERY_WAIT_S;
  return `${c.pending_reply_ts ? `<p class="${late ? "warn" : "note"}">${late ? "A sessão ainda não confirmou a sua última mensagem. Veja o terminal: ela pode estar num menu." : "Mensagem enviada; esperando a sessão confirmar…"}</p>` : ""}
    ${thumbs(c.session_id)}
    <div class="compose"><div class="ac" id="ac" hidden></div>
    <textarea id="reply" placeholder="${busy ? "Ela está trabalhando: a mensagem entra na fila dela" : "Responder ou comandar (digite / para ver os comandos)"}">${esc(drafts.get(c.session_id) || "")}</textarea></div>
    <div class="row"><button type="button" class="btn pri" data-act="send">Enviar</button><button type="button" class="btn" data-act="esc">Interromper</button>
    <button type="button" class="btn" data-act="tmux">${paneOpen ? "Fechar terminal" : "Ver terminal"}</button>
    <button type="button" class="btn" data-act="end">${confirmEnd === c.session_id ? "Confirmar encerrar" : "Encerrar"}</button>
    <span id="toast" class="toast"></span><span class="hint">Ctrl+Enter envia</span></div>
    <div id="pane" ${paneOpen ? "" : "hidden"}></div>`;
}
let renderedSel = null;
function renderCard() {
  const el = $("card");
  if (!sel) { el.innerHTML = `<div class="empty">${sessions.size ? "Escolha uma sessão na fila." : "Nenhuma sessão ainda. Use <b>Nova sessão</b> ou abra uma sessão do Claude Code neste repositório."}</div>`; return; }
  const c = cards.get(sel), s = sessions.get(sel);
  if (!c) { el.innerHTML = `<div class="empty">Carregando ${esc((s || {}).title || "")}…</div>`; return; }
  const w = WAIT.includes(c.state), where = c.where || {};
  const keepFocus = document.activeElement && document.activeElement.id === "reply";
  const caret = keepFocus ? [document.activeElement.selectionStart, document.activeElement.selectionEnd] : null;
  // Acompanha o fim como num chat: rola sozinho ao abrir e quando chega resposta, a menos que o
  // maestro tenha subido para ler algo.
  const nearBottom = el.scrollHeight - el.scrollTop - el.clientHeight < 120;
  const stick = renderedSel !== sel || nearBottom;
  const recap = where.source === "recap" ? where.text : null;
  const answer = (c.last_answer && c.last_answer.text) || (where.source !== "recap" ? where.text : null);
  el.innerHTML = `<div class="head"><button type="button" class="btn back" id="back">← Sessões</button><h2>${esc(c.title || "(sem título)")}</h2>
    <span class="st ${w ? "" : "work"}">${STATE[c.state] || esc(c.state)}${c.state === "ended" ? (c.ended_reason ? " (" + esc(c.ended_reason) + ")" : "") : since(c.state_since)}</span>
    ${c.slot ? `<span class="chip"><i>tmux</i> ${esc(c.slot)}</span>` : ""}${c.readonly ? '<span class="ro">aberta fora do Pódio: só leitura</span>' : ""}</div>
    <div class="chips">${chips(c)}</div>
    <div class="grid">
      ${c.first_prompt ? `<details class="box orig"><summary>Pedido original</summary><div class="md">${md(c.first_prompt.text)}</div></details>` : ""}
      ${recap ? `<div class="box where"><h3>Onde estamos</h3><div class="md">${md(recap)}</div><div class="src">recap do Claude Code${c.recap ? ", " + ago(c.recap.ts) + " atrás" : ""}</div></div>` : ""}
      <div class="box"><h3>Seu último pedido</h3><div class="md">${md((c.last_prompt || {}).text || "—")}</div></div>
      ${turnBox(c)}
      <div class="box answer"><h3>${c.state === "working" || c.state === "starting" ? "Última resposta (a sessão segue trabalhando)" : "Resposta"}</h3>
        ${answer ? `<div class="md">${md(answer)}</div>` : '<p class="note">Ainda sem resposta neste turno.</p>'}</div>
      ${askBox(c)}
    </div>
    <div class="bar">${bar(c)}</div>`;
  renderedSel = sel;
  if (keepFocus && $("reply")) { $("reply").focus(); $("reply").setSelectionRange(caret[0], caret[1]); }
  if (stick) el.scrollTop = el.scrollHeight;
  if (paneOpen) loadPane();
}
async function loadPane() {
  const c = cards.get(sel), box = $("pane"); if (!c || !box) return;
  try {
    const p = await api("/api/sessions/" + encodeURIComponent(c.session_id) + "/pane");
    box.innerHTML = `<div class="box pane"><h3>Terminal (só leitura). Para entrar: no WSL, <code>${esc(p.attach)}</code>${p.attach_windows ? `; no PowerShell, <code>${esc(p.attach_windows)}</code>` : ""}. Sair sem fechar a sessão: Ctrl+B e depois D</h3>
      <pre class="mono">${esc((p.text || "").replace(/\s+$/, "")) || "(vazio)"}</pre>
      <div class="row"><button type="button" class="btn" data-act="panerefresh">Atualizar</button>
      <button type="button" class="btn" data-act="kill">${confirmEnd === "kill:" + c.session_id ? "Confirmar: matar o tmux" : "Matar o tmux"}</button></div></div>`;
    const pre = box.querySelector("pre"); if (pre) pre.scrollTop = pre.scrollHeight;
  } catch (e) { box.innerHTML = `<p class="warn">${esc(e.message)}</p>`; }
}
async function loadCard(id) {
  const req = ++cardReq;
  try { const c = await api("/api/sessions/" + encodeURIComponent(id)); if (req === cardReq || id !== sel) cards.set(id, c); }
  catch (e) { /* a sessão pode ter saído; o retrato seguinte corrige */ }
  if (id === sel) renderCard();
}
function select(id) { if (id !== sel) { paneOpen = false; confirmEnd = null; } sel = id; document.body.classList.add("open"); renderRack(); renderCard(); loadCard(id); }

// --- imagens coladas ----------------------------------------------------------------------------
function thumbs(sid) {
  const list = attachments.get(sid) || [];
  return list.length ? `<div class="thumbs">${list.map((a, i) => `<figure><img src="${esc(a.url)}" alt="imagem ${i + 1}">
    <button type="button" class="rm" data-rm="${i}" aria-label="remover imagem ${i + 1}">×</button><figcaption>imagem ${i + 1}</figcaption></figure>`).join("")}</div>` : "";
}
async function addImages(files) {
  const sid = sel; if (!sid) return;
  for (const f of files) {
    if (!/^image\/(png|jpeg|gif|webp)$/.test(f.type)) { toast("Só imagens PNG, JPEG, GIF ou WEBP", true); continue; }
    if (f.size > MAX_IMG) { toast("Imagem maior que 10 MB", true); continue; }
    toast("Enviando imagem…");
    try {
      const r = await fetch("/api/uploads", {method: "POST", headers: {"X-Podium-Token": token, "Content-Type": f.type}, body: f});
      const body = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(body.error || "HTTP " + r.status);
      const list = attachments.get(sid) || [];
      list.push({path: body.path, name: body.name, url: URL.createObjectURL(f)});
      attachments.set(sid, list);
      if (sid === sel) { renderCard(); toast("Imagem anexada"); }
    } catch (e) { toast(e.message, true); }
  }
}
function withImages(sid, text) {
  const list = attachments.get(sid) || [];
  if (!list.length) return text;
  const refs = list.map((a, i) => `Imagem ${i + 1} anexada (abra com a ferramenta Read): ${a.path}`).join("\n");
  return (text || "Veja a imagem anexada.") + "\n\n" + refs;
}
function clearImages(sid) { for (const a of attachments.get(sid) || []) URL.revokeObjectURL(a.url); attachments.delete(sid); }
async function copyFrom(btn) {
  const pre = btn.parentElement.querySelector("pre"); if (!pre) return;
  const text = pre.textContent;
  try { await navigator.clipboard.writeText(text); }
  catch (e) { const r = document.createRange(); r.selectNodeContents(pre); const s = getSelection(); s.removeAllRanges(); s.addRange(r); document.execCommand("copy"); s.removeAllRanges(); }
  btn.textContent = "Copiado ✓"; setTimeout(() => { btn.textContent = "Copiar"; }, 1800);
}

// --- ações (o servidor executa a partir da fase 6) ---------------------------------------------
function toast(msg, err) { const t = $("toast"); if (t) { t.textContent = msg; t.className = "toast" + (err ? " err" : ""); } }
async function act(path, body, okMsg) {
  try { await api(path, {method: "POST", body: JSON.stringify(body || {})}); toast(okMsg); return true; }
  catch (e) { toast(e.message, true); return false; }
}
async function onAction(kind, el) {
  const c = cards.get(sel); if (!c) return;
  const base = "/api/sessions/" + encodeURIComponent(c.session_id), box = $("reply");
  if (kind === "send") {
    const typed = box.value.trim();
    if (!typed && !(attachments.get(c.session_id) || []).length) { box.focus(); return; }
    const text = withImages(c.session_id, typed);
    const busy = c.state === "working" || c.state === "starting";
    try {
      const r = await api(base + "/reply", {method: "POST", body: JSON.stringify({text})});
      drafts.delete(c.session_id); box.value = ""; clearImages(c.session_id); renderCard();
      toast(r.menu ? "Esse comando abre um painel no terminal: use Ver terminal, e Interromper (Esc) para fechar"
            : r.local ? "Comando do Claude Code executado no terminal" : busy ? "Entrou na fila da sessão" : "Enviado");
      setTimeout(() => { if (sel === c.session_id) loadCard(sel); }, (DELIVERY_WAIT_S + 1) * 1000);
    } catch (e) { toast(e.message, true); }
  }
  if (kind === "end") {
    if (confirmEnd !== c.session_id) { confirmEnd = c.session_id; renderCard(); setTimeout(() => { if (confirmEnd === c.session_id) { confirmEnd = null; renderCard(); } }, 5000); return; }
    confirmEnd = null; act(base + "/end", {}, "Encerrando (/exit)…");
  }
  if (kind === "kill") {
    if (confirmEnd !== "kill:" + c.session_id) { confirmEnd = "kill:" + c.session_id; loadPane(); return; }
    confirmEnd = null; act(base + "/end", {kill: true}, "tmux encerrado");
  }
  if (kind === "panerefresh") loadPane();
  if (kind === "esc") act(base + "/interrupt", {}, "Esc enviado");
  if (kind === "allow") act(base + "/permission", {decision: "allow"}, "Aprovado");
  if (kind === "deny") act(base + "/permission", {decision: "deny"}, "Negado");
  if (kind === "denyi") {
    const text = (box && box.value.trim()) || "";
    if (!text) { box.placeholder = "Escreva a instrução e clique de novo em Negar e instruir"; box.focus(); return; }
    if (await act(base + "/permission", {decision: "deny", message: text}, "Negado; a instrução vai em seguida")) { box.value = ""; drafts.delete(c.session_id); }
  }
  if (kind === "reopen") act(base + "/reopen", {}, "Reabrindo…");
  if (kind === "tmux") { paneOpen = !paneOpen; renderCard(); }
  if (kind === "opt") {
    if (el.dataset.opt === "other") {
      const text = (box && box.value.trim()) || "";
      if (!text) { if (box) { box.placeholder = "Escreva a sua resposta e clique de novo em Outra resposta"; box.focus(); } return; }
      if (await act(base + "/answer", {option: "other", text}, "Resposta enviada")) { box.value = ""; drafts.delete(c.session_id); }
      return;
    }
    act(base + "/answer", {question: +el.dataset.q, option: +el.dataset.opt}, "Resposta enviada");
  }
}

// --- autocomplete de comandos ao digitar / ------------------------------------------------------
function acQuery(box) {
  const v = box.value, pos = box.selectionStart;
  const m = v.slice(0, pos).match(/^\/([^\s]*)$/);
  return m ? m[1].toLowerCase() : null;
}
function acScore(c, q) {
  const n = c.name.toLowerCase();
  if (!q) return c.source === "projeto" ? 0 : c.source === "usuário" ? 1 : 2;
  if (n.startsWith(q)) return 0;
  if (n.split(":").some(seg => seg.startsWith(q))) return 1;
  if (n.includes(q)) return 2;
  if ((c.description || "").toLowerCase().includes(q)) return 3;
  return -1;
}
function acUpdate() {
  const box = $("reply"), ac = $("ac"); if (!box || !ac) return;
  const q = acQuery(box);
  if (q === null || !commands.length) { ac.hidden = true; acItems = []; return; }
  acItems = commands.map(c => [acScore(c, q), c]).filter(x => x[0] >= 0).sort((a, b) => a[0] - b[0] || a[1].name.localeCompare(b[1].name)).slice(0, 8).map(x => x[1]);
  if (!acItems.length) { ac.hidden = true; return; }
  acIdx = Math.min(acIdx, acItems.length - 1);
  ac.innerHTML = acItems.map((c, i) => `<div class="${i === acIdx ? "on" : ""}" data-ac="${i}"><b>/${esc(c.name)}</b><em>${esc(c.hint)}</em>
    <small>${c.menu ? "abre menu no terminal" : esc(c.source)}</small><span>${esc(c.description)}</span></div>`).join("");
  ac.hidden = false;
  const on = ac.querySelector(".on"); if (on) on.scrollIntoView({block: "nearest"});
}
function acAccept(i) {
  const box = $("reply"), c = acItems[i]; if (!box || !c) return;
  const rest = box.value.slice(box.selectionStart).replace(/^\S*/, "");
  box.value = "/" + c.name + " " + rest.replace(/^\s+/, "");
  const p = c.name.length + 2; box.setSelectionRange(p, p); box.focus();
  drafts.set(sel, box.value); $("ac").hidden = true; acItems = [];
}

// --- eventos -------------------------------------------------------------------------------------
document.addEventListener("click", e => {
  const st = e.target.closest(".strip"); if (st) { select(st.dataset.id); return; }
  if (e.target.closest("#back")) { document.body.classList.remove("open"); return; }
  const a = e.target.closest("[data-ac]"); if (a) { acAccept(+a.dataset.ac); return; }
  const cp = e.target.closest("[data-copy]"); if (cp) { copyFrom(cp); return; }
  const rm = e.target.closest("[data-rm]"); if (rm) { const l = attachments.get(sel) || []; const [x] = l.splice(+rm.dataset.rm, 1); if (x) URL.revokeObjectURL(x.url); renderCard(); return; }
  const o = e.target.closest("[data-opt]"); if (o) { onAction("opt", o); return; }
  const b = e.target.closest("[data-act]"); if (b) onAction(b.dataset.act, b);
});
document.addEventListener("paste", e => {
  if (e.target.id !== "reply") return;
  const files = [...(e.clipboardData?.items || [])].filter(i => i.kind === "file" && i.type.startsWith("image/")).map(i => i.getAsFile()).filter(Boolean);
  if (files.length) { e.preventDefault(); addImages(files); }
});
document.addEventListener("dragover", e => { if (e.target.id === "reply") e.preventDefault(); });
document.addEventListener("drop", e => {
  if (e.target.id !== "reply") return;
  const files = [...(e.dataTransfer?.files || [])].filter(f => f.type.startsWith("image/"));
  if (files.length) { e.preventDefault(); addImages(files); }
});
document.addEventListener("input", e => { if (e.target.id === "reply") { drafts.set(sel, e.target.value); acIdx = 0; acUpdate(); } });
document.addEventListener("keyup", e => { if (e.target.id === "reply" && ["ArrowLeft", "ArrowRight", "Home", "End"].includes(e.key)) acUpdate(); });
document.addEventListener("keydown", e => {
  const box = $("reply"), acOpen = $("ac") && !$("ac").hidden && acItems.length;
  if (e.target === box && acOpen) {
    if (e.key === "ArrowDown" || e.key === "ArrowUp") { e.preventDefault(); acIdx = (acIdx + (e.key === "ArrowDown" ? 1 : -1) + acItems.length) % acItems.length; acUpdate(); return; }
    if ((e.key === "Tab" || e.key === "Enter") && !e.ctrlKey && !e.metaKey) { e.preventDefault(); acAccept(acIdx); return; }
    if (e.key === "Escape") { e.preventDefault(); $("ac").hidden = true; acItems = []; return; }
  }
  if (e.target === box && e.key === "Enter" && (e.ctrlKey || e.metaKey)) { e.preventDefault(); onAction("send"); return; }
  if (e.altKey && e.key === "ArrowDown") { e.preventDefault(); const q = groups().wait; if (q.length) { const i = q.findIndex(s => s.session_id === sel); select(q[(i + 1) % q.length].session_id); } }
});
$("newbtn").addEventListener("click", () => {
  sel = null; document.body.classList.add("open"); renderRack();
  $("card").innerHTML = `<div class="head"><button type="button" class="btn back" id="back">← Sessões</button><h2>Nova sessão</h2></div>
    <form class="box newf" id="nf"><label for="nn">Nome curto (vira o nome do tmux)</label><input id="nn" required pattern="[A-Za-z0-9-]{2,40}" placeholder="ex.: dashboard-tenants">
    <label for="np">Primeiro pedido (opcional)</label><textarea id="np" rows="4" placeholder="ex.: /engineer:start wdqp10abcd"></textarea>
    <label class="ck"><input type="checkbox" id="nwt"> Criar numa worktree irmã (../&lt;repo&gt;-&lt;nome&gt;)</label>
    <div class="row"><button class="btn pri" type="submit">Criar</button><span id="toast" class="toast"></span></div></form>`;
  $("nf").addEventListener("submit", ev => { ev.preventDefault();
    const name = $("nn").value.trim().toLowerCase();
    act("/api/sessions", {name, prompt: $("np").value, worktree: $("nwt").checked}, "Criando… a sessão aparece na fila em alguns segundos")
      .then(ok => { if (ok) pendingSlot = name; }); });
});

// --- tempo real ----------------------------------------------------------------------------------
function applySnapshot(snap) {
  sessions.clear(); for (const s of snap.sessions) sessions.set(s.session_id, s);
  $("repo").textContent = "· " + snap.repo;
  if (sel && !sessions.has(sel)) sel = null;
  if (wanted && sessions.has(wanted)) { sel = wanted; wanted = null; }
  if (!sel && window.innerWidth > 760) { const q = groups().wait; if (q.length) sel = q[0].session_id; }
  renderRack(); renderCard(); if (sel) loadCard(sel);
}
function connect() {
  if (!token) { fatal("Abra o Pódio pelo link com o token que o servidor mostrou (ou pelo atalho)."); return; }
  const es = new EventSource("/api/events?t=" + encodeURIComponent(token));
  es.addEventListener("snapshot", ev => { $("live").textContent = "ao vivo"; $("live").className = "live"; applySnapshot(JSON.parse(ev.data)); });
  es.addEventListener("session", ev => {
    const s = JSON.parse(ev.data).session; sessions.set(s.session_id, s);
    if (pendingSlot && s.slot === pendingSlot && s.state !== "ended") { pendingSlot = null; select(s.session_id); return; }
    renderRack();
    if (s.session_id === sel) loadCard(sel);
  });
  es.onerror = () => { $("live").textContent = "reconectando…"; $("live").className = "live off"; };
}
api("/api/commands").then(r => { commands = r.commands || []; }).catch(() => {});
setInterval(() => { renderRack(); if (sel && cards.get(sel) && document.activeElement?.id !== "reply") renderCard(); }, 30000);
connect();
}
