# Build dan push image

Tag `0.0.5`. Platform `linux/amd64`.

```sh
cd d:\Student\Skripsi\Code\T\concertic-auth-service
docker build --platform linux/amd64 -t ghcr.io/rojakkurniawan/concertic-auth-service:0.0.5 .
docker push ghcr.io/rojakkurniawan/concertic-auth-service:0.0.5
docker build --platform linux/amd64 --target migration -t ghcr.io/rojakkurniawan/concertic-auth-service:0.0.5-migrate .
docker push ghcr.io/rojakkurniawan/concertic-auth-service:0.0.5-migrate

cd d:\Student\Skripsi\Code\T\concertic-event-service
docker build --platform linux/amd64 -t ghcr.io/rojakkurniawan/concertic-event-service:0.0.5 .
docker push ghcr.io/rojakkurniawan/concertic-event-service:0.0.5
docker build --platform linux/amd64 --target migration -t ghcr.io/rojakkurniawan/concertic-event-service:0.0.5-migrate .
docker push ghcr.io/rojakkurniawan/concertic-event-service:0.0.5-migrate

cd d:\Student\Skripsi\Code\T\concertic-order-service
docker build --platform linux/amd64 -t ghcr.io/rojakkurniawan/concertic-order-service:0.0.5 .
docker push ghcr.io/rojakkurniawan/concertic-order-service:0.0.5
docker build --platform linux/amd64 --target migration -t ghcr.io/rojakkurniawan/concertic-order-service:0.0.5-migrate .
docker push ghcr.io/rojakkurniawan/concertic-order-service:0.0.5-migrate

cd d:\Student\Skripsi\Code\T\concertic-notification-service
docker build --platform linux/amd64 -t ghcr.io/rojakkurniawan/concertic-notification-service:0.0.5 .
docker push ghcr.io/rojakkurniawan/concertic-notification-service:0.0.5
```

Sekaligus.

```powershell
$root = "D:\Student\Skripsi\Code\T"
$tag = "0.0.5"
$services = "concertic-auth-service", "concertic-event-service", "concertic-order-service", "concertic-notification-service"
foreach ($name in $services) {
  $image = "ghcr.io/rojakkurniawan/${name}:${tag}"
  docker build --platform linux/amd64 -t $image "$root\$name"
  docker push $image
  if ($name -eq "concertic-notification-service") { continue }
  $migrate = "ghcr.io/rojakkurniawan/${name}:${tag}-migrate"
  docker build --platform linux/amd64 --target migration -t $migrate "$root\$name"
  docker push $migrate
}
```

## Hapus image Concertic di node

Turunkan pod dulu. Image yang masih dipakai pod tidak bisa dihapus.

```sh
kubectl scale deployment concertic-auth concertic-event concertic-order concertic-notification -n concertic-be --replicas=0
```

Hapus hanya image yang namanya mengandung `concertic` di setiap node.

```sh
for node in control-plane-01 worker-01 worker-02 worker-03; do
  ssh "$node" 'sudo crictl images | grep concertic | awk "{print \$1\":\"\$2}" | xargs -r sudo crictl rmi'
done
```

Naikkan lagi replika setelah image baru di-push.

```sh
kubectl scale deployment concertic-auth concertic-event concertic-order concertic-notification -n concertic-be --replicas=1
```
