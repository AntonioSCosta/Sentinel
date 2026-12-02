#!/bin/bash
# Capturas do demo numa máquina sem GPU: Xvfb + llvmpipe, Godot 4.7 portátil.
#
#   art/soldiers-v2/tools/capturas.sh [godot] [xvfb] [rootfs-libs]
#
# O que a produção usou:
#   godot       /tmp/godot472/Godot_v4.7.2-stable_linux.x86_64
#   xvfb        Xvfb 21 (extraído de um .deb, precisa de libs próprias)
#   rootfs-libs /tmp/render-env/lib:/tmp/debs/root/usr/lib/x86_64-linux-gnu
#
# O Xvfb falha a compilar o keymap se não encontrar um xkbcomp que funcione: aqui ele aponta para o
# binário do pacote conda e monta /usr/share/X11/xkb dentro de um namespace de utilizador.
set -u
GODOT=${1:-/tmp/godot472/Godot_v4.7.2-stable_linux.x86_64}
XVFB=${2:-/tmp/Xvfb-patched}
LIBS=${3:-/tmp/render-env/lib:/tmp/debs/root/usr/lib/x86_64-linux-gnu}
XKB=${XKB_CONFIG_ROOT:-/tmp/xkbdir}
XKBCOMP=${XKBCOMP:-$(command -v xkbcomp)}
HERE=$(cd "$(dirname "$0")/.." && pwd)
DISPLAY_NUM=:97

export LD_LIBRARY_PATH="$LIBS"
export LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe MESA_LOADER_DRIVER_OVERRIDE=llvmpipe
export LIBGL_DRIVERS_PATH="${LIBGL_DRIVERS_PATH:-}"
export DISPLAY=$DISPLAY_NUM
export XKB_CONFIG_ROOT=$XKB

rm -f "/tmp/.X11-unix/X${DISPLAY_NUM#:}" /tmp/.X99-lock
unshare -Urm --propagation=private bash -c "
  mkdir -p /tmp/xbin /tmp/realbin /tmp/xkbroot/X11
  mount --bind /usr/bin /tmp/realbin 2>/dev/null
  for f in /tmp/realbin/*; do ln -sfn \"\$f\" /tmp/xbin/; done
  printf '%s\n' '#!/bin/bash' 'exec $XKBCOMP \"\$@\"' > /tmp/xbin/xkbcomp
  chmod +x /tmp/xbin/xkbcomp
  ln -sfn $XKB /tmp/xkbroot/X11/xkb
  mount --bind /tmp/xkbroot /usr/share
  mount --bind /tmp/xbin /usr/bin
  exec $XVFB $DISPLAY_NUM -screen 0 1280x800x24 -nolisten tcp
" > /tmp/xvfb.log 2>&1 &
sleep 6

"$GODOT" --headless --path "$HERE" --import > /tmp/godot-import.log 2>&1
"$GODOT" --path "$HERE" --audio-driver Dummy > /tmp/godot-captures.log 2>&1
echo "godot_exit=$?"
grep -c "wrote " /tmp/godot-captures.log

ps -eo pid,args | awk '$2 ~ /Xvfb/ {print $1}' | xargs -r kill 2>/dev/null
