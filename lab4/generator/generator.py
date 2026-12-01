import os
import random
import time
from datetime import datetime, timedelta, timezone

import clickhouse_connect

CH_HOST = os.getenv("CH_HOST", "clickhouse")
CH_USER = os.getenv("CH_USER", "default")
CH_PASSWORD = os.getenv("CH_PASSWORD", "")
# сколько событий в секунду генерировать
RATE = int(os.getenv("RATE", "200"))
# за сколько последних часов заполнить историю при первом запуске
BACKFILL_HOURS = int(os.getenv("BACKFILL_HOURS", "6"))

COLUMNS = ["timestamp", "service", "host", "method", "path", "status",
           "duration_ms", "bytes", "user_id", "level", "message"]

# сервис -> список (метод, путь, среднее время ответа в мс, вес)
ENDPOINTS = {
    "catalog": [
        ("GET", "/api/products", 40, 50),
        ("GET", "/api/products/{id}", 25, 30),
        ("GET", "/api/search", 120, 15),
    ],
    "cart": [
        ("GET", "/api/cart", 20, 20),
        ("POST", "/api/cart/items", 35, 12),
        ("DELETE", "/api/cart/items/{id}", 30, 4),
    ],
    "orders": [
        ("POST", "/api/orders", 150, 5),
        ("GET", "/api/orders/{id}", 45, 8),
    ],
    "payments": [
        ("POST", "/api/payments", 300, 4),
        ("GET", "/api/payments/{id}", 50, 3),
    ],
}

ALL = [(s, m, p, d, w) for s, eps in ENDPOINTS.items() for (m, p, d, w) in eps]
WEIGHTS = [e[4] for e in ALL]


def make_event(ts, incident):
    service, method, path, avg_ms, _ = random.choices(ALL, weights=WEIGHTS)[0]
    host = f"{service}-{random.randint(1, 3)}"

    # время ответа с длинным хвостом
    duration = int(random.lognormvariate(0, 0.5) * avg_ms)

    # обычная доля ошибок небольшая
    error_chance = 0.005
    if service == "payments":
        error_chance = 0.02

    # во время "инцидента" сервис payments тормозит и чаще отдает 500
    if incident and service == "payments":
        duration *= 5
        error_chance = 0.35

    x = random.random()
    if x < error_chance:
        status = random.choice([500, 502, 503])
    elif x < error_chance + 0.03:
        status = random.choice([400, 401, 404])
    elif method == "POST":
        status = 201
    else:
        status = 200

    if status >= 500:
        level = "ERROR"
        message = random.choice(["upstream timeout", "database connection lost", "unexpected error"])
    elif status >= 400:
        level = "WARN"
        message = random.choice(["bad request", "unauthorized", "not found"])
    else:
        level = "INFO"
        message = "ok"

    user_id = random.randint(1, 5000) if random.random() < 0.7 else 0
    size = random.randint(200, 20000) if status < 400 else random.randint(50, 300)

    return [ts, service, host, method, path, status, duration, size, user_id, level, message]


def is_incident(ts):
    # каждый час с 20-й по 25-ю минуту у платежей проблемы
    return 20 <= ts.minute < 25


def load_factor(ts):
    # днем запросов больше чем ночью
    hour = ts.hour
    if 9 <= hour <= 21:
        return 1.0
    return 0.4


def connect():
    # clickhouse стартует не сразу, поэтому пробуем несколько раз
    for i in range(30):
        try:
            return clickhouse_connect.get_client(host=CH_HOST, username=CH_USER, password=CH_PASSWORD)
        except Exception as e:
            print("clickhouse еще не готов:", e, flush=True)
            time.sleep(2)
    raise SystemExit("не удалось подключиться к clickhouse")


def backfill(client):
    count = client.query("SELECT count() FROM shop.requests").result_rows[0][0]
    if count > 0 or BACKFILL_HOURS == 0:
        print(f"в таблице уже {count} строк, историю не заполняем", flush=True)
        return

    print(f"заполняем историю за {BACKFILL_HOURS} ч", flush=True)
    now = datetime.now(timezone.utc)
    ts = now - timedelta(hours=BACKFILL_HOURS)
    total = 0
    while ts < now:
        # пачка событий на одну минуту
        rows = []
        n = int(RATE * 60 * load_factor(ts))
        incident = is_incident(ts)
        for _ in range(n):
            event_ts = ts + timedelta(seconds=random.random() * 60)
            rows.append(make_event(event_ts, incident))
        client.insert("shop.requests", rows, column_names=COLUMNS)
        total += len(rows)
        ts += timedelta(minutes=1)
    print(f"история заполнена, строк: {total}", flush=True)


def main():
    client = connect()
    backfill(client)

    print(f"генерируем примерно {RATE} событий в секунду", flush=True)
    while True:
        start = time.time()
        now = datetime.now(timezone.utc)
        n = int(RATE * load_factor(now))
        incident = is_incident(now)
        rows = [make_event(now + timedelta(milliseconds=random.randint(0, 999)), incident) for _ in range(n)]
        # вставляем пачкой раз в секунду, clickhouse не любит много мелких вставок
        client.insert("shop.requests", rows, column_names=COLUMNS)
        time.sleep(max(0, 1 - (time.time() - start)))


if __name__ == "__main__":
    main()
