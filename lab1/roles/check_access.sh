#!/bin/bash
# Проверяем что может делать пользователь в базе shop
# Использование: ./check_access.sh <пользователь> <пароль>
source "$(dirname "$0")/../common.sh"

USER_NAME=$1
USER_PASS=$2

if [ -z "$USER_NAME" ] || [ -z "$USER_PASS" ]; then
    echo "Использование: $0 <пользователь> <пароль>"
    exit 1
fi

msh_as "$USER_NAME" "$USER_PASS" shop --eval '
    function tryOp(name, fn) {
        try {
            fn();
            print("  " + name + ": разрешено");
        } catch (e) {
            print("  " + name + ": запрещено (" + e.codeName + ")");
        }
    }
    tryOp("find  ", () => db.products.findOne());
    tryOp("insert", () => db.products.insertOne({_id: 99999, name: "test"}));
    tryOp("update", () => db.products.updateOne({_id: 99999}, {$set: {price: 1}}));
    tryOp("remove", () => db.products.deleteOne({_id: 99999}));
'

# подчищаем тестовый документ, если он остался
msh shop --eval 'db.products.deleteOne({_id: 99999})' > /dev/null
