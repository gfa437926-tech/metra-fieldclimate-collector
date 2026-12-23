# Local PostgreSQL deployment

## Target architecture

FieldClimate is installed as a local application on the Windows computer. It uses the locally installed PostgreSQL server and a dedicated database named `metra_fieldclimate`. METRA may use the same PostgreSQL server installation, but its database, credentials, schema, migrations, and data remain separate.

The FieldClimate application consists of:

- Flutter client for desktop, web, and Android.
- .NET backend/API for local orchestration, authentication, station/readings queries, and integration with METRA.
- A background synchronization worker that calls the official FieldClimate API.
- PostgreSQL database `metra_fieldclimate`, schema `fieldclimate`.

No Supabase, SQLite, Docker, or Render dependency is part of the target deployment.

## Installation behavior

The Windows installer is expected to:

1. Detect a supported local PostgreSQL service and verify that it is reachable.
2. If PostgreSQL is absent, install a pinned supported PostgreSQL distribution using a bundled/offline-capable installer; never silently replace or upgrade an existing METRA PostgreSQL installation.
3. Create a dedicated least-privilege database role and the `metra_fieldclimate` database. Generate credentials securely and store them in the OS-protected application configuration, not in Flutter assets or source control.
4. Apply versioned migrations from `database/postgresql` to the FieldClimate database only.
5. Install and register the .NET API and synchronization worker as Windows services, with recovery behavior and structured logs.
6. Start the Flutter desktop application and open the local API health check.
7. Offer a guided first-run screen for FieldClimate OAuth client credentials. Credentials are stored server-side only.
8. Run an initial station discovery and synchronization, then use a configurable schedule with retry/backoff and idempotent upserts.

The installer must preserve existing PostgreSQL services, databases, ports, users, and data. If the detected instance cannot safely host the new database, stop and show a clear diagnostic rather than changing METRA settings.

## Security requirements

- Never ship FieldClimate client secrets, database passwords, or administrator credentials in Flutter code, web assets, APKs, logs, or Git.
- Bind the local API to loopback by default. LAN access for Android is opt-in and requires authenticated access plus an explicit network configuration.
- Use a dedicated database role with only the privileges required by the application.
- Keep raw provider payloads private; API responses expose normalized, authorized fields only.
- Protect generated secrets using Windows DPAPI or an equivalent OS credential store.
- Provide backup/restore for the dedicated FieldClimate database without including secrets in plain-text exports.

## Migration

The initial local schema is `database/postgresql/001_initial_schema.sql`. It must be applied only to `metra_fieldclimate`. Do not run the legacy Supabase SQL files against METRA or against the new local database.

## Acceptance checks

- Existing METRA database is unchanged before and after installation.
- PostgreSQL service is healthy and both databases can be addressed independently.
- FieldClimate migration version is recorded and repeatable.
- OAuth credentials are absent from client bundles and logs.
- A manual sync records its outcome in `fieldclimate.sync_runs`.
- Re-running a sync does not duplicate station readings.
- The local API returns station and reading data from PostgreSQL.
- Backup can be restored into a separate verification database.
