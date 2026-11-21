// "Analytics records real use" end to end against the real backend (QA tool, not a unit test).
// Signs in as an admin, opens a stone, 3D Wall, AI Studio and Live AR the way a customer would,
// then checks those visits reached app_events and shows the admin Analytics screen.
//   flutter run -t integration_test/analytics_app.dart -d <simulator> \
//     --dart-define=QA_EMAIL=... --dart-define=QA_PASSWORD=...
// A host script screenshots the simulator on each "SWEEP SHOT <name>" log line.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grazia_stones/app.dart';
import 'package:grazia_stones/config/router.dart';
import 'package:grazia_stones/core/di.dart';
import 'package:grazia_stones/core/services/ai_consent.dart';
import 'package:grazia_stones/core/services/storage_service.dart';
import 'package:grazia_stones/core/services/supabase_service.dart';
import 'package:grazia_stones/main.dart' as app;

const _email = String.fromEnvironment('QA_EMAIL');
const _password = String.fromEnvironment('QA_PASSWORD');

Element? _appElement() {
  Element? hit;
  void visit(Element e) {
    if (hit != null) return;
    if (e.widget is GraziaApp) {
      hit = e;
      return;
    }
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
  return hit;
}

void _log(String s) => debugPrint('SWEEP $s');

Future<void> main() async {
  app.main();
  await Future.delayed(const Duration(seconds: 5));
  await SupabaseService.instance.ready.timeout(const Duration(seconds: 15), onTimeout: () {});
  await StorageService.instance.setHasSeenAppTour(true);
  final container = ProviderScope.containerOf(_appElement()!);
  await container.read(authRiverpodProvider.notifier).loginWithApi(_email, _password);
  await Future.delayed(const Duration(seconds: 3));
  final auth = container.read(authRiverpodProvider);
  _log('AUTH loggedIn=${auth.isLoggedIn} admin=${auth.isAdmin}');
  AiConsent.navigatorKey.currentState?.popUntil((r) => r.settings is Page);
  final client = SupabaseService.instance.client;
  final router = container.read(appRouterProvider);
  final started = DateTime.now().toUtc();
  try {
    final stone = (await client.from('stones').select('id').eq('active', true).limit(1).single())['id'] as String;
    for (final r in ['/stones/$stone', '/wall-calc?stoneId=$stone', '/tools?stoneId=$stone', '/live-ai?stoneId=$stone', '/catalogue']) {
      router.go(r);
      await Future.delayed(const Duration(seconds: 4));
    }
    await Future.delayed(const Duration(seconds: 3));
    final mine = await client.from('app_events').select('event,path,stone_id').eq('user_id', client.auth.currentUser!.id)
        .gte('created_at', started.toIso8601String());
    _log('AN events=${mine.map((e) => '${e['event']}:${e['path']}${e['stone_id'] == null ? '' : '*'}').join(' ')}');
    router.go('/admin/dashboard');
    await Future.delayed(const Duration(seconds: 4));
    _log('SHOT an_01_dashboard');
    await Future.delayed(const Duration(seconds: 2));
    router.push('/admin/analytics');
    await Future.delayed(const Duration(seconds: 6));
    _log('SHOT an_02_analytics');
    await Future.delayed(const Duration(seconds: 2));
  } catch (e, st) {
    _log('AN ERROR $e ${st.toString().split('\n').take(3).join(' | ')}');
  } finally {
    _log('DONE');
  }
}
