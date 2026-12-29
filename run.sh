#!/bin/bash

SHELL_FOLDER=$(cd "$(dirname "$0")"; pwd)
DEFAULT_VC="1280x720"
SHARE_DIR="$SHELL_FOLDER/output/ch17/share"
mkdir -p "$SHELL_FOLDER/output/log" "$SHARE_DIR" || exit 1


"$SHELL_FOLDER/output/qemu/bin/qemu-system-riscv64" \
    -M quard-star \
    -m 1G \
    -smp 8 \
    -drive "if=pflash,bus=0,unit=0,format=raw,file=$SHELL_FOLDER/output/fw/fw.bin" \
    -drive "if=none,file=$SHELL_FOLDER/output/rootfs/rootfs.img,format=raw,id=hd0" \
    -global virtio-mmio.force-legacy=false \
    -device virtio-blk-device,drive=hd0 \
    -device virtio-gpu-device,id=video0,xres=1280,yres=720 \
    -fsdev "local,id=fsdev0,path=$SHARE_DIR,security_model=mapped-xattr" \
    -device virtio-9p-device,id=fs0,fsdev=fsdev0,mount_tag=hostshare \
    -fw_cfg "name=opt/qemu_cmdline,string=qemu_vc=$DEFAULT_VC" \
    -chardev "vc,id=uart0,width=1280,height=720,logfile=$SHELL_FOLDER/output/log/ch19-uart0.log" \
    --serial chardev:uart0 \
    --serial vc:$DEFAULT_VC \
    --serial vc:$DEFAULT_VC \
    --monitor vc:$DEFAULT_VC \
    --parallel none
