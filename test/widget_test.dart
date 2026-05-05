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
    expect(find.text('Import images and JSON'), findsOneWidget);
    expect(find.textContaining('visible of'), findsOneWidget);
    expect(find.text('PPStructure Image'), findsOneWidget);
    expect(find.text('PPStructure PDF'), findsOneWidget);
    expect(find.text('Import Custom'), findsOneWidget);
  });
}
