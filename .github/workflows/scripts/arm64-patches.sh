#!/bin/bash
# ARM64 build patches for Friday Night Funkin' V-Slice (v0.8.6)
# Applied to the haxelib copies inside a fresh Funkin checkout.
#
# Usage: arm64-patches.sh <Funkin-checkout-dir> [sysroot-usr-lib-dir]
#
#   $1 = path to the Funkin source tree (with .haxelib/ populated)
#   $2 = optional path to the cross sysroot's usr/lib/aarch64-linux-gnu
#        (when cross-compiling; patches the dbus arch include paths)
set -euo pipefail
FUNKIN="${1:?usage: arm64-patches.sh <Funkin-checkout-dir> [sysroot-usrlib]}"
LIME="$FUNKIN/.haxelib/lime/git"

echo "== Patching lime vendored libraries for ARM64 =="

# 1. OpenAL: cpuid.h is x86-only; guard it so aarch64 builds skip it
OPENAL_CONF="$LIME/project/lib/custom/openal/include/platforms/linux/config.h"
python3 - "$OPENAL_CONF" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace(
"""/* Define if we have cpuid.h */
#define HAVE_CPUID_H""",
"""/* Define if we have cpuid.h (x86 only) */
#if defined(__i386__) || defined(__x86_64__)
#define HAVE_CPUID_H
#endif""")
s = s.replace(
"""/* Define if we have GCC's __get_cpuid() */
#define HAVE_GCC_GET_CPUID""",
"""/* Define if we have GCC's __get_cpuid() (x86 only) */
#if defined(__i386__) || defined(__x86_64__)
#define HAVE_GCC_GET_CPUID
#endif""")
open(p, "w").write(s)
print("patched openal config.h (cpuid guards)")
PY

# 2. SDL: 
#    - disable XInput 2.4 gesture feature (needs libXi >= 1.8.2 headers)
#    - disable PipeWire audio driver (PulseAudio / pipewire-pulse covers it)
#    - disable glibc>=2.38 strlcpy/wcslcpy (fall back to SDL's own, for
#      building against glibc 2.35 sysroots)
SDL_CFG="$LIME/project/lib/custom/sdl/include/SDL_build_config.h"
sed -i 's|^\# define SDL_VIDEO_DRIVER_X11_XINPUT2_SUPPORTS_GESTURE 1|/* # define SDL_VIDEO_DRIVER_X11_XINPUT2_SUPPORTS_GESTURE 1 */|' "$SDL_CFG"
sed -i 's|^\#define SDL_AUDIO_DRIVER_PIPEWIRE 1|/* #define SDL_AUDIO_DRIVER_PIPEWIRE 1 */|' "$SDL_CFG"
sed -i 's|^\# define HAVE_STRLCAT 1.*|/* # define HAVE_STRLCAT 1 */|' "$SDL_CFG"
sed -i 's|^\# define HAVE_STRLCPY 1.*|/* # define HAVE_STRLCPY 1 */|' "$SDL_CFG"
sed -i 's|^\# define HAVE_WCSLCAT 1.*|/* # define HAVE_WCSLCAT 1 */|' "$SDL_CFG"
sed -i 's|^\# define HAVE_WCSLCPY 1.*|/* # define HAVE_WCSLCPY 1 */|' "$SDL_CFG"
echo "patched SDL_build_config.h (gesture + pipewire + str*cpy off)"

# 3. harfbuzz: glibc <= 2.35 declares longjmp twice and hb.hh turns
#    -Wredundant-decls into an error; neutralize that single pragma.
HB_HH="$LIME/project/lib/harfbuzz/src/hb.hh"
sed -i 's|^\#pragma GCC diagnostic error   "-Wredundant-decls"|/* #pragma GCC diagnostic error   "-Wredundant-decls" */|' "$HB_HH"
echo "patched harfbuzz hb.hh"

# 4. cross builds: point the aarch64 dbus include paths at the sysroot
if [ -n "${2:-}" ]; then
  USRLIB="$2"
  sed -i "s|-I/usr/lib/aarch64-linux-gnu/dbus-1.0/include|-I$USRLIB/dbus-1.0/include|g" \
    "$LIME/project/lib/openal-files.xml" \
    "$LIME/project/lib/sdl-files.xml"
  echo "patched dbus arch include paths -> $USRLIB/dbus-1.0/include"
fi

echo "== All ARM64 patches applied =="
