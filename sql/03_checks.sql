-- 1. Нет некорректных временных меток (ожидается 0)
SELECT count() AS bad_timestamps
FROM marketplace.events
WHERE event_time < '2020-01-01 00:00:00'
   OR event_time > now() + INTERVAL 1 DAY;

-- 2. Нет пустых обязательных полей (ожидается 0)
SELECT count() AS missing_required
FROM marketplace.events
WHERE event_id = toUUID(0)
   OR user_id = ''
   OR session_id = ''
   OR event_type = '';

-- 3. Нет дубликатов по event_id (ожидается 0 строк)
SELECT event_id, count() AS cnt
FROM marketplace.events
GROUP BY event_id
HAVING cnt > 1;

-- 4. Конверсия всегда в пределах [0, 100] и converted <= searches (ожидается 0)
WITH daily AS (
    SELECT
        toDate(s.event_time) AS day,
        uniqExact(s.event_id) AS searches,
        uniqExactIf(s.event_id, v.event_time IS NOT NULL) AS converted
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

-- 5. Проверка границы 30 минут: просмотр ровно >30 мин не должен считаться конверсией.
-- Сравниваем расчёт с интервалом 30 мин и 30 мин + 1 сек — разница должна быть 0 для наших данных,
-- т.к. поздние просмотры генерируются только на 35+ мин.
-- (дополнительно смотрим, сколько поисков имеют поздний просмотр)
SELECT count() AS searches_with_late_view_only
FROM marketplace.events AS s
WHERE s.event_type = 'search_performed'
  AND NOT EXISTS (
      SELECT 1 FROM marketplace.events v
      WHERE v.event_type = 'product_viewed'
        AND v.user_id = s.user_id
        AND v.event_time > s.event_time
        AND v.event_time <= s.event_time + INTERVAL 30 MINUTE
  )
  AND EXISTS (
      SELECT 1 FROM marketplace.events v
      WHERE v.event_type = 'product_viewed'
        AND v.user_id = s.user_id
        AND v.event_time > s.event_time + INTERVAL 30 MINUTE
        AND v.event_time <= s.event_time + INTERVAL 60 MINUTE
  );
