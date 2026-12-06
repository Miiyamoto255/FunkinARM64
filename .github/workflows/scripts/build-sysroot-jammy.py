#!/usr/bin/env python3
"""Build an ARM64 sysroot from Ubuntu jammy (22.04) arm64 packages.

Downloads the dev/runtime packages lime/hxvlc need (plus glibc for the
cross sysroot) into a dedicated apt state dir, verifies MD5s, extracts
into the sysroot, and creates lib64 symlinks so ld/gcc find multiarch libs.

Usage: build-sysroot-jammy.py <sysroot-out-dir> <apt-state-dir>
"""
import os, re, subprocess, sys, hashlib

SUITE = "jammy"
OUT = sys.argv[1] if len(sys.argv) > 1 else "./sysroot-jammy"
APT = sys.argv[2] if len(sys.argv) > 2 else "./apt-jammy"
DEBS = os.path.join(APT, "debs")

APTOPTS = [
    "-o", f"Dir::State={APT}/state",
    "-o", f"Dir::State::status={APT}/status",
    "-o", f"Dir::Cache={APT}/cache",
    "-o", f"Dir::Etc::sourcelist={APT}/sources.list",
    "-o", "Dir::Etc::sourceparts=/dev/null",
    "-o", "APT::Architecture=arm64",
    "-o", "APT::Architectures::=arm64",
]

PACKAGES = [
    # base toolchain-level
    "libc6", "libc6-dev", "linux-libc-dev", "libgcc-12-dev", "libgcc-s1",
    "libstdc++-12-dev", "libstdc++6", "zlib1g", "zlib1g-dev",
    # dev (compile-time headers + .so)
    "libudev-dev", "libvlc-dev", "libvlccore-dev", "libdbus-1-dev",
    "libx11-dev", "libxext-dev", "libxrandr-dev", "libxi-dev",
    "libxinerama-dev", "libxcursor-dev", "libxss-dev", "libxfixes-dev",
    "libxrender-dev", "libxcb1-dev", "libgl-dev", "libgbm-dev",
    "libdrm-dev", "libasound2-dev", "libpulse-dev", "libegl-dev",
    "libwayland-dev", "libxkbcommon-dev", "libxkbcommon0",
    # runtime
    "libudev1", "libvlc5", "libvlccore9", "libdbus-1-3", "libx11-6",
    "libxext6", "libxrandr2", "libxi6", "libxinerama1", "libxcursor1",
    "libxss1", "libxfixes3", "libxrender1", "libxcb1", "libasound2",
    "libpulse0", "libgbm1", "libdrm2", "libgl1", "libegl1",
    "libwayland-client0", "libwayland-egl1",
]

URI_RE = re.compile(r"^'([^']+)' (\S+) (\d+) MD5Sum:([0-9a-f]{32})")


def get_uris():
    cmd = ["apt-get"] + APTOPTS + ["install", "--print-uris", "-y", "--no-install-recommends"] + PACKAGES
    out = subprocess.run(cmd, capture_output=True, text=True).stdout
    entries = []
    for line in out.splitlines():
        m = URI_RE.match(line)
        if m:
            entries.append({"url": m.group(1), "name": m.group(2), "size": int(m.group(3)), "md5": m.group(4)})
    return entries


def main():
    os.makedirs(f"{APT}/state/lists/partial", exist_ok=True)
    os.makedirs(f"{APT}/cache/archives/partial", exist_ok=True)
    os.makedirs(DEBS, exist_ok=True)
    with open(f"{APT}/sources.list", "w") as f:
        f.write(f"deb [arch=arm64 trusted=yes] https://ports.ubuntu.com/ubuntu-ports {SUITE} main universe\n")
    subprocess.run(["apt-get"] + APTOPTS + ["update", "-qq"], capture_output=True)
    entries = get_uris()
    if not entries:
        # retry update loudly once
        subprocess.run(["apt-get"] + APTOPTS + ["update"], capture_output=True)
        entries = get_uris()
    if not entries:
        print("ERROR: no URIs resolved", file=sys.stderr)
        sys.exit(1)
    print(f"{len(entries)} packages to fetch")

    for e in entries:
        fname = e["name"].replace("%3a", ":")
        dest = os.path.join(DEBS, fname)
        ok = False
        if os.path.exists(dest):
            ok = hashlib.md5(open(dest, "rb").read()).hexdigest() == e["md5"]
        if not ok:
            subprocess.run(["curl", "-fsSL", "--retry", "3", "-o", dest, e["url"]], check=True)
            if hashlib.md5(open(dest, "rb").read()).hexdigest() != e["md5"]:
                print(f"MD5 MISMATCH for {fname}", file=sys.stderr)
                sys.exit(1)
        subprocess.run(["dpkg-deb", "-x", dest, OUT], check=True)
    print("extracted all into", OUT)

    # multiarch search-path symlinks so ld/gcc find libs via =/lib64, =/usr/lib64
    for link, target in [("lib64", "lib/aarch64-linux-gnu"), ("usr/lib64", "usr/lib/aarch64-linux-gnu")]:
        os.makedirs(os.path.join(OUT, os.path.dirname(link)), exist_ok=True)
        dst = os.path.join(OUT, link)
        if not os.path.exists(dst):
            os.symlink(target, dst)

    # glibc version sanity
    for c in [f"{OUT}/lib/aarch64-linux-gnu/libc.so.6", f"{OUT}/usr/lib/aarch64-linux-gnu/libc.so.6"]:
        if os.path.exists(c):
            v = subprocess.run(["strings", c], capture_output=True, text=True).stdout
            for line in v.splitlines():
                if "GNU C Library" in line:
                    print("sysroot libc:", line)
                    break
            break
    print("sysroot ready:", OUT)


if __name__ == "__main__":
    main()
