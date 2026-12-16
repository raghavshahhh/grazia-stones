import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/features/ai_wall/wall_layout.dart';

void main() {
  test('panels vs patches, and the photo turns the piece', () {
    expect(isPanel((w: 762, h: 1219)), isTrue); // 2.5 x 4 ft
    expect(isPanel((w: 195, h: 60)), isFalse); // a brick
    expect(orientLike((w: 762, h: 1219), 1390, 1020), (w: 1219.0, h: 762.0)); // landscape photo
    expect(orientLike((w: 762, h: 1219), 800, 1200), (w: 762.0, h: 1219.0));
  });

  testWidgets('lays a 10 x 10 ft wall out at the wall shape', (tester) async {
    await tester.runAsync(() async {
      final photo = File('assets/brand/grazia-icon.png').readAsBytesSync();
      final png = await layoutWall(photo, (w: 3048, h: 3048), (w: 1219, h: 762), longSide: 600);
      final img = (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
      expect((img.width, img.height), (600, 600));
    });
  });
}
