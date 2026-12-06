#!/bin/bash
# Replace dangling absolute-path dev symlinks (e.g. -> /lib/aarch64-linux-gnu/...)
# with real file copies resolvable inside an extracted sysroot, and drop
# symlinks whose targets are missing.
# Usage: fix-dangling-symlinks.sh <libdir>
set -u
L="${1:?usage: fix-dangling-symlinks.sh <libdir>}"
J="$(dirname "$(dirname "$L")")"   # sysroot root (two levels up: usr/lib/x -> sysroot)
fixed=0; removed=0; kept=0
for f in "$L"/*; do
  [ -L "$f" ] || continue
  tgt=$(readlink "$f")
  case "$tgt" in
    /*) ;;
    *) kept=$((kept+1)); continue ;;  # relative symlinks are fine
  esac
  case "$tgt" in
    /lib/aarch64-linux-gnu/*)     real="$J$tgt" ;;
    /usr/lib/aarch64-linux-gnu/*) real="$J$tgt" ;;
    *) real="" ;;
  esac
  if [ -n "$real" ] && [ -e "$real" ]; then
    rm "$f"
    cp "$real" "$f"
    fixed=$((fixed+1))
  else
    rm "$f"
    removed=$((removed+1))
  fi
done
echo "dangling symlinks: fixed=$fixed removed=$removed kept=$kept"
