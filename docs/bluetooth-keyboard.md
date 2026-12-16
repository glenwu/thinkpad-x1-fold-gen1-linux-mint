# 原配蓝牙键盘的配对与挂起后回连

首代 X1 Fold 的 Lenovo Fold Mini Keyboard（TK008）在 Linux Mint 22.3 Xfce 上通过了配对和打字测试。如果键盘在正常开机时可用，只有电脑睡眠后才掉线，可以直接看[挂起后恢复蓝牙](#挂起后恢复蓝牙)。

## 确认内置蓝牙可用

实测环境使用内核 `6.14.0-37-generic`、BlueZ 5.72 和 Blueman 2.4.4。先在 Mint 上运行以下命令。

```sh
systemctl is-active bluetooth.service
rfkill list bluetooth
bluetoothctl show
modinfo -n hci_uart
journalctl -k -b | grep -Ei 'Bluetooth: hci[0-9]+:.*(firmware|DDC|timeout)'
```

`bluetoothctl show` 应能显示控制器和 `Powered: yes`。若提示 `No default controller available`，先核对[驱动安装步骤](install.md)。本机的 Intel 控制器挂在 ACPI 串口设备 `INT33E4` 上，使用项目提供的 `hci_uart` 和串口驱动 `hci_uart_intel`。正常启动日志会显示载入 `intel/ibt-20-1-3.sfi` 和 `intel/ibt-20-1-3.ddc`。如果能看到控制器但蓝牙已关闭，先用桌面的蓝牙开关打开它。

实测机启用了 `bluetooth.service`，并在 `/etc/bluetooth/main.conf` 的现有 `[Policy]` 段设置了下面这项，让 BlueZ 发现控制器后自动上电。[BlueZ 5.72 配置说明](https://github.com/bluez/bluez/blob/5.72/src/main.conf)

```ini
[Policy]
AutoEnable=true
```

服务尚未启用时可运行 `sudo systemctl enable --now bluetooth.service`。如需调整 `AutoEnable`，用 `sudoedit /etc/bluetooth/main.conf` 修改已有配置。执行 `sudo systemctl restart bluetooth` 使改动生效时，现有蓝牙连接会暂时断开。

## 首次配对

1. 在 Mint 桌面打开「蓝牙管理器」（Blueman），打开键盘电源，把键盘放在电脑旁边。
2. 长按键盘上的 **F11** 约三秒，蓝灯闪烁后松手。在蓝牙管理器中搜索，等到 **Lenovo Fold Mini Keyboard** 出现，选中它并点击「配对」。完整名称有时会比首次广播稍晚出现。[联想原配键盘指南](https://download.lenovo.com/pccbbs/mobiles_pdf/x1_fold_gen1_ug_en.pdf#page=17)
3. 看 X1 Fold 屏幕上给出的六位数字，在**原配蓝牙键盘**上输入这组数字并按 **Enter**。配对完成后，将该键盘设为「信任」，需要时点「连接」。在文本编辑器里打几个字，再移动触控板。

如果蓝灯在闪而图形界面没有显示配对码，可以关闭本次配对对话框，用终端显示数字。在普通用户的终端运行 `bluetoothctl --agent DisplayOnly`，然后在它的交互提示符内逐行执行下面三条命令。

```text
power on
default-agent
scan on
```

让键盘再次进入蓝灯闪烁状态。看到完整设备名后，使用扫描结果中**这把键盘自己的地址**替换下文的 `<键盘地址>`。首次配对输入 `pair <键盘地址>`，按上述方法在键盘上输入终端显示的六位数字并按 Enter。等到 `Pairing successful` 后再运行下面的命令。[BlueZ 命令说明](https://github.com/bluez/bluez/blob/5.72/client/bluetoothctl.rst)

```text
trust <键盘地址>
info <键盘地址>
```

在实测机上能看到 `Paired: yes`、`Bonded: yes`、`Trusted: yes` 和型号标识 `bluetooth:v17EFp60EDd0001`。键盘唤醒并连上后还会显示 `Connected: yes`。已配对的键盘可用 `devices Paired` 找回地址，轻按 **Shift** 唤醒它。若仍显示 `Connected: no`，输入 `connect <键盘地址>`。完成后输入 `scan off` 和 `quit`。在自己的系统上完成配对后，BlueZ 会在本机保存绑定信息。

## 用触屏重连键盘

键盘完成首次配对后，可以在 Xfce 桌面双击 **连接联想蓝牙键盘**。键盘待机时先轻按一下 **Shift**。快捷方式会在内置 Intel 蓝牙控制器的配对记录中查找 Lenovo Fold Mini Keyboard；若配对过多把同款键盘，会列出地址供选择。已连接时会直接显示通知。

6.14 的基础安装脚本和 7.0.0-44 的安装脚本都会安装应用菜单入口及恢复程序。已有适配的机器可以从仓库根目录单独安装。第一条命令安装系统文件，第二条在已登录的 Xfce 会话中以普通用户身份运行，将图标放入当前用户的桌面。已有同名桌面图标时，第二条会将它更新为仓库版本。

```sh
sudo scripts/install-keyboard-shortcut.sh --system
scripts/install-keyboard-shortcut.sh --desktop
```

在 7.0.0-44 的两次失败启动中，内核记录了 `Failed to send firmware data (-110)`。遇到内置控制器未就绪时，快捷方式会显示 **恢复蓝牙**。点击并通过系统认证后，恢复程序会按机型、ACPI 标识和固件路径找到内置 Intel 蓝牙串口，重新绑定驱动，再尝试连接键盘。使用该控制器的鼠标等设备会短暂断开。如果仅是键盘没有响应，界面会提示唤醒键盘。首次配对仍在蓝牙管理器中完成。

桌面端依赖 Mint 的 Python 3、PyGObject/Gio、BlueZ、Zenity、notify-send 和 rfkill。恢复时使用 pkexec，安装桌面图标时使用 xdg-user-dir 和 gio。[连接程序](../desktop/connect-fold-keyboard) · [恢复程序](../system/recover-bluetooth)

## 触控板轻点

在 `7.0.0-44-generic` 上，X11 把原配键盘的触控板识别为 `Lenovo Fold Mini Keyboard`。此前 Xfce 只为旧名称 `bluez-hog-device` 保存了轻点设置，导致指针能移动，单指轻点却没有左键点击。新版登录脚本为新名称补上缺失的偏好，并保留用户手动设定的值。Xorg 在蓝牙重连时也会为该型号的 libinput 触控板启用轻点。[登录脚本](../desktop/start-session) · [Xorg 输入规则](../system/91-x1-fold-touchpad.conf)

已有安装可以从仓库根目录单独安装输入规则。下次启动 Xorg 后生效，也适用于使用自定义旋转登录脚本的安装。

```sh
sudo install -Dm644 system/91-x1-fold-touchpad.conf /etc/X11/xorg.conf.d/91-x1-fold-touchpad.conf
```

要在当前 Xfce 会话中立即启用轻点，先保存当前用户的偏好，再查看设备列表。

```sh
xfconf-query -c pointers -p /Lenovo_Fold_Mini_Keyboard/Properties/libinput_Tapping_Enabled -n -t int -s 1
xinput list --short
```

同名设备可能有多个。用 `xinput list-props ID` 逐个查看，将下方的 `ID` 替换为带有 `libinput Tapping Enabled` 属性的触控板编号。蓝牙重连后编号可能变化。

```sh
xinput set-prop ID 'libinput Tapping Enabled' 1
xinput list-props ID | grep 'libinput Tapping Enabled ('
```

最后一行应显示 `1`。在桌面上用单指轻点测试左键，用双指同时轻点测试右键。

## 挂起后恢复蓝牙

实测机在一次约五个半小时的 `s2idle` 唤醒后出现 `command 0xfc05 tx timeout`，切换桌面蓝牙开关也没能恢复控制器。下面的可选服务通过 `INT33E4` 和 ACPI 路径 `\_SB_.PCI0.UA01.BTH0` 找到内置蓝牙串口。挂起前它会释放已上电的控制器，唤醒后重新绑定同一串口，等待固件和 BlueZ 就绪。如果挂起前已经手动关闭蓝牙，服务会跳过这次操作。[实测脚本](../system/bluetooth-sleep) · [systemd 服务配置](../system/x1-fold-bluetooth-sleep.service)

**启用后，请用电源键或开盖唤醒电脑。** 挂起期间内置蓝牙已释放，原配键盘无法唤醒主机。要采用这个设置，在首代 X1 Fold 已安装的 Mint 上，从仓库根目录运行以下命令。

```sh
sudo install -Dm755 system/bluetooth-sleep /usr/local/libexec/x1-fold/bluetooth-sleep
sudo install -Dm644 system/x1-fold-bluetooth-sleep.service /etc/systemd/system/x1-fold-bluetooth-sleep.service
sudo systemctl daemon-reload
sudo systemctl enable x1-fold-bluetooth-sleep.service
systemctl is-enabled x1-fold-bluetooth-sleep.service
```

最后一行应返回 `enabled`。服务由下次 `sleep.target` 触发，电脑清醒时显示 `inactive` 是预期状态。手工 `start` 会立即断开内置蓝牙。[systemd 的睡眠服务说明](https://www.freedesktop.org/software/systemd/man/latest/systemd.special.html#sleep.target)

保存工作，从桌面选择「挂起」。唤醒电脑，保持键盘开机，用 `bluetoothctl info <键盘地址>` 查看连接状态，再测试打字和触控板。可用下列命令查看挂起前后的两条服务日志。

```sh
journalctl -b -u x1-fold-bluetooth-sleep.service --no-pager
```

正常记录依次包含 `Detached Intel Bluetooth before sleep.` 和 `Intel Bluetooth ready after wake.`。在这台机器的一次约半分钟 `s2idle` 测试中，键盘自动回连，现场确认打字和触控板都正常。整夜待机及休眠到磁盘仍待验证。

需要撤销时，在电脑清醒后运行 `sudo systemctl disable x1-fold-bluetooth-sleep.service`。这会取消下次挂起时的处理，原有的键盘配对和信任记录可以继续使用。
