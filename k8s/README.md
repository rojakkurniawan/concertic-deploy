# Concertic di Kubernetes

Postgres, Redis, dan Mailpit di `100.100.0.6`. RabbitMQ di `100.100.0.7`.

```sh
kubectl create namespace concertic-be
kubectl create secret docker-registry ghcr --namespace concertic-be --docker-server=ghcr.io --docker-username=rojakkurniawan --docker-password="$GHCR_TOKEN"
```

Samakan `JWT_SECRET` di `secret.yaml` untuk Auth, Event, dan Order. Minimal 32 karakter.

```sh
kubectl apply -f secret.yaml -f migrate.yaml
kubectl wait --for=condition=complete job --all -n concertic-be
kubectl apply -f auth.yaml -f event.yaml -f order.yaml -f notification.yaml
```

```sh
helm upgrade --install traefik traefik --repo https://traefik.github.io/charts --namespace traefik --create-namespace --set service.spec.type=NodePort --set ports.web.exposedPort=80 --set ports.web.nodePort=30090 --set ports.websecure.expose.default=false
kubectl apply -f ingress.yaml
```

Caddy di deployer. DNS `concertic.rojakkurniawan.dev` ke `104.64.220.12`.

```caddy
concertic.rojakkurniawan.dev {
	reverse_proxy 100.100.0.3:30090 100.100.0.4:30090 100.100.0.5:30090
}
```

`https://concertic.rojakkurniawan.dev/v1/auth/register`
