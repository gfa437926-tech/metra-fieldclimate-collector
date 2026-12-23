import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api_client.dart';
import '../models.dart';
import '../widgets/station_map.dart';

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
  List<Map<String, dynamic>> _requests = [];
  Timer? _statusTimer;
  Station? _selected;
  String _group = 'hourly';
  String? _selectedSensorKey;
  bool _busy = false;
  bool _requestingSync = false;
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
    _statusTimer?.cancel();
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
      final requests = await api.syncRequests();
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
        _requests = requests;
        _selected = _stationById(_selected?.id) ??
            (stations.isEmpty ? null : stations.first);
        _busy = false;
      });
      _statusTimer?.cancel();
      _statusTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _refreshActivity(),
      );
      await _loadReadings();
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString('apiBaseUrl', url);
    } catch (error) {
      api.close();
      _statusTimer?.cancel();
      _statusTimer = null;
      if (!mounted) return;
      setState(() {
        _online = false;
        _busy = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _refreshActivity() async {
    final api = _api;
    if (api == null || !_online || !mounted) return;
    try {
      final values = await Future.wait([
        api.syncRequests(),
        api.syncRuns(),
      ]);
      if (!mounted || !identical(_api, api)) return;
      setState(() {
        _requests = values[0];
        _runs = values[1];
      });
    } catch (_) {
      // Keep the last visible status; the regular connection refresh reports errors.
    }
  }

  Future<void> _requestSync() async {
    final api = _api;
    if (api == null || !_online) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اتصل بالخادم المحلي أولاً.')),
      );
      return;
    }

    setState(() => _requestingSync = true);
    try {
      final queued = await api.requestSync();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            queued
                ? 'تم إرسال طلب المزامنة. سيبدأ العامل تنفيذه خلال لحظات.'
                : 'يوجد طلب مزامنة قيد الانتظار أو التنفيذ بالفعل.',
          ),
        ),
      );
      await _refreshActivity();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر إرسال طلب المزامنة: $error')),
      );
    } finally {
      if (mounted) setState(() => _requestingSync = false);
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
        final labels = _sensorLabels(readings);
        if (_selectedSensorKey == null || !labels.containsKey(_selectedSensorKey)) {
          _selectedSensorKey = labels.isEmpty ? null : labels.keys.first;
        }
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
              tooltip: 'مزامنة الآن',
              onPressed: _requestingSync ? null : _requestSync,
              icon: _requestingSync
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync),
            ),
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
              StationMap(
                stations: _stations,
                selectedStationId: _selected?.id,
                onStationSelected: (stationId) {
                  setState(() => _selected = _stationById(stationId));
                  _loadReadings();
                },
              ),
              const SizedBox(height: 12),
              _readingControls(),
              const SizedBox(height: 12),
              _chartSection(),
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

  Map<String, String> _sensorLabels([List<Reading>? source]) {
    final result = <String, String>{};
    for (final reading in source ?? _readings) {
      for (final entry in sensorMeasurements(reading).entries) {
        final metadata = entry.value is Map
            ? Map<String, dynamic>.from(entry.value as Map)
            : <String, dynamic>{};
        result[entry.key] = metadata['name']?.toString() ?? entry.key;
      }
    }
    final entries = result.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return Map<String, String>.fromEntries(entries);
  }

  double? _numericValue(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  Widget _chartSection() {
    final sensors = _sensorLabels();
    if (sensors.isEmpty) return const SizedBox.shrink();

    final sensorKey = sensors.containsKey(_selectedSensorKey)
        ? _selectedSensorKey!
        : sensors.keys.first;

    final points = <_ObservationPoint>[];
    String unit = '';
    for (final reading in _readings) {
      final raw = sensorMeasurements(reading)[sensorKey];
      if (raw is! Map) continue;
      final metadata = Map<String, dynamic>.from(raw);
      unit = metadata['unit']?.toString() ?? unit;
      final values = metadata['values'] is Map
          ? Map<String, dynamic>.from(metadata['values'] as Map)
          : <String, dynamic>{};
      final value = _numericValue(
        values['avg'] ??
            values['last'] ??
            values['sum'] ??
            values['result'] ??
            values['value'],
      );
      if (value != null) {
        points.add(_ObservationPoint(reading.recordedAt, value));
      }
    }
    points.sort((a, b) => a.time.compareTo(b.time));

    if (points.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('المخطط الزمني', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: sensorKey,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'الحساس',
                  border: OutlineInputBorder(),
                ),
                items: sensors.entries
                    .map((entry) => DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value, overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (value) => setState(() => _selectedSensorKey = value),
              ),
              const SizedBox(height: 10),
              const Text('لا توجد قيم رقمية قابلة للرسم لهذا الحساس في الفترة المحددة.'),
            ],
          ),
        ),
      );
    }

    final values = points.map((point) => point.value).toList();
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final color = Theme.of(context).colorScheme.primary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('المخطط الزمني للقياسات', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: sensorKey,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'الحساس',
                border: OutlineInputBorder(),
              ),
              items: sensors.entries
                  .map((entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (value) => setState(() => _selectedSensorKey = value),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('الأدنى: ${minValue.toStringAsFixed(2)} $unit',
                    style: Theme.of(context).textTheme.bodySmall),
                Text('الأعلى: ${maxValue.toStringAsFixed(2)} $unit',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 190,
              width: double.infinity,
              child: CustomPaint(
                painter: _ObservationChartPainter(
                  values: values,
                  lineColor: color,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_date(points.first.time), style: Theme.of(context).textTheme.bodySmall),
                Text(_date(points.last.time), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'عدد النقاط المعروضة: ${points.length} — القيم من القراءات ${_group == 'hourly' ? 'الساعية' : 'اليومية'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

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
        ..._readings.map((reading) {
          final sensors = sensorMeasurements(reading);
          return Card(
            child: ExpansionTile(
              title: Text(_date(reading.recordedAt)),
              subtitle: Text('${sensors.length} حساسات'),
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              children: sensors.entries
                  .map((entry) => _measurementTile(entry.key, entry.value))
                  .toList(),
            ),
          );
        }),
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

  String _requestStatusLabel(String status) => switch (status) {
        'queued' => 'بانتظار التنفيذ',
        'processing' => 'قيد التنفيذ',
        'succeeded' => 'اكتملت',
        'partial' => 'اكتملت جزئياً',
        'failed' => 'فشلت',
        _ => status,
      };

  Widget _syncHistory() => Card(
        child: ExpansionTile(
          title: const Text('سجل المزامنة'),
          subtitle: Text('${_requests.length} طلبات حديثة · ${_runs.length} عمليات'),
          children: [
            if (_requests.isEmpty)
              const ListTile(title: Text('لا توجد طلبات يدوية بعد'))
            else
              ..._requests.map((request) {
                final status = request['status']?.toString() ?? 'unknown';
                final requestedAt = DateTime.tryParse(
                  request['requestedAt']?.toString() ?? '',
                );
                final icon = switch (status) {
                  'queued' => Icons.schedule,
                  'processing' => Icons.sync,
                  'succeeded' => Icons.check_circle,
                  'partial' => Icons.warning_amber,
                  'failed' => Icons.error_outline,
                  _ => Icons.info_outline,
                };
                final color = switch (status) {
                  'succeeded' => Colors.green,
                  'failed' => Colors.red,
                  'partial' => Colors.orange,
                  _ => Theme.of(context).colorScheme.primary,
                };
                return ListTile(
                  leading: Icon(icon, color: color),
                  title: Text(_requestStatusLabel(status)),
                  subtitle: Text('طلب يدوي · ${_date(requestedAt)}'),
                  dense: true,
                );
              }),
            const Divider(height: 1),
            if (_runs.isEmpty)
              const ListTile(title: Text('لا يوجد سجل تنفيذ بعد'))
            else
              ..._runs.map((run) {
                final status = run['status']?.toString() ?? 'unknown';
                return ListTile(
                  leading: Icon(
                    status == 'succeeded' ? Icons.check_circle : Icons.info,
                    color: status == 'succeeded' ? Colors.green : Colors.orange,
                  ),
                  title: Text(_requestStatusLabel(status)),
                  subtitle: Text(
                    'المحطات: ${run['stationsSeen']} | القراءات: ${run['readingsUpserted']}',
                  ),
                  dense: true,
                );
              }),
          ],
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


class _ObservationPoint {
  const _ObservationPoint(this.time, this.value);

  final DateTime time;
  final double value;
}

class _ObservationChartPainter extends CustomPainter {
  const _ObservationChartPainter({
    required this.values,
    required this.lineColor,
  });

  final List<double> values;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.width < 40 || size.height < 40) return;

    const left = 34.0;
    const right = 10.0;
    const top = 12.0;
    const bottom = 12.0;
    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    if (chartWidth <= 0 || chartHeight <= 0) return;

    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final range = maxValue - minValue;
    final safeRange = range.abs() < 0.000001 ? 1.0 : range;

    final gridPaint = Paint()
      ..color = const Color(0xffdfe8e6)
      ..strokeWidth = 1;
    final axisPaint = Paint()
      ..color = const Color(0xff8da39e)
      ..strokeWidth = 1.2;
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final pointPaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.fill;

    for (var index = 0; index <= 4; index++) {
      final y = top + chartHeight * index / 4;
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), gridPaint);
    }
    canvas.drawLine(
      const Offset(left, top),
      Offset(left, size.height - bottom),
      axisPaint,
    );
    canvas.drawLine(
      Offset(left, size.height - bottom),
      Offset(size.width - right, size.height - bottom),
      axisPaint,
    );

    final path = Path();
    final points = <Offset>[];
    for (var index = 0; index < values.length; index++) {
      final x = values.length == 1
          ? left + chartWidth / 2
          : left + chartWidth * index / (values.length - 1);
      final normalized = (values[index] - minValue) / safeRange;
      final y = top + chartHeight * (1 - normalized);
      final point = Offset(x, y);
      points.add(point);
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(path, linePaint);
    for (final point in points) {
      canvas.drawCircle(point, 3.2, pointPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ObservationChartPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.lineColor != lineColor;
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
