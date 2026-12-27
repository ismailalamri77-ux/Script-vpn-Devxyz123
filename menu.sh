#!/usr/bin/env bash
# ============================================================
#  Script VPS Profesional - Menu DevXYZ123
#  Ketik: menu
#  Tampilan 3 kolom bernomor [01]-[28], berwarna, teratur.
#  Semua menu bekerja sungguhan, tidak ada menu palsu.
#  Aksi destruktif selalu minta konfirmasi ketik: ya
#  Bebas dipakai di VPS mana pun, tanpa masa aktif.
# ============================================================
set -uo pipefail

APP_DIR="/etc/vps-pro"
DB_FILE="$APP_DIR/users.db"
STATE_FILE="$APP_DIR/state.env"
AKUN_FILE="/root/akun-vps.txt"
REALITY_ENV="$APP_DIR/reality.env"
ZIVPN_DIR="/etc/zivpn"
BOT_ENV="$APP_DIR/bot.env"
REPO_RAW_DEFAULT="https://raw.githubusercontent.com/ismailalamri77-ux/Script-vpn-Devxyz123/main"

[[ $EUID -eq 0 ]] || { echo "Menu harus dijalankan sebagai root."; exit 1; }
mkdir -p "$APP_DIR"; touch "$DB_FILE"; chmod 600 "$DB_FILE" 2>/dev/null || true
# shellcheck disable=SC1090
[[ -f "$STATE_FILE" ]] && . "$STATE_FILE" || true
DOMAIN="${SAVED_DOMAIN:-}"
PUBLIC_IP="${SAVED_IP:-$(curl -fsS4 --max-time 8 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')}"
HOST_SHOW="${DOMAIN:-$PUBLIC_IP}"

# ---------- Warna ----------
if [[ -t 1 && "${TERM:-}" != "dumb" && -z "${NO_COLOR:-}" ]]; then
  C_RESET=$'\e[0m'; C_CYAN=$'\e[1;36m'; C_BLUE=$'\e[1;34m'
  C_GREEN=$'\e[1;32m'; C_RED=$'\e[1;31m'; C_YELLOW=$'\e[1;33m'
  C_WHITE=$'\e[1;37m'; C_MAGENTA=$'\e[1;35m'; C_DIM=$'\e[2m'
  C_BG_RED=$'\e[1;37;41m'
else
  C_RESET=""; C_CYAN=""; C_BLUE=""; C_GREEN=""; C_RED=""
  C_YELLOW=""; C_WHITE=""; C_MAGENTA=""; C_DIM=""; C_BG_RED=""
fi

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
svc_on() { systemctl is-active --quiet "$1" >/dev/null 2>&1; }
svc_label() { # nama tampilan nama-service
  if svc_on "$2"; then
    printf '%s%-12s%s : %sON%s' "$C_CYAN" "$1" "$C_RESET" "$C_GREEN" "$C_RESET"
  else
    printf '%s%-12s%s : %sOFF%s' "$C_CYAN" "$1" "$C_RESET" "$C_RED" "$C_RESET"
  fi
}

# ---------- Helper config Xray (termasuk Reality) ----------
# Ditulis ulang oleh menu supaya update menu.sh saja cukup,
# tanpa harus menjalankan ulang install.sh.
write_xray_helper() {
  cat >/usr/local/bin/vps-pro-xray.py <<'PYEOF'
#!/usr/bin/env python3
"""Buat config Xray dari /etc/vps-pro/users.db (+ Reality bila diatur)."""
import json, os

DB = "/etc/vps-pro/users.db"
OUT = "/usr/local/etc/xray/config.json"
REALITY_ENV = "/etc/vps-pro/reality.env"

def load():
    users = {"vmess": [], "vless": [], "trojan": [],
             "shadowsocks": [], "reality": []}
    if os.path.exists(DB):
        for line in open(DB):
            parts = line.strip().split("|")
            if len(parts) == 4 and parts[0] in users:
                users[parts[0]].append((parts[1], parts[2]))
    return users

def load_env(path):
    env = {}
    if os.path.exists(path):
        for line in open(path):
            line = line.strip()
            if "=" in line and not line.startswith("#"):
                k, v = line.split("=", 1)
                env[k.strip()] = v.strip().strip('"')
    return env

def ws_inbound(tag, port, protocol, clients, path):
    return {"tag": tag, "listen": "127.0.0.1", "port": port,
            "protocol": protocol, "settings": {"clients": clients},
            "streamSettings": {"network": "ws", "wsSettings": {"path": path}}}

def grpc_inbound(tag, port, protocol, clients, service):
    return {"tag": tag, "listen": "127.0.0.1", "port": port,
            "protocol": protocol, "settings": {"clients": clients},
            "streamSettings": {"network": "grpc",
                               "grpcSettings": {"serviceName": service}}}

def main():
    u = load()
    vmess = [{"id": c, "alterId": 0, "email": n} for n, c in u["vmess"]]
    vless = [{"id": c, "email": n} for n, c in u["vless"]]
    trojan = [{"password": c, "email": n} for n, c in u["trojan"]]
    inbounds = [
        ws_inbound("vmess-ws", 10001, "vmess", vmess, "/vmess"),
        ws_inbound("vless-ws", 10002, "vless", vless, "/vless"),
        ws_inbound("trojan-ws", 10003, "trojan", trojan, "/trojan"),
        grpc_inbound("vmess-grpc", 10004, "vmess", vmess, "vmess-grpc"),
        grpc_inbound("vless-grpc", 10005, "vless", vless, "vless-grpc"),
        grpc_inbound("trojan-grpc", 10006, "trojan", trojan, "trojan-grpc"),
    ]
    for i, (name, pw) in enumerate(u["shadowsocks"]):
        inbounds.append({
            "tag": f"ss-{name}", "port": 8388 + i, "protocol": "shadowsocks",
            "settings": {"method": "aes-256-gcm", "password": pw,
                         "network": "tcp,udp"}})
    # VLESS Reality (menu 27): hanya bila kunci sudah dibuat di VPS.
    r = load_env(REALITY_ENV)
    if r.get("REALITY_PRIVATE") and r.get("REALITY_DEST"):
        clients = [{"id": c, "flow": "xtls-rprx-vision", "email": n}
                   for n, c in u["reality"]]
        inbounds.append({
            "tag": "vless-reality", "port": int(r.get("REALITY_PORT", "8443")),
            "protocol": "vless",
            "settings": {"clients": clients, "decryption": "none"},
            "streamSettings": {
                "network": "tcp", "security": "reality",
                "realitySettings": {
                    "show": False,
                    "dest": r["REALITY_DEST"] + ":443",
                    "xver": 0,
                    "serverNames": [r["REALITY_DEST"]],
                    "privateKey": r["REALITY_PRIVATE"],
                    "shortIds": [r.get("REALITY_SHORTID", "")],
                }}})
    cfg = {
        "log": {"access": "/var/log/xray/access.log",
                "error": "/var/log/xray/error.log", "loglevel": "warning"},
        "inbounds": inbounds,
        "outbounds": [{"protocol": "freedom", "tag": "direct"},
                      {"protocol": "blackhole", "tag": "blocked"}],
        "routing": {"rules": [
            {"type": "field", "ip": ["geoip:private"],
             "outboundTag": "blocked"}]},
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w") as f:
        json.dump(cfg, f, indent=2)
    print("config Xray ditulis ke", OUT)

if __name__ == "__main__":
    main()
PYEOF
  chmod +x /usr/local/bin/vps-pro-xray.py
}
regen_xray() {
  write_xray_helper
  if python3 /usr/local/bin/vps-pro-xray.py >/dev/null 2>&1 \
     && systemctl restart xray 2>/dev/null; then
    echo "Xray diperbarui dan direstart."
  else
    echo "PERINGATAN: Xray gagal restart, cek: systemctl status xray"
  fi
}

# ---------- Database akun ----------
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
db_exists() { awk -F'|' -v p="$1" -v n="$2" '$1==p && $2==n {f=1} END{exit !f}' "$DB_FILE"; }

# ---------- ZiVPN: config dari database ----------
zivpn_regen() {
  [[ -d "$ZIVPN_DIR" ]] || return 0
  local passwords
  passwords="$(awk -F'|' '$1=="zivpn" {printf "%s\"%s\"", (c++?",":""), $3}' "$DB_FILE")"
  [[ -z "$passwords" ]] && passwords='"zi"'
  cat >"$ZIVPN_DIR/config.json" <<EOF
{
  "listen": ":5667",
  "cert": "$ZIVPN_DIR/zivpn.crt",
  "key": "$ZIVPN_DIR/zivpn.key",
  "obfs": "zivpn",
  "auth": {
    "mode": "passwords",
    "config": [$passwords]
  }
}
EOF
  chmod 600 "$ZIVPN_DIR/config.json"
  systemctl restart zivpn 2>/dev/null || true
}

