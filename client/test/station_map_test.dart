import 'package:fieldclimate_app/models.dart';
import 'package:fieldclimate_app/widgets/station_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('station map explains missing coordinates without requesting map tiles',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StationMap(
            stations: const [
              Station(id: 's-1', name: 'Station One'),
              Station(id: 's-2', name: 'Station Two', latitude: 91, longitude: 20),
            ],
            selectedStationId: 's-1',
            onStationSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('خريطة المحطات'), findsOneWidget);
    expect(find.text('لا توجد إحداثيات صحيحة للمحطات المحفوظة حتى الآن.'), findsOneWidget);
    expect(find.byType(FlutterMap), findsNothing);
  });
}
