// Autoteste da página no navegador de verdade. Só carrega com &autoteste=1 no endereço.
// Nunca envia nada a uma sessão: redesenha, digita em campos, simula pointerdown/pointerup e reaplica
// o retrato do servidor (só leitura). O resultado vai para o status do topo e, se falhar, para o aviso.
"use strict";
(async () => { try {
  const P = window.__podium, $ = id => document.getElementById(id), results = [];
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const check = (name, ok, detail) => results.push({name, ok: !!ok, detail});
  // Só no laboratório (&escteste=1 no endereço): clica a opção recomendada da 1ª escalada e confere que
  // a sessão recebeu a resposta. ENVIA de verdade, por isso nunca roda sem o parâmetro.
  if (P.escteste) {
    for (let i = 0; i < 25 && !document.querySelector(".esc .opt.rec"); i++) await sleep(200);
    const rec = document.querySelector(".esc .opt.rec"), sid = rec && rec.dataset.esc;
    if (rec) rec.click();
    let c = null;
    for (let i = 0; i < 40; i++) { await sleep(250); c = await (await fetch("/api/sessions/" + sid, {headers: {"X-Podium-Token": sessionStorage.getItem("podium-token") || ""}})).json(); if ((c.pending || {}).answered || c.state !== "waiting_question") break; }
    check("clicar a opção recomendada responde a pergunta da sessão", !!rec && c && ((c.pending || {}).answered || c.state !== "waiting_question"), c && c.state);
    check("a escalada some da tela inicial", !document.querySelector(`.esc [data-esc="${sid}"]`));
  }
  // a casa é a tela da Mestra (F10.4): sem sessão escolhida, confere a tela inicial e abre a 1ª faixa
  for (let i = 0; i < 25 && !document.querySelector("#card .head"); i++) await sleep(200);
  check("abre na tela da Mestra", !P.state().sel && !!document.querySelector("#card .head.home"));
  const firstStrip = document.querySelector('#racklist .strip:not([data-id=""])');
  if (!$("reply") && firstStrip) P.select(firstStrip.dataset.id);
  for (let i = 0; i < 50 && !$("reply"); i++) await sleep(200);
  if (!$("reply")) { $("live").textContent = "autoteste: o cartão não carregou"; return; }

  // 1) editor de respostas rápidas sobrevive a redesenhos (evento da sessão chegando)
  await P.onAction("quickedit");
  const qt = $("quicktext");
  qt.value = "linha A\nlinha B"; qt.focus(); qt.setSelectionRange(3, 3);
  for (let i = 0; i < 3; i++) P.renderCard();
  const qt2 = $("quicktext");
  check("✎ mantém o texto", qt2 && qt2.value === "linha A\nlinha B", qt2 && qt2.value);
  check("✎ mantém foco e cursor", qt2 && document.activeElement === qt2 && qt2.selectionStart === 3,
        document.activeElement && document.activeElement.id);
  await P.onAction("quickedit");  // fecha sem salvar

  // 2) caixa de resposta idem
  const r = $("reply"); r.value = "rascunho do maestro"; r.focus(); r.setSelectionRange(4, 4);
  P.renderCard();
  check("resposta mantém texto e cursor", $("reply").value === "rascunho do maestro" && $("reply").selectionStart === 4);
  $("reply").value = "";

  // 3) nada de redesenho entre pointerdown e pointerup
  const btn = document.querySelector('#card [data-act="park"]');
  btn.dispatchEvent(new PointerEvent("pointerdown", {bubbles: true}));
  P.renderCard();
  check("clique segura o redesenho", btn.isConnected && P.state().pointerHeld);
  btn.dispatchEvent(new PointerEvent("pointerup", {bubbles: true}));
  await sleep(80);
  check("redesenho adiado acontece depois do clique", !btn.isConnected && !P.state().pointerHeld);

  // 4) formulário de nova sessão sobrevive a uma reconexão
  const before = P.state().sel;
  $("newbtn").click();
  $("nn").value = "minha-sessao";
  const snap = await (await fetch("/api/sessions", {headers: {"X-Podium-Token": sessionStorage.getItem("podium-token") || ""}})).json();
  P.applySnapshot(snap); P.renderCard();
  check("nova sessão continua aberta após reconexão", $("nf") && $("nn").value === "minha-sessao" && P.state().sel === null);
  P.select(before);

  // 4b) fila recolhível e "Próxima" só para quem precisa de ação, da espera mais antiga para a mais nova
  const h = document.querySelector('[data-grp="wait"]');
  const before5 = document.querySelectorAll("#rack .strip").length;
  h.click();
  check("recolher um grupo esconde as faixas dele", document.querySelectorAll("#rack .strip").length < before5 || before5 === 0);
  document.querySelector('[data-grp="wait"]').click();
  $("rackmin").click();
  check("recolher a coluna deixa só os contadores", document.body.classList.contains("rack-min") && !document.querySelector("#rack .strip"));
  $("rackmin").click();
  check("expandir a coluna volta as faixas", !document.body.classList.contains("rack-min"));
  const list = P.actionable();
  const passive = list.filter(s => s.wait_kind && ["deploy", "none"].includes(s.wait_kind.key));
  const sorted = list.every((s, i) => i === 0 || (list[i - 1].state_since || 0) <= (s.state_since || 0));
  check("Próxima ignora Acompanhando e Sem pendência", passive.length === 0);
  check("Próxima vai da espera mais antiga para a mais nova", sorted);

  // 4b2) com tarefa em segundo plano, a sessão não espera você: grupo próprio, fora da contagem
  const firstOther = document.querySelector('#racklist h2.grp:not([data-grp="wait"])');
  const waitIds = []; for (let n = document.querySelector('[data-grp="wait"]')?.nextElementSibling; n && n !== firstOther; n = n.nextElementSibling) if (n.classList.contains("strip")) waitIds.push(n.dataset.id);
  check("Esperando você não lista quem só acompanha uma tarefa", waitIds.every(id => !(P.sessions?.get?.(id)?.background || []).length) && !P.actionable().some(s => (s.background || []).length),
        waitIds.join(","));

  // 4c) busca, agrupar pela etiqueta, compacto, ícone da aba e J/K
  const all = document.querySelectorAll("#racklist .strip").length;
  const q = $("q"); q.value = "zzzz-nada-casa"; q.dispatchEvent(new Event("input"));
  check("busca sem resultado esvazia a fila", document.querySelectorAll("#racklist .strip").length === 0);
  const first = P.actionable()[0];
  if (first) { q.value = (first.title || "").slice(0, 8); q.dispatchEvent(new Event("input"));
    check("busca pelo título acha a sessão", !!document.querySelector(`#racklist .strip[data-id="${first.session_id}"]`)); }
  q.value = ""; q.dispatchEvent(new Event("input"));
  check("limpar a busca volta tudo", document.querySelectorAll("#racklist .strip").length === all);
  document.querySelector('[data-view="group"]').click();
  check("agrupar pela etiqueta cria subgrupos", document.querySelectorAll("#racklist h3.sub").length > 0 || P.actionable().length === 0);
  document.querySelector('[data-view="group"]').click();
  document.querySelector('[data-view="compact"]').click();
  const s1 = document.querySelector("#racklist .strip .s");
  check("compacto esconde o resumo", document.body.classList.contains("compact") && (!s1 || getComputedStyle(s1).display === "none"));
  document.querySelector('[data-view="compact"]').click();
  check("ícone da aba mostra a contagem", P.state().faviconN === P.actionable().length && $("favicon").href.startsWith("data:image/png"));
  const strips = [...document.querySelectorAll("#racklist .strip")];
  if (strips.length > 1) {
    P.select(strips[0].dataset.id); document.activeElement.blur && document.activeElement.blur();
    document.dispatchEvent(new KeyboardEvent("keydown", {key: "j", bubbles: true}));
    check("J desce para a próxima faixa", P.state().sel === strips[1].dataset.id);
    document.dispatchEvent(new KeyboardEvent("keydown", {key: "k", bubbles: true}));
    check("K sobe", P.state().sel === strips[0].dataset.id);
  }

  // 4d) colar texto grande vira anexo .txt com marcador; mensagem longa vai inteira para arquivo
  for (let i = 0; i < 50 && !$("reply"); i++) await sleep(100);  // o J/K acima troca de cartão, e ele carrega por fetch
  const rb = $("reply"); rb.value = "analise isto: "; rb.focus(); rb.setSelectionRange(14, 14);
  const dt = new DataTransfer(); dt.setData("text/plain", Array.from({length: 300}, (_, i) => "linha de log " + i).join("\n"));
  rb.dispatchEvent(new ClipboardEvent("paste", {clipboardData: dt, bubbles: true, cancelable: true}));
  for (let i = 0; i < 30 && !document.querySelector(".thumbs figure.txt"); i++) await sleep(100);
  check("colar texto grande vira anexo", !!document.querySelector(".thumbs figure.txt"));
  check("no lugar da colagem fica o marcador", $("reply").value === "analise isto: [texto colado 1]", $("reply").value);
  const att = (P.attachments.get(P.state().sel) || []).find(a => a.kind === "text");
  check("o anexo aponta um .txt de 300 linhas", att && att.path.endsWith(".txt") && att.lines === 300);
  document.querySelector(".thumbs figure.txt .rm").click();
  check("remover o anexo tira o marcador", $("reply").value === "analise isto: " && !document.querySelector(".thumbs figure.txt"));
  $("reply").value = ""; P.renderCard();
  const big = await P.fitForSend("x".repeat(30 * 1024)), small = await P.fitForSend("oi");
  check("mensagem longa vai para arquivo", /\.txt$/.test(big) && big.length < 400 && small === "oi");

  // 4e) barra de resposta presa no rodapé e foco na caixa ao trocar de sessão (não no J/K)
  const cardEl = $("card"); cardEl.scrollTop = 0; await sleep(50);
  const barR = document.querySelector("#card .bar").getBoundingClientRect();
  check("a barra fica no fim da tela mesmo rolando para cima", Math.abs(barR.bottom - window.innerHeight) < 4 && document.scrollingElement.scrollHeight <= window.innerHeight + 1,
        `bar.bottom=${Math.round(barR.bottom)} janela=${window.innerHeight} página=${document.scrollingElement.scrollHeight}`);
  // cartão curto (o print do maestro): a barra desce até o fim da tela, não para logo abaixo do chat
  const hidden = [...cardEl.children].filter(x => !x.classList.contains("bar"));
  hidden.forEach(x => { x.dataset.st = x.style.display; x.style.display = "none"; });
  const shortR = document.querySelector("#card .bar").getBoundingClientRect();
  hidden.forEach(x => { x.style.display = x.dataset.st; delete x.dataset.st; });
  check("cartão curto: a barra fica no fim da tela", Math.abs(shortR.bottom - window.innerHeight) < 4, `bar.bottom=${Math.round(shortR.bottom)} janela=${window.innerHeight}`);
  const sl = [...document.querySelectorAll("#racklist .strip")];
  if (sl.length > 1) {
    document.activeElement.blur && document.activeElement.blur();
    sl[1].click();
    for (let i = 0; i < 50 && document.activeElement?.id !== "reply"; i++) await sleep(100);
    check("clicar numa sessão já foca a caixa de resposta", document.activeElement?.id === "reply" || !$("reply"), document.activeElement && document.activeElement.id);
    document.activeElement.blur();
    document.dispatchEvent(new KeyboardEvent("keydown", {key: "j", bubbles: true}));
    await sleep(600);
    check("J/K não prende o foco na caixa", document.activeElement?.id !== "reply");
  }

  // 5) teclas
  const k = (key, o = {}) => P.keyIntent({key, ctrlKey: false, metaKey: false, shiftKey: false, isComposing: false, ...o}, !!o.ac);
  check("Enter envia", k("Enter") === "send");
  check("Shift+Enter quebra a linha", k("Enter", {shiftKey: true}) === null);
  check("Ctrl+Enter envia", k("Enter", {ctrlKey: true}) === "send");
  check("Ctrl+Shift+Enter envia e vai para a próxima", k("Enter", {ctrlKey: true, shiftKey: true}) === "sendnext");
  check("Enter com a lista de comandos aberta escolhe o comando", k("Enter", {ac: true}) === "ac-accept");
  check("acento em composição não envia", k("Enter", {isComposing: true}) === null);

  const ok = results.filter(x => x.ok).length;
  const box = document.createElement("pre");  // elemento próprio: o status do topo é redesenhado
  box.id = "selftest-result"; box.className = "selftest";
  box.textContent = `autoteste: ${ok}/${results.length} ok\n` + results.map(x => (x.ok ? "✔ " : "✘ ") + x.name + (x.ok || !x.detail ? "" : ` (${x.detail})`)).join("\n");
  document.body.appendChild(box);
} catch (e) { const b = document.createElement("pre"); b.id = "selftest-result"; b.className = "selftest"; b.textContent = "autoteste quebrou: " + e.message + "\n" + e.stack; document.body.appendChild(b); } })();
