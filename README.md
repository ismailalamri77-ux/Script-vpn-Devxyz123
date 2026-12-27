# Script VPS Profesional

Script untuk memasang layanan VPN/tunnel di **VPS milik sendiri**:
SSH, Dropbear, SSH WebSocket, Xray (VMess, VLESS, Trojan lewat
WebSocket dan gRPC di port 443), Shadowsocks, WireGuard,
Hysteria2, UDPGW/BadVPN, dan SlowDNS opsional (iodine).
Dilengkapi Nginx + SSL Let's Encrypt, firewall UFW, fail2ban,
TCP BBR, dan menu bahasa Indonesia berwarna 3 kolom
bernomor [01]-[28] seperti script populer, lengkap dengan
status layanan ON/OFF di atas menu.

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

Upload `install.sh` dan `menu.sh` ke repo GitHub Anda,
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

Di atas menu tampil panel info server **.::. DEVXYZ123
TUNNELING .::.** berwarna dua kolom: System OS, Core System,
Server RAM, Uptime Server, Domain, IP VPS, ISP, City, Region,
Country, Date, Time (Asia/Makassar), Client devxyz123, Script
Status (Active), Exp Script Permanen / Tanpa Masa Aktif, dan
Version DevXYZ123 2026. Info ISP/kota/region/negara diambil
dari ip-api.com dan disimpan di cache `/etc/vps-pro/ipinfo.cache`
(diperbarui berkala) agar menu tidak lambat; bila layanan info
tidak terjangkau, panel tetap tampil dengan tanda strip.

Tampilan menu 3 kolom berwarna, status SSH, WS-ePro, NGINX,
XRAY, DROPBEAR, dan WIREGUARD dicek sungguhan dari sistem.
Ketik nomornya, contoh `1` atau `01`. Isi menu:

| No | Menu | Fungsi |
|---|---|---|
| 01 | MENU SSH VIP | Akun SSH, WireGuard + QR, Hysteria2 |
| 02 | MENU VMESS | Buat/hapus/lihat akun VMess |
| 03 | MENU VLESS | Buat/hapus/lihat akun VLESS |
| 04 | MENU TROJAN | Buat/hapus/lihat akun Trojan |
| 05 | MENU SHADOW | Buat/hapus/lihat akun Shadowsocks |
| 06 | MENU TRIAL | Akun trial 1 hari semua protokol |
| 07 | CEK RAM/CPU | RAM, CPU, disk, uptime, proses terbesar |
| 08 | DELL ALL EXP | Hapus semua akun expired |
| 09 | AUTO REBOOT | Reboot harian terjadwal, bisa dimatikan |
| 10 | MENU PORT | Lihat port, tambah port SSH, ganti port WS/WireGuard |
| 11 | SPEEDTEST | Tes kecepatan VPS |
| 12 | RUNNING CEK | Status semua layanan + ringkasan akun |
| 13 | CLEAR LOG | Bersihkan log Xray/Nginx/journal |
| 14 | STOP SERVICE | Hentikan layanan pilihan |
| 15 | BCKP/RSTR | Backup dan restore config |
| 16 | REBOOT VPS | Reboot mesin VPS |
| 17 | RESTART VPS | Restart semua layanan VPN, mesin tidak reboot |
| 18 | SET DOMAIN | Ganti domain + SSL Let's Encrypt |
| 19 | CERT SSL | Lihat dan perbarui sertifikat SSL |
| 20 | NAMESERVER NS | Atur SlowDNS (iodine) |
| 21 | CLEAR CACHE | Bersihkan cache RAM dan apt |
| 22 | CEK BANDWITH | Pemakaian bandwidth (vnstat) |
| 23 | UP SCRIPT | Update script dari repo GitHub Anda |
| 24 | MENU BOT VIP | Bot Telegram admin: /status /akun /info |
| 25 | CHANGE BANNER | Ganti banner login SSH |
| 26 | UPDATE KERNEL | Update kernel, reboot setelahnya |
| 27 | REALITY DOMAIN | VLESS Reality port 8443 + akun Reality |
| 28 | ZIVPN UDP | Pasang ZiVPN UDP + akun ZiVPN |

Akun expired juga dihapus otomatis tiap hari jam 00:05 lewat cron.
Aksi yang menghapus/menimpa selalu minta konfirmasi ketik `ya`.

Catatan menu khusus:

- **Reality [27]**: pilih 4 untuk mengatur domain tujuan
  (SNI, contoh `www.microsoft.com`) dan membuat kunci di VPS,
  lalu buat akun Reality. Di aplikasi client isi port 8443,
  flow `xtls-rprx-vision`, security reality, SNI, PublicKey,
  dan ShortId yang ditampilkan menu. PrivateKey hanya di VPS.
- **ZiVPN [28]**: pilih 4 untuk memasang dari rilis resmi
  proyeknya, `github.com/zahidbd2/udp-zivpn` rilis
  `udp-zivpn_1.4.9`. Server UDP 5667, port UDP 6000-19999
  diteruskan ke 5667. Aturan iptables bisa hilang setelah
  reboot; jalankan pilihan pasang lagi untuk memasangnya kembali.
  Akun ZiVPN berupa password untuk aplikasi ZiVPN menu UDP.
- **Bot Telegram [24]**: buat bot lewat @BotFather, lalu tempel
  tokennya di terminal VPS saat menu meminta. Token disimpan
  hanya di VPS (`/etc/vps-pro/bot.env`), jangan kirim token ke
  chat mana pun. Bot hanya melayani ID Telegram admin Anda.
