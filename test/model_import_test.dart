import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/services/model_import.dart';

import 'support/fixtures.dart';

final artifactPath = fixturePath('dinov2_s_fp16.tflite');
final artifactSkip = skipIfMissing('dinov2_s_fp16.tflite');

String tmpDir() {
  final d = Directory.systemTemp.createTempSync('modelmgr');
  addTearDown(() => d.deleteSync(recursive: true));
  return d.path;
}

void main() {
  group('ModelManager.importFrom', () {
    test('installs the real pinned artifact: size + hash verified, atomic',
        () async {
      final dir = tmpDir();
      final m = ModelManager(modelPath: '$dir/model.tflite');
      await m.importFrom(artifactPath);
      expect(m.state, ModelInstallState.installed);
      expect(File('$dir/model.tflite').lengthSync(),
          ModelManager.expectedBytes);
      expect(File('$dir/model.tflite.part').existsSync(), isFalse,
          reason: 'temp file must be renamed away');
      expect(await m.isInstalled(), isTrue);
    }, skip: artifactSkip);

    test('rejects a wrong-size file before copying anything', () async {
      final dir = tmpDir();
      final bad = File('$dir/bad.tflite')..writeAsBytesSync([1, 2, 3]);
      final m = ModelManager(modelPath: '$dir/model.tflite');
      await m.importFrom(bad.path);
      expect(m.state, ModelInstallState.error);
      expect(m.errorDetail, contains('Wrong file'));
      expect(File('$dir/model.tflite').existsSync(), isFalse);
      expect(File('$dir/model.tflite.part').existsSync(), isFalse);
    });

    test('rejects a same-size corrupted file on hash, cleans up', () async {
      final dir = tmpDir();
      // Corrupt copy: same length, flipped first byte.
      final bytes = File(artifactPath).readAsBytesSync();
      bytes[0] = bytes[0] ^ 0xFF;
      final bad = File('$dir/corrupt.tflite')..writeAsBytesSync(bytes);
      final m = ModelManager(modelPath: '$dir/model.tflite');
      await m.importFrom(bad.path);
      expect(m.state, ModelInstallState.error);
      expect(m.errorDetail, contains('Hash mismatch'));
      expect(File('$dir/model.tflite').existsSync(), isFalse);
      expect(File('$dir/model.tflite.part').existsSync(), isFalse);
      expect(await m.isInstalled(), isFalse);
    }, skip: artifactSkip);

    test('missing source file is an explicit error state', () async {
      final dir = tmpDir();
      final m = ModelManager(modelPath: '$dir/model.tflite');
      await m.importFrom('$dir/nope.tflite');
      expect(m.state, ModelInstallState.error);
      expect(m.errorDetail, contains('not found'));
    });

    test('cancellation mid-copy aborts and leaves nothing behind', () async {
      final dir = tmpDir();
      final m = ModelManager(modelPath: '$dir/model.tflite');
      var notifications = 0;
      final future = m.importFrom(artifactPath, onChange: () {
        notifications++;
        if (notifications == 3) m.cancelImport();
      });
      await future;
      expect(m.state, ModelInstallState.notInstalled);
      expect(File('$dir/model.tflite').existsSync(), isFalse);
      expect(File('$dir/model.tflite.part').existsSync(), isFalse);
    }, skip: artifactSkip);

    test('remove() deletes the installed model', () async {
      final dir = tmpDir();
      final m = ModelManager(modelPath: '$dir/model.tflite');
      await m.importFrom(artifactPath);
      expect(m.state, ModelInstallState.installed);
      await m.remove();
      expect(m.state, ModelInstallState.notInstalled);
      expect(await m.isInstalled(), isFalse);
    }, skip: artifactSkip);

    test('ENOSPC mapping recognizes no-space failures', () {
      final e = const FileSystemException('write failed', '/x',
          OSError('No space left on device', 28));
      expect(ModelManager.isNoSpaceError(e), isTrue);
      final other = const FileSystemException('denied', '/x',
          OSError('Permission denied', 13));
      expect(ModelManager.isNoSpaceError(other), isFalse);
    });
  });
}
