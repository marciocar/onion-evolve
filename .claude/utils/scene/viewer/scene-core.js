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

  // factsOf(a): as linhas do painel; a próxima ação entra junto, dita pela mesma describe
  function factsOf(a) {
    const d = describe(a), f = [['Estado', d.t]];
    if (a.next) f.push(['Próxima ação', `${{ you: 'você', agent: 'a sessão', system: 'o sistema' }[a.next.who] || a.next.who}: ${a.next.label} (${a.next.kind})`]);
    f.push(['Classe medida', a.class || '—'], ['Linhas casadas', String(a.matches ?? 0)]);
    if (a.row) for (const [k, v] of Object.entries(a.row)) if (v) f.push([k, v]);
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

  window.SceneCore = { describe, yourMove, factsOf, renderYourMove };
})();
