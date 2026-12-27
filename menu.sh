#!/usr/bin/env bash
# ============================================================
#  Script VPS Profesional - Menu
#  Ketik: menu
#  Kelola akun SSH, VMess, VLESS, Trojan, Shadowsocks,
#  WireGuard, Hysteria2, status layanan, backup/restore,
#  ganti domain/SSL, info server.
#  Aksi destruktif selalu minta konfirmasi ketik: ya
# ============================================================
set -uo pipefail

APP_DIR="/etc/vps-pro"
DB_FILE="$APP_DIR/users.db"
STATE_FILE="$APP_DIR/state.env"
AKUN_FILE="/root/akun-vps.txt"

# ---------- Masa aktif per IP (untuk penjual) ----------
# Daftar izin pembeli, dibaca script setiap install dan buka menu.
IZIN_URL="https://raw.githubusercontent.com/ismailalamri77-ux/Script-vpn-Devxyz123/main/izin.txt"
# GANTI dengan kontak Anda sendiri, ditampilkan saat masa aktif habis.
KONTAK="https://t.me/USERNAME_TELEGRAM_KAMU"
# Isi IP VPS Anda sendiri agar selalu lolos tanpa masa aktif.
# Contoh: IZIN_OWNER_IP="103.123.45.67"  (kosongkan bila tidak dipakai)
IZIN_OWNER_IP=""
IZIN_CACHE="/etc/vps-pro/izin.cache"

[[ $EUID -eq 0 ]] || { echo "Menu harus dijalankan sebagai root."; exit 1; }
mkdir -p "$APP_DIR"; touch "$DB_FILE"
# shellcheck disable=SC1090
[[ -f "$STATE_FILE" ]] && . "$STATE_FILE" || true
DOMAIN="${SAVED_DOMAIN:-}"
PUBLIC_IP="${SAVED_IP:-$(curl -fsS4 --max-time 8 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')}"
HOST_SHOW="${DOMAIN:-$PUBLIC_IP}"

