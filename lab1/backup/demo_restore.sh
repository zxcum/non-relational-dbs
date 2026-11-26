#!/bin/bash
# Демонстрация: делаем бэкап, удаляем коллекцию shop.orders и восстанавливаем ее
set -e
source "$(dirname "$0")/../common.sh"
cd "$(dirname "$0")"

count() {
    msh shop --eval 'db.orders.countDocuments()'
}

echo "1) Документов в shop.orders сейчас: $(count)"

echo "2) Делаем бэкап базы shop"
./backup_db.sh shop > /dev/null 2>&1
echo "   последний бэкап: $(ls -1 "$BACKUP_DIR/shop" | sort | tail -1)"

echo "3) Удаляем коллекцию shop.orders"
msh shop --eval 'db.orders.drop()' > /dev/null
echo "   документов после удаления: $(count)"

echo "4) Восстанавливаем коллекцию из бэкапа"
./restore.sh shop orders > /dev/null 2>&1

echo "5) Документов после восстановления: $(count)"
