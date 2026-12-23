-- Standalone FieldClimate local PostgreSQL schema.
-- Apply only to the dedicated fieldclimate_local database.
BEGIN;

CREATE SCHEMA IF NOT EXISTS fieldclimate;

CREATE TABLE IF NOT EXISTS fieldclimate.schema_migrations (
    version       text PRIMARY KEY,
    applied_at    timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS fieldclimate.stations (
    station_id       text PRIMARY KEY,
    station_name     text,
    latitude         double precision,
    longitude        double precision,
    altitude_m       double precision,
    metadata         jsonb NOT NULL DEFAULT '{}'::jsonb,
    first_seen_at    timestamptz NOT NULL DEFAULT now(),
    last_synced_at   timestamptz
);

CREATE TABLE IF NOT EXISTS fieldclimate.readings (
    id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    station_id       text NOT NULL REFERENCES fieldclimate.stations(station_id) ON DELETE RESTRICT,
    station_name     text,
    recorded_at      timestamptz NOT NULL,
    group_name       text NOT NULL CHECK (group_name IN ('hourly', 'daily')),
    latitude         double precision,
    longitude        double precision,
    altitude_m       double precision,
    measurements     jsonb NOT NULL DEFAULT '{}'::jsonb,
    raw_data         jsonb NOT NULL DEFAULT '{}'::jsonb,
    fetched_at       timestamptz NOT NULL DEFAULT now(),
    created_at       timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_fieldclimate_reading UNIQUE (station_id, recorded_at, group_name)
);

CREATE INDEX IF NOT EXISTS ix_fieldclimate_readings_station_time
    ON fieldclimate.readings (station_id, recorded_at DESC);
CREATE INDEX IF NOT EXISTS ix_fieldclimate_readings_time
    ON fieldclimate.readings (recorded_at DESC);
CREATE INDEX IF NOT EXISTS ix_fieldclimate_readings_measurements
    ON fieldclimate.readings USING gin (measurements);

CREATE TABLE IF NOT EXISTS fieldclimate.sync_runs (
    id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    started_at       timestamptz NOT NULL DEFAULT now(),
    finished_at      timestamptz,
    status           text NOT NULL CHECK (status IN ('running', 'succeeded', 'partial', 'failed')),
    stations_seen    integer NOT NULL DEFAULT 0 CHECK (stations_seen >= 0),
    readings_upserted integer NOT NULL DEFAULT 0 CHECK (readings_upserted >= 0),
    error_summary    text
);

CREATE TABLE IF NOT EXISTS fieldclimate.sync_state (
    state_key        text PRIMARY KEY,
    state_value      jsonb NOT NULL,
    updated_at       timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS fieldclimate.sync_requests (
    id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    requested_at     timestamptz NOT NULL DEFAULT now(),
    requested_by     text NOT NULL DEFAULT 'local-client',
    status           text NOT NULL DEFAULT 'queued'
                     CHECK (status IN ('queued', 'processing', 'succeeded', 'partial', 'failed')),
    started_at       timestamptz,
    lease_heartbeat_at timestamptz,
    finished_at      timestamptz,
    sync_run_id      uuid REFERENCES fieldclimate.sync_runs(id) ON DELETE SET NULL,
    error_summary    text
);

-- Idempotent upgrade for databases created before worker lease heartbeats.
ALTER TABLE fieldclimate.sync_requests
    ADD COLUMN IF NOT EXISTS lease_heartbeat_at timestamptz;

CREATE INDEX IF NOT EXISTS ix_fieldclimate_sync_requests_status_time
    ON fieldclimate.sync_requests (status, requested_at);

-- Only one manual request may be queued or processing at a time.
CREATE UNIQUE INDEX IF NOT EXISTS uq_fieldclimate_sync_request_active
    ON fieldclimate.sync_requests ((1))
    WHERE status IN ('queued', 'processing');

INSERT INTO fieldclimate.schema_migrations(version)
VALUES ('001_initial_schema')
ON CONFLICT (version) DO NOTHING;

COMMENT ON SCHEMA fieldclimate IS
    'Isolated FieldClimate/METOS data owned by the FieldClimate application.';
COMMENT ON TABLE fieldclimate.readings IS
    'Normalized FieldClimate observations; raw_data is retained for traceability and is never exposed directly to clients.';

COMMIT;