# --- Cek masa aktif per IP: mulai ---
# Daftar izin dibaca dari izin.txt di repo GitHub penjual.
# Format satu baris per pembeli: IP_VPS TANGGAL_HABIS NAMA
# Contoh: 103.123.45.67 2027-01-27 Budi
# Baris diawali tanda # adalah komentar dan tidak dibaca.
fetch_url() { # url -> isi di stdout, gagal bila tidak terjangkau
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --max-time 10 "$1" 2>/dev/null
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- --timeout=10 --tries=1 "$1" 2>/dev/null
  else
    return 1
  fi
}
izin_ditolak() { # alasan ip tanggal_habis(boleh kosong)
  echo "============================================================"
  echo "  MASA AKTIF SCRIPT $1"
  echo "  IP VPS Anda   : $2"
  [[ -n "${3:-}" ]] && echo "  Aktif sampai  : $3"
  echo "  Untuk daftar / perpanjang masa aktif, hubungi penjual:"
  echo "  $KONTAK"
  echo "  Sebutkan IP VPS di atas saat menghubungi penjual."
  echo "============================================================"
  exit 1
}
izin_lolos() { # nama tanggal_habis keterangan
  local sisa=""
  if sisa_hari="$(date -d "$2" +%s 2>/dev/null)" && hari_ini_s="$(date -d "$(date +%F)" +%s 2>/dev/null)"; then
    sisa=" (sisa $(( (sisa_hari - hari_ini_s) / 86400 )) hari)"
  fi
  echo "[OK] Masa aktif script: $1, aktif sampai $2$sisa$3"
}
cek_izin() {
  local ip data baris_ip baris_tanggal baris_nama
  local izin_tanggal="" izin_nama="" hari_ini
  hari_ini="$(date +%F)"
  ip="$(fetch_url "https://api.ipify.org" | tr -d '[:space:]')"
  [[ -z "$ip" ]] && ip="${PUBLIC_IP:-$(hostname -I 2>/dev/null | awk '{print $1}')}"
  if [[ -z "$ip" ]]; then
    echo "[PERINGATAN] IP publik VPS tidak terdeteksi, cek masa aktif dilewati."
    return 0
  fi
  PUBLIC_IP="$ip"
  # Jalan pemilik: IP VPS penjual sendiri selalu lolos.
  if [[ -n "$IZIN_OWNER_IP" && "$ip" == "$IZIN_OWNER_IP" ]]; then
    echo "[OK] IP pemilik terdeteksi ($ip), masa aktif tidak dibatasi."
    return 0
  fi
  if data="$(fetch_url "$IZIN_URL")" && [[ -n "$data" ]]; then
    while read -r baris_ip baris_tanggal baris_nama; do
      [[ -z "${baris_ip:-}" || "$baris_ip" == \#* ]] && continue
      if [[ "$baris_ip" == "$ip" ]]; then
        izin_tanggal="$baris_tanggal"
        izin_nama="${baris_nama:-Pembeli}"
        break
      fi
    done <<<"$data"
    if [[ -z "$izin_tanggal" ]]; then
      rm -f "$IZIN_CACHE"
      izin_ditolak "BELUM TERDAFTAR" "$ip" ""
    fi
    if [[ ! "$izin_tanggal" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || [[ "$hari_ini" > "$izin_tanggal" ]]; then
      rm -f "$IZIN_CACHE"
      izin_ditolak "SUDAH HABIS" "$ip" "$izin_tanggal"
    fi
    # Simpan cache agar gangguan GitHub sesaat tidak mengunci pembeli aktif.
    mkdir -p "$(dirname "$IZIN_CACHE")" 2>/dev/null || true
    printf '%s %s %s\n' "$ip" "$izin_tanggal" "$izin_nama" >"$IZIN_CACHE" 2>/dev/null || true
    chmod 600 "$IZIN_CACHE" 2>/dev/null || true
    izin_lolos "$izin_nama" "$izin_tanggal" ""
    return 0
  fi
  # Daftar izin tidak terjangkau: pakai cache lokal yang masih berlaku.
  echo "[PERINGATAN] Daftar izin tidak bisa diunduh (jaringan/GitHub gangguan)."
  if [[ -r "$IZIN_CACHE" ]]; then
    read -r baris_ip baris_tanggal baris_nama <"$IZIN_CACHE" || true
    if [[ "${baris_ip:-}" == "$ip" && "${baris_tanggal:-}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ && ! "$hari_ini" > "$baris_tanggal" ]]; then
      izin_lolos "${baris_nama:-Pembeli}" "$baris_tanggal" " [dari cache lokal]"
      return 0
    fi
  fi
  izin_ditolak "TIDAK BISA DIPERIKSA" "$ip" ""
}
# --- Cek masa aktif per IP: selesai ---
cek_izin

pause() { read -rp "Tekan Enter untuk kembali ke menu..." _; }
confirm() {
  local ans
  read -rp "$1 Ketik ya untuk lanjut: " ans
  [[ "$ans" == "ya" ]]
}
rand_pass() { tr -dc 'A-Za-z0-9' </dev/urandom | head -c 16; echo; }
new_uuid()  { cat /proc/sys/kernel/random/uuid; }
valid_name() { [[ "$1" =~ ^[a-zA-Z0-9_-]{3,32}$ ]]; }
ask_days() {
  local d
  read -rp "Masa aktif (hari) [30]: " d
  d="${d:-30}"
  [[ "$d" =~ ^[0-9]+$ ]] && (( d >= 1 && d <= 3650 )) || { echo "Hari tidak valid."; return 1; }
  echo "$d"
}
regen_xray() {
  if [[ -x /usr/local/bin/vps-pro-xray.py ]]; then
    python3 /usr/local/bin/vps-pro-xray.py >/dev/null && systemctl restart xray \
      && echo "Xray diperbarui dan direstart." \
      || echo "PERINGATAN: Xray gagal restart, cek: systemctl status xray"
  else
    echo "Helper Xray tidak ditemukan. Jalankan ulang install.sh."
  fi
}
db_add() { # protokol nama kredensial hari
  local exp; exp="$(date -d "+$4 days" +%F)"
  if awk -F'|' -v p="$1" -v n="$2" '$1==p && $2==n {f=1} END{exit !f}' "$DB_FILE"; then
    echo "Akun $1 bernama $2 sudah ada."; return 1
  fi
  echo "$1|$2|$3|$exp" >>"$DB_FILE"
  echo "Akun $1 '$2' dibuat, aktif sampai $exp."
}
db_del() { # protokol nama
  local tmp; tmp="$(mktemp)"
  awk -F'|' -v p="$1" -v n="$2" '!($1==p && $2==n)' "$DB_FILE" >"$tmp" && mv "$tmp" "$DB_FILE"
  chmod 600 "$DB_FILE"
}
db_list() { # protokol
  echo "--- Daftar akun $1 ---"
  awk -F'|' -v p="$1" '$1==p {printf "%-20s kredensial: %s  exp: %s\n", $2, $3, $4}' "$DB_FILE"
  awk -F'|' -v p="$1" '$1==p {c++} END{if(!c) print "(belum ada akun)"}' "$DB_FILE"
}

# ---------- SSH ----------
ssh_create() {
  local user pass days exp
  read -rp "Username SSH baru: " user
  valid_name "$user" || { echo "Username harus 3-32 huruf/angka/_/-."; return; }
  id "$user" >/dev/null 2>&1 && { echo "User $user sudah ada di sistem."; return; }
  read -rp "Password (kosongkan = dibuat acak): " pass
  [[ -z "$pass" ]] && pass="$(rand_pass)"
  days="$(ask_days)" || return
  exp="$(date -d "+$days days" +%F)"
  useradd -m -s /bin/bash -e "$exp" "$user" || { echo "Gagal membuat user."; return; }
  echo "$user:$pass" | chpasswd || { echo "Gagal mengatur password."; return; }
  echo
  echo "=== Akun SSH berhasil dibuat ==="
  echo "Host     : $HOST_SHOW"
  echo "Port SSH : 22 | Dropbear: 109, 143 | SSH-WS: 8080 / wss://$HOST_SHOW/ssh-ws"
  echo "Username : $user"
  echo "Password : $pass"
  echo "Aktif s/d: $exp"
  echo "UDPGW    : 127.0.0.1:7300"
  echo "Simpan password ini, tidak ditampilkan lagi."
}
ssh_delete() {
  local user
  read -rp "Username SSH yang dihapus: " user
  id "$user" >/dev/null 2>&1 || { echo "User $user tidak ada."; return; }
  [[ "$user" == "root" ]] && { echo "Root tidak boleh dihapus."; return; }
  confirm "Hapus user SSH $user beserta folder home-nya?" || { echo "Dibatalkan."; return; }
  userdel -r "$user" 2>/dev/null || userdel "$user"
  echo "User $user dihapus."
}
ssh_list() {
  echo "--- Akun SSH (user biasa, UID >= 1000) ---"
  awk -F: '$3>=1000 && $3<60000 {print $1}' /etc/passwd | while read -r u; do
    exp="$(chage -l "$u" 2>/dev/null | awk -F': ' '/Account expires/ {print $2}')"
    echo "$u  exp: ${exp:-tidak diketahui}"
  done
}
menu_ssh() {
  echo "1) Buat akun SSH"; echo "2) Hapus akun SSH"; echo "3) Lihat akun SSH"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in 1) ssh_create;; 2) ssh_delete;; 3) ssh_list;; 0) return;; *) echo "Pilihan tidak ada.";; esac
}

# ---------- Xray: VMess/VLESS/Trojan/Shadowsocks ----------
xray_create() { # protokol
  local proto="$1" name cred days
  read -rp "Nama akun $proto: " name
  valid_name "$name" || { echo "Nama harus 3-32 huruf/angka/_/-."; return; }
  days="$(ask_days)" || return
  case "$proto" in
    vmess|vless) cred="$(new_uuid)" ;;
    *) cred="$(rand_pass)" ;;
  esac
  db_add "$proto" "$name" "$cred" "$days" || return
  regen_xray
  echo
  echo "=== Detail akun $proto '$name' ==="
  echo "Address : $HOST_SHOW"
  case "$proto" in
    vmess)
      echo "Port 443, UUID: $cred"
      echo "WS: path /vmess, TLS ya | gRPC: serviceName vmess-grpc, TLS ya" ;;
    vless)
      echo "Port 443, UUID: $cred"
      echo "WS: path /vless, TLS ya | gRPC: serviceName vless-grpc, TLS ya" ;;
    trojan)
      echo "Port 443, Password: $cred"
      echo "WS: path /trojan, TLS ya | gRPC: serviceName trojan-grpc, TLS ya" ;;
    shadowsocks)
      local idx; idx="$(awk -F'|' '$1=="shadowsocks" {c++} END{print c-1}' "$DB_FILE")"
      echo "Port: $((8388 + idx)), Method: aes-256-gcm, Password: $cred" ;;
  esac
}
xray_delete() { # protokol
  local proto="$1" name
  db_list "$proto"
  read -rp "Nama akun $proto yang dihapus: " name
  awk -F'|' -v p="$proto" -v n="$name" '$1==p && $2==n {f=1} END{exit !f}' "$DB_FILE" \
    || { echo "Akun tidak ditemukan."; return; }
  confirm "Hapus akun $proto '$name'?" || { echo "Dibatalkan."; return; }
  db_del "$proto" "$name"
  regen_xray
  echo "Akun $proto '$name' dihapus."
}
menu_xray() { # protokol judul
  echo "=== $2 ==="
  echo "1) Buat akun"; echo "2) Hapus akun"; echo "3) Lihat akun"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1) xray_create "$1";; 2) xray_delete "$1";; 3) db_list "$1";;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- WireGuard ----------
