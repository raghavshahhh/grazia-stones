import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/features/auth/presentation/login_screen.dart';

void main() {
  test('accepts Indian mobiles with or without +91 / 0, rejects the rest', () {
    for (final ok in ['9876543210', '+91 98765 43210', '09876543210', '919876543210']) {
      expect(validateIndianMobile(ok), isNull, reason: ok);
    }
    for (final bad in ['', '12345', '5876543210', '98765432101', 'abcdefghij']) {
      expect(validateIndianMobile(bad), isNotNull, reason: bad);
    }
  });
}
