#!/usr/bin/env bash
# A instalação do envio do retrato (KG-vps-450), em três blocos de colar. Core-only. Quem roda é o maestro, no terminal
# dele: criar acesso é ato dele, e nenhuma sessão passa --apply aqui. O texto para ele está em ops/pulse-share-setup.md.
#
#   [notebook]  bash ops/pulse-share-setup.sh key --apply                          cria a chave e mostra a pública
#   [VPS]       sudo bash ops/pulse-share-setup.sh vps '<chave pública>' [--apply]    usuário, recebedor, chave, atalho
#   [notebook]  bash ops/pulse-share-setup.sh notebook --host H --port P [--apply] apelido e as três provas
#   desfazer:   … vps --undo [--apply]   ·   … notebook --undo [--apply]
#
# Sem --apply é ENSAIO: confere e imprime os comandos, sem mudar nada. Com --apply, imprime cada comando antes de rodar e
# para na primeira falha. Repetir é seguro: o que já está certo fica, e o que existe e não é daqui faz parar.
# Este script não agenda nada: ligar o envio é o ops/pulse-share-timer.sh, depois das provas.
#
# rc  0 ok · 1 um passo falhou · 2 uso · 3 conferência recusou, nada foi mudado
set -uo pipefail
U=onion-pulse
SUM=7d18a36998b2c9cfa5d3d757aa067acbf06748e57ceca2f52ae199df96e4ea1c   # ops/pulse-share.py; a bancada cobra a igualdade
SRC="$(cd "$(dirname "$0")" && pwd)/pulse-share.py"
APPLY=0 UNDO=0 KEY="" HOST="" PORT=""
CMD="${1:-}"; [ $# -eq 0 ] || shift

stop() { echo "❌ PARE: $2" >&2; exit "$1"; }
act() {  # imprime o comando; com --apply, roda e para na primeira falha
  printf '  $'; printf ' %q' "$@"; echo
  [ "$APPLY" = 0 ] || "$@" || stop 1 "o comando acima falhou. O que já foi feito ficou: corrija e repita, ou use --undo"
}
fim() { if [ "$APPLY" = 1 ]; then echo "✅ $1"; else echo "ENSAIO: nada foi mudado. Para valer, repita com --apply."; fi; }

while [ $# -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1 ;;
    --undo) UNDO=1 ;;
    --host) HOST="${2:-}"; shift ;;
    --port) PORT="${2:-}"; shift ;;
    -*) stop 2 "opção desconhecida: $1" ;;
    *) [ -z "$KEY" ] || stop 2 "sobrou argumento: a chave vai entre aspas simples"; KEY="$1" ;;
  esac
  shift || break
done

# ── notebook: a chave ────────────────────────────────────────────────────────────────────────────────────────────────
key_ours() {  # sem chave nenhuma, ou o par que este script criou; meia chave ou chave de outra coisa faz parar
  { [ ! -e "$1" ] && [ ! -e "$1.pub" ]; } || { [ -s "$1" ] && grep -qE "^ssh-ed25519 [^ ]+ $U\$" "$1.pub" 2>/dev/null; } \
    || stop 3 "$1 existe e não é o par criado aqui: tire-o do caminho à mão e repita"
}
do_key() {
  local k="$HOME/.ssh/$U"
  key_ours "$k"
  if [ -e "$k" ]; then echo "a chave já existe; não crio outra"
  else act ssh-keygen -q -t ed25519 -N '' -C "$U" -f "$k"; fi
  if [ -s "$k.pub" ]; then echo; echo "Copie esta linha para a VPS (é pública):"; cat "$k.pub"; else fim "chave criada"; fi
}

# ── VPS ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
# Fora do root, só a bancada: PULSE_SETUP_ROOT põe tudo numa pasta dela. Como root ele é ignorado, e o PATH é fixo.
if [ "$(id -u)" = 0 ]; then R=""; PATH=/usr/sbin:/usr/bin:/sbin:/bin; OWN=(-o root -g root); OWNU=(-o "$U" -g "$U")
else R="${PULSE_SETUP_ROOT:-}"; OWN=(); OWNU=(); fi
LIB=/usr/local/lib/onion-pulse VAR=/var/lib/onion-pulse
FORCED="/usr/bin/python3 -I $LIB/pulse-share.py receive --machine notebook --dir $VAR"

