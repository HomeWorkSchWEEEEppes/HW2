-- 1. Нет некорректных временных меток (ожидается 0)
SELECT count() AS bad_timestamps
FROM marketplace.events
WHERE event_time < '2020-01-01 00:00:00'
   OR event_time > now() + INTERVAL 1 DAY;

-- 2. Нет пустых обязательных полей (ожидается 0)
SELECT count() AS missing_required
FROM marketplace.events
WHERE event_id = toUUID('00000000-0000-0000-0000-000000000000')
   OR user_id = ''
   OR session_id = ''
   OR event_type = '';

-- 3. Нет дубликатов по event_id (ожидается 0 строк)
SELECT event_id, count() AS cnt
FROM marketplace.events
GROUP BY event_id
HAVING cnt > 1;

-- 4. Конверсия в пределах [0, 100] и converted <= searches (ожидается 0)
WITH daily AS (
    SELECT
        toDate(s.event_time) AS day,
        uniqExact(s.event_id) AS searches,
        uniqExactIf(s.event_id, v.view_time IS NOT NULL) AS converted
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
    GROUP BY day
)
SELECT count() AS invalid_metric_rows
FROM daily
WHERE converted > searches OR searches = 0;

-- 5. Поиски без конверсии в течение 30 минут
SELECT count() AS searches_without_conversion_in_30m
FROM (
    SELECT
        s.event_id AS search_id,
        max(v.view_time) AS any_view_time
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
    GROUP BY s.event_id
)
WHERE any_view_time IS NULL;
