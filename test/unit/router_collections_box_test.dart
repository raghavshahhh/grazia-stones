import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/config/router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Every box on the Collections page opened "Collection Not Found": /collections/box was missing and
  // "box" was read as a collection id by /collections/:id (client report, 16 Dec 2026).
  test('a collections box opens its own page, a series id opens the detail', () {
    SharedPreferences.setMockInitialValues({});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final config = c.read(appRouterProvider).configuration;
    expect(config.findMatch(Uri.parse('/collections/box?p=Ledge%20Series')).fullPath, '/collections/box');
    expect(config.findMatch(Uri.parse('/collections/abc-123')).fullPath, '/collections/:id');
  });
}
