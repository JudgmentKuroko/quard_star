# 项目约定

## 日志与检查记录

- 学习过程中保存的构建日志、运行日志、环境检查记录和调试内存导出统一放在 `output/log/`，按章节和用途命名，例如 `ch6-build.log`、`ch6-dtb-ram.bin`。
- 提供日志重定向、`tee` 或内存导出命令前，先确保目录存在：`mkdir -p output/log`；读取历史记录时也使用该目录。
- 固件、镜像、设备树和编译产物继续使用原有的 `output/lowlevelboot/`、`output/opensbi/`、`output/fw/` 等目录。
