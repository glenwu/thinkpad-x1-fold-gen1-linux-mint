#!/bin/bash
# Stage only the target ABI. The normal GRUB default and the running drivers are untouched.
set -euo pipefail
[[ $# == 1 && $EUID == 0 ]] || { echo "Usage: sudo $0 directory-of-unsigned-modules" >&2; exit 2; }
modules=$(realpath "$1")
repo=$(cd "$(dirname "$0")/.." && pwd)
k=7.0.0-44-generic
old=6.14.0-37-generic
[[ $(cat /sys/class/dmi/id/product_family) == 'ThinkPad X1 Fold Gen 1' ]]
[[ -x /opt/x1-fold-gen1/mesa-25.0.7-local/bin/gl-probe && -r /usr/local/share/x1-fold/mesa.env ]] || {
    echo "Install the base X1 Fold graphics configuration first (docs/install.md)." >&2
    exit 1
}
"$repo/scripts/check-7.0.0-44.py" "$modules"
cert=/var/lib/shim-signed/mok/MOK.der
key=/var/lib/shim-signed/mok/MOK.priv
[[ -r $cert && -r $key && -x /lib/modules/$k/build/scripts/sign-file ]]
cmp <(openssl x509 -inform DER -in "$cert" -pubkey -noout) <(openssl pkey -in "$key" -pubout)
if ! mokutil --test-key "$cert" > /dev/null 2>&1; then
    python3 - "$cert" <<'PYKEY'
import sys
from pathlib import Path
cert = Path(sys.argv[1]).read_bytes()
efi = Path('/sys/firmware/efi')
guid = '605dab50-e046-4300-abb6-3dd810dd8b23'
enrolled = [efi / 'mok-variables/MokListRT', efi / 'efivars' / f'MokListRT-{guid}']
pending = efi / 'efivars' / f'MokNew-{guid}'
if any(path.exists() and cert in path.read_bytes() for path in enrolled):
    print("The local signing certificate is enrolled.")
elif pending.exists() and cert in pending.read_bytes():
    print("Certificate enrollment is pending. Complete Enroll MOK before testing this kernel.")
else:
    sys.exit("The local module certificate is neither enrolled nor pending enrollment.")
PYKEY
fi
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
abi=$(modinfo -F vermagic "/lib/modules/$k/kernel/drivers/gpu/drm/i915/i915.ko.zst")
board=(intel-ish-ipc x1_fold_eclite x1_fold_dock ithc hci_uart)
for name in i915 "${board[@]}"; do
    ko="$stage/$name.ko"
    install -m0600 "$modules/$name.ko" "$ko"
    [[ $(modinfo -F name "$ko") == "${name//-/_}" && $(modinfo -F vermagic "$ko") == "$abi" ]]
    [[ -z $(modinfo -F signer "$ko") ]]
    /lib/modules/"$k"/build/scripts/sign-file sha256 "$key" "$cert" "$ko"
    [[ -n $(modinfo -F signer "$ko") ]]
done
# The firmware package was already tested on this machine. Check its actual files.
fw=/usr/lib/firmware/updates/$old/intel/avs
(cd "$fw" && sha256sum --check --status <<'HASHES'
1d81fd4e80151906d367294ad44ccdfe6dca62550f0d1a00727decf734b61ecd  lkf/dsp_basefw.bin
00fb7fbdb74683333400d7e46925dae60db448b88638efcca0b30215db9df63f  dmic-tplg.bin
d1e56b5db2ec77f2e88c32adfb954b5f42b65db6e12ace05c063eb834e7896f0  hda-808628xx-3ep-tplg.bin
908eba2367ec84c7f0437120ba0477e94b113925deb8614642b4450cb785d718  hda-generic-1ep-tplg.bin
HASHES
)
[[ $(readlink "$fw/hda-8086-generic-tplg.bin") == hda-808628xx-3ep-tplg.bin ]]
[[ $(readlink "$fw/hda-generic-tplg.bin") == hda-generic-1ep-tplg.bin ]]
for name in "${board[@]}"; do
    install -Dm644 "$stage/$name.ko" "/lib/modules/$k/updates/x1-fold/$name.ko"
done
install -Dm644 "$stage/i915.ko" "/usr/local/lib/x1-fold/$k/i915.ko"
install -d "/usr/lib/firmware/updates/$k/intel/avs"
cp -a "$fw/." "/usr/lib/firmware/updates/$k/intel/avs/"
depmod -a "$k"
for name in "${board[@]}"; do
    [[ $(realpath "$(modinfo -k "$k" -n "$name")") == "$(realpath "/lib/modules/$k/updates/x1-fold/$name.ko")" ]]
done
install -Dm755 "$repo/system/x1-fold-7-avs" /etc/initramfs-tools/hooks/x1-fold-7-avs
update-initramfs -u -k "$k"
# Use separate services since the original units are required by the fallback kernel.
units=/etc/systemd/system
for name in board i915-load graphics; do
    sed -e "s/$old/$k/g" \
        -e 's@/prepare-graphics$@/prepare-graphics-7.0.0-44@' \
        "$repo/system/x1-fold-$name.service" > "$stage/$name.service"
    install -m644 "$stage/$name.service" "$units/x1-fold-7-$name.service"
done
sed -e "s/$old/$k/g" -e 's/x1-fold-i915-load.service/x1-fold-7-i915-load.service/g' \
    "$repo/system/prepare-graphics" > "$stage/prepare-graphics"
install -Dm755 "$stage/prepare-graphics" /usr/local/libexec/x1-fold/prepare-graphics-7.0.0-44
printf '[Unit]\nWants=x1-fold-7-graphics.service\nAfter=x1-fold-7-graphics.service\n' > "$stage/lightdm.conf"
install -Dm644 "$stage/lightdm.conf" "$units/lightdm.service.d/71-x1-fold-7.conf"
systemd-analyze verify "$units"/x1-fold-7-{board,i915-load,graphics}.service
install -Dm644 "$repo/system/91-x1-fold-touchpad.conf" /etc/X11/xorg.conf.d/91-x1-fold-touchpad.conf
"$repo/scripts/install-keyboard-shortcut.sh" --system
install -Dm755 "$repo/scripts/status" /usr/local/bin/x1-fold-status
systemctl daemon-reload
systemctl enable x1-fold-7-board.service
echo "Staged X1 Fold drivers and AVS audio for $k. Running kernel: $(uname -r)."