# ---------- Hapus semua akun expired (menu 08 + cron harian) ----------
dell_all_exp() { # $1 = "auto" untuk cron tanpa konfirmasi
  local today tmp removed=0 proto name cred exp
  today="$(date +%F)"
  echo "--- Akun expired (sebelum $today) ---"
  awk -F'|' -v t="$today" '$4 < t {printf "%-14s %-20s exp: %s\n", $1, $2, $4}' "$DB_FILE"
  if ! awk -F'|' -v t="$today" '$4 < t {f=1} END{exit !f}' "$DB_FILE"; then
    echo "Tidak ada akun expired."
    return 0
  fi
  if [[ "${1:-}" != "auto" ]]; then
    confirm "Hapus SEMUA akun expired di atas?" || { echo "Dibatalkan."; return 0; }
  fi
  while IFS='|' read -r proto name cred exp; do
    [[ "$exp" < "$today" ]] || continue
    if [[ "$proto" == "ssh" && "$name" != "root" ]] && id "$name" >/dev/null 2>&1; then
      userdel -r "$name" 2>/dev/null || userdel "$name" 2>/dev/null || true
      echo "User SSH expired dihapus: $name"
    fi
    removed=$((removed + 1))
  done <"$DB_FILE"
  tmp="$(mktemp)"
  awk -F'|' -v t="$today" '!($4 < t)' "$DB_FILE" >"$tmp" && mv "$tmp" "$DB_FILE"
  chmod 600 "$DB_FILE"
  regen_xray
  zivpn_regen
  echo "Selesai: $removed akun expired dihapus."
}
# Cron harian hapus expired otomatis (dibuat sekali)
if [[ ! -f /etc/cron.d/vps-pro-expired ]]; then
  cat >/etc/cron.d/vps-pro-expired <<'EOF'
# Hapus akun expired otomatis tiap hari 00:05 (Script VPS Profesional)
5 0 * * * root /usr/local/bin/menu --dell-expired >>/var/log/vps-pro/expired.log 2>&1
EOF
  chmod 644 /etc/cron.d/vps-pro-expired
  mkdir -p /var/log/vps-pro
fi
if [[ "${1:-}" == "--dell-expired" ]]; then
  dell_all_exp auto
  exit 0
fi

# ---------- [01] SSH ----------
ssh_create() { # $1 nama opsional $2 hari opsional (untuk trial)
  local user="${1:-}" pass days exp
  if [[ -z "$user" ]]; then read -rp "Username SSH baru: " user; fi
  valid_name "$user" || { echo "Username harus 3-32 huruf/angka/_/-."; return 1; }
  id "$user" >/dev/null 2>&1 && { echo "User $user sudah ada di sistem."; return 1; }
  if [[ -n "${2:-}" ]]; then
    pass="$(rand_pass)"; days="$2"
  else
    read -rp "Password (kosongkan = dibuat acak): " pass
    [[ -z "$pass" ]] && pass="$(rand_pass)"
    days="$(ask_days)" || return 1
  fi
  exp="$(date -d "+$days days" +%F)"
  useradd -m -s /bin/bash -e "$exp" "$user" || { echo "Gagal membuat user."; return 1; }
  echo "$user:$pass" | chpasswd || { echo "Gagal mengatur password."; return 1; }
  db_add ssh "$user" "-" "$days" >/dev/null || true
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
  db_del ssh "$user"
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
  echo "${C_CYAN}=== [01] MENU SSH VIP ===${C_RESET}"
  echo "1) Buat akun SSH"; echo "2) Hapus akun SSH"; echo "3) Lihat akun SSH"
  echo "4) WireGuard (tambah client + QR)"; echo "5) Hysteria2"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1) ssh_create;; 2) ssh_delete;; 3) ssh_list;;
    4) menu_wireguard;; 5) menu_hysteria;;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- [02]-[05] Xray: VMess/VLESS/Trojan/Shadowsocks ----------
xray_create() { # protokol [nama] [hari]
  local proto="$1" name="${2:-}" cred days
  if [[ -z "$name" ]]; then read -rp "Nama akun $proto: " name; fi
  valid_name "$name" || { echo "Nama harus 3-32 huruf/angka/_/-."; return 1; }
  if [[ -n "${3:-}" ]]; then days="$3"; else days="$(ask_days)" || return 1; fi
  case "$proto" in
    vmess|vless|reality) cred="$(new_uuid)" ;;
    *) cred="$(rand_pass)" ;;
  esac
  db_add "$proto" "$name" "$cred" "$days" || return 1
  if [[ "$proto" == "zivpn" ]]; then zivpn_regen; else regen_xray; fi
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
    reality)
      # shellcheck disable=SC1090
      [[ -f "$REALITY_ENV" ]] && . "$REALITY_ENV" || true
      echo "Port: ${REALITY_PORT:-8443}, UUID: $cred"
      echo "Flow: xtls-rprx-vision, Security: reality"
      echo "SNI/serverName: ${REALITY_DEST:-belum diatur}"
      echo "PublicKey: ${REALITY_PUBLIC:-belum diatur}"
      echo "ShortId: ${REALITY_SHORTID:-}"
      echo "Fingerprint: chrome" ;;
    zivpn)
      echo "Port UDP: 5667 (juga 6000-19999 diteruskan ke 5667)"
      echo "Password: $cred"
      echo "Isi di aplikasi ZiVPN menu UDP, host $HOST_SHOW" ;;
  esac
}
xray_delete() { # protokol
  local proto="$1" name
  db_list "$proto"
  read -rp "Nama akun $proto yang dihapus: " name
  db_exists "$proto" "$name" || { echo "Akun tidak ditemukan."; return; }
  confirm "Hapus akun $proto '$name'?" || { echo "Dibatalkan."; return; }
  db_del "$proto" "$name"
  if [[ "$proto" == "zivpn" ]]; then zivpn_regen; else regen_xray; fi
  echo "Akun $proto '$name' dihapus."
}
menu_xray() { # protokol judul
  echo "${C_CYAN}=== $2 ===${C_RESET}"
  echo "1) Buat akun"; echo "2) Hapus akun"; echo "3) Lihat akun"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1) xray_create "$1";; 2) xray_delete "$1";; 3) db_list "$1";;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- WireGuard & Hysteria2 (di dalam menu 01) ----------
