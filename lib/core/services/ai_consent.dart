import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'storage_service.dart';

/// Thrown by an AI call when the user has not agreed to share data with the AI providers.
class AiConsentDeclined implements Exception {
  const AiConsentDeclined();
  static const message = 'AI features need your OK to send your photo or message to Google Gemini and NVIDIA.';
  @override
  String toString() => message;
}

/// One-time consent before any photo or text leaves the phone for a third-party AI service
/// (App Store guideline 5.1.2(i)). Every AI request goes through [require]: AIEndpointClient and the
/// analyze-room function call, so no feature can skip it.
class AiConsent {
  AiConsent._();

  static const _key = 'ai_data_sharing_consent_v1';

  /// The app's root navigator (router.dart uses this key), so the dialog can open from service code.
  static final navigatorKey = GlobalKey<NavigatorState>();

  /// Tests set this instead of answering a dialog.
  @visibleForTesting
  static bool? debugGranted;

  static Future<bool>? _asking;

  static bool get granted {
    if (debugGranted != null) return debugGranted!;
    try {
      return StorageService.instance.getBool(_key) ?? false;
    } catch (_) {
      return false; // storage not ready: ask again rather than assume a yes
    }
  }

  /// Withdraw consent (Settings > Privacy). The next AI request asks again.
  static Future<void> revoke() async {
    try {
      await StorageService.instance.setBool(_key, false);
    } catch (_) {}
  }

  /// Shows the dialog once and returns the answer. Concurrent callers share one dialog.
  static Future<bool> ensure() async {
    if (granted) return true;
    final ctx = navigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return false;
    return _asking ??= _ask(ctx).whenComplete(() => _asking = null);
  }

  /// For service code: throws [AiConsentDeclined] when the user says no.
  static Future<void> require() async {
    if (!await ensure()) throw const AiConsentDeclined();
  }

  static Future<bool> _ask(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const _AiConsentDialog(),
    );
    if (ok == true) {
      try {
        await StorageService.instance.setBool(_key, true);
      } catch (_) {}
    }
    return ok == true;
  }
}

class _AiConsentDialog extends StatelessWidget {
  const _AiConsentDialog();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget point(IconData icon, String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '$title\n', style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: body),
                ])),
              ),
            ],
          ),
        );
    return AlertDialog(
      title: const Text('Share with AI services?'),
      content: SingleChildScrollView(
        child: DefaultTextStyle.merge(
          style: t.bodyMedium,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                  'AI Room Studio, Aarna and wall detection run on outside AI services. Before we send anything:'),
              const SizedBox(height: 14),
              point(Icons.photo_camera_back_outlined, 'What is sent',
                  'The room photo and design you pick, and the messages you type to Aarna.'),
              point(Icons.business_outlined, 'Who receives it',
                  'Google (Gemini) creates previews and Aarna answers. NVIDIA finds the walls in a room photo.'),
              point(Icons.lightbulb_outline, 'Why',
                  'Only to make the preview or answer you asked for. Nothing is sent until you start one.'),
              point(Icons.lock_outline, 'Your choice',
                  'Everything else in the app works without AI. You can withdraw this in Settings > Privacy.'),
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () {
                  Navigator.of(context).pop(false);
                  GoRouter.maybeOf(context)?.push('/privacy');
                },
                child: const Text('Read the privacy policy'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
        FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Agree')),
      ],
    );
  }
}