vps_link() {  # o atalho na pasta de quem roda a cena: o usuário que chamou o sudo
  SCENE="${SUDO_USER:-}"
  [ -n "$SCENE" ] && [ "$SCENE" != root ] || stop 3 "rode com sudo a partir do usuário que roda a cena, não direto como root"
  local h; h="$(getent passwd "$SCENE" | cut -d: -f6)"
  [ -n "$h" ] || stop 3 "não achei a pasta do usuário $SCENE"
  LINK="$R$h/.local/state/onion/pulse-remote"
}
vps_ours() {  # 0 = o usuário existe e é o deste script; 1 = não existe; existe e é outro = para
  local line; line="$(getent passwd "$U")" || return 1
  case "$line" in *":$LIB:/bin/sh") return 0 ;; esac
  stop 3 "o usuário $U já existe e não foi criado por este script"
}
vps_sshd() {
  local t; t="$(sshd -T -C "user=$U,host=localhost,addr=127.0.0.1" 2>/dev/null)" || stop 3 "não consegui ler a configuração do sshd"
  local want
  for want in 'usepam yes' 'strictmodes yes' 'pubkeyauthentication yes' 'forcecommand none'; do
    grep -qixF -- "$want" <<< "$t" || stop 3 "o sshd não está com «$want»"
  done
  grep -qiE '^authorizedkeysfile (.* )?\.ssh/authorized_keys( |$)' <<< "$t" || stop 3 "o sshd não lê .ssh/authorized_keys"
  ! grep -qiE '^(allow|deny)(users|groups) ' <<< "$t" || stop 3 "o sshd limita quem entra (allow/deny): mudar isso é outra decisão"
  echo "  ok: sshd"
}
do_vps() {
  [ "$(id -u)" = 0 ] || [ -n "$R" ] || stop 2 "rode com sudo"
  vps_link; local p
  if [ "$UNDO" = 1 ]; then
    echo "Desfazer na VPS (a 1ª linha já corta o acesso):"
    if ! vps_ours; then
      echo "  o usuário $U não existe"
      for p in "$LIB" "$VAR"; do [ ! -e "$R$p" ] || stop 3 "$R$p existe sem o usuário $U: não veio deste script, e eu não apago"; done
    fi
    act rm -f "$R$LIB/.ssh/authorized_keys"
    if [ -L "$LINK" ] && [ "$(readlink "$LINK")" = "$VAR" ]; then act rm "$LINK"; else echo "  sem atalho nosso em $LINK"; fi
    act rm -rf "$R$LIB" "$R$VAR"
    if vps_ours; then act userdel "$U"; fi   # por último: parado antes dele, o desfazer pode ser repetido
    fim "desfeito"; return
  fi
  [[ "$KEY" =~ ^ssh-ed25519\ (AAAAC3NzaC1lZDI1NTE5AAAA[A-Za-z0-9+/]{44})(\ [A-Za-z0-9._@-]+)?$ ]] \
    || stop 2 "falta a chave pública, entre aspas simples: a linha do bloco 1, que começa com ssh-ed25519"
  local line="restrict,command=\"$FORCED\" ssh-ed25519 ${BASH_REMATCH[1]} $U" new=1 p out
  echo "Conferências:"
  vps_sshd
  [ -x /usr/bin/python3 ] || stop 3 "não há /usr/bin/python3"
  [ "$(sha256sum < "$SRC" | cut -d' ' -f1)" = "$SUM" ] || stop 3 "o recebedor não é o desta versão: atualize a main e confira"
  echo "  ok: soma do recebedor"
  if vps_ours; then new=0; echo "  ok: o usuário já existe e é o nosso"; fi
  for p in "$R$LIB" "$R$LIB/.ssh" "$R$VAR"; do
    [ ! -L "$p" ] || stop 3 "$p é um atalho, e devia ser pasta"
    [ ! -e "$p" ] || [ "$new" = 0 ] || stop 3 "$p já existe sem o usuário $U: não veio deste script"
  done
  if [ -e "$R$LIB/.ssh/authorized_keys" ] && [ "$(cat "$R$LIB/.ssh/authorized_keys")" != "$line" ]; then
    stop 3 "já há outra chave instalada. Para trocar, rode antes com --undo"
  fi
  if [ -L "$LINK" ] && [ "$(readlink "$LINK")" = "$VAR" ]; then p=ok
  elif [ -e "$LINK" ] || [ -L "$LINK" ]; then stop 3 "já existe algo em $LINK que não veio deste script"
  else p=""; fi
  echo "Passos:"
  [ "$new" = 0 ] || act useradd --system --no-create-home --home-dir "$LIB" --shell /bin/sh --password '*' "$U"
  act install -d "${OWN[@]}" -m 0755 "$R$LIB" "$R$LIB/.ssh"
  act install "${OWN[@]}" -m 0755 "$SRC" "$R$LIB/pulse-share.py"
  if [ "$APPLY" = 1 ] && [ "$(sha256sum < "$R$LIB/pulse-share.py" | cut -d' ' -f1)" != "$SUM" ]; then
    rm -f "$R$LIB/pulse-share.py"; stop 1 "o recebedor mudou durante a instalação, e eu o tirei"
  fi
  act install -d "${OWNU[@]}" -m 0755 "$R$VAR"
  if [ "$p" != ok ]; then
    act runuser -u "$SCENE" -- mkdir -p "$(dirname "$LINK")"
    act runuser -u "$SCENE" -- ln -s "$VAR" "$LINK"
  fi
  # a chave por último: antes dela, ninguém entra
  echo "  linha da chave: $line"
  act install "${OWN[@]}" -m 0644 /dev/stdin "$R$LIB/.ssh/authorized_keys" <<< "$line"
  if [ "$APPLY" = 1 ]; then
    out="$(runuser -u "$U" -- /bin/sh -c "$FORCED" < /dev/null)"
    [ "$out" = "refused not-json" ] || stop 1 "o recebedor instalado respondeu «$out», e devia recusar uma entrada vazia"
    echo "  ok: o recebedor instalado recusa uma entrada vazia"
  fi
  fim "a VPS está pronta: siga para o bloco 3, no notebook"
}

