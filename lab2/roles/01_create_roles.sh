#!/bin/bash
# Создаем три роли
source "$(dirname "$0")/../common.sh"

echo "== роль записи: только запись в data stream logs =="
os PUT /_plugins/_security/api/roles/logs_writer '{
  "cluster_permissions": ["indices:data/write/bulk"],
  "index_permissions": [
    {
      "index_patterns": ["logs", ".ds-logs-*"],
      "allowed_actions": [
        "indices:data/write/index",
        "indices:data/write/bulk*",
        "indices:admin/mapping/put"
      ]
    }
  ]
}'

echo "== роль чтения: только чтение индексов logs* =="
os PUT /_plugins/_security/api/roles/logs_reader '{
  "index_permissions": [
    {
      "index_patterns": ["logs*", ".ds-logs*"],
      "allowed_actions": ["read"]
    }
  ]
}'

echo "== роль мониторинга: только метрики кластера и узлов =="
os PUT /_plugins/_security/api/roles/monitoring '{
  "cluster_permissions": [
    "cluster:monitor/prometheus/metrics",
    "cluster:monitor/health",
    "cluster:monitor/state",
    "cluster:monitor/nodes/info",
    "cluster:monitor/nodes/stats"
  ],
  "index_permissions": [
    {
      "index_patterns": ["*"],
      "allowed_actions": ["indices:monitor/stats"]
    }
  ]
}'
