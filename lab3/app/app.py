import os
import time

import redis
from flask import Flask, jsonify, request, Response
from prometheus_client import Counter, Histogram, generate_latest, CONTENT_TYPE_LATEST

app = Flask(__name__)

REDIS_HOST = os.getenv("REDIS_HOST", "redis")
REDIS_PORT = int(os.getenv("REDIS_PORT", "6379"))
# сколько запросов можно сделать за окно
RATE_LIMIT = int(os.getenv("RATE_LIMIT", "20"))
# длина окна в секундах
WINDOW = int(os.getenv("WINDOW", "10"))

r = redis.Redis(host=REDIS_HOST, port=REDIS_PORT, decode_responses=True)

# INCR и EXPIRE надо делать атомарно, иначе при падении между ними
# ключ останется без времени жизни и клиент будет заблокирован навсегда
LUA_SCRIPT = """
local current = redis.call('INCR', KEYS[1])
if current == 1 then
    redis.call('EXPIRE', KEYS[1], ARGV[1])
end
local ttl = redis.call('TTL', KEYS[1])
return {current, ttl}
"""
check_limit = r.register_script(LUA_SCRIPT)

# метрики приложения
REQUESTS = Counter("app_requests_total", "Количество запросов", ["result"])
LATENCY = Histogram(
    "app_request_duration_seconds",
    "Время обработки запроса",
    buckets=[0.001, 0.0025, 0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1],
)
LIMITER_LATENCY = Histogram(
    "app_limiter_duration_seconds",
    "Время проверки лимита в Redis",
    buckets=[0.0005, 0.001, 0.0025, 0.005, 0.01, 0.025, 0.05, 0.1],
)
REDIS_ERRORS = Counter("app_redis_errors_total", "Ошибки при обращении к Redis")

# данные, которые отдает API
WEATHER = {
    "moscow": {"temp": -3, "wind": 4, "sky": "снег"},
    "spb": {"temp": 0, "wind": 7, "sky": "дождь"},
    "kazan": {"temp": -6, "wind": 3, "sky": "облачно"},
    "sochi": {"temp": 12, "wind": 2, "sky": "ясно"},
}


def get_client_id():
    # клиента определяем по API ключу, если его нет - по ip
    key = request.headers.get("X-API-Key")
    if key:
        return "key:" + key
    return "ip:" + request.remote_addr


@app.route("/api/weather")
def weather():
    start = time.time()
    client = get_client_id()
    # номер текущего окна, например для окна 10 секунд ключ меняется каждые 10 секунд
    window_id = int(time.time()) // WINDOW
    redis_key = f"ratelimit:{client}:{window_id}"

    try:
        t = time.time()
        current, ttl = check_limit(keys=[redis_key], args=[WINDOW])
        LIMITER_LATENCY.observe(time.time() - t)
    except redis.RedisError:
        # если Redis недоступен - пропускаем запрос, чтобы сервис не лежал вместе с ним
        REDIS_ERRORS.inc()
        current, ttl = 0, WINDOW

    remaining = max(RATE_LIMIT - current, 0)
    headers = {
        "X-RateLimit-Limit": str(RATE_LIMIT),
        "X-RateLimit-Remaining": str(remaining),
        "X-RateLimit-Reset": str(ttl),
    }

    if current > RATE_LIMIT:
        REQUESTS.labels(result="limited").inc()
        LATENCY.observe(time.time() - start)
        headers["Retry-After"] = str(ttl)
        return jsonify({"error": "слишком много запросов", "retry_after": ttl}), 429, headers

    city = request.args.get("city", "moscow").lower()
    if city not in WEATHER:
        REQUESTS.labels(result="not_found").inc()
        LATENCY.observe(time.time() - start)
        return jsonify({"error": "город не найден"}), 404, headers

    REQUESTS.labels(result="allowed").inc()
    LATENCY.observe(time.time() - start)
    return jsonify({"city": city, **WEATHER[city]}), 200, headers


@app.route("/health")
def health():
    try:
        r.ping()
        return jsonify({"status": "ok"})
    except redis.RedisError:
        return jsonify({"status": "redis недоступен"}), 503


@app.route("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)
