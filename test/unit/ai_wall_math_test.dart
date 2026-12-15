import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/features/ai_wall/ai_wall_math.dart';

void main() {
  test('client example: stone size and wall size in one message', () {
    final r = parseSizes("This is a stone of size 2.5ft by 4ft. Generate an image of a wall with this stone on it. "
        "Don't change the products measurements, etc. wall size should be 10ft by 10ft.");
    expect(r.piece, (w: 2.5 * 304.8, h: 4 * 304.8));
    expect(r.wall, (w: 3048.0, h: 3048.0));
    expect(piecesFor(r.wall!, r.piece!).total, 4 * 3); // 10/2.5 = 4 across, 10/4 -> 3 up
  });

  test('Hinglish wall only, feet by default, "me" is not metres', () {
    final r = parseSizes('20 by 20 me ek wall pe ye design lagao');
    expect(r.wall, (w: 20 * 304.8, h: 20 * 304.8));
    expect(r.piece, isNull);
    expect(parseSizes('3x2.5 m wall').wall, (w: 3000.0, h: 2500.0));
    expect(parseSizes('12x9 wall').wall, (w: 12 * 304.8, h: 9 * 304.8));
    expect(parseSizes('make it pretty').wall, isNull);
  });

  test('pieces and labels', () {
    final p = piecesFor((w: 3048, h: 3048), (w: 600, h: 150));
    expect((p.across, p.up, p.total), (6, 21, 126));
    expect(p.sqft, closeTo(100, 0.01));
    expect(sizeLabel((w: 600, h: 150)), '600 x 150 mm');
    expect(sizeLabel((w: 3048, h: 6096)), '10 x 20 ft');
  });
}
