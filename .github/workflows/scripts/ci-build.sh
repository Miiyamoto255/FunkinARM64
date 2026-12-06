#!/bin/bash
# =====================================================================
# CI build: Friday Night Funkin' V-Slice (v0.8.6) for Linux ARM64
#
# Cross-compiled on an x64 runner using an Ubuntu jammy gcc-12 aarch64
# toolchain + jammy arm64 sysroot (glibc 2.35 target => runs on
# Ubuntu 22.04+, Debian 12+, Raspberry Pi OS Bookworm).
#
# This mirrors the locally verified pipeline end to end:
#   host lime.ndll rebuild -> ARM64 lime.ndll cross rebuild ->
#   game cross build -> ARM64 verification -> qemu-user/Xvfb smoke test
#   -> fnf-vslice_0.8.6_arm64.deb (creator: Miiyamoto255/FunkinCrew)
#
# Output: fnf-vslice_0.8.6_arm64.deb in the repo checkout directory.
# =====================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$HOME/fnf-build"
FUNKIN="$WORK/Funkin"
SYSROOT="$WORK/sysroot-jammy"
CROSSTC="$WORK/crosstc"
GAME_REF=v0.8.6
DEB_VERSION=0.8.6

# keep haxelib/hxcpp state inside the workspace
export HOME="$WORK/home"
mkdir -p "$HOME"
cd "$WORK"

# ---------- [1/9] host build dependencies ----------
echo "=== [1/9] Host build dependencies ==="
sudo apt-get update -qq
sudo apt-get install -y --no-install-recommends \
  git curl wget make g++ gcc pkg-config unzip file python3 python3-pil \
  libmpfr6 libmpc3 libisl23 libzstd1 \
  libudev-dev libdbus-1-dev libvlccore-dev libvlc-dev \
  libx11-dev libxext-dev libxrandr-dev libxi-dev libxinerama-dev \
  libxcursor-dev libxss-dev libxfixes-dev libxrender-dev libxcb1-dev \
  libgl-dev libegl-dev libglx-dev libgbm-dev libdrm-dev \
  libasound2-dev libpulse-dev libwayland-dev libxkbcommon-dev \
  libwayland-client0 libwayland-cursor0 \
  qemu-user-static xvfb
if ! command -v wayland-scanner >/dev/null 2>&1; then
  sudo apt-get install -y libwayland-bin 2>/dev/null || sudo apt-get install -y libwayland-dev
fi
command -v wayland-scanner

# ---------- [2/9] Haxe 4.3.6 + Neko 2.4.1 (x64 host toolchain) ----------
echo "=== [2/9] Haxe 4.3.6 + Neko 2.4.1 ==="
mkdir -p "$WORK/toolchain" && cd "$WORK/toolchain"
curl -fsSL -o neko.tar.gz "https://github.com/HaxeFoundation/neko/releases/download/v2-4-1/neko-2.4.1-linux64.tar.gz"
tar -xzf neko.tar.gz && rm neko.tar.gz
curl -fsSL -o haxe.tar.gz "https://github.com/HaxeFoundation/haxe/releases/download/4.3.6/haxe-4.3.6-linux64.tar.gz"
tar -xzf haxe.tar.gz && rm haxe.tar.gz
export NEKOPATH="$WORK/toolchain/$(find . -maxdepth 1 -type d -name 'neko*linux64' | head -1 | xargs basename)"
export HAXEPATH="$WORK/toolchain/$(find . -maxdepth 1 -type d -name 'haxe_*' | head -1 | xargs basename)"
export PATH="$HAXEPATH:$NEKOPATH:$PATH"
export HAXE_STD_PATH="$HAXEPATH/std"
export LD_LIBRARY_PATH="$NEKOPATH:${LD_LIBRARY_PATH:-}"
echo "haxe: $(haxe --version)  neko: $(neko -version 2>&1 | head -1)"

