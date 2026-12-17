# Account 1

4 node, biaya US$168/bln:

- `control-plane-01` 2 vCPU
- `worker-01` 4 vCPU
- `worker-02` 4 vCPU
- `worker-03` 4 vCPU

Versi dan lokasi:

- Terraform `1.17.1`
- Provider `linode/linode` `4.9.0`
- Region `sg-sin-2`
- Image `linode/ubuntu26.04`

## Isi VPC

| VPC              | Subnet                 | CIDR           | Node               |
| ---------------- | ---------------------- | -------------- | ------------------ |
| `vpc-kubernetes` | `subnet-control-plane` | `10.10.1.0/24` | `control-plane-01` |
| `vpc-kubernetes` | `subnet-worker`        | `10.10.2.0/24` | `worker-01..03`    |

## Firewall

| Resource           | Node               | Port masuk                                                                                           |
| ------------------ | ------------------ | ---------------------------------------------------------------------------------------------------- |
| `fw-control-plane` | `control-plane-01` | TCP `22`, UDP `41641` dari mana saja, TCP, UDP, ICMP, IPENCAP dari `10.10.1.0/24` dan `10.10.2.0/24` |
| `fw-worker`        | `worker-01..03`    | TCP `22`, UDP `41641` dari mana saja, TCP, UDP, ICMP, IPENCAP dari `10.10.1.0/24` dan `10.10.2.0/24` |

## Siapkan

```powershell
cd deploy\terraform\account-1
Copy-Item terraform.tfvars.example terraform.tfvars
```

Isi `terraform.tfvars` dengan token akun 1 dan isi `deploy\private\ssh-key\id_ed25519.pub`.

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