wg_next_ip() {
  local used n
  used="$(grep -oE '10\.8\.0\.[0-9]+' /etc/wireguard/wg0.conf 2>/dev/null | sort -u)"
  for n in $(seq 2 250); do
    grep -qx "10.8.0.$n" <<<"$used" || { echo "10.8.0.$n"; return; }
  done
  echo ""
}
wg_create() {
  local name ip priv pub server_pub file
  read -rp "Nama client WireGuard: " name
  valid_name "$name" || { echo "Nama harus 3-32 huruf/angka/_/-."; return; }
  file="$APP_DIR/wg-$name.conf"
  [[ -f "$file" ]] && { echo "Client $name sudah ada: $file"; return; }
  [[ -f /etc/wireguard/wg0.conf ]] || { echo "WireGuard belum terpasang. Jalankan install.sh."; return; }
  ip="$(wg_next_ip)"
  [[ -n "$ip" ]] || { echo "Alamat IP WireGuard habis."; return; }
  umask 077
  priv="$(wg genkey)"; pub="$(echo "$priv" | wg pubkey)"
  server_pub="$(cat /etc/wireguard/server_public.key)"
  cat >>/etc/wireguard/wg0.conf <<EOF

# $name
[Peer]
PublicKey = $pub
AllowedIPs = $ip/32
EOF
  cat >"$file" <<EOF
[Interface]
PrivateKey = $priv
Address = $ip/32
DNS = 1.1.1.1

[Peer]
PublicKey = $server_pub
Endpoint = $HOST_SHOW:51820
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
EOF
  chmod 600 "$file"
  systemctl restart wg-quick@wg0 && echo "WireGuard direstart." \
    || echo "PERINGATAN: WireGuard gagal restart, cek systemctl status wg-quick@wg0"
  echo "Config client: $file"
  echo "--- QR code (scan dari aplikasi WireGuard di HP) ---"
  qrencode -t ansiutf8 <"$file" 2>/dev/null || cat "$file"
  echo "JANGAN bagikan config/QR ini, isinya private key Anda."
}
wg_delete() {
  local name file pub tmp
  ls "$APP_DIR"/wg-*.conf 2>/dev/null || { echo "Belum ada client."; return; }
  read -rp "Nama client yang dihapus (tanpa wg- dan .conf): " name
  file="$APP_DIR/wg-$name.conf"
  [[ -f "$file" ]] || { echo "Client $name tidak ditemukan."; return; }
  confirm "Hapus client WireGuard $name? Client itu tidak bisa konek lagi." || { echo "Dibatalkan."; return; }
  pub="$(awk -F'= ' '/^PublicKey/ {print $2}' "$file" | head -1)"
  # PublicKey di file client adalah kunci server; kunci client dicari dari
  # blok peer berlabel nama di wg0.conf, jadi hapus blok itu langsung.
  tmp="$(mktemp)"
  awk -v label="# $name" '
    $0==label {skip=1; next}
    skip && /^\[Peer\]/ {next}
    skip && /^PublicKey|^AllowedIPs/ {next}
    skip && /^$/ {skip=0; next}
    {skip=0; print}' /etc/wireguard/wg0.conf >"$tmp" && mv "$tmp" /etc/wireguard/wg0.conf
  chmod 600 /etc/wireguard/wg0.conf
  rm -f "$file"
  systemctl restart wg-quick@wg0 || echo "PERINGATAN: WireGuard gagal restart."
  echo "Client $name dihapus."
}
wg_qr() {
  local name file
  ls "$APP_DIR"/wg-*.conf 2>/dev/null || { echo "Belum ada client."; return; }
  read -rp "Nama client (tanpa wg- dan .conf): " name
  file="$APP_DIR/wg-$name.conf"
  [[ -f "$file" ]] || { echo "Client tidak ditemukan."; return; }
  qrencode -t ansiutf8 <"$file" 2>/dev/null || cat "$file"
}
menu_wireguard() {
  echo "=== WireGuard (51820/udp) ==="
  echo "1) Tambah client + QR"; echo "2) Hapus client"; echo "3) Lihat QR client"
  echo "4) Lihat daftar client"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1) wg_create;; 2) wg_delete;; 3) wg_qr;;
    4) ls -1 "$APP_DIR"/wg-*.conf 2>/dev/null || echo "(belum ada client)";;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- Hysteria2 ----------
