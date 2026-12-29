#!/bin/bash
set -eu

ROOT=$(cd "$(dirname "$0")/.."; pwd)
WORK="$ROOT/output/ch19"
SHARE="$ROOT/output/ch17/share"
CROSS_PREFIX=${CROSS_PREFIX:-/opt/riscv64--glibc--bleeding-edge-2020.08-1/bin/riscv64-linux}
JOBS=${JOBS:-4}
mkdir -p "$WORK" "$SHARE"
cd "$WORK"

# 编译sudo
src=sudo-1.9.17p2
if [ ! -f "$src.tar.gz" ]; then
    curl -fL --max-time 120 "https://www.sudo.ws/dist/$src.tar.gz" -o "$src.tar.gz.part"
    mv "$src.tar.gz.part" "$src.tar.gz"
fi
echo "4a38a1ab3adb1199257edc2a7c4a2bd714665eb605b04368843b06dada2cfcfb  $src.tar.gz" | sha256sum -c -
if [ ! -f "$src/configure" ]; then
    tar -xzf "$src.tar.gz"
fi
cd "$src"
if [ ! -f Makefile ]; then
    CC="$CROSS_PREFIX-gcc" CXX="$CROSS_PREFIX-g++" ./configure \
        --build="$(gcc -dumpmachine)" --host="$("$CROSS_PREFIX-gcc" -dumpmachine)" \
        --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
        --without-pam --without-sendmail --disable-nls --disable-zlib \
        --enable-static-sudoers --disable-shared-libutil
fi
make -j"$JOBS"
install -m 755 src/sudo "$SHARE/sudo"
install -m 755 plugins/sudoers/visudo "$SHARE/visudo"

DEST="$ROOT/output/rootfs/rootfs"
install -D -m 755 src/sudo "$DEST/usr/bin/sudo"
install -D -m 755 plugins/sudoers/visudo "$DEST/usr/sbin/visudo"
mkdir -p "$DEST/run" "$DEST/var/lib/sudo"
