#!/bin/sh
set -eu
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
launcher=x1-fold-connect-keyboard.desktop
case "${1:-}" in
    --system)
        install -Dm755 "$repo/desktop/connect-fold-keyboard" /usr/local/libexec/x1-fold/connect-fold-keyboard
        install -Dm755 "$repo/system/recover-bluetooth" /usr/local/libexec/x1-fold/recover-bluetooth
        install -Dm644 "$repo/desktop/$launcher" "/usr/local/share/applications/$launcher"
        ;;
    --desktop)
        [ "$(id -u)" != 0 ] || { echo "Run --desktop as the desktop user." >&2; exit 1; }
        [ -x /usr/local/libexec/x1-fold/connect-fold-keyboard ] || { echo "Install --system first." >&2; exit 1; }
        desktop=$(xdg-user-dir DESKTOP)
        [ -n "$desktop" ] && [ "$desktop" != "$HOME" ] || { echo "Enable the XDG desktop directory first." >&2; exit 1; }
        target="$desktop/连接联想蓝牙键盘.desktop"
        install -Dm755 "/usr/local/share/applications/$launcher" "$target"
        checksum=$(sha256sum < "$target")
        gio set "$target" metadata::xfce-exe-checksum "${checksum%% *}"
        ;;
    *) echo "Usage: $0 --system | --desktop" >&2; exit 2 ;;
esac
