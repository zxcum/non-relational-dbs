#!/bin/bash
# Резервная копия всех учебных баз (список в config.env, переменная DBS)
set -e
source "$(dirname "$0")/../common.sh"

STAMP=$(date +%Y-%m-%d_%H-%M-%S)
OUT="$BACKUP_DIR/all/$STAMP"
mkdir -p "$OUT"

for DB in $DBS; do
    echo "== дампим $DB =="
    mongodump --host "$MONGO_HOST" --port "$MONGO_PORT" \
        -u "$ADMIN_USER" -p "$ADMIN_PASS" --authenticationDatabase admin \
        --db "$DB" --gzip --out "$OUT"
done

echo "Бэкап всех баз сохранен в $OUT"
echo "Все полные копии:"
ls -1 "$BACKUP_DIR/all"
