#!/usr/bin/env bash
# ============================================================
#  Script VPS Profesional - Installer
#  Untuk VPS milik sendiri: Ubuntu 22.04/24.04, Debian 11/12
#  Layanan: SSH, Dropbear, SSH WebSocket, Xray (VMess/VLESS/
#  Trojan WS+gRPC), Shadowsocks, WireGuard, Hysteria2,
#  UDPGW (BadVPN), SlowDNS opsional (iodine), Nginx+SSL.
#  Semua password/UUID/kunci dibuat acak di VPS saat install.
#  Tidak ada password/token/private key yang ditanam di script.
# ============================================================
set -uo pipefail

APP_DIR="/etc/vps-pro"
DB_FILE="$APP_DIR/users.db"
STATE_FILE="$APP_DIR/state.env"
AKUN_FILE="/root/akun-vps.txt"
XRAY_CFG="/usr/local/etc/xray/config.json"
NGINX_SITE="/etc/nginx/sites-available/vps-pro"
DOMAIN=""
EMAIL=""
USE_SLOWDNS="tidak"
SLOWDNS_NS=""
PUBLIC_IP=""

# ---------- Masa aktif per IP (untuk penjual) ----------
# Daftar izin pembeli, dibaca script setiap install dan buka menu.
IZIN_URL="https://raw.githubusercontent.com/ismailalamri77-ux/Script-vpn-Devxyz123/main/izin.txt"
# GANTI dengan kontak Anda sendiri, ditampilkan saat masa aktif habis.
KONTAK="https://t.me/USERNAME_TELEGRAM_KAMU"
# Isi IP VPS Anda sendiri agar selalu lolos tanpa masa aktif.
# Contoh: IZIN_OWNER_IP="103.123.45.67"  (kosongkan bila tidak dipakai)
IZIN_OWNER_IP=""
IZIN_CACHE="/etc/vps-pro/izin.cache"

log()  { echo -e "\e[1;32m[OK]\e[0m $*"; }
info() { echo -e "\e[1;34m[INFO]\e[0m $*"; }
warn() { echo -e "\e[1;33m[PERINGATAN]\e[0m $*"; }
die()  { echo -e "\e[1;31m[GAGAL]\e[0m $*" >&2; exit 1; }

rand_pass() { tr -dc 'A-Za-z0-9' </dev/urandom | head -c 16; echo; }
new_uuid()  { cat /proc/sys/kernel/random/uuid; }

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

# ---------- Pemeriksaan awal ----------
[[ $EUID -eq 0 ]] || die "Script harus dijalankan sebagai root. Login sebagai root lalu ulangi."
cek_izin
[[ -r /etc/os-release ]] || die "Tidak bisa membaca /etc/os-release."
# shellcheck disable=SC1091
. /etc/os-release
case "${ID:-}:${VERSION_ID:-}" in
  ubuntu:22.04|ubuntu:24.04|debian:11|debian:12) ;;
  *) die "OS tidak didukung: ${PRETTY_NAME:-tidak dikenal}. Pakai Ubuntu 22.04/24.04 atau Debian 11/12." ;;
esac
command -v systemctl >/dev/null 2>&1 || die "systemd tidak ditemukan. Script ini butuh systemd."
ARCH="$(uname -m)"
case "$ARCH" in
  x86_64)  XRAY_ARCH="64";      HY_ARCH="amd64" ;;
  aarch64) XRAY_ARCH="arm64-v8a"; HY_ARCH="arm64" ;;
  *) die "Arsitektur tidak didukung: $ARCH (hanya x86_64 dan aarch64)." ;;
esac

# Port yang wajib bebas (kalau sudah dipakai layanan kita sendiri, lanjut)
check_port() {
  local port="$1" proto="$2" owner=""
  if command -v ss >/dev/null 2>&1; then
    owner="$(ss -lntup 2>/dev/null | awk -v p=":$port" '$5 ~ p"$" {print $NF}' | head -1)"
  fi
  if [[ -n "$owner" ]] && ! grep -qiE 'xray|nginx|hysteria|sshd|dropbear|wireguard|python3|badvpn|iodined' <<<"$owner"; then
    die "Port $port/$proto sudah dipakai proses lain: $owner. Hentikan dulu layanan itu, lalu ulangi install."
  fi
}
for p in 80 443 109 143 8080 8388; do check_port "$p" tcp; done
check_port 51820 udp
check_port 7300 udp

