#!/bin/bash
# Удаление роли и пользователя
# Использование: ./06_drop.sh role <имя роли>
#                ./06_drop.sh user <имя пользователя>
source "$(dirname "$0")/../common.sh"

TYPE=$1
NAME=$2

if [ -z "$TYPE" ] || [ -z "$NAME" ]; then
    echo "Использование: $0 role|user <имя>"
    exit 1
fi

case "$TYPE" in
    role)
        msh admin --eval "
            if (db.dropRole('$NAME')) print('роль $NAME удалена');
            else print('роли $NAME нет');
        "
        ;;
    user)
        msh admin --eval "
            if (db.dropUser('$NAME')) print('пользователь $NAME удален');
            else print('пользователя $NAME нет');
        "
        ;;
    *)
        echo "Неизвестный тип: $TYPE"
        exit 1
        ;;
esac

echo "Остались пользователи:"
msh admin --eval 'db.getUsers().users.forEach(u => print("  " + u.user))'
echo "Остались роли:"
msh admin --eval 'db.getRoles().roles.forEach(r => print("  " + r.role))'
