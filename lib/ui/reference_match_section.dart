/// Visual-comparison section for the forensics report.
///
/// Shows the reference-matching result as INDEPENDENT evidence in parallel
/// with any identity lead (barcode/OCR). It never presents a nearest neighbor
/// as a match, never shows a percentage, shows the cached licensed reference
/// thumbnail for each candidate, links each candidate to its real source, and
/// always shows the catalog's coverage limits.
library;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/reference_match.dart';
import 'theme.dart';

class ReferenceMatchSection extends StatelessWidget {
  const ReferenceMatchSection({super.key, required this.result});

  final ReferenceMatchResult result;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('VISUAL COMPARISON', style: t.labelSmall),
        const SizedBox(height: 4),
        Text(
          'Catalog: ${result.coverageDescription}',
          style: t.bodySmall?.copyWith(color: HackerColors.dim),
        ),
        const SizedBox(height: 8),
        _body(context),
      ],
    );
  }

  Widget _body(BuildContext context) {
    switch (result.state) {
      case ReferenceMatchState.noReferences:
        return _banner(context, 'NO REFERENCE CATALOG (0 LOADED)',
            result.note ?? 'No reference catalog is loaded.');
      case ReferenceMatchState.unsupported:
        return _banner(context, 'OUTSIDE CATALOG',
            result.note ?? 'Outside the loaded catalog.');
      case ReferenceMatchState.unavailable:
        return _banner(context, 'COMPARISON UNAVAILABLE',
            result.note ?? 'The comparison could not run.');
      case ReferenceMatchState.conflictWithLead:
        return _withEvidence(context, 'CONFLICTING EVIDENCE');
      case ReferenceMatchState.identifierAgreement:
        return _withEvidence(context, 'BARCODE IDENTIFIER AGREES');
      case ReferenceMatchState.candidates:
        return _withEvidence(context, 'CANDIDATES - NOT VERIFIED');
    }
  }

  Widget _withEvidence(BuildContext context, String title) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _banner(context, title, result.note ?? ''),
        const SizedBox(height: 8),
        if (result.lead != null) ...[
          _leadRow(context, result.lead!),
          const SizedBox(height: 8),
        ],
        ...result.candidates.map((c) => _candidateRow(context, c)),
      ],
    );
  }

  Widget _banner(BuildContext context, String title, String body) {
    final t = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: HackerColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.labelSmall),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(body, style: t.bodySmall),
          ],
        ],
      ),
    );
  }

  Widget _leadRow(BuildContext context, IdentityLead lead) {
    final t = Theme.of(context).textTheme;
    final kindLabel = switch (lead.kind) {
      IdentityLeadKind.barcodeScan => 'Barcode (scanned)',
      IdentityLeadKind.barcodeTranscription =>
        'Barcode (transcribed, not scanned)',
      IdentityLeadKind.ocrText => 'OCR text lead',
      IdentityLeadKind.userStated => 'User-stated identity',
    };
    return Text(
      'Identity lead: $kindLabel: ${lead.value}',
      style: t.bodySmall?.copyWith(color: HackerColors.dim),
    );
  }

  Widget _candidateRow(BuildContext context, VisualCandidate c) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _thumbnail(c.product),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('#${c.rank} ${c.product.name}', style: t.bodyMedium),
                Text(
                  'similarity ${c.similarity.toStringAsFixed(3)} '
                  '(raw score, not a probability)',
                  style: t.bodySmall?.copyWith(color: HackerColors.dim),
                ),
                InkWell(
                  onTap: () => launchUrl(Uri.parse(c.product.attributionUrl)),
                  child: Text(
                    'image: ${c.product.imageLicense}\n'
                    'source: ${c.product.attributionUrl}',
                    style: t.bodySmall?.copyWith(
                      color: HackerColors.label,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _thumbnail(ReferenceProduct p) {
    final path = p.imagePath;
    if (path == null) {
      return Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          border: Border.all(color: HackerColors.border),
        ),
        child: const Center(child: Text('?', style: TextStyle(fontSize: 18))),
      );
    }
    return Image.asset(
      path,
      width: 64,
      height: 64,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stack) => Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          border: Border.all(color: HackerColors.border),
        ),
        child: const Center(child: Text('?', style: TextStyle(fontSize: 18))),
      ),
    );
  }
}
