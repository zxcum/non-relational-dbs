# Лабораторная работа №1 - Эксплуатация MongoDB

Набор bash-скриптов для установки MongoDB на виртуалку (без Docker) и ее сопровождения.

Проверялось на Ubuntu 24.04 (2 CPU, 2 ГБ RAM), MongoDB 8.2. Все скрипты запускаются от root на самой виртуалке.

Общие настройки (версия, логин/пароль админа, список учебных баз, папка для бэкапов) лежат в `config.env`.

```
lab1/
├── config.env        настройки
├── common.sh         общие функции (подключение под админом и т.п.)
├── setup/            часть 1 - установка и управление
├── roles/            часть 2 - пользователи и роли
├── backup/           часть 3 - бэкапы
└── monitoring/       часть 4 - мониторинг
```

## Часть 1. Базовая настройка

| Скрипт | Что делает |
|---|---|
| `setup/install.sh` | готовит хост (пакеты, swap), подключает репозиторий MongoDB, ставит ее, включает автозапуск, создает админа и включает авторизацию |
| `setup/mongo_ctl.sh start\|stop\|restart\|status` | запуск, остановка, перезапуск сервера |
| `setup/check.sh` | проверяет сервис, автозапуск, порт и ping, пишет результат |
| `setup/seed.sh` | заполняет учебные базы `shop` и `university` |

```
# ./setup/install.sh
# ./setup/check.sh
[OK]   сервис mongod запущен
[OK]   автозапуск включен
[OK]   порт 27017 открыт
[OK]   сервер отвечает на ping
       версия: 8.2.12
       uptime: 8 сек
Результат: MongoDB доступна

# ./setup/seed.sh
shop.products:       200
shop.orders:         1000
university.students: 300
university.courses:  4
```

Автозапуск сделан через `systemctl enable mongod`, после перезагрузки виртуалки монга поднимается сама.

`check.sh` возвращает код 0 если все хорошо и 1 если что-то не так, так что его можно использовать в других скриптах.

## Часть 2. Ролевая модель

Пользователи и роли создаются в базе `admin`.

| Скрипт | Что делает |
|---|---|
| `roles/01_create_users.sh` | создает пользователей `ivan`, `maria`, `analyst` (без ролей) |
| `roles/02_create_roles.sh` | создает роли `shopReader` (find), `shopEditor` (find, insert, update), `universityManager` |
| `roles/03_grant_revoke.sh grant\|revoke <user> <role>` | выдает или отзывает роль |
| `roles/04_update_role.sh` | меняет права роли `shopEditor`: добавляет remove, убирает update |
| `roles/05_collection_access.sh` | дает `analyst` доступ только к коллекции `shop.orders` |
| `roles/06_drop.sh role\|user <имя>` | удаляет роль или пользователя |
| `roles/check_access.sh <user> <pass>` | показывает какие операции в `shop` доступны пользователю |

Пример:

```
# ./roles/01_create_users.sh
# ./roles/02_create_roles.sh
# ./roles/03_grant_revoke.sh grant maria shopEditor
# ./roles/check_access.sh maria maria123
  find  : разрешено
  insert: разрешено
  update: разрешено
  remove: запрещено (Unauthorized)

# ./roles/04_update_role.sh
Было:
  {"db":"shop","collection":""} -> find, insert, update
После добавления remove:
  {"db":"shop","collection":""} -> find, insert, remove, update
После отзыва update:
  {"db":"shop","collection":""} -> find, insert, remove

# ./roles/check_access.sh maria maria123
  find  : разрешено
  insert: разрешено
  update: запрещено (Unauthorized)
  remove: разрешено

# ./roles/05_collection_access.sh
Проверка под пользователем analyst:
  shop.orders   -> OK, документов: 1000
  shop.products -> отказано: Unauthorized

# ./roles/06_drop.sh role universityManager
# ./roles/06_drop.sh user ivan
```

Доступ к одной коллекции сделан через роль, у которой в `resource` указана и база и коллекция:
`{db: "shop", collection: "orders"}`. Если коллекцию оставить пустой, права действуют на всю базу.

## Часть 3. Бэкапы

Используются `mongodump` и `mongorestore`.

| Скрипт | Что делает |
|---|---|
| `backup/backup_db.sh <база>` | бэкап одной базы |
| `backup/backup_all.sh` | бэкап всех учебных баз (список `DBS` в конфиге) |
| `backup/list_backups.sh` | список бэкапов |
| `backup/restore.sh <база> [коллекция] [папка]` | восстановление базы или одной коллекции, по умолчанию из последнего бэкапа |
| `backup/demo_restore.sh` | удаляет `shop.orders` и восстанавливает из бэкапа |

