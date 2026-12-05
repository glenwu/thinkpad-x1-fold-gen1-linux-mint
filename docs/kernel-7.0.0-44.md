# ThinkPad X1 Fold Gen 1 的 7.0.0-44 适配

实测环境为 Lenovo 20RK、Linux Mint 22.3 Xfce/X11、Ubuntu HWE `7.0.0-44-generic`。这台机器已在 Secure Boot 开启时默认进入 7.0，GRUB 高级选项中仍保留可用的 `6.14.0-37-generic`。以下步骤用于从已完成 [6.14 基础安装](install.md) 的系统升级。

| 项目 | 7.0.0-44 实机结果 |
| --- | --- |
| 内屏与显卡 | DSI-1 原生 1536×2048，60.02 Hz。定制 i915 配合原工程的 Mesa 25.0.7，X11 EGL 三角形绘图和像素读回通过。 |
| 蓝牙 | Intel 串口控制器正常注册，Logitech M650 L 鼠标已连接。本机 BlueZ 启用开机上电，`/etc/bluetooth/main.conf` 中 `[Policy]` 的 `AutoEnable=true`。 |
| 触控与板载设备 | 系统枚举了 Wacom 触屏和笔、ISH 姿态传感器、磁吸键盘开关及 BAT1。触控落点、实际转屏、吸合半屏和挂起唤醒仍需在 7.0 上逐项实测。 |
| 内置扬声器 | 普通重启后 AVS 模拟输出成为默认设备，实测播放时 PCM 进入 RUNNING，用户确认 YouTube 有声。重播的测试短音未听到，内置麦克风录音待测。 |

## 构建六个模块

准备与目标 ABI 对应的内核映像、内核模块、头文件、GCC 13、make、patch、Git、binutils 和 kmod。在启用 Ubuntu Noble 对应 deb-src 的目录中下载发行版源包，并准备固定提交的触摸驱动。

```sh
apt source linux-hwe-7.0=7.0.0-44.44~24.04.1
git clone https://github.com/quo/ithc-linux.git ithc-linux
```

从本仓库根目录执行下列命令，替换为实际的绝对路径。最后一个参数是尚未创建的构建目录，父目录需要存在。

```sh
scripts/build-7.0.0-44.sh /path/to/unpacked-ubuntu-source /path/to/ithc-linux /path/to/new-build
scripts/check-7.0.0-44.py /path/to/new-build/modules
```

[构建脚本](../scripts/build-7.0.0-44.sh) 以发行版源包的完整版本为基线，对以下三处应用补丁，再用目标头文件构建。触摸驱动从提交 `6d53c9c21797df5da975bd27db22bd89ee0cead3` 导出，键盘开关和电池驱动沿用仓库的 `src/dock` 和 `src/eclite`。[模块校验](../scripts/check-7.0.0-44.py) 检查六个模块的名称、vermagic、设备别名及符号版本。

- [i915 内屏补丁](../patches/7.0.0-44/i915.patch) 为 Lakefield 加入受机型限制的显示接管。在切换前检查固件留下的 DSI/D-PHY 状态，用设备资源保存机型状态，保持与发行版内核的符号版本兼容。
- [ISH 补丁](../patches/7.0.0-44/ish.patch) 匹配 Intel 98fc 和 Lenovo 17aa:22c6。7.0 的 ISH 已有主机复位握手，此版本沿用该流程。
- [蓝牙补丁](../patches/7.0.0-44/bluetooth.patch) 处理本机的 INT33E4 串口、复位和固件下载波特率。桌面的配对和睡眠回连设置见 [蓝牙指南](bluetooth-keyboard.md)。

## 签名、安装和首次启动

