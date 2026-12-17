# Setup hostname dan hosts

## 1. Salin private key ke deployer

Salin key SSH ke deployer bootstrap supaya node lain bisa diakses.

```sh
scp -i private\ssh-key\id_ed25519 private\ssh-key\id_ed25519 root@104.64.220.12:/root/.ssh/id_ed25519

ssh root@104.64.220.12 -i .\private\ssh-key\id_ed25519
chmod 600 ~/.ssh/id_ed25519
```

## 2. Buat skrip hostname

Simpan skrip berikut di deployer sebagai `setup.sh`.

```sh
#!/bin/bash
set -euo pipefail

ssh_opts="-o BatchMode=yes -o StrictHostKeyChecking=accept-new -i /root/.ssh/id_ed25519"

hosts_a1='10.10.1.11 control-plane-01
10.10.2.11 worker-01
10.10.2.12 worker-02
10.10.2.13 worker-03
104.64.220.13 data-01
104.64.220.14 rabbitmq-01
104.64.220.12 deployer'

hosts_a2='104.64.223.52 control-plane-01
104.64.211.39 worker-01
172.236.151.93 worker-02
104.64.204.116 worker-03
10.10.3.11 data-01
10.10.3.12 rabbitmq-01
10.10.3.13 deployer'

apply() {
  name=$1
  ip=$2
  body=$3
  ssh $ssh_opts root@"$ip" "hostnamectl set-hostname $name"
  ssh $ssh_opts root@"$ip" "cat > /etc/hosts" <<EOF
127.0.0.1 localhost
127.0.1.1 $name

$body
EOF
}

apply control-plane-01 104.64.223.52  "$hosts_a1"
apply worker-01        104.64.211.39  "$hosts_a1"
apply worker-02        172.236.151.93 "$hosts_a1"
apply worker-03        104.64.204.116 "$hosts_a1"
apply data-01          104.64.220.13  "$hosts_a2"
apply rabbitmq-01      104.64.220.14  "$hosts_a2"
apply deployer         104.64.220.12  "$hosts_a2"
```

## 3. Jalankan skrip

Set hostname dan isi `/etc/hosts` di semua node.

```sh
bash setup.sh
```