wg_next_ip() {
  local used n
  used="$(grep -oE '10\.8\.0\.[0-9]+' /etc/wireguard/wg0.conf 2>/dev/null | sort -u)"
  for n in $(seq 2 250); do
    grep -qx "10.8.0.$n" <<<"$used" || { echo "10.8.0.$n"; return; }
  done
  echo ""
}
wg_create() {
  local name ip priv pub server_pub file wg_port
  read -rp "Nama client WireGuard: " name
  valid_name "$name" || { echo "Nama harus 3-32 huruf/angka/_/-."; return; }
  file="$APP_DIR/wg-$name.conf"
  [[ -f "$file" ]] && { echo "Client $name sudah ada: $file"; return; }
  [[ -f /etc/wireguard/wg0.conf ]] || { echo "WireGuard belum terpasang. Jalankan install.sh."; return; }
  ip="$(wg_next_ip)"
  [[ -n "$ip" ]] || { echo "Alamat IP WireGuard habis."; return; }
  wg_port="$(awk -F'= *' '/^ListenPort/ {print $2}' /etc/wireguard/wg0.conf)"
  wg_port="${wg_port:-51820}"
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
Endpoint = $HOST_SHOW:$wg_port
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
  local name file tmp
  ls "$APP_DIR"/wg-*.conf 2>/dev/null || { echo "Belum ada client."; return; }
  read -rp "Nama client yang dihapus (tanpa wg- dan .conf): " name
  file="$APP_DIR/wg-$name.conf"
  [[ -f "$file" ]] || { echo "Client $name tidak ditemukan."; return; }
  confirm "Hapus client WireGuard $name? Client itu tidak bisa konek lagi." || { echo "Dibatalkan."; return; }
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
  echo "${C_CYAN}=== WireGuard ===${C_RESET}"
  echo "1) Tambah client + QR"; echo "2) Hapus client"; echo "3) Lihat QR client"
  echo "4) Lihat daftar client"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1) wg_create;; 2) wg_delete;; 3) wg_qr;;
    4) ls -1 "$APP_DIR"/wg-*.conf 2>/dev/null || echo "(belum ada client)";;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}
menu_hysteria() {
  local pass_file="$APP_DIR/hysteria-password.txt" pass
  echo "${C_CYAN}=== Hysteria2 (443/udp) ===${C_RESET}"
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

# ---------- [06] Trial 1 hari ----------
menu_trial() {
  local proto name
  echo "${C_CYAN}=== [06] MENU TRIAL (1 hari) ===${C_RESET}"
  echo "1) SSH  2) VMess  3) VLESS  4) Trojan  5) Shadowsocks"
  echo "6) Reality  7) ZiVPN UDP  0) Kembali"
  read -rp "Pilih protokol trial: " c
  case "$c" in
    1) proto=ssh;; 2) proto=vmess;; 3) proto=vless;; 4) proto=trojan;;
    5) proto=shadowsocks;; 6) proto=reality;; 7) proto=zivpn;;
    0) return;; *) echo "Pilihan tidak ada."; return;;
  esac
  if [[ "$proto" == "reality" && ! -f "$REALITY_ENV" ]]; then
    echo "Reality belum diatur. Buka menu [27] REALITY DOMAIN dulu."; return
  fi
  if [[ "$proto" == "zivpn" && ! -x /usr/local/bin/zivpn ]]; then
    echo "ZiVPN belum terpasang. Buka menu [28] ZIVPN UDP dulu."; return
  fi
  name="trial$(tr -dc 'a-z0-9' </dev/urandom | head -c 6)"
  echo "Membuat akun trial $proto nama $name, aktif 1 hari..."
  if [[ "$proto" == "ssh" ]]; then
    ssh_create "$name" 1
  else
    xray_create "$proto" "$name" 1
  fi
  echo "Akun trial otomatis dihapus setelah expired (cron harian 00:05)."
}

# ---------- [07] RAM/CPU + info server ----------
cek_ram_cpu() {
  echo "${C_CYAN}=== [07] CEK RAM/CPU ===${C_RESET}"
  echo "Hostname : $(hostname)"
  echo "IP publik: $PUBLIC_IP   Domain: ${DOMAIN:-(tidak ada)}"
  echo "OS       : $(. /etc/os-release; echo "$PRETTY_NAME")"
  echo "Kernel   : $(uname -r)   CPU: $(nproc) core"
  echo "Uptime   : $(uptime -p 2>/dev/null || uptime)"
  echo "Load     : $(awk '{print $1, $2, $3}' /proc/loadavg)"
  free -h
  df -h / | awk 'NR==1 || NR==2 {print}'
  echo "BBR      : $(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)"
  echo "--- Proses CPU terbesar ---"
  ps -eo pid,comm,%cpu,%mem --sort=-%cpu 2>/dev/null | head -8
}

# ---------- [09] Auto reboot ----------
menu_auto_reboot() {
  local file=/etc/cron.d/vps-pro-autoreboot jam
  echo "${C_CYAN}=== [09] AUTO REBOOT ===${C_RESET}"
  if [[ -f "$file" ]]; then echo "Status sekarang:"; cat "$file"; else echo "Auto reboot: MATI"; fi
  echo "1) Atur jam reboot harian"; echo "2) Matikan auto reboot"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1)
      read -rp "Jam reboot (0-23, contoh 3 untuk jam 03:00): " jam
      [[ "$jam" =~ ^[0-9]+$ ]] && (( jam >= 0 && jam <= 23 )) || { echo "Jam tidak valid."; return; }
      confirm "VPS reboot otomatis tiap hari jam $(printf '%02d' "$jam"):00?" || { echo "Dibatalkan."; return; }
      printf '# Auto reboot harian (Script VPS Profesional)\n0 %s * * * root /sbin/reboot\n' "$jam" >"$file"
      chmod 644 "$file"
      echo "Auto reboot aktif tiap hari jam $(printf '%02d' "$jam"):00 waktu VPS." ;;
    2)
      rm -f "$file"; echo "Auto reboot dimatikan." ;;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- [10] Menu port ----------
port_dipakai() { ss -lntup 2>/dev/null | grep -qE "[:.]$1[[:space:]]"; }
menu_port() {
  local port
  echo "${C_CYAN}=== [10] MENU PORT ===${C_RESET}"
  echo "--- Port yang mendengarkan ---"
  ss -lntup 2>/dev/null | head -50 || netstat -lntup 2>/dev/null | head -50
  echo
  echo "1) Tambah port SSH tambahan (port 22 tetap)"
  echo "2) Ganti port SSH WebSocket (sekarang di service ws-ssh)"
  echo "3) Ganti port WireGuard"
  echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1)
      read -rp "Port SSH tambahan (1024-65535): " port
      [[ "$port" =~ ^[0-9]+$ ]] && (( port >= 1024 && port <= 65535 )) || { echo "Port tidak valid."; return; }
      port_dipakai "$port" && { echo "Port $port sudah dipakai layanan lain."; return; }
      confirm "Tambah port SSH $port? Port 22 tetap aktif." || { echo "Dibatalkan."; return; }
      grep -qx "Port $port" /etc/ssh/sshd_config.d/99-vps-pro.conf 2>/dev/null \
        || echo "Port $port" >>/etc/ssh/sshd_config.d/99-vps-pro.conf
      ufw allow "$port/tcp" >/dev/null 2>&1 || true
      systemctl restart ssh 2>/dev/null || systemctl restart sshd
      echo "SSH sekarang juga mendengarkan port $port." ;;
    2)
      read -rp "Port SSH WebSocket baru (1024-65535): " port
      [[ "$port" =~ ^[0-9]+$ ]] && (( port >= 1024 && port <= 65535 )) || { echo "Port tidak valid."; return; }
      confirm "Ganti port SSH WebSocket ke $port? Client lama ganti port juga." || { echo "Dibatalkan."; return; }
      sed -i -E "s|(ws-ssh\.py) [0-9]+|\1 $port|" /etc/systemd/system/ws-ssh.service
      sed -i -E "s|proxy_pass http://127\.0\.0\.1:[0-9]+;|proxy_pass http://127.0.0.1:$port;|" \
        /etc/nginx/sites-available/vps-pro 2>/dev/null || true
      ufw allow "$port/tcp" >/dev/null 2>&1 || true
      systemctl daemon-reload
      systemctl restart ws-ssh && echo "SSH WebSocket sekarang port $port."
      nginx -t >/dev/null 2>&1 && systemctl restart nginx || true ;;
    3)
      [[ -f /etc/wireguard/wg0.conf ]] || { echo "WireGuard belum terpasang."; return; }
      read -rp "Port WireGuard UDP baru (1024-65535): " port
      [[ "$port" =~ ^[0-9]+$ ]] && (( port >= 1024 && port <= 65535 )) || { echo "Port tidak valid."; return; }
      confirm "Ganti port WireGuard ke $port/udp? Config client lama harus ganti endpoint." || { echo "Dibatalkan."; return; }
      sed -i -E "s|^ListenPort = [0-9]+|ListenPort = $port|" /etc/wireguard/wg0.conf
      ufw allow "$port/udp" >/dev/null 2>&1 || true
      systemctl restart wg-quick@wg0 && echo "WireGuard sekarang port $port/udp." \
        || echo "PERINGATAN: WireGuard gagal restart." ;;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- [11] Speedtest ----------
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

