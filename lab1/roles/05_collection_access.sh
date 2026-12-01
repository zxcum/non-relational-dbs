#!/bin/bash
# Даем пользователю analyst доступ только к коллекции shop.orders,
# остальные коллекции базы shop для него закрыты
source "$(dirname "$0")/../common.sh"

msh admin --eval '
    if (!db.getRole("ordersOnly")) {
        db.createRole({
            role: "ordersOnly",
            privileges: [
                {resource: {db: "shop", collection: "orders"}, actions: ["find"]}
            ],
            roles: []
        });
        print("создана роль ordersOnly");
    }
    db.grantRolesToUser("analyst", [{role: "ordersOnly", db: "admin"}]);
    print("роль ordersOnly выдана analyst");
'

echo
echo "Проверка под пользователем analyst:"

echo -n "  shop.orders   -> "
msh_as analyst analyst123 shop --eval 'print("OK, документов: " + db.orders.countDocuments())' 2>&1 | tail -1

echo -n "  shop.products -> "
msh_as analyst analyst123 shop --eval '
    try {
        db.products.countDocuments();
        print("доступ есть (так быть не должно!)");
    } catch (e) {
        print("отказано: " + e.codeName);
    }
' 2>&1 | tail -1
