"""Получение и нормализация данных Safecast Map API."""
from datetime import datetime, timedelta, timezone
from functools import lru_cache
import gzip
import json
import math
from pathlib import Path
from time import time

import requests

BASE = "https://simplemap.safecast.org/api/sensor/"
STATIONS = {
    "pointcast:10022": "Япония, Кюсю",
    "pointcast:10036": "Япония, Хонсю",
    "pointcast:20004": "США, Коннектикут",
}
SNAPSHOT = datetime.fromisoformat("2026-12-15T23:53:49+00:00")
UTC = timezone.utc


class SourceError(Exception):
    pass


class SourceTimeout(SourceError):
    pass


@lru_cache(maxsize=128)
def fetch(path, bucket):
    # bucket ограничивает время жизни результата. Исключения не кэшируются.
    try:
        response = requests.get(BASE + path, timeout=(5, 15))
        response.raise_for_status()
        data = response.json()
    except requests.Timeout as exc:
        raise SourceTimeout("Safecast не ответил вовремя.") from exc
    except requests.RequestException as exc:
        raise SourceError("Не удалось получить JSON от Safecast.") from exc
    if not isinstance(data, dict):
        raise SourceError("Неожиданный формат ответа Safecast.")
    return data


def rows(data, key):
    result = data.get(key)
    if not isinstance(result, list):
        raise SourceError("В ответе Safecast нет списка измерений.")
    return result


@lru_cache(maxsize=1)
def snapshot():
    with gzip.open(Path(__file__).with_name("snapshot.json.gz"), "rt", encoding="utf-8") as file:
        return json.load(file)


def archive(station, start, stop):
    """Запрашиваем диапазон дат [start, stop) в UTC без молчаливого усечения."""
    path = f"{station}/history?start_date={start}&end_date={stop}&limit=1000"
    ttl = 120 if stop >= datetime.now(UTC).date() else 3600
    batch = rows(fetch(path, int(time() // ttl)), "measurements")
    if len(batch) < 1000:
        yield from batch
        return
    days = (stop - start).days
    if days <= 1:
        raise SourceError("Достигнут лимит Safecast за одни сутки. Архив неполон.")
    middle = start + timedelta(days=days // 2)
    yield from archive(station, start, middle)
    yield from archive(station, middle, stop)


def history(station, start, stop, demo):
    if demo:
        yield from snapshot()
        return
    while start < stop:
        end = min(start + timedelta(days=3), stop)
        yield from archive(station, start, end)
        start = end


def normalize(records, station, now, since=None):
    """Ключом служит время замера одной станции. Повторы не влияют на среднее."""
    unique = {}
    for row in records:
        try:
            stamp = datetime.fromisoformat(row["captured_at"].replace("Z", "+00:00"))
            cpm = row["value"]
            if row["device_id"] != station or row["unit"] != "lnd_7128ec":
                continue
            if type(cpm) not in (int, float) or not math.isfinite(cpm) or cpm < 0:
                continue
            if stamp.tzinfo is None or stamp > now or (since and stamp < since):
                continue
            unique[stamp.astimezone(UTC)] = row
        except (KeyError, ValueError, TypeError, AttributeError, OverflowError):
            continue
    return sorted(unique.items())


def dose(cpm):
    # Safecast, pkg/safecast-realtime/conversion.go, только LND 7128 EC.
    return round(cpm / 108, 5)
