import json
import os
import random
import urllib.request
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

random.seed(42)

CH_URL = os.getenv("CLICKHOUSE_URL", "http://localhost:8123")
CH_DB = os.getenv("CLICKHOUSE_DB", "marketplace")
DATA_DIR = Path("/data")
DATA_DIR.mkdir(parents=True, exist_ok=True)

CATEGORIES = {
    1: ["телефон", "ноутбук", "наушники", "монитор", "клавиатура"],
    2: ["кроссовки", "куртка", "платье", "джинсы", "футболка"],
    3: ["диван", "стол", "лампа", "кресло", "ковер"],
    4: ["велосипед", "самокат", "палатка", "гантели", "мяч"],
}
PLATFORMS = ["ios", "android", "web"]

USERS = []
for i in range(1, 121):
    weight = 4 if i <= 25 else 1  # 25 power users ~60% активности
    USERS.append({
        "user_id": f"user_{i:03d}",
        "is_auth": 1,
        "weight": weight,
    })
for i in range(1, 31):
    USERS.append({
        "user_id": f"anon_{i:03d}",
        "is_auth": 0,
        "weight": 1,
    })

def choose_user():
    return random.choices(USERS, weights=[u["weight"] for u in USERS], k=1)[0]

def http_query(sql: str, body: bytes = None):
    url = f"{CH_URL}/?database={CH_DB}"
    req = urllib.request.Request(url, data=(body if body is not None else sql.encode("utf-8")), method="POST")
    with urllib.request.urlopen(req, timeout=30) as resp:
        return resp.read().decode("utf-8")

def init_schema():
    schema_path = Path("/sql/01_schema.sql")
    if schema_path.exists():
        raw = schema_path.read_text(encoding="utf-8")
        for stmt in raw.split(";"):
            stmt = stmt.strip()
            if not stmt or stmt.startswith("--"):
                continue
            if "CREATE DATABASE" in stmt:
                url = f"{CH_URL}/"
                req = urllib.request.Request(url, data=stmt.encode("utf-8"), method="POST")
                with urllib.request.urlopen(req, timeout=30) as resp:
                    resp.read()
            else:
                http_query(stmt)

def make_event(event_time, event_type, user, session_id, **kwargs):
    base = {
        "event_id": str(uuid.uuid4()),
        "event_time": event_time.strftime("%Y-%m-%d %H:%M:%S.%f")[:-3],
        "event_type": event_type,
        "user_id": user["user_id"],
        "session_id": session_id,
        "is_authenticated": user["is_auth"],
        "platform": random.choice(PLATFORMS),
        "search_query": None,
        "product_id": None,
        "category_id": None,
        "price": None,
        "results_count": None,
        "page": 1,
    }
    base.update(kwargs)
    return base

