# 源码、贡献者和版本

| 部分 | 本项目所用版本和改动 |
| --- | --- |
| Linux 内核 | Ubuntu `linux-hwe-6.14`，源包版本 `6.14.0-37.37~24.04.1`。从 Ubuntu orig 归档提取 i915、ISH、蓝牙和 i915 引用的 intel_ips.h，再应用与该 ABI 对应的 Ubuntu 改动。内核源码保留各文件的 SPDX 声明。[Ubuntu 源码包](https://launchpad.net/ubuntu/+source/linux-hwe-6.14/6.14.0-37.37~24.04.1) |
| Lakefield 图形 | Independent-Scientist 在 Galaxy Book S 上的工作提供了 Lakefield 显卡与面板 PHY 的技术依据。本项目使用 X1 Fold 自身的屏参和固件状态，限定 `17aa:22c6`，在接管前验证 D-PHY 状态。未识别的状态会退出。着色器验证程序也由该项目的 gl-probe 改编。[上游参考提交](https://github.com/Independent-Scientist/lakefield-kernel-fixes/tree/1961500a59068d013a34e153a9dbd527bd33631f) |
| Mesa | Mesa 25.0.7 的 Iris PCI 设备表加上 Lakefield GT2，并按 ICL GT2 拓扑运行。公开构建从开始就使用固定的 `/opt` 前缀。GLX、EGL 和 LLVM 18 随该套 Mesa 单独加载。[Mesa 发布说明](https://docs.mesa3d.org/relnotes/25.0.7.html) |
| 触摸 | quo/ithc-linux，固定提交 `6d53c9c21797df5da975bd27db22bd89ee0cead3`。X1 Fold 使用 Wacom 标准 HID，实测采用模块参数 `poll=1`。上游说明列有源文件许可。[ithc 源码](https://github.com/quo/ithc-linux/tree/6d53c9c21797df5da975bd27db22bd89ee0cead3) |
| 蓝牙 | Cai Yu 的四项 Intel CcP RFC 补丁。由本项目适配 Ubuntu 6.14 的串口回调，并限定测试板型。Intel 蓝牙固件由发行版的 `linux-firmware` 包提供。[原始补丁系列](https://lore.kernel.org/linux-bluetooth/20260925234043.707679-1-caiyu7372@gmail.com/) |
| 扬声器 | 联想音频包 `n2pa115w.exe` 提供 Intel Lakefield DSP 固件 `10.28.0.5995`，适用原厂条款。AVS 拓扑来自 `linux-firmware` 提交 `3c50ac89a72faf9112d57c46aeb3131ec4482dec`，采用 Apache-2.0。构建脚本按 SHA-256 核对原文件，在本机生成安装包。[联想原厂包](https://download.lenovo.com/pccbbs/mobiles/n2pa115w.exe) · [上游文件与许可记录](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/3c50ac89a72faf9112d57c46aeb3131ec4482dec/WHENCE) |
| 传感器和电量 | ISH PCI 控制器加入本板的设备匹配及固件握手。EC-Lite 基于 Intel 的 ISHTP 驱动，适配 `INT3538`、ACPI 操作区及电池数据块。电池由内核的 power_supply 接口导出。[Linux power_supply 文档](https://docs.kernel.org/power/power_supply_class.html) |
| 磁吸半屏 | `x1_fold_dock` 读取联想 `LEN009E` 固件状态。X11 程序在键盘吸合时限制可用区域并遮盖下半屏，拿开时移除限制。联想记录了该机型磁吸键盘时的半屏行为。[联想说明](https://support.lenovo.com/rs/en/solutions/ht511262-resolution-changes-and-only-half-of-the-screen-is-available-when-the-mini-keyboard-is-docked-thinkpad-x1-fold-gen-1) |

Ubuntu orig 归档的 SHA-256 为 `a6dd4538509560777f0f144822d490ed1c3736b915010b4de566ab2d2a7d911e`，Mesa 归档的 SHA-256 为 `592272df3cf01e85e7db300c449df5061092574d099da275d19e97ef0510f8a6`。源码准备脚本应用补丁后，i915、ISH、蓝牙和 ithc 分别有 850、22、19、21 个源码树文件与实机构建使用的文件逐字节相同。另两个模块的源文件直接来自同一次构建。

新增脚本和文档按仓库根目录的[GPL 第 2 版](../LICENSE)发布。`src/lower-cover.c` 使用 [MIT 许可](../LICENSES/MIT.txt)。Linux、Mesa、LLVM 与各上游项目的代码沿用原许可及版权声明。发布的是源码、补丁和复现步骤。模块签名和蓝牙配对在各自机器上进行。
