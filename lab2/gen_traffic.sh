#!/bin/bash
# Генерируем запросы к nginx, чтобы появились логи
# Использование: ./gen_traffic.sh [секунд]
SECONDS_TO_RUN=${1:-60}
END=$(( $(date +%s) + SECONDS_TO_RUN ))
N=0

while [ $(date +%s) -lt $END ]; do
    curl -s -o /dev/null http://localhost:8080/
    curl -s -o /dev/null http://localhost:8080/about.html
    curl -s -o /dev/null "http://localhost:8080/?page=$N"
    curl -s -o /dev/null http://localhost:8080/missing.html
    N=$((N + 4))
done

echo "отправлено запросов: $N"