# ---------- Pertanyaan interaktif ----------
echo "============================================================"
echo "  INSTALLER SCRIPT VPS PROFESIONAL"
echo "  Server ini harus VPS milik Anda sendiri."
echo "============================================================"
if [[ -f "$STATE_FILE" ]]; then
  warn "Installasi sebelumnya terdeteksi di $APP_DIR."
  read -rp "Lanjutkan install ulang/perbaikan? Akun lama dipertahankan. [ya/tidak]: " ans
  [[ "$ans" == "ya" ]] || die "Dibatalkan oleh pengguna."
  # shellcheck disable=SC1090
  . "$STATE_FILE" || true
  DOMAIN="${SAVED_DOMAIN:-}"
  EMAIL="${SAVED_EMAIL:-}"
fi

echo
echo "Domain dipakai untuk SSL Let's Encrypt dan Xray 443."
echo "Arahkan dulu record A domain ke IP VPS ini sebelum lanjut."
echo "Domain boleh dikosongkan, tapi SSL resmi tidak bisa dibuat;"
echo "script akan memakai sertifikat self-signed (aplikasi akan"
echo "menampilkan peringatan sertifikat). Untuk hasil terbaik,"
echo "isi domain yang sudah mengarah ke VPS ini."
read -rp "Domain (contoh: vps.contoh.com) [${DOMAIN:-kosong}]: " input_domain
[[ -n "$input_domain" ]] && DOMAIN="$input_domain"
if [[ -n "$DOMAIN" ]]; then
  if ! [[ "$DOMAIN" =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]]; then
    die "Format domain tidak valid: $DOMAIN"
  fi
  read -rp "Email untuk Let's Encrypt (notifikasi sertifikat) [${EMAIL:-}]: " input_email
  [[ -n "$input_email" ]] && EMAIL="$input_email"
  [[ "$EMAIL" == *"@"* ]] || die "Email tidak valid. Let's Encrypt butuh email yang benar."
fi