Каждый бэкап пишется в отдельную папку с датой и временем, поэтому новая копия не затирает старую:

```
# ./backup/list_backups.sh
all:
  2026-11-26_12-30-11  56K
shop:
  2026-11-26_12-30-08  32K
  2026-11-26_12-30-11  32K

# ./backup/demo_restore.sh
1) Документов в shop.orders сейчас: 1000
2) Делаем бэкап базы shop
   последний бэкап: 2026-11-26_12-30-12
3) Удаляем коллекцию shop.orders
   документов после удаления: 0
4) Восстанавливаем коллекцию из бэкапа
5) Документов после восстановления: 1000
```

## Часть 4. Мониторинг

Схема: MongoDB -> mongodb_exporter (порт 9216) -> Prometheus (9090) -> Grafana (3000).

Экспортер - [percona/mongodb_exporter](https://github.com/percona/mongodb_exporter). Для него создается отдельный пользователь `exporter` с ролью `clusterMonitor`.

Экспортер и Prometheus слушают только `127.0.0.1`, наружу открыта только Grafana: `http://<ip>:3000`, логин `admin`, пароль в `config.env` (`GRAFANA_PASS`). Дашборд называется MongoDB и загружается автоматически при установке.

| Скрипт | Что делает |
|---|---|
| `monitoring/install_exporter.sh` | создает пользователя, ставит экспортер как systemd сервис |
| `monitoring/install_prometheus.sh` | ставит Prometheus и добавляет экспортер в конфиг |
| `monitoring/install_grafana.sh` | ставит Grafana, подключает Prometheus и загружает дашборд |
| `monitoring/dashboard.json` | сам дашборд |
| `monitoring/load.sh [секунд] [потоков]` | нагрузка на базу `shop` (вставки, чтения, обновления, удаления) |

Какие метрики выбраны:

| Метрика | Зачем |
|---|---|
| `mongodb_up` | жив ли сервер |
| `mongodb_ss_uptime` | сколько работает без перезапуска |
| `mongodb_ss_opcounters` | количество операций по типам (insert, query, update, delete, command) |
| `mongodb_ss_metrics_document` | сколько документов вставлено / прочитано / изменено / удалено |
| `mongodb_ss_opLatencies_latency`, `mongodb_ss_opLatencies_ops` | среднее время выполнения операций чтения и записи |
| `mongodb_ss_connections` | текущие и активные подключения |
| `mongodb_ss_network_bytesIn`, `mongodb_ss_network_bytesOut` | сетевой трафик |
| `mongodb_ss_wt_cache_*` | заполнение кэша WiredTiger |
| `mongodb_ss_mem_resident`, `mongodb_ss_mem_virtual` | память процесса |
| `mongodb_dbstats_dataSize` | размер данных в учебных базах |

### Нагрузка

```
# ./monitoring/load.sh 120 4
Нагрузка: 4 потоков на 120 секунд
поток 2: 3639 итераций
поток 4: 3744 итераций
поток 1: 3787 итераций
поток 3: 3710 итераций
Нагрузка закончена, чистим тестовую коллекцию
```

Что видно на графиках во время нагрузки:

| | до | во время | после |
|---|---|---|---|
| insert, оп/с | 0 | 135 | 0 |
| query, оп/с | 0.4 | 271 | 0.4 |
| update, оп/с | 0 | 135 | 0 |
| delete, оп/с | 0 | 13.5 | 0 |
| подключения (current) | 3 | 28 | 3 |

Также растет среднее время операций (чтение около 1.2 мс, запись около 3.4 мс), сетевой трафик и объем данных в кэше WiredTiger. После окончания нагрузки графики возвращаются к исходным значениям.

![дашборд под нагрузкой](img/dashboard.png)

## Документация

- [Установка MongoDB на Ubuntu](https://www.mongodb.com/docs/manual/tutorial/install-mongodb-on-ubuntu/)
- [Включение авторизации](https://www.mongodb.com/docs/manual/tutorial/configure-scram-client-authentication/)
- [Свои роли](https://www.mongodb.com/docs/manual/core/security-user-defined-roles/) и [список действий для привилегий](https://www.mongodb.com/docs/manual/reference/privilege-actions/)
- [mongodump](https://www.mongodb.com/docs/database-tools/mongodump/), [mongorestore](https://www.mongodb.com/docs/database-tools/mongorestore/)
- [percona/mongodb_exporter](https://github.com/percona/mongodb_exporter)
- [Provisioning в Grafana](https://grafana.com/docs/grafana/latest/administration/provisioning/)
