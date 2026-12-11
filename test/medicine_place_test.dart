import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workbench/core/medicine_research.dart';
import 'package:workbench/core/place_research.dart';
import 'package:workbench/core/product_research.dart';

import 'medicine_place_fixtures.dart';

Map<String, dynamic> _tylenol() =>
    jsonDecode(liveFdaTylenolJson) as Map<String, dynamic>;

/// SYNTHETIC-DERIVED variant of the real Tylenol capture: same structure,
/// edited brand/strength/set-id. Used only to exercise disambiguation.
Map<String, dynamic> _tylenolVariant(
    {required String brand, required String strength, required String setId}) {
  final j = _tylenol();
  final r = (j['results'] as List).first as Map<String, dynamic>;
  final of = r['openfda'] as Map<String, dynamic>;
  of['brand_name'] = [brand];
  of['spl_set_id'] = [setId];
  r['active_ingredient'] = [
    'Active ingredient (in each tablet) Acetaminophen $strength'
  ];
  return j;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('medicineCandidates', () {
    test('extracts plausible tokens, longest first, deduped', () {
      final c = medicineCandidates(
          ['TYLENOL Extra Strength 500mg', 'tylenol caplets']);
      expect(c.map((e) => e.toUpperCase()), contains('TYLENOL'));
      expect(c.where((e) => e.toUpperCase() == 'TYLENOL').length, 1);
    });

    test('ignores short words', () {
      expect(medicineCandidates(['mg of a in']), isEmpty);
    });
  });

  group('researchMedicine identity gate', () {
    test('fully confirmed text shows label uses/directions (REAL fixture)',
        () async {
      final r = await researchMedicine(
        const [
          'TYLENOL Extra Strength',
          'acetaminophen 500 mg',
          'tablet form',
          'oral use',
          'NDC 50580-590-10',
        ],
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.verified);
      expect(r.marketMatched, isTrue);
      expect(r.brand!.value, contains('TYLENOL'));
      expect(r.activeIngredient!.value, contains('500 mg'));
      expect(r.uses!.value, contains('temporarily relieves'));
      expect(r.directions!.value, isNotEmpty);
      expect(r.warnings!.value, contains('Liver warning'));
      expect(r.brand!.status, FieldStatus.verified);
    });

    test('missing strength in photo text suppresses uses and directions',
        () async {
      final r = await researchMedicine(
        const ['TYLENOL Extra Strength', 'pain reliever'],
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.brandOnly);
      expect(r.brand, isNotNull); // identity-level fields allowed
      expect(r.uses, isNull); // suppressed
      expect(r.directions, isNull); // suppressed
      expect(r.note, contains('withheld'));
    });

    test('missing formulation/route in photo text suppresses uses/directions',
        () async {
      final r = await researchMedicine(
        const ['TYLENOL', 'acetaminophen 500 mg'], // strength only, no form/route
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.brandOnly);
      expect(r.uses, isNull);
      expect(r.directions, isNull);
    });

    test('quantity mention ("50 tablets") alone does not confirm dosage form',
        () async {
      final r = await researchMedicine(
        const ['TYLENOL', 'acetaminophen 500 mg', '50 tablets', 'oral'],
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.brandOnly);
      expect(r.uses, isNull);
      expect(r.directions, isNull);
    });

    test('explicit form word (not a count) does confirm dosage form', () async {
      final r = await researchMedicine(
        const [
          'TYLENOL',
          'acetaminophen 500 mg',
          '50 tablets',
          'tablet form',
          'oral',
          'NDC 50580-590-10',
        ],
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.verified);
      expect(r.directions, isNotNull);
    });

    const base = [
      'TYLENOL Extra Strength',
      'acetaminophen 500 mg',
      'tablet form',
      'oral use',
    ];

    test('no NDC in photo: identity text matches but directions withheld',
        () async {
      final r = await researchMedicine(base, getJson: (u) async => _tylenol());
      expect(r.identity, MedicineIdentity.verified);
      expect(r.marketMatched, isFalse);
      expect(r.directions, isNull);
      expect(r.directionsNote, contains('not established'));
      expect(r.uses, isNotNull); // general US-record info stays, scoped in UI
      expect(r.warnings, isNotNull);
    });

    test('wrong or partial NDC does not tie product to the US record',
        () async {
      for (final ndc in ['NDC 12345-678-90', 'NDC 50580-5901', 'NDC 50580-59']) {
        final r = await researchMedicine([...base, ndc],
            getJson: (u) async => _tylenol());
        expect(r.directions, isNull, reason: ndc);
        expect(r.marketMatched, isFalse, reason: ndc);
      }
    });

    test('conflicting formulation in photo text blocks verification', () async {
      final r = await researchMedicine(
        const ['TYLENOL', 'acetaminophen 500 mg', 'cream', 'oral'],
        getJson: (u) async => _tylenol(), // label says tablet, photo says cream
      );
      expect(r.identity, MedicineIdentity.brandOnly);
      expect(r.directions, isNull);
    });

    test('"1500 mg" in the photo does not confirm a 500 mg label', () async {
      final r = await researchMedicine(
        const ['TYLENOL', 'acetaminophen 1500 mg', 'tablet form', 'oral use'],
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.brandOnly);
      expect(r.directions, isNull);
      expect(r.uses, isNull);
    });

    test('printed "500mg" (no space) is the same strength', () async {
      final r = await researchMedicine(
        const ['TYLENOL', 'acetaminophen 500mg', 'tablet form', 'oral use'],
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.verified);
    });

    test('a second, different strength printed in the photo blocks '
        'verification', () async {
      final r = await researchMedicine(
        const [
          'TYLENOL',
          'acetaminophen 500 mg',
          'also 650 mg',
          'tablet form',
          'oral use'
        ],
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.brandOnly);
      expect(r.directions, isNull);
    });

    test('route must be a whole word ("floral" is not "oral")', () async {
      final r = await researchMedicine(
        const ['TYLENOL', 'acetaminophen 500 mg', 'tablet form', 'floral'],
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.brandOnly);
      expect(r.directions, isNull);
    });

    test('every strength of a combination label must be in the photo',
        () async {
      final j = _tylenol();
      final res = (j['results'] as List).first as Map<String, dynamic>;
      res['active_ingredient'] = [
        'Active ingredients (in each tablet) Acetaminophen 500 mg '
            'Caffeine 65 mg'
      ];
      final only500 = await researchMedicine(
        const ['TYLENOL', 'acetaminophen 500 mg', 'tablet form', 'oral use'],
        getJson: (u) async => j,
      );
      expect(only500.identity, MedicineIdentity.brandOnly);
      expect(only500.directions, isNull);
      final both = await researchMedicine(
        const [
          'TYLENOL',
          'acetaminophen 500 mg',
          'caffeine 65 mg',
          'tablet form',
          'oral use'
        ],
        getJson: (u) async => j,
      );
      expect(both.identity, MedicineIdentity.verified);
    });

    test('verified note claims a text match only, not package identity',
        () async {
      final r = await researchMedicine(
        const ['TYLENOL', 'acetaminophen 500 mg', 'tablet form', 'oral use'],
        getJson: (u) async => _tylenol(),
      );
      expect(r.note, contains('text match'));
      expect(r.note, isNot(contains('identity confirmed')));
    });

    test('gate reads only the ORIGINAL OCR lines it is given (no translation '
        'input exists in the API)', () async {
      // researchMedicine takes just the OCR lines. English translations
      // are a separate list that the call site never passes in.
      final r = await researchMedicine(
        const ['TYLENOL'], // brand only; a translated strength can't help
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.brandOnly);
    });

    test('same brand, different strengths, no disambiguating text -> ambiguous',
        () async {
      final both = {
        'results': [
          (_tylenolVariant(
              brand: 'TYLENOL', strength: '500 mg', setId: 'a')['results']
              as List)
              .first,
          (_tylenolVariant(
              brand: 'TYLENOL', strength: '325 mg', setId: 'b')['results']
              as List)
              .first,
        ]
      };
      final r = await researchMedicine(
        const ['TYLENOL tablets'],
        getJson: (u) async => both,
      );
      expect(r.identity, MedicineIdentity.ambiguous);
      expect(r.brand, isNull);
      expect(r.note, contains('different strengths'));
    });

    test('strength in photo text disambiguates variants', () async {
      final both = {
        'results': [
          (_tylenolVariant(
              brand: 'TYLENOL', strength: '500 mg', setId: 'a')['results']
              as List)
              .first,
          (_tylenolVariant(
              brand: 'TYLENOL', strength: '325 mg', setId: 'b')['results']
              as List)
              .first,
        ]
      };
      final r = await researchMedicine(
        const ['TYLENOL', 'acetaminophen 325 mg'],
        getJson: (u) async => both,
      );
      expect(r.identity, isNot(MedicineIdentity.ambiguous));
      expect(r.activeIngredient!.value, contains('325 mg'));
      expect(r.uses, isNull); // form/route still unconfirmed -> suppressed
    });

    test('generic substance token never selects a branded product', () async {
      final r = await researchMedicine(
        const ['ACETAMINOPHEN', '500 mg', 'tablets', 'oral'],
        getJson: (u) async =>
            _tylenol(), // API would return Tylenol for a generic query
      );
      expect(r.identity, MedicineIdentity.notFound);
      expect(r.brand, isNull);
    });

    test('OCR corruption yields notFound', () async {
      final r = await researchMedicine(
        const ['TYLEN0L', 'TYLENOLL'],
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.notFound);
    });

    test('multiple verified medicines in one photo -> ambiguous, none shown',
        () async {
      final advil = _tylenolVariant(
          brand: 'ADVIL', strength: '200 mg', setId: 'adv');
      final r = await researchMedicine(
        const [
          'TYLENOL acetaminophen 500 mg tablets oral',
          'ADVIL ibuprofen 200 mg tablets oral',
        ],
        getJson: (u) async {
          if (u.toString().contains('ADVIL')) return advil;
          return _tylenol();
        },
      );
      expect(r.identity, MedicineIdentity.ambiguous);
      expect(r.brand, isNull);
      expect(r.note, contains('more than one medicine'));
    });

    test('food text is not medicine evidence (false positive rejection)',
        () async {
      final r = await researchMedicine(
        const ['Tohato', 'Chocobi', 'BANDAI NAMCO'],
        getJson: (u) async => <String, dynamic>{'results': const []},
      );
      expect(r.identity, MedicineIdentity.notFound);
      expect(r.brand, isNull);
    });

    test('label not whole-word-matching the token is refused', () async {
      final r = await researchMedicine(
        const ['XYZQWNonexistent'],
        getJson: (u) async => _tylenol(),
      );
      expect(r.identity, MedicineIdentity.notFound);
    });

    test('API failure stays notFound, never throws', () async {
      final r = await researchMedicine(const ['Aspirin'],
          getJson: (u) async => throw 'net down');
      expect(r.identity, MedicineIdentity.notFound);
    });
  });

  group('researchPlace', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      resetGeoCacheForTest();
    });

    test('REAL fixtures: address + landmark candidates with distances',
        () async {
      final p = await researchPlace(18.52, 73.85, getJson: (u) async {
        if (u.host == 'nominatim.openstreetmap.org') {
          return jsonDecode(liveNominatimJson) as Map<String, dynamic>;
        }
        if (u.host == 'en.wikipedia.org') {
          return jsonDecode(liveGeosearchJson) as Map<String, dynamic>;
        }
        return null;
      });
      expect(p.address, contains('Pune'));
      expect(p.fromCache, isFalse);
      expect(p.landmarks, isNotEmpty);
      expect(p.landmarks.first.$3, contains('en.wikipedia.org'));
    });

    test('second call for same point uses cache, no new geocode request',
        () async {
      var geocodeCalls = 0;
      Future<Map<String, dynamic>?> fake(Uri u) async {
        if (u.host == 'nominatim.openstreetmap.org') {
          geocodeCalls++;
          return jsonDecode(liveNominatimJson) as Map<String, dynamic>;
        }
        return jsonDecode(liveGeosearchJson) as Map<String, dynamic>;
      }

      await researchPlace(18.52, 73.85, getJson: fake);
      final p2 = await researchPlace(18.52, 73.85, getJson: fake);
      expect(geocodeCalls, 1);
      expect(p2.fromCache, isTrue);
      expect(p2.address, contains('Pune'));
    });

    test('endpoint is a runtime setting, not a compiled constant', () async {
      await PlaceConfig.setEndpoint('geocode.example.org');
      final hosts = <String>[];
      await researchPlace(10, 20, getJson: (u) async {
        hosts.add(u.host);
        return null;
      }, endpoint: PlaceConfig.endpoint);
      expect(hosts, contains('geocode.example.org'));
      await PlaceConfig.setEndpoint(PlaceConfig.defaultEndpoint);
    });

    test('failures degrade to coordinates-only, no throw', () async {
      final p = await researchPlace(1, 2, getJson: (u) async => throw 'down');
      expect(p.address, isNull);
      expect(p.landmarks, isEmpty);
    });
  });
}
