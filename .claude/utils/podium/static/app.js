// Pódio — página. Tudo o que vem da API é dado não confiável (R15.2): vai para o DOM escapado.
"use strict";
// Erro de JS aparece na faixa de aviso: a página nunca fica parada em silêncio.
window.addEventListener("error", e => { const f = document.getElementById("fatal"); if (f) { f.textContent = "Erro na página: " + e.message + " (linha " + e.lineno + ")"; f.hidden = false; } });
window.addEventListener("unhandledrejection", e => { const f = document.getElementById("fatal"); if (f) { f.textContent = "Erro na página: " + (e.reason && e.reason.message || e.reason); f.hidden = false; } });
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
let token = "", wanted = null, snapshotOnly = /(?:^#|&)retrato=1/.test(location.hash), autoHist = /(?:^#|&)hist=1/.test(location.hash);
const autotesteHash = location.hash;  // lido antes de o fragmento (com o token) sair da barra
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
const optimistic = new Map(); // id → {text, ts}: o pedido aparece na hora, antes de a sessão confirmar
const OPTIMISTIC_MS = 20000;
let forceStick = false;
const norm = s => String(s || "").replace(/\s+/g, " ").trim();
let sel = null, commands = [], acItems = [], acIdx = 0, cardReq = 0, pendingSlot = null, confirmEnd = null, paneOpen = false;
const DELIVERY_WAIT_S = 10, STALE_S = 600;
let quickItems = [], quickEdit = false, notifyOn = false, blinkTimer = null;
const histCache = new Map(), histOpen = new Set(), histTurnOpen = new Set();
try { notifyOn = localStorage.getItem("podium-notify") === "1" && "Notification" in window && Notification.permission === "granted"; } catch (e) { /* sem localStorage */ }

function fatal(msg) { const f = $("fatal"); f.textContent = msg; f.hidden = false; }
async function api(path, opts = {}) {
  // Teto de 10 s: nada fica "carregando" para sempre (medido: um fetch pendurado no Chrome do Windows).
  const ctl = new AbortController(), timer = setTimeout(() => ctl.abort(), 10000);
  let r;
  try { r = await fetch(path, {...opts, signal: ctl.signal, headers: {"X-Podium-Token": token, "Content-Type": "application/json", ...(opts.headers || {})}}); }
  catch (e) { throw new Error(e.name === "AbortError" ? "O servidor do Pódio não respondeu em 10 s." : "Sem conexão com o servidor do Pódio."); }
  finally { clearTimeout(timer); }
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
    .replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, '<a href="$2" target="_blank" rel="noopener noreferrer">$1</a>')
    // URL solta no texto também vira link em nova aba (pedido do maestro: o link do mockup não abria).
    // Fora de <code> e de links já montados; pontuação do fim da frase fica fora do link.
    .replace(/(<a\b[^>]*>.*?<\/a>|<code>.*?<\/code>)|https?:\/\/(?:(?!&quot;|&#39;|&lt;|&gt;)[^\s<>])+/g, (m, keep) => {
      if (keep) return keep;
      const tail = (m.match(/[.,;:!?)\]]+$/) || [""])[0], url = tail ? m.slice(0, -tail.length) : m;
      return `<a href="${url}" target="_blank" rel="noopener noreferrer">${url}</a>${tail}`;
    });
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
      else {
        // Título no meio de um bloco (comum nos relatórios das sessões): vira título, o resto segue parágrafo.
        let para = [];
        const flush = () => { if (para.length) { out.push("<p>" + para.map(inline).join("<br>") + "</p>"); para = []; } };
        for (const l of lines) {
          if (/^#{1,6} /.test(l)) { flush(); out.push("<h4>" + inline(l.replace(/^#+ /, "")) + "</h4>"); }
          else para.push(l);
        }
        flush();
      }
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

// Data e hora de um pedido ou resposta (pedido do maestro): "hoje 14:32", "ontem 20:41", "26/11 09:10".
function stamp(ts) {
  if (!ts) return "";
  const d = new Date(ts * 1000), now = new Date(), hm = d.toTimeString().slice(0, 5);
  const day = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
  const diff = Math.round((day(now) - day(d)) / 86400000);
  const label = diff === 0 ? "hoje " + hm : diff === 1 ? "ontem " + hm : `${String(d.getDate()).padStart(2, "0")}/${String(d.getMonth() + 1).padStart(2, "0")} ${hm}`;
  return ` <span class="stamp" title="${d.toLocaleString("pt-BR")}">${label}</span>`;
}
function since(ts) { const a = ago(ts); return !a ? "" : a === "agora" ? " agora mesmo" : " há " + a; }

// --- fila ----------------------------------------------------------------------------------------
// Parada no prompt, mas com tarefa em segundo plano (pipeline, monitor): ela mesma retoma quando a tarefa
// termina. Não espera você: grupo próprio, sem vermelho e sem aviso (pedido do maestro, 2026-11-27).
// Dá para mandar mensagem normalmente; ao terminar a tarefa, a sessão volta a trabalhar e depois à fila.
const watching = s => s.state === "waiting_reply" && !s.parked && (s.background || []).length > 0;
// A Mestra (RFC-0006 §15) fica num grupo só dela, no topo: ela não "espera você" nem conta na fila.
const isMestra = s => s.slot === "mestra";
const isHelper = s => (s.slot || "").startsWith("mestra-aj-");  // ajudante da Mestra: não é sessão da fila
const waitsYou = s => WAIT.includes(s.state) && !s.parked && !watching(s) && !isMestra(s) && !isHelper(s);
let mestraView = {paused: false, escalations: [], history: [], sessions: {}};
let esteiraView = null;  // lote de merge (F11): proposto, rodando, parado, concluído
let delegView = null, delegForm = false;
let advisoryView = {};
let cadernoView = [], cadEdit = null;
let painel = null, painelAt = 0;  // "como ela vem indo" (D23), recarregado a cada 2 min na tela inicial  // caderno da Mestra: lições propostas e aprovadas  // checks que o maestro declarou só aviso (não param a esteira)  // merges delegados à Mestra (o maestro "libera o merge" por hoje)
const mestraLive = () => [...sessions.values()].find(s => isMestra(s) && s.state !== "ended");
function mestraBlock() {
  if (query) return "";  // com busca ativa, a fila mostra só o que casa
  const m = mestraLive(), closed = !!ui.closed.mestra, paused = mestraView.paused;
  const head = `<h2 class="grp" data-grp="mestra" role="button" tabindex="0" aria-expanded="${!closed}"><span class="caret">${closed ? "▸" : "▾"}</span>Mestra${paused ? " · pausada" : ""}</h2>`;
  if (closed) return head;
  if (!m) return head + `<div class="mestra-off"><button type="button" class="btn pri" data-mestra="start">Iniciar a Mestra</button>
    <p class="note">Uma sessão que cuida das outras: resolve a rotina e te traz o resto com recomendação.</p></div>`;
  const hv = mestraView.helpers || {running: [], queued: []};
  const hl = hv.running.length || hv.queued.length ? `<p class="note">Ajudantes: ${hv.running.length} trabalhando${hv.queued.length ? `, ${hv.queued.length} na fila` : ""}${hv.running.length ? " (" + hv.running.map(r => esc(r.slot)).join(", ") + ")" : ""}</p>` : "";
  return head + strip(m) + hl + `<div class="mestra-ctl"><button type="button" class="btn" data-mestra="${paused ? "resume" : "pause"}">${paused ? "Retomar a Mestra" : "Pausar a Mestra"}</button></div>`;
}
function groups() {
  const all = [...sessions.values()].filter(s => !isMestra(s) && !isHelper(s));
  return {
    watch: all.filter(watching).sort((a, b) => (b.state_since || 0) - (a.state_since || 0)),
    wait: all.filter(waitsYou).sort((a, b) => (a.state_since || 0) - (b.state_since || 0)),
    parked: all.filter(s => s.parked && s.state !== "ended").sort((a, b) => (a.state_since || 0) - (b.state_since || 0)),
    work: all.filter(s => (s.state === "working" || s.state === "starting") && !s.parked).sort((a, b) => (b.state_since || 0) - (a.state_since || 0)),
    ended: all.filter(s => s.state === "ended").sort((a, b) => (b.state_since || 0) - (a.state_since || 0)),
  };
}
const plain = s => String(s || "").replace(/```[^`]*```/g, " ").replace(/^\s*(?:[-*]|\d+[.)]|#{1,6})\s+/gm, "")
  .replace(/\*\*|__|`/g, "").replace(/\[([^\]]+)\]\([^)]*\)/g, "$1").replace(/\s+/g, " ").trim();
