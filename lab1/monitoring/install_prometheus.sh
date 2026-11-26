#!/bin/bash
# Ставим Prometheus и добавляем в него экспортер MongoDB
set -e
source "$(dirname "$0")/../common.sh"
need_root

apt-get update
apt-get install -y prometheus

cat > /etc/prometheus/prometheus.yml <<EOF
global:
  scrape_interval: 5s

scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['localhost:9090']

  - job_name: mongodb
    static_configs:
      - targets: ['localhost:9216']
EOF

# prometheus слушает только localhost, наружу он не нужен
echo 'ARGS="--web.listen-address=127.0.0.1:9090"' > /etc/default/prometheus

systemctl enable prometheus
systemctl restart prometheus
sleep 15

echo "== Таргеты Prometheus =="
curl -s http://localhost:9090/api/v1/targets | grep -o '"scrapeUrl":"[^"]*"\|"health":"[a-z]*"'