echo
echo "SlowDNS (iodine) itu lambat, hanya untuk keadaan darurat,"
echo "dan butuh subdomain NS yang didelegasikan ke VPS ini."
read -rp "Pasang SlowDNS opsional? [ya/tidak] (default tidak): " ans
if [[ "$ans" == "ya" ]]; then
  USE_SLOWDNS="ya"
  read -rp "Subdomain NS untuk SlowDNS (contoh: ns.contoh.com): " SLOWDNS_NS
  [[ "$SLOWDNS_NS" =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] || die "Subdomain NS tidak valid."
fi

PUBLIC_IP="$(curl -fsS4 --max-time 10 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
[[ -n "$PUBLIC_IP" ]] || die "Tidak bisa mendeteksi IP publik VPS."
info "IP publik VPS: $PUBLIC_IP"
if [[ -n "$DOMAIN" ]]; then
  RESOLVED="$(getent hosts "$DOMAIN" | awk '{print $1}' | head -1 || true)"
  if [[ -n "$RESOLVED" && "$RESOLVED" != "$PUBLIC_IP" ]]; then
    warn "Domain $DOMAIN saat ini mengarah ke $RESOLVED, bukan $PUBLIC_IP."
    warn "SSL Let's Encrypt kemungkinan gagal. Perbaiki record A dulu."
    read -rp "Tetap lanjut? [ya/tidak]: " ans
    [[ "$ans" == "ya" ]] || die "Dibatalkan. Arahkan domain ke $PUBLIC_IP lalu ulangi."
  fi
fi

# ---------- Paket dasar ----------
info "Update sistem dan pasang paket dasar (bisa beberapa menit)..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -y || die "apt-get update gagal. Cek koneksi internet VPS."
apt-get upgrade -y || warn "apt-get upgrade ada yang gagal, lanjut dengan paket yang ada."
apt-get install -y curl wget unzip zip jq qrencode ufw fail2ban nginx \
  dropbear wireguard-tools iptables iproute2 python3 openssl ca-certificates \
  gnupg lsb-release cron logrotate net-tools dnsutils speedtest-cli \
  || die "Gagal memasang paket dasar."
# Paket opsional: kegagalan tidak menghentikan installer
apt-get install -y badvpn || warn "Paket badvpn tidak tersedia, UDPGW akan dilewati."
if [[ "$USE_SLOWDNS" == "ya" ]]; then
  apt-get install -y iodine || { warn "Paket iodine gagal dipasang, SlowDNS dilewati."; USE_SLOWDNS="tidak"; }
fi
if [[ -n "$DOMAIN" ]]; then
  apt-get install -y certbot python3-certbot-nginx || warn "Certbot gagal dipasang, SSL akan memakai self-signed."
fi

# ---------- Timezone & BBR ----------
timedatectl set-timezone Asia/Makassar 2>/dev/null || ln -sf /usr/share/zoneinfo/Asia/Makassar /etc/localtime
log "Timezone: Asia/Makassar"
cat >/etc/sysctl.d/99-vps-pro.conf <<'EOF'
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
fs.file-max = 1000000
net.core.rmem_max = 16777216
net.core.wmem_max = 16777216
EOF
sysctl --system >/dev/null 2>&1 || warn "Sebagian sysctl gagal diterapkan."
if sysctl net.ipv4.tcp_congestion_control 2>/dev/null | grep -q bbr; then
  log "TCP BBR aktif"
else
  warn "BBR belum aktif (kernel mungkin belum mendukung), koneksi tetap jalan tanpa BBR."
fi

# ---------- Direktori & database akun ----------
mkdir -p "$APP_DIR" /var/log/vps-pro
touch "$DB_FILE"
chmod 700 "$APP_DIR"; chmod 600 "$DB_FILE"
cat >"$STATE_FILE" <<EOF
SAVED_DOMAIN="$DOMAIN"
SAVED_EMAIL="$EMAIL"
SAVED_SLOWDNS="$USE_SLOWDNS"
SAVED_SLOWDNS_NS="$SLOWDNS_NS"
SAVED_IP="$PUBLIC_IP"
EOF
chmod 600 "$STATE_FILE"

# Akun awal dibuat hanya kalau database masih kosong (idempoten)
if [[ ! -s "$DB_FILE" ]]; then
  EXP="$(date -d '+30 days' +%F)"
  {
    echo "vmess|user1|$(new_uuid)|$EXP"
    echo "vless|user1|$(new_uuid)|$EXP"
    echo "trojan|user1|$(rand_pass)|$EXP"
    echo "shadowsocks|user1|$(rand_pass)|$EXP"
  } >>"$DB_FILE"
  log "Akun awal VMess/VLESS/Trojan/Shadowsocks dibuat (user1, 30 hari)."
fi
get_cred() { awk -F'|' -v p="$1" '$1==p {print $3; exit}' "$DB_FILE"; }
VMESS_UUID="$(get_cred vmess)"; VLESS_UUID="$(get_cred vless)"
TROJAN_PASS="$(get_cred trojan)"; SS_PASS="$(get_cred shadowsocks)"

# ---------- SSH & Dropbear ----------
info "Mengatur SSH (22) dan Dropbear (109, 143)..."
mkdir -p /etc/ssh/sshd_config.d
cat >/etc/ssh/sshd_config.d/99-vps-pro.conf <<'EOF'
Port 22
PermitRootLogin prohibit-password
PasswordAuthentication yes
MaxAuthTries 5
ClientAliveInterval 120
ClientAliveCountMax 3
EOF
# Catatan: PermitRootLogin prohibit-password = root hanya pakai kunci.
# Akun SSH biasa (dibuat lewat menu) tetap bisa login password.
systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || warn "Restart SSH gagal, cek: systemctl status ssh"

cat >/etc/default/dropbear <<'EOF'
NO_START=0
DROPBEAR_PORT=109
DROPBEAR_EXTRA_ARGS="-p 143"
DROPBEAR_BANNER=""
DROPBEAR_RECEIVE_WINDOW=65536
EOF
systemctl enable dropbear >/dev/null 2>&1 || true
systemctl restart dropbear || warn "Dropbear gagal jalan, cek: systemctl status dropbear"
log "SSH 22, Dropbear 109/143"

# ---------- SSH WebSocket (proxy kecil bawaan script) ----------
info "Memasang SSH WebSocket di port 8080..."
cat >/usr/local/bin/ws-ssh.py <<'PYEOF'
#!/usr/bin/env python3
"""Proxy WebSocket sederhana ke SSH lokal (127.0.0.1:22).
Menerima upgrade WebSocket, lalu meneruskan frame biner/teks
ke koneksi SSH dan sebaliknya. Hanya untuk server sendiri."""
import asyncio, base64, hashlib, struct, sys

GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

async def read_frame(reader):
    head = await reader.readexactly(2)
    opcode = head[0] & 0x0F
    masked = head[1] & 0x80
    length = head[1] & 0x7F
    if length == 126:
        length = struct.unpack(">H", await reader.readexactly(2))[0]
    elif length == 127:
        length = struct.unpack(">Q", await reader.readexactly(8))[0]
    mask = await reader.readexactly(4) if masked else b""
    payload = await reader.readexactly(length) if length else b""
    if masked:
        payload = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
    return opcode, payload

def make_frame(payload):
    head = bytearray([0x82])
    n = len(payload)
    if n < 126:
        head.append(n)
    elif n < 65536:
        head.append(126); head += struct.pack(">H", n)
    else:
        head.append(127); head += struct.pack(">Q", n)
    return bytes(head) + payload

async def handle(reader, writer):
    try:
        request = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), 15)
        key = ""
        for line in request.decode(errors="ignore").split("\r\n"):
            if line.lower().startswith("sec-websocket-key:"):
                key = line.split(":", 1)[1].strip()
        if not key:
            writer.write(b"HTTP/1.1 400 Bad Request\r\n\r\n"); await writer.drain(); return
        accept = base64.b64encode(hashlib.sha1((key + GUID).encode()).digest()).decode()
        writer.write(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                      "Connection: Upgrade\r\nSec-WebSocket-Accept: " + accept + "\r\n\r\n").encode())
        await writer.drain()
        ssh_r, ssh_w = await asyncio.open_connection("127.0.0.1", 22)

        async def ws_to_ssh():
            try:
                while True:
                    opcode, payload = await read_frame(reader)
                    if opcode == 0x8:
                        break
                    if opcode in (0x1, 0x2, 0x0) and payload:
                        ssh_w.write(payload); await ssh_w.drain()
            except Exception:
                pass
            finally:
                try: ssh_w.close()
                except Exception: pass

        async def ssh_to_ws():
            try:
                while True:
                    data = await ssh_r.read(8192)
                    if not data:
                        break
                    writer.write(make_frame(data)); await writer.drain()
            except Exception:
                pass
            finally:
                try: writer.close()
                except Exception: pass

        await asyncio.gather(ws_to_ssh(), ssh_to_ws())
    except Exception:
        try: writer.close()
        except Exception: pass

