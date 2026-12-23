import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class FieldClimateApi {
  FieldClimateApi(this.baseUrl, {http.Client? client})
      : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    return Uri.parse('$base$path').replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> _get(String path,
      [Map<String, String>? query]) async {
    final response = await _client
        .get(_uri(path, query), headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw FieldClimateApiException(
        'استجابة الخادم غير ناجحة (${response.statusCode})',
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FieldClimateApiException('صيغة استجابة الخادم غير صالحة');
    }
    return decoded;
  }

  Future<bool> health() async {
    final data = await _get('/api/v1/health');
    return data['status'] == 'healthy';
  }

  Future<List<Station>> stations({String search = ''}) async {
    final data = await _get('/api/v1/stations', {
      'limit': '1000',
      if (search.trim().isNotEmpty) 'search': search.trim(),
    });
    final items = data['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map>()
        .map((item) => Station.fromJson(Map<String, dynamic>.from(item)))
        .where((station) => station.id.isNotEmpty)
        .toList();
  }

  Future<List<Reading>> readings(
    String stationId, {
    String group = 'hourly',
    int limit = 100,
  }) async {
    final data = await _get(
      '/api/v1/stations/${Uri.encodeComponent(stationId)}/readings',
      {'group': group, 'limit': '$limit'},
    );
    final items = data['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map>()
        .map((item) => Reading.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  /// Queue a manual synchronization without giving the client access to data tables.
  /// Returns true if a new request was queued, false if one is already active.
  Future<bool> requestSync() async {
    final response = await _client
        .post(_uri('/api/v1/sync'), headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 202) return true;
    if (response.statusCode == 409) return false;
    throw FieldClimateApiException(
      'تعذر إرسال طلب المزامنة (${response.statusCode})',
    );
  }

  Future<List<Map<String, dynamic>>> syncRequests({int limit = 10}) async {
    final data = await _get('/api/v1/sync/requests', {'limit': '$limit'});
    final items = data['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> syncRuns({int limit = 10}) async {
    final data = await _get('/api/v1/sync/runs', {'limit': '$limit'});
    final items = data['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  void close() => _client.close();
}

class FieldClimateApiException implements Exception {
  const FieldClimateApiException(this.message);
  final String message;

  @override
  String toString() => message;
}
