#!/bin/bash
set -e

SHELL_FOLDER=$(cd "$(dirname "$0")/.."; pwd)
IMAGE="$SHELL_FOLDER/output/rootfs/rootfs.img"
LOOP_DEVICE=""

if [ -e "$IMAGE" ]; then
    echo "Image already exists; refusing to overwrite: $IMAGE"
    exit 1
fi
if [ "$(id -u)" -ne 0 ]; then
    echo "Please run this script with sudo."
    exit 1
fi

cleanup()
{
    if [ -n "$LOOP_DEVICE" ]; then
        losetup --detach "$LOOP_DEVICE"
    fi
}
trap cleanup EXIT

mkdir -p "$SHELL_FOLDER/output/rootfs"
# 使用独占创建，避免覆盖在检查后出现的文件。
(set -o noclobber; : > "$IMAGE")
truncate -s 1G "$IMAGE"
sfdisk "$IMAGE" < "$SHELL_FOLDER/build_rootfs/sfdisk"
LOOP_DEVICE=$(losetup --find --show --partscan "$IMAGE")
mkfs.vfat -F 32 "${LOOP_DEVICE}p1"
mkfs.ext4 "${LOOP_DEVICE}p2"
sync
echo "A new 1 GiB image with FAT32 and ext4 partitions has been created."