async def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8080
    server = await asyncio.start_server(handle, "0.0.0.0", port)
    async with server:
        await server.serve_forever()

if __name__ == "__main__":
    asyncio.run(main())
PYEOF
chmod +x /usr/local/bin/ws-ssh.py
cat >/etc/systemd/system/ws-ssh.service <<'EOF'
[Unit]
Description=SSH WebSocket proxy (VPS Pro)
After=network.target ssh.service
[Service]
ExecStart=/usr/bin/python3 /usr/local/bin/ws-ssh.py 8080
Restart=always
RestartSec=3
User=nobody
NoNewPrivileges=true
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now ws-ssh || warn "SSH WebSocket gagal jalan, cek: systemctl status ws-ssh"
log "SSH WebSocket port 8080 (path bebas, contoh /ssh-ws)"

# ---------- Sertifikat SSL ----------
CERT_DIR="/etc/vps-pro/ssl"
mkdir -p "$CERT_DIR"
CERT_FILE="$CERT_DIR/fullchain.pem"
KEY_FILE="$CERT_DIR/privkey.pem"
SSL_MODE="self-signed"
if [[ -n "$DOMAIN" ]] && command -v certbot >/dev/null 2>&1; then
  info "Meminta sertifikat Let's Encrypt untuk $DOMAIN ..."
  systemctl stop nginx 2>/dev/null || true
  if certbot certonly --standalone --non-interactive --agree-tos \
       -m "$EMAIL" -d "$DOMAIN"; then
    CERT_FILE="/etc/letsencrypt/live/$DOMAIN/fullchain.pem"
    KEY_FILE="/etc/letsencrypt/live/$DOMAIN/privkey.pem"
    SSL_MODE="letsencrypt"
    log "Sertifikat Let's Encrypt berhasil untuk $DOMAIN"
  else
    warn "Let's Encrypt gagal (domain belum mengarah ke VPS ini?). Memakai self-signed dulu."
    warn "Perbaiki record A domain ke $PUBLIC_IP, lalu jalankan menu > Ganti domain/SSL."
  fi
fi
if [[ "$SSL_MODE" == "self-signed" ]]; then
  CN_NAME="${DOMAIN:-$PUBLIC_IP}"
  if [[ ! -f "$CERT_FILE" ]]; then
    openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
      -keyout "$KEY_FILE" -out "$CERT_FILE" -subj "/CN=$CN_NAME" >/dev/null 2>&1 \
      || die "Gagal membuat sertifikat self-signed."
  fi
  chmod 600 "$KEY_FILE"
  warn "SSL memakai self-signed untuk $CN_NAME. Aplikasi akan memberi peringatan sertifikat."
fi
# Simpan lokasi sertifikat untuk menu
cat >>"$STATE_FILE" <<EOF
SAVED_CERT="$CERT_FILE"
SAVED_KEY="$KEY_FILE"
SAVED_SSL_MODE="$SSL_MODE"
EOF

# ---------- Xray (sumber resmi XTLS) ----------
info "Memasang Xray dari rilis resmi XTLS..."
if ! command -v xray >/dev/null 2>&1; then
  bash -c "$(curl -fsSL https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install \
    || die "Install Xray gagal. Cek koneksi ke github.com lalu ulangi."
fi
mkdir -p /usr/local/etc/xray /var/log/xray
# Config Xray dibuat dari database akun oleh helper python yang sama
# dipakai menu, supaya tambah/hapus akun selalu konsisten.
cat >/usr/local/bin/vps-pro-xray.py <<'PYEOF'
#!/usr/bin/env python3
"""Buat config Xray dari /etc/vps-pro/users.db"""
import json, os, sys

