-- Runtime least-privilege grants for the standalone FieldClimate application.
-- Reapplying this migration removes previously granted excess privileges.
-- Run after fieldclimate_app, fieldclimate_api, and fieldclimate_worker exist.
BEGIN;

REVOKE ALL PRIVILEGES ON DATABASE fieldclimate_local
    FROM PUBLIC, fieldclimate_api, fieldclimate_worker;
GRANT CONNECT ON DATABASE fieldclimate_local
    TO fieldclimate_app, fieldclimate_api, fieldclimate_worker;

REVOKE ALL PRIVILEGES ON SCHEMA fieldclimate
    FROM PUBLIC, fieldclimate_api, fieldclimate_worker;
GRANT USAGE ON SCHEMA fieldclimate
    TO fieldclimate_api, fieldclimate_worker;

REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA fieldclimate
    FROM PUBLIC, fieldclimate_api, fieldclimate_worker;
REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA fieldclimate
    FROM PUBLIC, fieldclimate_api, fieldclimate_worker;

-- The API may read only explicitly approved columns.
GRANT SELECT (
    station_id, station_name, latitude, longitude, altitude_m,
    first_seen_at, last_synced_at
) ON fieldclimate.stations TO fieldclimate_api;

GRANT SELECT (
    station_id, station_name, recorded_at, group_name,
    latitude, longitude, altitude_m, measurements, fetched_at
) ON fieldclimate.readings TO fieldclimate_api;

GRANT SELECT (
    id, started_at, finished_at, status, stations_seen, readings_upserted
) ON fieldclimate.sync_runs TO fieldclimate_api;

-- The API can enqueue a request but cannot read or modify the queue.
GRANT INSERT (requested_by) ON fieldclimate.sync_requests TO fieldclimate_api;
GRANT SELECT (
    id, requested_at, status, started_at, finished_at, sync_run_id
) ON fieldclimate.sync_requests TO fieldclimate_api;

-- The worker is the only runtime principal allowed to inspect/claim requests.
GRANT SELECT, UPDATE ON fieldclimate.sync_requests TO fieldclimate_worker;

-- The worker can mutate operational data, but cannot delete, create objects,
-- or read/write the schema migration ledger.
GRANT SELECT, INSERT, UPDATE ON
    fieldclimate.stations,
    fieldclimate.readings,
    fieldclimate.sync_runs,
    fieldclimate.sync_state
TO fieldclimate_worker;

GRANT SELECT, UPDATE ON fieldclimate.sync_requests TO fieldclimate_worker;

-- Future tables receive no runtime privileges by default.
-- A reviewed migration must grant the exact columns/tables required.
ALTER DEFAULT PRIVILEGES FOR ROLE fieldclimate_app IN SCHEMA fieldclimate
    REVOKE ALL ON TABLES FROM PUBLIC, fieldclimate_api, fieldclimate_worker;
ALTER DEFAULT PRIVILEGES FOR ROLE fieldclimate_app IN SCHEMA fieldclimate
    REVOKE ALL ON SEQUENCES FROM PUBLIC, fieldclimate_api, fieldclimate_worker;

COMMIT;
