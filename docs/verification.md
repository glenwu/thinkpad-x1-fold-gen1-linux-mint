# 验证与恢复

## 已做过的验证

在首代 X1 Fold 的 Mint 22.3 Xfce Live 桌面，先独立验证 GPU 能执行着色器，再验证 Xorg 和普通桌面账号能使用同一个 GPU。随后用手指点五个目标，对齐 Wacom 矩阵，再转动整台电脑、吸合并取下原配键盘。通过直接操作能发现只看驱动日志无法发现的方向和触摸偏差。

目标 SSD 已验证的安装状态包括 Mint 的 ext4 根分区、与模块匹配的内核及 initramfs、Secure Boot 的本机签名登记、桌面库依赖和 systemd 单元。安装器生成的 GRUB 配置包含 Mint 和 Windows Boot Manager，EFI 分区中的两个加载器都存在。中文环境、桌面语言包以及 LibreOffice、Firefox 和 Thunderbird 中文资源可从国内镜像补装。

正式系统已从内置 NVMe 启动并登录 Xfce。Secure Boot 处于启用状态，两个 X1 Fold 服务成功完成。开机的离屏 EGL 探针和登录后的 X11 探针都读回绿色像素，GLX 在普通用户的桌面环境中报告 `Accelerated: yes`，Xorg 记录了 Intel LKF GT2 glamor 加速。本次 SSD 启动时 i915 加载进程正常退出。

正式系统同时识别了 Wacom 手指、笔、橡皮、加速度计、键盘磁吸开关和内置蓝牙。电源接入时能从 `BAT1` 读到满电状态。取下键盘时磁吸开关为 0，桌面使用整个内屏。Wi-Fi 和简体中文会话也随首次开机生效。

原配 Lenovo Fold Mini Keyboard 在正式系统重新配对成功。BlueZ 报告已配对、已绑定、已信任、已连接，且已完成服务解析。设备标识为 `bluetooth:v17EFp60EDd0001`，X11 已枚举键盘和指针输入设备。首次广播可能先在厂商数据中给出型号，完整设备名会稍后出现。实物打字和关机再开后的回连数据来自此前的 Live 测试。

硬盘系统随后通过了一次约 29 秒的 `s2idle` 测试。挂起前释放内置蓝牙串口，唤醒时驱动重新载入 Intel 固件，键盘自动连回。现场使用原配键盘确认打字和触控板都正常。验证后保留了这套服务，整夜待机仍待复测。[配置、验证与停用方法](bluetooth-keyboard.md)

内置扬声器在硬盘系统热重载 `snd_soc_avs` 后通过试听。联想固件 `10.28.0.5995` 配合通用 HDA 拓扑让 `aplay -l` 列出 `HDAudio Analog`。桌面启用 `pro-audio` 并选中模拟输出后，现场听到了两组完整的测试音。内置麦克风已枚举，录音以及重启、休眠后的播放仍待验证。[固件、桌面输出和试听步骤](speakers.md)

在同一台 Mint 上用公开的打包脚本从联想原包重新构建后，逐项对比了生成包与实机固件目录。DSP 固件、三个拓扑文件的 SHA-256 以及两个符号链接的目标均一致。

## 首次登录

```sh
x1-fold-status
systemctl status x1-fold-graphics.service x1-fold-board.service --no-pager
journalctl -b -u x1-fold-graphics.service --no-pager
```

- 图形测试应输出 `LKF GT2`、绿色中心像素 `rgba(0,255,0,255)` 和 `glerr=0x0`。拖动窗口检查流畅度，同时观察屏幕顶部是否还有闪烁。
- 在摄像头朝上的横屏状态点中心和四角，再把摄像头转到右侧。屏幕应跟随旋转，手指仍能点中目标。需要重新记录机身方向时，使用菜单「X1 Fold 横竖屏切换」的校准操作，或运行 `python3 /usr/local/share/x1-fold/desktop/auto-rotate.py --calibrate`。
- 摄像头在右侧时吸上键盘，检查任务栏、最大化窗口和鼠标下边界。用手指点击上半屏左、中、右，再拿开键盘，桌面应铺满内屏。外接显示器需要单独测试。
- 在普通文本编辑器里用原配键盘打字，把键盘关掉再打开，等它重连后再打一次。实际按左下角和右下角分别产生左键、右键。单指轻点和双指同时轻点也分别产生左、右键。
- 用 `cat /sys/class/power_supply/BAT1/{capacity,status}` 查看内置电池。接上和拔下电源时检查状态变化。鼠标等蓝牙外设也可能上报电量。

## 恢复显示或发行版驱动

1. 如果桌面黑屏，在 GRUB 选中 Mint 后按 **e**，在以 `linux` 开头的行尾添加 `x1fold.graphics=off`，按 **Ctrl+X** 启动。这次启动会使用发行版的显示路径。也可以从原 Mint U 盘进入 Live 桌面。磁盘上的适配文件可以在 Live 环境中检查。
2. 内核升级后出现异常时，在 GRUB「Advanced options」里选回 `6.14.0-37-generic`。该 ABI 的模块已经签名，换用别的 ABI 需要重新适配、构建、签名和测试。若此前另行启用了蓝牙睡眠服务，在回退蓝牙驱动前先执行 `sudo systemctl disable x1-fold-bluetooth-sleep.service`。
3. 要恢复发行版的设备驱动，可以从可用的系统备份并移走这套配置，再重建该版本的启动镜像。以下命令在**已安装的 Mint** 运行，只处理本项目的文件。对一台机器只执行一次，读取输出里的备份目录可找到移走的内容。

```bash
sudo bash -eu <<'SH'
k=6.14.0-37-generic
backup=$(mktemp -d /var/backups/x1-fold/disable-XXXXXXXX)
systemctl disable x1-fold-board.service
mv /etc/systemd/system/lightdm.service.d/70-x1-fold.conf "$backup/"
mv /etc/xdg/autostart/x1-fold-session.desktop "$backup/"
mv /etc/X11/Xsession.d/21x1-fold-mesa "$backup/"
mv /etc/X11/xorg.conf.d/90-x1-fold-graphics.conf "$backup/"
mv /etc/modprobe.d/x1-fold-ithc.conf "$backup/"
mv /etc/udev/rules.d/91-x1-fold-battery.rules "$backup/"
mv "/lib/modules/$k/updates/x1-fold" "$backup/modules"
depmod -a "$k"
update-initramfs -u -k "$k"
systemctl daemon-reload
printf 'Backup directory %s\n' "$backup"
SH
```

重启后再核对设备实际绑定的模块。原始 initramfs 另存于 `/var/backups/x1-fold/`。
