# Concertic di Kubernetes

Postgres, Redis, dan Mailpit di `100.100.0.6`. RabbitMQ di `100.100.0.7`.

## Buat namespace dan secret GHCR

```sh
# Buat namespace aplikasi
kubectl create namespace concertic-be
# Simpan token GHCR supaya cluster bisa pull image
kubectl create secret docker-registry ghcr --namespace concertic-be --docker-server=ghcr.io --docker-username=rojakkurniawan --docker-password=""
```

## Pasang secret, migrasi, dan layanan

Samakan `JWT_SECRET` di `app/secret.yaml` untuk Auth, Event, dan Order. Minimal 32 karakter. `ServiceMonitor` tetap di berkas tiap layanan.

```sh
kubectl apply -f app/secret.yaml -f app/migrate.yaml
kubectl wait --for=condition=complete job --all -n concertic-be
kubectl apply -f app/auth.yaml -f app/event.yaml -f app/order.yaml -f app/notification.yaml
```

## Traefik, ingress, dan DNS

```sh
# Pasang Traefik di NodePort 30090
helm upgrade --install traefik traefik --repo https://traefik.github.io/charts --namespace traefik --create-namespace --set service.spec.type=NodePort --set ports.web.exposedPort=80 --set ports.web.nodePort=30090 --set ports.websecure.expose.default=false
# Arahkan path /v1 ke service
kubectl apply -f app/ingress.yaml
```

Caddy di deployer. DNS `concertic.rojakkurniawan.dev` ke `104.64.220.12`.

```caddy
concertic.rojakkurniawan.dev {
	reverse_proxy 100.100.0.3:30090 100.100.0.4:30090 100.100.0.5:30090
}
```

`https://concertic.rojakkurniawan.dev/v1/auth/register`

## Daftarkan metrics ke Prometheus

`ServiceMonitor` tiap layanan ada di `app/auth.yaml`, `app/event.yaml`, `app/order.yaml`, dan `app/notification.yaml`. Prometheus mengambil `GET /metrics` pada port `http`. Label `release: kube-prometheus-stack` membuat kube-prometheus-stack memilih monitor itu.

## Apply dan delete dari file

Perintah ini membaca file di folder ini.

```sh
# Hapus namespace beserta semua resource di dalamnya
kubectl delete namespace concertic-be
# Hapus resource yang tertulis di file, namespace tetap ada
kubectl delete -f app/secret.yaml -f app/migrate.yaml -f app/auth.yaml -f app/event.yaml -f app/order.yaml -f app/notification.yaml -f app/ingress.yaml
# Hapus autoscaler CPU/memory
kubectl delete -f autoscaling/order-hpa.yaml
# Hapus autoscaler antrian RabbitMQ
kubectl delete -f autoscaling/order-keda.yaml
# Pasang ulang secret, migrasi, layanan, dan ingress
kubectl apply -f app/secret.yaml -f app/migrate.yaml -f app/auth.yaml -f app/event.yaml -f app/order.yaml -f app/notification.yaml -f app/ingress.yaml
# Pasang HPA. Jangan dipakai bareng KEDA
kubectl apply -f autoscaling/order-hpa.yaml
# Pasang KEDA. Jangan dipakai bareng HPA
kubectl apply -f autoscaling/order-keda.yaml
```

HPA dan KEDA sama-sama menskalakan `concertic-order`. Pakai salah satu.

## Scale, rollout, HPA, dan KEDA

Tanpa file manifest.

```sh
# Turunkan order jadi 1 pod. Matikan HPA/KEDA dulu, kalau tidak akan naik lagi
kubectl scale deployment concertic-order -n concertic-be --replicas=1
# Sama untuk service lain
kubectl scale deployment concertic-auth concertic-event concertic-notification -n concertic-be --replicas=1
# Hapus HPA by name
kubectl delete hpa concertic-order-hpa -n concertic-be
# Hapus ScaledObject dan TriggerAuthentication KEDA
kubectl delete scaledobject concertic-order-keda -n concertic-be
kubectl delete triggerauthentication concertic-order-rabbitmq -n concertic-be
# Restart pod order tanpa ubah manifest
kubectl rollout restart deployment concertic-order -n concertic-be
# Tunggu rollout order selesai
kubectl rollout status deployment concertic-order -n concertic-be
# Cek status service lain
kubectl rollout status deployment concertic-auth -n concertic-be
kubectl rollout status deployment concertic-event -n concertic-be
kubectl rollout status deployment concertic-notification -n concertic-be
```

## Get, log, dan exec

```sh
# Lihat namespace dan node
kubectl get ns
kubectl get node
# Yang jalan di concertic-be
kubectl get deploy,svc,pod,job,hpa -n concertic-be
# Pod lengkap: node, IP, restart
kubectl get pod -o wide -n concertic-be
# Kenapa pod tidak ready
kubectl describe pod -l app=concertic-order -n concertic-be
kubectl get events --sort-by=.lastTimestamp -n concertic-be
# Log live, dan log container yang baru crash
kubectl logs -f deploy/concertic-order -n concertic-be
kubectl logs deploy/concertic-order --previous -n concertic-be
# Log satu container. Nama container: auth, event, order, notification
kubectl logs -f deploy/concertic-order -c order -n concertic-be
kubectl logs pod/concertic-order-xxxxx -c order --previous -n concertic-be
# Masuk ke container
kubectl exec -it deploy/concertic-order -n concertic-be -- sh
# Hapus satu pod. Deployment membuat penggantinya
kubectl delete pod -l app=concertic-order -n concertic-be
# CPU dan memory pod
kubectl top pod -n concertic-be
```
