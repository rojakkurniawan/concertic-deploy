Dari folder `deploy`.

`curl -fsSL https://get.docker.com | sudo sh`

```powershell
ssh -i private\ssh-key\id_ed25519 root@104.64.220.13 "mkdir -p /opt/services"
scp -i private\ssh-key\id_ed25519 -r services\auth services\event services\order services\mailpit root@104.64.220.13:/opt/services/
```

Di `data-01`:

```bash
cd /opt/services
docker compose -f auth/docker-compose.yml up -d
docker compose -f event/docker-compose.yml up -d
docker compose -f order/docker-compose.yml up -d
docker compose -f mailpit/docker-compose.yml up -d
```

RabbitMQ ke `rabbitmq-01`:

```powershell
ssh -i private\ssh-key\id_ed25519 root@104.64.220.14 "mkdir -p /opt/services"
scp -i private\ssh-key\id_ed25519 -r services\rabbitmq root@104.64.220.14:/opt/services/
```

Di `rabbitmq-01`:

```bash
docker compose -f /opt/services/rabbitmq/docker-compose.yml up -d
```
