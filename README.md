# TRACE

Personal OSINT and digital-forensics app for Android, written in Flutter. All analysis runs on the device: no accounts, no paid APIs, no server in the middle.

## Modules

- **Decoder** - auto-detects an encoding or cipher in a pasted string or a scanned code and shows every candidate decode ranked by likelihood, with the reasoning for each.
- **Forensics** - image and file analysis: metadata from wherever it hides in a file, OCR on the photo with boxes drawn over the exact text lines the recogniser returned, an enhance pass (grayscale, contrast, sharpen, upscale) that re-runs OCR on a cleaned copy while keeping the original results, barcode reading, and reference-photo comparison.
- **Evidence log** - append-only log where every entry carries a SHA-256 hash of its content, so a record cannot be quietly edited after the fact.
- **Dossier** - takes a name, email or username, gathers public profile hits across a fixed set of public sources, and ranks them for closeness using only text the user supplies about themselves (name, college, city, course, interests, handles). Photos in the results are loaded from each profile's own public URL and shown above the details. It also has an Instagram lookup that reports what Instagram actually returns to a logged-out client: every public endpoint now answers with a login page, so the screen lists the endpoints it tried, their answers, and the lookups that need an account rather than pretending to fill them in.

## Status

v1.0.0 (build 6080), Android arm64, minSdk 24. Package `dev.workbench.workbench` (unchanged from earlier builds so updates install in place).

## Layout

- `lib/core/` - pure Dart logic with no Flutter imports, so it can be unit tested: decoder, forensics, evidence log, person search, closeness ranking, report building.
- `lib/ui/` - Flutter screens: dashboard console, decoder, forensics, dossier, reports, settings.
- `test/` - unit, widget and golden tests.
- `docs/` - architecture notes, acceptance records and benchmark write-ups.
- `android/`, `windows/` - platform runners.

## Build

```
flutter pub get
flutter test
flutter build apk --release --target-platform android-arm64
```

The release APK is signed with a debug-style keystore that is not in this repo; generate your own with `keytool` and point `android/app/build.gradle.kts` at it, or build a debug APK for personal use.

## Boundaries

- Public sources only. No logins, no session cookies, no scraping behind a wall or a challenge.
- No face recognition or face matching. Reference-photo comparison uses on-device embeddings and is a ranking aid, not an identification.
- Nothing is uploaded anywhere by the UI. Images stay on the device.
- Holehe and Maigret style results are leads to check, not proof of ownership.

## License

Personal project, not licensed for redistribution.
