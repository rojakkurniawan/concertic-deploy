# Install Kubernetes dengan Kubespray

## 1. Siapkan Kubespray

Klon Kubespray v2.32.0 dan buat virtualenv Python 3.13.

```sh
git clone --branch v2.32.0 --depth 1 https://github.com/kubernetes-sigs/kubespray.git
curl -LsSf https://astral.sh/uv/install.sh | sh
source /root/.local/bin/env
uv python install 3.13
uv venv --python 3.13 /root/kubespray-venv
source /root/kubespray-venv/bin/activate
python --version
```

## 2. Install dependensi dan salin inventory

Pasang requirement Ansible, lalu salin inventory contoh menjadi `inventory/kubernetes`.

```sh
cd /root/kubespray
uv pip install -r requirements.txt
cp -rfp inventory/sample inventory/kubernetes
```

## 3. Isi inventory node

Simpan daftar node di `inventory/kubernetes/inventory.ini`.

```ini
[all]
control-plane-01 ansible_host=100.100.0.2 ip=10.10.1.11
worker-01        ansible_host=100.100.0.3 ip=10.10.2.11
worker-02        ansible_host=100.100.0.4 ip=10.10.2.12
worker-03        ansible_host=100.100.0.5 ip=10.10.2.13

[kube_control_plane]
control-plane-01

[etcd]
control-plane-01

[kube_node]
worker-01
worker-02
worker-03

[k8s_cluster:children]
kube_control_plane
kube_node
```

## 4. Tambah alamat API server

Tambahkan di `inventory/mycluster/group_vars/k8s_cluster/k8s-cluster.yml`.

```yml
supplementary_addresses_in_ssl_keys:
  - 100.100.0.2
kubeconfig_localhost: true
kubectl_localhost: true
```

## 5. Jalankan playbook cluster

Masih di dalam virtualenv yang sama, cek SSH lalu pasang cluster.

```sh
cd /root/kubespray

ansible -i /root/kubespray/inventory/kubernetes/inventory.ini all -m ping --private-key=/root/.ssh/id_ed25519
ansible-playbook -i /root/kubespray/inventory/kubernetes/inventory.ini /root/kubespray/cluster.yml -b -v --private-key=/root/.ssh/id_ed25519
```

## 6. Pakai kubeconfig dari deployer

Setelah playbook selesai, ganti alamat API server di `admin.conf` lalu salin ke `~/.kube/config`.

```sh
grep server: /root/kubespray/inventory/kubernetes/artifacts/admin.conf
```

Kalau yang tertulis `https://10.10.1.11:6443`, ganti menjadi:

```text
https://100.100.0.2:6443
```

```sh
mkdir -p /root/.kube
cp /root/kubespray/inventory/kubernetes/artifacts/admin.conf /root/.kube/config
```

## 7. Pasang kubectl lokal

Salin biner kubectl dari artefak Kubespray lalu cek node.

```sh
cp /root/kubespray/inventory/kubernetes/artifacts/kubectl /usr/local/bin/kubectl
chmod 755 /usr/local/bin/kubectl
hash -r
kubectl get nodes
```

## 8. Arahkan trafik pod ke Tailscale

Dua bagian, tanpa loop. `systemd-networkd` tidak menghapus aturan asing. Unit `pod-tailscale.service` bertipe `oneshot` dan ikut `tailscaled`: aturan `5200` serta `MASQUERADE` dipasang lagi setiap `tailscaled` mulai, lalu unit selesai. Perintah itu tidak diletakkan di `ExecStartPost` `tailscaled` supaya kegagalan `iptables` tidak menghentikan VPN.

Simpan playbook ini di deployer sebagai `/root/kubespray/tailscale-pod.yml`.

```yml
- hosts: all
  become: true
  tasks:
    - name: Directory for networkd drop-in
      file:
        path: /etc/systemd/networkd.conf.d
        state: directory
        mode: "0755"

    - name: Keep foreign Tailscale routes
      copy:
        dest: /etc/systemd/networkd.conf.d/99-tailscale.conf
        mode: "0644"
        content: |
          [Network]
          ManageForeignRoutes=no
          ManageForeignRoutingPolicyRules=no
      notify: restart systemd-networkd

    - name: Pod traffic to Tailscale survives reboot
      copy:
        dest: /etc/systemd/system/pod-tailscale.service
        mode: "0644"
        content: |
          [Unit]
          Description=Send pod traffic to Tailscale
          After=tailscaled.service network-online.target
          Wants=tailscaled.service
          PartOf=tailscaled.service
          [Service]
          Type=oneshot
          ExecStart=/bin/sh -c 'ip rule del pref 5200; ip rule add pref 5200 from 10.233.64.0/18 lookup 52; iptables -t nat -C POSTROUTING -s 10.233.64.0/18 -o tailscale0 -j MASQUERADE 2>/dev/null || iptables -t nat -A POSTROUTING -s 10.233.64.0/18 -o tailscale0 -j MASQUERADE'
          RemainAfterExit=yes
          [Install]
          WantedBy=tailscaled.service

    - name: Enable the unit
      systemd:
        name: pod-tailscale.service
        daemon_reload: true
        enabled: true
        state: started

  handlers:
    - name: restart systemd-networkd
      systemd:
        name: systemd-networkd
        state: restarted
```