# ---------- [12] Running cek ----------
SERVICES=(ssh dropbear ws-ssh nginx xray wg-quick@wg0 hysteria-server badvpn-udpgw fail2ban)
status_layanan() {
  echo "${C_CYAN}=== [12] RUNNING CEK ===${C_RESET}"
  local s
  for s in "${SERVICES[@]}" zivpn slowdns-iodine; do
    if systemctl cat "$s" >/dev/null 2>&1; then
      if svc_on "$s"; then
        printf '%-18s %sON%s\n' "$s" "$C_GREEN" "$C_RESET"
      else
        printf '%-18s %sOFF%s\n' "$s" "$C_RED" "$C_RESET"
      fi
    fi
  done
  echo "--- Port aktif ---"
  ss -lntup 2>/dev/null | awk 'NR==1 || /LISTEN|UNCONN/' | head -40
  echo "1) Lihat ringkasan akun (/root/akun-vps.txt)  0) Kembali"
  read -rp "Pilih: " c
  [[ "$c" == "1" ]] && { cat "$AKUN_FILE" 2>/dev/null || echo "File ringkasan belum ada."; }
}

# ---------- [13] Clear log ----------
clear_log() {
  confirm "Bersihkan log Xray, Nginx, dan journal lama?" || { echo "Dibatalkan."; return; }
  : >/var/log/xray/access.log 2>/dev/null || true
  : >/var/log/xray/error.log 2>/dev/null || true
  : >/var/log/nginx/access.log 2>/dev/null || true
  : >/var/log/nginx/error.log 2>/dev/null || true
  journalctl --vacuum-time=1d >/dev/null 2>&1 || true
  echo "Log dibersihkan."
}

# ---------- [14] Stop service ----------
stop_service() {
  local s i=1
  echo "${C_CYAN}=== [14] STOP SERVICE ===${C_RESET}"
  for s in "${SERVICES[@]}" zivpn; do echo "$i) $s"; i=$((i + 1)); done
  echo "0) Kembali"
  read -rp "Pilih layanan yang dihentikan: " c
  [[ "$c" == "0" ]] && return
  local all=("${SERVICES[@]}" zivpn)
  [[ "$c" =~ ^[0-9]+$ ]] && (( c >= 1 && c <= ${#all[@]} )) || { echo "Pilihan tidak ada."; return; }
  s="${all[$((c - 1))]}"
  [[ "$s" == "ssh" ]] && echo "PERINGATAN: menghentikan SSH membuat Anda tidak bisa login lagi dari jauh!"
  confirm "Hentikan layanan $s?" || { echo "Dibatalkan."; return; }
  systemctl stop "$s" && echo "$s dihentikan. Hidupkan lagi lewat menu [17]." \
    || echo "Gagal menghentikan $s."
}

# ---------- [15] Backup / restore ----------
backup_config() {
  local out="/root/backup-vps-pro-$(date +%F-%H%M).tar.gz"
  tar -czf "$out" --ignore-failed-read \
    /etc/vps-pro /etc/wireguard /usr/local/etc/xray \
    /etc/nginx/sites-available/vps-pro /etc/hysteria /etc/zivpn "$AKUN_FILE" 2>/dev/null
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
  zivpn_regen
  systemctl restart nginx wg-quick@wg0 hysteria-server 2>/dev/null || true
  echo "Restore selesai. Cek menu [12] RUNNING CEK."
}
menu_backup() {
  echo "${C_CYAN}=== [15] BCKP/RSTR ===${C_RESET}"
  echo "1) Backup config"; echo "2) Restore config"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in 1) backup_config;; 2) restore_config;; 0) return;; *) echo "Pilihan tidak ada.";; esac
}

# ---------- [16] Reboot VPS / [17] Restart layanan ----------
reboot_vps() {
  echo "PERINGATAN: VPS akan reboot, semua koneksi terputus beberapa menit."
  confirm "Reboot VPS sekarang?" || { echo "Dibatalkan."; return; }
  echo "Reboot dimulai..."
  systemctl reboot
}
restart_semua() {
  echo "Restart semua layanan VPN (mesin TIDAK reboot)."
  confirm "Restart semua layanan? Koneksi client terputus sebentar." || { echo "Dibatalkan."; return; }
  local s
  for s in "${SERVICES[@]}" zivpn; do
    if systemctl cat "$s" >/dev/null 2>&1; then
      systemctl restart "$s" 2>/dev/null && echo "$s direstart" || echo "$s gagal"
    fi
  done
}

# ---------- [18] Set domain / [19] Cert SSL ----------
ganti_domain() {
  local new_domain email
  echo "${C_CYAN}=== [18] SET DOMAIN ===${C_RESET}"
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
    DOMAIN="$new_domain"; HOST_SHOW="$new_domain"
    nginx -t && systemctl restart nginx && echo "Nginx memakai domain $new_domain."
    systemctl restart hysteria-server 2>/dev/null || true
    echo "Domain diganti ke $new_domain. Client lama ganti Address ke domain baru."
  else
    systemctl start nginx 2>/dev/null || true
    echo "Let's Encrypt gagal. Pastikan record A $new_domain mengarah ke $PUBLIC_IP,"
    echo "port 80 bebas, lalu coba lagi."
  fi
}
cert_ssl() {
  echo "${C_CYAN}=== [19] CERT SSL ===${C_RESET}"
  echo "Domain: ${DOMAIN:-(tidak ada)}  Mode SSL: ${SAVED_SSL_MODE:-tidak diketahui}"
  if [[ -n "${SAVED_CERT:-}" && -f "${SAVED_CERT:-}" ]]; then
    openssl x509 -in "$SAVED_CERT" -noout -subject -enddate 2>/dev/null || true
  fi
  echo "1) Perbarui sertifikat Let's Encrypt (renew)"
  echo "2) Buat ulang sertifikat untuk domain sekarang"
  echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1)
      command -v certbot >/dev/null 2>&1 || { echo "certbot belum terpasang. Pakai menu [18] SET DOMAIN."; return; }
      confirm "Jalankan certbot renew sekarang?" || { echo "Dibatalkan."; return; }
      systemctl stop nginx 2>/dev/null || true
      certbot renew --standalone && echo "Sertifikat diperbarui." || echo "Renew gagal atau belum waktunya."
      systemctl start nginx 2>/dev/null || true
      systemctl restart hysteria-server 2>/dev/null || true ;;
    2)
      [[ -n "$DOMAIN" ]] || { echo "Belum ada domain. Pakai menu [18] SET DOMAIN dulu."; return; }
      local email="${SAVED_EMAIL:-}"
      [[ "$email" == *"@"* ]] || read -rp "Email Let's Encrypt: " email
      confirm "Buat ulang sertifikat untuk $DOMAIN?" || { echo "Dibatalkan."; return; }
      command -v certbot >/dev/null 2>&1 || apt-get install -y certbot python3-certbot-nginx
      systemctl stop nginx 2>/dev/null || true
      if certbot certonly --standalone --non-interactive --agree-tos --force-renewal -m "$email" -d "$DOMAIN"; then
        echo "Sertifikat $DOMAIN dibuat ulang."
      else
        echo "Gagal. Pastikan record A $DOMAIN mengarah ke $PUBLIC_IP dan port 80 bebas."
      fi
      systemctl start nginx 2>/dev/null || true
      systemctl restart hysteria-server 2>/dev/null || true ;;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- [20] Nameserver NS (SlowDNS) ----------
