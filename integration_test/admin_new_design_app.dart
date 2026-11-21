// "Admin adds a new design" end to end against the real backend (QA tool, not a unit test).
// Signs in as an admin, uploads a real stone photo as a NEW product "ZZ QA New Design (delete me)",
// makes it visible for the few seconds the check needs, opens it the way a customer would
// (catalogue search, stone page, 3D Wall, AI Studio, Live AR), then permanently deletes it and its photo.
//   flutter run -t integration_test/admin_new_design_app.dart -d <simulator> \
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
import 'package:grazia_stones/features/admin/presentation/admin_product_form.dart';
import 'package:grazia_stones/main.dart' as app;
import 'package:http/http.dart' as http;

const _email = String.fromEnvironment('QA_EMAIL');
const _password = String.fromEnvironment('QA_PASSWORD');
const _name = 'ZZ QA New Design (delete me)';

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
  if (!auth.isAdmin) {
    _log('DONE (not an admin)');
    return;
  }
  AiConsent.navigatorKey.currentState?.popUntil((r) => r.settings is Page);

  final client = SupabaseService.instance.client;
  final repo = container.read(adminProductRepositoryProvider);
  final router = container.read(appRouterProvider);
  Future<void> shot(String route, String name, {int waitMs = 6000}) async {
    router.go(route);
    await Future.delayed(Duration(milliseconds: waitMs));
    _log('SHOT $name');
    await Future.delayed(const Duration(milliseconds: 2000));
  }

  String? id;
  String? photo;
  final results = <String, bool>{};
  try {
    final stale = await client.from('stones').select('id').eq('name', _name);
    for (final r in stale) {
      await repo.permanentlyDeleteProduct(r['id'].toString());
      _log('cleaned stale ${r['id']}');
    }

    // A real stone photo, the kind of file the client will upload from a phone.
    final source = await client
        .from('stones')
        .select('thumbnail_url')
        .eq('active', true)
        .not('thumbnail_url', 'is', null)
        .limit(1)
        .single();
    final bytes = (await http.get(Uri.parse(source['thumbnail_url'] as String))).bodyBytes;
    photo = await repo.uploadProductImage(bytes, 'qa_design.jpg');
    results['upload photo'] = true;

    final collection = (await client.from('collections').select('id').eq('active', true).limit(1)).first['id'] as String;
    id = await repo.saveProductRow(ProductForm.row(
      name: _name, slug: '', code: 'ZZ-QA-ND', collectionId: collection, category: 'Wall Cladding',
      shortDescription: 'QA check, removed automatically', description: '', price: '', lengthCm: '60',
      widthCm: '15', thicknessMm: '20', coverageSqft: '', finish: 'Natural', material: 'Stone', colors: 'Grey',
      tags: 'qa', sortOrder: '9999', featured: false, active: true, images: [photo],
    ));
    results['create active'] = true;
    _log('ND create id=$id');

    // What a customer's catalogue query returns.
    final public = await client.from('stones').select('id,thumbnail_url').eq('id', id).eq('active', true);
    results['visible in catalogue'] = public.length == 1 && public.first['thumbnail_url'] == photo;

    await shot('/admin/products', 'nd_01_admin_list');
    await shot('/admin/products/edit/$id', 'nd_02_admin_edit');
    await shot('/stones/$id', 'nd_04_stone_page');
    await shot('/wall-calc?stoneId=$id', 'nd_05_3d_wall', waitMs: 9000);
    await shot('/tools?stoneId=$id', 'nd_06_ai_studio', waitMs: 8000);
    await shot('/live-ai?stoneId=$id', 'nd_07_live_ar', waitMs: 8000);
  } catch (e, st) {
    _log('ND ERROR $e ${st.toString().split('\n').take(3).join(' | ')}');
  } finally {
    router.go('/admin');
    await Future.delayed(const Duration(seconds: 2));
    if (id != null) {
      try {
        await repo.permanentlyDeleteProduct(id);
        results['delete row'] = (await client.from('stones').select('id').eq('id', id)).isEmpty;
      } catch (e) {
        _log('ND delete ERROR $e');
        results['delete row'] = false;
      }
    } else if (photo != null) {
      await repo.deleteProductImage(photo);
    }
    _log('ND RESULT $results');
    _log('DONE');
  }
}
