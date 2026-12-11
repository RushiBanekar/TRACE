
## Low-memory build notes (build box: ~2GB RAM)

android/gradle.properties on the build box used: -Xmx768m, workers.max=1, daemon=false, enableR8.fullMode=false, org.gradle.vfs.watch=false (daemon crashed after a file-watch "Already watching path" exception without it). android/build.gradle.kts disables lintVital* tasks: AGP lint CommentDetector crashes with NoSuchMethodError (List.removeLast) under JDK17 on library modules (image_picker_android).
heap: -Xmx1024m needed once OCR/barcode deps joined (768m OOM-killed the R8 daemon); japanese OCR script dep added in app; proguard dontwarn for unused chinese/devanagari/korean script classes

## v0.5.0 heap setting (do not use 512m or 1400m)
android/gradle.properties: `org.gradle.jvmargs=-Xmx1024m ...` (the value the v0.4.0 notes say was needed).
- -Xmx512m: :app:minifyReleaseWithR8 died with java.lang.OutOfMemoryError: Java heap space after ~20 min (2026-11-29 attempt 2).
- -Xmx1400m: the Linux kernel OOM-killer killed the Gradle JVM (dmesg: anon-rss 1,743,316 kB on a 1,993 MB box with no swap), Gradle reported "daemon disappeared unexpectedly" (attempt 3).
- -Xmx1024m is the documented successful setting; untried in this attempt series until the next build.
