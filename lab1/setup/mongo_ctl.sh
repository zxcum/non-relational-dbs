#!/bin/bash
# Запуск / остановка / перезапуск MongoDB
# Использование: ./mongo_ctl.sh start|stop|restart|status
source "$(dirname "$0")/../common.sh"
need_root

case "$1" in
    start)
        systemctl start mongod
        wait_mongo
        echo "MongoDB запущена"
        ;;
    stop)
        systemctl stop mongod
        echo "MongoDB остановлена"
        ;;
    restart)
        systemctl restart mongod
        wait_mongo
        echo "MongoDB перезапущена"
        ;;
    status)
        systemctl status mongod --no-pager
        ;;
    *)
        echo "Использование: $0 start|stop|restart|status"
        exit 1
        ;;
esac
