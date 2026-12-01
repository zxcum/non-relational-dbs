#!/bin/bash
# Заполняем учебные базы shop и university тестовыми данными
set -e
source "$(dirname "$0")/../common.sh"

msh --eval '
    const shop = db.getSiblingDB("shop");
    shop.products.drop();
    shop.orders.drop();

    const cats = ["phones", "laptops", "audio", "tv"];
    let products = [];
    for (let i = 1; i <= 200; i++) {
        products.push({
            _id: i,
            name: "product_" + i,
            category: cats[i % cats.length],
            price: 1000 + (i * 37) % 9000,
            stock: i % 50
        });
    }
    shop.products.insertMany(products);

    let orders = [];
    for (let i = 1; i <= 1000; i++) {
        orders.push({
            _id: i,
            productId: 1 + (i * 7) % 200,
            customer: "customer_" + (i % 100),
            qty: 1 + i % 5,
            status: ["new", "paid", "shipped"][i % 3],
            createdAt: new Date()
        });
    }
    shop.orders.insertMany(orders);

    const univ = db.getSiblingDB("university");
    univ.students.drop();
    univ.courses.drop();

    let students = [];
    for (let i = 1; i <= 300; i++) {
        students.push({
            _id: i,
            name: "student_" + i,
            group: "M" + (1 + i % 6),
            year: 1 + i % 4,
            avgGrade: 3 + (i % 20) / 10
        });
    }
    univ.students.insertMany(students);

    univ.courses.insertMany([
        {_id: 1, title: "Нереляционные БД", credits: 4},
        {_id: 2, title: "Алгоритмы", credits: 5},
        {_id: 3, title: "Сети", credits: 3},
        {_id: 4, title: "Операционные системы", credits: 4}
    ]);

    print("shop.products:       " + shop.products.countDocuments());
    print("shop.orders:         " + shop.orders.countDocuments());
    print("university.students: " + univ.students.countDocuments());
    print("university.courses:  " + univ.courses.countDocuments());
'
