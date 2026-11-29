CREATE DATABASE IF NOT EXISTS shop;

-- Основная таблица: одна строка = один обработанный HTTP запрос
CREATE TABLE IF NOT EXISTS shop.requests
(
    timestamp   DateTime64(3, 'UTC'),          -- время запроса с миллисекундами
    service     LowCardinality(String),        -- сервис: catalog, cart, orders, payments
    host        LowCardinality(String),        -- на каком инстансе обработан
    method      LowCardinality(String),        -- GET, POST ...
    path        LowCardinality(String),        -- шаблон пути, их немного
    status      UInt16,                        -- код ответа
    duration_ms UInt32,                        -- время обработки
    bytes       UInt32,                        -- размер ответа
    user_id     UInt32,                        -- 0 если пользователь не авторизован
    level       LowCardinality(String),        -- INFO / WARN / ERROR
    message     String                         -- текст лога
)
ENGINE = MergeTree
PARTITION BY toDate(timestamp)
ORDER BY (service, path, timestamp)
TTL toDateTime(timestamp) + INTERVAL 30 DAY;

-- Агрегаты по минутам, чтобы графики за длинный период не читали сырые данные
CREATE TABLE IF NOT EXISTS shop.requests_1m
(
    minute       DateTime('UTC'),
    service      LowCardinality(String),
    requests     UInt64,
    errors       UInt64,
    duration_sum UInt64,
    bytes_sum    UInt64
)
ENGINE = SummingMergeTree
PARTITION BY toDate(minute)
ORDER BY (service, minute)
TTL minute + INTERVAL 90 DAY;

CREATE MATERIALIZED VIEW IF NOT EXISTS shop.requests_1m_mv TO shop.requests_1m AS
SELECT
    toStartOfMinute(timestamp) AS minute,
    service,
    count()                    AS requests,
    countIf(status >= 500)     AS errors,
    sum(duration_ms)           AS duration_sum,
    sum(bytes)                 AS bytes_sum
FROM shop.requests
GROUP BY minute, service;
