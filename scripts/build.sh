#!/bin/bash
set -euo pipefail
if [[ $# != 4 ]]; then
    echo 'Usage: build.sh prepared-sources new-payload-directory signing-private-key signing-certificate.der' >&2
    exit 2
fi
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
src=$(realpath "$1")
dest=$2
key=$(realpath "$3")
cert=$(realpath "$4")
k=6.14.0-37-generic
headers=/lib/modules/$k/build
prefix=/opt/x1-fold-gen1/mesa-25.0.7-local
jobs=${JOBS:-2}
[[ ! -e "$dest" && -x "$headers/scripts/sign-file" && -r "$key" && -r "$cert" ]]
stage=$(mktemp -d "$(dirname -- "$dest")/.x1-payload-XXXXXXXX")
stage=$(realpath "$stage")
trap 'if [[ -d $stage ]]; then rm -rf -- "$stage"; fi' EXIT
mkdir -p "$stage/modules"

build_module() {
    local dir=$1 name=$2
    shift 2
    make -C "$headers" M="$dir" CC=x86_64-linux-gnu-gcc-13 -j"$jobs" "$@" modules
    local result="$stage/modules/$name.ko"
    cp "$dir/$name.ko" "$result"
    strip --strip-debug "$result"
    "$headers/scripts/sign-file" sha256 "$key" "$cert" "$result"
    [[ $(modinfo -F vermagic "$result") == "$k "* && -n $(modinfo -F signer "$result") ]]
}
build_module "$src/kernel/drivers/gpu/drm/i915" i915
build_module "$src/ithc/src" ithc CONFIG_HID_ITHC=m
build_module "$src/kernel/drivers/hid/intel-ish-hid" intel-ish-ipc
build_module "$src/eclite" x1_fold_eclite
build_module "$src/dock" x1_fold_dock
build_module "$src/kernel/drivers/bluetooth" hci_uart

mesa_build="$src/mesa/build-x1"
export LLVM_CONFIG=/usr/bin/llvm-config-18
meson setup "$mesa_build" "$src/mesa" --buildtype=release --prefix="$prefix" --libdir=lib \
    -Dgallium-drivers=iris -Dvulkan-drivers= -Dplatforms=x11 -Dglx=dri -Dglvnd=disabled \
    -Dgbm=enabled -Degl=enabled -Degl-native-platform=surfaceless -Dllvm=enabled \
    -Dshared-llvm=enabled -Dintel-bvh-grl=false -Dbuild-tests=false -Dvalgrind=disabled \
    -Dgallium-va=disabled -Dgallium-vdpau=disabled
meson compile -C "$mesa_build" -j "$jobs"
meson install -C "$mesa_build" --no-rebuild --destdir "$stage/image"
mv "$stage/image$prefix" "$stage/mesa"
rm -r -- "$stage/image"
install -d "$stage/mesa/bin" "$stage/mesa/share/doc/libllvm18"
llvm=$(/sbin/ldconfig -p | awk '$1=="libLLVM.so.18.1" && /x86-64/ && !found { print $NF; found=1 }')
[[ -f "$llvm" ]] || { echo 'Install the Ubuntu amd64 libllvm18 runtime.' >&2; exit 1; }
install -m644 "$llvm" "$stage/mesa/lib/libLLVM.so.18.1"
install -m644 /usr/share/doc/libllvm18/copyright "$stage/mesa/share/doc/libllvm18/"
cc -O2 -I"$src/mesa/include" "$repo/src/gl-probe.c" -L"$stage/mesa/lib" \
    '-Wl,-rpath,$ORIGIN/../lib' -lEGL -lGLESv2 -o "$stage/mesa/bin/gl-probe"
cc -O2 "$repo/src/lower-cover.c" -o "$stage/lower-cover" $(pkg-config --cflags --libs x11 xfixes)
mv "$stage" "$dest"
