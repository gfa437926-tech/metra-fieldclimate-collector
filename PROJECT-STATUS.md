# FieldClimate project register

**Last updated:** 2026-12-23  
**Working branch:** `feat/local-postgresql-dotnet-flutter`  
**Release status:** In progress — not a production release.

## Scope

Standalone FieldClimate / METOS station monitoring application:

- Flutter clients for Android 5.0+, Windows, web, and iOS.
- .NET 10 local API.
- PostgreSQL database `fieldclimate_local`.
- Python OAuth synchronization worker.
- Windows installer and maintenance tools.

The local runtime does not depend on Supabase, SQLite, Docker, or Render.

## Implemented

- PostgreSQL schema for stations, observations, sync runs, sync cursors, and migration history.
- Idempotent station/reading upserts and parser support for list- and map-shaped sensor payloads.
- Station timezone offset handling, UTC normalization, 7-day timezone cache, incremental hourly/daily request windows, and per-station/per-group request cursors.
- Cursor protection: non-empty unparseable provider responses do not advance the cursor; future legacy reading/cursor timestamps are ignored after clock changes.
- Tier-aware initial history cap, with 31 days as the default data-access window and a 2-hour default sync cadence.
- OAuth token expiry/refresh and bounded retry for 401, 429, 5xx, timeout, and transport errors.
- Separate PostgreSQL logins:
  - `fieldclimate_app`: schema/migration owner.
  - `fieldclimate_api`: column-level SELECT only.
  - `fieldclimate_worker`: SELECT/INSERT/UPDATE on operational tables; no DELETE, schema creation, or migration ledger access.
- Repeatable permissions migration that revokes stale excess grants before reapplying minimum privileges.
- .NET endpoints for health, station search/pagination, readings/date filters, and synchronization history.
- Production API has no cross-origin browser access by default; development origins are isolated in Development settings.
- Flutter Arabic RTL client with connection settings, search, hourly/daily readings, a selectable sensor time-series chart, station map, sync history, and a manual sync action. The API can enqueue only; the worker claims and executes the request.
- OpenStreetMap attribution is displayed; map tile URL is configurable at build time and map tiles require internet.
- Windows bootstrap detects and reuses a PostgreSQL service without upgrade, or installs a pinned EDB package after SHA-256/signature verification and explicit security acknowledgement.
- Bootstrap refuses occupied/unrecognized databases and ambiguous PostgreSQL services.
- API-only, worker-only, and installer-only DPAPI configurations.
- Windows Start Menu backup and safe restore-to-new-database verification tools.
- Android 5+ APK and Google Platform-Tools are included in the Windows installer workflow. Device selection and USB reverse forwarding are implemented.

## Newly added manual synchronization path

- Flutter exposes `POST /api/v1/sync` through its local API client.
- The API database role has INSERT permission on `sync_requests.requested_by` only; it cannot read queue rows or write observations.
- The worker polls every 10 seconds, claims one queued request with `FOR UPDATE SKIP LOCKED`, records outcome, and requeues a request left processing for more than 30 minutes.
- A partial unique index permits only one queued/processing request at a time.
- Unit and integration tests cover 202/409 API responses, role boundaries, stale recovery, claim, and completion. The latest CI run for these new tests is pending verification.

## Verified CI results

| Area | Run | Result |
|---|---:|---|
| PostgreSQL schema, parser/timezone tests, role hardening, backup/restore | `51361895216` | Passed |
| .NET build and API integration with read-only API login, production CORS check | `51361764355` | Passed |
| Flutter Android APK, web, Windows desktop, unsigned iOS | `51358366395` | Passed |
| New Windows installer pipeline with Gradle cache and Android APK retries | `51362506751` | In progress at last check |

The successful Flutter run produced these artifacts (temporary GitHub Actions downloads):

- Android APK + web: https://api.github.com/repos/gfa437926-tech/metra-fieldclimate-collector/actions/artifacts/17674625060/zip
- Windows desktop: https://api.github.com/repos/gfa437926-tech/metra-fieldclimate-collector/actions/artifacts/17673421858/zip
- iOS unsigned build: https://api.github.com/repos/gfa437926-tech/metra-fieldclimate-collector/actions/artifacts/17675046437/zip

Artifacts expire after the configured retention period. These are CI build outputs, not signed production releases.

## Outstanding verification / limitations

1. The latest Windows installer pipeline is rebuilding the Android APK with Gradle caching and transient Maven retry. The previous installer run failed downloading Maven dependencies with HTTP 429.
2. EDB PostgreSQL automatic installation has not yet been executed on a clean Windows machine. CI currently checks PowerShell syntax and package assembly, not the live installer.
3. The pinned EDB 18.7-4 package has an unresolved bundled-libxml2 advisory; the installer requires explicit acknowledgement. Replace it when a confirmed fixed Windows package is available.
4. Real FieldClimate OAuth and live station synchronization have not been verified with account credentials.
5. Physical Android device installation and USB port forwarding still require a connected, authorized device test.
6. The Windows API/worker use per-user logon scheduled tasks. They run while the installing user is signed in; they are not yet machine-wide Windows services.
7. iOS output is unsigned; no signed IPA or App Store package is produced.
8. Backup/restore is covered by PostgreSQL CI, but the Windows dialogs and scripts still need execution testing on a real Windows installation.
9. OpenStreetMap tiles require internet. The default public tile service is best-effort, subject to its published usage policy, and must not be used for bulk/offline downloads.

## Change control

- All work remains on `feat/local-postgresql-dotnet-flutter`.
- No merge to the default branch has been performed.
- No live user PostgreSQL database has been modified.
- Do not present the branch or temporary artifacts as a final production release until the outstanding Windows, live-provider, and physical-device checks are complete.