```sh
cd /root/kubespray
source /root/kubespray-venv/bin/activate
ansible-playbook -i /root/kubespray/inventory/kubernetes/inventory.ini /root/kubespray/tailscale-pod.yml \
  --private-key=/root/.ssh/id_ed25519
```

Restart `systemd-networkd` dapat memutus SSH sesaat. Pada node yang sudah terpasang, jalankan dari deployer satu per satu. Unit loop yang lama harus sudah dihapus.

```sh
for node in control-plane-01 worker-01 worker-02 worker-03; do
  echo "== $node =="
  ssh "$node" 'bash -s' <<'EOF'
mkdir -p /etc/systemd/networkd.conf.d
cat > /etc/systemd/networkd.conf.d/99-tailscale.conf <<'CONF'
[Network]
ManageForeignRoutes=no
ManageForeignRoutingPolicyRules=no
CONF
cat > /etc/systemd/system/pod-tailscale.service <<'UNIT'
[Unit]
Description=Send pod traffic to Tailscale
After=tailscaled.service network-online.target
Wants=tailscaled.service
PartOf=tailscaled.service

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'ip rule del pref 5200; ip rule add pref 5200 from 10.233.64.0/18 lookup 52; iptables -t nat -C POSTROUTING -s 10.233.64.0/18 -o tailscale0 -j MASQUERADE 2>/dev/null || iptables -t nat -A POSTROUTING -s 10.233.64.0/18 -o tailscale0 -j MASQUERADE'
RemainAfterExit=yes

[Install]
WantedBy=tailscaled.service
UNIT
systemctl daemon-reload
systemctl reenable pod-tailscale.service
systemctl restart pod-tailscale.service
systemctl restart systemd-networkd
ip rule list | grep 5200
EOF
done
```

## 9. Deploy service data

Lanjut deploy service Docker untuk database dan komponen lain.

Buat hash password, lalu tambahkan blok ini di Caddyfile deployer. Username login adalah `concertic`.

```sh
caddy hash-password
```

```caddy
mailpit.rojakkurniawan.dev {
	basicauth {
		concertic "$2a$14$0BE0cgJYTojtwW3DC6vdCeSn3a75vNGtWI09xaYnh/Zk5c6ddqNd2"
	}
	reverse_proxy 100.100.0.6:8025
}
```

```sh
sudo caddy fmt --overwrite /etc/caddy/Caddyfile
sudo caddy validate --config /etc/caddy/Caddyfile
sudo systemctl enable --now caddy
sudo systemctl reload caddy
```

## 10. Tes koneksi dari node

Cek port Postgres, Redis, dan RabbitMQ dari node.

```sh
for target in 100.100.0.6:5432 100.100.0.6:5433 100.100.0.6:5434 100.100.0.6:6379 100.100.0.7:5672; do
  host=${target%%:*}; port=${target##*:}
  timeout 3 bash -c "echo >/dev/tcp/$host/$port" && echo "$target open" || echo "$target fail"
done
```

## 11. Tes koneksi dari pod

Jalankan pod di `worker-01` untuk memastikan pod bisa mencapai service data.

```sh
kubectl run nettest --restart=Never --image=busybox --overrides='{"spec":{"nodeName":"worker-01"}}' -- sh -c '
for target in 100.100.0.6:5432 100.100.0.6:5433 100.100.0.6:5434 100.100.0.6:6379 100.100.0.7:5672; do
  host=${target%%:*}; port=${target##*:}
  nc -w 3 "$host" "$port" && echo "$target exit:0" || echo "$target exit:1"
done'
kubectl wait --for=jsonpath='{.status.phase}'=Succeeded pod/nettest --timeout=60s
kubectl logs nettest
kubectl delete pod nettest
```

Kalau pod tidak bisa mencapai `100.100.0.6` sementara SSH worker bisa, aturan rute `5200` mungkin sudah hilang. Pasang ulang dari deployer. Setiap worker harus menampilkan `5200: from 10.233.64.0/18 lookup 52`.

