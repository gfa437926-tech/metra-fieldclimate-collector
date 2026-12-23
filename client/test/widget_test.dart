import 'package:fieldclimate_app/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('FieldClimate application starts with Arabic title', (tester) async {
    await tester.pumpWidget(
      const FieldClimateApp(initialApiUrl: 'http://127.0.0.1:5187'),
    );
    await tester.pump();
    expect(find.text('محطات METOS'), findsOneWidget);
  });
}
