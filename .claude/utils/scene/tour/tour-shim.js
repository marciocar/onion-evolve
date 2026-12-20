// tour-shim.js: o tour público da cena (KG-123) responde do retrato congelado, sem servidor e sem dado vivo.
// Carrega ANTES do visor. Lê window.SCENE_TOUR (o tour-data.js que o scene_tour.py gera) e troca:
//   - fetch: GET ou HEAD de /api/scene e /api/state, na mesma origem da página, respondem pelo retrato; outro GET dá 404; todo outro método
//     (POST, PUT, DELETE...) devolve 405 com {"ok": false}. Nada sai para a rede: o CSP da página traz connect-src 'none';
//   - EventSource: um stub que nasce fechado (readyState 2), nunca conecta e nunca dispara evento.
(function () {
  'use strict';
  const frozen = window.SCENE_TOUR || null;
  const json = (status, body) => new Response(JSON.stringify(body), {
    status, headers: { 'Content-Type': 'application/json; charset=utf-8' } });

  // Só a MESMA origem da página responde pelo retrato, e só em duas formas de caminho: a absoluta que os visores usam
  // (/api/scene) e a relativa à pasta do tour (<pasta>/api/scene). Outra origem, ou o mesmo sufixo sob outro caminho
  // (https://outro.host/x/api/state), dá 404: o shim nunca finge ser um servidor que ele não é.
  const page = new URL(location.href);
  const base = page.pathname.slice(0, page.pathname.lastIndexOf('/') + 1);
  function sameOrigin(url) {
    return url.protocol === page.protocol && url.host === page.host;
  }
  function route(url) {
    if (!frozen || !sameOrigin(url)) return null;
    for (const [name, body] of [['scene', frozen.scene], ['state', frozen.state]]) {
      if (url.pathname === `/api/${name}` || url.pathname === `${base}api/${name}`) return body;
    }
    return null;
  }

  window.fetch = function tourFetch(input, init) {
    const url = new URL(typeof input === 'string' ? input : (input && input.url) || String(input), location.href);
    const method = String((init && init.method) || (input && typeof input === 'object' && input.method) || 'GET').toUpperCase();
    if (method !== 'GET' && method !== 'HEAD') {
      return Promise.resolve(json(405, { ok: false, error: 'frozen tour: read only, nothing is sent' }));
    }
    const body = route(url);
    if (body === null) return Promise.resolve(json(404, { ok: false, error: 'not in the frozen snapshot' }));
    return Promise.resolve(method === 'HEAD' ? new Response(null, { status: 200 }) : json(200, body));
  };

  class FrozenEventSource {
    constructor(url) { this.url = String(url); this.readyState = 2; this.withCredentials = false;
      this.onopen = null; this.onmessage = null; this.onerror = null; }
    addEventListener() {}
    removeEventListener() {}
    dispatchEvent() { return false; }
    close() { this.readyState = 2; }
  }
  FrozenEventSource.CONNECTING = 0; FrozenEventSource.OPEN = 1; FrozenEventSource.CLOSED = 2;
  window.EventSource = FrozenEventSource;
})();
