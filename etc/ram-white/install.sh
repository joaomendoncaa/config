#!/usr/bin/env bash
# Build and install the ram-white boot service.
# Requires root (sudo) to install into /usr/local/bin and /etc/systemd/system.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cc="${CC:-cc}"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

"$cc" -Os -s -Wall -Wextra -o "$tmp" "$here/ram-white.c"

sudo install -Dm755 "$tmp" /usr/local/bin/ram-white
sudo install -Dm644 "$here/ram-white.service" /etc/systemd/system/ram-white.service
sudo systemctl daemon-reload
sudo systemctl enable --now ram-white.service
systemctl status --no-pager --lines=0 ram-white.service
