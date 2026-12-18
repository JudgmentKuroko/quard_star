#!/bin/bash
set -e

SHELL_FOLDER=$(cd "$(dirname "$0")";pwd)
JOBS=${JOBS:-4}
cd "$SHELL_FOLDER"

cd qemu-8.0.0
if [ ! -f "$SHELL_FOLDER/qemu-8.0.0/build/build.ninja" ]; then
./configure --prefix=$SHELL_FOLDER/output/qemu  --target-list=riscv64-softmmu --enable-gtk  --enable-virtfs --disable-gio
fi  
make -j"$JOBS"
make install
cd ..
# Build low-level firmware
(
    set -e
    cd "$SHELL_FOLDER"

    CROSS_PREFIX=/opt/riscv64--glibc--bleeding-edge-2020.08-1/bin/riscv64-linux
    SYSROOT=$("${CROSS_PREFIX}-gcc" -print-sysroot)
    FW_DIR="$SHELL_FOLDER/output/lowlevelboot"

    mkdir -p "$FW_DIR"

    "$CROSS_PREFIX-gcc" -x assembler-with-cpp \
        -c lowlevelboot/startup.s \
        -o "$FW_DIR/startup.o"

    "$CROSS_PREFIX-gcc" -nostdlib -static \
        -T lowlevelboot/boot.lds \
        -Wl,--build-id=none \
        -Wl,-Map="$FW_DIR/lowlevel_fw.map" \
        -Wl,--gc-sections \
        "$FW_DIR/startup.o" \
        -o "$FW_DIR/lowlevel_fw.elf"

    "$CROSS_PREFIX-objcopy" -O binary -S \
        "$FW_DIR/lowlevel_fw.elf" "$FW_DIR/lowlevel_fw.bin"

    "$CROSS_PREFIX-objdump" --source --demangle --disassemble --reloc --wide \
        "$FW_DIR/lowlevel_fw.elf" > "$FW_DIR/lowlevel_fw.lst"

    # Build OpenSBI
    mkdir -p "$SHELL_FOLDER/output/opensbi"

    make -C "$SHELL_FOLDER/opensbi-1.2" \
        CROSS_COMPILE="$CROSS_PREFIX-" \
        PLATFORM=quard_star

    cp "$SHELL_FOLDER/opensbi-1.2/build/platform/quard_star/firmware/fw_jump.bin" \
        "$SHELL_FOLDER/output/opensbi/fw_jump.bin"

    # 将硬件描述编译成 OpenSBI 可读取的二进制设备树
    dtc -I dts -O dtb \
        -o "$SHELL_FOLDER/output/opensbi/quard_star_sbi.dtb" \
        "$SHELL_FOLDER/dts/quard_star_sbi.dts"
    
    # 编译trusted_domain
    mkdir -p "$SHELL_FOLDER/output/trusted_domain"

    "$CROSS_PREFIX-gcc" -x assembler-with-cpp \
        -c "$SHELL_FOLDER/trusted_domain/startup.s" \
        -o "$SHELL_FOLDER/output/trusted_domain/startup.o"

    "$CROSS_PREFIX-gcc" -nostdlib -static \
        -T "$SHELL_FOLDER/trusted_domain/link.lds" \
        -Wl,--build-id=none \
        -Wl,-Map="$SHELL_FOLDER/output/trusted_domain/trusted_fw.map" \
        -Wl,--gc-sections \
        "$SHELL_FOLDER/output/trusted_domain/startup.o" \
        -o "$SHELL_FOLDER/output/trusted_domain/trusted_fw.elf"

    "$CROSS_PREFIX-objcopy" -O binary -S \
        "$SHELL_FOLDER/output/trusted_domain/trusted_fw.elf" \
        "$SHELL_FOLDER/output/trusted_domain/trusted_fw.bin"

    "$CROSS_PREFIX-objdump" --source --demangle --disassemble --reloc --wide \
        "$SHELL_FOLDER/output/trusted_domain/trusted_fw.elf" \
        > "$SHELL_FOLDER/output/trusted_domain/trusted_fw.lst"

    # 编译uboot
    mkdir -p "$SHELL_FOLDER/output/uboot"

    # 生成uboot.dtb
    dtc -I dts -O dtb \
        -o "$SHELL_FOLDER/output/uboot/quard_star_uboot.dtb" \
        "$SHELL_FOLDER/dts/quard_star_uboot.dts"

    make -C "$SHELL_FOLDER/u-boot-2023.04" \
        CROSS_COMPILE="$CROSS_PREFIX-" \
        qemu-quard-star_defconfig

    make -C "$SHELL_FOLDER/u-boot-2023.04" \
        CROSS_COMPILE="$CROSS_PREFIX-" \
        EXT_DTB="$SHELL_FOLDER/output/uboot/quard_star_uboot.dtb" -j"$JOBS"

    cp "$SHELL_FOLDER/u-boot-2023.04/u-boot" \
        "$SHELL_FOLDER/output/uboot/u-boot.elf"
    cp "$SHELL_FOLDER/u-boot-2023.04/u-boot.map" \
        "$SHELL_FOLDER/output/uboot/u-boot.map"
    cp "$SHELL_FOLDER/u-boot-2023.04/u-boot.bin" \
        "$SHELL_FOLDER/output/uboot/u-boot.bin"

    "$CROSS_PREFIX-objdump" --source --demangle --disassemble --reloc --wide \
        "$SHELL_FOLDER/output/uboot/u-boot.elf" \
        > "$SHELL_FOLDER/output/uboot/u-boot.lst"

    # 编译linux kernel（仅准备内核，不代替后续根文件系统练习）
    mkdir -p "$SHELL_FOLDER/output/linux_kernel"
    if [ ! -f "$SHELL_FOLDER/linux-6.1.11/.config" ]; then
        make -C "$SHELL_FOLDER/linux-6.1.11" ARCH=riscv \
            CROSS_COMPILE="$CROSS_PREFIX-" quard_star_defconfig
    fi
    make -C "$SHELL_FOLDER/linux-6.1.11" ARCH=riscv \
        CROSS_COMPILE="$CROSS_PREFIX-" \
        -j"$JOBS" Image
    cp "$SHELL_FOLDER/linux-6.1.11/arch/riscv/boot/Image" \
        "$SHELL_FOLDER/output/linux_kernel/Image"

    # Package the Flash image
    mkdir -p "$SHELL_FOLDER/output/fw"
    FLASH_IMAGE="$SHELL_FOLDER/output/fw/fw.bin"

    dd if=/dev/zero of="$FLASH_IMAGE" bs=1M count=32

    dd if="$FW_DIR/lowlevel_fw.bin" of="$FLASH_IMAGE" \
        bs=1K seek=0 conv=notrunc
    
    # 设备树放在镜像偏移 512 KiB，对应 Flash 地址 0x20080000
    dd if="$SHELL_FOLDER/output/opensbi/quard_star_sbi.dtb" \
        of="$FLASH_IMAGE" bs=1K seek=512 conv=notrunc

    dd if="$SHELL_FOLDER/output/uboot/quard_star_uboot.dtb" \
        of="$FLASH_IMAGE" bs=1K seek=1024 conv=notrunc

    dd if="$SHELL_FOLDER/output/opensbi/fw_jump.bin" of="$FLASH_IMAGE" \
        bs=1K seek=2048 conv=notrunc
    
    dd if="$SHELL_FOLDER/output/trusted_domain/trusted_fw.bin" \
        of="$FLASH_IMAGE" bs=1K seek=4096 conv=notrunc

    dd if="$SHELL_FOLDER/output/uboot/u-boot.bin" \
        of="$FLASH_IMAGE" bs=1K seek=8192 conv=notrunc

    # 编译busybox-1.33.2
    mkdir -p "$SHELL_FOLDER/output/busybox"
    make -C "$SHELL_FOLDER/busybox-1.33.2" \
        ARCH=riscv CROSS_COMPILE="$CROSS_PREFIX-" quard_star_defconfig
    make -C "$SHELL_FOLDER/busybox-1.33.2" \
        ARCH=riscv CROSS_COMPILE="$CROSS_PREFIX-" -j"$JOBS"
    make -C "$SHELL_FOLDER/busybox-1.33.2" \
        ARCH=riscv CROSS_COMPILE="$CROSS_PREFIX-" install

    # 合成文件系统映像
    mkdir -p "$SHELL_FOLDER/output/rootfs/bootfs" \
        "$SHELL_FOLDER/output/rootfs/rootfs/sbin" \
        "$SHELL_FOLDER/output/rootfs/rootfs/dev"
    cp "$SHELL_FOLDER/output/linux_kernel/Image" \
        "$SHELL_FOLDER/output/rootfs/bootfs/Image"
    cp "$SHELL_FOLDER/output/uboot/quard_star_uboot.dtb" \
        "$SHELL_FOLDER/output/rootfs/bootfs/quard_star.dtb"
    "$SHELL_FOLDER/u-boot-2023.04/tools/mkimage" \
        -A riscv -O linux -T script -C none -a 0 -e 0 \
        -n "Distro Boot Script" \
        -d "$SHELL_FOLDER/dts/quard_star_uboot.cmd" \
        "$SHELL_FOLDER/output/rootfs/bootfs/boot.scr"
    cp -a --remove-destination "$SHELL_FOLDER/output/busybox/." \
        "$SHELL_FOLDER/output/rootfs/rootfs/"

    # 复制动态链接库和工具
    mkdir -p "$SHELL_FOLDER/output/rootfs/rootfs/lib" \
        "$SHELL_FOLDER/output/rootfs/rootfs/usr/bin"

    cp -a --remove-destination "$SYSROOT/lib/." \
        "$SHELL_FOLDER/output/rootfs/rootfs/lib/"

    cp -a --remove-destination "$SYSROOT/usr/bin/." \
        "$SHELL_FOLDER/output/rootfs/rootfs/usr/bin/"

    ln -sfn lib "$SHELL_FOLDER/output/rootfs/rootfs/lib64"


    cp -a --remove-destination "$SHELL_FOLDER/target_root_script/." \
        "$SHELL_FOLDER/output/rootfs/rootfs/"

    mkdir -p "$SHELL_FOLDER/output/rootfs/rootfs/proc" \
        "$SHELL_FOLDER/output/rootfs/rootfs/sys" \
        "$SHELL_FOLDER/output/rootfs/rootfs/dev" \
        "$SHELL_FOLDER/output/rootfs/rootfs/tmp"

)
