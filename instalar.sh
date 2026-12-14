#!/usr/bin/env bash
# instalar.sh — copia o motor e o app pra ~/.local/bin e põe o atalho no menu.
# Uso: ./instalar.sh            instala (ou atualiza)
#      ./instalar.sh --desfazer remove o que foi instalado (as gravações ficam)
set -eu
AQUI=$(cd "$(dirname "$0")" && pwd)
BIN="${PREFIXO_BIN:-$HOME/.local/bin}"
APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"

if [ "${1:-}" = "--desfazer" ]; then
  rm -f "$BIN/gravar-reuniao" "$BIN/gravar-reuniao-app" "$APPS/gravar-reuniao.desktop"
  echo "Removido. As gravações continuam na pasta de vídeos."
  exit 0
fi

falta=""
for c in ffmpeg ffprobe pactl jq notify-send python3; do command -v "$c" >/dev/null || falta="$falta $c"; done
command -v gpu-screen-recorder >/dev/null || falta="$falta gpu-screen-recorder"
python3 -c 'import gi; gi.require_version("Gtk","4.0"); gi.require_version("Adw","1")' 2>/dev/null \
  || falta="$falta python-gobject+libadwaita"
[ -n "$falta" ] && echo "⚠️  Faltam:$falta (o app avisa na hora se precisar de algum)"
command -v wf-recorder >/dev/null || echo "ℹ️  Sem wf-recorder: monitores por adaptador USB (DisplayLink) não vão gravar."

mkdir -p "$BIN" "$APPS"
install -m 755 "$AQUI/gravar-reuniao" "$AQUI/gravar-reuniao-app" "$BIN/"
sed "s|@BIN@|$BIN|" "$AQUI/gravar-reuniao.desktop" > "$APPS/gravar-reuniao.desktop"
echo "✅ Instalado em $BIN. Abra \"Gravar Reunião\" no menu ou rode: gravar-reuniao start"
