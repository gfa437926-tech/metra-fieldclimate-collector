import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Read-only FieldClimate station readings screen.
/// OAuth and database credentials are never sent to this client.
class FieldClimateScreen extends StatefulWidget {
  const FieldClimateScreen({super.key, required this.apiBaseUrl});
  final String apiBaseUrl;

  @override
  State<FieldClimateScreen> createState() => _FieldClimateScreenState();
}

class _FieldClimateScreenState extends State<FieldClimateScreen> {
  List<Map<String, dynamic>> _stations = [];
  List<Map<String, dynamic>> _readings = [];
  String? _selectedStation;
  String _group = 'hourly';
  bool _loading = true;
  String? _error;

  String get _base => widget.apiBaseUrl.replaceFirst(RegExp(r'/+$'), '');

  @override
  void initState() {
    super.initState();
    loadStations();
  }

  Future<Map<String, dynamic>> _get(Uri uri) async {
    final response = await http
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('استجابة الخادم غير ناجحة: ${response.statusCode}');
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<void> loadStations() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _get(Uri.parse('$_base/api/v1/stations?limit=1000'));
      final items = (data['items'] as List? ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      if (!mounted) return;
      setState(() {
        _stations = items;
        _selectedStation ??= items.isEmpty ? null : items.first['stationId']?.toString();
        _loading = false;
      });
      await loadReadings();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> loadReadings() async {
    final station = _selectedStation;
    if (station == null) return;
    try {
      final uri = Uri.parse(
        '$_base/api/v1/stations/${Uri.encodeComponent(station)}/readings',
      ).replace(queryParameters: {'group': _group, 'limit': '250'});
      final data = await _get(uri);
      final items = (data['items'] as List? ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      if (!mounted) return;
      setState(() => _readings = items);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('محطات FieldClimate'),
            actions: [
              IconButton(onPressed: loadStations, icon: const Icon(Icons.refresh)),
            ],
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null && _stations.isEmpty
                  ? Center(child: Text(_error!, textAlign: TextAlign.center))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: _selectedStation,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'اختر المحطة',
                            border: OutlineInputBorder(),
                          ),
                          items: _stations.map((station) {
                            final id = station['stationId'].toString();
                            final name = station['stationName']?.toString() ?? id;
                            return DropdownMenuItem(value: id, child: Text(name));
                          }).toList(),
                          onChanged: (value) {
                            setState(() => _selectedStation = value);
                            loadReadings();
                          },
                        ),
                        const SizedBox(height: 12),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'hourly', label: Text('ساعي')),
                            ButtonSegment(value: 'daily', label: Text('يومي')),
                          ],
                          selected: {_group},
                          onSelectionChanged: (value) {
                            setState(() => _group = value.first);
                            loadReadings();
                          },
                        ),
                        const SizedBox(height: 12),
                        if (_error != null)
                          Text(_error!, style: const TextStyle(color: Colors.red)),
                        if (_readings.isEmpty)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text('لا توجد قراءات لهذه المحطة'),
                            ),
                          )
                        else
                          ..._readings.map((reading) => Card(
                                child: ExpansionTile(
                                  title: Text(reading['recordedAt']?.toString() ?? ''),
                                  subtitle: Text(reading['group']?.toString() ?? ''),
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: SelectableText(
                                        const JsonEncoder.withIndent('  ')
                                            .convert(reading['measurements'] ?? {}),
                                      ),
                                    ),
                                  ],
                                ),
                              )),
                      ],
                    ),
        ),
      );
}
