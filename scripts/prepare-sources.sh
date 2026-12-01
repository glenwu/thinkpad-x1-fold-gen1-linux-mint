#!/bin/bash
set -euo pipefail
if [[ $# != 4 ]]; then
    echo 'Usage: prepare-sources.sh ubuntu.orig.tar.gz mesa.tar.xz ithc-git-checkout new-source-directory' >&2
    exit 2
fi
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
kernel=$(realpath "$1")
mesa=$(realpath "$2")
ithc=$(realpath "$3")
dest=$4
[[ ! -e "$dest" ]] || { echo "Source destination already exists: $dest" >&2; exit 1; }
printf '%s  %s\n' a6dd4538509560777f0f144822d490ed1c3736b915010b4de566ab2d2a7d911e "$kernel" \
    592272df3cf01e85e7db300c449df5061092574d099da275d19e97ef0510f8a6 "$mesa" | sha256sum -c -
commit=6d53c9c21797df5da975bd27db22bd89ee0cead3
git -C "$ithc" cat-file -e "$commit^{commit}"
stage=$(mktemp -d "$(dirname -- "$dest")/.x1-sources-XXXXXXXX")
trap 'if [[ -d $stage ]]; then rm -rf -- "$stage"; fi' EXIT
mkdir "$stage"/{kernel,mesa,ithc}
tar -xf "$kernel" -C "$stage/kernel" --strip-components=1 \
    linux-6.14/drivers/gpu/drm/i915 linux-6.14/drivers/platform/x86/intel_ips.h \
    linux-6.14/drivers/bluetooth linux-6.14/drivers/hid/intel-ish-hid
for p in ubuntu-i915 x1-fold-i915 ubuntu-bluetooth x1-fold-bluetooth; do
    patch -s -f -F 0 -p1 -d "$stage/kernel" < "$repo/patches/$p.patch"
done
patch -s -f -F 0 -p1 -d "$stage/kernel/drivers/hid/intel-ish-hid" < "$repo/patches/x1-fold-ish.patch"
cp "$repo/src/bluetooth/Makefile" "$stage/kernel/drivers/bluetooth/Makefile"
cp -R "$repo/src/eclite" "$repo/src/dock" "$stage/"
git -C "$ithc" archive "$commit" | tar -xf - -C "$stage/ithc"
tar -xf "$mesa" -C "$stage/mesa" --strip-components=1
patch -s -f -F 0 -p1 -d "$stage/mesa" < "$repo/patches/mesa-iris.patch"
mv "$stage" "$dest"
