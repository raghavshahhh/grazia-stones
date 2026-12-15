import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/core/models/collection.dart';
import 'package:grazia_stones/core/models/design_groups.dart';
import 'package:grazia_stones/core/models/stone.dart';

Stone _s(String id, String collection) => Stone.fromJson({'id': id, 'name': id, 'collection': collection});

void main() {
  test('designs line up per series inside a category, catalogue order; unknown series go to More', () {
    final stones = [_s('b1', 'Rustic Brick Series'), _s('h1', 'Hexa Series'), _s('b2', 'Colonial Brick Series'), _s('x', 'Moon Range')];
    final cultured = catalogueBooks.firstWhere((n) => n.title == 'Cultured Volume Series');
    final brick = cultured.children.firstWhere((n) => n.title == 'Brick Series');
    expect([for (final r in designRows(brick, stones)) r.title], ['Rustic Brick Series', 'Colonial Brick Series']);
    expect(designRows(cultured, stones).expand((r) => r.stones).map((s) => s.id), containsAll(['b1', 'b2', 'h1']));
    final more = catalogueRootBoxes.last;
    expect(designRows(more, stones).single.stones.single.id, 'x');
  });
}
