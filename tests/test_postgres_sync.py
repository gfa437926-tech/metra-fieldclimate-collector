import os
import unittest
from unittest.mock import AsyncMock, patch
from datetime import datetime, timezone, timedelta

os.environ.setdefault("FIELDCLIMATE_CLIENT_ID", "unit-test-client")
os.environ.setdefault("FIELDCLIMATE_CLIENT_SECRET", "unit-test-secret")
os.environ.setdefault("FIELDCLIMATE_POSTGRES", "postgresql://test:test@127.0.0.1:5432/test")

from app import config
from app.postgres_sync import (as_list, extract_records, parser_should_hold_cursor, parse_timestamp, parse_timezone_offset, split_time_range, station_payload, sync_window, wait_for_database)


class PostgresSyncParsingTests(unittest.TestCase):
    def test_as_list_supports_wrapped_station_payload(self):
        self.assertEqual(as_list({"stations": [{"id": "s1"}]}), [{"id": "s1"}])

    def test_station_payload_normalizes_name_and_geojson_coordinates(self):
        station = station_payload({
            "id": "station-1",
            "name": {"original": "Original", "custom": "North Farm"},
            "position": {"geo": {"coordinates": [36.2, 34.1]}, "altitude": 850},
        })
        self.assertEqual(station["station_id"], "station-1")
        self.assertEqual(station["station_name"], "North Farm")
        self.assertEqual(station["longitude"], 36.2)
        self.assertEqual(station["latitude"], 34.1)
        self.assertEqual(station["altitude_m"], 850)


    def test_station_payload_preserves_zero_coordinates_and_altitude(self):
        station = station_payload({
            "id": "station-zero",
            "name": "Zero Point",
            "coordinates": {"latitude": 0, "longitude": 0, "altitude": 0},
        })
        self.assertEqual(station["latitude"], 0)
        self.assertEqual(station["longitude"], 0)
        self.assertEqual(station["altitude_m"], 0)

    def test_parse_timestamp_converts_epoch_milliseconds_to_utc(self):
        parsed = parse_timestamp(1_700_000_000_000)
        self.assertIsNotNone(parsed)
        self.assertEqual(parsed.tzinfo, timezone.utc)
        self.assertEqual(int(parsed.timestamp()), 1_700_000_000)

    def test_extract_records_aligns_sensor_series_to_dates(self):
        records = extract_records({
            "dates": [1_700_000_000, 1_700_003_600],
            "data": [{
                "name": "Air temperature",
                "code": "TA",
                "unit": "°C",
                "values": {"avg": [12.5, 13.0], "min": [10.0, 10.5]},
            }],
        })
        self.assertEqual(len(records), 2)
        self.assertEqual(records[0]["measurements"]["TA"]["values"]["avg"], 12.5)
        self.assertEqual(records[1]["measurements"]["TA"]["values"]["min"], 10.5)


    def test_extract_records_supports_sensor_dictionary_payload(self):
        records = extract_records({
            "dates": [1_700_000_000],
            "data": {
                "TA": {
                    "name": "Air temperature",
                    "unit": "°C",
                    "aggr": {"avg": [19.25]},
                }
            },
        })
        self.assertEqual(len(records), 1)
        self.assertEqual(
            records[0]["measurements"]["TA"]["values"]["avg"],
            19.25,
        )


    def test_timezone_offset_is_parsed_in_minutes(self):
        self.assertEqual(parse_timezone_offset({"timezone_offset": 180}), 180)
        self.assertEqual(parse_timezone_offset({"station": {"timezone_offset": -60}}), -60)
        self.assertIsNone(parse_timezone_offset({"timezone_offset": 900}))

    def test_epoch_timestamp_is_normalized_from_station_local_time_to_utc(self):
        parsed = parse_timestamp(1_700_000_000, timezone_offset_minutes=120)
        expected = datetime.fromtimestamp(1_700_000_000 - 7200, tz=timezone.utc)
        self.assertEqual(parsed, expected)

    def test_naive_iso_timestamp_uses_station_offset(self):
        parsed = parse_timestamp("2023-11-14T22:13:20", timezone_offset_minutes=120)
        expected = datetime.fromtimestamp(1_700_000_000 - 7200, tz=timezone.utc)
        self.assertEqual(parsed, expected)

    def test_explicit_iso_timezone_is_not_adjusted_twice(self):
        parsed = parse_timestamp("2023-11-15T00:13:20+02:00", timezone_offset_minutes=120)
        expected = datetime.fromtimestamp(1_700_000_000, tz=timezone.utc)
        self.assertEqual(parsed, expected)

    def test_extract_records_normalizes_station_local_epoch_timestamps(self):
        records = extract_records({
            "dates": [1_700_000_000],
            "data": [{
                "name": "Air temperature",
                "code": "TA",
                "values": {"avg": [17.5]},
            }],
        }, timezone_offset_minutes=120)
        expected = datetime.fromtimestamp(1_700_000_000 - 7200, tz=timezone.utc)
        self.assertEqual(records[0]["recorded_at"], expected)

    def test_sync_window_applies_station_offset_to_api_query(self):
        now = datetime(2026, 12, 23, 12, 0, tzinfo=timezone.utc)
        start, end = sync_window("hourly", None, None, now, 180)
        self.assertEqual(end, int((now + timedelta(hours=3)).timestamp()))
        self.assertEqual(start, int((now - timedelta(days=30) + timedelta(hours=3)).timestamp()))

    def test_incremental_sync_window_uses_group_specific_overlap(self):
        now = datetime(2026, 12, 23, 12, 0, tzinfo=timezone.utc)
        last = now - timedelta(hours=10)
        hourly_start, _ = sync_window("hourly", last, None, now, 0)
        daily_start, _ = sync_window("daily", last, None, now, 0)
        self.assertEqual(hourly_start, int((last - timedelta(hours=24)).timestamp()))
        self.assertEqual(daily_start, int((last - timedelta(hours=48)).timestamp()))


    def test_incremental_cursor_takes_precedence_over_old_latest_reading(self):
        now = datetime(2026, 12, 23, 12, 0, tzinfo=timezone.utc)
        old_reading = now - timedelta(days=20)
        last_requested = now - timedelta(hours=2)
        start, end = sync_window("hourly", old_reading, last_requested, now, 120)
        self.assertEqual(
            start,
            int((last_requested - timedelta(hours=24) + timedelta(hours=2)).timestamp()),
        )
        self.assertEqual(end, int((now + timedelta(hours=2)).timestamp()))


    def test_future_incremental_cursor_is_ignored_after_clock_adjustment(self):
        now = datetime(2026, 12, 23, 12, 0, tzinfo=timezone.utc)
        future = now + timedelta(hours=4)
        last_reading = now - timedelta(days=3)
        start, end = sync_window("hourly", last_reading, future, now, 0)
        self.assertEqual(start, int((last_reading - timedelta(hours=24)).timestamp()))
        self.assertEqual(end, int(now.timestamp()))

    def test_nonempty_unparsed_provider_payload_holds_cursor(self):
        self.assertTrue(parser_should_hold_cursor({"dates": [1_700_000_000], "data": []}, []))
        self.assertTrue(parser_should_hold_cursor([{"unexpected": "shape"}], []))
        self.assertFalse(parser_should_hold_cursor({"dates": [], "data": []}, []))
        self.assertFalse(parser_should_hold_cursor(None, []))
        self.assertFalse(parser_should_hold_cursor({"dates": [1_700_000_000]}, [{"recorded_at": datetime(2026, 12, 23, tzinfo=timezone.utc)}]))

    def test_explicit_no_data_period_response_is_a_successful_empty_result(self):
        self.assertFalse(parser_should_hold_cursor(
            {"message": "No data for period: 2026-11-30 09:40:26 - 2026-12-30 09:40:26"},
            [],
        ))
        self.assertTrue(parser_should_hold_cursor(
            {"message": "Unrecognized provider response"},
            [],
        ))


    def test_default_lookback_never_exceeds_configured_subscription_window(self):
        self.assertGreaterEqual(config.DATA_ACCESS_DAYS, 1)
        self.assertGreaterEqual(config.LOOKBACK_DAYS, 1)
        self.assertLessEqual(config.LOOKBACK_DAYS, config.DATA_ACCESS_DAYS)


    def test_historical_requests_are_split_into_bounded_windows_without_time_gaps(self):
        start = 1_700_000_000
        end = start + (150 * 86400)
        windows = split_time_range(start, end, chunk_days=60)

        self.assertEqual(len(windows), 3)
        self.assertEqual(windows[0], (start, start + 60 * 86400))
        self.assertEqual(windows[1][0], windows[0][1] - 1)
        self.assertEqual(windows[1][1], start + 120 * 86400 - 1)
        self.assertEqual(windows[2][0], windows[1][1] - 1)
        self.assertEqual(windows[2][1], end)
        self.assertTrue(all((right - left) <= 60 * 86400 for left, right in windows))

    def test_zero_length_request_range_still_has_one_safe_window(self):
        stamp = 1_700_000_000
        self.assertEqual(split_time_range(stamp, stamp, 60), [(stamp, stamp)])

    def test_reversed_request_range_is_rejected(self):
        with self.assertRaises(ValueError):
            split_time_range(100, 99, 60)

    def test_extract_records_ignores_invalid_timestamps(self):
        self.assertEqual(extract_records([{"timestamp": "not-a-date"}]), [])


class WorkerStartupTests(unittest.IsolatedAsyncioTestCase):
    async def test_wait_for_database_retries_transient_connection_failure(self):
        attempts = {"count": 0}

        def fail_once_then_connect():
            attempts["count"] += 1
            if attempts["count"] == 1:
                raise OSError("PostgreSQL service is still starting")

        with patch(
            "app.postgres_sync.reset_stale_sync_requests",
            side_effect=fail_once_then_connect,
        ), patch(
            "app.postgres_sync.asyncio.sleep",
            new_callable=AsyncMock,
        ) as sleep:
            await wait_for_database(retry_seconds=7)

        self.assertEqual(attempts["count"], 2)
        sleep.assert_awaited_once_with(7)


if __name__ == "__main__":
    unittest.main()
