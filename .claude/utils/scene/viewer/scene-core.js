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

  // keyAction(key, count) -> {kind:'station', n} (1–9, só até `count`) | {kind:'all'} (0) | {kind:'walk', dx, dz} (WASD)
  //   | {kind:'guide'} (G, KG-130: o foco guiado até o que espera o dono) | null
  const WALK = { w: [0, -1], s: [0, 1], a: [-1, 0], d: [1, 0] };
  function keyAction(key, count) {
    const k = String(key || '').toLowerCase();
    if (k === '0') return { kind: 'all' };
    if (k === 't') return { kind: 'tour' };   // KG-124: inicia ou para o tour
    if (k === 'm') return { kind: 'sound' };  // KG-125: liga ou desliga o som
    if (k === 'g') return { kind: 'guide' };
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

  // ── KG-125: efeitos sonoros sintetizados com chave de ligar e desligar, UMA só lógica para o 2D e o 3D (I_SYNTH_AUDIO_NO_FILES) ──
  // Web Audio, nenhum arquivo de som. Desligado por padrão; a escolha mora no localStorage; nada toca antes de um gesto do
  // usuário (a política de autoplay: o contexto só nasce no 1º gesto, e o próprio clique ou a tecla M contam como gesto);
  // com prefers-reduced-motion o som fica mudo (o som acompanha o movimento que o usuário pediu para reduzir).
  // env = {storage, reduced(): bool, ctx(): AudioContext|null}; a bancada injeta um contexto e um storage falsos.
  const AUDIO_KEY = 'onion-scene-audio';
  const CUES = { arrive: [[660, 0.07], [880, 0.09]], stop: [[520, 0.08]], class: [[440, 0.06], [330, 0.11]] };

  // trackClass(prev, actors) -> {changed, next}: como o trackMoved, mas compara a CLASSE (you/live/idle) de cada ator
  function trackClass(prev, actors) {
    const next = new Map(), changed = [];
    for (const a of actors || []) {
      if (a.state === 'unmeasured') { if (prev && prev.has(a.id)) { next.set(a.id, prev.get(a.id)); } continue; }
      const c = describe(a).c;
      next.set(a.id, c);
      if (prev && prev.size && prev.has(a.id) && prev.get(a.id) !== c) changed.push(a.id);
    }
    return { changed, next };
  }

  // pickCue(moved, changed) -> 'class' (algum ator mudou de classe) | 'arrive' (estado novo chegou) | null (nada mudou)
  function pickCue(moved, changed) {
    return changed && changed.length ? 'class' : (moved && moved.length ? 'arrive' : null);
  }

  function makeAudio(env) {
    const e = env || {};
    let on = false, armed = false, ctx = null, ctxFailed = false;
    // a preferência de som mora aqui (não no scene3d.js, que não guarda estado fora de /api/state): sem `storage` injetado, usa o do navegador
    if (!('storage' in e)) { try { e.storage = window.localStorage; } catch (_) { e.storage = null; } }
    try { on = !!e.storage && e.storage.getItem(AUDIO_KEY) === 'on'; } catch (_) { on = false; }
    const save = () => { try { if (e.storage) e.storage.setItem(AUDIO_KEY, on ? 'on' : 'off'); } catch (_) { /* storage bloqueado: a escolha vale só nesta visita */ } };
    const muted = () => !!(e.reduced && e.reduced());
    // gesture(): o 1º gesto do usuário arma o áudio; só aqui o contexto é criado ou retomado
    function gesture() {
      armed = true;
      if (!on || muted()) return;
      if (ctxFailed) return;   // o ctx() que lançou não é recriado a cada cue
      try {
        if (!ctx && e.ctx) { ctx = e.ctx(); if (!ctx) ctxFailed = true; }   // sem AudioContext neste navegador: não tenta de novo a cada cue
        if (ctx && ctx.state === 'suspended' && ctx.resume) { const r = ctx.resume(); if (r && r.catch) r.catch(() => {}); }
      } catch (_) { ctx = null; ctxFailed = true; }
    }
    // cue(name) -> true se tocou: desligado, sem gesto, mudo ou sem contexto, nada toca
    function cue(name) {
      if (!on || !armed || muted() || !CUES[name]) return false;
      if (!ctx) gesture();
      if (!ctx) return false;
      try {
        let t = ctx.currentTime;
        for (const [hz, dur] of CUES[name]) {
          const o = ctx.createOscillator(), g = ctx.createGain();
          o.type = 'sine'; o.frequency.value = hz;
          g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.05, t + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
          o.connect(g); g.connect(ctx.destination); o.start(t); o.stop(t + dur + 0.02);
          t += dur;
        }
        return true;
      } catch (_) { return false; }
    }
    function toggle() {   // o clique ou a tecla M: é gesto, então arma e confirma com um som quando liga
      on = !on; save(); armed = true;
      if (on) { gesture(); cue('arrive'); }
      return on;
    }
    return { isOn: () => on, isArmed: () => armed, isMuted: muted, gesture, cue, toggle };
  }

  // bindAudio(audio, $): o botão «Som» (rótulo e aria-pressed) e o 1º gesto em qualquer lugar da página
  function bindAudio(audio, $) {
    const b = $('sound');
    const paint = () => {
      if (!b) return;
      b.setAttribute('aria-pressed', String(audio.isOn()));
      b.textContent = audio.isOn() ? (audio.isMuted() ? 'Som: ligado (mudo)' : 'Som: ligado') : 'Som: desligado';
      b.title = audio.isMuted() ? 'Movimento reduzido: o som fica mudo' : 'Liga ou desliga os sons (tecla M)';
    };
    if (b) b.addEventListener('click', () => { audio.toggle(); paint(); });
    for (const ev of ['pointerdown', 'keydown']) document.addEventListener(ev, () => audio.gesture(), { capture: true });
    paint();
    return paint;
  }

  // ── KG-130 (fatia 12): o verbo do 3D, UMA só função para o 2D e o 3D (C_OBJ_3D_IS_AESTHETIC) ──

  // lightOf(state, extraS, late) -> {level, why}: a luz da cena sai da idade do retrato. Fresco vale 1 e desce até
  // 1 - DIM_SPAN quando a idade chega ao stale_after; stale, servidor calado (late), unmeasured e refused ficam escuros.
  // extraS são os segundos desde a última resposta do servidor: o retrato envelhece entre dois polls.
  const LIGHT_DARK = 0.3, LIGHT_STALE = 0.4, LIGHT_DEGRADED = 0.8, DIM_SPAN = 0.45;
  function lightOf(state, extraS, late) {
    if (late) return { level: LIGHT_DARK, why: 'late' };
    const st = state ? state.status : 'unmeasured';
    if (st === 'stale') return { level: LIGHT_STALE, why: 'stale' };
    if (st !== 'measured' && st !== 'degraded') return { level: LIGHT_DARK, why: st || 'unmeasured' };
    const lim = Number(state.stale_after) || 0, age = Math.max(0, (Number(state.age_s) || 0) + Math.max(0, Number(extraS) || 0));
    let level = 1 - DIM_SPAN * (lim > 0 ? Math.min(1, age / lim) : 0);
    if (st === 'degraded') level = Math.min(level, LIGHT_DEGRADED);
    return { level: Math.round(level * 100) / 100, why: st };
  }

  // roomLights(rooms, actors, light) -> Map(id da sala -> nível): a sala cujos atores estão todos sem linha no retrato
  // («absent» ou «unmeasured») fica no escuro, mesmo com a fonte fresca: ali o retrato não diz nada
  function roomLights(rooms, actors, light) {
    const out = new Map(), byStation = new Map();
    for (const a of actors || []) { const l = byStation.get(a.station) || []; l.push(a); byStation.set(a.station, l); }
    for (const room of rooms || []) {
      const here = (room.stations || []).flatMap(st => byStation.get(`${room.id}/${st.id}`) || []);
      const blind = here.length > 0 && here.every(a => a.state === 'absent' || a.state === 'unmeasured');
      out.set(room.id, blind ? Math.min(light.level, LIGHT_DARK) : light.level);
    }
    return out;
  }

  // cardTrips(prev, state) -> {arriving, next}: as ofertas de card (state.cards, só o id e o ator de destino) que não
  // estavam no retrato anterior. Só o id novo viaja: o card que permanece não voa de novo, nem mudando de destino. O 1º
  // retrato (prev null) não faz ninguém viajar, e o retrato sem medida (unmeasured, refused) não zera a memória.
  // `next` guarda a ordem de chegada, da mais nova para a mais antiga: é ela que o teto do cardsView respeita.
  function cardTrips(prev, state) {
    const st = state ? state.status : 'unmeasured';
    if (st === 'unmeasured' || st === 'refused') return { arriving: [], next: prev };
    const now = new Map(), arriving = [];
    for (const c of (state && state.cards) || []) {
      if (!c || !c.id || now.has(c.id)) continue;
      now.set(c.id, c.to || null);
      if (prev && !prev.has(c.id)) arriving.push(c.id);
    }
    const next = new Map();
    for (const id of arriving) next.set(id, now.get(id));                        // a oferta nova primeiro
    if (prev) for (const id of prev.keys()) if (now.has(id)) next.set(id, now.get(id));
    for (const [id, to] of now) if (!next.has(id)) next.set(id, to);             // o 1º retrato: a ordem dele
    return { arriving, next };
  }

  // cardsView(cards, order, max) -> {shown, more}: as `max` (8) ofertas mais novas pela ordem de chegada do cardTrips; o
  // resto vira «+N» no hub. Pela ordem do retrato, a oferta nova depois da 8ª nem seria desenhada (visto no navegador).
  const CARDS_SHOWN = 8;
  function cardsView(cards, order, max = CARDS_SHOWN) {
    const rank = new Map([...(order ? order.keys() : [])].map((id, i) => [id, i]));
    const list = (cards || []).filter(c => c && c.id).map((c, i) => [c, rank.has(c.id) ? rank.get(c.id) : rank.size + i])
      .sort((a, b) => a[1] - b[1]).map(x => x[0]);
    return { shown: list.slice(0, max), more: Math.max(0, list.length - max) };
  }
  // cardLabel(c): o rótulo da oferta, só com o id (o título pode levar nome de cliente, REGRA 36)
  const cardLabel = c => `oferta: ${c.id}`;

  // hubNote(state, view) -> o texto do hub: sem ofertas medidas (o retrato agendado roda sem --self e não traz dispatch,
  // e o TSV não diz se rodou) o hub diz que não mediu, nunca um zero; medido, o «+N» soma o que o visor não desenhou e o
  // excedente do teto do adaptador (cards_over).
  const OFFERS_UNMEASURED = 'ofertas não medidas neste retrato';
  function hubNote(state, view) {
    const st = state ? state.status : 'unmeasured';
    if (!state || st === 'unmeasured' || st === 'refused' || !state.cards_measured) return OFFERS_UNMEASURED;
    const more = ((view && view.more) || 0) + (Number(state.cards_over) || 0);
    return more > 0 ? `+${more} fora da cena` : '';
  }
  // placeLabel(cards, max) -> o rótulo de uma pilha (uma estação ou o hub): até `max` ofertas e «+N» do resto
  function placeLabel(cards, max = 3) {
    const list = (cards || []).filter(c => c && c.id), rest = list.length - max;
    const head = list.slice(0, max).map(cardLabel).join(' · ');
    return rest > 0 ? `${head} · +${rest}` : head;
  }

  // guide(actors) -> {id, station, label} | null: o foco guiado vai ao 1º ator que espera o dono, o mesmo item do
  // botão «Seu próximo passo» (yourMove().first)
  function guide(actors) {
    const first = yourMove(actors).first;
    if (!first) return null;
    const a = (actors || []).find(x => x.id === first.id);
    return { id: first.id, station: a ? a.station : null, label: first.n || first.t };
  }

  // ── KG-128 (fatia 10, interação e celular): o resumo de uma linha, o 1º Tab e a câmera de gesto ──
  // liveLine(cls, state, src, lastOkIso, fmt) -> {line, detail}: a faixa do ponto ao vivo é UMA linha (veredito, fonte,
  // hora); o motivo inteiro vai ao detail (o title do ponto e o texto do leitor de tela), nunca à faixa. O motivo longo
  // do retrato velho virava uma faixa âmbar de várias linhas (revisão premium da cena, 19/12).
  const LIVE_CLIP = 48;
  const clipReason = r => {
    const s = String(r || '').trim(), cut = s.search(/[:;(]/), head = (cut > 0 ? s.slice(0, cut) : s).trim();
    return head.length > LIVE_CLIP ? `${head.slice(0, LIVE_CLIP - 1)}…` : head;
  };
  function liveLine(cls, state, src, lastOkIso, fmt) {
    const at = state ? fmt(state.at) : '—', why = state && state.reason ? String(state.reason) : '';
    if (cls === 'late') return { line: `Servidor calado há mais de 1 min · último ${fmt(lastOkIso)}`,
      detail: `O servidor da cena não responde há mais de 1 min (último: ${fmt(lastOkIso)})` };
    if (cls === 'frozen') return {  // tour público (KG-123): o retrato parado diz a data, nunca «ao vivo»
      line: `Retrato congelado em ${String((state && state.at) || 'data desconhecida').replace('T', ' ').replace(/:\d\dZ$/, ' UTC')}`, detail: '' };
    if (cls === 'measured') return { line: `Ao vivo · ${src} às ${at}`, detail: '' };
    if (cls === 'stale') return { line: `Atrasada · ${src} das ${at}`, detail: why };
    if (cls === 'degraded') return { line: `Parcial · ${src} das ${at}`, detail: why };
    if (cls === 'refused') return { line: `Recusado · ${clipReason(why)}`, detail: why };
    return { line: `Não medido · ${clipReason(why || 'sem resposta')}`, detail: why || 'sem resposta' };
  }
  // firstTab(e, doc, sel) -> bool: o 1º Tab da página (foco ainda no body) vai ao 1º ator, não ao cabeçalho; o h1 nunca
  // entra no foco. Shift+Tab a partir dali volta ao cabeçalho pela ordem do DOM.
  function firstTab(e, doc, sel) {
    if (e.key !== 'Tab' || e.shiftKey || e.altKey || e.ctrlKey || e.metaKey) return false;
    const a = doc.activeElement;
    if (a && a !== doc.body && a !== doc.documentElement) return false;
    const first = doc.querySelector(sel);
    if (!first) return false;
    e.preventDefault(); first.focus({ preventScroll: true });
    return true;
  }
  // a câmera de gesto: arrastar desloca o alvo no chão, a roda e a pinça mudam k (a fração da distância do chão inteiro)
  // entre CAM_K_MIN e CAM_K_MAX. É manipulação direta, sem voo nem inércia: vale igual com movimento reduzido.
  const CAM_K_MIN = 0.15, CAM_K_MAX = 1.6, CAM_TAN = Math.tan(0.31), CAM_TILT = 1.5;
  const clampN = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
  // camPan(cam, dx, dy, viewH, fit, lim) -> cam: o chão acompanha o dedo (o pixel vira unidade de mundo pela altura vista
  // na distância atual; o eixo z é esticado pela inclinação da câmera); o alvo fica dentro de lim {x, z0, z1}
  function camPan(cam, dx, dy, viewH, fit, lim) {
    const perPx = (2 * fit * cam.k * CAM_TAN) / Math.max(1, viewH);
    return { tx: clampN(cam.tx - dx * perPx, -lim.x, lim.x), tz: clampN(cam.tz - dy * perPx * CAM_TILT, lim.z0, lim.z1), k: cam.k };
  }
  const camZoom = (cam, factor) => ({ tx: cam.tx, tz: cam.tz, k: clampN(cam.k * (factor > 0 ? factor : 1), CAM_K_MIN, CAM_K_MAX) });
  // wheelFactor(deltaY, mode): rolar para baixo afasta (fator > 1); linha (mode 1) e página (mode 2) viram pixels
  const wheelFactor = (dy, mode) => Math.exp(clampN((mode === 1 ? dy * 16 : mode === 2 ? dy * 400 : dy), -200, 200) * 0.0015);
  // pinchFactor(d0, d1): afastar os dedos aproxima (fator < 1); distância nula não mexe
  const pinchFactor = (d0, d1) => (d0 > 0 && d1 > 0 ? d0 / d1 : 1);
  // fitOf(width, depth, aspect) -> a distância do chão inteiro: na tela larga cabe tudo; na estreita (celular em pé) o
  // quadro é pela LARGURA, com margem curta, e a profundidade se percorre arrastando
  const FIT_NARROW = 0.8;
  const fitOf = (width, depth, aspect) => (aspect < FIT_NARROW ? (width / aspect) * 1.3 + 2 : Math.max(width / aspect, depth + 3) * 0.95 + 4);

  window.SceneCore = { describe, yourMove, factsOf, renderYourMove, keyAction, trackMoved, miniMap, renderMiniMap,
    tourPlan, makeTour, planFlight, trackClass, pickCue, makeAudio, bindAudio, lightOf, roomLights, cardTrips, cardsView, cardLabel, placeLabel, hubNote, guide,
    liveLine, firstTab, camPan, camZoom, wheelFactor, pinchFactor, fitOf };
})();
