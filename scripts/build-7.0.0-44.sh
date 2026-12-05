#!/bin/bash
# Build unsigned X1 Fold modules against the exact Mint/Ubuntu HWE ABI.
set -euo pipefail
if [[ $# != 3 ]]; then
    echo "Usage: $0 unpacked-ubuntu-source pinned-ithc-checkout new-build-directory" >&2
    exit 2
fi
repo=$(cd "$(dirname "$0")/.." && pwd)
ubuntu=$(realpath "$1")
ithc=$(realpath "$2")
dest=$(realpath -m "$3")
target=7.0.0-44-generic
head -n1 "$ubuntu/debian/changelog" | grep -Fq 'linux-hwe-7.0 (7.0.0-44.44~24.04.1)'
mkdir "$dest"
mkdir -p "$dest/kernel" "$dest/ithc" "$dest/modules"
(cd "$ubuntu" && cp -a --parents drivers/gpu/drm/i915 drivers/platform/x86/intel_ips.h \
    drivers/hid/intel-ish-hid drivers/bluetooth "$dest/kernel")
for p in "$repo"/patches/7.0.0-44/*.patch; do
    patch --batch --fuzz=0 -d "$dest/kernel" -p1 < "$p"
done
git -C "$ithc" archive 6d53c9c21797df5da975bd27db22bd89ee0cead3 | tar -xf - -C "$dest/ithc"
cp -a "$repo/src/dock" "$repo/src/eclite" "$dest/"
build() {
    local src=$1 mod=$2
    shift 2
    make -C "/lib/modules/$target/build" M="$src" CC=x86_64-linux-gnu-gcc-13 -j"${JOBS:-3}" "$@" modules
    objcopy --strip-debug "$src/$mod.ko" "$dest/modules/$mod.ko"
    [[ $(modinfo -F vermagic "$dest/modules/$mod.ko") == "$target "* ]]
}
build "$dest/kernel/drivers/gpu/drm/i915" i915 CONFIG_DRM_I915_GVT_KVMGT=n
build "$dest/kernel/drivers/hid/intel-ish-hid" intel-ish-ipc
build "$dest/kernel/drivers/bluetooth" hci_uart
build "$dest/ithc/src" ithc CONFIG_HID_ITHC=m
build "$dest/dock" x1_fold_dock
build "$dest/eclite" x1_fold_eclite
"$repo/scripts/check-7.0.0-44.py" "$dest/modules"
