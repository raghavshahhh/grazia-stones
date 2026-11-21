import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'storage_service.dart';
import 'supabase_service.dart';

/// First-party usage analytics for the admin Analytics screen: app opens and screens visited,
/// written to our own Supabase through `log_app_event` (supabase/migrations/20261122000000_app_events.sql).
/// Never blocks or breaks the app: every failure is swallowed.
class AppEvents {
  AppEvents._();

  // Futures, not values: the first open and first screen log at the same moment and must share one id.
  static Future<String>? _installId;
  static Future<String>? _version;
  static String? _lastPath;
  static AppLifecycleListener? _lifecycle;
  static DateTime? _pausedAt;

  /// Call once with the app router: logs the cold start, every resume after 30 min away, and each route change.
  static void attach(GoRouter router) {
    _log('app_open');
    _lifecycle ??= AppLifecycleListener(
      onHide: () => _pausedAt = DateTime.now(),
      onShow: () {
        final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
        if (away > const Duration(minutes: 30)) _log('app_open');
      },
    );
    router.routerDelegate.addListener(() {
      final cfg = router.routerDelegate.currentConfiguration;
      if (cfg.isEmpty) return;
      final last = cfg.last;
      screen(last is ImperativeRouteMatch ? last.matches.uri : cfg.uri);
    });
  }

  /// Logs a screen visit (admin pages and repeats of the same screen are skipped).
  static void screen(Uri uri) {
    final path = uri.path;
    if (path == _lastPath || path.startsWith('/admin') || path == '/') return;
    _lastPath = path;
    _log('screen', path: path, stoneId: stoneIdOf(uri));
  }

  /// The stone a screen is about: `/stones/<id>` or `?stoneId=<id>`; only real uuids.
  @visibleForTesting
  static String? stoneIdOf(Uri uri) {
    final seg = uri.pathSegments;
    final raw = (seg.length == 2 && (seg[0] == 'stones' || seg[0] == 'stone')) ? seg[1] : uri.queryParameters['stoneId'];
    return raw != null && _uuid.hasMatch(raw) ? raw : null;
  }

  static final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  static Future<void> _log(String event, {String? path, String? stoneId}) async {
    try {
      await SupabaseService.instance.ready.timeout(const Duration(seconds: 15));
      final db = SupabaseService.instance.clientOrNull;
      if (db == null) return;
      await db.rpc('log_app_event', params: {
        'p_install_id': await (_installId ??= _loadInstallId()),
        'p_event': event,
        'p_path': path,
        'p_stone_id': stoneId,
        'p_platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
        'p_app_version': await (_version ??= PackageInfo.fromPlatform().then((p) => '${p.version}+${p.buildNumber}')),
      });
    } catch (e) {
      if (kDebugMode) debugPrint('app event $event not logged: $e');
    }
  }

  static Future<String> _loadInstallId() async {
    const key = 'analytics_install_id';
    final saved = StorageService.instance.getString(key);
    if (saved != null && saved.length >= 8) return saved;
    final r = Random.secure();
    final id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    await StorageService.instance.setString(key, id);
    return id;
  }
}
