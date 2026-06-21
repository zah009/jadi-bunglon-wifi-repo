#!/bin/bash
#
# 99-konek-warung.sh
#
# NetworkManager dispatcher script — meregenerasi MAC address & DHCP Client ID
# acak setiap kali berhasil konek ke SSID target, untuk sesi koneksi berikutnya.
#
# Cara pasang:
#   sudo cp 99-konek-warung.sh /etc/NetworkManager/dispatcher.d/99-konek-warung.sh
#   sudo chown root:root /etc/NetworkManager/dispatcher.d/99-konek-warung.sh
#   sudo chmod 755 /etc/NetworkManager/dispatcher.d/99-konek-warung.sh
#
# Sesuaikan INTERFACE dan SSID di bawah sebelum dipasang.

INTERFACE="wlp0s20f3"   # cek nama interface kamu lewat: ip a
SSID="warung1"          # nama Wi-Fi target

# PENTING: trigger di event "activated", BUKAN "up".
# "up" jalan sebelum otentikasi ke router selesai dan bisa menyebabkan
# infinite loop (lihat README bagian Debugging — infinite loop).
# "activated" jalan setelah koneksi benar-benar sukses dan IP sudah didapat.
if [ "$1" = "$INTERFACE" ] && [ "$2" = "activated" ]; then

    CURRENT_SSID=$(nmcli -t -f NAME connection show --active | grep "^$SSID$")

    if [ "$CURRENT_SSID" = "$SSID" ]; then
        RANDOM_HEX=$(openssl rand -hex 4)

        # Modifikasi pasif: TIDAK memutus koneksi yang sedang berjalan.
        # NetworkManager akan menerapkan MAC & DHCP Client ID baru ini
        # pada sesi koneksi berikutnya (reboot, reconnect, dsb).
        nmcli connection modify "$SSID" 802-11-wireless.cloned-mac-address random
        nmcli connection modify "$SSID" ipv4.dhcp-client-id "$RANDOM_HEX"
    fi
fi
