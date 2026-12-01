#!/bin/bash
# Проверка доступности MongoDB
source "$(dirname "$0")/../common.sh"

OK=1

if systemctl is-active --quiet mongod; then
    echo "[OK]   сервис mongod запущен"
else
    echo "[FAIL] сервис mongod не запущен"
    OK=0
fi

if systemctl is-enabled --quiet mongod; then
    echo "[OK]   автозапуск включен"
else
    echo "[FAIL] автозапуск выключен"
    OK=0
fi

if (echo > /dev/tcp/$MONGO_HOST/$MONGO_PORT) 2>/dev/null; then
    echo "[OK]   порт $MONGO_PORT открыт"
else
    echo "[FAIL] порт $MONGO_PORT недоступен"
    OK=0
fi

PING=$(msh --eval "db.runCommand({ping: 1}).ok" 2>/dev/null)
if [ "$PING" = "1" ]; then
    echo "[OK]   сервер отвечает на ping"
    echo "       версия: $(msh --eval 'db.version()')"
    echo "       uptime: $(msh --eval 'db.serverStatus().uptime') сек"
else
    echo "[FAIL] сервер не отвечает на ping"
    OK=0
fi

if [ $OK -eq 1 ]; then
    echo "Результат: MongoDB доступна"
    exit 0
else
    echo "Результат: MongoDB НЕДОСТУПНА"
    exit 1
fi
