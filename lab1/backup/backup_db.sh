#!/bin/bash
# Резервная копия одной базы
# Использование: ./backup_db.sh <база>
# Каждая копия кладется в свою папку с датой и временем, старые не затираются
set -e
source "$(dirname "$0")/../common.sh"

DB=$1
if [ -z "$DB" ]; then
    echo "Использование: $0 <база>"
    exit 1
fi

STAMP=$(date +%Y-%m-%d_%H-%M-%S)
OUT="$BACKUP_DIR/$DB/$STAMP"
mkdir -p "$OUT"

mongodump --host "$MONGO_HOST" --port "$MONGO_PORT" \
    -u "$ADMIN_USER" -p "$ADMIN_PASS" --authenticationDatabase admin \
    --db "$DB" --gzip --out "$OUT"

echo "Бэкап базы $DB сохранен в $OUT"
echo "Все копии базы $DB:"
ls -1 "$BACKUP_DIR/$DB"
