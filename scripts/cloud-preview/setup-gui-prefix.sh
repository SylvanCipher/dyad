#!/usr/bin/env bash
# Build a user-local GUI stack for Electron in a rootless Linux VM:
# Xvfb (virtual display), x11vnc, noVNC/websockify, xkbcomp and the GTK/X11
# libraries Electron needs. No root: Ubuntu .deb files are downloaded with a
# private apt state and extracted into <workdir>/gui-prefix/root.
#
# Usage: bash scripts/cloud-preview/setup-gui-prefix.sh <workdir>
# Result: <workdir>/gui-prefix/{root,env.sh,fonts.conf,loaders.cache,patch/Xvfb}
#
# scripts/cloud-preview.sh calls this automatically when the prefix is missing.
set -euo pipefail

WORKDIR="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)}"
GP="$WORKDIR/gui-prefix"
PREFIX="$GP/root"
APT="$WORKDIR/apt"

# Top-level packages; apt adds the dependency closure (251 packages on Ubuntu 24.04).
# Note: nodejs 18 and libnode109 come along as dependencies. env.sh appends the
# prefix to PATH (never prepends) so the system Node 24 keeps winning.
PACKAGES="
xvfb x11vnc tigervnc-standalone-server novnc websockify xauth x11-xkb-utils xkb-data
libgtk-3-0t64 libnotify4 libnss3 libxss1 libxtst6 libatspi2.0-0t64 libsecret-1-0
libgbm1 libasound2t64 libcups2t64 libxkbcommon0 libxcomposite1 libxdamage1 libxfixes3
libxrandr2 libpango-1.0-0 libcairo2 libgdk-pixbuf-2.0-0 libatk1.0-0t64
libatk-bridge2.0-0t64 libepoxy0 libvulkan1 libdrm2 libgl1 libegl1 libxcursor1
libxinerama1 libxrender1 libxi6 libxext6 libxcb1 libx11-6 libxshmfence1 libfontconfig1
fonts-dejavu-core libxt6t64 libxmu6 libxpm4 libgtk-3-bin libdbus-1-3 libglib2.0-0t64
libpangoft2-1.0-0 libharfbuzz0b libcairo-gobject2 libwayland-client0 libwayland-cursor0
libwayland-egl1 libxkbcommon-x11-0 libxcb-xkb1 libxcb-render-util0 libxcb-icccm4
libxcb-image0 libxcb-keysyms1 libxcb-randr0 libxcb-shape0 libxcb-xfixes0 libxcb-shm0
libxcb-sync1 libxcb-xinerama0 libxcb-util1 libxau6 libxdmcp6 libbsd0 libmd0 xdg-utils
"

echo "[gui-prefix] downloading GUI packages into $APT (no root needed)..."
mkdir -p "$APT/lists/partial" "$APT/cache/archives/partial" "$APT/state" "$GP/patch" "$GP/run" "$GP/logs"
cp /var/lib/dpkg/status "$APT/state/status"
APT_OPTS=(
  -o "Dir::State=$APT/state"
  -o "Dir::State::status=$APT/state/status"
  -o "Dir::Cache=$APT/cache"
  -o "Dir::Cache::archives=$APT/cache/archives"
  -o "Dir::State::lists=$APT/lists"
  -o "Debug::NoLocking=1"
)
apt-get update "${APT_OPTS[@]}"
# shellcheck disable=SC2086
apt-get install --download-only --no-install-recommends -y "${APT_OPTS[@]}" $PACKAGES

echo "[gui-prefix] extracting packages into $PREFIX..."
mkdir -p "$PREFIX"
for f in "$APT"/cache/archives/*.deb; do
  dpkg-deb -x "$f" "$PREFIX"
done

echo "[gui-prefix] writing env.sh, fonts.conf, loaders.cache and the patched Xvfb..."
cat > "$GP/env.sh" <<'EOF'
#!/usr/bin/env bash
# Source this file to run GUI/Electron tools with the user-local packages.
# Usage: source gui-prefix/env.sh
# The prefix is appended to PATH so the system Node 24 wins over the older
# nodejs package that is part of the GUI dependency closure.
_gp_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export WORKDIR="$(dirname "$_gp_dir")"
export PREFIX="$_gp_dir/root"
export PATH="$PATH:$PREFIX/usr/bin"
export LD_LIBRARY_PATH="$PREFIX/usr/lib/x86_64-linux-gnu:$PREFIX/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export PYTHONPATH="$PREFIX/usr/lib/python3/dist-packages${PYTHONPATH:+:$PYTHONPATH}"
export XDG_DATA_DIRS="$PREFIX/usr/share"
export FONTCONFIG_FILE="$_gp_dir/fonts.conf"
export GDK_PIXBUF_MODULE_FILE="$_gp_dir/loaders.cache"
export GDK_BACKEND=x11
export DISPLAY=:1
export ELECTRON_DISABLE_SANDBOX=1
unset _gp_dir
EOF

cat > "$GP/fonts.conf" <<EOF
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <dir>$PREFIX/usr/share/fonts</dir>
  <cachedir>$GP/fonts-cache</cachedir>
</fontconfig>
EOF
mkdir -p "$GP/fonts-cache"

# shellcheck disable=SC1091
source "$GP/env.sh"
"$PREFIX/usr/lib/x86_64-linux-gnu/gdk-pixbuf-2.0/gdk-pixbuf-query-loaders" \
  "$PREFIX"/usr/lib/x86_64-linux-gnu/gdk-pixbuf-2.0/2.10.0/loaders/*.so \
  > "$GP/loaders.cache" 2> "$GP/logs/query-loaders.log" \
  || echo "[gui-prefix] warning: gdk-pixbuf-query-loaders failed; see $GP/logs/query-loaders.log"

# Xvfb looks up xkbcomp under /usr/bin (the system xkb-data does not match the
# prefix one). Replace the single "/usr/bin\0" string with "/tmp/xkb\0", the
# same byte length, and put a symlink to the prefix xkbcomp in /tmp/xkb.
python3 - "$PREFIX/usr/bin/Xvfb" "$GP/patch/Xvfb" <<'PY'
import sys

src, dst = sys.argv[1], sys.argv[2]
data = open(src, "rb").read()
if b"/tmp/xkb\x00" in data and b"/usr/bin\x00" not in data:
    patched = data
elif b"/usr/bin\x00" in data:
    patched = data.replace(b"/usr/bin\x00", b"/tmp/xkb\x00")
else:
    raise SystemExit("unexpected Xvfb binary: xkbcomp path string not found")
open(dst, "wb").write(patched)
PY
chmod +x "$GP/patch/Xvfb"

mkdir -p "$GP/root/usr/share/novnc"
printf '%s\n' '<!doctype html><meta charset="utf-8"><title>Cipher (cloud preview)</title><meta http-equiv="refresh" content="0; url=vnc.html?autoconnect=true&resize=scale&reconnect=true&reconnect_delay=2000">' \
  > "$PREFIX/usr/share/novnc/index.html"

echo "[gui-prefix] ready: $GP"
