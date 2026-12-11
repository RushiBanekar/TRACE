# v0.4.0+4010 (versionCode 6010) build recipe

Source: a97a9cb plus android/gradle.properties heap change (committed after the build, build config only; no Dart change).
Env: Flutter 3.50.1, JDK 17.0.21.1 (Adoptium, checksum verified), Android SDK platform 36, build-tools 36.0.0, NDK 28.2.13676358. 2GB RAM, 1 core host.
Signing: release uses the restored debug keystore (cert SHA-256 23c52c29...b7e640). Keystore is not in the repo.

The Gradle-launched flutter step failed (kernel_snapshot_program, bare Exception) on this host. Cause unidentified. Workaround, run once with Gradle stopped:

```
./gradlew --stop
flutter assemble --no-version-check --depfile build/app/intermediates/flutter/release/flutter_build.d --output build/app/intermediates/flutter/release -dTargetFile=lib/main.dart -dTargetPlatform=android -dBuildMode=release -dTrackWidgetCreation=true -dTreeShakeIcons=true --DartDefines=<base64 defines from the flutter tool log> -dFlavor= -dAndroidArchs=android-arm64 -dMinSdkVersion=24 android_aot_bundle_release_android-arm64
cd android && ./gradlew -Pverbose=true -Ptarget-platform=android-arm64 -Ptarget=lib/main.dart -Pbase-application-name=android.app.Application -Pdart-defines=<same> -Pdart-obfuscation=false -Ptrack-widget-creation=true -Ptree-shake-icons=true -Penable-hcpp=false -Psplit-per-abi=true -Pflutter.androidSdkRoot=$ANDROID_HOME -Pflutter.installedNdkVersions=28.2.13676358 assembleRelease -x :app:compileFlutterBuildRelease
```

Result: APK versionCode 6010, versionName 0.4.0, signer cert 23c52c29...b7e640, 18 catalog thumbnails, no secrets. sha256 3eaa1e8ea22ee446f448454fe3e1303ed130b948d920cc0d046c1d0f8810ad2e. Host-tested only; device-untested. Logs: see buildlogs in the delivery.
