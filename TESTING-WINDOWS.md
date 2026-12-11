# Test Workbench on Windows (10-15 min setup)

## Install once
1. Flutter SDK (stable): https://docs.flutter.dev/get-started/install/windows - unzip, add flutter\bin to PATH, open a NEW terminal, run `flutter doctor`.
2. Git for Windows: https://git-scm.com/download/win
3. Only to RUN the app as a Windows window (not for tests): Visual Studio Community (free) with the "Desktop development with C++" workload: https://visualstudio.microsoft.com/vs/community/

## Setup (in the folder you unzipped this archive to)
```
flutter pub get
```

## Run the tests (needs only Flutter + Git)
```
flutter test
```
Expected: "All tests passed!" - 44 tests, including 2 golden UI renders. Everything needed (fonts, golden images) is already in this archive; no fixes needed.

## Run the app (needs the Visual Studio C++ workload)
```
flutter run -d windows
```
The dashboard opens; the Decoder tool is fully usable. Forensics and Evidence screens are not wired up yet (their engines are tested, UI is next).

## Build/try on your Android phone instead
Easiest: ask me - I already built the APK, no setup needed on your side.
Your own build: install Android Studio too, then `flutter build apk --release --split-per-abi --target-platform android-arm64`. APK lands in build\app\outputs\flutter-apk\.
