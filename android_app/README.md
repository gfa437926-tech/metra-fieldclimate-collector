# METRA FieldClimate — Android app

This Flutter Android application opens the existing public METRA FieldClimate dashboard in a full-screen WebView.

## Dashboard

`https://gfa437926-tech.github.io/metra-fieldclimate-collector/`

## Build locally

Requires Flutter stable and the Android SDK.

```bash
cd android_app
flutter create --platforms=android --org org.metra --project-name metra_fieldclimate_android --no-pub .
flutter pub get
flutter analyze
flutter build apk --debug
```

The installable debug APK is written to:

`build/app/outputs/flutter-apk/app-debug.apk`

## Automated build

The GitHub Actions workflow `.github/workflows/android-app.yml` builds the APK and uploads it as the `metra-fieldclimate-android-debug-apk` artifact.

## Security and data access

- The app loads the existing HTTPS dashboard; it does not embed FieldClimate OAuth credentials.
- The dashboard uses its existing public Supabase read-only views and publishable client key.
- The Supabase service-role key and FieldClimate client secret remain exclusively in GitHub Actions secrets used by the server-side collector.
- The Android wrapper does not add write access or change database permissions.

## Scope

This is the first Android delivery: a Flutter-hosted version of the current website. It does not yet replace the dashboard with native Flutter screens. The later Flutter redesign and sensor calibration console are separate development phases.

Copyright © 2026 Ibrahim Zainab. All rights reserved.
