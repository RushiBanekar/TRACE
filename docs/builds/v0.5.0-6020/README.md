# v0.5.0+4020 (versionCode 6020), built 2026-11-29 23:54 IST. Host-tested, device-untested.

Source: a1ec9c9 + 80e5ee4 (gradle.properties -Xmx1024m). Host tests 238 = 208 earlier + 30 new.
Failed attempts (not usable): -Xmx512m R8 OOM; -Xmx1400m kernel OOM-kill. In both the Dart AOT step never ran.
Recipe (box: 2 GB RAM, 1 core, no swap), two explicit steps so Gradle cannot reuse an old app.so:
1. flutter assemble (release, android-arm64) with --build-name=0.5.0 --build-number=4020 defines. Produces build/app/intermediates/flutter/release/arm64-v8a/app.so
2. ./gradlew assembleRelease -x :app:compileFlutterBuildRelease (heap 1024m). Build took 5m39s.
Verification: app.so sha256 9e6ca276...3ce3 (8,516,792 B); APK libapp.so is its debug-stripped copy (a5319227...9f04e), chain checked via merged/stripped intermediates.
Cert SHA-256 23c52c291ca87bcc0eb32bacd1862727958993eef39faf6d9f4cc6a477b7e640 (apksigner, v2 only). APK sha256 , 77,904,781 B.
7z 24,335,579 B, sha256 b9a7937f...cc4b.
