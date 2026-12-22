# HW2
## Выбранная метрика
**Search-to-View Conversion Rate (%)** — доля поисков, после которых пользователь открыл карточку товара в течение 30 минут.

Формула: `converted_searches / total_searches * 100%`, где `converted_searches` — число уникальных `search_performed`, после которых тот же `user_id` совершил `product_viewed` в течение 30 минут.

## Быстрый запуск
```bash
git clone <ссылка на репозиторий>
cd HW2
docker compose up -d
```
После запуска Grafana будет доступна на http://localhost:3000 (admin / admin).
Дашборд подключится автоматически: Marketplace → Marketplace Search-to-View Analytics.

## Проверки данных
docker compose exec -T clickhouse clickhouse-client --multiquery < sql/03_checks.sql

Ожидается: bad_timestamps = 0, missing_required = 0, дубликатов нет, invalid_metric_rows = 0.

## Почему такая схема ClickHouse
- MergeTree + партиционирование toYYYYMM(event_time) — быстрая фильтрация по времени.
- ORDER BY (event_type, event_time, user_id, event_id) — под основные запросы (фильтр по типу события, времени и джойн по user_id).
- LowCardinality для event_type и platform — экономия памяти и ускорение агрегаций.
- Nullable для полей, которые есть не у всех событий.

## Выводы по данным
1. Поиски выросли примерно на 60% за 45 дней, с пиками активности в выходные.
2. В дни 26–35 конверсия из поиска в просмотр упала с ~62% до ~36% при росте трафика.
3. После дня 36 конверсия восстановилась до ~65% (сценарий сбоя и исправления поиска).
4. Гипотезы: рост пустых выдач, проблемы мобильной карточки товара, регресс релевантности в отдельных категориях.

## Структура проекта
- docker-compose.yml — ClickHouse + data-loader + Grafana
- docs/product_analytics.md — метрики и контракт логирования
- scripts/generate_data.py — генерация и загрузка событий
- sql/01_schema.sql, sql/02_metrics.sql, sql/03_checks.sql
- grafana/provisioning/... и grafana/dashboards/marketplace_dashboard.json
