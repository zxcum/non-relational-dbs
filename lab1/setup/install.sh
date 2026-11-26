#!/bin/bash
# Подготовка хоста и установка MongoDB (Ubuntu, без докера)
set -e
source "$(dirname "$0")/../common.sh"
need_root

echo "== Ставим нужные пакеты =="
apt-get update
apt-get install -y gnupg curl

# на маленькой виртуалке без swap монге может не хватить памяти
if [ -z "$(swapon --show)" ]; then
    echo "== Создаем swap 1G =="
    fallocate -l 1G /swapfile
    chmod 600 /swapfile
    mkswap /swapfile
    swapon /swapfile
    echo "/swapfile none swap sw 0 0" >> /etc/fstab
    # чтобы система не уходила в swap раньше времени
    sysctl -w vm.swappiness=10
    echo "vm.swappiness=10" > /etc/sysctl.d/99-swappiness.conf
fi

echo "== Добавляем репозиторий MongoDB $MONGO_VERSION =="
curl -fsSL "$MONGO_KEY_URL" \
    | gpg --dearmor --yes -o /usr/share/keyrings/mongodb-server-$MONGO_VERSION.gpg

echo "deb [ arch=amd64,arm64 signed-by=/usr/share/keyrings/mongodb-server-$MONGO_VERSION.gpg ] https://repo.mongodb.org/apt/ubuntu $REPO_CODENAME/mongodb-org/$MONGO_VERSION multiverse" \
    > /etc/apt/sources.list.d/mongodb-org-$MONGO_VERSION.list

echo "== Устанавливаем MongoDB =="
apt-get update
apt-get install -y mongodb-org

echo "== Запускаем и включаем автозапуск =="
systemctl daemon-reload
systemctl enable mongod
systemctl start mongod

wait_mongo

# если авторизация еще не включена - создаем админа и включаем
if ! grep -q "^security:" /etc/mongod.conf; then
    echo "== Создаем админа =="
    mongosh --quiet admin --eval "
        db.createUser({
            user: '$ADMIN_USER',
            pwd: '$ADMIN_PASS',
            roles: [{role: 'root', db: 'admin'}]
        })
    "

    echo "== Включаем авторизацию =="
    cat >> /etc/mongod.conf <<EOF

security:
  authorization: enabled
EOF
    systemctl restart mongod
    wait_mongo
fi

echo "== Готово =="
systemctl is-enabled mongod
mongod --version | head -1
