#!/bin/bash
# Меняем набор разрешенных операций у существующей роли shopEditor:
# добавляем remove и убираем update
source "$(dirname "$0")/../common.sh"

msh admin --eval '
    function show(title) {
        print(title);
        db.getRole("shopEditor", {showPrivileges: true}).privileges.forEach(p =>
            print("  " + JSON.stringify(p.resource) + " -> " + p.actions.join(", ")));
    }

    show("Было:");

    db.grantPrivilegesToRole("shopEditor", [
        {resource: {db: "shop", collection: ""}, actions: ["remove"]}
    ]);
    show("После добавления remove:");

    db.revokePrivilegesFromRole("shopEditor", [
        {resource: {db: "shop", collection: ""}, actions: ["update"]}
    ]);
    show("После отзыва update:");
'
