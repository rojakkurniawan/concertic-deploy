# Build dan push image

Tag `0.0.1`. Platform `linux/amd64`.

```sh
cd d:\Student\Skripsi\Code\T\concertic-auth-service
docker build --platform linux/amd64 -t ghcr.io/rojakkurniawan/concertic-auth-service:0.0.1 .
docker push ghcr.io/rojakkurniawan/concertic-auth-service:0.0.1
docker build --platform linux/amd64 --target migration -t ghcr.io/rojakkurniawan/concertic-auth-service:0.0.1-migrate .
docker push ghcr.io/rojakkurniawan/concertic-auth-service:0.0.1-migrate

cd d:\Student\Skripsi\Code\T\concertic-event-service
docker build --platform linux/amd64 -t ghcr.io/rojakkurniawan/concertic-event-service:0.0.1 .
docker push ghcr.io/rojakkurniawan/concertic-event-service:0.0.1
docker build --platform linux/amd64 --target migration -t ghcr.io/rojakkurniawan/concertic-event-service:0.0.1-migrate .
docker push ghcr.io/rojakkurniawan/concertic-event-service:0.0.1-migrate

cd d:\Student\Skripsi\Code\T\concertic-order-service
docker build --platform linux/amd64 -t ghcr.io/rojakkurniawan/concertic-order-service:0.0.1 .
docker push ghcr.io/rojakkurniawan/concertic-order-service:0.0.1
docker build --platform linux/amd64 --target migration -t ghcr.io/rojakkurniawan/concertic-order-service:0.0.1-migrate .
docker push ghcr.io/rojakkurniawan/concertic-order-service:0.0.1-migrate

cd d:\Student\Skripsi\Code\T\concertic-notification-service
docker build --platform linux/amd64 -t ghcr.io/rojakkurniawan/concertic-notification-service:0.0.1 .
docker push ghcr.io/rojakkurniawan/concertic-notification-service:0.0.1
```
