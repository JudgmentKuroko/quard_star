#!/bin/bash
set -e

SHELL_FOLDER=$(cd "$(dirname "$0")/.."; pwd)
ROOTFS_DIR="$SHELL_FOLDER/output/rootfs"
IMAGE="$ROOTFS_DIR/rootfs.img"
LOOP_DEVICE=""
BOOT_MOUNTED=0
ROOT_MOUNTED=0

if [ "$(id -u)" -ne 0 ]; then
    echo "Please run this script with sudo."
    exit 1
fi

for file in "$IMAGE" "$ROOTFS_DIR/bootfs/Image" \
    "$ROOTFS_DIR/bootfs/quard_star.dtb" "$ROOTFS_DIR/bootfs/boot.scr" \
    "$ROOTFS_DIR/rootfs/sbin/init" "$ROOTFS_DIR/rootfs/usr/bin/sudo" \
    "$ROOTFS_DIR/rootfs/etc/sudoers"; do
    test -f "$file"
done

if pgrep -f '[q]emu-system-riscv64' >/dev/null ||
    [ -n "$(losetup -j "$IMAGE")" ]; then
    echo "Please close QEMU and detach existing loop devices for this image."
    exit 1
fi

cleanup()
{
    if [ "$ROOT_MOUNTED" -eq 1 ]; then
        umount "$ROOTFS_DIR/target/rootfs" || return 1
    fi
    if [ "$BOOT_MOUNTED" -eq 1 ]; then
        umount "$ROOTFS_DIR/target/bootfs" || return 1
    fi
    if [ -n "$LOOP_DEVICE" ]; then
        losetup --detach "$LOOP_DEVICE"
    fi
}
trap cleanup EXIT

mkdir -p "$ROOTFS_DIR/target/bootfs" "$ROOTFS_DIR/target/rootfs"
LOOP_DEVICE=$(losetup --find --show --partscan "$IMAGE")
mount -t vfat "${LOOP_DEVICE}p1" "$ROOTFS_DIR/target/bootfs"
BOOT_MOUNTED=1
mount -t ext4 "${LOOP_DEVICE}p2" "$ROOTFS_DIR/target/rootfs"
ROOT_MOUNTED=1

cp "$ROOTFS_DIR/bootfs/Image" "$ROOTFS_DIR/bootfs/quard_star.dtb" \
    "$ROOTFS_DIR/bootfs/boot.scr" "$ROOTFS_DIR/target/bootfs/"
cp -a --remove-destination "$ROOTFS_DIR/rootfs/." \
    "$ROOTFS_DIR/target/rootfs/"

chown -hR root:root "$ROOTFS_DIR/target/rootfs"

chown -hR 1000:1000 "$ROOTFS_DIR/target/rootfs/home/xiaoming"
chmod 700 "$ROOTFS_DIR/target/rootfs/home/root"
chmod 755 "$ROOTFS_DIR/target/rootfs/home/xiaoming"
chmod 600 "$ROOTFS_DIR/target/rootfs/etc/shadow"
chmod 644 "$ROOTFS_DIR/target/rootfs/etc/busybox.conf"
chmod 440 "$ROOTFS_DIR/target/rootfs/etc/sudoers"
chmod 4755 "$ROOTFS_DIR/target/rootfs/usr/bin/sudo"

sync
echo "Boot files and init have been copied to the image."
