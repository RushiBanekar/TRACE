# v0.3.0 build evidence (2026-11-28)

- HEAD 0feca01 (forensics + medicine/place + translation), 117/117 tests, 0 analyzer errors.
- build28-r8-oom.log: R8 daemon OOM (pre-existing box constraint).
- build29-ninja-missing.log: [CXX1416] Could not find Ninja — new :jni CMake module from ML Kit translation deps (com.google.mlkit:translate:17.0.3, com.google.mlkit:language-id:17.0.6, AARs confirmed in gradle cache). Fixed by sdkmanager install of cmake;3.22.1.
- build30-success.log: clean build. APK 70,153,886 bytes, versionCode 6005 / 0.3.0, cert SHA-256 23c52c291ca87bcc0eb32bacd1862727958993eef39faf6d9f4cc6a477b7e640 (same key as all prior deliveries).
- build28.sh, build29.sh, build30.sh: the build scripts (identical except log filenames). build30-success.log is short because the successful flutter build prints only its final lines.
- Staged artifacts (personal Drive): APK 7z id 1j6A9OFLl0KZobO66HKCuBgtqz4BKvERJ (22,066,297 B), source 7z id 1vl5cEFpGnlCw_utm4A734Q1oTIcPMab0 (git archive of 0feca01, 4,623,580 B). Recorded in docs/acceptance.md.
