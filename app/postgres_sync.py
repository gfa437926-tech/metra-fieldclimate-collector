import asyncio
import logging
from datetime import datetime, timezone, timedelta
from typing import Any
from urllib.parse import quote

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


def parse_timezone_offset(payload: Any) -> int | None:
    """Read FieldClimate's station timezone_offset, expressed in minutes."""
    if not isinstance(payload, dict):
        return None

    for key in ("timezone_offset", "timezone_offset_minutes", "timezoneOffset"):
        value = payload.get(key)
        if value in (None, ""):
            continue
        try:
            offset = int(float(value))
        except (TypeError, ValueError, OverflowError):
            continue
        if -14 * 60 <= offset <= 14 * 60:
            return offset

    for key in ("station", "data", "location", "timezone"):
        nested = payload.get(key)
        if isinstance(nested, dict):
            nested_offset = parse_timezone_offset(nested)
            if nested_offset is not None:
                return nested_offset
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
        "timezone_offset_minutes": parse_timezone_offset(item),
        "provider_metadata": item,
        "last_synced_at": datetime.now(timezone.utc),
    }


def parse_timestamp(value: Any, timezone_offset_minutes: int = 0):
    """Convert FieldClimate station-local timestamps to a normalized UTC instant.

    Numeric timestamps and naive date strings returned by FieldClimate represent
    the station's local wall clock. Explicitly zoned ISO strings are already
    unambiguous and are converted directly to UTC.
    """
    if isinstance(value, (int, float)):
        seconds = value / 1000 if value > 10_000_000_000 else value
        seconds -= timezone_offset_minutes * 60
        return datetime.fromtimestamp(seconds, tz=timezone.utc)

    if isinstance(value, str):
        try:
            parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
            if parsed.tzinfo is None:
                parsed = parsed.replace(tzinfo=timezone.utc) - timedelta(minutes=timezone_offset_minutes)
            else:
                parsed = parsed.astimezone(timezone.utc)
            return parsed
        except ValueError:
            return None
    return None


def extract_records(payload: Any, timezone_offset_minutes: int = 0) -> list[dict]:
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
            stamp = parse_timestamp(raw_date, timezone_offset_minutes)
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
            stamp = parse_timestamp(item.get(key), timezone_offset_minutes)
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


def cached_timezone_info(metadata: Any):
    if not isinstance(metadata, dict):
        return None, None
    offset = metadata.get("timezone_offset_minutes")
    checked_at = metadata.get("timezone_checked_at")
    try:
        offset = int(offset)
        checked = datetime.fromisoformat(str(checked_at).replace("Z", "+00:00"))
        if checked.tzinfo is None:
            checked = checked.replace(tzinfo=timezone.utc)
        else:
            checked = checked.astimezone(timezone.utc)
    except (TypeError, ValueError, OverflowError):
        return None, None
    if -14 * 60 <= offset <= 14 * 60:
        return offset, checked
    return None, None


async def resolve_station_timezone(
    api: FieldClimateClient,
    station: dict,
    cached_metadata: Any,
    now: datetime,
) -> tuple[int | None, dict]:
    """Use list metadata, a fresh DB cache, then the documented station detail endpoint."""
    supplied_offset = station.pop("timezone_offset_minutes", None)
    provider_metadata = station.pop("provider_metadata", {})
    cached_offset, checked_at = cached_timezone_info(cached_metadata)

    if supplied_offset is not None:
        offset = supplied_offset
        checked = now
        source = "user_stations"
    elif (
        cached_offset is not None
        and checked_at is not None
        and checked_at <= now + timedelta(minutes=30)
        and now - checked_at < timedelta(days=config.TIMEZONE_CACHE_DAYS)
    ):
        offset = cached_offset
        checked = checked_at
        source = "database_cache"
    else:
        try:
            detail = await api.get(f"/station/{quote(station['station_id'], safe='')}")
            offset = parse_timezone_offset(detail)
            checked = now
            source = "station_detail"
            if offset is None:
                # METOS documents timezone_offset as present for configured local
                # station time. An absent value is treated as UTC and logged.
                offset = 0
                log.warning("Station %s has no timezone_offset; assuming UTC", station["station_id"])
        except Exception as exc:
            if cached_offset is not None:
                offset = cached_offset
                checked = checked_at or now
                source = "stale_database_cache"
                log.warning(
                    "Timezone detail unavailable for station %s; using cached offset %s minutes: %s",
                    station["station_id"], offset, exc,
                )
            else:
                return None, {
                    "provider": provider_metadata,
                    "timezone_offset_minutes": None,
                    "timezone_checked_at": None,
                    "timezone_offset_source": "unavailable",
                }

    metadata = {
        "provider": provider_metadata,
        "timezone_offset_minutes": offset,
        "timezone_checked_at": checked.isoformat(),
        "timezone_offset_source": source,
    }
    return offset, metadata