# ── notebook: apelido e provas ───────────────────────────────────────────────────────────────────────────────────────
C1="# >>> onion-pulse (ops/pulse-share-setup.sh)" C2="# <<< onion-pulse"
cfg_pair() {  # os nossos marcadores: nenhum, ou um par em ordem. Sem o do fim, tirar o bloco levaria o resto do arquivo
  [ ! -f "$1" ] || awk -v a="$C1" -v b="$C2" '$0==a{x=x "a"} $0==b{x=x "b"} END{exit !(x=="" || x=="ab")}' "$1" \
    || stop 3 "os marcadores do onion-pulse em $1 não formam um par: tire à mão o bloco dele, com as duas linhas, e repita"
}
cfg_strip() { [ ! -f "$1" ] || awk -v a="$C1" -v b="$C2" '$0==a{s=1} !s{print} $0==b{s=0}' "$1"; }
cfg_write() {  # troca o conteúdo sem trocar o arquivo: atalho e permissão ficam como estão
  local f="$1" t; t="$(mktemp)" || return 1
  cat > "$t" && { [ ! -f "$f" ] || [ -e "$f.bak-onion-pulse" ] || cp -p "$f" "$f.bak-onion-pulse"; } && ( umask 077; cat "$t" > "$f" ); local rc=$?
  rm -f "$t"; return "$rc"
}
do_notebook() {
  local f="$HOME/.ssh/config" k="$HOME/.ssh/$U" block body out rc w t
  key_ours "$k"
  cfg_pair "$f"; body="$(cfg_strip "$f")"
  if [ "$UNDO" = 1 ]; then
    echo "Antes, desligue o agendador: bash ops/pulse-share-timer.sh uninstall --apply"
    [ "$APPLY" = 0 ] || [ ! -f "$f" ] || cfg_write "$f" <<< "$body" || stop 1 "não consegui escrever $f"
    echo "  tira o apelido $U de $f"
    act rm -f "$k" "$k.pub"
    fim "desfeito no notebook"; return
  fi
  [[ "$HOST" =~ ^[A-Za-z0-9][A-Za-z0-9.:-]*$ ]] || stop 2 "falta --host com o endereço da VPS"
  [[ "$PORT" =~ ^[1-9][0-9]{0,4}$ ]] && [ "$PORT" -le 65535 ] || stop 2 "falta --port com a porta do SSH da VPS, de 1 a 65535"
  [ -s "$k" ] || stop 3 "não há a chave $k: rode antes o bloco 1"
  ! grep -qiE "^[[:space:]]*Host[[:space:]=](.*[[:space:]=\"])?$U([[:space:]\"]|\$)" <<< "$body" \
    || stop 3 "$f já tem um apelido $U escrito à mão: tire-o antes"
  block="$(printf '%s\n' "$C1" "Host $U" "  HostName $HOST" "  Port $PORT" "  User $U" "  IdentityFile $k" \
    "  IdentitiesOnly yes" "  IdentityAgent none" "  ControlPath none" "Match all" "$C2")"
  echo "No topo de $f (o que vem antes vale mais no ssh):"; printf '%s\n' "$block"
  # o ssh lê o arquivo novo numa cópia antes da troca: um erro nele pararia todo ssh e git desta máquina
  t="$(mktemp)" || stop 1 "não criei a cópia de conferência"; printf '%s\n%s\n' "$block" "$body" > "$t"; rc=0
  ssh -G -F "$t" "$U" >/dev/null || rc=$?; rm -f "$t"
  [ "$rc" = 0 ] || stop 3 "o ssh não aceita o arquivo com o apelido novo (o motivo está acima). O $f ficou como estava"
  if [ "$APPLY" = 0 ]; then echo "Depois, três provas: entra e é recusado; não ganha terminal; não abre túnel."; fim ""; return; fi
  printf '%s\n%s\n' "$block" "$body" | cfg_write "$f" || stop 1 "não consegui escrever $f; a cópia de antes é $f.bak-onion-pulse"
  out="$(ssh -G "$U")" || stop 1 "o ssh não aceitou o arquivo $f"
  for w in "user $U" 'identitiesonly yes' 'identityagent none'; do
    grep -qixF -- "$w" <<< "$out" || stop 1 "o apelido não ficou com «$w»"
  done
  echo "Prova 1: entra e só fala com o recebedor (na 1ª vez, o ssh pede para conferir a VPS)"
  out="$(ssh "$U" < /dev/null)"
  [ "$out" = "refused not-json" ] || stop 1 "a prova 1 deu «$out». Não ligue o envio"
  echo "Prova 2: não ganha terminal nem roda outro comando"
  out="$(ssh -tt "$U" id < /dev/null 2>&1)"
  grep -q 'refused not-json' <<< "$out" && grep -q 'PTY allocation request failed' <<< "$out" && ! grep -q 'uid=' <<< "$out" || stop 1 "a prova 2 falhou. Desfaça na VPS agora"
  echo "Prova 3: não abre túnel"
  rc=0; out="$(ssh -o ExitOnForwardFailure=yes -R 19999:localhost:22 "$U" < /dev/null 2>&1)" || rc=$?
  [ "$rc" = 255 ] && grep -q 'forwarding failed' <<< "$out" || stop 1 "a prova 3 falhou. Desfaça na VPS agora"
  fim "as três provas passaram: pode ligar o envio"
}

case "$CMD" in
  key) do_key ;;
  vps) do_vps ;;
  notebook) do_notebook ;;
  *) sed -n '2,16p' "$0"; exit 2 ;;
esac
