#!/bin/bash
# Проверка что сервис работает: загружаем файл, смотрим список, скачиваем, удаляем
URL=http://localhost:8000
USER_NAME=ivan

echo "привет из лабы 5" > /tmp/hello.txt

echo "== загрузка =="
RESP=$(curl -s -H "X-User: $USER_NAME" -F "file=@/tmp/hello.txt" $URL/files)
echo "$RESP"
KEY=$(echo "$RESP" | python3 -c 'import sys, json; print(json.load(sys.stdin)["key"])')

echo "== список файлов пользователя =="
curl -s -H "X-User: $USER_NAME" $URL/files
echo

echo "== скачивание =="
curl -s -H "X-User: $USER_NAME" "$URL/files/$KEY"

echo "== чужой пользователь пробует скачать =="
curl -s -H "X-User: petr" "$URL/files/$KEY"
echo

echo "== временная ссылка, скачиваем по ней напрямую из хранилища =="
LINK=$(curl -s -H "X-User: $USER_NAME" "$URL/links/$KEY" | python3 -c 'import sys, json; print(json.load(sys.stdin)["url"])')
echo "$LINK" | cut -c1-110
curl -s "$LINK"

echo "== без подписи хранилище файл не отдает =="
curl -s -o /dev/null -w "код ответа: %{http_code}\n" "http://localhost:8333/files/$KEY"

echo "== удаление =="
curl -s -X DELETE -H "X-User: $USER_NAME" "$URL/files/$KEY"
echo
