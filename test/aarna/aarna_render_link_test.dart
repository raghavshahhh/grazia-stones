import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/features/aarna_ai/services/aarna_ai_service.dart';

void main() {
  test('Aarna render opens AI Studio in no-photo mode with design, size and scene', () {
    final link = AarnaAIService.renderLinkFor({
      'id': 's1',
      'wall': {'width': 10, 'height': 12.5, 'unit': 'ft'},
      'scene': 'luxury lobby',
    })!;
    final uri = Uri.parse(link);
    expect(uri.path, '/tools');
    expect(uri.queryParameters['stoneId'], 's1');
    expect(uri.queryParameters['wall'], '10x12.5ft');
    expect(uri.queryParameters['scene'], 'luxury lobby, 10 x 12.5 ft wall');
  });

  test('no render, no link; missing size falls back to 10 x 10 ft', () {
    expect(AarnaAIService.renderLinkFor(null), isNull);
    expect(Uri.parse(AarnaAIService.renderLinkFor({'id': 's1'})!).queryParameters['wall'], '10x10ft');
  });
}
