SHELL_FOLDER=$(cd "$(dirname "$0")";pwd)

cd qemu-6.0.0
if [ ! -d "$SHELL_FOLDER/output/qemu" ]; then  
./configure --prefix=$SHELL_FOLDER/output/qemu  --target-list=riscv64-softmmu --enable-gtk  --enable-virtfs --disable-gio
fi  
make -j16
make install
cd ..
# Build low-level firmware
(
    set -e
    cd "$SHELL_FOLDER"

    CROSS_PREFIX=/opt/riscv64--glibc--bleeding-edge-2020.08-1/bin/riscv64-linux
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

    make -C "$SHELL_FOLDER/opensbi-0.9" \
        CROSS_COMPILE="$CROSS_PREFIX-" \
        PLATFORM=quard_star

    cp "$SHELL_FOLDER/opensbi-0.9/build/platform/quard_star/firmware/fw_jump.bin" \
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

    make -C "$SHELL_FOLDER/u-boot-2021.07" \
        CROSS_COMPILE="$CROSS_PREFIX-" \
        qemu-quard-star_defconfig

    make -C "$SHELL_FOLDER/u-boot-2021.07" \
        CROSS_COMPILE="$CROSS_PREFIX-" -j16

    cp "$SHELL_FOLDER/u-boot-2021.07/u-boot" \
        "$SHELL_FOLDER/output/uboot/u-boot.elf"
    cp "$SHELL_FOLDER/u-boot-2021.07/u-boot.map" \
        "$SHELL_FOLDER/output/uboot/u-boot.map"
    cp "$SHELL_FOLDER/u-boot-2021.07/u-boot.bin" \
        "$SHELL_FOLDER/output/uboot/u-boot.bin"

    "$CROSS_PREFIX-objdump" --source --demangle --disassemble --reloc --wide \
        "$SHELL_FOLDER/output/uboot/u-boot.elf" \
        > "$SHELL_FOLDER/output/uboot/u-boot.lst"

    # 生成uboot.dtb
    dtc -I dts -O dtb \
        -o "$SHELL_FOLDER/output/uboot/quard_star_uboot.dtb" \
        "$SHELL_FOLDER/dts/quard_star_uboot.dts"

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

    # 合成文件系统映像
    mkdir -p "$SHELL_FOLDER/output/rootfs"

    if [ ! -f "$SHELL_FOLDER/output/rootfs/rootfs.img" ]; then
        dd if=/dev/zero \
            of="$SHELL_FOLDER/output/rootfs/rootfs.img" \
            bs=1M count=32
    fi

)