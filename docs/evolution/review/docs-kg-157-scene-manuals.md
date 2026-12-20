---
branch: docs/kg-157-scene-manuals
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: 991978ec9b79a7de5a72e66cf148eed1be0793d35b3096a2008bd407ca5de557
reviewed_code_sha256: 508578b65bd4d835db3bef3de816738e6556f34481640b425b29aa052b048d13
reviewed_head: 58252f859
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 2
verdict: APPROVED
elenxo: true
reviewer: agente isolado kg157-review (general-purpose, cópia mktemp por git archive, só leitura)
nota: "O refutador leu o código mergeado em c4f24cd6a (este PR não muda código); o texto novo foi conferido no código pelo escritor, afirmação por afirmação. tokens e duração não medidos (0)."
---

# Passada adversarial: `docs/kg-157-scene-manuals`

## O que muda

Só documentação do fechamento do 3D (KG-157, épico KG-113): KB `scene-projection.md` reorganizada por tema, manual
de uso, manual de criação, mapa `docs/onion/scene-map.html` e inventário (2 KBs novas).

## Achados

Revisão final isolada sobre `.claude/utils/scene/` e a KB, veredito APROVADO, nenhum bloqueante. Medido pelo
revisor: famílias `scene` 281 e `scene_tour` 11 verdes; mutantes sem a checagem de Host e sem o padrão URL
pegos pela bancada; servidor ao vivo só em 127.0.0.1, Host estranho 403, travessia de caminho 404, POST e
OPTIONS 405; visor sem `innerHTML` com dado.

- R1 (non-blocking): filtro de texto do tour barra só os padrões que nomeia → KG-159.
- R2 (non-blocking): tour público perde `prop`/`about` (e as ofertas) → KG-159; a frase falsa da KB foi corrigida aqui.
- R3 (non-blocking): a bancada são duas famílias (`scene,scene_tour`) → corrigido nos três documentos.
- R4 (non-blocking): dois cabeçalhos Host, vale o primeiro → KG-159.
- L1, L2, L3: limites (abaixo).

O escritor também corrigiu seis afirmações da KB antiga que não conferiam com o código (Origin, transições no 2D,
regex de token, texto da faixa âmbar, soma de mutantes da fatia 12, rótulos repetidos da bancada).

## Mutantes

Nenhum novo: o PR não muda código. Os mutantes do revisor (Host e URL) foram rodados na cópia e pegos.

## Limites declarados

- L1: `ThreadingHTTPServer` sem teto de threads; só o loopback limita.
- L2: o servidor não confere `Origin`; a barreira é o Host, só GET/HEAD, sem CORS.
- L3: nome de pessoa ou cliente fora do `members.yaml` não é visto pelo filtro do tour.
- Telas próprias de vazio e erro no visor ainda não existem → KG-160.
