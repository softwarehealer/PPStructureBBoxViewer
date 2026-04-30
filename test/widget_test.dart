import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ocr_bbox_viewer/main.dart';

Future<void> pumpLoadedApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(const MyApp());
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('loads OCR viewer shell and controls', (
    WidgetTester tester,
  ) async {
    await pumpLoadedApp(tester);

    expect(find.text('OCR Box Viewer'), findsOneWidget);
    expect(find.text('OCR results'), findsOneWidget);
    expect(find.textContaining('visible of'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('>= 90%'), findsOneWidget);
    expect(find.text('70-89%'), findsOneWidget);
    expect(find.text('< 70%'), findsOneWidget);
    expect(find.byIcon(Icons.center_focus_strong), findsOneWidget);
  });
}
