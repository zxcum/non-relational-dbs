-- Примеры запросов, на которые отвечает система

-- 1. Сводка по сервисам за последний час
SELECT
    service,
    count() AS requests,
    round(avg(duration_ms)) AS avg_ms,
    round(quantile(0.95)(duration_ms)) AS p95_ms,
    round(countIf(status >= 500) / count() * 100, 2) AS errors_pct
FROM shop.requests
WHERE timestamp > now() - INTERVAL 1 HOUR
GROUP BY service
ORDER BY service;

-- 2. Что происходило с сервисом payments по пятиминуткам
SELECT
    toStartOfFiveMinutes(timestamp) AS t,
    count() AS requests,
    round(quantile(0.95)(duration_ms)) AS p95_ms,
    round(countIf(status >= 500) / count() * 100, 1) AS errors_pct
FROM shop.requests
WHERE service = 'payments' AND timestamp > now() - INTERVAL 70 MINUTE
GROUP BY t
ORDER BY t;

-- 3. Сколько места занимают таблицы и как они сжаты
SELECT
    table,
    sum(rows) AS rows,
    formatReadableSize(sum(data_compressed_bytes)) AS compressed,
    formatReadableSize(sum(data_uncompressed_bytes)) AS uncompressed,
    round(sum(data_uncompressed_bytes) / sum(data_compressed_bytes), 1) AS ratio,
    count() AS parts
FROM system.parts
WHERE database = 'shop' AND active
GROUP BY table
ORDER BY table;

-- 4. Сжатие по колонкам основной таблицы
SELECT
    name,
    type,
    formatReadableSize(data_compressed_bytes) AS compressed,
    formatReadableSize(data_uncompressed_bytes) AS uncompressed
FROM system.columns
WHERE database = 'shop' AND table = 'requests'
ORDER BY data_compressed_bytes DESC;
