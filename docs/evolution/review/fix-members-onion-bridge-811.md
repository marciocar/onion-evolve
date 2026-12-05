---
branch: fix/members-onion-bridge-811
pr: pendente
date: 2026-12-05
reviewed_diff_sha256: 26a6f359a8d9550cf02292d12ba937f09809a8379c22130c3ca6a55ff9880c0e
reviewed_code_sha256: a37725371287f17f0e07e9cf6c4741994df3e51c4db12a6d3a7ace2c389899fc
reviewed_head: 701e048cf
findings_total: 14
findings_real: 9
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "4 refutadores isolados só leitura (subagentes general-purpose, mktemp -d), mais 4 revisores do pre-pr"
nota: "tokens e duration_min não medidos por rodada (0). A 1ª e a 2ª passada refutaram, e as curas entraram no mesmo PR; a passada final sobre 84a9179c9 deu NÃO REFUTADA; o head 701e048cf só soma o carimbo do ciclo e este resíduo (delta sem código)."
---

# Passada adversarial: `fix/members-onion-bridge-811`

## O que muda

- `docs/evolution/federation/members.yaml`: o repo `marciocar/onion-bridge` entra como membro `onion-bridge`, com
  `kind: method`, `class: internal`, `onion_version: n/a`, alias `onion-vps-bridge` e `owner_session: onion-messaging`.
  A dona é uma PROPOSTA a confirmar pelo maestro no merge, porque o selo D_BACKBONE_OWNER_1112 cobre os conectores do
  bridge, não o repo inteiro. Entra também a nota do membro `metagamify`: os containers locais e os 3 volumes saíram da
  VPS em 05/12, por decisão do maestro e sem cópia; o compose do clone ainda os declara.
- `ecosystem-naming-map.md`: a linha do bridge, conforme «não», com alias e gatilho de rename, como o vigia.
- `.claude/utils/orchestration/ownership.sh` (`_own_find`): quando todos os acertos de um nome declaram aquela
  owner_session, o nome casa a casa da dona (o membro cujo id é o nome). Fora disso continua ambíguo.
- `ops/session-open.sh` (`roster`): o `--all` abre a sessão dona de vários repos só na casa dela.
- Bancada `session_open`: casos dn1 a dn5, cada um com mutante.
- Grafo `agent-repo-ownership-2026-11`: o nó D_ONION_BRIDGE_MEMBER_1205 e a aresta CONSTRAINS.

## Achados

1. **Real, curado (1ª passada).** Com o registro novo, `ownership.sh who onion-messaging` saía ambíguo (rc 2) e o
   `session-open --all` listava a sessão duas vezes. O mesmo já acontecia com a onion-vps-ops e os repos de serviço.
   Cura: o desempate pela casa e o filtro do roster (dn1, dn2).
2. **Real, curado (1ª).** A frase do mapa «só os serviços da VPS e o vigia são internal» ficou defasada. Corrigida.
3. **Real, curado (1ª).** O nó D_PIECE_FIELD_NOT_KIND_1112 dizia que o bridge não virou membro. O nó novo o refina.
4. **Real, declarado (1ª, com reforço na final).** O selo cobre os conectores, não o repo inteiro. A posse vai como
   proposta no members.yaml e no nó, e o merge é do maestro.
5. **Real, curado (2ª passada).** O desempate escolhia um membro de outra sessão e o who e o preflight respondiam pela
   sessão errada. Cura: todos os acertos têm de ser da sessão (dn3).
6. **Real, curado (2ª).** A aresta SUPERSEDES deveria ser CONSTRAINS, como o radar avisava. Trocada.
7. **Real, curado (final de 65e0d7209).** Um acerto cujo nome só vinha da pasta contava como da sessão. Cura: o
   desempate exige a owner_session declarada (dn4).
8. **Real, curado (final de 65e0d7209).** O mapa marcava o bridge como conforme. Agora diz «não», com o alias da unit
   systemd.
9. **Real, curado (revisores do pre-pr).** Faltava o caso da sessão de vários repos sem casa (dn5) e o texto do
   `_own_find` e do `session-open.sh` sobre o desempate. Também havia a SYNTHESIS defasada.
10. Não reais ou fora do escopo: a varredura da família, contestada pelo refutador dela, deixou de pé a conclusão de
    registrar só o bridge. Ele corrigiu a classificação de dois repos ligados a cliente e somou um repo vazio à lista.

## Mutantes

- dn1: tirar o desempate deixa o nome ambíguo, e o caso reprova.
- dn2: imprimir toda linha no roster abre a sessão também no repo de serviço, e o caso reprova.
- dn3: trocar a conferência de todos os acertos por `true` responde pela sessão errada, e o caso reprova.
- dn4: voltar a conferência para o nome derivado (`$4`) aceita a casa que não declara a sessão, e o caso reprova.
- dn5: exigir a casa sempre faz sumir a sessão sem casa do `--all`, e o caso reprova.
- O refutador final reaplicou à mão os mutantes de dn3 e dn4 sobre 84a9179c9 e confirmou as mortes.

## Limites declarados

- Qualquer sessão aberta num clone do bridge pode mergear o bridge, porque a catraca decide pela pasta. É o mesmo
  desenho dos repos de serviço da VPS. Hoje não há sessão em clone do bridge (medido em `/proc/*/cwd`).
- A onion-vps-ops deixa de ser ambígua: a retomada sem `--resume` passa a usar a casa dela, e não a pasta da conversa
  pelo título. Funciona hoje, porque a conversa nasceu no checkout principal.
- O roster marca a casa sem exigir owner_session, mas o `ownership.sh list` só emite membros com owner_session. Por isso
  a casa sem dona declarada nunca chega ao roster.
- A SYNTHESIS diz que o bridge virou membro com aquela owner_session sem repetir a ressalva de proposta. O members.yaml
  e o nó a carregam.
- Os resíduos de PRs antigos que dizem «o bridge não é membro» são registro histórico e não foram reescritos.
- Ficaram fora do registro os repos da família sem dono e papel claros (lista no corpo do PR e no card). Há uma brecha
  de doutrina: onion-zed, onion-devin-windsurf e onion-first-legacy são públicos ou legados com prefixo onion- e estão
  fora dos três regimes do CLAUDE.md. A pergunta vai ao maestro.
