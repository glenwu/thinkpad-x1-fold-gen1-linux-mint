#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
umask 022

if [[ $# != 2 ]]; then
    echo 'Usage: build-speaker-firmware.sh /path/to/n2pa115w.exe output-directory' >&2
    exit 2
fi

installer=$(realpath -- "$1")
mkdir -p -- "$2"
output=$(realpath -- "$2")
stage=$(mktemp -d "$output/.x1-fold-audio-XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT

kernel=6.14.0-37-generic
version=10.28.0.5995+lenovo1
commit=3c50ac89a72faf9112d57c46aeb3131ec4482dec
upstream="https://gitlab.com/kernel-firmware/linux-firmware/-/raw/$commit"
pkg="$stage/package"
fw="$pkg/usr/lib/firmware/updates/$kernel/intel/avs"
doc="$pkg/usr/share/doc/x1-fold-avs-firmware"
install -d "$pkg/DEBIAN" "$fw/lkf" "$doc"

check_sha256() {
    local actual
    actual=$(sha256sum < "$1")
    if [[ ${actual%% *} != "$2" ]]; then
        printf 'SHA-256 mismatch for %s\n' "$1" >&2
        exit 1
    fi
}

check_sha256 "$installer" d266d6c712238d5fa90ce0f95d3d15d080ee9d92a2c9e63591995a399e722165
innoextract --silent --include 'IntelHDASST/Fw/dsp_fw_release.bin' \
    --output-dir "$stage/extracted" "$installer"
dsp="$stage/extracted/"'code$GetExtractPath$/IntelHDASST/Fw/dsp_fw_release.bin'
check_sha256 "$dsp" 1d81fd4e80151906d367294ad44ccdfe6dca62550f0d1a00727decf734b61ecd
install -m644 "$dsp" "$fw/lkf/dsp_basefw.bin"

while read -r digest name; do
    curl -fsSL --retry 2 "$upstream/intel/avs/$name" -o "$fw/$name"
    check_sha256 "$fw/$name" "$digest"
done <<'TOPOLOGIES'
908eba2367ec84c7f0437120ba0477e94b113925deb8614642b4450cb785d718 hda-generic-1ep-tplg.bin
d1e56b5db2ec77f2e88c32adfb954b5f42b65db6e12ace05c063eb834e7896f0 hda-808628xx-3ep-tplg.bin
00fb7fbdb74683333400d7e46925dae60db448b88638efcca0b30215db9df63f dmic-tplg.bin
TOPOLOGIES
ln -s hda-generic-1ep-tplg.bin "$fw/hda-generic-tplg.bin"
ln -s hda-808628xx-3ep-tplg.bin "$fw/hda-8086-generic-tplg.bin"

curl -fsSL --retry 2 "$upstream/LICENSES/Apache-2.0" -o "$doc/Apache-2.0"
check_sha256 "$doc/Apache-2.0" c6596eb7be8581c18be736c846fb9173b69eccf6ef94c5135893ec56bd92ba08
cat > "$doc/copyright" <<EOF
Intel Lakefield DSP firmware: Lenovo ThinkPad X1 Fold Gen 1 audio package
https://download.lenovo.com/pccbbs/mobiles/n2pa115w.exe
Component: IntelHDASST/Fw/dsp_fw_release.bin (10.28.0.5995)
The vendor's terms apply to this firmware.

Intel AVS topology files: linux-firmware, commit $commit
https://gitlab.com/kernel-firmware/linux-firmware/-/tree/$commit/intel/avs
License: Apache-2.0. See the accompanying Apache-2.0 file.
EOF
cat > "$pkg/DEBIAN/control" <<EOF
Package: x1-fold-avs-firmware
Version: $version
Section: sound
Priority: optional
Architecture: all
Maintainer: Local administrator <root@localhost>
Description: Intel Lakefield audio firmware for ThinkPad X1 Fold Gen 1
 Lenovo DSP firmware and Intel AVS topologies for kernel $kernel.
EOF
(cd "$pkg" && find usr -type f -exec md5sum {} + > DEBIAN/md5sums)

deb="x1-fold-avs-firmware_${version}_all.deb"
dpkg-deb --root-owner-group --build "$pkg" "$stage/$deb"
mv -fT -- "$stage/$deb" "$output/$deb"
printf 'Built %s\n' "$output/$deb"
