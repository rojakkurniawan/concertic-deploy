# Account 2

3 node, biaya US$144/bln:

- `data-01` 4 vCPU
- `rabbitmq-01` 4 vCPU
- `deployer` 4 vCPU

Versi dan lokasi:

- Terraform `1.17.1`
- Provider `linode/linode` `4.9.0`
- Region `sg-sin-2`
- Image `linode/ubuntu26.04`

## Isi VPC

| VPC            | Subnet            | CIDR           | Node                                 |
| -------------- | ----------------- | -------------- | ------------------------------------ |
| `vpc-services` | `subnet-services` | `10.10.3.0/24` | `data-01`, `rabbitmq-01`, `deployer` |

## Firewall

| Resource       | Node                     | Port masuk                                                                                               |
| -------------- | ------------------------ | -------------------------------------------------------------------------------------------------------- |
| `fw-service`   | `data-01`, `rabbitmq-01` | TCP `22`, UDP `41641` dari mana saja, TCP, UDP, ICMP, IPENCAP dari `10.10.3.0/24`                        |
| `fw-headscale` | `deployer`               | TCP `22`, TCP `443`, UDP `3478`, UDP `41641` dari mana saja, TCP, UDP, ICMP, IPENCAP dari `10.10.3.0/24` |

Port `5432`, `6379`, `5672` tidak dibuka di Cloud Firewall, aksesnya dibatasi di OS lewat `ufw allow in on tailscale0`.

## Siapkan

```powershell
cd deploy\terraform\account-2
Copy-Item terraform.tfvars.example terraform.tfvars
```

Isi `terraform.tfvars` dengan token akun 2 dan isi `deploy\private\ssh-key\id_ed25519.pub`.

## Init

Set proxy satu kali di terminal, lalu jalankan command seperti biasa.

```powershell
$env:HTTPS_PROXY = "socks5h://<user>:<pass>@<host>:<port>"
$env:HTTP_PROXY  = $env:HTTPS_PROXY
$env:NO_PROXY    = "localhost,127.0.0.1"

terraform init
```

## Plan

```powershell
terraform plan -out="plan.bin"
```

## Apply

```powershell
terraform apply "plan.bin"
```

## Output

Tidak butuh proxy, hanya membaca state lokal.

```powershell
terraform output nodes
terraform output -raw ssh_config
```

## Destroy

```powershell
terraform destroy
```

## Catatan

- Proxy berlaku untuk seluruh sesi terminal, reset dengan `Remove-Item Env:HTTPS_PROXY, Env:HTTP_PROXY`.
- Akses node hanya lewat SSH key, tanpa password root.
- `terraform destroy` menghapus disk permanen.
