#!/usr/bin/env python3
"""Patch hxcpp's linux toolchain for cross-building to aarch64 against a
sysroot (Ubuntu jammy). Adds sysroot include/lib paths, rpath-link for
transitive shared-library deps, and GCC_EXEC_PREFIX for the relocated
Debian-layout cross toolchain.

Usage: patch-hxcpp-toolchain.py <linux-toolchain.xml> <sysroot-dir> <crosstc-dir>
"""
import sys

xml_path, sysroot, crosstc = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(xml_path).read()

# 1. compiler: sysroot includes (multiarch first, then common, then dbus)
anchor = '  <objdir value="obj/linux${OBJEXT}/"/>'
add = (anchor + "\n"
       + f'  <flag value="-I{sysroot}/usr/include/aarch64-linux-gnu"/>\n'
       + f'  <flag value="-I{sysroot}/usr/include"/>\n'
       + f'  <flag value="-I{sysroot}/usr/include/dbus-1.0"/>')
assert anchor in s, "compiler objdir anchor not found"
s = s.replace(anchor, add, 1)

# 2. dll linker: sysroot lib dir + rpath-link (transitive deps)
anchor2 = '  <ext value=".dso"/>'
add2 = (anchor2 + "\n"
        + f'  <flag value="-L{sysroot}/usr/lib/aarch64-linux-gnu"/>\n'
        + f'  <flag value="-Wl,-rpath-link,{sysroot}/usr/lib/aarch64-linux-gnu"/>')
assert anchor2 in s, "dll linker anchor not found"
s = s.replace(anchor2, add2, 1)

# 3. exe linker: same
anchor3 = '  <flag value="-rdynamic"/>'
add3 = (anchor3 + "\n"
        + f'  <flag value="-L{sysroot}/usr/lib/aarch64-linux-gnu"/>\n'
        + f'  <flag value="-Wl,-rpath-link,{sysroot}/usr/lib/aarch64-linux-gnu"/>')
assert anchor3 in s, "exe linker anchor not found"
s = s.replace(anchor3, add3, 1)

# 4. cross GCC_EXEC_PREFIX (relocated Debian cross toolchain)
anchor4 = '<section if="xcompile" >'
add4 = (anchor4 + "\n"
        + f'   <setenv name="GCC_EXEC_PREFIX" value="{crosstc}/usr/lib/gcc-cross/" if="xcompile"/>')
assert anchor4 in s, "xcompile anchor not found"
s = s.replace(anchor4, add4, 1)

open(xml_path, "w").write(s)
print("patched", xml_path)
