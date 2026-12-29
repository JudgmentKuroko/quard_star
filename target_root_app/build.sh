#!/bin/bash
set -eu

ROOT=$(cd "$(dirname "$0")/.."; pwd)
WORK="$ROOT/output/ch17"
DEST="$ROOT/output/rootfs/rootfs"
CROSS_PREFIX=${CROSS_PREFIX:-/opt/riscv64--glibc--bleeding-edge-2020.08-1/bin/riscv64-linux}
SYSROOT=$("$CROSS_PREFIX-gcc" -print-sysroot)
JOBS=${JOBS:-4}
mkdir -p "$WORK/share" "$DEST/bin" "$DEST/usr/bin" "$DEST/lib" "$DEST/mnt"

build_app() (
    cd "$WORK"
    name=${1%%-*}
    archive="$1.tar.gz"
    if [ ! -f "$archive" ]; then
        curl -fL --max-time 120 "https://mirrors.tuna.tsinghua.edu.cn/gnu/$name/$archive" -o "$archive.part" ||
            curl -fL "https://ftp.gnu.org/gnu/$name/$archive" -o "$archive.part"
        mv "$archive.part" "$archive"
    fi
    echo "$2  $archive" | sha256sum -c -
    shift 2
    src=${archive%.tar.gz}
    if [ ! -f "$src/configure" ]; then
        tar -xzf "$archive"
    fi
    cd "$src"
    if [ ! -f Makefile ]; then
        CC="$CROSS_PREFIX-gcc" CXX="$CROSS_PREFIX-g++" ./configure \
            --build="$(gcc -dumpmachine)" --host="$("$CROSS_PREFIX-gcc" -dumpmachine)" "$@"
    fi
    make -j"$JOBS"
    if [ "$name" = ncurses ]; then
        make DESTDIR="$WORK/$name-staging" install.progs install.data
    else
        make DESTDIR="$WORK/$name-staging" install
    fi
)

# 编译bash
build_app bash-5.1.8 0cfb5c9bb1a29f800a97bd242d19511c997a1013815b805e0fdd32214113d6be --prefix=/usr
# 编译make
build_app make-4.3 e05fdde47c5f7ca45cb697e973894ff4f5d79e13b750ed57d7b66d8defc78e19 --prefix=/usr
# 编译ncurses
build_app ncurses-6.2 30306e0c76e0f9f1f0de987cf1c82a5c21e1ce6568b9227f7da5b71cbea86c9d \
    --prefix=/usr/local --disable-stripping --without-cxx --without-cxx-binding --without-tests

cp -a --remove-destination "$WORK/ncurses-staging/usr/local" "$DEST/usr/"
install -m 755 "$SYSROOT/usr/lib/libncurses.so.6.1" "$DEST/usr/local/lib/"
ln -sfn libncurses.so.6.1 "$DEST/usr/local/lib/libncurses.so.6"
ln -sfn libncurses.so.6 "$DEST/usr/local/lib/libncurses.so"
ln -sfn ../usr/local/lib/libncurses.so.6 "$DEST/lib/libncurses.so.6"
install -m 755 "$WORK/bash-staging/usr/bin/bash" "$DEST/bin/bash"
install -m 755 "$WORK/make-staging/usr/bin/make" "$DEST/usr/bin/make"
install -m 755 "$DEST/usr/bin/make" "$WORK/share/make"

CROSS_PREFIX="$CROSS_PREFIX" JOBS="$JOBS" bash "$ROOT/target_root_app/build_sudo.sh"

# 安装screenFetch
screenfetch="$ROOT/output/ch19/screenfetch-dev"
if [ ! -f "$screenfetch" ]; then
    curl -fL --max-time 120 https://raw.githubusercontent.com/KittyKatt/screenFetch/v3.9.1/screenfetch-dev -o "$screenfetch.part"
    mv "$screenfetch.part" "$screenfetch"
fi
echo "8bcdefc6643656de647b02e9caaac5611ac4ba98dc3ad68629a51ef457b4e7e4  $screenfetch" | sha256sum -c -
install -m 755 "$screenfetch" "$DEST/usr/bin/screenfetch"
install -m 755 "$screenfetch" "$WORK/share/screenfetch"