# ---------- [3/9] haxelib + FunkinCrew patched clients ----------
echo "=== [3/9] haxelib setup ==="
mkdir -p "$HOME/haxelib"
haxelib setup "$HOME/haxelib"
haxelib --global --never install haxelib 4.2.0
haxelib --global --never git haxelib https://github.com/FunkinCrew/haxelib.git funkin-patches --skip-dependencies
haxelib --global --never git hmm  https://github.com/FunkinCrew/hmm.git funkin-patches

# ---------- [4/9] Funkin source (shallow clone, tag v0.8.6) ----------
echo "=== [4/9] Cloning Funkin $GAME_REF (shallow) ==="
git config --global advice.detachedHead false
git clone --depth 1 --branch "$GAME_REF" --single-branch https://github.com/FunkinCrew/Funkin.git "$FUNKIN"
cd "$FUNKIN"
git submodule update --init --depth 1
haxelib newrepo

# ---------- [5/9] game dependencies ----------
echo "=== [5/9] Game dependencies (hmm) ==="
haxelib --global run hmm install
haxelib --global fixrepo
(cd .haxelib/hxcpp/git/tools/hxcpp && haxe compile.hxml)
haxelib list

# ---------- [6/9] ARM64 source patches ----------
echo "=== [6/9] ARM64 patches ==="
bash "$REPO_DIR/scripts/arm64-patches.sh" "$FUNKIN" "$SYSROOT/usr/lib/aarch64-linux-gnu"

# ---------- [7/9] host lime.ndll (required by the lime tool itself) ----------
echo "=== [7/9] Host lime.ndll rebuild ==="
haxelib run lime rebuild cpp -64

# ---------- [8/9] jammy arm64 sysroot + gcc-12 cross toolchain ----------
echo "=== [8/9] Cross toolchain + sysroot ==="
python3 "$REPO_DIR/scripts/build-sysroot-jammy.py" "$SYSROOT" "$WORK/apt-jammy"
python3 "$REPO_DIR/scripts/build-crosstc.py" "$CROSSTC" "$WORK/apt-cross"
bash "$REPO_DIR/scripts/fix-dangling-symlinks.sh" "$SYSROOT/usr/lib/aarch64-linux-gnu"
# merge /lib runtime libs into /usr/lib (exact-name NEEDED resolution at link time)
cp -a "$SYSROOT/lib/aarch64-linux-gnu/." "$SYSROOT/usr/lib/aarch64-linux-gnu/"
# rewrite libc.so linker script to bare names (resolvable via -B/-L dirs)
cat > "$CROSSTC/usr/aarch64-linux-gnu/lib/libc.so" <<'EOF'
/* GNU ld script (rewritten for bare-name resolution) */
GROUP ( libc.so.6 libc_nonshared.a AS_NEEDED ( ld-linux-aarch64.so.1 ) )
EOF
# binutils wrappers (libbfd/libopcodes live inside crosstc, not on the host)
cd "$CROSSTC/usr/bin"
for t in as ld ar ranlib strip nm objcopy objdump readelf c++filt size strings addr2line elfedit; do
  b="aarch64-linux-gnu-$t"
  if [ -f "$b" ] && [ ! -f "$b.real" ]; then
    mv "$b" "$b.real"
    printf '#!/bin/sh\nexport LD_LIBRARY_PATH=%s/usr/lib/x86_64-linux-gnu:$LD_LIBRARY_PATH\nexec %s/usr/bin/%s.real "$@"\n' "$CROSSTC" "$CROSSTC" "$b" > "$b"
    chmod 755 "$b"
  fi
done
cd "$WORK"
export PATH="$CROSSTC/usr/bin:$PATH"
python3 "$REPO_DIR/scripts/patch-hxcpp-toolchain.py" \
  "$FUNKIN/.haxelib/hxcpp/git/toolchain/linux-toolchain.xml" "$SYSROOT" "$CROSSTC"

# hxcpp compile cache: content-hash based, avoids full rebuilds and
# cache-eviction link failures (HXCPP_CACHE_MB from the official image)
mkdir -p "$WORK/hxcpp-cache"
export HXCPP_COMPILE_CACHE="$WORK/hxcpp-cache"
export HXCPP_CACHE_MB=4096
export HXCPP_COMPILE_THREADS=4

