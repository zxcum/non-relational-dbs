#!/bin/bash
# Генерируем сертификаты для TLS: свой корневой CA, сертификат для каждого узла и для админа
set -e
cd "$(dirname "$0")"
mkdir -p certs
cd certs

SUBJ="/C=RU/O=student/OU=lab2"

# корневой сертификат
openssl genrsa -out root-ca-key.pem 2048
openssl req -new -x509 -sha256 -days 365 -key root-ca-key.pem -subj "$SUBJ/CN=root-ca" -out root-ca.pem

# сертификат админа (нужен для securityadmin.sh)
openssl genrsa -out admin-key-temp.pem 2048
openssl pkcs8 -inform PEM -outform PEM -in admin-key-temp.pem -topk8 -nocrypt -out admin-key.pem
openssl req -new -key admin-key.pem -subj "$SUBJ/CN=admin" -out admin.csr
openssl x509 -req -in admin.csr -CA root-ca.pem -CAkey root-ca-key.pem -CAcreateserial -sha256 -days 365 -out admin.pem

# сертификаты узлов
for NODE in os-hot1 os-hot2 os-warm1; do
    openssl genrsa -out $NODE-key-temp.pem 2048
    openssl pkcs8 -inform PEM -outform PEM -in $NODE-key-temp.pem -topk8 -nocrypt -out $NODE-key.pem
    openssl req -new -key $NODE-key.pem -subj "$SUBJ/CN=$NODE" -out $NODE.csr
    echo "subjectAltName=DNS:$NODE,DNS:localhost,IP:127.0.0.1" > $NODE.ext
    openssl x509 -req -in $NODE.csr -CA root-ca.pem -CAkey root-ca-key.pem -CAcreateserial -sha256 -days 365 \
        -extfile $NODE.ext -out $NODE.pem
done

rm -f *-temp.pem *.csr *.ext *.srl
# контейнер opensearch работает под другим пользователем, ему надо прочитать ключи
chmod 644 *.pem

echo "Сертификаты лежат в certs/:"
ls -1
