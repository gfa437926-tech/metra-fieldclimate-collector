# FieldClimate project register

**Last updated:** 2026-12-30  
**Working branch:** `feat/local-postgresql-dotnet-flutter`  
**Release status:** In progress — not a production release.

## Live Windows verification — 2026-12-30

The first real installation and provider synchronization were executed on the user's Windows machine. This is an in-progress field verification, not a production release.

- Existing PostgreSQL 17.12 service on port 5432 was detected and reused. The dedicated database is `fieldclimate_local`; no unrelated PostgreSQL database was altered.
- Windows PowerShell 5.1 script encoding was normalized to UTF-8 with BOM on the installed scripts. DPAPI launch scripts were locally patched to trim the encrypted text before `ConvertTo-SecureString`; the same fix is now committed to the working branch for both API and worker launchers.
- DPAPI decryption for the worker configuration was confirmed under the installing/elevated Windows identity `thinkstaaition-\administrator`. The non-elevated `LENOVO` account could not access the protected ProgramData configuration and must not be substituted for the DPAPI owner.
- Live OAuth client-credentials token acquisition succeeded without exposing the token.
- The Python worker reached the real FieldClimate API; station and data endpoints returned HTTP 200. The first live synchronization logged 33 stations processed and 19,295 reading rows upserted, with overall run status `partial` and 10 station/group errors.
- At least one rejected station/group response was inspected: provider returned the explicit message `No data for period: 2026-11-30 09:40:26 - 2026-12-30 09:40:26`. This is a valid empty range, not malformed sensor data. The worker parser now treats only the explicit `No data for period:` message as a successful empty result; unknown non-empty responses still hold the cursor to prevent data loss.
- PostgreSQL worker/parser CI run 75 passed after the no-data handling change. The tests cover both the explicit empty-period message and an unknown provider message that must continue to hold the cursor.
- API and Worker launchers use the shared machine-scoped DPAPI helper, run the executables in independent hidden processes, and return a failure to Task Scheduler when the child exits. The new installer registers both tasks as SYSTEM at Windows startup and includes a bounded PostgreSQL-startup retry in the worker.
- The API has been relaunched directly from its DPAPI configuration and was observed running with listener `127.0.0.1:5187` (process 9412 in the user's latest check). A subsequent live API read check confirmed `status=healthy`, database `fieldclimate_local`, and 33 persisted stations; the latest visible sync-run row is `partial`, 33 stations, and 19,295 readings. Thus API-to-PostgreSQL reads are confirmed after the relaunch. The independent-hidden-process launcher and SYSTEM startup-task design passed Windows installer CI run 190; on-machine upgrade, reboot, and device verification remain outstanding.
- Two worker-named processes were observed in a parent/child relationship (PID 1908 parent, PID 1628 child). This is consistent with PyInstaller one-file process bootstrapping and is not, by itself, proof of duplicate synchronization. Do not terminate either process until its role is confirmed.

## Runtime hardening on the working branch

- API, Worker, installer, and PostgreSQL bootstrap settings now use machine-scoped DPAPI. The shared helper reads legacy CurrentUser DPAPI files during an elevated upgrade, then writes LocalMachine DPAPI files. ProgramData ACLs are restricted to SYSTEM and Administrators.
- API and sync worker are registered as `NT AUTHORITY\\SYSTEM` startup tasks, independent of interactive logon. The worker retries transient PostgreSQL startup failures. Backup/restore shortcuts self-elevate. Inno Setup generates a temporary PowerShell script to stop only FieldClimate tasks/processes before file replacement; PostgreSQL is not stopped or modified.
- Windows installer workflow run 190 (`52729550090`) completed successfully on source commit `62916b65d5738dcd5a9f9b1feea68a403aaa1edd`. Both jobs passed: Android Flutter dependency resolution, analysis, unit/widget tests, and APK build; then Windows Flutter desktop/web build, self-contained .NET API publish, PyInstaller worker package, PowerShell validation, LocalMachine DPAPI round-trip, CurrentUser legacy migration, actual `SYSTEM` scheduled-task DPAPI decrypt test, packaged PowerShell 5.1 parse, and Inno Setup compilation.
- The installer workflow's .NET step is `dotnet publish` (build/package), not `dotnet test`; the Python step packages the worker. The separate PostgreSQL worker-test workflow run 77 (`52725975635`) passed after the no-data parser and database-startup retry tests were added.
- Artifacts from run 190: `fieldclimate-windows-installer` (ID `18232577893`, 105,667,585 bytes) and `fieldclimate-android-apk` (ID `18230898726`, 24,694,557 bytes); both were downloaded from GitHub, their ZIP integrity checks passed, and the contained files were extracted and identified as a Windows PE executable and Android APK.
- Extracted file SHA-256: Windows `FieldClimate-Setup-0.1.0-x64.exe` = `31b401b13a380b689bc248866555335943ea945b11fcf4dd79530dc86759b232`; Android `FieldClimate-Android.apk` = `b9abe70beebc12a63f128400ffc67afde62d5e341f10a0f8e8d4069f08e81603`.
- After run 190, the branch advanced through project-register-only commits `68f1639`, `3c7d939`, and `ed48fed`; current head is `ed48fed6c04999f2ba3e69b7c940f574097e8cb7`. These commits only update `PROJECT-STATUS.md`; no application or installer source changed after built source commit `62916b65`. The artifacts therefore match the current branch's executable code, but remain CI build artifacts pending on-machine upgrade and device verification. The Windows installer PE has no embedded Authenticode signature; users may see a SmartScreen warning.


## Live verification still outstanding

1. Confirm the readings endpoint exposes the stored hourly/daily records through the API (health and the 33-station endpoint are already verified).
2. Verify the next completed worker cycle and updated totals after deploying the corrected worker; the first partial run is confirmed as 33 stations and 19,295 readings.
3. Confirm remaining nine parser failures are also explicit no-data responses or identify their distinct provider messages; only one exact message was inspected directly.
4. Verify subsequent synchronization is clean after deploying the tested worker build, and confirm the saved cursor advances only for the explicit provider no-data response or fully parsed data.
5. Verify the upgraded SYSTEM scheduled tasks survive Windows restart and start API/Worker before interactive logon.
6. Install the run-190 Windows package as an elevated upgrade after taking a backup; verify legacy DPAPI migration, SYSTEM task start, API health, and continuity of the existing database.
7. Test actual Android installation and USB reverse forwarding. No device-side test has yet been recorded.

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
4. Live FieldClimate OAuth and first synchronization are now verified against the user's actual account: 33 stations and 19,295 readings were processed in a partial run. One error response was confirmed as an explicit no-data period; the parser fix is tested. Remaining station/group outcomes and a clean second sync after deploying the new worker must be verified.
5. Physical Android installation, USB port forwarding, and device-side API connectivity still require a connected, authorized phone test.
6. iOS output is unsigned. API LAN access with authentication and HTTPS has not been implemented; the iOS artifact is a compile result, not yet a working remote client for a Windows-hosted database.
7. The current installed copy still has its previous per-user DPAPI/task configuration. The new installer will migrate it to machine-scoped DPAPI and SYSTEM-at-startup tasks; its safe upgrade, reboot test, and Task Scheduler restart behavior on the user's Windows machine remain outstanding.
8. Backup/restore is covered by PostgreSQL CI, but the Windows dialogs and scripts still need execution testing on a real Windows installation.
9. OpenStreetMap tiles require internet. The default public tile service is best-effort, subject to its published usage policy, and must not be used for bulk/offline downloads.

## Change control

- All work remains on `feat/local-postgresql-dotnet-flutter`.
- No merge to the default branch has been performed.
- No live user PostgreSQL database has been modified.
- Do not present temporary artifacts as a final production release until clean Windows install, live provider, and physical-device checks are complete.