1. 保留能从 GRUB 启动的 6.14 内核和模块。确认原工程的 Mesa 和桌面组件已安装。音频需要原工程的四个已校验固件文件和两个拓扑符号链接。缺少时先按[固件打包步骤](speakers.md#2-从官方文件制作并安装固件包)生成并安装本机固件包。
2. 使用目标机自己的 Secure Boot MOK。本脚本读取系统的 `/var/lib/shim-signed/mok/MOK.priv` 和 `MOK.der`。已有该密钥且证书已登记时可直接安装；新机器可用 `sudo update-secureboot-policy --new-key` 生成缺失的密钥，用 `sudo mokutil --import /var/lib/shim-signed/mok/MOK.der` 提交公钥。登记待完成时，在下次启动的 MOK Manager 选择 **Enroll MOK → Continue → Yes** 并输入登记密码，再重启。
3. 从仓库根目录安装。脚本签名六个模块，校验并复制固件，安装 AVS 钩子，更新目标 initramfs，生成独立的 7.0 显卡和板载设备服务。GRUB 默认项由用户选择。[安装脚本](../scripts/stage-7.0.0-44.sh)

   ```sh
   sudo scripts/stage-7.0.0-44.sh /path/to/new-build/modules
   ```

4. 首次测试时，从 GRUB 的 Linux Mint 高级选项手动选择 `7.0.0-44-generic`。若内屏或输入异常，下次启动从同一菜单选择 `6.14.0-37-generic`。测试通过后再把 GRUB 默认项指向本机新内核条目；菜单 ID 包含本机文件系统标识，可在本机 `/boot/grub/grub.cfg` 中核对。

登录图形桌面后运行以下命令。显卡模块单独安装在 `/usr/local/lib/x1-fold/7.0.0-44-generic/i915.ko`，由专用服务加载。其余五个由 depmod 从该内核的 `updates/x1-fold/` 解析。可用 `modinfo -F signer 模块文件路径` 核对签名者，用模块文件的 `srcversion` 与对应的 `/sys/module/模块名/srcversion` 比对实际加载的版本。

```sh
uname -r
scripts/status
journalctl -b -u x1-fold-7-graphics -u x1-fold-7-board
bluetoothctl show
bluetoothctl devices Connected
```

## 内置扬声器

该机音频控制器为 `8086:98c8`，子系统为 `17aa:22c6`。7.0 自动探测时会选择旧 HDA 路径。实测修复复用联想 Lakefield DSP 固件和发行版的 `snd_soc_avs`，并在 initramfs 中以 `dsp_driver=4` 提前加载 `snd_intel_dspcfg`。[启动镜像钩子](../system/x1-fold-7-avs) 同时检查 DMI 机型和目标内核版本。安装后每次为这个 ABI 重建镜像都会执行。

重启后，在桌面用普通账号检查以下输出。

```sh
cat /sys/module/snd_intel_dspcfg/parameters/dsp_driver
LC_ALL=C aplay -l
pactl get-default-sink
pactl list short sinks
```

预期参数是 `4`，ALSA 列出 `AVS HD-Audio` 的 `HDAudio Analog`，桌面输出名含 `avs_hdaudio`。本次实测使用 `stereo-fallback`，声卡编号会随启动变化。若默认指向 HDMI 或其他输出，在桌面声音设置中选择内置模拟扬声器，再播放熟悉的音视频确认实际出声。若参数为 0，先核对钩子可执行、内核版本与 DMI 匹配，再运行 `sudo update-initramfs -u -k 7.0.0-44-generic` 后重启。

## 下次升级内核

1. 保留当前可启动内核、模块和菜单项。取得新 ABI 的完整 Ubuntu 源包、头文件、配置和 `Module.symvers`，核对上游是否已支持这些 PCI、ACPI 及 ISHTP 设备。
2. 按驱动分别核对并移植仍需要的改动。新建对应版本的补丁目录和构建入口，检查补丁上下文、i915 接管条件及 ISH 握手。为新 ABI 重新编译六个模块，按目标头文件验证设备别名、导入和导出的符号版本，再用本机密钥签名。
3. 检查安装路径、systemd 版本条件、显卡启动脚本、固件目录和状态检查的内核分支。先验证新内核能否自动选择 AVS；仍需要强制选择时，增加覆盖新 ABI 的钩子条件，保留旧内核的钩子，再重建新镜像。
4. 从 GRUB 单次选择新内核。核对内屏模式和 EGL 实际绘图、蓝牙鼠标、手指和笔输入、转屏、键盘开合、电量及扬声器。再普通重启一次，验证默认输出和鼠标回连后决定是否更改默认内核。
