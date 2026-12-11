/// Experimental visual-comparison screen.
///
/// HIDDEN from normal navigation: not linked from the dashboard or the
/// forensics flow. It exists to validate the matching pipeline end to end
/// (catalog load -> embed -> rank -> render) before anything ships.
///
/// Evidence rules shown on screen:
/// - every result names its embedding provenance (native on-device vs
///   PRECOMPUTED desktop);
/// - a new photo always starts a new request and any in-flight result is
///   discarded, so a stale candidate list can never survive a photo change;
/// - malformed / non-image / oversized inputs fail with an explicit error,
///   never a guess.
library;

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/reference_match.dart';
import '../services/dinov2_embedding.dart';
import '../services/model_import.dart';
import 'reference_match_section.dart';
import 'theme.dart';

class ExperimentalMatchScreen extends StatefulWidget {
  const ExperimentalMatchScreen({
    super.key,
    required this.embeddingModel,
    required this.embeddingProvenance,
    this.catalogLoader = loadBundledCatalog,
    this.modelManager,
  });

  /// Native on-device on real installs; precomputed in host runs. The
  /// [embeddingProvenance] string says which, verbatim, on screen.
  final EmbeddingModel embeddingModel;
  final String embeddingProvenance;

  /// Injectable for tests.
  final Future<(ReferenceCatalog, EmbeddingStore)> Function() catalogLoader;

  /// Manages the on-device copy of the pinned model. Null in host tests
  /// that don't exercise the import UI - the section then explains the
  /// model is unmanaged here.
  final ModelManager? modelManager;

  @override
  State<ExperimentalMatchScreen> createState() =>
      _ExperimentalMatchScreenState();
}

class _ExperimentalMatchScreenState extends State<ExperimentalMatchScreen> {
  ReferenceCatalog? _catalog;
  EmbeddingStore? _store;
  String? _catalogError;

  ReferenceMatchResult? _result;
  String? _currentPhoto;

  /// Monotonic request counter: only the latest pick may publish a result.
  /// This is the cancellation mechanism - a superseded request's result is
  /// dropped, so stale output never survives a new photo.
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final (cat, store) = await widget.catalogLoader();
      if (!mounted) return;
      setState(() {
        _catalog = cat;
        _store = store;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _catalogError = '$e');
    }
  }

  Future<void> _importModel() async {
    final picked = await FilePicker.pickFile();
    final path = picked?.path;
    if (path == null) return; // user cancelled the picker: nothing to do
    await widget.modelManager?.importFrom(path, onChange: _onModelChange);
  }

  void _onModelChange() {
    if (mounted) setState(() {});
  }

  Future<void> _pick() async {
    final picked = await FilePicker.pickFile(type: FileType.image);
    final path = picked?.path;
    if (path == null) return;
    await analyzePhoto(path);
  }

  /// Public so tests can drive the same path the picker uses.
  Future<void> analyzePhoto(String path) async {
    final seq = ++_requestSeq;
    setState(() {
      _currentPhoto = path;
      _result = null; // drop any previous result immediately
    });
    final cat = _catalog;
    final store = _store;
    if (cat == null || store == null) return;
    try {
      final embedding = await widget.embeddingModel.embed(path);
      if (!mounted || seq != _requestSeq) return; // superseded: discard
      final matcher = ReferenceMatcher(catalog: cat, store: store);
      setState(() {
        _result = matcher.match(embedding);
      });
    } on EmbeddingInputException catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _result = ReferenceMatchResult(
          state: ReferenceMatchState.unavailable,
          coverageDescription: cat.coverageDescription,
          note: e.message,
        );
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _result = ReferenceMatchResult(
          state: ReferenceMatchState.unavailable,
          coverageDescription: cat.coverageDescription,
          note: 'Comparison failed: $e',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: HackerColors.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('EXPERIMENTAL - VISUAL COMPARISON', style: t.labelSmall),
              const SizedBox(height: 4),
              Text(
                'Not a shipped feature. Embeddings: '
                '${widget.embeddingProvenance}. Candidates are never '
                'identifications.',
                style: t.bodySmall?.copyWith(color: HackerColors.dim),
              ),
              const SizedBox(height: 8),
              if (widget.modelManager != null) ...[
                _ModelSection(
                  manager: widget.modelManager!,
                  onImport: _importModel,
                  onCancel: () => widget.modelManager!.cancelImport(),
                  onRemove: () => widget.modelManager!
                      .remove(onChange: _onModelChange),
                ),
                const SizedBox(height: 8),
              ],
              ElevatedButton(
                onPressed: _pick,
                child: const Text('PICK PHOTO'),
              ),
              const SizedBox(height: 8),
              if (_catalogError != null)
                Text('catalog failed to load: $_catalogError',
                    style: t.bodySmall),
              if (_currentPhoto != null)
                Text('photo: $_currentPhoto',
                    style: t.bodySmall?.copyWith(color: HackerColors.dim)),
              const SizedBox(height: 8),
              if (_result != null) ReferenceMatchSection(result: _result!),
            ],
          ),
        ),
      ),
    );
  }
}

/// Model install state + import/remove controls. LOCAL IMPORT ONLY: the
/// app has no model-download code.
class _ModelSection extends StatelessWidget {
  const _ModelSection({
    required this.manager,
    required this.onImport,
    required this.onCancel,
    required this.onRemove,
  });

  final ModelManager manager;
  final VoidCallback onImport;
  final VoidCallback onCancel;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final label = switch (manager.state) {
      ModelInstallState.notInstalled =>
        'MODEL NOT INSTALLED - native embedding unavailable',
      ModelInstallState.importing =>
        'IMPORTING MODEL ${(manager.progress * 100).toStringAsFixed(0)}%',
      ModelInstallState.verifying => 'VERIFYING MODEL HASH',
      ModelInstallState.installed =>
        'MODEL INSTALLED - verified SHA-256 c0697093...228e7f '
            '(${ModelManager.expectedBytes} bytes)',
      ModelInstallState.removing => 'REMOVING MODEL',
      ModelInstallState.error => 'MODEL IMPORT FAILED',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: HackerColors.dim),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ON-DEVICE MODEL (DINOv2 ViT-S/14, 45 MB)', style: t.labelSmall),
          const SizedBox(height: 4),
          Text(label, style: t.bodySmall),
          if (manager.state == ModelInstallState.error &&
              manager.errorDetail != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(manager.errorDetail!,
                  style: t.bodySmall?.copyWith(color: Color(0xFFFF6B6B))),
            ),
          const SizedBox(height: 4),
          Text(
            'Import copies the model file into this app\'s private storage '
            'and verifies it byte-for-byte against the pinned artifact. '
            'Nothing is uploaded - no photo and no file leaves the device. '
            'The app never downloads the model itself.',
            style: t.bodySmall?.copyWith(color: HackerColors.dim),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              if (manager.state == ModelInstallState.notInstalled ||
                  manager.state == ModelInstallState.error)
                OutlinedButton(
                    onPressed: onImport, child: const Text('IMPORT MODEL FILE')),
              if (manager.state == ModelInstallState.importing)
                OutlinedButton(
                    onPressed: onCancel, child: const Text('CANCEL IMPORT')),
              if (manager.state == ModelInstallState.installed)
                OutlinedButton(
                    onPressed: onRemove, child: const Text('REMOVE MODEL')),
            ],
          ),
        ],
      ),
    );
  }
}
