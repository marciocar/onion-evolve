---
branch: fix/kg-hooks-vhost-pinned
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: d58bea4a35a389b4977cd966b0a8c187dc1c879c6281ffab73503284f76df1df
reviewed_code_sha256: 36753b13831656b673653b624ab1c96349993a2ab061ae1f50b1d2fd5f742eef
reviewed_head: 829d77405bb614e542d365b1736d35e31ee6df0b
findings_total: 3
findings_real: 3
findings_blocking: 1
tokens: 109735
duration_min: 10
findings_fixed: 3
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "leitura isolada da primeira forma (linha fixada num commit), aprovada com dois achados menores; o lint reprovou essa forma; a segunda (etiqueta) foi lida por outro leitor isolado"
nota: ""
---

# Passada adversarial: `fix/kg-hooks-vhost-pinned`

## O que muda

A linha do hooks.caddy na lista dos sites de serviço lê a etiqueta caddy-live do repo dele, que marca o que está no ar, e
não a main. A main de lá ganhou duas rotas para portas fora da lista, e o install recusava todos os sites. Nenhuma rota
pública nova entra.

## Achados

1. Bloqueante, achado pelo lint: a primeira forma punha o código de um commit de repo privado num arquivo público (REGRA
   121 (Grafo novo ou tocado não cita repositório não conferível por terceiro)). Curado: a ref é uma etiqueta com nome.
2. Correção e desligamento feitos na main de lá não chegam sozinhos ao ar, e o `--check` segue verde. Curado: o comentário
   da lista diz isso, e a dona do repo move a etiqueta sem PR no core.
3. O cabeçalho da lista afirmava que toda ref é a do ramo padrão. Curado: diz a exceção.

## Mutantes

Nenhum: o diff é uma linha de dados e comentário. A prova é o ensaio do install: rc 2 na base, rc 0 no ramo.

## Limites declarados

- O ensaio não valida o site que tem segredo e ainda não está no ar (worlds); o install valida.
- Etiqueta se move. O que ela traz passa pelo mesmo juiz de hosts e portas da lista a cada install.
- Sem a etiqueta no clone, a fonte vira pendente e o site no ar fica como está.
- A etiqueta pode apontar para um commit que não passou pela main de lá. Hosts e portas seguem limitados; caminhos e
  cabeçalhos do serviço que já está no ar, não. Quem a move é a dona do repo, que avisa antes.
- O install lê a etiqueta do clone desta máquina. Movida por outro clone, só chega com
  `git fetch origin +refs/tags/caddy-live:refs/tags/caddy-live`.
