/// Local import of the pinned DINOv2 model artifact into app-private
/// storage.
///
/// Rules (acceptance):
/// - The model is user-imported from a local file. There is NO network
///   download code anywhere in the app.
/// - The imported file must match the pinned artifact EXACTLY: size first
///   (fast fail), then SHA-256 over the copied bytes. Anything else is
///   rejected and nothing is installed.
/// - Install is atomic: copy to a sibling .part file, verify, then rename
///   over the target. A cancelled or failed import never leaves a partial
///   model behind.
/// - Cancellation, low-storage, and other copy failures are explicit
///   states, never silent.
library;

import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'dinov2_embedding.dart';

enum ModelInstallState {
  /// No usable model at the target path.
  notInstalled,

  /// Copying bytes from the picked file to the .part temp file.
  importing,

  /// Copy complete; hashing the copied bytes before install.
  verifying,

  /// Target path holds the exact pinned artifact (size + SHA-256).
  installed,

  /// Removing the installed model at the user's request.
  removing,

  /// Something failed; [ModelManager.errorDetail] says what.
  error,
}

class ModelImportCancelled implements Exception {
  const ModelImportCancelled();
  @override
  String toString() => 'ModelImportCancelled';
}

/// Manages the on-device copy of the pinned model artifact.
class ModelManager {
  ModelManager({required this.modelPath});

  final String modelPath;

  /// Exact byte size of the pinned artifact - checked before any copy.
  static const int expectedBytes = 44893248;

  static const String expectedSha256 = Dinov2LiteRTEmbeddingModel.expectedSha256;

  ModelInstallState state = ModelInstallState.notInstalled;
  String? errorDetail;

  /// 0..1 while importing.
  double progress = 0;

  bool _cancelRequested = false;

  String get _tmpPath => '$modelPath.part';

  /// True only when the target holds the exact pinned artifact. A file
  /// with the right size but wrong hash is NOT installed.
  Future<bool> isInstalled() async {
    final f = File(modelPath);
    if (!f.existsSync()) return false;
    if (await f.length() != expectedBytes) return false;
    final digest = await sha256.bind(f.openRead()).first;
    return digest.toString() == expectedSha256;
  }

  /// Asks a running import to stop. The partial temp file is deleted.
  void cancelImport() {
    _cancelRequested = true;
  }

  /// Copies [sourcePath] into app-private storage as the model. Never
  /// throws for expected failures - the outcome is in [state] and
  /// [errorDetail]. [onChange] fires after every state/progress change so
  /// the UI can setState.
  Future<void> importFrom(String sourcePath, {void Function()? onChange}) async {
    void notify() => onChange?.call();

    final src = File(sourcePath);
    if (!src.existsSync()) {
      state = ModelInstallState.error;
      errorDetail = 'Picked file not found: $sourcePath';
      notify();
      return;
    }
    final len = await src.length();
    if (len != expectedBytes) {
      state = ModelInstallState.error;
      errorDetail = 'Wrong file: $len bytes, expected exactly $expectedBytes '
          '(the pinned DINOv2 artifact). Nothing was installed.';
      notify();
      return;
    }

    state = ModelInstallState.importing;
    errorDetail = null;
    progress = 0;
    _cancelRequested = false;
    notify();

    await File(modelPath).parent.create(recursive: true);
    final tmp = File(_tmpPath);
    final sink = tmp.openWrite();
    try {
      var done = 0;
      await for (final chunk in src.openRead()) {
        if (_cancelRequested) throw const ModelImportCancelled();
        sink.add(chunk);
        done += chunk.length;
        progress = done / len;
        notify();
      }
      await sink.flush();
      await sink.close();

      state = ModelInstallState.verifying;
      notify();
      final digest = await sha256.bind(tmp.openRead()).first;
      if (digest.toString() != expectedSha256) {
        await tmp.delete();
        state = ModelInstallState.error;
        errorDetail = 'Hash mismatch after copy: the copied bytes are not '
            'the pinned artifact. Nothing was installed.';
        notify();
        return;
      }
      // Same-directory rename: atomic replace, no partial model visible.
      await tmp.rename(modelPath);
      state = ModelInstallState.installed;
      progress = 1;
      notify();
    } on ModelImportCancelled {
      await _cleanupFailedCopy(sink, tmp);
      state = ModelInstallState.notInstalled;
      progress = 0;
      notify();
    } on FileSystemException catch (e) {
      await _cleanupFailedCopy(sink, tmp);
      state = ModelInstallState.error;
      errorDetail = isNoSpaceError(e)
          ? 'Not enough free storage for the 45 MB model. Free up space '
              'and import again.'
          : 'Copy failed: ${e.message}';
      notify();
    }
  }

  Future<void> _cleanupFailedCopy(IOSink sink, File tmp) async {
    try {
      await sink.close();
    } catch (_) {}
    try {
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
  }

  /// True when the failure was ENOSPC (no space left on device).
  static bool isNoSpaceError(FileSystemException e) =>
      e.osError?.errorCode == 28 ||
      e.message.toLowerCase().contains('no space');

  /// Deletes the installed model. Afterwards the native embedding path is
  /// unavailable again until a new import.
  Future<void> remove({void Function()? onChange}) async {
    state = ModelInstallState.removing;
    onChange?.call();
    final f = File(modelPath);
    if (await f.exists()) await f.delete();
    state = ModelInstallState.notInstalled;
    progress = 0;
    onChange?.call();
  }
}