- **HAProxy tidak dipasang**: port 443 sudah dipakai Nginx
  untuk Xray WS/gRPC dan Reality memakai 8443, jadi HAProxy
  di depan 443 berisiko merusak alur yang sudah jalan.
  Status di atas menu menampilkan WIREGUARD sebagai gantinya.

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
| SlowDNS (opsional) | 53/udp | Menu [20], butuh delegasi NS |
| VLESS Reality | 8443/tcp | Menu [27], SNI domain tujuan |
| ZiVPN UDP | 5667/udp | Menu [28], 6000-19999/udp diteruskan ke 5667 |

Path WebSocket: `/vmess`, `/vless`, `/trojan`, `/ssh-ws`.
ServiceName gRPC: `vmess-grpc`, `vless-grpc`, `trojan-grpc`.

## Cara membuat akun

1. Ketik `menu`.
2. Pilih jenis akun, misalnya `[02] MENU VMESS`.
3. Pilih `1) Buat akun`, isi nama dan masa aktif (hari).
   Untuk akun percobaan 1 hari pakai `[06] MENU TRIAL`.
4. Detail akun (address, port, UUID/password, path) ditampilkan.
   Masukkan detail itu ke aplikasi client Anda
   (v2rayNG, Nekoray, HTTP Injector, WireGuard, dan sejenisnya).

Untuk WireGuard: `menu` > `[01] MENU SSH VIP` > `4) WireGuard` > `1) Tambah client + QR`,
lalu scan QR dari aplikasi WireGuard di HP.

## Peringatan keamanan

- **Jangan bagikan** private key, password, UUID, file
  `/root/akun-vps.txt`, config WireGuard, QR code, atau file backup
  ke siapa pun. Siapa pun yang memegangnya bisa memakai server Anda.
- **Jangan upload** akun/config/backup ke GitHub publik.
  Repo script ini boleh publik karena tidak berisi rahasia,
  tetapi file hasil install di VPS tidak boleh ikut terupload.
- **Login password root aktif** setelah install, supaya Anda tetap
  bisa masuk dari HP tanpa kunci SSH. Password root **tidak diubah**
  oleh script ini. Wajib pakai password root yang kuat dan jangan
  dibagikan. Nanti bila sudah punya kunci SSH, matikan login
  password root dengan perintah:
  `sed -i 's/PermitRootLogin.*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config.d/99-vps-pro.conf`
  lalu `systemctl restart ssh`.
- Ganti password akun awal `user1` dengan membuat akun baru lewat
  menu dan menghapus akun awal bila server dipakai orang lain.
- Perbarui sistem berkala: `apt-get update && apt-get upgrade`.
- Script ini untuk server milik sendiri. Tidak ada fitur bypass
  kuota/FUP/bug SNI operator di dalamnya.

## Sumber unduhan

Hanya dari sumber resmi: paket dari apt distro, Xray dari
github.com/XTLS/Xray-install (rilis resmi XTLS), Hysteria2 dari
github.com/apernet/hysteria, ZiVPN UDP dari rilis resmi
github.com/zahidbd2/udp-zivpn (hanya bila Anda memilih menu
[28]), certbot dan wireguard dari apt.

## Kalau ada yang gagal

- Cek status: `menu` > `[12] RUNNING CEK`
- Cek log Xray: `cat /var/log/xray/error.log`
- Cek layanan tertentu: `systemctl status xray` (ganti nama layanan)
- SSL gagal: pastikan record A domain mengarah ke IP VPS dan
  port 80 tidak diblokir, lalu `menu` > `[18] SET DOMAIN`
- Installer aman dijalankan ulang untuk perbaikan; akun lama
  dipertahankan.

## Bebas install, tanpa masa aktif

Script ini bebas install di VPS mana pun tanpa masa aktif
per IP. Tidak ada daftar izin yang perlu dikelola; siapa pun
yang punya file script bisa langsung menjalankannya di VPS
miliknya sendiri.

Paket ini berisi 4 file: `install.sh`, `menu.sh`, `README.md`,
dan `PANDUAN.txt`. Yang diupload ke GitHub cukup `install.sh`
dan `menu.sh` (di root repo).

## Tidak bisa login setelah install

Tenang, password root **tidak diubah** oleh script ini. Login root
pakai password tetap bisa. Kalau tetap tidak bisa masuk, cek ini
satu per satu:

1. **Huruf besar/kecil**: password peka huruf besar dan kecil.
   Keyboard HP sering mengubah huruf pertama jadi huruf besar
   sendiri. Matikan kapital otomatis, lalu ketik ulang pelan-pelan.
2. **Username dan port**: username harus `root`, port SSH `22`.
   Hostname isi IP VPS Anda.
3. **Lupa password**: reset password root dari panel penyedia VPS
   Anda (menu reset password / rebuild). Password baru biasanya
   dikirim ke email atau tampil di panel.
4. **Login lewat console panel**: di panel penyedia VPS ada menu
   Console / VNC. Buka dari browser HP, login sebagai root di sana.
   Console ini tetap bisa dipakai walaupun SSH bermasalah.
5. **Terlanjur install versi lama** yang mematikan login password
   root: masuk lewat console panel sebagai root, lalu jalankan:

   ```bash
   sed -i 's/PermitRootLogin.*/PermitRootLogin yes/' /etc/ssh/sshd_config.d/99-vps-pro.conf
   systemctl restart ssh
   ```

   Setelah itu login root pakai password bisa lagi dari Termius
   atau Termux.
6. **Ganti password root** bila mau password baru: masuk lewat
   console panel sebagai root, ketik `passwd`, lalu isi password
   baru dua kali. Saat mengetik password, layar tidak menampilkan
   huruf apa pun, itu normal. Tekan Enter setelah selesai.

Akun SSH untuk pemakai biasa dibuat lewat perintah `menu`,
password-nya beda dengan password root. Ringkasan akun ada di
`/root/akun-vps.txt`.
