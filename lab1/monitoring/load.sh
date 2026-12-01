#!/bin/bash
# Создаем нагрузку на базу shop
# Использование: ./load.sh [секунд] [потоков]
# По умолчанию 120 секунд и 4 потока
source "$(dirname "$0")/../common.sh"

SECONDS_TO_RUN=${1:-120}
WORKERS=${2:-4}

echo "Нагрузка: $WORKERS потоков на $SECONDS_TO_RUN секунд"

for W in $(seq 1 $WORKERS); do
    msh shop --eval "
        const end = Date.now() + $SECONDS_TO_RUN * 1000;
        let n = 0;
        while (Date.now() < end) {
            // вставка
            db.load_test.insertOne({
                worker: $W,
                n: n,
                value: Math.random(),
                text: 'x'.repeat(200),
                createdAt: new Date()
            });
            // чтение
            db.orders.find({customer: 'customer_' + (n % 100)}).toArray();
            db.products.find({price: {\$gt: 5000}}).limit(20).toArray();
            // обновление
            db.load_test.updateOne({worker: $W, n: n}, {\$set: {value: 0}});
            // иногда удаляем
            if (n % 10 == 0) {
                db.load_test.deleteMany({worker: $W, n: {\$lt: n - 500}});
            }
            n++;
        }
        print('поток $W: ' + n + ' итераций');
    " &
done

wait

echo "Нагрузка закончена, чистим тестовую коллекцию"
msh shop --eval 'db.load_test.drop()' > /dev/null
