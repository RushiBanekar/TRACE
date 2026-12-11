import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;

import '../core/translation.dart';
import '../services/mlkit_translation_gateway.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/evidence.dart' show sha256Hex;
import '../core/forensics.dart';
import '../core/medicine_research.dart';
import '../core/metadata.dart';
import '../core/place_research.dart';
import '../core/product_research.dart';
import '../core/report_summary.dart';
import 'theme.dart';
import 'web_match_panel.dart';

/// What each research step may read. Medicine matching gets the ORIGINAL OCR
/// lines only: strength, form, route and NDC must be printed in the photo, never
/// in an on-device translation of it. The product text query may use both.
class ResearchInputs {
  const ResearchInputs(this.originalLines, this.englishLines, this.queryLines);
  final List<String> originalLines;
  final List<String> englishLines;
  final List<String> queryLines;
}

ResearchInputs buildResearchInputs(TextState? text, TranslationState? tr) {
  final original = switch (text) {
    TextLines(lines: final l) => l,
    _ => const <String>[],
  };
  final english = switch (tr) {
    TranslationReady(lines: final tl) => [
        for (final l in tl)
          if (l.english != null) l.english!,
      ],
    _ => const <String>[],
  };
  return ResearchInputs(
      original, english, pickQueryLines([...original, ...english]));
}

/// Visual-labeling outcome: always explicit, never silently omitted.
sealed class VisualState {
  const VisualState();
}

class VisualLabels extends VisualState {
  const VisualLabels(this.labels);
  final List<(String, double)> labels;
}

class VisualUnavailable extends VisualState {
  const VisualUnavailable(this.reason);
  final String reason;
}

/// OCR outcome: always explicit.
sealed class TextState {
  const TextState();
}

class TextLines extends TextState {
  const TextLines(this.lines);
  final List<String> lines;
}

class TextUnavailable extends TextState {
  const TextUnavailable(this.reason);
  final String reason;
}

/// Image forensics: camera capture or file pick, then a byte-level report
/// from the on-device engine plus on-device visual labels and text/barcode
/// extraction. Honest about what each check can and cannot prove.
class ForensicsScreen extends StatefulWidget {
  const ForensicsScreen({super.key});

  @override
  State<ForensicsScreen> createState() => _ForensicsScreenState();
}

class _ForensicsScreenState extends State<ForensicsScreen> {
  ForensicsReport? _report;
  VisualState? _visual;
  TextState? _text;
  String? _barcode;
  MetadataResult? _meta;
  String? _sha256;
  MedicineReport? _medicine;
  PlaceReport? _place;
  ProductReport? _product;
  Uint8List? _lastBytes;
  bool _busy = false;
  bool _researching = false;
  String? _error;
  TranslationState? _translation;
  bool _translating = false;
  final _translationGateway = MlKitTranslationGateway();

  /// Regions the on-device OCR/barcode pass actually read, in image pixels.
  final List<Rect> _textBoxes = [];
  Rect? _barcodeBox;
  List<Rect> _boxes = const [];
  Size? _imgSize;

  /// Enhanced copy of the same photo (grayscale, contrast stretch, sharpen).
  /// The original bytes and their results are kept so the user can flip back.
  Uint8List? _enhancedBytes;
  bool _showEnhanced = false;
  bool _enhancing = false;
  String? _enhanceNote;

