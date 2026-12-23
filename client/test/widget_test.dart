import 'package:fieldclimate_app/screens/dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('dashboard renders without a live backend', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: DashboardScreen(
            initialApiUrl: 'http://127.0.0.1:5187',
            autoConnect: false,
          ),
        ),
      ),
    );

    expect(find.text('محطات METOS'), findsOneWidget);
    expect(find.text('غير متصل'), findsOneWidget);
  });
}
