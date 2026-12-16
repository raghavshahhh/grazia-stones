import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/core/models/stone.dart';
import 'package:grazia_stones/core/providers/stone_providers.dart';
import 'package:grazia_stones/core/repositories/stone_repository.dart';

Stone _s(String id) => Stone(
    id: id, name: id, productCode: '', collection: 'C', category: 'Wall', pricePerSqFt: 0, description: '', images: const []);

class _Repo implements StoneRepository {
  _Repo(this.cached);
  final List<Stone>? cached;
  final fresh = Completer<List<Stone>>();
  int fetches = 0;
  @override
  Future<List<Stone>?> cachedStones({int limit = 20}) async => cached;
  @override
  Future<List<Stone>> getStones({int page = 1, int limit = 20, String? search, String? collectionId, String? finish,
      double? minPrice, double? maxPrice, String? sortBy, String? sortOrder}) {
    fetches++;
    return fresh.future;
  }

  @override
  Future<Stone> getStoneById(String id) => Completer<Stone>().future; // refresh never lands here

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('cached stones show at once, then the network copy replaces them', () async {
    final repo = _Repo([_s('old')]);
    final c = ProviderContainer(overrides: [stoneRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    final sub = c.listen(allStonesProvider, (_, _) {});
    expect((await c.read(allStonesProvider.future)).single.id, 'old');
    expect(repo.fetches, 1);
    repo.fresh.complete([_s('new')]);
    await Future<void>.delayed(Duration.zero);
    expect(sub.read().value!.single.id, 'new');
    // A stone page opens from the loaded catalogue without waiting.
    expect(c.read(stoneByIdProvider('new').future), completion(isA<Stone>().having((s) => s.id, 'id', 'new')));
  });

  test('no cache waits for the network', () async {
    final repo = _Repo(null);
    final c = ProviderContainer(overrides: [stoneRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    final f = c.read(allStonesProvider.future);
    repo.fresh.complete([_s('net')]);
    expect((await f).single.id, 'net');
  });
}
