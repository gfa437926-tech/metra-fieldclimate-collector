# Windows installer

The Inno Setup definition is `FieldClimate.iss`. The release workflow assembles the Flutter desktop client, local Flutter web assets, Android APK, self-contained .NET API, packaged Python worker, PostgreSQL migrations, Google Android Platform-Tools, and Windows setup scripts before compiling the installer.

## PostgreSQL provisioning

1. Search Windows services for registered PostgreSQL instances.
2. If one exists, start it if needed, read its configured port and matching `psql.exe`, and ask for its PostgreSQL administrator role name/password. The installer does not upgrade, replace, or change existing service settings.
3. If no service exists, detect running PostgreSQL processes and remnants in the dedicated install/data paths. If an unregistered instance is detected, stop for manual review.
4. Only if no registered service/process or conflicting application paths are detected, download the pinned EDB PostgreSQL 18.7-4 x64 package.
5. Verify the downloaded executable's SHA-256 and Authenticode signature before running it.
6. Display the EDB package security notice and require acknowledgement before installing. Install into dedicated FieldClimate paths, using a dedicated Windows service account and a free port from the configured range. pgAdmin and StackBuilder are excluded.
7. Create the separate `fieldclimate_local` database and three logins:
   - `fieldclimate_app`: schema owner and migration account.
   - `fieldclimate_api`: column-level SELECT privileges only.
   - `fieldclimate_worker`: SELECT/INSERT/UPDATE on operational data tables; no DELETE or schema/migration access.
8. Apply versioned schema and least-privilege grants. Reapplying the permissions migration revokes stale over-grants before restoring the minimum privileges.
9. Store API, worker, and installer-only settings in separate machine-scoped DPAPI-protected files. The protected files inherit a ProgramData ACL restricted to SYSTEM and Administrators; the helper can read legacy CurrentUser DPAPI files during an elevated reinstall and rewrites them in machine scope.

Pinned PostgreSQL installer:

- Version: `18.7-4`
- URL: https://get.enterprisedb.com/postgresql/postgresql-18.7-4-windows-x64.exe
- SHA-256: `876970DC052A2D519510D746AD71F48950257F9311EE7884B85B5002E890B714`
- EDB release/installer discussion: https://github.com/EnterpriseDB/edb-installers/issues/852

EDB's discussion records a bundled libxml2 2.15.4 without a backport for CVE-2026-137068 and does not confirm whether the issue applies to PostgreSQL server/tools. The installer explicitly surfaces this unresolved advisory and asks the user to acknowledge it.

## Application startup

- Flutter Web is bundled under the .NET API `wwwroot`. On the same computer, open `http://127.0.0.1:5187/`; web and API share one loopback origin.
- The API binds to loopback and has no development CORS origins in production.
- The API runtime reads only the read-only API DPAPI configuration. The worker reads its separate write-capable DSN and OAuth configuration. The installer-only database credentials are not passed to either runtime process.
- The .NET API and synchronization worker are registered as `SYSTEM` startup tasks with restart behavior and no execution time limit. They start at Windows boot, before a user signs in, and do not depend on the Administrator profile. The worker retries transient PostgreSQL startup connection failures. During an upgrade, Inno Setup stops only the FieldClimate tasks/processes before replacing their files; it does not stop PostgreSQL.

## Android

- The installer workflow builds an APK with minimum SDK API 21 (Android 5.0).
- The installer bundles Google Android Platform-Tools 37.0.1 from the official download URL and verifies a pinned SHA-256. The original `NOTICE.txt` is retained.
- If one Android device is authorized over USB, the installer installs/updates the APK and configures `adb reverse tcp:5187 tcp:5187`.
- If multiple devices are connected, a device-selection dialog appears. Unauthorized/offline devices are not selected automatically.
- A Start Menu shortcut allows installation/update later. The phone must be unlocked, USB debugging enabled, and the computer authorized on the device.
- The app connects to `http://localhost:5187` via USB reverse forwarding.

## Station map

The Flutter client includes a selectable station map with visible OpenStreetMap attribution. Tiles require internet even though station data/API remain local. The tile URL can be changed at build time with `FIELDCLIMATE_MAP_TILE_URL`. Do not bulk-download map areas from the public OSM tile service.

## Backup and restore

- A Start Menu shortcut creates a PostgreSQL custom-format backup using the schema owner account. The backup and restore tools request elevation automatically to read the ACL-protected installer credentials.
- The restore shortcut validates a backup, creates a new verification DB, restores into it, reapplies runtime grants, and checks a read through the API role.
- It never drops or overwrites `fieldclimate_local`.
- If restore fails partway, the verification DB is deliberately left for inspection, not deleted automatically.

## Uninstall behavior

Uninstall removes scheduled tasks, runtime API/worker DPAPI configurations (including OAuth credentials), and logs. It preserves the PostgreSQL service, `fieldclimate_local` DB, and installer-only DPAPI database credentials so a later reinstall can reconnect without resetting passwords or deleting collected data. It does not automatically uninstall PostgreSQL.

## Remaining verification

- Execute installer/reinstall/uninstall on clean Windows 10/11 x64 machines and with pre-existing PostgreSQL services on non-default ports.
- Test EDB unattended service/account options on a real Windows machine.
- Repeat the live OAuth synchronization after deploying the updated worker; initial live sync has been verified (33 stations and 19,295 readings, with a partial result due to provider no-data periods).
- Test ADB installation/USB forwarding with a physical Android phone.
- Test backup/restore UI on Windows (the PostgreSQL backup/restore logic itself passes CI).
- Complete a Windows 10/11 upgrade test from legacy per-user DPAPI/task files to machine-scoped DPAPI and SYSTEM-at-startup tasks, then verify reboot, worker retry, and API health.
