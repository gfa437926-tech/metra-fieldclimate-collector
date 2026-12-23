# Windows installer

The Inno Setup definition is `FieldClimate.iss`. The release workflow assembles the Flutter desktop client, self-contained .NET API, packaged Python worker, and PostgreSQL migration under a temporary `payload` directory before compiling the installer.

## Current bootstrap behavior

- Detects and starts an existing local PostgreSQL Windows service.
- Requires the local PostgreSQL `postgres` administrator password through a masked Windows dialog.
- Creates or updates the dedicated `fieldclimate_app` login and `fieldclimate_local` database.
- Applies the versioned FieldClimate schema.
- Requests FieldClimate OAuth Client ID and Client Secret through masked/normal Windows dialogs.
- Stores the application connection and OAuth settings encrypted with Windows DPAPI for the installing Windows user.
- Registers per-user logon tasks for the local API and synchronization worker.
- If Android Debug Bridge is already installed and a device is connected, attempts USB port forwarding for local API access.
- Uninstall removes scheduled tasks and encrypted credentials but intentionally preserves the FieldClimate database.

## Important limitation

This installer build does **not yet bundle or install PostgreSQL when it is absent**. A supported PostgreSQL Windows service and its `psql.exe` client must already be installed. The setup wizard stops with a clear message if it cannot find them; it does not silently modify or replace another database installation.

The API and worker currently use the same dedicated local database login. The API is loopback-bound by default. Do not expose it to a LAN or public network until authenticated network access is implemented.
