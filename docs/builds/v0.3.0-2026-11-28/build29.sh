#!/bin/bash
export PATH=/downloads/flutter/bin:$PATH
export JAVA_HOME=/downloads/jdk17
export ANDROID_HOME=/downloads/android-sdk
export ANDROID_SDK_ROOT=/downloads/android-sdk
export GRADLE_USER_HOME=/downloads/.gradle
cd /tmp/apkbuild
flutter build apk --release --split-per-abi --target-platform android-arm64 > /tmp/build29.log 2>&1
echo "BUILD28_DONE exit=$?" >> /tmp/build29.log