menu_hysteria() {
  local pass_file="$APP_DIR/hysteria-password.txt" pass
  echo "=== Hysteria2 (443/udp) ==="
  echo "1) Lihat password"; echo "2) Ganti password (acak baru)"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1)
      [[ -f "$pass_file" ]] && echo "Address: $HOST_SHOW  Port: 443/udp  Password: $(cat "$pass_file")" \
        || echo "Hysteria2 belum terpasang." ;;
    2)
      confirm "Ganti password Hysteria2? Client lama harus memakai password baru." || { echo "Dibatalkan."; return; }
      pass="$(rand_pass)"; echo "$pass" >"$pass_file"; chmod 600 "$pass_file"
      sed -i "s/^  password:.*/  password: \"$pass\"/" /etc/hysteria/config.yaml 2>/dev/null || true
      systemctl restart hysteria-server && echo "Password baru: $pass" \
        || echo "PERINGATAN: Hysteria2 gagal restart, cek systemctl status hysteria-server" ;;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- Status, restart, port ----------
SERVICES=(ssh dropbear ws-ssh nginx xray wg-quick@wg0 hysteria-server badvpn-udpgw fail2ban)
status_layanan() {
  echo "--- Status layanan ---"
  for s in "${SERVICES[@]}"; do
    printf "%-18s %s\n" "$s" "$(systemctl is-active "$s" 2>/dev/null || echo tidak-ada)"
  done
  systemctl is-active slowdns-iodine >/dev/null 2>&1 && \
    printf "%-18s %s\n" "slowdns-iodine" "$(systemctl is-active slowdns-iodine)"
}
restart_layanan() {
  echo "Layanan: ${SERVICES[*]}"
  read -rp "Nama layanan yang direstart (atau 'semua'): " s
  if [[ "$s" == "semua" ]]; then
    confirm "Restart semua layanan? Koneksi client akan terputus sebentar." || { echo "Dibatalkan."; return; }
    for x in "${SERVICES[@]}"; do systemctl restart "$x" 2>/dev/null && echo "$x direstart" || echo "$x gagal/tidak ada"; done
  else
    systemctl restart "$s" && echo "$s direstart." || echo "Gagal restart $s, cek: systemctl status $s"
  fi
}
cek_port() {
  echo "--- Port yang mendengarkan (listen) ---"
  ss -lntup 2>/dev/null | head -60 || netstat -lntup 2>/dev/null | head -60
}

