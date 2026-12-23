# Windows installer

The Inno Setup definition is `FieldClimate.iss`. The release workflow assembles the Flutter desktop client, self-contained .NET API, packaged Python worker, PostgreSQL migration, and Windows setup scripts before compiling the installer.

## PostgreSQL provisioning

The setup now follows a non-destructive decision path:

1. It searches Windows services for a registered PostgreSQL instance.
2. If one exists, it starts that instance if needed, reads its configured port and matching `psql.exe`, and asks for the database administrator password. It does not upgrade, replace, or change the existing service's settings.
3. If no PostgreSQL service exists, it checks for a running PostgreSQL process and for remnants at the dedicated application install/data paths. If either indicates an unregistered installation, setup stops for manual review.
4. Only when no service/process or conflicting application paths are found does it download the pinned EDB PostgreSQL 18.7-4 x64 installer.
5. It verifies the downloaded executable's SHA-256 and Authenticode signature before running it.
6. PostgreSQL is installed unattended into dedicated FieldClimate paths, on the first available port beginning at 5432, with a dedicated Windows service account. pgAdmin and StackBuilder are excluded.
7. Before a new server is installed, the setup displays an EDB package security note and requires the user to acknowledge it. The installer then creates the separate `fieldclimate_local` database and the distinct owner, API, and worker logins, then applies the versioned schema and runtime grants.
8. Database administrator credentials, the application DSN, and OAuth settings are stored in a DPAPI-protected configuration file for the installing Windows user.

Pinned PostgreSQL installer details:

- Version: `18.7-4`
- URL: https://get.enterprisedb.com/postgresql/postgresql-18.7-4-windows-x64.exe
- SHA-256: `876970DC052A2D519510D746AD71F48950257F9311EE7884B85B5002E890B714`
- EDB release and installer discussion: https://github.com/EnterpriseDB/edb-installers/issues/852
- EDB's discussion records that 18.7-4 includes libxml2 2.15.4 without a backport for CVE-2026-137068, and EDB did not confirm whether that issue applies to the PostgreSQL server/tools. The installer therefore asks the user to acknowledge this unresolved package-level review item.

The installer requires internet access only when no existing PostgreSQL service can be reused. If download, checksum, publisher-signature, service-start, or database checks fail, setup stops and displays an error. It never falls back to an unverified download.

## Application startup

- The Flutter client includes an interactive station map. OpenStreetMap tiles are loaded from the network and attributed visibly; the map itself requires internet access even though FieldClimate observations remain local. The tile URL can be changed at build time with `FIELDCLIMATE_MAP_TILE_URL` to use an approved tile provider.
- The installer bundles Flutter Web assets under the .NET API `wwwroot` folder. Open `http://127.0.0.1:5187/` on the same computer to use the browser client; the API and web app share one loopback origin.
- The Flutter Android build is configured for minimum SDK API 21 (Android 5.0).

- The .NET API and synchronization worker are registered as per-user Windows logon tasks, with restart behavior, no three-day execution limit, and structured logs. They run while that Windows user is logged in; logging out stops the user-session tasks until the next logon. A true machine-wide Windows service remains a future hardening/deployment improvement.
- The API remains bound to loopback by default.
- The installer bundles the Android APK built with minimum SDK API 21 and Google's Android Platform-Tools 37.0.1 (SHA-256 checked during CI).
- During setup, if one Android device is authorized over USB, the APK is installed or updated and `adb reverse tcp:5187 tcp:5187` is configured. If multiple devices are present, a device-selection dialog appears. Unauthorized/offline devices are not selected automatically.
- A Start Menu shortcut allows APK installation/update later. The phone must be unlocked with USB debugging enabled and the computer authorized on the device.
- The Android client uses `http://localhost:5187` for USB reverse forwarding. ADB Platform-Tools are bundled from Google's official download URL and verified against a pinned SHA-256 before packaging.

## Backup and restore\n\n- The Start Menu includes a PostgreSQL custom-format backup shortcut. It uses the schema-owner login and prompts for an output file.\n- The restore shortcut validates a selected backup, creates a new uniquely named verification database, restores into it, applies the runtime grants, and tests a read through the API role. It never drops or overwrites the live `fieldclimate_local` database.\n- A partially restored verification database is intentionally left in place for inspection rather than being automatically deleted.\n\n## Uninstall behavior

Uninstall removes the FieldClimate scheduled tasks, API/worker DPAPI runtime configurations (including OAuth credentials), and logs. It deliberately preserves the PostgreSQL service, `fieldclimate_local` database, and the DPAPI-protected installer database credentials. The retained installer credential file contains PostgreSQL administration and application-role credentials only; it allows a later reinstall to reconnect to the preserved data without resetting database passwords. It contains no FieldClimate OAuth credentials. PostgreSQL itself is not automatically uninstalled.

## Remaining verification

- Execute the setup and uninstall on clean Windows 10/11 x64 machines.
- Test reinstallation when the dedicated FieldClimate PostgreSQL service already exists.
- Test coexistence with existing PostgreSQL services on non-default ports.
- Perform live OAuth synchronization and verify a backup/restore cycle.
- The API and worker currently share the dedicated database login; separate least-privilege read-only API and write-capable worker roles remain a hardening task.
- Android physical-device testing is still required.
