-- 1. Основная метрика: дневная конверсия из поиска в просмотр товара (Search-to-View CR, %)
-- Вариант для Grafana (с макросом времени):
SELECT
    toDate(s.event_time) AS time,
    uniqExact(s.event_id) AS searches,
    uniqExactIf(s.event_id, v.event_time IS NOT NULL) AS converted_searches,
    round(
        uniqExactIf(s.event_id, v.event_time IS NOT NULL)
        / nullIf(uniqExact(s.event_id), 0) * 100,
        2
    ) AS conversion_rate_pct
FROM marketplace.events AS s
LEFT JOIN (
    SELECT user_id, event_time AS view_time
    FROM marketplace.events
    WHERE event_type = 'product_viewed'
) AS v
  ON v.user_id = s.user_id
 AND v.view_time > s.event_time
 AND v.view_time <= s.event_time + INTERVAL 30 MINUTE
WHERE s.event_type = 'search_performed'
  AND $__timeFilter(s.event_time)
GROUP BY time
ORDER BY time;

-- 2. Поиски и конверсии по дням (для графика объёмов)
SELECT
    toDate(s.event_time) AS time,
    uniqExact(s.event_id) AS searches,
    uniqExactIf(s.event_id, v.event_time IS NOT NULL) AS converted_searches
FROM marketplace.events AS s
LEFT JOIN (
    SELECT user_id, event_time AS view_time
    FROM marketplace.events
    WHERE event_type = 'product_viewed'
) AS v
  ON v.user_id = s.user_id
 AND v.view_time > s.event_time
 AND v.view_time <= s.event_time + INTERVAL 30 MINUTE
WHERE s.event_type = 'search_performed'
  AND $__timeFilter(s.event_time)
GROUP BY time
ORDER BY time;

-- 3. Уникальные пользователи: искавшие vs конвертировавшиеся
SELECT
    toDate(s.event_time) AS time,
    uniqExact(s.user_id) AS searching_users,
    uniqExactIf(s.user_id, v.event_time IS NOT NULL) AS converted_users
FROM marketplace.events AS s
LEFT JOIN (
    SELECT user_id, event_time AS view_time
    FROM marketplace.events
    WHERE event_type = 'product_viewed'
) AS v
  ON v.user_id = s.user_id
 AND v.view_time > s.event_time
 AND v.view_time <= s.event_time + INTERVAL 30 MINUTE
WHERE s.event_type = 'search_performed'
  AND $__timeFilter(s.event_time)
GROUP BY time
ORDER BY time;

-- 4. Итоговая конверсия за выбранный период (для Stat-панели)
SELECT
    uniqExact(s.event_id) AS total_searches,
    uniqExactIf(s.event_id, v.event_time IS NOT NULL) AS converted_searches,
    round(
        uniqExactIf(s.event_id, v.event_time IS NOT NULL)
        / nullIf(uniqExact(s.event_id), 0) * 100,
        2
    ) AS conversion_rate_pct
FROM marketplace.events AS s
LEFT JOIN (
    SELECT user_id, event_time AS view_time
    FROM marketplace.events
    WHERE event_type = 'product_viewed'
) AS v
  ON v.user_id = s.user_id
 AND v.view_time > s.event_time
 AND v.view_time <= s.event_time + INTERVAL 30 MINUTE
WHERE s.event_type = 'search_performed'
  AND $__timeFilter(s.event_time);