  /// User-tapped translation. Runs fully on-device. If a language model is
  /// missing, discloses the one-time ~30MB download BEFORE downloading.
  Future<void> _translate() async {
    final lines = switch (_text) {
      TextLines(lines: final l) => l,
      _ => const <String>[],
    };
    if (lines.isEmpty || _translating) return;
    setState(() => _translating = true);
    try {
      final engine = TranslationEngine(_translationGateway);
      final missing = await engine.firstMissingModelFor(lines);
      if (missing != null) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('One-time language model download'),
            content: Text(TranslationEngine.downloadDisclosure(missing)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('NOT NOW'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('DOWNLOAD'),
              ),
            ],
          ),
        );
        if (ok != true) return;
        final fail = await _translationGateway.downloadModel(missing);
        if (fail != null) {
          setState(() => _translation = TranslationUnavailable(fail));
          return;
        }
      }
      final state = await engine.process(lines);
      if (mounted) setState(() => _translation = state);
    } finally {
      if (mounted) setState(() => _translating = false);
    }
  }

  Future<void> _pickFile() async {
    try {
      final f = await FilePicker.pickFile();
      if (f == null) return; // cancelled by user
      final bytes = await f.readAsBytes();
      await _analyze(f.name, bytes);
    } catch (_) {
      setState(() => _error = 'could not read that file');
    }
  }

  Future<void> _capture() async {
    try {
      final shot = await ImagePicker().pickImage(source: ImageSource.camera);
      if (shot == null) return; // cancelled by user
      final bytes = await shot.readAsBytes();
      await _analyze(shot.name, bytes);
    } catch (_) {
      setState(() => _error =
          'camera unavailable or permission denied - allow camera access in system settings, or use PICK FILE');
    }
  }

  Future<void> _analyze(String name, Uint8List bytes) async {
    _lastBytes = bytes;
    setState(() {
      _busy = true;
      _error = null;
      _product = null;
    });
    File? tmp;
    Size? dims;
    try {
      List<int>? rgba;
      try {
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        dims =
            Size(frame.image.width.toDouble(), frame.image.height.toDouble());
        final data =
            await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
        rgba = data?.buffer.asUint8List();
      } catch (_) {
        rgba = null; // not a decodable image
      }
      final isImage = rgba != null;
      if (isImage) {
        tmp = File(
            '${Directory.systemTemp.path}/wb_scan_${DateTime.now().millisecondsSinceEpoch}.img');
        await tmp.writeAsBytes(bytes, flush: true);
      }
      _textBoxes.clear();
      _barcodeBox = null;
      final visual = await _labelImage(tmp, isImage);
      final text = await _readText(tmp, isImage);
      final barcode = await _readBarcode(tmp, isImage);
      final meta = extractMetadata(bytes);
      setState(() {
        _report = analyzeFileBytes(name, bytes, rgba: rgba);
        _visual = visual;
        _text = text;
        _barcode = barcode;
        _meta = meta;
        _sha256 = sha256Hex(bytes);
        _translation = null; // new file: prior translation no longer applies
        _imgSize = dims;
        _boxes = [..._textBoxes, if (_barcodeBox != null) _barcodeBox!];
        _enhancedBytes = null;
        _showEnhanced = false;
        _enhanceNote = null;
        _busy = false;
      });
    } catch (_) {
      setState(() {
        _busy = false;
        _error = 'could not analyze that file';
      });
    } finally {
      try {
        await tmp?.delete();
      } catch (_) {}
    }
  }

  /// On-device ML Kit labeling. Runs fully on the phone; the image is not
  /// uploaded anywhere. Every outcome is explicit, never silently absent.
  Future<VisualState> _labelImage(File? tmp, bool isImage) async {
    if (!isImage || tmp == null) {
      return const VisualUnavailable(
          'not a decodable image - labels need picture content');
    }
    try {
      final labeler =
          ImageLabeler(options: ImageLabelerOptions(confidenceThreshold: 0.5));
      final found =
          await labeler.processImage(InputImage.fromFilePath(tmp.path));
      await labeler.close();
      if (found.isEmpty) {
        return const VisualUnavailable(
            'no confident object labels found in this image');
      }
      return VisualLabels([for (final l in found) (l.label, l.confidence)]);
    } catch (e) {
      return VisualUnavailable(
          'on-device labeling failed on this device (${e.runtimeType})');
    }
  }

  /// On-device OCR, Latin + Japanese scripts (Japanese needed for import
  /// packaging). Runs fully on the phone.
  Future<TextState> _readText(File? tmp, bool isImage) async {
    if (!isImage || tmp == null) {
      return const TextUnavailable('not a decodable image');
    }
    try {
      final input = InputImage.fromFilePath(tmp.path);
      final lines = <String>[];
      for (final script in [
        TextRecognitionScript.latin,
        TextRecognitionScript.japanese,
      ]) {
        final recognizer = TextRecognizer(script: script);
        final result = await recognizer.processImage(input);
        await recognizer.close();
        for (final block in result.blocks) {
          for (final line in block.lines) {
            final t = line.text.trim();
            if (t.isNotEmpty && !lines.contains(t)) {
              lines.add(t);
              _textBoxes.add(line.boundingBox);
            }
          }
        }
      }
      if (lines.isEmpty) {
        return const TextUnavailable('no readable text found in this image');
      }
      return TextLines(lines);
    } catch (e) {
      return TextUnavailable(
          'on-device text recognition failed on this device (${e.runtimeType})');
    }
  }

  /// On-device barcode/QR scan. Returns the first code's digits/payload.
  Future<String?> _readBarcode(File? tmp, bool isImage) async {
    if (!isImage || tmp == null) return null;
    try {
      final scanner = BarcodeScanner();
      final codes =
          await scanner.processImage(InputImage.fromFilePath(tmp.path));
      await scanner.close();
      for (final c in codes) {
        final v = c.rawValue;
        if (v != null && v.isNotEmpty) {
          _barcodeBox = c.boundingBox;
          return v;
        }
      }
      return null;
    } catch (_) {
      return null; // barcode scan is best-effort; OCR carries the research path
    }
  }

  /// User-tapped enhancement for hard-to-read text: grayscale, contrast
  /// stretch and a sharpen pass, then OCR runs again on that copy. The
  /// original photo and its results stay untouched.
  Future<void> _enhance() async {
    final bytes = _lastBytes;
    if (bytes == null || _enhancing) return;
    setState(() {
      _enhancing = true;
      _enhanceNote = null;
    });
    File? tmp;
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        setState(() {
          _enhancing = false;
          _enhanceNote = 'enhancement needs a decodable image';
        });
        return;
      }
      var im = img.grayscale(decoded);
      im = img.adjustColor(im, contrast: 1.35, brightness: 1.04);
      im = img.convolution(im, filter: const [0, -1, 0, -1, 5, -1, 0, -1, 0]);
      if (im.width < 1400) {
        im = img.copyResize(im,
            width: im.width * 2, interpolation: img.Interpolation.cubic);
      }
      final out = Uint8List.fromList(img.encodeJpg(im, quality: 94));
      tmp = File(
          '${Directory.systemTemp.path}/wb_enh_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await tmp.writeAsBytes(out, flush: true);
      _textBoxes.clear();
      final text = await _readText(tmp, true);
      setState(() {
        _enhancedBytes = out;
        _showEnhanced = true;
        _text = text;
        _boxes = [..._textBoxes, if (_barcodeBox != null) _barcodeBox!];
        _translation = null; // the re-read text is different text
        _enhancing = false;
        _enhanceNote = text is TextUnavailable
            ? 'enhanced copy still showed no readable text'
            : 'enhanced copy re-read: grayscale, contrast and sharpen';
      });
    } catch (_) {
      setState(() {
        _enhancing = false;
        _enhanceNote = 'could not enhance that image';
      });
    } finally {
      try {
        await tmp?.delete();
      } catch (_) {}
    }
  }

  /// User-tapped product research. Only the barcode digits and/or the
  /// extracted TEXT lines leave the phone - the photo itself never does.
  Future<void> _research() async {
    final inputs = buildResearchInputs(_text, _translation);
    final lines = inputs.originalLines;
    final queryLines = inputs.queryLines;
    final hasGps = _meta?.gpsLat != null && _meta?.gpsLng != null;
    if ((_barcode == null || _barcode!.isEmpty) &&
        queryLines.isEmpty &&
        !hasGps) {
      return;
    }
    setState(() => _researching = true);
    try {
      final r = await researchProduct(
        barcode: _barcode,
        text: queryLines.take(3).join(' '),
      );
      // Medicine lookup stands on its own verification (openFDA = US
      // labels); a failed food lookup is NOT evidence for medicine, and a
      // miss stays "not identified" - never a substituted product.
      MedicineReport? med;
      if (lines.isNotEmpty) {
        final m = await researchMedicine(lines, getJson: fetchJsonLive);
        if (m.showAny || m.identity == MedicineIdentity.ambiguous) med = m;
      }
      PlaceReport? place;
      if (hasGps) {
        place = await researchPlace(_meta!.gpsLat!, _meta!.gpsLng!,
            getJson: fetchJsonLive);
      }
      setState(() {
        _product = r;
        _medicine = med;
        _place = place;
        _researching = false;
      });
    } catch (_) {
      setState(() {
        _researching = false;
        _error = 'research failed - check connectivity and try again';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const PromptHeader('forensics // inspect a file'),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: HackerColors.primary,
                    side: const BorderSide(color: HackerColors.primary),
                    textStyle: const TextStyle(
                      fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.5,
                    ),
                  ),
                  onPressed: _busy ? null : _capture,
                  child: const Text('[ CAMERA ]'),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: HackerColors.primary,
                    side: const BorderSide(color: HackerColors.primary),
                    textStyle: const TextStyle(
                      fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.5,
                    ),
                  ),
                  onPressed: _busy ? null : _pickFile,
                  child: Text(_busy ? '[ ... ]' : '[ PICK FILE ]'),
                ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('// $_error',
                    style: const TextStyle(
                        fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                        color: HackerColors.muted,
                        fontSize: 12)),
              ),
            if (_report == null && !_busy && _error == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '// byte-level checks: real file type, EXIF, readable strings, hex, simple LSB stego + on-device labels, text and barcode. Product research runs only when you tap it.',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                    color: HackerColors.muted,
                    fontSize: 12,
                  ),
                ),
              ),
            if (_lastBytes != null)
              ScanPanel(
                bytes: _showEnhanced && _enhancedBytes != null
                    ? _enhancedBytes!
                    : _lastBytes!,
                busy: _busy || _enhancing,
                boxes: _boxes,
                imageSize: _imgSize,
                enhanced: _showEnhanced,
                note: _enhanceNote,
                onEnhance: _busy || _enhancing ? null : _enhance,
                onToggle: _enhancedBytes == null
                    ? null
                    : () => setState(() => _showEnhanced = !_showEnhanced),
              ),
            if (_report != null)
              ForensicsResultView(
                report: _report!,
                sha256: _sha256,
                metadata: _meta,
                medicine: _medicine,
                place: _place,
                gpsInFile: _meta?.gpsLat != null,
                visual: _visual,
                text: _text,
                barcode: _barcode,
                product: _product,
                researching: _researching,
                translation: _translation,
                translating: _translating,
                onTranslate: _translate,
                onResearch: _research,
              ),
            if (_report != null) WebMatchPanel(imageBytes: _lastBytes),
          ],
        ),
      ),
    );
  }
}