def generate():
    today = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0)
    start_day = today - timedelta(days=44)
    events = []

    for d in range(45):
        day_dt = start_day + timedelta(days=d)
        weekday = day_dt.weekday()
        weekend_mult = 1.25 if weekday >= 5 else (1.10 if weekday == 0 else 1.0)
        growth = 1.0 + 0.6 * (d / 44.0)
        n_searches = int(round(110 * growth * weekend_mult))

        # 25 новых пользователей регистрируются в начале и середине периода
        if d in (0, 10, 20, 30):
            for _ in range(5):
                u = choose_user()
                t = day_dt + timedelta(hours=random.randint(8, 20), minutes=random.randint(0, 59))
                events.append(make_event(t, "user_registered", u, f"sess_reg_{d}_{u['user_id']}", page=1))

        # 12 объявлений в день
        for _ in range(12):
            u = random.choice([x for x in USERS if x["is_auth"] == 1])
            t = day_dt + timedelta(hours=random.randint(9, 22), minutes=random.randint(0, 59))
            cat = random.choice(list(CATEGORIES.keys()))
            events.append(make_event(
                t, "product_created", u, f"sess_pub_{d}_{u['user_id']}",
                product_id=random.randint(100000, 999999),
                category_id=cat,
                price=round(random.uniform(500, 50000), 2),
                page=1
            ))

        # Основной поток поисков
        day_sessions = {}
        for _ in range(n_searches):
            u = choose_user()
            sess_key = (u["user_id"], random.randint(1, 2))
            if sess_key not in day_sessions:
                day_sessions[sess_key] = f"sess_{day_dt.strftime('%Y%m%d')}_{u['user_id']}_{sess_key[1]}"
            session_id = day_sessions[sess_key]

            hour = random.randint(8, 23)
            minute = random.randint(0, 59)
            second = random.randint(0, 59)
            t = day_dt + timedelta(hours=hour, minutes=minute, seconds=second)

            cat = random.choice(list(CATEGORIES.keys()))
            q = random.choice(CATEGORIES[cat])
            results_count = random.randint(0, 200)
            events.append(make_event(
                t, "search_performed", u, session_id,
                search_query=q,
                results_count=results_count,
                page=1
            ))

            # Сценарий изменения конверсии
            if 26 <= d <= 35:
                conv_prob = 0.36  # просадка конверсии (баг/релевантность)
            elif d < 10:
                conv_prob = 0.56 + 0.008 * d
            elif d >= 36:
                conv_prob = 0.65  # восстановление после фикса
            else:
                conv_prob = 0.62

            if results_count == 0:
                conv_prob *= 0.15

            if random.random() < conv_prob:
                delay = random.randint(5, 1200)
                view_t = t + timedelta(seconds=delay)
                prod_id = random.randint(100000, 999999)
                price = round(random.uniform(500, 50000), 2)
                events.append(make_event(
                    view_t, "product_viewed", u, session_id,
                    product_id=prod_id, category_id=cat, price=price, page=2
                ))
                # Иногда второй просмотр в пределах 30 минут
                if random.random() < 0.2 and delay + 300 <= 1800:
                    events.append(make_event(
                        view_t + timedelta(seconds=300), "product_viewed", u, session_id,
                        product_id=random.randint(100000, 999999), category_id=cat,
                        price=round(random.uniform(500, 50000), 2), page=2
                    ))
            elif random.random() < 0.08:
                # Поздний просмотр > 35 минут — проверка границы 30 минут
                late_t = t + timedelta(seconds=random.randint(2100, 3200))
                events.append(make_event(
                    late_t, "product_viewed", u, session_id,
                    product_id=random.randint(100000, 999999), category_id=cat,
                    price=round(random.uniform(500, 50000), 2), page=2
                ))

        # Прямые просмотры из каталога (без поиска)
        for _ in range(int(n_searches * 0.15)):
            u = choose_user()
            t = day_dt + timedelta(hours=random.randint(8, 23), minutes=random.randint(0, 59))
            cat = random.choice(list(CATEGORIES.keys()))
            events.append(make_event(
                t, "product_viewed", u, f"sess_direct_{day_dt.strftime('%Y%m%d')}_{u['user_id']}",
                product_id=random.randint(100000, 999999), category_id=cat,
                price=round(random.uniform(500, 50000), 2), page=1
            ))

    events.sort(key=lambda e: e["event_time"])

    out_path = DATA_DIR / "events.jsonl"
    with out_path.open("w", encoding="utf-8") as f:
        for e in events:
            f.write(json.dumps(e, ensure_ascii=False) + "\n")

    print(f"Generated {len(events)} events -> {out_path}")

    # Загрузка батчами через HTTP JSONEachRow
    batch_size = 2000
    for i in range(0, len(events), batch_size):
        chunk = events[i:i + batch_size]
        body = "\n".join(json.dumps(e, ensure_ascii=False) for e in chunk).encode("utf-8")
        url = f"{CH_URL}/?database={CH_DB}&query=INSERT%20INTO%20events%20FORMAT%20JSONEachRow"
        req = urllib.request.Request(url, data=body, method="POST")
        with urllib.request.urlopen(req, timeout=60) as resp:
            resp.read()
    print("Loaded all events into ClickHouse.")

if __name__ == "__main__":
    init_schema()
    generate()
