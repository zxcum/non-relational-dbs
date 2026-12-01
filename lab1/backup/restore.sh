#!/bin/bash
# Восстановление из бэкапа
# Использование: ./restore.sh <база> [коллекция] [папка бэкапа]
# Если папку не указать - берется последний бэкап этой базы
# Примеры: ./restore.sh shop
#          ./restore.sh shop orders
#          ./restore.sh shop orders /var/backups/mongo/shop/2026-01-01_12-00-00
set -e
source "$(dirname "$0")/../common.sh"

DB=$1
COLL=$2
DIR=$3

if [ -z "$DB" ]; then
    echo "Использование: $0 <база> [коллекция] [папка бэкапа]"
    exit 1
fi

if [ -z "$DIR" ]; then
    LAST=$(ls -1 "$BACKUP_DIR/$DB" 2>/dev/null | sort | tail -1)
    if [ -z "$LAST" ]; then
        echo "Нет бэкапов базы $DB в $BACKUP_DIR/$DB"
        exit 1
    fi
    DIR="$BACKUP_DIR/$DB/$LAST"
fi

if [ -n "$COLL" ]; then
    NS="$DB.$COLL"
else
    NS="$DB.*"
fi

echo "Восстанавливаем $NS из $DIR"
mongorestore --host "$MONGO_HOST" --port "$MONGO_PORT" \
    -u "$ADMIN_USER" -p "$ADMIN_PASS" --authenticationDatabase admin \
    --gzip --drop --nsInclude "$NS" "$DIR"

echo "Готово"
