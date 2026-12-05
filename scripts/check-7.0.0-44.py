#!/usr/bin/env python3
"""Verify module identity, ABI and hardware aliases before signing the X1 Fold payload."""
from fnmatch import fnmatchcase
from pathlib import Path
import subprocess
import sys

kernel = "7.0.0-44-generic"
modules = Path(sys.argv[1]).resolve()
system = Path("/lib/modules") / kernel
stock = next((system / "kernel/drivers/gpu/drm/i915").glob("i915.ko*"))
expected_abi = subprocess.check_output(["modinfo", "-F", "vermagic", stock], text=True)
symbols = {}
for line in (system / "build/Module.symvers").read_text().splitlines():
    crc, name, *_ = line.split()
    symbols[name] = int(crc, 16)

aliases = {
    "i915": "pci:v00008086d00009840sv000017AAsd000022C6bc03sc00i00",
    "ithc": "pci:v00008086d000098D0sv00000000sd00000000bc09sc01i00",
    "intel-ish-ipc": "pci:v00008086d000098FCsv000017AAsd000022C6bc07sc00i00",
    "hci_uart": "acpi:INT33E4:",
    "x1_fold_dock": "acpi:LEN009E:",
    "x1_fold_eclite": "ishtp:{6A19CC4B-D760-4DE3-B14D-F25EBD0FBCD9}",
}

for name, modalias in aliases.items():
    ko = modules / (name + ".ko")
    def field(key):
        return subprocess.check_output(["modinfo", "-F", key, ko], text=True)

    if field("name").strip() != name.replace("-", "_") or field("vermagic") != expected_abi:
        sys.exit(f"{name}: wrong module name or ABI")
    if not any(fnmatchcase(modalias, alias) for alias in field("alias").splitlines()):
        sys.exit(f"{name}: missing alias for {modalias}")
    sections = subprocess.check_output(["readelf", "-SW", ko], text=True)
    options = ["--show-modversions"]
    if "__ksymtab" in sections:
        options.append("--show-exports")
    for option in options:
        records = subprocess.check_output(["modprobe", option, ko], text=True).splitlines()
        for record in records:
            crc, symbol = record.split()
            if option == "--show-exports" and symbol not in symbols:
                continue
            if symbols.get(symbol) != int(crc, 16):
                sys.exit(f"{name}: {option} mismatch for {symbol}")
    print(f"{name}: matched module ABI, device and symbol versions")