menu_nameserver() {
  local ns pass
  echo "${C_CYAN}=== [20] NAMESERVER NS (SlowDNS) ===${C_RESET}"
  echo "NS sekarang: ${SAVED_SLOWDNS_NS:-(belum diatur)}"
  echo "SlowDNS lambat, hanya darurat. Butuh delegasi NS:"
  echo "record NS subdomain Anda diarahkan ke domain yang record A-nya ke $PUBLIC_IP."
  echo "1) Atur / ganti nameserver SlowDNS"
  echo "2) Matikan SlowDNS"
  echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1)
      read -rp "Subdomain NS (contoh ns.contoh.com): " ns
      [[ "$ns" =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] || { echo "Format NS tidak valid."; return; }
      confirm "Pasang SlowDNS dengan NS $ns?" || { echo "Dibatalkan."; return; }
      command -v iodined >/dev/null 2>&1 || apt-get install -y iodine \
        || { echo "Gagal memasang iodine."; return; }
      local pass_file="$APP_DIR/slowdns-password.txt"
      [[ -f "$pass_file" ]] || { rand_pass >"$pass_file"; chmod 600 "$pass_file"; }
      pass="$(cat "$pass_file")"
      cat >/etc/systemd/system/slowdns-iodine.service <<EOF
[Unit]
Description=SlowDNS iodine (VPS Pro)
After=network.target
[Service]
ExecStart=/usr/sbin/iodined -f -c -P $pass 10.9.0.1 $ns
Restart=always
RestartSec=5
[Install]
WantedBy=multi-user.target
EOF
      systemctl daemon-reload
      systemctl enable slowdns-iodine >/dev/null 2>&1 || true
      ufw allow 53/udp >/dev/null 2>&1 || true
      systemctl restart slowdns-iodine \
        && echo "SlowDNS jalan. NS: $ns  Password: $pass  IP tunnel: 10.9.0.1" \
        || echo "SlowDNS gagal jalan, cek delegasi NS dan port 53/udp."
      grep -vE '^SAVED_SLOWDNS' "$STATE_FILE" >"$STATE_FILE.tmp" 2>/dev/null || true
      mv "$STATE_FILE.tmp" "$STATE_FILE" 2>/dev/null || true
      { echo "SAVED_SLOWDNS=\"ya\""; echo "SAVED_SLOWDNS_NS=\"$ns\""; } >>"$STATE_FILE"
      chmod 600 "$STATE_FILE" ;;
    2)
      confirm "Matikan SlowDNS?" || { echo "Dibatalkan."; return; }
      systemctl disable --now slowdns-iodine 2>/dev/null || true
      echo "SlowDNS dimatikan." ;;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- [21] Clear cache / [22] Bandwidth ----------
clear_cache() {
  confirm "Bersihkan cache RAM dan cache apt?" || { echo "Dibatalkan."; return; }
  sync
  echo 3 >/proc/sys/vm/drop_caches 2>/dev/null || true
  apt-get clean >/dev/null 2>&1 || true
  journalctl --vacuum-size=50M >/dev/null 2>&1 || true
  echo "Cache dibersihkan."
  free -h | head -2
}
cek_bandwidth() {
  echo "${C_CYAN}=== [22] CEK BANDWITH ===${C_RESET}"
  if command -v vnstat >/dev/null 2>&1; then
    vnstat 2>/dev/null || echo "vnstat belum punya data, tunggu beberapa menit setelah terpasang."
  else
    echo "vnstat belum terpasang, menampilkan total dari /proc/net/dev:"
    awk 'NR>2 {gsub(":","",$1); printf "%-12s terima: %.2f GB  kirim: %.2f GB\n", $1, $2/1073741824, $10/1073741824}' /proc/net/dev
    echo "Pasang vnstat untuk riwayat harian/bulanan: apt-get install -y vnstat"
  fi
}

# ---------- [23] Up script ----------
update_script() {
  local base
  echo "${C_CYAN}=== [23] UP SCRIPT ===${C_RESET}"
  echo "Repo bawaan: $REPO_RAW_DEFAULT"
  read -rp "URL raw folder repo [Enter = repo bawaan]: " base
  base="${base:-$REPO_RAW_DEFAULT}"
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

# ---------- [24] Menu bot VIP (Telegram admin) ----------
write_bot() {
  cat >/usr/local/bin/vps-pro-bot.py <<'PYEOF'
#!/usr/bin/env python3
"""Bot Telegram admin Script VPS Profesional.
Perintah: /start /status /akun /info. Hanya admin ID yang dilayani.
Token dibaca dari /etc/vps-pro/bot.env, tidak pernah ditampilkan."""
import json, os, subprocess, time, urllib.request

ENV = "/etc/vps-pro/bot.env"
DB = "/etc/vps-pro/users.db"
SERVICES = ["ssh", "dropbear", "ws-ssh", "nginx", "xray",
            "wg-quick@wg0", "hysteria-server", "zivpn"]

def load_env():
    env = {}
    for line in open(ENV):
        line = line.strip()
        if "=" in line and not line.startswith("#"):
            k, v = line.split("=", 1)
            env[k.strip()] = v.strip().strip('"')
    return env

env = load_env()
TOKEN = env.get("BOT_TOKEN", "")
ADMIN = env.get("BOT_ADMIN_ID", "")
API = f"https://api.telegram.org/bot{TOKEN}"

def call(method, data):
    req = urllib.request.Request(
        f"{API}/{method}", data=json.dumps(data).encode(),
        headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=35) as r:
        return json.loads(r.read().decode())

def send(chat_id, text):
    try:
        call("sendMessage", {"chat_id": chat_id, "text": text})
    except Exception:
        pass

def svc_status():
    lines = []
    for s in SERVICES:
        r = subprocess.run(["systemctl", "is-active", s],
                           capture_output=True, text=True)
        state = r.stdout.strip() or "tidak-ada"
        if state != "inactive" or subprocess.run(
                ["systemctl", "cat", s], capture_output=True).returncode == 0:
            lines.append(f"{s}: {'ON' if state == 'active' else 'OFF'}")
    return "\n".join(lines) or "Tidak ada layanan."

def akun_list():
    if not os.path.exists(DB):
        return "Belum ada akun."
    lines = []
    for line in open(DB):
        p = line.strip().split("|")
        if len(p) == 4:
            lines.append(f"{p[0]} {p[1]} exp {p[3]}")
    return "\n".join(lines) if lines else "Belum ada akun."

def info():
    up = subprocess.run(["uptime", "-p"], capture_output=True, text=True)
    mem = subprocess.run(["free", "-h"], capture_output=True, text=True)
    return (up.stdout.strip() or "uptime tidak diketahui") + "\n" + \
        "\n".join(mem.stdout.splitlines()[:2])

def handle(msg):
    chat_id = str(msg.get("chat", {}).get("id", ""))
    user_id = str(msg.get("from", {}).get("id", ""))
    text = (msg.get("text") or "").strip()
    if user_id != ADMIN:
        send(chat_id, "Bot ini hanya untuk admin server.")
        return
    if text.startswith("/status"):
        send(chat_id, "Status layanan:\n" + svc_status())
    elif text.startswith("/akun"):
        send(chat_id, "Daftar akun (tanpa password/UUID):\n" + akun_list())
    elif text.startswith("/info"):
        send(chat_id, info())
    else:
        send(chat_id, "Bot admin VPS DevXYZ123.\n"
                      "/status - status layanan\n"
                      "/akun - daftar akun dan expired\n"
                      "/info - uptime dan RAM")

def main():
    offset = 0
    while True:
        try:
            data = call("getUpdates", {"offset": offset, "timeout": 30})
            for upd in data.get("result", []):
                offset = upd["update_id"] + 1
                if "message" in upd:
                    handle(upd["message"])
        except Exception:
            time.sleep(5)

if __name__ == "__main__":
    main()
PYEOF
  chmod 755 /usr/local/bin/vps-pro-bot.py
  cat >/etc/systemd/system/vps-pro-bot.service <<'EOF'
[Unit]
Description=Bot Telegram Admin (VPS Pro)
After=network.target
[Service]
ExecStart=/usr/bin/python3 /usr/local/bin/vps-pro-bot.py
Restart=always
RestartSec=5
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
}
menu_bot() {
  local token admin
  echo "${C_CYAN}=== [24] MENU BOT VIP (Telegram) ===${C_RESET}"
  echo "Bot admin: /status /akun /info, hanya ID admin Anda yang dilayani."
  echo "Token bot dibuat lewat @BotFather di Telegram, lalu ditempel di sini"
  echo "di terminal VPS ini saja. JANGAN kirim token ke chat mana pun."
  if svc_on vps-pro-bot; then echo "Status bot: ON"; else echo "Status bot: OFF"; fi
  echo "1) Pasang / atur token dan ID admin"
  echo "2) Restart bot"; echo "3) Matikan bot"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1)
      read -rsp "Token bot dari BotFather (tidak tampil di layar): " token; echo
      [[ "$token" == *":"* && ${#token} -ge 30 ]] || { echo "Token tidak valid."; return; }
      read -rp "ID Telegram admin Anda (angka, cek lewat @userinfobot): " admin
      [[ "$admin" =~ ^[0-9]+$ ]] || { echo "ID admin harus angka."; return; }
      umask 077
      printf 'BOT_TOKEN="%s"\nBOT_ADMIN_ID="%s"\n' "$token" "$admin" >"$BOT_ENV"
      chmod 600 "$BOT_ENV"
      write_bot
      systemctl enable vps-pro-bot >/dev/null 2>&1 || true
      if systemctl restart vps-pro-bot; then
        echo "Bot jalan. Buka bot Anda di Telegram, kirim /start."
      else
        echo "Bot gagal jalan, cek: systemctl status vps-pro-bot"
      fi ;;
    2) systemctl restart vps-pro-bot && echo "Bot direstart." || echo "Bot belum terpasang." ;;
    3)
      confirm "Matikan bot Telegram?" || { echo "Dibatalkan."; return; }
      systemctl disable --now vps-pro-bot 2>/dev/null || true
      echo "Bot dimatikan. Token tetap tersimpan di $BOT_ENV." ;;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- [25] Change banner ----------
menu_banner() {
  local file="$APP_DIR/banner.txt" teks
  echo "${C_CYAN}=== [25] CHANGE BANNER ===${C_RESET}"
  [[ -f "$file" ]] && { echo "Banner sekarang:"; cat "$file"; echo; }
  echo "1) Ganti banner SSH"; echo "2) Hapus banner"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1)
      echo "Ketik teks banner, akhiri dengan baris berisi titik saja (.)"
      : >"$file.tmp"
      while IFS= read -r teks; do
        [[ "$teks" == "." ]] && break
        echo "$teks" >>"$file.tmp"
      done
      mv "$file.tmp" "$file"; chmod 644 "$file"
      if grep -q '^Banner ' /etc/ssh/sshd_config.d/99-vps-pro.conf 2>/dev/null; then
        sed -i "s|^Banner .*|Banner $file|" /etc/ssh/sshd_config.d/99-vps-pro.conf
      else
        echo "Banner $file" >>/etc/ssh/sshd_config.d/99-vps-pro.conf
      fi
      sed -i "s|^DROPBEAR_BANNER=.*|DROPBEAR_BANNER=\"$file\"|" /etc/default/dropbear 2>/dev/null || true
      systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true
      systemctl restart dropbear 2>/dev/null || true
      echo "Banner SSH diganti." ;;
    2)
      confirm "Hapus banner SSH?" || { echo "Dibatalkan."; return; }
      sed -i '/^Banner /d' /etc/ssh/sshd_config.d/99-vps-pro.conf 2>/dev/null || true
      sed -i 's|^DROPBEAR_BANNER=.*|DROPBEAR_BANNER=""|' /etc/default/dropbear 2>/dev/null || true
      rm -f "$file"
      systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true
      systemctl restart dropbear 2>/dev/null || true
      echo "Banner dihapus." ;;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- [26] Update kernel ----------
update_kernel() {
  echo "${C_CYAN}=== [26] UPDATE KERNEL ===${C_RESET}"
  echo "Kernel sekarang: $(uname -r)"
  echo "Update kernel butuh reboot setelahnya agar kernel baru dipakai."
  echo "Cadangkan data penting dulu lewat menu [15] BCKP/RSTR."
  confirm "Update kernel sekarang?" || { echo "Dibatalkan."; return; }
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y || { echo "apt-get update gagal."; return; }
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ "${ID:-}" == "ubuntu" ]]; then
    apt-get install -y linux-generic || { echo "Install kernel gagal."; return; }
  else
    apt-get install -y "linux-image-$(dpkg --print-architecture)" \
      || { echo "Install kernel gagal."; return; }
  fi
  echo "Kernel baru terpasang. Reboot lewat menu [16] untuk memakainya."
}

