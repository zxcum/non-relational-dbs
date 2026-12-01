#!/bin/bash
# Создаем пользователей для работы с учебными базами (пока без ролей)
source "$(dirname "$0")/../common.sh"

msh admin --eval '
    const users = [
        {user: "ivan",    pwd: "ivan123"},
        {user: "maria",   pwd: "maria123"},
        {user: "analyst", pwd: "analyst123"}
    ];
    for (const u of users) {
        if (db.getUser(u.user)) {
            print("пользователь " + u.user + " уже есть");
        } else {
            db.createUser({user: u.user, pwd: u.pwd, roles: []});
            print("создан пользователь " + u.user);
        }
    }
    print("\nВсе пользователи:");
    db.getUsers().users.forEach(u => print("  " + u.user + " роли: " + JSON.stringify(u.roles.map(r => r.role))));
'
