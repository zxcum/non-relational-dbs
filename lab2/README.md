# Лабораторная работа №2 - Эксплуатация OpenSearch 3.8

Кластер OpenSearch 3.8 в Hot-Warm архитектуре с TLS, ролевой моделью, сбором логов nginx и мониторингом. Все поднимается через docker compose.

## Что где лежит

```
lab2/
├── docker-compose.yml         все сервисы
├── Dockerfile                 образ opensearch + плагин prometheus-exporter
├── .env                       версия и пароли
├── gen_certs.sh               генерация сертификатов
├── gen_traffic.sh             запросы к nginx, чтобы появились логи
├── common.sh                  общие функции для скриптов
├── config/
│   ├── opensearch.yml             конфиг узлов (TLS, security)
│   ├── internal_users.yml         встроенные пользователи admin и kibanaserver
│   └── opensearch_dashboards.yml
├── roles/                     часть 2 - роли и пользователи
├── ism/                       часть 3 - политика, шаблон, статус
├── nginx/                     страница и конфиг с JSON логами
├── fluent-bit/                перекладчик логов
└── monitoring/                prometheus и grafana
```

## Схема

```mermaid
flowchart LR
    user[Пользователь] --> nginx
    nginx -- access.log в JSON --> fb[Fluent Bit]
    fb -- "https, logs_writer_user" --> hot1

    subgraph cluster [Кластер OpenSearch]
        hot1[os-hot1<br>temp=hot]
        hot2[os-hot2<br>temp=hot]
        warm1[os-warm1<br>temp=warm]
        hot1 <-- TLS --> hot2
        hot2 <-- TLS --> warm1
        hot1 <-- TLS --> warm1
    end

    dash[OpenSearch Dashboards] --> hot1
    prom[Prometheus] -- "/_prometheus/metrics, monitor_user" --> cluster
    grafana[Grafana] --> prom
```

## Запуск

```bash
./gen_certs.sh                 # сертификаты в certs/
docker compose up -d --build   # кластер, dashboards, nginx, fluent-bit, prometheus, grafana

./roles/01_create_roles.sh     # роли
./roles/02_create_users.sh     # пользователи
./ism/01_policy.sh             # политика хранения (обязательно до шаблона)
./ism/02_template.sh           # шаблон индекса и data stream logs
docker compose restart fluent-bit

./gen_traffic.sh 60            # создаем логи
```

На хосте должно быть `vm.max_map_count=262144`, иначе opensearch не стартует:

```bash
sudo sysctl -w vm.max_map_count=262144
```

| Сервис | Адрес | Логин |
|---|---|---|
| OpenSearch | https://localhost:9200 | admin / пароль в `.env` |
| Dashboards | http://localhost:5601 | admin / пароль в `.env` |
| nginx | http://localhost:8080 | |
| Prometheus | http://localhost:9090 | |
| Grafana | http://localhost:3000 | admin / admin |

## Часть 1. Развертывание

### Hot-Warm

Три узла: `os-hot1`, `os-hot2` и `os-warm1`. Тип узла задается атрибутом `node.attr.temp` в `docker-compose.yml`.
Новые индексы с логами создаются на hot узлах (в шаблоне стоит `index.routing.allocation.require.temp: hot`),
а после rollover политика ISM переносит их на warm узел.

```
$ curl --cacert certs/root-ca.pem -u admin:... "https://localhost:9200/_cat/nodeattrs?v&h=node,attr,value" | grep temp
os-hot1  temp  hot
os-hot2  temp  hot
os-warm1 temp  warm

$ curl --cacert certs/root-ca.pem -u admin:... "https://localhost:9200/_cluster/health?pretty"
  "status" : "green",
  "number_of_nodes" : 3,
```

### TLS

`gen_certs.sh` через openssl создает свой корневой сертификат, отдельный сертификат для каждого узла и сертификат админа.

В `config/opensearch.yml` включено шифрование на обоих уровнях:

- transport (между узлами) - `plugins.security.ssl.transport.*`
- REST (https на 9200) - `plugins.security.ssl.http.enabled: true` и `plugins.security.ssl.http.*`

Узлы пускают в кластер только тех, у кого сертификат подписан нашим CA и подходит под `plugins.security.nodes_dn`.

Проверка что по http кластер не отвечает, а по https с нашим CA отвечает:

```
$ curl http://localhost:9200
curl: (52) Empty reply from server

$ curl --cacert certs/root-ca.pem -u admin:... https://localhost:9200
{ "name" : "os-hot1", "cluster_name" : "lab2-cluster", ... }
```

Fluent Bit, Prometheus и Dashboards тоже ходят в кластер по https и проверяют сертификат по `root-ca.pem`.

### Dashboards

