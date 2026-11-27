# Workbench

Personal OSINT + digital-forensics app. Native Flutter client (Android APK first, Windows after), all analysis on-device, FastAPI backend added later only for what a phone cannot do.

## Status

Foundation stage. Done and tested: decoder core (`lib/core/decoder.dart`), media-forensics core (`lib/core/forensics.dart`), append-only SHA-256 evidence log (`lib/core/evidence.dart`), Flutter app shell with themed dashboard and a working decoder screen. 44/44 tests pass including golden renders. Forensics and evidence screens are next; person search (OSINT) is scoped in `docs/person-search-requirements.md` for a later phase.

## Repo state (interim web upload)

The source tree was uploaded through GitHub's web UI. Binary assets are pending (platform upload limits): bundled fonts (`assets/fonts/`), golden test images (`test/goldens/`), Android launcher icons, and the Windows app icon. Everything else is complete.

Building from a fresh clone:

1. `flutter create --platforms=android,windows .` - regenerates the default launcher icons and any missing platform runner files (does not touch existing source).
2. `flutter pub get`, `flutter test` - the 42 engine unit tests pass as-is.
3. For the full JetBrains Mono look and the 2 golden tests: unzip `workbench-app-src-backup.zip` (in this repo), copy `assets/fonts/` and `test/goldens/` into place, then uncomment the `fonts:` section in `pubspec.yaml`.

## Project layout

- `lib/core/` - pure Dart logic, no Flutter imports, unit-testable: decoder, forensics, evidence log.
- `lib/ui/` - Flutter screens: dashboard console, decoder.
- `test/` - unit and golden tests.
- `docs/` - architecture notes and scoped requirements.
- `android/`, `windows/` - Flutter platform runners.

## Build the APK on the Windows laptop

1. Install the Flutter SDK (stable): https://docs.flutter.dev/get-started/install/windows
2. Install Android Studio (for the Android SDK + emulator): https://developer.android.com/studio
3. Verify setup: `flutter doctor`
4. Get this code: `git clone https://github.com/RushiBanekar/workbench-app.git`
5. Run tests: `flutter test`
6. Build the APK: `flutter build apk --debug` (debug) or `flutter build apk --release`
7. Install on the Oppo: copy `build/app/outputs/flutter-apk/app-release.apk` to the phone and open it, or `flutter install` with USB debugging on.

Sources: https://docs.flutter.dev/deployment/android

## Notes

- No paid AI APIs anywhere. On-device modules use open models/libraries.
- GPU on the Acer Nitro V becomes relevant only for the SRNet stego-detector training project (V4 phase of the architecture).