# ---------- [27] Reality domain ----------
reality_setup() {
  local dest keys priv pub shortid
  echo "Reality memakai domain tujuan sungguhan sebagai SNI, contoh"
  echo "www.microsoft.com. Domain itu bukan milik Anda dan tidak perlu"
  echo "diatur DNS-nya; yang penting situsnya mendukung TLS 1.3."
  read -rp "Domain tujuan Reality [www.microsoft.com]: " dest
  dest="${dest:-www.microsoft.com}"
  [[ "$dest" =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] || { echo "Format domain tidak valid."; return; }
  command -v xray >/dev/null 2>&1 || { echo "Xray belum terpasang. Jalankan install.sh."; return; }
  confirm "Buat kunci Reality baru untuk SNI $dest di port 8443?" || { echo "Dibatalkan."; return; }
  keys="$(xray x25519 2>/dev/null)" || { echo "Gagal membuat kunci Reality."; return; }
  priv="$(awk -F': *' '/PrivateKey|Private key/ {print $2; exit}' <<<"$keys")"
  pub="$(awk -F': *' '/PublicKey|Public key|Password/ {print $2; exit}' <<<"$keys")"
  [[ -n "$priv" && -n "$pub" ]] || { echo "Keluaran xray x25519 tidak dikenali:"; echo "$keys"; return; }
  shortid="$(openssl rand -hex 8)"
  umask 077
  cat >"$REALITY_ENV" <<EOF
REALITY_DEST="$dest"
REALITY_PORT="8443"
REALITY_PRIVATE="$priv"
REALITY_PUBLIC="$pub"
REALITY_SHORTID="$shortid"
EOF
  chmod 600 "$REALITY_ENV"
  ufw allow 8443/tcp >/dev/null 2>&1 || true
  regen_xray
  echo "Reality aktif: port 8443, SNI $dest"
  echo "PublicKey: $pub"
  echo "ShortId  : $shortid"
  echo "PrivateKey tersimpan di VPS saja, jangan dibagikan."
  echo "Sekarang buat akun Reality lewat pilihan 1 di menu ini."
}
menu_reality() {
  echo "${C_CYAN}=== [27] REALITY DOMAIN ===${C_RESET}"
  if [[ -f "$REALITY_ENV" ]]; then
    # shellcheck disable=SC1090
    . "$REALITY_ENV"
    echo "SNI: ${REALITY_DEST:-}  Port: ${REALITY_PORT:-8443}"
    echo "PublicKey: ${REALITY_PUBLIC:-}  ShortId: ${REALITY_SHORTID:-}"
  else
    echo "Reality belum diatur. Pilih 4 untuk mengatur domain dan kunci."
  fi
  echo "1) Buat akun Reality"; echo "2) Hapus akun Reality"
  echo "3) Lihat akun Reality"; echo "4) Atur domain + kunci Reality"
  echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1)
      [[ -f "$REALITY_ENV" ]] || { echo "Atur Reality dulu lewat pilihan 4."; return; }
      xray_create reality ;;
    2) xray_delete reality ;;
    3) db_list reality ;;
    4) reality_setup ;;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- [28] ZiVPN UDP ----------
