import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/features/ai_wall/ai_wall_visualizer_screen.dart';

void main() {
  testWidgets('empty state offers examples; sending without a design asks for one', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: AiWallVisualizerScreen())));
    await tester.pump();
    expect(find.text('AI Wall Visualizer'), findsOneWidget);
    expect(find.text('Choose a design'), findsOneWidget);

    await tester.tap(find.text('20 by 20 ft wall in a hotel lobby'));
    await tester.pump();
    expect(find.widgetWithText(TextField, '20 by 20 ft wall in a hotel lobby'), findsOneWidget);

    await tester.tap(find.byTooltip('Create image'));
    await tester.pump();
    expect(find.text('Choose a design or upload a photo first.'), findsOneWidget);
  });
}
