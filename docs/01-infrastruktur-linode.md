# Alokasi VM — Linode

Provider: Akamai Cloud (Linode). Plan **G6 Shared CPU**, region Singapore 2 (`sg-sin-2`).

## Daftar VM

| No. | VM                 | Hostname           | Plan (nama resmi) | ID plan API     | vCPU   | RAM       | Disk        | Transfer  | Harga/bulan | Akun       |
| --- | ------------------ | ------------------ | ----------------- | --------------- | ------ | --------- | ----------- | --------- | ----------- | ---------- |
| 1   | Control Plane 01   | `control-plane-01` | Linode 4 GB       | `g6-standard-2` | 2      | 4 GB      | 80 GB       | 4 TB      | US$24       | Akun 1     |
| 2   | Worker 01          | `worker-01`        | Linode 8 GB       | `g6-standard-4` | 4      | 8 GB      | 160 GB      | 5 TB      | US$48       | Akun 1     |
| 3   | Worker 02          | `worker-02`        | Linode 8 GB       | `g6-standard-4` | 4      | 8 GB      | 160 GB      | 5 TB      | US$48       | Akun 1     |
| 4   | Worker 03          | `worker-03`        | Linode 8 GB       | `g6-standard-4` | 4      | 8 GB      | 160 GB      | 5 TB      | US$48       | Akun 1     |
| 5   | PostgreSQL + Redis | `data-01`          | Linode 8 GB       | `g6-standard-4` | 4      | 8 GB      | 160 GB      | 5 TB      | US$48       | Akun 2     |
| 6   | RabbitMQ           | `rabbitmq-01`      | Linode 8 GB       | `g6-standard-4` | 4      | 8 GB      | 160 GB      | 5 TB      | US$48       | Akun 2     |
| 7   | Deployer           | `deployer`         | Linode 8 GB       | `g6-standard-4` | 4      | 8 GB      | 160 GB      | 5 TB      | US$48       | Akun 2     |
|     | **Total**          | **7 VM**           |                   |                 | **26** | **52 GB** | **1040 GB** | **34 TB** | **US$312**  | **2 akun** |

| Akun   | Isi                                              | Subtotal/bulan |
| ------ | ------------------------------------------------ | -------------- |
| Akun 1 | Control plane 01 (2 vCPU), Worker 01–03 (4 vCPU) | US$168         |
| Akun 2 | Data, RabbitMQ, Deployer (4 vCPU)                | US$144         |
|        | **Total**                                        | **US$312**     |

## Networking

### Subnet

| VPC              | Subnet                 | CIDR           | Isi                                   |
| ---------------- | ---------------------- | -------------- | ------------------------------------- |
| `vpc-kubernetes` | `subnet-control-plane` | `10.10.1.0/24` | Control plane                         |
| `vpc-kubernetes` | `subnet-worker`        | `10.10.2.0/24` | Worker                                |
| `vpc-services`   | `subnet-services`      | `10.10.3.0/24` | PostgreSQL, Redis, RabbitMQ, Deployer |

Control plane dan worker berada di VPC yang sama dengan subnet terpisah; routing antar-subnet otomatis.

### IP per Node

| Hostname           | Subnet                 | IP VPC       | IP Publik        | Akun   |
| ------------------ | ---------------------- | ------------ | ---------------- | ------ |
| `control-plane-01` | `subnet-control-plane` | `10.10.1.11` | `104.64.223.52`  | Akun 1 |
| `worker-01`        | `subnet-worker`        | `10.10.2.11` | `104.64.211.39`  | Akun 1 |
| `worker-02`        | `subnet-worker`        | `10.10.2.12` | `172.236.151.93` | Akun 1 |
| `worker-03`        | `subnet-worker`        | `10.10.2.13` | `104.64.204.116` | Akun 1 |
| `data-01`          | `subnet-services`      | `10.10.3.11` | `104.64.220.13`  | Akun 2 |
| `rabbitmq-01`      | `subnet-services`      | `10.10.3.12` | `104.64.220.14`  | Akun 2 |
| `deployer`         | `subnet-services`      | `10.10.3.13` | `104.64.220.12`  | Akun 2 |

### Firewall

Cloud Firewall dibuat di Terraform per peran, `inbound_policy = DROP`.

| Resource           | Node                                  | Dari internet                                | Dari VPC                                               |
| ------------------ | ------------------------------------- | -------------------------------------------- | ------------------------------------------------------ |
| `fw-control-plane` | `control-plane-01`                    | TCP `22`, UDP `41641`                        | TCP, UDP, ICMP, IPENCAP `10.10.1.0/24`, `10.10.2.0/24` |
| `fw-worker`        | `worker-01`, `worker-02`, `worker-03` | TCP `22`, UDP `41641`                        | TCP, UDP, ICMP, IPENCAP `10.10.1.0/24`, `10.10.2.0/24` |
| `fw-service`       | `data-01`, `rabbitmq-01`              | TCP `22`, UDP `41641`                        | TCP, UDP, ICMP, IPENCAP `10.10.3.0/24`                 |
| `fw-headscale`     | `deployer`                            | TCP `22`, TCP `443`, UDP `3478`, UDP `41641` | TCP, UDP, ICMP, IPENCAP `10.10.3.0/24`                 |

- UDP `41641` untuk Tailscale. Database (`5432`, `6379`, `5672`) hanya lewat interface `tailscale0` di dalam OS.
- TCP `443` dan UDP `3478` di `deployer` untuk API Headscale, DERP, dan STUN.
- SSH terbuka dari internet karena IP mesin pengelola belum tetap.

### Headscale

| Komponen         | Penempatan                                             |
| ---------------- | ------------------------------------------------------ |
| Headscale        | `deployer` (Akun 2)                                    |
| Endpoint HTTPS   | `https://headscale.rojakkurniawan.dev` menuju `104.64.220.12` |
| Client Tailscale | Seluruh 7 VPS                                          |
| DERP             | Relay cadangan, ditentukan saat implementasi           |

| Hostname           | IP Tailscale  |
| ------------------ | ------------- |
| `control-plane-01` | `100.100.0.2` |
| `worker-01`        | `100.100.0.3` |
| `worker-02`        | `100.100.0.4` |
| `worker-03`        | `100.100.0.5` |
| `data-01`          | `100.100.0.6` |
| `rabbitmq-01`      | `100.100.0.7` |
| `deployer`         | `100.100.0.1` |

IP Tailscale dipakai untuk komunikasi lintas akun (worker ke database dan broker).
