# 构建与安装

本页构建和安装 6.14 基础环境。已有这套适配时，可按 [7.0.0-44 升级指南](kernel-7.0.0-44.md) 安装对应内核模块和音频修复。

## 先确认适用范围

在目标机终端运行以下命令。项目针对首代 X1 Fold 的 `8086:9840` 显卡和 `17aa:22c6` 子系统，目标 Mint 需要已经安装 `6.14.0-37-generic` 内核。Secure Boot 可以保持开启。

```sh
cat /sys/class/dmi/id/product_family
lspci -nnk -s 00:02.0
cat /sys/bus/pci/devices/0000:00:02.0/{device,subsystem_vendor,subsystem_device}
uname -r
mokutil --sb-state
```

Live 桌面顶部闪烁时，可先在终端运行下面的临时修复。它检查显卡尚未被驱动绑定，并核对该 IOMMU 组只有显卡一个设备。重启会恢复固件及内核的默认设置。

```bash
sudo bash -eu <<'SH'
d=/sys/bus/pci/devices/0000:00:02.0
[[ $(cat /sys/class/dmi/id/product_family) == 'ThinkPad X1 Fold Gen 1' ]]
[[ $(cat "$d"/{vendor,device,subsystem_vendor,subsystem_device} | paste -sd, -) == 0x8086,0x9840,0x17aa,0x22c6 ]]
[[ ! -L "$d/driver" ]]
g=$(readlink -e "$d/iommu_group")
members=("$g"/devices/*)
[[ ${#members[@]} == 1 && ${members[0]##*/} == 0000:00:02.0 ]]
printf 'identity\n' > "$g/type"
SH
```

## 构建环境

在 Debian 系的 **amd64 Linux** 用户空间构建，优先使用 Ubuntu 24.04 / Mint 22 的库版本。两路并行适合本机的 8 GB 内存。编译需要额外磁盘空间，适合在 SSD 或另一台 amd64 电脑上进行。

安装匹配的 Ubuntu 头文件和工具。已启用对应的 `deb-src` 源时，`apt build-dep mesa` 可以安装发行版所用的 Mesa 构建依赖。下面额外指定本次使用的 GCC 13、LLVM/Clang 18 和 XFixes。若软件源已经移除旧内核头文件，需要先从 Ubuntu 对应版本的内核包取得头文件。

```sh
sudo apt update
sudo apt build-dep mesa
sudo apt install build-essential gcc-13 linux-headers-6.14.0-37-generic \
  git curl patch xz-utils binutils kmod openssl mokutil pkg-config \
  meson ninja-build llvm-18-dev libllvm18 libclang-18-dev libclang-cpp18-dev \
  libllvmspirvlib-18-dev libx11-dev libxfixes-dev
```

从仓库根目录开始。下面使用清华 Ubuntu 镜像下载 Ubuntu 原始源码，使用 Mesa 官方归档下载 Mesa。补丁准备脚本对两个归档校验固定的 SHA-256。

```sh
mkdir -p downloads build
curl -fL --retry 2 -o downloads/linux.orig.tar.gz \
  https://mirrors.tuna.tsinghua.edu.cn/ubuntu/pool/main/l/linux-hwe-6.14/linux-hwe-6.14_6.14.0.orig.tar.gz
curl -fL --retry 2 -o downloads/mesa.tar.xz https://archive.mesa3d.org/mesa-25.0.7.tar.xz
git clone https://github.com/quo/ithc-linux.git downloads/ithc
bash scripts/prepare-sources.sh downloads/linux.orig.tar.gz downloads/mesa.tar.xz downloads/ithc build/src
```

## 签名和构建

在自己的机器上创建模块签名密钥。目录放在仓库外，已创建过的密钥可直接复用。导入的是公钥证书，导入密码用于下次开机的蓝色 MOK 界面。有线 USB 键盘有助于在固件阶段完成操作。

```sh
signing="$HOME/.local/share/x1-fold-signing"
install -dm700 "$signing"
# 仅首次生成。保护已有密钥，避免替换。
(umask 077
 test ! -e "$signing/MOK.priv" && test ! -e "$signing/MOK.der" &&
 openssl req -new -x509 -newkey rsa:3072 -nodes -sha256 -days 3650 \
   -subj '/CN=X1 Fold local modules/' -addext 'extendedKeyUsage=codeSigning' \
   -keyout "$signing/MOK.priv" -outform DER -out "$signing/MOK.der")
bash scripts/build.sh build/src build/payload "$signing/MOK.priv" "$signing/MOK.der"
```

在目标 X1 Fold 上运行 `sudo mokutil --import /path/to/MOK.der`，重启后按固件提示选择 **Enroll MOK**，核对证书并在本机输入刚设置的密码。进入系统后用 `mokutil --test-key /path/to/MOK.der` 核对登记结果。分开使用构建机和目标机时，把生成的 `build/payload`、仓库和 **DER 公钥证书**带到目标机。

## 安装到 Mint

在硬盘上的 Mint 桌面打开终端，从本仓库根目录运行下面的命令。脚本安装五个设备模块，将显卡模块单独存放，在 LightDM 启动前按条件加载。Mesa 安装在独立的 `/opt/x1-fold-gen1/mesa-25.0.7-local` 中。原启动镜像备份在 `/var/backups/x1-fold/`。

```sh
sudo bash scripts/install.sh build/payload
```

也可以在安装完成后选择「继续试用」，从 Live 环境进入新系统安装。用 `lsblk -f` 确认新建的 Mint ext4 分区，核对它的 UUID 与目标 `/etc/fstab` 中的根分区一致。挂载目标根分区，将仓库及 payload 放在其中。在独立挂载命名空间向目标提供 `/proc`、`/sys` 和 `/dev`，然后 chroot 到目标，从那里运行同一条命令。此操作只需 Linux 根分区。GRUB 和 EFI 引导由 Mint 安装器完成。

第一次进入 Xfce 后，打开终端运行 `x1-fold-status`。原配键盘新配对时长按带蓝牙标志的 F11，出现 PIN 后在这把键盘上输入数字并按 Enter。BlueZ 的开机设置、键盘信任和可选的挂起回连服务见[蓝牙键盘指南](bluetooth-keyboard.md)。

如果声音面板只显示“虚拟输出”，先运行 `aplay -l`。已有 `HDAudio Analog` 的机器可以直接启用桌面输出。找不到声卡时，需要另行安装联想的 Lakefield 音频固件。[内置扬声器指南](speakers.md)
