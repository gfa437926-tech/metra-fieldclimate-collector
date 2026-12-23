-- Runtime least-privilege grants for the standalone FieldClimate application.
-- Run after the owner role, API role, and worker role have been created.
BEGIN;

REVOKE CONNECT ON DATABASE fieldclimate_local FROM PUBLIC;
GRANT CONNECT ON DATABASE fieldclimate_local TO fieldclimate_app, fieldclimate_api, fieldclimate_worker;

REVOKE ALL ON SCHEMA fieldclimate FROM PUBLIC;
GRANT USAGE ON SCHEMA fieldclimate TO fieldclimate_api, fieldclimate_worker;

REVOKE ALL ON ALL TABLES IN SCHEMA fieldclimate FROM PUBLIC;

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

GRANT SELECT, INSERT, UPDATE ON
    fieldclimate.stations,
    fieldclimate.readings,
    fieldclimate.sync_runs,
    fieldclimate.sync_state
TO fieldclimate_worker;

ALTER DEFAULT PRIVILEGES FOR ROLE fieldclimate_app IN SCHEMA fieldclimate
    REVOKE ALL ON TABLES FROM PUBLIC;
-- Future tables receive no runtime grants by default. Add only the permissions
-- required by each reviewed migration; schema_migrations remains owner-only.

COMMIT;
