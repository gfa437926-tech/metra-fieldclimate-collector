# Third-party components and notices

This repository packages third-party software. Its original copyrights, notices, and licenses remain with their respective owners.

## Android SDK Platform-Tools

- Component: Google Android SDK Platform-Tools for Windows x64
- Version pinned by installer workflow: 37.0.1
- Source archive: https://dl.google.com/android/repository/platform-tools_r37.0.1-win.zip
- SHA-256: 45f4d63113e895ebde0c90f194099a4676b6ac653bd28d54314a9e022bbc1a99
- Download source information: Google's Android Platform-Tools release page (https://developer.android.com/tools/releases/platform-tools)
- Packaging: the Windows CI verifies the archive hash before extraction and retains the original platform-tools/NOTICE.txt in the installed tools directory.

Use is subject to Google's Android SDK license terms. The included tools are not modified by this project.

## PostgreSQL for Windows

- Component: EnterpriseDB PostgreSQL installer for Windows x64
- Version pinned by bootstrap: 18.7-4
- Source: https://get.enterprisedb.com/postgresql/postgresql-18.7-4-windows-x64.exe
- SHA-256: 876970DC052A2D519510D746AD71F48950257F9311EE7884B85B5002E890B714
- The bootstrap also verifies the executable's Authenticode signature and requires acknowledgement of the package-level libxml2 advisory documented in installer/windows/README.md.

PostgreSQL and bundled third-party libraries remain subject to their respective licenses and notices. The installer must preserve their original distribution notices.

## Runtime and build dependencies

The application also uses Flutter/Dart, .NET/Npgsql, Python, psycopg, httpx, PyInstaller, and other dependencies listed in the package manifests. Each component remains subject to its upstream license. Review the dependency manifests and the licenses distributed with each release before redistributing the application.

## Flutter map libraries

- `flutter_map` 8.4.0 — BSD 3-Clause license.
- `latlong2` 0.10.1 — Apache License 2.0.

The map displays OpenStreetMap contributors attribution. The default raster tile source is `https://tile.openstreetmap.org/{z}/{x}/{y}.png`, which is a best-effort public service and not part of the application runtime. The application requests only visible map tiles and relies on the map library's default local/browser caching; it does not prefetch or bulk-download map areas. Operators may configure another compliant tile provider using `FIELDCLIMATE_MAP_TILE_URL`.

OpenStreetMap tile usage policy: https://operations.osmfoundation.org/policies/tiles/
