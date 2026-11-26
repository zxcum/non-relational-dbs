#!/bin/bash
# Ставим Grafana, подключаем Prometheus и загружаем дашборд
set -e
source "$(dirname "$0")/../common.sh"
need_root

echo "== Ставим Grafana =="
apt-get install -y apt-transport-https wget
mkdir -p /etc/apt/keyrings
wget -q -O - https://apt.grafana.com/gpg.key | gpg --dearmor --yes -o /etc/apt/keyrings/grafana.gpg
echo "deb [signed-by=/etc/apt/keyrings/grafana.gpg] https://apt.grafana.com stable main" \
    > /etc/apt/sources.list.d/grafana.list
apt-get update
apt-get install -y grafana

# меняем стандартный пароль admin/admin на свой
sed -i "s/^;admin_password = .*/admin_password = $GRAFANA_PASS/" /etc/grafana/grafana.ini

echo "== Источник данных =="
cat > /etc/grafana/provisioning/datasources/prometheus.yml <<EOF
apiVersion: 1
datasources:
  - name: Prometheus
    uid: prometheus
    type: prometheus
    access: proxy
    url: http://localhost:9090
    isDefault: true
EOF

echo "== Дашборд =="
cat > /etc/grafana/provisioning/dashboards/mongodb.yml <<EOF
apiVersion: 1
providers:
  - name: mongodb
    type: file
    options:
      path: /var/lib/grafana/dashboards
EOF

mkdir -p /var/lib/grafana/dashboards
cp "$LAB_DIR/monitoring/dashboard.json" /var/lib/grafana/dashboards/mongodb.json
chown -R grafana:grafana /var/lib/grafana/dashboards

systemctl daemon-reload
systemctl enable grafana-server
systemctl restart grafana-server

IP=$(hostname -I | awk '{print $1}')
echo "Grafana: http://$IP:3000 (admin / $GRAFANA_PASS)"
