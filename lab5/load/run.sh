#!/bin/bash
# Запуск нагрузочного теста через k6 в докере
cd "$(dirname "$0")/.."

docker run --rm -i --network lab5_default \
    -v "$(pwd)/load:/load" \
    grafana/k6:0.56.0 run /load/load.js
