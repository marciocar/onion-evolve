#!/usr/bin/env bash
# ===========================================================================
# radar-age.sh — a RÉGUA da idade dos eixos do radar de mundo, num lugar só (KG-280, 2026-12-21).
#
# Por que existe: a REGRA 65 (Radar de mundo com baseline DATADA por eixo) media a idade e o limiar dentro do
# lint-artifacts.sh, e o radar-stale-cards.sh (o eixo vencido vira card pronto na batida da batuta) precisa da MESMA
# régua. Copiar o 45 ou a conversão de data abriria duas réguas que divergem em silêncio. Os dois consumidores fazem
# `source` deste arquivo; o número mora aqui e em nenhum outro lugar do código.
#
# Funções (só define, não roda nada ao ser carregado):
#   radar_stale_days          imprime o limiar em dias (RADAR_STALE_DAYS, padrão 45)
#   radar_date_epoch <data>   AAAA-MM-DD → epoch (GNU date -d → BSD date -j → awk mktime); imprime 0 quando o
#                             ambiente não sabe converter (o chamador declara «idade não medida», nunca «em dia»)
# ===========================================================================

radar_stale_days() {
  printf '%s\n' "${RADAR_STALE_DAYS:-45}"
}

radar_date_epoch() {
  local d="$1" e=""
  e=$(LC_ALL=C date -d "${d}" +%s 2>/dev/null \
    || LC_ALL=C date -j -f '%Y-%m-%d' "${d}" +%s 2>/dev/null \
    || awk -v d="${d}" 'BEGIN{split(d,a,"-"); print mktime(a[1]" "a[2]" "a[3]" 12 0 0)}' 2>/dev/null \
    || echo 0)
  case "${e}" in ''|*[!0-9-]*) e=0 ;; esac
  printf '%s\n' "${e}"
}
