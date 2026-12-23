import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api_client.dart';
import '../models.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.initialApiUrl,
    this.autoConnect = true,
  });
  final String initialApiUrl;
  final bool autoConnect;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final TextEditingController _urlController;
  late final TextEditingController _searchController;
  FieldClimateApi? _api;
  List<Station> _stations = [];
  List<Reading> _readings = [];
  List<Map<String, dynamic>> _runs = [];
  Station? _selected;
  String _group = 'hourly';
  bool _busy = false;
  bool _online = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.initialApiUrl);
    _searchController = TextEditingController();
    if (widget.autoConnect) _connect();
  }

  @override
  void dispose() {
    _api?.close();
    _urlController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Station? _stationById(String? id) {
    for (final station in _stations) {
      if (station.id == id) return station;
    }
    return null;
  }

  Future<void> _connect() async {
    final url = _urlController.text.trim().replaceFirst(RegExp(r'/+$'), '');
    if (url.isEmpty) {
      setState(() => _error = 'أدخل عنوان API المحلي');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = FieldClimateApi(url);
    try {
      final healthy = await api.health();
      if (!healthy) throw const FieldClimateApiException('الخادم غير جاهز');
      final stations = await api.stations(search: _searchController.text);
      final runs = await api.syncRuns();
      if (!mounted) {
        api.close();
        return;
      }
      _api?.close();
      setState(() {
        _api = api;
        _online = true;
        _stations = stations;
        _runs = runs;
        _selected = _stationById(_selected?.id) ??
            (stations.isEmpty ? null : stations.first);
        _busy = false;
      });
      await _loadReadings();
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString('apiBaseUrl', url);
    } catch (error) {
      api.close();
      if (!mounted) return;
      setState(() {
        _online = false;
        _busy = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _loadReadings() async {
    final api = _api;
    final station = _selected;
    if (api == null || station == null) {
      if (mounted) setState(() => _readings = []);
      return;
    }
    setState(() => _busy = true);
    try {
      final readings = await api.readings(station.id, group: _group);
      if (!mounted) return;
      setState(() {
        _readings = readings;
        _busy = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  String _date(DateTime? value) {
    if (value == null) return 'غير متوفر';
    final local = value.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('محطات METOS'),
              Text('رصد القراءات المناخية', style: TextStyle(fontSize: 12)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'إعداد الاتصال',
              onPressed: _showConnectionSettings,
              icon: const Icon(Icons.settings_ethernet),
            ),
            IconButton(
              tooltip: 'تحديث',
              onPressed: _connect,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _connect,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _connectionCard(),
              const SizedBox(height: 12),
              _summaryCards(),
              const SizedBox(height: 16),
              _stationPicker(),
              const SizedBox(height: 12),
              _readingControls(),
              const SizedBox(height: 12),
              _readingsList(),
              const SizedBox(height: 16),
              _syncHistory(),
            ],
          ),
        ),
      );

  Widget _connectionCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                _online ? Icons.cloud_done : Icons.cloud_off,
                color: _online ? Colors.green : Colors.orange,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_online ? 'متصل بقاعدة البيانات' : 'غير متصل'),
                    Text(
                      _error ?? _urlController.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (_busy)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
      );

  Widget _summaryCards() => Row(
        children: [
          Expanded(child: _metricCard('المحطات', _stations.length.toString(), Icons.sensors)),
          const SizedBox(width: 10),
          Expanded(child: _metricCard('القراءات', _readings.length.toString(), Icons.query_stats)),
          const SizedBox(width: 10),
          Expanded(child: _metricCard('المزامنات', _runs.length.toString(), Icons.sync)),
        ],
      );

  Widget _metricCard(String title, String value, IconData icon) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 6),
              Text(value, style: Theme.of(context).textTheme.titleLarge),
              Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      );

  Widget _stationPicker() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('المحطات', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'ابحث باسم المحطة أو معرفها',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    onPressed: _connect,
                    icon: const Icon(Icons.search),
                  ),
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _connect(),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _selected?.id,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'اختر المحطة',
                  border: OutlineInputBorder(),
                ),
                items: _stations
                    .map((station) => DropdownMenuItem(
                          value: station.id,
                          child: Text(station.name, overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (value) {
                  setState(() => _selected = _stationById(value));
                  _loadReadings();
                },
              ),
              if (_selected != null) ...[
                const SizedBox(height: 8),
                Text('المعرف: ${_selected!.id}', style: Theme.of(context).textTheme.bodySmall),
                Text(
                  'الإحداثيات: ${_selected!.latitude ?? '—'} ، ${_selected!.longitude ?? '—'}'
                  '  |  الارتفاع: ${_selected!.altitudeM ?? '—'} م',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      );

  Widget _readingControls() => SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'hourly', label: Text('ساعي')),
          ButtonSegment(value: 'daily', label: Text('يومي')),
        ],
        selected: {_group},
        onSelectionChanged: (value) {
          setState(() => _group = value.first);
          _loadReadings();
        },
      );

  Widget _readingsList() {
    if (_busy && _readings.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_selected == null) return const _EmptyState('لا توجد محطة محددة');
    if (_readings.isEmpty) return const _EmptyState('لا توجد قراءات محفوظة لهذه المحطة');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('القراءات ${_group == 'hourly' ? 'الساعية' : 'اليومية'}',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ..._readings.map((reading) => Card(
              child: ExpansionTile(
                title: Text(_date(reading.recordedAt)),
                subtitle: Text('${reading.measurements.length} مجموعة حساس'),
                childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                children: reading.measurements.entries
                    .map((entry) => _measurementTile(entry.key, entry.value))
                    .toList(),
              ),
            )),
      ],
    );
  }

  Widget _measurementTile(String key, dynamic value) {
    final values = value is Map ? value : const <String, dynamic>{};
    final sensorName = values['name']?.toString() ?? key;
    final unit = values['unit']?.toString() ?? '';
    final aggregations = values['values'] is Map
        ? Map<String, dynamic>.from(values['values'] as Map)
        : <String, dynamic>{};
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(sensorName),
      subtitle: Text(aggregations.entries
          .map((entry) => '${entry.key}: ${entry.value} $unit'.trim())
          .join('  •  ')),
    );
  }

  Widget _syncHistory() => Card(
        child: ExpansionTile(
          title: const Text('سجل المزامنة'),
          subtitle: Text('${_runs.length} عملية حديثة'),
          children: _runs.isEmpty
              ? [const ListTile(title: Text('لا يوجد سجل مزامنة بعد'))]
              : _runs.map((run) {
                  final status = run['status']?.toString() ?? 'unknown';
                  return ListTile(
                    leading: Icon(
                      status == 'succeeded' ? Icons.check_circle : Icons.info,
                      color: status == 'succeeded' ? Colors.green : Colors.orange,
                    ),
                    title: Text(status),
                    subtitle: Text(
                      'المحطات: ${run['stationsSeen']} | القراءات: ${run['readingsUpserted']}',
                    ),
                  );
                }).toList(),
        ),
      );

  Future<void> _showConnectionSettings() async {
    final controller = TextEditingController(text: _urlController.text);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('عنوان API المحلي'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            hintText: 'http://localhost:5187',
            helperText: 'على الهاتف يلزم تحويل منفذ USB من المثبّت؛ لا تستخدم اتصال LAN قبل تفعيل المصادقة.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('حفظ واتصال'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.isEmpty) return;
    _urlController.text = value;
    await _connect();
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text(message)),
        ),
      );
}
