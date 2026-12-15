import 'package:grazia_stones/core/models/stone.dart';

/// A width x height in millimetres.
typedef SizeMm = ({double w, double h});

const _mmPer = {'mm': 1.0, 'cm': 10.0, 'm': 1000.0, 'ft': 304.8, 'in': 25.4};

String _unit(String? raw) => switch ((raw ?? '').toLowerCase()) {
      'mm' => 'mm',
      'cm' => 'cm',
      'm' || 'meter' || 'meters' || 'metre' || 'metres' => 'm',
      'in' || 'inch' || 'inches' || '"' => 'in',
      "'" => 'ft',
      _ => 'ft', // ft, feet, foot, ' or nothing: people here talk about walls in feet
    };

// A unit must end the word ("20 by 20 me" is Hinglish "in", not metres).
const _u = r'''(?:(mm|cm|meters?|metres?|m|feet|foot|ft|inch(?:es)?|in)(?![a-z])|('|"))''';
final _pair = RegExp(
  '(\\d+(?:\\.\\d+)?)\\s*$_u?\\s*(?:x|×|\\*|by)\\s*(\\d+(?:\\.\\d+)?)\\s*$_u?',
  caseSensitive: false,
);
final _tag = RegExp(r'\b(wall|deewar|diwar|stone|tile|piece|product|panel|slab)\b', caseSensitive: false);

/// Wall size and, if the user typed one ("this is a stone of size 2.5ft by 4ft"), the piece size, from free text.
/// A size counts as the wall's unless the nearest word before it names the stone/tile/piece; with one size only,
/// it is the wall.
({SizeMm? wall, SizeMm? piece}) parseSizes(String text) {
  SizeMm? wall, piece;
  for (final m in _pair.allMatches(text)) {
    final a = m[2] ?? m[3], b = m[5] ?? m[6];
    final u2 = _unit(b ?? a);
    final u1 = a == null ? u2 : _unit(a);
    final size = (w: double.parse(m[1]!) * _mmPer[u1]!, h: double.parse(m[4]!) * _mmPer[u2]!);
    if (size.w <= 0 || size.h <= 0) continue;
    final before = _tag.allMatches(text.substring(0, m.start)).lastOrNull?[1]?.toLowerCase();
    final isPiece = before != null && !{'wall', 'deewar', 'diwar'}.contains(before);
    if (isPiece) {
      piece ??= size;
    } else {
      wall ??= size;
    }
  }
  return (wall: wall, piece: piece);
}

/// The catalogue size of a design ("600 x 150 mm"), or null when the data has none.
SizeMm? pieceOf(Stone s) {
  final l = s.lengthCm, w = s.widthCm;
  return l != null && w != null && l > 0 && w > 0 ? (w: l * 10, h: w * 10) : null;
}

/// Whole pieces needed to cover the wall (cut pieces at the edges count as one), and the wall area in sq ft.
({int across, int up, int total, double sqft}) piecesFor(SizeMm wall, SizeMm piece) {
  final across = (wall.w / piece.w).ceil(), up = (wall.h / piece.h).ceil();
  return (across: across, up: up, total: across * up, sqft: wall.w * wall.h / (304.8 * 304.8));
}

/// "10 x 10 ft" (or mm for small pieces), for labels and the image prompt.
String sizeLabel(SizeMm s) {
  String n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  if (s.w < 1000 && s.h < 1000) return '${n(s.w)} x ${n(s.h)} mm';
  return '${n(s.w / 304.8)} x ${n(s.h / 304.8)} ft';
}
