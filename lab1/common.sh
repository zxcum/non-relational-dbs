#!/bin/bash
# подключается из остальных скриптов через source

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$LAB_DIR/config.env"

# mongosh под админом
msh() {
    mongosh --quiet --host "$MONGO_HOST" --port "$MONGO_PORT" \
        -u "$ADMIN_USER" -p "$ADMIN_PASS" --authenticationDatabase admin "$@"
}

# mongosh под произвольным пользователем: msh_as user pass [аргументы]
msh_as() {
    local user=$1
    local pass=$2
    shift 2
    mongosh --quiet --host "$MONGO_HOST" --port "$MONGO_PORT" \
        -u "$user" -p "$pass" --authenticationDatabase admin "$@"
}

need_root() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "Запусти скрипт от root (sudo)"
        exit 1
    fi
}

# ждем пока монга начнет принимать подключения (после старта это не сразу)
wait_mongo() {
    for i in $(seq 1 60); do
        if mongosh --quiet --host "$MONGO_HOST" --port "$MONGO_PORT" --eval "db.runCommand({ping: 1}).ok" >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done
    echo "MongoDB не поднялась за 60 секунд"
    return 1
}
