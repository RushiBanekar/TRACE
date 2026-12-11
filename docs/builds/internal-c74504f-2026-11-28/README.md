# Source-rule reproducibility validation + model import (2026-11-28, HEAD 79644f7)

## Gradle source fix VALIDATED
- pub-cache plugin restored to UNPATCHED tflite_flutter 0.12.1
  (sourceCompatibility/targetCompatibility VERSION_11, verified in the
  cached build.gradle) - no toolchain patch in play.
- Clean copy of HEAD (git archive) built debug arm64 with only the
  android/build.gradle.kts rule: gradle.afterProject sets every
  subproject's JavaCompile source/target to 17, and for tflite_flutter
  also its AGP compileOptions extension (reflection; LibraryExtension is
  not on the root script classpath).
- Iterations (all logged): project.afterEvaluate registration threw
  "already evaluated" (evaluationDependsOn(':app') force-evaluates :app
  first); extension-only set did not reach tasks; task+extension rule
  PASSED :tflite_flutter:compileDebugKotlin with the unpatched plugin
  (kotlin .class artifacts + classes.jar present in
  build/tflite_flutter/).
- One mid-build global OOM-kill of the gradle daemon (dmesg, pid 2812)
  interrupted assembly; next windows completed. Final: "Built
  app-debug.apk", exit 0, 65.9s warm (build48-success.log).
- APK: 239,814,275 B, SHA-256
  5b63b2e58e3679c923dfdd5a0d84aceb47c7176d4e9db1d0f70235f4ffb16ef1, at
  /downloads/internal-builds/app-debug-79644f7-arm64.apk. TensorFlow Lite
  native libs present; fixture scan zero matches (no query embeddings /
  fixtures / user photos). Internal only; compile/link validation, not
  inference or device proof.

## Model import (this milestone)
- lib/services/model_import.dart: user picks the model file locally; size
  (exactly 44,893,248 B) then SHA-256
  (c0697093316b777de2c79ed895f74c864136840309ecb2aab6f51cbe0c228e7f)
  verified; copy to sibling .part then atomic rename; cancellation deletes
  the partial file; ENOSPC and other copy failures are explicit error
  states; remove() deletes the installed model. No network code anywhere.
- Experimental screen (still hidden, not in routes): ON-DEVICE MODEL
  section with not-installed/importing/verifying/installed/error states,
  IMPORT MODEL FILE / CANCEL IMPORT / REMOVE MODEL controls, and the
  disclosure "Nothing is uploaded - no photo and no file leaves the
  device. The app never downloads the model itself."
- Tests: 7 ModelManager tests against the REAL local artifact (install,
  wrong-size reject, same-size corrupted reject, missing source, cancel
  cleanup, remove, ENOSPC mapping) + 3 model-section goldens (visually
  verified). Full suite 157/157.
