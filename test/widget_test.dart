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
  testWidgets('loads OCR workspace landing features', (
    WidgetTester tester,
  ) async {
    await pumpLoadedApp(tester);

    expect(find.text('OCR Workspace'), findsOneWidget);
    expect(find.text('PPStructure Viewer'), findsOneWidget);
    expect(find.text('Custom Viewer'), findsOneWidget);
    expect(find.text('PPStructure Processor'), findsOneWidget);
    expect(find.text('Image to PDF'), findsOneWidget);
    expect(find.text('PDF Splitter'), findsOneWidget);
    expect(find.text('Disabled'), findsWidgets);
  });
}