DB = "/etc/vps-pro/users.db"
OUT = "/usr/local/etc/xray/config.json"

def load():
    users = {"vmess": [], "vless": [], "trojan": [], "shadowsocks": []}
    if os.path.exists(DB):
        for line in open(DB):
            parts = line.strip().split("|")
            if len(parts) == 4 and parts[0] in users:
                users[parts[0]].append((parts[1], parts[2]))
    return users

def ws_inbound(tag, port, protocol, clients, path):
    return {"tag": tag, "listen": "127.0.0.1", "port": port, "protocol": protocol,
            "settings": {"clients": clients},
            "streamSettings": {"network": "ws", "wsSettings": {"path": path}}}

def grpc_inbound(tag, port, protocol, clients, service):
    return {"tag": tag, "listen": "127.0.0.1", "port": port, "protocol": protocol,
            "settings": {"clients": clients},
            "streamSettings": {"network": "grpc", "grpcSettings": {"serviceName": service}}}

def main():
    u = load()
    vmess = [{"id": c, "alterId": 0, "email": n} for n, c in u["vmess"]]
    vless = [{"id": c, "email": n} for n, c in u["vless"]]
    trojan = [{"password": c, "email": n} for n, c in u["trojan"]]
    # Shadowsocks Xray: satu password per inbound, pakai akun pertama;
    # akun tambahan dibuat sebagai inbound port berikutnya (8389, dst).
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
    cfg = {
        "log": {"access": "/var/log/xray/access.log",
                "error": "/var/log/xray/error.log", "loglevel": "warning"},
        "inbounds": inbounds,
        "outbounds": [{"protocol": "freedom", "tag": "direct"},
                      {"protocol": "blackhole", "tag": "blocked"}],
        "routing": {"rules": [
            {"type": "field", "ip": ["geoip:private"], "outboundTag": "blocked"}]},
    }
    with open(OUT, "w") as f:
        json.dump(cfg, f, indent=2)
    print("config Xray ditulis ke", OUT)

if __name__ == "__main__":
    main()
PYEOF
chmod +x /usr/local/bin/vps-pro-xray.py
python3 /usr/local/bin/vps-pro-xray.py || die "Gagal membuat config Xray."
xray run -test -config "$XRAY_CFG" >/dev/null 2>&1 || warn "Uji config Xray memberi peringatan, cek /var/log/xray/error.log"
systemctl enable xray >/dev/null 2>&1 || true
systemctl restart xray || die "Xray gagal jalan. Cek: systemctl status xray dan /var/log/xray/error.log"
log "Xray jalan: VMess/VLESS/Trojan WS+gRPC (di balik Nginx 443), Shadowsocks 8388"

