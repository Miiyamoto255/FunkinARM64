#!/bin/bash
# Build fnf-vslice_<version>_arm64.deb from a lime linux export directory.
#
# Usage: pack-deb.sh <export-bin-dir> <version> <output-dir> [icon-png]
#
# Package identity (per project spec):
#   creator / maintainer : Miiyamoto255/FunkinCrew
set -euo pipefail

BIN="$1"          # e.g. Funkin/export/release/linux/bin
VERSION="$2"      # e.g. 0.8.6
OUTDIR="$3"       # where to put the .deb
ICON="${4:-}"     # optional icon png

PKG=fnf-vslice
ARCH=arm64
STAGE=$(mktemp -d /tmp/fnf-deb-XXXXXX)

# ---- payload ----
DEST=$STAGE/opt/$PKG
mkdir -p "$DEST" "$STAGE/usr/bin" "$STAGE/usr/share/applications" \
         "$STAGE/usr/share/icons/hicolor/256x256/apps" \
         "$STAGE/usr/share/doc/$PKG" "$STAGE/DEBIAN"

# hardlink copy (saves disk)
cp -al "$BIN"/* "$DEST"/ 2>/dev/null || cp -a "$BIN"/* "$DEST"/
chmod -R u+rwX,go+rX "$DEST"

# wrapper script
cat > "$STAGE/usr/bin/$PKG" <<EOF
#!/bin/sh
# Friday Night Funkin' V-Slice $VERSION (Linux ARM64)
# Packaged by Miiyamoto255/FunkinCrew
exec /opt/$PKG/Funkin "\$@"
EOF
chmod 755 "$STAGE/usr/bin/$PKG"

# desktop entry
cat > "$STAGE/usr/share/applications/$PKG.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Friday Night Funkin'
Comment=Friday Night Funkin' V-Slice $VERSION (ARM64 port by Miiyamoto255, game by FunkinCrew)
Exec=$PKG
TryExec=$PKG
Icon=$PKG
Terminal=false
Categories=Game;ArcadeGame;Music;
StartupNotify=true
EOF

# icon (256x256 for the hicolor entry)
if [ -n "$ICON" ] && [ -f "$ICON" ]; then
  if command -v convert >/dev/null 2>&1; then
    convert "$ICON" -resize 256x256 -strip "$STAGE/usr/share/icons/hicolor/256x256/apps/$PKG.png"
  else
    python3 - "$ICON" "$STAGE/usr/share/icons/hicolor/256x256/apps/$PKG.png" <<'PYEOF'
import sys
try:
    from PIL import Image
    im = Image.open(sys.argv[1]).convert("RGBA")
    im.thumbnail((256, 256), Image.LANCZOS)
    side = 256
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
    canvas.save(sys.argv[2])
except Exception:
    import shutil
    shutil.copyfile(sys.argv[1], sys.argv[2])
PYEOF
  fi
fi

# docs
sed "s/@VERSION@/$VERSION/g" > "$STAGE/usr/share/doc/$PKG/README.Debian" <<'EOF'
Friday Night Funkin' V-Slice @VERSION@ - Linux ARM64
=====================================================

Game by The Funkin' Crew (FunkinCrew) - https://github.com/FunkinCrew/Funkin
ARM64 Linux packaging by Miiyamoto255/FunkinCrew - https://github.com/Miiyamoto255/FunkinARM64

Run "fnf-vslice" from the terminal or the Games menu.
Game data is stored under ~/.local/share/Funkin/ (save data, logs).
Mods can be placed in the "mods" folder next to the game (/opt/fnf-vslice/mods).
EOF

# control (creator: Miiyamoto255/FunkinCrew)
cat > "$STAGE/DEBIAN/control" <<EOF
Package: $PKG
Version: $VERSION
Architecture: $ARCH
Maintainer: Miiyamoto255/FunkinCrew <miiyamoto255@gmail.com>
Original-Maintainer: The Funkin' Crew <https://github.com/FunkinCrew>
Creator: Miiyamoto255/FunkinCrew
Installed-Size: $(du -sk --apparent-size "$DEST" | cut -f1)
Depends: libc6 (>= 2.35), libstdc++6 (>= 12), libgcc-s1, libudev1 (>= 249), libx11-6, libxext6, libxrandr2, libxi6, libxcursor1, libxinerama1, libxss1, libxfixes3, libxrender1, libxcb1, libwayland-client0, libxkbcommon0, libgbm1, libdrm2, libgl1, libegl1, libasound2, libpulse0, libdbus-1-3, libvlc5 (>= 3.0), libvlccore9 (>= 3.0), vlc-plugin-base, vlc-plugin-video-output
Recommends: libasound2-plugins
Section: games
Priority: optional
Homepage: https://github.com/FunkinCrew/Funkin
Description: Friday Night Funkin' V-Slice for Linux ARM64
 Friday Night Funkin' is a rhythm game built with HaxeFlixel by
 The Funkin' Crew (ninjamuffin99, PhantomArcade, kawaisprite, evilsk8r).
 .
 This package contains an ARM64 (aarch64) build of V-Slice $VERSION,
 cross-compiled and packaged by Miiyamoto255/FunkinCrew for Raspberry Pi
 4/5, ARM laptops, and other aarch64 Linux systems.
 Upstream: https://github.com/FunkinCrew/Funkin (version $VERSION).
EOF

# postinst: refresh desktop caches best-effort
cat > "$STAGE/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then update-desktop-database -q || true; fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then gtk-update-icon-cache -qf /usr/share/icons/hicolor || true; fi
exit 0
EOF
chmod 755 "$STAGE/DEBIAN/postinst"

mkdir -p "$OUTDIR"
DEB="$OUTDIR/${PKG}_${VERSION}_${ARCH}.deb"
rm -f "$DEB"
dpkg-deb --root-owner-group --build -Zxz "$STAGE" "$DEB"
echo "Built: $DEB ($(du -h "$DEB" | cut -f1))"
rm -rf "$STAGE"