zivpn_install() {
  local arch url iface
  echo "ZiVPN UDP dipasang dari rilis resmi proyeknya:"
  echo "github.com/zahidbd2/udp-zivpn (rilis udp-zivpn_1.4.9)"
  echo "Server mendengarkan UDP 5667, port UDP 6000-19999 diteruskan ke 5667."
  confirm "Pasang ZiVPN UDP sekarang?" || { echo "Dibatalkan."; return; }
  case "$(uname -m)" in
    x86_64) arch="amd64" ;;
    aarch64) arch="arm64" ;;
    *) echo "Arsitektur tidak didukung ZiVPN."; return ;;
  esac
  url="https://github.com/zahidbd2/udp-zivpn/releases/download/udp-zivpn_1.4.9/udp-zivpn-linux-$arch"
  if ! curl -fsSL "$url" -o /usr/local/bin/zivpn.tmp; then
    echo "Unduh ZiVPN gagal dari $url"; rm -f /usr/local/bin/zivpn.tmp; return
  fi
  chmod +x /usr/local/bin/zivpn.tmp
  mv /usr/local/bin/zivpn.tmp /usr/local/bin/zivpn
  mkdir -p "$ZIVPN_DIR"
  if [[ ! -f "$ZIVPN_DIR/zivpn.crt" ]]; then
    openssl req -x509 -nodes -newkey rsa:2048 -days 3650 \
      -keyout "$ZIVPN_DIR/zivpn.key" -out "$ZIVPN_DIR/zivpn.crt" \
      -subj "/CN=zivpn" >/dev/null 2>&1 || { echo "Gagal membuat sertifikat ZiVPN."; return; }
    chmod 600 "$ZIVPN_DIR/zivpn.key"
  fi
  cat >/etc/systemd/system/zivpn.service <<'EOF'
[Unit]
Description=ZiVPN UDP Server (VPS Pro)
After=network.target
[Service]
Type=simple
User=root
WorkingDirectory=/etc/zivpn
ExecStart=/usr/local/bin/zivpn server -c /etc/zivpn/config.json
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF
  zivpn_regen
  systemctl daemon-reload
  systemctl enable zivpn >/dev/null 2>&1 || true
  systemctl restart zivpn || { echo "ZiVPN gagal jalan, cek: systemctl status zivpn"; return; }
  iface="$(ip -4 route ls default 2>/dev/null | grep -Po '(?<=dev )(\S+)' | head -1)"
  if [[ -n "$iface" ]]; then
    iptables -t nat -C PREROUTING -i "$iface" -p udp --dport 6000:19999 \
      -j DNAT --to-destination :5667 2>/dev/null \
      || iptables -t nat -A PREROUTING -i "$iface" -p udp --dport 6000:19999 \
           -j DNAT --to-destination :5667
  fi
  ufw allow 5667/udp >/dev/null 2>&1 || true
  ufw allow 6000:19999/udp >/dev/null 2>&1 || true
  echo "ZiVPN UDP aktif di port 5667 (6000-19999 diteruskan)."
  echo "Catatan: aturan iptables bisa hilang setelah reboot;"
  echo "jalankan menu [28] pilihan pasang lagi untuk memasangnya kembali."
  echo "Sekarang buat akun ZiVPN lewat pilihan 1 di menu ini."
}
menu_zivpn() {
  echo "${C_CYAN}=== [28] ZIVPN UDP ===${C_RESET}"
  if [[ -x /usr/local/bin/zivpn ]]; then
    if svc_on zivpn; then echo "Status ZiVPN: ${C_GREEN}ON${C_RESET} port 5667/udp"
    else echo "Status ZiVPN: ${C_RED}OFF${C_RESET}"; fi
  else
    echo "ZiVPN belum terpasang. Pilih 4 untuk memasang dari rilis resmi."
  fi
  echo "1) Buat akun ZiVPN"; echo "2) Hapus akun ZiVPN"
  echo "3) Lihat akun ZiVPN"; echo "4) Pasang / perbaiki ZiVPN UDP"
  echo "5) Restart ZiVPN"; echo "0) Kembali"
  read -rp "Pilih: " c
  case "$c" in
    1)
      [[ -x /usr/local/bin/zivpn ]] || { echo "Pasang ZiVPN dulu lewat pilihan 4."; return; }
      xray_create zivpn ;;
    2) xray_delete zivpn ;;
    3) db_list zivpn ;;
    4) zivpn_install ;;
    5) systemctl restart zivpn && echo "ZiVPN direstart." || echo "ZiVPN belum terpasang." ;;
    0) return;; *) echo "Pilihan tidak ada.";;
  esac
}

# ---------- Panel info server DevXYZ123 ----------
# Tampil di atas menu utama setiap membuka menu.
# Info ISP/kota/region/negara dari ip-api.com, disimpan di cache
# dan diperbarui berkala agar menu tidak lambat. Bila layanan
# info tidak terjangkau, panel tetap tampil dengan tanda strip.
IPINFO_CACHE="$APP_DIR/ipinfo.cache"
ipinfo_refresh() {
  local json tmp
  [[ -n "${PUBLIC_IP:-}" ]] || return 1
  if command -v curl >/dev/null 2>&1; then
    json="$(curl -fsS --max-time 3 "http://ip-api.com/json/$PUBLIC_IP?fields=status,country,regionName,city,isp,query" 2>/dev/null)" || return 1
  elif command -v wget >/dev/null 2>&1; then
    json="$(wget -qO- --timeout=3 "http://ip-api.com/json/$PUBLIC_IP?fields=status,country,regionName,city,isp,query" 2>/dev/null)" || return 1
  else
    return 1
  fi
  [[ "$json" == *'"status":"success"'* ]] || return 1
  tmp="$(mktemp "$APP_DIR/.ipinfo.XXXXXX")" || return 1
  if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$json" | python3 -c '
import json, sys, time
d = json.load(sys.stdin)
def clean(v):
    return str(v or "-").replace("\n", " ").replace("=", "-")
print("IP=" + clean(d.get("query")))
print("ISP=" + clean(d.get("isp")))
print("CITY=" + clean(d.get("city")))
print("REGION=" + clean(d.get("regionName")))
print("COUNTRY=" + clean(d.get("country")))
print("TIME=" + str(int(time.time())))
' >"$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
  else
    local k v
    : >"$tmp"
    for k in query isp city regionName country; do
      v="$(printf '%s' "$json" | sed -n "s/.*\"$k\":\"\\([^\"]*\\)\".*/\\1/p")"
      case "$k" in
        query) echo "IP=${v:--}" >>"$tmp" ;;
        isp) echo "ISP=${v:--}" >>"$tmp" ;;
        city) echo "CITY=${v:--}" >>"$tmp" ;;
        regionName) echo "REGION=${v:--}" >>"$tmp" ;;
        country) echo "COUNTRY=${v:--}" >>"$tmp" ;;
      esac
    done
    echo "TIME=$(date +%s)" >>"$tmp"
  fi
  chmod 600 "$tmp" 2>/dev/null || true
  mv "$tmp" "$IPINFO_CACHE"
}
ipinfo_load() {
  INFO_ISP="-"; INFO_CITY="-"; INFO_REGION="-"; INFO_COUNTRY="-"
  local cache_ip="" cache_time=0 now age
  if [[ -f "$IPINFO_CACHE" ]]; then
    local k v
    while IFS='=' read -r k v; do
      case "$k" in
        IP) cache_ip="$v" ;;
        ISP) INFO_ISP="${v:--}" ;;
        CITY) INFO_CITY="${v:--}" ;;
        REGION) INFO_REGION="${v:--}" ;;
        COUNTRY) INFO_COUNTRY="${v:--}" ;;
        TIME) cache_time="${v:-0}" ;;
      esac
    done <"$IPINFO_CACHE"
  fi
  now="$(date +%s)"; age=$((now - cache_time))
  # Perbarui bila cache kosong, IP berubah, atau umur lebih 6 jam.
  if [[ -z "$cache_ip" || "$cache_ip" != "$PUBLIC_IP" || $age -gt 21600 ]]; then
    if [[ -f "$IPINFO_CACHE" && "$cache_ip" == "$PUBLIC_IP" ]]; then
      # Cache lama masih ditampilkan, perbarui di latar belakang.
      ( ipinfo_refresh >/dev/null 2>&1 & ) 2>/dev/null || true
    else
      # Belum ada cache yang cocok: coba sekali, timeout pendek.
      if ipinfo_refresh; then
        local k v
        while IFS='=' read -r k v; do
          case "$k" in
            ISP) INFO_ISP="${v:--}" ;;
            CITY) INFO_CITY="${v:--}" ;;
            REGION) INFO_REGION="${v:--}" ;;
            COUNTRY) INFO_COUNTRY="${v:--}" ;;
          esac
        done <"$IPINFO_CACHE"
      fi
    fi
  fi
}
panel_row() { # label nilai
  printf '%s│%s %s•%s %s%-14s%s %s•%s %s%s%s\n' \
    "$C_CYAN" "$C_RESET" "$C_CYAN" "$C_RESET" \
    "$C_WHITE" "$1" "$C_RESET" "$C_CYAN" "$C_RESET" \
    "$C_GREEN" "$2" "$C_RESET"
}
panel_info() {
  local os_name core ram_mb ram_show up_sec up_show
  os_name="$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-}")"
  [[ -n "$os_name" ]] || os_name="$(uname -s) $(uname -r)"
  core="$(nproc 2>/dev/null || grep -c '^processor' /proc/cpuinfo 2>/dev/null || echo -)"
  ram_mb="$(awk '/^MemTotal:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null)"
  if [[ "$ram_mb" =~ ^[0-9]+$ ]] && (( ram_mb >= 1024 )); then
    ram_show="$(awk -v m="$ram_mb" 'BEGIN {printf "%.1f GB (%d MB)", m/1024, m}')"
  elif [[ "$ram_mb" =~ ^[0-9]+$ ]]; then
    ram_show="$ram_mb MB"
  else
    ram_show="-"
  fi
  up_sec="$(awk '{printf "%d", $1}' /proc/uptime 2>/dev/null)"
  if [[ "$up_sec" =~ ^[0-9]+$ ]]; then
    local d=$((up_sec / 86400)) h=$(((up_sec % 86400) / 3600)) m=$(((up_sec % 3600) / 60))
    if (( d > 0 )); then up_show="$d hari, $h jam, $m menit"
    elif (( h > 0 )); then up_show="$h jam, $m menit"
    else up_show="$m menit"; fi
  else
    up_show="-"
  fi
  ipinfo_load
  printf '%s              .::. DEVXYZ123 TUNNELING .::.               %s\n' "$C_BG_RED" "$C_RESET"
  echo "${C_CYAN}┌──────────────────────────────────────────────────────────┐${C_RESET}"
  panel_row "System OS" "$os_name"
  panel_row "Core System" "$core"
  panel_row "Server RAM" "$ram_show"
  panel_row "Uptime Server" "$up_show"
  panel_row "Domain" "${DOMAIN:--}"
  panel_row "IP VPS" "${PUBLIC_IP:--}"
  panel_row "ISP" "$INFO_ISP"
  panel_row "City" "$INFO_CITY"
  panel_row "Region" "$INFO_REGION"
  panel_row "Country" "$INFO_COUNTRY"
  panel_row "Date" "$(TZ=Asia/Makassar date +%d/%m/%Y)"
  panel_row "Time" "$(TZ=Asia/Makassar date +%H:%M:%S)"
  panel_row "Client" "devxyz123"
  panel_row "Script Status" "(Active)"
  panel_row "Exp Script" "Permanen / Tanpa Masa Aktif"
  panel_row "Version" "DevXYZ123 2026"
  echo "${C_CYAN}└──────────────────────────────────────────────────────────┘${C_RESET}"
}

