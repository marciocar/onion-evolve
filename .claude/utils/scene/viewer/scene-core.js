// scene-core.js: a função de descrição e a cápsula «Sua vez», UMA só para o 2D (scene.js) e o 3D (scene3d.js) (KG-114).
// Os dois visores carregam este arquivo e não derivam needsYou por conta própria: o adaptador entrega por ator
// `needs_you` (derivado de next.who == you) e `next` {who, kind, label}; aqui eles viram frase, classe, contagem,
// lista e o primeiro item. Só leitura: nada aqui busca rede nem guarda estado.
(() => {
  'use strict';

  // describe(a) -> {c, t, n}: c é a classe (you = espera o dono, live = alguém trabalha, idle), t a frase do estado,
  // n a próxima ação em palavras («» quando o estado não declara uma).
  function describe(a) {
    const next = a && a.next ? a.next : null;
    const c = a && a.needs_you ? 'you' : (next && next.who === 'agent' ? 'live' : 'idle');
    return { c, t: (a && a.sentence) || '', n: next ? next.label : '' };
  }

  // yourMove(actors) -> {count, items, first}: o que espera o dono, na ordem em que a cena declara os atores
  function yourMove(actors) {
    const items = (actors || []).filter(a => a.needs_you).map(a => Object.assign({ id: a.id, title: a.title }, describe(a)));
    return { count: items.length, items, first: items.length ? items[0] : null };
  }

  // factsOf(a): as linhas do painel, em pt-BR legível (KG-124, revisão premium item 1). A frase do estado NÃO entra:
  // o painel já a mostra logo abaixo do título, e repeti-la punha «Trabalhando agora» duas vezes. Nenhuma chave crua
  // do retrato aparece: a classe medida vira frase (CLASS_PT), cada coluna conhecida vira rótulo e valor legíveis
  // (ROW_PT), e coluna sem tradução não entra. Com o retrato NÃO lido (status unmeasured ou refused) não houve medida:
  // o painel diz «Não medido» e nada do retrato; «sem linha no retrato» fica só para o retrato lido sem linha do ator.
  // Classe sem tradução some (nada de rótulo inventado), e «Ociosa há» não aparece para quem está em atividade.
  const WHO_PT = { you: 'você', agent: 'a sessão', system: 'o sistema' };
  const CLASS_PT = {
    ACTIVE: 'em atividade', IDLE_WITH_QUEUE: 'ociosa, com fila pronta', IDLE_WITH_BACKLOG: 'ociosa, com backlog',
    IDLE_NO_QUEUE: 'ociosa, sem fila', PARKED: 'parada pelo maestro', UNREACHABLE: 'fora do ar',
    PARK_UNMEASURED: 'paradas ilegíveis',
  };
  const ROW_PT = {
    idle_min: v => (/^\d+$/.test(v) && Number(v) > 0 ? ['Ociosa há', `${v} min`] : null),
    queue: v => (/^\d+$/.test(v) ? ['Fila', v === '0' ? 'vazia' : `${v} ${v === '1' ? 'card' : 'cards'}`] : null),
    detail: v => ['Detalhe', v],
    ref: v => ['Referência', v],
  };
  const UNREAD = new Set(['unmeasured', 'refused']);
  function factsOf(a, status) {
    const f = [];
    if (a.next) f.push(['Próxima ação', `${WHO_PT[a.next.who] || 'alguém'}: ${a.next.label}`]);
    if (UNREAD.has(status)) { f.push(['Não medido', 'o retrato não foi lido']); return f; }
    if (!a.class) f.push(['Medido como', 'sem linha no retrato']);
    else if (CLASS_PT[a.class]) f.push(['Medido como', CLASS_PT[a.class]]);
    if (a.row) for (const k of ['idle_min', 'queue', 'detail', 'ref']) {
      if (k === 'idle_min' && a.class === 'ACTIVE') continue;
      const v = a.row[k], line = v ? ROW_PT[k](String(v)) : null;
      if (line) f.push(line);
    }
    return f;
  }

  // renderYourMove(actors, onPick): a cápsula (contagem), a lista (cada item com a ação) e o botão «Seu próximo passo»,
  // que leva ao primeiro item. onPick(id) é o que o visor faz com o item (abrir o painel; o 3D também foca a estação).
  function renderYourMove(actors, onPick) {
    const m = yourMove(actors), $ = id => document.getElementById(id);
    $('yourmove').classList.toggle('has', m.count > 0);
    $('yourmove-n').textContent = String(m.count);
    const ul = $('movelist'); ul.replaceChildren();
    for (const it of m.items) {
      const li = document.createElement('li'), b = document.createElement('button');
      b.type = 'button'; b.textContent = `${it.title}: ${it.n || it.t}`; b.addEventListener('click', () => onPick(it.id));
      li.appendChild(b); ul.appendChild(li);
    }
    const nb = $('nextstep');
    nb.hidden = m.count === 0;
    nb.onclick = () => { if (m.first) onPick(m.first.id); };
    nb.textContent = m.first ? `Seu próximo passo: ${m.first.n || m.first.t}` : 'Seu próximo passo';
    return m;
  }

  // ── KG-115: navegação e leitura, UMA só para o 2D e o 3D (I_V_CAMERA_PRESETS_AND_KEYS, I_V_MINIMAP_AS_2D, I_V_TRANSITION_CUES) ──

  // keyAction(key, count) -> {kind:'station', n} (1–9, só até `count`) | {kind:'all'} (0) | {kind:'walk', dx, dz} (WASD) | null
  const WALK = { w: [0, -1], s: [0, 1], a: [-1, 0], d: [1, 0] };
  function keyAction(key, count) {
    const k = String(key || '').toLowerCase();
    if (k === '0') return { kind: 'all' };
    if (k === 't') return { kind: 'tour' };   // KG-124: inicia ou para o tour
    if (/^[1-9]$/.test(k)) return Number(k) <= (count || 0) ? { kind: 'station', n: Number(k) } : null;
    return WALK[k] ? { kind: 'walk', dx: WALK[k][0], dz: WALK[k][1] } : null;
  }

  // trackMoved(prev, actors) -> {moved, stations, next}: compara o retrato novo com o anterior (id -> estado). O primeiro
  // retrato (prev vazio) não move ninguém: sem comparação não há mudança. `moved` são os ids, `stations` as estações deles.
  function trackMoved(prev, actors) {
    const next = new Map(), moved = [], stations = new Set();
    for (const a of actors || []) {
      // «unmeasured» é a fonte sem retrato, não uma mudança na fábrica: não move ninguém e guarda o último estado medido,
      // para que a volta da medição só mova quem mudou de fato
      // (também na entrada e para ator novo: um «unmeasured» nunca vira o estado de referência)
      if (a.state === 'unmeasured') { if (prev && prev.has(a.id)) next.set(a.id, prev.get(a.id)); continue; }
      next.set(a.id, a.state);
      if (prev && prev.size && prev.has(a.id) && prev.get(a.id) !== a.state) { moved.push(a.id); if (a.station) stations.add(a.station); }
    }
    return { moved, stations: [...stations], next };
  }

  // miniMap(stations, actors) -> células do minimapa: a classe da estação sai da MESMA describe (you > live > idle)
  // stations: [{key, num, si, ri, color, title}]
  function miniMap(stations, actors) {
    const rank = { you: 2, live: 1, idle: 0 }, byStation = new Map();
    for (const a of actors || []) {
      const c = describe(a).c, cur = byStation.get(a.station) || 'idle';
      byStation.set(a.station, rank[c] > rank[cur] ? c : cur);
    }
    return (stations || []).map(s => ({ key: s.key, num: s.num, col: s.si, row: s.ri, color: s.color, title: s.title, c: byStation.get(s.key) || 'idle' }));
  }

  // renderMiniMap(svg, cells, onPick, label): o canvas 2D no canto, role=img com aria-label. O clique numa célula chama
  // onPick(num); no fundo, onPick(0) (o chão inteiro). O teclado já tem 1–9 e 0, então o mapa é atalho do mouse e do toque.
  const SVGNS = 'http://www.w3.org/2000/svg', CW = 22, CH = 16, CG = 4;
  function renderMiniMap(svg, cells, onPick, label) {
    const cols = Math.max(1, ...cells.map(c => c.col + 1)), rows = Math.max(1, ...cells.map(c => c.row + 1));
    svg.setAttribute('viewBox', `0 0 ${cols * (CW + CG) + CG} ${rows * (CH + CG) + CG}`);
    svg.setAttribute('role', 'img');
    const you = cells.filter(c => c.c === 'you').length;
    svg.setAttribute('aria-label', `${label}: ${cells.length} estações${you ? `, ${you} esperam você` : ''}`);
    svg.replaceChildren();
    for (const c of cells) {
      const r = document.createElementNS(SVGNS, 'rect');
      r.setAttribute('x', String(CG + c.col * (CW + CG))); r.setAttribute('y', String(CG + c.row * (CH + CG)));
      r.setAttribute('width', String(CW)); r.setAttribute('height', String(CH)); r.setAttribute('rx', '3');
      r.setAttribute('class', `mini-cell ${c.c}`); r.setAttribute('data-num', String(c.num)); r.setAttribute('fill', c.color);
      const t = document.createElementNS(SVGNS, 'title'); t.textContent = `${String(c.num).padStart(2, '0')} ${c.title}`; r.appendChild(t);
      svg.appendChild(r);
    }
    svg.onclick = e => { const n = e.target.closest ? e.target.closest('[data-num]') : null; onPick(n ? Number(n.getAttribute('data-num')) : 0); };
    return cells;
  }

  // ── KG-124: o tour guiado e o corte seco, UM só para o 2D e o 3D (I_V_PROPS_AND_TOUR) ──

  // tourPlan(stations, actors, speed) -> [{num, lines:[l1, l2], ms}]: abre no chão inteiro (num 0), para em cada estação e
  // fecha no chão inteiro. A régua a 1×: 180 s divididos pelas N+2 paradas (entre 8 s e 40 s cada) e o fecho limitado a
  // 6 s, logo o total fica abaixo de 3 min (4 estações: 5 × 30 s + 6 s = 156 s); 1,5× divide o tempo de cada parada.
  // A legenda tem 1 ou 2 linhas em pt-BR: o ofício da estação (about) e quem está lá agora, dito pela mesma describe.
  // stations: [{key, num, title, about}]
  const TOUR_TOTAL_MS = 180000, TOUR_MIN_MS = 8000, TOUR_MAX_MS = 40000;
  function tourPlan(stations, actors, speed) {
    const list = stations || [], stops = list.length + 2, k = speed > 0 ? speed : 1;
    const ms = Math.round(Math.min(TOUR_MAX_MS, Math.max(TOUR_MIN_MS, TOUR_TOTAL_MS / stops)) / k);
    const here = st => (actors || []).filter(a => a.station === st.key);
    const plan = [{ num: 0, lines: ['A fábrica inteira', `${list.length} ${list.length === 1 ? 'estação' : 'estações'}; o tour para em cada uma. T ou Esc encerram.`], ms }];
    for (const st of list) {
      const who = here(st).map(a => `${a.title}: ${describe(a).t || 'sem retrato'}`).join(' · ');
      plan.push({ num: st.num, lines: [`${String(st.num).padStart(2, '0')} ${st.title}${st.about ? `: ${st.about}` : ''}`, who || 'Ninguém nesta estação agora'], ms });
    }
    plan.push({ num: 0, lines: ['Fim do tour', 'De volta ao chão inteiro.'], ms: Math.min(ms, 6000) });
    return plan;
  }

  // makeTour(plan, hooks, clock) -> {start, stop, running}: roda as paradas em ordem. hooks.onStop(stop, i) a cada parada,
  // hooks.onEnd(reason) no fim ('done' ou 'stopped'). clock = {set, clear} (os timers; a bancada injeta um relógio falso).
  // stop() cancela o timer pendente: parado, nenhuma parada nova acontece.
  function makeTour(plan, hooks, clock) {
    const c = clock || { set: (fn, ms) => setTimeout(fn, ms), clear: id => clearTimeout(id) };
    let i = -1, timer = null, on = false;
    const step = () => {
      i += 1;
      if (i >= plan.length) { on = false; timer = null; if (hooks.onEnd) hooks.onEnd('done'); return; }
      hooks.onStop(plan[i], i);
      timer = c.set(step, plan[i].ms);
    };
    return {
      start() { if (on) return; on = true; i = -1; step(); },
      stop() { if (!on) return; on = false; if (timer !== null) c.clear(timer); timer = null; if (hooks.onEnd) hooks.onEnd('stopped'); },
      running: () => on,
    };
  }

  // planFlight(cam, to, now, reduced) -> {cam, flight}: com prefers-reduced-motion a câmera corta seco para o destino
  // (flight null); sem ele, voa de cam até to a partir de now.
  function planFlight(cam, to, now, reduced) {
    return reduced ? { cam: to, flight: null } : { cam, flight: { from: cam, to, t0: now } };
  }

  window.SceneCore = { describe, yourMove, factsOf, renderYourMove, keyAction, trackMoved, miniMap, renderMiniMap, tourPlan, makeTour, planFlight };
})();
