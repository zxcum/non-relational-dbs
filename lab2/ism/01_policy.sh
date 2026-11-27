#!/bin/bash
# Политика хранения логов (ISM)
# Запускать ДО создания data stream: политика привязывается к индексу в момент его создания
source "$(dirname "$0")/../common.sh"

# по умолчанию ISM проверяет индексы раз в 5 минут, для лабы это слишком редко
echo "== ставим проверку ISM раз в минуту =="
os PUT /_cluster/settings '{
  "persistent": {
    "plugins.index_state_management.job_interval": 1
  }
}'

echo "== создаем политику =="
# если политика уже есть - удаляем, иначе PUT вернет конфликт версий
os DELETE /_plugins/_ism/policies/logs-policy > /dev/null
os PUT /_plugins/_ism/policies/logs-policy '{
  "policy": {
    "description": "логи nginx: rollover при 1 МБ или через 1 минуту, перенос на warm, удаление через 10 минут",
    "default_state": "hot",
    "states": [
      {
        "name": "hot",
        "actions": [
          {
            "rollover": {
              "min_size": "1mb",
              "min_index_age": "1m"
            }
          }
        ],
        "transitions": [
          {"state_name": "warm"}
        ]
      },
      {
        "name": "warm",
        "actions": [
          {"replica_count": {"number_of_replicas": 0}},
          {"allocation": {"require": {"temp": "warm"}}}
        ],
        "transitions": [
          {
            "state_name": "delete",
            "conditions": {"min_index_age": "10m"}
          }
        ]
      },
      {
        "name": "delete",
        "actions": [
          {"delete": {}}
        ]
      }
    ],
    "ism_template": [
      {
        "index_patterns": ["logs", ".ds-logs-*"],
        "priority": 100
      }
    ]
  }
}'
