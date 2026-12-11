# Linux Dart-FFI tflite runtime: bounded probe + precise blocker (2026-11-28)

Goal (approved, one small official fetch): obtain a Linux x86-64
TensorFlowLite C runtime ABI-compatible with tflite_flutter 0.12.1's FFI
bindings, then run real Dart-FFI inference on the local verified model.

## What was checked (all local inspection + the one approved fetch)

1. tflite_flutter 0.12.1 (pub cache):
   - Linux blob expected at <exe dir>/blobs/libtensorflowlite_c-linux.so
     (lib/src/bindings/bindings.dart).
   - Package documents NO prebuilt Linux binary; README points to building
     from source (Bazel/CMake - huge toolchain, disallowed).
   - Bindings need the legacy TFLite C API (TfLiteModelCreate,
     TfLiteInterpreterCreate, TfLiteInterpreterInvoke, TfLiteTensorData,
     ...).

2. Local ai-edge-litert 2.4.1 (Google official, already installed):
   libLiteRt.so exports ZERO legacy TfLite* symbols (new LiteRt C API
   only). Cannot serve the FFI bindings.

3. THE APPROVED FETCH: tflite-runtime 2.14.0, official Google package
   (pypi.org/project/tflite-runtime -> tensorflow.org/lite), Apache-2.0.
   - Wheel: tflite_runtime-2.14.0-cp310-cp310-manylinux2014_x86_64.whl
   - Size 2,413,436 bytes (small, as required)
   - SHA-256 bb11df4283e281cd609c621ac9470ad0cb5674408593272d7593a2c6bde8a808
   - PyPI metadata preserved: pypi-tflite-runtime.json (this dir)
   - Extracted lib: tflite_runtime/_pywrap_tensorflow_interpreter_wrapper.so
     (6,860,520 B). DT_NEEDED: only libdl/libpthread/libm/libstdc++/
     libgcc_s/libc/ld-linux - no libpython dependency.
   - SYMBOL CHECK: exports only 34 TfLite* symbols, all utilities/delegates
     (TfLiteIntArray*, TfLiteTensorCopy/Reset/Realloc, TfLiteXNNPackDelegate*)
     - the interpreter C API (TfLiteModelCreate, TfLiteInterpreterCreate,
     TfLiteInterpreterInvoke, tensor accessors) is statically linked and
     NOT exported. CANNOT serve tflite_flutter's FFI bindings.

## Blocker (precise)

No small official prebuilt libtensorflowlite_c.so for Linux x86-64 exists:
the Python runtimes hide the C API, the LiteRT wheel dropped the legacy
symbols, and tflite_flutter documents source builds only. Remaining routes,
each needing a decision beyond tonight's approval:
- full TensorFlow C library (storage.googleapis.com/tensorflow/
  libtensorflow/...) - official and likely exports the TfLite C API, but
  ~hundreds of MB (not the approved "small" fetch);
- build libtensorflowlite_c from source (huge toolchain - disallowed);
- third-party prebuilt (disallowed);
- Android device/emulator (no hardware; images are large downloads).

Linux Dart-FFI inference is therefore NOT run; the blocker is runtime
availability, not the Dart code. Android device/emulator remains the
actual native validation path.
