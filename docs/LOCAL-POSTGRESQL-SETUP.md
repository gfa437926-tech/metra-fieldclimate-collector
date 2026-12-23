# FieldClimate local PostgreSQL deployment

## Target architecture

FieldClimate is a standalone local application on Windows. It uses a dedicated PostgreSQL database named `fieldclimate_local` with schema `fieldclimate`.

Components:

- Flutter client for Android, Windows, and web.
- .NET API for local orchestration and station/reading queries.
- Background synchronization worker for the official FieldClimate API.
- PostgreSQL database `fieldclimate_local`.

No Supabase, SQLite, Docker, or Render dependency is part of the target deployment.

## Installer requirements

1. Detect a PostgreSQL service and verify it is reachable. The supported minimum is PostgreSQL 15; PostgreSQL 14 and older are rejected because they are out of upstream support as of December 2026. The installer never upgrades an existing server automatically. It only installs a new instance if no service/process or conflicting paths are detected.
2. If no PostgreSQL service exists, the installer downloads a pinned EDB PostgreSQL 18.7-4 x64 package, verifies SHA-256 and Authenticode publisher signature, and installs it into dedicated FieldClimate paths. If an existing service is found, it is reused without upgrade or replacement. If an unregistered PostgreSQL process or conflicting data/install paths are detected, setup stops for manual review.
3. Create a dedicated database login used only by this application and the `fieldclimate_local` database. Generate strong credentials and store application/admin connection settings using Windows DPAPI.
4. Apply versioned migrations only to `fieldclimate_local`.
5. Register the .NET API and synchronization worker as per-user Windows logon tasks, with restart behavior and structured logs. The current tasks run while the installing Windows user is signed in; they stop at logoff and restart at the next logon. Running as machine-wide Windows services is a separate future deployment task.
6. Start the Flutter desktop app and verify the local API health endpoint.
7. Provide a first-run screen for FieldClimate OAuth client credentials. Keep credentials server-side.
8. Run initial station discovery and synchronization, then use a configurable two-hour default schedule with retry/backoff, per-station incremental cursors, and idempotent upserts. The default makes 24 hourly/daily data requests per device per day before retries, providing headroom under the basic published API quota; confirm the actual subscription tier before increasing the frequency.
9. Read each station's `timezone_offset` from the documented station detail endpoint, cache it for seven days, offset API query windows as required, and normalize local timestamps to UTC before PostgreSQL storage.

If the detected PostgreSQL instance cannot safely host the dedicated database, stop and show a diagnostic rather than changing other database settings.

## Security requirements

- Never ship FieldClimate client secrets, database passwords, or administrator credentials in Flutter code, web assets, APKs, logs, or Git.
- Bind the local API to loopback by default. Android LAN access is opt-in and must require authenticated access and explicit network configuration.
- Use three dedicated logins: `fieldclimate_app` owns the schema and is reserved for migrations; `fieldclimate_api` has column-level SELECT rights only; `fieldclimate_worker` has SELECT/INSERT/UPDATE rights required for synchronization.
- The bootstrap pins EDB PostgreSQL 18.7-4 for automatic installation and verifies the executable's SHA-256 and Authenticode signature before running it. The setup displays a security notice and requires acknowledgement before installing this package.
- The installer asks for the active FieldClimate API subscription tier: Tier 1 (last 31 days, 48 requests/device/day), Tier 2 (last 365 days, 500 requests/device/day), or Tier 3 (full history, 1,500 requests/device/day). The selected tier sets the initial lookback; historical data pulls are split into sequential windows of at most 60 days. Tier 3 is capped at 100 years in this client.
- EDB's discussion of revision 18.7-4 states that it bundles libxml2 2.15.4 without a backport for CVE-2026-137068 and that EDB could not confirm whether the vulnerability applies to PostgreSQL server/tools. Review this advisory and replace the pinned package when a confirmed fixed Windows build is available.
- API access is restricted to an explicit column allowlist. Raw station metadata, raw provider payloads, synchronization error summaries, private request metadata, and worker error details are not granted to the API role. The API may read only the approved manual-request status columns so the dashboard can show queued/processing/completed state.
- Keep raw provider payloads private; expose normalized authorized fields only.
- Protect generated secrets using Windows DPAPI or an equivalent OS credential store. The API runtime configuration contains only its read-only connection string; the worker configuration contains only its write-capable DSN and OAuth secrets; installer-only credentials are stored separately and are not loaded by either application process.
- Provide backup/restore for the dedicated database without exporting secrets in plain text.

## Migration

The initial schema is `database/postgresql/001_initial_schema.sql`. Apply it only to `fieldclimate_local`. Do not apply legacy hosted-database scripts.

## Acceptance checks

- Other applications and databases remain unchanged.
- The PostgreSQL service is healthy and the dedicated database can be addressed independently.
- Migration version is recorded and repeatable.
- OAuth credentials are absent from client bundles and logs.
- Station-local timestamps are normalized to UTC using the provider's station timezone offset; the offset and verification time are retained in private station metadata.
- Repeated syncs use per-station/per-group request cursors with 24-hour hourly and 48-hour daily overlap windows, rather than repeatedly downloading the entire initial lookback period. The default two-hour schedule makes 24 hourly/daily data requests per device per day before occasional station-timezone refreshes and retries.
- A manual sync records its outcome in `fieldclimate.sync_runs`.
- Repeated syncs do not duplicate readings.
- The API returns station and reading data from PostgreSQL.
- Backup uses PostgreSQL custom format and can be restored into a separately named verification database. The restore utility must not drop or overwrite the live database.

## Station map

The Flutter client renders station coordinates using `flutter_map` and shows OpenStreetMap attribution. Observation data and API calls remain local; map tiles are fetched from the configured tile source and therefore require internet access. The default public OSM raster service is best-effort, has no SLA, requires clear attribution and request identification, and must not be used for bulk prefetch/offline map downloads. The tile URL can be changed at build time through `FIELDCLIMATE_MAP_TILE_URL` to a provider whose terms and service level match the deployment.
