// scene.js: the 2D (SVG) viewer of a scene.v1 projection (SAC-1154). Read only: it only GETs /api/scene and /api/state.
// One state function feeds everything: the adapter resolves each actor to {state, sentence, attention, visual}, and the
// figure, the tooltip, the side panel, the screen-reader label and the «Sua vez» list all read that same object.
(() => {
  'use strict';
  const NS = 'http://www.w3.org/2000/svg';
  const $ = id => document.getElementById(id);
  const RAMP = ['#F2A65A', '#F08A7E', '#EF6F9B', '#D46BD8', '#A77BF3', '#6E8CF7', '#4FB3E8', '#3CC7B5', '#5AD177'];
  const STW = 170, STH = 172, GAP = 14, ROOMH = 222, PAD = 20;
  const LATE_MS = 60000;            // the server did not answer for a minute: the dot turns amber
  let scene = null, state = null, rev = '', lastOk = 0, timer = 0, focused = null;
  const prevState = new Map();

  const el = (tag, attrs = {}, parent) => {
    const n = document.createElementNS(NS, tag);
    for (const [k, v] of Object.entries(attrs)) n.setAttribute(k, v);
    if (parent) parent.appendChild(n);
    return n;
  };
  const fmtTime = iso => { const d = iso ? new Date(iso) : null; return d && !isNaN(d) ? d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }) : '—'; };

  async function getJSON(url) {
    const r = await fetch(url, { cache: 'no-store' });
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    return r.json();
  }

  // ── layout: rooms are bands, stations are numbered tiles in order, actors stand inside their station ──
  function stationIndex() {
    const list = [];
    (scene.rooms || []).forEach((room, ri) => (room.stations || []).forEach((st, si) => list.push({ room, st, ri, si, key: `${room.id}/${st.id}` })));
    return list;
  }

  function drawFloor() {
    const svg = $('floor');
    svg.replaceChildren();
    const stations = stationIndex();
    const cols = Math.max(1, ...(scene.rooms || []).map(r => (r.stations || []).length));
    const w = PAD * 2 + cols * STW + (cols - 1) * GAP, h = PAD + (scene.rooms || []).length * ROOMH;
    svg.setAttribute('viewBox', `0 0 ${w} ${h}`);
    let n = 0;
    (scene.rooms || []).forEach((room, ri) => {
      const y0 = PAD + ri * ROOMH;
      el('text', { x: PAD, y: y0 + 14, class: 'room-title' }, svg).textContent = room.title;
      (room.stations || []).forEach((st, si) => {
        n += 1;
        const x = PAD + si * (STW + GAP), y = y0 + 24;
        const g = el('g', { class: 'station', 'data-key': `${room.id}/${st.id}`, 'data-num': String(n) }, svg);
        // the station color is identity, not state: a tint plus a border, so the state colors are what stands out
        const sc = st.color || RAMP[(n - 1) % RAMP.length];
        el('rect', { x, y, width: STW, height: STH, rx: 16, class: 'station-rect', fill: sc, 'fill-opacity': '.12', stroke: sc, 'stroke-opacity': '.85' }, g);
        el('text', { x: x + 12, y: y + 28, class: 'station-num' }, g).textContent = String(n).padStart(2, '0');
        el('text', { x: x + 12, y: y + 50, class: 'station-title' }, g).textContent = st.title;
      });
    });
    const byStation = new Map();
    for (const a of scene.actors || []) {
      const list = byStation.get(a.station) || [];
      list.push(a); byStation.set(a.station, list);
    }
    for (const s of stations) {
      const g = svg.querySelector(`.station[data-key="${CSS.escape(s.key)}"]`);
      const x = PAD + s.si * (STW + GAP), y = PAD + s.ri * ROOMH + 24;
      const here = byStation.get(s.key) || [];
      here.forEach((a, i) => {
        // actors spread evenly across the tile, so the centered label never leaves it
        const ax = x + (STW * (i + 1)) / (here.length + 1);
        const ag = el('g', { class: 'actor', tabindex: '0', role: 'button', 'data-actor': a.id,
          transform: `translate(${ax}, ${y + 96})` }, g);
        ag.addEventListener('click', () => openPanel(a.id));
        ag.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); openPanel(a.id); } });
        ag.addEventListener('pointermove', e => showTip(e, a.id));
        ag.addEventListener('pointerleave', hideTip);
        ag.addEventListener('focus', () => showTipAt(ag, a.id));
        ag.addEventListener('blur', hideTip);
      });
    }
  }

  // ── a figure per pose: work (bench, tool moving), wave (front, arm up), rest (head bowed), away (dashed),
  //    blocked (stop mark), pass (check), fail (blinking ring). Color and badge come from the state. ──
  function drawActor(ag, a) {
    ag.replaceChildren();
    const v = a.visual || {}, pose = v.pose || 'away', color = v.color || '#5A5F66';
    ag.setAttribute('class', `actor pose-${pose}`);
    ag.setAttribute('aria-label', `${a.title}: ${a.sentence}`);
    el('title', {}, ag).textContent = `${a.title}: ${a.sentence}`;
    const dash = pose === 'away' ? '4 3' : 'none';
    const bow = pose === 'rest' ? 6 : 0;
    el('circle', { class: 'halo', cx: 0, cy: -8, r: 22, fill: 'none', stroke: color, 'stroke-opacity': '.8', 'stroke-dasharray': dash }, ag);
    el('circle', { cx: 0, cy: -22 + bow, r: 7, fill: color, 'stroke-dasharray': dash }, ag);
    el('rect', { x: -7, y: -14 + bow, width: 14, height: 18, rx: 5, fill: color }, ag);
    if (pose === 'work') el('rect', { class: 'tool', x: 7, y: -12, width: 12, height: 3, rx: 1.5, fill: '#fff' }, ag);
    if (pose === 'wave') el('line', { class: 'arm', x1: 7, y1: -10, x2: 16, y2: -26, stroke: color, 'stroke-width': 3, 'stroke-linecap': 'round' }, ag);
    if (pose === 'blocked') el('path', { d: 'M12 -30 h10 v10 h-10 z', fill: '#d4a72c' }, ag);
    if (pose === 'pass') el('path', { d: 'M10 -28 l4 4 l8 -9', fill: 'none', stroke: '#30d158', 'stroke-width': 3 }, ag);
    if (pose === 'fail') el('text', { x: 14, y: -20, fill: '#ff453a', 'font-size': 16, 'font-weight': 700 }, ag).textContent = '!';
    if (v.badge === 'attention' || a.attention) el('rect', { x: -14, y: 8, width: 28, height: 8, rx: 4, fill: '#30d158' }, ag);
    el('text', { x: 0, y: 30, 'text-anchor': 'middle', class: 'actor-label' }, ag).textContent = a.title;
    // the state in words, under the name: the same sentence the panel and the tooltip read (one state function)
    const st = el('text', { x: 0, y: 45, 'text-anchor': 'middle', class: 'actor-state', fill: color }, ag);
    wrap(a.sentence || '', 24, 2).forEach((line, i) => { const t = el('tspan', { x: 0, dy: i ? 13 : 0 }, st); t.textContent = line; });
  }

  // word wrap for SVG text: at most `max` lines of about `width` characters, the last one with an ellipsis
  function wrap(text, width, max) {
    const lines = []; let cur = '';
    for (const w of text.split(/\s+/).filter(Boolean)) {
      if (!cur) cur = w; else if ((cur + ' ' + w).length <= width) cur += ' ' + w; else { lines.push(cur); cur = w; }
    }
    if (cur) lines.push(cur);
    if (lines.length > max) { lines.length = max; lines[max - 1] = lines[max - 1].replace(/.?$/, '…'); }
    return lines;
  }

  function render() {
    if (!scene || !state) return;
    const actors = new Map((state.actors || []).map(a => [a.id, a]));
    for (const ag of document.querySelectorAll('.actor')) {
      const a = actors.get(ag.dataset.actor);
      if (!a) continue;
      drawActor(ag, a);
      const was = prevState.get(a.id);
      if (was && was !== a.state && (scene.transitions || []).some(t => t.from === was && t.to === a.state && t.cue !== 'none')) {
        ag.classList.add('flash'); setTimeout(() => ag.classList.remove('flash'), 1300);
      }
      prevState.set(a.id, a.state);
    }
    // «Sua vez»: the count and the list of actors whose state asks for attention
    const mine = (state.actors || []).filter(a => a.attention);
    $('yourmove').classList.toggle('has', mine.length > 0);
    $('yourmove-n').textContent = String(mine.length);
    const ul = $('movelist'); ul.replaceChildren();
    for (const a of mine) {
      const li = document.createElement('li'), b = document.createElement('button');
      b.type = 'button'; b.textContent = `${a.title}: ${a.sentence}`; b.addEventListener('click', () => openPanel(a.id));
      li.appendChild(b); ul.appendChild(li);
    }
    renderLive();
    if (!$('panel').hidden && $('panel').dataset.actor) openPanel($('panel').dataset.actor);
  }

  // the live dot speaks only of the SOURCE (fresh, late, partial, refused, not measured): an actor in alarm says so
  // itself, on the floor. Mixing both made a red dot next to an amber «late» sentence (seen in the browser).
  function renderLive() {
    const live = $('live'), t = $('live-text');
    const src = Object.values((scene && scene.sources) || {})[0] || { title: 'fonte' };
    let cls = state ? state.status : 'unmeasured', text;
    if (Date.now() - lastOk > LATE_MS && lastOk) { cls = 'late'; text = `O servidor da cena não responde há mais de 1 min (último: ${fmtTime(new Date(lastOk).toISOString())})`; }
    else if (cls === 'measured') text = `Ao vivo · ${src.title} às ${fmtTime(state.at)}`;
    else if (cls === 'stale') text = `Atrasada: ${src.title} das ${fmtTime(state.at)}; ${state.reason}`;
    else if (cls === 'degraded') text = `Parcial: ${src.title} das ${fmtTime(state.at)}; ${state.reason}`;
    else if (cls === 'refused') text = `Recusado: ${state.reason}`;
    else text = `Não medido: ${state ? state.reason : 'sem resposta'}`;
    live.className = `live ${cls}`;
    // old data must not look fresh: the figures fade while the dot is not green
    $('floor').classList.toggle('old', cls !== 'measured');
    // the «Sua vez» count is old too: it stays readable but stops looking like a fresh green call (seen in the browser, SAC-1211)
    $('yourmove').classList.toggle('old', cls !== 'measured');
    t.textContent = text;
  }

  function factsOf(a) {
    const f = [['Estado', a.sentence], ['Classe medida', a.class || '—'], ['Linhas casadas', String(a.matches ?? 0)]];
    if (a.row) for (const [k, v] of Object.entries(a.row)) if (v) f.push([k, v]);
    return f;
  }
  function openPanel(id) {
    const a = ((state && state.actors) || []).find(x => x.id === id); if (!a) return;
    const p = $('panel'); p.hidden = false; p.dataset.actor = id;
    $('panel-title').textContent = a.title; $('panel-sentence').textContent = a.sentence;
    const dl = $('panel-facts'); dl.replaceChildren();
    for (const [k, v] of factsOf(a)) { const dt = document.createElement('dt'), dd = document.createElement('dd'); dt.textContent = k; dd.textContent = v; dl.append(dt, dd); }
  }
  function closePanel() { const p = $('panel'); p.hidden = true; delete p.dataset.actor; }

  function tipText(id) { const a = ((state && state.actors) || []).find(x => x.id === id); return a ? [a.title, a.sentence] : null; }
  function placeTip(x, y, id) {
    const t = tipText(id), tip = $('tip'); if (!t) return;
    tip.replaceChildren(Object.assign(document.createElement('b'), { textContent: t[0] }), document.createTextNode(t[1]));
    tip.hidden = false; tip.style.left = `${Math.min(x + 14, innerWidth - 300)}px`; tip.style.top = `${Math.max(8, y - 10)}px`;
  }
  function showTip(e, id) { placeTip(e.clientX, e.clientY, id); }
  function showTipAt(node, id) { const r = node.getBoundingClientRect(); placeTip(r.right, r.top, id); }
  function hideTip() { $('tip').hidden = true; }

  function focusStation(num) {
    for (const g of document.querySelectorAll('.station')) g.classList.toggle('focused', num > 0 && g.dataset.num === String(num));
    focused = num || null;
    const g = num ? document.querySelector(`.station[data-num="${num}"]`) : null;
    if (g) { const first = g.querySelector('.actor'); if (first) first.focus(); }
  }

  document.addEventListener('keydown', e => {
    if (e.metaKey || e.ctrlKey || e.altKey || e.target.closest('input, textarea')) return;
    if (/^[0-9]$/.test(e.key)) { e.preventDefault(); focusStation(Number(e.key)); }
    else if (e.key === 'Escape') { closePanel(); $('movelist').hidden = true; $('yourmove').setAttribute('aria-expanded', 'false'); }
  });
  $('panel-close').addEventListener('click', closePanel);
  // the 3D falls back here when the browser has no WebGL, the shader fails or the context is lost (scene3d.js): say
  // which one instead of offering the link again
  const fell = new URLSearchParams(location.search).get('3d');
  const FELL_TEXT = {
    'no-webgl': '3D indisponível: este navegador não tem WebGL',
    'shader': '3D indisponível: o WebGL deste navegador não compilou o desenho (shader)',
    'context-lost': '3D parou: o contexto WebGL foi perdido; ',
  };
  if (fell === 'no-webgl' || fell === 'shader' || fell === 'context-lost') {
    const m = $('mode-link'), note = document.createElement('span');
    note.className = 'mode-note'; note.id = 'mode-note';
    note.textContent = FELL_TEXT[fell];
    m.replaceWith(note);
    if (fell === 'context-lost') { const again = Object.assign(document.createElement('a'), { href: '/3d', className: 'mode-link', textContent: 'tentar o 3D de novo' }); note.appendChild(again); }
  }
  $('yourmove').addEventListener('click', () => {
    const ul = $('movelist'), open = ul.hidden; ul.hidden = !open; $('yourmove').setAttribute('aria-expanded', String(open));
  });

  // conditional polling: 4 s with the tab visible, 30 s hidden; the server answers {same:true} when nothing changed
  async function poll() {
    try {
      const d = await getJSON('/api/state' + (rev ? `?rev=${encodeURIComponent(rev)}` : ''));
      lastOk = Date.now();
      if (!d.same) { state = d; rev = d.rev; render(); } else { if (state) { state.age_s = d.age_s; } renderLive(); }
    } catch (err) { renderLive(); }
    schedule();
  }
  function schedule() { clearTimeout(timer); timer = setTimeout(poll, document.hidden ? 30000 : 4000); }
  document.addEventListener('visibilitychange', () => { if (!document.hidden) poll(); });

  (async () => {
    try {
      scene = await getJSON('/api/scene');
      $('title').textContent = scene.title || 'Cena';
      document.title = `${scene.title || 'Cena'} · Onion`;
      drawFloor();
    } catch (err) { $('live-text').textContent = `Não medido: a cena não carregou (${err.message})`; return; }
    poll();
  })();
})();
