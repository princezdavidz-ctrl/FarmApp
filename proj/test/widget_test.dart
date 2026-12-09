// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in the test, use the WidgetTester
// utility from flutter_test.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proj/main.dart';
import 'package:proj/shared/widgets/farm_app_mark.dart';

void main() {
  testWidgets('launches through onboarding and authentication', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyApp());

    // The Agricore mark is drawn with CustomPaint, not an Image widget or
    // assets/images/logo.png. Assert the actual branded launch component.
    expect(find.byType(FarmAppMark), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(Scaffold), findsOneWidget);
  });
}
