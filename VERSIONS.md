# 组件版本与升级节点

版本核对日期：2026-12-09。基线为原仓库默认分支 main 的提交
`0b15f7c432bc5f1bf32618863f0b8d0c913ea0e5`。

| 组件 | 原学习版本 | 当前源码与构建版本 | 官方源码来源 |
| --- | --- | --- | --- |
| QEMU | 6.0.0 | 8.0.0 | https://download.qemu.org/qemu-8.0.0.tar.xz |
| OpenSBI | 0.9 | 1.2 | https://github.com/riscv-software-src/opensbi/releases/tag/v1.2 |
| U-Boot | 2021.07 | 2023.04 | https://github.com/u-boot/u-boot/releases/tag/v2023.04 |
| Linux | 5.10.42（刚配置，尚未启动） | 6.1.11 | https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.1.11.tar.xz |

组件版本与该仓库基线一致；板级功能仅迁移已完成的 ch10 范围，没有导入主分支后续章节的全部实现。
交叉工具链继续使用 `/opt/riscv64--glibc--bleeding-edge-2020.08-1/bin/riscv64-linux-`（GCC 10.2.0），已能编译上述固件及内核。

## 迁移内容

- QEMU：迁移现有 Quard Star 板型及构建入口；用新版 ACLINT API 保持 CLINT 地址布局，补充 PLIC 创建接口新增的 hart 数量参数。
- OpenSBI：保留 quard_star 平台、入口 `0xbff80000`、Domain 和设备树；采用 1.2 的 Kconfig 驱动配置及设备注册接口。
- U-Boot：保留自定义板级配置，使用受保护区域以下的可用 RAM 进行重定位；适配 TEXT_BASE、CFG_*、运行时设备树入口等新版接口。构建通过 EXT_DTB 指定本项目设备树，运行仍接收 OpenSBI 传入的设备树。原低 32 MiB 临时限制改为可访问的 1016 MiB；实测重定位地址为 `0xbf761000`，避免新版 EFI/LMB 将内核加载区域误认为不可用。
- 内核内存适配：U-Boot 的 `ft_board_setup()` 在引导操作系统时将 memory 节点限制为 `[0x80000000, 0xbf800000)`；QEMU 物理 RAM 和 U-Boot 的 DRAM 报告仍为 1 GiB。Linux 6.1.11 在早期页表建立之后才扫描 reserved-memory，若只靠该节点会先分配到受保护区并触发访问异常；本次已据实际日志修正。
- Linux：使用 6.1.11 的 RISC-V defconfig 编译 Image，构建脚本保留已有 .config，不在每次构建时重置学习配置。
- build.sh：默认四路并行，可通过 JOBS 调整；输出路径和现有 32 MiB 空白磁盘保持不变。尚未替学习者完成 ch11 分区、文件系统和 init。

## 构建与备份

在 WSL 项目目录执行 `bash build.sh`，产物继续放在 `output/`。
旧版源码、Linux 5.10.42 的练习配置，以及升级前的 QEMU/固件产物保存在
`output/upgrade-backup/`；旧提交 `2585d7d03` 也是 ch10 的恢复节点。备份不参与新构建。

下载包位于 `output/downloads/`，本次归档 SHA-256 记录在
`output/log/upgrade-source-sha256.txt`。Linux 6.1.11 归档校验值已与 kernel.org 清单核对：
`581b0560077863c5116512c0b5fd93b97814092c80e6ebebabe88101949af7a1`。

## 已验证结果

- 四个组件均编译完成，更新后的完整 build.sh 执行成功。日志：`output/log/upgrade-build.log`，各组件单独的日志也保存在该目录。
- 新版组合进入 U-Boot 2023.04，OpenSBI 输出 v1.2；8 harts、两个 Domain、UART2 trusted-domain 打印保留。
- qfw list 包含 opt/qemu_cmdline，qfw cpus 返回 8，virtio info 显示 65536 × 512 字节磁盘。
- 回归日志：`output/log/upgrade-ch10-uart0.log`、`output/log/upgrade-ch10-uart2.log`。
- Linux 6.1.11 已通过临时加载启动测试，日志显示 Linux 版本、7 个可用 CPU（hart 7 留给 trusted-domain）、串口和 virtio vda 磁盘初始化。因当前尚无根分区和 root= 参数，最终停在预期的 VFS 无法挂载根文件系统；不是完整系统启动，也不是 ch11 完成。日志：`output/log/upgrade-linux-boot-uart0.log`。临时测试使用 QEMU loader 预装内核，没有为学习者创建 ch11 的磁盘分区或启动脚本。

本次未自动提交 Git。版本目录替换会产生大量源码变更，应在升级验证结束后单独保存升级节点。
