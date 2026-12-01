#!/bin/bash
# Создаем свои роли с разными наборами операций
source "$(dirname "$0")/../common.sh"

msh admin --eval '
    function makeRole(name, privileges) {
        if (db.getRole(name)) {
            print("роль " + name + " уже есть");
            return;
        }
        db.createRole({role: name, privileges: privileges, roles: []});
        print("создана роль " + name);
    }

    // только чтение базы shop
    makeRole("shopReader", [
        {resource: {db: "shop", collection: ""}, actions: ["find"]}
    ]);

    // чтение + добавление + изменение в shop (без удаления)
    makeRole("shopEditor", [
        {resource: {db: "shop", collection: ""}, actions: ["find", "insert", "update"]}
    ]);

    // полный набор операций с данными в university
    makeRole("universityManager", [
        {resource: {db: "university", collection: ""},
         actions: ["find", "insert", "update", "remove", "createCollection", "createIndex"]}
    ]);

    print("\nРоли:");
    db.getRoles({showPrivileges: true}).roles.forEach(r => {
        print("  " + r.role);
        r.privileges.forEach(p => print("     " + JSON.stringify(p.resource) + " -> " + p.actions.join(", ")));
    });
'
