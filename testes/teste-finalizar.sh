#!/usr/bin/env bash
# Testa o "stop" sem gravar nada de verdade: cria brutos sintéticos com o ffmpeg (lavfi) e confere
# que o finalizar junta vídeo + áudio nos dois caminhos.
#   tela: 1 mp4 com 2 trilhas de áudio (como o gpu-screen-recorder entrega) → mp4 com 1 trilha mixada
#   wf:   mp4 só vídeo (4 s) + m4a mais comprido (5 s, o áudio começou antes) → corta ~1 s do começo do áudio
set -eu
AQUI=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export GRAVAR_DIR="$T" XDG_CONFIG_HOME="$T/cfg"
ff() { ffmpeg -hide_banner -nostdin -v error -y "$@"; }
falhou=0
ok()   { echo "ok    $*"; }
erro() { echo "FALHOU $*"; falhou=1; }

# --- caminho "tela" (gpu-screen-recorder) ---
ff -f lavfi -i testsrc=size=320x240:rate=30 -f lavfi -i sine=f=440 -f lavfi -i sine=f=880 \
   -t 3 -map 0:v -map 1:a -map 2:a -c:v libx264 -c:a aac "$T/.bruto-reuniao-teste1.mp4"
echo "tela $T/.bruto-reuniao-teste1" > "$T/gravacao.atual"
saida=$("$AQUI/gravar-reuniao" stop)
f="$T/reuniao-teste1.mp4"
[ -f "$f" ] && ok "tela: gerou o mp4 final" || erro "tela: mp4 final não existe ($saida)"
n=$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$f" | wc -l)
[ "$n" = 1 ] && ok "tela: 2 trilhas viraram 1" || erro "tela: $n trilhas de áudio"
[ -f "$T/reuniao-teste1.m4a" ] && ok "tela: m4a pra transcrever" || erro "tela: sem m4a"
[ ! -e "$T/.bruto-reuniao-teste1.mp4" ] && ok "tela: bruto apagado" || erro "tela: bruto ficou"

# --- caminho "wf" (wf-recorder + ffmpeg separados, alinhados pelo fim) ---
ff -f lavfi -i testsrc=size=320x240:rate=30 -t 4 -c:v libx264 "$T/.bruto-reuniao-teste2.mp4"
ff -f lavfi -i sine=f=440 -t 5 -c:a aac "$T/.bruto-reuniao-teste2.m4a"
echo "wf $T/.bruto-reuniao-teste2" > "$T/gravacao.atual"
saida=$("$AQUI/gravar-reuniao" stop)
f="$T/reuniao-teste2.mp4"
[ -f "$f" ] && ok "wf: gerou o mp4 final" || erro "wf: mp4 final não existe ($saida)"
corte=$(grep -o 'corta [0-9.]*s' "$T/gravacao.log" | grep -o '[0-9.]*' | head -1)
awk -v c="$corte" 'BEGIN{exit !(c > 0.8 && c < 1.2)}' && ok "wf: cortou ${corte}s do começo do áudio" \
  || erro "wf: corte esperado ~1 s, veio '${corte}'"
da=$(ffprobe -v error -select_streams a -show_entries stream=duration -of csv=p=0 "$f")
awk -v d="$da" 'BEGIN{exit !(d > 3.8 && d < 4.2)}' && ok "wf: áudio do mesmo tamanho do vídeo (${da}s)" \
  || erro "wf: áudio com ${da}s, vídeo com 4 s"

# --- nada rodando ---
"$AQUI/gravar-reuniao" stop >/dev/null 2>&1 && erro "stop sem gravação devia falhar" || ok "stop sem gravação avisa e sai com erro"

exit $falhou
