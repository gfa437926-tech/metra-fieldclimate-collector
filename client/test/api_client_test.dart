import 'package:fieldclimate_app/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {

  test('sync request status exposes only safe fields', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/sync/requests');
      expect(request.url.queryParameters['limit'], '5');
      return http.Response(
        '{"items":[{"id":"request-1","status":"queued","requestedAt":"2026-12-23T12:00:00Z","startedAt":null,"finishedAt":null,"syncRunId":null}]}',
        200,
      );
    });
    final api = FieldClimateApi('http://127.0.0.1:5187', client: client);

    final requests = await api.syncRequests(limit: 5);
    expect(requests, hasLength(1));
    expect(requests.single['status'], 'queued');
    expect(requests.single.containsKey('errorSummary'), isFalse);
    api.close();
  });

  test('manual sync returns true when a new request is queued', () async {
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/sync');
      return http.Response('{"status":"queued"}', 202);
    });
    final api = FieldClimateApi('http://127.0.0.1:5187', client: client);

    expect(await api.requestSync(), isTrue);
    api.close();
  });

  test('manual sync returns false when another request is active', () async {
    final client = MockClient((request) async =>
        http.Response('{"status":"already_queued"}', 409));
    final api = FieldClimateApi('http://127.0.0.1:5187', client: client);

    expect(await api.requestSync(), isFalse);
    api.close();
  });

  test('manual sync reports unexpected API failures', () async {
    final client = MockClient((request) async => http.Response('server error', 500));
    final api = FieldClimateApi('http://127.0.0.1:5187', client: client);

    await expectLater(api.requestSync(), throwsA(isA<FieldClimateApiException>()));
    api.close();
  });
}
