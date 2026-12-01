// Нагрузочный тест для k6: пользователи загружают файлы разного размера,
// потом смотрят список и скачивают их
import http from 'k6/http';
import { check } from 'k6';
import { Trend } from 'k6/metrics';

const uploadTime = new Trend('upload_time', true);
const downloadTime = new Trend('download_time', true);

export const options = {
    stages: [
        { duration: '20s', target: 10 },
        { duration: '60s', target: 10 },
        { duration: '20s', target: 40 },
        { duration: '40s', target: 40 },
        { duration: '10s', target: 0 },
    ],
};

const BASE = __ENV.BASE_URL || 'http://app:8000';

// файлы трех размеров: 10 КБ, 200 КБ и 2 МБ
const small = 'a'.repeat(10 * 1024);
const medium = 'b'.repeat(200 * 1024);
const large = 'c'.repeat(2 * 1024 * 1024);

function pickFile() {
    const x = Math.random();
    if (x < 0.6) return { data: small, name: 'small.txt' };
    if (x < 0.9) return { data: medium, name: 'medium.txt' };
    return { data: large, name: 'large.txt' };
}

export default function () {
    const headers = { 'X-User': `user-${__VU}` };

    // загрузка
    const f = pickFile();
    const up = http.post(`${BASE}/files`, { file: http.file(f.data, f.name, 'text/plain') }, { headers });
    uploadTime.add(up.timings.duration);
    check(up, { 'загрузка 201': (r) => r.status === 201 });
    if (up.status !== 201) {
        return;
    }
    const key = up.json('key');

    // список своих файлов
    const list = http.get(`${BASE}/files`, { headers });
    check(list, { 'список 200': (r) => r.status === 200 });

    // скачивание два раза (читают обычно чаще чем пишут)
    for (let i = 0; i < 2; i++) {
        // name нужен чтобы k6 не считал каждый файл отдельной метрикой
        const down = http.get(`${BASE}/files/${key}`, { headers, tags: { name: 'download' } });
        downloadTime.add(down.timings.duration);
        check(down, { 'скачивание 200': (r) => r.status === 200 && r.body.length === f.data.length });
    }

    // каждый пятый файл удаляем
    if (Math.random() < 0.2) {
        const del = http.del(`${BASE}/files/${key}`, null, { headers, tags: { name: 'delete' } });
        check(del, { 'удаление 200': (r) => r.status === 200 });
    }
}