/// Renders a finished report. Separate from the picker so tests and
/// goldens can render known reports without a file dialog.
class ForensicsResultView extends StatelessWidget {
  const ForensicsResultView({
    super.key,
    required this.report,
    this.visual,
    this.text,
    this.barcode,
    this.product,
    this.researching = false,
    this.onResearch,
    this.metadata,
    this.medicine,
    this.place,
    this.gpsInFile = false,
    this.translation,
    this.translating = false,
    this.onTranslate,
    this.sha256,
  });

  /// SHA-256 of the analyzed bytes (chain-of-custody fingerprint).
  final String? sha256;

  /// Translation outcome (original + on-device English, kept separate).
  final TranslationState? translation;
  final bool translating;
  final VoidCallback? onTranslate;

  final ForensicsReport report;

  /// Visual-labeling outcome. Null only when analysis has not run
  /// (tests/previews); on device every run sets an explicit state.
  final VisualState? visual;

  /// OCR outcome. Same explicitness rule as [visual].
  final TextState? text;

  /// First barcode/QR payload found on-device, if any.
  final String? barcode;

  /// Product research result, present only after the user taps research.
  final ProductReport? product;

  /// Multi-format metadata scan. Null only when analysis has not run.
  final MetadataResult? metadata;

  /// Medicine identification from the research tap; null when not run or
  /// no label matched (never a guessed lookalike).
  final MedicineReport? medicine;

