# Install Headscale

## 1. Install paket Headscale

Unduh dan pasang paket `.deb` sesuai arsitektur server.

```sh
HEADSCALE_VERSION="0.29.7"
HEADSCALE_ARCH="$(dpkg --print-architecture)"
wget --output-document=headscale.deb \
 "https://github.com/juanfont/headscale/releases/download/v${HEADSCALE_VERSION}/headscale_${HEADSCALE_VERSION}_linux_${HEADSCALE_ARCH}.deb"

sudo apt install ./headscale.deb

headscale version
```

## 2. Konfigurasi Headscale

Edit `/etc/headscale/config.yaml` lalu isi URL server dan prefix VPN.

```sh
sudo nano /etc/headscale/config.yaml
```

```yaml
server_url: https://headscale.rojakkurniawan.dev

prefixes:
  v4: 100.100.0.0/24

trusted_proxies:
  - 127.0.0.1/32
  - ::1/128
```

## 3. Aktifkan layanan Headscale

Uji konfigurasi, lalu aktifkan dan jalankan service.

```sh
sudo headscale configtest
sudo systemctl enable headscale
sudo systemctl restart headscale
sudo systemctl status headscale --no-pager
```

## 4. Install Caddy

Pasang reverse proxy untuk HTTPS ke Headscale.

```sh
sudo apt install -y caddy
sudo nano /etc/caddy/Caddyfile
```

Ganti seluruh blok `:80 { ... }` dengan konfigurasi berikut. Komentar yang diawali `#` boleh tetap ada.

```caddy
headscale.rojakkurniawan.dev {
    reverse_proxy 127.0.0.1:8080 {
        header_up True-Client-IP {remote_host}
        header_up X-Real-IP {remote_host}
    }
}
```

```sh
sudo caddy fmt --overwrite /etc/caddy/Caddyfile
sudo caddy validate --config /etc/caddy/Caddyfile
sudo systemctl enable --now caddy
sudo systemctl reload caddy
```

## 5. Buat user dan preauth key

Buat user Headscale, lalu buat kunci pendaftaran node.

```sh
sudo headscale users create infra
sudo headscale users list
sudo headscale preauthkeys create --user 1 # 1 id user headscale
```

## 6. Cek endpoint dan daftar node

Pastikan health Headscale hidup, lalu daftar node dengan Tailscale.

```sh
curl -i https://headscale.rojakkurniawan.dev/health
```

```sh
curl -fsSL https://tailscale.com/install.sh | sh
```

```sh
sudo tailscale up --login-server=https://headscale.rojakkurniawan.dev --authkey=KUNCI_BARU_UNTUK_NODE_INI
```

```sh
sudo headscale nodes list
sudo headscale users list

tailscale status
tailscale ip -4
tailscale ping IP_VPN_NODE
```

## 7. Daftarkan semua node lewat SSH

Script ini memasang Tailscale di setiap node dan mengecek IP VPN-nya.

