# FunkinARM64
A port of the well-known rhythm game made by the @FunkinCrew with HaxeFlixel for Linux ARM64 and other platforms


# Friday Night Funkin' V-Slice (v0.8.6) — ARM


Native Linux ARM64 (aarch64) build of **Friday Night Funkin' V-Slice 0.8.6**, optimized for 64-bit ARM single-board computers (like the Raspberry Pi 4/5 running a 64-bit OS), ARM Linux handhelds, and 64-bit ARM desktop environments, as well as planned Windows ARM, Linux ARM32, and Android ARMv7 builds (see GitHub Actions)

* Game by The Funkin' Crew ([FunkinCrew/Funkin](https://github.com/FunkinCrew/Funkin), tag `v0.8.6`)
* ARM64 cross-build pipeline & packaging by [Miiyamoto255](https://github.com/Miiyamoto255)
* Built with Haxe 4.3.6 + hxcpp (native C++ target — same code path as the official Linux builds)

---

## 📥 Downloads


* **`fnf-vslice_0.8.6_arm64.deb`** — Debian/Ubuntu package installer (Recommended)

Grab it from the [Releases page](https://github.com/Miiyamoto255/FunkinARM64/releases).
A GitHub Actions workflow (`.github/workflows/build-fnf-vslice`) rebuilds the package on every update: it cross-compiles the game with an Ubuntu jammy gcc-12 aarch64 toolchain, headless-boots the ARM64 binary under qemu-user + Xvfb to verify it reaches the end of the preloader, and attaches the `.deb` to the release automatically.

---

## 🚀 Installation Instructions


### Method 1: Using `dpkg` (Recommended for Debian/Ubuntu-based distros)

1. Download the `.deb` file from the assets below or directly via terminal:
   ```bash
   wget https://github.com/Miiyamoto255/FunkinARM64/releases/download/v0.8.6/fnf-vslice_0.8.6_arm64.deb
   ```

2. Install the package using dpkg:
   ```bash
   sudo dpkg -i fnf-vslice_0.8.6_arm64.deb
   ```

3. Automatically resolve and install any missing system dependencies:
   ```bash
   sudo apt-get install -f -y
   ```

### What gets installed

* Game files → `/opt/fnf-vslice/`
* Command → `/usr/bin/fnf-vslice`
* Menu entry → *Games* category (`fnf-vslice.desktop`)
* Mods folder → `/opt/fnf-vslice/mods` (Polymod mods, same format as official V-Slice)

## Don't forget to replace the version in the URL if you picked a different release!!!


📦 Dependencies & Requirements

* **CPU:** any aarch64 (ARMv8-A) Linux system, 2 GB RAM minimum
* **OS:** Ubuntu 22.04+, Debian 12 (Bookworm)+, Raspberry Pi OS Bookworm (glibc ≥ 2.35)
* **GPU:** OpenGL ES 2.0 / OpenGL 2.1+ (VideoCore, Panfrost, VC4, llvmpipe, ...)

The package declares its runtime dependencies automatically (`libc6`, `libstdc++6`, `libudev1`, X11/Wayland client libs, `libasound2`, `libpulse0`, `libgbm1`, `libdrm2`, `libgl1`, `libegl1`, `libdbus-1-3`, `libvlc5`, `libvlccore9`, `vlc-plugin-base`, `vlc-plugin-video-output`). If you encounter missing library errors, ensure the core ones are installed on your system:

```bash
sudo apt-get update && sudo apt-get install -y \
    libgl1 \
    libegl1 \
    libasound2 \
    libpulse0 \
    libvlc5 \
    libvlccore9 \
    vlc-plugin-base \
    vlc-plugin-video-output \
    libudev1 \
    libgbm1 \
    libdrm2
```


🎮 How to Play
 * From your Desktop Environment: Look for Friday Night Funkin' (V-Slice) in your application launcher under the Games category.
 * From the Terminal: Simply type:
   fnf-vslice


🛠 Building from Source (ARM64)

Two supported routes:

### A. One-click CI build (this repo)

The included workflow runs the full pipeline in `scripts/ci-build.sh`:

1. Host toolchain: Haxe 4.3.6 + Neko 2.4.1, FunkinCrew's patched `haxelib`/`hmm`
2. Shallow clone of `FunkinCrew/Funkin` at tag `v0.8.6` (`--depth 1`) with the `Funkin.assets`/`Funkin.art` submodules
3. `hmm install` for all game dependencies (lime/openfl/flixel/hxcpp FunkinCrew forks)
4. ARM64 source patches (`scripts/arm64-patches.sh`): OpenAL x86 `cpuid.h` guard, SDL XInput-gesture/PipeWire/strlcpy toggles, harfbuzz `-Wredundant-decls` fix, dbus sysroot include paths
5. Cross toolchain: Ubuntu jammy gcc-12 aarch64 compiler + jammy arm64 sysroot (glibc 2.35 target), built from .deb packages — no root required
6. `lime rebuild cpp` twice (host x86_64 tool ndll + ARM64 ndll), then `lime build linux -release` with `HXCPP_ARM64` cross defines
7. Headless verification: qemu-user-static + Xvfb boots the ARM64 binary through the entire preloader
8. Packaging: `scripts/pack-deb.sh` produces `fnf-vslice_0.8.6_arm64.deb` (creator: Miiyamoto255/FunkinCrew) and publishes it as a Release asset

### B. Manual build on an x86_64 machine

Run the same steps from `scripts/ci-build.sh` locally — every command is plain bash/python and needs no root.

### C. Native build on an ARM64 machine

Follow the [official compiling guide](https://github.com/FunkinCrew/Funkin/blob/v0.8.6/docs/COMPILING.md) on an aarch64 host, then apply `scripts/arm64-patches.sh` (without the sysroot argument) and `haxelib run lime build linux -release -DHXCPP_ARM64 -DHXCPP_LINUX_ARM64`.

### D. Multiarch compiling script
Install the FunkinARM64AutoCompile script in Releases, do chmod +x build_fnf_vslice.sh and sudo ./build_fnf_vslice.
Compile using the user-friendly terminal GUI/Whiptail.

🐛 Bug Reports & Feedback
If you encounter any graphical glitches, performance drops, or audio stuttering on your specific ARM device, please open an issue on the Issues Tracker with your device details and OS version.

## 🙏 Credits

* **Game & assets:** [The Funkin' Crew / FunkinCrew](https://github.com/FunkinCrew/Funkin) — ninjamuffin99, PhantomArcade, kawaisprite, evilsk8r and contributors
* **Engine:** HaxeFlixel / Lime / OpenFL
* **ARM64 port & packaging:** Miiyamoto255
* Not associated with The Funkin' Crew
