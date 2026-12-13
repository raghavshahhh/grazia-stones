import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/core/repositories/stone_repository.dart';

void main() {
  test('catalogue sizes with decimals parse to the real mm', () {
    expect(parseSpecSizeMm('1066.8 × 381 mm'), (1067, 381));
    expect(parseSpecSizeMm('609.60 × 152.40 mm'), (610, 152));
    expect(parseSpecSizeMm('152.4 × 304.8 mm'), (152, 305));
    expect(parseSpecSizeMm('490 × 195 mm'), (490, 195));
    expect(parseSpecSizeMm(null), isNull);
    expect(parseSpecSizeMm('Customisable'), isNull);
  });
}