function activity(s) {
  if (s.state !== "working" && s.state !== "starting") return "";
  const t = s.current_tool, idle = s.last_event_ts && Date.now() / 1000 - s.last_event_ts > STALE_S;
  const when = ago(t && t.since);
  const now = t && t.name ? `${t.name} ${!when || when === "agora" ? "agora" : "há " + when}${t.summary ? ": " + t.summary : ""}` : "";
  return (idle ? "Pode estar parada? Sem sinal há " + ago(s.last_event_ts) + (now ? " · " : "") : "") + now;
}
// O que a sessão escreveu ANTES da mensagem final, no mesmo turno (relatórios, achados, progresso).
function earlierTexts(c, sending) {
  if (sending) return [];
  const all = c.turn_texts || [];
  return all.length > 1 ? all.slice(0, -1) : [];
}
function bgLine(list) {
  if (!list || !list.length) return "";
  const b = list[0];
  return `⟳ ${list.length} em segundo plano: ${b.name || ""}${b.summary ? " " + b.summary : ""}${list.length > 1 ? " e mais " + (list.length - 1) : ""}`;
}
function kindLabel(s) {
  return s.state === "waiting_reply" && s.wait_kind ? s.wait_kind.label : (KIND[s.state] || s.state);
}
function strip(s) {
  const w = needsYou(s), act = activity(s), bg = bgLine(s.background);
  return `<button type="button" class="strip ${w ? "wait" : ""} ${s.session_id === sel ? "sel" : ""}" data-id="${esc(s.session_id)}">
    <span class="k ${w ? "" : "work"} kind-${esc((s.wait_kind || {}).key || "")}">${esc(kindLabel(s))}</span>
    <span class="w">${memBadge(s.session_id)}${s.state === "ended" ? "" : ago(s.state_since)}</span>
    <span class="t">${esc(s.title || "(sem título)")}${s.readonly ? '<span class="ro">só leitura</span>' : ""}${withMestra(s) ? '<span class="ro mestra-tag">com a Mestra</span>' : escalated(s.session_id) ? '<span class="ro mestra-tag">Mestra recomenda</span>' : ""}</span>
    <span class="s ${act.startsWith("Pode") ? "stale" : ""}">${esc(act || plain(s.where) || s.branch || "")}</span>
    ${bg ? `<span class="bg">${esc(bg)}</span>` : ""}</button>`;
}
// Grupos recolhíveis e a coluna inteira recolhível: preferência deste navegador (localStorage).
const ui = (() => { try { return JSON.parse(localStorage.getItem("podium-ui") || "{}"); } catch (e) { return {}; } })();
ui.closed = ui.closed || {};
const saveUi = () => { try { localStorage.setItem("podium-ui", JSON.stringify(ui)); } catch (e) { /* sem localStorage */ } };
function group(key, title, list, empty) {
  if (!list.length && !empty) return "";
  const closed = !!ui.closed[key];
  return `<h2 class="grp" data-grp="${key}" role="button" tabindex="0" aria-expanded="${!closed}"><span class="caret">${closed ? "▸" : "▾"}</span>${title} · ${list.length}</h2>
    ${closed ? "" : (list.map(strip).join("") || `<p class="note">${empty}</p>`)}`;
}
// Busca: título, branch, task do ClickUp e etiqueta (o campo fica no cabeçalho fixo, fora do redesenho).
let query = "";
const matches = s => !query || [s.title, s.branch, s.clickup, kindLabel(s), s.slot].join(" ").toLowerCase().includes(query);
function waitGroup(list) {
  if (!ui.groupKind) return group("wait", "Esperando você", list, query ? "Nada na busca." : "Ninguém esperando.");
  // Agrupado pela etiqueta: quem precisa de ação primeiro; dentro, a espera mais antiga primeiro.
  const closed = !!ui.closed.wait, buckets = new Map();
  for (const s of list) { const k = kindLabel(s); if (!buckets.has(k)) buckets.set(k, []); buckets.get(k).push(s); }
  const passive = s => s.state === "waiting_reply" && s.wait_kind && PASSIVE.has(s.wait_kind.key);
  const order = [...buckets.entries()].sort((a, b) => passive(a[1][0]) - passive(b[1][0]) || (a[1][0].state_since || 0) - (b[1][0].state_since || 0));
  return `<h2 class="grp" data-grp="wait" role="button" tabindex="0" aria-expanded="${!closed}"><span class="caret">${closed ? "▸" : "▾"}</span>Esperando você · ${list.length}</h2>
    ${closed ? "" : order.map(([k, l]) => `<h3 class="sub">${esc(k)} · ${l.length}</h3>${l.map(strip).join("")}`).join("") || `<p class="note">${query ? "Nada na busca." : "Ninguém esperando."}</p>`}`;
}
function renderRack() {
  const g = groups(), f = l => l.filter(matches);
  document.body.classList.toggle("rack-min", !!ui.rackMin);
  document.body.classList.toggle("compact", !!ui.compact);
  document.querySelectorAll("[data-view]").forEach(b => b.classList.toggle("on", !!ui[b.dataset.view === "group" ? "groupKind" : "compact"]));
  $("rackmin").textContent = ui.rackMin ? "»" : "«";
  $("rackmin").title = ui.rackMin ? "Mostrar as sessões" : "Recolher a coluna";
  if (ui.rackMin) {
    $("racklist").innerHTML = `<div class="minicount hot" title="Esperando você">${g.wait.length}</div><div class="minicount" title="Trabalhando">${g.work.length + g.watch.length}</div>`;
  } else {
    $("racklist").innerHTML = (sessions.size ? "" : '<p class="note">Nenhuma sessão ainda.</p>') +
      mestraBlock() +
      waitGroup(f(g.wait)) +
      group("work", "Trabalhando", f(g.work), query ? "" : "Nenhuma trabalhando.") +
      group("watch", "Acompanhando em segundo plano", f(g.watch)) +
      group("parked", "Estacionadas", f(g.parked)) +
      group("ended", "Encerradas", f(g.ended)) +
      `<p class="note">Enter envia · Shift+Enter quebra a linha · Ctrl+Shift+Enter envia e vai para a próxima · Alt+↓ próxima · J/K descem e sobem na fila · / lista os comandos</p>`;
  }
  updateFavicon(actionable().length);
  $("nq").textContent = g.wait.filter(needsYou).length + (esteiraNeedsYou() ? 1 : 0);
  $("nw").textContent = g.work.length;
  if (!blinkTimer) document.title = titleBase();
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
    if (multi) return multiAsk(p.tool_input.questions || [], c.session_id);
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
// --- tela inicial (RFC-0006 D12, F10.4): a Mestra é a casa ----------------------------------------
const today0 = () => { const d = new Date(); d.setHours(0, 0, 0, 0); return d.getTime() / 1000; };
const DONE_ACTS = new Set(["reply", "answer", "park", "restart", "reopen", "create"]);
function escBlock(e, inCard) {
  const s = sessions.get(e.sid) || {};
  const opts = (e.options || []).map((o, i) => `<button type="button" class="opt ${i === e.recommend ? "rec" : ""}" data-esc="${esc(e.sid)}" data-esc-i="${i}">
      <b>${i + 1}. ${esc(o)}${i === e.recommend ? ' <span class="star">★ a Mestra recomenda</span>' : ""}</b></button>`).join("");
  return `<div class="box ask esc"><h3>${inCard ? "A Mestra trouxe para você" : `<a href="#" data-open="${esc(e.sid)}">${esc(s.title || e.sid.slice(0, 8))}</a> · ${esc(kindLabel(s))} · ${ago(e.ts)}`}</h3>
    <div class="qtext">${md(e.summary || "")}</div>
    ${e.why ? `<p class="note"><b>Por quê:</b> ${esc(e.why)}</p>` : ""}
    <div class="opts">${opts}<button type="button" class="opt" data-esc="${esc(e.sid)}" data-esc-i="other"><b>Outra resposta…</b><span>${inCard ? "Escreva na caixa abaixo e envie" : "Abre a sessão para você escrever"}</span></button></div></div>`;
}
const EST_PT = {pending: "na fila", merged: "mergeado", waiting_report: "sessão acompanhando a pipeline",
                done: "em produção e finalizado", failed: "falhou"};
function esteiraBox() {
  const b = esteiraView;
  if (!b || ((b.status === "done" || b.status === "cancelled") && (b.approved_at || b.proposed_at) < today0())) return "";
  const head = {proposed: "Lote de merge para aprovar", running: "Esteira rodando", halted: "A esteira parou",
                done: "Lote concluído", cancelled: "Lote cancelado"}[b.status] || b.status;
  const rows = b.items.map(it => `<li><b><a href="${esc(safeUrl(it.url || ""))}" target="_blank" rel="noopener noreferrer">#${esc(it.pr)}</a></b>
      ${esc(it.base)} · <code>${esc(it.sha.slice(0, 7))}</code> · ${esc(it.title)}${it.twin ? ` <span class="note">+ gêmea #${esc(it.twin.pr)} na develop</span>` : ""}
      <span class="est-st st-${esc(it.state)}">${esc(EST_PT[it.state] || it.state)}</span>${it.note && it.state === "failed" ? `<div class="warn">${esc(it.note)}</div>` : ""}
      <span class="note"> · <a href="#" data-open="${esc(it.sid)}">${esc((sessions.get(it.sid) || {}).title || "sessão")}</a></span></li>`).join("");
  const btns = b.status === "proposed"
    ? `<button type="button" class="btn red" data-esteira="approve">Aprovar lote</button><button type="button" class="btn" data-esteira="cancel">Agora não</button>
       <p class="note">Um PR por vez: o Pódio mergeia preso ao commit acima e a gêmea logo depois; a sessão acompanha a pipeline de produção, finaliza e é encerrada; o próximo só entra depois. Qualquer falha para tudo. Commit que mudar depois da aprovação sai do lote.</p>`
    : b.status === "running" ? `<button type="button" class="btn" data-esteira="cancel">Parar a esteira</button>`
    : b.status === "halted" ? `<p class="warn">${esc((b.halt || {}).reason || "")}</p><button type="button" class="btn" data-esteira="cancel">Liberar a esteira (encerra este lote)</button><span class="note"> A Mestra volta a propor os próximos.</span>` : "";
  return `<div class="box ${["proposed", "halted"].includes(b.status) ? "ask" : ""} esteira"><h3>${esc(head)}${b.by === "mestra" ? " · proposto pela Mestra" : ""}</h3>
    <ol class="est-list">${rows}</ol><div class="row">${btns}</div></div>`;
}
const pct = (a, n) => n ? `${Math.round(100 * a / n)}% (${a} de ${n})` : "sem decisões ainda";
const mins = s => s == null ? "—" : s < 60 ? `${Math.round(s)} s` : s < 3600 ? `${Math.round(s / 60)} min` : `${(s / 3600).toFixed(1).replace(".", ",")} h`;
function painelBox() {
  if (!painel) { if (Date.now() - painelAt > 5000) { painelAt = Date.now(); api("/api/painel").then(p => { painel = p; if (!sel) renderCard(); }).catch(() => {}); } return ""; }
  if (Date.now() - painelAt > 120000) { painelAt = Date.now(); api("/api/painel").then(p => { painel = p; if (!sel) renderCard(); }).catch(() => {}); }
  const col = (t, s) => { const ag = s.agreement || {};
    return `<div class="pcol"><h4>${t}</h4><ul>
      <li><b>Acerto das recomendações:</b> ${pct(ag.agreed || 0, ag.judged || 0)}${Object.keys(ag.by_kind || {}).length ? `<div class="note">${Object.entries(ag.by_kind).map(([k, v]) => `${esc(k)}: ${v.agreed} de ${v.judged}`).join(" · ")}</div>` : ""}</li>
      <li><b>Rotina perdida:</b> ${(s.missed_routine || []).length} ${(s.missed_routine || []).length === 1 ? "escalada" : "escaladas"} que você respondeu com um simples "pode seguir"</li>
      <li><b>Resolveu sozinha:</b> ${s.routine || 0}</li>
      <li><b>Tempo poupado (estimativa):</b> ${s.saved_estimate_s ? mins(s.saved_estimate_s) : "—"}<div class="note">${esc(s.saved_basis || "")}</div></li>
      <li><b>Seu tempo de resposta às escaladas:</b> ${mins(s.median_response_s)} (mediana)</li>
      <li><b>Recusas do servidor:</b> ${s.refused || 0}${s.blocked ? ` · laços: ${s.blocked}` : ""}</li>
      <li><b>Esteira:</b> ${(s.esteira || {}).merged || 0} entregas · ${(s.esteira || {}).halted || 0} paradas</li></ul></div>`; };
  const l = painel.licoes || {};
  return `<details class="box painel"><summary class="sec">Como a Mestra vem indo</summary><div class="pgrid">${col("Hoje", painel.hoje || {})}${col("Últimos 7 dias", painel.semana || {})}</div>
    <p class="note">Lições: ${l.approved || 0} aprovadas · ${l.discarded || 0} descartadas · ${l.proposed || 0} esperando você · ${l.retired || 0} aposentadas. O livro começou em 29/11; os números crescem com os dias.</p></details>`;
}
function propostasBox() {
  const ps = mestraView.proposals || [];
  if (!ps.length) return "";
  return `<div class="box propostas"><h3>Trabalho novo proposto pela Mestra · ${ps.length}</h3><ul class="liclist">${ps.map(p => `<li class="lic">
      <div><b>${p.url ? `<a href="${esc(safeUrl(p.url))}" target="_blank" rel="noopener noreferrer">${esc(p.task_id)}</a>` : esc(p.task_id)}</b> ${esc(p.title)}</div>
      <div class="note">${esc(p.why)}</div>
      <div class="row"><button type="button" class="btn pri" data-prop="open" data-id="${esc(p.id)}">Abrir sessão (/engineer:start)</button><button type="button" class="btn" data-prop="dismiss" data-id="${esc(p.id)}">Agora não</button></div></li>`).join("")}</ul></div>`;
}
function cadernoBox() {
  const props = cadernoView.filter(i => i.status === "proposed"), ok = cadernoView.filter(i => i.status === "approved");
  if (!props.length && !ok.length) return "";
  const row = (i, btns) => `<li class="lic"><div><b>${esc(i.id)}</b> ${cadEdit === i.id
      ? `<textarea id="cad-${esc(i.id)}" class="cadedit">${esc(i.text)}</textarea>` : esc(i.text)}${i.scope === "geral" ? ' <span class="mqh">geral</span>' : ""}</div>
    <div class="note">De onde veio: ${esc(i.evidence)}${i.original ? ` · editada por você (original: ${esc(i.original)})` : ""}</div><div class="row">${btns}</div></li>`;
  return `<div class="box caderno"><h3>Caderno da Mestra${props.length ? ` · ${props.length} para você revisar` : ""}</h3>
    ${props.length ? `<p class="note">Lições propostas: só entram no papel dela (e das ajudantes) depois que você aprovar.</p><ul class="liclist">${props.map(i => row(i,
      cadEdit === i.id ? `<button type="button" class="btn pri" data-cad="edit" data-id="${esc(i.id)}">Salvar e aprovar</button><button type="button" class="btn" data-cad="cancel">Cancelar</button>`
        : `<button type="button" class="btn pri" data-cad="approve" data-id="${esc(i.id)}">Aprovar</button><button type="button" class="btn" data-cad="editopen" data-id="${esc(i.id)}">Editar</button><button type="button" class="btn" data-cad="discard" data-id="${esc(i.id)}">Descartar</button>`)).join("")}</ul>` : ""}
    ${ok.length ? `<details ${props.length ? "" : "open"}><summary class="sec">Aprovadas · ${ok.length}</summary><ul class="liclist">${ok.map(i => row(i,
      `<button type="button" class="btn" data-cad="retire" data-id="${esc(i.id)}">Aposentar</button>`)).join("")}</ul></details>` : ""}</div>`;
}
function advisoryBox() {
  const names = Object.keys(advisoryView || {});
  if (!names.length) return "";
  return `<div class="box deleg"><h3>Checks só aviso (não param a esteira)</h3>${names.map(n => `<div class="row"><b>${esc(n)}</b>
    <span class="note">${esc(advisoryView[n])}</span><button type="button" class="btn" data-advisory-rm="${esc(n)}">Voltar a barrar</button></div>`).join("")}</div>`;
}
function delegBox(all) {
  const d = delegView;
  if (d && d.active) {
    const names = d.all ? "todas as sessões, inclusive as que forem abertas depois" : d.sids.map(sid => esc((sessions.get(sid) || {}).title || sid.slice(0, 8))).join(" · ");
    const until = d.until ? `até ${new Date(d.until * 1000).toTimeString().slice(0, 5)}` : "sem prazo";
    return `<div class="box deleg"><h3>Merges delegados à Mestra · ${until}</h3>
      <div>${names}</div><p class="note">Ela aprova sozinha o lote quando o PR fica pronto. Se a esteira parar por risco (pipeline com falha, conflito, check vermelho, commit mudado), ela segura tudo até você liberar; a delegação continua.</p>
      <div class="row"><button type="button" class="btn" data-esteira="revoke">Revogar</button></div></div>`;
  }
  const ended = d && d.ended ? `<p class="note">A última delegação terminou: ${esc(d.ended.reason)}.</p>` : "";
  if (!delegForm) return `<div class="row">${ended}<button type="button" class="btn red" data-deleg="all">Delegar todos os merges à Mestra, sem prazo</button><button type="button" class="btn" data-deleg="open">Escolher tasks…</button></div>`;
  return `<div class="box deleg"><h3>Delegar merges à Mestra até 23:59</h3>
    ${all.map(s => `<label class="dgrow"><input type="checkbox" id="dg-${esc(s.session_id)}" data-dg="${esc(s.session_id)}"> ${esc(s.title || s.session_id.slice(0, 8))}</label>`).join("")}
    <p class="note">Para as tasks marcadas, ela mesma aprova o lote quando o PR fica pronto (pre-pr ok, sem conflito, sem check falhando): merge no master é deploy em produção. Qualquer parada da esteira cancela a delegação, e você pode revogar quando quiser.</p>
    <div class="row"><button type="button" class="btn red" data-deleg="go">Delegar</button><button type="button" class="btn" data-deleg="close">Cancelar</button></div></div>`;
}
function renderHome(el) {
  const m = mestraLive(), all = [...sessions.values()].filter(s => !isMestra(s) && !isHelper(s) && s.state !== "ended");
  const escs = (mestraView.escalations || []).filter(e => sessions.has(e.sid) && sessions.get(e.sid).state !== "ended");
  const escSids = new Set(escs.map(e => e.sid));
  const yours = all.filter(s => needsYou(s) && !escSids.has(s.session_id)).sort((a, b) => (a.state_since || 0) - (b.state_since || 0));
  const withHer = all.filter(withMestra);
  const done = (mestraView.history || []).filter(r => r.ok && DONE_ACTS.has(r.action) && r.ts >= today0());
  const mc = m && cards.get(m.session_id);
  if (m && !mc) loadCard(m.session_id);
  const state = !m ? "fechada" : mestraView.paused ? "pausada" : mestraView.active ? "cuidando" : "sem conseguir cuidar agora: os avisos vão direto para você";
  const n = escs.length + yours.length + (esteiraNeedsYou() ? 1 : 0);
  el.innerHTML = `<div class="head home"><h2>Mestra</h2>
      <span class="st ${n ? "" : "work"}">${all.length} ${all.length === 1 ? "sessão aberta" : "sessões abertas"} · ${n ? `${n} ${n === 1 ? "precisa" : "precisam"} de você` : "nada esperando você"}${withHer.length ? ` · ${withHer.length} com a Mestra` : ""}</span>
      <span class="chip"><i>Mestra</i> ${esc(state)}</span>
      ${m ? `<button type="button" class="btn" data-mestra="${mestraView.paused ? "resume" : "pause"}">${mestraView.paused ? "Retomar" : "Pausar"}</button>` : `<button type="button" class="btn pri" data-mestra="start">Iniciar a Mestra</button>`}</div>
    <div class="grid">
      <section class="homesec"><h3 class="sec">Precisam de você${n ? " · " + n : ""}</h3>
        ${esteiraNeedsYou() ? esteiraBox() : ""}
        ${escs.map(e => escBlock(e, false)).join("")}
        ${yours.map(s => `<button type="button" class="strip wait homeitem" data-id="${esc(s.session_id)}"><span class="k">${esc(kindLabel(s))}</span><span class="w">${ago(s.state_since)}</span>
          <span class="t">${esc(s.title || "(sem título)")}</span><span class="s">${esc(plain(s.where) || "")}</span></button>`).join("")}
        ${n ? "" : `<p class="note">Nada esperando você${m ? "." : ". Com a Mestra fechada, toda sessão que parar te avisa direto."}</p>`}
      </section>
      ${propostasBox() ? `<section class="homesec">${propostasBox()}</section>` : ""}
      ${cadernoBox() ? `<section class="homesec">${cadernoBox()}</section>` : ""}
      ${m ? `<section class="homesec">${painelBox()}</section>` : ""}
      ${((mestraView.dia || {}).passagem) ? `<section class="homesec"><details class="box"><summary class="sec">Nota de passagem de ${esc(mestraView.dia.passagem.day.split("-").reverse().join("/"))}${stamp(mestraView.dia.passagem.ts)}</summary>
        <div class="md">${md(mestraView.dia.passagem.text)}</div></details></section>` : ""}
      ${m ? `<section class="homesec">${delegBox(all)}${advisoryBox()}</section>` : advisoryBox() ? `<section class="homesec">${advisoryBox()}</section>` : ""}
      ${esteiraView && !esteiraNeedsYou() && esteiraBox() ? `<section class="homesec">${esteiraBox()}</section>` : ""}
      ${mc && mc.last_answer ? `<section class="homesec"><h3 class="sec">O que a Mestra disse · ${ago(mc.last_answer.ts)}</h3>
        <div class="box answer md">${md(mc.last_answer.text)}</div></section>` : ""}
      ${m ? `<section class="homesec"><div class="compose"><textarea id="mestramsg" placeholder="Fale com a Mestra: “o que precisa de mim?”, “hoje só abra PRs”, “diga para Liquidações seguir com a 1”"></textarea></div>
        <div class="row"><button type="button" class="btn pri" data-mestra="say">Enviar à Mestra</button><a href="#" data-open="${esc(m.session_id)}" class="hint">abrir a conversa inteira</a></div></section>` : ""}
      <section class="homesec"><details ${done.length && done.length <= 6 ? "open" : ""}><summary class="sec">Resolvi sozinha hoje · ${done.length}</summary>
        ${done.length ? `<ul class="donelist">${done.map(r => `<li><span class="when">${new Date(r.ts * 1000).toTimeString().slice(0, 5)}</span> <a href="#" data-open="${esc(r.sid)}">${esc(r.title || "")}</a>: ${esc(r.detail || r.action)}</li>`).join("")}</ul>` : '<p class="note">Nada ainda hoje.</p>'}
      </details></section>
    </div>`;
}
let askMenu = false;
const ASK_ITEMS = [
  ["analyze", "Analisar", "Ela confere onde está, o que falta, fases, achados sem task, pendências, PR e riscos, e te traz o diagnóstico com as opções. Não age."],
  ["resolve", "Resolver", "Mesmo roteiro, e ela faz o que é rotina (seguir, checagens, abrir PR, propor o lote); o resto vem para você com recomendação."],
  ["finalize", "Finalizar", "Leva até produção: resolve pendências e fases, abre o PR, confere o pre-pr, propõe o lote e acompanha até a sessão ser encerrada."],
  ["unblock", "Destravar", "Para sessão parada ou presa: ela lê o terminal e o histórico, acha a causa e destrava (se for rotina) ou te traz as opções."],
  ["summarize", "Resumir", "Objetivo, o que foi feito, decisões, o que falta e o próximo passo, num resumo curto aqui no cartão. Não age."],
];
const ASK_PT = {analyze: "analisando", resolve: "resolvendo", finalize: "finalizando", unblock: "destravando", summarize: "resumindo"};
const REPORT_PT = {analise: "Análise da Mestra", resumo: "Resumo da Mestra", feito: "O que a Mestra fez", nota: "Nota da Mestra"};
function mestraMark(c) {
  const m = (mestraView.sessions || {})[c.session_id] || {}, e = (mestraView.escalations || []).find(x => x.sid === c.session_id);
  const qpos = ((mestraView.helpers || {}).queued || []).find(q => q.sid === c.session_id);
  const ask = m.ask ? `<div class="box mestra-ask"><span class="spin" aria-hidden="true"></span> <b>${qpos ? `Na fila da Mestra (${qpos.pos}º)` : `Mestra ${ASK_PT[m.ask.mode] || "cuidando"}…`}</b> pedido${stamp(m.ask.ts)}${m.ask.note ? `<div class="note">Sua observação: ${esc(m.ask.note)}</div>` : ""}</div>` : "";
  // nota mais antiga que o pedido atual da sessão fica recolhida ("nota anterior"): o assunto já andou
  const old = m.report && (c.last_prompt || {}).ts && m.report.ts < c.last_prompt.ts;
  const rep = !m.report ? "" : old
    ? `<details class="box mestra-report old"><summary class="sec">${esc(REPORT_PT[m.report.mode] || "Nota da Mestra")} (anterior)${stamp(m.report.ts)}</summary><div class="md">${md(m.report.text)}</div></details>`
    : `<div class="box mestra-report"><h3>${esc(REPORT_PT[m.report.mode] || "Nota da Mestra")}${stamp(m.report.ts)}</h3><div class="md">${md(m.report.text)}</div></div>`;
  return ask + rep + (m.blocked ? `<p class="warn">Fora da Mestra: ${esc(m.blocked.reason)}. Ela volta a cuidar desta sessão quando você responder.</p>` : "")
    + (m.last ? `<p class="note mestra-said">↳ <b>Mestra respondeu</b>${stamp(m.last.ts)}: ${esc(m.last.text)}</p>` : "")
    + (e ? escBlock(e, true) : "");
}
async function pickEscalation(sid, which) {
  const e = (mestraView.escalations || []).find(x => x.sid === sid);
  if (!e) return;
  if (which === "other") { select(sid); return; }
  const text = e.options[+which];
  try {
    const c = await api("/api/sessions/" + encodeURIComponent(sid));
    const qs = (((c.pending || {}).tool_input) || {}).questions || [];
    const labels = qs.length === 1 ? (qs[0].options || []).map(o => o.label) : [];
    // a Mestra às vezes escreve a opção com a descrição ("Azul (o padrão…)"): casa pelo começo do texto
    const norm = x => String(x || "").trim().toLowerCase();
    let i = labels.findIndex(l => norm(l) === norm(text));
    if (i < 0) i = labels.findIndex(l => norm(text).startsWith(norm(l) + " ") || norm(text).startsWith(norm(l) + "("));
    if (c.state === "waiting_question" && i >= 0) await api(`/api/sessions/${encodeURIComponent(sid)}/answer`, {method: "POST", body: JSON.stringify({option: i})});
    else await api(`/api/sessions/${encodeURIComponent(sid)}/reply`, {method: "POST", body: JSON.stringify({text})});
    mestraView.escalations = (mestraView.escalations || []).filter(x => x.sid !== sid);
    notice(`Enviado a ${(sessions.get(sid) || {}).title || "sessão"}: ${text}`);
    renderRack(); renderCard();
  } catch (err) { notice(err.message); }
}
// Pergunta com várias partes ou múltipla escolha (medido no laboratório, 2026-11-28), em passos como o menu
// do terminal (pedido do maestro): uma parte por vez, "1 de N", revisão no fim e um envio só. Escolha única
// avança ao clicar e aceita texto livre ("Outra"); múltipla escolha não (o menu do terminal perde o texto).
const mqStep = new Map();  // sessão → passo atual (o último passo é a revisão)
const isMultiQ = c => { const qs = (((c.pending || {}).tool_input) || {}).questions || [];
  return c.state === "waiting_question" && !(c.pending || {}).answered && (qs.length !== 1 || !!(qs[0] || {}).multiSelect); };
function mqAnswerText(q, qi) {
  const picked = [...document.querySelectorAll(`[data-mq="${qi}"]:checked`)].map(x => x.value);
  if (!picked.length) return "";
  if (picked[0] === "other") return (($(`mq-${qi}-t`) || {}).value || "").trim();
  return picked.map(i => ((q.options || [])[+i] || {}).label || "").join(", ");
}
function multiAsk(qs, sid) {
  const n = qs.length, step = Math.min(mqStep.get(sid) || 0, n);
  const done = qi => !!mqAnswerText(qs[qi], qi);
  const tabs = qs.map((q, qi) => `<button type="button" class="mqtab ${qi === step ? "on" : ""}" data-mqgo="${qi}">${done(qi) ? "☒" : "☐"} ${esc(q.header || "Parte " + (qi + 1))}</button>`).join("")
    + `<button type="button" class="mqtab ${step === n ? "on" : ""}" data-mqgo="${n}">✔ Revisar</button>`;
  const parts = qs.map((q, qi) => `
    <fieldset class="mq" ${qi === step ? "" : "hidden"}><legend><span class="mqh">${qi + 1} de ${n}</span> ${esc(q.question)}${q.multiSelect ? ' <span class="note">(marque uma ou mais)</span>' : ""}</legend>
      ${(q.options || []).map((o, i) => `<label class="mqo"><input type="${q.multiSelect ? "checkbox" : "radio"}" name="mq-${qi}" id="mq-${qi}-${i}" data-mq="${qi}" ${q.multiSelect ? "" : 'data-mqauto="1"'} value="${i}">
        <span><b>${esc(o.label)}</b>${o.description ? `<span class="note"> ${esc(o.description)}</span>` : ""}</span></label>`).join("")}
      ${q.multiSelect ? "" : `<label class="mqo"><input type="radio" name="mq-${qi}" id="mq-${qi}-o" data-mq="${qi}" value="other"><span><b>Outra:</b></span>
        <input type="text" class="mqt" id="mq-${qi}-t" data-mqt="${qi}" placeholder="escreva a sua resposta e clique em Próxima"></label>`}
      <div class="row">${qi ? `<button type="button" class="btn" data-mqgo="${qi - 1}">‹ Voltar</button>` : ""}<button type="button" class="btn pri" data-mqgo="${qi + 1}">Próxima ›</button></div>
    </fieldset>`).join("");
  const review = `<div class="mqrev" ${step === n ? "" : "hidden"}><h4>Revise as respostas</h4><ol>${qs.map((q, qi) => `<li><b>${esc(q.header || q.question)}</b>: ${
      done(qi) ? esc(mqAnswerText(q, qi)) : `<a href="#" data-mqgo="${qi}" class="warn">falta responder</a>`}</li>`).join("")}</ol>
    <div class="row"><button type="button" class="btn" data-mqgo="${n - 1}">‹ Voltar</button><button type="button" class="btn pri" data-act="answermulti">Enviar respostas</button></div></div>`;
  return `<div class="box ask multiask"><h3>Pergunta em ${n} ${n === 1 ? "parte" : "partes"}</h3><div class="mqtabs">${tabs}</div>${parts}${review}</div>`;
}
function collectMulti(qs) {
  return qs.map((q, qi) => {
    const picked = [...document.querySelectorAll(`[data-mq="${qi}"]:checked`)].map(x => x.value);
    if (q.multiSelect) return {options: picked.map(Number)};
    if (picked[0] === "other") return {text: (($(`mq-${qi}-t`) || {}).value || "").trim()};
    return picked.length ? {option: Number(picked[0])} : null;
  });
}
function chips(c) {
  const wl = c.worklog || {}, g = c.git || {}, out = [];
  if (wl.clickup) out.push(`<a class="chip" href="${esc(safeUrl(wl.clickup.url))}" target="_blank" rel="noopener noreferrer"><i>ClickUp</i> ${esc(wl.clickup.id)}</a>`);
  if (g.branch) out.push(`<span class="chip" title="${esc(g.worktree)}"><i>branch</i> ${esc(g.branch)}${g.changed_files ? ` · ${g.changed_files} alterados` : ""}</span>`);
  if (wl.slug) out.push(`<span class="chip"><i>worklog</i> ${esc(wl.slug)}</span>`);
  if ((c.recent_prs || []).length) out.push(`<span class="chip"><i>PRs citados</i> ${c.recent_prs.map(p => `<a href="${esc(safeUrl(p.url))}" target="_blank" rel="noopener noreferrer">#${esc(p.number)}</a>`).join(" ")}</span>`);
  if (c.permission_mode) out.push(`<span class="chip"><i>modo</i> ${esc(c.permission_mode)}</span>`);
  if ((c.background || []).length) out.push(`<span class="chip bgchip"><i>em segundo plano</i> ${c.background.length}</span>`);
  return out.join("");
}
function turnBox(c) {
  const t = c.turn || {}, cur = (c.worklog || {}).current;
  const tools = Object.entries(t.tools || {}).map(([k, v]) => `${k} ×${v}`).join(", ");
  const items = [...(t.files || []).map(f => `<li class="mono" title="${esc(f)}">✎ ${esc(f.split("/").slice(-2).join("/"))}</li>`),
                 ...(t.commands || []).map(x => `<li class="mono">$ ${esc(x)}</li>`)];
  return `<div class="box turn"><h3>Neste turno</h3>
    ${cur && cur.text ? `<div class="task"><b>Tarefa atual:</b> ${esc(cur.text)}${cur.total ? ` (${cur.done} de ${cur.total})` : ""}</div>` : ""}
    ${tools ? `<div class="note">${esc(tools)}</div>` : ""}<ul>${items.join("") || "<li>Nada registrado ainda</li>"}</ul>
    ${(c.background || []).length ? `<h3 class="gap">Em segundo plano</h3><ul>${c.background.map(b => `<li class="mono">⟳ ${esc(b.name)}${b.summary ? ": " + esc(b.summary) : ""}${b.since ? ` <span class="note">(há ${ago(b.since) || "instantes"})</span>` : ""}</li>`).join("")}</ul>` : ""}</div>`;
}
function bar(c) {
  if (c.state === "ended") return `<div class="row"><button type="button" class="btn pri" data-act="reopen">${c.slot ? "Reabrir sessão" : "Reabrir no Pódio"}</button><span id="toast" class="toast"></span><span class="hint">retoma a mesma conversa (claude --resume) num tmux do Pódio</span></div>`;
  if (c.readonly) return `<p class="note">Aberta no terminal: dá para acompanhar${c.pending && c.pending.request_id ? " e aprovar permissão" : ""} por aqui, mas não responder.
    ${(c.background || []).length ? "Ela tem tarefa em segundo plano: trazer agora encerraria isso. Espere terminar." : c.state === "waiting_reply" ? "<b>Trazer para o Pódio</b> fecha a sessão no terminal e a reabre aqui, com a mesma conversa." : "Para trazer ao Pódio, espere ela terminar o turno."}</p>
    <div class="row">${c.state === "waiting_reply" && !(c.background || []).length ? `<button type="button" class="btn pri" data-act="takeover">${confirmEnd === "take:" + c.session_id ? "Confirmar: fechar no terminal e trazer" : "Trazer para o Pódio"}</button>` : ""}
    <button type="button" class="btn" data-act="park">${c.parked ? "Voltar para a fila" : "Estacionar"}</button><span id="toast" class="toast"></span></div>`;
  const busy = c.state === "working" || c.state === "starting";
  const late = c.pending_reply_ts && Date.now() / 1000 - c.pending_reply_ts > DELIVERY_WAIT_S;
  const menu = askMenu && !isMestra(c) && mestraLive() ? `<div class="askmenu"><div class="note">Pedir à Mestra (o texto da caixa vai junto como observação sua). Ela entrega aqui no cartão.</div>
    ${ASK_ITEMS.map(([mode, label, desc]) => `<button type="button" class="opt" data-act="askmestra" data-mode="${mode}"><b>${label}</b><span>${desc}</span></button>`).join("")}</div>` : "";
  return `${menu}${c.pending_reply_ts ? `<p class="${late ? "warn" : "note"}">${late ? "A sessão ainda não confirmou a sua última mensagem. Veja o terminal: ela pode estar num menu." : "Mensagem enviada; esperando a sessão confirmar…"}</p>` : ""}
    ${isMultiQ(c) ? '<p class="note">Responda a pergunta pelos passos acima: uma parte por vez, revisão e envio.</p>' : quickRow(c)}
    ${thumbs(c.session_id)}
    <div class="compose" ${isMultiQ(c) ? "hidden" : ""}><div class="ac" id="ac" hidden></div>
    <textarea id="reply" placeholder="${c.state === "waiting_question" ? "Ou escreva aqui a sua resposta: vai como Outra resposta" : busy ? "Ela está trabalhando: a mensagem entra na fila dela" : "Responder ou comandar (digite / para ver os comandos)"}">${esc(drafts.get(c.session_id) || "")}</textarea></div>
    <div class="row">${isMultiQ(c) ? "" : `<button type="button" class="btn pri" data-act="send">${c.state === "waiting_question" ? "Enviar como resposta" : "Enviar"}</button>`}<button type="button" class="btn" data-act="esc">Interromper</button>
    <button type="button" class="btn" data-act="tmux">${paneOpen ? "Fechar terminal" : "Ver terminal"}</button>
    <button type="button" class="btn" data-act="park">${c.parked ? "Voltar para a fila" : "Estacionar"}</button>
    ${!isMestra(c) && mestraLive() ? `<button type="button" class="btn mestra-btn" data-act="askmenu">${askMenu ? "Mestra ▴" : "Mestra ▾"}</button>` : ""}
    ${c.state === "waiting_reply" && !(c.background || []).length ? `<button type="button" class="btn" data-act="restart" title="Fecha (/exit) e reabre na mesma conversa, para carregar hooks e configurações novas">${confirmEnd === "restart:" + c.session_id ? "Confirmar reiniciar" : "Reiniciar"}</button>` : ""}
    <button type="button" class="btn" data-act="end">${confirmEnd === c.session_id ? "Confirmar encerrar" : "Encerrar"}</button>
    <span id="toast" class="toast"></span>
    <span class="right"><span class="hint">Enter envia · Shift+Enter quebra a linha</span>
    <button type="button" class="btn nextbtn" data-act="next" title="A espera mais antiga que precisa de resposta ou decisão sua (Alt+↓)">Próxima ›${nextCount()}</button></span></div>
    <div id="pane" ${paneOpen ? "" : "hidden"}></div>`;
}
let renderedSel = null, renders = 0;
let pointerHeld = false, renderPending = false, newFormOpen = false;
function renderCard() {
  // Com o formulário de "Nova sessão" aberto, o cartão é dele. No meio de um clique, adia: redesenhar
  // entre o pointerdown e o pointerup troca o botão e o clique se perde (revisão do maestro).
  if (newFormOpen) return;
  if (pointerHeld) { renderPending = true; return; }
  renders++;
  if (snapshotOnly) $("live").textContent = "retrato · " + renders + " desenhos";
  const el = $("card");
  if (!sel) { renderHome(el); return; }
  const c = cards.get(sel), s = sessions.get(sel);
  if (!c) { el.innerHTML = `<div class="empty">Carregando ${esc((s || {}).title || "")}…</div>`; return; }
  const w = WAIT.includes(c.state), where = c.where || {};
  // Todo campo editável do cartão sobrevive ao redesenho: valor, foco e cursor (o ✎ perdia o texto).
  const sameSession = renderedSel === sel;
  const fields = {};
  if (sameSession) el.querySelectorAll("input[id], textarea[id]").forEach(f => { fields[f.id] = f.type === "checkbox" || f.type === "radio" ? f.checked : f.value; });
  const act = document.activeElement, focusId = sameSession && act && act.id && el.contains(act) ? act.id : null;
  const caret = focusId && typeof act.selectionStart === "number" ? [act.selectionStart, act.selectionEnd] : null;
  // Acompanha o fim como num chat: rola sozinho ao abrir e quando chega resposta, a menos que o
  // maestro tenha subido para ler algo.
  const nearBottom = el.scrollHeight - el.scrollTop - el.clientHeight < 120;
  const stick = renderedSel !== sel || nearBottom || forceStick;
  forceStick = false;
  const recap = where.source === "recap" ? where.text : null;
  // Ordem de chat: turno anterior em cima, o pedido atual embaixo e, abaixo dele, a resposta ou o
  // "trabalhando". Enquanto a sessão não confirma o pedido enviado, ele já aparece ("enviando…").
  let lastPrompt = c.last_prompt, prev = c.prev_turn, sending = false;
  let answer = (c.last_answer && c.last_answer.text) || (where.source === "stop_hook" ? where.text : null);
  let working = c.state === "working" || c.state === "starting";
  const opt = optimistic.get(c.session_id);
  if (opt) {
    if ((c.last_prompt && norm(c.last_prompt.text) === norm(opt.text)) || Date.now() - opt.ts > OPTIMISTIC_MS) optimistic.delete(c.session_id);
    else { prev = c.last_prompt ? {prompt: c.last_prompt, answer: c.last_answer} : prev; lastPrompt = {text: opt.text}; answer = null; working = true; sending = true; }
  }
  el.innerHTML = `<div class="head"><button type="button" class="btn back" id="back">← Sessões</button><h2>${esc(c.title || "(sem título)")}</h2>
    <span class="st ${w && !watching(c) ? "" : "work"}">${watching(c) ? "acompanhando em segundo plano: retoma sozinha quando a tarefa terminar" : c.state === "waiting_reply" && c.wait_kind && c.wait_kind.key !== "reply" ? "espera você: " + esc(c.wait_kind.label.toLowerCase()) : (STATE[c.state] || esc(c.state))}${c.state === "ended" ? (c.ended_reason ? " (" + esc(c.ended_reason) + ")" : "") : since(c.state_since)}</span>
    ${c.slot ? `<span class="chip"><i>tmux</i> ${esc(c.slot)}</span>` : ""}${c.readonly ? '<span class="ro">aberta fora do Pódio: só leitura</span>' : ""}
    ${c.parked ? `<span class="chip"><i>estacionada</i> ${ago(c.parked_at)}</span>` : ""}</div>
    <div class="chips">${memChip(c.session_id)}${chips(c)}</div>
    <div class="grid">
      ${c.first_prompt ? `<details class="box orig"><summary>Pedido original${stamp(c.first_prompt.ts)}</summary><div class="md">${md(c.first_prompt.text)}</div></details>` : ""}
      ${recap ? `<div class="box where"><h3>Onde estamos</h3><div class="md">${md(recap)}</div><div class="src">recap do Claude Code${c.recap ? ", " + ago(c.recap.ts) + " atrás" : ""}</div></div>` : ""}
      ${c.state !== "starting" ? `<details class="box hist" data-hist="${esc(c.session_id)}" ${histOpen.has(c.session_id) ? "open" : ""}><summary>Turnos mais antigos</summary>${histHtml(c.session_id)}</details>` : ""}
      ${prev && prev.prompt ? `<div class="box prevturn"><h3>Turno anterior${stamp(prev.prompt.ts)}</h3><div class="pq">${esc(plain(prev.prompt.text).slice(0, 280))}${plain(prev.prompt.text).length > 280 ? "…" : ""}</div>
        ${prev.answer ? `<div class="md">${prev.answer.ts ? `<div class="src">resposta${stamp(prev.answer.ts)}</div>` : ""}${md(prev.answer.text)}</div>` : '<p class="note">(sem resposta de texto)</p>'}</div>` : ""}
      <div class="box"><h3>Seu último pedido${sending ? ' <span class="sending">enviando…</span>' : stamp((lastPrompt || {}).ts)}</h3><div class="md">${md((lastPrompt || {}).text || "—")}</div></div>
      ${turnBox(c)}
      ${working && !answer ? `<div class="box working"><span class="spin" aria-hidden="true"></span><div><b>Trabalhando…</b>
        <div class="note">${esc(activity({...c, state: "working"}) || (sending ? "Entregando o seu pedido" : "Pensando"))}</div></div></div>` : ""}
      ${answer ? `<div class="box answer"><h3>${working ? "Resposta parcial (a sessão segue trabalhando)" : "Resposta"}${stamp((c.last_answer || {}).ts)}</h3>
        ${earlierTexts(c, sending).map(t => `<div class="md earlier">${md(t.text)}</div>`).join("")}
        <div class="md final">${md(answer)}</div></div>` : ""}
      ${working && answer ? `<div class="box working"><span class="spin" aria-hidden="true"></span><div><b>Trabalhando…</b>
        <div class="note">${esc(activity({...c, state: "working"}) || "Pensando")}</div></div></div>` : ""}
      ${isMestra(c) ? "" : mestraMark(c)}
      ${askBox(c)}
    </div>
    <div class="bar">${bar(c)}</div>`;
  renderedSel = sel;
  for (const [id, v] of Object.entries(fields)) { const f = $(id); if (f && el.contains(f)) { if (f.type === "checkbox" || f.type === "radio") f.checked = v; else f.value = v; } }
  if (focusId && $(focusId)) { const f = $(focusId); f.focus(); if (caret) { try { f.setSelectionRange(caret[0], caret[1]); } catch (e) { /* campo sem seleção */ } } }
  if (focusReplyFor === sel) {
    focusReplyFor = null;
    const r = $("reply");
    if (r && !focusId) { r.focus({preventScroll: true}); r.setSelectionRange(r.value.length, r.value.length); }
  }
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
  catch (e) {
    if (id === sel && !cards.get(id)) {
      $("card").innerHTML = `<div class="empty"><p>${esc(e.message)}</p><button type="button" class="btn" data-retry="${esc(id)}">Tentar de novo</button></div>`;
      return;
    }
  }
  if (id === sel) renderCard();
}
// Trocar de sessão já deixa o cursor na caixa de resposta (pedido do maestro). O J/K não: com o foco na
// caixa, a próxima tecla J iria para o texto em vez de descer a fila. No celular, não abre o teclado sozinho.
let focusReplyFor = null;
function select(id, focus = true) { askMenu = false; focusReplyFor = focus && !matchMedia("(max-width:760px)").matches ? id : null; newFormOpen = false; if (id !== sel) { paneOpen = false; confirmEnd = null; } sel = id; document.body.classList.add("open"); renderRack(); renderCard(); loadCard(id); }

// --- imagens coladas ----------------------------------------------------------------------------
function thumbs(sid) {
  const list = attachments.get(sid) || [];
  let img = 0;
  return list.length ? `<div class="thumbs">${list.map((a, i) => a.kind === "text"
    ? `<figure class="txt"><div class="txthead">texto colado ${a.n}</div><div class="txtmeta">${a.lines} linhas · ${(a.chars / 1024).toFixed(1).replace(".", ",")} KB</div><div class="txtprev">${esc(a.head)}</div>
    <button type="button" class="rm" data-rm="${i}" aria-label="remover texto colado ${a.n}">×</button><figcaption>vai como arquivo</figcaption></figure>`
    : `<figure><img src="${esc(a.url)}" alt="imagem ${++img}">
    <button type="button" class="rm" data-rm="${i}" aria-label="remover imagem ${img}">×</button><figcaption>imagem ${img}</figcaption></figure>`).join("")}</div>` : "";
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
// --- texto colado grande vira arquivo (como o [Pasted text] do terminal) ----------------------------
// Medido em 2026-11-27: colar um log grande dava "corpo grande demais" (64 KB no POST) e, abaixo disso,
// a digitação pelo tmux é lenta. Acima do limiar, o texto vai para um .txt e a mensagem leva o caminho.
const PASTE_MIN_CHARS = 4000, PASTE_MIN_LINES = 60, SEND_MAX_BYTES = 24 * 1024;
const lineCount = s => s.split("\n").length;
async function uploadText(text) {
  const r = await fetch("/api/uploads", {method: "POST", headers: {"X-Podium-Token": token, "Content-Type": "text/plain; charset=utf-8"},
                                         body: new Blob([text], {type: "text/plain"})});
  const body = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(body.error || "HTTP " + r.status);
  return body.path;
}
async function addPastedText(box, text) {
  const sid = sel; if (!sid) return;
  const list = attachments.get(sid) || [];
  const n = list.filter(a => a.kind === "text").length + 1;
  const mark = `[texto colado ${n}]`;
  const a = box.selectionStart, b = box.selectionEnd;
  box.value = box.value.slice(0, a) + mark + box.value.slice(b);
  box.setSelectionRange(a + mark.length, a + mark.length);
  drafts.set(sid, box.value);
  toast("Guardando o texto colado num arquivo…");
  try {
    const path = await uploadText(text);
    list.push({kind: "text", n, path, lines: lineCount(text), chars: text.length, head: text.trim().split("\n")[0].slice(0, 80)});
    attachments.set(sid, list);
    if (sid === sel) { renderCard(); toast(`Texto colado ${n} anexado (${lineCount(text)} linhas)`); }
  } catch (e) {
    toast("Não consegui guardar o texto: " + e.message, true);
    const cur = $("reply"); if (cur && sid === sel) { cur.value = cur.value.replace(mark, ""); drafts.set(sid, cur.value); }
  }
}
function withImages(sid, text) {
  const list = attachments.get(sid) || [];
  if (!list.length) return text;
  const imgs = list.filter(a => a.kind !== "text"), txts = list.filter(a => a.kind === "text");
  const refs = [...imgs.map((a, i) => `Imagem ${i + 1} anexada (abra com a ferramenta Read): ${a.path}`),
                ...txts.map(a => `[texto colado ${a.n}] = ${a.lines} linhas no arquivo (abra com a ferramenta Read): ${a.path}`)].join("\n");
  return (text || (txts.length ? "Veja o texto colado." : "Veja a imagem anexada.")) + "\n\n" + refs;
}
async function fitForSend(text) {
  // Mensagem final grande demais para digitar pelo tmux: vai inteira para um arquivo.
  if (new TextEncoder().encode(text).length <= SEND_MAX_BYTES) return text;
  const path = await uploadText(text);
  return `A minha mensagem ficou longa (${lineCount(text)} linhas), então está inteira neste arquivo. Leia com a ferramenta Read e responda a ela: ${path}`;
}
function clearImages(sid) { for (const a of attachments.get(sid) || []) if (a.url) URL.revokeObjectURL(a.url); attachments.delete(sid); }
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
async function sendText(c, text, fromBox) {
  const base = "/api/sessions/" + encodeURIComponent(c.session_id), busy = c.state === "working" || c.state === "starting";
  try {
    const r = await api(base + "/reply", {method: "POST", body: JSON.stringify({text})});
    if (!r.local) { optimistic.set(c.session_id, {text, ts: Date.now()}); forceStick = true; setTimeout(() => { if (sel === c.session_id) renderCard(); }, OPTIMISTIC_MS + 500); }
    if (fromBox) { drafts.delete(c.session_id); const b = $("reply"); if (b) b.value = ""; clearImages(c.session_id); }
    renderCard();
    toast(r.menu ? "Esse comando abre um painel no terminal: use Ver terminal, e Interromper (Esc) para fechar"
          : r.local ? "Comando do Claude Code executado no terminal" : busy ? "Entrou na fila da sessão" : "Enviado");
    setTimeout(() => { if (sel === c.session_id) loadCard(sel); }, (DELIVERY_WAIT_S + 1) * 1000);
    return true;
  } catch (e) { toast(e.message, true); return false; }
}
// Quem precisa de uma ação SUA (resposta ou decisão), da espera mais antiga para a mais nova. Fora:
// "Acompanhando"/"Aguardando deploy" (a sessão segue sozinha), "Sem pendência" e estacionadas.
const PASSIVE = new Set(["deploy", "none"]);
function actionable() {
  return groups().wait.filter(s => !(s.state === "waiting_reply" && s.wait_kind && PASSIVE.has(s.wait_kind.key)) && needsYou(s));
}
// Com a Mestra cuidando (D14), uma sessão que parou é dela primeiro. Vira SUA quando: é pedido de permissão,
// ela escalou, a sessão saiu da mão dela, ela está fechada/pausada/presa, ou passou o prazo sem ela agir.
const escalated = sid => (mestraView.escalations || []).some(e => e.sid === sid);
function withMestra(s) {
  if (!waitsYou(s) || !mestraView.active || s.state === "waiting_permission" || escalated(s.session_id)) return false;
  const m = (mestraView.sessions || {})[s.session_id] || {};
  if (m.blocked || m.hands_off_min) return false;
  const acted = m.last && m.last.ts >= (s.state_since || 0);
  return acted || Date.now() / 1000 - (s.state_since || 0) < (mestraView.grace_s || 300);
}
const needsYou = s => waitsYou(s) && !withMestra(s);
let needSet = null;
const esteiraNeedsYou = () => esteiraView && ["proposed", "halted"].includes(esteiraView.status);
function checkNeeds() {
  const now = new Set([...sessions.values()].filter(needsYou).map(s => s.session_id));
  if (esteiraNeedsYou()) now.add(`esteira:${esteiraView.id}:${esteiraView.status}`);
  if (needSet) for (const sid of now) if (!needSet.has(sid)) {
    if (sid.startsWith("esteira:")) notifyEnter({session_id: sid, title: esteiraView.status === "halted" ? "A esteira de merge parou" : "Lote de merge para aprovar",
                                                 state: "waiting_reply", where: (esteiraView.halt || {}).reason || `${esteiraView.items.length} PRs`});
    else notifyEnter(sessions.get(sid));
  }
  needSet = now;
}
function nextInQueue(after, sent = true) {
  const q = actionable().filter(s => s.session_id !== after);
  if (q.length) select(q[0].session_id);
  else notice(sent ? "Enviado. Ninguém mais esperando uma ação sua." : "Ninguém mais esperando uma ação sua.");
}
$("q").addEventListener("input", e => { query = e.target.value.trim().toLowerCase(); renderRack(); });
$("q").addEventListener("keydown", e => { if (e.key === "Escape") { e.target.value = ""; query = ""; renderRack(); e.target.blur(); } });
// Ícone da aba com quantas sessões esperam uma ação sua (visível mesmo entre dezenas de abas).
let faviconN = -1;
function updateFavicon(n) {
  if (n === faviconN) return;
  faviconN = n;
  try {
    const c = document.createElement("canvas"); c.width = c.height = 64;
    const x = c.getContext("2d");
    x.fillStyle = "#16191c"; x.beginPath(); x.roundRect(4, 4, 56, 56, 12); x.fill();
    x.fillStyle = "#eef1f3"; x.font = "bold 34px sans-serif"; x.textAlign = "center"; x.textBaseline = "middle"; x.fillText("P", 32, 34);
    if (n > 0) {
      x.fillStyle = "#e8251a"; x.beginPath(); x.arc(44, 20, 18, 0, Math.PI * 2); x.fill();
      x.fillStyle = "#fff"; x.font = "bold 24px sans-serif"; x.fillText(n > 9 ? "9+" : String(n), 44, 21);
    }
    $("favicon").href = c.toDataURL("image/png");
  } catch (e) { /* sem canvas: fica o ícone padrão */ }
}
function nextCount() {
  const n = actionable().filter(s => s.session_id !== sel).length;
  return n ? ` <span class="nc">${n}</span>` : "";
}
function quickRow(c) {
  if (quickEdit) return `<div class="quick edit"><label for="quicktext">Respostas rápidas (uma por linha, até 12)</label>
    <textarea id="quicktext" rows="5">${esc(quickItems.join("\n"))}</textarea>
    <div class="row"><button type="button" class="btn pri" data-act="quicksave">Salvar</button><button type="button" class="btn" data-act="quickedit">Cancelar</button></div></div>`;
  const on = c.state === "waiting_reply";
  return `<div class="quick">${quickItems.map(q => `<button type="button" class="qbtn" data-act="quick" data-text="${esc(q)}" ${on ? "" : "disabled"} title="${on ? "Envia direto" : "Ativo quando a sessão espera a sua resposta"}">${esc(q)}</button>`).join("")}
    <button type="button" class="qbtn edit" data-act="quickedit" title="Editar respostas rápidas">✎</button></div>`;
}
function histHtml(sid) {
  const h = histCache.get(sid);
  if (!histOpen.has(sid)) return "";
  if (!h) return '<p class="note">Carregando…</p>';
  const past = h.slice(0, -2);  // o turno anterior e o atual já aparecem abaixo
  if (!past.length) return '<p class="note">Nenhum turno mais antigo nesta sessão.</p>';
  // Uma linha por turno (quando e o começo do pedido); o clique abre a resposta daquele turno.
  return `<div class="histlist">${past.map((t, i) => {
    const key = sid + ":" + (t.prompt_ts || i);
    const snippet = plain(t.prompt).slice(0, 140) + (plain(t.prompt).length > 140 ? "…" : "");
    return `<details class="turnh" data-turn="${esc(key)}" ${histTurnOpen.has(key) ? "open" : ""}><summary><span class="when">${t.prompt_ts ? stamp(t.prompt_ts) : ""}</span><span class="hp">${esc(snippet)}</span></summary>
      <div class="hbody">${plain(t.prompt).length > 140 ? `<div class="pq">${md(t.prompt)}</div>` : ""}<div class="md">${t.answer ? md(t.answer) : '<p class="note">(sem resposta de texto)</p>'}</div></div></details>`;
  }).join("")}</div>`;
}
async function loadHistory(sid) {
  try { const r = await api("/api/sessions/" + encodeURIComponent(sid) + "/history"); histCache.set(sid, r.turns || []); }
  catch (e) { histCache.set(sid, []); }
  if (sid === sel) { const keep = $("card").scrollTop; renderCard(); $("card").scrollTop = keep; }
}

// --- avisos ---------------------------------------------------------------------------------------
const attentive = () => document.visibilityState === "visible" && document.hasFocus();
function notifyEnter(s) {
  if (s.parked || attentive()) return;
  startBlink();  // o título pisca mesmo com as notificações desligadas ou bloqueadas
  if (!notifyOn) return;
  try {
    const n = new Notification("Pódio: " + (s.title || "sessão"), {body: (KIND[s.state] || "") + " · " + plain(s.where || "").slice(0, 140),
                                                                    tag: s.session_id, renotify: true});
    n.onclick = () => { window.focus(); select(s.session_id); n.close(); };
  } catch (e) { /* navegador sem suporte */ }
}
function startBlink() {
  if (blinkTimer || attentive()) return;
  let on = false;
  blinkTimer = setInterval(() => { on = !on; document.title = (on ? "● " : "") + titleBase(); }, 1000);
}
function stopBlink() { if (blinkTimer) { clearInterval(blinkTimer); blinkTimer = null; } document.title = titleBase(); }
function titleBase() { const n = actionable().length + (esteiraNeedsYou() ? 1 : 0); return (n ? `(${n}) ` : "") + "Pódio" + ($("repo").textContent ? " " + $("repo").textContent : ""); }
function renderNotifyBtn() {
  const b = $("notifybtn"); if (!b) return;
  if (!("Notification" in window)) { b.hidden = true; return; }
  b.textContent = notifyOn ? "Avisos ligados" : "Ativar avisos";
  b.classList.toggle("on", notifyOn);
}
document.addEventListener("visibilitychange", () => { if (attentive()) stopBlink(); });
window.addEventListener("focus", stopBlink);

async function onAction(kind, el) {
  const c = cards.get(sel); if (!c) return;
  const base = "/api/sessions/" + encodeURIComponent(c.session_id), box = $("reply");
  if (kind === "send" || kind === "sendnext") {
    const typed = box.value.trim();
    if (!typed && !(attachments.get(c.session_id) || []).length) { box.focus(); return; }
    let msg;
    try { msg = await fitForSend(withImages(c.session_id, typed)); } catch (e) { toast("Não consegui guardar a mensagem longa: " + e.message, true); return; }
    if (await sendText(c, msg, true) && kind === "sendnext") nextInQueue(c.session_id);
  }
  if (kind === "end") {
    if (confirmEnd !== c.session_id) { confirmEnd = c.session_id; renderCard(); setTimeout(() => { if (confirmEnd === c.session_id) { confirmEnd = null; renderCard(); } }, 5000); return; }
    confirmEnd = null; act(base + "/end", {}, "Encerrando (/exit)…");
  }
  if (kind === "restart") {
    const k = "restart:" + c.session_id;
    if (confirmEnd !== k) { confirmEnd = k; renderCard(); setTimeout(() => { if (confirmEnd === k) { confirmEnd = null; renderCard(); } }, 5000); return; }
    confirmEnd = null; act(base + "/restart", {}, "Reiniciando: /exit e --resume…");
  }
  if (kind === "kill") {
    if (confirmEnd !== "kill:" + c.session_id) { confirmEnd = "kill:" + c.session_id; loadPane(); return; }
    confirmEnd = null; act(base + "/end", {kill: true}, "tmux encerrado");
  }
  if (kind === "panerefresh") loadPane();
  if (kind === "next") { nextInQueue(c.session_id, false); return; }
  if (kind === "takeover") {
    if (confirmEnd !== "take:" + c.session_id) { confirmEnd = "take:" + c.session_id; renderCard(); setTimeout(() => { if (confirmEnd === "take:" + c.session_id) { confirmEnd = null; renderCard(); } }, 6000); return; }
    confirmEnd = null; renderCard(); toast("Fechando no terminal e reabrindo aqui…");
    try {
      const r = await api(base + "/takeover", {method: "POST", body: "{}"});
      pendingSlot = r.slot; notice("Sessão trazida para o Pódio como " + r.slot + ". Ela aparece em instantes.");
    } catch (e) { toast(e.message, true); }
  }
  if (kind === "park") act(base + "/park", {parked: !c.parked}, c.parked ? "De volta à fila" : "Estacionada: fora da fila até você interagir");
  if (kind === "quick") sendText(c, el.dataset.text, false);
  if (kind === "quickedit") { quickEdit = !quickEdit; renderCard(); }
  if (kind === "quicksave") {
    const items = ($("quicktext").value || "").split("\n").map(x => x.trim()).filter(Boolean);
    try { const r = await api("/api/quick", {method: "POST", body: JSON.stringify({items})}); quickItems = r.items; quickEdit = false; renderCard(); toast("Respostas rápidas salvas"); }
    catch (e) { toast(e.message, true); }
  }
  if (kind === "esc") act(base + "/interrupt", {}, "Esc enviado");
  if (kind === "allow") act(base + "/permission", {decision: "allow"}, "Aprovado");
  if (kind === "deny") act(base + "/permission", {decision: "deny"}, "Negado");
  if (kind === "denyi") {
    const text = (box && box.value.trim()) || "";
    if (!text) { box.placeholder = "Escreva a instrução e clique de novo em Negar e instruir"; box.focus(); return; }
    if (await act(base + "/permission", {decision: "deny", message: text}, "Negado; a instrução vai em seguida")) { box.value = ""; drafts.delete(c.session_id); }
  }
  if (kind === "reopen") act(base + "/reopen", {}, "Reabrindo…");
  if (kind === "askmenu") { askMenu = !askMenu; renderCard(); return; }
  if (kind === "askmestra") {
    const mode = el.dataset.mode, note = box ? box.value.trim() : "";
    if (await act(base + "/askmestra", {mode, note}, `Pedido à Mestra: ${(ASK_ITEMS.find(x => x[0] === mode) || [, mode])[1].toLowerCase()}`)) {
      if (box) { box.value = ""; drafts.delete(c.session_id); }
      askMenu = false; renderCard();
    }
  }
  if (kind === "answermulti") {
    const qs = (((c.pending || {}).tool_input) || {}).questions || [], answers = collectMulti(qs);
    const miss = answers.findIndex(a => !a || (a.options && !a.options.length) || (a.text !== undefined && !a.text));
    if (miss >= 0) { toast(`Falta responder "${qs[miss].header || qs[miss].question}".`, true); return; }
    act(base + "/answer", {answers}, "Respostas enviadas");
  }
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

// --- teclas da caixa de resposta (função pura; testada em node) --------------------------------
// Enter envia; Shift+Enter quebra a linha; Ctrl/⌘+Enter também envia; Ctrl/⌘+Shift+Enter envia e vai
// para a próxima. Com a lista de comandos aberta, Enter e Tab escolhem o comando. Durante a composição
// de acento (IME), nada é interceptado.
function keyIntent(e, acOpen) {
  if (e.isComposing || e.keyCode === 229) return null;
  const mod = e.ctrlKey || e.metaKey;
  if (acOpen && (e.key === "Tab" || (e.key === "Enter" && !mod && !e.shiftKey))) return "ac-accept";
  if (e.key !== "Enter") return null;
  if (mod && e.shiftKey) return "sendnext";
  if (e.shiftKey) return null;
  return "send";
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
document.addEventListener("click", async e => {
  const st = e.target.closest(".strip"); if (st) { select(st.dataset.id); return; }
  if (e.target.closest("#back")) { document.body.classList.remove("open"); if (newFormOpen) { newFormOpen = false; renderCard(); } return; }
  const a = e.target.closest("[data-ac]"); if (a) { acAccept(+a.dataset.ac); return; }
  const cp = e.target.closest("[data-copy]"); if (cp) { copyFrom(cp); return; }
  const pb = e.target.closest("[data-prop]");
  if (pb) {
    pb.disabled = true;
    try { const r = await api(`/api/propostas/${encodeURIComponent(pb.dataset.id)}/${pb.dataset.prop}`, {method: "POST", body: "{}"});
          notice(pb.dataset.prop === "open" ? `Sessão ${(r.session || {}).slot || ""} aberta com o /engineer:start.` : "Proposta dispensada."); }
    catch (err) { notice(err.message); } finally { pb.disabled = false; }
    return;
  }
  const cb = e.target.closest("[data-cad]");
  if (cb) {
    const what = cb.dataset.cad, id = cb.dataset.id;
    if (what === "editopen") { cadEdit = id; renderCard(); return; }
    if (what === "cancel") { cadEdit = null; renderCard(); return; }
    const text = what === "edit" ? (($("cad-" + id) || {}).value || "") : undefined;
    cb.disabled = true;
    try { await api("/api/caderno/decide", {method: "POST", body: JSON.stringify({id, what, text})});
          cadernoView = (await api("/api/caderno")).caderno || []; cadEdit = null; renderCard();
          notice({approve: "Lição aprovada: já vale para a Mestra e as ajudantes.", edit: "Lição editada e aprovada.",
                  discard: "Lição descartada.", retire: "Lição aposentada."}[what]); }
    catch (err) { notice(err.message); } finally { cb.disabled = false; }
    return;
  }
  const ar = e.target.closest("[data-advisory-rm]");
  if (ar) {
    ar.disabled = true;
    try { await api("/api/esteira/advisory", {method: "POST", body: JSON.stringify({name: ar.dataset.advisoryRm, remove: true})});
          const r = await api("/api/esteira"); advisoryView = r.advisory || {}; renderCard(); notice(`O check ${ar.dataset.advisoryRm} volta a barrar a esteira.`); }
    catch (err) { notice(err.message); } finally { ar.disabled = false; }
    return;
  }
  const dg = e.target.closest("[data-deleg]");
  if (dg) {
    const what = dg.dataset.deleg;
    if (what === "open" || what === "close") { delegForm = what === "open"; renderCard(); return; }
    const all = what === "all";
    const sids = all ? [] : [...document.querySelectorAll("[data-dg]")].filter(x => x.checked).map(x => x.dataset.dg);
    if (!all && !sids.length) { notice("Marque ao menos uma task."); return; }
    dg.disabled = true;
    try { await api("/api/esteira/delegate", {method: "POST", body: JSON.stringify(all ? {all: true, forever: true} : {sids})});
          const r = await api("/api/esteira"); delegView = r.delegation; delegForm = false; renderCard();
          notice(all ? "Todos os merges delegados à Mestra, sem prazo. Revogue quando quiser." : `Merges delegados à Mestra até 23:59 (${sids.length} ${sids.length === 1 ? "task" : "tasks"}).`); }
    catch (err) { notice(err.message); } finally { dg.disabled = false; }
    return;
  }
  const mg = e.target.closest("[data-mqgo]");
  if (mg) { e.preventDefault(); mqStep.set(sel, +mg.dataset.mqgo); renderCard(); return; }
  const eb = e.target.closest("[data-esteira]");
  if (eb) {
    eb.disabled = true;
    try { await api("/api/esteira/" + eb.dataset.esteira, {method: "POST", body: "{}"});
          const r = await api("/api/esteira"); esteiraView = r.esteira; delegView = r.delegation; checkNeeds(); renderRack(); renderCard();
          notice({approve: "Lote aprovado: a esteira começou.", revoke: "Delegação revogada: os lotes voltam para você aprovar."}[eb.dataset.esteira] || "Lote encerrado."); }
    catch (err) { notice(err.message); } finally { eb.disabled = false; }
    return;
  }
  const eo = e.target.closest("[data-esc]"); if (eo) { eo.disabled = true; await pickEscalation(eo.dataset.esc, eo.dataset.escI); return; }
  const op = e.target.closest("[data-open]"); if (op) { e.preventDefault(); select(op.dataset.open); return; }
  const mb = e.target.closest("[data-mestra]");
  if (mb) {
    const what = mb.dataset.mestra; mb.disabled = true;
    try {
      if (what === "say") {
        const box = $("mestramsg"), text = (box && box.value.trim()) || "", m = mestraLive();
        if (!text || !m) { if (box) box.focus(); return; }
        await api(`/api/sessions/${encodeURIComponent(m.session_id)}/reply`, {method: "POST", body: JSON.stringify({text})});
        box.value = ""; notice("Enviado à Mestra.");
      } else if (what === "start") { await api("/api/mestra/start", {method: "POST", body: "{}"}); notice("Abrindo a Mestra: ela começa olhando a fila."); }
      else { mestraView = await api("/api/mestra", {method: "POST", body: JSON.stringify({paused: what === "pause"})}); renderRack(); }
    } catch (err) { notice(err.message); } finally { mb.disabled = false; }
    return;
  }
  const gr = e.target.closest("[data-grp]"); if (gr) { ui.closed[gr.dataset.grp] = !ui.closed[gr.dataset.grp]; saveUi(); renderRack(); return; }
  if (e.target.closest("#rackmin")) { ui.rackMin = !ui.rackMin; saveUi(); renderRack(); return; }
  const vw = e.target.closest("[data-view]"); if (vw) { const k = vw.dataset.view === "group" ? "groupKind" : "compact"; ui[k] = !ui[k]; saveUi(); renderRack(); return; }
  const rt = e.target.closest("[data-retry]"); if (rt) { $("card").innerHTML = '<div class="empty">Carregando…</div>'; loadCard(rt.dataset.retry); return; }
  const rm = e.target.closest("[data-rm]"); if (rm) { const l = attachments.get(sel) || []; const [x] = l.splice(+rm.dataset.rm, 1); if (x && x.url) URL.revokeObjectURL(x.url);
    if (x && x.kind === "text") { const box = $("reply"); if (box) { box.value = box.value.replace(`[texto colado ${x.n}]`, ""); drafts.set(sel, box.value); } }
    renderCard(); return; }
  const o = e.target.closest("[data-opt]"); if (o) { onAction("opt", o); return; }
  const b = e.target.closest("[data-act]"); if (b) onAction(b.dataset.act, b);
});
document.addEventListener("paste", e => {
  if (e.target.id !== "reply") return;
  const files = [...(e.clipboardData?.items || [])].filter(i => i.kind === "file" && i.type.startsWith("image/")).map(i => i.getAsFile()).filter(Boolean);
  if (files.length) { e.preventDefault(); addImages(files); return; }
  const text = e.clipboardData?.getData("text/plain") || "";
  if (text.length >= PASTE_MIN_CHARS || lineCount(text) >= PASTE_MIN_LINES) { e.preventDefault(); addPastedText(e.target, text); }
});
document.addEventListener("keydown", e => {
  const gr = e.target.closest && e.target.closest("[data-grp]");
  if (gr && (e.key === "Enter" || e.key === " ")) { e.preventDefault(); gr.click(); }
});
document.addEventListener("keydown", e => {
  if (e.target.id === "mestramsg" && e.key === "Enter" && !e.shiftKey && !e.isComposing) { e.preventDefault(); document.querySelector('[data-mestra="say"]')?.click(); }
});
document.addEventListener("dragover", e => { if (e.target.id === "reply") e.preventDefault(); });
document.addEventListener("drop", e => {
  if (e.target.id !== "reply") return;
  const files = [...(e.dataTransfer?.files || [])].filter(f => f.type.startsWith("image/"));
  if (files.length) { e.preventDefault(); addImages(files); }
});
document.addEventListener("input", e => {
  if (e.target.dataset && e.target.dataset.mqt !== undefined) { const r = $(`mq-${e.target.dataset.mqt}-o`); if (r) r.checked = true; }
});
// escolha única numa pergunta em passos: marcar a opção já leva ao passo seguinte (como o menu do terminal)
document.addEventListener("change", e => {
  if (e.target.dataset && e.target.dataset.mqauto) { const qi = +e.target.dataset.mq; setTimeout(() => { mqStep.set(sel, qi + 1); renderCard(); }, 150); }
  else if (e.target.dataset && e.target.dataset.mq !== undefined) renderCard();  // atualiza ☐/☒ nas abas
});
document.addEventListener("input", e => { if (e.target.id === "reply") { drafts.set(sel, e.target.value); acIdx = 0; acUpdate(); } });
document.addEventListener("keyup", e => { if (e.target.id === "reply" && ["ArrowLeft", "ArrowRight", "Home", "End"].includes(e.key)) acUpdate(); });
document.addEventListener("keydown", e => {
  const box = $("reply"), acOpen = $("ac") && !$("ac").hidden && acItems.length;
  if (e.target === box && acOpen) {
    if (e.key === "ArrowDown" || e.key === "ArrowUp") { e.preventDefault(); acIdx = (acIdx + (e.key === "ArrowDown" ? 1 : -1) + acItems.length) % acItems.length; acUpdate(); return; }
    if (keyIntent(e, true) === "ac-accept") { e.preventDefault(); acAccept(acIdx); return; }
    if (e.key === "Escape") { e.preventDefault(); $("ac").hidden = true; acItems = []; return; }
  }
  if (e.target === box) { const k = keyIntent(e, false); if (k === "send" || k === "sendnext") { e.preventDefault(); onAction(k); return; } }
  if (e.altKey && e.key === "ArrowDown") { e.preventDefault(); nextInQueue(sel, false); }
  const typing = e.target.closest && e.target.closest("input, textarea, [contenteditable]");
  if (!typing && !e.ctrlKey && !e.metaKey && !e.altKey && (e.key === "j" || e.key === "k")) {
    const strips = [...document.querySelectorAll("#racklist .strip")];
    if (!strips.length) return;
    const i = strips.findIndex(x => x.dataset.id === sel);
    const n = i < 0 ? 0 : Math.max(0, Math.min(strips.length - 1, i + (e.key === "j" ? 1 : -1)));
    e.preventDefault(); select(strips[n].dataset.id, false); strips[n].scrollIntoView({block: "nearest"});
  }
  if (e.target.id === "quicktext" && e.key === "Escape") { quickEdit = false; renderCard(); }
});
$("homebtn").addEventListener("click", () => { sel = null; newFormOpen = false; document.body.classList.remove("open"); renderRack(); renderCard(); });
$("newbtn").addEventListener("click", () => {
  sel = null; newFormOpen = false; document.body.classList.add("open"); renderRack(); newFormOpen = true;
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
let pageBuild = null;
function checkBuild(build) {
  if (!build) return;
  if (pageBuild === null) { pageBuild = build; return; }
  if (build === pageBuild) return;
  const box = $("reply"), typing = (box && box.value.trim()) || document.getElementById("quicktext");
  if (!typing) { location.reload(); return; }
  notice("O Pódio foi atualizado. Recarregue a página quando terminar de escrever (F5).", 15000);
}
// --- saúde da máquina -----------------------------------------------------------------------------
let lastHealthLevel = 0, memBySid = {};
const MEM_WARN = 2, MEM_CRIT = 3.5;
const gbText = g => (g >= 10 ? Math.round(g) : g.toFixed(1)).toString().replace(".", ",") + " GB";
function memBadge(sid) {
  const m = memBySid[sid]; if (!m) return "";
  const lv = m.gb >= MEM_CRIT ? 2 : m.gb >= MEM_WARN ? 1 : 0;
  return `<span class="mem lv${lv}" title="Memória dos processos da sessão (sem o cache de arquivos${m.cache_gb ? ", mais " + gbText(m.cache_gb) + " de cache que o sistema libera sozinho" : ""})${m.top ? `; o maior: ${esc(m.top.comm)} ${gbText(m.top.gb)}` : ""}">${gbText(m.gb)}</span>`;
}
function renderHealth(h) {
  const el = $("health"); if (!h) { el.hidden = true; return; }
  const parts = [];
  if (h.mem_pct != null) parts.push(`memória ${Math.round(h.mem_pct)}%`);
  if (h.slice_gb != null && h.slice_high_gb) parts.push(`sessões ${h.slice_gb}/${h.slice_high_gb} GB`);
  if (h.load1 != null) parts.push(`carga ${h.load1.toFixed(1)}`);
  el.textContent = "Máquina: " + parts.join(" · ");
  el.className = "health lv" + h.level;
  const why = [];
  if (h.levels.mem) why.push(`WSL usando ${h.mem_used_gb} de ${h.mem_total_gb} GB (o Windows fica sem fôlego e pode congelar a VM)`);
  if (h.levels.slice) why.push(`sessões do Claude perto do teto de memória (${h.slice_gb}/${h.slice_high_gb} GB)`);
  if (h.levels.load) why.push(`carga ${h.load1} em ${h.cpus} CPUs`);
  if (h.levels.psi) why.push(`pressão de memória do kernel ${h.psi_avg10}%`);
  if (h.levels.inotify) why.push(`vigias de arquivo ${h.inotify}/${h.inotify_limit}`);
  el.title = why.length ? why.join("\n") : `memória ${h.mem_used_gb}/${h.mem_total_gb} GB · pressão ${h.psi_avg10 ?? "?"}% · vigias de arquivo ${h.inotify ?? "?"}/${h.inotify_limit ?? "?"}`;
  el.hidden = false;
  if (h.level === 2 && lastHealthLevel < 2) notice("Máquina no aperto: " + why.join("; ") + ". Considere estacionar ou encerrar sessões pesadas.", 15000);
  lastHealthLevel = h.level;
}
function memChip(sid) {
  const m = memBySid[sid];
  if (!m) return '<span id="memchip"></span>';
  return `<span id="memchip" class="chip ${m.gb >= MEM_CRIT ? "memhot" : m.gb >= MEM_WARN ? "memwarm" : ""}"><i>memória</i> ${gbText(m.gb)}${m.top ? ` · maior: ${esc(m.top.comm)} ${gbText(m.top.gb)}` : ""}${m.cache_gb >= 0.1 ? ` · +${gbText(m.cache_gb)} de cache` : ""}</span>`;
}
function applySnapshot(snap) {
  checkBuild(snap.build);
  memBySid = snap.mem || {};
  if (snap.mestra) mestraView = snap.mestra;
  esteiraView = snap.esteira || null;
  delegView = snap.delegation || null;
  advisoryView = snap.advisory || {};
  cadernoView = snap.caderno || [];
  renderHealth(snap.health);
  sessions.clear(); for (const s of snap.sessions) sessions.set(s.session_id, s);
  checkNeeds();
  $("repo").textContent = "· " + snap.repo;
  if (sel && !sessions.has(sel)) sel = null;
  if (wanted && sessions.has(wanted)) { sel = wanted; wanted = null; }
  // A casa é a tela da Mestra (D12): ao abrir, nenhuma sessão vem selecionada.
  renderRack(); renderCard(); if (sel) loadCard(sel);
}
function connect() {
  if (snapshotOnly && token) {  // modo retrato: um retrato pela API, sem conexão ao vivo (capturas de tela)
    api("/api/sessions").then(snap => {
      $("live").className = "live"; applySnapshot(snap);
      // &hist=1 abre os turnos antigos sozinho (verificação do laço de redesenho em captura de tela)
      if (autoHist) {  // lido no início: o fragmento é apagado da barra logo depois (leva o token)
        let tries = 0;
        const tryOpen = () => { const d = document.querySelector("details[data-hist]"); if (d) d.open = true; else if (++tries < 20) setTimeout(tryOpen, 200); };
        setTimeout(tryOpen, 200);
      }
    }).catch(e => fatal(e.message));
    return;
  }
  if (!token) { fatal("Abra o Pódio pelo link com o token que o servidor mostrou (ou pelo atalho)."); return; }
  const es = new EventSource("/api/events?t=" + encodeURIComponent(token));
  es.addEventListener("snapshot", ev => { $("live").textContent = "ao vivo"; $("live").className = "live"; applySnapshot(JSON.parse(ev.data)); });
  es.addEventListener("session", ev => {
    const msg = JSON.parse(ev.data); checkBuild(msg.build);
    const s = msg.session, prev = sessions.get(s.session_id); sessions.set(s.session_id, s);
    checkNeeds();
    if (s.session_id === sel && s.state === "waiting_reply" && prev && prev.state !== "waiting_reply") histCache.delete(s.session_id);
    if (pendingSlot && s.slot === pendingSlot && s.state !== "ended") { pendingSlot = null; select(s.session_id); return; }
    renderRack();
    if (!sel && isMestra(s)) loadCard(s.session_id);  // a tela inicial mostra a última resposta dela
    if (s.session_id === sel) loadCard(sel);
  });
  es.addEventListener("caderno", ev => { cadernoView = JSON.parse(ev.data).caderno || []; if (!sel) renderCard(); });
  es.addEventListener("esteira", ev => { const d = JSON.parse(ev.data); esteiraView = d.esteira || null; delegView = d.delegation || null; advisoryView = d.advisory || {}; checkNeeds(); renderRack(); if (!sel) renderCard(); });
  es.addEventListener("mestra", ev => { mestraView = JSON.parse(ev.data).mestra || mestraView; checkNeeds(); renderRack(); renderCard(); });
  es.addEventListener("health", ev => {
    const d = JSON.parse(ev.data); renderHealth(d.health);
    if (d.mem) { memBySid = d.mem; renderRack(); const chip = $("memchip"); if (chip && sel) chip.outerHTML = memChip(sel); }
  });
  es.onerror = () => { $("live").textContent = "reconectando…"; $("live").className = "live off"; };
}
api("/api/commands").then(r => { commands = r.commands || []; }).catch(() => {});
api("/api/quick").then(r => { quickItems = r.items || []; if (sel) renderCard(); }).catch(() => {});
renderNotifyBtn();
$("notifybtn").addEventListener("click", async () => {
  if (notifyOn) { notifyOn = false; }
  else {
    try { notifyOn = (await Notification.requestPermission()) === "granted"; } catch (e) { notifyOn = false; }
    if (!notifyOn) alertNote("O navegador bloqueou os avisos. Libere nas permissões do site (ícone ao lado do endereço).");
  }
  try { localStorage.setItem("podium-notify", notifyOn ? "1" : "0"); } catch (e) { /* sem localStorage */ }
  renderNotifyBtn();
});
function alertNote(msg) { notice(msg, 7000); }
let noticeTimer = null;
function notice(msg, ms = 4500) {
  const n = $("notice"); n.textContent = msg; n.hidden = false;
  clearTimeout(noticeTimer); noticeTimer = setTimeout(() => { n.hidden = true; }, ms);
}
// clique: nada de redesenho entre pointerdown e pointerup (ver renderCard)
document.addEventListener("pointerdown", e => { if ($("card").contains(e.target)) pointerHeld = true; }, true);
const releasePointer = () => { if (!pointerHeld) return; pointerHeld = false; if (renderPending) { renderPending = false; setTimeout(renderCard, 0); } };
document.addEventListener("pointerup", releasePointer, true);
document.addEventListener("pointercancel", releasePointer, true);
if (/(?:^#|&)autoteste=1/.test(autotesteHash)) {
  window.__podium = {escteste: /(?:^#|&)escteste=1/.test(autotesteHash), renderCard, renderRack, applySnapshot, select, onAction, keyIntent, actionable, fitForSend, attachments, sessions, state: () => ({sel, newFormOpen, pointerHeld, renders, faviconN})};
  const sc = document.createElement("script"); sc.src = "/static/selftest.js"; document.body.appendChild(sc);
}
document.addEventListener("toggle", e => {
  const d = e.target; if (!d.matches) return;
  if (d.matches("details[data-turn]")) { if (d.open) histTurnOpen.add(d.dataset.turn); else histTurnOpen.delete(d.dataset.turn); return; }
  if (!d.matches("details[data-hist]")) return;
  const sid = d.dataset.hist;
  // O redesenho cria o <details> já aberto e o navegador dispara "toggle" de novo: se o estado já
  // bate, é eco do redesenho. Responder a ele com outro redesenho travava a página num laço.
  if (d.open === histOpen.has(sid)) return;
  if (d.open) {
    histOpen.add(sid);
    if (!histCache.has(sid)) loadHistory(sid);
    else { const keep = $("card").scrollTop; renderCard(); $("card").scrollTop = keep; }
  } else histOpen.delete(sid);
}, true);
setInterval(() => { checkNeeds(); renderRack(); if (sel && cards.get(sel) && document.activeElement?.id !== "reply") renderCard(); }, 30000);
connect();
}
