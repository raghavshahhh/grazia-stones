import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/stone.dart';
import '../models/collection.dart';
import '../models/dealer.dart';
import '../repositories/stone_repository.dart';
import '../repositories/dealer_repository.dart';

/// Provides a single StoneRepository instance.
final stoneRepositoryProvider = Provider<StoneRepository>((_) => StoneRepository());
final dealerRepositoryProvider = Provider<DealerRepository>((_) => DealerRepository());

/// Serves [cached] at once when there is one and swaps in the network copy when it lands;
/// with no cache it waits for the network. Opening a screen no longer waits on Supabase.
Future<T> _cacheFirst<T>(FutureProviderRef<T> ref, T? cached, Future<T> Function() fetch) async {
  if (cached == null) return fetch();
  var disposed = false;
  ref.onDispose(() => disposed = true);
  fetch().then((fresh) {
    if (!disposed) ref.state = AsyncData(fresh);
  }).catchError((Object e) => debugPrint('[stones] refresh failed, keeping cached copy: $e'));
  return cached;
}

/// Whole active catalogue (321 on 1 Dec 2026): collection screens filter this list, so a cap
/// below the catalogue size silently empties collections. 1000 = PostgREST max-rows.
const _catalogueLimit = 1000;

/// All active stones: cached copy first, then Supabase.
final allStonesProvider = FutureProvider<List<Stone>>((ref) async {
  final repo = ref.watch(stoneRepositoryProvider);
  return _cacheFirst(ref, await repo.cachedStones(limit: _catalogueLimit), () => repo.getStones(limit: _catalogueLimit));
});

/// All active collections: cached copy first, then Supabase.
final allCollectionsProvider = FutureProvider<List<Collection>>((ref) async {
  final repo = ref.watch(stoneRepositoryProvider);
  return _cacheFirst(ref, await repo.cachedCollections(), repo.getCollections);
});

/// Fetches all active dealers.
final allDealersProvider = FutureProvider<List<Dealer>>((ref) async {
  final repo = ref.watch(dealerRepositoryProvider);
  return repo.getDealers();
});

/// Fetches a single stone by ID.
/// Opens instantly from the already-loaded catalogue row (same select), then refreshes.
final stoneByIdProvider = FutureProvider.family<Stone?, String>((ref, id) async {
  final repo = ref.watch(stoneRepositoryProvider);
  final listed = ref.read(allStonesProvider).valueOrNull?.where((s) => s.id == id).firstOrNull;
  return _cacheFirst<Stone?>(ref, listed, () => repo.getStoneById(id));
});
