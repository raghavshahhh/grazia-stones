// Screenshots of the onboarding slides and the phone login screen (QA tool, not a unit test).
//   flutter run -t integration_test/onboarding_login_shots.dart -d <simulator>
// A host script screenshots the simulator on each "SWEEP SHOT <name>" log line.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grazia_stones/app.dart';
import 'package:grazia_stones/config/router.dart';
import 'package:grazia_stones/core/di.dart';
import 'package:grazia_stones/core/services/ai_consent.dart';
import 'package:grazia_stones/shared/widgets/grazia_button.dart';
import 'package:grazia_stones/main.dart' as app;

Element? _find(bool Function(Widget) test) {
  Element? hit;
  void visit(Element e) {
    if (hit != null) return;
    if (test(e.widget)) {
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
  await Future.delayed(const Duration(seconds: 6));
  AiConsent.navigatorKey.currentState?.popUntil((r) => r.settings is Page);
  final container = ProviderScope.containerOf(_find((w) => w is GraziaApp)!);
  final router = container.read(appRouterProvider);
  await container.read(authRiverpodProvider.notifier).logout();
  await Future.delayed(const Duration(seconds: 2));
  router.go('/onboarding');
  await Future.delayed(const Duration(seconds: 3));
  for (var i = 0; i < 4; i++) {
    final pv = _find((w) => w is PageView)?.widget as PageView?;
    pv?.controller?.jumpToPage(i);
    await Future.delayed(const Duration(seconds: 2));
    _log('SHOT ob_0${i + 1}');
    await Future.delayed(const Duration(seconds: 2));
  }
  router.go('/login');
  await Future.delayed(const Duration(seconds: 3));
  _log('SHOT login_01');
  await Future.delayed(const Duration(seconds: 2));
  (_find((w) => w is EditableText)?.widget as EditableText?)?.controller.text = '98765 43210';
  (_find((w) => w is GraziaButton)?.widget as GraziaButton?)?.onPressed?.call();
  await Future.delayed(const Duration(seconds: 6));
  _log('SHOT login_02_send');
  await Future.delayed(const Duration(seconds: 2));
  _log('DONE');
}
