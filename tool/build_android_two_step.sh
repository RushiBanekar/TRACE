#!/bin/sh
export JAVA_HOME=/tmp/bt/jdk-17.0.21.1+2 ANDROID_HOME=/tmp/asdk ANDROID_SDK_ROOT=/tmp/asdk CI=true
export PATH=$JAVA_HOME/bin:/tmp/fl/flutter/bin:$PATH
cd /downloads/preserved/app
D=$(cat /tmp/defines.txt)  # base64 of FLUTTER_BUILD_NAME/NUMBER etc, comma-joined; regenerate per version
echo "STEP gradle-stop $(date)" > /tmp/b3.log
(cd android && ./gradlew --stop) >> /tmp/b3.log 2>&1
echo "STEP assemble $(date)" >> /tmp/b3.log
flutter assemble --no-version-check --depfile build/app/intermediates/flutter/release/flutter_build.d --output build/app/intermediates/flutter/release -dTargetFile=lib/main.dart -dTargetPlatform=android -dBuildMode=release -dTrackWidgetCreation=true -dTreeShakeIcons=true --DartDefines=$D -dFlavor= -dAndroidArchs=android-arm64 -dMinSdkVersion=24 android_aot_bundle_release_android-arm64 >> /tmp/b3.log 2>&1
echo "ASSEMBLE_EXIT=$? $(date)" >> /tmp/b3.log
ls -la --time-style=full-iso build/app/intermediates/flutter/release/arm64-v8a/app.so >> /tmp/b3.log 2>&1
echo "STEP gradle $(date)" >> /tmp/b3.log
cd android && ./gradlew -Pverbose=true -Ptarget-platform=android-arm64 -Ptarget=lib/main.dart -Pbase-application-name=android.app.Application -Pdart-defines=$D -Pdart-obfuscation=false -Ptrack-widget-creation=true -Ptree-shake-icons=true -Penable-hcpp=false -Psplit-per-abi=true -Pflutter.androidSdkRoot=$ANDROID_HOME -Pflutter.installedNdkVersions=28.2.13676358 assembleRelease -x :app:compileFlutterBuildRelease >> /tmp/b3.log 2>&1
echo "GRADLE_EXIT=$? $(date)" >> /tmp/b3.log
