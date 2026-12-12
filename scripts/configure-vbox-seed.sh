#!/usr/bin/env bash
set -euo pipefail

SEED_FILE="/etc/libfprint/vfs009x-seed"

usage() {
  cat <<'EOF'
Usage:
  configure-vbox-seed.sh [--vm <name>] [--uuid <uuid>] [--product <name> --serial <serial>]

Configures /etc/libfprint/vfs009x-seed for Validity 009x sensors paired in
VirtualBox 7.x (where AutoSerialNumGen sets DmiSystemSerial to
"VirtualBox-<DmiSystemUuid>") or another hypervisor/PC.

Options:
  --vm <name>         VirtualBox VM name to read UUID from via VBoxManage
  --uuid <uuid>       Explicit VirtualBox VM UUID (sets product=VirtualBox,
                      serial=VirtualBox-<uuid>)
  --product <name>    Explicit SMBIOS Product Name (requires --serial)
  --serial <serial>   Explicit SMBIOS Serial Number (requires --product)
  -h, --help          Show this help
EOF
}

VM_NAME=""
VM_UUID=""
PRODUCT_NAME=""
SERIAL_NUM=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --vm)
      VM_NAME="${2:-}"
      shift 2
      ;;
    --uuid)
      VM_UUID="${2:-}"
      shift 2
      ;;
    --product)
      PRODUCT_NAME="${2:-}"
      shift 2
      ;;
    --serial)
      SERIAL_NUM="${2:-}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown option: %s\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -n "$PRODUCT_NAME" || -n "$SERIAL_NUM" ]]; then
  if [[ -z "$PRODUCT_NAME" || -z "$SERIAL_NUM" ]]; then
    printf 'Error: --product and --serial must both be provided.\n' >&2
    exit 1
  fi
elif [[ -n "$VM_UUID" ]]; then
  VM_UUID="${VM_UUID#\{}"
  VM_UUID="${VM_UUID%\}}"
  PRODUCT_NAME="VirtualBox"
  SERIAL_NUM="VirtualBox-${VM_UUID}"
else
  if ! command -v VBoxManage >/dev/null 2>&1; then
    printf 'Error: VBoxManage not found. Pass --uuid <uuid> or --product/--serial.\n' >&2
    exit 1
  fi

  if [[ -z "$VM_NAME" ]]; then
    mapfile -t vms < <(VBoxManage list vms | sed -E 's/^"([^"]+)".*/\1/')
    if [[ ${#vms[@]} -eq 0 ]]; then
      printf 'Error: No VirtualBox VMs found. Pass --uuid <uuid> or --product/--serial.\n' >&2
      exit 1
    elif [[ ${#vms[@]} -eq 1 ]]; then
      VM_NAME="${vms[0]}"
      printf 'Detected VirtualBox VM: %s\n' "$VM_NAME"
    else
      printf 'Multiple VirtualBox VMs found:\n'
      for vm in "${vms[@]}"; do
        printf '  - %s\n' "$vm"
      done
      printf 'Re-run with --vm "<name>" or --uuid "<uuid>".\n' >&2
      exit 1
    fi
  fi

  VM_UUID="$(VBoxManage showvminfo "$VM_NAME" --machinereadable | awk -F= '/^UUID=/{gsub(/"/, "", $2); print $2}')"
  if [[ -z "$VM_UUID" ]]; then
    printf 'Error: Could not read UUID for VM "%s".\n' "$VM_NAME" >&2
    exit 1
  fi

  PRODUCT_NAME="VirtualBox"
  SERIAL_NUM="VirtualBox-${VM_UUID}"
fi

printf 'Writing %s:\n  Product: %s\n  Serial:  %s\n' "$SEED_FILE" "$PRODUCT_NAME" "$SERIAL_NUM"
sudo install -d -m 0755 "$(dirname "$SEED_FILE")"
printf '%s\n%s\n' "$PRODUCT_NAME" "$SERIAL_NUM" | sudo tee "$SEED_FILE" >/dev/null
sudo chmod 0644 "$SEED_FILE"

if systemctl is-active --quiet fprintd; then
  printf 'Restarting fprintd...\n'
  sudo systemctl restart fprintd
fi

printf 'Done.\n'