```sh
(
set -euo pipefail

HEADSCALE_URL="https://headscale.rojakkurniawan.dev"
USER_ID="1"
SSH_KEY="/root/.ssh/id_ed25519"

SSH_OPTIONS=(
  -i "$SSH_KEY"
  -o BatchMode=yes
  -o ConnectTimeout=15
  -o StrictHostKeyChecking=accept-new
)

[[ -f "$SSH_KEY" ]] || {
  echo "Kunci SSH tidak ditemukan: $SSH_KEY"
  exit 1
}

headscale configtest

for ENTRY in \
  "control-plane-01 104.64.223.52 100.100.0.2" \
  "worker-01 104.64.211.39 100.100.0.3" \
  "worker-02 172.236.151.93 100.100.0.4" \
  "worker-03 104.64.204.116 100.100.0.5" \
  "data-01 104.64.220.13 100.100.0.6" \
  "rabbitmq-01 104.64.220.14 100.100.0.7"
do
  read -r NODE_NAME PUBLIC_IP EXPECTED_IP <<< "$ENTRY"

  echo
  echo "Memproses $NODE_NAME ($PUBLIC_IP)..."

  # Pastikan SSH berhasil sebelum membuat kunci pendaftaran.
  ssh "${SSH_OPTIONS[@]}" "root@$PUBLIC_IP" true

  AUTH_KEY="$(headscale preauthkeys create --user "$USER_ID")"

  [[ "$AUTH_KEY" == hskey-auth-* ]] || {
    echo "Gagal mendapatkan kunci pendaftaran."
    exit 1
  }

  # Kirim kunci melalui koneksi SSH, tanpa mencetaknya.
  {
    printf 'AUTH_KEY=%q\n' "$AUTH_KEY"

    cat <<'REMOTE_SCRIPT'
set -euo pipefail

NODE_NAME="$1"
HEADSCALE_URL="$2"
EXPECTED_IP="$3"

hostnamectl set-hostname "$NODE_NAME"

if ! command -v tailscale >/dev/null 2>&1; then
  apt-get update
  apt-get install -y curl ca-certificates
  curl -fsSL https://tailscale.com/install.sh | sh
fi

systemctl enable --now tailscaled

timeout 120s tailscale up \
  --login-server="$HEADSCALE_URL" \
  --authkey="$AUTH_KEY" \
  --hostname="$NODE_NAME"

unset AUTH_KEY

ACTUAL_IP="$(tailscale ip -4)"
echo "$NODE_NAME mendapat IP: $ACTUAL_IP"

if [[ "$ACTUAL_IP" != "$EXPECTED_IP" ]]; then
  echo "BERHENTI: IP yang diharapkan adalah $EXPECTED_IP."
  echo "Periksa daftar node sebelum melanjutkan."
  exit 1
fi
REMOTE_SCRIPT
  } | ssh "${SSH_OPTIONS[@]}" "root@$PUBLIC_IP" \
        bash -s -- "$NODE_NAME" "$HEADSCALE_URL" "$EXPECTED_IP"

  unset AUTH_KEY
  echo "Selesai: $NODE_NAME"
done

echo
echo "Semua node berhasil didaftarkan."
headscale nodes list
)
```

## 8. Update `/etc/hosts` dari deployer

Buat `hosts.sh`, lalu jalankan dari deployer untuk menyamakan hostname antar node.

```sh
nano hosts.sh
```

```sh
#!/bin/bash
set -euo pipefail

ssh_opts="-o BatchMode=yes -o StrictHostKeyChecking=accept-new -i /root/.ssh/id_ed25519"

hosts_a1='10.10.1.11 control-plane-01
10.10.2.11 worker-01
10.10.2.12 worker-02
10.10.2.13 worker-03
100.100.0.6 data-01
100.100.0.7 rabbitmq-01
100.100.0.1 deployer'

hosts_a2='100.100.0.2 control-plane-01
100.100.0.3 worker-01
100.100.0.4 worker-02
100.100.0.5 worker-03
10.10.3.11 data-01
10.10.3.12 rabbitmq-01
10.10.3.13 deployer'

apply() {
  name=$1
  ip=$2
  body=$3
  ssh $ssh_opts root@"$ip" "cat > /etc/hosts" <<EOF
127.0.0.1 localhost
127.0.1.1 $name

$body
EOF
}

apply control-plane-01 100.100.0.2 "$hosts_a1"
apply worker-01        100.100.0.3 "$hosts_a1"
apply worker-02        100.100.0.4 "$hosts_a1"
apply worker-03        100.100.0.5 "$hosts_a1"
apply data-01          100.100.0.6 "$hosts_a2"
apply rabbitmq-01      100.100.0.7 "$hosts_a2"
apply deployer          100.100.0.1 "$hosts_a2"
```

```sh
bash hosts.sh
```
