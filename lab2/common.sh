#!/bin/bash
# общее для скриптов: читаем .env и делаем функцию для запросов к кластеру под админом

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$LAB_DIR/.env"

OS_URL=https://localhost:9200
CA="$LAB_DIR/certs/root-ca.pem"

# os METHOD /path [json]
os() {
    local method=$1
    local path=$2
    local body=$3
    if [ -n "$body" ]; then
        curl -s --cacert "$CA" -u "$ADMIN_USER:$ADMIN_PASS" -X "$method" "$OS_URL$path" \
            -H "Content-Type: application/json" -d "$body"
    else
        curl -s --cacert "$CA" -u "$ADMIN_USER:$ADMIN_PASS" -X "$method" "$OS_URL$path"
    fi
    echo
}
