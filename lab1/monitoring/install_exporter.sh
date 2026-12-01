#!/bin/bash
# Ставим percona mongodb_exporter и подключаем его к нашей MongoDB
set -e
source "$(dirname "$0")/../common.sh"
need_root

echo "== Создаем пользователя для экспортера =="
msh admin --eval "
    if (!db.getUser('$EXPORTER_USER')) {
        db.createUser({
            user: '$EXPORTER_USER',
            pwd: '$EXPORTER_PASS',
            roles: [
                {role: 'clusterMonitor', db: 'admin'},
                {role: 'read', db: 'local'}
            ]
        });
        print('создан пользователь $EXPORTER_USER');
    } else {
        print('пользователь $EXPORTER_USER уже есть');
    }
"

echo "== Скачиваем экспортер $EXPORTER_VERSION =="
cd /tmp
ARCH=$(dpkg --print-architecture)   # amd64 или arm64
NAME="mongodb_exporter-$EXPORTER_VERSION.linux-$ARCH"
curl -fsSL -o exporter.tar.gz \
    "https://github.com/percona/mongodb_exporter/releases/download/v$EXPORTER_VERSION/$NAME.tar.gz"
tar -xzf exporter.tar.gz
cp "$NAME/mongodb_exporter" /usr/local/bin/mongodb_exporter
chmod +x /usr/local/bin/mongodb_exporter
rm -rf exporter.tar.gz "$NAME"

echo "== Создаем systemd сервис =="
cat > /etc/systemd/system/mongodb_exporter.service <<EOF
[Unit]
Description=MongoDB Exporter
After=network.target mongod.service

[Service]
User=nobody
Environment=MONGODB_URI=mongodb://$EXPORTER_USER:$EXPORTER_PASS@$MONGO_HOST:$MONGO_PORT/admin
ExecStart=/usr/local/bin/mongodb_exporter --web.listen-address=127.0.0.1:9216 --collector.diagnosticdata --collector.dbstats --collector.collstats --compatible-mode
Restart=always

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable mongodb_exporter
systemctl restart mongodb_exporter
sleep 3

echo "== Проверка =="
curl -s http://localhost:9216/metrics | grep "^mongodb_up"