# ---------- Backup / restore ----------
backup_config() {
  local out="/root/backup-vps-pro-$(date +%F-%H%M).tar.gz"
  tar -czf "$out" --ignore-failed-read \
    /etc/vps-pro /etc/wireguard /usr/local/etc/xray \
    /etc/nginx/sites-available/vps-pro /etc/hysteria "$AKUN_FILE" 2>/dev/null
  chmod 600 "$out"
  echo "Backup tersimpan: $out"
  echo "PERINGATAN: backup berisi private key dan password."
  echo "Simpan di tempat aman, jangan upload ke GitHub publik."
}
restore_config() {
  local file
  ls -1 /root/backup-vps-pro-*.tar.gz 2>/dev/null || { echo "Tidak ada file backup di /root."; return; }
  read -rp "Path file backup yang dipakai: " file
  [[ -f "$file" ]] || { echo "File tidak ditemukan."; return; }
  confirm "Restore dari $file akan menimpa config sekarang. Lanjut?" || { echo "Dibatalkan."; return; }
  tar -xzf "$file" -C / || { echo "Restore gagal."; return; }
  regen_xray
  systemctl restart nginx wg-quick@wg0 hysteria-server 2>/dev/null || true
  echo "Restore selesai. Cek menu > Status layanan."
}

