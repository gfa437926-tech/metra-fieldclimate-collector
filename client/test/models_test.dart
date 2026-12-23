import 'package:flutter_test/flutter_test.dart';
import 'package:fieldclimate_app/models.dart';

void main() {
  test('station model parses optional coordinates', () {
    final station = Station.fromJson({
      'stationId': 'station-1',
      'stationName': 'North Station',
      'latitude': 0,
      'longitude': 36.2,
      'altitudeM': 850,
    });

    expect(station.id, 'station-1');
    expect(station.name, 'North Station');
    expect(station.latitude, 0);
    expect(station.longitude, 36.2);
    expect(station.altitudeM, 850);
  });

  test('reading model keeps nested sensor aggregations', () {
    final reading = Reading.fromJson({
      'recordedAt': '2026-12-23T10:00:00Z',
      'group': 'hourly',
      'measurements': {
        'TA': {
          'name': 'Air temperature',
          'unit': '°C',
          'values': {'avg': 18.5, 'min': 16.0}
        }
      }
    });

    expect(reading.group, 'hourly');
    expect(reading.measurements['TA']['values']['avg'], 18.5);
  });
}
