import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/core/models/collection.dart';

Collection _c(String name) => Collection(id: name, name: name, description: '');

void main() {
  test('all visible live collections map to the client catalogue', () {
    const live = [
      'Grande Ledge Series', 'Country Ledge Series', 'Mountain Ledge Series',
      'Opus Ledge Series', 'Classic Ledge Series', 'Vantage Series',
      'Rockface Linear Series', 'Castle Ledge Series', 'Cuarzo Series',
      'Venetian Series', 'Andorra Series', 'Rustic Brick Series',
      'European Stack Series', 'Tarnished Brick Series', 'Florentine Series',
      'Veines Series', 'Foliage Series', 'Travertine Series', 'Hexa Series',
      'Sleepwood Series', 'Milano Series', 'Sierra Series', 'Alpine Series',
      'Fossile Rock Series', 'Tevoli Series',
      'Colonial Brick Series', 'Lakhori Brick Series', 'Flora Series',
      'Vine Series', 'Modena Series', 'Cave Series', 'Egyptian Series',
      'Weave Series', 'Premium Surface Collection', 'Exclusive Collection',
    ];
    for (final n in live) {
      expect(_c(n).catalogueGroup, isNotNull, reason: n);
    }
    // each live collection gets a distinct rank (no accidental key clash)
    expect(live.map((n) => _c(n).catalogueRank).toSet().length, live.length);
  });

  test('client lists one Rockface: Linear is shown, plain is hidden', () {
    expect(_c('Rockface Series').isCatalogueDuplicate, isTrue);
    expect(_c('Rockface Linear Series').isCatalogueDuplicate, isFalse);
    expect(_c('Rockface Linear Series').displayName, 'Rockface Linear Series');
    expect(_c('Rockface Linear Series').catalogueGroup, CatalogueGroups.ledge);
  });

  test('titles follow the client handwriting', () {
    expect(_c('Venetian Series').displayName, 'Venecia Ledge Series');
    expect(_c('Travertine Series').displayName, 'Travertino Series');
    expect(_c('Sleepwood Series').displayName, 'Sleeper Wood Series');
    expect(_c('Tevoli Series').displayName, 'Tivoli Series');
    expect(_c('Exclusive Collection').displayName, 'Designers Choice Collection');
    expect(_c('Premium Surface Collection').displayName, 'Premium 3D Cultured Collection');
    expect(_c('Grazia Gold Collection').catalogueGroup, CatalogueGroups.graziaGold);
    expect(_c('Designer Signature Collection').catalogueGroup, CatalogueGroups.designerSignature);
    expect(_c('Premium Surface Collection').catalogueGroup, CatalogueGroups.premium3d);
    expect(_c('Vantage Series').catalogueGroup, CatalogueGroups.ledge);
    expect(_c('Flora Series').catalogueGroup, CatalogueGroups.premiumCnc);
  });

  test('unknown collections keep their name and sort last', () {
    final c = _c('Brand New Series');
    expect(c.displayName, 'Brand New Series');
    expect(c.catalogueGroup, isNull);
  });

  test('collections page boxes use the client titles, in the client order', () {
    expect(CatalogueGroups.all.map(CatalogueGroups.boxTitle).toList(), [
      'Grazia Gold Collection',
      'Exclusive Patina Collection',
      'Premium CNC Collection',
      'Premium 3D Surface Collection',
      'Design Surface Collection',
      'Brick Series',
      'Ledge Series',
      'Designer Signature Collection',
    ]);
  });

  test('PDF collections sit on top, in the order sent, and cover every live collection', () {
    expect(catalogueBooks.map((b) => b.title).toList(), [
      'Designers Choice Collection',
      'Grazia Gold Collection',
      'Premium 3D Cultured Collection',
      'Designer Signature Collection',
      'Cultured Volume Series',
    ]);
    final all = [
      for (final n in ['Exclusive Collection', 'Grazia Gold Collection', 'Premium Surface Collection',
          'Designer Signature Collection', 'Grande Ledge Series', 'Veines Series', 'Rustic Brick Series', 'Flora Series'])
        _c(n),
    ];
    final covered = {for (final b in catalogueBooks) ...b.members(all).map((c) => c.name)};
    expect(covered, all.map((c) => c.name).toSet());
    // Cultured Volume: Stone Series holds ledge + design-surface series, sections in index-page order
    final cultured = catalogueBooks.last;
    expect(cultured.children.map((c) => c.title), ['Stone Series', 'Brick Series', 'Designer Stones']);
    expect(cultured.children.first.members(all).map((c) => c.name), ['Grande Ledge Series', 'Veines Series']);
    // each single-design-set book opens exactly one collection
    expect(catalogueBooks.first.members(all).single.name, 'Exclusive Collection');
  });

  test('a collection added from admin, not in the PDFs, shows under More Collections', () {
    final all = [_c('Grazia Gold'), _c('Marble Moonlight Range')];
    const more = CatalogueNode(CatalogueGroups.more, groups: [CatalogueGroups.more]);
    expect(more.members(all).map((c) => c.name), ['Marble Moonlight Range']);
    expect(catalogueBooks[1].members(all).map((c) => c.name), ['Grazia Gold']);
  });
}
