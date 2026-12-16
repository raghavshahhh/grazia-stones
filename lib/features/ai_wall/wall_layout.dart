import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'ai_wall_math.dart';

/// Pieces this big (longest side, mm) are panels: the product photo shows one whole piece, so the app can lay
/// the wall out itself. Smaller pieces (bricks, ledgers) are photographed as a patch of many pieces; for those
/// Gemini lays the wall out from the size numbers.
const panelMinMm = 450.0;

bool isPanel(SizeMm piece) => (piece.w > piece.h ? piece.w : piece.h) >= panelMinMm;

/// Turns the piece to match the photo (a landscape photo is a landscape panel), so a 2.5 x 4 ft panel shot
/// landscape is laid landscape instead of being cropped to a strip.
SizeMm orientLike(SizeMm piece, int photoW, int photoH) {
  final photoWide = photoW >= photoH;
  final pieceWide = piece.w >= piece.h;
  return photoWide == pieceWide ? piece : (w: piece.h, h: piece.w);
}

/// The finished wall face at true scale: [wall] filled from the bottom-left with copies of [photo], each one
/// [piece] in size (photo centre-cropped to the piece's shape), a thin joint between pieces, and the last row
/// and column cut at the wall's edge the way a fitter cuts them. PNG bytes, longest side [longSide] px.
Future<Uint8List> layoutWall(Uint8List photo, SizeMm wall, SizeMm piece, {int longSide = 1536}) async {
  final codec = await ui.instantiateImageCodec(photo);
  final src = (await codec.getNextFrame()).image;
  codec.dispose();

  final scale = longSide / (wall.w > wall.h ? wall.w : wall.h); // px per mm
  final w = (wall.w * scale).round(), h = (wall.h * scale).round();
  final pw = piece.w * scale, ph = piece.h * scale;
  final joint = (3.0 * scale).clamp(1.0, 4.0); // ~3 mm joint

  // Centre crop with the piece's aspect, inside a 4% margin (product shots carry background at the edges).
  final inner = Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()).deflate((src.width < src.height ? src.width : src.height) * 0.04);
  final pa = piece.w / piece.h, sa = inner.width / inner.height;
  final crop = sa > pa
      ? Rect.fromCenter(center: inner.center, width: inner.height * pa, height: inner.height)
      : Rect.fromCenter(center: inner.center, width: inner.width, height: inner.width / pa);

  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  c.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = const Color(0xFF2B2825));
  c.clipRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  final paint = Paint()..filterQuality = FilterQuality.medium;
  for (var y = h.toDouble(); y > 0; y -= ph) {
    for (var x = 0.0; x < w; x += pw) {
      final dst = Rect.fromLTWH(x + joint / 2, y - ph + joint / 2, pw - joint, ph - joint);
      c.drawImageRect(src, crop, dst, paint);
    }
  }
  final img = await rec.endRecording().toImage(w, h);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  src.dispose();
  img.dispose();
  return png!.buffer.asUint8List();
}

/// Width and height of an encoded image without keeping it.
Future<({int w, int h})> imageSize(Uint8List bytes) async {
  final buf = await ui.ImmutableBuffer.fromUint8List(bytes);
  final desc = await ui.ImageDescriptor.encoded(buf);
  final size = (w: desc.width, h: desc.height);
  desc.dispose();
  buf.dispose();
  return size;
}
