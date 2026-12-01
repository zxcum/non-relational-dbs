#!/bin/bash
# Проверяем что роли работают как задумано
# (запускать после ism/02_template.sh, иначе data stream logs не создастся)
source "$(dirname "$0")/../common.sh"

# печатает код ответа
code() {
    local user=$1
    local pass=$2
    local method=$3
    local path=$4
    local body=$5
    if [ -n "$body" ]; then
        curl -s -o /dev/null -w "%{http_code}" --cacert "$CA" -u "$user:$pass" -X "$method" "$OS_URL$path" \
            -H "Content-Type: application/json" -d "$body"
    else
        curl -s -o /dev/null -w "%{http_code}" --cacert "$CA" -u "$user:$pass" -X "$method" "$OS_URL$path"
    fi
}

DOC='{"@timestamp": "'$(date -u +%Y-%m-%dT%H:%M:%SZ)'", "uri": "/check", "status": 200}'

echo "$WRITER_USER:"
echo "  запись в logs          -> $(code $WRITER_USER $WRITER_PASS POST /logs/_doc "$DOC")  (ждем 201)"
echo "  запись в other-index   -> $(code $WRITER_USER $WRITER_PASS POST /other-index/_doc "$DOC")  (ждем 403)"
echo "  чтение logs            -> $(code $WRITER_USER $WRITER_PASS GET /logs/_search)  (ждем 403)"

echo "$READER_USER:"
echo "  чтение logs            -> $(code $READER_USER $READER_PASS GET /logs/_search)  (ждем 200)"
echo "  запись в logs          -> $(code $READER_USER $READER_PASS POST /logs/_doc "$DOC")  (ждем 403)"
echo "  здоровье кластера      -> $(code $READER_USER $READER_PASS GET /_cluster/health)  (ждем 403)"

echo "$MONITOR_USER:"
echo "  здоровье кластера      -> $(code $MONITOR_USER $MONITOR_PASS GET /_cluster/health)  (ждем 200)"
echo "  статистика узлов       -> $(code $MONITOR_USER $MONITOR_PASS GET /_nodes/stats)  (ждем 200)"
echo "  метрики для prometheus -> $(code $MONITOR_USER $MONITOR_PASS GET /_prometheus/metrics)  (ждем 200)"
echo "  чтение logs            -> $(code $MONITOR_USER $MONITOR_PASS GET /logs/_search)  (ждем 403)"
echo "  запись в logs          -> $(code $MONITOR_USER $MONITOR_PASS POST /logs/_doc "$DOC")  (ждем 403)"
