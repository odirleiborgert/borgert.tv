#!/bin/bash
# Instala o APK da TV Box (plataformas/tvbox) na Falcon Prime por cima,
# sem apagar os dados, e abre o app.
#
# uso: ./atualizar_falcon.sh            usa o APK mais novo de plataformas/tvbox
#      ./atualizar_falcon.sh --build    gera o APK da TV Box antes
#      ./atualizar_falcon.sh --ip 192.168.1.20
#
# O IP vem do DHCP e pode mudar: se o último não responder, procura na rede
# 192.168.1.x quem tem o ADB (porta 5555) aberto e é uma "Falcon Prime".
set -euo pipefail

ROOT=/mnt/c/dev/bbox
ADB_WIN='C:\Users\odirl\AppData\Local\Android\Sdk\platform-tools\adb.exe'
IP_FILE="$ROOT/plataformas/.falcon_ip"
SUBNET=192.168.1
MODEL="Falcon Prime"
PKG=com.bbox.app

adb() { (cd /mnt/c && cmd.exe /c "$ADB_WIN $*" 2>&1 | tr -d '\r'); }

BUILD=0
IP=""
while [ $# -gt 0 ]; do
  case "$1" in
    --build) BUILD=1 ;;
    --ip) IP="$2"; shift ;;
    *) echo "uso: $0 [--build] [--ip 192.168.1.x]" >&2; exit 1 ;;
  esac
  shift
done

if [ $BUILD -eq 1 ]; then
  "$ROOT/gerar_builds.sh" tvbox
fi

APK=$(ls -t "$ROOT"/plataformas/tvbox/Borgertflix-*-tvbox.apk 2>/dev/null | head -1 || true)
[ -n "$APK" ] || { echo "ERRO: nenhum APK em plataformas/tvbox. Rode ./gerar_builds.sh tvbox (ou use --build)." >&2; exit 1; }
echo "APK: $(basename "$APK")"

# É a Falcon? (conecta e confere o modelo)
is_falcon() {
  adb connect "$1:5555" >/dev/null
  [ "$(adb -s "$1:5555" shell getprop ro.product.model)" = "$MODEL" ]
}

[ -z "$IP" ] && [ -f "$IP_FILE" ] && IP=$(cat "$IP_FILE")
[ -z "$IP" ] && IP="$SUBNET.5"

if ! is_falcon "$IP"; then
  echo "A Falcon não respondeu em $IP. Procurando na rede $SUBNET.x…"
  adb disconnect "$IP:5555" >/dev/null || true
  CANDIDATES=$(for i in $(seq 1 254); do
    (nc -z -w 1 "$SUBNET.$i" 5555 2>/dev/null && echo "$SUBNET.$i") &
  done; wait)
  IP=""
  for c in $CANDIDATES; do
    if is_falcon "$c"; then IP="$c"; break; fi
    adb disconnect "$c:5555" >/dev/null || true
  done
  [ -n "$IP" ] || { echo "ERRO: não achei a Falcon Prime. Ela está ligada, na mesma rede e com a depuração ADB ativa?" >&2; exit 1; }
fi
mkdir -p "$(dirname "$IP_FILE")"
echo "$IP" > "$IP_FILE"
DEV="$IP:5555"
echo "Falcon Prime em $IP"

BEFORE=$(adb -s "$DEV" shell dumpsys package $PKG | grep -m1 versionName | sed 's/.*=//' || true)

WIN_APK=$(wslpath -w "$APK")
OUT=$(adb -s "$DEV" install -r "$WIN_APK")
echo "$OUT" | tail -1
if ! echo "$OUT" | grep -q '^Success'; then
  if echo "$OUT" | grep -q 'INSTALL_FAILED_UPDATE_INCOMPATIBLE'; then
    echo "ERRO: o app na TV foi assinado com outra chave. Desinstalar apaga os dados do app;" >&2
    echo "      se quiser mesmo assim: adb uninstall $PKG e rode de novo." >&2
  elif echo "$OUT" | grep -q 'INSTALL_FAILED_VERSION_DOWNGRADE'; then
    echo "ERRO: a TV já tem uma versão mais nova. Suba o número depois do + em pubspec.yaml." >&2
  fi
  exit 1
fi

AFTER=$(adb -s "$DEV" shell dumpsys package $PKG | grep -m1 versionName | sed 's/.*=//' || true)
echo "Versão: ${BEFORE:-nenhuma} → $AFTER"

adb -s "$DEV" shell am force-stop $PKG >/dev/null
adb -s "$DEV" shell monkey -p $PKG -c android.intent.category.LEANBACK_LAUNCHER 1 >/dev/null
echo "App aberto na TV."
