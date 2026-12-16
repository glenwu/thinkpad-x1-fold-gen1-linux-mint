#!/bin/bash
# Run from the installed system, or inside a chroot of its Linux root partition.
set -euo pipefail
k=6.14.0-37-generic
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
payload=$(realpath -- "${1:?Usage: sudo bash scripts/install.sh /path/to/prepared-payload}")
mesa=/opt/x1-fold-gen1/mesa-25.0.7-local
share=/usr/local/share/x1-fold
libexec=/usr/local/libexec/x1-fold
kmods=/lib/modules/$k/updates/x1-fold
backup=/var/backups/x1-fold
modules=(ithc intel-ish-ipc x1_fold_dock x1_fold_eclite hci_uart)

[[ $EUID == 0 && -f /boot/vmlinuz-$k ]]
grep -qx 'CODENAME=zena' /etc/linuxmint/info
case "$(findmnt -n -T / -o FSTYPE)" in
    ''|overlay|tmpfs|squashfs) echo 'Choose the installed Linux root filesystem.' >&2; exit 1 ;;
esac
[[ $(cat /sys/class/dmi/id/product_family) == 'ThinkPad X1 Fold Gen 1' ]]
gpu=/sys/bus/pci/devices/0000:00:02.0
[[ $(cat "$gpu"/{vendor,device,subsystem_vendor,subsystem_device} | paste -sd, -) == 0x8086,0x9840,0x17aa,0x22c6 ]]
abi=$(modinfo -k "$k" -F vermagic i915)
for name in i915 "${modules[@]}"; do
    file="$payload/modules/$name.ko"
    [[ $(modinfo -F name "$file") == "${name//-/_}" &&
       $(modinfo -F vermagic "$file") == "$abi" && -n $(modinfo -F signer "$file") ]]
done
[[ -x "$payload/mesa/bin/gl-probe" && -f "$payload/mesa/lib/dri/iris_dri.so" && -x "$payload/lower-cover" ]]
[[ -f /boot/initrd.img-$k ]]
xconf=/etc/X11/xorg.conf.d/90-x1-fold-graphics.conf
if [[ -e "$xconf" || -L "$xconf" ]]; then
    [[ $(readlink "$xconf") == /run/x1-fold-graphics/xorg.conf ]]
fi
install -d -m755 "${mesa%/*}" "$backup"
stage=$(mktemp -d "${mesa%/*}/.stage-XXXXXXXX")
trap 'if [[ -n $stage && -d $stage ]]; then rm -rf -- "$stage"; fi' EXIT
cp -a --no-preserve=ownership "$payload/mesa/." "$stage/"
chmod 755 "$stage"
python3 - "$stage" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])
for f in root.rglob('*'):
    if f.is_symlink() and not f.resolve(strict=True).is_relative_to(root):
        raise SystemExit(f'External Mesa symlink: {f}')
PY
chmod -R go-w "$stage"
ldreport=$(env LD_LIBRARY_PATH="$stage/lib" ldd "$stage/bin/gl-probe" "$stage/lib/dri/iris_dri.so" "$stage/lib/libEGL.so.1" "$stage/lib/libGL.so.1")
if grep -Fq 'not found' <<< "$ldreport"; then printf '%s\n' "$ldreport"; exit 1; fi
if [[ -d "$mesa" ]]; then
    diff -qr --no-dereference "$mesa" "$stage" || { echo "Review the existing $mesa before replacing it." >&2; exit 1; }
else
    mv -T "$stage" "$mesa"
    stage=
fi

if [[ ! -e "$backup/initrd.img-$k" ]]; then cp --reflink=auto -p "/boot/initrd.img-$k" "$backup/"; fi
for name in "${modules[@]}"; do install -Dm644 "$payload/modules/$name.ko" "$kmods/$name.ko"; done
install -Dm644 "$payload/modules/i915.ko" "/usr/local/lib/x1-fold/$k/i915.ko"
printf '%s\n' 'options ithc poll=1' > /etc/modprobe.d/x1-fold-ithc.conf
depmod -a "$k"
for name in "${modules[@]}"; do
    [[ $(realpath "$(modinfo -k "$k" -n "$name")") == "$(realpath "$kmods/$name.ko")" ]]
done
install -dm755 "$share/desktop" "$libexec" /etc/X11/xorg.conf.d /etc/X11/Xsession.d
for file in mesa.env xorg.conf; do install -m644 "$repo/system/$file" "$share/"; done
install -m755 "$repo/system/prepare-graphics" "$libexec/"
install -m644 "$repo"/desktop/{auto-rotate.py,fold_layout.py,rotate-screen.py,orientation} "$share/desktop/"
install -m755 "$repo/desktop/start-session" "$payload/lower-cover" "$share/desktop/"
install -Dm644 "$repo/desktop/x1-fold-session.desktop" /etc/xdg/autostart/x1-fold-session.desktop
install -Dm644 "$repo/desktop/x1-fold-rotate.desktop" /usr/local/share/applications/x1-fold-rotate.desktop
install -Dm644 "$repo/system/91-x1-fold-touchpad.conf" /etc/X11/xorg.conf.d/91-x1-fold-touchpad.conf
"$repo/scripts/install-keyboard-shortcut.sh" --system
install -Dm755 "$repo/scripts/status" /usr/local/bin/x1-fold-status
for unit in x1-fold-{board,graphics,i915-load}.service; do install -Dm644 "$repo/system/$unit" "/etc/systemd/system/$unit"; done
install -Dm644 "$repo/system/lightdm.conf" /etc/systemd/system/lightdm.service.d/70-x1-fold.conf
install -Dm644 "$repo/system/91-x1-fold-battery.rules" /etc/udev/rules.d/91-x1-fold-battery.rules
install -m644 "$repo/system/21x1-fold-mesa" /etc/X11/Xsession.d/21x1-fold-mesa
ln -sfnT /run/x1-fold-graphics/xorg.conf "$xconf"
systemctl --no-reload enable x1-fold-board.service
apt-mark manual "linux-image-$k" "linux-modules-$k"
if dpkg-query -W -f='${db:Status-Abbrev}' "linux-modules-extra-$k" 2>/dev/null | grep -q '^ii'; then
    apt-mark manual "linux-modules-extra-$k"
fi
update-initramfs -u -k "$k"
echo "Installed X1 Fold support for $k. Run x1-fold-status in the desktop after a full boot."
