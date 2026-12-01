#!/bin/bash
# Показывает индексы data stream logs, на каком узле они лежат и в каком состоянии по политике
source "$(dirname "$0")/../common.sh"

echo "== индексы =="
os GET "/_cat/indices/.ds-logs-*?v&h=index,docs.count,store.size,creation.date.string&s=index"

echo "== на каких узлах лежат шарды =="
os GET "/_cat/shards/.ds-logs-*?v&h=index,prirep,state,node&s=index"

echo "== состояние по политике =="
os GET "/_plugins/_ism/explain/.ds-logs-*" | python3 -c '
import sys, json
data = json.load(sys.stdin)
for name in sorted(data):
    info = data[name]
    if not isinstance(info, dict):
        continue
    if "state" not in info:
        print("  %-22s политика %s привязана, ждет следующего шага ISM" % (name, info.get("policy_id")))
        continue
    action = info.get("action", {}).get("name", "-")
    msg = info.get("info", {}).get("message", "")
    print("  %-22s state=%-7s action=%-14s %s" % (name, info["state"]["name"], action, msg))
'
