# FieldClimate API contract

The local .NET API reads normalized observations from the dedicated PostgreSQL database.

## Health

`GET /api/v1/health`

Returns service status and the connected database name.

## Stations

`GET /api/v1/stations?search=...&limit=500&offset=0`

Returns a paginated `items` array. Each station contains:

- `stationId`
- `stationName`
- `latitude`, `longitude`, `altitudeM`
- `firstSeenAt`, `lastSyncedAt`

## Readings

`GET /api/v1/stations/{stationId}/readings?group=hourly|daily&limit=100&from=...&to=...`

Returns normalized measurements and observation timestamps. The `raw_data` database column is not exposed.

## Synchronization history

`GET /api/v1/sync/runs?limit=20`

Returns recent run identifiers, timestamps, status, station count, and reading count. Internal error text and raw provider payloads are not exposed.

## Security

- API binds to loopback by default.
- CORS is restricted to configured local development origins.
- FieldClimate OAuth credentials remain server-side.
- Do not expose this API to a LAN or public network until authenticated access is implemented and explicitly configured.
