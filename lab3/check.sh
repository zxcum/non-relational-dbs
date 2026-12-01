#!/bin/bash
# Простая проверка лимита: шлем 25 запросов подряд от одного клиента,
# первые 20 должны пройти, остальные получить 429
URL=http://localhost:8000/api/weather?city=moscow
KEY=check-$RANDOM

OK=0
LIMITED=0
for i in $(seq 1 25); do
    CODE=$(curl -s -o /dev/null -w "%{http_code}" -H "X-API-Key: $KEY" "$URL")
    if [ "$CODE" = "200" ]; then
        OK=$((OK + 1))
    elif [ "$CODE" = "429" ]; then
        LIMITED=$((LIMITED + 1))
    fi
done

echo "прошло: $OK, отклонено: $LIMITED"
echo
echo "заголовки последнего ответа:"
curl -s -D - -o /dev/null -H "X-API-Key: $KEY" "$URL" | grep -i -E "HTTP|ratelimit|retry"
echo
echo "ключи в Redis:"
docker exec redis redis-cli --scan --pattern "ratelimit:key:$KEY:*"