OpenSearch Dashboards поднимается в том же compose, конфиг в `config/opensearch_dashboards.yml`. В кластер ходит под служебным пользователем `kibanaserver`.

## Часть 2. Ролевая модель

Роли и пользователи создаются через REST API плагина security (`roles/01_create_roles.sh`, `roles/02_create_users.sh`).

| Роль | Права | Пользователь |
|---|---|---|
| `logs_writer` | запись (`indices:data/write/index`, `bulk`) только в `logs` и его индексы `.ds-logs-*` | `logs_writer_user` |
| `logs_reader` | `read` на `logs*` | `logs_reader_user` |
| `monitoring` | `cluster:monitor/prometheus/metrics`, `cluster:monitor/health`, `cluster:monitor/state`, `cluster:monitor/nodes/info`, `cluster:monitor/nodes/stats`, `indices:monitor/stats` | `monitor_user` |

У роли записи нет права создавать индексы, поэтому сам data stream `logs` создается под админом в `ism/02_template.sh`.

Проверка (`roles/03_check.sh`):

```
logs_writer_user:
  запись в logs          -> 201  (ждем 201)
  запись в other-index   -> 403  (ждем 403)
  чтение logs            -> 403  (ждем 403)
logs_reader_user:
  чтение logs            -> 200  (ждем 200)
  запись в logs          -> 403  (ждем 403)
  здоровье кластера      -> 403  (ждем 403)
monitor_user:
  здоровье кластера      -> 200  (ждем 200)
  статистика узлов       -> 200  (ждем 200)
  метрики для prometheus -> 200  (ждем 200)
  чтение logs            -> 403  (ждем 403)
  запись в logs          -> 403  (ждем 403)
```

Под `logs_writer_user` работает Fluent Bit, под `monitor_user` - Prometheus.

## Часть 3. Управление индексами

### nginx

Страница лежит в `nginx/html`. Формат логов задан в `nginx/nginx.conf` через `log_format ... escape=json`. Пример строки:

```json
{"@timestamp":"2026-11-26T14:35:04+00:00","remote_addr":"172.18.0.1","method":"GET","uri":"/missing.html","status":404,"bytes_sent":153,"request_time":0.000,"referer":"","user_agent":"curl/8.5.0"}
```

### Fluent Bit

`fluent-bit/fluent-bit.conf`: вход `tail` читает `access.log` и разбирает JSON, выход `opensearch` пишет в data stream `logs`
(для data stream нужно `Write_Operation create`). Лог nginx и fluent-bit видят через общий том.

### Шаблон индекса

`ism/02_template.sh` создает шаблон `nginx-logs`: data stream, 1 шард, 1 реплика, размещение на hot узлах и типы полей
(`remote_addr` - ip, `status` - short, `request_time` - float, `uri` и `method` - keyword).

### Политика хранения

`ism/01_policy.sh` создает политику `logs-policy`:

| Состояние | Что происходит |
|---|---|
| `hot` | rollover когда индекс больше 1 МБ или старше 1 минуты (что наступит раньше), потом переход в `warm` |
| `warm` | убираем реплику и переносим индекс на warm узел, через 10 минут после создания индекса переход в `delete` |
| `delete` | удаление индекса |

Политика привязывается к новым индексам автоматически через `ism_template` (`logs` и `.ds-logs-*`).

Два момента, на которые я наткнулся:

- политику надо создавать до data stream, потому что она привязывается к индексу в момент его создания;
- в документации ISM написано, что условия проверяются только при запуске задачи, а запускается она раз в 5 минут. Поэтому в скрипте стоит `plugins.index_state_management.job_interval: 1`.
  Из-за этого действия выполняются не секунда в секунду, а с задержкой до минуты на каждый шаг.

Наблюдать можно через `ism/03_status.sh`.

Что получилось при запущенном `gen_traffic.sh` (первый индекс создан в 14:28:00):

```
14:30  .ds-logs-000001  state=hot   action=rollover       Successfully rolled over data stream [data_stream=logs index=.ds-logs-000001]
14:32  .ds-logs-000001  state=warm  action=replica_count  Successfully set number_of_replicas to 0
14:33  .ds-logs-000001  state=warm  action=allocation     Successfully updated allocation setting
14:34  .ds-logs-000001  state=warm  action=transition     Evaluating transition conditions
14:40  .ds-logs-000001  удален
```

Вывод `ism/03_status.sh` в 14:41. Первого индекса уже нет, старые индексы без реплик лежат на warm узле, новый пишется на hot узлах:

