#!/bin/bash
# Показать какие бэкапы есть
source "$(dirname "$0")/../common.sh"

if [ ! -d "$BACKUP_DIR" ]; then
    echo "Бэкапов пока нет"
    exit 0
fi

for D in "$BACKUP_DIR"/*/; do
    echo "$(basename "$D"):"
    for B in "$D"*/; do
        echo "  $(basename "$B")  $(du -sh "$B" | cut -f1)"
    done
done
