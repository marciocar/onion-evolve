// scene.js: o visor 2D (SVG) de uma projeção scene.v1 (SAC-1154). Só leitura: faz só GET em /api/scene e /api/state.
// Uma função de estado alimenta tudo: o adaptador resolve cada ator em {state, sentence, attention, visual}, e a
// figura, a dica, o painel lateral, o rótulo do leitor de tela e a lista «Sua vez» leem esse mesmo objeto.
(() => {
  'use strict';
  const NS = 'http://www.w3.org/2000/svg';
  const $ = id => document.getElementById(id);
  const RAMP = ['#F2A65A', '#F08A7E', '#EF6F9B', '#D46BD8', '#A77BF3', '#6E8CF7', '#4FB3E8', '#3CC7B5', '#5AD177'];
  const STW = 170, STH = 172, GAP = 14, ROOMH = 222, PAD = 20;
  const LATE_MS = 60000;            // o servidor não respondeu por um minuto: o ponto fica âmbar
  let scene = null, state = null, rev = '', lastOk = 0, timer = 0, focused = null;
  let prevState = new Map();   // id -> estado do retrato anterior (SceneCore.trackMoved compara)
  let prevCards = null;        // KG-130: id do card -> destino, do retrato anterior (SceneCore.cardTrips compara)
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  // KG-125: o som sintetizado, desligado por padrão (scene-core.js); a mesma lógica nos dois visores
  const audio = window.SceneCore.makeAudio({
    reduced: () => reduced.matches,
    ctx: () => { const A = window.AudioContext; return A ? new A() : null; },
  });
  const paintSound = window.SceneCore.bindAudio(audio, $);
  let prevClass = new Map();   // id -> classe (you/live/idle) do retrato anterior (SceneCore.trackClass compara)
  function soundForSnapshot(moved) { const tc = window.SceneCore.trackClass(prevClass, (state && state.actors) || []); prevClass = tc.next; audio.cue(window.SceneCore.pickCue(moved, tc.changed)); }
  function toggleSound() { audio.toggle(); paintSound(); }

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

  // ── leiaute: salas são faixas, estações são ladrilhos numerados em ordem, atores ficam dentro da estação ──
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
    svg.style.setProperty('--vbw', `${w}px`);   // KG-128: no celular o piso fica na escala 1 (texto ≥ 12 px) e rola de lado
    let n = 0;
    (scene.rooms || []).forEach((room, ri) => {
      const y0 = PAD + ri * ROOMH;
      el('text', { x: PAD, y: y0 + 14, class: 'room-title' }, svg).textContent = room.title;
      (room.stations || []).forEach((st, si) => {
        n += 1;
        const x = PAD + si * (STW + GAP), y = y0 + 24;
        const g = el('g', { class: 'station', 'data-key': `${room.id}/${st.id}`, 'data-num': String(n) }, svg);
        // a cor da estação é identidade, não estado: uma tinta e uma borda, para que as cores de estado sejam o que salta
        const sc = st.color || RAMP[(n - 1) % RAMP.length];
        el('rect', { x, y, width: STW, height: STH, rx: 16, class: 'station-rect', fill: sc, 'fill-opacity': '.12', stroke: sc, 'stroke-opacity': '.85' }, g);
        el('text', { x: x + 12, y: y + 28, class: 'station-num' }, g).textContent = String(n).padStart(2, '0');
        el('text', { x: x + 12, y: y + 50, class: 'station-title' }, g).textContent = st.title;
        el('text', { x: x + STW - 14, y: y + 28, class: 'next-arrow', 'text-anchor': 'end', 'aria-hidden': 'true' }, g).textContent = '▼';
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
        // os atores se espalham por igual no ladrilho, e o rótulo centrado nunca sai dele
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

  // ── uma figura por pose: work (bancada, ferramenta mexendo), wave (de frente, braço erguido), rest (cabeça baixa),
  //    away (tracejada), blocked (marca de parada), pass (visto), fail (anel piscando). Cor e selo vêm do estado. ──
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
    // o estado em palavras, sob o nome: a mesma frase que o painel e a dica leem (uma função de estado)
    const st = el('text', { x: 0, y: 45, 'text-anchor': 'middle', class: 'actor-state', fill: color }, ag);
    wrap(a.sentence || '', 24, 2).forEach((line, i) => { const t = el('tspan', { x: 0, dy: i ? 13 : 0 }, st); t.textContent = line; });
  }

  // quebra de linha do texto SVG: no máximo `max` linhas de uns `width` caracteres, a última com reticências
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
    }
    // KG-115: o item que mudou desde o retrato anterior ganha `moved` (fica até o próximo retrato) e a estação dele
    // pisca na cor dela; com movimento reduzido a estação não pisca, o `moved` estático segue dizendo o que mudou
    const tr = window.SceneCore.trackMoved(prevState, state.actors || []);
    prevState = tr.next;
    soundForSnapshot(tr.moved);
    for (const g of document.querySelectorAll('.station')) g.classList.remove('pulse');
    for (const ag of document.querySelectorAll('.actor')) ag.classList.toggle('moved', tr.moved.includes(ag.dataset.actor));
    if (!reduced.matches) for (const key of tr.stations) {
      const g = document.querySelector(`.station[data-key="${CSS.escape(key)}"]`);
      if (g) { g.classList.add('pulse'); setTimeout(() => g.classList.remove('pulse'), 1300); }
    }
    renderCards();
    // «Sua vez»: a mesma função do 3D (scene-core.js) conta o que espera o dono; o clique leva ao foco guiado (KG-130)
    const m = window.SceneCore.renderYourMove(state.actors || [], guideTo);
    // KG-124 (revisão premium, item 7): a estação do primeiro item ganha a marca «next» (seta e borda que pulsa;
    // estática com movimento reduzido, pelo CSS)
    const fa = m.first && (state.actors || []).find(x => x.id === m.first.id);
    for (const g of document.querySelectorAll('.station')) g.classList.toggle('next', !!fa && g.dataset.key === fa.station);
    $('floor').dataset.nextStation = fa ? (document.querySelector(`.station[data-key="${CSS.escape(fa.station)}"]`) || { dataset: {} }).dataset.num || '' : '';
    renderLive();
    if (!$('panel').hidden && $('panel').dataset.actor) openPanel($('panel').dataset.actor);
  }

  // o ponto ao vivo fala só da FONTE (fresca, atrasada, parcial, recusada, não medida): o ator em alarme diz isso
  // ele mesmo, no piso. Misturar os dois punha um ponto vermelho ao lado da frase âmbar «atrasada» (visto no navegador).
  function renderLive() {
    const live = $('live'), t = $('live-text');
    const src = Object.values((scene && scene.sources) || {})[0] || { title: 'fonte' };
    let cls = state ? (state.frozen ? 'frozen' : state.status) : 'unmeasured';
    if (Date.now() - lastOk > LATE_MS && lastOk) cls = 'late';
    // KG-128: uma linha na faixa; o motivo vai ao title e ao leitor de tela (SceneCore.liveLine, a mesma do 3D)
    const ll = window.SceneCore.liveLine(cls, state, src.title, lastOk ? new Date(lastOk).toISOString() : '', fmtTime);
    t.textContent = ll.line; $('live-detail').textContent = ll.detail; live.title = ll.detail;
    live.className = `live ${cls}`;
    // dado velho não pode parecer fresco: as figuras esmaecem enquanto o ponto não está verde
    $('floor').classList.toggle('old', cls !== 'measured');
    // a contagem da «Sua vez» também está velha: segue legível, mas deixa de parecer um chamado verde e fresco (visto no navegador, SAC-1211)
    $('yourmove').classList.toggle('old', cls !== 'measured');
    $('nextstep').classList.toggle('old', cls !== 'measured');
    applyLight(cls === 'late');
  }

  // KG-130: o retrato velho escurece a sala; a luz sai da MESMA função do 3D (SceneCore.lightOf) e vale por sala
  function applyLight(late) {
    const light = window.SceneCore.lightOf(state, lastOk ? (Date.now() - lastOk) / 1000 : 0, late);
    const byRoom = window.SceneCore.roomLights((scene && scene.rooms) || [], (state && state.actors) || [], light);
    $('floor').dataset.light = String(light.level); $('floor').dataset.lightWhy = light.why;
    for (const g of document.querySelectorAll('.station')) g.style.setProperty('--light', String(byRoom.get(g.dataset.key.split('/')[0]) ?? light.level));
  }

  // KG-130: as ofertas de card (só o id; o título pode levar nome de cliente). Com destino, a etiqueta fica na estação
  // do ator; sem ator casado, no hub. A oferta que não estava no retrato anterior ganha `arrived` até o próximo retrato.
  function renderCards() {
    const tr = window.SceneCore.cardTrips(prevCards, state);
    prevCards = tr.next;
    const view = window.SceneCore.cardsView(state.cards || [], prevCards), at = new Map((state.actors || []).map(a => [a.id, a.station]));
    for (const n of document.querySelectorAll('.card2d')) n.remove();
    // uma linha por estação («oferta: KG-1 · +N», o mesmo placeLabel do 3D): uma linha por card cobria o ator (visto no navegador)
    const per = new Map(), hub = [];
    for (const c of view.shown) {
      const g = at.has(c.to) ? document.querySelector(`.station[data-key="${CSS.escape(at.get(c.to))}"]`) : null;
      if (!g) { hub.push(c); continue; }
      const l = per.get(g) || []; l.push(c); per.set(g, l);
    }
    for (const [g, list] of per) {
      const r = g.querySelector('.station-rect'), x = Number(r.getAttribute('x')), y = Number(r.getAttribute('y'));
      const t = el('text', { x: x + Number(r.getAttribute('width')) - 10, y: y + 22, 'text-anchor': 'end', class: 'card2d', 'data-cards': list.map(c => c.id).join(' ') }, g);
      t.textContent = window.SceneCore.placeLabel(list, 1);
      el('title', {}, t).textContent = list.map(window.SceneCore.cardLabel).join(', ');
      if (list.some(c => tr.arriving.includes(c.id))) t.classList.add('arrived');
    }
    const box = $('hub2d');
    box.replaceChildren(Object.assign(document.createElement('b'), { textContent: 'Hub de despacho' }));
    for (const c of hub) box.appendChild(Object.assign(document.createElement('span'), { className: 'card2d', textContent: window.SceneCore.cardLabel(c) }));
    const note = window.SceneCore.hubNote(state, view);
    if (note) box.appendChild(Object.assign(document.createElement('span'), { className: 'more', textContent: note }));
    box.dataset.cards = String(view.shown.length); box.dataset.more = String(view.more);
  }

  // KG-130: o foco guiado no 2D: a estação do ator ganha `guided`, as outras esmaecem, a vista rola até ela (sem
  // animação com movimento reduzido) e o painel abre. Só o clique ou a tecla G mexem no foco do teclado.
  function guideTo(id) {
    const a = ((state && state.actors) || []).find(x => x.id === id); if (!a) return;
    const g = document.querySelector(`.station[data-key="${CSS.escape(a.station)}"]`);
    for (const s of document.querySelectorAll('.station')) s.classList.toggle('guided', s === g);
    $('floor').classList.toggle('guiding', !!g); if (g) $('floor').dataset.guided = a.station;
    if (g) g.scrollIntoView({ behavior: reduced.matches ? 'auto' : 'smooth', block: 'center' });
    openPanel(id);
    const ag = document.querySelector(`.actor[data-actor="${CSS.escape(id)}"]`); if (ag) ag.focus({ preventScroll: true });
  }
  function unguide() {
    $('floor').classList.remove('guiding'); delete $('floor').dataset.guided;
    for (const s of document.querySelectorAll('.station.guided')) s.classList.remove('guided');
  }

  function openPanel(id) {
    const a = ((state && state.actors) || []).find(x => x.id === id); if (!a) return;
    const p = $('panel'); p.hidden = false; p.dataset.actor = id;
    $('panel-title').textContent = a.title; $('panel-sentence').textContent = window.SceneCore.describe(a).t;
    const dl = $('panel-facts'); dl.replaceChildren();
    for (const [k, v] of window.SceneCore.factsOf(a, state && state.status)) { const dt = document.createElement('dt'), dd = document.createElement('dd'); dt.textContent = k; dd.textContent = v; dl.append(dt, dd); }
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
    unguide();
    for (const g of document.querySelectorAll('.station')) g.classList.toggle('focused', num > 0 && g.dataset.num === String(num));
    focused = num || null;
    const g = num ? document.querySelector(`.station[data-num="${num}"]`) : null;
    if (g) { const first = g.querySelector('.actor'); if (first) first.focus(); }
  }

  // KG-124: a tecla da estação foca e já abre o painel do primeiro ator dela (estação vazia só foca)
  function openStation(num) {
    const g = document.querySelector(`.station[data-num="${num}"]`), first = g ? g.querySelector('.actor') : null;
    if (first) openPanel(first.dataset.actor);
  }

  // ── KG-124: o tour guiado no 2D: o mesmo plano e o mesmo relógio do 3D (scene-core.js); sem voo, a estação da
  //    parada ganha o foco e a legenda aparece embaixo ──
  let tour = null, tourSpeed = 1;
  function tourStations() {
    return stationIndex().map((s, i) => ({ key: s.key, num: i + 1, title: s.st.title, about: s.st.about }));
  }
  function startTour() {
    if (!scene || (tour && tour.running())) return;
    closePanel();
    tour = window.SceneCore.makeTour(window.SceneCore.tourPlan(tourStations(), (state && state.actors) || [], tourSpeed), {
      onStop: (stop, i) => { audio.cue('stop'); focusStation(stop.num); showCaption(stop.lines); $('floor').dataset.tourStop = String(i); },
      onEnd: () => { showCaption(null); $('tour').setAttribute('aria-pressed', 'false'); $('tour').textContent = 'Tour'; $('floor').dataset.tour = 'off'; },
    });
    $('tour').setAttribute('aria-pressed', 'true'); $('tour').textContent = 'Parar o tour'; $('floor').dataset.tour = 'on';
    tour.start();
  }
  function stopTour() { if (tour && tour.running()) tour.stop(); }
  function toggleTour() { if (tour && tour.running()) stopTour(); else startTour(); }
  function showCaption(lines) {
    const c = $('caption');
    if (!lines) { c.hidden = true; c.replaceChildren(); return; }
    c.replaceChildren(...lines.filter(Boolean).map(l => Object.assign(document.createElement('p'), { textContent: l })));
    c.hidden = false;
  }
  $('tour').addEventListener('click', toggleTour);
  $('tour-speed').addEventListener('click', () => {
    tourSpeed = tourSpeed === 1 ? 1.5 : 1;
    $('tour-speed').setAttribute('aria-pressed', String(tourSpeed !== 1)); $('tour-speed').textContent = tourSpeed === 1 ? '1×' : '1,5×';
  });

  document.addEventListener('keydown', e => {
    if (e.metaKey || e.ctrlKey || e.altKey || e.target.closest('input, textarea')) return;
    if (window.SceneCore.firstTab(e, document, '.actor')) return;   // KG-128: o 1º Tab vai ao 1º ator
    const act = window.SceneCore.keyAction(e.key, document.querySelectorAll('.station').length);   // a mesma tabela de teclas do 3D
    if (act && act.kind === 'tour') { e.preventDefault(); if (!e.repeat) toggleTour(); return; }   // segurar T não liga e desliga em rajada
    if (act && act.kind === 'sound') { e.preventDefault(); if (!e.repeat) toggleSound(); return; }   // M liga e desliga o som (KG-125)
    if (act && act.kind !== 'walk') stopTour();   // quem navega toma o controle: o tour para (WASD não anda no 2D)
    if (act && act.kind === 'station') { e.preventDefault(); focusStation(act.n); openStation(act.n); }
    else if (act && act.kind === 'all') { e.preventDefault(); focusStation(0); }
    else if (act && act.kind === 'guide') { e.preventDefault(); const g = window.SceneCore.guide((state && state.actors) || []); if (g) guideTo(g.id); }
    else if (e.key === 'Escape') { stopTour(); closePanel(); unguide(); $('movelist').hidden = true; $('yourmove').setAttribute('aria-expanded', 'false'); }
  });
  $('panel-close').addEventListener('click', closePanel);
  // o 3D cai aqui quando o navegador não tem WebGL, o shader falha ou o contexto se perde (scene3d.js): diga qual
  // dos três, em vez de oferecer o link de novo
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

  // polling condicional: 4 s com a aba visível, 30 s oculta; o cliente manda ?sig=<revisão> e o servidor responde {same:true} sem corpo quando nada mudou (KG-116)
  let autoTour = new URLSearchParams(location.search).get('tour') === '1';
  async function poll() {
    try {
      const d = await getJSON('/api/state' + (rev ? `?sig=${encodeURIComponent(rev)}` : ''));
      lastOk = Date.now();
      // a cena ganhou ou perdeu estação gerada pelo discover (SAC-1513): recarrega a cena inteira
      if (!d.same && d.scene_rev && scene && scene.rev && d.scene_rev !== scene.rev) { location.reload(); return; }
      if (!d.same) { state = d; rev = d.rev; render(); } else { if (state) { state.age_s = d.age_s; } renderLive(); }
      if (autoTour && state) { autoTour = false; startTour(); }   // ?tour=1: o tour começa sozinho (quiosque, captura)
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
