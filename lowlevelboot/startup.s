       /* 按 4 字节复制，目标范围为 [起点, 结束地址) */
.macro load_data, _src_start, _dst_start, _dst_end
 bgeu \_dst_start, \_dst_end, 2f
1:
    lw   t0, 0(\_src_start)
    sw   t0, 0(\_dst_start)

    /* 源地址和目标地址同步前进 */
    addi \_src_start, \_src_start, 4
    addi \_dst_start, \_dst_start, 4
    bltu \_dst_start, \_dst_end, 1b
2:
    .endm

    .section .text
    .globl _start
    .type _start,@function

_start:
    csrr a0, mhartid
    li t0, 0x0
    beq a0, t0, _core0

_loop:
    /* SRAM 起点保存就绪标志；新启动的 QEMU 中该内存初值为 0 */
    li   t0, 0x8000
    lw   t1, 0(t0)
    beqz t1, _loop

    /* 看到通知后，再读取 hart 0 已准备好的内存 */
    fence r, rw
    j    _enter_opensbi

_core0:

    /* 源地址：Flash 基址 + 2 MiB，即 OpenSBI 的存放位置 */
    li   a0, 0x202
    slli a0, a0, 20              /* a0 = 0x20200000 */

    /* 目标地址：OpenSBI 链接时指定的 DRAM 地址 */
    li   a1, 0x800
    slli a1, a1, 20              /* a1 = 0x80000000 */

    /* 结束地址不包含在复制范围内，本次复制 2 MiB */
    li   a2, 0x802
    slli a2, a2, 20              /* a2 = 0x80200000 */

    load_data a0, a1, a2


    /* 源地址：Flash 基址 + 512 KiB，即 DTB 的存放位置 */
    li   a0, 0x2008
    slli a0, a0, 16              /* a0 = 0x20080000 */

    /* 目标地址：后续通过 a1 告诉 OpenSBI 去哪里读取设备树 */
    li   a1, 0x822
    slli a1, a1, 20              /* a1 = 0x82200000 */

    /* 复制整个 512 KiB 预留区域，结束地址不包含在内 */
    li   a2, 0x8228
    slli a2, a2, 16              /* a2 = 0x82280000 */

    load_data a0, a1, a2

    //load trusted_fw.bin
    //[0x20400000:0x20800000] --> [0xb0000000:0xb0400000]
    li      a0, 0x204
    slli    a0, a0, 20      //a0 = 0x20400000
    li      a1, 0xb00
    slli    a1, a1, 20      //a1 = 0xb0000000
    li      a2, 0xb04
    slli    a2, a2, 20      //a2 = 0xb0400000
    load_data a0,a1,a2

    //load qemu_uboot.dtb
    //[0x20100000:0x20180000] --> [0x82000000:0x82080000]
    li      a0, 0x201
    slli    a0, a0, 20       //a0 = 0x20100000
    li      a1, 0x820
    slli    a1, a1, 20       //a1 = 0x82000000
    li      a2, 0x8208
    slli    a2, a2, 16       //a2 = 0x82080000
    load_data a0,a1,a2

    //load u-boot.bin
    //[0x20800000:0x20C00000] --> [0x80200000:0x80600000]
    li      a0, 0x208
    slli    a0, a0, 20      //a0 = 0x20800000
    li      a1, 0x802
    slli    a1, a1, 20      //a1 = 0x80200000
    li      a2, 0x806
    slli    a2, a2, 20      //a2 = 0x80600000
    load_data a0,a1,a2

    /* 先完成五段内容写入，再发布就绪通知 */
    fence rw, w
    li   t0, 0x8000
    li   t1, 1
    sw   t1, 0(t0)

_enter_opensbi:
    /* 各 hart 分别准备自己的编号和共同的设备树地址 */
    csrr a0, mhartid

    li   a1, 0x822
    slli a1, a1, 20              /* a1：DTB 起始地址 0x82200000 */

    /* 确保本 hart 后续取指能看到刚写入内存的程序 */
    fence.i

    li   t0, 0x800
    slli t0, t0, 20              /* OpenSBI 入口 0x80000000 */
    jr   t0