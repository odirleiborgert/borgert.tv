#!/bin/bash
# Gera os builds de release do Borgert.TV e organiza em plataformas/:
#
#   plataformas/
#     windows/  BorgertTV-<versão>-windows.zip  (+ pasta BorgertTV-<versão>/)
#     tvbox/    BorgertTV-<versão>-tvbox.apk     (armeabi-v7a: Falcon Prime e TV Box 32 bits)
#     celular/  BorgertTV-<versão>-celular.apk   (arm64-v8a: celulares e TV Box 64 bits)
#
# uso: ./gerar_builds.sh [windows] [tvbox] [celular]   (sem argumentos: todos)
set -euo pipefail

ROOT=/mnt/c/dev/bbox
OUT="$ROOT/plataformas"
APKS="$ROOT/build/app/outputs/flutter-apk"
cd "$ROOT"

VERSION=$(grep -m1 '^version:' pubspec.yaml | sed 's/version:[[:space:]]*//; s/+.*//')
CODE=$(grep -m1 '^version:' pubspec.yaml | sed 's/.*+//')
APP_VERSION=$(grep -m1 "^const kAppVersion" lib/features/lists/lists_screen.dart | sed "s/.*'\(.*\)'.*/\1/")
if [ "$VERSION" != "$APP_VERSION" ]; then
  echo "ERRO: pubspec.yaml diz $VERSION, mas kAppVersion (lists_screen.dart) diz $APP_VERSION." >&2
  exit 1
fi

TARGETS=("$@")
[ ${#TARGETS[@]} -eq 0 ] && TARGETS=(windows tvbox celular)
for t in "${TARGETS[@]}"; do
  case "$t" in windows|tvbox|celular) ;; *) echo "ERRO: plataforma desconhecida: $t (use windows, tvbox ou celular)" >&2; exit 1;; esac
done
want() { [[ " ${TARGETS[*]} " == *" $1 "* ]]; }

if [ ! -f android/key.properties ] && { want tvbox || want celular; }; then
  echo "AVISO: android/key.properties não existe — os APKs sairão com a chave de DEBUG" >&2
  echo "       e não vão instalar por cima da versão já instalada na TV." >&2
  read -r -p "Continuar mesmo assim? [s/N] " r
  [[ "$r" =~ ^[sS]$ ]] || exit 1
fi

echo "== Borgert.TV $VERSION (código $CODE) =="
mkdir -p "$OUT"

if want tvbox || want celular; then
  echo "-> APKs (Android)"
  ./run.sh build apk --release --split-per-abi
  if want tvbox; then
    mkdir -p "$OUT/tvbox"
    cp "$APKS/app-armeabi-v7a-release.apk" "$OUT/tvbox/BorgertTV-$VERSION-tvbox.apk"
  fi
  if want celular; then
    mkdir -p "$OUT/celular"
    cp "$APKS/app-arm64-v8a-release.apk" "$OUT/celular/BorgertTV-$VERSION-celular.apk"
  fi
fi

if want windows; then
  echo "-> Windows"
  ./run.sh build windows --release
  REL="$ROOT/build/windows/x64/runner/Release"
  [ -f "$REL/BorgertTV.exe" ] || { echo "ERRO: $REL/BorgertTV.exe não foi gerado" >&2; exit 1; }
  DEST="$OUT/windows/BorgertTV-$VERSION"
  rm -rf "$DEST"
  mkdir -p "$DEST"
  cp -r "$REL/." "$DEST/"
  # Zip com a pasta dentro (descompactou, abriu o BorgertTV.exe).
  python3 - "$OUT/windows" "BorgertTV-$VERSION" "BorgertTV-$VERSION-windows.zip" <<'PY'
import os, sys, zipfile
base, folder, name = sys.argv[1:4]
with zipfile.ZipFile(os.path.join(base, name), 'w', zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk(os.path.join(base, folder)):
        for f in files:
            full = os.path.join(root, f)
            z.write(full, os.path.relpath(full, base))
PY
fi

echo
echo "Pronto: $OUT  (C:\\dev\\bbox\\plataformas)"
find "$OUT" -maxdepth 2 -type f -name "BorgertTV-$VERSION*" -printf '  %P  (%s bytes)\n' | sort
