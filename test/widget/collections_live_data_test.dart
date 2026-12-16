import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:grazia_stones/core/models/collection.dart';
import 'package:grazia_stones/features/collections/presentation/collection_list_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  // The top level crashed (take(-1) on the breadcrumb) and showed nothing on phones: 1.0.20 to 1.0.22.
  testWidgets('top level shows the 7 boxes with the live catalogue', (tester) async {
    tester.view.physicalSize = const Size(1170, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final rows = (jsonDecode(File('test/fixtures/collections_live_2026-12-16.json').readAsStringSync()) as List).map((j) {
      final m = Map<String, dynamic>.from(j); m['stone_count'] = (j['stones'] as List).first['count']; return Collection.fromJson(m);
    }).toList();
    await tester.pumpWidget(ProviderScope(overrides: [collectionsProvider.overrideWith((ref) async => rows)],
        child: const MaterialApp(home: CollectionListScreen())));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    for (final t in ['Designer Choice', 'Gold Collection', 'Premium 3D Collection', 'Premium CNC Collection', 'Design Surface Collection', 'Brick Series', 'Ledge Series']) {
      expect(find.text(t), findsWidgets, reason: t);
    }
  });

  testWidgets('a box page lists its series with the live catalogue', (tester) async {
    tester.view.physicalSize = const Size(1170, 9000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final rows = (jsonDecode(File('test/fixtures/collections_live_2026-12-16.json').readAsStringSync()) as List).map((j) {
      final m = Map<String, dynamic>.from(j); m['stone_count'] = (j['stones'] as List).first['count']; return Collection.fromJson(m);
    }).toList();
    await tester.pumpWidget(ProviderScope(overrides: [collectionsProvider.overrideWith((ref) async => rows)],
        child: const MaterialApp(home: CollectionListScreen(path: ['Brick Series']))));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Rustic Brick'), findsWidgets);
    expect(find.textContaining('Lakhori Brick'), findsWidgets);
    // The box title was drawn 36 px left of a clipping edge, so its first letters were cut off.
    final title = find.text('Brick Series').first;
    final clip = find.ancestor(of: title, matching: find.byType(Stack)).first;
    expect(tester.getTopLeft(title).dx, greaterThanOrEqualTo(tester.getTopLeft(clip).dx));
  });
}