def parser_should_hold_cursor(payload: Any, records: list[dict]) -> bool:
    """Return True when a non-empty provider response had no parseable readings.

    Explicit provider "No data for period" responses are successful empty results:
    there is no reading payload to parse, so the requested period can be checkpointed.
    Other non-empty, unparseable responses still hold the cursor to prevent data loss
    when the provider changes its response shape or the parser misses a sensor format.
    """
    if records or payload is None:
        return False
    if isinstance(payload, dict):
        message = payload.get("message")
        if (
            isinstance(message, str)
            and message.strip().casefold().startswith("no data for period:")
        ):
            return False
        dates = payload.get("dates")
        if isinstance(dates, list):
            return len(dates) > 0
        for key in ("data", "items", "result"):
            value = payload.get(key)
            if isinstance(value, list):
                return len(value) > 0
        return bool(payload)
    if isinstance(payload, list):
        return len(payload) > 0
    return True


def reset_stale_sync_requests() -> None:
    """Requeue a manual request left processing by a worker that stopped."""
    with psycopg.connect(config.POSTGRES_DSN) as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                UPDATE fieldclimate.sync_requests
                SET status = 'queued',
                    started_at = NULL,
                    lease_heartbeat_at = NULL,
                    error_summary = NULL
                WHERE status = 'processing'
                  AND COALESCE(lease_heartbeat_at, started_at) < now() - interval '30 minutes'
                """
            )
            if cursor.rowcount:
                log.warning("Requeued %d stale manual sync request(s)", cursor.rowcount)


def touch_sync_request(request_id) -> bool:
    """Renew the processing lease while a long manual synchronization is active."""
    with psycopg.connect(config.POSTGRES_DSN) as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                UPDATE fieldclimate.sync_requests
                SET lease_heartbeat_at = now()
                WHERE id = %s AND status = 'processing'
                """,
                (request_id,),
            )
            return cursor.rowcount == 1


def claim_sync_request():
    """Atomically claim one queued request; concurrent workers skip locked rows."""
    with psycopg.connect(config.POSTGRES_DSN) as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                WITH candidate AS (
                    SELECT id
                    FROM fieldclimate.sync_requests
                    WHERE status = 'queued'
                    ORDER BY requested_at, id
                    LIMIT 1
                    FOR UPDATE SKIP LOCKED
                )
                UPDATE fieldclimate.sync_requests AS request
                SET status = 'processing',
                    started_at = now(),
                    lease_heartbeat_at = now(),
                    finished_at = NULL,
                    error_summary = NULL
                FROM candidate
                WHERE request.id = candidate.id
                RETURNING request.id
                """
            )
            row = cursor.fetchone()
            return row[0] if row else None


def complete_sync_request(
    request_id,
    status: str,
    sync_run_id=None,
    error_summary: str | None = None,
) -> None:
    if status not in {"succeeded", "partial", "failed"}:
        raise ValueError(f"Unsupported manual sync request status: {status}")

    with psycopg.connect(config.POSTGRES_DSN) as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                UPDATE fieldclimate.sync_requests
                SET status = %s,
                    lease_heartbeat_at = NULL,
                    finished_at = now(),
                    sync_run_id = %s,
                    error_summary = %s
                WHERE id = %s
                  AND status = 'processing'
                """,
                (status, sync_run_id, error_summary[:8000] if error_summary else None, request_id),
            )
            if cursor.rowcount != 1:
                log.warning("Manual sync request %s was not in processing state", request_id)


