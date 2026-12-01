// Нагрузочный тест для k6
// 50 клиентов, у каждого свой API ключ. Лимит 20 запросов за 10 секунд на клиента,
// а каждый клиент шлет примерно 10 запросов в секунду, поэтому большая часть запросов
// должна получить 429
import http from 'k6/http';
import { check } from 'k6';
import { Counter } from 'k6/metrics';

const allowed = new Counter('allowed_requests');
const limited = new Counter('limited_requests');

export const options = {
    stages: [
        { duration: '20s', target: 50 },   // разгон
        { duration: '60s', target: 50 },   // ровная нагрузка
        { duration: '20s', target: 200 },  // всплеск
        { duration: '30s', target: 200 },
        { duration: '10s', target: 0 },
    ],
    thresholds: {
        http_req_duration: ['p(95)<100'],
    },
};

const BASE = __ENV.BASE_URL || 'http://app:8000';
const cities = ['moscow', 'spb', 'kazan', 'sochi'];

export default function () {
    const city = cities[Math.floor(Math.random() * cities.length)];
    const res = http.get(`${BASE}/api/weather?city=${city}`, {
        headers: { 'X-API-Key': `client-${__VU}` },
    });

    check(res, {
        'ответ 200 или 429': (r) => r.status === 200 || r.status === 429,
    });

    if (res.status === 200) {
        allowed.add(1);
    } else if (res.status === 429) {
        limited.add(1);
    }
}
