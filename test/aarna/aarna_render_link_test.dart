import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/features/aarna_ai/services/aarna_ai_service.dart';

void main() {
  test('Aarna render opens the AI Wall Visualizer with the design and the wall typed in', () {
    final link = AarnaAIService.renderLinkFor({
      'id': 's1',
      'wall': {'width': 10, 'height': 12.5, 'unit': 'ft'},
      'scene': 'luxury lobby',
    })!;
    final uri = Uri.parse(link);
    expect(uri.path, '/measure/tile-visualizer');
    expect(uri.queryParameters['stoneId'], 's1');
    expect(uri.queryParameters['prompt'], '10 by 12.5 ft luxury lobby');
  });

  test('no render, no link; missing size falls back to 10 x 10 ft', () {
    expect(AarnaAIService.renderLinkFor(null), isNull);
    expect(Uri.parse(AarnaAIService.renderLinkFor({'id': 's1'})!).queryParameters['prompt'], '10 by 10 ft feature wall');
  });
}
