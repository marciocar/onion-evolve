// scene3d.js: o visor 3D (WebGL 1, primitivas próprias, sem biblioteca) de uma projeção scene.v1 (SAC-1211).
// Só leitura e sem estado próprio: faz GET em /api/scene (salas, estações, títulos dos atores) e /api/state, e a
// aparência de cada ator vem da função de estado do adaptador {state, sentence, attention, visual}, o mesmo objeto
// que o 2D lê. Sem WebGL, cai no 2D (/). Sem biblioteca e sem URL externa: salas, estações e atores são caixas,
// esferas e cilindros desenhados pelos dois shaders abaixo.
(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const RAMP = ['#F2A65A', '#F08A7E', '#EF6F9B', '#D46BD8', '#A77BF3', '#6E8CF7', '#4FB3E8', '#3CC7B5', '#5AD177'];
  const STX = 3.4, ROOMZ = 4.8, PLATE = 3.0;   // espaço entre estações, entre salas e lado do piso da estação (unidades do mundo)
  const LATE_MS = 60000;                       // o servidor não respondeu por um minuto: o ponto fica âmbar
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
  let scene = null, state = null, rev = '', lastOk = 0, timer = 0, raf = 0, layout = null;
  // KG-115: a câmera é (tx, tz, k): alvo no chão e fração da distância do chão inteiro; voa entre presets, anda com WASD
  const PULSE_MS = 1200, FLY_MS = 700, WALK_STEP = 1.5, ZOOM_STATION = 0.4;
  let cam = { tx: 0, tz: 0, k: 1 }, flight = null, curStation = 0, prevState = new Map();
  const pulses = new Map();   // chave da estação -> instante (ms) em que piscou; some depois de PULSE_MS
  // KG-130: o hub de despacho é um piso fixo na frente da 1ª sala (fora do schema); a oferta de card nova voa dele até a
  // estação do ator que a recebe. O foco guiado (G ou «Seu próximo passo») traça o caminho do hub até a estação.
  const HUBZ = -ROOMZ * 0.85, TRIP_MS = 1600, GUIDE_MS = 3000, GUIDE_DIM = 0.45;
  let prevCards = null, guided = null;   // guided = {key, id, t0}
  let lastFit = 1;   // KG-128: a distância do quadro atual, que converte o arrasto em unidades do mundo
  const trips = new Map();   // id do card -> instante (ms) em que saiu do hub; some ao chegar

  function fallback2D(reason = 'no-webgl') { location.replace(`/?3d=${reason}`); }

  // ── WebGL: um programa, luz Lambert de duas direções; sem contexto vale o 2D, e o shader falho cai lá com o próprio motivo ──
  const canvas = $('gl');
  const gl = canvas.getContext('webgl', { antialias: true, alpha: false }) || canvas.getContext('experimental-webgl');
  if (!gl) { fallback2D(); return; }
  // contexto perdido (reset da GPU, volta do sono): espera a restauração e recarrega; sem ela em 5 s, cai no 2D com o
  // motivo certo, nunca «sem WebGL»
  let lostTimer = 0;
  canvas.addEventListener('webglcontextlost', e => { e.preventDefault(); lostTimer = setTimeout(() => fallback2D('context-lost'), 5000); });
  canvas.addEventListener('webglcontextrestored', () => { clearTimeout(lostTimer); location.reload(); });
  const VS = `attribute vec3 p; attribute vec3 n; uniform mat4 vp, m; varying vec3 vn;
    void main() { vn = normalize(mat3(m) * n); gl_Position = vp * m * vec4(p, 1.0); }`;
  const FS = `precision mediump float; uniform vec4 c; varying vec3 vn;
    void main() { vec3 nn = normalize(vn);
      float d = max(dot(nn, normalize(vec3(0.4, 1.0, 0.7))), 0.0) + 0.25 * max(dot(nn, normalize(vec3(-0.7, 0.3, -0.4))), 0.0);
      gl_FragColor = vec4(c.rgb * (0.42 + 0.58 * d), c.a); }`;
  function shader(type, src) { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); return gl.getShaderParameter(s, gl.COMPILE_STATUS) ? s : null; }
  const vs = shader(gl.VERTEX_SHADER, VS), fs = shader(gl.FRAGMENT_SHADER, FS);
  const prog = vs && fs && gl.createProgram();
  if (prog) { gl.attachShader(prog, vs); gl.attachShader(prog, fs); gl.linkProgram(prog); }
  if (!prog || !gl.getProgramParameter(prog, gl.LINK_STATUS)) { fallback2D('shader'); return; }
  gl.useProgram(prog);
  const loc = { p: gl.getAttribLocation(prog, 'p'), n: gl.getAttribLocation(prog, 'n'), vp: gl.getUniformLocation(prog, 'vp'),
    m: gl.getUniformLocation(prog, 'm'), c: gl.getUniformLocation(prog, 'c') };
  gl.enable(gl.DEPTH_TEST); gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);

  // ── primitivas: cubo, esfera e cilindro de poucos polígonos, centrados na origem e com 1 unidade de lado ──
  function mesh(pos, nor, idx) {
    const pb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, pb); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(pos), gl.STATIC_DRAW);
    const nb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, nb); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(nor), gl.STATIC_DRAW);
    const ib = gl.createBuffer(); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(idx), gl.STATIC_DRAW);
    return { pb, nb, ib, count: idx.length };
  }
  function cube() {
    const P = [], N = [], I = [];
    const faces = [[0, 1], [0, -1], [1, 1], [1, -1], [2, 1], [2, -1]];
    for (const [ax, s] of faces) {
      const u = (ax + 1) % 3, v = (ax + 2) % 3, base = P.length / 3;
      for (const [a, b] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
        const q = [0, 0, 0]; q[ax] = s * 0.5; q[u] = a * 0.5 * s; q[v] = b * 0.5;
        const nn = [0, 0, 0]; nn[ax] = s; P.push(...q); N.push(...nn);
      }
      I.push(base, base + 1, base + 2, base, base + 2, base + 3);
    }
    return mesh(P, N, I);
  }
  function sphere(lat = 10, lon = 14) {
    const P = [], N = [], I = [];
    for (let i = 0; i <= lat; i++) {
      const th = (i * Math.PI) / lat;
      for (let j = 0; j <= lon; j++) {
        const ph = (j * 2 * Math.PI) / lon, x = Math.sin(th) * Math.cos(ph), y = Math.cos(th), z = Math.sin(th) * Math.sin(ph);
        P.push(x * 0.5, y * 0.5, z * 0.5); N.push(x, y, z);
      }
    }
    for (let i = 0; i < lat; i++) for (let j = 0; j < lon; j++) {
      const a = i * (lon + 1) + j, b = a + lon + 1; I.push(a, b, a + 1, b, b + 1, a + 1);
    }
    return mesh(P, N, I);
  }
  function cylinder(seg = 28) {
    const P = [], N = [], I = [];
    for (let j = 0; j <= seg; j++) {           // lateral
      const a = (j * 2 * Math.PI) / seg, x = Math.cos(a), z = Math.sin(a);
      P.push(x * 0.5, -0.5, z * 0.5, x * 0.5, 0.5, z * 0.5); N.push(x, 0, z, x, 0, z);
      if (j < seg) { const k = j * 2; I.push(k, k + 1, k + 2, k + 1, k + 3, k + 2); }
    }
    const top = P.length / 3; P.push(0, 0.5, 0); N.push(0, 1, 0);
    for (let j = 0; j <= seg; j++) { const a = (j * 2 * Math.PI) / seg; P.push(Math.cos(a) * 0.5, 0.5, Math.sin(a) * 0.5); N.push(0, 1, 0); }
    for (let j = 0; j < seg; j++) I.push(top, top + j + 2, top + j + 1);
    return mesh(P, N, I);
  }
  const M = { cube: cube(), sphere: sphere(), cyl: cylinder() };

  // ── matrizes 4x4 por coluna (o formato que o WebGL espera) ──
  const mul = (a, b) => { const o = new Float32Array(16); for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) { let s = 0; for (let k = 0; k < 4; k++) s += a[k * 4 + r] * b[c * 4 + k]; o[c * 4 + r] = s; } return o; };
  const T = (x, y, z) => new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1]);
  const S = (x, y, z) => new Float32Array([x, 0, 0, 0, 0, y, 0, 0, 0, 0, z, 0, 0, 0, 0, 1]);
  const RX = a => { const c = Math.cos(a), s = Math.sin(a); return new Float32Array([1, 0, 0, 0, 0, c, s, 0, 0, -s, c, 0, 0, 0, 0, 1]); };
  const RY = a => { const c = Math.cos(a), s = Math.sin(a); return new Float32Array([c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, 0, 0, 0, 1]); };
  const RZ = a => { const c = Math.cos(a), s = Math.sin(a); return new Float32Array([c, s, 0, 0, -s, c, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]); };
  const chain = (...ms) => ms.reduce((acc, m) => mul(acc, m));
  function perspective(fovy, aspect, near, far) {
    const f = 1 / Math.tan(fovy / 2), nf = 1 / (near - far);
    return new Float32Array([f / aspect, 0, 0, 0, 0, f, 0, 0, 0, 0, (far + near) * nf, -1, 0, 0, 2 * far * near * nf, 0]);
  }
  function lookAt(e, c, up) {
    const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]], norm = v => { const l = Math.hypot(...v); return v.map(x => x / l); };
    const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]], dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    const z = norm(sub(e, c)), x = norm(cross(up, z)), y = cross(z, x);
    return new Float32Array([x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, -dot(x, e), -dot(y, e), -dot(z, e), 1]);
  }
  const rgb = hex => { const h = String(hex || '#5A5F66').replace('#', ''); const v = parseInt(h.length === 3 ? h.replace(/./g, ch => ch + ch) : h, 16); return [(v >> 16 & 255) / 255, (v >> 8 & 255) / 255, (v & 255) / 255]; };
  const mix = (a, b, t) => a.map((x, i) => x + (b[i] - x) * t);

  let VP = null;
  const queue = [];   // [malha, modelo, rgba]: opacos primeiro, depois translúcidos sem escrever profundidade
  function draw(m, model, rgba) { queue.push([m, model, rgba]); }
  function flush() {
    $('stage').dataset.draws = String(queue.length);   // KG-124: chamadas de desenho do quadro, lidas pela bancada e pelo navegador
    gl.uniformMatrix4fv(loc.vp, false, VP);
    const pass = list => { for (const [m, model, c] of list) {
      gl.bindBuffer(gl.ARRAY_BUFFER, m.pb); gl.enableVertexAttribArray(loc.p); gl.vertexAttribPointer(loc.p, 3, gl.FLOAT, false, 0, 0);
      gl.bindBuffer(gl.ARRAY_BUFFER, m.nb); gl.enableVertexAttribArray(loc.n); gl.vertexAttribPointer(loc.n, 3, gl.FLOAT, false, 0, 0);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, m.ib);
      gl.uniformMatrix4fv(loc.m, false, model); gl.uniform4fv(loc.c, c);
      gl.drawElements(gl.TRIANGLES, m.count, gl.UNSIGNED_SHORT, 0);
    } };
    pass(queue.filter(q => q[2][3] >= 0.999));
    gl.depthMask(false); pass(queue.filter(q => q[2][3] < 0.999)); gl.depthMask(true);
    queue.length = 0;
  }

  // ── leiaute: salas são fileiras (z), estações são nichos ao longo de x, atores ficam dentro do nicho ──
  function buildLayout() {
    const rooms = scene.rooms || [], cols = Math.max(1, ...rooms.map(r => (r.stations || []).length));
    const stations = [], byKey = new Map();
    let n = 0;
    rooms.forEach((room, ri) => (room.stations || []).forEach((st, si) => {
      n += 1;
      const s = { key: `${room.id}/${st.id}`, num: n, title: st.title, color: st.color || RAMP[(n - 1) % RAMP.length], prop: st.prop, about: st.about,
        x: (si - (cols - 1) / 2) * STX, z: ri * ROOMZ, room, ri, si };
      stations.push(s); byKey.set(s.key, s);
    }));
    const actors = [], here = new Map();
    for (const a of scene.actors || []) { const l = here.get(a.station) || []; l.push(a); here.set(a.station, l); }
    for (const [key, list] of here) {
      const s = byKey.get(key); if (!s) continue;
      list.forEach((a, i) => actors.push({ id: a.id, title: a.title, station: s, x: s.x + (i + 1 - (list.length + 1) / 2) * (PLATE / (list.length + 1)), z: s.z + 0.2 }));
    }
    const depth = Math.max(1, rooms.length);
    return { rooms, cols, stations, actors, depth, home: { tx: 0, tz: (HUBZ + (depth - 1) * ROOMZ) / 2, k: 1 } };
  }

  // ── a figura por pose, lida do visual do ator: work (bancada, ferramenta batendo), wave (braço acenando),
  //    rest (cabeça baixa), away (translúcido), blocked (barreira à frente), pass (visto acima), fail («!» piscando) ──
  function drawActor(p, a, t, old) {
    const v = a.visual || {}, pose = v.pose || 'away', col = rgb(v.color), alpha = (pose === 'away' ? 0.35 : 1) * (old ? 0.45 : 1);
    const at = (x, y, z) => T(p.x + x, y, p.z + z), c4 = (c, al = alpha) => [c[0], c[1], c[2], al];
    const still = reduced.matches;
    draw(M.cyl, chain(at(0, 0.14, 0), S(0.9, 0.04, 0.9)), c4(col, 0.9 * (old ? 0.5 : 1)));                    // lâmpada de estado sob os pés
    if (a.attention) draw(M.cyl, chain(at(0, 0.13, 0), S(1.25, 0.02, 1.25)), [0.19, 0.82, 0.35, still ? 0.55 : 0.35 + 0.25 * Math.sin(t * 3)]);
    const bow = pose === 'rest' ? 1 : 0, lean = pose === 'work' ? 0.18 : pose === 'rest' ? -0.05 : 0;
    draw(M.cube, chain(at(0, 0.28, 0), S(0.36, 0.26, 0.26)), c4(mix(col, [0.15, 0.15, 0.17], 0.55)));          // pernas
    draw(M.cube, chain(at(0, 0.41, 0), RX(lean), T(0, 0.27, 0), S(0.46, 0.54 - 0.06 * bow, 0.3)), c4(col));     // corpo
    draw(M.sphere, chain(at(0, 0.41, 0), RX(lean + 0.35 * bow), T(0, 0.74 - 0.04 * bow, 0.02), S(0.4, 0.4, 0.4)), c4(mix(col, [1, 1, 1], 0.25)));
    if (pose === 'work') {
      const swing = still ? -0.35 : -0.35 + 0.55 * Math.sin(t * 5);
      draw(M.cube, chain(at(0, 0.3, 0.55), S(0.95, 0.36, 0.42)), c4([0.36, 0.33, 0.31]));                       // bancada
      draw(M.cube, chain(at(0.26, 0.82, 0.08), RZ(swing), RY(-0.9), T(0.26, 0, 0), S(0.52, 0.09, 0.09)), c4(col));
      draw(M.cube, chain(at(0.26, 0.82, 0.08), RZ(swing), RY(-0.9), T(0.54, 0, 0), S(0.16, 0.16, 0.16)), c4([0.95, 0.95, 0.95]));
    }
    if (pose === 'wave') {
      const ang = 2.2 + (still ? 0 : 0.35 * Math.sin(t * 4));
      draw(M.cube, chain(at(0.25, 0.86, 0), RZ(Math.PI / 2 - ang), T(0, 0.26, 0), S(0.1, 0.52, 0.1)), c4(col));
    }
    if (pose === 'blocked') {
      const y = [0.83, 0.65, 0.17];
      draw(M.cube, chain(at(0, 0.62, 0.55), S(1.1, 0.14, 0.08)), c4(y));
      draw(M.cube, chain(at(-0.5, 0.38, 0.55), S(0.08, 0.5, 0.08)), c4(y)); draw(M.cube, chain(at(0.5, 0.38, 0.55), S(0.08, 0.5, 0.08)), c4(y));
    }
    if (pose === 'pass') {
      const g = [0.19, 0.82, 0.35];
      draw(M.cube, chain(at(-0.08, 1.62, 0), RZ(0.8), S(0.08, 0.22, 0.08)), c4(g)); draw(M.cube, chain(at(0.1, 1.68, 0), RZ(-0.6), S(0.08, 0.38, 0.08)), c4(g));
    }
    if (pose === 'fail') {
      const on = still || Math.floor(t * 1.4) % 2 === 0, r = [1, 0.27, 0.23];
      draw(M.cube, chain(at(0, 1.78, 0), S(0.1, 0.34, 0.1)), c4(r, on ? alpha : 0.25 * alpha)); draw(M.cube, chain(at(0, 1.52, 0), S(0.1, 0.1, 0.1)), c4(r, on ? alpha : 0.25 * alpha));
    }
  }

  // ── KG-124: o objeto de cena que diz o ofício da estação (I_V_PROPS_AND_TOUR), só com cubo, esfera e cilindro
  //    (D_SCENE_3D_PRIMITIVES): fica no canto do fundo à direita do nicho, longe dos atores e da bancada ──
  function drawProp(s, t) {
    const still = reduced.matches, c = rgb(s.color), at = (x, y, z) => T(s.x + PLATE / 2 - 0.6 + x, y, s.z - PLATE / 2 + 0.6 + z);
    const dark = [0.24, 0.24, 0.27, 1], wood = [0.45, 0.33, 0.24, 1], tint = [...mix([0.3, 0.3, 0.33], c, 0.6), 1];
    if (s.prop === 'shelf') {                       // estante de ideias: dois montantes, três tábuas, livros coloridos
      draw(M.cube, chain(at(-0.42, 0.75, 0), S(0.06, 1.4, 0.36)), wood); draw(M.cube, chain(at(0.42, 0.75, 0), S(0.06, 1.4, 0.36)), wood);
      for (const y of [0.15, 0.6, 1.05]) draw(M.cube, chain(at(0, y, 0), S(0.84, 0.05, 0.36)), wood);
      [[-0.28, 0.32, 0.28], [-0.12, 0.3, 0.24], [0.05, 0.33, 0.3], [-0.25, 0.77, 0.26], [0.0, 0.75, 0.22], [0.2, 0.78, 0.3]].forEach(([x, y, h], i) =>
        draw(M.cube, chain(at(x, y, 0), S(0.12, h, 0.26)), i % 2 ? tint : [0.85, 0.82, 0.7, 1]));
    } else if (s.prop === 'camera') {               // câmera no tripé com a luz vermelha de ON AIR
      for (const a of [0, 2.1, 4.2]) draw(M.cube, chain(at(0, 0.45, 0), RY(a), RX(0.28), S(0.05, 0.9, 0.05)), dark);
      draw(M.cube, chain(at(0, 1.0, 0), S(0.42, 0.3, 0.3)), dark);
      draw(M.cyl, chain(at(0, 1.0, 0.25), RX(Math.PI / 2), S(0.2, 0.22, 0.2)), [0.12, 0.12, 0.14, 1]);
      const on = still || Math.floor(t * 1.2) % 2 === 0;
      draw(M.sphere, chain(at(0.14, 1.22, 0), S(0.11, 0.11, 0.11)), [1, 0.2, 0.18, on ? 1 : 0.3]);
    } else if (s.prop === 'monitor') {              // mesa com monitor aceso na cor da estação
      draw(M.cube, chain(at(0, 0.42, 0), S(0.9, 0.06, 0.5)), wood);
      draw(M.cube, chain(at(-0.38, 0.2, 0), S(0.06, 0.4, 0.44)), wood); draw(M.cube, chain(at(0.38, 0.2, 0), S(0.06, 0.4, 0.44)), wood);
      draw(M.cube, chain(at(0, 0.56, -0.08), S(0.08, 0.22, 0.08)), dark);
      draw(M.cube, chain(at(0, 0.86, -0.1), S(0.7, 0.42, 0.05)), dark);
      draw(M.cube, chain(at(0, 0.86, -0.07), S(0.62, 0.34, 0.02)), [...mix(c, [1, 1, 1], 0.35), 1]);
    } else if (s.prop === 'antenna') {              // mastro com antena e uma parabólica: recebe e repassa sinais
      draw(M.cyl, chain(at(0, 0.8, 0), S(0.08, 1.6, 0.08)), dark);
      draw(M.sphere, chain(at(0, 1.66, 0), S(0.18, 0.18, 0.18)), [...mix(c, [1, 1, 1], 0.3), still ? 1 : 0.65 + 0.35 * Math.sin(t * 3)]);
      draw(M.cyl, chain(at(0.12, 1.1, 0.12), RX(-0.7), S(0.55, 0.05, 0.55)), [0.75, 0.76, 0.8, 1]);
    } else if (s.prop === 'rack') {                 // rack de servidores com luzes de atividade
      draw(M.cube, chain(at(0, 0.7, 0), S(0.6, 1.4, 0.45)), dark);
      for (let i = 0; i < 4; i++) {
        draw(M.cube, chain(at(0, 0.25 + i * 0.32, 0.23), S(0.5, 0.22, 0.01)), [0.16, 0.16, 0.18, 1]);
        const blink = still || (Math.floor(t * 2 + i * 0.7) % 3) !== 0;
        draw(M.sphere, chain(at(0.18, 0.25 + i * 0.32, 0.25), S(0.05, 0.05, 0.05)), [0.25, 0.9, 0.4, blink ? 1 : 0.25]);
      }
    }
  }
  // KG-124 (revisão premium, item 7): a estação do primeiro item da «Sua vez» ganha uma seta acima, que flutua;
  // com movimento reduzido a seta fica parada no alto
  function drawNextArrow(s, t) {
    const y = 2.5 + (reduced.matches ? 0 : 0.18 * Math.sin(t * 3)), g = [0.25, 0.85, 0.42, 1];
    draw(M.cube, chain(T(s.x, y + 0.35, s.z), S(0.12, 0.5, 0.12)), g);
    draw(M.cube, chain(T(s.x, y, s.z), RZ(Math.PI / 4), S(0.32, 0.32, 0.12)), g);
  }
  function nextStation() {
    const first = window.SceneCore.yourMove((state && state.actors) || []).first;
    const a = first && ((state && state.actors) || []).find(x => x.id === first.id);
    return a && layout ? layout.stations.find(q => q.key === a.station) || null : null;
  }

  // ── KG-130: o hub de despacho, as ofertas de card (só o id) e o caminho do foco guiado ──
  const placeAt = new Map();   // lugar (chave da estação ou 'hub') -> [x, y, z] do topo da pilha (o rótulo se projeta daqui)
  const hubRest = i => [-1.2 + (i % 4) * 0.8, 0.22 + Math.floor(i / 4) * 0.1, HUBZ];   // sem ator casado: fica no hub
  function stationRest(p, perStation) {   // empilhado no canto do nicho do ator que recebe a oferta
    const k = perStation.get(p.station.key) || 0; perStation.set(p.station.key, k + 1);
    return [p.station.x + PLATE / 2 - 0.55, 0.16 + k * 0.1, p.station.z - PLATE / 2 + 0.55];
  }
  function drawHub(nowMs, level) {   // o hub e as ofertas vêm do mesmo retrato: escurecem com ele
    const k = 0.4 + 0.6 * level;
    draw(M.cyl, chain(T(0, 0.04, HUBZ), S(3.6, 0.08, 1.6)), [0.24 * k, 0.27 * k, 0.32 * k, 1]);   // o piso do hub
    const view = window.SceneCore.cardsView((state && state.cards) || [], prevCards), per = new Map();
    placeAt.clear();
    let hubN = 0;
    for (const c of view.shown) {
      const p = c.to ? layout.actors.find(q => q.id === c.to) : null, rest = p ? stationRest(p, per) : hubRest(hubN++);
      let pos = rest;
      const t0 = trips.get(c.id);
      if (t0 !== undefined) {
        const u = Math.min(1, (nowMs - t0) / TRIP_MS), e = u * u * (3 - 2 * u), from = [0, 0.3, HUBZ];
        pos = [from[0] + (rest[0] - from[0]) * e, from[1] + (rest[1] - from[1]) * e + 1.6 * Math.sin(Math.PI * u), from[2] + (rest[2] - from[2]) * e];
        if (u >= 1) trips.delete(c.id);
      }
      if (t0 === undefined) placeAt.set(p ? p.station.key : 'hub', rest);   // o card em voo não leva rótulo até pousar
      draw(M.cube, chain(T(pos[0], pos[1], pos[2]), S(0.55, 0.06, 0.38)), [0.95 * k, 0.78 * k, 0.35 * k, 1]);
    }
    $('stage').dataset.trips = String(trips.size);   // o voo em curso, lido pela bancada e pelo navegador
    $('stage').dataset.cards = String(view.shown.length); $('stage').dataset.cardsMore = String(view.more);
    if (guided) {
      const s = layout.stations.find(q => q.key === guided.key);
      if (s) {
        const N = 16, shown = reduced.matches ? N : Math.min(N, Math.ceil(N * 1.5 * (nowMs - guided.t0) / GUIDE_MS));
        for (let i = 1; i <= shown; i++) {
          const f = i / N, x = s.x * f, z = HUBZ + (s.z + PLATE / 2 - HUBZ) * f;
          draw(M.sphere, chain(T(x, 0.14, z), S(0.2, 0.08, 0.2)), [0.19, 0.82, 0.35, 0.9]);
        }
      }
    }
  }

  function animated() {
    if (reduced.matches || document.hidden || !state) return false;
    if (flight || pulses.size || nextStation() || trips.size || (guided && performance.now() - guided.t0 < GUIDE_MS)) return true;
    return (state.actors || []).some(a => a.attention || ['work', 'wave', 'fail'].includes((a.visual || {}).pose));
  }

  function frame(now) {
    raf = 0;
    if (!layout) return;
    const dpr = Math.min(2, window.devicePixelRatio || 1), w = canvas.clientWidth, h = canvas.clientHeight;
    if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) { canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr); }
    gl.viewport(0, 0, canvas.width, canvas.height);
    // KG-130: a luz da cena é a idade do retrato (SceneCore.lightOf): o retrato velho escurece a sala
    const light = window.SceneCore.lightOf(state, lastOk ? (Date.now() - lastOk) / 1000 : 0, liveClass() === 'late');
    const roomLit = window.SceneCore.roomLights(layout.rooms, (state && state.actors) || [], light);
    $('stage').dataset.light = String(light.level); $('stage').dataset.lightWhy = light.why;
    const amb = 0.5 + 0.5 * light.level;
    gl.clearColor(0.11 * amb, 0.11 * amb, 0.12 * amb, 1); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    const width = layout.cols * STX, depth = (layout.depth - 1) * ROOMZ - HUBZ;
    const aspect = w / Math.max(1, h), fit = window.SceneCore.fitOf(width, depth, aspect);   // KG-128: celular em pé, pela largura
    lastFit = fit;
    if (flight) {
      const u = Math.min(1, ((now || performance.now()) - flight.t0) / FLY_MS), e = u * u * (3 - 2 * u);
      cam = { tx: flight.from.tx + (flight.to.tx - flight.from.tx) * e, tz: flight.from.tz + (flight.to.tz - flight.from.tz) * e, k: flight.from.k + (flight.to.k - flight.from.k) * e };
      if (u >= 1) { cam = flight.to; flight = null; }
    }
    const d = fit * cam.k;
    VP = mul(perspective(0.62, aspect, 0.1, 200), lookAt([cam.tx, d * 0.78, cam.tz + d * 0.92], [cam.tx, 0.4, cam.tz + 0.4], [0, 1, 0]));
    const nowMs = now || performance.now(), t = nowMs / 1000, old = liveClass() !== 'measured';
    for (const [k, born] of pulses) if (nowMs - born > PULSE_MS) pulses.delete(k);
    $('stage').dataset.pulses = String(pulses.size);   // o pisca em curso, lido pela bancada e pelo navegador
    const lit = (c, l) => [c[0] * l, c[1] * l, c[2] * l, 1];
    layout.rooms.forEach((room, ri) => draw(M.cube, chain(T(0, -0.06, ri * ROOMZ), S(width + 0.4, 0.1, ROOMZ - 0.5)), lit([0.17, 0.17, 0.19], 0.4 + 0.6 * roomLit.get(room.id))));
    const gk = guided ? guided.key : null;
    for (const s of layout.stations) {
      const c = rgb(s.color), l = roomLit.get(s.room.id) * (gk && gk !== s.key ? GUIDE_DIM : 1);   // o foco guiado apaga as outras
      const born = pulses.get(s.key), glow = born === undefined ? 0 : Math.max(0, 1 - (nowMs - born) / PULSE_MS);   // o pisca da estação, na cor dela
      draw(M.cube, chain(T(s.x, 0.05, s.z), S(PLATE, 0.1, PLATE)), lit(mix(mix([0.17, 0.17, 0.19], c, 0.22), c, glow), l));   // piso do nicho: tinta de identidade
      draw(M.cube, chain(T(s.x, 0.4, s.z - PLATE / 2 + 0.05), S(PLATE, 0.7, 0.1)), lit(mix([0.2, 0.2, 0.22], c, 0.75), l));  // parede do fundo
      draw(M.cube, chain(T(s.x - PLATE / 2 + 0.05, 0.25, s.z), S(0.1, 0.4, PLATE)), lit(mix([0.2, 0.2, 0.22], c, 0.5), l));  // mureta lateral
    }
    const before = queue.length;
    for (const s of layout.stations) if (s.prop) drawProp(s, t);
    $('stage').dataset.propDraws = String(queue.length - before);   // o custo dos objetos de cena, separado do resto
    const ns = nextStation();
    $('stage').dataset.nextStation = ns ? String(ns.num) : '';
    if (ns) drawNextArrow(ns, t);
    drawHub(nowMs, light.level);
    const byId = new Map(((state && state.actors) || []).map(a => [a.id, a]));
    for (const p of layout.actors) { const a = byId.get(p.id); if (a) drawActor(p, a, t, old); }
    flush();
    placeLabels(w, h);
    if (animated()) raf = requestAnimationFrame(frame);
  }
  const redraw = () => { if (!raf) raf = requestAnimationFrame(frame); };

  // ── rótulos HTML projetados sobre o canvas: focáveis, lidos pelo leitor de tela, abrem o mesmo painel do 2D ──
  function project(x, y, z, w, h) {
    const v = [x, y, z, 1], o = [0, 0, 0, 0];
    for (let r = 0; r < 4; r++) o[r] = VP[r] * v[0] + VP[4 + r] * v[1] + VP[8 + r] * v[2] + VP[12 + r] * v[3];
    return [(o[0] / o[3] * 0.5 + 0.5) * w, (1 - (o[1] / o[3] * 0.5 + 0.5)) * h];
  }
  function buildLabels() {
    const box = $('labels'); box.replaceChildren();
    layout.rooms.forEach((room, ri) => { const d = document.createElement('div'); d.className = 'room3d'; d.dataset.room = String(ri); d.textContent = room.title; box.appendChild(d); });
    for (const s of layout.stations) {
      const d = document.createElement('div'); d.className = 'station3d'; d.dataset.key = s.key; d.dataset.num = String(s.num);
      d.innerHTML = '<span class="num"></span><span class="name"></span>';
      d.querySelector('.num').textContent = String(s.num).padStart(2, '0'); d.querySelector('.name').textContent = s.title;
      box.appendChild(d);
    }
    const hub = document.createElement('div'); hub.className = 'hub3d'; hub.id = 'hub3d';
    hub.innerHTML = '<span class="name">Hub de despacho</span> <span class="more"></span>'; box.appendChild(hub);
    for (const p of layout.actors) {
      const b = document.createElement('button'); b.type = 'button'; b.className = 'actor3d'; b.dataset.actor = p.id; b.dataset.station = p.station.key;
      b.innerHTML = '<b></b><span></span>'; b.querySelector('b').textContent = p.title;
      b.addEventListener('click', () => openPanel(p.id));
      b.addEventListener('pointermove', e => showTip(e, p.id)); b.addEventListener('pointerleave', hideTip);
      box.appendChild(b);
    }
  }
  function placeLabels(w, h) {
    const box = $('labels'), width = layout.cols * STX;
    // KG-128: o rótulo cabe no vão entre duas estações (projetado a cada quadro); no celular eles se encavalavam
    box.style.setProperty('--colpx', `${Math.round(Math.abs(project(STX, 0, 0, w, h)[0] - project(0, 0, 0, w, h)[0]))}px`);
    for (const d of box.querySelectorAll('.room3d')) { const [x, y] = project(-width / 2 + 0.1, 1.1, Number(d.dataset.room) * ROOMZ - PLATE / 2, w, h); d.style.transform = `translate(${x}px, ${y - 30}px)`; }
    const byKey = new Map(layout.stations.map(s => [s.key, s]));
    for (const d of box.querySelectorAll('.station3d')) { const s = byKey.get(d.dataset.key); const [x, y] = project(s.x - PLATE / 2 + 0.2, 0.8, s.z - PLATE / 2, w, h); d.style.transform = `translate(${x}px, ${y}px)`; }
    let hubFloor = -Infinity;   // KG-128: se a linha de ofertas desce sobre o rótulo do hub (no celular a profundidade comprime), ele sobe para cima da pilha
    for (const d of box.querySelectorAll('.card3d')) {
      const at = placeAt.get(d.dataset.place);
      d.hidden = !at; if (at) { const [x, y] = project(at[0], 0.05, at[2] + 0.5, w, h); d.style.transform = `translate(${x}px, ${y}px) translate(-50%, 4px)`; if (d.dataset.place === 'hub') hubFloor = y + 6 + d.offsetHeight; }   // sob a pilha: em cima, cobria o nome da estação
    }
    const hub = $('hub3d'); if (hub) { const [x, y] = project(0, 0, HUBZ + 0.95, w, h), yy = hubFloor > y ? project(0, 0.3, HUBZ - 1.1, w, h)[1] - hub.offsetHeight - 4 : y; hub.style.transform = `translate(${x}px, ${yy}px) translateX(-50%)`; }
    const byId = new Map(((state && state.actors) || []).map(a => [a.id, a]));
    for (const b of box.querySelectorAll('.actor3d')) {
      const p = layout.actors.find(q => q.id === b.dataset.actor), a = byId.get(b.dataset.actor);
      const [x, y] = project(p.x, 0, p.z + 0.85, w, h); b.style.transform = `translate(${x}px, ${y}px) translateX(-50%)`;
      if (a) { const sp = b.querySelector('span'); sp.textContent = a.sentence || ''; sp.style.color = (a.visual || {}).color || ''; b.setAttribute('aria-label', `${a.title}: ${a.sentence || ''}`); }
    }
  }

  // ── o mesmo cabeçalho do 2D: «Sua vez» primeiro, o ponto ao vivo nomeia a fonte atrasada ──
  const fmtTime = iso => { const d = iso ? new Date(iso) : null; return d && !isNaN(d) ? d.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' }) : '—'; };
  function renderHeader() {
    // a mesma função do 2D (scene-core.js): contagem, lista e primeiro item; o 3D ainda foca o ator no palco
    window.SceneCore.renderYourMove((state && state.actors) || [], guideTo);   // KG-130: o clique leva ao foco guiado
    renderLive();
  }
  // o veredito da fonte, um só para o ponto, os rótulos e o canvas: «late» quando o servidor calou por mais de 1 min
  function liveClass() { return lastOk && Date.now() - lastOk > LATE_MS ? 'late' : (state ? (state.frozen ? 'frozen' : state.status) : 'unmeasured'); }
  function renderLive() {
    const src = Object.values((scene && scene.sources) || {})[0] || { title: 'fonte' };
    const cls = liveClass();
    // KG-128: uma linha na faixa, o motivo no title e no leitor de tela (SceneCore.liveLine, a mesma do 2D)
    const ll = window.SceneCore.liveLine(cls, state, src.title, lastOk ? new Date(lastOk).toISOString() : '', fmtTime);
    $('live').className = `live ${cls}`; $('live-text').textContent = ll.line; $('live-detail').textContent = ll.detail; $('live').title = ll.detail;
    $('yourmove').classList.toggle('old', cls !== 'measured');
    $('nextstep').classList.toggle('old', cls !== 'measured');
    $('labels').classList.toggle('old', cls !== 'measured');
  }

  function openPanel(id) {
    const a = ((state && state.actors) || []).find(x => x.id === id); if (!a) return;
    const p = $('panel'); p.hidden = false; p.dataset.actor = id;
    $('panel-title').textContent = a.title; $('panel-sentence').textContent = window.SceneCore.describe(a).t;
    const dl = $('panel-facts'); dl.replaceChildren();
    for (const [k, v] of window.SceneCore.factsOf(a, state && state.status)) { const dt = document.createElement('dt'), dd = document.createElement('dd'); dt.textContent = k; dd.textContent = v; dl.append(dt, dd); }
  }
  function closePanel() { const p = $('panel'); p.hidden = true; delete p.dataset.actor; }
  function showTip(e, id) {
    const a = ((state && state.actors) || []).find(x => x.id === id), tip = $('tip'); if (!a) return;
    tip.replaceChildren(Object.assign(document.createElement('b'), { textContent: a.title }), document.createTextNode(a.sentence));
    tip.hidden = false; tip.style.left = `${Math.min(e.clientX + 14, innerWidth - 300)}px`; tip.style.top = `${Math.max(8, e.clientY - 10)}px`;
  }
  function hideTip() { $('tip').hidden = true; }
  // voa a câmera até um preset (a estação N ou o chão inteiro); com movimento reduzido ela salta, sem voo
  function flyTo(to) {
    const f = window.SceneCore.planFlight(cam, to, performance.now(), reduced.matches);   // corte seco com movimento reduzido
    cam = f.cam; flight = f.flight;
    $('stage').dataset.flight = flight ? 'fly' : 'cut';
    redraw();
  }
  function stationCam(num) {
    const s = layout.stations.find(q => q.num === num);
    return s ? { tx: s.x, tz: s.z, k: ZOOM_STATION } : null;
  }
  function goStation(num) {
    const to = num ? stationCam(num) : layout.home;
    if (!to) return;
    if (guided) unguide();
    curStation = num; focusStation(num); flyTo(to); renderMini();
  }
  function walk(dx, dz) {
    const lim = (layout.cols * STX) / 2, far = (layout.depth - 1) * ROOMZ;
    flight = null; curStation = 0; focusStation(0); if (guided) unguide();
    cam = { tx: Math.max(-lim, Math.min(lim, cam.tx + dx * WALK_STEP * Math.max(cam.k, 0.5))), tz: Math.max(HUBZ - 1, Math.min(far + 2, cam.tz + dz * WALK_STEP * Math.max(cam.k, 0.5))), k: cam.k };
    renderMini(); redraw();
  }
  // KG-115: o minimapa 2D no canto: as células e o aria-label saem do mesmo SceneCore que o 2D usa; clicar voa à estação
  function renderMini() {
    if (!layout) return;
    const cells = window.SceneCore.miniMap(layout.stations.map(s => ({ key: s.key, num: s.num, si: s.si, ri: s.ri, color: s.color, title: s.title })), (state && state.actors) || []);
    window.SceneCore.renderMiniMap($('minimap'), cells, goStation, 'Minimapa da fábrica');
    const cur = $('minimap').querySelector(`[data-num="${curStation}"]`); if (cur) cur.classList.add('cur');
  }
  // KG-115: a cada retrato, o que mudou desde o anterior ganha `moved` e a estação dele pisca; sem pisca em movimento reduzido
  function markMoved() {
    const tr = window.SceneCore.trackMoved(prevState, (state && state.actors) || []);
    prevState = tr.next;
    soundForSnapshot(tr.moved);
    for (const b of document.querySelectorAll('.actor3d')) b.classList.toggle('moved', tr.moved.includes(b.dataset.actor));
    if (!reduced.matches) for (const key of tr.stations) pulses.set(key, performance.now());
  }
  // KG-130: a cada retrato, a oferta de card que não estava no anterior sai do hub e voa até a estação do ator; o card
  // que permanece não voa de novo. Com movimento reduzido ele aparece direto no destino. Só o id vai ao DOM (REGRA 36).
  function markCards() {
    const tr = window.SceneCore.cardTrips(prevCards, state);
    prevCards = tr.next;
    if (!reduced.matches) for (const id of tr.arriving) {
      const c = ((state && state.cards) || []).find(x => x.id === id);
      if (c && c.to && layout.actors.some(q => q.id === c.to)) trips.set(id, performance.now());
    }
    const box = $('labels'), view = window.SceneCore.cardsView((state && state.cards) || [], prevCards);
    for (const d of box.querySelectorAll('.card3d')) d.remove();
    // um rótulo por lugar (a estação do ator ou o hub), com os ids da pilha: um rótulo por card se sobrepunha (visto no
    // navegador headless). Até 3 rótulos de oferta por lugar; o resto vira «+N».
    const places = new Map();
    for (const c of view.shown) {
      const p = c.to ? layout.actors.find(q => q.id === c.to) : null, key = p ? p.station.key : 'hub';
      const pl = places.get(key) || { who: p ? p.title : null, cards: [] }; pl.cards.push(c); places.set(key, pl);
    }
    for (const [key, pl] of places) {
      const d = document.createElement('span'); d.className = 'card3d'; d.dataset.place = key;
      d.dataset.cards = pl.cards.map(c => c.id).join(' ');
      d.textContent = window.SceneCore.placeLabel(pl.cards);
      d.title = pl.who ? `${pl.cards.length} oferta(s) para ${pl.who}` : `${pl.cards.length} oferta(s) sem sessão casada na cena`;
      box.appendChild(d);
    }
    const more = $('hub3d') && $('hub3d').querySelector('.more'); if (more) more.textContent = window.SceneCore.hubNote(state, view);
  }
  // KG-130: o foco guiado vai ao ator pedido (o botão «Seu próximo passo», um item da lista «Sua vez» ou a tecla G, que
  // pega o 1º de SceneCore.guide): a câmera voa até a estação (salto com movimento reduzido), as outras escurecem, o
  // caminho do hub até ela se acende e o painel abre. Só esses gestos mexem no foco do teclado.
  function guideTo(id) {
    const p = layout && layout.actors.find(q => q.id === id); if (!p) return;
    guided = { key: p.station.key, id, t0: performance.now() };
    curStation = p.station.num; flyTo(stationCam(p.station.num)); renderMini();
    for (const d of document.querySelectorAll('.station3d')) d.classList.toggle('guided', d.dataset.key === p.station.key);
    $('stage').dataset.guided = p.station.key;
    openPanel(id);
    const b = document.querySelector(`.actor3d[data-actor="${CSS.escape(id)}"]`); if (b) b.focus({ preventScroll: true });
  }
  function unguide() {
    guided = null; delete $('stage').dataset.guided;
    for (const d of document.querySelectorAll('.station3d.guided')) d.classList.remove('guided');
    redraw();
  }
  function focusStation(num) {
    for (const d of document.querySelectorAll('.station3d')) d.classList.toggle('focused', num > 0 && d.dataset.num === String(num));
    const s = num ? document.querySelector(`.station3d[data-num="${num}"]`) : null;
    const first = s ? document.querySelector(`.actor3d[data-station="${CSS.escape(s.dataset.key)}"]`) : null;
    if (first) first.focus({ preventScroll: true });
  }
  // KG-124: a tecla da estação voa e já abre o painel do primeiro ator dela (estação vazia só voa)
  function openStation(num) {
    const s = layout.stations.find(q => q.num === num), p = s ? layout.actors.find(q => q.station.key === s.key) : null;
    if (p) openPanel(p.id);
  }

  // ── KG-124: o tour guiado (I_V_PROPS_AND_TOUR): o plano e o relógio são os do scene-core, os mesmos do 2D ──
  let tour = null, tourSpeed = 1;
  function tourStations() { return layout.stations.map(s => ({ key: s.key, num: s.num, title: s.title, about: s.about })); }
  function startTour() {
    if (!layout || (tour && tour.running())) return;
    closePanel();
    tour = window.SceneCore.makeTour(window.SceneCore.tourPlan(tourStations(), (state && state.actors) || [], tourSpeed), {
      onStop: (stop, i) => { audio.cue('stop'); goStation(stop.num); showCaption(stop.lines); $('stage').dataset.tourStop = String(i); },
      onEnd: () => { showCaption(null); $('tour').setAttribute('aria-pressed', 'false'); $('tour').textContent = 'Tour'; $('stage').dataset.tour = 'off'; },
    });
    $('tour').setAttribute('aria-pressed', 'true'); $('tour').textContent = 'Parar o tour'; $('stage').dataset.tour = 'on';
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
    if (window.SceneCore.firstTab(e, document, '.actor3d')) return;   // KG-128: o 1º Tab vai ao 1º ator
    const act = layout ? window.SceneCore.keyAction(e.key, layout.stations.length) : null;   // a mesma tabela de teclas do 2D
    if (act && act.kind === 'tour') { e.preventDefault(); if (!e.repeat) toggleTour(); return; }   // segurar T não liga e desliga em rajada
    if (act && act.kind === 'sound') { e.preventDefault(); if (!e.repeat) toggleSound(); return; }   // M liga e desliga o som (KG-125)
    if (act) stopTour();   // quem navega toma o controle: o tour para
    if (act && act.kind === 'station') { e.preventDefault(); goStation(act.n); openStation(act.n); }
    else if (act && act.kind === 'all') { e.preventDefault(); goStation(0); }
    else if (act && act.kind === 'walk') { e.preventDefault(); walk(act.dx, act.dz); }
    else if (act && act.kind === 'guide') { e.preventDefault(); const g = window.SceneCore.guide((state && state.actors) || []); if (g) guideTo(g.id); }
    else if (e.key === 'Escape') { stopTour(); closePanel(); if (guided) unguide(); $('movelist').hidden = true; $('yourmove').setAttribute('aria-expanded', 'false'); }
  });
  // KG-128: arrastar (mouse ou um dedo) desloca, a roda e a pinça (dois dedos) aproximam; a conta é do SceneCore. Manipulação
  // direta, sem voo nem inércia, então vale igual com movimento reduzido; o gesto corta o voo e o foco guiado, como o WASD.
  // Escuta o PALCO, não o canvas: no celular os rótulos cobrem o chão e engoliam o gesto (visto no navegador). O arrasto só
  // começa depois de DRAG_PX; antes disso o toque num ator segue sendo o clique que abre o painel.
  const ptrs = new Map(), stage = $('stage'), DRAG_PX = 6;
  let dragging = false;
  function gesture(next) {
    flight = null; curStation = 0; if (guided) unguide();
    stopTour();   // quem arrasta toma o controle, como quem navega pela tecla: o tour para (KG-124)
    cam = next; renderMini(); redraw();
  }
  // só o botão esquerdo arrasta: o direito ou o do meio abrem menu e engoliriam o pointerup (KG-128, revisão)
  stage.addEventListener('pointerdown', e => { if (!layout || e.target.closest('#minimap')) return; if (e.pointerType === 'mouse' && e.button !== 0) return; ptrs.set(e.pointerId, { x: e.clientX, y: e.clientY, x0: e.clientX, y0: e.clientY }); });
  stage.addEventListener('pointermove', e => {
    const p = ptrs.get(e.pointerId); if (!p || !layout) return;
    if (e.pointerType === 'mouse' && !e.buttons) { ptrs.delete(e.pointerId); if (!ptrs.size) dragging = false; return; }   // botão solto fora do palco: o ponteiro sai, a câmera não segue o hover
    const q = { x: e.clientX, y: e.clientY, x0: p.x0, y0: p.y0 };
    if (!dragging && (ptrs.size > 1 || Math.hypot(q.x - p.x0, q.y - p.y0) > DRAG_PX)) { dragging = true; for (const id of ptrs.keys()) if (stage.hasPointerCapture && !stage.hasPointerCapture(id)) stage.setPointerCapture(id); }
    if (!dragging) return;
    if (ptrs.size === 1) {
      const lim = (layout.cols * STX) / 2, far = (layout.depth - 1) * ROOMZ;
      gesture(window.SceneCore.camPan(cam, q.x - p.x, q.y - p.y, canvas.clientHeight, lastFit, { x: lim, z0: HUBZ - 1, z1: far + 2 }));
    } else if (ptrs.size === 2) {
      const o = [...ptrs].find(([id]) => id !== e.pointerId)[1], d0 = Math.hypot(p.x - o.x, p.y - o.y), d1 = Math.hypot(q.x - o.x, q.y - o.y);
      gesture(window.SceneCore.camZoom(cam, window.SceneCore.pinchFactor(d0, d1)));
    }
    ptrs.set(e.pointerId, q);
  });
  for (const ev of ['pointerup', 'pointercancel']) stage.addEventListener(ev, e => { ptrs.delete(e.pointerId); if (!ptrs.size) dragging = false; });
  stage.addEventListener('wheel', e => { if (!layout) return; e.preventDefault(); gesture(window.SceneCore.camZoom(cam, window.SceneCore.wheelFactor(e.deltaY, e.deltaMode))); }, { passive: false });
  $('panel-close').addEventListener('click', closePanel);
  $('yourmove').addEventListener('click', () => { const ul = $('movelist'), open = ul.hidden; ul.hidden = !open; $('yourmove').setAttribute('aria-expanded', String(open)); });

  // polling condicional: 4 s com a aba visível, 30 s oculta; o cliente manda ?sig=<revisão> e o servidor responde {same:true} sem corpo quando nada mudou (KG-116)
  async function getJSON(url) { const r = await fetch(url, { cache: 'no-store' }); if (!r.ok) throw new Error(`HTTP ${r.status}`); return r.json(); }
  async function poll() {
    try {
      const d = await getJSON('/api/state' + (rev ? `?sig=${encodeURIComponent(rev)}` : ''));
      lastOk = Date.now();
      // a cena ganhou ou perdeu estação gerada pelo discover (SAC-1513): recarrega a cena inteira
      if (!d.same && d.scene_rev && scene && scene.rev && d.scene_rev !== scene.rev) { location.reload(); return; }
      if (!d.same) { state = d; rev = d.rev; renderHeader(); markMoved(); markCards(); renderMini(); if (!$('panel').hidden && $('panel').dataset.actor) openPanel($('panel').dataset.actor); redraw(); }
      else { if (state) state.age_s = d.age_s; renderLive(); redraw(); }   // a luz acompanha a idade do retrato (KG-130)
      if (autoTour && state) { autoTour = false; startTour(); }   // ?tour=1: o tour começa sozinho (quiosque, captura)
    } catch (err) { renderLive(); redraw(); }
    schedule();
  }
  function schedule() { clearTimeout(timer); timer = setTimeout(poll, document.hidden ? 30000 : 4000); }
  document.addEventListener('visibilitychange', () => { if (!document.hidden) { poll(); redraw(); } });
  reduced.addEventListener('change', redraw);
  new ResizeObserver(redraw).observe(canvas);

  let autoTour = new URLSearchParams(location.search).get('tour') === '1';
  async function start() {
    try {
      scene = await getJSON('/api/scene');
      $('title').textContent = scene.title || 'Cena';
      document.title = `${scene.title || 'Cena'} · Onion 3D`;
      layout = buildLayout(); cam = layout.home; buildLabels(); renderMini();
    } catch (err) {
      $('live-text').textContent = `Não medido: a cena não carregou (${err.message}); tento de novo`;
      setTimeout(start, document.hidden ? 30000 : 4000); return;
    }
    poll();
  }
  start();
})();
