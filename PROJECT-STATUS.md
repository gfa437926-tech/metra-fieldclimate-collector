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

- PostgreSQL schema for stations, readings, sync runs, sync cursors, migration history, and manual sync requests.
- Idempotent station/reading upserts and parser support for list- and map-shaped sensor payloads.
- Station timezone offset handling, UTC normalization, seven-day timezone cache, incremental hourly/daily request windows, and per-station/per-group request cursors.
- Historical data pulls are split into sequential windows of no more than 60 days, with a one-second overlap between adjacent requests to avoid boundary gaps even if provider bounds are exclusive. Readings are uniquely keyed, and the cursor advances only after the full group range succeeds.
- Cursor protection: non-empty unparseable provider responses do not advance the cursor; future legacy reading/cursor timestamps are ignored after clock changes.
- Configurable initial history access based on the selected FieldClimate API tier: Tier 1 (31 days), Tier 2 (365 days), or Tier 3 (full history, client capped at 100 years).
- Default scheduled synchronization every two hours (24 hourly/daily data requests per device per day, before occasional metadata refresh and retries), leaving headroom under the basic published quota.
- OAuth token expiry/refresh and bounded retry for 401, 429, 5xx, timeout, and transport errors.
- Separate PostgreSQL logins:
  - `fieldclimate_app`: schema/migration owner.
  - `fieldclimate_api`: column-level read access and a restricted manual-request insert.
  - `fieldclimate_worker`: SELECT/INSERT/UPDATE on operational tables; no DELETE, schema creation, or migration-ledger access.
- Repeatable permissions migration that revokes stale excess grants before reapplying minimum privileges.
- .NET endpoints for health, station search/pagination, readings/date filters, sync history, enqueueing manual requests, and reading approved request status fields.
- Production API has no cross-origin browser access by default; development origins are isolated in Development settings.
- Flutter Arabic RTL client with connection settings, station search, hourly/daily readings, selectable sensor time-series chart, interactive station map, and manual sync status polling.
- Flutter unwraps the actual sensor entries from the PostgreSQL measurement envelope (`measurements.values`) and retains compatibility with older direct sensor maps; widget/model tests cover both payload shapes.
- OpenStreetMap attribution is displayed; map tile URL is configurable at build time and map tiles require internet.
- Windows bootstrap detects and reuses a PostgreSQL service without upgrading it, or installs a pinned EDB package after SHA-256/signature verification and explicit security acknowledgement.
- Bootstrap refuses occupied/unrecognized databases and ambiguous PostgreSQL services.
- API-only, worker-only, and installer-only DPAPI configurations. Installer credentials retain the PostgreSQL administrator role and selected API tier across reinstall.
- Windows Start Menu backup and safe restore-to-new-database verification tools.
- Android 5+ APK and Google Platform-Tools are included in the Windows installer workflow. Device selection and USB reverse forwarding are implemented.
- Windows setup asks the user to select their actual API subscription tier; Tier 1 is the default. This selection does not change or upgrade the provider subscription.

## Manual synchronization

- Flutter calls `POST /api/v1/sync`; the API can enqueue a request but cannot manipulate observations.
- The API may read only approved request status fields (queued, processing, succeeded, partial, failed); requester identity and worker error details remain private.
- The worker claims a request with `FOR UPDATE SKIP LOCKED`, runs synchronization, records its outcome, and requeues a request left processing for more than 30 minutes.
- A partial unique index permits only one queued/processing request at a time.
- Flutter refreshes request status periodically without exposing worker error details.

## Verified CI results

| Area | Run | Result |
|---|---:|---|
| Flutter latest Android 5+ APK, model envelope tests, Windows Desktop, web | `51372289583` | Android/Windows/web jobs passed; iOS unsigned compile still queued at last check |
| Latest APK artifact with sensor envelope fix | `51372289599` | APK build passed and artifact uploaded; Windows installer package still running |

| PostgreSQL schema, parser/timezone tests, chunked-history tests, stale-grant cleanup, role boundaries, manual queue, custom backup and restore | `51367799562` | Passed |
| .NET build and API integration with read-only API role, safe manual request status, and production CORS check | `51366440678` | Passed |
| Flutter analyze/tests, Android APK, web build, Windows desktop build, unsigned iOS compile | `51366509394` | Passed |
| Android APK build included in Windows installer pipeline | `51367754061` | Passed |
| Windows installer package | `51367754061` | Failed in Flutter Web build because the generated project included Windows but not Web; the pipeline now generates both platforms |
| Corrected Windows installer pipeline | `51369632107` | Running at last check |

## Available build artifact

Latest APK after sensor-payload mapping fix:
- [Android APK ZIP](https://api.github.com/repos/gfa437926-tech/metra-fieldclimate-collector/actions/artifacts/17680695060/zip)
- Expires **2027-01-06 15:47 UTC**.

Latest standalone Windows Desktop build:
- [Windows Desktop ZIP](https://api.github.com/repos/gfa437926-tech/metra-fieldclimate-collector/actions/artifacts/17677904621/zip)
- Expires **2027-01-06 15:42 UTC**.

The Windows installer run containing these updated client assets is still building; do not substitute the previous installer artifact for the updated one.


The latest Android APK built by the installer pipeline:

- [Android APK artifact ZIP](https://api.github.com/repos/gfa437926-tech/metra-fieldclimate-collector/actions/artifacts/17676863236/zip)
- Artifact expires: **2027-01-06 15:26 UTC**.
- Workflow: https://github.com/gfa437926-tech/metra-fieldclimate-collector/actions/runs/51367754061

This artifact is a temporary CI build, not a signed production release.

An earlier successful Flutter run produced:
- [Android APK + web artifact ZIP](https://api.github.com/repos/gfa437926-tech/metra-fieldclimate-collector/actions/artifacts/17676083066/zip)
- [Windows desktop artifact ZIP](https://api.github.com/repos/gfa437926-tech/metra-fieldclimate-collector/actions/artifacts/17675489513/zip)
- Both expire on **2027-01-06**.

## Outstanding verification / limitations

1. The corrected Windows installer pipeline must still complete Flutter Windows/Web builds, .NET publish, PyInstaller worker packaging, PowerShell parser validation, payload assembly, and Inno Setup compilation.
2. EDB PostgreSQL automatic installation has not been executed on a clean Windows 10/11 machine. CI checks the packaging and PowerShell parser, not the live vendor installer.
3. EDB PostgreSQL 18.7-4 has an unresolved bundled-libxml2 advisory; the installer requires explicit acknowledgement. Replace the pinned package when a confirmed fixed Windows build is available.
4. Real FieldClimate OAuth and live station synchronization have not been verified with account credentials and an actual METOS station.
5. Physical Android installation, USB port forwarding, and device-side API connectivity still require a connected, authorized phone test.
6. iOS output is unsigned. API LAN access with authentication and HTTPS has not been implemented; the iOS artifact is a compile result, not yet a working remote client for a Windows-hosted database.
7. The Windows API/worker use per-user logon scheduled tasks. They run while the installing user is signed in; they are not machine-wide Windows services.
8. Backup/restore is covered by PostgreSQL CI, but the Windows dialogs and scripts still need execution testing on a real Windows installation.
9. OpenStreetMap tiles require internet. The default public tile service is best-effort, subject to its published usage policy, and must not be used for bulk/offline downloads.

## Change control

- All work remains on `feat/local-postgresql-dotnet-flutter`.
- No merge to the default branch has been performed.
- No live user PostgreSQL database has been modified.
- Do not present temporary artifacts as a final production release until clean Windows install, live provider, and physical-device checks are complete.
