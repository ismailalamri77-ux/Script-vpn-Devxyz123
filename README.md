# Script VPS Profesional

Script untuk memasang layanan VPN/tunnel di **VPS milik sendiri**:
SSH, Dropbear, SSH WebSocket, Xray (VMess, VLESS, Trojan lewat
WebSocket dan gRPC di port 443), Shadowsocks, WireGuard,
Hysteria2, UDPGW/BadVPN, dan SlowDNS opsional (iodine).
Dilengkapi Nginx + SSL Let's Encrypt, firewall UFW, fail2ban,
TCP BBR, dan menu bahasa Indonesia.

> Catatan jujur: script ini **belum diuji di VPS asli Anda**.
> Sintaks bash sudah diperiksa (`bash -n`), tetapi hasil akhir
> tergantung penyedia VPS, domain, dan jaringan Anda. Coba dulu
> di VPS baru/kosong, jangan langsung di server yang sedang dipakai
> untuk hal penting.

## Syarat VPS

- Sistem operasi: **Ubuntu 22.04 / 24.04** atau **Debian 11 / 12**
- Arsitektur: x86_64 atau aarch64 (ARM64)
- RAM minimal 1 GB (2 GB lebih nyaman), disk minimal 10 GB
- Akses **root** lewat SSH
- VPS kosong/baru lebih disarankan, port di bawah belum dipakai
  layanan lain

## Domain (sangat disarankan)

SSL resmi Let's Encrypt **butuh domain**. Tanpa domain, script
memakai sertifikat self-signed dan aplikasi client akan memberi
peringatan sertifikat.

Cara mengarahkan domain ke VPS:

1. Buka panel DNS domain Anda (Cloudflare / panel registrar).
2. Buat record **A**: nama `vps`, isi IP publik VPS Anda.
   Contoh hasil: `vps.contoh.com` mengarah ke IP VPS.
3. Kalau memakai Cloudflare, matikan proxy (awan abu-abu / DNS only)
   untuk subdomain ini, supaya semua port bisa lewat.
4. Tunggu beberapa menit sampai DNS menyebar, lalu jalankan installer.

## Cara install

Upload `install.sh` dan `menu.sh` ke repo GitHub **baru** Anda,
lalu jalankan perintah satu baris ini di VPS sebagai root.
Ganti `USERNAME` dan `REPO` dengan akun dan nama repo Anda sendiri:

```bash
wget -O install.sh https://raw.githubusercontent.com/USERNAME/REPO/main/install.sh && wget -O menu.sh https://raw.githubusercontent.com/USERNAME/REPO/main/menu.sh && chmod +x install.sh menu.sh && ./install.sh
```

Installer akan bertanya:

1. **Domain** — isi domain yang sudah mengarah ke VPS, atau
   kosongkan bila belum punya domain (SSL jadi self-signed).
2. **Email** — untuk notifikasi sertifikat Let's Encrypt.
3. **SlowDNS opsional** — jawab `tidak` bila tidak paham.
   SlowDNS lambat dan butuh delegasi subdomain NS.

Semua password, UUID, dan kunci dibuat **acak di VPS** saat install.
Tidak ada password/token/private key yang ditanam di script ini.

Setelah selesai, ringkasan akun tersimpan di `/root/akun-vps.txt`
(hanya bisa dibaca root).

## Cara membuka menu

Login SSH ke VPS sebagai root, lalu ketik:

```bash
menu
```

Dari menu Anda bisa membuat/menghapus/melihat akun SSH, VMess,
VLESS, Trojan, Shadowsocks, menambah client WireGuard lengkap
dengan QR code, mengganti password Hysteria2, mengecek status
dan port, restart layanan, backup/restore config, update script,
ganti domain/SSL, info server, dan speedtest.

Aksi yang menghapus/menimpa selalu minta konfirmasi ketik `ya`.

## Daftar port

| Layanan | Port | Keterangan |
|---|---|---|
| SSH (OpenSSH) | 22/tcp | Login server + akun SSH |
| Dropbear | 109/tcp, 143/tcp | SSH ringan |
| SSH WebSocket | 8080/tcp | Juga lewat `wss://domain/ssh-ws` |
| Nginx HTTP | 80/tcp | Redirect ke HTTPS, validasi SSL |
| Nginx HTTPS + Xray | 443/tcp | VMess/VLESS/Trojan WS+gRPC |
| Hysteria2 | 443/udp | UDP, password di ringkasan akun |
| Shadowsocks | 8388/tcp+udp | Akun tambahan: 8389, 8390, dst |
| WireGuard | 51820/udp | Config + QR dari menu |
| UDPGW/BadVPN | 127.0.0.1:7300 | Diisi di aplikasi SSH client |
| SlowDNS (opsional) | 53/udp | Hanya bila dipilih saat install |

Path WebSocket: `/vmess`, `/vless`, `/trojan`, `/ssh-ws`.
ServiceName gRPC: `vmess-grpc`, `vless-grpc`, `trojan-grpc`.

## Cara membuat akun

1. Ketik `menu`.
2. Pilih jenis akun, misalnya `2) Akun VMess`.
3. Pilih `1) Buat akun`, isi nama dan masa aktif (hari).
4. Detail akun (address, port, UUID/password, path) ditampilkan.
   Masukkan detail itu ke aplikasi client Anda
   (v2rayNG, Nekoray, HTTP Injector, WireGuard, dan sejenisnya).

Untuk WireGuard: `menu` > `6) WireGuard` > `1) Tambah client + QR`,
lalu scan QR dari aplikasi WireGuard di HP.

## Peringatan keamanan

- **Jangan bagikan** private key, password, UUID, file
  `/root/akun-vps.txt`, config WireGuard, QR code, atau file backup
  ke siapa pun. Siapa pun yang memegangnya bisa memakai server Anda.
- **Jangan upload** akun/config/backup ke GitHub publik.
  Repo script ini boleh publik karena tidak berisi rahasia,
  tetapi file hasil install di VPS tidak boleh ikut terupload.
- Root hanya bisa login SSH memakai **kunci** setelah install
  (password root dimatikan untuk SSH). Pastikan kunci SSH Anda
  sudah terpasang sebelum keluar, atau buat akun SSH biasa lewat
  menu untuk login berikutnya.
- Ganti password akun awal `user1` dengan membuat akun baru lewat
  menu dan menghapus akun awal bila server dipakai orang lain.
- Perbarui sistem berkala: `apt-get update && apt-get upgrade`.
- Script ini untuk server milik sendiri. Tidak ada fitur bypass
  kuota/FUP/bug SNI operator di dalamnya.

## Sumber unduhan

Hanya dari sumber resmi: paket dari apt distro, Xray dari
github.com/XTLS/Xray-install (rilis resmi XTLS), Hysteria2 dari
github.com/apernet/hysteria, certbot dan wireguard dari apt.

## Kalau ada yang gagal

- Cek status: `menu` > `8) Status layanan`
- Cek log Xray: `cat /var/log/xray/error.log`
- Cek layanan tertentu: `systemctl status xray` (ganti nama layanan)
- SSL gagal: pastikan record A domain mengarah ke IP VPS dan
  port 80 tidak diblokir, lalu `menu` > `14) Ganti domain / SSL`
- Installer aman dijalankan ulang untuk perbaikan; akun lama
  dipertahankan.