```sh
for node in worker-01 worker-02 worker-03; do
  ssh "$node" 'systemctl restart pod-tailscale.service; ip rule list | grep 5200'
done
```

## 12. Install Helm

Pasang Helm lalu lihat StorageClass yang ada.

```sh
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
kubectl get sc
```

## 13. StorageClass local-path

Jadikan `local-path` sebagai StorageClass default.

```sh
kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.37/deploy/local-path-storage.yaml
kubectl patch storageclass local-path -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
kubectl get sc
kubectl -n local-path-storage get pods
```

## 14. Prometheus dan Grafana

Pasang kube-prometheus-stack dengan disk lokal dan Grafana di NodePort 30080.

```sh
helm install kube-prometheus-stack \
  oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack \
  --version 93.1.0 \
  --namespace monitoring \
  --create-namespace \
  --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.storageClassName=local-path \
  --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.accessModes[0]=ReadWriteOnce \
  --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.resources.requests.storage=25Gi \
  --set prometheus.prometheusSpec.retention=60d \
  --set grafana.persistence.enabled=true \
  --set grafana.persistence.storageClassName=local-path \
  --set grafana.persistence.size=5Gi \
  --set grafana.service.type=NodePort \
  --set grafana.service.nodePort=30080 \
  --set grafana.grafana\.ini.server.root_url=https://grafana.rojakkurniawan.dev \
  --set grafana.grafana\.ini.server.domain=grafana.rojakkurniawan.dev
```

Pada rilis yang sudah terpasang, ubah retensi dan ukuran disk bersamaan. `--reuse-values` mempertahankan pengaturan Grafana dan NodePort. Templat volume StatefulSet tidak bisa diubah, jadi StatefulSet dan PVC Prometheus dihapus lalu dibuat ulang. Data metrik yang sudah tersimpan ikut terhapus. PVC Grafana tidak dihapus.

```sh
helm upgrade kube-prometheus-stack \
  oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack \
  --version 93.1.0 \
  --namespace monitoring \
  --reuse-values \
  --set prometheus.prometheusSpec.retention=60d \
  --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.resources.requests.storage=25Gi
```

Matikan operator sebentar supaya StatefulSet tidak langsung dibuat lagi sebelum PVC lama terhapus.

```sh
kubectl scale deployment -n monitoring kube-prometheus-stack-operator --replicas=0
kubectl delete sts -n monitoring prometheus-kube-prometheus-stack-prometheus
kubectl delete pvc -n monitoring prometheus-kube-prometheus-stack-prometheus-db-prometheus-kube-prometheus-stack-prometheus-0
kubectl scale deployment -n monitoring kube-prometheus-stack-operator --replicas=1
```

```sh
kubectl get prometheus -n monitoring -o jsonpath='{.items[0].spec.retention}{"\n"}'
kubectl get pvc -n monitoring
kubectl get pods -n monitoring
kubectl get secret -n monitoring kube-prometheus-stack-grafana \
  -o jsonpath="{.data.admin-password}" | base64 -d; echo
```

Tambahkan di Caddyfile deployer.

```caddy
grafana.rojakkurniawan.dev {
	reverse_proxy {
		to 100.100.0.3:30080
		to 100.100.0.4:30080
		to 100.100.0.5:30080
	}
}
```

## 15. Exporter Postgres

Pasang exporter untuk database auth, event, dan order.

```sh
helm install postgres-exporter-auth \
  oci://ghcr.io/prometheus-community/charts/prometheus-postgres-exporter \
  --namespace monitoring \
  --set config.datasource.host=100.100.0.6 \
  --set-string config.datasource.port=5432 \
  --set config.datasource.user=concertic \
  --set config.datasource.password=concertic \
  --set config.datasource.database=concertic_auth \
  --set config.datasource.sslmode=disable \
  --set serviceMonitor.enabled=true \
  --set serviceMonitor.labels.release=kube-prometheus-stack

helm install postgres-exporter-event \
  oci://ghcr.io/prometheus-community/charts/prometheus-postgres-exporter \
  --namespace monitoring \
  --set config.datasource.host=100.100.0.6 \
  --set-string config.datasource.port=5433 \
  --set config.datasource.user=concertic \
  --set config.datasource.password=concertic \
  --set config.datasource.database=concertic_event \
  --set config.datasource.sslmode=disable \
  --set serviceMonitor.enabled=true \
  --set serviceMonitor.labels.release=kube-prometheus-stack

helm install postgres-exporter-order \
  oci://ghcr.io/prometheus-community/charts/prometheus-postgres-exporter \
  --namespace monitoring \
  --set config.datasource.host=100.100.0.6 \
  --set-string config.datasource.port=5434 \
  --set config.datasource.user=concertic \
  --set config.datasource.password=concertic \
  --set config.datasource.database=concertic_order \
  --set config.datasource.sslmode=disable \
  --set serviceMonitor.enabled=true \
  --set serviceMonitor.labels.release=kube-prometheus-stack
```