# ---------- Nginx 443 (TLS + reverse proxy WS/gRPC) ----------
info "Mengatur Nginx port 443 dan 80..."
SERVER_NAME="${DOMAIN:-_}"
cat >"$NGINX_SITE" <<EOF
server {
    listen 80;
    server_name $SERVER_NAME;
    location / { return 301 https://\$host\$request_uri; }
}
server {
    listen 443 ssl http2;
    server_name $SERVER_NAME;
    ssl_certificate     $CERT_FILE;
    ssl_certificate_key $KEY_FILE;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_prefer_server_ciphers on;
    client_max_body_size 100m;

    location /vmess {
        proxy_pass http://127.0.0.1:10001;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
        proxy_read_timeout 86400s;
    }
    location /vless {
        proxy_pass http://127.0.0.1:10002;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
        proxy_read_timeout 86400s;
    }
    location /trojan {
        proxy_pass http://127.0.0.1:10003;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
        proxy_read_timeout 86400s;
    }
    location /ssh-ws {
        proxy_pass http://127.0.0.1:8080;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
        proxy_read_timeout 86400s;
    }
    location /vmess-grpc {
        grpc_pass grpc://127.0.0.1:10004;
        grpc_read_timeout 86400s;
    }
    location /vless-grpc {
        grpc_pass grpc://127.0.0.1:10005;
        grpc_read_timeout 86400s;
    }
    location /trojan-grpc {
        grpc_pass grpc://127.0.0.1:10006;
        grpc_read_timeout 86400s;
    }
    location / {
        root /var/www/html;
        index index.html;
    }
}
EOF
ln -sf "$NGINX_SITE" /etc/nginx/sites-enabled/vps-pro
rm -f /etc/nginx/sites-enabled/default
mkdir -p /var/www/html
echo "<h1>Server berjalan</h1>" >/var/www/html/index.html
nginx -t || die "Config Nginx salah. Cek pesan di atas."
systemctl enable nginx >/dev/null 2>&1 || true
systemctl restart nginx || die "Nginx gagal jalan. Cek: systemctl status nginx"
log "Nginx 443 (SSL: $SSL_MODE) dan 80"

# ---------- WireGuard 51820/udp ----------
info "Memasang WireGuard port 51820/udp..."
WG_DIR="/etc/wireguard"
mkdir -p "$WG_DIR"; chmod 700 "$WG_DIR"
DEFAULT_IFACE="$(ip route show default | awk '{print $5; exit}')"
[[ -n "$DEFAULT_IFACE" ]] || DEFAULT_IFACE="eth0"
if [[ ! -f "$WG_DIR/server_private.key" ]]; then
  umask 077
  wg genkey >"$WG_DIR/server_private.key"
  wg pubkey <"$WG_DIR/server_private.key" >"$WG_DIR/server_public.key"
fi
WG_SERVER_PRIV="$(cat "$WG_DIR/server_private.key")"
WG_SERVER_PUB="$(cat "$WG_DIR/server_public.key")"
if [[ ! -f "$WG_DIR/wg0.conf" ]]; then
  cat >"$WG_DIR/wg0.conf" <<EOF
[Interface]
Address = 10.8.0.1/24
ListenPort = 51820
PrivateKey = $WG_SERVER_PRIV
PostUp = iptables -A FORWARD -i wg0 -j ACCEPT; iptables -t nat -A POSTROUTING -o $DEFAULT_IFACE -j MASQUERADE
PostDown = iptables -D FORWARD -i wg0 -j ACCEPT; iptables -t nat -D POSTROUTING -o $DEFAULT_IFACE -j MASQUERADE
EOF
  chmod 600 "$WG_DIR/wg0.conf"
fi
# Client pertama
WG_CLIENT_FILE="$APP_DIR/wg-client1.conf"
if [[ ! -f "$WG_CLIENT_FILE" ]]; then
  umask 077
  wg genkey >"$WG_DIR/client1_private.key"
  wg pubkey <"$WG_DIR/client1_private.key" >"$WG_DIR/client1_public.key"
  CLIENT_PRIV="$(cat "$WG_DIR/client1_private.key")"
  CLIENT_PUB="$(cat "$WG_DIR/client1_public.key")"
  cat >>"$WG_DIR/wg0.conf" <<EOF

# client1
[Peer]
PublicKey = $CLIENT_PUB
AllowedIPs = 10.8.0.2/32
EOF
  ENDPOINT_HOST="${DOMAIN:-$PUBLIC_IP}"
  cat >"$WG_CLIENT_FILE" <<EOF
[Interface]
PrivateKey = $CLIENT_PRIV
Address = 10.8.0.2/32
DNS = 1.1.1.1

[Peer]
PublicKey = $WG_SERVER_PUB
Endpoint = $ENDPOINT_HOST:51820
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
EOF
  chmod 600 "$WG_CLIENT_FILE"
fi
systemctl enable wg-quick@wg0 >/dev/null 2>&1 || true
systemctl restart wg-quick@wg0 || warn "WireGuard gagal jalan, cek: systemctl status wg-quick@wg0"
log "WireGuard 51820/udp, client pertama: $WG_CLIENT_FILE"

# ---------- Hysteria2 (rilis resmi apernet/hysteria) ----------
info "Memasang Hysteria2 dari github.com/apernet/hysteria ..."
HY_PASS_FILE="$APP_DIR/hysteria-password.txt"
if [[ ! -f "$HY_PASS_FILE" ]]; then
  rand_pass >"$HY_PASS_FILE"; chmod 600 "$HY_PASS_FILE"
fi
HY_PASS="$(cat "$HY_PASS_FILE")"
if ! command -v hysteria >/dev/null 2>&1; then
  HY_URL="https://github.com/apernet/hysteria/releases/latest/download/hysteria-linux-$HY_ARCH"
  if curl -fsSL "$HY_URL" -o /usr/local/bin/hysteria; then
    chmod +x /usr/local/bin/hysteria
  else
    warn "Unduh Hysteria2 gagal, layanan ini dilewati. Ulangi install untuk mencoba lagi."
  fi
fi
if command -v hysteria >/dev/null 2>&1; then
  mkdir -p /etc/hysteria
  cat >/etc/hysteria/config.yaml <<EOF
listen: :443
tls:
  cert: $CERT_FILE
  key: $KEY_FILE
auth:
  type: password
  password: "$HY_PASS"
masquerade:
  type: proxy
  proxy:
    url: https://www.google.com
    rewriteHost: true
EOF
  chmod 600 /etc/hysteria/config.yaml
  # Hysteria2 berjalan sebagai user khusus agar bisa membaca sertifikat
  id hysteria >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin hysteria || true
  chown -R hysteria:hysteria /etc/hysteria 2>/dev/null || true
  if [[ "$SSL_MODE" == "letsencrypt" && -n "$DOMAIN" ]]; then
    # Izin baca sertifikat Let's Encrypt untuk user hysteria
    setfacl -m u:hysteria:rx "/etc/letsencrypt/live/$DOMAIN" "/etc/letsencrypt/archive/$DOMAIN" 2>/dev/null || \
      warn "Izin sertifikat untuk Hysteria2 perlu diatur manual bila gagal jalan."
  fi
  cat >/etc/systemd/system/hysteria-server.service <<'EOF'
[Unit]
Description=Hysteria2 Server (VPS Pro)
After=network.target
[Service]
ExecStart=/usr/local/bin/hysteria server -c /etc/hysteria/config.yaml
Restart=always
RestartSec=3
User=hysteria
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable hysteria-server >/dev/null 2>&1 || true
  systemctl restart hysteria-server || warn "Hysteria2 gagal jalan, cek: systemctl status hysteria-server"
  log "Hysteria2 port 443/udp"
fi

# ---------- UDPGW / BadVPN 7300 ----------
if command -v badvpn-udpgw >/dev/null 2>&1; then
  cat >/etc/systemd/system/badvpn-udpgw.service <<'EOF'
[Unit]
Description=BadVPN UDPGW (VPS Pro)
After=network.target
[Service]
ExecStart=/usr/bin/badvpn-udpgw --listen-addr 127.0.0.1:7300 --max-clients 500
Restart=always
RestartSec=3
User=nobody
NoNewPrivileges=true
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable badvpn-udpgw >/dev/null 2>&1 || true
  systemctl restart badvpn-udpgw || warn "UDPGW gagal jalan, cek: systemctl status badvpn-udpgw"
  log "UDPGW/BadVPN 127.0.0.1:7300 (untuk SSH/UDP forwarding)"
else
  warn "badvpn-udpgw tidak ditemukan, UDPGW dilewati."
fi

# ---------- SlowDNS opsional (iodine) ----------
SLOWDNS_PASS=""
if [[ "$USE_SLOWDNS" == "ya" ]] && command -v iodined >/dev/null 2>&1; then
  SLOWDNS_PASS_FILE="$APP_DIR/slowdns-password.txt"
  [[ -f "$SLOWDNS_PASS_FILE" ]] || { rand_pass >"$SLOWDNS_PASS_FILE"; chmod 600 "$SLOWDNS_PASS_FILE"; }
  SLOWDNS_PASS="$(cat "$SLOWDNS_PASS_FILE")"
  cat >/etc/systemd/system/slowdns-iodine.service <<EOF
[Unit]
Description=SlowDNS iodine (VPS Pro)
After=network.target
[Service]
ExecStart=/usr/sbin/iodined -f -c -P $SLOWDNS_PASS 10.9.0.1 $SLOWDNS_NS
Restart=always
RestartSec=5
[Install]
WantedBy=multi-user.target
EOF
  systemctl daemon-reload
  systemctl enable slowdns-iodine >/dev/null 2>&1 || true
  systemctl restart slowdns-iodine || warn "SlowDNS gagal jalan. Pastikan NS $SLOWDNS_NS didelegasikan ke VPS ini dan port 53/udp bebas."
  warn "SlowDNS butuh record NS: $SLOWDNS_NS diarahkan (delegasi) ke domain yang record A-nya ke $PUBLIC_IP."
  log "SlowDNS (iodine) NS: $SLOWDNS_NS"
fi

# ---------- Firewall UFW & fail2ban ----------
info "Mengatur firewall UFW dan fail2ban..."
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
for p in 22/tcp 80/tcp 443/tcp 109/tcp 143/tcp 8080/tcp 8388/tcp 8388/udp 51820/udp 443/udp; do
  ufw allow "$p" >/dev/null
done
[[ "$USE_SLOWDNS" == "ya" ]] && ufw allow 53/udp >/dev/null
ufw --force enable >/dev/null || warn "UFW gagal diaktifkan."
cat >/etc/fail2ban/jail.d/vps-pro.local <<'EOF'
[DEFAULT]
bantime = 1h
findtime = 10m
maxretry = 5
[sshd]
enabled = true
port = 22
EOF
systemctl enable fail2ban >/dev/null 2>&1 || true
systemctl restart fail2ban || warn "fail2ban gagal jalan, cek: systemctl status fail2ban"
log "UFW aktif, fail2ban menjaga SSH"

# ---------- Pasang menu ----------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/menu.sh" ]]; then
  install -m 755 "$SCRIPT_DIR/menu.sh" /usr/local/bin/menu
  log "Perintah menu terpasang: ketik 'menu' setelah login SSH."
else
  warn "menu.sh tidak ditemukan di folder yang sama, perintah menu belum terpasang."
  warn "Unduh menu.sh lalu: install -m 755 menu.sh /usr/local/bin/menu"
fi

# ---------- Ringkasan akun ----------
HOST_SHOW="${DOMAIN:-$PUBLIC_IP}"
EXP_SHOW="$(awk -F'|' '$1=="vmess" {print $4; exit}' "$DB_FILE")"
{
  echo "============================================================"
  echo " RINGKASAN AKUN VPS - SIMPAN DI TEMPAT AMAN, JANGAN DIBAGIKAN"
  echo "============================================================"
  echo "IP VPS        : $PUBLIC_IP"
  echo "Domain        : ${DOMAIN:-(tidak ada, pakai IP)}"
  echo "SSL           : $SSL_MODE"
  echo "Tanggal       : $(date '+%F %T %Z')"
  echo
  echo "--- SSH ---"
  echo "Host: $HOST_SHOW  Port: 22 (OpenSSH), 109/143 (Dropbear)"
  echo "SSH WebSocket: $HOST_SHOW:8080 atau wss://$HOST_SHOW/ssh-ws"
  echo "Akun SSH dibuat lewat perintah: menu"
  echo "UDPGW: 127.0.0.1:7300 (diisi di aplikasi SSH client)"
  echo
  echo "--- VMess WS ---"
  echo "Address: $HOST_SHOW  Port: 443  UUID: $VMESS_UUID"
  echo "Network: ws  Path: /vmess  TLS: ya  Exp: $EXP_SHOW"
  echo "--- VMess gRPC ---"
  echo "Address: $HOST_SHOW  Port: 443  UUID: $VMESS_UUID"
  echo "Network: grpc  ServiceName: vmess-grpc  TLS: ya"
  echo
  echo "--- VLESS WS ---"
  echo "Address: $HOST_SHOW  Port: 443  UUID: $VLESS_UUID"
  echo "Network: ws  Path: /vless  TLS: ya  Exp: $EXP_SHOW"
  echo "--- VLESS gRPC ---"
  echo "Address: $HOST_SHOW  Port: 443  UUID: $VLESS_UUID"
  echo "Network: grpc  ServiceName: vless-grpc  TLS: ya"
  echo
  echo "--- Trojan WS ---"
  echo "Address: $HOST_SHOW  Port: 443  Password: $TROJAN_PASS"
  echo "Network: ws  Path: /trojan  TLS: ya  Exp: $EXP_SHOW"
  echo "--- Trojan gRPC ---"
  echo "Address: $HOST_SHOW  Port: 443  Password: $TROJAN_PASS"
  echo "Network: grpc  ServiceName: trojan-grpc  TLS: ya"
  echo
  echo "--- Shadowsocks ---"
  echo "Address: $HOST_SHOW  Port: 8388  Method: aes-256-gcm"
  echo "Password: $SS_PASS  Exp: $EXP_SHOW"
  echo
  echo "--- WireGuard ---"
  echo "Endpoint: $HOST_SHOW:51820  Config client1: $WG_CLIENT_FILE"
  echo "Lihat QR: menu > WireGuard > Lihat QR client"
  echo
  echo "--- Hysteria2 ---"
  echo "Address: $HOST_SHOW  Port: 443/udp  Password: $HY_PASS"
  if [[ "$USE_SLOWDNS" == "ya" ]]; then
    echo
    echo "--- SlowDNS (iodine) ---"
    echo "NS: $SLOWDNS_NS  Password: $SLOWDNS_PASS  IP tunnel: 10.9.0.1"
  fi
  echo
  echo "PERINGATAN: file ini berisi password dan UUID akun Anda."
  echo "Jangan upload ke GitHub publik, jangan kirim ke orang lain."
} >"$AKUN_FILE"
chmod 600 "$AKUN_FILE"

echo
echo "============================================================"
log "INSTALL SELESAI"
echo "  Ringkasan akun : $AKUN_FILE"
echo "  Buka menu      : ketik  menu"
echo "  WireGuard QR   : menu > WireGuard"
echo "  Cek layanan    : menu > Status layanan"
echo "============================================================"
if [[ "$SSL_MODE" != "letsencrypt" ]]; then
  warn "SSL masih self-signed. Arahkan domain ke $PUBLIC_IP lalu jalankan menu > Ganti domain/SSL."
fi
warn "Root sekarang hanya bisa login pakai kunci SSH (bukan password)."
warn "Pastikan kunci SSH Anda sudah terpasang sebelum keluar dari sesi ini,"
warn "atau buat akun SSH biasa lewat menu untuk login berikutnya."
