```sh
git clone --branch v2.32.0 --depth 1 https://github.com/kubernetes-sigs/kubespray.git
curl -LsSf https://astral.sh/uv/install.sh | sh
source /root/.local/bin/env
uv python install 3.13
uv venv --python 3.13 /root/kubespray-venv
source /root/kubespray-venv/bin/activate
python --version
```

```
cd /root/kubespray
uv pip install -r requirements.txt
cp -rfp inventory/sample inventory/kubernetes
```

`inventory/mycluster/inventory.ini`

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

- Tambahkan di inventory/mycluster/group_vars/k8s_cluster/k8s-cluster.yml:

```yml
supplementary_addresses_in_ssl_keys:
  - 100.100.0.2
kubeconfig_localhost: true
kubectl_localhost: true
```

- Masih di dalam virtualenv yang sama:

```sh

cd /root/kubespray

ansible -i /root/kubespray/inventory/kubernetes/inventory.ini all -m ping --private-key=/root/.ssh/id_ed25519
ansible-playbook -i /root/kubespray/inventory/kubernetes/inventory.ini /root/kubespray/cluster.yml -b -v --private-key=/root/.ssh/id_ed25519

```

```

Setelah playbook selesai:

`grep server: /root/kubespray/inventory/kubernetes/artifacts/admin.conf`
Kalau yang tertulis https://10.10.1.11:6443, ganti menjadi:


https://100.100.0.2:6443
Lalu:

mkdir -p /root/.kube
cp /root/kubespray/inventory/kubernetes/artifacts/admin.conf /root/.kube/config

```

```
cp /root/kubespray/inventory/kubernetes/artifacts/kubectl /usr/local/bin/kubectl
chmod 755 /usr/local/bin/kubectl
hash -r
kubectl get nodes
```

Simpan playbook ini di deployer sebagai /root/kubespray/tailscale-pod.yml:

```
- hosts: all
  become: true
  tasks:
    - name: Pod traffic to Tailscale survives reboot
      copy:
        dest: /etc/systemd/system/pod-tailscale.service
        mode: "0644"
        content: |
          [Unit]
          Description=Send pod traffic to Tailscale
          After=tailscaled.service network-online.target
          Wants=tailscaled.service
          [Service]
          Type=oneshot
          ExecStart=/bin/sh -c 'ip rule del pref 5200; ip rule add pref 5200 from 10.233.64.0/18 lookup 52; iptables -t nat -C POSTROUTING -s 10.233.64.0/18 -o tailscale0 -j MASQUERADE 2>/dev/null || iptables -t nat -A POSTROUTING -s 10.233.64.0/18 -o tailscale0 -j MASQUERADE'
          RemainAfterExit=yes
          [Install]
          WantedBy=multi-user.target

    - name: Enable the unit
      systemd:
        name: pod-tailscale.service
        daemon_reload: true
        enabled: true
        state: started
```

```
cd /root/kubespray
source /root/kubespray-venv/bin/activate
ansible-playbook -i /root/kubespray/inventory/kubernetes/inventory.ini /root/kubespray/tailscale-pod.yml \
  --private-key=/root/.ssh/id_ed25519
```

```
Lanjut deploy @service docker db dll nya
```

tes koneksi pod

```
for target in 100.100.0.6:5432 100.100.0.6:5433 100.100.0.6:5434 100.100.0.6:6379 100.100.0.7:5672; do
  host=${target%%:*}; port=${target##*:}
  timeout 3 bash -c "echo >/dev/tcp/$host/$port" && echo "$target open" || echo "$target fail"
done
```

```
kubectl run nettest --restart=Never --image=busybox --overrides='{"spec":{"nodeName":"worker-01"}}' -- sh -c '
for target in 100.100.0.6:5432 100.100.0.6:5433 100.100.0.6:5434 100.100.0.6:6379 100.100.0.7:5672; do
  host=${target%%:*}; port=${target##*:}
  nc -w 3 "$host" "$port" && echo "$target exit:0" || echo "$target exit:1"
done'
kubectl wait --for=jsonpath='{.status.phase}'=Succeeded pod/nettest --timeout=60s
kubectl logs nettest
kubectl delete pod nettest
```

Install helm

```
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
kubectl get sc
```

```
kubectl apply -f https://raw.githubusercontent.com/rancher/local-path-provisioner/v0.0.37/deploy/local-path-storage.yaml
kubectl patch storageclass local-path -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
kubectl get sc
kubectl -n local-path-storage get pods
```

```
helm install kube-prometheus-stack \
  oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack \
  --version 93.1.0 \
  --namespace monitoring \
  --create-namespace \
  --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.storageClassName=local-path \
  --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.accessModes[0]=ReadWriteOnce \
  --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.resources.requests.storage=20Gi \
  --set grafana.persistence.enabled=true \
  --set grafana.persistence.storageClassName=local-path \
  --set grafana.persistence.size=5Gi \
  --set grafana.service.type=NodePort \
  --set grafana.service.nodePort=30080 \
  --set grafana.grafana\.ini.server.root_url=https://grafana.rojakkurniawan.dev \
  --set grafana.grafana\.ini.server.domain=grafana.rojakkurniawan.dev
```

```
kubectl get pods -n monitoring
kubectl get secret -n monitoring kube-prometheus-stack-grafana \
  -o jsonpath="{.data.admin-password}" | base64 -d; echo
```

- Serivce Exporter

```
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

```
helm install redis-exporter \
  oci://ghcr.io/prometheus-community/charts/prometheus-redis-exporter \
  --namespace monitoring \
  --set redisAddress=redis://100.100.0.6:6379 \
  --set serviceMonitor.enabled=true \
  --set serviceMonitor.labels.release=kube-prometheus-stack
```

`curl -s http://100.100.0.7:15692/metrics | head`

```
docker run -d --name node-exporter --net=host --pid=host --restart unless-stopped quay.io/prometheus/node-exporter:v1.12.1
```

```
curl -s http://100.100.0.6:9100/metrics | head
curl -s http://100.100.0.7:9100/metrics | head
```

```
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

```
kubectl get scrapeconfig -n monitoring
kubectl get scrapeconfig -n monitoring --show-labels
kubectl get prometheus -n monitoring -o yaml | grep -A5 scrapeConfig
```

```
helm upgrade kube-prometheus-stack \
  oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack \
  --version 93.1.0 \
  --namespace monitoring \
  --reuse-values \
  --set prometheus.prometheusSpec.scrapeConfigSelectorNilUsesHelmValues=true \
  --set prometheus.prometheusSpec.scrapeConfigSelector.matchLabels.release=kube-prometheus-stack
```

```
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
```

- Cocok untuk dev/skripsi; di production lebih baik perbaiki cert, bukan skip verify.

```
kubectl -n kube-system patch deployment metrics-server --type='json' -p='[
  {"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"},
  {"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-preferred-address-types=InternalIP,ExternalIP,Hostname"}
]'
```

```
helm repo add kedacore https://kedacore.github.io/charts
helm repo update
helm install keda kedacore/keda --namespace keda --create-namespace
kubectl get pods -n keda
```

```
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