# ---------- Update script ----------
update_script() {
  echo "Update script mengambil install.sh dan menu.sh terbaru dari GitHub Anda."
  read -rp "URL raw folder repo (contoh https://raw.githubusercontent.com/USERNAME/REPO/main): " base
  [[ "$base" == https://raw.githubusercontent.com/* ]] || { echo "URL harus diawali https://raw.githubusercontent.com/"; return; }
  confirm "Unduh dan pasang menu.sh terbaru dari $base?" || { echo "Dibatalkan."; return; }
  local tmp; tmp="$(mktemp -d)"
  if curl -fsSL "$base/menu.sh" -o "$tmp/menu.sh" && bash -n "$tmp/menu.sh"; then
    install -m 755 "$tmp/menu.sh" /usr/local/bin/menu
    echo "menu.sh diperbarui. Keluar dari menu lalu ketik menu lagi."
  else
    echo "Gagal mengunduh/memverifikasi menu.sh. Menu lama tidak diubah."
  fi
  if curl -fsSL "$base/install.sh" -o "$tmp/install.sh" && bash -n "$tmp/install.sh"; then
    install -m 755 "$tmp/install.sh" /root/install.sh
    echo "install.sh terbaru disimpan di /root/install.sh (belum dijalankan)."
    echo "Jalankan manual bila perlu: bash /root/install.sh"
  fi
  rm -rf "$tmp"
}

# ---------- Ganti domain / SSL ----------
ganti_domain() {
  local new_domain email
  echo "Domain sekarang: ${DOMAIN:-(tidak ada)}  IP VPS: $PUBLIC_IP"
  echo "Arahkan record A domain baru ke $PUBLIC_IP sebelum lanjut."
  read -rp "Domain baru: " new_domain
  [[ "$new_domain" =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] || { echo "Format domain tidak valid."; return; }
  read -rp "Email Let's Encrypt: " email
  [[ "$email" == *"@"* ]] || { echo "Email tidak valid."; return; }
  confirm "Ganti domain ke $new_domain dan buat SSL baru?" || { echo "Dibatalkan."; return; }
  command -v certbot >/dev/null 2>&1 || apt-get install -y certbot python3-certbot-nginx
  systemctl stop nginx 2>/dev/null || true
  if certbot certonly --standalone --non-interactive --agree-tos -m "$email" -d "$new_domain"; then
    local cert="/etc/letsencrypt/live/$new_domain/fullchain.pem"
    local key="/etc/letsencrypt/live/$new_domain/privkey.pem"
    sed -i "s|server_name .*;|server_name $new_domain;|g" /etc/nginx/sites-available/vps-pro
    sed -i "s|ssl_certificate .*;|ssl_certificate $cert;|" /etc/nginx/sites-available/vps-pro
    sed -i "s|ssl_certificate_key .*;|ssl_certificate_key $key;|" /etc/nginx/sites-available/vps-pro
    if [[ -f /etc/hysteria/config.yaml ]]; then
      sed -i "s|^  cert:.*|  cert: $cert|" /etc/hysteria/config.yaml
      sed -i "s|^  key:.*|  key: $key|" /etc/hysteria/config.yaml
      setfacl -m u:hysteria:rx "/etc/letsencrypt/live/$new_domain" "/etc/letsencrypt/archive/$new_domain" 2>/dev/null || true
    fi
    # Perbarui state
    grep -vE '^SAVED_(DOMAIN|EMAIL|CERT|KEY|SSL_MODE)=' "$STATE_FILE" >"$STATE_FILE.tmp" 2>/dev/null || true
    mv "$STATE_FILE.tmp" "$STATE_FILE" 2>/dev/null || true
    {
      echo "SAVED_DOMAIN=\"$new_domain\""
      echo "SAVED_EMAIL=\"$email\""
      echo "SAVED_CERT=\"$cert\""
      echo "SAVED_KEY=\"$key\""
      echo "SAVED_SSL_MODE=\"letsencrypt\""
    } >>"$STATE_FILE"
    chmod 600 "$STATE_FILE"
    nginx -t && systemctl restart nginx && echo "Nginx memakai domain $new_domain."
    systemctl restart hysteria-server 2>/dev/null || true
    echo "Domain diganti ke $new_domain. Client lama ganti Address ke domain baru."
    echo "Config WireGuard lama tetap jalan, endpoint boleh diganti ke $new_domain:51820."
  else
    systemctl start nginx 2>/dev/null || true
    echo "Let's Encrypt gagal. Pastikan record A $new_domain mengarah ke $PUBLIC_IP,"
    echo "port 80 bebas, lalu coba lagi."
  fi
}

# ---------- Info server & speedtest ----------
info_server() {
  echo "--- Info server ---"
  echo "Hostname : $(hostname)"
  echo "IP publik: $PUBLIC_IP"
  echo "Domain   : ${DOMAIN:-(tidak ada)}"
  echo "OS       : $(. /etc/os-release; echo "$PRETTY_NAME")"
  echo "Kernel   : $(uname -r)"
  echo "Uptime   : $(uptime -p 2>/dev/null || uptime)"
  echo "CPU      : $(nproc) core"
  free -h | awk 'NR==1 || NR==2 {print}'
  df -h / | awk 'NR==1 || NR==2 {print}'
  echo "BBR      : $(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)"
  echo "Timezone : $(timedatectl show -p Timezone --value 2>/dev/null || date +%Z)"
}
speedtest_server() {
  if command -v speedtest-cli >/dev/null 2>&1; then
    echo "Menjalankan speedtest-cli (bisa 1 menit)..."
    speedtest-cli --simple || echo "Speedtest gagal, cek koneksi VPS."
  elif command -v speedtest >/dev/null 2>&1; then
    speedtest || echo "Speedtest gagal."
  else
    echo "speedtest-cli tidak terpasang. Pasang: apt-get install -y speedtest-cli"
  fi
}

# ---------- Menu utama ----------
while true; do
  clear 2>/dev/null || true
  echo "============================================================"
  echo "  MENU VPS PROFESIONAL"
  echo "  Host: $HOST_SHOW   IP: $PUBLIC_IP"
  echo "============================================================"
  echo "  1) Akun SSH"
  echo "  2) Akun VMess (WS/gRPC 443)"
  echo "  3) Akun VLESS (WS/gRPC 443)"
  echo "  4) Akun Trojan (WS/gRPC 443)"
  echo "  5) Akun Shadowsocks"
  echo "  6) WireGuard (tambah client + QR)"
  echo "  7) Hysteria2"
  echo "  8) Status layanan"
  echo "  9) Restart layanan"
  echo " 10) Cek port"
  echo " 11) Backup config"
  echo " 12) Restore config"
  echo " 13) Update script"
  echo " 14) Ganti domain / SSL"
  echo " 15) Info server"
  echo " 16) Speedtest"
  echo " 17) Lihat ringkasan akun (/root/akun-vps.txt)"
  echo "  0) Keluar"
  echo "------------------------------------------------------------"
  read -rp "Pilih menu: " choice
  case "$choice" in
    1) menu_ssh ;;
    2) menu_xray vmess "VMess" ;;
    3) menu_xray vless "VLESS" ;;
    4) menu_xray trojan "Trojan" ;;
    5) menu_xray shadowsocks "Shadowsocks" ;;
    6) menu_wireguard ;;
    7) menu_hysteria ;;
    8) status_layanan ;;
    9) restart_layanan ;;
    10) cek_port ;;
    11) backup_config ;;
    12) restore_config ;;
    13) update_script ;;
    14) ganti_domain ;;
    15) info_server ;;
    16) speedtest_server ;;
    17) cat "$AKUN_FILE" 2>/dev/null || echo "File ringkasan belum ada. Jalankan install.sh." ;;
    0) echo "Sampai jumpa."; exit 0 ;;
    *) echo "Pilihan tidak ada." ;;
  esac
  pause
done
