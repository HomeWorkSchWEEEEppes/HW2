# Часть 1. Продуктовые метрики

## Выбранная основная метрика
**Search-to-View Conversion Rate (CR поиска в просмотр)** — доля поисков, после которых пользователь открыл карточку товара в течение 30 минут.

Формула: `converted_searches / total_searches * 100%`, где `converted_searches` — число уникальных `search_performed`, для которых тот же `user_id` совершил `product_viewed` в интервале `(search_time, search_time + 30 min]`.

Зачем бизнесу: показывает, насколько поиск помогает находить товар и доводит пользователя до карточки; падение метрики сигнализирует о проблемах релевантности, пустых выдачах или технических сбоях.

## Ключевые метрики (8 шт.)

| Метрика | Что показывает | Формула / логика | Зачем бизнесу |
|---|---|---|---|
| Search-to-View CR | Доля поисков с просмотром товара ≤30 мин | `uniq(search с view ≤30м) / uniq(search)` | Качество поиска и релевантность |
| DAU / WAU / MAU | Активная аудитория | `uniq(user_id)` за день/неделю/месяц | Рост и вовлечённость |
| Stickiness (DAU/MAU) | Частота возвращений | `DAU / MAU` | Привычка пользователей |
| Search intensity | Поисков на активного пользователя | `searches / DAU` | Глубина использования поиска |
| Zero-result search rate | Доля поисков с 0 результатов | `uniqIf(search, results_count=0) / uniq(search)` | Пробелы в ассортименте |
| Product view rate | Просмотры на пользователя/сессию | `views / DAU` или `views / sessions` | Интерес к каталогу |
| View-to-Contact CR | Просмотр → клик «связаться с продавцом» | `contact_clicks / unique_views` | Конверсия в лид |
| Listing conversion | Регистрация → первое объявление | `uniqIf(user, product_created) / uniq(user_registered)` | Развитие supply-стороны |

## Топ-3 метрики для ежедневного контроля
1. **Search-to-View CR** — прямое здоровье поиска (выбрана для пайплайна).
2. **DAU/MAU (Stickiness)** — удержание и частота использования.
3. **View-to-Contact CR** — монетизация/ценность для продавца.

## Сегментация
- Новые vs вернувшиеся (`is_new` / дата регистрации).
- Авторизованные vs анонимные (`is_authenticated`).
- Платформа (`platform`: ios / android / web).
- Категория товара (`category_id`).
- Тип запроса (короткий/длинный, бренд/категория, `results_count=0`).

---

# Часть 2. Контракт логирования

## Обязательные поля для всех событий
`event_id` (UUID, ключ идемпотентности), `event_time` (UTC, мс), `event_type`, `user_id` (для анонима — `anon_<id>`), `session_id`, `is_authenticated` (0/1), `platform`, `schema_version`.

## События

| Событие | Когда отправляется | Доп. параметры |
|---|---|---|
| `user_registered` | Успешная регистрация | `registration_method` |
| `session_started` | Открытие приложения/сайта | `source` |
| `search_performed` | Нажатие «Найти» | `search_query`, `results_count` |
| `search_results_clicked` | Клик по товару из выдачи | `product_id`, `position`, `search_query` |
| `product_viewed` | Открытие карточки товара | `product_id`, `category_id`, `price` |
| `product_created` | Публикация объявления | `product_id`, `category_id`, `price` |
| `product_updated` | Изменение объявления | `product_id` |
| `product_deleted` | Удаление объявления | `product_id` |
| `contact_seller_clicked` | Клик «Написать/Позвонить» | `product_id` |
| `favorite_added` | Добавление в избранное | `product_id` |

## Связь пользователя и сессии
- `session_id` генерируется на клиенте при старте сессии (cookie/localStorage) и передаётся во всех событиях.
- До авторизации `user_id = anon_<uuid>`, `is_authenticated = 0`.
- После логина отправляется `user_authenticated` с `user_id` и `anonymous_id`; в хранилище сохраняем `anonymous_id`, чтобы склеить путь «до/после логина».

## Дубликаты, пропуски, некорректные данные
- **Дубликаты:** дедупликация по `event_id` на приёмнике (`ReplacingMergeTree` или `SELECT DISTINCT` / `uniqExact` в расчётах).
- **Пропущенные обязательные поля:** событие отклоняется валидатором коллектора и уходит в DLQ.
- **Опциональные поля:** записываются как `NULL` с сохранением события.
- **Некорректные данные:** `event_time` вне разумного окна (например, > 1 суток от текущего времени или раньше 2020 года) отбрасывается; неизвестный `event_type` логируется и не попадает в продуктовые таблицы.
