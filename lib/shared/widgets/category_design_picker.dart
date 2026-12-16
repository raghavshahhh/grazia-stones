import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:grazia_stones/core/models/collection.dart';
import 'package:grazia_stones/core/models/design_groups.dart';
import 'package:grazia_stones/core/models/stone.dart';
import 'package:grazia_stones/shared/widgets/smart_stone_image.dart';

/// Pick a design category-wise (client, Kanpur Dec 2026): first only the categories (the Collections
/// tab's boxes), tap one to see its designs as a grid under each series title. Not scrollable itself:
/// put it in the sheet's scroll view.
class CategoryDesignPicker extends StatefulWidget {
  final List<Stone> stones;
  final String? selectedId;
  final ValueChanged<Stone> onPick;
  final Color text;
  final Color subtext;
  final Color tile;
  final Color accent;
  /// Design id being loaded after a tap (shows a spinner on it).
  final String? loadingId;

  const CategoryDesignPicker({
    super.key,
    required this.stones,
    required this.onPick,
    this.selectedId,
    this.loadingId,
    this.text = Colors.white,
    this.subtext = Colors.white70,
    this.tile = Colors.white10,
    this.accent = const Color(0xFFD4AF37),
  });

  @override
  State<CategoryDesignPicker> createState() => _CategoryDesignPickerState();
}

class _CategoryDesignPickerState extends State<CategoryDesignPicker> {
  final List<CatalogueNode> _path = [];

  List<Stone> _in(CatalogueNode n) => [for (final r in designRows(n, widget.stones)) ...r.stones];

  @override
  Widget build(BuildContext context) {
    final level = _path.isEmpty ? catalogueRootBoxes : _path.last.children;
    final showDesigns = _path.isNotEmpty && _path.last.children.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_path.isNotEmpty)
          InkWell(
            onTap: () => setState(_path.removeLast),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.arrow_back_ios_new_rounded, size: 14, color: widget.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      ['Categories', for (final n in _path) n.title].join('  ›  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: widget.text, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (showDesigns)
          for (final row in designRows(_path.last, widget.stones)) _row(row)
        else
          for (final n in level)
            if (_in(n).isNotEmpty) _category(n),
      ],
    );
  }

  Widget _category(CatalogueNode n) {
    final designs = _in(n);
    final first = designs.first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: widget.tile,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _path.add(n));
          },
          child: SizedBox(
            height: 72,
            child: Row(
              children: [
                SizedBox(
                  width: 96,
                  height: 72,
                  child: SmartStoneImage(
                    imageUrl: first.images.isNotEmpty ? first.images.first : first.imageUrl,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: widget.text, fontSize: 14, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        n.children.isNotEmpty
                            ? '${n.children.length} sections • ${designs.length} designs'
                            : '${designs.length} designs',
                        style: TextStyle(color: widget.subtext, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: widget.subtext),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(DesignRow row) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(row.title, style: TextStyle(color: widget.text, fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          // A grid that grows down (client, 16 Dec 2026): scroll the sheet, no sideways swiping.
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            mainAxisSpacing: 12,
            crossAxisSpacing: 10,
            childAspectRatio: 0.72,
            children: [for (final st in row.stones) _design(st)],
          ),
        ],
      ),
    );
  }

  Widget _design(Stone s) {
    final on = s.id == widget.selectedId;
    final loading = s.id == widget.loadingId;
    return GestureDetector(
      onTap: loading ? null : () => widget.onPick(s),
      child: SizedBox(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: on || loading ? widget.accent : Colors.transparent, width: 2.5),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      SmartStoneImage(imageUrl: s.images.isNotEmpty ? s.images.first : s.imageUrl, fit: BoxFit.cover),
                      if (loading)
                        ColoredBox(
                          color: Colors.black54,
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: widget.accent),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(s.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: widget.text, fontSize: 11, fontWeight: FontWeight.w600, height: 1.2)),
          ],
        ),
      ),
    );
  }
}
