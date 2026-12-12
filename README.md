# ThinkPad T470s (`138a:0097`) Fingerprint Reader Fix for Arch / Omarchy Linux

Patched `libfprint-vfs009x-git` (`PKGBUILD` + patches + helper scripts) for the **Validity Sensors, Inc. (`138a:0097`)** fingerprint reader found on Lenovo ThinkPad T470s (`20JTSxxxxx`) and similar ThinkPads when initialized and enrolled via Windows (including a **VirtualBox 7.x Windows 10 VM**).

## Why This Repo Exists

Out of the box on Arch/Omarchy Linux:
1. Stock `libfprint` does not support `138a:0097`.
2. AUR `libfprint-vfs009x-git` applies `0001-VFS0097-Update-vfs0090.h.patch`, which updates response lengths (`84` -> `108`) for `INIT_SEQUENCE_MSG3` and `ACTIVATE_SEQUENCE_MSG67`, **but still fails on many `138a:0097` units** with two separate issues:
   - **State 5 protocol error (`INIT_STATE_SEQ_5`, command `0x3e`)**:
     ```text
     Reply mismatch, expected at char 2 (actual 0x1f, expected  0xef)
     Data exchange failed at state 5, usb error: The driver encountered a protocol error with the device.
     ```
     On `138a:0097`, the 76-byte reply matches `INIT_SEQUENCE_RSP5` in length and bytes `5..75`, differing only at byte `2` (`0x1f` vs `0xef`) and byte `4` (`0x85` vs `0x40`).
   - **State 8 ECDSA key decryption failure (`INIT_STATE_ECDSA_KEY`) after VirtualBox 7.x pairing**:
     ```text
     Open failed with error: Initialization failed at state 8, ECDSA key generation
     ```
     The upstream `vfs0090` driver falls back to the legacy VirtualBox seed (`"VirtualBox\0" "0"`), whereas **VirtualBox 7.x** enables `AutoSerialNumGen` by default (`DmiSystemSerial = "VirtualBox-<DmiSystemUuid>"`).

## What This Fix Does

| File | Purpose |
| :--- | :--- |
| [0001-VFS0097-Update-vfs0090.h.patch](0001-VFS0097-Update-vfs0090.h.patch) | Upstream `0097` response length patch (`84` -> `108`), kept unmodified. |
| [0003-VFS0097-Weak-match-init-seq-5.patch](0003-VFS0097-Weak-match-init-seq-5.patch) | Enables `.weak_match = TRUE` on `INIT_SEQUENCES[4]` (`INIT_SEQUENCE_MSG5`) so state 5 validates the 76-byte length, logs byte warnings, and continues. |
| [0004-VFS0097-Configurable-DMI-seed-fallback.patch](0004-VFS0097-Configurable-DMI-seed-fallback.patch) | Extends `INIT_STATE_ECDSA_KEY` fallback to read a custom SMBIOS/DMI seed (`ProductName` + `ProductSerial`) from `/etc/libfprint/vfs009x-seed` after host DMI and legacy VirtualBox `TEST_SEED`. |
| [scripts/install.sh](scripts/install.sh) | Builds `libfprint-vfs009x-git` with `VFS0097=1`, installs it with `pacman -U`, and restarts `fprintd`. |
| [scripts/configure-vbox-seed.sh](scripts/configure-vbox-seed.sh) | Reads your VirtualBox VM UUID (or accepts `--uuid` / `--product` + `--serial`) and writes `/etc/libfprint/vfs009x-seed`. |

## Prerequisites

- Arch Linux / Omarchy Linux (with `base-devel`, `git`, `fprintd`, and `usbutils` installed)
- A **Validity `138a:0097`** sensor already initialized and enrolled with at least one finger (e.g., via a Windows 10 VirtualBox VM with USB passthrough, or `validity-sensors-tools`)
  - *Note*: `libfprint-vfs009x-git` uses match-on-chip DB lookup for `138a:0097` (`FPI_DEVICE_ACTION_NONE`), so `fprintd-enroll` registers fingers that already exist in the sensor's internal flash storage.

## Quick Start

```bash
git clone https://github.com/hardRockWorld/thinkpad-t470s-vfs0097-fix.git
cd thinkpad-t470s-vfs0097-fix
./scripts/install.sh
```

Or build manually with `makepkg`:

```bash
VFS0097=1 makepkg -si
sudo systemctl restart fprintd
```

### Configure the VirtualBox 7.x (or Custom VM) Seed

If you initialized/paired your sensor inside a **VirtualBox 7.x** Windows VM (with `AutoSerialNumGen` enabled):

```bash
./scripts/configure-vbox-seed.sh
```

If you have multiple VirtualBox VMs or paired from another host/hypervisor, specify the VM or SMBIOS strings explicitly:

```bash
# By VirtualBox VM name
./scripts/configure-vbox-seed.sh --vm "win10"

# Or by VM UUID
./scripts/configure-vbox-seed.sh --uuid "xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"

# Or any custom SMBIOS product name + serial
./scripts/configure-vbox-seed.sh --product "MyProduct" --serial "MySerial"
```

This writes `/etc/libfprint/vfs009x-seed` (product name on line 1, serial number on line 2) and restarts `fprintd`.

## Enroll and Verify in Linux

Touch the sensor with a finger you already enrolled in Windows:

```bash
fprintd-enroll "$USER"
fprintd-verify "$USER"
fprintd-list "$USER"
```

To enroll additional fingers saved on the sensor:

```bash
fprintd-enroll -f left-index-finger "$USER"
```

## Troubleshooting

- **Check daemon logs**:
  ```bash
  journalctl -u fprintd -n 50 --no-pager
  ```
- **`Sensor not initialized, init byte is 0x2`**: The sensor has not been initialized/paired yet; initialize it first using a Windows VirtualBox VM or `validity-sensors-tools`.
- **`Initialization failed at state 8, ECDSA key generation`**: Confirm `/etc/libfprint/vfs009x-seed` contains the exact SMBIOS `Product Name` (line 1) and `Serial Number` (line 2) seen by Windows during pairing (check `Logs/VBox.log` for `DmiSystemSerial` or run `wmic bios get serialnumber` / `wmic csproduct get name` inside the Windows VM).
- **`DATA_NOT_FOUND` during `fprintd-enroll`**: The touched finger was not enrolled on the sensor's internal DB in Windows yet.
- **Note on VirtualBox `<AutoSerialNumGen>`**: If you haven't paired yet, you can alternatively force the legacy serial before pairing (`VBoxManage setextradata "<VM>" "VBoxInternal/Devices/pcbios/0/Config/DmiSystemSerial" "0"`), in which case `/etc/libfprint/vfs009x-seed` is not needed.

## Credits & License

- Built on [gugah/libfprint (`vfs009x`)](https://gitlab.archlinux.org/gugah/libfprint), [3v1n0/libfprint-vfs0090](https://github.com/3v1n0/libfprint), [nmikhailov/Validity90](https://github.com/nmikhailov/Validity90), [uunicorn/python-validity](https://github.com/uunicorn/python-validity), and `piotrekzurek`'s `0097` response-length patch.
- Licensed under **LGPL-2.1-or-later** (see [LICENSE](LICENSE)).
