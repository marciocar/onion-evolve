// Autoteste da página no navegador de verdade. Só carrega com &autoteste=1 no endereço.
// Nunca envia nada a uma sessão: redesenha, digita em campos, simula pointerdown/pointerup e reaplica
// o retrato do servidor (só leitura). O resultado vai para o status do topo e, se falhar, para o aviso.
"use strict";
(async () => {
  const P = window.__podium, $ = id => document.getElementById(id), results = [];
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const check = (name, ok, detail) => results.push({name, ok: !!ok, detail});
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
})();
