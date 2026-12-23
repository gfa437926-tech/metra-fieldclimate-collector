# FieldClimate project register

**Last updated:** 2026-12-23  
**Working branch:** `feat/local-postgresql-dotnet-flutter`  
**Release status:** In progress — not a production release.

## Scope

Standalone FieldClimate / METOS monitoring application:

- Flutter clients for Android 5.0+, Windows, web, and iOS.
- .NET 10 local API.
- PostgreSQL database `fieldclimate_local`.
- Python OAuth synchronization worker.
- Windows installer and maintenance tools.

The local runtime does not depend on Supabase, SQLite, Docker, or Render.

## Implemented

- PostgreSQL schema for stations, observations, sync runs, sync cursors, migration history, and manual sync requests.
- Idempotent station/reading upserts and parser support for list- and map-shaped sensor payloads.
- Station timezone offset handling, UTC normalization, 7-day timezone cache, incremental hourly/daily request windows, and per-station/per-group request cursors.
- Historical data pulls are split into sequential windows of no more than 60 days. Shared boundary seconds are safe because readings are uniquely keyed; the cursor advances only after the full group range succeeds.
- Cursor protection: non-empty unparseable provider responses do not advance the cursor; future legacy reading/cursor timestamps are ignored after clock changes.
- Configurable initial history access based on the selected FieldClimate API tier: Tier 1 (31 days), Tier 2 (365 days), or Tier 3 (full-history access, client capped at 100 years).
- Default scheduled synchronization every two hours (24 hourly/daily data requests per device per day, before occasional metadata refresh and retries), leaving headroom under the basic published quota.
- OAuth token expiry/refresh and bounded retry for 401, 429, 5xx, timeout, and transport errors.
- Separate PostgreSQL logins:
  - `fieldclimate_app`: schema/migration owner.
  - `fieldclimate_api`: column-level read access and a restricted manual-request insert.
  - `fieldclimate_worker`: SELECT/INSERT/UPDATE on operational tables; no DELETE, schema creation, or migration-ledger access.
- Repeatable permissions migration that revokes stale excess grants before reapplying minimum privileges.
- .NET endpoints for health, station search/pagination, readings/date filters, sync history, enqueueing manual requests, and reading the approved status fields of those requests.
- Production API has no cross-origin browser access by default; development origins are isolated in Development settings.
- Flutter Arabic RTL client with connection settings, station search, hourly/daily readings, selectable sensor time-series chart, interactive station map, and a manual sync action with periodically refreshed request status.
- OpenStreetMap attribution is displayed; map tile URL is configurable at build time and map tiles require internet.
- Windows bootstrap detects and reuses a PostgreSQL service without upgrade, or installs a pinned EDB package after SHA-256/signature verification and explicit security acknowledgement.
- Bootstrap refuses occupied/unrecognized databases and ambiguous PostgreSQL services.
- API-only, worker-only, and installer-only DPAPI configurations. Installer credentials retain the PostgreSQL admin role name for backup/restore.
- Windows Start Menu backup and safe restore-to-new-database verification tools.
- Android 5+ APK and Google Platform-Tools are included in the Windows installer workflow. Device selection and USB reverse forwarding are implemented.
- Windows setup asks the user to select their actual API subscription tier; Tier 1 is the default. This selection does not upgrade or activate the provider subscription.

## Manual synchronization

- Flutter calls `POST /api/v1/sync`; the API can enqueue a request but cannot manipulate observations.
- The API may read only approved request status fields (queued, processing, succeeded, partial, failed); requester identity and worker error details remain private.
- The worker claims a request with `FOR UPDATE SKIP LOCKED`, runs synchronization, records the outcome, and requeues a request left processing for more than 30 minutes.
- A partial unique index permits only one queued/processing request at a time.
- Flutter refreshes request status periodically without exposing worker error details.

## Verified CI results

| Area | Run | Result |
|---|---:|---|
| PostgreSQL schema, parser/timezone tests, chunked-history tests, stale-grant cleanup, role boundaries, manual queue, custom backup and restore | `51367799562` | Passed |
| .NET build and API integration with read-only API role, safe manual request status, and production CORS check | `51366440678` | Passed |
| Flutter analyze, unit/widget tests, Android APK, web build, Windows desktop build, unsigned iOS compile | `51366509394` | Build jobs passed; final run completion was being finalized at last verification |
| Windows installer pipeline with embedded Android APK/ADB, web client, .NET API, worker, tier picker and PostgreSQL setup scripts | `51367754061` | In progress at last verification |

Flutter build artifacts from run `51366509394`:

- Android APK + web: https://api.github.com/repos/gfa437926-tech/metra-fieldclimate-collector/actions/artifacts/17676083066/zip
- Windows desktop: https://api.github.com/repos/gfa437926-tech/metra-fieldclimate-collector/actions/artifacts/17675489513/zip

These are temporary CI artifacts, not signed production releases. They expire after the configured retention period.

## Outstanding verification / limitations

1. The latest Windows installer has not yet completed its packaging workflow. A successful script parser step does not prove that EDB PostgreSQL installation succeeds on a clean Windows device.
2. EDB PostgreSQL 18.7-4 has an unresolved bundled-libxml2 advisory; the installer requires explicit acknowledgement. Replace the pinned package when a confirmed fixed Windows package is available.
3. Real FieldClimate OAuth and live station synchronization have not been verified with the user's credentials or a real METOS station.
4. Physical Android installation, USB port forwarding, and device-side API connectivity still require a connected, authorized phone test.
5. iOS output is unsigned. The API currently binds to loopback on the Windows host; secure LAN access with authentication and HTTPS has not been implemented, so the iOS client is a compile artifact, not yet a working remote client for a Windows-hosted database.
6. The Windows API/worker use per-user logon scheduled tasks. They run while the installing user is signed in; they are not yet machine-wide Windows services.
7. Backup/restore is covered by PostgreSQL CI, but the Windows dialogs and scripts still need execution testing on a real Windows installation.
8. OpenStreetMap tiles require internet. The default public tile service is best-effort, subject to its published usage policy, and must not be used for bulk/offline downloads.

## Change control

- All work remains on `feat/local-postgresql-dotnet-flutter`.
- No merge to the default branch has been performed.
- No live user PostgreSQL database has been modified.
- Do not present temporary artifacts as a final production release until the Windows clean-install, live provider, and physical-device checks are complete.
