import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:grazia_stones/core/services/app_events.dart';
import 'package:grazia_stones/features/admin/presentation/admin_analytics_screen.dart';

const _id = '3f2b8c1e-1d2a-4b5c-9d8e-7f6a5b4c3d2e';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  test('stone id comes from /stones/<id> or ?stoneId=, only when it is a uuid', () {
    expect(AppEvents.stoneIdOf(Uri.parse('/stones/$_id')), _id);
    expect(AppEvents.stoneIdOf(Uri.parse('/wall-calc?stoneId=$_id')), _id);
    expect(AppEvents.stoneIdOf(Uri.parse('/tools?stoneId=not-a-uuid')), isNull);
    expect(AppEvents.stoneIdOf(Uri.parse('/catalogue')), isNull);
  });

  testWidgets('shows totals, feature use and each person', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 4000); // a narrow phone
    addTearDown(tester.view.reset);
    Future<Map<String, dynamic>> fake(DateTime? _) async => {
          'totals': {'devices': 12, 'signed_in': 5, 'opens': 40, 'signups': 3, 'quotes': 2, 'samples': 1, 'renders': 7},
          'features': [
            {'feature': 'wall_3d', 'uses': 9, 'people': 4},
            {'feature': 'live_ar', 'uses': 3, 'people': 2},
          ],
          'daily': [
            {'day': '2026-11-22', 'people': 6, 'opens': 10},
          ],
          'platforms': [
            {'platform': 'ios', 'devices': 8},
          ],
          'top_stones': [
            {'stone_id': _id, 'name': 'Ivory Ledge', 'views': 15, 'people': 6},
          ],
          'users': [
            {'user_id': _id, 'email': 'a@b.com', 'full_name': 'Asha', 'opens': 4, 'screens': 20, 'wall_3d': 2, 'live_ar': 1,
             'last_seen': DateTime.now().toIso8601String()},
            {'user_id': null, 'platform': 'android', 'opens': 1, 'screens': 3},
          ],
        };
    await tester.pumpWidget(ProviderScope(child: MaterialApp(home: AdminAnalyticsScreen(load: fake))));
    await tester.pumpAndSettle();

    expect(find.text('12'), findsOneWidget);
    expect(find.text('3D Wall'), findsOneWidget);
    expect(find.text('9 · 4 people'), findsOneWidget);
    expect(find.text('iPhone'), findsOneWidget);
    expect(find.text('Ivory Ledge'), findsOneWidget);
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('2 3D Wall · 1 Live AR'), findsOneWidget);
    expect(find.text('Signed-out Android device'), findsOneWidget);
  });
}
