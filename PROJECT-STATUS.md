# FieldClimate project register

**Last updated:** 2026-12-23  
**Working branch:** `feat/local-postgresql-dotnet-flutter`  
**Release status:** In progress — not a production release.

## Scope

This repository is being prepared as a standalone FieldClimate / METOS monitoring application:

- Flutter client for Android, Windows, web, and iOS.
- .NET 10 local API.
- PostgreSQL database `fieldclimate_local`.
- Python OAuth synchronization worker.
- Windows installer.

The local runtime does not depend on Supabase, SQLite, Docker, or Render.

## Implemented

- PostgreSQL schema for stations, readings, synchronization runs, synchronization state, and migration history.
- Idempotent station and reading upserts.
- Parser support for list-shaped and dictionary-shaped sensor data.
- OAuth token expiry handling and bounded retry for HTTP 429, 5xx, timeout, and transport failures.
- .NET endpoints for health, station search/pagination, readings/date filters, and sync history.
- Flutter Arabic RTL client with connection settings, station search, hourly/daily readings, and sync history.
- Windows bootstrap scripts that request credentials through Windows dialogs, encrypt application configuration with DPAPI, create the dedicated local database/login, and register per-user startup tasks.
- CI workflows for Python/PostgreSQL, .NET/PostgreSQL integration, Flutter platform builds, and Windows installer packaging.

## Verified CI

| Area | Latest observed result |
|---|---|
| Python worker tests and PostgreSQL schema | Passed — run `51345785182` |
| .NET build and PostgreSQL API integration | Passed — run `51344479111` |
| Android APK and Flutter web build | Passed — run `51344712478` |
| Windows desktop build | Passed — run `51344712478` |
| iOS unsigned compile | Passed — run `51344561430`; a newer run is pending |
| Windows installer compilation | In progress — run `51346041942` |

CI artifacts are temporary GitHub Actions artifacts and expire after their configured retention period.

## Outstanding work / limitations

1. The current Windows installer requires PostgreSQL to be installed already. Automatic PostgreSQL installation is not included yet.
2. The installer and bootstrap scripts still need execution testing on a clean Windows machine with a real PostgreSQL service.
3. The API and worker currently share one dedicated database login. Separate read-only API and write-capable worker roles remain a security-hardening task.
4. Real FieldClimate OAuth and data synchronization have not yet been verified with live account credentials.
5. Android USB forwarding is attempted only when ADB and a connected device are already available during setup. Physical-device testing remains outstanding.
6. LAN access is not enabled; the API remains loopback-bound. Do not expose it to a LAN until authentication is implemented.
7. The iOS output is unsigned; no signed IPA or App Store package is produced.
8. Backup/restore and upgrade/rollback tests on an actual Windows PostgreSQL installation remain outstanding.

## Change control

- Work remains on the feature branch.
- No merge to `main` has been performed.
- No production PostgreSQL database has been modified.
- Do not describe this branch or its artifacts as a fully tested production release until the outstanding items above are completed.
