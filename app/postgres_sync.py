import asyncio
import json
import logging
import time
from datetime import datetime, timezone, timedelta
from typing import Any

import psycopg
from psycopg.types.json import Jsonb

from . import config
from .fieldclimate import FieldClimateClient

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("fieldclimate-postgres-sync")


def as_list(payload: Any) -> list:
    if payload is None:
        return []
    if isinstance(payload, list):
        return payload
    if isinstance(payload, dict):
        for key in ("data", "items", "stations", "result"):
            if isinstance(payload.get(key), list):
                return payload[key]
        return [payload]
    return []


def first_value(item: dict, *keys):
    for key in keys:
        value = item.get(key)
        if value is not None and value != "":
            return value
    return None


def first_present(*values):
    for value in values:
        if value is not None and value != "":
            return value
    return None


def station_payload(item: dict) -> dict:
    name = item.get("name")
    if isinstance(name, dict):
        original_name, custom_name = name.get("original"), name.get("custom")
    elif isinstance(name, str):
        original_name = custom_name = name
    else:
        original_name = custom_name = None

    station_id = first_value(item, "station_id", "stationId", "id", "device_id", "deviceId") or original_name
    if isinstance(station_id, dict):
        station_id = station_id.get("original") or station_id.get("id")
    if station_id in (None, ""):
        return {}

    coordinates = item.get("coordinates") or item.get("location") or {}
    coordinates = coordinates if isinstance(coordinates, dict) else {}
    position = item.get("position") or {}
    position = position if isinstance(position, dict) else {}
    geo = position.get("geo") or {}
    geo = geo if isinstance(geo, dict) else {}
    point = geo.get("coordinates") or []
    longitude = first_present(
        first_value(coordinates, "longitude", "lon", "lng"),
        first_value(item, "longitude", "lon", "lng"),
    )
    latitude = first_present(
        first_value(coordinates, "latitude", "lat"),
        first_value(item, "latitude", "lat"),
    )
    if isinstance(point, list) and len(point) >= 2:
        longitude = longitude if longitude is not None else point[0]
        latitude = latitude if latitude is not None else point[1]

    return {
        "station_id": str(station_id).strip(),
        "station_name": custom_name or first_value(item, "custom_name", "station_name", "description") or original_name,
        "latitude": latitude,
        "longitude": longitude,
        "altitude_m": first_present(
            first_value(coordinates, "altitude", "altitude_m"),
            first_value(item, "altitude", "altitude_m"),
            position.get("altitude"),
        ),
        "metadata": Jsonb(item),
        "last_synced_at": datetime.now(timezone.utc),
    }


def parse_timestamp(value):
    if isinstance(value, (int, float)):
        seconds = value / 1000 if value > 10_000_000_000 else value
        return datetime.fromtimestamp(seconds, tz=timezone.utc)
    if isinstance(value, str):
        try:
            parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
            return parsed.replace(tzinfo=timezone.utc) if parsed.tzinfo is None else parsed.astimezone(timezone.utc)
        except ValueError:
            return None
    return None


def extract_records(payload: Any) -> list[dict]:
    records = []
    if isinstance(payload, dict) and isinstance(payload.get("dates"), list):
        raw_sensors = payload.get("data")
        if isinstance(raw_sensors, dict):
            sensors = []
            for sensor_code, descriptor in raw_sensors.items():
                if isinstance(descriptor, dict):
                    normalized = dict(descriptor)
                    normalized.setdefault("code", sensor_code)
                    sensors.append(normalized)
        elif isinstance(raw_sensors, list):
            sensors = raw_sensors
        else:
            sensors = []

        for index, raw_date in enumerate(payload["dates"]):
            stamp = parse_timestamp(raw_date)
            if stamp is None:
                continue
            measurements = {}
            for sensor in sensors:
                if not isinstance(sensor, dict):
                    continue
                series = sensor.get("values")
                if not isinstance(series, dict) or not series:
                    series = sensor.get("aggr")
                if not isinstance(series, dict) or not series:
                    series = sensor.get("vals")
                if not isinstance(series, dict):
                    continue
                values = {
                    str(aggregation): items[index]
                    for aggregation, items in series.items()
                    if isinstance(items, list)
                    and index < len(items)
                    and items[index] is not None
                }
                if values:
                    key = str(sensor.get("code") or sensor.get("name") or sensor.get("ch") or "sensor")
                    measurements[key] = {
                        "name": sensor.get("name"),
                        "unit": sensor.get("unit"),
                        "code": sensor.get("code"),
                        "channel": sensor.get("ch"),
                        "values": values,
                    }
            if measurements:
                records.append({"recorded_at": stamp, "measurements": measurements})
        return records

    for item in as_list(payload):
        if not isinstance(item, dict):
            continue
        stamp = None
        for key in ("recorded_at", "timestamp", "date", "time", "datetime", "dt"):
            stamp = parse_timestamp(item.get(key))
            if stamp:
                break
        if stamp:
            records.append({"recorded_at": stamp, "measurements": item})
    return records