## 16. Exporter Redis

Pasang exporter Redis di node data.

```sh
helm install redis-exporter \
  oci://ghcr.io/prometheus-community/charts/prometheus-redis-exporter \
  --namespace monitoring \
  --set redisAddress=redis://100.100.0.6:6379 \
  --set serviceMonitor.enabled=true \
  --set serviceMonitor.labels.release=kube-prometheus-stack
```

## 17. Node exporter di luar cluster

Cek metrik RabbitMQ, lalu jalankan node exporter di node data dan RabbitMQ.

```sh
curl -s http://100.100.0.7:15692/metrics | head
```

```sh
docker run -d --name node-exporter --net=host --pid=host --restart unless-stopped quay.io/prometheus/node-exporter:v1.12.1
```

```sh
curl -s http://100.100.0.6:9100/metrics | head
curl -s http://100.100.0.7:9100/metrics | head
```

## 18. Scrape target di luar cluster

Daftarkan node exporter dan metrik RabbitMQ ke Prometheus.

```sh
cat <<'EOF' | kubectl apply -f -
apiVersion: monitoring.coreos.com/v1alpha1
kind: ScrapeConfig
metadata:
  name: node-exporter-external
  namespace: monitoring
  labels:
    release: kube-prometheus-stack
spec:
  jobName: node-exporter-external
  staticConfigs:
    - targets:
        - 100.100.0.6:9100
        - 100.100.0.7:9100
---
apiVersion: monitoring.coreos.com/v1alpha1
kind: ScrapeConfig
metadata:
  name: rabbitmq
  namespace: monitoring
  labels:
    release: kube-prometheus-stack
spec:
  jobName: rabbitmq
  staticConfigs:
    - targets:
        - 100.100.0.7:15692
EOF
```

Metrik per queue.

```sh
cat <<'EOF' | kubectl apply -f -
apiVersion: monitoring.coreos.com/v1alpha1
kind: ScrapeConfig
metadata:
  name: rabbitmq-per-object
  namespace: monitoring
  labels:
    release: kube-prometheus-stack
spec:
  jobName: rabbitmq-per-object
  metricsPath: /metrics/per-object
  scrapeInterval: 15s
  staticConfigs:
    - targets:
        - 100.100.0.7:15692
EOF
```

```sh
kubectl get scrapeconfig -n monitoring
kubectl get scrapeconfig -n monitoring --show-labels
kubectl get prometheus -n monitoring -o yaml | grep -A5 scrapeConfig
```

```sh
helm upgrade kube-prometheus-stack \
  oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack \
  --version 93.1.0 \
  --namespace monitoring \
  --reuse-values \
  --set prometheus.prometheusSpec.scrapeConfigSelectorNilUsesHelmValues=true \
  --set prometheus.prometheusSpec.scrapeConfigSelector.matchLabels.release=kube-prometheus-stack
```

## 19. Metrics server

Pasang metrics-server agar `kubectl top` bisa dipakai.

```sh
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
```

Lewati verifikasi sertifikat kubelet agar metrics-server bisa mengambil metrik.

```sh
kubectl -n kube-system patch deployment metrics-server --type='json' -p='[
  {"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"},
  {"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-preferred-address-types=InternalIP,ExternalIP,Hostname"}
]'
```

## 20. KEDA

Pasang KEDA, lalu aktifkan ServiceMonitor-nya ke Prometheus.

```sh
helm repo add kedacore https://kedacore.github.io/charts
helm repo update
helm install keda kedacore/keda --namespace keda --create-namespace
kubectl get pods -n keda
```

```sh
helm upgrade keda kedacore/keda \
  --namespace keda \
  --reuse-values \
  --set prometheus.operator.enabled=true \
  --set prometheus.operator.serviceMonitor.enabled=true \
  --set prometheus.operator.serviceMonitor.additionalLabels.release=kube-prometheus-stack \
  --set prometheus.metricServer.enabled=true \
  --set prometheus.metricServer.serviceMonitor.enabled=true \
  --set prometheus.metricServer.serviceMonitor.additionalLabels.release=kube-prometheus-stack
```
