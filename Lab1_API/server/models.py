from datetime import datetime
from typing import Literal

from pydantic import BaseModel


class Stations(BaseModel):
    stations: dict[str, str]
    docs: str
    current: str
    history: str
    measurements: str


class StationData(BaseModel):
    source: str
    mode: Literal["live", "snapshot"]
    as_of: datetime
    station: str
    place: str
    detector: str
    unit: str


class Current(StationData):
    captured_at: datetime
    location: dict | None
    cpm: float
    dose_rate: float
    age_seconds: int
    status: Literal["fresh", "stale", "archive"]
    weather: dict | None


class Measurement(BaseModel):
    time: datetime
    cpm: float
    dose_rate: float


class Interval(BaseModel):
    start: datetime
    count: int
    average: float | None


class History(StationData):
    period: str
    start: datetime
    last: datetime
    count: int
    minimum: float
    average: float
    maximum: float
    interval: str
    series: list[Interval]
    measurements: list[Measurement] | None = None


class Page(StationData):
    start: datetime
    end: datetime
    min_dose: float | None
    max_dose: float | None
    sort: str
    order: str
    before_filter: int
    total: int
    page: int
    page_size: int
    pages: int
    items: list[Measurement]
