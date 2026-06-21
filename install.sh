#!/bin/bash
#
# install.sh — pasang MAC & DHCP Client ID randomization di Fedora/NetworkManager.
#
# Jalankan dengan: sudo ./install.sh
#
# Script ini akan:
#   1. Copy 00-macrandom.conf ke /etc/NetworkManager/conf.d/
#   2. Copy 99-konek-warung.sh ke /etc/NetworkManager/dispatcher.d/
#   3. Set permission yang benar
#   4. Restart NetworkManager
#
# PENTING: edit INTERFACE dan SSID di dalam 99-konek-warung.sh
# SEBELUM menjalankan script ini.

set -e

if [ "$EUID" -ne 0 ]; then
  echo "Jalankan script ini dengan sudo: sudo ./install.sh"
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> Memasang konfigurasi global MAC randomization..."
cp "$SCRIPT_DIR/00-macrandom.conf" /etc/NetworkManager/conf.d/00-macrandom.conf

echo "==> Memasang dispatcher script..."
cp "$SCRIPT_DIR/99-konek-warung.sh" /etc/NetworkManager/dispatcher.d/99-konek-warung.sh
chown root:root /etc/NetworkManager/dispatcher.d/99-konek-warung.sh
chmod 755 /etc/NetworkManager/dispatcher.d/99-konek-warung.sh

echo "==> Restart NetworkManager..."
systemctl restart NetworkManager

echo ""
echo "Selesai. Tes tanpa reboot dengan:"
echo "  nmcli radio wifi off && nmcli radio wifi on"
echo ""
echo "Lalu cek hasilnya dengan:"
echo "  ip a"