# ---------- Tampilan menu utama 3 kolom ----------
MENU_ITEMS=(
  "MENU SSH VIP" "MENU VMESS" "MENU VLESS"
  "MENU TROJAN" "MENU SHADOW" "MENU TRIAL"
  "CEK RAM/CPU" "DELL ALL EXP" "AUTO REBOOT"
  "MENU PORT" "SPEEDTEST" "RUNNING CEK"
  "CLEAR LOG" "STOP SERVICE" "BCKP/RSTR"
  "REBOOT VPS" "RESTART VPS" "SET DOMAIN"
  "CERT SSL" "NAMESERVER NS" "CLEAR CACHE"
  "CEK BANDWITH" "UP SCRIPT" "MENU BOT VIP"
  "CHANGE BANNER" "UPDATE KERNEL" "REALITY DOMAIN"
  "ZIVPN UDP"
)
tampil_menu() {
  local i n label
  clear 2>/dev/null || true
  panel_info
  echo "${C_WHITE}        SCRIPT VPS PROFESIONAL ${C_CYAN}DevXYZ123${C_RESET}"
  echo "${C_BLUE}------------------------------------------------------------${C_RESET}"
  # Status layanan dicek sungguhan dari systemctl
  printf '  %s   %s   %s\n' "$(svc_label SSH ssh)" "$(svc_label NGINX nginx)" "$(svc_label WIREGUARD wg-quick@wg0)"
  printf '  %s   %s   %s\n' "$(svc_label WS-ePro ws-ssh)" "$(svc_label XRAY xray)" "$(svc_label DROPBEAR dropbear)"
  if [[ -x /usr/local/bin/zivpn || -f "$REALITY_ENV" ]]; then
    printf '  %s   %s\n' "$(svc_label ZIVPN zivpn)" \
      "$( [[ -f "$REALITY_ENV" ]] && printf '%s%-12s%s : %sON%s' "$C_CYAN" REALITY "$C_RESET" "$C_GREEN" "$C_RESET" \
         || printf '%s%-12s%s : %sOFF%s' "$C_CYAN" REALITY "$C_RESET" "$C_RED" "$C_RESET" )"
  fi
  echo "${C_BLUE}------------------------------------------------------------${C_RESET}"
  # Urutan persis contoh gambar: kolom pertama 01-08 lalu 25 dan 28,
  # kolom kedua 09-16 lalu 26, kolom ketiga 17-24 lalu 27.
  local urutan=(1 9 17  2 10 18  3 11 19  4 12 20  5 13 21
                6 14 22  7 15 23  8 16 24  25 26 27  28)
  for ((i = 0; i < ${#urutan[@]}; i += 3)); do
    local line=""
    for ((n = i; n < i + 3 && n < ${#urutan[@]}; n++)); do
      local no="${urutan[$n]}"
      label="${MENU_ITEMS[$((no - 1))]}"
      line+=$(printf '%s[%02d]%s %s%-15s%s' "$C_CYAN" "$no" "$C_RESET" "$C_WHITE" "$label" "$C_RESET")
    done
    echo "  $line"
  done
  echo "${C_BLUE}------------------------------------------------------------${C_RESET}"
  echo "  ${C_YELLOW}[00]${C_RESET} ${C_WHITE}KELUAR${C_RESET}   ${C_DIM}Ketik nomor menu, contoh: 1 atau 01${C_RESET}"
}

while true; do
  tampil_menu
  read -rp "Pilih menu [01-28]: " choice
  # Buang nol di depan agar 01 dan 1 sama-sama diterima
  choice="${choice#0}"
  case "$choice" in
    1) menu_ssh ;;
    2) menu_xray vmess "[02] MENU VMESS" ;;
    3) menu_xray vless "[03] MENU VLESS" ;;
    4) menu_xray trojan "[04] MENU TROJAN" ;;
    5) menu_xray shadowsocks "[05] MENU SHADOW" ;;
    6) menu_trial ;;
    7) cek_ram_cpu ;;
    8) dell_all_exp ;;
    9) menu_auto_reboot ;;
    10) menu_port ;;
    11) speedtest_server ;;
    12) status_layanan ;;
    13) clear_log ;;
    14) stop_service ;;
    15) menu_backup ;;
    16) reboot_vps ;;
    17) restart_semua ;;
    18) ganti_domain ;;
    19) cert_ssl ;;
    20) menu_nameserver ;;
    21) clear_cache ;;
    22) cek_bandwidth ;;
    23) update_script ;;
    24) menu_bot ;;
    25) menu_banner ;;
    26) update_kernel ;;
    27) menu_reality ;;
    28) menu_zivpn ;;
    0|"") echo "Sampai jumpa."; exit 0 ;;
    *) echo "Pilihan tidak ada. Ketik nomor 01 sampai 28." ;;
  esac
  pause
done
