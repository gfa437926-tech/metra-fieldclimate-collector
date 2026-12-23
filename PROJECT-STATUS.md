# FieldClimate project register

**Last updated:** 2026-12-23  
**Working branch:** `feat/local-postgresql-dotnet-flutter`  
**Release status:** In progress — not a production release.

## Scope

Standalone FieldClimate / METOS monitoring application:

- Flutter clients for Android, Windows, web, and iOS.
- .NET 10 local API.
- PostgreSQL database `fieldclimate_local`.
- Python OAuth synchronization worker.
- Windows installer and maintenance tools.

The runtime path does not depend on Supabase, SQLite, Docker, or Render.

## Implemented

- PostgreSQL schema for stations, readings, sync runs, sync state, and migration history.
- Idempotent station and reading upserts; parser handles list and dictionary sensor data.
- OAuth token refresh/expiry and bounded retry for 401, 429, 5xx, timeouts, and transport failures.
- Separate PostgreSQL logins:
  - `fieldclimate_app`: schema owner/migration account.
  - `fieldclimate_api`: column-level SELECT only.
  - `fieldclimate_worker`: SELECT/INSERT/UPDATE on runtime data tables; no access to migration history.
- .NET API endpoints for health, station search/pagination, readings/date filters, and synchronization history.
- Flutter Arabic RTL app with connection settings, station search, hourly/daily readings, and sync history.
- Windows bootstrap that detects an existing PostgreSQL service without upgrading it, or downloads a pinned EDB installer, verifies SHA-256 and Authenticode signature, and installs a dedicated PostgreSQL instance when none exists.
- Bootstrap preflight that refuses to take over occupied or unrecognized databases/roles.
- Split DPAPI configurations: API-only, worker-only, and installer-only credentials.
- Windows Start Menu backup and non-destructive restore-to-new-database verification utilities.

## Verified CI results

| Area | Run | Result |
|---|---:|---|
| PostgreSQL schema, parser tests, role grants | `51348102791` | Passed |
| .NET build and API integration using read-only API login | `51348207520` | Passed |
| Earlier Flutter Android APK, web, and Windows builds | `51344712478` | Passed |
| Earlier unsigned iOS compile | `51344561430` | Passed |
| Latest installer packaging and PowerShell validation | `51349655691` | In progress at last check |
| Latest custom backup/restore CI test | New run triggered by workflow change | Pending verification |

Earlier build artifacts are temporary CI artifacts and expire after their configured retention period.

## Remaining verification and limitations

1. Automatic PostgreSQL provisioning has not yet been exercised on a clean Windows 10/11 machine. CI currently checks PowerShell syntax and assembles the installer, not the live EDB installation.
2. EDB PostgreSQL 18.7-4 requires an explicit acknowledgement of its unresolved bundled-libxml2 advisory before automatic installation. Replace the pinned package when a confirmed fixed Windows installer is available.
3. The new backup/restore scripts and their UI need execution testing on Windows. CI is being extended to validate custom-format backup and restore into a separate database.
4. Real FieldClimate OAuth and live station synchronization have not yet been verified using account credentials.
5. Android USB forwarding is attempted only when ADB and a device are connected during setup. Physical-device installation and connection testing remain outstanding.
6. LAN access is intentionally disabled; the API remains loopback-bound.
7. iOS output is unsigned; no signed IPA or App Store package is produced.
8. The installer preserves PostgreSQL and collected data on uninstall; it does not remove the PostgreSQL service or database.

## Change control

- All work remains on this feature branch.
- No merge to the default branch has been performed.
- No live user PostgreSQL database has been modified.
- Do not treat generated CI artifacts as a production release until the Windows, live API, backup/restore, and physical-device tests are complete.
