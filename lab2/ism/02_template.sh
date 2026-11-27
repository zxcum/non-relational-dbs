#!/bin/bash
# Шаблон индекса для логов nginx. По нему создается data stream logs
source "$(dirname "$0")/../common.sh"

os PUT /_index_template/nginx-logs '{
  "index_patterns": ["logs"],
  "data_stream": {},
  "priority": 100,
  "template": {
    "settings": {
      "number_of_shards": 1,
      "number_of_replicas": 1,
      "index.routing.allocation.require.temp": "hot"
    },
    "mappings": {
      "properties": {
        "@timestamp":   {"type": "date"},
        "remote_addr":  {"type": "ip"},
        "method":       {"type": "keyword"},
        "uri":          {"type": "keyword"},
        "status":       {"type": "short"},
        "bytes_sent":   {"type": "long"},
        "request_time": {"type": "float"},
        "referer":      {"type": "keyword"},
        "user_agent":   {"type": "text"}
      }
    }
  }
}'

# сам data stream создаем под админом, чтобы пользователю записи
# не нужно было давать право на создание индексов
echo "== создаем data stream logs =="
os PUT /_data_stream/logs
os GET /_data_stream/logs
