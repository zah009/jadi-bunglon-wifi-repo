# Jadi Bunglon di Jaringan Wi-Fi

Eksperimen MAC Address & DHCP Client ID randomization di Fedora 44 — supaya laptop selalu kelihatan seperti "perangkat baru" di mata router publik setiap kali reboot atau reconnect.

> **Status:** Eksperimen edukasi soal privacy di Layer 2 jaringan. Bukan untuk bypass quota, ToS, atau aturan tempat publik. Lihat bagian [Catatan & Limitasi](#catatan--limitasi) sebelum dipakai.

---

## Daftar isi

- [Latar belakang](#latar-belakang)
- [Konsep dasar](#konsep-dasar)
- [Spesifikasi environment](#spesifikasi-environment)
- [Setup — langkah demi langkah](#setup--langkah-demi-langkah)
  - [1. Aktifkan randomization secara global](#1-aktifkan-randomization-secara-global)
  - [2. Script awal (dan kenapa gagal)](#2-script-awal-dan-kenapa-gagal)
  - [3. Debugging — error sintaks nmcli](#3-debugging--error-sintaks-nmcli)
  - [4. Debugging — infinite loop](#4-debugging--infinite-loop)
  - [5. Solusi final](#5-solusi-final)
- [Verifikasi hasil](#verifikasi-hasil)
- [`up` vs `activated` — kenapa ini penting](#up-vs-activated--kenapa-ini-penting)
- [Cara pakai](#cara-pakai)
- [Catatan & limitasi](#catatan--limitasi)
- [Referensi](#referensi)

---

## Latar belakang

Setiap kartu Wi-Fi punya **MAC Address permanen** yang ditanam pabrik di hardware. Kalau dipakai apa adanya, pemilik router (warung, kafe, kampus) bisa mengenali perangkat yang sama setiap kali kita konek — bahkan bisa profiling jam kedatangan, durasi nongkrong, dan kebiasaan lainnya.

Project ini eksperimen menerapkan **MAC randomization** dan **DHCP Client ID randomization** di Fedora 44, supaya:

- MAC Address asli tidak pernah terekspos ke router
- Setiap sesi koneksi terlihat seperti perangkat yang berbeda
- Proses ini berjalan otomatis tanpa intervensi manual

Konsep ini sebenarnya bukan hal baru — MAC randomization sudah jadi fitur privacy default di iOS dan Android sejak beberapa tahun terakhir.

---

## Konsep dasar

| Istilah | Penjelasan |
|---|---|
| `permaddr` | MAC Address **permanen**, tertanam di chip dari pabrik. Tidak bisa diubah lewat software. |
| `cloned-mac-address` | MAC "topeng" yang dilihat oleh router. Diacak ulang oleh NetworkManager setiap sesi. |
| DHCP Client ID | Identifier yang dikirim ke router saat minta IP lewat DHCP. Router pakai ini (selain MAC) untuk mengenali "perangkat mana yang minta IP". |
| Lease time | Durasi router "mengingat" sebuah MAC/Client ID dan IP yang sudah dialokasikan untuknya. |

**Intinya:** hardware MAC address tidak bisa diubah, tapi sistem operasi bisa membungkusnya dengan identitas palsu yang berganti setiap sesi. Router hanya pernah melihat topengnya, tidak pernah melihat wajah aslinya.

---

## Spesifikasi environment

- **OS:** Fedora 44 (Workstation)
- **Network stack:** NetworkManager (default Fedora)
- **Interface Wi-Fi:** `wlp0s20f3` (sesuaikan dengan nama interface kamu — cek lewat `ip a`)
- **Topologi jaringan saat pengujian:** router utama (Huawei, gateway `192.168.100.1`) dengan access point cabang (Totolink, mode bridge) yang memancarkan SSID `warung1`

---

## Setup — langkah demi langkah

### 1. Aktifkan randomization secara global

File ini bikin NetworkManager selalu pakai MAC acak — baik saat *scanning* (mencari sinyal) maupun saat *connecting*.

```bash
sudo nano /etc/NetworkManager/conf.d/00-macrandom.conf
```

Isi:

```ini
[device]
wifi.scan-rand-mac-address=yes

[connection]
wifi.cloned-mac-address=random
ethernet.cloned-mac-address=random
```

**Kenapa `scan-rand-mac-address` penting:** Sebelum perangkat benar-benar connect, ia menyiarkan *probe request* untuk mencari sinyal Wi-Fi di sekitarnya. Tanpa setting ini, MAC asli sudah bisa "kebaca" oleh siapa pun yang punya Wi-Fi sniffer di sekitar — bahkan sebelum proses connect dimulai.

---

### 2. Script awal (dan kenapa gagal)

Selain MAC, router juga bisa "mengingat" perangkat lewat **DHCP Client ID**. Supaya itu juga ikut diacak, dibuat script yang generate ID baru setiap kali konek:

```bash
sudo nano /usr/local/bin/konek-warung.sh
```

```bash
#!/bin/bash

SSID="warung1"
WIFI_PASSWORD="PASSWORD_WARUNG_DISINI"

nmcli connection delete "$SSID" &>/dev/null

RANDOM_HEX=$(openssl rand -hex 4)

nmcli device wifi connect "$SSID" password "$WIFI_PASSWORD" \
  ipv4.dhcp-client-id="$RANDOM_HEX" \
  802-11-wireless.cloned-mac-address=random
```

Script ini didaftarkan ke systemd service supaya jalan otomatis saat boot. **Hasilnya: gagal total.** Dua masalah muncul berurutan — dibahas di bagian berikutnya.

---

### 3. Debugging — error sintaks nmcli

Log error dari `journalctl`:

```
Error: invalid extra argument '802-11-wireless.cloned-mac-address=random'.
status=2/INVALIDARGUMENT
```

**Sebab:** Di versi NetworkManager yang dipakai Fedora 44, properti koneksi seperti `802-11-wireless.cloned-mac-address` **tidak bisa lagi** ditempel langsung di akhir command `nmcli device wifi connect`. Sistem menolaknya sebagai argumen ilegal, dan script langsung *exit* sebelum sempat konek.

**Fix:** pisahkan jadi dua langkah — connect dulu dengan command minimal, baru `modify` properti tersebut secara terpisah setelah koneksi terbentuk.

```bash
nmcli device wifi connect "$SSID" password "$WIFI_PASSWORD" ifname "$INTERFACE" name "$SSID"

nmcli connection modify "$SSID" 802-11-wireless.cloned-mac-address random
nmcli connection modify "$SSID" ipv4.dhcp-client-id "$RANDOM_HEX"
```

---

### 4. Debugging — infinite loop

Setelah pindah dari systemd service ke **NetworkManager Dispatcher** (supaya script trigger otomatis tiap kali status Wi-Fi berubah), masalah baru muncul: koneksi *loading → connect → disconnect* tanpa henti, internet jadi tidak bisa dipakai sama sekali.

Log `journalctl`:

```
13:10:09  dispatcher (56)  exited with status 4
13:10:10  dispatcher (64)  exited with status 4
13:10:33  dispatcher (120) exited with status 4
13:11:23  dispatcher (170) exited with status 4
```

`status 4` = *bad usage / connection info not found*.

**Sebab:** Script trigger pada event `"up"` — yaitu begitu kartu Wi-Fi aktif, **sebelum** proses otentikasi ke router selesai. Di titik ini, script langsung menjalankan `nmcli connection delete`, yang bertabrakan dengan NetworkManager yang sedang mengunci profil koneksi tersebut untuk proses *handshake*. Koneksi crash → NetworkManager coba reconnect → trigger event `"up"` lagi → script jalan lagi dari awal. Looping tanpa akhir.

---

### 5. Solusi final

Dua perubahan kunci:

1. **Ganti event trigger dari `"up"` ke `"activated"`** — baru jalan setelah koneksi benar-benar selesai dan IP sudah didapat.
2. **Modifikasi dilakukan secara pasif** — tidak ada `delete` atau `reconnect` paksa. Perubahan MAC & DHCP Client ID disimpan ke profil, baru dipakai pada sesi koneksi *berikutnya* (saat reboot/reconnect), sehingga koneksi yang sedang aktif sekarang tidak terganggu.

```bash
sudo nano /etc/NetworkManager/dispatcher.d/99-konek-warung.sh
```

```bash
#!/bin/bash

INTERFACE="wlp0s20f3"
SSID="warung1"

# Hanya jalan SEKALI ketika koneksi sukses dan IP sudah didapat (activated),
# bukan saat interface baru "up" (sebelum otentikasi selesai).
if [ "$1" = "$INTERFACE" ] && [ "$2" = "activated" ]; then

    CURRENT_SSID=$(nmcli -t -f NAME connection show --active | grep "^$SSID$")

    if [ "$CURRENT_SSID" = "$SSID" ]; then
        RANDOM_HEX=$(openssl rand -hex 4)

        # Modifikasi pasif — tidak memutus koneksi yang sedang aktif.
        # Akan diterapkan oleh NetworkManager pada sesi koneksi berikutnya.
        nmcli connection modify "$SSID" 802-11-wireless.cloned-mac-address random
        nmcli connection modify "$SSID" ipv4.dhcp-client-id "$RANDOM_HEX"
    fi
fi
```

Set permission yang benar (dispatcher script NetworkManager mewajibkan ini):

```bash
sudo chown root:root /etc/NetworkManager/dispatcher.d/99-konek-warung.sh
sudo chmod 755 /etc/NetworkManager/dispatcher.d/99-konek-warung.sh
```

---

## Verifikasi hasil

Dua kali pengecekan dengan `ip a`, dipisahkan oleh siklus konek-ulang:

| Komponen | Cek #1 | Cek #2 | Status |
|---|---|---|---|
| MAC Address (`link/ether`) | `4e:6e:69:88:f8:10` | `ea:d9:72:15:39:ed` | ✅ Berubah |
| IP Private (`inet`) | `192.168.100.84` | `192.168.100.73` | ✅ Berubah |
| MAC asli (`permaddr`) | `f4:ce:23:d7:c2:92` | `f4:ce:23:d7:c2:92` | Tetap, tidak pernah terekspos |

Router melihat dua "perangkat" yang berbeda — padahal yang konek cuma satu laptop yang reconnect. MAC asli tetap aman tersembunyi di kedua sesi.

---

## `up` vs `activated` — kenapa ini penting

| | `"up"` | `"activated"` |
|---|---|---|
| Kapan trigger | Begitu kartu Wi-Fi aktif, sebelum otentikasi selesai | Setelah koneksi sukses & IP sudah didapat |
| Risiko | Tabrakan dengan proses internal NetworkManager (lock profil) | Tidak ada — koneksi sudah final saat script jalan |
| Efek `delete`/reconnect paksa | Memicu crash → reconnect → loop tanpa akhir | Tidak diperlukan — modifikasi cukup dilakukan pasif |
| Hasil | Internet putus-nyambung terus, status 4 berulang | Internet stabil, MAC/DHCP baru siap dipakai sesi depan |

Pelajaran utamanya: **kapan** sebuah script dijalankan, kadang lebih krusial daripada **apa** isi scriptnya.

---

## Cara pakai

1. Cek nama interface Wi-Fi kamu:
   ```bash
   ip a
   ```
   Catat nama interface (misal `wlp0s20f3`) dan sesuaikan di kedua file di bawah.

2. Buat file `/etc/NetworkManager/conf.d/00-macrandom.conf` — isi sesuai [langkah 1](#1-aktifkan-randomization-secara-global).

3. Buat file `/etc/NetworkManager/dispatcher.d/99-konek-warung.sh` — isi sesuai [solusi final](#5-solusi-final). Ganti `INTERFACE` dan `SSID` sesuai kebutuhan kamu.

4. Set permission:
   ```bash
   sudo chown root:root /etc/NetworkManager/dispatcher.d/99-konek-warung.sh
   sudo chmod 755 /etc/NetworkManager/dispatcher.d/99-konek-warung.sh
   ```

5. Reload NetworkManager:
   ```bash
   sudo systemctl restart NetworkManager
   ```

6. Tes tanpa reboot — cukup matikan-nyalakan Wi-Fi:
   ```bash
   nmcli radio wifi off
   nmcli radio wifi on
   ```

7. Verifikasi:
   ```bash
   ip a
   # atau versi lebih ringkas:
   nmcli -f IP4.ADDRESS,GENERAL.HWADDR device show <interface>
   ```

> **Tips:** simpan command verifikasi di atas sebagai alias supaya nggak perlu ngetik ulang:
> ```bash
> echo "alias cekip='nmcli -f IP4.ADDRESS,GENERAL.HWADDR device show <interface>'" >> ~/.bashrc
> source ~/.bashrc
> ```

---

## Catatan & limitasi

Ini bukan jubah tak terlihat — ada beberapa hal yang perlu dipahami:

- **Dual-boot Windows:** kalau fitur *random hardware address* belum diaktifkan di Windows, MAC asli tetap bisa bocor saat boot ke partisi tersebut.
- **Aplikasi di dalam OS tetap bisa baca MAC asli** lewat API sistem — tapi data ini umumnya dikirim ke server aplikasi via internet (Layer 7 / application layer), bukan ke router lokal (Layer 2). Beda jalur, beda risiko.
- **Ini eksperimen edukasi privacy**, bukan alat untuk bypass kuota, melanggar Terms of Service, atau melanggar aturan tempat publik yang jaringannya kita pakai. Gunakan secara etis.
- MAC asli (`permaddr`) **tidak pernah** dan **tidak bisa** diubah lewat pendekatan ini — yang berubah hanyalah identitas yang dilihat pihak luar (router).

---

## Referensi

- [NetworkManager — MAC address spoofing](https://networkmanager.dev/docs/api/latest/NetworkManager-Reference-Manual.html)
- [Apple — Private Wi-Fi addresses](https://support.apple.com/en-us/102509)
- `man NetworkManager.conf`
- `man nmcli`

---

*Didokumentasikan oleh Said Hamzah. Kalau ada pendekatan lain atau insight tambahan soal NetworkManager dispatcher scripts, pull request atau issue sangat terbuka.*