  /// Place research from GPS found in the file; null when not run or no GPS.
  final PlaceReport? place;

  /// Whether the file carried GPS (drives the place-research offer copy).
  final bool gpsInFile;
  final bool researching;
  final VoidCallback? onResearch;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        const Divider(),
        _summarySection(),
        _Section(
          title: 'IDENTITY',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _kv('file', '${report.fileName} (${report.sizeBytes} bytes)'),
              _kv('bytes say', report.magic ?? 'unknown signature'),
              if (sha256 != null) _kv('sha-256', sha256!),
              const SizedBox(height: 6),
              Text(
                report.identityNote,
                style: TextStyle(
                  fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                  color: report.extensionMismatch
                      ? const Color(0xFFFF5555)
                      : HackerColors.text,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        if (visual is VisualLabels) _labelsSection((visual as VisualLabels).labels),
        if (visual is VisualUnavailable)
          _Section(
            title: 'VISUAL LABELS (ON-DEVICE)',
            child: Text(
              '// ${(visual as VisualUnavailable).reason}',
              style: const TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: HackerColors.muted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        _textSection(),
        if (barcode != null)
          _Section(
            title: 'BARCODE / QR (ON-DEVICE)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  barcode!,
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                    color: HackerColors.primary,
                    fontSize: 13.5,
                  ),
                ),
                const Text(
                  'Shown as data only - QR/barcode payloads are never opened or executed automatically.',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                    color: HackerColors.muted,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        _researchSection(),
        if (medicine != null) _medicineSection(medicine!),
        if (place != null) _placeSection(place!),
        _metadataSection(),
        _Section(
          title: 'STEGO CHECK (SIMPLE LSB ONLY)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (report.lsbMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: SelectableText(
                    report.lsbMessage!,
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                      color: HackerColors.primary,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              Text(
                report.stegoNote,
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                  color: HackerColors.text,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        _Section(
          title:
              'STRINGS (${report.totalStrings} readable in header region, showing ${report.strings.length})',
          child: report.strings.isEmpty
              ? const Text('// none found',
                  style: TextStyle(
                      fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                      color: HackerColors.muted,
                      fontSize: 12))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final s in report.strings)
                      Text(
                        s,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                          color: HackerColors.text,
                          fontSize: 11.5,
                          height: 1.5,
                        ),
                      ),
                  ],
                ),
        ),
        _Section(
          title: 'HEX (FIRST 512 BYTES)',
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              report.hexPreview,
              style: const TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: HackerColors.text,
                fontSize: 10.5,
                height: 1.4,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _summarySection() {
    final sum = buildReportSummary(
      report: report,
      visualLabelsShown: visual is VisualLabels,
      ocrLineCount: text is TextLines ? (text as TextLines).lines.length : 0,
      barcode: barcode,
      metadata: metadata,
      product: product,
      medicine: medicine,
      place: place,
      researchRun: product != null || medicine != null || place != null,
      researching: researching,
    );
    Widget line(String mark, Color color, SummaryLine l) => Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Text(
            '$mark ${l.text}${l.source != null ? '  [${l.source}]' : ''}',
            style: TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: color,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        );
    return _Section(
      title: 'SUMMARY',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in sum.established) line('+', HackerColors.text, l),
          for (final l in sum.unresolved) line('?', HackerColors.muted, l),
        ],
      ),
    );
  }

  Widget _textSection() {
    final t = text;
    if (t is TextLines) {
      final tr = translation;
      return _Section(
        title: 'EXTRACTED TEXT (ON-DEVICE OCR)',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final l in t.lines.take(12))
              Text(
                l,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                  color: HackerColors.text,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            const SizedBox(height: 6),
            if (tr == null)
              GestureDetector(
                onTap: translating ? null : onTranslate,
                child: Text(
                  translating
                      ? '// translating on-device...'
                      : '// tap to translate to English (on-device, nothing sent)',
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                    color: HackerColors.label,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              )
            else if (tr is TranslationUnavailable)
              Text(
                '// translation: ${tr.reason}',
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                  color: HackerColors.muted,
                  fontSize: 11,
                  height: 1.4,
                ),
              )
            else if (tr is TranslationReady) ...[
              for (final l in tr.lines.take(12)) ...[
                if (l.language != 'en')
                  Text(
                    '[${l.languageCertain ? l.language : '${l.language}?'}] ${l.original}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontFamilyFallback: kJpFallback,
                      color: HackerColors.text,
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                if (l.english != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(
                      '-> ${l.english}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontFamilyFallback: kJpFallback,
                        color: HackerColors.label,
                        fontSize: 11,
                        height: 1.5,
                      ),
                    ),
                  )
                else if (l.language != 'en' && l.languageCertain)
                  const Padding(
                    padding: EdgeInsets.only(left: 12),
                    child: Text(
                      '-> (translation unavailable, original shown)',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontFamilyFallback: kJpFallback,
                        color: HackerColors.muted,
                        fontSize: 11,
                        height: 1.5,
                      ),
                    ),
                  ),
              ],
              const Text(
                '// machine translation of OCR text - OCR errors carry into it',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                  color: HackerColors.muted,
                  fontSize: 10,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      );
    }
    if (t is TextUnavailable) {
      return _Section(
        title: 'EXTRACTED TEXT (ON-DEVICE OCR)',
        child: Text(
          '// ${t.reason}',
          style: const TextStyle(
            fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
            color: HackerColors.muted,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _metadataSection() {
    final m = metadata;
    if (m == null) {
      return const _Section(
        title: 'METADATA (SUPPORTED LOCATIONS)',
        child: Text(
          '// metadata scan did not run',
          style: TextStyle(
            fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
            color: HackerColors.muted,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      );
    }
    return _Section(
      title: 'METADATA (SUPPORTED LOCATIONS)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kv('container format', m.format),
          if (m.entries.isEmpty)
            const Text(
              '// no metadata found in this file - stripped (chat apps strip it), never recorded, or the format carries none. Absence proves nothing.',
              style: TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: HackerColors.muted,
                fontSize: 12,
                height: 1.4,
              ),
            )
          else
            for (final e in m.entries)
              _kv('${e.field} [${e.location}]', e.value),
          for (final n in m.unsupportedNotes)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '// $n',
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                  color: Color(0xFFFFAA00),
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ),
          const SizedBox(height: 6),
          const Text(
            'Metadata is self-reported by the device or app - it can be edited or stripped, so treat values as claims, not proof. No GPS shown means none was recorded here - tagging off, stripped, or unavailable; absence proves nothing either way.',
            style: TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: HackerColors.muted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _researchSection() {
    final canResearch = barcode != null || text is TextLines || gpsInFile;
    return _Section(
      title: 'PRODUCT RESEARCH (ON TAP, TEXT ONLY)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (product == null) ...[
            Text(
              canResearch
                  ? '// tap to research this product online. Only what leaves this phone on tap: extracted text and its on-device English translation (if you translated), barcode digits, and any GPS coordinates stored in the file (never the photo) - going to: Open Food Facts (community product DB), Wikipedia (maker background + nearby landmarks), Google News (headlines), openFDA (US medicine labels, directions only shown when brand, strength, form, route and an NDC number in your original photo text all match a label), OpenStreetMap/Nominatim (address for GPS found in the file). Each field in the result names its source and link.'
                  : '// needs readable text, a barcode, or GPS in the file first',
              style: const TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: HackerColors.muted,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
            if (canResearch) ...[
              const SizedBox(height: 8),
              GestureDetector(
                onTap: researching ? null : onResearch,
                child: Text(
                  researching ? '[ researching... ]' : '[ RESEARCH PRODUCT ]',
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                    color: HackerColors.primary,
                    fontSize: 13,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
            ],
          ] else
            ProductResearchView(report: product!),
        ],
      ),
    );
  }

  Widget _medicineSection(MedicineReport m) {
    Widget field(String label, ReportField? f) {
      if (f == null || f.value == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _kv(label, f.value!),
            if (f.sourceUrl != null)
              GestureDetector(
                onTap: () => launchUrl(Uri.parse(f.sourceUrl!),
                    mode: LaunchMode.externalApplication),
                child: Text(
                  '  source: ${f.sourceName} [open]',
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                    color: HackerColors.primary,
                    fontSize: 10.5,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return _Section(
      title: 'MEDICINE (OPEN FDA, US LABELS)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '// ${m.note}',
            style: const TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: Color(0xFFFFAA00),
              fontSize: 11,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 4),
          field('brand', m.brand),
          field('generic', m.generic),
          field('maker', m.manufacturer),
          field('active ingredient', m.activeIngredient),
          field('US label record: uses (general info, not a cure promise)',
              m.uses),
          field('US label record: directions (NDC in photo matches)',
              m.directions),
          if (m.directionsNote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '// ${m.directionsNote}',
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                  color: Color(0xFFFFAA00),
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
            ),
          field('US label record: warnings', m.warnings),
          const Text(
            'From the official US label text - uses are not promises of cure. Follow the actual package and a doctor or pharmacist, not this app. Any directions shown are the US label\'s own words, only when an NDC in your photo matches that record, never advice generated for you. ${MedicineReport.sourceNote}',
            style: TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: HackerColors.muted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeSection(PlaceReport p) {
    return _Section(
      title: 'PLACE (GPS RECORDED IN FILE)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kv('coordinates',
              '${p.lat.toStringAsFixed(6)}, ${p.lon.toStringAsFixed(6)}'),
          const Text(
            'These coordinates are stored in the file - a file fact, not proof of where the photo was taken (tags can be edited or stale).',
            style: TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: HackerColors.muted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
          if (p.address != null) ...[
            const SizedBox(height: 6),
            _kv('address near point', p.address!),
            const Text(
              PlaceReport.attribution,
              style: TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: HackerColors.muted,
                fontSize: 10,
              ),
            ),
          ] else
            const Text(
              '// reverse geocode unavailable - coordinates above are still the file\'s own data',
              style: TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: HackerColors.muted,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          if (p.landmarks.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'landmark candidates nearby (not a verified location):',
              style: TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: HackerColors.text,
                fontSize: 12,
              ),
            ),
            for (final l in p.landmarks)
              GestureDetector(
                onTap: () => launchUrl(Uri.parse(l.$3),
                    mode: LaunchMode.externalApplication),
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '  - ${l.$1} (~${l.$2} m) [open]',
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                      color: HackerColors.primary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _labelsSection(List<(String, double)> labels) {
    return _Section(
      title: 'VISUAL LABELS (ON-DEVICE)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final l in labels)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l.$1}  ${(l.$2 * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                        color: HackerColors.primary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => launchUrl(
                      Uri.https('www.google.com', '/search', {'q': l.$1}),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Text(
                      '[ look up: "${l.$1}" ]',
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                        color: HackerColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          const Text(
            'Generic categories from an on-device model - not exact identification. The photo never leaves this phone; "look up" searches only the label text on the web.',
            style: TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: HackerColors.muted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(
            text: '$k: ',
            style: const TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: HackerColors.label,
                fontSize: 12.5),
          ),
          TextSpan(
            text: v,
            style: const TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: HackerColors.text,
                fontSize: 12.5),
          ),
        ]),
      ),
    );
  }
}

/// Renders a product research report: every field carries its source,
/// missing data says so, nothing is invented.
class ProductResearchView extends StatelessWidget {
  const ProductResearchView({super.key, required this.report});

  final ProductReport report;

  @override
  Widget build(BuildContext context) {
    Widget field(String label, ReportField? f) {
      if (f == null) return const SizedBox.shrink();
      final found = f.status == FieldStatus.verified && f.value != null;
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$label: ${found ? f.value : '// not found in checked sources'}',
              style: TextStyle(
                fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                color: found ? HackerColors.text : HackerColors.muted,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
            if (f.sourceUrl != null)
              GestureDetector(
                onTap: () => launchUrl(Uri.parse(f.sourceUrl!),
                    mode: LaunchMode.externalApplication),
                child: Text(
                  '  source: ${f.sourceName} [open]',
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                    color: HackerColors.primary,
                    fontSize: 11,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        field('product', report.name),
        field('brand', report.brand),
        field('size', report.quantity),
        field('made in (OFF manufacturing_places)', report.madeIn),
        field('origin on packaging (OFF origin)', report.packagingOrigin),
        field('ingredients origin (OFF origins)', report.origin),
        field('countries listed (OFF countries)', report.soldIn),
        field('ingredients', report.ingredients),
        field('maker background', report.companySummary),
        if (report.news.isNotEmpty) ...[
          const Text(
            'news:',
            style: TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: HackerColors.label,
              fontSize: 12.5,
            ),
          ),
          for (final n in report.news)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: GestureDetector(
                onTap: () => launchUrl(Uri.parse(n.link),
                    mode: LaunchMode.externalApplication),
                child: Text(
                  '  ${n.title} [open]${_newsMeta(n)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
                    color: HackerColors.primary,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
              ),
            ),
        ],
        const SizedBox(height: 6),
        Text(
          '// checked ${report.queriedAt.toUtc().toIso8601String().substring(0, 16)} UTC; sources can change',
          style: const TextStyle(
            fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
            color: HackerColors.muted,
            fontSize: 11,
            height: 1.4,
          ),
        ),
        for (final note in report.notes)
          Text(
            '// $note',
            style: const TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: HackerColors.muted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
      ],
    );
  }
}

String _newsMeta(NewsItem n) {
  final parts = [
    if (n.source.isNotEmpty) n.source,
    if (n.published.isNotEmpty) n.published,
  ];
  return parts.isEmpty ? ' (no source/date given)' : ' (${parts.join(', ')})';
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: HackerColors.surface,
        border: Border.all(color: HackerColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'JetBrainsMono', fontFamilyFallback: kJpFallback,
              color: HackerColors.label,
              fontSize: 11,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

/// Photo panel at the top of the forensics report: shows the file being
/// inspected, sweeps a scan bar while analysis runs, and outlines the regions
/// the on-device OCR/barcode pass actually read.
/// Photo panel shown above the forensics report. Public so tests and
/// screenshots can render it without a file picker.
class ScanPanel extends StatefulWidget {
  const ScanPanel({
    required this.bytes,
    required this.busy,
    required this.boxes,
    required this.imageSize,
    required this.enhanced,
    required this.note,
    required this.onEnhance,
    required this.onToggle,
  });

  final Uint8List bytes;
  final bool busy;
  final List<Rect> boxes;
  final Size? imageSize;
  final bool enhanced;
  final String? note;
  final VoidCallback? onEnhance;
  final VoidCallback? onToggle;

  @override
  State<ScanPanel> createState() => _ScanPanelState();
}

class _ScanPanelState extends State<ScanPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2200))
    ..repeat();

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final boxes = widget.boxes;
    final size = widget.imageSize;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        color: HackerColors.surface,
        border: Border.all(color: HackerColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 280,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Colors.black),
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Image.memory(
                    widget.bytes,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
                if (boxes.isNotEmpty && size != null)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _RegionPainter(
                          boxes: boxes, image: size, animation: _sweep),
                    ),
                  ),
                if (widget.busy)
                  IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _sweep,
                      builder: (_, __) =>
                          CustomPaint(painter: _SweepPainter(_sweep.value)),
                    ),
                  ),
                Positioned(
                  left: 10,
                  top: 8,
                  child: _tag(widget.busy
                      ? 'SCANNING'
                      : (widget.enhanced ? 'ENHANCED' : 'INSPECTED')),
                ),
              ],
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: HackerColors.border)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                OutlinedButton(
                  onPressed: widget.onEnhance,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: HackerColors.accent,
                    side: const BorderSide(color: HackerColors.accent),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 32),
                  ),
                  child: Text(
                    widget.busy ? '[ ... ]' : '[ ENHANCE TEXT ]',
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontFamilyFallback: kJpFallback,
                      fontSize: 11,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                if (widget.onToggle != null) ...[
                  const SizedBox(width: 6),
                  TextButton(
                    onPressed: widget.onToggle,
                    child: Text(
                      widget.enhanced ? '[ ORIGINAL ]' : '[ ENHANCED ]',
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontFamilyFallback: kJpFallback,
                        fontSize: 11,
                        letterSpacing: 1.2,
                        color: HackerColors.primary,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (boxes.isNotEmpty)
                  Text(
                    '${boxes.length} region${boxes.length == 1 ? '' : 's'} read',
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontFamilyFallback: kJpFallback,
                      fontSize: 11,
                      color: HackerColors.muted,
                    ),
                  ),
              ],
            ),
          ),
          if (boxes.isNotEmpty && !widget.busy)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Text(
                '// boxes mark the text lines and codes the on-device scanner '
                'actually read; object labels carry no box',
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontFamilyFallback: kJpFallback,
                  fontSize: 10,
                  color: HackerColors.muted,
                ),
              ),
            ),
          if (widget.note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(
                '// ${widget.note}',
                style: const TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontFamilyFallback: kJpFallback,
                  fontSize: 11,
                  color: HackerColors.muted,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tag(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        color: const Color(0xC006111B),
        child: Text(
          '> $text',
          style: const TextStyle(
            fontFamily: 'JetBrainsMono',
            fontFamilyFallback: kJpFallback,
            fontSize: 10,
            letterSpacing: 1.5,
            color: HackerColors.primary,
          ),
        ),
      );
}

/// Maps image-pixel rectangles onto the letterboxed photo and pulses them, so
/// the user can see which parts of the picture were actually read.
class _RegionPainter extends CustomPainter {
  _RegionPainter({
    required this.boxes,
    required this.image,
    required this.animation,
  }) : super(repaint: animation);

  final List<Rect> boxes;
  final Size image;
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 6.0;
    final avail = Size(math.max(size.width - pad * 2, 1),
        math.max(size.height - pad * 2, 1));
    final scale =
        math.min(avail.width / image.width, avail.height / image.height);
    final dw = image.width * scale;
    final dh = image.height * scale;
    final ox = pad + (avail.width - dw) / 2;
    final oy = pad + (avail.height - dh) / 2;
    final pulse =
        0.45 + 0.35 * (0.5 + 0.5 * math.sin(animation.value * 2 * math.pi));
    final fill = Paint()
      ..color = HackerColors.primary.withValues(alpha: 0.10 + 0.06 * pulse);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = HackerColors.primary.withValues(alpha: pulse);
    for (final b in boxes) {
      final r = Rect.fromLTWH(ox + b.left * scale, oy + b.top * scale,
              b.width * scale, b.height * scale)
          .inflate(1.5);
      if (r.width <= 0 || r.height <= 0) continue;
      canvas.drawRect(r, fill);
      canvas.drawRect(r, stroke);
    }
  }

  @override
  bool shouldRepaint(_RegionPainter old) =>
      old.boxes != boxes || old.image != image;
}

/// Sweeping scan bar with a soft trail and corner brackets, drawn only while
/// analysis is running.
class _SweepPainter extends CustomPainter {
  _SweepPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * t;
    final trail = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          HackerColors.primary.withValues(alpha: 0.0),
          HackerColors.primary.withValues(alpha: 0.22),
        ],
      ).createShader(Rect.fromLTWH(0, y - 46, size.width, 46));
    canvas.drawRect(Rect.fromLTWH(0, y - 46, size.width, 46), trail);
    canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = HackerColors.primary.withValues(alpha: 0.9)
          ..strokeWidth = 2);
    final b = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = HackerColors.accent.withValues(alpha: 0.85);
    const len = 18.0;
    const m = 4.0;
    canvas.drawLine(const Offset(m, m), const Offset(m + len, m), b);
    canvas.drawLine(const Offset(m, m), const Offset(m, m + len), b);
    canvas.drawLine(Offset(size.width - m, m), Offset(size.width - m - len, m), b);
    canvas.drawLine(Offset(size.width - m, m), Offset(size.width - m, m + len), b);
    canvas.drawLine(Offset(m, size.height - m), Offset(m + len, size.height - m), b);
    canvas.drawLine(Offset(m, size.height - m), Offset(m, size.height - m - len), b);
    canvas.drawLine(Offset(size.width - m, size.height - m),
        Offset(size.width - m - len, size.height - m), b);
    canvas.drawLine(Offset(size.width - m, size.height - m),
        Offset(size.width - m, size.height - m - len), b);
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t;
}
