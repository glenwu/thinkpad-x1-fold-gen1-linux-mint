# Linux Mint on the ThinkPad X1 Fold Gen 1

首代 ThinkPad X1 Fold 的 Linux Mint 适配记录、驱动补丁和安装脚本。实测机型为 **20RK**，配备 **Intel Core i5-L16G7、BIOS 1.36**，系统为 **Linux Mint 22.3 Xfce / X11，Ubuntu 内核 6.14.0-37-generic 和 7.0.0-44-generic**。第二代 X1 Fold 使用不同硬件。

This repository includes the changes used on a first-generation Fold, a source build with local Secure Boot signing, the Xfce rotation and keyboard-dock helpers, and a way to return to the distribution drivers. The GPU patch checks the Lenovo subsystem and the firmware-initialized panel state before taking over the display.

## 7.0.0-44 升级适配

7.0 已在这台 20RK 上作为默认内核启动。内屏达到 1536×2048，X11 硬件绘图通过，蓝牙鼠标已连接，重启后内置扬声器可以播放桌面音频。驱动补丁、本机签名、AVS 启动修复、回退和下次升级的移植步骤见 [7.0.0-44 适配指南](docs/kernel-7.0.0-44.md)。

## 6.14.0-37 实机结果

| 项目 | 验证方法和结果 |
| --- | --- |
| Intel 显卡 | 内屏 DSI-1 原生 1536×2048，横屏 2048×1536，模式频率 60.02 Hz。Xorg 启用 glamor。普通用户的 X11 程序和离屏 EGL 程序都画出了三角形，中心像素为绿色，OpenGL 错误值为零。 |
| 触摸屏 | Wacom 手指在全屏横放时通过中心和四角五点测试，磁吸半屏通过三点测试。笔尖和橡皮已枚举，实际压感待测。 |
| 横竖切换 | 加速度计经过两姿势校准。转动电脑会同时更新屏幕方向和触摸坐标。 |
| 键盘磁吸 | 内置开关 `LEN009E` 能区分键盘吸合和拿开。摄像头在右侧时，吸合后使用上方 1536×1006 区域，任务栏、窗口、鼠标和触摸都在这一区域内。拿开后自动回到全屏。 |
| 蓝牙键盘 | 原配 Fold Mini Keyboard 已验证配对、打字和键盘关开后的自动回连。硬盘系统启用蓝牙睡眠服务后，短时挂起唤醒也能自动回连并使用触控板。单指轻点为左键，双指同时轻点为右键。[蓝牙配对与回连配置](docs/bluetooth-keyboard.md) · [桌面连接键盘与恢复蓝牙](docs/bluetooth-keyboard.md#用触屏重连键盘) |
| 内置扬声器 | 在硬盘安装的 Mint 中，载入联想的 Lakefield DSP 固件并启用 PipeWire 的 `pro-audio` 配置后，Realtek ALC287 通过内置扬声器正常播放了两组测试音。[扬声器修复步骤](docs/speakers.md) |
| 电源 | EC-Lite 驱动接入 `BAT1`，Xfce 可显示内置电池百分比和充放电状态。实测扩展坞能传数据但没有回充时，对调机身上 U 盘和 PD 扩展坞的位置后恢复了充电。 |
| 仍有缺口 | 内置麦克风已枚举，录音待验证。彩色和灰度摄像头已枚举，成像、合盖唤醒、外接显示器和长期稳定性仍待验证。 |

以上触摸落点、键盘手势和姿势变化均在实机 Live 会话中测试。目标 SSD 上的安装及首次开机单独记录在[验证记录](docs/verification.md)。

## 6.14.0-37 基础安装

1. 从 Mint U 盘启动，确认机型和显卡标识。第一代实测板为 Intel `8086:9840`、Lenovo 子系统 `17aa:22c6`。保留这只 U 盘作为恢复介质。
2. 准备保留 Windows 时，先保存 BitLocker 恢复密钥，在 Windows 磁盘管理中压缩 C 盘。安装 Mint 时在预留的空闲空间创建 ext4 根分区，复用原 EFI 系统分区，保留其文件。指南里没有固定的磁盘设备名。各机磁盘枚举可能不同。[Mint 安装指南](https://linuxmint-installation-guide.readthedocs.io/en/latest/install.html)
3. 在 amd64 的 Noble 环境生成补丁源码和驱动，用自己的证书签名。每个使用者自行登记 MOK。构建脚本会校验 Ubuntu 和 Mesa 原始归档的 SHA-256，并从固定 Git 提交导出触摸驱动。[构建和安装](docs/install.md)
4. 登录 Xfce 后运行 `x1-fold-status`。实际转一次屏，点四角，吸合再拿开键盘，确保每种输入都能跟随屏幕。[验证与恢复](docs/verification.md)

## 已知边界

显卡接管依赖固件留下的单链路 DSI-A 状态。服务只把显卡独占的 IOMMU 组切到 identity，这是在这台机器上消除顶部闪烁所需的设置。驱动初始化有时会使加载进程停在 shmem 清理阶段，服务会在 DRM 节点就绪后单独限制该进程的 CPU，并用着色器和像素读回验证实际绘图。显示供电和未使用端口仍可能留下内核警告。

内核模块有严格的 ABI 依赖。这个版本保留已验证的内核包，可以在 GRUB 的高级选项中选回该内核。安装新的安全更新后，先核对芯片支持和模块签名，再验证显示、输入和电池。

## 来源和许可

本项目的新增安装脚本和文档采用 GPL-2.0-only。带有 SPDX 声明的文件沿用各自许可。内核、Mesa 和触摸驱动的上游出处、贡献者和版本见[来源说明](docs/sources.md)。
