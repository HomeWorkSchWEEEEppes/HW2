CREATE DATABASE IF NOT EXISTS marketplace;

CREATE TABLE IF NOT EXISTS marketplace.events
(
    event_id         UUID,
    event_time       DateTime64(3, 'UTC'),
    event_type       LowCardinality(String),
    user_id          String,
    session_id       String,
    is_authenticated UInt8,
    platform         LowCardinality(String),
    search_query     Nullable(String),
    product_id       Nullable(UInt64),
    category_id      Nullable(UInt32),
    price            Nullable(Decimal(10, 2)),
    results_count    Nullable(UInt32),
    page             Nullable(UInt16)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(event_time)
ORDER BY (event_type, event_time, user_id, event_id);
