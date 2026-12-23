import os
import unittest
from datetime import datetime, timezone

os.environ.setdefault("FIELDCLIMATE_CLIENT_ID", "unit-test-client")
os.environ.setdefault("FIELDCLIMATE_CLIENT_SECRET", "unit-test-secret")
os.environ.setdefault("FIELDCLIMATE_POSTGRES", "postgresql://test:test@127.0.0.1:5432/test")

from app.postgres_sync import as_list, extract_records, parse_timestamp, station_payload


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

    def test_extract_records_ignores_invalid_timestamps(self):
        self.assertEqual(extract_records([{"timestamp": "not-a-date"}]), [])


if __name__ == "__main__":
    unittest.main()
