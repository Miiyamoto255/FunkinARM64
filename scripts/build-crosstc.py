#!/usr/bin/env python3
"""Build a jammy-based gcc-12 aarch64 cross toolchain (Debian layout) from
Ubuntu jammy amd64 packages, extracted into a relocatable prefix.

The produced toolchain targets glibc 2.35 (Ubuntu 22.04 / Debian 12 base),
giving the widest compatibility on ARM64 devices (RPi OS Bookworm, etc.).
Requires GCC_EXEC_PREFIX=<prefix>/usr/lib/gcc-cross/ at use time.

Usage: build-crosstc.py <out-dir> <apt-state-dir>
"""
import os, re, subprocess, sys, hashlib

OUT = sys.argv[1] if len(sys.argv) > 1 else "./crosstc"
APT = sys.argv[2] if len(sys.argv) > 2 else "./apt-cross"
DEBS = os.path.join(APT, "debs")

APTOPTS = [
    "-o", f"Dir::State={APT}/state",
    "-o", f"Dir::State::status={APT}/status",
    "-o", f"Dir::Cache={APT}/cache",
    "-o", f"Dir::Etc::sourcelist={APT}/sources.list",
    "-o", "Dir::Etc::sourceparts=/dev/null",
    "-o", "APT::Architecture=amd64",
    "-o", "APT::Architectures::=amd64",
]

PACKAGES = [
    "gcc-12-aarch64-linux-gnu",
    "g++-12-aarch64-linux-gnu",
    "cpp-12-aarch64-linux-gnu",
    "binutils-aarch64-linux-gnu",
    "libbinutils",
    "libc6-dev-arm64-cross",
    "libstdc++-12-dev-arm64-cross",
    "libgcc-12-dev-arm64-cross",
    "linux-libc-dev-arm64-cross",
]

URI_RE = re.compile(r"^'([^']+)' (\S+) (\d+) MD5Sum:([0-9a-f]{32})")


def main():
    os.makedirs(f"{APT}/state/lists/partial", exist_ok=True)
    os.makedirs(f"{APT}/cache/archives/partial", exist_ok=True)
    os.makedirs(DEBS, exist_ok=True)
    with open(f"{APT}/sources.list", "w") as f:
        f.write("deb [arch=amd64 trusted=yes] https://archive.ubuntu.com/ubuntu jammy main universe\n")
    subprocess.run(["apt-get"] + APTOPTS + ["update", "-qq"], capture_output=True)
    out = subprocess.run(["apt-get"] + APTOPTS + ["install", "--print-uris", "-y", "--no-install-recommends"] + PACKAGES,
                         capture_output=True, text=True).stdout
    entries = []
    for line in out.splitlines():
        m = URI_RE.match(line)
        if m:
            entries.append((m.group(1), m.group(2).replace("%3a", ":"), m.group(4)))
    if not entries:
        print("ERROR: no URIs resolved", file=sys.stderr)
        sys.exit(1)
    print(f"{len(entries)} packages")
    for url, fname, md5 in entries:
        dest = os.path.join(DEBS, fname)
        ok = os.path.exists(dest) and hashlib.md5(open(dest, "rb").read()).hexdigest() == md5
        if not ok:
            subprocess.run(["curl", "-fsSL", "--retry", "3", "-o", dest, url], check=True)
            if hashlib.md5(open(dest, "rb").read()).hexdigest() != md5:
                print(f"MD5 MISMATCH {fname}", file=sys.stderr)
                sys.exit(1)
        subprocess.run(["dpkg-deb", "-x", dest, OUT], check=True)
        print("ok", fname)
    # make gcc sysroot includes available at usr/include too (hardlink copy)
    base = f"{OUT}/usr/aarch64-linux-gnu"
    if os.path.isdir(f"{base}/include") and not os.path.isdir(f"{base}/usr/include"):
        os.makedirs(f"{base}/usr", exist_ok=True)
        subprocess.run(["cp", "-al", f"{base}/include", f"{base}/usr/include"], check=True)
    subprocess.run([f"{OUT}/usr/bin/aarch64-linux-gnu-g++-12", "--version"], check=True, capture_output=True)
    print("cross gcc-12 ready:", f"{OUT}/usr/bin/aarch64-linux-gnu-g++-12")


if __name__ == "__main__":
    main()
