import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:flutter_ide/main.dart';
import 'package:flutter_ide/providers/ide_provider.dart';

void main() {
  testWidgets('AuraApp builds smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => IdeProvider(),
        child: const AuraApp(),
      ),
    );
    expect(find.text('AURA AI IDE'), findsOneWidget);
  });
}