async def _manual_request_heartbeat(request_id) -> None:
    """Renew the lease every two minutes while the manual sync is still running."""
    while True:
        await asyncio.sleep(120)
        try:
            renewed = await asyncio.to_thread(touch_sync_request, request_id)
            if not renewed:
                log.warning(
                    "Manual sync request %s no longer owns a processing lease",
                    request_id,
                )
                return
        except asyncio.CancelledError:
            raise
        except Exception:
            # A transient DB failure should not abort a running sync. The next
            # heartbeat retries; stale-lease recovery remains the crash fallback.
            log.exception("Could not renew manual sync request lease %s", request_id)


async def process_manual_sync_request(request_id) -> None:
    log.info("Processing manual synchronization request %s", request_id)
    heartbeat_task = asyncio.create_task(_manual_request_heartbeat(request_id))
    try:
        result = await sync_once()
        complete_sync_request(
            request_id,
            result["status"],
            sync_run_id=result["run_id"],
        )
    except asyncio.CancelledError:
        raise
    except Exception as exc:
        log.exception("Manual synchronization request %s failed", request_id)
        try:
            complete_sync_request(
                request_id,
                "failed",
                error_summary=f"{type(exc).__name__}: {exc}",
            )
        except Exception:
            log.exception("Could not mark manual synchronization request %s as failed", request_id)
    finally:
        heartbeat_task.cancel()
        try:
            await heartbeat_task
        except asyncio.CancelledError:
            pass


