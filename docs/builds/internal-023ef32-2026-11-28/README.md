# Internal integration build (2026-11-28, HEAD 023ef32)

Purpose: verify the tflite_flutter 0.12.1 native dependency compiles/links
into an Android build with the current translation/Forensics source, and
that no fixture playback data ships in production assets. Internal-only;
NOT a release, not staged, no install.

## Findings (artifact-derived)

1. REAL incompatibility found: tflite_flutter 0.12.1's android/build.gradle
   pins Java 11 (source/targetCompatibility VERSION_11) but leaves Kotlin
   jvmTarget unset, so compileDebugKotlin targets 17 vs javac 11 ->
   "Inconsistent JVM Target Compatibility" hard failure (build33.log has
   the earlier daemon-death; the kotlin error was seen in build32.log on
   the earlier run - both logs here). Toolchain-level fix (recorded, not
   in app source): patched the pub-cache copy
   ~/.pub-cache/hosted/pub.dev/tflite_flutter-0.12.1/android/build.gradle
   VERSION_11 -> VERSION_17 to unblock this build. SUPERSEDED in source
   after this build: android/build.gradle.kts now aligns every
   subproject's Java compatibility to 17 via afterEvaluate, so clean
   checkouts build without the pub-cache patch. NOTE: the source rule
   landed after this build and is not yet build-validated (no rebuild was
   run, per instruction); the pub-cache patch remains the proven
   mechanism on this box until one future build validates the rule.
2. Environment OOM: dmesg shows kernel global OOM-kill of the gradle
   daemon (java pid 2083, RSS ~1 GB) with the dart frontend_server also
   resident - 2 GB box. Mitigated: gradle.properties jvmargs lowered to
   -Xmx512m -XX:MaxMetaspaceSize=256m -XX:ReservedCodeCacheSize=128m
   (committed). Sandbox reaps processes when a shell call ends, so the
   build was advanced in ~115 s synchronous windows over gradle's
   incremental cache (5 windows).
3. RESULT: clean `flutter build apk --debug --target-platform android-arm64`
   (build36.log: "Built build/app/outputs/flutter-apk/app-debug.apk",
   exit 0, 51.2 s warm).

## Artifact

- /downloads/internal-builds/app-debug-023ef32-arm64.apk
- 239,814,115 bytes, zip integrity OK
- SHA-256 69c5aaec4fded6d5af24e52724579e891ce3a94b4aa1250d7ae40131186af131
- Native arm64 libs linked: libtensorflowlite_jni.so (4,320,472 B) +
  libtensorflowlite_gpu_jni.so (2,501,208 B) [NEW via tflite_flutter],
  plus pre-existing libflutter / mlkit ocr / translate / language_id libs.
- Production assets: reference_catalog.json, reference_embeddings.json,
  18 reference_images/*.jpg, fonts. Fixture scan of the APK: ZERO matches
  for query_embeddings / fixture / user-photo filenames - no playback
  data ships.
- versionName 0.3.0 / versionCode 4005 (per build DartDefines).
- Debug build: experimental matcher compiled in but unreachable from
  routes (guarded by test), no R8. Device runtime behavior of the native
  path (model load, inference, parity) remains UNVALIDATED - this build
  proves compile/link/package only.

## NOT done

- No release APK, no R8 pass with the new dep (R8 compatibility unknown).
- No device install or runtime validation.
- Root-gradle JVM-target rule is now in source (unvalidated until the
  next build).
- Model provision route (bundle vs disclosed on-demand placement) stays a
  product decision; current state documented in
  lib/services/dinov2_embedding.dart: model not bundled, no download code
  exists, absent model = explicit unavailable, no silent precomputed
  fallback possible in production (test-guarded).