```
== индексы ==
index           docs.count store.size creation.date.string
.ds-logs-000002      58272      1.5mb 2026-11-26T14:30:15.354Z
.ds-logs-000003      53142      1.4mb 2026-11-26T14:32:34.450Z
.ds-logs-000004      56275      1.5mb 2026-11-26T14:34:44.621Z
.ds-logs-000005      10227      946kb 2026-11-26T14:36:56.770Z
.ds-logs-000006      10140      1.8mb 2026-11-26T14:39:06.920Z

== на каких узлах лежат шарды ==
index           prirep state   node
.ds-logs-000002 p      STARTED os-warm1
.ds-logs-000003 p      STARTED os-warm1
.ds-logs-000004 p      STARTED os-warm1
.ds-logs-000005 p      STARTED os-hot1
.ds-logs-000006 p      STARTED os-hot1
.ds-logs-000006 r      STARTED os-hot2

== состояние по политике ==
  .ds-logs-000003        state=warm    action=transition     Evaluating transition conditions [index=.ds-logs-000003]
  .ds-logs-000004        state=warm    action=allocation     Successfully updated allocation setting [index=.ds-logs-000004]
  .ds-logs-000005        state=warm    action=replica_count  Successfully set number_of_replicas to 0 [index=.ds-logs-000005]
  .ds-logs-000006        state=hot     action=-              Successfully initialized policy: logs-policy
```

Индексы переключаются примерно раз в 2 минуты: 1 минута по условию `min_index_age` плюс задержка самого ISM.
При большом потоке логов раньше срабатывает условие по размеру (индексы получаются по 1-2 МБ).
`min_size` считает только основные шарды, без реплик.

## Часть 4. Мониторинг

Плагин [opensearch-prometheus-exporter](https://github.com/opensearch-project/opensearch-prometheus-exporter) ставится в образ в `Dockerfile`.
Метрики отдаются по адресу `/_prometheus/metrics` на каждом узле. Prometheus (`monitoring/prometheus.yml`) забирает их по https
под пользователем `monitor_user` со всех трех узлов.

Выбранные метрики:

| Метрика | Зачем |
|---|---|
| `opensearch_cluster_status` | состояние кластера (green / yellow / red) |
| `opensearch_cluster_nodes_number` | все ли узлы на месте |
| `opensearch_cluster_shards_number` | активные и не назначенные шарды |
| `opensearch_indices_indexing_index_count`, `..._index_time_seconds` | скорость индексации и время на документ |
| `opensearch_indices_search_query_count`, `..._query_time_seconds` | количество поисковых запросов и их время |
| `opensearch_jvm_mem_heap_used_percent` | заполнение heap |
| `opensearch_jvm_gc_collection_time_seconds` | сколько времени уходит на сборку мусора |
| `opensearch_os_cpu_percent` | загрузка процессора |
| `opensearch_threadpool_tasks_number`, `opensearch_threadpool_threads_count` | очередь и отказы пула записи |
| `opensearch_fs_total_available_bytes` | свободное место на диске |
| `opensearch_index_store_size_bytes`, `opensearch_index_doc_number` | размер и количество документов в индексах логов (видно как работает rollover и удаление) |
| `opensearch_transport_rx_bytes_count`, `..._tx_bytes_count` | трафик между узлами |

Дашборд `monitoring/grafana/dashboards/opensearch.json` подгружается в Grafana автоматически.

Каждый узел отдает метрики кластера и индексов целиком, поэтому в запросах дашборда они взяты через `max()` и `max by (index)`, иначе все считается три раза.

![дашборд grafana](img/grafana.png)

![индексы в opensearch dashboards](img/dashboards.png)

## Документация

- [Запуск OpenSearch в Docker](https://docs.opensearch.org/latest/install-and-configure/install-opensearch/docker/)
- [Создание кластера, раздел про hot-warm](https://docs.opensearch.org/latest/tuning-your-cluster/creating-a-cluster/)
- [Генерация сертификатов](https://docs.opensearch.org/latest/security/configuration/generate-certificates/), [настройка TLS](https://docs.opensearch.org/latest/security/configuration/tls/)
- [TLS для Dashboards](https://docs.opensearch.org/latest/install-and-configure/install-dashboards/tls/)
- [Security REST API](https://docs.opensearch.org/latest/security/access-control/api/), [список прав](https://docs.opensearch.org/latest/security/access-control/permissions/)
- [Data streams](https://docs.opensearch.org/latest/im-plugin/data-streams/)
- [Политики ISM](https://docs.opensearch.org/latest/im-plugin/ism/policies/), [настройки ISM](https://docs.opensearch.org/latest/im-plugin/ism/settings/)
- [log_format в nginx](https://nginx.org/en/docs/http/ngx_http_log_module.html)
- [Выход opensearch в Fluent Bit](https://docs.fluentbit.io/manual/pipeline/outputs/opensearch)
- [opensearch-prometheus-exporter](https://github.com/opensearch-project/opensearch-prometheus-exporter)
- [Конфигурация Prometheus](https://prometheus.io/docs/prometheus/latest/configuration/configuration/)
