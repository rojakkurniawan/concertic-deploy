# Deployment Concertic

Urutan pengerjaan dari nol.

| No. | Dokumen | Isi |
| --- | --- | --- |
| 1 | `docs/01-infrastruktur-linode.md` | Alokasi VM, subnet, dan IP. Terraform ada di `terraform/`. |
| 2 | `docs/02-headscale.md` | Jaringan Headscale/Tailscale. |
| 3 | `docs/03-hostname-hosts.md` | Hostname dan `/etc/hosts` semua node. |
| 4 | `docs/04-kubespray.md` | Pemasangan Kubernetes dengan Kubespray. |
| 5 | `docs/05-layanan-data.md` | PostgreSQL, Redis, Mailpit, dan RabbitMQ. Berkas Compose ada di `services/`. |
| 6 | `docs/06-build-image.md` | Build dan push image ke GHCR. |
| 7 | `k8s/README.md` | Pemasangan aplikasi, ingress, dan monitoring. |

## Struktur

```
deploy/
├─ docs/            # panduan berurutan
├─ terraform/       # account-1 dan account-2
├─ services/        # Docker Compose di luar cluster
├─ k8s/
│  ├─ app/          # secret, migrasi, layanan, ingress
│  └─ autoscaling/  # HPA dan KEDA, pasang salah satu saja
└─ private/         # key SSH dan catatan rahasia lokal, tidak masuk git
```

Perintah di dokumen dijalankan dari folder `deploy`, kecuali dinyatakan lain.
