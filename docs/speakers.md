# 恢复内置扬声器

本页记录 6.14 的固件和声卡配置。7.0.0-44 还需要在启动镜像中选择 Intel AVS，见 [7.0 音频与启动验证](kernel-7.0.0-44.md#内置扬声器)。

首代 ThinkPad X1 Fold（20RK）在 Linux Mint 22.3 Xfce、`6.14.0-37-generic` 下已从内置扬声器正常播放声音。实测机的音频控制器为 Intel Lakefield `8086:98c8`，Lenovo 子系统为 `17aa:22c6`。驱动 `snd_soc_avs` 载入联想固件后，还需要在桌面启用 Realtek ALC287 的模拟输出。**如果 `aplay -l` 已列出 `HDAudio Analog`，可以直接做第 3 步。**

## 1. 找到声音停在哪一层

在已安装的 Mint 中检查内核、声卡和桌面输出。

```sh
uname -r
cat /sys/class/dmi/id/product_family
lspci -nnk -s 00:1f.3
aplay -l
pactl list short sinks
journalctl -k -b | grep -Ei 'snd_soc_avs|avs_hdaudio|dsp_basefw'
```

| 现象 | 在实测机上的含义 |
| --- | --- |
| `aplay -l` 找不到声卡，桌面只显示“虚拟输出” (`auto_null`)，日志中 `intel/avs/lkf/dsp_basefw.bin` 返回 `-2` | `snd_soc_avs` 找不到 Lakefield 基础固件。做第 2 步。 |
| 日志出现 `transfer fw failed: -110`，仍然没有声卡 | 上游基础固件 `10.28.0.12823` 在这台机器上加载超时。联想为本机提供的 `10.28.0.5995` 已实测成功。 |
| `aplay -l` 列出 `HDAudio Analog`，桌面仍只有“虚拟输出” | 检查 PipeWire 声卡配置。实测机的配置是 `off`，做第 3 步即可。 |

## 2. 从官方文件制作并安装固件包

联想的 `n2pa115w.exe` 是首代 X1 Fold 的 Realtek 音频驱动包，内含 Intel DSP 固件。构建脚本用 `innoextract` 读取其中的 `IntelHDASST/Fw/dsp_fw_release.bin`，再从固定的 `linux-firmware` 提交获取 AVS 拓扑文件。脚本会校验安装器、提取的固件和下载文件的 SHA-256。[联想驱动和校验值](https://support.lenovo.com/eg/en/downloads/ds546889-realtek-audio-driver-for-windows-10-version-2004-or-later-thinkpad-x1-fold-gen-1-types-20rk-20lk) · [上游拓扑文件](https://gitlab.com/kernel-firmware/linux-firmware/-/tree/3c50ac89a72faf9112d57c46aeb3131ec4482dec/intel/avs)

在 Debian/Ubuntu 系的 Linux 上安装工具后，从仓库根目录以普通用户身份构建。[本地打包脚本](../scripts/build-speaker-firmware.sh)

```sh
sudo apt install curl innoextract
mkdir -p downloads
curl -fL --retry 2 -o downloads/n2pa115w.exe https://download.lenovo.com/pccbbs/mobiles/n2pa115w.exe
bash scripts/build-speaker-firmware.sh downloads/n2pa115w.exe build
```

下面的命令在**目标 X1 Fold** 上运行。从另一台电脑构建时，把生成的 `.deb` 复制到目标机当前目录的 `build/` 下。先停止正在播放或录制声音的应用。这段命令核对机型、内核和 PCI 子系统后安装固件，并只重新绑定内置声卡。它对应本次实际成功的热重载步骤。

```bash
sudo bash -eu <<'SH'
bdf=0000:00:1f.3
dev=/sys/bus/pci/devices/$bdf
driver=/sys/bus/pci/drivers/snd_soc_avs
[[ $(uname -r) == 6.14.0-37-generic ]]
[[ $(cat /sys/class/dmi/id/product_family) == 'ThinkPad X1 Fold Gen 1' ]]
[[ $(cat "$dev"/{vendor,device,subsystem_vendor,subsystem_device} | paste -sd, -) == 0x8086,0x98c8,0x17aa,0x22c6 ]]
[[ $(readlink -f "$dev/driver") == "$driver" ]]
dpkg -i ./build/x1-fold-avs-firmware_10.28.0.5995+lenovo1_all.deb
rebind() {
    if [[ ! -L "$dev/driver" ]]; then printf '%s\n' "$bdf" > "$driver/bind"; fi
}
trap rebind EXIT
printf '%s\n' "$bdf" > "$driver/unbind"
sleep 1
rebind
trap - EXIT
SH
```

等几秒再运行 `aplay -l`。实测出现了 `hdaudioB0D0` 的 `HDAudio Analog` 播放设备。内核会先尝试 `hda-10ec0287-tplg.bin`，然后回退到安装包提供的 `hda-generic-tplg.bin`。此时以模拟播放设备是否出现来判断结果。

## 3. 启用桌面输出并试听

在**已登录的 Xfce 桌面**用普通用户打开终端，启用内置 HDA 声卡的 `pro-audio` 配置，再列出可选的输出。

```sh
pactl list short cards
pactl set-card-profile alsa_card.platform-avs_hdaudio.0 pro-audio
pactl list short sinks
```

看到下面的输出名后，将它设为默认输出，从较低音量开始试听。如果本机名称末尾的编号不同，以 `pactl list short sinks` 中 `alsa_output.platform-avs_hdaudio` 对应的名称为准。

```sh
sink=alsa_output.platform-avs_hdaudio.0.pro-output-1
pactl set-sink-volume "$sink" 45%
pactl set-sink-mute "$sink" 0
pactl set-default-sink "$sink"
pactl get-default-sink
paplay --device="$sink" /usr/share/sounds/alsa/Front_Center.wav
```

`pactl` 和 `paplay` 由 `pulseaudio-utils` 提供，示例音频和 `aplay` 由 `alsa-utils` 提供。本次实测播放了两组由低到高的短音，现场确认两组都能正常听到。WirePlumber 已保存声卡配置和默认输出。内置麦克风已枚举，录音、冷启动和休眠后的扬声器播放仍待复测。

## 回退

若要恢复到修复前的 `off` 配置，在桌面运行 `pactl set-card-profile alsa_card.platform-avs_hdaudio.0 off`。若此前使用其他默认输出，可用 `pactl set-default-sink` 选回它。用 `sudo apt remove x1-fold-avs-firmware` 移除本地固件包，下一次启动时内核会重新探测声卡。包内固件位于 `/usr/lib/firmware/updates/6.14.0-37-generic/intel/avs/`，只供这个内核版本加载。