UPSERT_STATION = """
INSERT INTO fieldclimate.stations
(station_id, station_name, latitude, longitude, altitude_m, metadata, last_synced_at)
VALUES (%(station_id)s, %(station_name)s, %(latitude)s, %(longitude)s, %(altitude_m)s, %(metadata)s, %(last_synced_at)s)
ON CONFLICT (station_id) DO UPDATE SET
station_name = EXCLUDED.station_name, latitude = EXCLUDED.latitude,
longitude = EXCLUDED.longitude, altitude_m = EXCLUDED.altitude_m,
metadata = EXCLUDED.metadata, last_synced_at = EXCLUDED.last_synced_at
"""

UPSERT_READING = """
INSERT INTO fieldclimate.readings
(station_id, station_name, recorded_at, group_name, latitude, longitude, altitude_m, measurements, raw_data, fetched_at)
VALUES (%(station_id)s, %(station_name)s, %(recorded_at)s, %(group_name)s, %(latitude)s, %(longitude)s,
        %(altitude_m)s, %(measurements)s, %(raw_data)s, %(fetched_at)s)
ON CONFLICT (station_id, recorded_at, group_name) DO UPDATE SET
station_name = EXCLUDED.station_name, latitude = EXCLUDED.latitude,
longitude = EXCLUDED.longitude, altitude_m = EXCLUDED.altitude_m,
measurements = EXCLUDED.measurements, raw_data = EXCLUDED.raw_data,
fetched_at = EXCLUDED.fetched_at
"""


async def sync_once():
    if not config.POSTGRES_DSN:
        raise RuntimeError("Set FIELDCLIMATE_POSTGRES to the dedicated FieldClimate PostgreSQL database.")
    api = FieldClimateClient()
    with psycopg.connect(config.POSTGRES_DSN) as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                "INSERT INTO fieldclimate.sync_runs(status) VALUES ('running') RETURNING id"
            )
            run_id = cursor.fetchone()[0]

    station_count = reading_count = 0
    errors = []
    try:
        station_response = await api.get("/user/stations")
        stations = [station_payload(x) for x in as_list(station_response) if isinstance(x, dict)]
        stations = [x for x in stations if x]
        with psycopg.connect(config.POSTGRES_DSN) as connection:
            with connection.cursor() as cursor:
                for station in stations:
                    cursor.execute(UPSERT_STATION, station)
        station_count = len(stations)
        end = int(time.time())
        start = int((datetime.now(timezone.utc) - timedelta(days=config.LOOKBACK_DAYS)).timestamp())

        for station in stations:
            for group in config.GROUPS:
                try:
                    payload = await api.get(f"/data/{station['station_id']}/{group}/from/{start}/to/{end}")
                    records = extract_records(payload)
                    fetched_at = datetime.now(timezone.utc)
                    rows = [{
                        "station_id": station["station_id"],
                        "station_name": station["station_name"],
                        "recorded_at": item["recorded_at"],
                        "group_name": group,
                        "latitude": station["latitude"],
                        "longitude": station["longitude"],
                        "altitude_m": station["altitude_m"],
                        "measurements": Jsonb({"group": group, "values": item["measurements"]}),
                        "raw_data": Jsonb(item["measurements"]),
                        "fetched_at": fetched_at,
                    } for item in records]
                    if rows:
                        with psycopg.connect(config.POSTGRES_DSN) as connection:
                            with connection.cursor() as cursor:
                                cursor.executemany(UPSERT_READING, rows)
                    reading_count += len(rows)
                    log.info("%s %s: %d records upserted", station["station_id"], group, len(rows))
                except Exception as exc:
                    errors.append(f"{station['station_id']}:{group}: {type(exc).__name__}: {exc}")
                    log.exception("Sync failed station=%s group=%s", station["station_id"], group)

        status = "failed" if errors and not reading_count and not station_count else "partial" if errors else "succeeded"
        with psycopg.connect(config.POSTGRES_DSN) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    """UPDATE fieldclimate.sync_runs
                       SET finished_at=now(), status=%s, stations_seen=%s,
                           readings_upserted=%s, error_summary=%s WHERE id=%s""",
                    (status, station_count, reading_count, "\n".join(errors)[:8000] or None, run_id),
                )
        log.info("Sync completed status=%s stations=%d readings=%d errors=%d", status, station_count, reading_count, len(errors))
    except Exception as exc:
        with psycopg.connect(config.POSTGRES_DSN) as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    """UPDATE fieldclimate.sync_runs
                       SET finished_at=now(), status='failed', stations_seen=%s,
                           readings_upserted=%s, error_summary=%s WHERE id=%s""",
                    (station_count, reading_count, f"{type(exc).__name__}: {exc}"[:8000], run_id),
                )
        raise
    finally:
        await api.aclose()


async def main():
    while True:
        try:
            await sync_once()
        except asyncio.CancelledError:
            raise
        except Exception:
            log.exception("Synchronization cycle failed; retrying after the configured interval")
        await asyncio.sleep(config.INTERVAL_SECONDS)


if __name__ == "__main__":
    import sys

    asyncio.run(sync_once() if "--once" in sys.argv[1:] else main())
