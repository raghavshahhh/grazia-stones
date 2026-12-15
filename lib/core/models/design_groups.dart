import 'collection.dart';
import 'stone.dart';

/// The Collections tab's top level: the client's PDF collections, then the older series boxes
/// (kept, nothing removed), then anything not in the catalogue yet.
final List<CatalogueNode> catalogueRootBoxes = [
  ...catalogueBooks,
  for (final g in CatalogueGroups.all) CatalogueNode.forGroup(g),
  const CatalogueNode(CatalogueGroups.more, groups: [CatalogueGroups.more]),
];

/// One series (line) of designs inside a box.
typedef DesignRow = ({String title, List<Stone> stones});

/// [stones] in [node], one row per series, in the catalogue's order (same as the Collections tab).
List<DesignRow> designRows(CatalogueNode node, List<Stone> stones) {
  final groups = node.allGroups;
  final bySeries = <String, List<Stone>>{};
  final info = <String, Collection>{};
  for (final s in stones) {
    final c = info[s.collection] ??= Collection(id: '', name: s.collection, description: '');
    if (groups.contains(c.catalogueGroup ?? CatalogueGroups.more)) (bySeries[s.collection] ??= []).add(s);
  }
  final keys = bySeries.keys.toList()
    ..sort((a, b) {
      final ca = info[a]!, cb = info[b]!;
      final g = groups.indexOf(ca.catalogueGroup ?? CatalogueGroups.more)
          .compareTo(groups.indexOf(cb.catalogueGroup ?? CatalogueGroups.more));
      return g != 0 ? g : ca.catalogueRank.compareTo(cb.catalogueRank);
    });
  return [for (final k in keys) (title: info[k]!.displayName, stones: bySeries[k]!)];
}
