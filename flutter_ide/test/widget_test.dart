import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:flutter_ide/main.dart';
import 'package:flutter_ide/providers/ide_provider.dart';

void main() {
  testWidgets('AuraApp builds smoke test', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => IdeProvider(),
        child: const AuraApp(),
      ),
    );
    expect(find.text('Aura'), findsOneWidget);
    expect(find.text('IDE'), findsOneWidget);
    expect(find.text('TERMINAL'), findsOneWidget);
  });
}
