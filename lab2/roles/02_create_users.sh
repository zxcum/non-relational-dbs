#!/bin/bash
# Создаем трех пользователей и выдаем им роли
source "$(dirname "$0")/../common.sh"

echo "== пользователи =="
os PUT /_plugins/_security/api/internalusers/$WRITER_USER  "{\"password\": \"$WRITER_PASS\"}"
os PUT /_plugins/_security/api/internalusers/$READER_USER  "{\"password\": \"$READER_PASS\"}"
os PUT /_plugins/_security/api/internalusers/$MONITOR_USER "{\"password\": \"$MONITOR_PASS\"}"

echo "== привязка ролей =="
os PUT /_plugins/_security/api/rolesmapping/logs_writer "{\"users\": [\"$WRITER_USER\"]}"
os PUT /_plugins/_security/api/rolesmapping/logs_reader "{\"users\": [\"$READER_USER\"]}"
os PUT /_plugins/_security/api/rolesmapping/monitoring  "{\"users\": [\"$MONITOR_USER\"]}"
