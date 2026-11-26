#!/bin/bash
# Назначить или отозвать роль у пользователя
# Использование: ./03_grant_revoke.sh grant|revoke <пользователь> <роль>
# Пример:        ./03_grant_revoke.sh grant ivan shopReader
source "$(dirname "$0")/../common.sh"

ACTION=$1
USER_NAME=$2
ROLE_NAME=$3

if [ -z "$ACTION" ] || [ -z "$USER_NAME" ] || [ -z "$ROLE_NAME" ]; then
    echo "Использование: $0 grant|revoke <пользователь> <роль>"
    exit 1
fi

case "$ACTION" in
    grant)
        msh admin --eval "db.grantRolesToUser('$USER_NAME', [{role: '$ROLE_NAME', db: 'admin'}])"
        echo "роль $ROLE_NAME выдана пользователю $USER_NAME"
        ;;
    revoke)
        msh admin --eval "db.revokeRolesFromUser('$USER_NAME', [{role: '$ROLE_NAME', db: 'admin'}])"
        echo "роль $ROLE_NAME отозвана у пользователя $USER_NAME"
        ;;
    *)
        echo "Неизвестное действие: $ACTION"
        exit 1
        ;;
esac

echo "Текущие роли $USER_NAME:"
msh admin --eval "db.getUser('$USER_NAME').roles.forEach(r => print('  ' + r.role))"
