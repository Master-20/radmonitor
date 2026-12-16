"""RadMonitor. Запуск из Lab3_Android через python -m uvicorn server.main:app --port 8013."""
from pathlib import Path
from fastapi.staticfiles import StaticFiles
from fastapi.responses import FileResponse
from datetime import date, datetime, time, timedelta
from statistics import mean
from typing import Literal

from fastapi import FastAPI, HTTPException, Query
from fastapi.responses import JSONResponse

from . import safecast as sf
from .models import Current, History, Page, Stations

app = FastAPI(title="RadMonitor", version="1.1", description="Радиационный фон по данным Safecast",
              responses={502: {"description": "Ошибка Safecast"}, 504: {"description": "Тайм-аут Safecast"}})
DEFAULT = "pointcast:10022"


@app.exception_handler(sf.SourceError)
async def unavailable(request, error):
    status = 504 if isinstance(error, sf.SourceTimeout) else 502
    return JSONResponse(status_code=status, content={"detail": str(error)})


def context(station, demo):
    if station not in sf.STATIONS or (demo and station != DEFAULT):
        raise HTTPException(404, "Станция недоступна в выбранном режиме.")
    now = sf.SNAPSHOT if demo else datetime.now(sf.UTC)
    return now, {"source": "Safecast", "mode": "snapshot" if demo else "live",
                 "as_of": now, "station": station, "place": sf.STATIONS[station],
                 "detector": "LND 7128 EC", "unit": "мкЗв/ч"}


WEB = Path(__file__).resolve().parent.parent / "web"
app.mount("/assets", StaticFiles(directory=WEB), name="assets")


@app.get("/", include_in_schema=False)
def index():
    return FileResponse(WEB / "index.html")


@app.get("/stations", summary="Доступные станции и примеры запросов")
def stations() -> Stations:
    return {"stations": sf.STATIONS, "docs": "/docs",
            "current": f"/stations/{DEFAULT}/current",
            "history": f"/stations/{DEFAULT}/history?period=day",
            "measurements": f"/stations/{DEFAULT}/measurements?demo=true&min_dose=0.15&sort=dose_rate"}


@app.get("/stations/{station}/current", summary="Последний замер и его возраст")
def current(station: str, demo: bool = False) -> Current:
    now, result = context(station, demo)
    records = sf.snapshot() if demo else sf.rows(sf.fetch(station + "/current", int(now.timestamp()//60)), "readings")
    valid = sf.normalize(records, station, now)
    if not valid:
        raise HTTPException(404, "Нет подходящих измерений.")
    stamp, row = valid[-1]
    age = int((now - stamp).total_seconds())
    return {**result, "captured_at": stamp, "location": row.get("location"),
            "cpm": row["value"], "dose_rate": sf.dose(row["value"]), "age_seconds": age,
            "status": "archive" if demo else ("fresh" if age <= 1200 else "stale"),
            "weather": None}


@app.get("/stations/{station}/history", summary="Статистика и ряд для графика в UTC",
         response_model_exclude_unset=True)
def history(station: str, period: Literal["day", "week", "month"] = "day",
            demo: bool = False, raw: bool = Query(False, description="Включить отдельные замеры")) -> History:
    now, result = context(station, demo)
    days = {"day": 1, "week": 7, "month": 30}[period]
    start = now.replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=days-1)
    records = sf.history(station, start.date(), now.date()+timedelta(days=1), demo)
    data = sf.normalize(records, station, now, start)
    if not data:
        raise HTTPException(404, "За выбранный период нет подходящих измерений.")
    step = timedelta(hours=1) if days == 1 else timedelta(days=1)
    groups = [[] for _ in range((now-start)//step+1)]
    values = []
    for stamp, row in data:
        groups[(stamp-start)//step].append(row["value"])
        values.append(row["value"])
    result.update(period=period, start=start, last=data[-1][0], count=len(values),
                  minimum=sf.dose(min(values)), average=sf.dose(mean(values)), maximum=sf.dose(max(values)),
                  interval="hour" if days == 1 else "day",
                  series=[{"start": start+i*step, "count": len(group),
                           "average": sf.dose(mean(group)) if group else None}
                          for i, group in enumerate(groups)])
    if raw:
        result["measurements"] = [{"time": t, "cpm": r["value"], "dose_rate": sf.dose(r["value"])}
                                  for t, r in data]
    return result


@app.get("/stations/{station}/measurements", summary="Отбор, сортировка и страницы измерений")
def measurements(
    station: str,
    start: date | None = Query(None, description="Первая дата UTC включительно, по умолчанию 7 дней до конца периода с учётом последней даты"),
    end: date | None = Query(None, description="Последняя дата UTC включительно"),
    min_dose: float | None = Query(None, ge=0, allow_inf_nan=False, description="От, мкЗв/ч"),
    max_dose: float | None = Query(None, ge=0, allow_inf_nan=False, description="До, мкЗв/ч"),
    sort: Literal["time", "dose_rate", "cpm"] = "time",
    order: Literal["asc", "desc"] = "desc",
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    demo: bool = False,
) -> Page:
    """До 31 календарного дня. В режиме demo доступен снимок 16.11–15.12.2026."""
    now, result = context(station, demo)
    end = end or now.date()
    if end.year < 2 or end > now.date():
        raise HTTPException(422, "Дата окончания вне доступного периода.")
    start = start or end - timedelta(days=6)
    if not 0 <= (end-start).days < 31:
        raise HTTPException(422, "Выберите от 1 до 31 дня в хронологическом порядке.")
    if demo and start < sf.SNAPSHOT.date() - timedelta(days=29):
        raise HTTPException(422, "Начало снимка — 16 ноября 2026 года.")
    if min_dose is not None and max_dose is not None and min_dose > max_dose:
        raise HTTPException(422, "Нижняя граница выше верхней.")

    since = datetime.combine(start, time.min, sf.UTC)
    until = min(now, datetime.combine(end, time.max, sf.UTC))
    records = sf.history(station, start, end + timedelta(days=1), demo)
    data = sf.normalize(records, station, until, since)
    selected = []
    for stamp, row in data:
        dose = sf.dose(row["value"])
        if (min_dose is None or dose >= min_dose) and (max_dose is None or dose <= max_dose):
            selected.append({"time": stamp, "cpm": row["value"], "dose_rate": dose})
    # Время однозначно упорядочивает замеры с одинаковым показанием.
    selected.sort(key=lambda item: (item[sort], item["time"]), reverse=order == "desc")
    offset = (page-1)*page_size
    return Page(**result, start=since, end=until, min_dose=min_dose, max_dose=max_dose,
                sort=sort, order=order, before_filter=len(data), total=len(selected),
                page=page, page_size=page_size, pages=(len(selected)+page_size-1)//page_size,
                items=selected[offset:offset+page_size])