def latest_readings_by_group(station_id: str) -> dict[str, datetime]:
    with psycopg.connect(config.POSTGRES_DSN) as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                SELECT group_name, max(recorded_at)
                FROM fieldclimate.readings
                WHERE station_id = %s
                GROUP BY group_name
                """,
                (station_id,),
            )
            return {group: timestamp for group, timestamp in cursor.fetchall() if timestamp is not None}


def load_sync_cursors() -> dict[str, datetime]:
    with psycopg.connect(config.POSTGRES_DSN) as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                "SELECT state_key, state_value FROM fieldclimate.sync_state WHERE state_key LIKE 'cursor:%'"
            )
            states = cursor.fetchall()

    cursors = {}
    for key, value in states:
        if not isinstance(value, dict):
            continue
        stamp = value.get("last_requested_end_utc")
        if not stamp:
            continue
        try:
            parsed = datetime.fromisoformat(str(stamp).replace("Z", "+00:00"))
            if parsed.tzinfo is None:
                parsed = parsed.replace(tzinfo=timezone.utc)
            cursors[key] = parsed.astimezone(timezone.utc)
        except ValueError:
            log.warning("Ignoring invalid synchronization cursor for %s", key)
    return cursors


def save_sync_cursor(station_id: str, group: str, end_utc: datetime, timezone_offset_minutes: int) -> None:
    key = f"cursor:{station_id}:{group}"
    value = Jsonb({
        "last_requested_end_utc": end_utc.isoformat(),
        "timezone_offset_minutes": timezone_offset_minutes,
    })
    with psycopg.connect(config.POSTGRES_DSN) as connection:
        with connection.cursor() as cursor:
            cursor.execute(
                """
                INSERT INTO fieldclimate.sync_state(state_key, state_value, updated_at)
                VALUES (%s, %s, now())
                ON CONFLICT (state_key) DO UPDATE
                SET state_value = EXCLUDED.state_value, updated_at = now()
                """,
                (key, value),
            )


def split_time_range(start: int, end: int, chunk_days: int | None = None) -> list[tuple[int, int]]:
    """Split provider timestamps into bounded windows with a shared boundary.

    Adjacent requests overlap by one second. The database uniqueness key
    makes a repeated boundary observation harmless and avoids a missing
    observation if a provider endpoint treats either bound as exclusive.
    """
    if end < start:
        raise ValueError("end timestamp must not be earlier than start timestamp")
    chunk_seconds = max(1, chunk_days or config.FETCH_CHUNK_DAYS) * 86400
    windows = []
    cursor = start
    while cursor < end:
        chunk_end = min(cursor + chunk_seconds, end)
        windows.append((cursor, chunk_end))
        if chunk_end == end:
            break
        cursor = max(cursor + 1, chunk_end - 1)
    if not windows:
        windows.append((start, end))
    return windows


def sync_window(
    group: str,
    last_recorded_at: datetime | None,
    last_requested_end_utc: datetime | None,
    now_utc: datetime,
    timezone_offset_minutes: int,
) -> tuple[int, int]:
    # The 24-hour hourly overlap also covers legacy rows whose station-local
    # epoch was stored as UTC before timezone normalization was introduced.
    overlap = timedelta(hours=24) if group == "hourly" else timedelta(hours=48)
    references = []
    if last_recorded_at is not None:
        if last_recorded_at.tzinfo is None:
            last_recorded_at = last_recorded_at.replace(tzinfo=timezone.utc)
        last_recorded_at = last_recorded_at.astimezone(timezone.utc)
        if last_recorded_at > now_utc + timedelta(minutes=30):
            # Rows written by older worker versions may contain station-local
            # epochs incorrectly interpreted as UTC, appearing in the future.
            log.warning("Ignoring future legacy reading timestamp %s during cursor calculation", last_recorded_at)
            last_recorded_at = None
        else:
            references.append(last_recorded_at)

    if last_requested_end_utc is not None:
        if last_requested_end_utc.tzinfo is None:
            last_requested_end_utc = last_requested_end_utc.replace(tzinfo=timezone.utc)
        last_requested_end_utc = last_requested_end_utc.astimezone(timezone.utc)
        if last_requested_end_utc > now_utc + timedelta(minutes=30):
            log.warning(
                "Ignoring future synchronization cursor %s after host clock adjustment",
                last_requested_end_utc,
            )
        else:
            references.append(last_requested_end_utc)

    if references:
        start_utc = max(references) - overlap
    else:
        start_utc = now_utc - timedelta(days=config.LOOKBACK_DAYS)

    offset = timedelta(minutes=timezone_offset_minutes)
    start = int((start_utc + offset).timestamp())
    end = int((now_utc + offset).timestamp())
    return start, end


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
        now_utc = datetime.now(timezone.utc)
        station_response = await api.get("/user/stations")
        station_candidates = [
            station_payload(x) for x in as_list(station_response) if isinstance(x, dict)
        ]
        stations = [station for station in station_candidates if station]
        with psycopg.connect(config.POSTGRES_DSN) as connection:
            with connection.cursor() as cursor:
                cursor.execute("SELECT station_id, metadata FROM fieldclimate.stations")
                cached_metadata = dict(cursor.fetchall())

        ready_stations = []
        station_count = 0
        for station in stations:
            offset, metadata = await resolve_station_timezone(
                api, station, cached_metadata.get(station["station_id"]), now_utc
            )
            if offset is None:
                errors.append(f"{station['station_id']}: timezone_offset unavailable")
                log.error("Skipping station %s because its timezone offset is unavailable", station["station_id"])
                continue
            station["timezone_offset_minutes"] = offset
            station["metadata"] = Jsonb(metadata)
            with psycopg.connect(config.POSTGRES_DSN) as connection:
                with connection.cursor() as cursor:
                    cursor.execute(UPSERT_STATION, station)
            station_count += 1
            ready_stations.append(station)

        sync_cursors = load_sync_cursors()
        for station in ready_stations:
            offset = station.get("timezone_offset_minutes")
            if offset is None:
                continue
            previous = latest_readings_by_group(station["station_id"])
            for group in config.GROUPS:
                try:
                    cursor_key = f"cursor:{station['station_id']}:{group}"
                    start, end = sync_window(
                        group,
                        previous.get(group),
                        sync_cursors.get(cursor_key),
                        now_utc,
                        offset,
                    )
                    group_reading_count = 0
                    for chunk_start, chunk_end in split_time_range(start, end):
                        payload = await api.get(
                            f"/data/{quote(station['station_id'], safe='')}/{group}/from/{chunk_start}/to/{chunk_end}"
                        )
                        records = extract_records(payload, offset)
                        if parser_should_hold_cursor(payload, records):
                            raise ValueError(
                                "FieldClimate returned a non-empty response but no records were parsed; "
                                "the sync cursor was not advanced to prevent data loss."
                            )
                        fetched_at = datetime.now(timezone.utc)
                        rows = [{
                            "station_id": station["station_id"],
                            "station_name": station["station_name"],
                            "recorded_at": item["recorded_at"],
                            "group_name": group,
                            "latitude": station["latitude"],
                            "longitude": station["longitude"],
                            "altitude_m": station["altitude_m"],
                            "measurements": Jsonb({
                                "group": group,
                                "timezone_offset_minutes": offset,
                                "values": item["measurements"],
                            }),
                            "raw_data": Jsonb(item["measurements"]),
                            "fetched_at": fetched_at,
                        } for item in records]
                        if rows:
                            with psycopg.connect(config.POSTGRES_DSN) as connection:
                                with connection.cursor() as cursor:
                                    cursor.executemany(UPSERT_READING, rows)
                        group_reading_count += len(rows)
                        reading_count += len(rows)

                    save_sync_cursor(station["station_id"], group, now_utc, offset)
                    sync_cursors[cursor_key] = now_utc
                    log.info(
                        "%s %s: %d records upserted across %d bounded requests; station UTC offset=%+d minutes",
                        station["station_id"], group, group_reading_count,
                        len(split_time_range(start, end)), offset,
                    )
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
        log.info(
            "Sync completed status=%s stations=%d readings=%d errors=%d",
            status, station_count, reading_count, len(errors),
        )
        return {"run_id": run_id, "status": status}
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


async def wait_for_database(retry_seconds: int = 10) -> None:
    """Wait for PostgreSQL to accept connections during Windows startup.

    Windows may start the FieldClimate scheduled task before the PostgreSQL
    service is fully ready. Retry transient connection failures without
    terminating the worker task.
    """
    delay = max(1, retry_seconds)
    while True:
        try:
            reset_stale_sync_requests()
            return
        except asyncio.CancelledError:
            raise
        except (psycopg.OperationalError, OSError):
            log.exception(
                "PostgreSQL is not ready during worker startup; retrying in %d seconds",
                delay,
            )
            await asyncio.sleep(delay)


async def main():
    if not config.POSTGRES_DSN:
        raise RuntimeError("Set FIELDCLIMATE_POSTGRES to the dedicated FieldClimate PostgreSQL database.")

    await wait_for_database()
    loop = asyncio.get_running_loop()
    next_periodic_sync = loop.time()
    next_stale_request_check = loop.time() + 60

    while True:
        try:
            now = loop.time()
            if now >= next_stale_request_check:
                reset_stale_sync_requests()
                next_stale_request_check = now + 60

            request_id = claim_sync_request()
            if request_id is not None:
                await process_manual_sync_request(request_id)
                # A manual run satisfies the immediate observation refresh;
                # do not run a second full cycle immediately afterwards.
                next_periodic_sync = loop.time() + config.INTERVAL_SECONDS
                continue

            now = loop.time()
            if now >= next_periodic_sync:
                try:
                    await sync_once()
                except asyncio.CancelledError:
                    raise
                except Exception:
                    log.exception("Scheduled synchronization cycle failed; retrying at the next interval")
                next_periodic_sync = loop.time() + config.INTERVAL_SECONDS
                continue

            # Poll the request queue frequently, without changing the scheduled
            # provider polling cadence.
            await asyncio.sleep(min(10, max(1, next_periodic_sync - now)))
        except asyncio.CancelledError:
            raise
        except Exception:
            log.exception("Synchronization worker loop error")
            await asyncio.sleep(10)


if __name__ == "__main__":
    import sys

    asyncio.run(sync_once() if "--once" in sys.argv[1:] else main())