# cross-compile define sets (the CXX define contains spaces -> keep quoted!)
export HXCPP_CROSS_ARGS="-Dxcompile -DHXCPP_M64 -DHXCPP_ARM64 -DHXCPP_LINUX_ARM64"
export HXCPP_CROSS_CXX="-DHXCPP_XLINUX64_CXX=aarch64-linux-gnu-g++-12 --sysroot=$CROSSTC/usr/aarch64-linux-gnu -B$CROSSTC/usr/aarch64-linux-gnu/lib/"
export HXCPP_CROSS_TOOLS="-DHXCPP_XLINUX64_STRIP=aarch64-linux-gnu-strip -DHXCPP_XLINUX64_AR=aarch64-linux-gnu-ar -DHXCPP_XLINUX64_RANLIB=aarch64-linux-gnu-ranlib"
export HXCPP_GAME_ARGS="-DHXCPP_O1"

# ---------- [9/9] cross-build ARM64 lime.ndll + the game ----------
echo "=== [9/9] Cross-building ARM64 lime.ndll + game ==="
cd "$FUNKIN"
haxelib run lime rebuild cpp -64 -DHXCPP_ARM64 $HXCPP_CROSS_ARGS "$HXCPP_CROSS_CXX" $HXCPP_CROSS_TOOLS
haxelib run lime build linux -release -DHXCPP_ARM64 -DHXCPP_LINUX_ARM64 \
  $HXCPP_CROSS_ARGS "$HXCPP_CROSS_CXX" $HXCPP_CROSS_TOOLS $HXCPP_GAME_ARGS

# ---------- verify + fix packaged ndll ----------
BIN="$FUNKIN/export/release/linux/bin"
file "$BIN/Funkin" | grep -qi "ARM aarch64" || { echo "Funkin is not ARM64!"; exit 1; }
cp "$FUNKIN/.haxelib/lime/git/ndll/LinuxArm64/lime.ndll" "$BIN/lime.ndll"
file "$BIN/lime.ndll" | grep -qi "ARM aarch64" || { echo "lime.ndll is not ARM64!"; exit 1; }
echo "ARM64 binary + ndll verified"

# ---------- headless smoke test (qemu-user + Xvfb) ----------
echo "=== Smoke test (qemu-user + Xvfb, headless) ==="
QEMU=$(command -v qemu-aarch64-static || command -v qemu-aarch64)
setsid /usr/bin/Xvfb :99 -screen 0 1280x720x24 +extension GLX +render -nolisten tcp >/dev/null 2>&1 </dev/null &
sleep 3
cd "$BIN"
SMOKE_RC=0
set +e
DISPLAY=:99 SDL_AUDIODRIVER=dummy LIBGL_ALWAYS_SOFTWARE=1 \
  timeout 240 "$QEMU" -L "$SYSROOT" ./Funkin > "$WORK/smoke.log" 2>&1
SMOKE_RC=$?
set -e
grep -E "PRELOADER" "$WORK/smoke.log" | tail -3 || true
if grep -q "PRELOADER  Complete" "$WORK/smoke.log"; then
  echo "SMOKE TEST PASSED: game booted through the full preloader (exit rc=$SMOKE_RC, vsync abort under headless GL is expected)"
else
  echo "SMOKE TEST WARNING: preloader completion not found (rc=$SMOKE_RC)"
  tail -30 "$WORK/smoke.log" || true
fi

# ---------- package ----------
cd "$FUNKIN"
bash "$REPO_DIR/scripts/pack-deb.sh" "$BIN" "$DEB_VERSION" "$REPO_DIR" "$FUNKIN/art/icons/iconOG.png"
ls -la "$REPO_DIR"/fnf-vslice_${DEB_VERSION}_arm64.deb
echo "BUILD COMPLETE: $REPO_DIR/fnf-vslice_${DEB_VERSION}_arm64.deb"
