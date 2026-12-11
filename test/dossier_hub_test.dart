import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workbench/core/token_store.dart';
import 'package:workbench/core/username_search.dart';
import 'package:workbench/ui/dossier_hub_screen.dart';
import 'package:workbench/ui/theme.dart';

void main() {
  testWidgets('DOSSIER hub: three tabs, helper status, switches default off',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    final catalog = SiteCatalog.parse(
        File('assets/username/sites.json').readAsStringSync());
    await t.pumpWidget(MaterialApp(
      theme: hackerTheme(),
      home: DossierHubScreen(
        catalog: catalog,
        apifyStore: MemoryTokenStore(),
        helperAddress: MemoryTokenStore(),
        helperSecret: MemoryTokenStore(),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('DOSSIER'), findsWidgets);
    for (final tab in ['NAME', 'EMAIL', 'USERNAME']) {
      expect(find.text(tab), findsOneWidget);
    }
    expect(find.textContaining('Laptop helper: not set up'), findsOneWidget);
    expect(t.widget<SwitchListTile>(find.byKey(const Key('apify-switch'))).value,
        isFalse);
    await t.tap(find.text('EMAIL'));
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(find.byKey(const Key('email-paid-switch'))).value,
        isFalse);
    await t.tap(find.text('USERNAME'));
    await t.pumpAndSettle();
  });
}
