import 'package:flutter_test/flutter_test.dart';
import 'package:workbench/core/medicine_research.dart';
import 'package:workbench/core/translation.dart';
import 'package:workbench/ui/forensics_screen.dart';

import 'medicine_place_fixtures.dart';
import 'dart:convert';

void main() {
  test('translated text never reaches medicine identity input', () async {
    final tr = TranslationReady([
      TranslatedLine(
        original: 'ibuprofeno',
        language: 'es',
        languageCertain: true,
        english: 'acetaminophen 500 mg tablet oral NDC 50580-590-10',
      ),
    ]);
    final inputs = buildResearchInputs(TextLines(const ['TYLENOL']), tr);
    expect(inputs.originalLines, ['TYLENOL']);
    expect(inputs.englishLines.single, contains('500 mg'));
    final r = await researchMedicine(inputs.originalLines,
        getJson: (u) async =>
            jsonDecode(liveFdaTylenolJson) as Map<String, dynamic>);
    expect(r.identity, isNot(MedicineIdentity.verified));
    expect(r.directions, isNull);
  });
}
