import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Read-only station browser backed by the standalone local FieldClimate API.
class StationsScreen extends StatefulWidget {
  const StationsScreen({super.key, required this.apiBaseUrl});
  final String apiBaseUrl;

  @override
  State<StationsScreen> createState() => _StationsScreenState();
}

class _StationsScreenState extends State<StationsScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _stations = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    loadStations();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> loadStations() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final base = widget.apiBaseUrl.replaceFirst(RegExp(r'/+$'), '');
      final uri = Uri.parse('$base/api/v1/stations').replace(queryParameters: {
        'limit': '1000',
        if (_search.text.trim().isNotEmpty) 'search': _search.text.trim(),
      });
      final response = await http.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw Exception('تعذر تحميل المحطات (${response.statusCode})');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final items = (decoded['items'] as List? ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      if (!mounted) return;
      setState(() {
        _stations = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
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
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: _search,
                  onSubmitted: (_) => loadStations(),
                  decoration: InputDecoration(
                    hintText: 'ابحث باسم المحطة أو معرفها',
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      onPressed: loadStations,
                      icon: const Icon(Icons.search),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(child: Text(_error!, textAlign: TextAlign.center))
                        : _stations.isEmpty
                            ? const Center(child: Text('لا توجد محطات محفوظة'))
                            : RefreshIndicator(
                                onRefresh: loadStations,
                                child: ListView.separated(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: _stations.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                                  itemBuilder: (context, index) {
                                    final station = _stations[index];
                                    final id = station['stationId']?.toString() ?? '';
                                    return Card(
                                      child: ListTile(
                                        leading: const Icon(Icons.sensors),
                                        title: Text(station['stationName']?.toString() ?? id),
                                        subtitle: Text(
                                          '$id\n'
                                          'الإحداثيات: ${station['latitude'] ?? '—'} ، '
                                          '${station['longitude'] ?? '—'}',
                                        ),
                                        isThreeLine: true,
                                      ),
                                    );
                                  },
                                ),
                              ),
              ),
            ],
          ),
        ),
      );
}
